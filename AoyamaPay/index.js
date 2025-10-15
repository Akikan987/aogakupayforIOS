// index.js (Cloud Functions for Firebase)
// 2025年整理版: 全ての重要残高操作はCloud Functions経由、クライアント直書き禁止を原則とする

const admin = require("firebase-admin");
admin.initializeApp();

const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { setGlobalOptions } = require("firebase-functions/v2");
setGlobalOptions({ region: "asia-northeast1" });

// TestFlight beta: disable App Check requirement
const DISABLE_APP_CHECK = true;
function requireAppCheckOrBypass(request) {
  if (DISABLE_APP_CHECK) return;
  if (!request.app) {
    throw new HttpsError("failed-precondition", "App Check が必要です。最新版アプリからお試しください。");
  }
}

// JSTのISO8601形式で日時文字列を生成する関数
function toJSTISOString(date = new Date()) {
  const JST_OFFSET = 9 * 60;
  const tzDate = new Date(date.getTime() + JST_OFFSET * 60 * 1000);
  const pad = n => n.toString().padStart(2, '0');
  return tzDate.getFullYear() + '-' + pad(tzDate.getMonth() + 1) + '-' + pad(tzDate.getDate()) + 'T' +
    pad(tzDate.getHours()) + ':' + pad(tzDate.getMinutes()) + ':' + pad(tzDate.getSeconds()) + '+09:00';
}

// Normalizers for case-insensitive / format-insensitive uniqueness
function lower(v) { return String(v || '').toLowerCase(); }
function normalizePhone(v) {
  if (v == null) return '';
  const raw = String(v);
  let digits = raw.replace(/\D/g, '');
  if (digits.length === 0) return '';

  // Normalize 0081 -> 81
  if (digits.startsWith('0081')) {
    digits = '81' + digits.slice(4);
  }

  // Already with country code 81
  if (digits.startsWith('81')) {
    // Must be total 12 digits (81 + 10) and start with 70/80/90 after country code
    if (digits.length !== 12) return '';
    const prefix = digits.slice(2, 4); // '70','80','90'
    if (prefix === '70' || prefix === '80' || prefix === '90') {
      return digits;
    }
    return '';
  }

  // Domestic: must be mobile 070/080/090 and exactly 11 digits
  if (digits.length === 11 && (digits.startsWith('070') || digits.startsWith('080') || digits.startsWith('090'))) {
    return '81' + digits.slice(1);
  }

  // Otherwise invalid
  return '';
}

// Remove control characters and clamp length to 140. Returns null if empty after cleaning
function sanitizeNote(v) {
  if (typeof v !== 'string') return null;
  const trimmed = v.slice(0, 140);
  const cleaned = trimmed.replace(/[\x00-\x1F\x7F]/g, '');
  return cleaned.length > 0 ? cleaned : null;
}

// --- 管理者権限（admin/owner）判定の共通関数（カスタムクレーム優先、Firestoreはフォールバック） ---
async function checkAdmin(auth, db) {
  if (!auth) throw new HttpsError('unauthenticated', '認証が必要です。再度ログインしてください。');
  const token = auth.token || {};
  if (token.admin === true || token.owner === true) {
    return;
  }
  const uid = auth.uid;
  const userDoc = await db.collection('users').doc(uid).get();
  if (!userDoc.exists) throw new HttpsError('permission-denied', 'ユーザー情報が見つかりません。');
  const ut = userDoc.data().userType;
  if (ut !== 'admin' && ut !== 'owner') {
    throw new HttpsError('permission-denied', '管理者権限（admin/owner）が必要です。');
  }
}

// --- 監査ログ（重要操作のトレーサビリティ向上） ---
async function logAudit(db, action, actorUid, details) {
  try {
    const doc = {
      action,
      actorUid,
      details,
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
    };
    await db.collection('auditLogs').add(doc);
  } catch (_) {
    // ログ失敗は握りつぶす
  }
}

// --- 通知ヘルパー: メール送信（Firebase Extensions: Trigger Email等を想定） ---
async function sendEmailViaCollection(db, to, subject, text, html) {
  try {
    if (!to || typeof to !== 'string') return { queued: false, reason: 'no-to' };
    const payload = {
      to,
      message: { subject: subject || '', text: text || undefined, html: html || undefined },
      createdAt: admin.firestore.FieldValue.serverTimestamp()
    };
    await db.collection('mail').add(payload);
    return { queued: true };
  } catch (e) {
    return { queued: false, error: e?.message || String(e) };
  }
}

// --- 通知ヘルパー: Push送信（FCMトークンの探索: users.{fcmTokens|fcmToken} と devices サブコレクション） ---
async function sendPushToUser(db, uid, title, body, data = {}) {
  try {
    const userRef = db.collection('users').doc(uid);
    const userSnap = await userRef.get();
    if (!userSnap.exists) return { sent: 0, tokens: [] };
    const u = userSnap.data() || {};

    const tokensSet = new Set();
    if (Array.isArray(u.fcmTokens)) {
      for (const t of u.fcmTokens) if (typeof t === 'string' && t.trim()) tokensSet.add(t.trim());
    }
    if (typeof u.fcmToken === 'string' && u.fcmToken.trim()) {
      tokensSet.add(u.fcmToken.trim());
    }
    // devices サブコレクションからも取得（最大20件）
    try {
      const devSnap = await userRef.collection('devices').limit(20).get();
      devSnap.forEach(doc => {
        const d = doc.data() || {};
        const t = d.fcmToken || d.token;
        if (typeof t === 'string' && t.trim()) tokensSet.add(t.trim());
      });
    } catch (_) {}

    const tokens = Array.from(tokensSet);
    if (tokens.length === 0) return { sent: 0, tokens: [] };

    const message = {
      tokens,
      notification: { title: title || '', body: body || '' },
      data: Object.fromEntries(Object.entries(data || {}).map(([k, v]) => [String(k), String(v)]))
    };

    const resp = await admin.messaging().sendEachForMulticast(message);
    return { sent: resp.successCount || 0, tokens };
  } catch (e) {
    return { sent: 0, error: e?.message || String(e) };
  }
}

