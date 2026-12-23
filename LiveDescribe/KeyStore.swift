import Foundation
import Security

protocol KeyStore: AnyObject {
    func read() -> String?
    /// An empty key removes the stored one. Returns whether it worked.
    func save(_ key: String) -> Bool
}

/// Keeps the OpenRouter key in the iPhone's Keychain, on this device only.
final class KeychainKeyStore: KeyStore {
    private let account: String

    init(account: String = "openrouter-key") {
        self.account = account
    }

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.livedescribe.app",
         kSecAttrAccount as String: account]
    }

    func read() -> String? {
        var search = query
        search[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(search as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func save(_ key: String) -> Bool {
        let removed = SecItemDelete(query as CFDictionary)
        guard removed == errSecSuccess || removed == errSecItemNotFound else { return false }
        if key.isEmpty { return true }
        var item = query
        item[kSecValueData as String] = Data(key.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }
}
