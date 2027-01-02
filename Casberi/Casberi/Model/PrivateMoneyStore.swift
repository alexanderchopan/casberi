import Foundation
import Observation

/// **YOUR PRIVATE NOTES, AND WHAT THE ASP SAYS OF THEM.**
///
/// Each deposit Move to private makes is kept here by its public parts
/// (`PrivateMoney.Note`); Holdings draws `PrivateMoney.rows` off them. A note
/// waiting on 0xBow's ASP is asked again whenever Holdings shows it, at most
/// every 20 s, by its label's hash (never the label).
@MainActor
@Observable
final class PrivateMoneyStore {
    static let shared = PrivateMoneyStore()

    private static let key = "privateMoney.notes.v1"

    private(set) var notes: [PrivateMoney.Note]
    /// USD per unit by lower-cased symbol, for notes on a network whose coins
    /// have value (`MainnetPrices`); never asked for test money. A launch
    /// starts on the last read's (`LastPrices`), so Home's Private stands
    /// with the total from the first frame.
    private(set) var prices: [String: Double] = LastPrices.read(PrivateMoneyStore.pricesKey)
    private static let pricesKey = "privateMoney.prices.v1"
    /// Each yield share's exchange rate (the token's units per whole share)
    /// and the yearly rate it earns, read live, by lower-cased
    /// share. Never kept: a launch reads them again.
    private(set) var rates: [String: String] = [:]
    private(set) var apys: [String: Double] = [:]
    /// Each yield pool's fee on its interest, basis points (2000 = 20%),
    /// by share address: read beside the rate, said where the rate is.
    private(set) var feeBps: [String: Int] = [:]
    /// Each yield pool's smallest deposit in its token, read live with the
    /// rate, by lower-cased share.
    private(set) var minimums: [String: String] = [:]
    /// Each yield pool's vetting fee on a deposit, basis points, by lower-cased
    /// share: what moving in costs, said by Make private's thread.
    private(set) var vettingBps: [String: Int] = [:]

    /// Where round-ups on Ethereum move: ppUSDC's smallest deposit in USDC
    /// units, once read.
    var roundUpsMinimum: String? {
        PrivacyNetwork.ethereum.yield.first { !$0.native }.flatMap { minimums[$0.share.lowercased()] }
    }
    @ObservationIgnored private var asked: Date = .distantPast
    /// Every commitment the pool has shown this launch (`reconcile`): an
    /// operation still out is landed once its note is here (finding 2).
    @ObservationIgnored private var poolSeen: Set<String> = []

    func seenInPool(_ commitment: String) -> Bool { poolSeen.contains(commitment.lowercased()) }
    /// When each network's pools last ALL answered: a miss is asked again at
    /// the next look, never held for a minute as if it were a reading.
    @ObservationIgnored private var yieldRead: [Int: Date] = [:]
    /// When each pool's rate was read, by lower-cased share.
    @ObservationIgnored private var apyRead: [String: Date] = [:]
    /// The read in hand on each network, waited for rather than skipped.
    @ObservationIgnored private var yieldReading: [Int: Task<Void, Never>] = [:]

    /// **CHECKED AGAINST ETHEREUM.** False once the last check
    /// proved the notes read do not match the chain: a tree's root the
    /// contract does not know, or a note that is no leaf of it. Held rows say
    /// so in amber. A check that could not run changes nothing; a launch
    /// checks again. Kept per root: one root's clean check never clears
    /// another's mismatch.
    private(set) var mismatchedRoots: Set<String> = []
    var mismatched: Bool {
        #if DEBUG
        // `-privateMismatchSample YES`: the held rows' amber line on a
        // simulator, for a capture (2026-11-16).
        if Self.mismatchSample { return true }
        #endif
        return !mismatchedRoots.isEmpty
    }
    #if DEBUG
    private static let mismatchSample = UserDefaults.standard.bool(forKey: "privateMismatchSample")
    #endif

    func recordCheck(_ checked: PrivacyEngineWire.Checked, root: String) {
        if checked.checked { mismatchedRoots.remove(root) } else { mismatchedRoots.insert(root) }
    }

    /// **RESTORING YOUR PRIVATE BALANCE.** True while a new
    /// phone finds a root's notes or walks its fresh addresses back:
    /// Holdings' Private header says so in one line, never a page.
    private(set) var restoring = false
    @ObservationIgnored private var restores = 0

    func beginRestore() {
        restores += 1
        if !restoring { restoring = true }
    }

    func endRestore() {
        restores = max(restores - 1, 0)
        if restores == 0, restoring { restoring = false }
    }

