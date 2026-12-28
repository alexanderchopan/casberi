import Foundation
import Security

/// What the two 48-hour waits remember: whose face this phone knew, and when
/// a change was first seen (`OwnerCheck`, `YourAccountRecovery`).
///
/// **They stand apart from the keys.** Delete access empties the vault in one
/// sweep (`TokenVault.deleteAll`), and these are not access: with them gone
/// the next face would be taken for the first one. So they have a service of
/// their own that the sweep does not name, and `adopt` carries over the ones
/// an earlier build kept in the vault before it is emptied.
///
/// Device-only and never synced: whose face this phone knew says nothing
/// about another phone.
enum OwnerMarks {
    private static let service = "com.casberi.app.ownermarks"

    /// The set of faces this phone knows, as its hash.
    static let faces = "ownerCheck.biometry.hash"
    /// When a different set was first seen; "" when none stands.
    static let facesChanged = "ownerCheck.biometry.changedAt"
    /// When a recovery onto this same phone was first asked.
    static let recoveryAsked = "yourAccount.recovery.sameDeviceAsked"

    static func get(_ key: String) -> String? {
        if let kept = read(key) { return kept }
        // Kept in the vault by an earlier build: moved here once.
        guard let earlier = TokenVault.get(key) else { return nil }
        if set(earlier, for: key) { TokenVault.delete(key) }
        return earlier
    }

    /// Carries every mark out of the vault, before it is emptied.
    static func adopt() {
        for key in [faces, facesChanged, recoveryAsked] { _ = get(key) }
    }

    @discardableResult
    static func set(_ value: String, for key: String) -> Bool {
        let data = Data(value.utf8)
        let updated = SecItemUpdate(locate(key) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        guard updated == errSecItemNotFound else { return updated == errSecSuccess }
        var add = locate(key)
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    private static func read(_ key: String) -> String? {
        var query = locate(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func locate(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: key,
         kSecAttrSynchronizable as String: false]
    }
}
