import Foundation
import Observation

/// **LEND, IN MOVE.** The sentence's state: which market (a
/// token on a network), how much, and whether it lends or takes back. The
/// calls are `AaveLend`'s, checked by `AaveLend.checked`, and go through your
/// account's one simulated path (`YourAccountChain.lendCalls`): run against
/// the real state as the account, then one Face ID operation. Nothing that
/// fails the simulation is signed.
///
/// Reads, per market, at once: what the account holds, what it has lent
/// (the aToken's balance, interest included) and Aave's supply rate. The
/// pinned aToken is held to the reserve's own; a market whose reserve names
/// another is not offered.
@MainActor
@Observable
final class LendMove {

    enum Mode: Equatable { case lend, takeBack }

    enum Stage: Equatable {
        case reading
        case ready
        case working(YourAccountChain.Stage)
        case done(String)
        case failed(String)
    }

    typealias Market = AaveLend.Market

    var mode: Mode
    var stage: Stage = .reading
    var chainId = 8453
    var symbol = "USDC"
    /// The amount picked, as typed ("500"); nil until one is.
    var amount: String?
    /// Everything there is: the whole balance (lend) or all that is lent.
    var all = false

    /// Base units, decimal, by `key(market)`.
    private(set) var held: [String: String] = [:]
    private(set) var lent: [String: String] = [:]
    /// **ROUND-UPS IS NOT LENT.** What Round-ups keeps in Aave's
    /// USDC on Base, split off the account's aUSDC there: never mixed into
    /// what you lent, held as its own row in Holdings, whose page withdraws
    /// it by itself (`pot`).
    private(set) var roundUps = "0"
    private(set) var rates: [String: Double] = [:]
    /// USD per unit by lower-cased symbol, for every market's token: Holdings'
    /// Lent rows draw dollars off these, never Private's prices, which only
    /// name what is held privately.
    private(set) var prices: [String: Double] = [:]
    /// The markets whose reserve did not name the pinned aToken.
    private(set) var refused: Set<String> = []
    /// ETH kept back for the operation's fee, per network (base units).
    private(set) var reserve: [Int: String] = [:]
    /// Each network's gas price, wei, for the cost line.
    private(set) var gasPriceWei: [Int: Decimal] = [:]

    // MARK: - Olla

    /// stAZTEC held, base units.
    private(set) var ollaShares = "0"
    /// What one stAZTEC is worth in AZTEC, base units: `convertToAssets(1e18)`.
    private(set) var ollaRate: String?
    /// Requests filed and not yet claimed: waiting, or ready to claim.
    private(set) var ollaRequests: [OllaStake.Request] = []
    /// Anything at Olla: staked, or on its way back.
    var anyOlla: Bool { (Decimal(string: ollaShares) ?? 0) > 0 || !ollaRequests.isEmpty }
    var ollaReady: [OllaStake.Request] { ollaRequests.filter(\.ready) }
    var ollaWaiting: [OllaStake.Request] { ollaRequests.filter { !$0.ready } }

    /// The AZTEC asked back, ready or still waiting, base units.
    func ollaBack(ready: Bool) -> String {
        let sum = ollaRequests.filter { $0.ready == ready }.reduce(Decimal(0)) { $0 + (Decimal(string: $1.assets) ?? 0) }
        return Self.digits(sum)
    }

    /// **CLAIM IS THE ACT** while Withdraw stands on Olla with a request
    /// ready: the deck claims it before anything else is asked back.
    var claims: Bool { mode == .takeBack && market?.place == .olla && !ollaReady.isEmpty }

    /// stAZTEC a withdrawal of the picked amount burns: every share for all,
    /// else the amount at today's price, never more than is held.
    var ollaSharesAsked: String? {
        guard let units else { return nil }
        if all { return ollaShares }
        guard let rate = ollaRate, let s = OllaStake.shares(forAssets: units, rate: rate),
              let d = Decimal(string: s), let held = Decimal(string: ollaShares) else { return nil }
        return Self.digits(min(d, held))
    }

    /// Below Olla's least request (100 stAZTEC): said, and nothing is signed.
    var ollaUnderMinimum: Bool {
        guard mode == .takeBack, !claims, market?.place == .olla, let s = ollaSharesAsked.flatMap({ Decimal(string: $0) }) else { return false }
        return s < OllaStake.minimumShares
    }

    /// Opened from a lent row (`opens`): its market, once.
    init(mode: Mode = .lend, opens: Bool = false) {
        self.mode = mode
        self.home = !opens
        self.onRow = opens
        if opens, let at = Self.opening {
            chainId = at.chainId
            symbol = at.symbol
            Self.opening = nil
            named = true
            pot = Self.openingPot
        }
        if opens { Self.openingPot = false }
    }
    /// **ROUND-UPS' OWN MONEY.** Opened from Round-ups' page, Withdraw takes
    /// what Round-ups set aside, never what you lent beside it in the same
    /// market, and the count comes down by it.
    private(set) var pot = false
    /// The deck `opening` names is Round-ups'.
    static var openingPot = false
    /// The token a card held on Home named: Deposit opens asking where, and
    /// takes this token from the place picked.
    var wanted: String?
    /// A market was tapped, so nothing but a pick moves off it (`settle`).
    private var named = false

    /// **EARN OPENS ON YOUR MONEY.** Earn's first page is what
    /// is earning and where more could; a deck opened on one position (a
    /// lent row in Holdings) skips it.
    var home: Bool
    /// Opened on one position: back leaves Earn, as there is no home under it.
    let onRow: Bool

    /// **A MOVE GOING ON BEHIND ITS SHEET.** Kept here while the
    /// capsule draws it, so its task and its words outlive the sheet.
    static var kept: LendMove?
    /// Closes the sheet; nil where Earn is a page, which stays.
    var onAway: (() -> Void)?
    /// Face ID asked at the tap has passed: the foot no longer asks for it.
    private(set) var faceIDPassed = false

    /// Holdings' reading of your account's lent money, kept between visits.
    static let holdings = LendMove(mode: .takeBack)

    // MARK: - In the Wallet's number

    /// Lent's one position in the portfolio, as Private's is: one block in
    /// the box and one share of the total, never folded into the token it
    /// is, so Tokens, Lent and Private add up to the number above them.
    static let walletSymbol = WalletPortfolio.lentSymbol
    static let holderID = "lent"