    private init() {
        notes = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([PrivateMoney.Note].self, from: $0) } ?? []
    }

    var rows: [PrivateMoney.Row] { PrivateMoney.rows(shownNotes, rates: rates) }

    /// **WHAT THE SCREENS DRAW.** The notes, or in the
    /// demo its own private balance, so 0xBow's box, How hidden and Holdings'
    /// Private section agree with the demo's deposits instead of "$0" beside
    /// them. Never saved, never watched: `notes` stays this phone's.
    var shownNotes: [PrivateMoney.Note] { DemoMode.isActive ? Self.demoNotes : notes }

    /// The prices the screens draw by: the read ones, or the demo's own.
    var shownPrices: [String: Double] { DemoMode.isActive ? ["eth": 3_850, "usdc": 1, "usdt": 1] : prices }

    private static let demoNotes: [PrivateMoney.Note] = {
        let day: TimeInterval = 86_400
        func note(_ id: String, _ symbol: String, _ amount: String, _ decimals: Int,
                  daysAgo: Double, _ status: PrivateMoney.Status) -> PrivateMoney.Note {
            .init(commitment: "0xdemo-\(id)", label: "0x\(id)", labelHash: "0", symbol: symbol, amount: amount,
                  decimals: decimals, chainId: 1, tx: "0x", at: Date().addingTimeInterval(-daysAgo * day), status: status)
        }
        return [
            note("eth1", "ETH", "250000000000000000", 18, daysAgo: 17, .approved),
            note("eth2", "ETH", "40000000000000000", 18, daysAgo: 24, .approved),
            note("usdc", "USDC", "250000000", 6, daysAgo: 13, .approved),
            note("eth3", "ETH", "70000000000000000", 18, daysAgo: 2, .waiting),
        ]
    }()

    /// A private row's line: "1.0% on Aave" where its token earns
    /// and the rate was read; else nil, and the row says its network.
    func yieldLine(_ row: PrivateMoney.Row) -> String? {
        guard row.kind == .held, let pool = PrivacyNetwork.forChain(row.chainId)?.yield.first(where: { $0.symbol == row.symbol }) else { return nil }
        return PrivateYield.line(apy: apys[pool.share.lowercased()])
    }

    /// A held private row's line, as a lent row's: "3.8% on Aave ·
    /// Ethereum" where its token earns ("On Aave · Ethereum" before the rate
    /// is read), else the network alone.
    /// Whether a held row earns on Aave (its line then names Aave).
    func earnsOnAave(_ row: PrivateMoney.Row) -> Bool {
        row.kind == .held && PrivacyNetwork.forChain(row.chainId)?.yield.contains(where: { $0.symbol == row.symbol }) == true
    }

    /// **Network · fact · place.** "Ethereum · 1.5% on Aave ·
    /// Privacy Pools": where it is, what it does there, and the place that
    /// holds it last — the one grammar every Holdings row reads in, so a
    /// Railgun row beside this one is told apart by its last word, not by a
    /// corner mark.
    func heldLine(_ row: PrivateMoney.Row) -> String {
        [PrivateMoney.network(row.chainId), heldRate(row), PrivacyPoolsBridge.sourceName]
            .compactMap { $0 }.joined(separator: " · ")
    }

    /// What a held row earns, alone, as Holdings says it under Privacy Pools:
    /// "1.5% on Aave"; nil where nothing there earns.
    func heldRate(_ row: PrivateMoney.Row) -> String? {
        guard row.kind == .held, let pool = PrivacyNetwork.forChain(row.chainId)?.yield.first(where: { $0.symbol == row.symbol }) else { return nil }
        let rate = PrivateYield.line(apy: heldAPY(row.symbol, pool: pool)) ?? String(localized: "On Aave")
        return [rate, earnedLine(row)].compactMap { $0 }.joined(separator: " · ")
    }

    /// **WHAT IT HAS EARNED, BESIDE ITS RATE (spec 2026-12-14 item 13).**
    /// "1.5% on Aave · earned 0.0012 ETH": 0xBow's own figure, summed over
    /// every account holding the token (`PrivateEarned`). Nothing when any
    /// account's answer is missing, unavailable, older than `earnedFor`, or
    /// rounds to zero. Interest only: never a price, a basis or a P&L.
    func earnedLine(_ row: PrivateMoney.Row) -> String? {
        guard let (readings, pool) = earnedReadings(row) else { return nil }
        return PrivateEarned.figure(readings, decimals: pool.underlyingDecimals, symbol: row.symbol)
            .map { String(localized: "earned \($0)") }
    }

    /// The same figure in whole tokens, for Earn's Privacy Pools rows: nil
    /// wherever `earnedLine` says nothing.
    func earnedAmount(_ row: PrivateMoney.Row) -> Double? {
        guard let (readings, pool) = earnedReadings(row), !readings.isEmpty else { return nil }
        var total = 0.0
        for r in readings {
            guard let a = PrivateEarned.amount(r, decimals: pool.underlyingDecimals) else { return nil }
            total += a
        }
        return total
    }

    /// A held row's rate today on Aave inside the pool, the demo's its own.
    func heldAPY(_ row: PrivateMoney.Row) -> Double? {
        guard row.kind == .held, let pool = PrivacyNetwork.forChain(row.chainId)?.yield.first(where: { $0.symbol == row.symbol })
        else { return nil }
        return heldAPY(row.symbol, pool: pool)
    }

    /// Every account's answer for a held row's yield pool, or nil when any
    /// is missing or older than `earnedFor`.
    private func earnedReadings(_ row: PrivateMoney.Row) -> ([PrivateEarned.Reading], PrivacyNetwork.YieldPool)? {
        guard row.kind == .held, let pool = PrivacyNetwork.forChain(row.chainId)?.yield.first(where: { $0.symbol == row.symbol })
        else { return nil }
        let share = pool.share.lowercased()
        if DemoMode.isActive { return (Self.demoEarned(row.symbol).map { [$0] } ?? [], pool) }
        let accounts = Set(notes.filter { $0.status == .approved && $0.chainId == row.chainId && $0.symbol == row.symbol }
            .map { $0.root ?? PrivateRoot.legacy })
        var found: [PrivateEarned.Reading] = []
        for account in accounts {
            guard let at = earnedAt[account], Date().timeIntervalSince(at) < Self.earnedFor,
                  let reading = earned[account]?[share] else { return nil }
            found.append(reading)
        }
        return (found, pool)
    }

    /// Each account's earned answers by lower-cased share, read with its
    /// notes (`PrivateWatch.findNotes`, at most every ten minutes while
    /// Holdings shows). Never kept: a launch reads them again.
    private(set) var earned: [String: [String: PrivateEarned.Reading]] = [:]
    @ObservationIgnored private var earnedAt: [String: Date] = [:]
    /// Past this the figure is not shown: never a stale figure as live.
    static let earnedFor: TimeInterval = 30 * 60

    /// Each account's answer in whole tokens, for the months (`Earned`):
    /// only 0xBow's sure ones, as `PrivateEarned.figure` shows them.
    var earnedSoFar: [(account: String, symbol: String, amount: Double, price: Double, at: Date)] {
        notes.reduce(into: [String: (Int, String, String)]()) { out, n in
            let account = n.root ?? PrivateRoot.legacy
            if n.status == .approved { out["\(account)|\(n.chainId)|\(n.symbol)"] = (n.chainId, n.symbol, account) }
        }.values.compactMap { chainId, symbol, account in
            guard let pool = PrivacyNetwork.forChain(chainId)?.yield.first(where: { $0.symbol == symbol }),
                  let price = shownPrices[symbol.lowercased()], let at = earnedAt[account],
                  let answer = earned[account]?[pool.share.lowercased()],
                  let amount = PrivateEarned.amount(answer, decimals: pool.underlyingDecimals) else { return nil }
            return (account, "\(chainId)|\(symbol)", amount, price, at)
        }
    }

    func recordEarned(_ answer: PrivacyEngineWire.Earned, root: String?) {
        let account = root ?? PrivateRoot.legacy
        earned[account] = Dictionary(answer.pools.map {
            ($0.share.lowercased(), PrivateEarned.Reading(status: $0.status, earned: $0.earned, bound: $0.bound, reason: $0.reason))
        }, uniquingKeysWith: { a, _ in a })
        earnedAt[account] = .now
        Earned.shared.note()
        for p in answer.pools where p.status != "ok" {
            #if DEBUG
            NSLog("privateMoney| earned | %@… | unavailable | %@", String(p.share.prefix(8)), p.reason ?? "-")
            #endif
        }
    }

    /// The demo's earned figures, through the same gate as a real answer.
    /// `-privateEarnedSample unavailable` (DEBUG) answers as the SDK does
    /// when unsure, so the line can be seen to show nothing.
    private static func demoEarned(_ symbol: String) -> PrivateEarned.Reading? {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "privateEarnedSample") == "unavailable" {
            return .init(status: "unavailable", reason: "deposit-fact-missing")
        }
        #endif
        return switch symbol {
        case "ETH": .init(status: "ok", earned: "1840000000000000", bound: "0")
        case "USDC": .init(status: "ok", earned: "1370000", bound: "1")
        default: nil
        }
    }

    /// The rate each token you hold here earns at, for Earned's line.
    var heldRates: [Double] {
        // The demo holds these two, and keeps no notes for them.
        if DemoMode.isActive { return PrivacyNetwork.ethereum.yield.filter { $0.symbol != "USDT" }.compactMap { heldAPY($0.symbol, pool: $0) } }
        return Set(notes.filter { $0.status == .approved }.map { "\($0.chainId)|\($0.symbol)" }).compactMap { key in
            let at = key.split(separator: "|").map(String.init)
            guard at.count == 2, let chain = Int(at[0]),
                  let pool = PrivacyNetwork.forChain(chain)?.yield.first(where: { $0.symbol == at[1] }) else { return nil }
            return heldAPY(at[1], pool: pool)
        }
    }

    /// The demo reads nothing: its rates are Lend's demo rates on Ethereum.
    private func heldAPY(_ symbol: String, pool: PrivacyNetwork.YieldPool) -> Double? {
        #if DEBUG
        // `-earnSample dust`: the rates not read yet.
        if DemoMode.isActive, UserDefaults.standard.string(forKey: "earnSample") == "dust" { return nil }
        #endif
        return DemoMode.isActive ? (symbol == "ETH" ? 0.0145 : 0.0379) : apys[pool.share.lowercased()]
    }

    /// Ethereum's ETH rate, for Move's line: "1.0% on Aave", or nil.
    var ethereumYieldLine: String? { yieldLine(symbol: "ETH") }

    /// A token's rate on Ethereum (ETH, USDC or USDT), or nil.
    func yieldLine(symbol: String) -> String? {
        guard let pool = PrivacyNetwork.ethereum.yield.first(where: { $0.symbol == symbol }) else { return nil }
        return PrivateYield.line(apy: apys[pool.share.lowercased()])
    }

    /// A token's rate on Ethereum as a number (0.038 for 3.8%), or nil
    /// unread: the money plates format it beside their own words.
    func yieldRate(symbol: String) -> Double? {
        guard let pool = PrivacyNetwork.ethereum.yield.first(where: { $0.symbol == symbol }) else { return nil }
        return apys[pool.share.lowercased()]
    }

    /// A pool's smallest deposit on Ethereum in the token's units (USDC 6,
    /// ETH 18), or nil unread: Receive's "at least" (`ReceiveWords.Pools`).
    func minimumUnits(symbol: String) -> String? {
        guard let pool = PrivacyNetwork.ethereum.yield.first(where: { $0.symbol == symbol }) else { return nil }
        return minimums[pool.share.lowercased()]
    }

    /// The pool's fee on a token's interest on Ethereum, as a whole percent
    /// ("20"), or nil unread.
    func yieldFeePercent(symbol: String) -> String? {
        guard let pool = PrivacyNetwork.ethereum.yield.first(where: { $0.symbol == symbol }),
              let bps = feeBps[pool.share.lowercased()], bps > 0 else { return nil }
        return (Double(bps) / 100).formatted(.number.precision(.fractionLength(0...1)))
    }

    /// The pool's vetting fee on a deposit of `symbol` on Ethereum, basis
    /// points, or nil unread.
    func vettingBps(symbol: String) -> Int? {
        guard let pool = PrivacyNetwork.ethereum.yield.first(where: { $0.symbol == symbol }) else { return nil }
        return vettingBps[pool.share.lowercased()]
    }

    /// Reads every yield pool's exchange rate, fee and Aave's rate, on each
    /// network a note is on, at most once a minute once it has answered:
    /// four calls a pool, through the engine's door (Tor, a receipt each).
    func readYield(force: Bool = false, including network: PrivacyNetwork? = nil) async {
        guard !DemoMode.isActive else { return }
        let chains = Set(notes.map(\.chainId) + (network.map { [$0.chainId] } ?? []))
        let networks = chains.compactMap(PrivacyNetwork.forChain).filter {
            !$0.yield.isEmpty && (force || Date().timeIntervalSince(yieldRead[$0.chainId] ?? .distantPast) > 60)
        }
        guard !networks.isEmpty else { return }
        // A page that opens while Home is still reading waits for that read:
        // returning at once left it saying "Couldn't check" over a read on
        // its way.
        let running = networks.map { network in
            if let task = yieldReading[network.chainId] { return task }
            let task = Task { await readYield(on: network) }
            yieldReading[network.chainId] = task
            return task
        }
        for task in running { await task.value }
        // What Round-ups' next move needs, an account's first included.
        if network?.chainId == PrivacyNetwork.ethereum.chainId { await RoundUpsFirstMove.shared.read() }
    }

    private func readYield(on network: PrivacyNetwork) async {
        defer { yieldReading[network.chainId] = nil }
        // **AT ONCE, NOT IN TURN (2026-11-27, user: "it says 'reading
        // ethereum' and that always takes a while").** Every call and every
        // pool goes at once: one after another, over Tor, took a while.
        let reads = await withTaskGroup(of: YieldRead.self) { group in
            for pool in network.yield { group.addTask { await Self.readPool(pool, on: network) } }
            return await group.reduce(into: [YieldRead]()) { $0.append($1) }
        }
        for r in reads {
            if let rate = r.rate { rates[r.key] = rate }
            if let floor = r.floor { minimums[r.key] = floor }
            if let vetting = r.vetting { vettingBps[r.key] = vetting }
            guard let apy = r.apy, let fee = r.fee else {
                // A missed read says nothing about the rate read minutes ago;
                // past ten, it is not today's figure to quote.
                if Date().timeIntervalSince(apyRead[r.key] ?? .distantPast) > 600 { apys[r.key] = nil }
                continue
            }
            apys[r.key] = apy
            apyRead[r.key] = Date()
            feeBps[r.key] = fee
            #if DEBUG
            NSLog("privateMoney| yield | %@ | rate %@ | fee %d bps | %.4f%%", r.symbol, rates[r.key] ?? "-", fee, apy * 100)
            #endif
        }
        if reads.allSatisfy({ $0.apy != nil && $0.rate != nil }) { yieldRead[network.chainId] = Date() }
    }

    private struct YieldRead: Sendable {
        let key: String, symbol: String
        let rate: String?, floor: String?, fee: Int?, apy: Double?
        var vetting: Int? = nil
    }

    /// One yield pool's rate, smallest deposit, fee and rate of return: four
    /// calls, all at once.
    private static func readPool(_ pool: PrivacyNetwork.YieldPool, on network: PrivacyNetwork) async -> YieldRead {
        async let rateAnswer = call(network, to: pool.share, data: PrivateYield.exchangeRateCall)
        async let configAnswer: String? = {
            guard let c = FreshAddress.assetsCall(token: pool.share) else { return nil }
            return await call(network, to: network.entrypoint, data: c)
        }()
        async let feeAnswer = call(network, to: pool.share, data: PrivateYield.feeBpsCall)
        async let rayAnswer: String? = {
            guard let reserve = PrivateYield.reserveDataCall(underlying: pool.underlying) else { return nil }
            return await call(network, to: PrivateYield.aavePool, data: reserve)
        }()
        let (rateWord, config, feeWord, rayWord) = await (rateAnswer, configAnswer, feeAnswer, rayAnswer)
        let rate = rateWord.flatMap { PrivateYield.word($0, 0) }.flatMap { $0 == "0" ? nil : $0 }
        // The pool's smallest deposit in the token, at this rate (
        // round-ups move once they reach it).
        var floor: String?
        let vetting = config.flatMap(FreshAddress.assetConfig).flatMap { $0.enabled ? $0.vettingBPS : nil }
        if let rate, let c = config.flatMap(FreshAddress.assetConfig), c.enabled {
            floor = FreshAddress.minimumBudget(minimumShares: c.minimum, exchangeRate: rate, shareDecimals: pool.shareDecimals)
        }
        let fee = feeWord.flatMap { PrivateYield.word($0, 0) }.flatMap(Int.init)
        let apy = fee.flatMap { f in rayWord.flatMap(PrivateYield.liquidityRate).flatMap { PrivateYield.apy(liquidityRateRay: $0, feeBps: f) } }
        return YieldRead(key: pool.share.lowercased(), symbol: pool.symbol, rate: rate, floor: floor, fee: fee, apy: apy, vetting: vetting)
    }

    /// One `eth_call` through the engine's door: the network's node, then its
    /// standby. MEV Blocker answers "temporarily unavailable" now and then,
    /// and one miss of four took the whole rate off the page.
    private static func call(_ network: PrivacyNetwork, to: String, data: String) async -> String? {
        if let answer = await call(node: network.rpcUrl, to: to, data: data) { return answer }
        guard let standby = network.standbyRpcUrl else { return nil }
        return await call(node: standby, to: to, data: data)
    }

    private static func call(node: String, to: String, data: String) async -> String? {
        guard let url = URL(string: node) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["jsonrpc": "2.0", "id": 1, "method": "eth_call",
                                   "params": [["to": to, "data": data], "latest"]]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (answer, http) = await IngestSupport.sendRequest(request, service: PrivacyEngine.service), http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: answer) as? [String: Any] else { return nil }
        return json["result"] as? String
    }

    /// What Wallet › Needs you shows: every deposit the ASP has
    /// not approved, and in a DEBUG build the samples `-privateNeedsSample`
    /// stood up, which are never kept.
    func asks(now: Date = .now) -> [PrivateMoney.Ask] {
        PrivateMoney.asks(notes + samples, now: now)
    }

    /// `-privateNeedsSample`'s notes: drawn in Needs you only, never saved,
    /// never in Holdings or the total.
    private(set) var samples: [PrivateMoney.Note] = []

    func add(_ note: PrivateMoney.Note) {
        notes.removeAll { $0.commitment == note.commitment }
        notes.append(note)
        save()
    }

    /// A note taken back: it left the pool, so it leaves here.
    func remove(commitment: String) {
        notes.removeAll { $0.commitment.lowercased() == commitment.lowercased() }
        samples.removeAll { $0.commitment.lowercased() == commitment.lowercased() }
        save()
    }

    // MARK: - 0xBow's ruling, told and timed (2026-11-27)

    /// How long your own deposits waited for 0xBow, the last ten, seconds.
    private static let waitsKey = "privateMoney.approvalWaits.v1"

    /// The middle of your own deposits' waits; nil until one was approved.
    private static var waits: [Double] {
        UserDefaults.standard.data(forKey: waitsKey).flatMap { try? JSONDecoder().decode([Double].self, from: $0) } ?? []
    }

    var typicalWait: TimeInterval? {
        let waits = Self.waits.sorted()
        return waits.isEmpty ? nil : waits[waits.count / 2]
    }

    /// **TOLD WHEN 0XBOW RULES.** Approved, the money is spendable and you
    /// are told so (Railgun's and Tacit's say theirs); refused, you are told
    /// it can be taken back. An approval's wait is kept to say the usual one.
    private func ruled(_ note: PrivateMoney.Note, _ status: PrivateMoney.Status) {
        let w = PrivateMoney.worth(note, rates: rates)
        let figure = PrivateMoney.figure(w.amount, decimals: w.decimals, symbol: note.symbol)
        switch status {
        case .approved:
            var waits = Self.waits
            waits.append(Date().timeIntervalSince(note.at))
            if let data = try? JSONEncoder().encode(Array(waits.suffix(10))) { DefaultsWrite.set(data, forKey: Self.waitsKey) }
            Task { await Notifications.outcome(.readyToUse, id: "pools:approved:\(note.commitment)", place: "Privacy Pools",
                                               body: String(localized: "\(figure) is private and ready to send"), mark: "Privacy Pools") }
        case .rejected:
            Task { await Notifications.outcome(.moveReturned, id: "pools:rejected:\(note.commitment)", place: "Privacy Pools",
                                               body: String(localized: "\(figure) wasn't approved. Take it back from Home."), mark: "Privacy Pools") }
        default:
            break
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(notes) else { return }
        DefaultsWrite.set(data, forKey: Self.key)
    }

    /// **PRIVATE MONEY COUNTS IN THE WALLET.** Its one place in
    /// the combined read: approved notes on a network whose coins have value,
    /// in dollars, as a venue named Private (`PrivateMoney.walletSymbol`), so
    /// the box draws one block for it and the total counts it once. A deposit
    /// waiting for approval counts once approved; Sepolia's counts nothing.
    func walletHolding() async -> [(symbol: String, usd: Double, holderID: String, label: String)] {
        let real = notes.filter { $0.status == .approved && !PrivateMoney.testnets.contains($0.chainId) }
        guard !real.isEmpty else { return [] }
        // The prices and the yield together (2026-12-10): the yield waited on
        // the price read before, one Tor read after another.
        async let priced = MainnetPrices.prices(for: real.map(\.symbol))
        await readYield()
        let heard = await priced
        let found = LastPrices.settled(heard, over: prices)
        if found != prices {
            prices = found
            LastPrices.keep(found, key: Self.pricesKey)
        }
        if !heard.isEmpty {
            pricedAt = .now
            if let data = try? JSONEncoder().encode(Date()) { DefaultsWrite.set(data, forKey: Self.pricedAtKey) }
        }
        let held = storedHolding()
        #if DEBUG
        NSLog("privateMoney| worth | $%.2f | %d prices", held.first?.usd ?? 0, prices.count)
        #endif
        return held
    }

    /// The figure from what the store already holds, nothing asked: the
    /// total stands on it past its five seconds (`WalletIngest`, 2026-12-10).
    /// The store's prices, never one call's own answer: two reads run at
    /// once (Home and Holdings), and the one whose price read failed
    /// counted nothing while the other had just priced the same notes.
    func storedHolding() -> [(symbol: String, usd: Double, holderID: String, label: String)] {
        let usd = PrivateMoney.worthUSD(notes, prices: prices, rates: rates)
        return usd > 0 ? [(symbol: PrivateMoney.walletSymbol, usd: usd, holderID: PrivateMoney.holderID,
                           label: String(localized: "Private"))] : []
    }

    /// When the notes were last priced: what a figure standing on
    /// `storedHolding` is dated by.
    private(set) var pricedAt: Date? = UserDefaults.standard.data(forKey: PrivateMoneyStore.pricedAtKey)
        .flatMap { try? JSONDecoder().decode(Date.self, from: $0) }
    private static let pricedAtKey = "privateMoney.pricedAt.v1"

    /// The approved private money on `chainId` one send can spend, base
    /// units: the most any one account holds (a withdrawal spends
    /// from one account).
    func spendable(chainId: Int) -> String {
        spendable(chainId: chainId, symbol: "ETH")
    }

    func spendable(chainId: Int, symbol: String) -> String {
        PrivateMoney.spendableByAccount(notes, chainId: chainId, symbol: symbol, rates: rates)
            .compactMap { Decimal(string: $0.amount) }.max().map(PrivateMoney.plain) ?? "0"
    }

    /// The root a send on `chainId` opens.
    private func current(on chainId: Int) -> String? {
        chainId == PrivacyNetwork.ethereum.chainId ? PrivateOnEthereum.account : PrivateRootKey.currentID
    }

    /// What each approved note of the token is worth, in the token, in the
    /// account a send opens (the current root's, else every one's): Max's
    /// one-note-per-send fallback counts them (`PrivateMove.maxParts`).
    func noteWorths(chainId: Int, symbol: String) -> [Decimal] {
        let mine = notes.filter { $0.status == .approved && $0.chainId == chainId && $0.symbol == symbol }
        let current = current(on: chainId)
        let ours = mine.contains { $0.root == current } ? mine.filter { $0.root == current } : mine
        return ours.compactMap { Decimal(string: PrivateMoney.worth($0, rates: rates).amount) }
    }

    /// **WHAT ONE MAX SPENDS (2026-11-28).** The approved notes of the token
    /// in the account a send opens, largest first, at most `limit` (the
    /// SDK's `MAX_INPUTS`): what each is worth, and the counts a quote is
    /// priced on (inputs; one change note per distinct label, 0xBow's
    /// `quote-note-counts.ts`).
    func maxSpend(chainId: Int, symbol: String, limit: Int) -> (worths: [Decimal], inputs: Int, outputs: Int) {
        let ranked = spendOrder(chainId: chainId, symbol: symbol, limit: limit)
        return (ranked.map(\.worth), ranked.count, Set(ranked.map { $0.note.label.lowercased() }).count)
    }

    /// Those notes in the order a send spends them, each with its worth.
    func spendOrder(chainId: Int, symbol: String, limit: Int) -> [(note: PrivateMoney.Note, worth: Decimal)] {
        let mine = notes.filter { $0.status == .approved && $0.chainId == chainId && $0.symbol == symbol }
        let current = current(on: chainId)
        let ours = mine.contains { $0.root == current } ? mine.filter { $0.root == current } : mine
        return Array(ours.compactMap { n in Decimal(string: PrivateMoney.worth(n, rates: rates).amount).map { (note: n, worth: $0) } }
            .filter { $0.worth > 0 }.sorted { $0.worth > $1.worth }.prefix(limit))
    }

    /// The account a send of `value` (base units) and its relayer's fee
    /// spends from: the current root's when it covers it, else any other
    /// that does (`PrivateRoot.legacy` for the device-only one).
    func account(toSpend value: String, fee: String, chainId: Int, symbol: String = "ETH") -> String? {
        guard let need = Decimal(string: value).map({ $0 + (Decimal(string: fee) ?? 0) }) else { return nil }
        // An account whose notes cover it: a send may spend several (0xBow
        // prices them since 2026-11-20).
        let held = PrivateMoney.spendableByAccount(notes, chainId: chainId, symbol: symbol, rates: rates)
            .filter { (Decimal(string: $0.amount) ?? 0) >= need }.map(\.root)
        let current = current(on: chainId)
        if let current, held.contains(current) { return current }
        return held.first.map { $0 ?? PrivateRoot.legacy }
    }

    /// The notes of one account as the pool holds them (`PrivacyEngine.discover`;
    /// `root` nil for the device-only account): an unspent note is
    /// kept with the approval it had (a new one, change from a spend, keeps
    /// its deposit's label and so its approval); a note the pool no longer
    /// holds unspent is gone, unless it was made in the last ten minutes and
    /// the pool has not indexed it yet. Other accounts' notes stand as they
    /// are. A note found on a new phone has no label hash yet: `fillLabelHashes`.
    func reconcile(_ found: PrivacyEngineWire.Discovered, root: String? = nil, network: PrivacyNetwork = .sepolia) {
        // Every note the pool showed, whatever its state: what an operation
        // still out carried is known to have landed once seen here (finding 2).
        poolSeen.formUnion(found.notes.map { $0.commitment.lowercased() })
        poolReadAt["\(root ?? PrivateRoot.legacy)@\(network.chainId)"] = .now
        // One network's notes at a time: an account's notes on the other
        // network stand as they are.
        let mine = notes.filter { $0.root == root && $0.chainId == network.chainId }
        let byLabel = Dictionary(notes.map { ($0.label.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        // Unspent is ACTIVE, and a deposit the ASP has not approved (PENDING)
        // or refused (REJECTED): both still hold their money, and Needs you
        // asks about them. SPENT and EXITED are gone.
        // ETH, and on Ethereum each yield pool's shares.
        // A label with a spent note has been sent from: what still stands under
        // it is that deposit's rest, not a deposit of its own. The pool says
        // so on a new phone too.
        let sentFrom = Set(found.notes.filter { $0.status.uppercased() == "SPENT" }.map { $0.label.lowercased() })
        let unspent = found.notes.filter { ["ACTIVE", "PENDING", "REJECTED"].contains($0.status.uppercased())
            && ($0.tokenId.lowercased() == PrivateMove.eth.lowercased() || Self.isShare($0.tokenId, on: network)) }
        var next: [PrivateMoney.Note] = unspent.map { n in
            let had = mine.first { $0.commitment.lowercased() == n.commitment.lowercased() }
            let sameLabel = byLabel[n.label.lowercased()]
            let pool: PrivateMoney.Status? = switch n.status.uppercased() {
            case "REJECTED": .rejected
            // The SDK promotes PENDING to ACTIVE only on the ASP's approval.
            case "ACTIVE": .approved
            default: nil
            }
            let share = network.yield.first { $0.share.lowercased() == n.tokenId.lowercased() }
            return .init(commitment: n.commitment, label: n.label, labelHash: had?.labelHash ?? sameLabel?.labelHash ?? "",
                         symbol: share?.symbol ?? "ETH", amount: PrivateMoney.decimal(hex: n.value), decimals: share?.shareDecimals ?? 18,
                         chainId: network.chainId, tx: had?.tx ?? "", at: had?.at ?? Date(),
                         status: pool ?? had?.status ?? sameLabel?.status ?? .waiting, root: root, share: share?.share,
                         partSent: sentFrom.contains(n.label.lowercased()))
        }
        let recent = Date().addingTimeInterval(-600)
        // A note whose transaction is still out (finding 2) stands however
        // old: it may still land, and it leaves only when that is decided.
        let out = Set(PrivatePending.shared.ops.compactMap { $0.exits ? nil : $0.commitment?.lowercased() })
        let outTx = Set(FreshReceive.shared.entries.compactMap { e -> String? in
            if case .sent(_, let tx, .deposit, _, _) = e.state { return tx.lowercased() }
            return nil
        })
        // A note the pool says is spent is gone, however new (2026-11-27:
        // Max counted "1 of 3" over two notes it had just sent).
        let gone = Set(found.notes.filter { ["SPENT", "EXITED"].contains($0.status.uppercased()) }.map { $0.commitment.lowercased() })
        next += mine.filter { old in
            !gone.contains(old.commitment.lowercased())
            // A bridge may still fill it, however old: `takeCameBack` ends it.
            && (old.at > recent || old.until != nil || out.contains(old.commitment.lowercased()) || outTx.contains(old.tx.lowercased()))
                && !next.contains { $0.commitment.lowercased() == old.commitment.lowercased() }
        }
        // A changed set of notes leaves the account's earned answer behind:
        // it is dropped until it is read again (never a stale figure).
        if Set(mine.map { $0.commitment.lowercased() }) != Set(next.map { $0.commitment.lowercased() }) {
            earned[root ?? PrivateRoot.legacy] = nil
        }
        notes = notes.filter { !($0.root == root && $0.chainId == network.chainId) } + next
        save()
        #if DEBUG
        NSLog("privateMoney| reconciled | %@ | %@ | %d notes | spendable %@", root ?? PrivateRoot.legacy, network.name, next.count,
              PrivateMoney.spendable(next, chainId: network.chainId, rates: rates))
        #endif
    }

    /// When each account's notes were last read from each network's pools, this launch.
    @ObservationIgnored private var poolReadAt: [String: Date] = [:]

    /// **A DEPOSIT THE BRIDGE NEVER MADE (2026-12-23).** Past its fill
    /// deadline, Across gives the money back on the network it left. A note
    /// the pool was read without, ten minutes after that, leaves the balance
    /// and is handed back here, so it is said and never just gone.
    func takeCameBack(now: Date = .now) -> [PrivateMoney.Note] {
        // One whose operation is still followed may never have left.
        let out = Set(PrivatePending.shared.ops.compactMap { $0.commitment?.lowercased() })
        let back = notes.filter { n in
            guard !out.contains(n.commitment.lowercased()), let until = n.until?.addingTimeInterval(600), let read = poolReadAt["\(n.root ?? PrivateRoot.legacy)@\(n.chainId)"] else { return false }
            return until < read && read <= now && !seenInPool(n.commitment)
        }
        for n in back { remove(commitment: n.commitment) }
        return back
    }

    private static func isShare(_ token: String, on network: PrivacyNetwork) -> Bool {
        network.yield.contains { $0.share.lowercased() == token.lowercased() }
    }

    /// The ASP files a deposit under Poseidon(label): a note found again on
    /// a new phone gets its hash from the engine (no account need be open),
    /// so its approval can be asked.
    func fillLabelHashes() async {
        for note in notes where note.labelHash.isEmpty {
            guard let hash = try? await PrivacyEngine.shared.labelHash(note.label),
                  let i = notes.firstIndex(where: { $0.commitment == note.commitment }) else { continue }
            let n = notes[i]
            notes[i] = .init(commitment: n.commitment, label: n.label, labelHash: hash, symbol: n.symbol, amount: n.amount,
                             decimals: n.decimals, chainId: n.chainId, tx: n.tx, at: n.at, status: n.status, root: n.root,
                             share: n.share, until: n.until, from: n.from, partSent: n.partSent)
            save()
        }
    }

    #if DEBUG
    /// `-privateForgetLocal YES` (the lost-phone proof): what this phone keeps
    /// about the root accounts' notes goes; the device-only account's stay.
    /// Nothing in the Keychain is touched: the root rebuilds them.
    func forgetRootNotes() {
        notes = notes.filter { $0.root == nil }
        save()
    }
    #endif

    /// The dollars Holdings' rows draw, read when they show.
    func readPrices() async { _ = await walletHolding() }

    /// **A PULL ON THE WALLET ASKS YOUR PRIVATE BALANCE**: the
    /// ASP for every note still waiting, then the prices, and says whether it
    /// asked, which is when 0xBow's tile falls. Never in the demo.
    func pull() -> Bool {
        guard !DemoMode.isActive, !notes.isEmpty else { return false }
        Task { @MainActor in
            await refresh(force: true)
            await readPrices()
        }
        return true
    }

    /// Asks the ASP about every note still waiting.
    func refresh(force: Bool = false) async {
        guard !DemoMode.isActive, PrivateMoney.anyWaiting(notes), force || Date().timeIntervalSince(asked) > 20 else { return }
        asked = Date()
        // A sample note's hash is "0": nothing to ask.
        for note in notes where PrivateMoney.asksASP(note.status) && note.labelHash != "0" {
            // Each note asks its own network's ASP (Ethereum's is api-v2), on
            // its own circuit: a label names no wallet, so on the host's one
            // circuit 0xBow would see all your waiting deposits asked about
            // from one place, and know them for one person's.
            guard let network = PrivacyNetwork.forChain(note.chainId),
                  let url = PrivateMoney.statusURL(aspUrl: network.aspUrl, labelHash: note.labelHash),
                  let (data, http) = await IngestSupport.$torIsolation.withValue("label:" + note.labelHash, operation: {
                      await IngestSupport.sendRequest(URLRequest(url: url), service: PrivacyEngine.service)
                  }),
                  http.statusCode == 200, let status = PrivateMoney.status(asp: data) else { continue }
            // Never seen by the ASP hours on: no deposit was made, so no
            // row says it is being checked.
            if PrivateMoney.aspNeverSaw(data), Date().timeIntervalSince(note.at) > PrivateMoney.neverSeenAfter {
                #if DEBUG
                NSLog("privateMoney| asp never saw | %@… | kept %@ | removed", String(note.commitment.prefix(10)),
                      note.at.formatted(.iso8601))
                #endif
                remove(commitment: note.commitment)
                continue
            }
            #if DEBUG
            NSLog("privateMoney| asp | %@… | %@", String(note.commitment.prefix(10)), status.rawValue)
            #endif
            guard status != note.status, let i = notes.firstIndex(where: { $0.commitment == note.commitment }) else { continue }
            let was = note.status
            notes[i].status = status
            save()
            if was == .waiting { ruled(note, status) }
        }
    }

    #if DEBUG
    /// `-privateNeedsSample "waiting,rejected,overdue"`: Needs you's rows with
    /// no deposit behind them — a refusal cannot be forced on
    /// Sepolia. Drawn in Needs you only and never saved; Take it back on one
    /// says it is a sample.
    func sampleAsks(_ raw: String) {
        let now = Date()
        samples = raw.split(separator: ",").enumerated().compactMap { i, word in
            let (status, at): (PrivateMoney.Status, Date) = switch word.trimmingCharacters(in: .whitespaces) {
            case "waiting": (.waiting, now.addingTimeInterval(-25 * 60))
            case "rejected": (.rejected, now.addingTimeInterval(-3 * 3600))
            case "proof": (.needsProof, now.addingTimeInterval(-3 * 3600))
            case "overdue": (.waiting, now.addingTimeInterval(-9 * 86_400))
            default: (.approved, now)
            }
            guard status != .approved else { return nil }
            return .init(commitment: "0xsample-ask-\(i)", label: "0x\(i + 10)", labelHash: "0", symbol: "ETH",
                         amount: "100000000000000", decimals: 18, chainId: PrivacyNetwork.sepolia.chainId,
                         tx: "", at: at, status: status)
        }
        #if DEBUG
        NSLog("privateMoney| needs samples | %d", samples.count)
        #endif
    }

    /// `-privateMoneySample YES|mainnet|none|clear`: notes no pool holds — one
    /// approved, one waiting — so Holdings can be looked at with no funds;
    /// `mainnet` lays them on Ethereum, so the box's Private block and the
    /// total can be seen too (Sepolia's count nothing).
    func sample(_ raw: String) {
        if raw == "clear" {
            notes = []
            save()
            return
        }
        // Added beside the notes this phone holds, never over them (the
        // simulator's are real Sepolia notes); `none` takes the samples away.
        let kept = notes.filter { !$0.commitment.hasPrefix("0xsample") }
        if raw == "none" {
            notes = kept
            save()
            return
        }
        let now = Date()
        let chain = raw == "mainnet" ? 1 : PrivacyNetwork.sepolia.chainId
        // On Ethereum the notes hold yield SHARES: ppETH and
        // ppUSDC, worth their token at the live rate, the rate line live too.
        let eth = raw == "mainnet" ? PrivacyNetwork.ethereum.yield.first { $0.symbol == "ETH" } : nil
        let usdc = raw == "mainnet" ? PrivacyNetwork.ethereum.yield.first { $0.symbol == "USDC" } : nil
        notes = kept + [
            .init(commitment: "0xsample-approved", label: "0x1", labelHash: "0", symbol: "ETH", amount: "4000000000000000",
                  decimals: 18, chainId: chain, tx: "0x", at: now.addingTimeInterval(-86_400), status: .approved, share: eth?.share),
            .init(commitment: "0xsample-waiting", label: "0x2", labelHash: "0", symbol: "ETH", amount: "1000000000000000",
                  decimals: 18, chainId: chain, tx: "0x", at: now.addingTimeInterval(-120), status: .waiting, share: eth?.share),
        ]
        if let usdc {
            notes.append(.init(commitment: "0xsample-usdc", label: "0x3", labelHash: "0", symbol: "USDC", amount: "25000000000000000000",
                               decimals: 18, chainId: chain, tx: "0x", at: now.addingTimeInterval(-3 * 86_400), status: .approved,
                               share: usdc.share))
        }
        save()
        #if DEBUG
        NSLog("privateMoney| sample | %d rows", rows.count)
        #endif
    }
    #endif
}
