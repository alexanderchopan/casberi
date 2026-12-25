import CryptoKit
import Foundation
import Observation

/// YOUR TACIT ACCOUNT, AS THE WALLET SHOWS IT.
///
/// An account you ALREADY have on Tacit, opened by your co-signer's wallet
/// (`TacitPocket.signIn`) and read, never moved. The key is held only while
/// the account is open, in the engine's page: closing the app closes the
/// account, and the page asks your co-signer again.
///
/// **What stays when it is closed is the last reading, with its date:** the
/// two addresses and each network's amount. Nothing in it can spend, and the
/// Wallet counts it as it counts a wallet it could not reach.
@MainActor
@Observable
final class TacitAccount {

    static let shared = TacitAccount()

    /// The catalogue name and the seat id (`BridgeCatalog`, `BridgeRouting`).
    static let name = "Tacit"
    static let seatID = "tacit"

    enum Phase: Equatable {
        case closed
        /// Tor is connecting: the reads ride it, so nothing is asked of the
        /// co-signer until it is up.
        case connecting
        /// Waiting on the co-signer's wallet.
        case signing
        /// The account is open and the networks are being read.
        case reading
        case open
        case failed(String)
    }

    /// One network's amount, as last read.
    struct Held: Codable, Equatable, Identifiable {
        let chainId: Int
        let network: String
        /// ETH in the pool that is yours.
        let eth: Double
        /// ETH paid to the receive address and not yet moved into the pool.
        let waiting: Double
        /// ETH the whole pool holds on this network: what there is to hide
        /// among. nil when the node did not say.
        var pool: Double? = nil
        /// False when this network did not answer at this reading.
        let reached: Bool
        var id: Int { chainId }
    }

    /// What a reading found. Public facts only: no key, no note.
    struct BitcoinToken: Codable, Equatable, Identifiable {
        let name: String
        let amount: Double
        var id: String { name }
    }

    struct Reading: Codable, Equatable {
        let coSigner: String
        /// The address another Tacit account pays.
        let address: String
        /// The pool's deposit address: ETH sent to it is moved into the
        /// pool. Not the public address: that is the co-signer's own.
        let receive: String
        let held: [Held]
        let asOf: Date
        /// TAC the co-signer's wallet holds in public, as Tacit's own page
        /// counts Public; nil when it was not read.
        var publicTAC: Double? = nil
        /// TAC held privately on the Tacit chain, as shares of one pool, at
        /// what they were worth when read; nil when the chain was not read.
        var privateTAC: Double? = nil
        /// True when the key's record names a PQ ID: its notes are under a
        /// passkey this phone does not hold, so `privateTAC` may be short.
        var privateElsewhere: Bool? = nil
        /// TAC in your Casberi account, on Ethereum: public too, and made
        /// private from there by a send. nil when not read.
        var accountTAC: Double? = nil
        /// TAC held privately in Tacit's DeFi pool, wTAC a farm paid
        /// included; nil when not read whole.
        var defiTAC: Double? = nil
        /// Every other coin the DeFi pool holds for you, by name ("ETH",
        /// "USD"): what leaving a farm paid back. Nil when not read.
        var defiCoins: [String: Double]? = nil
        /// Your Tacit chain address (`tc1…`), for a sender of private TAC.
        var chainAddress: String? = nil
        /// Your whole Tacit address (`tacit1…`): what a request link names, so
        /// a payer on Tacit's own page finds your chain lane.
        var tacitAddress: String? = nil
        /// Your Tacit chain shares and what one share was worth in TAC at
        /// this reading: the next reading's rise on the same shares is earned.
        var chainShares: Double? = nil
        var chainRate: Double? = nil
        /// TAC the Tacit chain's fees have added to your shares since
        /// `earnedSince`, the first reading that knew a rate.
        var earnedTAC: Double? = nil
        /// How many notes the Tacit chain holds at the last reading: the
        /// crowd a send from it hides in (How hidden).
        var chainNotes: Int? = nil
        var earnedSince: Date? = nil
        /// The network `receive` belongs to: each network has its own
        /// deposit address, and Receive says which one it shows.
        /// Nil on a reading kept before it was recorded.
        var receiveNetwork: String? = nil
        /// Your farm positions; nil when they were not read.
        var farmed: [TacitFarms.Position]? = nil
        /// **WHAT A SHARE WAS WORTH, A DAY APART.** The Tacit
        /// chain's share price as read, one mark a day at most, the last 31
        /// days: the rate is today's price against the oldest. Nil on a
        /// reading kept before it was recorded.
        var rateMarks: [RateMark]? = nil
        /// When the Tacit chain was last read whole: a later reading's rise
        /// in shares is measured from it. Nil on a reading kept
        /// before it was recorded, or one whose chain read has not answered.
        var chainAsOf: Date? = nil
        /// TAC the same key holds on Bitcoin, read only: notes the key opens
        /// that Tacit's Ethereum-attested set holds. It cannot be sent from
        /// here, so it is never part of `privateTACAll`, which Send spends.
        /// nil when it was not read.
        var bitcoinTAC: Double? = nil
        /// The bitcoin at the key's own Bitcoin address, in outputs that
        /// carry no Tacit note. Read, never moved. nil when not read.
        var bitcoinBTC: Double? = nil
        /// Other Tacit tokens the key holds on Bitcoin, each named by the
        /// transaction that made it. Amounts only: none has a price to trust.
        var bitcoinTokens: [BitcoinToken]? = nil

        /// **TACIT'S RATE, WHAT IT EARNED:** the share price now
        /// against the oldest mark at least a day old, a year's worth. A
        /// share is the pool over the shares, so only the chain's fees move
        /// it; a deposit or a withdrawal, anyone's, does not. Nil under a day
        /// of marks or with no rise; "about", never a promise.
        func chainAPY(now: Date = .now) -> (apy: Double, days: Int)? {
            guard let rate = chainRate, rate > 0,
                  let then = rateMarks?.first(where: { now.timeIntervalSince($0.at) >= 86_400 }), then.rate > 0,
                  rate > then.rate else { return nil }
            let days = now.timeIntervalSince(then.at) / 86_400
            let apy = pow(rate / then.rate, 365 / days) - 1
            guard apy.isFinite, apy > 0, apy < 100 else { return nil }
            return (apy, Int(days.rounded()))
        }

        /// Private TAC in both places; nil when neither was read.
        var privateTACAll: Double? {
            privateTAC == nil && defiTAC == nil ? nil : (privateTAC ?? 0) + (defiTAC ?? 0)
        }

        /// Public and private TAC together; nil when none was read.
        var tac: Double? {
            publicTAC == nil && privateTACAll == nil && accountTAC == nil ? nil
                : (publicTAC ?? 0) + (accountTAC ?? 0) + (privateTACAll ?? 0)
        }

        /// Public TAC in both places: your co-signer's wallet and your
        /// Casberi account; nil when neither was read.
        var publicAll: Double? {
            publicTAC == nil && accountTAC == nil ? nil : (publicTAC ?? 0) + (accountTAC ?? 0)
        }

        var eth: Double { held.map(\.eth).reduce(0, +) }

        /// Private ETH in both pools: the private-ETH pool's and the DeFi
        /// pool's, which a farm on an ETH pair pays back into.
        var ethAll: Double { eth + (defiCoins?["ETH"] ?? 0) }