// --- 新規ユーザー登録（AppUser/OnboardingView用フィールド） ---
exports.registerUser = onCall(async (request) => {
  try {
    // 認証チェック有効化
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "認証が必要です。再度ログインしてください。");
    }
    if (!request.auth.uid) {
      throw new HttpsError("unauthenticated", "認証ユーザーIDが必要です。ログインし直してください。");
    }
    requireAppCheckOrBypass(request);
    console.log('[registerUser] start', { callerUid: request.auth.uid, hasData: !!request.data, userType: request.data?.userType });

    const db = admin.firestore();
    const { userType, profile } = request.data ?? {};
    const uid = request.auth?.uid; // nullチェック注意: 認証なしの場合undefined

    if (!userType || !profile) {
      throw new HttpsError("invalid-argument", "ユーザー種別やプロフィール情報が不足しています。");
    }

    const userIDLower = lower(profile.userID);
    const nicknameLower = profile.nickname ? lower(profile.nickname) : null;
    const phoneDigits = normalizePhone(profile.phoneNumber);

    //  registerUser関数内のuserIDバリデーションをOnboardingViewに合わせて修正
    // - 6～20文字、半角英数字、予約語(例: admin, root, test, ...etc)は禁止
    // - 必須項目もクライアント側必須に合わせて厳格化
    const forbiddenIDs = [
      "admin", "root", "system", "support", "test", "user", "staff", "null", "none", "me", "self", "guest"
    ];
    if (!profile.userID || typeof profile.userID !== "string") {
      throw new HttpsError('invalid-argument', 'ユーザーIDを入力してください。');
    }
    if (profile.userID.length < 6 || profile.userID.length > 20 || !/^[A-Za-z0-9]+$/.test(profile.userID)) {
      throw new HttpsError('invalid-argument', 'ユーザーIDは6〜20文字の半角英数字で入力してください。');
    }
    if (forbiddenIDs.includes(profile.userID.toLowerCase())) {
      throw new HttpsError('invalid-argument', '使用できない単語が含まれています。別のIDを選択してください。');
    }

    // 共通の初期userData
    let userData = {
      uid: String(uid),
      userID: String(profile.userID),
      userIDLower: userIDLower,
      email: (typeof profile.email === "string") ? profile.email : "",
      userType: String(userType),
      isActive: true,
      balance: 0,
      nickname: null,
      nicknameLower: null,
      storeName: null,
      birthDate: null,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
      phoneNumber: (typeof profile.phoneNumber === "string") ? profile.phoneNumber : "",
      phoneDigits: phoneDigits,
      appLockEnabled: false,
      deleteAt: null,
      isVerified: false,
    };

    if (userType === "consumer") {
      // consumer用必須チェック+型厳格化
      if (!profile.nickname || typeof profile.nickname !== "string" || profile.nickname.length > 12) {
        throw new HttpsError('invalid-argument', 'ニックネームは必須で12文字以内です。');
      }
      if (!profile.studentID || !/^[0-9]{8}$/.test(profile.studentID)) {
        throw new HttpsError('invalid-argument', '学生番号は8桁の数字で入力してください。');
      }
      if (!profile.email || typeof profile.email !== "string" || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(profile.email)) {
        throw new HttpsError('invalid-argument', '有効なメールアドレスを入力してください。');
      }
      if (!profile.phoneNumber || typeof profile.phoneNumber !== 'string') {
        throw new HttpsError('invalid-argument', '有効な携帯電話番号を入力してください。');
      }
      if (!phoneDigits) {
        throw new HttpsError('invalid-argument', '携帯電話番号の形式が不正です。国内は070/080/090の11桁、または+81/0081形式で入力してください。');
      }

      userData.nickname = profile.nickname;
      userData.nicknameLower = nicknameLower;
      userData.storeName = null;
      userData.birthDate = (profile.birthDate && !isNaN(Date.parse(profile.birthDate))) ? admin.firestore.Timestamp.fromDate(new Date(profile.birthDate)) : null;
      userData.lastNameKanji = (typeof profile.lastNameKanji === "string" && profile.lastNameKanji !== "") ? profile.lastNameKanji : null;
      userData.firstNameKanji = (typeof profile.firstNameKanji === "string" && profile.firstNameKanji !== "") ? profile.firstNameKanji : null;
      userData.lastNameKana = (typeof profile.lastNameKana === "string" && profile.lastNameKana !== "") ? profile.lastNameKana : null;
      userData.firstNameKana = (typeof profile.firstNameKana === "string" && profile.firstNameKana !== "") ? profile.firstNameKana : null;
      userData.studentID = profile.studentID;
      userData.faculty = (typeof profile.faculty === "string" && profile.faculty !== "") ? profile.faculty : null;
      userData.department = (typeof profile.department === "string" && profile.department !== "") ? profile.department : null;

    } else if (userType === "merchant") {
      // merchant用必須チェックは無し（登録時にクライアント側で制御想定）
      userData.nickname = null;
      userData.storeName = (typeof profile.storeName === "string" && profile.storeName !== "") ? profile.storeName : null;
      userData.birthDate = null;
      userData.phoneNumber = (typeof profile.phoneNumber === "string") ? profile.phoneNumber : "";

      userData.bankName = (typeof profile.bankName === "string" && profile.bankName !== "") ? profile.bankName : null;
      userData.branchName = (typeof profile.branchName === "string" && profile.branchName !== "") ? profile.branchName : null;
      userData.bankAccountType = (typeof profile.bankAccountType === "string" && profile.bankAccountType !== "") ? profile.bankAccountType : null;
      userData.accountNumber = (typeof profile.accountNumber === "string" && profile.accountNumber !== "") ? profile.accountNumber : null;
      userData.accountHolder = (typeof profile.accountHolder === "string" && profile.accountHolder !== "") ? profile.accountHolder : null;
      userData.representativeLastNameKanji = (typeof profile.representativeLastNameKanji === "string" && profile.representativeLastNameKanji !== "") ? profile.representativeLastNameKanji : null;
      userData.representativeFirstNameKanji = (typeof profile.representativeFirstNameKanji === "string" && profile.representativeFirstNameKanji !== "") ? profile.representativeFirstNameKanji : null;
      userData.representativeLastNameKana = (typeof profile.representativeLastNameKana === "string" && profile.representativeLastNameKana !== "") ? profile.representativeLastNameKana : null;
      userData.representativeFirstNameKana = (typeof profile.representativeFirstNameKana === "string" && profile.representativeFirstNameKana !== "") ? profile.representativeFirstNameKana : null;
      userData.representativeStudentID = (typeof profile.representativeStudentID === "string" && profile.representativeStudentID !== "") ? profile.representativeStudentID : null;
      if (typeof profile.phoneNumber === 'string' && profile.phoneNumber.trim() !== '') {
        if (!userData.phoneDigits) {
          throw new HttpsError('invalid-argument', '携帯電話番号の形式が不正です。国内は070/080/090の11桁、または+81/0081形式で入力してください。');
        }
      }

    } else {
      throw new HttpsError("invalid-argument", "ユーザー種別が不正です。");
    }

    try {
      await db.runTransaction(async (txn) => {
        const uniqueOps = [];
        uniqueOps.push(db.collection('uniqueKeys').doc(`userIDLower:${userIDLower}`));
        if (userData.studentID) uniqueOps.push(db.collection('uniqueKeys').doc(`studentID:${userData.studentID}`));
        if (userData.nicknameLower) uniqueOps.push(db.collection('uniqueKeys').doc(`nicknameLower:${userData.nicknameLower}`));
        if (userData.phoneDigits) uniqueOps.push(db.collection('uniqueKeys').doc(`phoneDigits:${userData.phoneDigits}`));
        for (const ref of uniqueOps) {
          txn.create(ref, { uid, at: admin.firestore.FieldValue.serverTimestamp() });
        }
        txn.set(db.collection("users").doc(uid), userData, { merge: false });
      });
      return { result: "success" };
    } catch (err) {
      // ここでFirestore保存に失敗した場合、uidをincompleteRegistrationsコレクションに記録
      if (err.code === 'already-exists' || err.code === 6) {
        throw new HttpsError('already-exists', '入力内容が既に使用されています。別の値を入力してください。');
      }
      try {
        await db.collection("incompleteRegistrations").doc(uid).set({
          uid,
          email: (typeof profile.email === "string") ? profile.email : null,
          at: admin.firestore.FieldValue.serverTimestamp(),
          reason: err.message
        });
      } catch (_) {}
      try {
        const existing = await admin.firestore().collection("users").doc(uid).get();
        if (!existing.exists && uid) {
          await admin.auth().deleteUser(uid);
        }
      } catch (_) {}
      throw new HttpsError(
        err.code || "internal",
        err.message || "ユーザープロフィールの作成に失敗しました。時間をおいて再度お試しください。",
        err
      );
    }
  } catch (err) {
    console.error('[registerUser] error', { code: err.code, message: err.message });
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- userID検索API ---
exports.findUser = onCall(async (request) => {
  try {
    // 認証チェック有効化
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "認証が必要です。再度ログインしてください。");
    }
    requireAppCheckOrBypass(request);
    const db = admin.firestore();
    const { userID } = request.data || {};
    if (!userID || typeof userID !== "string") {
      throw new HttpsError("invalid-argument", "ユーザーIDが必要です。正しい値を入力してください。");
    }
    if (!/^[A-Za-z0-9]{6,20}$/.test(userID)) {
      throw new HttpsError('invalid-argument', 'ユーザーIDは6〜20文字の半角英数字で入力してください。');
    }
    const snapshot = await db.collection("users")
      .where("userIDLower", "==", userID.toLowerCase())
      .where("isActive", "==", true)
      .limit(1)
      .get();
    if (snapshot.empty) {
      throw new HttpsError("not-found", "該当するユーザーが見つかりません。");
    }
    const doc = snapshot.docs[0];
    const dataResult = doc.data();
    return {
      uid: doc.id,
      nickname: dataResult.nickname || null,
      storeName: dataResult.storeName || null,
      userID: dataResult.userID || null
    };
  } catch (err) {
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- ユーザープロフィール更新API（アプリのアカウント編集画面用） ---
exports.updateUser = onCall(async (request) => {
  try {
    // 認証/App Check チェック
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "認証が必要です。再度ログインしてください。");
    }
    if (!request.auth.uid) {
      throw new HttpsError("unauthenticated", "認証ユーザーIDが必要です。ログインし直してください。");
    }
    requireAppCheckOrBypass(request);

    const db = admin.firestore();
    const uid = request.auth.uid;
    const payload = request.data || {};

    // 現在のユーザーデータ取得（userTypeは既存値を尊重）
    const userRef = db.collection("users").doc(uid);
    const snap = await userRef.get();
    if (!snap.exists) throw new HttpsError("not-found", "ユーザーが見つかりません。");
    const current = snap.data();
    const userType = current.userType;

    // バリデーション用設定
    const forbiddenIDs = new Set(["admin", "root", "system", "support", "test", "user", "staff", "null", "none", "me", "self", "guest"]);

    // birthDate の多様な入力に対応（ISO文字列/エポック/Firestore Timestampライク）
    function parseToTimestamp(v) {
      if (v == null) return null;
      try {
        if (typeof v === 'string') {
          const d = new Date(v);
          if (!isNaN(d.getTime())) return admin.firestore.Timestamp.fromDate(d);
        } else if (typeof v === 'number') {
          // ミリ秒/秒の可能性を考慮（13桁ならms、10桁なら秒）
          const ms = v > 1e12 ? v : v * 1000;
          const d = new Date(ms);
          if (!isNaN(d.getTime())) return admin.firestore.Timestamp.fromDate(d);
        } else if (typeof v === 'object') {
          // { seconds, nanoseconds } 形式
          if (typeof v.seconds === 'number') {
            return new admin.firestore.Timestamp(v.seconds, v.nanoseconds || 0);
          }
        }
      } catch (_) {}
      throw new HttpsError('invalid-argument', '生年月日の形式が不正です。');
    }

    // 次状態（更新差分）を構築
    const next = {};

    if (userType === 'consumer') {
      // nickname
      if (payload.nickname !== undefined) {
        if (typeof payload.nickname !== 'string' || payload.nickname.trim().length === 0 || payload.nickname.length > 12) {
          throw new HttpsError('invalid-argument', 'ニックネームは1〜12文字で入力してください。');
        }
        next.nickname = payload.nickname;
        next.nicknameLower = lower(payload.nickname);
      }
      // userID
      if (payload.userID !== undefined) {
        const v = String(payload.userID);
        if (v.length < 6 || v.length > 20 || !/^[A-Za-z0-9]+$/.test(v)) {
          throw new HttpsError('invalid-argument', 'ユーザーIDは6〜20文字の半角英数字で入力してください。');
        }
        if (forbiddenIDs.has(v.toLowerCase())) {
          throw new HttpsError('invalid-argument', '使用できない単語が含まれています。別のIDを選択してください。');
        }
        next.userID = v;
        next.userIDLower = lower(v);
      }
      // email
      if (payload.email !== undefined) {
        const email = String(payload.email);
        if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
          throw new HttpsError('invalid-argument', '有効なメールアドレスを入力してください。');
        }
        next.email = email;
      }
      // studentID
      if (payload.studentID !== undefined) {
        const sid = String(payload.studentID);
        if (!/^\d{8}$/.test(sid)) {
          throw new HttpsError('invalid-argument', '学生番号は8桁の数字で入力してください。');
        }
        next.studentID = sid;
      }
      // phoneNumber
      if (payload.phoneNumber !== undefined) {
        const phone = String(payload.phoneNumber);
        const digits = normalizePhone(phone);
        if (phone.trim() !== '' && !digits) {
          throw new HttpsError('invalid-argument', '携帯電話番号の形式が不正です。国内は070/080/090の11桁、または+81/0081形式で入力してください。');
        }
        next.phoneNumber = phone;
        next.phoneDigits = digits;
      }
      // birthDate
      if (payload.birthDate !== undefined) {
        next.birthDate = parseToTimestamp(payload.birthDate);
      }
      // names/faculty/department（任意）
      if (payload.lastNameKanji !== undefined) next.lastNameKanji = payload.lastNameKanji ? String(payload.lastNameKanji) : null;
      if (payload.firstNameKanji !== undefined) next.firstNameKanji = payload.firstNameKanji ? String(payload.firstNameKanji) : null;
      if (payload.lastNameKana !== undefined) next.lastNameKana = payload.lastNameKana ? String(payload.lastNameKana) : null;
      if (payload.firstNameKana !== undefined) next.firstNameKana = payload.firstNameKana ? String(payload.firstNameKana) : null;
      if (payload.faculty !== undefined) next.faculty = payload.faculty ? String(payload.faculty) : null;
      if (payload.department !== undefined) next.department = payload.department ? String(payload.department) : null;
    } else if (userType === 'merchant') {
      // storeName
      if (payload.storeName !== undefined) next.storeName = payload.storeName ? String(payload.storeName) : null;
      // phoneNumber
      if (payload.phoneNumber !== undefined) {
        const phone = String(payload.phoneNumber);
        const digits = normalizePhone(phone);
        if (phone.trim() !== '' && !digits) {
          throw new HttpsError('invalid-argument', '携帯電話番号の形式が不正です。国内は070/080/090の11桁、または+81/0081形式で入力してください。');
        }
        next.phoneNumber = phone;
        next.phoneDigits = digits;
      }
      // bank fields (任意)
      const optionalKeys = [
        'bankName','branchName','bankAccountType','accountNumber','accountHolder',
        'representativeLastNameKanji','representativeFirstNameKanji','representativeLastNameKana','representativeFirstNameKana','representativeStudentID'
      ];
      for (const k of optionalKeys) {
        if (payload[k] !== undefined) next[k] = payload[k] ? String(payload[k]) : null;
      }
    } else {
      throw new HttpsError('failed-precondition', 'ユーザー種別が不正です。');
    }

    // 一意キーの変更検出（変更があるもののみ uniqueKeys を更新）
    const newKeys = [];
    const oldKeys = [];
    function planUniqueChange(fieldKey, newValue, oldValue) {
      const n = (newValue == null || newValue === '') ? null : String(newValue);
      const o = (oldValue == null || oldValue === '') ? null : String(oldValue);
      if (n === o) return; // 変更なし
      if (n) newKeys.push(`${fieldKey}:${n}`);
      if (o) oldKeys.push(`${fieldKey}:${o}`);
    }

    planUniqueChange('userIDLower', next.userIDLower, current.userIDLower);
    planUniqueChange('studentID', next.studentID, current.studentID);
    planUniqueChange('nicknameLower', next.nicknameLower, current.nicknameLower);
    planUniqueChange('phoneDigits', next.phoneDigits, current.phoneDigits);

    // トランザクション：新キー確保 → ユーザー更新 → 旧キー解放
    await db.runTransaction(async (txn) => {
      const uniqueCol = db.collection('uniqueKeys');
      for (const id of newKeys) {
        txn.create(uniqueCol.doc(id), { uid, at: admin.firestore.FieldValue.serverTimestamp() });
      }
      if (Object.keys(next).length > 0) {
        txn.update(userRef, next);
      }
      for (const id of oldKeys) {
        txn.delete(uniqueCol.doc(id));
      }
    });

    return { result: 'success' };
  } catch (err) {
    if (err && (err.code === 'already-exists' || err.code === 6)) {
      throw new HttpsError('already-exists', '入力内容が既に使用されています。別の値を入力してください。');
    }
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- 管理者チャージAPI ---
exports.adminCharge = onCall(async (request) => {
  try {
    // 認証チェック有効化
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "認証が必要です。再度ログインしてください。");
    }
    requireAppCheckOrBypass(request);
    const db = admin.firestore();
    await checkAdmin(request.auth, db);

    let ledgerRef = null;
    const data = request.data ?? {};
    const { targetUid, amount, note, requestId } = data;
    const cleanNote = sanitizeNote(note);

    // 冪等性レジャー開始（共通ヘルパー）
    const { ledgerRef: lref, priorResponse } = await beginIdempotentLedger(db, requestId);
    if (lref) ledgerRef = lref;
    if (priorResponse) return priorResponse;

    if (!targetUid || typeof amount !== "number" || !Number.isInteger(amount) || amount <= 0) {
      throw new HttpsError("invalid-argument", "チャージ対象ユーザーと金額が正しく指定されていません。");
    }

    const userRef = db.collection("users").doc(targetUid);
    const txnRef = userRef.collection("transactions").doc();
    const nowIso = toJSTISOString();

    let transactionId = txnRef.id;
    try {
      await db.runTransaction(async (txn) => {
        const userDoc = await txn.get(userRef);
        if (!userDoc.exists) {
          throw new HttpsError("not-found", "指定されたユーザーが存在しません。");
        }
        if (userDoc.data().isActive === false) {
          throw new HttpsError("failed-precondition", "対象ユーザーのアカウントが無効です。");
        }
        const beforeBalanceRaw = userDoc.data().balance;
        const beforeBalance = (typeof beforeBalanceRaw === 'number' && Number.isFinite(beforeBalanceRaw)) ? beforeBalanceRaw : 0;
        if (beforeBalance + amount > 100000) {
          throw new HttpsError("failed-precondition", "残高上限（10万円）を超えるためチャージできません。");
        }
        txn.update(userRef, { balance: admin.firestore.FieldValue.increment(amount) });
        txn.set(txnRef, {
          transactionId,
          title: "チャージ",
          subtitle: "窓口チャージ",
          amount: `+${amount}`,
          amountValue: amount,
          date: nowIso,
          dateTS: admin.firestore.FieldValue.serverTimestamp(),
          note: cleanNote,
          counterpartyUserId: null,
          counterpartyNickname: null,
          counterpartyStoreName: null,
          requestId: requestId ?? null,
          senderId: null,
          isRefunded: false
        });
      });
      if (ledgerRef) {
        await ledgerRef.set({
          requestId,
          targetUid,
          amount,
          note: cleanNote,
          transactionId,
          processedAt: toJSTISOString(),
          status: 'done',
          result: 'success',
          response: { transactionId, result: 'success' }
        }, { merge: true });
      }
      await logAudit(db, 'adminCharge', request.auth.uid, { targetUid, amount, requestId, transactionId });
      return { transactionId, result: "success" };
    } catch (err) {
      if (ledgerRef) {
        await ledgerRef.set({
          requestId,
          targetUid,
          amount,
          note: cleanNote,
          processedAt: toJSTISOString(),
          status: 'failed',
          result: 'error',
          error: { message: err.message, code: err.code || 'unknown' }
        }, { merge: true });
      }
      throw err;
    }
  } catch (err) {
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- プリペイドチャージFunction ---
exports.redeemPrepaidCode = onCall(async (request) => {
  try {
    // 認証チェック有効化
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "認証が必要です。再度ログインしてください。");
    }
    if (!request.auth.uid) {
      throw new HttpsError("unauthenticated", "認証ユーザーIDが必要です。ログインし直してください。");
    }
    requireAppCheckOrBypass(request);
    const db = admin.firestore();
    const { code, requestId } = request.data || {};
    const uid = request.auth?.uid; // nullチェック注意: 認証なしの場合undefined
    if (!code || typeof code !== "string" || code.length < 8) {
      throw new HttpsError("invalid-argument", "有効なプリペイドコードを入力してください。");
    }
    // コードは大文字英数字16桁（例: XXXX-XXXX-XXXX-XXXX）の形式も許容
    const cleanCode = code.replace(/[^A-Z0-9]/gi, '').toUpperCase();
    if (cleanCode.length !== 16) {
      throw new HttpsError("invalid-argument", "プリペイドコードの形式が正しくありません。");
    }

    // 冪等性レジャー（任意の requestId 対応）
    let ledgerRef = null;
    const { ledgerRef: lref, priorResponse } = await beginIdempotentLedger(db, requestId);
    if (lref) ledgerRef = lref;
    if (priorResponse) return priorResponse;

    const codeRef = db.collection("prepaidCodes").doc(cleanCode);
    const userRef = db.collection("users").doc(uid);
    const txnRef = userRef.collection("transactions").doc();
    const nowIso = toJSTISOString();
    let transactionId = txnRef.id;
    let redeemedAmount = null;

    await db.runTransaction(async (txn) => {
      const codeDoc = await txn.get(codeRef);
      if (!codeDoc.exists) {
        throw new HttpsError("not-found", "入力されたプリペイドコードは存在しません。");
      }
      const codeData = codeDoc.data();
      if (codeData.used) {
        throw new HttpsError("failed-precondition", "このプリペイドコードは既に使用されています。");
      }
      if (codeData.locked) {
        throw new HttpsError("failed-precondition", "このプリペイドコードは無効化されています。");
      }
      const amount = codeData.amount;
      redeemedAmount = amount;
      if (typeof amount !== "number" || amount <= 0) {
        throw new HttpsError("invalid-argument", "チャージ金額が不正です。");
      }
      // 残高上限
      const userDoc = await txn.get(userRef);
      if (!userDoc.exists) {
        throw new HttpsError("not-found", "ユーザーが見つかりません。");
      }
      if (userDoc.data().isActive === false) {
        throw new HttpsError("failed-precondition", "アカウントが無効のためチャージできません。");
      }
      const beforeBalanceRaw = userDoc.data().balance;
      const beforeBalance = (typeof beforeBalanceRaw === 'number' && Number.isFinite(beforeBalanceRaw)) ? beforeBalanceRaw : 0;
      if (beforeBalance + amount > 100000) {
        throw new HttpsError("failed-precondition", "残高上限（10万円）を超えるためチャージできません。");
      }
      // 使用済みに
      txn.update(codeRef, {
        used: true,
        usedBy: uid,
        usedAt: admin.firestore.FieldValue.serverTimestamp()
      });
      // 残高加算（正確な合計をセット）
      const newBalance = beforeBalance + amount;
      txn.update(userRef, { balance: newBalance });
      // 履歴追加
      txn.set(txnRef, {
        transactionId,
        title: "チャージ",
        subtitle: "プリペイドコード",
        amount: `+${amount}`,
        amountValue: amount,
        date: nowIso,
        dateTS: admin.firestore.FieldValue.serverTimestamp(),
        note: "プリペイドコード利用",
        counterpartyUserId: null,
        counterpartyNickname: null,
        counterpartyStoreName: null,
        requestId: requestId || null,
        senderId: null,
        isRefunded: false
      });
    });
    if (ledgerRef) {
      await ledgerRef.set({
        requestId,
        processedAt: toJSTISOString(),
        status: 'done',
        result: 'success',
        response: { transactionId, result: 'success', amount: redeemedAmount }
      }, { merge: true });
    }
    await logAudit(db, 'redeemPrepaidCode', request.auth.uid, { amount: redeemedAmount, requestId, transactionId });

    let latestBalance = null;
    try {
      const latestUser = await admin.firestore().collection('users').doc(uid).get();
      const lb = latestUser.data()?.balance;
      latestBalance = (typeof lb === 'number' && Number.isFinite(lb)) ? lb : null;
    } catch (_) {}

    return { transactionId, result: "success", amount: redeemedAmount, balance: latestBalance };
  } catch (err) {
    try {
      const db = admin.firestore();
      const { requestId } = request.data || {};
      if (requestId) {
        await db.collection('ledger').doc(requestId).set({
          requestId,
          processedAt: toJSTISOString(),
          status: 'failed',
          result: 'error',
          error: { message: err.message, code: err.code || 'unknown' }
        }, { merge: true });
      }
    } catch (_) {}
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- プリペイドコード発行(管理者用)API ---
exports.issuePrepaidCodes = onCall(async (request) => {
  try {
    // 認証チェック有効化
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "認証が必要です。再度ログインしてください。");
    }
    requireAppCheckOrBypass(request);
    const db = admin.firestore();
    await checkAdmin(request.auth, db);

    const data = request.data ?? {};
    const amount = data.amount;
    const count = data.count ?? 1;
    if (typeof amount !== "number" || amount <= 0 || count < 1 || count > 100) {
      throw new HttpsError("invalid-argument", "発行金額・枚数が正しく指定されていません。");
    }
    // コード生成関数（16桁大文字英数字、4-4-4-4形式）
    function generateCode() {
      const chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
      let code = '';
      for (let i = 0; i < 16; i++) code += chars.charAt(Math.floor(Math.random()*chars.length));
      return code.match(/.{1,4}/g).join('-');
    }

    const codes = [];
    let generated = 0;
    while (generated < count) {
      let code = generateCode();
      const codeKey = code.replace(/[^A-Z0-9]/gi, '').toUpperCase();
      const codeDoc = db.collection("prepaidCodes").doc(codeKey);
      try {
        await codeDoc.create({
          code,
          amount,
          used: false,
          issuedAt: admin.firestore.FieldValue.serverTimestamp(),
          locked: false
        });
        codes.push(code);
        generated++;
      } catch (e) {
        // Duplicate key; try again with a new code
        continue;
      }
    }
    await logAudit(db, 'issuePrepaidCodes', request.auth.uid, { amount, count: codes.length });
    return { codes };
  } catch (err) {
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- プリペイドコード一覧取得(管理者用)API ---
// status: 'unused' | 'used' | 'all'（省略時 'unused'）
// ページング: issuedAt の降順、cursorMs で startAfter
exports.listPrepaidCodes = onCall(async (request) => {
  try {
    if (!request.auth) throw new HttpsError('unauthenticated', '認証が必要です。再度ログインしてください。');
    requireAppCheckOrBypass(request);

    const db = admin.firestore();
    await checkAdmin(request.auth, db);

    const { status = 'unused', limit = 50, cursorMs } = request.data || {};
    const lim = Math.min(Math.max(parseInt(limit, 10) || 50, 1), 100);

    let query = db.collection('prepaidCodes').orderBy('issuedAt', 'desc');
    if (status === 'unused') {
      query = query.where('used', '==', false);
    } else if (status === 'used') {
      query = query.where('used', '==', true);
    } else if (status !== 'all') {
      throw new HttpsError('invalid-argument', "status は 'unused' | 'used' | 'all' のいずれかを指定してください。");
    }

    if (cursorMs && Number.isFinite(cursorMs)) {
      const ts = admin.firestore.Timestamp.fromDate(new Date(cursorMs));
      query = query.startAfter(ts);
    }

    const snap = await query.limit(lim).get();
    const codes = snap.docs.map(doc => {
      const d = doc.data() || {};
      return {
        id: doc.id, // 大文字英数字16桁（ハイフン除去）
        code: d.code || null, // 表示用 XXXX-XXXX-XXXX-XXXX
        amount: d.amount || 0,
        used: d.used === true,
        usedBy: d.usedBy || null,
        issuedAt: d.issuedAt || null,
        usedAt: d.usedAt || null,
        locked: d.locked === true
      };
    });

    const nextCursor = codes.length > 0 ? (codes[codes.length - 1].issuedAt?.toMillis?.() || null) : null;

    await logAudit(db, 'listPrepaidCodes', request.auth.uid, { status, count: codes.length });

    return { codes, nextCursor };
  } catch (err) {
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- プリペイドコードのコピー操作を監査ログに記録(管理者用)API ---
// UIでコードをコピーした際に呼び出すことで、操作履歴を残せます。
exports.logPrepaidCodeCopied = onCall(async (request) => {
  try {
    if (!request.auth) throw new HttpsError('unauthenticated', '認証が必要です。再度ログインしてください。');
    requireAppCheckOrBypass(request);

    const db = admin.firestore();
    await checkAdmin(request.auth, db);

    const { codeId } = request.data || {};
    if (!codeId || typeof codeId !== 'string' || codeId.length !== 16) {
      throw new HttpsError('invalid-argument', 'codeId を16桁の大文字英数字（ハイフン無し）で指定してください。');
    }

    const codeRef = db.collection('prepaidCodes').doc(codeId);
    const snap = await codeRef.get();
    if (!snap.exists) throw new HttpsError('not-found', 'プリペイドコードが見つかりません。');

    await logAudit(db, 'prepaidCodeCopied', request.auth.uid, { codeId });

    // サーバー側ではUIトーストは出せないため、クライアントで表示するためのメッセージを返す
    return { result: 'success', message: 'コードをコピーしました。' };
  } catch (err) {
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- プリペイドコードのロック/解除(管理者用)API ---
// codeId: ハイフン無し16桁, lock: boolean
exports.adminTogglePrepaidCodeLock = onCall(async (request) => {
  try {
    if (!request.auth) throw new HttpsError('unauthenticated', '認証が必要です。再度ログインしてください。');
    requireAppCheckOrBypass(request);

    const db = admin.firestore();
    await checkAdmin(request.auth, db);

    const { codeId, lock } = request.data || {};
    if (!codeId || typeof codeId !== 'string' || codeId.length !== 16) {
      throw new HttpsError('invalid-argument', 'codeId を16桁の大文字英数字（ハイフン無し）で指定してください。');
    }
    if (typeof lock !== 'boolean') {
      throw new HttpsError('invalid-argument', 'lock は boolean を指定してください。');
    }

    const codeRef = db.collection('prepaidCodes').doc(codeId);
    const snap = await codeRef.get();
    if (!snap.exists) throw new HttpsError('not-found', 'プリペイドコードが見つかりません。');

    await codeRef.update({ locked: lock });
    await logAudit(db, 'adminTogglePrepaidCodeLock', request.auth.uid, { codeId, lock });

    return { result: 'success', codeId, locked: lock };
  } catch (err) {
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- 加盟店承認通知の再送(管理者用)API ---
// merchantUid を指定し、メール/Pushを再送します（承認済みでなくても送ることは可能だが、通常は承認後に使用）。
exports.resendMerchantApprovedNotification = onCall(async (request) => {
  try {
    if (!request.auth) throw new HttpsError('unauthenticated', '認証が必要です。再度ログインしてください。');
    requireAppCheckOrBypass(request);

    const db = admin.firestore();
    await checkAdmin(request.auth, db);

    const { merchantUid } = request.data || {};
    if (!merchantUid || typeof merchantUid !== 'string') {
      throw new HttpsError('invalid-argument', 'merchantUid を指定してください。');
    }

    const userRef = db.collection('users').doc(merchantUid);
    const snap = await userRef.get();
    if (!snap.exists) throw new HttpsError('not-found', '加盟店ユーザーが見つかりません。');

    const u = snap.data() || {};
    const toEmail = (typeof u.email === 'string' && u.email.includes('@')) ? u.email : null;
    const storeName = u.storeName || u.userID || '加盟店';

    const emailSubject = '【通知】加盟店アカウントが承認されました（再送）';
    const emailText = `${storeName} 様\n\n加盟店アカウントが承認されました。アプリ/管理画面から売上計上や各種機能をご利用いただけます。\n\nご不明点はサポートまでお問い合わせください。`;
    const emailHtml = `<p>${storeName} 様</p><p>加盟店アカウントが承認されました。アプリ/管理画面から売上計上や各種機能をご利用いただけます。</p><p>ご不明点はサポートまでお問い合わせください。</p>`;

    const [emailResult, pushResult] = await Promise.all([
      sendEmailViaCollection(db, toEmail, emailSubject, emailText, emailHtml),
      sendPushToUser(db, merchantUid, '加盟店承認', '加盟店アカウントが承認されました。', { type: 'merchant_approved', merchantUid })
    ]);

    await logAudit(db, 'resendMerchantApprovedNotification', request.auth.uid, {
      merchantUid,
      emailQueued: !!emailResult?.queued,
      pushSent: (typeof pushResult?.sent === 'number') ? pushResult.sent : 0
    });

    return { result: 'success' };
  } catch (err) {
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- 管理者: 加盟店の手数料率(BPS)設定 API ---
// feeBps は 0〜10000 (100%=10000) の整数
exports.adminSetMerchantFee = onCall(async (request) => {
  try {
    if (!request.auth) throw new HttpsError('unauthenticated', '認証が必要です。再度ログインしてください。');
    requireAppCheckOrBypass(request);
    const db = admin.firestore();
    await checkAdmin(request.auth, db);

    const { merchantUid, feeBps } = request.data || {};
    if (!merchantUid || typeof merchantUid !== 'string') {
      throw new HttpsError('invalid-argument', 'merchantUid を指定してください。');
    }
    if (!Number.isInteger(feeBps) || feeBps < 0 || feeBps > 10000) {
      throw new HttpsError('invalid-argument', 'feeBps は 0〜10000 の整数で指定してください。');
    }

    const userRef = db.collection('users').doc(merchantUid);
    const snap = await userRef.get();
    if (!snap.exists) throw new HttpsError('not-found', '加盟店ユーザーが見つかりません。');
    if (snap.data().userType !== 'merchant') {
      throw new HttpsError('failed-precondition', '対象ユーザーは加盟店ではありません。');
    }

    await userRef.update({ feeBps });
    return { result: 'success', merchantUid, feeBps };
  } catch (err) {
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- 管理者: 加盟店のポイント付与率(BPS)設定 API ---
// pointsBps は 0〜10000 (100%=10000) の整数
exports.adminSetPointsRate = onCall(async (request) => {
  try {
    if (!request.auth) throw new HttpsError('unauthenticated', '認証が必要です。再度ログインしてください。');
    requireAppCheckOrBypass(request);
    const db = admin.firestore();
    await checkAdmin(request.auth, db);

    const { merchantUid, pointsBps } = request.data || {};
    if (!merchantUid || typeof merchantUid !== 'string') {
      throw new HttpsError('invalid-argument', 'merchantUid を指定してください。');
    }
    if (!Number.isInteger(pointsBps) || pointsBps < 0 || pointsBps > 10000) {
      throw new HttpsError('invalid-argument', 'pointsBps は 0〜10000 の整数で指定してください。');
    }

    const userRef = db.collection('users').doc(merchantUid);
    const snap = await userRef.get();
    if (!snap.exists) throw new HttpsError('not-found', '加盟店ユーザーが見つかりません。');
    if (snap.data().userType !== 'merchant') {
      throw new HttpsError('failed-precondition', '対象ユーザーは加盟店ではありません。');
    }

    await userRef.update({ pointsBps });
    return { result: 'success', merchantUid, pointsBps };
  } catch (err) {
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- 管理者: 未承認の加盟店一覧取得 API ---
// userType == 'merchant' かつ isVerified == false を返す。ページング対応。
exports.listPendingMerchants = onCall(async (request) => {
  try {
    if (!request.auth) throw new HttpsError('unauthenticated', '認証が必要です。再度ログインしてください。');
    requireAppCheckOrBypass(request);

    const db = admin.firestore();
    await checkAdmin(request.auth, db);

    const { limit = 50, cursorMs } = request.data || {};
    const lim = Math.min(Math.max(parseInt(limit, 10) || 50, 1), 100);

    let query = db.collection('users')
      .where('userType', '==', 'merchant')
      .where('isActive', '==', true)
      .where('isVerified', '==', false)
      .orderBy('createdAt', 'desc');

    if (cursorMs && Number.isFinite(cursorMs)) {
      const ts = admin.firestore.Timestamp.fromDate(new Date(cursorMs));
      query = query.startAfter(ts);
    }

    const snap = await query.limit(lim).get();
    const merchants = snap.docs.map(doc => {
      const d = doc.data() || {};
      return {
        uid: doc.id,
        userID: d.userID || null,
        storeName: d.storeName || null,
        email: d.email || null,
        phoneNumber: d.phoneNumber || null,
        createdAt: d.createdAt || null
      };
    });
    const nextCursor = merchants.length > 0 ? (merchants[merchants.length - 1].createdAt?.toMillis?.() || null) : null;

    return { merchants, nextCursor };
  } catch (err) {
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- 管理者: 加盟店承認 API ---
// 指定した merchantUid を承認（isVerified=true）にする。冪等。
exports.approveMerchant = onCall(async (request) => {
  try {
    if (!request.auth) throw new HttpsError('unauthenticated', '認証が必要です。再度ログインしてください。');
    requireAppCheckOrBypass(request);

    const db = admin.firestore();
    await checkAdmin(request.auth, db);

    const { merchantUid } = request.data || {};
    if (!merchantUid || typeof merchantUid !== 'string') {
      throw new HttpsError('invalid-argument', 'merchantUid を指定してください。');
    }

    const userRef = db.collection('users').doc(merchantUid);
    const snap = await userRef.get();
    if (!snap.exists) throw new HttpsError('not-found', '加盟店ユーザーが見つかりません。');

    const data = snap.data() || {};
    if (data.userType !== 'merchant') {
      throw new HttpsError('failed-precondition', '対象ユーザーは加盟店ではありません。');
    }
    if (data.isActive === false) {
      throw new HttpsError('failed-precondition', '対象ユーザーのアカウントが無効です。');
    }

    // 冪等: 既に承認済みなら成功として返す
    if (data.isVerified === true) {
      return { result: 'success', merchantUid, alreadyApproved: true };
    }

    await userRef.update({
      isVerified: true,
      verifiedAt: admin.firestore.FieldValue.serverTimestamp(),
      verifiedBy: request.auth.uid
    });

    // 承認通知（ベストエフォート）
    try {
      const approvedUserSnap = await userRef.get();
      const approvedUser = approvedUserSnap.data() || {};
      const toEmail = (typeof approvedUser.email === 'string' && approvedUser.email.includes('@')) ? approvedUser.email : null;
      const storeName = approvedUser.storeName || approvedUser.userID || '加盟店';

      const emailSubject = '【通知】加盟店アカウントが承認されました';
      const emailText = `${storeName} 様\n\n加盟店アカウントが承認されました。アプリ/管理画面から売上計上や各種機能をご利用いただけます。\n\nご不明点はサポートまでお問い合わせください。`;
      const emailHtml = `<p>${storeName} 様</p><p>加盟店アカウントが承認されました。アプリ/管理画面から売上計上や各種機能をご利用いただけます。</p><p>ご不明点はサポートまでお問い合わせください。</p>`;

      const [emailResult, pushResult] = await Promise.all([
        sendEmailViaCollection(db, toEmail, emailSubject, emailText, emailHtml),
        sendPushToUser(db, merchantUid, '加盟店承認', '加盟店アカウントが承認されました。', { type: 'merchant_approved', merchantUid })
      ]);

      // 監査ログに通知結果を付与
      await logAudit(db, 'approveMerchant.notify', request.auth.uid, {
        merchantUid,
        emailQueued: !!emailResult?.queued,
        pushSent: (typeof pushResult?.sent === 'number') ? pushResult.sent : 0
      });
    } catch (notifyErr) {
      // 通知失敗は致命的ではないため握りつぶすが、監査ログは残す
      try { await logAudit(db, 'approveMerchant.notify.error', request.auth.uid, { merchantUid, error: notifyErr?.message || String(notifyErr) }); } catch (_) {}
    }

    await logAudit(db, 'approveMerchant', request.auth.uid, { merchantUid });
    return { result: 'success', merchantUid, alreadyApproved: false };
  } catch (err) {
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- 売上計上（消費者→加盟店）API ---
exports.processPurchase = onCall(async (request) => {
  try {
    if (!request.auth) throw new HttpsError('unauthenticated', '認証が必要です。再度ログインしてください。');
    requireAppCheckOrBypass(request);

    const db = admin.firestore();
    const payerUid = request.auth.uid;
    const { merchantUid, merchantUserID, amount, note, requestId } = request.data || {};
    const cleanNote = sanitizeNote(note);

    // 冪等性レジャー
    const { ledgerRef, priorResponse } = await beginIdempotentLedger(db, requestId);
    if (priorResponse) return priorResponse;

    if (!Number.isInteger(amount) || amount <= 0) {
      throw new HttpsError('invalid-argument', '金額は正の整数で指定してください。');
    }

    // 加盟店の特定（uid 直接 or userID 経由）
    let mUid = merchantUid;
    if (!mUid) {
      if (!merchantUserID || typeof merchantUserID !== 'string') {
        throw new HttpsError('invalid-argument', 'merchantUid もしくは merchantUserID を指定してください。');
      }
      const snap = await db.collection('users')
        .where('userIDLower', '==', merchantUserID.toLowerCase())
        .where('userType', '==', 'merchant')
        .limit(1).get();
      if (snap.empty) throw new HttpsError('not-found', '加盟店が見つかりません。');
      mUid = snap.docs[0].id;
    }

    const payerRef = db.collection('users').doc(payerUid);
    const merchantRef = db.collection('users').doc(mUid);

    const payerTxnRef = payerRef.collection('transactions').doc();
    const merchantTxnRef = merchantRef.collection('transactions').doc();
    const groupId = payerTxnRef.id; // 取引グループID（購入ペア）
    const nowIso = toJSTISOString();

    let responsePayload = null;

    await db.runTransaction(async (txn) => {
      const [payerSnap, merchantSnap] = await Promise.all([txn.get(payerRef), txn.get(merchantRef)]);
      if (!payerSnap.exists) throw new HttpsError('not-found', '支払ユーザーが見つかりません。');
      if (!merchantSnap.exists) throw new HttpsError('not-found', '加盟店が見つかりません。');
      if (payerSnap.data().isActive === false) throw new HttpsError('failed-precondition', 'アカウントが無効です。');
      if (merchantSnap.data().isActive === false) throw new HttpsError('failed-precondition', '加盟店アカウントが無効です。');

      const payerBal = payerSnap.data().balance ?? 0;
      if (payerBal < amount) throw new HttpsError('failed-precondition', '残高が不足しています。');

      const feeBps = Number.isInteger(merchantSnap.data().feeBps) ? merchantSnap.data().feeBps : 0;
      const pointsBps = Number.isInteger(merchantSnap.data().pointsBps) ? merchantSnap.data().pointsBps : 0;
      const feeValue = Math.floor(amount * feeBps / 10000);
      const pointsValue = Math.floor(amount * pointsBps / 10000);
      const netToMerchant = amount - feeValue;

      const merchantBal = merchantSnap.data().balance ?? 0;
      if (merchantBal + netToMerchant > 100000) {
        throw new HttpsError('failed-precondition', '加盟店の残高上限（10万円）を超えるため入金できません。');
      }

      // 残高更新（原子的に加算/減算）
      txn.update(payerRef, { balance: admin.firestore.FieldValue.increment(-amount) });
      txn.update(merchantRef, { balance: admin.firestore.FieldValue.increment(netToMerchant) });
      if (pointsValue > 0) {
        txn.update(payerRef, { pointsBalance: admin.firestore.FieldValue.increment(pointsValue) });
      }

      // 取引履歴（支払側）
      txn.set(payerTxnRef, {
        transactionId: payerTxnRef.id,
        groupId,
        type: 'purchase',
        title: '支払い',
        subtitle: '加盟店支払い',
        amount: `-${amount}`,
        amountValue: -amount,
        feeValue: 0,
        netValue: -amount,
        pointsAwarded: pointsValue,
        date: nowIso,
        dateTS: admin.firestore.FieldValue.serverTimestamp(),
        note: cleanNote,
        counterpartyUserId: merchantSnap.data().userID || null,
        counterpartyNickname: null,
        counterpartyStoreName: merchantSnap.data().storeName || null,
        requestId: requestId || null,
        senderId: payerUid,
        merchantUid: mUid,
        isRefunded: false
      });

      // 取引履歴（加盟店側）
      txn.set(merchantTxnRef, {
        transactionId: merchantTxnRef.id,
        groupId,
        type: 'sale',
        title: '売上',
        subtitle: '顧客支払い',
        amount: `+${netToMerchant}`,
        amountValue: netToMerchant,
        feeValue,
        grossValue: amount,
        date: nowIso,
        dateTS: admin.firestore.FieldValue.serverTimestamp(),
        note: cleanNote,
        counterpartyUserId: payerSnap.data().userID || null,
        counterpartyNickname: payerSnap.data().nickname || null,
        counterpartyStoreName: null,
        requestId: requestId || null,
        senderId: payerUid,
        merchantUid: mUid,
        isRefunded: false
      });

      // 手数料記録（集計用途）
      const feeDoc = db.collection('fees').doc(groupId);
      txn.set(feeDoc, {
        groupId,
        merchantUid: mUid,
        payerUid,
        amount,
        feeBps,
        feeValue,
        createdAt: admin.firestore.FieldValue.serverTimestamp()
      });

      if (pointsValue > 0) {
        const pointsDoc = db.collection('points').doc(groupId);
        txn.set(pointsDoc, {
          groupId,
          payerUid,
          merchantUid: mUid,
          amount,
          pointsBps,
          pointsValue,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
          refunded: false
        });
      }

      responsePayload = { result: 'success', groupId, payerTransactionId: payerTxnRef.id, merchantTransactionId: merchantTxnRef.id, feeValue, netToMerchant, pointsAwarded: pointsValue };
    });

    if (ledgerRef) {
      await ledgerRef.set({
        requestId,
        processedAt: toJSTISOString(),
        status: 'done',
        result: 'success',
        response: responsePayload
      }, { merge: true });
    }
    await logAudit(db, 'processPurchase', request.auth.uid, { merchantUid: mUid, amount, feeValue, groupId: responsePayload.groupId });

    return responsePayload;
  } catch (err) {
    // ledger の失敗記録
    try {
      const db = admin.firestore();
      const { requestId } = request.data || {};
      if (requestId) {
        await db.collection('ledger').doc(requestId).set({
          requestId,
          processedAt: toJSTISOString(),
          status: 'failed',
          result: 'error',
          error: { message: err.message, code: err.code || 'unknown' }
        }, { merge: true });
      }
    } catch (_) {}

    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- 送金アダプタ API（クライアント互換: sendMoney）---
// クライアントの Function.sendMoney(senderId, recipientId, amount, note, requestId)
// を既存の processPurchase（消費者→加盟店）に合わせて実行するアダプタです。
exports.sendMoney = onCall(async (request) => {
  try {
    if (!request.auth) throw new HttpsError('unauthenticated', '認証が必要です。再度ログインしてください。');
    requireAppCheckOrBypass(request);

    const db = admin.firestore();
    const payerUid = request.auth.uid; // セキュリティ上、senderIdは無視
    const { recipientId, amount, note, requestId } = request.data || {};
    const cleanNote = sanitizeNote(note);

    if (!Number.isInteger(amount) || amount <= 0) {
      throw new HttpsError('invalid-argument', '金額は正の整数で指定してください。');
    }
    if (!recipientId || typeof recipientId !== 'string') {
      throw new HttpsError('invalid-argument', 'recipientId を指定してください。');
    }

    // recipientId は uid もしくは userID の可能性があるため、まず uid として直接解決し、なければ userIDLower で解決する
    let recipientUid = null;
    const directRef = db.collection('users').doc(recipientId);
    const directSnap = await directRef.get();
    if (directSnap.exists) {
      recipientUid = directRef.id;
    } else {
      const mSnap = await db.collection('users')
        .where('userIDLower', '==', recipientId.toLowerCase())
        .where('userType', '==', 'merchant')
        .limit(1).get();
      if (mSnap.empty) {
        throw new HttpsError('not-found', '送金先の加盟店が見つかりません。');
      }
      recipientUid = mSnap.docs[0].id;
    }

    const payerRef = db.collection('users').doc(payerUid);
    const merchantRef = db.collection('users').doc(recipientUid);

    const payerTxnRef = payerRef.collection('transactions').doc();
    const merchantTxnRef = merchantRef.collection('transactions').doc();
    const groupId = payerTxnRef.id; // 取引グループID
    const nowIso = toJSTISOString();

    let responsePayload = null;

    await db.runTransaction(async (txn) => {
      const [payerSnap, merchantSnap] = await Promise.all([txn.get(payerRef), txn.get(merchantRef)]);
      if (!payerSnap.exists) throw new HttpsError('not-found', '支払ユーザーが見つかりません。');
      if (!merchantSnap.exists) throw new HttpsError('not-found', '加盟店が見つかりません。');
      if (payerSnap.data().isActive === false) throw new HttpsError('failed-precondition', 'アカウントが無効です。');
      if (merchantSnap.data().isActive === false) throw new HttpsError('failed-precondition', '加盟店アカウントが無効です。');

      // 受取側が加盟店であることを確認
      if (merchantSnap.data().userType !== 'merchant') {
        throw new HttpsError('failed-precondition', '送金先は加盟店ユーザーである必要があります。');
      }

      const payerBal = payerSnap.data().balance ?? 0;
      if (payerBal < amount) throw new HttpsError('failed-precondition', '残高が不足しています。');

      const feeBps = Number.isInteger(merchantSnap.data().feeBps) ? merchantSnap.data().feeBps : 0;
      const pointsBps = Number.isInteger(merchantSnap.data().pointsBps) ? merchantSnap.data().pointsBps : 0;
      const feeValue = Math.floor(amount * feeBps / 10000);
      const pointsValue = Math.floor(amount * pointsBps / 10000);
      const netToMerchant = amount - feeValue;

      const merchantBal = merchantSnap.data().balance ?? 0;
      if (merchantBal + netToMerchant > 100000) {
        throw new HttpsError('failed-precondition', '加盟店の残高上限（10万円）を超えるため入金できません。');
      }

      // 残高更新（原子的に加算/減算）
      txn.update(payerRef, { balance: admin.firestore.FieldValue.increment(-amount) });
      txn.update(merchantRef, { balance: admin.firestore.FieldValue.increment(netToMerchant) });
      if (pointsValue > 0) {
        txn.update(payerRef, { pointsBalance: admin.firestore.FieldValue.increment(pointsValue) });
      }

      // 取引履歴（支払側）
      txn.set(payerTxnRef, {
        transactionId: payerTxnRef.id,
        groupId,
        type: 'purchase',
        title: '支払い',
        subtitle: '加盟店支払い',
        amount: `-${amount}`,
        amountValue: -amount,
        feeValue: 0,
        netValue: -amount,
        pointsAwarded: pointsValue,
        date: nowIso,
        dateTS: admin.firestore.FieldValue.serverTimestamp(),
        note: cleanNote,
        counterpartyUserId: merchantSnap.data().userID || null,
        counterpartyNickname: null,
        counterpartyStoreName: merchantSnap.data().storeName || null,
        requestId: requestId || null,
        senderId: payerUid,
        merchantUid: merchantRef.id,
        isRefunded: false
      });

      // 取引履歴（加盟店側）
      txn.set(merchantTxnRef, {
        transactionId: merchantTxnRef.id,
        groupId,
        type: 'sale',
        title: '売上',
        subtitle: '顧客支払い',
        amount: `+${netToMerchant}`,
        amountValue: netToMerchant,
        feeValue,
        grossValue: amount,
        date: nowIso,
        dateTS: admin.firestore.FieldValue.serverTimestamp(),
        note: cleanNote,
        counterpartyUserId: payerSnap.data().userID || null,
        counterpartyNickname: payerSnap.data().nickname || null,
        counterpartyStoreName: null,
        requestId: requestId || null,
        senderId: payerUid,
        merchantUid: merchantRef.id,
        isRefunded: false
      });

      // 手数料記録
      const feeDoc = db.collection('fees').doc(groupId);
      txn.set(feeDoc, {
        groupId,
        merchantUid: merchantRef.id,
        payerUid,
        amount,
        feeBps,
        feeValue,
        createdAt: admin.firestore.FieldValue.serverTimestamp()
      });

      if (pointsValue > 0) {
        const pointsDoc = db.collection('points').doc(groupId);
        txn.set(pointsDoc, {
          groupId,
          payerUid,
          merchantUid: merchantRef.id,
          amount,
          pointsBps,
          pointsValue,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
          refunded: false
        });
      }

      responsePayload = { result: 'success', groupId, payerTransactionId: payerTxnRef.id, merchantTransactionId: merchantTxnRef.id, feeValue, netToMerchant, pointsAwarded: pointsValue };
    });

    if (ledgerRef) {
      await ledgerRef.set({
        requestId,
        processedAt: toJSTISOString(),
        status: 'done',
        result: 'success',
        response: responsePayload
      }, { merge: true });
    }
    await logAudit(db, 'sendMoney', request.auth.uid, { recipientUid, amount, feeValue, groupId: responsePayload.groupId });

    // クライアント互換の戻り値
    return { transactionId: responsePayload.payerTransactionId, result: 'success' };
  } catch (err) {
    try {
      const db = admin.firestore();
      const { requestId } = request.data || {};
      if (requestId) {
        await db.collection('ledger').doc(requestId).set({
          requestId,
          processedAt: toJSTISOString(),
          status: 'failed',
          result: 'error',
          error: { message: err.message, code: err.code || 'unknown' }
        }, { merge: true });
      }
    } catch (_) {}

    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- 返金 API（管理者専用）---
// groupId（購入時のグループID）を指定して全額返金。手数料もロールバック。
exports.refundPurchase = onCall(async (request) => {
  try {
    if (!request.auth) throw new HttpsError('unauthenticated', '認証が必要です。再度ログインしてください。');
    requireAppCheckOrBypass(request);
    const db = admin.firestore();
    await checkAdmin(request.auth, db);

    const { groupId: inputGroupId, transactionId, requestId, note } = request.data || {};
    const cleanNote = sanitizeNote(note) || '返金';

    const { ledgerRef, priorResponse } = await beginIdempotentLedger(db, requestId);
    if (priorResponse) return priorResponse;

    // Allow either groupId or transactionId (server will resolve groupId from transactionId if needed)
    let groupId = (typeof inputGroupId === 'string' && inputGroupId.trim() !== '') ? inputGroupId : null;
    if (!groupId && typeof transactionId === 'string' && transactionId.trim() !== '') {
      try {
        const txSnap = await db.collectionGroup('transactions')
          .where('transactionId', '==', transactionId)
          .limit(1)
          .get();
        if (!txSnap.empty) {
          const txData = txSnap.docs[0].data() || {};
          if (typeof txData.groupId === 'string' && txData.groupId.trim() !== '') {
            groupId = txData.groupId;
          }
        }
      } catch (e) {
        // fall through to validation below
      }
    }

    if (!groupId || typeof groupId !== 'string') {
      throw new HttpsError('invalid-argument', 'groupId もしくは transactionId を指定してください。');
    }

    // 手数料レコードと加盟店側売上レコードを取得
    const feeDocRef = db.collection('fees').doc(groupId);
    const feeSnap = await feeDocRef.get();
    if (!feeSnap.exists) throw new HttpsError('not-found', '対象取引が見つかりません。');
    const { merchantUid, payerUid, amount, feeValue } = feeSnap.data();

    // Points ledger (optional)
    const pointsDocRef = db.collection('points').doc(groupId);
    const pointsSnap = await pointsDocRef.get();
    const pointsValue = pointsSnap.exists && Number.isInteger(pointsSnap.data().pointsValue) ? pointsSnap.data().pointsValue : 0;

    const payerRef = db.collection('users').doc(payerUid);
    const merchantRef = db.collection('users').doc(merchantUid);

    const payerTxnRef = payerRef.collection('transactions').doc();
    const merchantTxnRef = merchantRef.collection('transactions').doc();
    const nowIso = toJSTISOString();

    let responsePayload = null;

    await db.runTransaction(async (txn) => {
      const [payerSnap, merchantSnap] = await Promise.all([txn.get(payerRef), txn.get(merchantRef)]);
      if (!payerSnap.exists || !merchantSnap.exists) throw new HttpsError('not-found', 'ユーザーが見つかりません。');
      if (payerSnap.data().isActive === false || merchantSnap.data().isActive === false) {
        throw new HttpsError('failed-precondition', 'アカウントが無効です。');
      }

      // 既に返金済みかチェック（加盟店側で groupId が一致し isRefunded=false の sale を探す）
      const saleQuery = await merchantRef.collection('transactions')
        .where('groupId', '==', groupId)
        .where('type', '==', 'sale')
        .limit(1).get();
      if (saleQuery.empty) throw new HttpsError('failed-precondition', '元の売上が見つかりません。');
      const saleDoc = saleQuery.docs[0];
      if (saleDoc.data().isRefunded === true) throw new HttpsError('failed-precondition', '既に返金済みです。');

      const payerBal = payerSnap.data().balance ?? 0;
      const merchantBal = merchantSnap.data().balance ?? 0;

      const netToMerchant = amount - feeValue;
      if (merchantBal < netToMerchant) {
        throw new HttpsError('failed-precondition', '加盟店残高が不足しているため返金できません。');
      }
      if (payerBal + amount > 100000) {
        throw new HttpsError('failed-precondition', '返金後の残高が上限（10万円）を超えます。');
      }

      // 残高ロールバック（原子的に加算/減算）
      txn.update(payerRef, { balance: admin.firestore.FieldValue.increment(amount) });
      txn.update(merchantRef, { balance: admin.firestore.FieldValue.increment(-netToMerchant) });

      if (pointsValue > 0) {
        txn.update(payerRef, { pointsBalance: admin.firestore.FieldValue.increment(-pointsValue) });
        txn.set(pointsDocRef, { refunded: true, refundedAt: admin.firestore.FieldValue.serverTimestamp() }, { merge: true });
      }

      // 返金履歴（支払側）
      txn.set(payerTxnRef, {
        transactionId: payerTxnRef.id,
        groupId,
        type: 'refund',
        title: '返金',
        subtitle: '購入返金',
        amount: `+${amount}`,
        amountValue: amount,
        feeValue: 0,
        netValue: amount,
        pointsRefunded: pointsValue,
        date: nowIso,
        dateTS: admin.firestore.FieldValue.serverTimestamp(),
        note: cleanNote,
        counterpartyUserId: merchantSnap.data().userID || null,
        counterpartyNickname: null,
        counterpartyStoreName: merchantSnap.data().storeName || null,
        requestId: requestId || null,
        senderId: null,
        merchantUid,
        isRefunded: false
      });

      // 返金履歴（加盟店側）
      txn.set(merchantTxnRef, {
        transactionId: merchantTxnRef.id,
        groupId,
        type: 'refund',
        title: '返金',
        subtitle: '売上返金',
        amount: `-${netToMerchant}`,
        amountValue: -netToMerchant,
        feeValue: -feeValue,
        grossValue: -amount,
        date: nowIso,
        dateTS: admin.firestore.FieldValue.serverTimestamp(),
        note: cleanNote,
        counterpartyUserId: payerSnap.data().userID || null,
        counterpartyNickname: payerSnap.data().nickname || null,
        counterpartyStoreName: null,
        requestId: requestId || null,
        senderId: null,
        merchantUid,
        isRefunded: true
      });

      // 元の売上/支払にフラグ付与
      txn.update(merchantRef.collection('transactions').doc(saleDoc.id), { isRefunded: true, refundTransactionId: merchantTxnRef.id });
      const payQuery = await payerRef.collection('transactions')
        .where('groupId', '==', groupId)
        .where('type', '==', 'purchase')
        .limit(1).get();
      if (!payQuery.empty) {
        txn.update(payerRef.collection('transactions').doc(payQuery.docs[0].id), { isRefunded: true, refundTransactionId: payerTxnRef.id });
      }

      // 手数料集計のロールバック
      txn.update(feeDocRef, { refundedAt: admin.firestore.FieldValue.serverTimestamp(), refunded: true });

      responsePayload = { result: 'success', groupId, payerRefundTransactionId: payerTxnRef.id, merchantRefundTransactionId: merchantTxnRef.id };
    });

    if (ledgerRef) {
      await ledgerRef.set({
        requestId,
        processedAt: toJSTISOString(),
        status: 'done',
        result: 'success',
        response: responsePayload
      }, { merge: true });
    }
    await logAudit(db, 'refundPurchase', request.auth.uid, { groupId, amount, feeValue, payerRefundTransactionId: responsePayload.payerRefundTransactionId, merchantRefundTransactionId: responsePayload.merchantRefundTransactionId });

    return responsePayload;
  } catch (err) {
    try {
      const db = admin.firestore();
      const { requestId } = request.data || {};
      if (requestId) {
        await db.collection('ledger').doc(requestId).set({
          requestId,
          processedAt: toJSTISOString(),
          status: 'failed',
          result: 'error',
          error: { message: err.message, code: err.code || 'unknown' }
        }, { merge: true });
      }
    } catch (_) {}

    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- 退会API (論理削除: isActive=false, deleteAt=180日後) ---
exports.deleteAccount = onCall(async (request) => {
  try {
    // 認証チェック有効化
    if (!request.auth) throw new HttpsError("unauthenticated", "認証が必要です。再度ログインしてください。");

    requireAppCheckOrBypass(request);

    const db = admin.firestore();
    const uid = request.auth.uid; // nullチェック注意: 認証なしの場合undefined
    const userRef = db.collection("users").doc(uid);
    // 論理削除（isActive=false, deleteAt=180日後）
    const deleteAt = new Date(Date.now() + 180 * 24 * 60 * 60 * 1000); // 180日後
    await userRef.update({
      isActive: false,
      deleteAt: admin.firestore.Timestamp.fromDate(deleteAt)
    });
    return { result: "marked-for-delete", deleteAt, deleteAtIso: deleteAt.toISOString() };
  } catch (err) {
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- 累計残高集計API（全ユーザー合計） ---
exports.sumTotalBalance = onCall(async (request) => {
  try {
    // 認証＋Firestore userTypeで管理者権限チェック有効化
    if (!request.auth) throw new HttpsError("unauthenticated", "認証が必要です。再度ログインしてください。");

    requireAppCheckOrBypass(request);

    const db = admin.firestore();
    await checkAdmin(request.auth, db);

    const usersSnap = await db.collection("users").get();
    let sum = 0;
    usersSnap.docs.forEach(doc => {
      const bal = doc.data().balance;
      if (typeof bal === "number") sum += bal;
    });
    return { totalBalance: sum };
  } catch (err) {
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- 取引履歴取得API（ログインユーザーのみ） ---
exports.getTransactions = onCall(async (request) => {
  try {
    if (!request.auth) throw new HttpsError('unauthenticated', '認証が必要です。再度ログインしてください。');
    requireAppCheckOrBypass(request);

    const db = admin.firestore();
    const uid = request.auth.uid;
    const { limit = 50, cursorMs, type } = request.data || {};

    const lim = Math.min(Math.max(parseInt(limit, 10) || 50, 1), 100);

    let query = db.collection('users').doc(uid).collection('transactions').orderBy('dateTS', 'desc');
    if (type && typeof type === 'string') {
      query = query.where('type', '==', type);
    }
    if (cursorMs && Number.isFinite(cursorMs)) {
      const ts = admin.firestore.Timestamp.fromDate(new Date(cursorMs));
      query = query.startAfter(ts);
    }
    const snap = await query.limit(lim).get();
    const txns = snap.docs.map(doc => ({ id: doc.id, ...doc.data() }));
    const nextCursor = txns.length > 0 ? (txns[txns.length - 1].dateTS?.toMillis?.() || null) : null;

    return { transactions: txns, nextCursor };
  } catch (err) {
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- 自分のプロフィール取得（UI同期用） ---
exports.getMyProfile = onCall(async (request) => {
  try {
    if (!request.auth) throw new HttpsError('unauthenticated', '認証が必要です。再度ログインしてください。');
    requireAppCheckOrBypass(request);

    const db = admin.firestore();
    const uid = request.auth.uid;
    const userRef = db.collection('users').doc(uid);
    const snap = await userRef.get();
    if (!snap.exists) throw new HttpsError('not-found', 'ユーザーが見つかりません。');

    const data = snap.data() || {};
    // 必要最低限の安全なフィールドのみ返す（機微情報は含めない）
    const result = {
      uid: uid,
      userType: data.userType || null,
      isActive: data.isActive !== false,
      deleteAt: data.deleteAt || null,
      userID: data.userID || null,
      nickname: data.nickname || null,
      storeName: data.storeName || null,
      email: data.email || null,
      balance: typeof data.balance === 'number' ? data.balance : 0,
      feeBps: Number.isInteger(data.feeBps) ? data.feeBps : null,
      phoneNumber: data.phoneNumber || null,
      lastNameKanji: data.lastNameKanji || null,
      firstNameKanji: data.firstNameKanji || null,
      lastNameKana: data.lastNameKana || null,
      firstNameKana: data.firstNameKana || null,
      studentID: data.studentID || null,
      faculty: data.faculty || null,
      department: data.department || null,
      birthDate: data.birthDate || null,
      createdAt: data.createdAt || null,
      isVerified: data.isVerified === true,
      pointsBalance: Number.isFinite(data.pointsBalance) ? data.pointsBalance : 0,
      pointsBps: Number.isInteger(data.pointsBps) ? data.pointsBps : null,
    };
    return { profile: result };
  } catch (err) {
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});

// --- レジャー状態取得（リクエスト冪等性のUIポーリング用） ---
exports.getLedgerStatus = onCall(async (request) => {
  try {
    if (!request.auth) throw new HttpsError('unauthenticated', '認証が必要です。再度ログインしてください。');
    requireAppCheckOrBypass(request);

    const db = admin.firestore();
    const { requestId } = request.data || {};
    const uuidV4Regex = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
    if (!requestId || typeof requestId !== 'string' || !uuidV4Regex.test(requestId)) {
      throw new HttpsError('invalid-argument', '有効な requestId を指定してください。');
    }

    const doc = await db.collection('ledger').doc(requestId).get();
    if (!doc.exists) return { status: 'unknown' };
    const d = doc.data() || {};

    // 結果は最小限の情報を返す
    return {
      status: d.status || 'unknown',
      result: d.result || null,
      error: d.error || null,
      processedAt: d.processedAt || null,
      response: d.response || null
    };
  } catch (err) {
    if (err instanceof HttpsError) throw err;
    throw new HttpsError('internal', err.message || 'internal error', err);
  }
});






