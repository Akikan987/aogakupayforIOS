import Foundation
import FirebaseFunctions
import FirebaseFirestore

// 送金・チャージ・ユーザー・お気に入り等APIラッパの単一ファイル
// 例として数個のAPIのみサンプルで明示。必要に応じ今後拡張

struct Function {
    struct UserInfo {
        let uid: String
        let nickname: String?
        let storeName: String?
        let userID: String?
    }
    struct TransactionResult {
        let transactionId: String
        let result: String
        let note: String?
        let amount: Int?
    }
    struct FavoriteInfo {
        let userID: String
        let nickname: String
    }

    static func newRequestId() -> String { UUID().uuidString }

    static func sendMoney(senderId: String, recipientId: String, amount: Int, note: String?, requestId: String = newRequestId()) async throws -> TransactionResult {
        let functions = Functions.functions(region: "asia-northeast1")
        let params: [String: Any] = [
            "senderId": senderId,
            "recipientId": recipientId,
            "amount": amount,
            "note": (note != nil ? note! : NSNull()),
            "requestId": requestId
        ]
        let result = try await functions.httpsCallable("sendMoney").call(params)
        guard let data = result.data as? [String: Any], let transactionId = data["transactionId"] as? String, let resultStatus = data["result"] as? String else {
            throw NSError(domain: "Function.sendMoney", code: 1, userInfo: [NSLocalizedDescriptionKey: "送金結果の解析に失敗"])
        }
        let note = data["note"] as? String
        return TransactionResult(transactionId: transactionId, result: resultStatus, note: note, amount: amount)
    }

    static func redeemPrepaidCode(code: String) async throws -> TransactionResult {
        let functions = Functions.functions(region: "asia-northeast1")
        let result = try await functions.httpsCallable("redeemPrepaidCode").call(["code": code, "requestId": newRequestId()])
        guard let data = result.data as? [String: Any], let transactionId = data["transactionId"] as? String, let status = data["result"] as? String else {
            throw NSError(domain: "Function.redeemPrepaidCode", code: 1, userInfo: [NSLocalizedDescriptionKey: "プリペイドチャージ結果の解析に失敗"])
        }
        let amount = data["amount"] as? Int
        return TransactionResult(transactionId: transactionId, result: status, note: "プリペイドコード利用", amount: amount)
    }

    static func adminCharge(targetUid: String, amount: Int, note: String?) async throws -> TransactionResult {
        let functions = Functions.functions(region: "asia-northeast1")
        let params: [String: Any] = [
            "targetUid": targetUid,
            "amount": amount,
            "note": (note != nil ? note! : NSNull()),
            "requestId": newRequestId()
        ]
        let result = try await functions.httpsCallable("adminCharge").call(params)
        guard let data = result.data as? [String: Any], let transactionId = data["transactionId"] as? String, let resultStatus = data["result"] as? String else {
            throw NSError(domain: "Function.adminCharge", code: 1, userInfo: [NSLocalizedDescriptionKey: "チャージ結果の解析に失敗"])
        }
        return TransactionResult(transactionId: transactionId, result: resultStatus, note: note, amount: amount)
    }

    static func processPurchase(merchantUid: String, amount: Int, note: String?, requestId: String = newRequestId()) async throws -> TransactionResult {
        let functions = Functions.functions(region: "asia-northeast1")
        let params: [String: Any] = [
            "merchantUid": merchantUid,
            "amount": amount,
            "note": (note != nil ? note! : NSNull()),
            "requestId": requestId
        ]
        let result = try await functions.httpsCallable("processPurchase").call(params)
        guard let data = result.data as? [String: Any],
              let payerTransactionId = data["payerTransactionId"] as? String,
              let status = data["result"] as? String else {
            throw NSError(domain: "Function.processPurchase", code: 1, userInfo: [NSLocalizedDescriptionKey: "支払い結果の解析に失敗"])
        }
        return TransactionResult(transactionId: payerTransactionId, result: status, note: note, amount: amount)
    }

    static func findUser(userID: String) async throws -> UserInfo {
        let functions = Functions.functions(region: "asia-northeast1")
        let result = try await functions.httpsCallable("findUser").call(["userID": userID])
        guard let dict = result.data as? [String: Any], let uid = dict["uid"] as? String else {
            throw NSError(domain: "Function.findUser", code: 1, userInfo: [NSLocalizedDescriptionKey: "ユーザー検索失敗"])
        }
        let nickname = dict["nickname"] as? String
        let storeName = dict["storeName"] as? String
        let userID = dict["userID"] as? String
        return UserInfo(uid: uid, nickname: nickname, storeName: storeName, userID: userID)
    }