        /// The DeFi pool's coins that are neither TAC nor ETH, largest first.
        var defiOthers: [TacitFarms.Coin] {
            (defiCoins ?? [:]).filter { $0.key != "ETH" && $0.value > 0 }
                .map { TacitFarms.Coin(name: $0.key, amount: $0.value) }.sorted { $0.amount > $1.amount }
        }
    }

    /// The Tacit chain's share price at one reading.
    struct RateMark: Codable, Equatable {
        let at: Date
        let rate: Double
    }

    private var livePhase: Phase = .closed
    /// SHA-256 of the key the open account was made from, in memory only,
    /// while it is open: a second signature must make the same key before
    /// money is sent to it (`TacitShield`). Never the key itself.
    private var keyPrint: [UInt8]?
    private var liveReading: Reading?
    private var livePrice: Double?
    private var liveTacPrice: Double?
    /// BTC and wstETH, by mainnet symbol, what the DeFi pool's cBTC and
    /// wstETH are counted at.
    private var liveCoinPrices: [String: Double] = [:]
    private var liveTacMove: Double?

    // MARK: - The Tacit chain's rate

    /// **WHAT A SHARE EARNED, THE LAST 30 DAYS (user, 2026-11-28:
    /// "i can't tell what it'll earn b/c it doesn't say the rate").** The
    /// Tacit chain's contract on Ethereum holds its pool and its shares; a
    /// share is the pool over the shares, each with the contract's virtual 1
    /// TAC, so only the chain's fees move it. Read now and 216,000 blocks
    /// back (an archive read, as Olla's rate), a year's worth: what it
    /// earned, never a promise, for anyone, open or not. Nil where the node
    /// keeps no history; then the marks this phone kept stand in.
    private(set) var chainYield: Double?
    private var chainYieldAt: Date?

    func readChainYield() async {
        guard !DemoMode.isActive else { return }
        if let at = chainYieldAt, Date.now.timeIntervalSince(at) < 3_600 { return }
        guard let net = YourAccountOp.networks.first(where: { $0.chainId == 1 }) else { return }
        async let now = Self.sharePrice(net, at: "latest")
        guard let headHex = try? await YourAccountChain.rpc(net, "eth_blockNumber", []) as? String,
              let head = Int(AaveLend.decimal(hex: headHex)), head > OllaStake.windowBlocks else { return }
        let then = await Self.sharePrice(net, at: "0x" + String(head - OllaStake.windowBlocks, radix: 16))
        guard let n = await now, let t = then, t > 0, n >= t else { return }
        let apy = pow(n / t, 365 / OllaStake.windowDays) - 1
        guard apy.isFinite, apy >= 0, apy < 100 else { return }
        chainYield = apy
        chainYieldAt = .now
    }

    /// One share in TAC at a block: (pool + 1) / (shares + 1), in TAC.
    private nonisolated static func sharePrice(_ net: YourAccountOp.Network, at block: String) async -> Double? {
        async let pool = chainWord(net, "pool()", at: block)
        async let shares = chainWord(net, "shares()", at: block)
        guard let p = await pool, let s = await shares else { return nil }
        return (p / 1e8 + 1) / (s / 1e8 + 1)
    }

    /// A one-word view of the Tacit chain's contract, in its 8-decimal units.
    private nonisolated static func chainWord(_ net: YourAccountOp.Network, _ signature: String, at block: String) async -> Double? {
        let data = SafeABI.hex(YourAccount.sel(signature))
        guard let hex = try? await YourAccountChain.rpc(net, "eth_call", [["to": TacitChain.blocks, "data": data], block]) as? String,
              hex.count >= 66 else { return nil }
        return Double(AaveLend.decimal(hex: hex))
    }

    /// The rate Earn shows: the chain's last 30 days, else the phone's marks.
    func earnRate(_ r: Reading) -> Double? { earnRateOver(r)?.apy }

    /// The rate and the days it was earned over, for "last 30 days".
    func earnRateOver(_ r: Reading) -> (apy: Double, days: Int)? {
        if let chainYield { return (chainYield, Int(OllaStake.windowDays)) }
        return r.chainAPY()
    }

    /// The demo's Tacit account: sample money on both networks, open, read
    /// from nowhere (the demo reaches no host). Its pool sizes are the real
    /// ones read on 2026-11-24.
    static let demoReading = Reading(
        coSigner: YourAccountDemo.signer,
        address: "bp1qff6cr0pdgh7w3k9t5m2x8v4n6j0c1ryz5e8q2u7a4s9d3fx9k2",
        receive: "0x9c4C4932dcc0911951fD4E2d77e3cb07FaB441c4",
        held: [Held(chainId: 1, network: "Ethereum", eth: 0.42, waiting: 0, pool: 14.7, reached: true),
               Held(chainId: 4663, network: "Robinhood", eth: 0.03, waiting: 0.01, pool: 0.10, reached: true)],
        asOf: .now, publicTAC: 240, privateTAC: 310, accountTAC: 55, defiTAC: 0,
        chainAddress: "tc1" + String(repeating: "3f", count: 40) + "c91d",
        tacitAddress: "tacit1qzxs98z4xrjrsh4ug8x6lqjhahu69w40s5r2gzv3qvs3umkh8qss8mt8qgy4klc5s4jvg4jztxyxdmzj7afnez4q9daxgk2tyslc2q6wkea5zqedgepquj3nd38ar88gkajywrlnqfrcg7fmd09mg7327sx5f0zqyykjys4ky9kv6mswz0rclnyrxqhqexeuhazptz7qmq66x6rahxpqs4e2cf0r9x2w0nhxje4zslsz0yqekkwg5ty0uxp62q5n3prnr6vkegchmgcxav6w5xgv6sh0hl7vdcnnxrysfvjur2as4rd54v437l2q4kmswn",
        chainRate: 1.0123, earnedTAC: 2.1, chainNotes: 12_135, earnedSince: Date.now.addingTimeInterval(-21 * 86_400),
        receiveNetwork: "Ethereum", farmed: TacitFarms.demoPositions,
        rateMarks: [RateMark(at: Date.now.addingTimeInterval(-21 * 86_400), rate: 1.0055)])
    static let demoPrice = 3_850.0
    static let demoTacPrice = 0.78

    var phase: Phase { DemoMode.isActive ? .open : livePhase }
    var reading: Reading? { DemoMode.isActive ? Self.demoReadingShown : liveReading }
    /// The demo's reading, as it is shown.
    private static var demoReadingShown: Reading {
        #if DEBUG
        // `-tacitBitcoinSample 40`: TAC on Bitcoin on the demo, nothing read.
        let onBitcoin = UserDefaults.standard.double(forKey: "tacitBitcoinSample")
        if onBitcoin > 0 {
            var r = demoReading
            r.bitcoinTAC = onBitcoin; r.bitcoinBTC = 0.0021; r.bitcoinTokens = [.init(name: "tETH", amount: 0.05)]
            return r
        }
        #endif
        return demoReading
    }
    /// **ONE RULE FOR "YOU HAVE TACIT":** a reading, and a
    /// co-signer to open it. Every Move list asks this, never its own.
    var connected: Bool { reading != nil && (!YourAccountFacts.coSigners.isEmpty || DemoMode.isActive) }
    /// Dollars per ETH, as last priced; nil until a price has answered.
    var ethPrice: Double? { DemoMode.isActive ? Self.demoPrice : livePrice }

