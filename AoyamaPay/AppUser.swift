// AppUser.swift
import Foundation

public enum AccountType: String, Codable, CaseIterable, Identifiable {
    case consumer, merchant, admin
    public var id: String { rawValue }
}

public struct AppUser: Identifiable, Codable, Equatable {
    public let id: String
    public let userID: String
    public let email: String
    public let nickname: String
    public let lastNameKanji: String?
    public let firstNameKanji: String?
    public let lastNameKana: String?
    public let firstNameKana: String?
    public let birthDate: Date?
    public let studentID: String?
    public let phoneNumber: String?
    public let createdAt: Date?
    public let balance: Double
    public let appLockEnabled: Bool?
    public let deleteAt: Date?
    public let isActive: Bool
    public let accountType: AccountType // アカウント種別（consumer/merchant/admin）
}
