import Foundation

/// **WHAT YOUR RAILGUN WALLET HOLDS, FOR THE SCREENS.**
/// The private balance for every token on Ethereum other than ETH and USDC:
/// the engine's own balances (item 4: whatever the wallet holds, whether or
/// not Casberi put it there), each token named by its contract and priced
/// where Casberi can price it. Holdings' Private block, Send's token list and
/// the Wallet's total read it; nothing here moves money.
///
/// - **Read only where a wallet exists** (`RailgunPocket.hasWallet`): no
///   private root is ever made just to look. Opened with no reason (the
///   reads need no Face ID), synced, every root checked; a sync the
///   roots do not confirm keeps the last reading.
/// - **At most every ten minutes**: a sync is half a minute or more.
/// - **The last reading stands** across launches, per account, so the rows
///   draw before the engine has synced.
/// - **The demo** holds 400 DAI, spendable, and 0.6 LINK still in Railgun's
///   screening ("Private in about an hour"), only in a build that carries
///   the engine.
@MainActor
@Observable
final class RailgunHoldings {
    static let shared = RailgunHoldings()

    /// One token in the wallet: the whole amount and what Railgun's
    /// screening has listed (spendable now). Base units, decimal.
    struct Held: Codable, Equatable, Identifiable {
        let contract: String
        let symbol: String
        let decimals: Int
        let amount: String
        let spendable: String
        var id: String { contract.lowercased() }

        /// Shielded and not yet listed: "Private in about an hour".
        var pending: String {
            let p = (Decimal(string: amount) ?? 0) - (Decimal(string: spendable) ?? 0)
            return p > 0 ? NSDecimalNumber(decimal: p).stringValue : "0"
        }
    }

    private struct Reading: Codable {
        let account: String
        let held: [Held]
        let at: Date
        /// Each shield still in screening or refused; nil from a reading
        /// made before the engine said (the hour then counts from when
        /// Casberi first saw it waiting, `pendingSince`).
        var shields: [Shield]? = nil
    }

    /// **ONE SHIELD THE SCREENING HAS NOT LISTED (2026-12-11).** `pending`
    /// is listed `waitSec` after its block (`at`); `blocked` never is, and
    /// only Take it back moves it. Base units, decimal.
    struct Shield: Codable, Equatable, Identifiable {
        let txid: String
        let contract: String
        let blocked: Bool
        let amount: String
        let at: Date?
        let wait: TimeInterval
        var id: String { txid.lowercased() + ":" + contract.lowercased() }
    }

    private(set) var reading: [Held]
    /// The last reading's shields; nil before an engine that reads them.
    private(set) var shieldsRead: [Shield]?
    private(set) var readAt: Date?
    /// Dollars for one whole token, by symbol (upper case), and TAC's by its
    /// contract. A launch starts on the last read's (`LastPrices`).
    private(set) var prices: [String: Double] = LastPrices.read(RailgunHoldings.pricesKey)
    private static let pricesKey = "railgun.prices.v1"
    private(set) var syncing = false

    static let interval: TimeInterval = 10 * 60
    private static let key = "railgun.holdings.v1"

    /// **WHEN A MOVE IN TURNS PRIVATE:** when each token began
    /// waiting on Railgun's screening, by token: the move in's own moment,
    /// else the first reading that showed it waiting. Railgun lists a
    /// shield about an hour after it lands, so the row says by when.
    private(set) var pendingSince: [String: Date] =
        (UserDefaults.standard.data(forKey: RailgunHoldings.sinceKey)
            .flatMap { try? JSONDecoder().decode([String: Date].self, from: $0) }) ?? [:]
    private static let sinceKey = "railgun.pendingSince.v1"

    /// A move in just left your account: its hour starts now.
    func movedIn(token: String) {
        let id = token.lowercased() == RailgunRouting.eth ? RailgunPocket.weth : token.lowercased()
        guard pendingSince[id] == nil else { return }
        pendingSince[id] = .now
        saveSince()
    }

    /// What the screens draw of the shields: the demo's, or the last reading's.
    var shownShields: [Shield] {
        guard shows else { return [] }
        return DemoMode.isActive ? Self.demoShields : (shieldsRead ?? [])
    }

    /// This token's shields still waiting, or refused.
    func shields(of h: Held, blocked: Bool) -> [Shield] {
        shownShields.filter { $0.contract.lowercased() == h.id && $0.blocked == blocked }
    }

    /// What Railgun's screening refused of this token: never spendable.
    func blockedUnits(_ h: Held) -> String {
        Self.sum(shields(of: h, blocked: true).map(\.amount))
    }

    /// The part still waiting: everything not spendable and not refused.
    func waitingUnits(_ h: Held) -> String {
        let p = (Decimal(string: h.pending) ?? 0) - (Decimal(string: blockedUnits(h)) ?? 0)
        return p > 0 ? NSDecimalNumber(decimal: p).stringValue : "0"
    }

