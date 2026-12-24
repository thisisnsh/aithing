import Foundation
import Security

/// Secrets for providers. Kept on this iPhone only: never synced or backed up to
/// another device (PS-06).
enum Keychain {
    struct Failure: Error, LocalizedError {
        let status: OSStatus
        var errorDescription: String? { "The Keychain couldn’t save this (\(status))." }
    }

    private static func query(_ account: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "com.thisisnsh.aithing.providers", kSecAttrAccount: account]
    }

    static func read(_ account: String) -> Data? {
        var item: CFTypeRef?
        let query = query(account).merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { a, _ in a }
        return SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess ? item as? Data : nil
    }

    static func write(_ data: Data?, _ account: String) throws {
        let status = SecItemDelete(query(account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure(status: status) }
        guard let data else { return }
        let added = SecItemAdd(query(account).merging([
            kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]) { a, _ in a } as CFDictionary, nil)
        guard added == errSecSuccess else { throw Failure(status: added) }
    }

    static func eraseAll() {
        SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: "com.thisisnsh.aithing.providers"] as CFDictionary)
    }
}
