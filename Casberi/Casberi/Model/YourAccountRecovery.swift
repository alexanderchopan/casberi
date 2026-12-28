import CryptoKit
import Foundation
import LocalAuthentication
import Security

/// **YOUR ACCOUNT'S RECOVERY KEY: a P-256 key in iCloud
/// Keychain**, so every device signed in to the person's Apple ID holds it
/// and a new iPhone takes the account back with no phrase. It is the
/// account's second owner, at threshold 1 with no delay, through its own
/// Safe passkey signer (`SafeWebAuthnSignerFactory`'s proxy for the key). It
/// never signs a payment: its one job is to move the account to a new
/// device key (`YourAccountChain.recover`).
///
/// A synchronizable item cannot live in the Secure Enclave or carry a
/// biometric access control (both are device-only), so it is
/// `AfterFirstUnlock` in iCloud Keychain (end-to-end encrypted), in the app
/// id's shared group so the Mac reads what the iPhone wrote, and the app asks
/// for the device owner before it signs — Face ID or Touch ID wherever one
/// is set up, the passcode only on a phone with neither (`OwnerCheck`). The item is keyed by the account's address, and carries key 0's
/// public half, so a phone that holds nothing else knows which account it
/// recovers. Measured in `tools/safe-account-spike` on an iPhone (2026-10-19).
enum YourAccountRecovery {
    private static let service = "com.casberi.app.account.recovery"

    struct Stored: Codable {
        /// The private scalar, 32 bytes.
        let key: Data
        /// Key 0's `x ‖ y`, hex: the key the address comes from.
        let origin: String
    }

    private static func query(_ account: String?) -> [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrSynchronizable as String: true,
        ]
        if let account { q[kSecAttrAccount as String] = account.lowercased() }
        return q
    }

    /// The accounts whose recovery key this device holds — the iCloud
    /// Keychain's word, read without a prompt.
    static func accounts() -> [(address: String, origin: String)] {
        var q = query(nil)
        q[kSecReturnAttributes as String] = true
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitAll
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let rows = out as? [[String: Any]] else { return [] }
        return rows.compactMap { row in
            guard let account = row[kSecAttrAccount as String] as? String, ENS.isHexAddress(account),
                  let data = row[kSecValueData as String] as? Data,
                  let stored = try? JSONDecoder().decode(Stored.self, from: data) else { return nil }
            return (EIP55.checksum(account), stored.origin)
        }
    }

    private static func load(_ account: String) -> Stored? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(Stored.self, from: data)
    }

    static func exists(for account: String) -> Bool { load(account) != nil }

    /// The recovery key's public half, when this device holds it.
    static func publicKey(for account: String) -> (x: [UInt8], y: [UInt8])? {
        guard let stored = load(account),
              let key = try? P256.Signing.PrivateKey(rawRepresentation: stored.key) else { return nil }
        let xy = [UInt8](key.publicKey.rawRepresentation)
        return (Array(xy[0..<32]), Array(xy[32..<64]))
    }

    enum Failure: Error, Equatable { case keychainRefused(OSStatus), noOrigin, refused }

    /// Make the account's recovery key, once; the same key thereafter.
    @discardableResult
    static func make(for account: String) throws -> (x: [UInt8], y: [UInt8]) {
        if let existing = publicKey(for: account) { return existing }
        guard let origin = YourAccountKey.originHex else { throw Failure.noOrigin }
        let fresh = P256.Signing.PrivateKey()
        let data = try JSONEncoder().encode(Stored(key: fresh.rawRepresentation, origin: origin))
        var add = query(account)
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        add[kSecAttrAccessGroup as String] = TokenVault.sharedAccessGroup
        let status = TokenVault.addNamingGroup(add)
        guard status == errSecSuccess else { throw Failure.keychainRefused(status) }
        let xy = [UInt8](fresh.publicKey.rawRepresentation)
        return (Array(xy[0..<32]), Array(xy[32..<64]))
    }

    /// Sign 32 pre-hashed bytes with the recovery key, after the device owner
    /// says yes: `r ‖ s`, `s` low. A context already answered (one Face ID
    /// for a walk of networks) answers again without asking.
    static func sign(_ digest: [UInt8], for account: String, reason: String,
                     context given: LAContext? = nil) async throws -> (r: [UInt8], s: [UInt8]) {
        let context = given ?? LAContext()
        guard await OwnerCheck.ask(context, reason: reason), let stored = load(account) else {
            if let words = OwnerCheck.waitWords { throw YourAccountChain.Failure(message: words) }
            throw Failure.refused
        }
        let key = try P256.Signing.PrivateKey(rawRepresentation: stored.key)
        let raw = [UInt8](try key.signature(for: RecoveryDigest(Data(digest))).rawRepresentation)
        return (Array(raw[0..<32]), SafeWebAuthn.lowS(Array(raw[32..<64])))
    }
}

// MARK: - The same-phone wait (security review 2026-12-18)

extension YourAccountRecovery {
    static let sameDeviceWait: TimeInterval = 48 * 60 * 60

