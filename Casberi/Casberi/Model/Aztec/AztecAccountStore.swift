import Foundation
import Observation

/// What the app shows of your Aztec account, kept between
/// launches so the row and Holdings draw at once, before the engine has read.
///
/// - **Used.** The row appears only once the account has been used (an Aztec
///   app connected, money moved to it, something received),
///   never as an empty "$0 Aztec" row. The engine's first use marks it.
/// - **The last reading.** The engine's `holdings` (Fee Juice and every token an
///   app taught the wallet), stamped with when it was read; a read that fails
///   keeps the last one (the Wallet's rule).
///
/// The address is the account's public face (its tail on rows); nothing here
/// is a key. On the Mac the store shows what the iPhone last read through
/// iCloud only once the engine has run there; the Mac has no prover.
@MainActor
@Observable
final class AztecAccountStore {

    static let shared = AztecAccountStore()

    struct Holding: Codable, Equatable, Identifiable {
        enum Kind: String, Codable { case feeJuice, token, nft }
        let kind: Kind
        /// The token's contract on Aztec.
        let address: String
        /// "Fee Juice", or the token contract's own name until a symbol is known.
        let name: String
        /// Nil when the token's contract would not say: no amount is shown then.
        let decimals: Int?
        /// Base units, as text (they overflow 64 bits). Nil: that side was not read.
        let privateUnits: String?
        let publicUnits: String?
        /// A collection's token ids you hold privately, and whether there are
        /// more than were read. Nil for anything but an NFT.
        var ids: [String]? = nil
        var more: Bool? = nil
        var id: String { address }

        /// What the account holds of it, in whole tokens, private and public
        /// together; nil when the decimals are unknown.
        var amount: Decimal? {
            guard let decimals else { return nil }
            let units = [privateUnits, publicUnits].compactMap { $0.flatMap { Decimal(string: $0) } }.reduce(0, +)
            return units / pow(10, decimals)
        }

        /// Whether any of it is held, decimals or not.
        var isHeld: Bool {
            !(ids ?? []).isEmpty || [privateUnits, publicUnits].contains { ($0.flatMap { Decimal(string: $0) } ?? 0) > 0 }
        }

        /// **GAS, BOTH PLACES.** Fee Juice the account can spend:
        /// its own (public on Aztec) and what it keeps inside the private fee
        /// contract (`privateUnits`, read by the engine), base units together.
        var gasUnits: Decimal {
            [privateUnits, publicUnits].compactMap { $0.flatMap { Decimal(string: $0) } }.reduce(0, +)
        }
    }

    /// One gas deposit: the Safe's AZTEC into Aztec's
    /// Fee Juice portal, waiting for Aztec to carry it, then claimed. Its
    /// claim secret is derived from the root and `nonce`, never stored.
    struct GasDeposit: Codable, Equatable, Identifiable {
        let nonce: UInt64
        /// AZTEC base units (18 decimals), as text.
        let amountUnits: String
        let transaction: String
        /// The message Aztec carries (the portal event's `key`) and its place.
        let messageHash: String
        let leafIndex: String
        var claimed: Bool
        let at: Date
        /// Where it went :`"private"`, to the shared private fee
        /// contract, minted by the next send; nil or `"own"` (every deposit
        /// before private gas), to the account itself, claimed on its own.
        var kind: String?
        /// A private deposit Aztec has carried: its gas is there,
        /// waiting for the next send to mint it, no longer on its way.
        var ready: Bool?
        var id: UInt64 { nonce }
        var isPrivate: Bool { kind == "private" }
    }

    /// One Shield deposit: USDC or WETH from the Safe through
    /// Shield's portal, waiting for Aztec, then claimed privately. Its secret
    /// is derived from the root and `nonce`, never stored.
    struct ShieldDeposit: Codable, Equatable, Identifiable {
        let nonce: UInt64
        let symbol: String
        /// What arrives, after Shield's fee, in the token's base units.
        let amountUnits: String
        let transaction: String
        let messageHash: String
        let leafIndex: String
        var claimed: Bool
        let at: Date
        var id: UInt64 { nonce }
    }

