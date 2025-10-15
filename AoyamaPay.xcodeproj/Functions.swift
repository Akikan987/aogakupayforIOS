import Foundation
import FirebaseFunctions

public final class Cloud {
    public static let shared = Cloud()
    private let region = "asia-northeast1"
    private let functions: FirebaseFunctions.Functions

    private init() {
        self.functions = FirebaseFunctions.Functions.functions(region: region)
    }

    // MARK: - Models
    public struct FindUserResponse {
        public let uid: String
        public let nickname: String?
        public let storeName: String?
        public let userID: String?
    }

    public struct SendMoneyResponse {
        public let transactionId: String
        public let result: String
        public let note: String?
    }

    public struct RedeemResponse {
        public let transactionId: String
        public let result: String
        public let amount: Int?
    }

    // MARK: - Public APIs
    @discardableResult
    public func findUser(userID: String) async throws -> FindUserResponse {
        let result = try await functions.httpsCallable("findUser").call(["userID": userID])
        guard let dict = result.data as? [String: Any],
              let uid = dict["uid"] as? String else {
            throw makeClientError("無効なレスポンスです。")
        }
        let nickname = dict["nickname"] as? String
        let storeName = dict["storeName"] as? String
        let userID = dict["userID"] as? String
        return FindUserResponse(uid: uid, nickname: nickname, storeName: storeName, userID: userID)
    }

    @discardableResult
    public func sendMoney(senderId: String, recipientId: String, amount: Int, note: String?, requestId: String) async throws -> SendMoneyResponse {
        var payload: [String: Any] = [
            "senderId": senderId,
            "recipientId": recipientId,
            "amount": amount,
            "requestId": requestId
        ]
        if let note, !note.isEmpty { payload["note"] = note }
        let result = try await functions.httpsCallable("sendMoney").call(payload)
        guard let dict = result.data as? [String: Any],
              let transactionId = dict["transactionId"] as? String,
              let res = dict["result"] as? String else {
            throw makeClientError("無効なレスポンスです。")
        }
        let note = dict["note"] as? String
        return SendMoneyResponse(transactionId: transactionId, result: res, note: note)
    }

    @discardableResult
    public func redeemPrepaidCode(code: String) async throws -> RedeemResponse {
        let result = try await functions.httpsCallable("redeemPrepaidCode").call(["code": code])
        guard let dict = result.data as? [String: Any],
              let transactionId = dict["transactionId"] as? String,
              let res = dict["result"] as? String else {
            throw makeClientError("無効なレスポンスです。")
        }
        let amount = dict["amount"] as? Int
        return RedeemResponse(transactionId: transactionId, result: res, amount: amount)
    }

    // MARK: - Registration
    @discardableResult
    public func registerUser(userType: String, profile: [String: Any]) async throws -> Void {
        _ = try await functions.httpsCallable("registerUser").call([
            "userType": userType,
            "profile": profile
        ])
    }

    // MARK: - Error Mapping
    private func makeClientError(_ message: String) -> NSError {
        NSError(domain: "FunctionsClientError", code: -1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