    /// When Railgun lists this token's waiting part: its newest waiting
    /// shield's block plus Railgun's own wait, as the screening node counts
    /// it. With no shield waiting (change from a move of yours, waiting on
    /// its proof) there is no clock: nil. Before the engine read shields,
    /// an hour after Casberi first saw it waiting.
    func privateBy(_ h: Held) -> Date? {
        guard DemoMode.isActive || shieldsRead != nil else { return pendingSince[h.id].map { $0.addingTimeInterval(3600) } }
        return shields(of: h, blocked: false).compactMap { s in s.at.map { $0.addingTimeInterval(s.wait) } }.max()
    }

    /// Whether this token's waiting part is a shield's hour (else a proof's).
    func waitsOnShield(_ h: Held) -> Bool {
        guard DemoMode.isActive || shieldsRead != nil else { return true }
        return !shields(of: h, blocked: false).isEmpty
    }

    /// "Private by 4:12 PM" while the hour runs, "Still being checked" past
    /// it; "Being checked" for change waiting on its proof, which has no hour.
    func pendingWords(_ h: Held, now: Date = .now) -> String {
        waitsOnShield(h) ? OnItsWay.railgunWait(by: privateBy(h), now: now) : String(localized: "Being checked")
    }

    /// What moved in and is not usable yet, for a page with nothing to spend:
    /// "Private by 9:41 PM", and its symbol once a reading has seen it.
    /// Nil when nothing waits.
    var waiting: (symbol: String?, words: String, by: Date?)? {
        guard shows else { return nil }
        if let h = pendingShown.first(where: { waitingUnits($0) != "0" }) { return (h.symbol, pendingWords(h), privateBy(h)) }
        // Moved in since the last reading: its hour is known, its token not read.
        guard !DemoMode.isActive, let since = pendingSince.values.max(), since > (readAt ?? .distantPast) else { return nil }
        let by = since.addingTimeInterval(3600)
        return (nil, OnItsWay.railgunWait(by: by), by)
    }

    nonisolated static func sum(_ units: [String]) -> String {
        NSDecimalNumber(decimal: units.compactMap { Decimal(string: $0) }.reduce(0, +)).stringValue
    }

    private func notePending(_ held: [Held]) {
        var next: [String: Date] = [:]
        for h in held where (Decimal(string: h.pending) ?? 0) > 0 { next[h.id] = pendingSince[h.id] ?? .now }
        guard next != pendingSince else { return }
        pendingSince = next
        saveSince()
    }

    private func saveSince() {
        if let data = try? JSONEncoder().encode(pendingSince) { UserDefaults.standard.set(data, forKey: Self.sinceKey) }
    }