    /// One move out through Shield: burnt on Aztec with a
    /// message to Shield's portal, then withdrawn on Ethereum to `recipient`
    /// once Aztec's epoch is proven there (an hour or more).
    struct ShieldExit: Codable, Equatable, Identifiable {
        let symbol: String
        let amountUnits: String
        let recipient: String
        /// The Aztec transaction and the L2-to-L1 message it sent.
        let transaction: String
        let message: String
        let outbox: String?
        var withdrawal: String?
        let at: Date
        /// Claimed by a one-time address, its gas from your private ETH
        /// (2026-12-11, item 51): set when it was sent, so the claim never
        /// falls back to your account after Send said it would not.
        var unlinked: Bool? = nil
        /// Aztec took it and no block was seen to hold it yet (2026-12-15):
        /// kept from that moment, since a closed app would otherwise lose
        /// what its claim needs. The only exit that may be let go.
        var unseen: Bool? = nil
        var id: String { transaction }
        var withdrawn: Bool { withdrawal != nil }
    }

    struct Snapshot: Codable, Equatable {
        var used = false
        var address: String?
        var holdings: [Holding] = []
        var readAt: Date?
        /// Optional so a reading saved before gas existed still decodes.
        var gas: [GasDeposit]?
        var shield: [ShieldDeposit]?
        var exits: [ShieldExit]?
        /// Moves in written down before they were sent and not yet found on
        /// Ethereum (`AztecUnderway`).
        var underway: [AztecUnderway]?
        /// "chainId:rollupVersion" the reading came from (2026-12-18). Nil on
        /// a reading saved before this was kept.
        var rollup: String?
    }

    private(set) var snapshot: Snapshot

    private static let key = "aztec.account.v1"