    /// What is lent in dollars: every market priced, and Round-ups (USDC,
    /// a dollar each). Nil while a lent market has no price, so the head
    /// and the total never state part of it as all of it.
    func lentUSD() -> Double? {
        var usd = RoundUpsPot.dollars(roundUps)
        for m in AaveLend.markets {
            let units = (Decimal(string: lent[Self.key(m)] ?? "0") ?? 0) + (m.place == .olla ? ollaOwes : 0)
            guard units > 0 else { continue }
            guard let price = prices[m.symbol.lowercased()] else { return nil }
            usd += NSDecimalNumber(decimal: units / pow(10, m.decimals)).doubleValue * price
        }
        return usd
    }

    /// What Olla owes back, ready or not, base units: yours, as the stake is.
    private var ollaOwes: Decimal {
        [ollaBack(ready: true), ollaBack(ready: false)].compactMap { Decimal(string: $0) }.reduce(0, +)
    }

    /// What you have in a market, base units; nil unread. What Olla owes
    /// back counts with what it stakes: a row that said only the stake said
    /// "$0.00" over AZTEC on its way back. The stake unread, the part coming
    /// back is never said as all of it.
    func there(_ m: Market) -> String? {
        guard let stays = lent[Self.key(m)], let units = Decimal(string: stays) else { return nil }
        return m.place == .olla && !ollaRequests.isEmpty ? Self.digits(units + ollaOwes) : stays
    }

    /// Whether nothing in a market is a fact: at Olla the requests were
    /// heard too, or AZTEC on its way back would read as none.
    func emptyIsKnown(_ m: Market) -> Bool { there(m) != nil && (m.place != .olla || ollaHeard) }

    /// Olla's stake and its requests were both heard.
    private(set) var ollaHeard = false

    /// Whether the last read heard every market's aToken balance: only then
    /// is an empty market "nothing lent" rather than "not reached".
    private(set) var lentAnswered = false

    /// **LENT STANDS ON ITS LAST READING (as a wallet does).**
    /// What was lent, in dollars, when every market last answered and was
    /// priced, kept on the phone per account; a read that misses a market, or
    /// a price, stands on it, dated, for up to three days. Never zero for
    /// "not reached": a relaunch with Aave unreachable kept the total short by
    /// everything lent and said nothing.
    struct Reading: Codable, Equatable {
        let account: String
        let usd: Double
        let at: Date
        /// The market most of it sat in (`LendMove.key`), so its row names the
        /// token and its rate, never Aave alone (user, 2026-12-08). Nil on a
        /// reading kept before it was stored.
        var market: String? = nil
        /// That market's rate when it was read, so the row says what it
        /// earns while today's read has not answered.
        var rate: Double? = nil
    }

    private static let readingKey = "lend.lastReading.v1"
    nonisolated static let readingFloor: TimeInterval = 3 * 86_400

    static func lastReading(for account: String, now: Date = .now) -> Reading? {
        guard let data = UserDefaults.standard.data(forKey: readingKey),
              let r = try? JSONDecoder().decode(Reading.self, from: data),
              r.account.lowercased() == account.lowercased(),
              now.timeIntervalSince(r.at) <= readingFloor else { return nil }
        return r
    }

    /// What Lent stands on now: this read when it heard everything (nil when
    /// nothing is lent), else the last reading, with its date.
    func standing(account: String) -> (usd: Double, asOf: Date?, market: String?, rate: Double?)? {
        if lentAnswered, let usd = lentUSD() {
            guard usd > 0 else { return nil }
            let lead = leadMarket()
            return (usd: usd, asOf: nil, market: lead, rate: lead.flatMap { rates[$0] })
        }
        guard let last = Self.lastReading(for: account) else { return nil }
        // Today's rate where this read heard it, else the one kept with it.
        return (usd: last.usd, asOf: last.at, market: last.market,
                rate: last.market.flatMap { rates[$0] } ?? last.rate)
    }

    /// The Aave market holding the most dollars of what this read heard
    /// (`LendMove.key`); nil when none is priced and lent.
    func leadMarket() -> String? {
        AaveLend.markets.filter { $0.place != .olla }.compactMap { m -> (String, Double)? in
            guard let units = Decimal(string: lent[Self.key(m)] ?? "0"), units > 0,
                  let price = prices[m.symbol.lowercased()] else { return nil }
            return (Self.key(m), NSDecimalNumber(decimal: units / pow(10, m.decimals)).doubleValue * price)
        }.max { $0.1 < $1.1 }?.0
    }

    /// Your account's lent money, read fresh, as the portfolio's venue, and
    /// the date it stands on when that is a last reading.
    func walletHolding(account: String) async -> (venues: [(symbol: String, usd: Double, holderID: String, label: String)], asOf: Date?) {
        // **THE TOTAL WAITS TEN SECONDS FOR THIS, NOT THE WHOLE READ (wallet
        // perf, measured on the owner's phone 2026-12-09):** Earn's read is
        // Aave, Olla with its archive call, gas and prices, and it took
        // 82–132 s; the total waited on it while every other part was in by
        // 10 s. Past the bound the total stands on the last reading, dated,
        // and the read finishes behind it for the next pass.
        // **ONLY WHAT IS LENT (2026-12-09, the spec's B):** the total waits
        // on each market's aToken balance, Olla's stake and requests, and
        // prices (`readLent`), never on gas, what is held, the reserves or
        // Olla's 30-day archive call, which only Earn's page and its rates
        // need. Those follow in the whole read, not waited on.
        // **A READING UNDER THREE DAYS OLD STANDS (2026-12-10, measured on
        // the owner's phone):** over Tor, Aave answered in 3.5–5 s and Olla
        // in 5.4, so the total ran out its 5 s bound on every launch. Lent
        // money moves only when you move it, and your own move re-reads it;
        // the holdings window's rule (`HoldingsCache`: ten minutes, dated past
        // one) holds it too. The read still runs, behind, for the next pass.
        if !YourAccountDemo.isDemo(account), let last = Self.lastReading(for: account),
           case let age = Date().timeIntervalSince(last.at), age >= 0, age < Self.freshFor {
            Task {
                await YourAccountChain.$quickRead.withValue(true) { await readLent(account: account) }
                keepReading(account: account)
                await read(account: account)
            }
            guard last.usd > 0 else { return ([], nil) }
            return ([(symbol: Self.walletSymbol, usd: last.usd, holderID: Self.holderID, label: String(localized: "Lent"))],
                    age > Self.stampAfter ? last.at : nil)
        }
        let reading = Task { await YourAccountChain.$quickRead.withValue(true) { await readLent(account: account) } }
        let heard = await Self.within(seconds: Self.totalWait, reading)
        if heard { keepReading(account: account) }
        Task { await reading.value; if !heard { keepReading(account: account) }; await read(account: account) }
        guard let stand = standing(account: account) else { return ([], nil) }
        return ([(symbol: Self.walletSymbol, usd: stand.usd, holderID: Self.holderID, label: String(localized: "Lent"))], stand.asOf)
    }
    /// How long a lent reading stands without the total waiting on a new
    /// one, and past what age it is dated: the holdings window's numbers.
    /// Measured 2026-12-10: past ten minutes the total still waited 4.5 s
    /// here once holdings stood on theirs, so lent stands as holdings do,
    /// up to the reading's own floor, dated past a minute.
    nonisolated static let freshFor: TimeInterval = readingFloor
    nonisolated static let stampAfter: TimeInterval = 60