    static func getBalance(uid: String) async throws -> Double {
        let db = Firestore.firestore()
        let doc = try await db.collection("users").document(uid).getDocument()
        if let bal = doc.data()?["balance"] as? Int {
            return Double(bal)
        }
        if let balDouble = doc.data()?["balance"] as? Double {
            return balDouble
        }
        return 0.0
    }

    // お気に入り取得
    static func getFavorites(for uid: String) async throws -> [FavoriteInfo] {
        let db = Firestore.firestore()
        let snap = try await db.collection("users").document(uid).collection("favorites").getDocuments()
        return snap.documents.compactMap { doc in
            let data = doc.data()
            guard let userID = data["userID"] as? String else { return nil }
            let nickname = data["nickname"] as? String ?? ""
            return FavoriteInfo(userID: userID, nickname: nickname)
        }
    }

    // お気に入り追加
    static func addFavorite(myUID: String, targetUID: String, nickname: String?) async throws {
        let db = Firestore.firestore()
        let data: [String: Any] = ["userID": targetUID, "nickname": (nickname != nil ? nickname! : NSNull())]
        try await db.collection("users").document(myUID).collection("favorites").document(targetUID).setData(data)
    }
    // お気に入り削除
    static func removeFavorite(myUID: String, targetUID: String) async throws {
        let db = Firestore.firestore()
        try await db.collection("users").document(myUID).collection("favorites").document(targetUID).delete()
    }

    // Firestoreからusersコレクションのドキュメント(uid)を取得しAppUserインスタンスを返す。存在しない場合はnil。
    static func fetchUser(uid: String) async throws -> AppUser? {
        let db = Firestore.firestore()
        let docSnapshot = try await db.collection("users").document(uid).getDocument()
        guard let data = docSnapshot.data() else {
            return nil
        }
        return AppUser(firestoreData: data, documentID: docSnapshot.documentID)
    }

    // users/uid/transactionsサブコレクションから最新limit件を取得しAppTransaction型配列として返す
    static func fetchTransactions(for uid: String, limit: Int = 20) async throws -> [AppTransaction] {
        _ = uid
        let functions = Functions.functions(region: "asia-northeast1")
        let result = try await functions.httpsCallable("getTransactions").call(["limit": limit])
        guard let data = result.data as? [String: Any], let transactions = data["transactions"] as? [[String: Any]] else {
            throw NSError(domain: "Function.fetchTransactions", code: 1, userInfo: [NSLocalizedDescriptionKey: "トランザクション結果の解析に失敗"])
        }
        return transactions.compactMap { item in
            guard let id = item["id"] as? String else { return nil }
            return AppTransaction(firestoreData: item, documentID: id)
        }
    }

    // 受け取りタイトル("受け取り")限定のフィルタで返す
    static func fetchReceivedTransactions(for uid: String, limit: Int = 20) async throws -> [AppTransaction] {
        _ = uid
        let functions = Functions.functions(region: "asia-northeast1")
        let result = try await functions.httpsCallable("getTransactions").call(["limit": limit])
        guard let data = result.data as? [String: Any], let transactions = data["transactions"] as? [[String: Any]] else {
            throw NSError(domain: "Function.fetchReceivedTransactions", code: 1, userInfo: [NSLocalizedDescriptionKey: "受け取りトランザクション結果の解析に失敗"])
        }
        return transactions.compactMap { item in
            guard let id = item["id"] as? String else { return nil }
            return AppTransaction(firestoreData: item, documentID: id)
        }.filter { tx in
            tx.title == "受け取り"
        }
    }

    static func fetchMerchantSales(for uid: String, limit: Int = 20) async throws -> [AppTransaction] {
        _ = uid
        let functions = Functions.functions(region: "asia-northeast1")
        let params: [String: Any] = [
            "limit": limit,
            "type": "sale"
        ]
        let result = try await functions.httpsCallable("getTransactions").call(params)
        guard let data = result.data as? [String: Any], let transactions = data["transactions"] as? [[String: Any]] else {
            throw NSError(domain: "Function.fetchMerchantSales", code: 1, userInfo: [NSLocalizedDescriptionKey: "販売トランザクション結果の解析に失敗"])
        }
        return transactions.compactMap { item in
            guard let id = item["id"] as? String else { return nil }
            return AppTransaction(firestoreData: item, documentID: id)
        }
    }
    
    static func refundPurchase(groupId: String, note: String?, requestId: String = newRequestId()) async throws -> Bool {
        let functions = Functions.functions(region: "asia-northeast1")
        let params: [String: Any] = [
            "groupId": groupId,
            "note": (note != nil ? note! : NSNull()),
            "requestId": requestId
        ]
        _ = try await functions.httpsCallable("refundPurchase").call(params)
        return true
    }
}
