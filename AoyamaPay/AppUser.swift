import Foundation
import FirebaseFirestore

/// アプリ内ユーザーデータ（Firestore usersコレクション準拠）
/// - 主キーはFirestoreのdocumentIDであり、フィールド名はuidで統一
/// - userIDは検索用や任意の表示IDとして区別し主IDではない
struct AppUser: Identifiable, Codable, Equatable {
    let uid: String             // Firestore document ID (UID) - 主IDとして必ず保持
    let userID: String          // 任意のユーザーID（表示用・検索用で主IDではない）
    let email: String           // メールアドレス
    let userType: UserType      // ユーザー種別
    let isActive: Bool          // アクティブ/退会済みフラグ
    let balance: Double         // 残高（Double型）
    let nickname: String?       // ニックネーム（consumer用）
    let storeName: String?      // 店舗名（merchant用）
    let birthDate: Date?        // 生年月日（任意追加。Firestore Timestamp → Date変換の例示）
    let createdAt: Date?        // アカウント作成日（Firestore Timestamp → Date）
    let phoneNumber: String?    // 電話番号
    let appLockEnabled: Bool?   // アプリロック利用有無
    let deleteAt: Date?         // 退会予定日時（Firestore Timestamp → Date）
    let isVerified: Bool?       // 追加：認証済みフラグ

    // Identifiableプロトコル用
    var id: String { uid }

    enum CodingKeys: String, CodingKey {
        case uid
        case userID
        case email
        case userType
        case isActive
        case balance
        case nickname
        case storeName
        case birthDate
        case createdAt
        case phoneNumber
        case appLockEnabled
        case deleteAt
        case isVerified
    }
    
    /// Firestoreデータ → AppUser変換イニシャライザ
    /// - documentID: FirestoreのドキュメントID。uidとして利用し必ず保持
    /// - firestoreData: Firestoreドキュメントの辞書データ
    init?(firestoreData: [String: Any], documentID: String) {
        // Firestore側にuidフィールドがある場合はそちらを使い、なければdocumentIDをuidとする
        let uidFromData = firestoreData["uid"] as? String
        self.uid = uidFromData ?? documentID

        // userIDは必須（検索用/任意IDとして）
        guard let userID = firestoreData["userID"] as? String else {
            return nil
        }
        self.userID = userID

        guard let email = firestoreData["email"] as? String,
              let userTypeRaw = firestoreData["userType"] as? String,
              let userType = UserType(rawValue: userTypeRaw),
              let isActive = firestoreData["isActive"] as? Bool else {
            return nil
        }
        self.email = email
        self.userType = userType
        self.isActive = isActive

        // balance can be stored as Double or Int in Firestore; accept both
        if let balD = firestoreData["balance"] as? Double {
            self.balance = balD
        } else if let balI = firestoreData["balance"] as? Int {
            self.balance = Double(balI)
        } else {
            self.balance = 0
        }

        self.nickname = firestoreData["nickname"] as? String
        self.storeName = firestoreData["storeName"] as? String

        // birthDate例（Firestore Timestamp → Date変換。存在しない場合はnil）
        if let ts = firestoreData["birthDate"] as? Timestamp {
            self.birthDate = ts.dateValue()
        } else {
            self.birthDate = nil
        }

        // createdAt（Firestore Timestamp → Date）
        if let ts = firestoreData["createdAt"] as? Timestamp {
            self.createdAt = ts.dateValue()
        } else {
            self.createdAt = nil
        }

        self.phoneNumber = firestoreData["phoneNumber"] as? String
        self.appLockEnabled = firestoreData["appLockEnabled"] as? Bool

        // deleteAt（Firestore Timestamp → Date）
        if let ts = firestoreData["deleteAt"] as? Timestamp {
            self.deleteAt = ts.dateValue()
        } else {
            self.deleteAt = nil
        }
        
        self.isVerified = firestoreData["isVerified"] as? Bool ?? false
    }
    
    // MARK: - Codable conformance
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.uid = try container.decode(String.self, forKey: .uid)
        self.userID = try container.decode(String.self, forKey: .userID)
        self.email = try container.decode(String.self, forKey: .email)
        
        let userTypeRaw = try container.decode(String.self, forKey: .userType)
        guard let userType = UserType(rawValue: userTypeRaw) else {
            throw DecodingError.dataCorruptedError(forKey: .userType,
                                                   in: container,
                                                   debugDescription: "Invalid userType value: \(userTypeRaw)")
        }
        self.userType = userType
        
        self.isActive = try container.decode(Bool.self, forKey: .isActive)
        self.balance = try container.decode(Double.self, forKey: .balance)
        self.nickname = try container.decodeIfPresent(String.self, forKey: .nickname)
        self.storeName = try container.decodeIfPresent(String.self, forKey: .storeName)
        self.birthDate = try container.decodeIfPresent(Date.self, forKey: .birthDate)
        self.createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt)
        self.phoneNumber = try container.decodeIfPresent(String.self, forKey: .phoneNumber)
        self.appLockEnabled = try container.decodeIfPresent(Bool.self, forKey: .appLockEnabled)
        self.deleteAt = try container.decodeIfPresent(Date.self, forKey: .deleteAt)
        self.isVerified = try container.decodeIfPresent(Bool.self, forKey: .isVerified)
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(uid, forKey: .uid)
        try container.encode(userID, forKey: .userID)
        try container.encode(email, forKey: .email)
        try container.encode(userType.rawValue, forKey: .userType)
        try container.encode(isActive, forKey: .isActive)
        try container.encode(balance, forKey: .balance)
        try container.encodeIfPresent(nickname, forKey: .nickname)
        try container.encodeIfPresent(storeName, forKey: .storeName)
        try container.encodeIfPresent(birthDate, forKey: .birthDate)
        try container.encodeIfPresent(createdAt, forKey: .createdAt)
        try container.encodeIfPresent(phoneNumber, forKey: .phoneNumber)
        try container.encodeIfPresent(appLockEnabled, forKey: .appLockEnabled)
        try container.encodeIfPresent(deleteAt, forKey: .deleteAt)
        try container.encodeIfPresent(isVerified, forKey: .isVerified)
    }
    
    static func == (lhs: AppUser, rhs: AppUser) -> Bool {
        return lhs.uid == rhs.uid &&
               lhs.userID == rhs.userID &&
               lhs.email == rhs.email &&
               lhs.userType == rhs.userType &&
               lhs.isActive == rhs.isActive &&
               lhs.balance == rhs.balance &&
               lhs.nickname == rhs.nickname &&
               lhs.storeName == rhs.storeName &&
               lhs.birthDate == rhs.birthDate &&
               lhs.createdAt == rhs.createdAt &&
               lhs.phoneNumber == rhs.phoneNumber &&
               lhs.appLockEnabled == rhs.appLockEnabled &&
               lhs.deleteAt == rhs.deleteAt &&
               lhs.isVerified == rhs.isVerified
    }
}
