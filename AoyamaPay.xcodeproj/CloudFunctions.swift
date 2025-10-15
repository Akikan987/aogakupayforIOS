//
//  CloudFunctions.swift
//
//  Centralizes Firebase Functions calls and fixes region mismatches.
//

import Foundation
import FirebaseFunctions

enum CloudFunctionName: String {
    case registerUser = "registerUser"
    case sendMoney = "sendMoney"
    case adminCharge = "adminCharge"
    case redeemPrepaidCode = "redeemPrepaidCode"
    case findUser = "findUser"
    case getTransactions = "getTransactions"
}

struct CloudFunctions {
    static let shared = CloudFunctions()
    private let functions = Functions.functions(region: "asia-northeast1")
    
    private func makeCallable(_ name: CloudFunctionName) -> HTTPSCallable {
        return functions.httpsCallable(name.rawValue)
    }
    
    private func payload(_ dict: [String: Any?]) -> [String: Any] {
        var result = [String: Any]()
        for (key, value) in dict {
            if let v = value {
                result[key] = v
            } else {
                result[key] = NSNull()
            }
        }
        return result
    }
    
    @discardableResult
    func call(_ name: CloudFunctionName, data: [String: Any]) async throws -> Any {
        let result = try await makeCallable(name).call(data)
        return result.data
    }
    
    @discardableResult
    func registerUser(userType: String, profile: [String: Any?]) async throws -> Any {
        let data = payload([
            "userType": userType,
            "profile": profile
        ])
        return try await call(.registerUser, data: data)
    }
    
    @discardableResult
    func sendMoney(senderId: String, recipientId: String, amount: Int, note: String?, requestId: String) async throws -> Any {
        let data = payload([
            "senderId": senderId,
            "recipientId": recipientId,
            "amount": amount,
            "note": note,
            "requestId": requestId
        ])
        return try await call(.sendMoney, data: data)
    }
    
    @discardableResult
    func adminCharge(targetUid: String, amount: Int, note: String?) async throws -> Any {
        let data = payload([
            "targetUid": targetUid,
            "amount": amount,
            "note": note
        ])
        return try await call(.adminCharge, data: data)
    }
    
    @discardableResult
    func redeemPrepaidCode(code: String) async throws -> Any {
        let data = payload([
            "code": code
        ])
        return try await call(.redeemPrepaidCode, data: data)
    }
    
    @discardableResult
    func findUser(userID: String) async throws -> Any {
        let data = payload([
            "userID": userID
        ])
        return try await call(.findUser, data: data)
    }
    
    @discardableResult
    func getTransactions() async throws -> Any {
        return try await call(.getTransactions, data: [:])
    }
}