    private static let readingKey = "tacit.reading.v1"
    private static let priceKey = "tacit.ethPrice.v1"
    private static let tacPriceKey = "tacit.tacPrice.v1"
    private static let coinPricesKey = "tacit.coinPrices.v1"
    private static let farmsKey = "tacit.farms.v1"
    private var liveFarms: TacitFarms.Reading?

    /// Tacit's farms as last read: public facts, kept between
    /// launches, read again each time the account opens.
    var farms: TacitFarms.Reading? { DemoMode.isActive ? TacitFarms.demo : liveFarms }

    /// Your farm positions in dollars: their shares at today's pool and the
    /// TAC they earned, unclaimed; nil when none was read or TAC has no price.
    var farmUSD: Double? {
        guard let positions = reading?.farmed, !positions.isEmpty, let farms, let tacPrice else { return nil }
        let tac = positions.reduce(0.0) { $0 + (TacitFarms.worthTAC($1, in: farms) ?? 0) + $1.pendingTAC }
        return tac * tacPrice
    }

    /// One position in dollars, shares and earned TAC together.
    func farmUSD(_ position: TacitFarms.Position) -> Double? {
        guard let farms, let tacPrice, let worth = TacitFarms.worthTAC(position, in: farms) else { return nil }
        return (worth + position.pendingTAC) * tacPrice
    }

    /// Dollars per TAC, as DeFiLlama last priced the token; nil until it has.
    var tacPrice: Double? { DemoMode.isActive ? Self.demoTacPrice : liveTacPrice }

    /// TAC's move over the last day, as a fraction (0.02 is 2% up); nil until
    /// DeFiLlama has said. Not kept between launches: a day's move goes stale.
    var tacMove: Double? { DemoMode.isActive ? 0.024 : liveTacMove }

    /// Public and private TAC in dollars; nil when none was read or TAC has
    /// no price.
    var tacUSD: Double? {
        guard let tac = reading?.tac, let tacPrice else { return nil }
        return tac * tacPrice
    }

