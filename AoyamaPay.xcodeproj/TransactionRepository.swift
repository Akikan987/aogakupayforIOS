import Foundation
import FirebaseFirestore
import FirebaseFunctions

// AppTransactionモデル（簡易）
struct AppTransaction: Identifiable, Codable {
    var id: String { transactionId }
    let transactionId: String
    let title: String
    let subtitle: String
    let amount: String
    let date: String // ISO8601 string
    let note: String?
    let counterpartyUserId: String?
    let counterpartyNickname: String?
    let counterpartyStoreName: String?
    let requestId: String?
    let senderId: String?
    // 必要に応じてフィールド追加
}

struct TransactionRepository {
    // Firestoreから取引履歴を取得（最大limit件）
    func fetchTransactions(for uid: String, limit: Int = 20) async throws -> [AppTransaction] {
        let snap = try await Firestore.firestore().collection("users").document(uid).collection("transactions").order(by: "date", descending: true).limit(to: limit).getDocuments()
        return snap.documents.compactMap { doc in
            let data = doc.data()
            return AppTransaction(
                transactionId: doc.documentID,
                title: data["title"] as? String ?? "",
                subtitle: data["subtitle"] as? String ?? "",
                amount: data["amount"] as? String ?? "",
                date: data["date"] as? String ?? "",
                note: data["note"] as? String,
                counterpartyUserId: data["counterpartyUserId"] as? String,
                counterpartyNickname: data["counterpartyNickname"] as? String,
                counterpartyStoreName: data["counterpartyStoreName"] as? String,
                requestId: data["requestId"] as? String,
                senderId: data["senderId"] as? String
            )
        }
    }
    // 送金などのCloud Functionsラッパー（必要であれば追加）

    /// Cloud Functionによる送金処理
    func sendMoney(senderId: String, recipientId: String, amount: Int, note: String? = nil, requestId: String) async throws -> String? {
        let functions = Functions.functions(region: "asia-northeast1")
        var payload: [String: Any] = [
            "senderId": senderId,
            "recipientId": recipientId,
            "amount": amount,
            "requestId": requestId
        ]
        if let note = note, !note.isEmpty {
            payload["note"] = note
        }
        let result = try await functions.httpsCallable("sendMoney").call(payload)
        if let dict = result.data as? [String: Any], let transactionId = dict["transactionId"] as? String {
            return transactionId
        }
        return nil
    }

    /// 管理者チャージ
    func adminCharge(targetUid: String, amount: Int, note: String? = nil) async throws -> String? {
        let functions = Functions.functions(region: "asia-northeast1")
        var payload: [String: Any] = ["targetUid": targetUid, "amount": amount]
        if let note = note, !note.isEmpty { payload["note"] = note }
        let result = try await functions.httpsCallable("adminCharge").call(payload)
        if let dict = result.data as? [String: Any], let transactionId = dict["transactionId"] as? String {
            return transactionId
        }
        return nil
    }

    /// プリペイドチャージ
    func redeemPrepaidCode(code: String) async throws -> (transactionId: String, amount: Int)? {
        let functions = Functions.functions(region: "asia-northeast1")
        let payload: [String: Any] = ["code": code]
        let result = try await functions.httpsCallable("redeemPrepaidCode").call(payload)
        if let dict = result.data as? [String: Any],
           let transactionId = dict["transactionId"] as? String,
           let amount = dict["amount"] as? Int {
            return (transactionId, amount)
        }
        return nil
    }
}
