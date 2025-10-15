import Foundation
import FirebaseFirestore

/// お気に入りの受取人情報を表す構造体
public struct FavoriteRecipient {
    /// ユーザーID
    public let userID: String
    /// ニックネーム
    public let nickname: String
}

/// お気に入り受取人のリポジトリ
public final class FavoritesRepository {
    
    /// 初期化
    public init() {}
    
    /// 指定したユーザーIDのお気に入り受取人をFirestoreから非同期で取得する
    /// - Parameter uid: ユーザーID
    /// - Throws: Firestoreの読み込みエラー
    /// - Returns: お気に入り受取人の配列
    public func fetchFavorites(for uid: String) async throws -> [FavoriteRecipient] {
        let firestore = Firestore.firestore()
        let favoritesCollection = firestore.collection("users").document(uid).collection("favorites")
        
        let snapshot = try await favoritesCollection.getDocuments()
        
        var favorites: [FavoriteRecipient] = []
        
        for document in snapshot.documents {
            let data = document.data()
            guard let userID = data["userID"] as? String else {
                continue
            }
            let nickname = data["nickname"] as? String ?? ""
            let favorite = FavoriteRecipient(userID: userID, nickname: nickname)
            favorites.append(favorite)
        }
        
        return favorites
    }
}
