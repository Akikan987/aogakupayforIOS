import Foundation
import FirebaseFunctions

public enum FunctionsClientError: Error, LocalizedError {
    case callableError(code: FunctionsErrorCode, message: String, details: Any?)
    case invalidResponse
    case decodingFailed

    public var errorDescription: String? {
        switch self {
        case let .callableError(code, message, _):
            return "Functions error (\(code.rawValue)): \(message)"
        case .invalidResponse:
            return "無効なレスポンスです。"
        case .decodingFailed:
            return "レスポンスの解析に失敗しました。"
        }
    }
}

public struct FunctionsClient {
    public static let shared = FunctionsClient()
    private let functions: Functions

    public init(functions: Functions = Functions.functions()) {
        self.functions = functions
    }

    @available(iOS 15.0, macOS 12.0, tvOS 15.0, watchOS 8.0, *)
    public func call<T: Decodable>(_ name: String, payload: [String: Any]) async throws -> T {
        let callable = functions.httpsCallable(name)
        let result: HTTPSCallableResult = try await withCheckedThrowingContinuation { continuation in
            callable.call(payload) { result, error in
                if let error = error as NSError? {
                    if let codeNumber = error.userInfo[FunctionsErrorCodeKey] as? NSNumber,
                       let code = FunctionsErrorCode(rawValue: codeNumber.intValue) {
                        let message = error.localizedDescription
                        let details = error.userInfo[FunctionsErrorDetailsKey]
                        continuation.resume(throwing: FunctionsClientError.callableError(code: code, message: message, details: details))
                        return
                    }
                    continuation.resume(throwing: error)
                    return
                }
                guard let result = result else {
                    continuation.resume(throwing: FunctionsClientError.invalidResponse)
                    return
                }
                continuation.resume(returning: result)
            }
        }

        // Try to decode the result data into the requested type
        let data = result.data
        // If T is a primitive wrapper (e.g., Int, String) and data matches, attempt direct cast via JSON encoding
        if let value = data as? T {
            return value
        }
        // Otherwise, serialize to JSON and decode
        if JSONSerialization.isValidJSONObject(data) {
            let jsonData = try JSONSerialization.data(withJSONObject: data, options: [])
            let decoder = JSONDecoder()
            return try decoder.decode(T.self, from: jsonData)
        }
        // If data is a String that might contain JSON
        if let string = data as? String, let jsonData = string.data(using: .utf8) {
            let decoder = JSONDecoder()
            if let decoded = try? decoder.decode(T.self, from: jsonData) {
                return decoded
            }
        }
        throw FunctionsClientError.decodingFailed
    }
}
