import Foundation
import FirebaseAuth
import FirebaseFirestore
import FirebaseFunctions

// appUserモデル（簡易）
struct AppUser: Identifiable, Codable {
    var id: String { uid }
    let uid: String
    let userID: String
    let email: String
    let userType: UserType?
    let isActive: Bool
    let balance: Int
    let nickname: String?
    let storeName: String?
    // 追加フィールドは必要に応じて拡張
}

enum UserType: String, Codable {
    case consumer
    case merchant
    case admin
    case owner
}

struct UserRepository {
    // Firestoreからユーザー情報を取得
    func fetchUser(uid: String) async throws -> AppUser? {
        let doc = try await Firestore.firestore().collection("users").document(uid).getDocument()
        guard let data = doc.data() else { return nil }
        let user = AppUser(
            uid: uid,
            userID: data["userID"] as? String ?? "",
            email: data["email"] as? String ?? "",
            userType: (data["userType"] as? String).flatMap { UserType(rawValue: $0) },
            isActive: data["isActive"] as? Bool ?? false,
            balance: data["balance"] as? Int ?? 0,
            nickname: data["nickname"] as? String,
            storeName: data["storeName"] as? String
        )
        return user
    }
    
    // Cloud Functionでユーザー検索
    func fetchUID(forUserID userID: String) async throws -> String? {
        let functions = Functions.functions(region: "asia-northeast1")
        let result = try await functions.httpsCallable("findUser").call(["userID": userID])
        if let dict = result.data as? [String: Any], let uid = dict["uid"] as? String {
            return uid
        }
        return nil
    }
}
