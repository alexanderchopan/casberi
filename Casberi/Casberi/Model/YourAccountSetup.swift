import Foundation

/// **THE KEYS CHOSEN AT CREATE (user: "with the first send").**
/// A new account holds nothing, so nothing chosen at Create can be put on
/// chain then: the recovery key is made at once (iCloud Keychain, free), and
/// the Signer and whether it is required are kept here and ride the first operation
/// on each network (`YourAccountChain.setupCalls`), the one Face ID that
/// opens the account there. A network already open is Security's.
enum YourAccountSetup {
    struct Choice: Codable, Equatable, Sendable {
        var recovery = false
        var signer: String?
        /// A spend limit an older build kept: read only, so it still
        /// counts as requiring the co-signer. The limit itself is deleted.
        var limitDollars: Int?
        /// Every send and swap needs the co-signer.
        var requiresCoSigner: Bool?

        var required: Bool { signer != nil && (requiresCoSigner == true || (limitDollars ?? 0) > 0) }
    }

    private static func key(_ account: String) -> String { "yourAccount.setup." + account.lowercased() }

    static func choice(for account: String) -> Choice? {
        UserDefaults.standard.data(forKey: key(account)).flatMap { try? JSONDecoder().decode(Choice.self, from: $0) }
    }

    static func save(_ choice: Choice, for account: String) {
        if let data = try? JSONEncoder().encode(choice) { UserDefaults.standard.set(data, forKey: key(account)) }
    }
}

/// **YOUR ACCOUNT'S FIGURES FOR SECURITY'S BOX.** Read off
/// this phone: the round-ups from their setting, and the Signers as the LAST
/// READING `MoveSecurity` made of the networks' owners (a
/// figure the chain gave once stands until it answers again), so the box
/// never waits on a chain and never shows a zero it did not read.
struct YourAccountFacts: Equatable {
    /// Distinct Signers across the networks, as last read.
    var signers: Int
    /// Dollars each send rounds up to; nil when off.
    var roundUpStep: Int?
    var roundUpSymbol: String?

    static let signersKey = "yourAccount.signers"

    static var current: YourAccountFacts? {
        if YourAccountDemo.isOn { return YourAccountDemo.facts }
        guard YourAccountKey.address != nil else { return nil }
        let setting = RoundUps.setting
        return YourAccountFacts(signers: signerCount(stored: UserDefaults.standard.integer(forKey: signersKey)),
                                roundUpStep: setting.on ? setting.step : nil,
                                roundUpSymbol: setting.on ? setting.target.symbol : nil)
    }

    /// The Signers as last read, or the one chosen at Create when no network
    /// has it yet: the Signer row names it, so the box counts it (user: "i
    /// have signer set up but shows i don't").
    static func signerCount(stored: Int) -> Int {
        guard stored == 0, let address = YourAccountKey.address,
              YourAccountSetup.choice(for: address)?.signer != nil else { return stored }
        return 1
    }

    /// Stamped by `MoveSecurity` after every read of the networks.
    static func noteSigners(_ count: Int) {
        UserDefaults.standard.set(count, forKey: signersKey)
    }

    static let coSignersKey = "yourAccount.coSigners"

    /// The co-signer keys themselves, stamped beside the count:
    /// Permissions names each one without asking a network.
    static func noteCoSigners(_ owners: [String]) {
        var seen = Set<String>()
        UserDefaults.standard.set(owners.filter { seen.insert($0.lowercased()).inserted }, forKey: coSignersKey)
    }

    /// The co-signer keys as last read, or the one chosen at Create while no
    /// network has it yet (`signerCount`'s rule); the demo's in the demo.
    static var coSigners: [String] {
        if YourAccountDemo.isOn { return [YourAccountDemo.signer] }
        guard let address = YourAccountKey.address else { return [] }
        #if DEBUG && targetEnvironment(simulator)
        if Thread.isMainThread, let test = MainActor.assumeIsolated({ TestCoSigner.address }) { return [test] }
        #endif
        let stored = UserDefaults.standard.stringArray(forKey: coSignersKey) ?? []
        if !stored.isEmpty { return stored }
        return YourAccountSetup.choice(for: address)?.signer.map { [$0] } ?? []
    }
}
