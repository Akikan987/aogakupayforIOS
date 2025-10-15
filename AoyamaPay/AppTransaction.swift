import Foundation
import SwiftUI

/// Firestoreトランザクション（transactionsサブコレクション）用アプリ内型
/// すべてのトランザクションは senderId を主キーのひとつとして必ず保持する（Cloud Functions/Firestore仕様に準拠）
public struct AppTransaction: Identifiable, Codable {
    /// FirestoreドキュメントID（= transactionId）。
    public let id: String
    /// 取引タイプ（例: "送金", "受け取り", "チャージ", "支払い" 等）
    public let title: String
    /// サブタイトル（相手のニックネームや店舗名など）
    public let subtitle: String
    /// 金額文字列（必ず+/-付き、例: "+1000", "-500"）。金額演算用途には別途Doubleへの変換推奨
    public let amount: String
    /// 取引日時（ISO8601文字列/JST）
    public let date: String
    /// 任意メモ
    public let note: String?
    /// 相手ユーザー（uid、検索用）
    public let counterpartyUserId: String?
    /// 相手ニックネーム
    public let counterpartyNickname: String?
    /// 相手店舗名
    public let counterpartyStoreName: String?
    /// 送金リクエストID等（任意）
    public let requestId: String?
    /// 送金元ユーザーuid（必須。Cloud Functions/Firestoreルールとの整合性）
    public let senderId: String
    /// 返金フラグ（将来用途）
    public let isRefunded: Bool?

    /// Firestoreデータ→AppTransactionへの変換
    public init?(firestoreData: [String: Any], documentID: String) {
        guard let title = firestoreData["title"] as? String,
              let subtitle = firestoreData["subtitle"] as? String,
              let amount = firestoreData["amount"] as? String,
              let date = firestoreData["date"] as? String,
              let senderId = firestoreData["senderId"] as? String, // senderId必須化
              !senderId.isEmpty else {
            return nil // senderId無い取引は弾く
        }
        self.id = documentID
        self.title = title
        self.subtitle = subtitle
        self.amount = amount
        self.date = date
        self.note = firestoreData["note"] as? String
        self.counterpartyUserId = firestoreData["counterpartyUserId"] as? String
        self.counterpartyNickname = firestoreData["counterpartyNickname"] as? String
        self.counterpartyStoreName = firestoreData["counterpartyStoreName"] as? String
        self.requestId = firestoreData["requestId"] as? String
        self.senderId = senderId
        self.isRefunded = firestoreData["isRefunded"] as? Bool
    }

    public init(
        id: String,
        title: String,
        subtitle: String,
        amount: String,
        date: String,
        note: String? = nil,
        counterpartyUserId: String? = nil,
        counterpartyNickname: String? = nil,
        counterpartyStoreName: String? = nil,
        requestId: String? = nil,
        senderId: String,
        isRefunded: Bool? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.amount = amount
        self.date = date
        self.note = note
        self.counterpartyUserId = counterpartyUserId
        self.counterpartyNickname = counterpartyNickname
        self.counterpartyStoreName = counterpartyStoreName
        self.requestId = requestId
        self.senderId = senderId
        self.isRefunded = isRefunded
    }
}

// --- 表示用ユーティリティは必要に応じてここに追記可能 ---
