const admin = require("firebase-admin");
const { onCall, HttpsError } = require("firebase-functions/v2/https");

admin.initializeApp();

// 1. findUser Cloud Functionの追加
exports.findUser = onCall(async (request) => {
  const db = admin.firestore();
  const { userID } = request.data || {};
  if (!userID || typeof userID !== "string") {
    throw new HttpsError("invalid-argument", "userID is required.");
  }
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Authentication required.");
  }
  const snapshot = await db.collection("users").where("userID", "==", userID).limit(1).get();
  if (snapshot.empty) {
    throw new HttpsError("not-found", "User not found.");
  }
  const doc = snapshot.docs[0];
  const dataResult = doc.data();
  return {
    uid: doc.id,
    nickname: dataResult.nickname || null,
    storeName: dataResult.storeName || null,
    email: dataResult.email || null // 必要なら返却
  };
});

// 2. 管理者チャージFunction雛形
typeof exports.adminCharge === 'undefined' && (exports.adminCharge = onCall(async (request) => {
  // 認証・権限チェックコードを適宜追加
  // 例: if (!request.auth.token.admin) { ... }
  // 残高加算・履歴追加処理をここに
  throw new HttpsError("unimplemented", "管理者チャージは未実装です");
}));

// 3. プリペイドチャージFunction雛形
typeof exports.redeemPrepaidCode === 'undefined' && (exports.redeemPrepaidCode = onCall(async (request) => {
  // 認証・チャージコード検証・残高加算・履歴追加処理をここに
  throw new HttpsError("unimplemented", "プリペイドチャージは未実装です");
}));
