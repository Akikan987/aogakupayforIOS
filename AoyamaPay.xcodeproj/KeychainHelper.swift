import Foundation
import Security

struct KeychainHelper {
    static let pinCodeKey = "appLockPassword"

    // 保存
    static func setPinCode(_ pin: String) {
        guard let data = pin.data(using: .utf8) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: pinCodeKey,
            kSecValueData as String: data
        ]
        SecItemDelete(query as CFDictionary) // 既存を消して上書き
        SecItemAdd(query as CFDictionary, nil)
    }

    // 取得
    static func getPinCode() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: pinCodeKey,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var dataTypeRef: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &dataTypeRef)
        if status == errSecSuccess,
           let data = dataTypeRef as? Data,
           let pin = String(data: data, encoding: .utf8) {
            return pin
        }
        return nil
    }

    // 削除
    static func clearPinCode() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: pinCodeKey
        ]
        SecItemDelete(query as CFDictionary)
    }
}