    /// Keeps what this read heard as the last reading, when it heard it all.
    private func keepReading(account: String) {
        let lead = leadMarket()
        guard lentAnswered, let usd = lentUSD(), !YourAccountDemo.isDemo(account),
              let data = try? JSONEncoder().encode(Reading(account: account, usd: usd, at: .now, market: lead,
                                                            rate: lead.flatMap { rates[$0] } ?? Self.lastReading(for: account)?.rate))
        else { return }
        DefaultsWrite.set(data, forKey: Self.readingKey)
    }

    /// How long the total waits for what is lent (`walletHolding`).
    /// Five seconds, the total's budget (2026-12-09): on the phone the read
    /// ran out the old ten on every launch, so the total waited ten for a
    /// figure that then stood on its last reading anyway. It still does,
    /// dated, and the read lands for the next pass.
    nonisolated static let totalWait: Double = 5

    /// True when `task` finished inside the bound. The task is never
    /// cancelled and never waited past it (a task group would wait for it:
    /// a group returns only once every child has).
    nonisolated static func within(seconds: Double, _ task: Task<Void, Never>) async -> Bool {
        let once = FirstAnswer()
        return await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            Task.detached { await task.value; if once.take() { c.resume(returning: true) } }
            Task.detached { try? await Task.sleep(for: .seconds(seconds)); if once.take() { c.resume(returning: false) } }
        }
    }

    /// The market a lent row opens Take back on.
    static var opening: (chainId: Int, symbol: String)?

    nonisolated static func key(_ m: Market) -> String { "\(m.chainId)|\(m.symbol)" }
    /// Its row in Earn's table.
    nonisolated static func row(_ m: Market) -> String { "earn|" + key(m) }

    var market: Market? { AaveLend.market(chainId: chainId, symbol: symbol) }
    var network: YourAccountOp.Network? { YourAccountOp.networks.first { $0.chainId == chainId } }
    var acting: Bool { if case .working = stage { true } else { false } }

    /// What the amount may come out of: held (less ETH's fee reserve) to
    /// lend, lent to take back.
    func available(_ m: Market) -> String? {
        switch mode {
        case .lend:
            guard let have = held[Self.key(m)] else { return nil }
            guard m.native else { return have }
            let keep = Decimal(string: reserve[m.chainId] ?? "0") ?? 0
            let left = (Decimal(string: have) ?? 0) - keep
            return left > 0 ? Self.digits(left) : "0"
        case .takeBack:
            // Claiming takes every ready request, whatever was typed.
            if m.place == .olla, claims { return ollaBack(ready: true) }
            if pot { return roundUps }
            return lent[Self.key(m)]
        }
    }

    /// The amount in base units: what was picked, or all of what is available.
    var units: String? {
        guard let m = market else { return nil }
        if claims { return available(m).flatMap { $0 == "0" ? nil : $0 } }
        if all { return available(m).flatMap { $0 == "0" ? nil : $0 } }
        return amount.flatMap { PrivateMoney.baseUnits($0, decimals: m.decimals) }
    }

    /// "500 USDC", "0.0842 ETH": what the sentence says it moves.
    var figure: String {
        guard let m = market else { return symbol }
        guard let units else { return "0 \(m.symbol)" }
        // A claim is Olla's figure, not one typed: whole AZTEC, rounded down
        // (it pays at least this), never six places of false precision.
        if claims, let d = Decimal(string: units) {
            var whole = d / pow(10, m.decimals), rounded = Decimal()
            NSDecimalRound(&rounded, &whole, 0, .down)
            return "\(rounded.formatted(.number.precision(.fractionLength(0)))) \(m.symbol)"
        }
        return PrivateMoney.figure(units, decimals: m.decimals, symbol: m.symbol)
    }

    func pick(_ step: String?, all: Bool) {
        self.amount = step
        self.all = all
    }

    // MARK: - In dollars, as every Move sentence says them

    /// A market's token amount, base units, in dollars.
    func dollars(_ units: String, in m: Market) -> Double? {
        guard let price = prices[m.symbol.lowercased()], let u = Decimal(string: units) else { return nil }
        return NSDecimalNumber(decimal: u / pow(10, m.decimals)).doubleValue * price
    }

    static func usd(_ value: Double) -> String {
        value.formatted(.currency(code: "USD").precision(.fractionLength(2)))
    }

    /// "$250.00" (or "0.08 ETH" with no price): what the amount may come out
    /// of, the You have fact's value.
    var haveFigure: String? {
        guard let m = market, let have = available(m) else { return nil }
        return dollars(have, in: m).map(Self.usd) ?? PrivateMoney.figure(have, decimals: m.decimals, symbol: m.symbol)
    }

    /// Half of what is available, in the token's own places, rounded down;
    /// nil when there is nothing to halve.
    var half: String? {
        guard let m = market, let have = available(m).flatMap({ Decimal(string: $0) }), have > 1 else { return nil }
        var raw = have / 2 / pow(10, m.decimals), cut = Decimal()
        NSDecimalRound(&cut, &raw, min(m.decimals, 6), .down)
        return cut > 0 ? NSDecimalNumber(decimal: cut).stringValue : nil
    }

    /// A lend's gas with the account's own calls around it: 246K measured
    /// for ETH (the reserve's own figure, above), rounded.
    static let gas = 250_000

    /// What it costs: the network's gas from your account. Aave takes
    /// nothing to lend or take back. nil without the gas price or ETH's.
    var cost: PrivateCost? {
        guard units != nil, let price = gasPriceWei[chainId], let eth = prices["eth"] else { return nil }
        let usd = NSDecimalNumber(decimal: Decimal(Self.gas) * price / pow(10, 18)).doubleValue * eth
        // The part's figure is the total's own words: one part, one figure,
        // never "under $0.01" over "about $0.00" (user, 2026-11-21).
        let figure = PrivateCost(usd: usd, parts: []).amount
        return PrivateCost(usd: usd, parts: [.init(words: String(localized: "Gas from your account"), figure: figure)])
    }

    /// The step rows' plan: signed, sent on this network.
    var plan: PrivateSendSteps.Plan {
        .signed(chainId == 1 ? .ethereum : .base)
    }

    /// Any market where something is lent: Holdings' rows, and whether Take
    /// back has anything to say.
    var anyLent: Bool { lent.values.contains { (Decimal(string: $0) ?? 0) > 0 } || !ollaRequests.isEmpty }

    // MARK: - Reading

    /// The account the last finished read was of: a reading stands for it.
    private(set) var readFor: String?

    func read(account: String) async {
        if case .working = stage { return }
        // **EARN OPENS ON HOME'S READING (2026-11-27, user: "earn takes a
        // while to read").** Home reads the same markets for the same account
        // into `holdings`; a new deck stands on that reading at once and this
        // read replaces its figures as they land, never "Reading…" over a page
        // the phone already knows.
        if readFor != account, self !== Self.holdings, Self.holdings.readFor == account {
            take(Self.holdings)
            settle()
        }
        // A refresh keeps the deck as it stands: the pick, the keys, the act.
        let refreshing = stage == .ready && readFor == account
        if !refreshing { stage = .reading }
        async let priced = MainnetPrices.prices(for: AaveLend.markets.map(\.symbol))
        if YourAccountDemo.isDemo(account) {
            readDemo()
        } else {
            await readChain(account: account)
        }
        let found = await priced
        if found != prices { prices = found }
        readFor = account
        if stage == .reading { settle() }
    }

    /// Another deck's reading of the same account, figures only: the mode
    /// and the pick stay this deck's.
    private func take(_ other: LendMove) {
        held = other.held
        lent = other.lent
        roundUps = other.roundUps
        rates = other.rates
        prices = other.prices
        refused = other.refused
        reserve = other.reserve
        gasPriceWei = other.gasPriceWei
        ollaShares = other.ollaShares
        ollaRate = other.ollaRate
        ollaRequests = other.ollaRequests
        lentAnswered = other.lentAnswered
        ollaHeard = other.ollaHeard
        basesKept = other.basesKept
        readFor = other.readFor
    }

    /// After a read or a pick: the first market with something to move,
    /// ready either way (an empty market says so in its line).
    ///
    /// Opened on one position it stays there (2026-12-22, found by the
    /// pretend-money run): a reading minutes old said $0 on Base, and a tap on
    /// Base's row moved the USDC on Ethereum.
    func settle() {
        if !named, let m = market, !(Decimal(string: available(m) ?? "0") ?? 0 > 0) {
            if let first = AaveLend.markets.first(where: { (Decimal(string: available($0) ?? "0") ?? 0) > 0 && !refused.contains(Self.key($0)) }) {
                chainId = first.chainId
                symbol = first.symbol
            }
        }
        // No amount is picked for you: the deck opens on the keys (a ruling,
        // item 4, the ladder that pre-picked one is deleted).
        stage = .ready
    }

    /// What the total needs and nothing else: what each market has lent,
    /// Olla's stake and requests, and prices (`walletHolding`).
    func readLent(account: String) async {
        async let priced = MainnetPrices.prices(for: AaveLend.markets.map(\.symbol))
        if YourAccountDemo.isDemo(account) {
            readDemo()
        } else {
            let t0 = Date()
            async let aave = Self.timed("aave", t0) { await Self.readAave(account: account, lentOnly: true) }
            async let ollaHeard = readOllaTimed(account: account, t0)
            apply(await aave, ollaAnswered: await ollaHeard, account: account)
        }
        let t1 = Date()
        let found = await priced
        if WalletPerf.logs { NSLog("walletPerf| lent prices waited=%d", Int(Date().timeIntervalSince(t1) * 1000)) }
        if found != prices { prices = found }
    }

    /// Each branch of the lent read, timed for `-walletPerf` (2026-12-10:
    /// the total's 5 s bound ran out on every phone launch; which branch?).
    private nonisolated static func timed<T: Sendable>(_ name: String, _ t0: Date, _ work: @Sendable () async -> T) async -> T {
        let value = await work()
        if WalletPerf.logs { NSLog("walletPerf| lent %@ ms=%d", name, Int(Date().timeIntervalSince(t0) * 1000)) }
        return value
    }
    private func readOllaTimed(account: String, _ t0: Date) async -> Bool {
        let heard = await readOlla(account: account)
        if WalletPerf.logs { NSLog("walletPerf| lent olla ms=%d", Int(Date().timeIntervalSince(t0) * 1000)) }
        return heard
    }

    private func readDemo() {
        for m in AaveLend.markets {
            let net = YourAccountOp.networks.first { $0.chainId == m.chainId }
            let token = m.native ? YourAccountOp.eth : net.map(YourAccountOp.dollar(on:))
            held[Self.key(m)] = net.flatMap { n in YourAccountDemo.held(on: n).first { $0.token == token }?.units } ?? "0"
            lent[Self.key(m)] = m.chainId == 8453 && !m.native ? "150000000" : "0"
        }
        roundUps = RoundUpsPot.demoPot
        readOllaDemo()
        #if DEBUG
        // `-earnSample dust`: what a real account holds and the demo never
        // did, dust in Aave and AZTEC that is all on its way back.
        if UserDefaults.standard.string(forKey: "earnSample") == "dust", let olla = AaveLend.olla {
            lent["8453|USDC"] = "22"
            (ollaShares, lent[Self.key(olla)]) = ("0", "0")
            ollaRequests = [OllaStake.Request(id: "17", ready: false, shares: "1000000000000000000000", assets: "1091078987799669200000")]
        }
        #endif
        (lentAnswered, ollaHeard) = (true, true)
        rates = ["8453|USDC": 0.0508, "8453|ETH": 0.0143, "1|USDC": 0.0379, "1|ETH": 0.0145, "1|AZTEC": 0.31]
        reserve = [8453: "100000000000000", 1: "1000000000000000"]
        gasPriceWei = [8453: 6_000_000, 1: 400_000_000]
    }

    private func readChain(account: String) async {
        // **EVERY READ AT ONCE (2026-11-27).** Aave's markets, Olla and each
        // network's gas price need no other's answer. Asked round after round
        // (Aave, then Olla's block and its archive call, then Base's gas, then
        // Ethereum's) they were five round trips over Tor before the deck drew;
        // at once, the deck waits on the slowest branch alone.
        async let aave = Self.readAave(account: account)
        async let ollaHeard = readOlla(account: account)
        async let ollaYield = readOllaYield()
        async let gas = Self.gasPrices()
        apply(await aave, ollaAnswered: await ollaHeard, account: account)
        await ollaYield
        for (id, price) in await gas {
            // Twice today's price for the most a lend of ETH has taken with
            // the account's own calls around it (246k measured, 600k kept).
            reserve[id] = Self.digits(price * 600_000 * 2)
            gasPriceWei[id] = price
        }
    }

    /// One Aave read and Olla's answer into the deck: what is lent, held,
    /// refused and earning, and whether every market answered.
    private func apply(_ found: [Read], ollaAnswered: Bool, account: String) {
        ollaHeard = ollaAnswered
        // Every market's aToken balance heard, or the reading is partial.
        lentAnswered = found.count == AaveLend.markets.filter({ $0.place == .aave }).count && found.allSatisfy { $0.lent != nil }
            && ollaAnswered
        for r in found {
            guard let m = AaveLend.markets.first(where: { Self.key($0) == r.key }) else { continue }
            // A reserve that names another aToken is not the market this was
            // built for: offered nowhere, signed for never.
            if let a = r.aToken, a.lowercased() != m.aToken { refused.insert(r.key) } else { refused.remove(r.key) }
            if let h = r.held { held[r.key] = h }
            if let l = r.lent {
                if let pot = RoundUpsPot.market, r.key == Self.key(pot) {
                    // Held to the chain: a pot larger than what is there is cut to it.
                    let on = RoundUps.setting.on
                    let parts = RoundUpsPot.split(aBalance: l, pot: RoundUpsPot.counted(pot: RoundUpsPot.pot, on: on))
                    // Never while change carried from another network may still be on its way.
                    if on, parts.roundUps != RoundUpsPot.pot, RoundUpsPot.mayHeal(carriedAt: RoundUpsPot.carriedAt) {
                        RoundUpsPot.pot = parts.roundUps
                        SpendingReading.shared.rereadRoundUps()
                    }
                    roundUps = parts.roundUps
                    lent[r.key] = parts.lent
                } else {
                    lent[r.key] = l
                }
            }
            if let rate = r.rate { rates[r.key] = rate }
        }
        var heard = Set(found.filter { $0.lent != nil }.map(\.key))
        if ollaAnswered, let olla = AaveLend.olla { heard.insert(Self.key(olla)) }
        noteBases(account: account, heard: heard)
        Earned.shared.note(lend: self)
    }

    private typealias Read = (key: String, held: String?, lent: String?, rate: Double?, aToken: String?)

    /// Per Aave market, at once: what the account holds, what it has lent
    /// and the reserve (the rate, the aToken).
    private nonisolated static func readAave(account: String, lentOnly: Bool = false) async -> [Read] {
        await withTaskGroup(of: Read.self) { group in
            for m in AaveLend.markets where m.place == .aave {
                guard let net = YourAccountOp.networks.first(where: { $0.chainId == m.chainId }) else { continue }
                group.addTask {
                    let token = m.native ? YourAccountOp.eth : YourAccountOp.Token(symbol: m.symbol, decimals: m.decimals, contract: m.asset)
                    // Lent only: the aToken balance, no holding or reserve.
                    async let have = lentOnly ? nil : YourAccountChain.balance(net, token, of: account)
                    async let given = Self.call(net, to: m.aToken, data: AaveLend.lentCall(account: account))
                    async let reserve = lentOnly ? nil : Self.call(net, to: m.pool, data: AaveLend.reserveDataCall(m))
                    let r = await reserve
                    return (Self.key(m), await have, await given.map(AaveLend.decimal(hex:)),
                            r.flatMap(AaveLend.apy(reserveData:)), r.flatMap(AaveLend.aToken(reserveData:)))
                }
            }
            var out: [Read] = []
            for await r in group { out.append(r) }
            return out
        }
    }

    /// Each Lend network's gas price, wei, at once.
    private nonisolated static func gasPrices() async -> [(Int, Decimal)] {
        await withTaskGroup(of: (Int, Decimal)?.self) { group in
            for id in AaveLend.chainIds {
                guard let net = YourAccountOp.networks.first(where: { $0.chainId == id }) else { continue }
                group.addTask {
                    guard let hex = try? await YourAccountChain.rpc(net, "eth_gasPrice", []) as? String,
                          let price = Decimal(string: AaveLend.decimal(hex: hex)) else { return nil }
                    return (id, price)
                }
            }
            var out: [(Int, Decimal)] = []
            for await r in group { if let r { out.append(r) } }
            return out
        }
    }

    private nonisolated static func call(_ net: YourAccountOp.Network, to: String, data: String?) async -> String? {
        guard let data, let bytes = SafeABI.hexBytes(data) else { return nil }
        guard let answer = try? await YourAccountChain.ethCall(net, to: to, data: bytes), answer.count > 2 else { return nil }
        return answer
    }

    // MARK: - Acting

    /// The move in one sentence: Face ID asks it, and the bar on Home says it.
    func sentence(_ m: Market) -> String {
        switch (m.place, mode) {
        case (.olla, _) where claims: String(localized: "Claim \(figure) from Olla")
        case (.olla, .lend): String(localized: "Deposit \(figure) on Olla")
        case (.olla, .takeBack): String(localized: "Withdraw \(figure) from Olla")
        case (.aave, .lend): String(localized: "Deposit \(figure) on Aave")
        case (.aave, .takeBack): String(localized: "Withdraw \(figure) from Aave")
        }
    }

    func run(account: String) async {
        guard stage == .ready, let m = market, let net = network, let units else { return }
        if YourAccountDemo.isDemo(account) {
            stage = .failed(YourAccountDemo.actsLater)
            return
        }
        guard !refused.contains(Self.key(m)) else {
            stage = .failed(String(localized: "Casberi doesn't know Aave's \(m.symbol) market on \(m.network). Nothing signed."))
            return
        }
        if ollaUnderMinimum {
            stage = .failed(String(localized: "Olla takes back 100 stAZTEC or more"))
            return
        }
        let calls: [AaveLend.Call]? = if m.place == .olla {
            ollaCalls(units, account: account)
        } else {
            switch mode {
            case .lend: AaveLend.lend(units, in: m, account: account)
            // All of Round-ups: Aave's `max`, its last interest too, only
            // where you lend nothing beside it.
            case .takeBack where pot: AaveLend.takeBack(units, all: all && lent[Self.key(m)] == "0", in: m, account: account)
        // All of what you lent, never Round-ups beside it: Aave's `max` only
        // where Round-ups holds nothing in this market.
            case .takeBack: AaveLend.takeBack(units, all: all && !(RoundUpsPot.market == m && roundUps != "0"), in: m, account: account)
            }
        }
        guard let calls, AaveLend.checked(calls, in: m, account: account) else {
            stage = .failed(MoveFailure.words(String(localized: "This could not be written"), moved: .nothing,
                                              next: String(localized: "Try again")))
            return
        }
        // Round-ups leaves Aave one way at a time: not while it is moving to
        // Privacy Pools, and no payment starts that move while this is out.
        if pot {
            guard !RoundUpsPot.moving else {
                stage = .failed(String(localized: "Moving to Privacy Pools…"))
                return
            }
            RoundUpsPot.moving = true
            RoundUpsPot.sending = true
        }
        defer {
            if pot {
                RoundUpsPot.moving = false
                RoundUpsPot.sending = false
            }
        }
        // What the toast says once it lands behind the sheet.
        let landed: String = switch (m.place, mode) {
        case (.olla, _) where claims: String(localized: "Claimed from Olla")
        case (.olla, .lend): String(localized: "Deposited on Olla")
        case (.olla, .takeBack): String(localized: "Asked Olla for it back")
        case (.aave, .lend): String(localized: "Deposited on Aave")
        case (.aave, .takeBack): String(localized: "Withdrawn from Aave")
        }
        let reason = sentence(m)
        // The rows in the foot, as every Move sentence has.
        let steps = PrivateSendSteps.shared
        let started = steps.begin(.move, plan: plan, from: .earn)
        stage = .working(.preparing)
        // **BEHIND ITS SHEET ONCE FACE ID HAS ANSWERED (user:
        // "make sure the same happens for the others too aave etc"):**
        // nothing after asks anyone; the shell's capsule says the rest, the
        // toast the end.
        let goAway = {
            if Self.kept !== self, let onAway = self.onAway, steps.sendAway(from: .earn, landed: landed) {
                Self.kept = self
                onAway()
            }
        }
        // **FACE ID AT THE TAP, AS SEND ASKS IT:** asked
        // beside the reads, so "Preparing" is not waited through on the
        // sheet; the operation's signature takes what it passed.
        faceIDPassed = false
        let unlock = YourAccountKey.unlockAhead(reason: reason)
        defer {
            unlock?.context.invalidate()
            faceIDPassed = false
        }
        let followed = YourAccountChain.Followed()
        let work = Task {
            try await YourAccountChain.$following.withValue(followed) {
                try await YourAccountKey.$ahead.withValue(unlock) {
                    try await YourAccountChain.lendCalls(calls.map { ($0.to, $0.data, $0.value) }, on: net, reason: reason) { s in
                        await MainActor.run {
                            self.stage = .working(s)
                            // Behind its sheet, the marks go to the capsule's run.
                            let away: PrivateSendSteps.Source? = Self.kept === self ? .earn : nil
                            switch s {
                            case .signing, .cosigning: steps.mark(.signing, from: away)
                            case .sending, .landing:
                                steps.mark(.sent, from: away)
                                goAway()
                            case .preparing: break
                            }
                        }
                    }
                }
            }
        }
        // Handed over and not known to have ended: `PublicPending` asks until
        // the chain says, as it does for a send. A deposit counts in the basis
        // now, or landing late it would read as money earned; one that never
        // lands comes back off (`noteBases`). A part taken back leaves the basis
        // only once it lands (`tookBack`).
        func follow() {
            guard let id = followed.id else { return }
            if mode == .lend || pot { moved(m, units: units, account: account) }
            PublicPending.shared.add(.init(id: id, chainId: net.chainId, account: account,
                                           nonceKey: SafeABI.hex(followed.nonceKey), nonce: followed.nonce, at: Date(),
                                           swap: false, usd: 0, feeOnly: true, before: nil, started: started, earn: true,
                                           took: mode == .takeBack && !pot && !self.all && !claims ? [Self.basisID(account, m), units] : nil))
        }
        // Face ID's answer, as it comes: passed closes the sheet; turned
        // down ends the move where it is.
        if let unlock {
            Task { @MainActor in
                guard await unlock.passed() else { work.cancel(); return }
                guard case .working = self.stage else { return }
                self.faceIDPassed = true
                DSHaptic.tap()
                goAway()
            }
        }
        do {
            let sent = try await work.value
            switch sent.outcome {
            case .landed(let tx, _): steps.finish(from: .earn, started: started); moved(m, units: units, account: account); stage = .done(tx ?? "")
                if pot { WalletIngest.readAgainAfterOwnMove(account: account, tx: tx) }
            // Taken and not seen yet: on its way, never stamped.
            case .pending:
                steps.unseen(String(localized: "Not seen yet · checking"), from: .earn, started: started)
                follow()
                stage = .done("")
                // Still kept: found to have failed, its slip opens Earn again.
                return
            case .dryRun: steps.clear(); stage = .ready
            }
            if Self.kept === self { Self.kept = nil }
        } catch let failure as YourAccountChain.Failure {
            // Behind its sheet, the capsule turns amber and keeps this deck
            // to open again (`PrivateStepRows`).
            // A refusal after the hand-off may still land (`afterSending`).
            let words = unlock?.refused == true ? String(localized: "Not sent")
                : MoveFailure.words(failure.message, moved: failure.afterSending ? .maybe : .nothing, next: failure.next)
            steps.fail(words, from: .earn, started: started, complete: true)
            if failure.afterSending { follow() }
            stage = .failed(words)
        } catch {
            // Face ID turned down at the tap: nothing was signed.
            // Never the system's own sentence ("The operation couldn't be
            // completed…"): what happened, in the page's words.
            // Anything else may have stopped after the hand-off: the step
            // it reached says which (`MoveFailure`).
            let raw = unlock?.refused == true ? String(localized: "Not sent") : String(localized: "Couldn't finish")
            // The one step (best-wallet spec 5): an unfinished deposit or
            // withdrawal is tried again; Face ID's Not sent needs none.
            let next = unlock?.refused == true ? nil : String(localized: "Try again")
            steps.fail(raw, from: .earn, started: started, next: next)
            follow()
            let words = steps.shown(MoveFailure.words(raw, moved: .nothing, next: next))
            stage = .failed(words)
        }
    }

    // MARK: - Olla's reads and calls

    /// Olla's calls for this move: claim what is ready, deposit at no less
    /// than 0.5% under today's price, or ask the shares back.
    private func ollaCalls(_ units: String, account: String) -> [AaveLend.Call]? {
        if claims { return OllaStake.claim(ollaReady.map(\.id)) }
        switch mode {
        case .lend:
            guard let rate = ollaRate, let least = OllaStake.minShares(forAssets: units, rate: rate) else { return nil }
            return OllaStake.deposit(units, minShares: least, account: account)
        case .takeBack:
            return ollaSharesAsked.flatMap { OllaStake.requestBack($0, account: account) }
        }
    }

    /// AZTEC held, stAZTEC and its worth, the price now and 30 days ago, and
    /// every request not yet claimed. True when the stake and the requests
    /// were both heard: only then is "nothing at Olla" a fact.
    private func readOlla(account: String) async -> Bool {
        guard let m = AaveLend.olla, let net = YourAccountOp.networks.first(where: { $0.chainId == m.chainId }) else { return true }
        let token = YourAccountOp.Token(symbol: m.symbol, decimals: m.decimals, contract: m.asset)
        async let have = YourAccountChain.balance(net, token, of: account)
        async let shares = Self.call(net, to: m.aToken, data: OllaStake.balanceCall(account: account))
        async let rate = Self.call(net, to: m.pool, data: OllaStake.assetsCall(shares: OllaStake.oneShare))
        async let ids = Self.call(net, to: m.pool, data: OllaStake.activeRequestsCall(account: account))
        let key = Self.key(m)
        if let h = await have { held[key] = h }
        let now = await rate.flatMap(OllaStake.amount)
        if let now { ollaRate = now }
        let heardShares = await shares.flatMap(OllaStake.amount)
        if let s = heardShares {
            ollaShares = s
            if let r = ollaRate { lent[key] = OllaStake.assets(forShares: s, rate: r) ?? lent[key] }
        }
        guard let list = await ids.flatMap(OllaStake.ids) else { return false }
        // Every request at once, in Olla's order; one unread and the list is partial.
        let answers = await withTaskGroup(of: (Int, OllaStake.Request?).self) { group in
            for (i, id) in list.enumerated() {
                group.addTask {
                    let answer = await Self.call(net, to: m.pool, data: OllaStake.requestCall(id: id))
                    return (i, answer.flatMap { OllaStake.request(id: id, $0) })
                }
            }
            var out = [OllaStake.Request?](repeating: nil, count: list.count)
            for await pair in group { out[pair.0] = pair.1 }
            return out
        }
        let found = answers.compactMap { $0 }
        guard found.count == list.count else { return false }
        ollaRequests = found
        await tellOllaReady(m)
        return heardShares != nil && ollaRate != nil
    }

    /// Olla's rate: today's share price against 30 days back, off an archive
    /// call. Apart from the stake (`readOlla`), which the total waits on and
    /// this never held up again.
    private func readOllaYield() async {
        guard let m = AaveLend.olla, let net = YourAccountOp.networks.first(where: { $0.chainId == m.chainId }) else { return }
        let kept = Self.ollaThen.flatMap { Date.now.timeIntervalSince($0.at) < Self.ollaThenKept ? $0.price : nil }
        async let nowAnswer = Self.call(net, to: m.pool, data: OllaStake.assetsCall(shares: OllaStake.oneShare))
        async let then = Self.rateBack(net, vault: m.pool, kept: kept)
        let now = await nowAnswer.flatMap(OllaStake.amount)
        let old = await then
        if kept == nil, let old { Self.ollaThen = (old, .now) }
        if let now, let old, let apy = OllaStake.apy(now: now, then: old) { rates[Self.key(m)] = apy }
    }

    /// **THE PRICE 30 DAYS BACK, KEPT AN HOUR.** Two round trips in a row (the
    /// head, then an archive call), and it moves with the window's start
    /// alone: an hour is a 720th of the window, under the rate's last place.
    private static var ollaThen: (price: String, at: Date)?
    private static let ollaThenKept: TimeInterval = 3_600

    /// The share price 30 days back, off an archive read: nil where the node
    /// keeps no history, and then no rate is said.
    private nonisolated static func rateBack(_ net: YourAccountOp.Network, vault: String, kept: String?) async -> String? {
        if let kept { return kept }
        guard let headHex = try? await YourAccountChain.rpc(net, "eth_blockNumber", []) as? String,
              let head = Int(AaveLend.decimal(hex: headHex)), head > OllaStake.windowBlocks,
              let data = OllaStake.assetsCall(shares: OllaStake.oneShare) else { return nil }
        let at = "0x" + String(head - OllaStake.windowBlocks, radix: 16)
        guard let answer = try? await YourAccountChain.rpc(net, "eth_call", [["to": vault, "data": data], at]) as? String else { return nil }
        return OllaStake.amount(answer)
    }

    /// **READY TO CLAIM, SAID ONCE:** a request Olla finalized is
    /// told while you are away, once per request.
    private func tellOllaReady(_ m: Market) async {
        guard !DemoMode.isActive else { return }
        let key = "olla.toldReady"
        var told = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
        for r in ollaReady where !told.contains(r.id) {
            told.insert(r.id)
            UserDefaults.standard.set(Array(told), forKey: key)
            let figure = PrivateMoney.figure(r.assets, decimals: m.decimals, symbol: m.symbol)
            await Notifications.outcome(.readyToClaim, id: "olla:" + r.id, place: "Olla",
                                        body: String(localized: "Claim \(figure) from Olla"), mark: "AZTEC", awayOnly: true)
        }
    }

    /// The demo's Olla: AZTEC held and some staked, so Earn lists Olla
    /// under Public as a real stake would; `-ollaSample waiting|ready` on a
    /// simulator adds a request (DEBUG).
    private func readOllaDemo() {
        guard let m = AaveLend.olla else { return }
        let key = Self.key(m)
        ollaRequests = []
        ollaRate = "1091078987799669200"
        held[key] = "12400000000000000000000"
        ollaShares = "4593580000000000000000"
        lent[key] = OllaStake.assets(forShares: ollaShares, rate: ollaRate ?? "0") ?? "0"
        #if DEBUG
        let sample = UserDefaults.standard.string(forKey: "ollaSample") ?? ""
        if sample == "waiting" || sample == "ready" {
            ollaRequests = [OllaStake.Request(id: "17", ready: sample == "ready", shares: "1000000000000000000000",
                                              assets: "1091078987799669200000")]
        }
        #endif
    }

    // MARK: - Earned

    /// **WHAT IT EARNED, AGAINST WHAT WENT IN.** A position's basis is what
    /// it held when this phone first read it, plus what Earn moved in since,
    /// less what it took back; what it holds above that is what it earned.
    /// Kept on the phone per account and market; a claim moves nothing.
    struct Basis: Codable, Equatable {
        var units: String
        let since: Date
    }

    private static let basisKey = "lend.basis.v1"
    /// The bases as last read, so a body never decodes them (build 525).
    private(set) var basesKept: [String: Basis] = [:]

    private static func bases() -> [String: Basis] {
        guard let data = UserDefaults.standard.data(forKey: basisKey),
              let all = try? JSONDecoder().decode([String: Basis].self, from: data) else { return [:] }
        return all
    }

    private func keep(_ all: [String: Basis]) {
        basesKept = all
        if let data = try? JSONEncoder().encode(all) { DefaultsWrite.set(data, forKey: Self.basisKey) }
    }

    private static func basisID(_ account: String, _ m: Market) -> String { account.lowercased() + "|" + key(m) }

    /// Each position read whole: a first sight sets its basis, nothing held
    /// drops it, and a basis above what is held (a move counted that did not
    /// land) comes down to it.
    private func noteBases(account: String, heard: Set<String>) {
        var all = Self.bases()
        let was = all
        // One still on its way is in neither figure for sure: its position waits.
        let out = Set(PublicPending.shared.ops.filter { $0.account.caseInsensitiveCompare(account) == .orderedSame }.map(\.chainId))
        for m in AaveLend.markets where heard.contains(Self.key(m)) && !out.contains(m.chainId) {
            let id = Self.basisID(account, m)
            let held = Decimal(string: lent[Self.key(m)] ?? "0") ?? 0
            guard held > 0 else { all.removeValue(forKey: id); continue }
            if let b = all[id] {
                if let u = Decimal(string: b.units), u > held { all[id]?.units = Self.digits(held) }
            } else {
                all[id] = Basis(units: Self.digits(held), since: .now)
            }
        }
        if all != was { keep(all) } else { basesKept = all }
    }

    /// A deposit adds to the basis; a withdrawal takes from it, all of it
    /// drops it.
    private func moved(_ m: Market, units: String, account: String) {
        guard !claims else { return }
        // Round-ups' money was never in the basis: its own count comes down.
        // One still on its way counts as gone, as a move to Privacy Pools
        // does; if it never lands, the money reads as lent and Withdraw
        // offers it there.
        if pot {
            RoundUpsPot.pot = RoundUpsPot.difference(RoundUpsPot.pot, units)
            RoundUpsPot.stayed = nil
            // Home's row at once: it offered what has just left.
            Self.holdings.roundUps = RoundUpsPot.difference(Self.holdings.roundUps, units)
            RoundUpsLedger.moved(leaving: RoundUpsPot.dollars(RoundUpsPot.sum(RoundUpsPot.pot, RoundUpsPot.owed)))
            return
        }
        var all = Self.bases()
        let id = Self.basisID(account, m)
        let have = all[id].flatMap { Decimal(string: $0.units) } ?? 0, u = Decimal(string: units) ?? 0
        // Earn's row shows it land the next time it is seen.
        if mode == .lend {
            EarnLanding.shared.paid(into: Self.row(m), before: dollars(there(m) ?? "0", in: m) ?? 0, added: dollars(units, in: m) ?? 0)
        } else { EarnLanding.shared.left(Self.row(m)) }
        switch mode {
        case .lend:
            all[id] = Basis(units: Self.digits(have + u), since: all[id]?.since ?? .now)
        case .takeBack where self.all:
            all.removeValue(forKey: id)
        case .takeBack:
            guard all[id] != nil else { return }
            all[id]?.units = Self.digits(max(0, have - u))
        }
        keep(all)
    }

    /// A part taken back that landed after its page stopped following it.
    static func tookBack(_ units: String, basis id: String) {
        var all = bases()
        guard let have = all[id].flatMap({ Decimal(string: $0.units) }), let u = Decimal(string: units) else { return }
        all[id]?.units = digits(max(0, have - u))
        if let data = try? JSONEncoder().encode(all) { DefaultsWrite.set(data, forKey: basisKey) }
    }

    /// What a position earned since its basis, in its token's base units,
    /// and since when; nil with no basis or nothing above it.
    func earned(_ m: Market) -> (units: String, since: Date)? {
        guard !pot, let account = readFor else { return nil }
        if YourAccountDemo.isDemo(account) {
            // The demo's lent USDC on Base, invented as its figures are.
            guard m.chainId == 8453, m.symbol == "USDC" else { return nil }
            return ("1200000", Date.now.addingTimeInterval(-56 * 86_400))
        }
        guard let b = basesKept[Self.basisID(account, m)], let u = Decimal(string: b.units),
              let held = Decimal(string: lent[Self.key(m)] ?? "0"), held > u else { return nil }
        return (Self.digits(held - u), b.since)
    }

    /// What it earned for a column of figures: "0" where it is counted and
    /// has made nothing yet, nil where nothing is counted.
    func made(_ m: Market) -> String? {
        if let e = earned(m) { return e.units }
        guard !pot, let account = readFor, !YourAccountDemo.isDemo(account), lent[Self.key(m)] != nil,
              basesKept[Self.basisID(account, m)] != nil else { return nil }
        return "0"
    }

    /// About what an amount earns in a year at the market's rate today, in
    /// dollars: a figure, never a promise.
    func yearly(_ units: String, in m: Market) -> Double? {
        guard let usd = dollars(units, in: m), let rate = rates[Self.key(m)] else { return nil }
        return usd * rate
    }

    private static func digits(_ d: Decimal) -> String {
        var value = d, rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .down)
        return NSDecimalNumber(decimal: rounded).stringValue
    }
}

/// Lets one of two racers answer (`LendMove.within`).
private final class FirstAnswer: @unchecked Sendable {
    private let lock = NSLock()
    private var taken = false
    func take() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if taken { return false }
        taken = true
        return true
    }
}
