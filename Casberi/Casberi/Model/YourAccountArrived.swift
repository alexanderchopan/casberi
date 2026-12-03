import Foundation
import Observation

/// **THE OLD ACCOUNT, WHEN ITS KEY ARRIVES LATE (prd §2042).** On a new
/// iPhone, Casberi makes an account at the first open when iCloud Keychain
/// holds none (`YourAccountFirstOpen`). A Keychain still syncing holds none
/// yet, so a person with an account woke on a new, empty one, and nothing
/// offered theirs again: Move offers it only where there is no account.
///
/// So while the account here is empty, every foreground looks for another in
/// iCloud Keychain that its recovery key can bring here, and Needs you says
/// so. Taking it is Move's own page (`MoveScreen.before`); keeping this one
/// is remembered, and the other is not offered again.
@MainActor @Observable
final class YourAccountArrived {
    static let shared = YourAccountArrived()

    struct Found: Equatable {
        let address: String
        let origin: String
    }

    private(set) var found: Found?

    /// Drawn at all. Never in the demo.
    static var shown: Bool { shared.found != nil && !YourAccountDemo.isOn }

    private static var lastCheck: Date?
    private static var checking = false
    private static func keptKey(_ account: String) -> String { "yourAccount.arrived.kept." + account.lowercased() }

    static func check() async {
        #if DEBUG
        if let sample = UserDefaults.standard.string(forKey: "accountArrivedSample"), ENS.isHexAddress(sample) {
            shared.found = Found(address: EIP55.checksum(sample), origin: "sample")
            return
        }
        #endif
        guard !checking else { return }
        guard !DemoMode.isActive, !YourAccountDemo.isOn,
              let mine = YourAccountKey.address, YourAccountKey.holdsOrigin else { return clear() }
        let others = YourAccountRecovery.accounts().filter {
            !WalletWatch.sameAddress($0.address, mine) && !UserDefaults.standard.bool(forKey: keptKey($0.address))
        }
        guard !others.isEmpty else { return clear() }
        if let lastCheck, Date.now.timeIntervalSince(lastCheck) < 120 { return }
        checking = true
        defer { checking = false }
        lastCheck = .now
        guard await isEmpty(mine) else { return clear() }
        let pick = await best(of: others)
        guard YourAccountKey.address == mine else { return clear() }
        let next = pick.map { Found(address: $0.address, origin: $0.origin) }
        if shared.found != next { shared.found = next }
        NSLog("yourAccountArrived| %d in iCloud Keychain | %@", others.count, next.map { AddressTail.short($0.address) } ?? "none usable")
    }

    private static func clear() { if shared.found != nil { shared.found = nil } }

    /// Whether the account here holds nothing, read off every network now.
    static func isEmpty(_ account: String) async -> Bool {
        let nets = YourAccountOp.networks.filter { !$0.isTest }
        var balances: [[YourAccountArrivedRule.Balance]?] = []
        for net in nets {
            balances.append(await YourAccountTokens.read(account, on: net).map { held in
                held.map { h in
                    .init(native: h.token.contract == nil,
                          amount: (Double(h.units) ?? 0) / pow(10, Double(h.token.decimals)), usd: h.usd)
                }
            })
        }
        // Notes made here name this account as their owner; a root from
        // iCloud Keychain came with the account being offered.
        let privateHere = PrivateMoneyStore.shared.notes.contains { note in
            note.root.map(PrivateRootKey.madeHere) ?? true
        }
        return YourAccountArrivedRule.isEmpty(balances: balances,
                                              lastUSD: WalletStore.shared.valueSamples(forAddress: account).last?.usd,
                                              privateHere: privateHere)
    }

    /// The account the recovery key can bring here on the most networks; nil
    /// when none of them can come.
    static func best(of accounts: [(address: String, origin: String)]) async -> (address: String, origin: String)? {
        var pick: (account: (address: String, origin: String), networks: Int)?
        for account in accounts {
            let networks = await YourAccountReach.recoverable(account.address).count
            if networks > (pick?.networks ?? 0) { pick = (account, networks) }
        }
        return pick?.account
    }

    /// Keep the account here: the one found is not offered again.
    static func keep() {
        if let found = shared.found { UserDefaults.standard.set(true, forKey: keptKey(found.address)) }
        clear()
    }

    /// The one found is this phone's account now; `old` was empty and leaves.
    static func took(leaving old: String) {
        clear()
        let store = WalletStore.shared
        if let i = store.addresses.firstIndex(where: { WalletWatch.sameAddress($0.address, old) }) {
            store.remove(at: IndexSet(integer: i))
        }
        YourAccountFirstOpen.walked(old)
        // On by default on the account made here (§2027); the one that came
        // back never asked for them.
        if RoundUps.setting == RoundUps.Setting(on: true).simple { RoundUps.setting = RoundUps.Setting() }
        // Privacy Pools opens with your account as its owner, so your notes
        // are found again now that it is the right one.
        Task {
            await PrivateWatch.findNotes(context: nil, force: true)
            await RailgunHoldings.shared.refresh(force: true)
            await YourAccountProtection.check(force: true)
        }
    }
}