    private init() {
        let saved = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(Reading.self, from: $0) }
        if let saved, saved.account.lowercased() == YourAccountKey.address?.lowercased() {
            reading = saved.held
            shieldsRead = saved.shields
            readAt = saved.at
        } else {
            reading = []
        }
    }

    /// Whether the screens show Railgun at all: a build with the engine,
    /// and an account (or the demo).
    var shows: Bool { RailgunPocket.available && (DemoMode.isActive || YourAccountKey.address != nil) }

    /// What the screens draw: the demo's, or this phone's last reading.
    var shown: [Held] {
        guard shows else { return [] }
        return DemoMode.isActive ? Self.demo : reading
    }

    /// The spendable part of each token, biggest first: Holdings' and
    /// Send's rows.
    var spendableShown: [Held] {
        shown.filter { (Decimal(string: $0.spendable) ?? 0) > 0 }
            .sorted { (usd($0, units: $0.spendable) ?? 0) > (usd($1, units: $1.spendable) ?? 0) }
    }

    /// The part still in Railgun's screening.
    var pendingShown: [Held] { shown.filter { $0.pending != "0" } }

    /// TAC is on no list of `MainnetPrices`: it is priced as Tacit prices it,
    /// by its contract, so another token wearing its symbol is not.
    private static let tac = TacitPocket.tacToken.lowercased()

    func price(_ h: Held) -> Double? { prices[h.id] ?? prices[h.symbol.uppercased()] }

    func usd(_ h: Held, units: String) -> Double? {
        guard let price = price(h) else { return nil }
        return YourAccountOp.dollars(units, decimals: h.decimals, price: price)
    }

    /// "400", "0.6": an amount as a row says it.
    static func figure(_ units: String, decimals: Int) -> String {
        let whole = (Decimal(string: units) ?? 0) / pow(10, decimals)
        return NSDecimalNumber(decimal: whole).doubleValue.formatted(.number.precision(.significantDigits(1...4)))
    }

    /// **THE WALLET SYNCS BEFORE MOVE ASKS.**
    /// A first sync took 61 s on a phone, and a send to someone
    /// else waited it out under "Finding a way to send it…". The Wallet opening
    /// or the app coming back (`MoveWarm`, at most once a minute) syncs it
    /// once the launch has drawn and no finger is down; a quote asked
    /// meanwhile joins that sync (`RailgunPocket.sync`). Only where a
    /// Railgun wallet already exists (no root made to look), never in the
    /// demo. The first warm of a launch syncs whatever the reading's age,
    /// because the engine is cold even when the last reading is not.
    func warm() {
        guard shows, RailgunPocket.hasWallet, !DemoMode.isActive, !syncing else { return }
        let cold = !RailgunEngine.shared.isOpen
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            await GestureGate.idle()
            guard !DemoMode.isActive else { return }
            await refresh(force: cold)
        }
    }

    /// A private move just left, and the chain has not mined it: a read now
    /// sees nothing new (2026-11-18, a swap's WETH missing after two pulls
    /// and a forced read that ran before the block). Read again as blocks
    /// land and the screening node hears our proofs, until the reading has
    /// changed and nothing in it waits, five times at most (about 11 min).
    func afterMove() {
        guard !DemoMode.isActive else { return }
        let before = reading
        Task { @MainActor in
            for wait in [20, 45, 90, 180, 300] {
                try? await Task.sleep(for: .seconds(wait))
                while syncing { try? await Task.sleep(for: .seconds(2)) }
                await refresh(force: true)
                if reading != before, !reading.contains(where: { (Decimal(string: $0.pending) ?? 0) > 0 }) { return }
            }
        }
    }

    /// Reads the wallet when its reading is old (never in the demo), then
    /// the prices.
    func refresh(force: Bool = false) async {
        // The prices BESIDE the sync (2026-12-10), never before it: a cold
        // price read was a Tor round trip the sync waited behind.
        async let early: Void = readPrices()
        guard shows, !DemoMode.isActive, RailgunPocket.hasWallet, !syncing,
              let account = YourAccountKey.address else { await early; return }
        if !force, let readAt, Date().timeIntervalSince(readAt) < Self.interval { await early; return }
        syncing = true
        defer { syncing = false }
        do {
            try await RailgunPocket.open(reason: nil)
            let synced = try await RailgunPocket.sync()
            await early
            var held: [Held] = []
            for b in synced.balances {
                let amount = PrivateMoney.decimal(hex: b.amount)
                guard (Decimal(string: amount) ?? 0) > 0 else { continue }
                let known = reading.first { $0.id == b.token.lowercased() }
                let listed = known == nil ? await YourAccountTokens.lookUp(b.token, on: YourAccountOp.ethereum) : nil
                guard let symbol = known?.symbol ?? listed?.token.symbol,
                      let decimals = known?.decimals ?? listed?.token.decimals else { continue }
                held.append(Held(contract: b.token, symbol: symbol, decimals: decimals,
                                 amount: amount, spendable: PrivateMoney.decimal(hex: b.spendable)))
            }
            let shields = synced.shields.map { $0.compactMap(Self.shield) }
            announceReady(was: reading, now: held)
            announceRefused(was: shieldsRead, now: shields, held: held)
            notePending(held)
            reading = held
            shieldsRead = shields
            readAt = .now
            if let data = try? JSONEncoder().encode(Reading(account: account, held: held, at: .now, shields: shields)) {
                UserDefaults.standard.set(data, forKey: Self.key)
            }
            NSLog("railgunHoldings| read | %d tokens", held.count)
            await readPrices()
        } catch {
            await early
            // The last reading stands: a sync the roots did not confirm, or
            // a node that did not answer, shows nothing new as yours.
            NSLog("railgunHoldings| read failed | %@", String(describing: error))
        }
    }

    /// Money that was still in Railgun's screening and now is spendable: told
    /// when you are away from Casberi, one per token per reading.
    private func announceReady(was old: [Held], now new: [Held]) {
        for h in new {
            guard let before = old.first(where: { $0.id == h.id }),
                  (Decimal(string: before.pending) ?? 0) > 0,
                  let gained = Optional((Decimal(string: h.spendable) ?? 0) - (Decimal(string: before.spendable) ?? 0)),
                  gained > 0 else { continue }
            let units = NSDecimalNumber(decimal: gained).stringValue
            let body = usd(h, units: units).map { String(localized: "\(WalletValue.money($0)) of \(h.symbol) is in Railgun") }
                ?? String(localized: "Your \(h.symbol) is in Railgun")
            Task { await Notifications.outcome(.readyToUse, id: "railgun:ready:\(h.id):\(h.spendable)",
                                               place: "Railgun", body: body, mark: "Railgun") }
        }
    }

    /// The engine's shield, in the screens' units.
    private static func shield(_ s: RailgunEngineWire.ShieldState) -> Shield? {
        guard s.status == "pending" || s.status == "blocked" else { return nil }
        return Shield(txid: s.txid, contract: s.token, blocked: s.status == "blocked", amount: PrivateMoney.decimal(hex: s.amount),
                      at: s.at.map { Date(timeIntervalSince1970: TimeInterval($0)) }, wait: TimeInterval(s.waitSec))
    }

    /// A shield Railgun's screening refused, newly: told once while you are
    /// away, in Privacy Pools' words for its own refusal (Holdings' row says
    /// it while you are here).
    private func announceRefused(was old: [Shield]?, now new: [Shield]?, held: [Held]) {
        let before = Set((old ?? []).filter(\.blocked).map(\.id))
        for s in new ?? [] where s.blocked && !before.contains(s.id) {
            guard let h = held.first(where: { $0.id == s.contract.lowercased() }) else { continue }
            let figure = Self.figure(s.amount, decimals: h.decimals) + " " + h.symbol
            Task { await Notifications.outcome(.moveReturned, id: "railgun:refused:\(s.id)", place: "Railgun",
                                               body: String(localized: "\(figure) wasn't approved. Take it back from Home."),
                                               mark: "Railgun") }
        }
    }

    /// Move reads them too, for its dollars, without a sync.
    func readPrices() async {
        let symbols = Set(shown.map { $0.symbol.lowercased() })
        guard !symbols.isEmpty else { return }
        let holdsTac = shown.contains { $0.id == Self.tac }
        async let tacAsked = holdsTac ? await Self.readTacPrice() : nil
        let found = await MainnetPrices.prices(for: Array(symbols))
        let tac = await tacAsked
        var upper = LastPrices.settled(Dictionary(uniqueKeysWithValues: found.map { ($0.key.uppercased(), $0.value) }),
                                       over: prices)
        // A read of TAC's that did not answer leaves its last price.
        upper[Self.tac] = tac ?? prices[Self.tac]
        if upper != prices {
            prices = upper
            LastPrices.keep(upper, key: Self.pricesKey)
        }
    }

    /// TAC's price at DeFiLlama, and only one it stands behind.
    private static func readTacPrice() async -> Double? {
        let mint = (network: "eth-mainnet", contract: TacitPocket.tacToken)
        guard let read = await DefiLlamaPrices.prices(for: [mint])["\(mint.network)|\(mint.contract)"],
              read.confidence >= DefiLlamaPrices.confidenceFloor else { return nil }
        return read.price
    }

    /// The Wallet's number counts it once, as private money (item 1:
    /// one Private balance): the whole amount, pending included, priced.
    func walletHolding() async -> [(symbol: String, usd: Double, holderID: String, label: String)] {
        await refresh()
        return storedHolding()
    }

    /// The figure from the last reading, nothing asked: the total stands on
    /// it past its five seconds (`WalletIngest`, 2026-12-10), dated by
    /// `shownReadAt`.
    func storedHolding() -> [(symbol: String, usd: Double, holderID: String, label: String)] {
        let total = shown.compactMap { usd($0, units: $0.amount) }.reduce(0, +)
        return total > 0 ? [(symbol: PrivateMoney.walletSymbol, usd: total, holderID: PrivateMoney.holderID,
                             label: String(localized: "Private"))] : []
    }

    /// The demo's Railgun wallet: DAI to spend, LINK still in screening.
    static let demo: [Held] = [
        Held(contract: "0x6B175474E89094C44Da98b954EedeAC495271d0F", symbol: "DAI", decimals: 18,
             amount: "400000000000000000000", spendable: "400000000000000000000"),
        Held(contract: "0x514910771AF9Ca656af840dff83E8264EcF986CA", symbol: "LINK", decimals: 18,
             amount: "600000000000000000", spendable: "0"),
    ]

    /// The demo's LINK shield, twenty minutes into its hour; with
    /// `-railgunRefusedSample YES`, refused instead, so a simulator draws
    /// the refused row and its Take it back (DEBUG).
    static var demoShields: [Shield] {
        #if DEBUG
        let refused = UserDefaults.standard.bool(forKey: "railgunRefusedSample")
        #else
        let refused = false
        #endif
        return [Shield(txid: "0x" + String(repeating: "1", count: 64), contract: "0x514910771AF9Ca656af840dff83E8264EcF986CA",
                       blocked: refused, amount: "600000000000000000", at: .now.addingTimeInterval(-20 * 60), wait: 3600)]
    }

    /// When what the screens draw was read: nil in the demo (its sample has
    /// no time) and before a first reading. Home dates a stale line by it.
    var shownReadAt: Date? { DemoMode.isActive ? nil : readAt }
    /// A read is under way now.
    var shownSyncing: Bool { !DemoMode.isActive && syncing }
}
