import Foundation
import Observation

@MainActor
@Observable
public final class SendMoneyViewModel {
    // Inputs
    public var recipientUserID: String = ""
    public var amountString: String = ""
    public var note: String = ""

    // Outputs / State
    public private(set) var isFinding: Bool = false
    public private(set) var isSending: Bool = false
    public private(set) var errorMessage: String? = nil
    public private(set) var successTransactionId: String? = nil

    // Resolved recipient
    public private(set) var recipientUid: String? = nil
    public private(set) var recipientDisplayName: String? = nil

    private let paymentService: PaymentService

    public init(paymentService: PaymentService = PaymentService()) {
        self.paymentService = paymentService
    }

    // MARK: - Validation
    public func validateInputs() -> Bool {
        errorMessage = nil
        // userID: 4文字以上の半角英数字
        let uidOK = recipientUserID.range(of: "^[A-Za-z0-9]{4,}$", options: .regularExpression) != nil
        guard uidOK else {
            errorMessage = "ユーザーIDは英数字4文字以上で入力してください。"
            return false
        }
        // amount: 整数 > 0 かつ 50,000 以下
        guard let amount = Int(amountString), amount > 0 else {
            errorMessage = "有効な金額を入力してください。"
            return false
        }
        guard amount <= 50_000 else {
            errorMessage = "1回の送金上限（¥50,000）を超えています。"
            return false
        }
        // note: 140文字以内
        if !note.isEmpty && note.count > 140 {
            errorMessage = "メモは140文字以内で入力してください。"
            return false
        }
        return true
    }

    // MARK: - Find recipient by userID
    public func findRecipient() async {
        guard validateInputs() else { return }
        isFinding = true
        errorMessage = nil
        do {
            let result = try await paymentService.findUser(byUserID: recipientUserID)
            self.recipientUid = result.uid
            self.recipientDisplayName = result.nickname ?? result.storeName ?? result.userID ?? result.uid
        } catch {
            self.recipientUid = nil
            self.recipientDisplayName = nil
            self.errorMessage = ErrorMapper.userMessage(from: error)
        }
        isFinding = false
    }

    // MARK: - Send money
    public func send() async {
        // 前提: recipientUidが解決済み
        guard validateInputs() else { return }
        guard let recipientUid else {
            errorMessage = "送金先の特定に失敗しました。もう一度お試しください。"
            return
        }
        guard let amount = Int(amountString) else {
            errorMessage = "有効な金額を入力してください。"
            return
        }
        isSending = true
        errorMessage = nil
        successTransactionId = nil
        let requestId = UUID().uuidString // v4（ハイフン付き）
        do {
            let result = try await paymentService.sendMoney(to: recipientUid, amount: amount, note: note.isEmpty ? nil : note, requestId: requestId)
            self.successTransactionId = result.transactionId
        } catch {
            self.errorMessage = ErrorMapper.userMessage(from: error)
        }
        isSending = false
    }
}
