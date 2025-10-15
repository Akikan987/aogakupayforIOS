import Foundation

/// ユーザー種別
/// - consumer: 一般利用者
/// - merchant: 店舗
public enum UserType: String, Codable, Equatable {
    case consumer
    case merchant
    case admin
    case owner
}
