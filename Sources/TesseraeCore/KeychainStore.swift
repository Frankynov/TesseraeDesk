import Foundation
import Security

public enum KeychainStore {
    private static let service = "com.franky.tesseraedesk"

    public enum SecretKind: String {
        case password = "password"
        case mcpToken = "mcp_token"
    }

    private static func accountKey(serverURL: String, kind: SecretKind) -> String {
        let norm = ConnectionSettings.normalize(serverURL).lowercased()
        return "\(norm)::\(kind.rawValue)"
    }

    @discardableResult
    public static func save(_ secret: String, serverURL: String, kind: SecretKind) -> OSStatus {
        let account = accountKey(serverURL: serverURL, kind: kind)
        let data = Data(secret.utf8)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        SecItemDelete(query as CFDictionary)
        guard !secret.isEmpty else { return errSecSuccess }

        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        return SecItemAdd(add as CFDictionary, nil)
    }

    public static func load(serverURL: String, kind: SecretKind) -> String? {
        let account = accountKey(serverURL: serverURL, kind: kind)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    public static func delete(serverURL: String, kind: SecretKind) -> OSStatus {
        let account = accountKey(serverURL: serverURL, kind: kind)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        return SecItemDelete(query as CFDictionary)
    }
}
