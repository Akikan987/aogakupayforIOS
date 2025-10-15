import Foundation
import FirebaseFunctions
import FirebaseAuth

public enum PaymentServiceError: Error, LocalizedError {
    case unauthenticated
    case invalidResponse
    case backend(code: String, message: String)

    public var errorDescription: String? {
        switch self {
        case .unauthenticated:
            return "認証が必要です。再度ログインしてください。"
        case .invalidResponse:
            return "無効なレスポンスです。時間をおいて再度お試しください。"
        case .backend(_, let message):
            return message
        }
    }
}

public final class PaymentService {
    private let functions: Functions

    public init(region: String = "asia-northeast1") {
        self.functions = Functions.functions(region: region)
    }

    private func ensureAuth() throws -> String {
        guard let uid = Auth.auth().currentUser?.uid else { throw PaymentServiceError.unauthenticated }
        return uid
    }

    // MARK: - Send Money
    public struct SendMoneyResult: Codable {
        public let transactionId: String
        public let result: String
        public let note: String?
    }

    public func sendMoney(to recipientUid: String, amount: Int, note: String?, requestId: String) async throws -> SendMoneyResult {
        let senderUid = try ensureAuth()
        let payload: [String: Any] = [
            "senderId": senderUid,
            "recipientId": recipientUid,
            "amount": amount,
            "note": note as Any,
            "requestId": requestId
        ]
        do {
            let res = try await functions.httpsCallable("sendMoney").call(payload)
            guard let dict = res.data as? [String: Any],
                  let transactionId = dict["transactionId"] as? String,
                  let result = dict["result"] as? String else {
                throw PaymentServiceError.invalidResponse
            }
            return SendMoneyResult(transactionId: transactionId, result: result, note: dict["note"] as? String)
        } catch {
            throw map(error)
        }
    }

    // MARK: - Find User by userID
    public struct FindUserResult: Codable {
        public let uid: String
        public let nickname: String?
        public let storeName: String?
        public let userID: String?
    }

    public func findUser(byUserID userID: String) async throws -> FindUserResult {
        do {
            let res = try await functions.httpsCallable("findUser").call(["userID": userID])
            guard let dict = res.data as? [String: Any],
                  let uid = dict["uid"] as? String else { throw PaymentServiceError.invalidResponse }
            return FindUserResult(
                uid: uid,
                nickname: dict["nickname"] as? String,
                storeName: dict["storeName"] as? String,
                userID: dict["userID"] as? String
            )
        } catch {
            throw map(error)
        }
    }

    // MARK: - Redeem Prepaid Code
    public struct RedeemResult: Codable {
        public let transactionId: String
        public let result: String
        public let amount: Int
    }

    public func redeemPrepaid(code: String) async throws -> RedeemResult {
        _ = try ensureAuth()
        do {
            let res = try await functions.httpsCallable("redeemPrepaidCode").call(["code": code])
            guard let dict = res.data as? [String: Any],
                  let transactionId = dict["transactionId"] as? String,
                  let result = dict["result"] as? String,
                  let amount = dict["amount"] as? Int else { throw PaymentServiceError.invalidResponse }
            return RedeemResult(transactionId: transactionId, result: result, amount: amount)
        } catch {
            throw map(error)
        }
    }

    // MARK: - Get Transactions
    public func getTransactions() async throws -> [[String: Any]] {
        _ = try ensureAuth()
        do {
            let res = try await functions.httpsCallable("getTransactions").call([:])
            guard let dict = res.data as? [String: Any],
                  let txns = dict["transactions"] as? [[String: Any]] else { throw PaymentServiceError.invalidResponse }
            return txns
        } catch {
            throw map(error)
        }
    }

    // MARK: - Error mapping
    private func map(_ error: Error) -> Error {
        let ns = error as NSError
        if ns.domain == FunctionsErrorDomain {
            let code = FunctionsErrorCode(rawValue: ns.code)
            let details = ns.userInfo[FunctionsErrorDetailsKey] as? [String: Any]
            let backendCode = details?["code"] as? String ?? String(ns.code)
            let message = ns.localizedDescription
            return PaymentServiceError.backend(code: backendCode, message: message)
        }
        return error
    }
}