    /// When a recovery onto a phone that already held the account opens, or
    /// nil once it has: 48 hours after it was first asked here, by the
    /// network's time (`MoneyWait`). The first ask is kept in this phone's
    /// Keychain, device-only, so neither deleting the app nor Delete access
    /// restarts it. Throws when no block's time could be read: nothing moves.
    /// An ask more than a week old is no ask: the window is for the move
    /// that follows it, never a door left open for a later one.
    static func sameDeviceOpens() async throws -> Date? {
        guard let clock = await YourAccountChain.latestBlockTime() else {
            throw YourAccountChain.Failure(message: String(localized: "Ethereum did not answer, so nothing moved. Try again."))
        }
        switch MoneyWait.step(started: MoneyWait.start(OwnerMarks.get(OwnerMarks.recoveryAsked)), clock: clock,
                              wait: sameDeviceWait, lapses: 7 * 24 * 60 * 60) {
        case .starts(let until):
            OwnerMarks.set(MoneyWait.raw(clock), for: OwnerMarks.recoveryAsked)
            return until
        case .holds(let until): return until
        case .over: return nil
        }
    }
}

// MARK: - The monthly check

extension YourAccountRecovery {
    typealias Check = YourAccountRecoveryCheck

    /// When the key was made: the Keychain item's own creation date.
    static func madeOn(_ account: String) -> Date? {
        var q = query(account)
        q[kSecReturnAttributes as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let attrs = out as? [String: Any] else { return nil }
        return attrs[kSecAttrCreationDate as String] as? Date
    }

    private static func lastGoodKey(_ account: String) -> String { "yourAccount.recoveryCheck." + account.lowercased() }

    /// The day of the last check that found the key working.
    static func lastGood(_ account: String) -> Date? {
        guard let data = UserDefaults.standard.data(forKey: lastGoodKey(account)),
              let text = String(data: data, encoding: .utf8), let t = TimeInterval(text) else { return nil }
        return Date(timeIntervalSince1970: t)
    }

    /// Due for a check: a key on this device, and a month since the last good one.
    static func checkDue(_ account: String, now: Date = .now) -> Bool {
        guard exists(for: account) else { return false }
        return Check.due(lastGood: lastGood(account), made: madeOn(account), now: now)
    }

    /// **THE CHECK.** No fee and nothing sent: the device owner unlocks the
    /// key, it signs 32 random bytes, the signature is verified here against
    /// the key's public half, and every network is asked whether the account
    /// still lists the key's signer as an owner (read through Tor, as the
    /// account's other reads). nil when the person cancelled Face ID: nothing
    /// was learned, and nothing is said.
    static func check(_ account: String, reason: String) async -> Check.Result? {
        var result = Check.Result(keyPresent: false, signed: false, networks: [], at: .now)
        guard let pub = publicKey(for: account) else { return result }
        result.keyPresent = true
        var challenge = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, 32, &challenge) == errSecSuccess else { return result }
        let signature: (r: [UInt8], s: [UInt8])
        do {
            signature = try await sign(challenge, for: account, reason: reason)
        } catch {
            return nil
        }
        if let key = try? P256.Signing.PublicKey(rawRepresentation: Data(pub.x + pub.y)),
           let ecdsa = try? P256.Signing.ECDSASignature(rawRepresentation: Data(signature.r + signature.s)) {
            result.signed = key.isValidSignature(ecdsa, for: RecoveryDigest(Data(challenge)))
        }
        guard result.signed else { return result }
        let signer = try? await YourAccountChain.recoverySigner(x: pub.x, y: pub.y)
        let nets = YourAccountOp.networks.filter { !$0.isTest }
        var standing: [Int: Check.Standing] = [:]
        await withTaskGroup(of: (Int, Check.Standing).self) { group in
            for net in nets {
                group.addTask {
                    guard let signer, let state = try? await YourAccountChain.recoveryState(net, account, signer: signer) else {
                        return (net.chainId, .unread)
                    }
                    switch state {
                    case .added: return (net.chainId, .owner)
                    case .notThere: return (net.chainId, .notOnYet)
                    case .missing: return (net.chainId, .notOwner)
                    }
                }
            }
            for await (id, s) in group { standing[id] = s }
        }
        result.networks = nets.map { Check.Network(name: $0.name, chainId: $0.chainId, standing: standing[$0.chainId] ?? .unread) }
        if result.works {
            DefaultsWrite.set(Data(String(result.at.timeIntervalSince1970).utf8), forKey: lastGoodKey(account))
        }
        return result
    }
}

/// 32 already-hashed bytes, signed as they are.
private struct RecoveryDigest: Digest {
    let bytes: Data
    init(_ bytes: Data) { self.bytes = bytes }
    static var byteCount: Int { 32 }
    func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R { try bytes.withUnsafeBytes(body) }
    func makeIterator() -> Array<UInt8>.Iterator { [UInt8](bytes).makeIterator() }
    var description: String { "RecoveryDigest" }
    static func == (a: RecoveryDigest, b: RecoveryDigest) -> Bool { a.bytes == b.bytes }
    func hash(into hasher: inout Hasher) { hasher.combine(bytes) }
}