    private init() {
        snapshot = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(Snapshot.self, from: $0) } ?? Snapshot()
    }

    /// What the screens show: the demo's sample account in the demo
    /// (demo data on every tab, never the phone's own), else this
    /// phone's reading.
    var shown: Snapshot { DemoMode.isActive ? Self.demo : snapshot }

    /// Whether the account shows: once you HAVE it (amending
    /// the earlier "once it is used"). On an iPhone that is the moment
    /// there is Your account; on the Mac, once the iPhone has used it.
    var isShown: Bool {
        shown.used || (YourAccountKey.address != nil && AztecProver.isAvailable)
    }

    /// Whether its address is known yet: the engine derives it, so an
    /// account never opened has none until its first read (`walletAccountList`).
    var addressKnown: Bool { shown.address != nil }

    /// The demo's Aztec account: an address no key derives, a little private
    /// USDC on Aztec (Shield's bridged USDC) and some Fee Juice for gas.
    static let demo = Snapshot(
        used: true,
        address: "0x0de70a11ce0c4f7e2b9a1d3c5e7f90b2d4a6c8e01f2a3b4c5d6e7f8091a2b3c",
        holdings: [
            Holding(kind: .token, address: "0x30112e52178143b74cf6037d047bbba924f4b0db8aab587a340aacfc6ecb4f38",
                    name: "USDC", decimals: 6, privateUnits: "120000000", publicUnits: "0"),
            Holding(kind: .feeJuice, address: "0x0000000000000000000000000000000000000000000000000000000000000003",
                    name: "Fee Juice", decimals: 18, privateUnits: nil, publicUnits: "2500000000000000000"),
        ],
        readAt: nil)

    // MARK: - Worth

    /// The tokens on Aztec that have a dollar price: Shield's USDC and WETH,
    /// by their contract (pinned, `ShieldBridge`), each the coin it carries.
    /// Never by symbol: any app can register a token that calls itself USDC.
    /// Fee Juice has none on purpose: it pays Aztec's gas and can go nowhere
    /// else, so it is not money you could spend.
    static let priced: [String: String] = [
        "0x30112e52178143b74cf6037d047bbba924f4b0db8aab587a340aacfc6ecb4f38": "usdc",
        "0x2a36cedc4f7fa6bd9fbb77ab799737f30d12cd86ffa9d9d63737d51a6e7247fe": "weth",
    ]
    /// The block's name in the Wallet's box and its holder.
    static let walletSymbol = "Aztec"
    static let holderID = "aztec"

    /// USD per coin, by the coin's mainnet symbol, from the last read. A
    /// launch starts on them (`LastPrices`).
    private(set) var prices: [String: Double] = LastPrices.read(AztecAccountStore.pricesKey)
    private static let pricesKey = "aztec.prices.v1"

    /// A holding's worth in dollars, or nil when it has no price.
    func usd(_ holding: Holding) -> Double? {
        guard let amount = holding.amount else { return nil }
        return usd(holding, amount: amount)
    }

    /// The worth of one side of a holding (its private or its public part).
    func usd(_ holding: Holding, units: String?) -> Double? {
        guard let decimals = holding.decimals, let units = units.flatMap({ Decimal(string: $0) }), units > 0 else { return nil }
        return usd(holding, amount: units / pow(10, decimals))
    }

    private func usd(_ holding: Holding, amount: Decimal) -> Double? {
        guard holding.kind == .token, let coin = Self.priced[holding.address.lowercased()],
              let price = prices[coin] else { return nil }
        return NSDecimalNumber(decimal: amount).doubleValue * price
    }

    /// What is private on Aztec, and what stands under Tokens. Gas is one row
    /// there wherever it is kept: the account's own Fee Juice,
    /// public on Aztec by design, and what it keeps in the private fee
    /// contract, which no one else can read.
    var privateHeld: [Holding] {
        shown.holdings.filter { h in h.kind == .token && (h.privateUnits.flatMap { Decimal(string: $0) } ?? 0) > 0 }
    }
    /// The collections you hold NFTs from, privately.
    var nftsHeld: [Holding] {
        #if DEBUG
        // `-aztecNFTSample YES`: two collections on a simulator that holds none.
        if UserDefaults.standard.bool(forKey: "aztecNFTSample") {
            return [Holding(kind: .nft, address: "0x01", name: "Rise of Rivals", decimals: nil, privateUnits: nil, publicUnits: nil, ids: ["42"], more: false),
                    Holding(kind: .nft, address: "0x02", name: "Casberi Arms", decimals: nil, privateUnits: nil, publicUnits: nil, ids: ["3", "7", "12"], more: false)]
        }
        #endif
        return shown.holdings.filter { $0.kind == .nft && !($0.ids ?? []).isEmpty }
    }
    var publicHeld: [Holding] {
        shown.holdings.filter { h in
            h.kind == .feeJuice ? h.gasUnits > 0 : (h.publicUnits.flatMap { Decimal(string: $0) } ?? 0) > 0
        }
        .sorted { a, _ in a.kind == .feeJuice }
    }

    /// **AZTEC COUNTS IN THE WALLET** as private money does
    /// (`PrivateMoneyStore.walletHolding`): one block named Aztec, its priced
    /// tokens in dollars, counted once, on All and Yours. Its own place, never
    /// folded into 0xBow's Private.
    func walletHolding() async -> [(symbol: String, usd: Double, holderID: String, label: String)] {
        guard isShown else { return [] }
        // What is on its way in is priced too, for its row;
        // the total below counts only what the account holds.
        let coins = shown.holdings.filter(\.isHeld).compactMap { Self.priced[$0.address.lowercased()] }
            + arriving.map { $0.symbol.lowercased() }.filter { Self.priced.values.contains($0) }
        guard !coins.isEmpty else { return [] }
        let found = LastPrices.settled(await MainnetPrices.prices(for: coins), over: prices)
        if found != prices {
            prices = found
            LastPrices.keep(found, key: Self.pricesKey)
        }
        let held = storedHolding()
        privateLog("aztecEngine| worth | $%.2f | %d prices", held.first?.usd ?? 0, found.count)
        return held
    }

    /// The figure from the last reading, nothing asked: the total stands on
    /// it past its five seconds (`WalletIngest`, 2026-12-10), dated by
    /// `shownReadAt`.
    func storedHolding() -> [(symbol: String, usd: Double, holderID: String, label: String)] {
        guard isShown else { return [] }
        let total = shown.holdings.compactMap(usd).reduce(0, +)
        return total > 0 ? [(symbol: Self.walletSymbol, usd: total, holderID: Self.holderID,
                             label: String(localized: "Aztec"))] : []
    }

    /// The account was used: an app connected, money moved to it, something arrived.
    func markUsed(address: String) {
        guard !snapshot.used || snapshot.address != address else { return }
        snapshot.used = true
        snapshot.address = address
        save()
    }

    func addGas(_ deposit: GasDeposit) {
        snapshot.underway?.removeAll { $0.nonce == deposit.nonce }
        guard snapshot.gas?.contains(where: { $0.nonce == deposit.nonce }) != true else { save(); return }
        snapshot.gas = (snapshot.gas ?? []) + [deposit]
        snapshot.used = true
        save()
        // Claimed the moment Aztec carries it, not at the next 30 s ask.
        AztecArrivals.follow()
    }

    func addShield(_ deposit: ShieldDeposit) {
        snapshot.underway?.removeAll { $0.nonce == deposit.nonce }
        guard snapshot.shield?.contains(where: { $0.nonce == deposit.nonce }) != true else { save(); return }
        snapshot.shield = (snapshot.shield ?? []) + [deposit]
        snapshot.used = true
        save()
        // Claimed the moment Aztec carries it, not at the next 30 s ask.
        AztecArrivals.follow()
    }

    /// Kept before anything is sent: without its number what lands could
    /// never be claimed (`AztecUnderway`).
    func addUnderway(_ move: AztecUnderway) {
        snapshot.underway = (snapshot.underway ?? []).filter { $0.nonce != move.nonce } + [move]
        snapshot.used = true
        save()
    }
    /// Its transaction, once there is one: the quick way to find it.
    func underwaySent(_ nonce: UInt64, transaction: String) {
        guard let i = snapshot.underway?.firstIndex(where: { $0.nonce == nonce }) else { return }
        snapshot.underway?[i].transaction = transaction
        save()
    }
    func underwayRead(_ nonce: UInt64, to block: UInt64) {
        guard let i = snapshot.underway?.firstIndex(where: { $0.nonce == nonce }) else { return }
        snapshot.underway?[i].readTo = block
        save()
    }
    func dropUnderway(_ nonce: UInt64) {
        snapshot.underway?.removeAll { $0.nonce == nonce }
        save()
    }

    // MARK: - Paid on Aztec

    /// What this phone's own moves bring into the private balance before the
    /// next reading, by token name (a Shield claim): a rise they explain is
    /// not a payment someone made you.
    private var expectedIn: [String: Decimal] = [:]
    /// When a whole reading first went by without it.
    private var missedIn: [String: Date] = [:]

    /// Your own move is bringing `units` of `symbol` in.
    func expect(symbol: String, units: String) {
        expectedIn[symbol, default: 0] += Decimal(string: units) ?? 0
        missedIn[symbol] = nil
    }

    /// What was expected and has not shown yet stays expected (a claim read
    /// before its notes synced is not a payment on the next reading), through
    /// one more whole reading at least five minutes on. Kept for good, it hid
    /// the next payment someone made you.
    static func stillExpected(_ expected: [String: Decimal], missed: [String: Date], before: [Holding], after: [Holding],
                              whole: Bool, now: Date) -> (left: [String: Decimal], missed: [String: Date]) {
        var left: [String: Decimal] = [:], waits: [String: Date] = [:]
        for (name, want) in expected {
            let h = after.first { $0.kind == .token && $0.name == name }
            let has = h?.privateUnits.flatMap { Decimal(string: $0) } ?? 0
            let was = before.first { $0.address == h?.address }?.privateUnits.flatMap { Decimal(string: $0) } ?? 0
            let rest = want - max(0, has - was)
            guard rest > 0 else { continue }
            if whole, let since = missed[name], now.timeIntervalSince(since) > 300 { continue }
            left[name] = rest
            waits[name] = missed[name] ?? (whole ? now : nil)
        }
        return (left, waits)
    }

    /// **PAID ON AZTEC (user: "1 is good", "build 1").** Aztec is
    /// private, so a payment from another Aztec account is known only as your
    /// private balance rising. A rise your own moves do not explain is a
    /// payment in: told at once (money someone sent you is news, away or not)
    /// and landed in Activity. Never on the first reading, which has nothing
    /// to compare with.
    static func risen(before: [Holding], after: [Holding], expected: [String: Decimal]) -> [(name: String, units: Decimal, decimals: Int)] {
        var out: [(name: String, units: Decimal, decimals: Int)] = []
        for h in after where h.kind == .token {
            guard let decimals = h.decimals, let now = h.privateUnits.flatMap({ Decimal(string: $0) }) else { continue }
            let last = before.first { $0.address == h.address }
            // Not read last time is not zero: Shield's tokens are always
            // answered for, so one with no last reading was not read either.
            let unread = last == nil ? priced[h.address.lowercased()] != nil : last?.privateUnits == nil
            guard !unread else { continue }
            let was = last?.privateUnits.flatMap { Decimal(string: $0) } ?? 0
            let rise = now - was - (expected[h.name] ?? 0)
            if rise > 0 { out.append((h.name, rise, decimals)) }
        }
        return out
    }

    /// **A SIDE THAT WAS NOT READ KEEPS ITS LAST READING.** The engine
    /// answers nil for what the node would not give, and leaves out a token it
    /// could not read at all: neither is an empty balance. `whole` is false
    /// when money kept its last reading, whose time then stands.
    static func kept(_ last: [Holding], under read: [Holding]) -> (rows: [Holding], whole: Bool) {
        var whole = true
        var rows = read.map { h -> Holding in
            guard h.kind != .nft, let was = last.first(where: { $0.kind == h.kind && $0.address == h.address }) else { return h }
            let filled = Holding(kind: h.kind, address: h.address, name: h.decimals == nil ? was.name : h.name,
                                 decimals: h.decimals ?? was.decimals, privateUnits: h.privateUnits ?? was.privateUnits,
                                 publicUnits: h.publicUnits ?? was.publicUnits)
            if filled != h, priced[h.address.lowercased()] != nil { whole = false }
            return filled
        }
        for was in last where was.kind == .token && priced[was.address.lowercased()] != nil
            && !rows.contains(where: { $0.address == was.address }) {
            rows.append(was)
            whole = false
        }
        return (rows, whole)
    }

    private func noticeIncoming(before: [Holding], after: [Holding], whole: Bool) {
        let found = Self.risen(before: before, after: after, expected: expectedIn)
        (expectedIn, missedIn) = Self.stillExpected(expectedIn, missed: missedIn, before: before, after: after, whole: whole, now: .now)
        guard !DemoMode.isActive else { return }
        for r in found {
            let figure = PrivateMoney.figure(NSDecimalNumber(decimal: r.units).stringValue, decimals: r.decimals, symbol: r.name)
            let title = String(localized: "Received \(figure) privately on Aztec")
            privateLog("aztecEngine| paid | %@", figure)
            ReceiveArrivals.note(place: "aztec", figure: figure)
            if let context = SharedStore.live?.mainContext {
                PrivateActivity.landAztecReceived(title: title, context: context)
            }
            let id = "aztec-in:\(r.name):\(Int(Date().timeIntervalSince1970))"
            Task { await Notifications.outcome(.moneyInPrivately, id: id, place: "Aztec", body: title, mark: "Aztec", awayOnly: false) }
        }
    }

    /// Marked once, and what it brings is expected then: your own money
    /// coming in, not a payment to you.
    func markShieldClaimed(_ nonce: UInt64) {
        guard let i = snapshot.shield?.firstIndex(where: { $0.nonce == nonce }), let d = snapshot.shield?[i], !d.claimed else { return }
        snapshot.shield?[i].claimed = true
        expect(symbol: d.symbol, units: d.amountUnits)
        save()
    }

    /// Exits not yet withdrawn on Ethereum (Needs you's rows; none in the demo).
    var pendingExits: [ShieldExit] {
        DemoMode.isActive ? [] : (snapshot.exits ?? []).filter { !$0.withdrawn }
    }

    /// Shield deposits Aztec has not handed over yet: Holdings' grey rows
    /// (in transit). Only what this phone sent, since only it holds the
    /// record a claim needs; none in the demo.
    var arriving: [ShieldDeposit] {
        #if DEBUG
        // `-aztecArrivingSample YES`: one deposit on its way, to draw the row.
        if UserDefaults.standard.bool(forKey: "aztecArrivingSample") {
            return [ShieldDeposit(nonce: 1, symbol: "USDC", amountUnits: "25000000", transaction: "0x", messageHash: "0x",
                                  leafIndex: "0", claimed: false, at: Date().addingTimeInterval(-240))]
        }
        #endif
        return DemoMode.isActive ? [] : (snapshot.shield ?? []).filter { !$0.claimed }
    }

    /// Shield's tokens are USDC (6 places) and WETH (18).
    static func decimals(_ symbol: String) -> Int { symbol == "USDC" ? 6 : 18 }

    /// "25 USDC": an exit's amount in its token.
    static func figure(_ exit: ShieldExit) -> String {
        PrivateMoney.figure(exit.amountUnits, decimals: decimals(exit.symbol), symbol: exit.symbol)
    }

    /// "25 USDC": what a deposit brings, after Shield's fee.
    static func figure(_ deposit: ShieldDeposit) -> String {
        PrivateMoney.figure(deposit.amountUnits, decimals: decimals(deposit.symbol), symbol: deposit.symbol)
    }

    /// An exit's worth in dollars at the last read price, or nil.
    func usd(_ exit: ShieldExit) -> Double? { usd(symbol: exit.symbol, units: exit.amountUnits) }

    /// A deposit's worth in dollars at the last read price, or nil.
    func usd(_ deposit: ShieldDeposit) -> Double? { usd(symbol: deposit.symbol, units: deposit.amountUnits) }

    private func usd(symbol: String, units: String) -> Double? {
        guard let price = prices[symbol.lowercased()], let units = Decimal(string: units) else { return nil }
        return NSDecimalNumber(decimal: units / pow(10, Self.decimals(symbol))).doubleValue * price
    }

    /// Kept when Aztec takes it, then again once a block holds it: one exit.
    func addExit(_ exit: ShieldExit) {
        snapshot.exits = (snapshot.exits ?? []).filter { $0.transaction != exit.transaction } + [exit]
        save()
    }

    /// Aztec dropped it, so nothing left the account. Never one a block held.
    func dropExit(_ transaction: String) {
        snapshot.exits?.removeAll { $0.transaction == transaction && $0.unseen == true }
        save()
    }

    func markExitWithdrawn(_ transaction: String, withdrawal: String) {
        guard let i = snapshot.exits?.firstIndex(where: { $0.transaction == transaction }) else { return }
        snapshot.exits?[i].withdrawal = withdrawal
        save()
    }

    func markGasReady(_ nonce: UInt64) {
        guard let i = snapshot.gas?.firstIndex(where: { $0.nonce == nonce }), snapshot.gas?[i].ready != true else { return }
        snapshot.gas?[i].ready = true
        save()
    }

    func markGasClaimed(_ nonce: UInt64) {
        guard let i = snapshot.gas?.firstIndex(where: { $0.nonce == nonce }) else { return }
        snapshot.gas?[i].claimed = true
        save()
    }

    /// Reads the engine's holdings and keeps them; a failed read keeps the last.
    /// One read at a time: Holdings' Private and Tokens both ask.
    private var reading = false

    @discardableResult
    func refresh() async -> Bool {
        guard !reading else { return false }
        reading = true
        defer { reading = false }
        do {
            let address = try await AztecEngine.shared.accountAddress()
            guard let rows = try await AztecEngine.shared.call("holdings") as? [[String: Any]] else { return false }
            // Another account's reading is never this one's last.
            let another = setAside(for: address)
            let read = Self.kept(another ? [] : snapshot.holdings, under: rows.compactMap(Self.holding))
            // A claim that landed while Casberi was away is found before a
            // rise is called a payment.
            if !another, snapshot.readAt != nil, !Self.risen(before: snapshot.holdings, after: read.rows, expected: expectedIn).isEmpty {
                await ShieldBridge.findClaimed()
            }
            let before = another || snapshot.readAt == nil ? nil : snapshot.holdings
            snapshot.address = address
            snapshot.holdings = read.rows
            if let before { noticeIncoming(before: before, after: snapshot.holdings, whole: read.whole) }
            if read.whole || snapshot.readAt == nil { snapshot.readAt = Date() }
            if snapshot.holdings.contains(where: \.isHeld) { snapshot.used = true }
            save()
            return true
        } catch {
            NSLog("aztecEngine| holdings | kept the last reading: %@", error.localizedDescription)
            return false
        }
    }

    /// **THE ENGINE STARTS BEFORE IT IS ASKED (user, 2026-11-09:
    /// "start engine early: ok, lets do that").** A cold engine took 51 s to
    /// name the account (measured 2026-11-08 on the simulator), so the row,
    /// Move's Aztec line and an Aztec app in the browser waited on it. The app
    /// coming back, or the Wallet opening (`MoveWarm`, at most once a minute),
    /// starts it and reads the account once the launch has drawn and no finger
    /// is down. Only on an iPhone with Your account (the prover; the
    /// "have it"), never in the demo; a read under way is joined, not doubled.
    func warm() {
        guard YourAccountKey.address != nil, AztecProver.isAvailable, !DemoMode.isActive, !reading else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            await GestureGate.idle()
            guard !DemoMode.isActive else { return }
            await refresh()
            // A deposit Aztec has carried is claimed here, without Move
            // being opened for it.
            await AztecArrivals.settle()
            // A send Casberi closed on, dropped by Aztec, is not said as sent.
            await AztecMove.askUnseen()
            // A send out that can now be finished is said.
            await AztecArrivals.tellReadyExits()
        }
    }

    /// **A PULL ON THE WALLET ASKS THE ACCOUNT** (user, 2026-11-07: the rain
    /// "should also show the Aztec icon, not just safe"). Reads the holdings
    /// again and their prices, whatever the last reading's age, and says
    /// whether the account was asked, which is when its tile falls (since
    /// the rain is the apps the pull asks). The demo's account is sample data
    /// and reads nothing, as every demo seat rains and reads nothing; a build
    /// with no prover (the Mac) cannot ask, so it rains no Aztec.
    func pull() -> Bool {
        // Read only an account the engine has run for once: a pull
        // never starts it cold for someone who has not opened Aztec.
        guard isShown, shown.used || addressKnown else { return false }
        if DemoMode.isActive { return true }
        guard AztecProver.isAvailable else { return false }
        Task { @MainActor in
            await refresh()
            _ = await walletHolding()
        }
        return true
    }

    private static func holding(_ row: [String: Any]) -> Holding? {
        guard let kind = (row["kind"] as? String).flatMap(Holding.Kind.init), let address = row["address"] as? String else { return nil }
        return Holding(kind: kind, address: address,
                       name: row["symbol"] as? String ?? row["name"] as? String ?? AddressTail.short(address),
                       decimals: row["decimals"] as? Int,
                       privateUnits: row["private"] as? String,
                       publicUnits: row["public"] as? String,
                       ids: row["ids"] as? [String], more: row["more"] as? Bool)
    }

    /// **A READING BELONGS TO ITS ROLLUP (aztec-experience-spec item 10,
    /// 2026-12-18).** Aztec's PXE already keeps one store per chain and
    /// rollup; this reading did not. A new rollup (v7) opens new accounts, so
    /// the last reading is set aside under its rollup's name, never shown as
    /// this one's. What lives on Ethereum (exits to finish, moves in on their
    /// way) is kept: it is still yours to finish there.
    func onRollup(chainId: String, version: String) {
        let now = "\(chainId):\(version)"
        guard snapshot.rollup != now else { return }
        if let was = snapshot.rollup {
            if let data = try? JSONEncoder().encode(snapshot) {
                DefaultsWrite.set(data, forKey: "\(Self.key).\(was)")
            }
            NSLog("aztecEngine| rollup | moved from %@ to %@; reading set aside", was, now)
            var fresh = Snapshot()
            fresh.exits = snapshot.exits
            fresh.underway = snapshot.underway
            snapshot = fresh
            AztecMove.forgetUnseen()
        }
        snapshot.rollup = now
        save()
    }

    /// The engine answers for another account than the one last read: this
    /// phone's root is no longer the one that made it. What was known of that
    /// account is set aside under its address, never written over.
    private func setAside(for address: String) -> Bool {
        guard let was = snapshot.address, was.lowercased() != address.lowercased() else { return false }
        if let data = try? JSONEncoder().encode(snapshot) {
            DefaultsWrite.set(data, forKey: "\(Self.key).\(was.lowercased())")
        }
        privateLog("aztecEngine| account | %@ is now %@; reading set aside", AddressTail.short(was), AddressTail.short(address))
        return true
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        DefaultsWrite.set(data, forKey: Self.key)
    }

    /// When what the screens draw was read: nil in the demo and before a
    /// first reading. Home dates a stale line by it.
    var shownReadAt: Date? { shown.readAt }
}