    /// What the PAGE adds up: private ETH and public TAC. The Wallet's totals
    /// keep `usd`, the private ETH alone: the public TAC sits in your
    /// co-signer's own wallet, which a followed wallet may already count.
    var pageUSD: Double? {
        guard let reading else { return nil }
        let tac = reading.tac ?? 0
        if reading.ethAll > 0, usd == nil { return nil }
        if tac > 0, tacUSD == nil { return nil }
        return (usd ?? 0) + (tacUSD ?? 0)
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.readingKey),
           let kept = try? JSONDecoder().decode(Reading.self, from: data) {
            liveReading = kept
        }
        let price = UserDefaults.standard.double(forKey: Self.priceKey)
        if price > 0 { livePrice = price }
        let tac = UserDefaults.standard.double(forKey: Self.tacPriceKey)
        if tac > 0 { liveTacPrice = tac }
        if let coins = UserDefaults.standard.dictionary(forKey: Self.coinPricesKey) as? [String: Double] {
            liveCoinPrices = coins
        }
        if let data = UserDefaults.standard.data(forKey: Self.farmsKey),
           let kept = try? JSONDecoder().decode(TacitFarms.Reading.self, from: data) {
            liveFarms = kept
        }
    }

    var isOpen: Bool { phase == .open || phase == .reading }

    /// How long a reading counts in the Wallet's totals: three days, as a
    /// lent reading does (`LendMove`). Past it the page still shows it, dated.
    static let countsFor: TimeInterval = 3 * 86_400

    /// What the Wallet's totals add: the last reading's dollars while it is
    /// recent and its co-signer is still this account's; nil otherwise.
    var countedUSD: Double? {
        guard let reading, !tacUnread, let usd = privateUSD else { return nil }
        if DemoMode.isActive { return usd }
        guard Date.now.timeIntervalSince(reading.asOf) < Self.countsFor,
              YourAccountFacts.coSigners.contains(where: { $0.caseInsensitiveCompare(reading.coSigner) == .orderedSame })
        else { return nil }
        return usd
    }

    /// **HOLDINGS NEVER HIDES A READ IN PROGRESS OR ONE THAT FAILED (user,
    /// 2026-12-01: "my tacit balance isn't showing up and i disconnected and
    /// reconnected").** A reconnect starts with no reading and no price, and
    /// the place was drawn only once `countedUSD` had a figure: a minutes-long
    /// first scan, or a failure, showed nothing at all. Nil when there is
    /// nothing to say.
    var statusLine: String? { status?.words }

    /// What Holdings says under Tacit's name, and whether it is a warning.
    struct Status: Equatable {
        let words: String
        /// What it is about, on the second line: the failure's own words,
        /// or the parts not read.
        var detail: String? = nil
        let warns: Bool
        /// A tap reads again: nothing is reading now.
        let readsAgain: Bool
    }

    /// The parts of the last open that did not answer: the rest
    /// was read, so the account is open, and these lines stand on older
    /// figures or none.
    enum Part: Hashable { case chain, defi, publicTAC }
    private(set) var missed: Set<Part> = []

    /// **ONE LINE, MOST URGENT FIRST (user, 2026-12-02):**
    /// a read under way; a failure; the parts a read missed; else how old
    /// the reading is, once it is over an hour, and past three days that it
    /// is no longer in your total. Nil with nothing to say.
    var status: Status? {
        guard !DemoMode.isActive else { return nil }
        switch livePhase {
        case .connecting: return Status(words: String(localized: "Connecting privately…"), warns: false, readsAgain: false)
        case .signing: return Status(words: String(localized: "Waiting on your co-signer"), warns: false, readsAgain: false)
        case .reading: return Status(words: String(localized: "Reading…"), warns: false, readsAgain: false)
        case .failed(let why): return Status(words: String(localized: "Couldn't read Tacit"), detail: why, warns: true, readsAgain: true)
        case .closed, .open: break
        }
        if let parts = Self.missedWords(missed) {
            return Status(words: String(localized: "Couldn't read all of it"), detail: parts, warns: true, readsAgain: true)
        }
        guard let reading, isMine else { return nil }
        let age = Date.now.timeIntervalSince(reading.asOf)
        if age >= Self.countsFor {
            let day = reading.asOf.formatted(.dateTime.month(.abbreviated).day())
            return Status(words: String(localized: "Read \(day) · not in your total"), warns: true, readsAgain: true)
        }
        guard age >= 3_600 else { return nil }
        return Status(words: String(localized: "Read \(reading.asOf.formatted(.relative(presentation: .named)))"),
                      warns: false, readsAgain: true)
    }

    /// "Tacit chain and DeFi pool": each part that did not answer.
    nonisolated static func missedWords(_ parts: Set<Part>) -> String? {
        let names = [(Part.chain, String(localized: "Tacit chain")), (.defi, String(localized: "DeFi pool")),
                     (.publicTAC, String(localized: "Public TAC"))]
            .filter { parts.contains($0.0) }.map(\.1)
        guard !names.isEmpty else { return nil }
        return names.formatted(.list(type: .and))
    }

    var failed: Bool { status?.warns == true }

    /// What a move's foot says while it opens the account: the co-signer
    /// only while it signs (user, 2026-12-02: "nothing happens after this",
    /// of "Your co-signer signs" long after it had).
    var openingWord: String {
        switch phase {
        case .connecting: String(localized: "Connecting…")
        case .signing: String(localized: "Your co-signer signs")
        default: String(localized: "Reading…")
        }
    }

    /// Connecting, signing or reading.
    var isBusy: Bool {
        switch livePhase {
        case .connecting, .signing, .reading: true
        default: false
        }
    }

    /// **NO TAC READ YET IS NOT $0 (user, 2026-12-02: "i reconnected tacit
    /// and my balance says 0").** A reconnect starts from nothing, and the
    /// pools, read first, hold no ETH: the place summed to $0 for the
    /// minutes the chain took. While your TAC has never been read and a read
    /// is under way, or the chain read failed, the place is unpriced.
    var tacUnread: Bool {
        guard !DemoMode.isActive, let reading, reading.privateTACAll == nil else { return false }
        return isBusy || missed.contains(.chain)
    }

    /// The last reading is this account's: its co-signer is still yours.
    var isMine: Bool {
        guard let reading else { return false }
        if DemoMode.isActive { return true }
        #if DEBUG
        if sampleIsMine { return true }
        #endif
        return YourAccountFacts.coSigners.contains(where: { $0.caseInsensitiveCompare(reading.coSigner) == .orderedSame })
    }

    /// The last reading is this account's and recent enough to count.
    var isCurrent: Bool {
        guard let reading, isMine else { return false }
        return DemoMode.isActive || Date.now.timeIntervalSince(reading.asOf) < Self.countsFor
    }

    /// **AN OLD READING STAYS, DATED (retiring the three-day
    /// vanishing):** Holdings and Home draw Tacit's place for any reading of
    /// yours, a read under way or a failure; only the totals stop at three
    /// days (`countedUSD`).
    var shownInHoldings: Bool { countedUSD != nil || isMine || statusLine != nil }

    /// Reads again with your co-signer, from a status line's tap.
    func readAgain() {
        guard let coSigner = YourAccountFacts.coSigners.first else { return }
        Task { await open(coSigner: coSigner) }
    }

    /// The engine dropped its page (iOS reclaimed it, or it failed): the key
    /// went with it, so the account is closed.
    func engineStopped() {
        keyPrint = nil
        unread = nil
        if livePhase == .open || livePhase == .reading { livePhase = .closed }
    }

    /// The private TAC on the Tacit chain, in dollars; nil when it was not
    /// read or TAC has no price.
    var privateTacUSD: Double? {
        guard let tac = reading?.privateTACAll, let tacPrice else { return nil }
        return tac * tacPrice
    }

    /// TAC on Bitcoin in dollars; nil when not read, none, or unpriced.
    var bitcoinTacUSD: Double? {
        guard let tac = reading?.bitcoinTAC, tac > 0, let tacPrice else { return nil }
        return tac * tacPrice
    }

    /// The bitcoin at the key's address in dollars; nil when none or unpriced.
    var bitcoinBtcUSD: Double? {
        guard let btc = reading?.bitcoinBTC, btc > 0, let price = coinPrice("btc") else { return nil }
        return btc * price
    }

    /// The account's PRIVATE money in dollars, what the Wallet's Private
    /// total counts: private ETH and private TAC, and what Starfish holds. Public TAC is left out: it
    /// is in your co-signer's own wallet. nil when nothing held has a price.
    var privateUSD: Double? {
        let starfish = TacitStarfish.shared.countedUSD
        guard reading != nil, usd != nil || privateTacUSD != nil || bitcoinTacUSD != nil || bitcoinBtcUSD != nil || farmUSD != nil || starfish != nil else { return nil }
        return (starfish ?? 0) + (usd ?? 0) + (privateTacUSD ?? 0) + (bitcoinTacUSD ?? 0) + (bitcoinBtcUSD ?? 0) + (farmUSD ?? 0) + (reading?.defiOthers.compactMap { usd(coin: $0.name, $0.amount) }.reduce(0, +) ?? 0)
    }

    /// A DeFi pool coin in dollars: Tacit's USD, USDC and USDT at a dollar,
    /// wTAC at TAC's price (it unwraps one for one), cBTC at Bitcoin's and
    /// wstETH at its own, both from the wallet's mainnet prices; SPX and any
    /// other coin stand as amounts, never a guess.
    func usd(coin: String, _ amount: Double) -> Double? {
        switch coin {
        case "USD", "USDC", "USDT", "DAI": amount
        case "wTAC": tacPrice.map { amount * $0 }
        case "BTC", "wstETH": coinPrice(coin.lowercased()).map { amount * $0 }
        default: nil
        }
    }

    /// TAC in ETH and ETH and Bitcoin in dollars, for a farm's price check
    /// against the market (Tacit's `marketOf`); 0 where none was read, which
    /// Tacit reads as "not checked" and asks a tick for.
    var farmMarket: (tacEth: Double, ethUsd: Double, btcUsd: Double) {
        let eth = ethPrice ?? 0
        return (tacEth: eth > 0 ? (tacPrice ?? 0) / eth : 0, ethUsd: eth, btcUsd: coinPrice("btc") ?? 0)
    }

    /// A mainnet price by lowercase symbol: the demo's invented one, or the
    /// last one read.
    private func coinPrice(_ symbol: String) -> Double? {
        DemoMode.isActive
            ? MainnetPrices.ids[symbol].flatMap { MainnetPrices.demoPrices[$0] }
            : liveCoinPrices[symbol]
    }

    /// The account's private ETH in dollars at the last reading; nil with no
    /// reading or no price.
    var usd: Double? {
        guard let reading, let ethPrice else { return nil }
        return reading.ethAll * ethPrice
    }

    func usd(_ held: Held) -> Double? {
        ethPrice.map { held.eth * $0 }
    }

    /// Your share of a network's pool, 0...1; nil when the pool was not
    /// read or you hold nothing there.
    static func share(_ held: Held) -> Double? {
        guard let pool = held.pool, pool > 0, held.eth > 0 else { return nil }
        return min(1, held.eth / pool)
    }

    /// From this share up, the pool is too small to hide the amount well:
    /// a tenth of everything in it.
    static let thinShare = 0.10

    // MARK: - Opening and closing

    /// Asks `coSigner`'s wallet for Tacit's signature, opens the account it
    /// makes and reads it. A cancelled ask leaves the page as it was.
    /// `forMove`: a send waits on the open account, not on its balances,
    /// so the reads wait until `readAfterMove`.
    func open(coSigner: String, forMove: Bool = false) async {
        guard !DemoMode.isActive, livePhase != .connecting, livePhase != .signing, livePhase != .reading else { return }
        // The reads go through Tor on iOS, and a cold start takes about a
        // minute: wait for it BEFORE the co-signer signs, so a signature is
        // never spent on a read that cannot leave.
        if TorRoute.available, !TorClient.shared.isConnected {
            livePhase = .connecting
            let began = Date()
            TorClient.shared.start()
            while !TorClient.shared.isConnected, Date().timeIntervalSince(began) < 90 {
                try? await Task.sleep(for: .milliseconds(500))
            }
            guard TorClient.shared.isConnected else {
                livePhase = .failed(String(localized: "Tor could not connect"))
                return
            }
        }
        livePhase = .signing
        var key: [UInt8]
        do {
            key = try await TacitPocket.signIn(coSigner: coSigner)
        } catch is CancellationError {
            livePhase = .closed
            return
        } catch {
            livePhase = .failed(Self.words(error))
            return
        }
        defer { for i in key.indices { key[i] = 0 } }
        keyPrint = Array(SHA256.hash(data: key))
        livePhase = .reading
        do {
            let opened = try await TacitPocket.open(key: key)
            if forMove {
                unread = (opened, coSigner)
                livePhase = .open
                return
            }
            await readAll(opened, coSigner: coSigner)
        } catch {
            TacitEngine.shared.stop()
            livePhase = .failed(Self.words(error))
        }
    }

    /// The account a move opened and nothing has read yet.
    @ObservationIgnored private var unread: (opened: TacitEngineWire.Opened, coSigner: String)?

    /// Every balance, once the move that opened the account is over.
    func readAfterMove() async {
        guard let (opened, coSigner) = unread, TacitEngine.shared.isOpen, livePhase == .open else { return }
        livePhase = .reading
        await readAll(opened, coSigner: coSigner)
    }

    private func readAll(_ opened: TacitEngineWire.Opened, coSigner: String) async {
        unread = nil
        let me = coSigner.lowercased()
        let prior = liveReading.flatMap { $0.coSigner == me ? $0 : nil }
        let networks = await TacitPocket.networks(opened)
        // Nothing answered: that is an outage, never a reading. The last
        // one stands, with its own date.
        guard networks.contains(where: { $0.reading != nil }) else {
            TacitEngine.shared.stop()
            livePhase = .failed(String(localized: "Tacit could not be read"))
            return
        }
        let held = networks.map { n in
            Held(chainId: n.network.chainId, network: n.network.name,
                 eth: n.reading.flatMap { Self.eth($0.balance) } ?? prior?.held.first { $0.chainId == n.network.chainId }?.eth ?? 0,
                 waiting: n.reading.flatMap { Self.eth($0.waiting) } ?? 0,
                 pool: n.reading.flatMap { $0.pool }.flatMap { Self.eth($0) },
                 reached: n.reading != nil)
        }
        // **ROWS FILL IN AS EACH READ LANDS (user, 2026-11-24, "do all",
        // of "open instantly, then refresh").** The networks first, the
        // last reading's TAC standing until its own read replaces it.
        var reading = prior ?? Reading(coSigner: me, address: "", receive: "", held: [], asOf: .now)
        let paidAt = networks.first { !$0.receive.isEmpty }
        reading = Reading(coSigner: me, address: opened.address ?? reading.address,
                          receive: paidAt?.receive ?? reading.receive,
                          held: held, asOf: .now, publicTAC: reading.publicTAC, privateTAC: reading.privateTAC,
                          privateElsewhere: reading.privateElsewhere, defiTAC: reading.defiTAC, defiCoins: reading.defiCoins,
                          chainAddress: reading.chainAddress, tacitAddress: reading.tacitAddress, chainShares: reading.chainShares,
                          chainRate: reading.chainRate, earnedTAC: reading.earnedTAC, chainNotes: reading.chainNotes,
                          earnedSince: reading.earnedSince,
                          receiveNetwork: paidAt.map { $0.network.name } ?? reading.receiveNetwork,
                          farmed: reading.farmed, rateMarks: reading.rateMarks)
        reading.accountTAC = prior?.accountTAC
        reading.bitcoinTAC = prior?.bitcoinTAC
        reading.bitcoinBTC = prior?.bitcoinBTC
        reading.bitcoinTokens = prior?.bitcoinTokens
        keep(reading)
        missed = []
        // Public TAC on both keys, the prices, the Tacit chain and the
        // DeFi pool, side by side: none needs another's answer, and each
        // is kept the moment it answers.
        await withTaskGroup(of: Void.self) { group in
            group.addTask { @MainActor in
                if let tac = await Self.readTrying({ await TacitPocket.publicTAC(of: coSigner) }) { self.update(me) { $0.publicTAC = tac } }
                else { self.missed.insert(.publicTAC) }
            }
            if let account = YourAccountKey.address {
                group.addTask { @MainActor in
                    if let tac = await Self.readTrying({ await TacitPocket.publicTAC(of: account) }) { self.update(me) { $0.accountTAC = tac } }
                }
            }
            group.addTask { @MainActor in await self.readPrice() }
            group.addTask { @MainActor in
                guard let chain = await TacitPocket.chain(coSigner: coSigner) else { self.missed.insert(.chain); return }
                self.takeChain(chain, coSigner: me)
            }
            group.addTask { @MainActor in
                guard let defi = await TacitPocket.defi() else { self.missed.insert(.defi); return }
                self.update(me) { Self.apply(defi, to: &$0) }
                // Your farm positions after the DeFi read: the pool's
                // logs it read are kept, so this pass reads only the farm's.
                if let farmed = await TacitPocket.farmed() { self.update(me) { $0.farmed = farmed } }
            }
            group.addTask { @MainActor in await self.readFarms() }
            group.addTask { @MainActor in
                if let side = await TacitPocket.bitcoinSide() {
                    self.update(me) { $0.bitcoinTAC = side.tac; $0.bitcoinBTC = side.btc; $0.bitcoinTokens = side.tokens }
                }
            }
        }
        livePhase = .open
    }

    /// The DeFi read into a reading: every coin it names when the page says
    /// them, its cTAC alone from a page built before.
    static func apply(_ defi: TacitEngineWire.DefiReading, to reading: inout Reading) {
        if let held = defi.held {
            let coins = TacitFarms.coins(held)
            reading.defiTAC = coins.tac
            reading.defiCoins = coins.others
        } else {
            reading.defiTAC = TacitEngineWire.tac(defi.worth).map { NSDecimalNumber(decimal: $0).doubleValue }
        }
    }

    /// Tacit's farms, read for anyone; kept as they answer.
    func readFarms() async {
        guard !DemoMode.isActive, let farms = await TacitPocket.farms() else { return }
        liveFarms = farms
        if let data = try? JSONEncoder().encode(farms) { DefaultsWrite.set(data, forKey: Self.farmsKey) }
    }

    /// Earn's farms when none was read, or the last is over an hour old.
    /// The farm read needs no key, so it never waits for the account to be
    /// opened again: build 1094 read farms only on opening, and an account
    /// opened before it showed no farms at all.
    func readFarmsIfStale() async {
        guard !DemoMode.isActive, !readingFarms,
              liveFarms.map({ Date.now.timeIntervalSince($0.asOf) > 3_600 }) ?? true else { return }
        readingFarms = true
        defer { readingFarms = false }
        await readFarms()
    }
    @ObservationIgnored private var readingFarms = false

    /// Whether `key` is the key the open account was made from.
    func isKey(_ key: [UInt8]) -> Bool {
        guard let keyPrint, livePhase == .open || livePhase == .reading else { return false }
        return Array(SHA256.hash(data: key)) == keyPrint
    }

    /// A Tacit chain read made after the account opened (a deposit landed).
    /// Every caller is a move of your own ending (a deposit landed, a send
    /// or a payout done): its rise or fall is yours, never a payment, and it
    /// becomes the next reading's baseline.
    func applyChain(_ chain: TacitEngineWire.ChainReading, coSigner: String) {
        takeChain(chain, coSigner: coSigner.lowercased(), noticing: false)
    }

    // MARK: - Money someone sent you

    /// **A RISE YOUR OWN MOVES DO NOT EXPLAIN IS A PAYMENT IN (user,
    /// 2026-12-02, of "no notification when someone pays you").** Tacit
    /// keeps who paid you private, so a payment from another Tacit account
    /// is known only as your shares rising between two chain readings. As
    /// Aztec's (`AztecAccountStore.risen`): told at once and landed in
    /// Activity. Never on the first reading, and never across a move of
    /// your own (`ownMoveStarted`): a deposit or a send's change would read
    /// as a payment, so that reading says nothing rather than guess.
    private func takeChain(_ chain: TacitEngineWire.ChainReading, coSigner me: String, noticing: Bool = true) {
        let before = liveReading.flatMap { $0.coSigner == me ? $0 : nil }
        update(me) { Self.apply(chain, to: &$0) }
        guard noticing, !DemoMode.isActive, let before, let was = before.chainShares, let since = before.chainAsOf,
              let after = liveReading, let now = after.chainShares, let rate = after.chainRate,
              !(lastOwnMove.map { $0 >= since } ?? false),
              TacitShield.shared.arriving.isEmpty, !TacitOut.shared.inFlight,
              let tac = Self.receivedTAC(was: was, now: now, rate: rate) else { return }
        let title = String(localized: "Received \(TacitAccountRows.amount(tac)) TAC privately on Tacit")
        NSLog("tacitEngine| paid | %@", title)
        if let context = SharedStore.live?.mainContext {
            PrivateActivity.landTacitReceived(title: title, context: context)
        }
        let id = "tacit-in:\(Int(Date().timeIntervalSince1970))"
        Task { await Notifications.outcome(.moneyInPrivately, id: id, place: TacitAccount.name, body: title,
                                           mark: TacitAccount.name, awayOnly: false) }
    }

    /// The TAC a rise in shares is worth, or nil under a hundred-thousandth
    /// of a share (rounding, never a payment).
    nonisolated static func receivedTAC(was: Double, now: Double, rate: Double) -> Double? {
        let rise = now - was
        guard rise >= 0.000_01, rate > 0 else { return nil }
        return rise * rate
    }

    /// When your last Tacit move began, kept between launches: a chain
    /// reading taken across it cannot tell your own notes from a payment.
    private(set) var lastOwnMove: Date? = {
        let t = UserDefaults.standard.double(forKey: "tacit.lastOwnMove.v1")
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }()

    /// Make private, a send and leaving a farm call this as they begin.
    func ownMoveStarted() {
        lastOwnMove = .now
        UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: "tacit.lastOwnMove.v1")
    }

    /// A Tacit chain reading into a reading: what is held, the address, and
    /// what the shares earned since the last reading on the same shares.
    static func apply(_ chain: TacitEngineWire.ChainReading, to r: inout Reading) {
        let tac = { (hex: String) in TacitEngineWire.tac(hex).map { NSDecimalNumber(decimal: $0).doubleValue } }
        r.privateTAC = tac(chain.worth)
        r.chainAsOf = .now
        r.privateElsewhere = chain.elsewhere
        r.chainAddress = chain.chainAddress
        if let whole = chain.tacitAddress { r.tacitAddress = whole }
        if chain.leaves > 0 { r.chainNotes = chain.leaves }
        guard let shares = tac(chain.shares), let pool = tac(chain.pool), let all = tac(chain.allShares) else { return }
        // Tacit's own rate: a share is the pool over the shares, each with
        // the contract's virtual 1 TAC (`VIRTUAL`, 1e8 units).
        let rate = (pool + 1) / (all + 1)
        if let before = r.chainShares, let was = r.chainRate, before > 0, rate > was {
            r.earnedTAC = (r.earnedTAC ?? 0) + before * (rate - was)
        }
        if r.earnedSince == nil { r.earnedSince = .now }
        // **THE FIRST MARK, FROM WHAT WAS EARNED.** A reading
        // kept before marks were recorded holds the TAC its shares earned
        // since `earnedSince`: the price then was the price now less what
        // each share earned, exact while the shares were not changed.
        if r.rateMarks == nil, let earned = r.earnedTAC, let since = r.earnedSince, let held = r.chainShares, held > 0,
           rate - earned / held > 0 {
            r.rateMarks = [RateMark(at: since, rate: rate - earned / held)]
        }
        r.rateMarks = Self.marked(r.rateMarks ?? [], rate: rate)
        r.chainShares = shares
        r.chainRate = rate
    }

    /// The marks with today's price: one a day at most, none past 31 days.
    static func marked(_ marks: [RateMark], rate: Double, now: Date = .now) -> [RateMark] {
        var out = marks.filter { now.timeIntervalSince($0.at) <= 31 * 86_400 }
        if out.last.map({ now.timeIntervalSince($0.at) >= 86_400 }) ?? true {
            out.append(RateMark(at: now, rate: rate))
        }
        return out
    }

    /// Your public TAC again, in your co-signer's wallet and your Casberi
    /// account: two balance reads, no key (after back to public).
    func readPublic() async {
        guard !DemoMode.isActive, let me = liveReading?.coSigner else { return }
        if let tac = await Self.readTrying({ await TacitPocket.publicTAC(of: me) }) { update(me) { $0.publicTAC = tac } }
        if let account = YourAccountKey.address, let tac = await Self.readTrying({ await TacitPocket.publicTAC(of: account) }) {
            update(me) { $0.accountTAC = tac }
        }
    }

    /// **A PUBLIC READ IS TRIED THREE TIMES (user, 2026-11-27: "when i try
    /// to make it private i am told i don't have any tac").** One read
    /// through Tor that did not answer left your account's TAC unread, and
    /// Make private took unread for none.
    private static func readTrying(_ read: () async -> Double?) async -> Double? {
        for attempt in 0..<3 {
            if attempt > 0 { try? await Task.sleep(for: .seconds(Double(2 * attempt))) }
            if let v = await read() { return v }
        }
        return nil
    }

    /// The farms you are in that stop paying within a week, or have:
    /// Needs you's rows. None while the account is not connected.
    var farmAsks: [TacitFarms.Ask] {
        guard connected, let positions = reading?.farmed else { return [] }
        return TacitFarms.asks(positions, in: farms)
    }

    // MARK: - Fees, as Earn says them

    /// Ethereum's gas price, wei, for a fee that includes your account's own
    /// send; nil until read.
    private(set) var ethGasWei: Decimal?

    /// Reads Ethereum's gas price, as Earn's Aave rows read theirs.
    func readGasPrice() async {
        if DemoMode.isActive { ethGasWei = 400_000_000; return }
        guard let hex = try? await YourAccountChain.rpc(YourAccountOp.ethereum, "eth_gasPrice", []) as? String,
              let wei = Decimal(string: AaveLend.decimal(hex: hex)) else { return }
        ethGasWei = wei
    }

    /// Gas a call from your Casberi account takes, with its own calls
    /// around it: Earn's measured figure for a lend (`LendMove.gas`).
    static let accountGas = LendMove.gas

    /// **ONE FEE, IN DOLLARS, AS EVERY EARN PAGE SAYS IT (user, 2026-11-27:
    /// "shouldn't they all be consistent?").** Tacit's cut in TAC, plus ETH
    /// a step pays (a farm's relay fee), plus the gas of a send from your
    /// account, as one figure: "about $0.42", or "under $0.01". Nil while a
    /// part has no price.
    func feeCost(tac: Double = 0, eth: Double = 0, accountGas: Bool = false) -> PrivateCost? {
        var usd = 0.0
        if tac > 0 { guard let tacPrice else { return nil }; usd += tac * tacPrice }
        var ethTotal = eth
        if accountGas {
            guard let gas = ethGasWei else { return nil }
            ethTotal += NSDecimalNumber(decimal: Decimal(Self.accountGas) * gas / pow(10, 18)).doubleValue
        }
        if ethTotal > 0 { guard let ethPrice else { return nil }; usd += ethTotal * ethPrice }
        return PrivateCost(usd: usd, parts: [])
    }

    /// The DeFi pool and your farm positions again, after a farm was left:
    /// what it paid back, and the position gone.
    func readDefiAndFarms(coSigner: String) async {
        guard !DemoMode.isActive, TacitEngine.shared.isOpen else { return }
        let me = coSigner.lowercased()
        if let defi = await TacitPocket.defi() { update(me) { Self.apply(defi, to: &$0) } }
        if let farmed = await TacitPocket.farmed() { update(me) { $0.farmed = farmed } }
    }

    /// Changes the kept reading in place, if it is still this co-signer's.
    private func update(_ coSigner: String, _ change: (inout Reading) -> Void) {
        guard var r = liveReading, r.coSigner == coSigner else { return }
        change(&r)
        keep(r)
    }

    /// Closes the account: the page, and the key with it, are dropped. The
    /// last reading stays.
    func close() {
        guard !DemoMode.isActive else { return }
        keyPrint = nil
        TacitEngine.shared.stop()
        livePhase = .closed
    }

    /// Removing the app forgets the reading too.
    func forget() {
        close()
        if let coSigner = liveReading?.coSigner { TacitChainScan.forget(coSigner) }
        TacitStarfish.shared.forget()
        liveReading = nil
        missed = []
        UserDefaults.standard.removeObject(forKey: Self.readingKey)
    }

    /// **THE PRICE ON EVERY OPEN, NO SIGNATURE (user, 2026-12-02: "tacit
    /// coin went up 15% in value today but my balance is the same").** The
    /// prices were read only inside `open`, which your co-signer signs, so
    /// a balance kept yesterday's TAC price until Read again. A price needs
    /// no key: read it as the app comes forward, once per ten minutes, for
    /// anyone with a Tacit reading.
    /// A pull is a person asking (`force`): the price now, whatever its age.
    /// **THE POOL'S PUBLIC LOGS, READ AHEAD.** Make private
    /// waits at the hold for every TAC Wrap log, and fetching them there
    /// took minutes on a phone (user, 2026-12-06: "it took 260s"). With
    /// Tacit connected they are fetched ahead, with no key and nothing
    /// signed, at most every `within` seconds; one in flight is joined.
    func warmIfStale(within: TimeInterval = 900) async {
        guard !DemoMode.isActive, connected, !warming,
              warmedAt.map({ Date.now.timeIntervalSince($0) > within }) ?? true else { return }
        warming = true
        defer { warming = false }
        let t = Date()
        do {
            let w = try await TacitEngine.shared.warm()
            warmedAt = .now
            TacitTiming.log.log("tacitEngine| warm | \(w.ms, privacy: .public) ms in the page, \(Int(Date().timeIntervalSince(t) * 1000), privacy: .public) ms with the engine's start")
        } catch {
            TacitTiming.log.log("tacitEngine| warm | failed after \(Int(Date().timeIntervalSince(t) * 1000), privacy: .public) ms")
        }
    }
    @ObservationIgnored private var warming = false
    @ObservationIgnored private var warmedAt: Date?

    func readPriceIfStale(force: Bool = false) async {
        guard !DemoMode.isActive, liveReading != nil, !readingPrice,
              force || (priceReadAt.map({ Date.now.timeIntervalSince($0) > 600 }) ?? true) else { return }
        readingPrice = true
        defer { readingPrice = false }
        await readPrice()
    }
    @ObservationIgnored private var readingPrice = false
    @ObservationIgnored private var priceReadAt: Date?

    func readPrice() async {
        priceReadAt = .now
        // `MainnetPrices` answers by LOWERCASE mainnet symbol: asking for
        // "ETH" and reading ["ETH"] found nothing, so private ETH was never
        // priced.
        let mint = (network: "eth-mainnet", contract: TacitPocket.tacToken)
        // The mainnet prices and TAC's are asked at once.
        async let tacAsked = DefiLlamaPrices.prices(for: [mint])["\(mint.network)|\(mint.contract)"]
        let mainnet = await MainnetPrices.prices(for: ["eth", "btc", "wsteth"])
        if let price = mainnet["eth"], price > 0 {
            livePrice = price
            UserDefaults.standard.set(price, forKey: Self.priceKey)
        }
        let coins = mainnet.filter { $0.key != "eth" && $0.value > 0 }
        if !coins.isEmpty {
            liveCoinPrices.merge(coins) { $1 }
            UserDefaults.standard.set(liveCoinPrices, forKey: Self.coinPricesKey)
        }
        // TAC by its contract, at DeFiLlama, and only a price it stands behind.
        if let tac = await tacAsked,
           tac.confidence >= DefiLlamaPrices.confidenceFloor {
            liveTacPrice = tac.price
            UserDefaults.standard.set(tac.price, forKey: Self.tacPriceKey)
            let id = "ethereum:\(mint.contract)"
            if let root = await IngestSupport.getJSON("https://coins.llama.fi/percentage/\(id)") as? [String: Any],
               let coins = root["coins"] as? [String: Any],
               let percent = (coins[id] as? NSNumber)?.doubleValue, percent.isFinite {
                liveTacMove = percent / 100
            }
        }
    }

    #if DEBUG
    /// A sample reading counts as yours on a simulator with no co-signer.
    @ObservationIgnored private var sampleIsMine = false

    /// `-tacitSample dated|stale|missed|paid`: the TAC-only
    /// sample read 2 or 5 days ago, with the chain and DeFi pool unread, or
    /// a chain reading whose shares rose by 25 TAC an hour after the last.
    private func sampleStates(_ raw: String) {
        sample("tac")
        sampleIsMine = true
        guard var r = liveReading else { return }
        switch raw {
        case "dated": r = Self.redated(r, by: -2 * 86_400)
        case "stale": r = Self.redated(r, by: -5 * 86_400)
        case "missed": missed = [.chain, .defi]
        case "reconnecting":
            // A reconnect mid-read: the pools read, no ETH, no TAC yet.
            r.privateTAC = nil; r.defiTAC = nil
            livePhase = .reading
        case "paid":
            r.chainShares = 10; r.chainRate = 1.0; r.chainAsOf = Date.now.addingTimeInterval(-3_600)
            liveReading = r
            let hex = { (tac: Double) in "0x" + String(UInt64(tac * 1e8), radix: 16) }
            let json = #"{"shares":"\#(hex(35))","worth":"\#(hex(35))","notes":2,"spent":0,"leaves":4812,"pool":"\#(hex(1000))","allShares":"\#(hex(1000))","elsewhere":false,"ms":1,"next":4812,"kept":[],"chainAddress":"tc1sample"}"#
            if let chain = try? JSONDecoder().decode(TacitEngineWire.ChainReading.self, from: Data(json.utf8)) {
                takeChain(chain, coSigner: r.coSigner)
            }
            return
        default: break
        }
        liveReading = r
    }

    private static func redated(_ r: Reading, by seconds: TimeInterval) -> Reading {
        Reading(coSigner: r.coSigner, address: r.address, receive: r.receive, held: r.held,
                asOf: Date.now.addingTimeInterval(seconds), publicTAC: r.publicTAC, privateTAC: r.privateTAC,
                defiTAC: r.defiTAC, chainAddress: r.chainAddress, earnedTAC: r.earnedTAC, earnedSince: r.earnedSince,
                receiveNetwork: r.receiveNetwork)
    }

    /// `-tacitSample open|closed|clear`: a sample reading, so the page can be
    /// looked at on a simulator, where no co-signer's wallet can sign.
    /// Nothing is read and nothing is kept past `clear`.
    func sample(_ raw: String) {
        guard raw != "clear" else { forget(); return }
        if raw == "starfish" {
            sample("tac")
            sampleIsMine = true
            if let me = reading?.coSigner { TacitStarfish.shared.sample(coSigner: me.lowercased()) }
            return
        }
        if ["dated", "stale", "missed", "paid", "reconnecting"].contains(raw) { sampleStates(raw); return }
        liveReading = Reading(coSigner: "0x2c7536e3605d9c16a7a3d7b1898e529396a65c23",
                          address: "bp1qff6cr0pdghsamplesamplesamplesamplesamplex9k2",
                          receive: "0x9c4C4932dcc0911951fD4E2d77e3cb07FaB441c4",
                          held: [Held(chainId: 1, network: "Ethereum", eth: 0.42, waiting: 0, pool: 14.7, reached: true),
                                 Held(chainId: 4663, network: "Robinhood", eth: 0.03, waiting: 0.01, pool: 0.10, reached: true)],
                          asOf: raw == "closed" ? Date.now.addingTimeInterval(-3 * 3600) : .now,
                          publicTAC: 23.85, receiveNetwork: "Ethereum")
        livePrice = 2044
        liveTacPrice = 0.78
        liveTacMove = 0.115
        if raw == "tac" {
            // A TAC-only account, as the user's own reads: no private ETH.
            liveReading = Reading(coSigner: "0x2c7536e3605d9c16a7a3d7b1898e529396a65c23",
                                  address: "bp1qff6cr0pdghsamplesamplesamplesamplesamplex9k2",
                                  receive: "0x9c4C4932dcc0911951fD4E2d77e3cb07FaB441c4",
                                  held: [Held(chainId: 1, network: "Ethereum", eth: 0, waiting: 0, pool: 14.7, reached: true),
                                         Held(chainId: 4663, network: "Robinhood", eth: 0, waiting: 0, pool: 0.10, reached: true)],
                                  asOf: .now, publicTAC: 23.85, privateTAC: 10.02, defiTAC: 0,
                                  chainAddress: "tc1" + String(repeating: "5a", count: 40) + "7e2c",
                                  earnedTAC: 0.04, earnedSince: Date.now.addingTimeInterval(-6 * 86_400),
                                  receiveNetwork: "Ethereum")
        }
        livePhase = raw == "closed" ? .closed : .open
    }
    #endif

    private func keep(_ new: Reading) {
        liveReading = new
        if let data = try? JSONEncoder().encode(new) {
            UserDefaults.standard.set(data, forKey: Self.readingKey)
        }
    }

    private static func eth(_ hex: String) -> Double? {
        TacitEngineWire.eth(hex).map { NSDecimalNumber(decimal: $0).doubleValue }
    }

    /// One plain clause for what went wrong.
    static func words(_ error: Error) -> String {
        if let failure = error as? TacitIdentity.Failure {
            switch failure {
            case .notCanonical: return String(localized: "That wallet's signature cannot open a Tacit account")
            case .malformed: return String(localized: "That wallet did not answer with a signature")
            }
        }
        if let link = error as? YourAccountSignerLink.Failure {
            switch link {
            case .timedOut: return String(localized: "Your co-signer did not answer")
            case .declined, .refused: return String(localized: "Your co-signer declined")
            case .notTheSigner, .notProven: return String(localized: "That wallet is not your co-signer")
            default: return String(localized: "Your co-signer could not be reached")
            }
        }
        return String(localized: "Tacit could not be read")
    }

    /// **AN ACT'S FAILURE IS NOT A READ'S (spec item 5).** A send, a pay or
    /// a swap that stopped on an error nothing above names said "Tacit
    /// could not be read", a read's words; it says the act stopped and the
    /// next step.
    static func actWords(_ error: Error) -> String {
        // The engine's own refusals, each with its next step and, where it
        // stopped before anything went, that nothing did (2026-12-09).
        if let f = error as? TacitEngineWire.Failure {
            switch f.name {
            case "NotOpen": return String(localized: "Your Tacit account didn't open. Try again")
            case "Relay": return String(localized: "No quote from Tacit. Nothing sent. Retry.")
            case "RelayBusy": return String(localized: "Tacit is busy. Nothing was sent. Try again in a minute")
            case "NoPool": return String(localized: "Tacit's pool for that isn't open. Nothing was sent")
            case "TooLittle": return String(localized: "Too little to swap. Nothing was sent")
            case "Moved": return String(localized: "Price moved. Nothing sent. Check the new figures")
            case "NothingQuoted", "NothingProved": return String(localized: "The quote ran out. Nothing was sent. Try again")
            case "NotLanded": return String(localized: "Not landed after 30 minutes. Check Transactions first")
            case "Leader", "ChainRead": return String(localized: "Tacit's chain didn't answer. Try again")
            case "Settling": return String(localized: "Your last Tacit move is still landing. Nothing sent. Retry")
            case "TooManyNotes": return String(localized: "Too many TAC pieces for one send. Nothing sent. Send less")
            case "MoreThanHeld": return String(localized: "More than Tacit holds, with fee. Nothing sent")
            default: break
            }
        }
        let said = words(error)
        guard said == String(localized: "Tacit could not be read") else { return said }
        // **THE CATCH-ALL NAMES ITS CAUSE IN THE LOG (user, 2026-12-10: "i
        // also got 'tacit didn't answer'").** The words stay plain; the
        // console says which error it was, so the next one can be named.
        if let f = error as? TacitEngineWire.Failure {
            NSLog("tacitAct| unnamed | %@ | %@", f.name, String(f.message.prefix(200)))
        } else {
            NSLog("tacitAct| unnamed | %@", String(String(describing: error).prefix(200)))
        }
        return String(localized: "Tacit didn't answer. Try again")
    }

    /// When what the screens draw was read: nil in the demo (its sample is
    /// always now) and before a first reading. Home dates a stale line by it.
    var shownReadAt: Date? { DemoMode.isActive ? nil : reading?.asOf }
}
