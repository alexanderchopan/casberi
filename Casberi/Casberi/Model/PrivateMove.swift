import Foundation
import Observation
import SwiftData

/// **SEND, PRIVATELY.** Two acts on Send, neither a verb:
///
/// - **Into your private balance** (`Mode.deposit`, the recipient "Your
///   private balance"): the private account opens (its seed behind Face ID),
///   the keystore is registered the first time (two transactions, so the
///   notes can be spent later), the deposit is proved on the phone and sent,
///   and the note is kept as waiting for approval.
/// - **From your private balance** (`Mode.send`, the Private switch on): the
///   account opens, finds its notes, proves a withdrawal of the amount to the
///   address, and hands it to 0xBow's relayer, which posts it and pays the
///   gas for a fee. Only APPROVED private money is spendable.
///
/// On Ethereum (every build, `PrivateMainnet.on`) your account
/// sends with Face ID and what moves in earns on Aave (`PrivateOnEthereum`);
/// on Sepolia (DEBUG builds only) the DEBUG test sender sends
/// (`PrivacyTestnetSender`).
@MainActor
@Observable
final class PrivateMove {

    enum Mode: Equatable { case deposit, send }

    enum Stage: Equatable {
        case reading
        case ready
        /// Switch on, nothing approved to spend.
        case nothingPrivate
        /// The sender holds too little Sepolia ETH; the address to fund.
        case needsFunds(String)
        /// Face ID, for the private account's seed.
        case opening
        /// The engine opening the account and reading the pool.
        case preparing
        case registering(Int)
        case proving
        case sending
        case done(String)
        case failed(String)
    }

    var mode: Mode
    var stage: Stage = .reading {
        didSet {
            // **THE SEND SAYS IT TOO (2026-12-09, spec §4):** the relayer
            // reached directly while this move ran, not only for its quote,
            // keeps "Not through Tor" on the receipt.
            if case .done = stage, let began = runBegan, let host = URL(string: network.relayerUrl)?.host(),
               TorFallback.shared.happened(host, since: began) { relayerDirect = true }
            if stage != oldValue { watcher?(self) }
        }
    }
    /// When `run()` began: what the relayer was asked since counts.
    private var runBegan: Date?

    /// **A REFUSED RELAY IS NEVER POSTED FROM YOUR IP (spec 2026-12-10 item
    /// 12).** The fee quote may still go around Tor (`directWhenRefused`);
    /// the relay may not (`TorRoute.neverDirect`), so when every circuit
    /// refused it during this run, the move fails in words that say so.
    ///
    /// Once the proof was handed over, a lost answer is not a refusal: the
    /// relayer may have sent it, so it is never "try again".
    private func failureWords(_ error: Error, network: PrivacyNetwork = .sepolia) -> String {
        let said = Self.words(error, network: network)
        // These two say already what went.
        if case PrivateOnEthereum.Failure.partly = error { return said }
        if case PrivateSendAway.Failure.onItsWay = error { return said }
        let began = runBegan ?? .distantFuture
        let lost = TorFallback.shared.relayWasRefused(since: began)
        guard handedOver else { return lost ? String(localized: "Tor refused the relay: try again in a minute") : said }
        guard Self.mayHaveGone(error, since: began) else { return said }
        return MoveFailure.words(lost ? String(localized: "Privacy Pools did not answer") : said, moved: .maybe)
    }

    /// Face ID has answered for this move in, so its signature asks nothing.
    private var faceIDPassed = false

    /// Whether the relayer has this run's proof, or may have.
    private var handedOver = false

    /// Whether a send handed to the relayer since `began` may have gone though
    /// it threw: an answer was lost on the way, or this one is what a second
    /// copy of the same send draws.
    static func mayHaveGone(_ error: Error, since began: Date) -> Bool {
        if TorFallback.shared.relayWasRefused(since: began) { return true }
        if let f = error as? PrivacyEngineWire.Failure, RelayerRefusal.kind(f.message)?.answersACopy == true { return true }
        return !PrivateOnEthereum.nothingWent(error, handed: true)
    }

    /// **THE SHEET MAY CLOSE (2026-11-27, user: "a banner or something
    /// would be nicer than having to stare at a sheet").** Set when the sheet
    /// closes on a send still going: told each step, so the toast says it and
    /// the Activity row lands without the sheet.
    @ObservationIgnored var watcher: (@MainActor (PrivateMove) -> Void)?
    /// Switch on: who it goes to, an address.
    var recipient: String?
    /// **A ZK.MONEY TAG, PAID FROM YOUR PRIVATE BALANCE.** The
    /// bare tag; its one-time deposit address is asked of zk.money's
    /// resolver at the moment of sending, never kept, and the relayer pays
    /// it in USDC (a deposit takes dollars; your private balance holds USDC
    /// and ETH). Ethereum only. Nil for an address.
    var tag: String?
    /// **ANYONE, WITH A LINK (docs/specs/claim-links-spec.md).** The claim
    /// link this send pays: `recipient` is its address, checked unused and
    /// marked sent just before the relay (`ClaimLinks.ready`). ETH, or USDC
    /// with ETH beside it for the claim's gas (`linkGas`, 2026-12-18).
    var link: ClaimLink.Link?
    /// The one-time address `tag` was paid at.
    private(set) var paidAt: String?
    /// **WHERE A SEND ARRIVES:** Ethereum, or ETH or USDC
    /// to Base or Robinhood through a fresh sender and Across (`PrivateSendAway`).
    var destination: Int = 1
    /// A send of ETH to Base or Robinhood.
    var away: Bool { mode == .send && onEthereum && destination != PrivacyNetwork.ethereum.chainId }
    /// Whether a send may go to Base or Robinhood now: ETH to an address.
    var canGoAway: Bool { mode == .send && onEthereum && (symbol == "ETH" || symbol == "USDC") && tag == nil }
    /// Switch on: the relayer's terms for ETH (`PrivateMoney.relayerTerms`).
    private(set) var terms: PrivateMoney.RelayerTerms?

    /// Where this move happens: Ethereum, or in a DEBUG build Sepolia
    /// (`PrivacyNetwork.current`).
    let network: PrivacyNetwork

    init(mode: Mode = .deposit, recipient: String? = nil) {
        self.mode = mode
        self.recipient = recipient
        self.network = PrivacyNetwork.current(debugAsks: Self.debugNetwork) ?? .ethereum
    }

    /// `-privateNetwork ethereum` (DEBUG): Ethereum in place of Sepolia.
    nonisolated static var debugNetwork: String? {
        #if PHONE_TESTS
        // The phone tests move real money (`PhoneTests`): never Sepolia.
        "ethereum"
        #elseif DEBUG
        UserDefaults.standard.string(forKey: "privateNetwork")
        #else
        nil
        #endif
    }

    var onEthereum: Bool { network.chainId == PrivacyNetwork.ethereum.chainId }

    /// **FROM BASE OR ROBINHOOD, IN ONE GO (2026-12-23).** Moving in, the
    /// public network the money leaves: one signature there, and Across pays
    /// the pool's deposit on Ethereum (`PrivateBridge.ride`). It lands whole
    /// or Across gives it back where it left, so nothing waits on this phone.
    /// Nil is Ethereum itself.
    var origin: YourAccountOp.Network? {
        didSet { if origin?.chainId != oldValue?.chainId { amount = ""; crossingFee = nil; crossingFailure = nil } }
    }
    var sourceChain: Int { origin?.chainId ?? network.chainId }
    var sourceName: String { origin?.name ?? network.name }
    /// The token as the network it leaves names it: Robinhood's dollar is USDG.
    func word(_ symbol: String) -> String { symbol == "USDC" ? origin?.dollarSymbol ?? symbol : symbol }

    /// A move in that failed behind its sheet, for its page to open on again.
    struct Resume {
        let origin: YourAccountOp.Network?
        let symbol: String
        let amount: String
    }
    static var failedIn: Resume?
    static var resume: Resume?
    func pickUpResume() {
        guard mode == .deposit, let r = Self.resume else { return }
        Self.resume = nil
        origin = r.origin
        pick(r.amount, of: r.symbol)
    }

    /// On Ethereum: the relayer's quoted fee for a send, base units of ETH
    /// (its fee is gas, quoted in shares at today's price), and
    /// the pool's smallest deposit.
    private(set) var quotedFee: String?
    /// The relayer's fee for Max: every note `maxSpend` takes, priced on its
    /// counts (2026-11-28). Nil until read; `fee` stands in.
    private(set) var maxFee: String?
    /// The SDK's `MAX_INPUTS`: the most notes one proof spends.
    static let maxInputs = 5
    /// The relayer was reached directly for this quote, Tor refused
    /// (`TorFallback`): the foot says "not through Tor".
    private(set) var relayerDirect = false
    private(set) var minimum: String?
    /// A dollar on Ethereum, USDC or USDT (2026-12-06): what
    /// your account holds, the pool's smallest deposit in it (read live), and
    /// the relayer's fee on a send, one note and Max's.
    struct Dollar: Equatable {
        var balance: String?
        var minimum: String?
        var fee: String?
        var maxFee: String?
    }
    /// Each dollar's figures, by symbol.
    private(set) var dollars: [String: Dollar] = [:]
    /// The token the amount is in: "ETH", or on Ethereum a dollar Privacy
    /// Pools holds, "USDC" or "USDT".
    var symbol = "ETH"
    /// The dollar pools this move offers: Ethereum's, USDC first.
    var dollarPools: [PrivacyNetwork.YieldPool] {
        onEthereum ? network.dollars.filter { origin == nil || $0.symbol == "USDC" } : []
    }
    /// Whether `symbol` is a dollar Privacy Pools holds, not ETH.
    static func isDollar(_ symbol: String) -> Bool { PrivacyNetwork.ethereum.dollar(symbol) != nil }
    var isDollar: Bool { Self.isDollar(symbol) }
    /// What your account holds of the dollar being moved, base units.
    var dollarBalance: String? { dollars[symbol]?.balance }
    /// Switch on: the recipient has a private account of their own, so the
    /// send goes balance to balance; nil while it is asked.
    private(set) var balanceToBalance: Bool?
    /// The sender's Sepolia ETH and the gas a first move keeps back, base units.
    private(set) var balance: String?
    private(set) var reserve: String?
    private(set) var sender: String?
    var amount = ""

    /// Whether this build can move to private at all: Ethereum unless the
    /// kill switch is off; Sepolia in a DEBUG build.
    static var available: Bool { PrivacyNetwork.current(debugAsks: debugNetwork) != nil }

    /// Receive to a fresh address: wherever private money
    /// is — Ethereum in every build (the fresh key signs its own deposit
    /// through `FreshSigner`, which can make nothing but a router's deposit
    /// or its approval), Sepolia in a DEBUG one. On Ethereum the note's
    /// owner is your account, so there must be one on the phone.
    static var freshAvailable: Bool {
        guard let network = PrivacyNetwork.current(debugAsks: debugNetwork) else { return false }
        return network.isTest || PrivateOnEthereum.owner != nil
    }

    /// What the sender holds, as a number ("0.0412").
    var held: String? { balance.flatMap { PrivateMoney.number($0, decimals: 18) } }

    /// The amount's token decimals: 18 for ETH, 6 for USDC and USDT.
    var decimals: Int { network.dollar(symbol)?.underlyingDecimals ?? 18 }

    /// The token the engine is asked for: ETH's sentinel, or the dollar's contract.
    var tokenId: String { network.dollar(symbol)?.underlying ?? Self.eth }

    /// A dollar's amounts on Ethereum: into your private balance,
    /// what your account holds of it from the pool's smallest deposit up
    /// (its gas is ETH, held back from ETH's); from it, what is approved
    /// after the relayer's fee.
    func dollarChoices(_ dollar: String) -> [String] {
        guard onEthereum, let d = dollars[dollar] else { return [] }
        switch mode {
        case .deposit:
            guard let held = d.balance, let floor = leastIn(dollar), let balance, let reserve,
                  // Off Ethereum the fee can be paid in the dollar itself.
                  origin.map(Self.takesDollarGas) == true || (Decimal(string: balance) ?? 0) >= (Decimal(string: reserve) ?? 1) else { return [] }
            return suggested(symbol: dollar, ladder: dollarLadder(dollar)) {
                PrivateMoney.choices(balance: held, reserve: "0", decimals: 6, ladder: $0, minimum: floor)
            }
        case .send:
            guard let fee = d.fee else { return [] }
            return PrivateMoney.choices(balance: PrivateMoney.plain(PrivateMoneyStore.shared.maxSpend(chainId: network.chainId, symbol: dollar,
                                                                                                      limit: Self.maxInputs).worths.reduce(0, +)),
                                        reserve: d.maxFee ?? fee, decimals: 6, ladder: PrivateMoney.usdcLadder)
        }
    }

    /// Moving in, nothing offered: the least ETH step the pool takes, and
    /// the ETH kept for the network fee (`PrivateMoney.leastMoveIn`), the
    /// same figures `choices` holds the balance to.
    var leastETH: String? {
        guard mode == .deposit else { return nil }
        return PrivateMoney.leastMoveIn(ladder: onEthereum ? PrivateMoney.mainnetLadder : PrivateMoney.ladder,
                                        decimals: 18, minimum: onEthereum ? (leastIn("ETH") ?? "0") : "0")?.step
    }

    /// The least step a dollar's pool takes, on Ethereum, once its minimum is read.
    func leastDollar(_ dollar: String) -> String? {
        guard onEthereum, mode == .deposit, let floor = leastIn(dollar) else { return nil }
        return PrivateMoney.leastMoveIn(ladder: dollarLadder(dollar), decimals: 6, minimum: floor)?.step
    }

    /// **A DOLLAR UNDER THE POOL'S MINIMUM SAYS SO.** Moving in
    /// on Ethereum, an account holding some USDC but less than ppUSDC takes
    /// was offered ETH alone, with no word why ("i have 6 dollars … only
    /// shows me ethereum"). Nil when that dollar is offered or none is held.
    func dollarShort(_ dollar: String) -> String? {
        guard onEthereum, mode == .deposit, dollarChoices(dollar).isEmpty, let least = leastDollar(dollar),
              let held = dollars[dollar]?.balance, (Decimal(string: held) ?? 0) > 0 else { return nil }
        let have = PrivateMoney.figure(held, decimals: 6, symbol: dollar)
        // The pool's round number (10 shares), never its cents (user: "don't
        // say 10.08 just say 10"); the amounts still start at the cent.
        var whole = Decimal(string: least) ?? 0, floor = Decimal()
        NSDecimalRound(&floor, &whole, 0, .down)
        return String(localized: "Privacy Pools takes \(NSDecimalNumber(decimal: floor).stringValue) \(dollar) or more. You have \(have).")
    }

    /// The first dollar held under its pool's minimum, and its words.
    var shortDollar: (symbol: String, words: String)? {
        for pool in dollarPools { if let words = dollarShort(pool.symbol) { return (pool.symbol, words) } }
        return nil
    }

    /// A dollar's steps moving in: from its pool's minimum, to the cent.
    /// **MOVE IN OFFERS WHAT OTHERS PUT IN (2026-12-17).** The round figures
    /// other people deposited most over 90 days (`PoolCover.common`), three
    /// at most, smallest first: one of them hides among many. The ladder
    /// until the pool's deposits are read, or when none of them fits.
    private func suggested(symbol: String, ladder: [String], fits: ([String]) -> [String]) -> [String] {
        let others = PoolHistory.deposits().filter { !Self.isYours($0.depositor) }
        let common = PoolCover.common(symbol: symbol, others: others, now: .now).map { String(format: "%g", $0) }
        let picked = Array(fits(common).prefix(3))
        guard !picked.isEmpty else { return fits(ladder) }
        return picked.sorted { (Decimal(string: $0) ?? 0) < (Decimal(string: $1) ?? 0) }
    }

    private func dollarLadder(_ dollar: String) -> [String] {
        PrivateMoney.ladder(PrivateMoney.usdcLadder, from: leastIn(dollar) ?? "0", decimals: 6, places: 2)
    }

    /// The least that may leave: the pool's smallest deposit, and off
    /// Ethereum about what Across keeps on top.
    private func leastIn(_ symbol: String) -> String? {
        let floor = Self.isDollar(symbol) ? dollars[symbol]?.minimum : minimum
        guard let origin, let floor, let units = Decimal(string: floor) else { return floor }
        return PrivateMoney.plain(units + PrivateBridge.usualFee(Self.isDollar(symbol) ? .dollar : .eth, from: origin.chainId) * 6 / 5)
    }

    // MARK: - The crossing

    /// What Across keeps of the amount in hand, base units, and why it would
    /// not carry it. Read while the review stands, so the figure is there
    /// before the hold and the proof is already made when it comes.
    private(set) var crossingFee: String?
    private(set) var crossingFailure: String?
    /// The crossing `crossingFee` was read for.
    private var crossingRead: String?
    /// `at` is when it was made; nil while it still is. Counted from its start,
    /// a proof over two minutes long was thrown away and made again at the hold.
    @ObservationIgnored private var crossing: (key: String, at: Date?, task: Task<PrivateOnEthereum.Ride, Error>)?
    /// A quote older than this is asked again.
    private static let crossingLife: TimeInterval = 120
    /// A check this long says so and offers Try again. The proof is left
    /// going: an answer that comes later is taken, and Try again waits on it.
    private static let crossingWait: TimeInterval = 180

    /// What Across keeps of this amount is not known yet, so it can't be
    /// held to send: nobody approves a cost they have not seen.
    var crossingUnread: Bool { crossingKey.map { $0 != crossingRead } ?? false }

    /// The crossing for `key`, still being made or made lately.
    private func standing(_ key: String) -> Task<PrivateOnEthereum.Ride, Error>? {
        guard let c = crossing, c.key == key,
              c.at.map({ Date().timeIntervalSince($0) < Self.crossingLife }) ?? true else { return nil }
        return c.task
    }

    /// The amount a crossing is for; nil on Ethereum, or with none to carry.
    var crossingKey: String? {
        guard mode == .deposit, let origin, amountFits, let value = PrivateMoney.baseUnits(amount, decimals: decimals) else { return nil }
        return "\(origin.chainId)|\(symbol)|\(value)"
    }

    private func crossingRide() async throws -> PrivateOnEthereum.Ride {
        guard let key = crossingKey, let origin, let account = PrivateOnEthereum.owner,
              let value = PrivateMoney.baseUnits(amount, decimals: decimals),
              let least = isDollar ? dollars[symbol]?.minimum : minimum else { throw PrivateOnEthereum.Failure.noPool }
        if let task = standing(key) { return try await task.value }
        crossing?.task.cancel()
        let asset: YourAccountAcross.Asset = isDollar ? .dollar : .eth
        let task = Task { @MainActor in
            try await PrivateBridge.ride(leaving: value, asset, least: least, from: origin, account: account)
        }
        crossing = (key, nil, task)
        do {
            let ride = try await task.value
            if crossing?.task == task { crossing?.at = Date() }
            return ride
        } catch {
            // A failed one is never handed out again.
            if crossing?.task == task { crossing = nil }
            throw error
        }
    }

    /// Reads what Across keeps, for the review.
    func readCrossing() async {
        crossingFailure = nil
        guard stage == .ready, let key = crossingKey, !DemoMode.isActive else {
            if DemoMode.isActive, origin != nil { crossingFee = isDollar ? "470000" : "320000000000000" } else { crossingFee = nil }
            crossingRead = crossingFee == nil ? nil : crossingKey
            return
        }
        if standing(key) == nil { crossingFee = nil; crossingRead = nil }
        let late = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.crossingWait))
            guard !Task.isCancelled, let self, self.crossingKey == key, self.crossingUnread else { return }
            self.crossingFailure = String(localized: "This is taking too long. Nothing was sent.")
        }
        defer { late.cancel() }
        do {
            let ride = try await crossingRide()
            guard crossingKey == key, let s = ride.spends.flatMap({ Decimal(string: $0) }),
                  let a = ride.arrives.flatMap({ Decimal(string: $0) }) else { return }
            crossingFee = PrivateMoney.plain(s - a)
            crossingRead = key
            crossingFailure = nil
        } catch {
            guard crossingKey == key, !(error is CancellationError) else { return }
            crossingFailure = failureWords(error, network: network)
        }
    }

    /// One signature on the network it leaves; the note is kept by its
    /// commitment, waiting, until the pool shows it or Across gives it back.
    private func runCrossing(from net: YourAccountOp.Network, title: String,
                             stage report: @escaping @Sendable (YourAccountChain.Stage) async -> Void) async throws -> String? {
        let ride = try await crossingRide()
        // Used once: another move is another deposit.
        crossing = nil
        crossingRead = nil
        guard let spends = ride.spends, let to = ride.calls.last?.to else { throw PrivateOnEthereum.Failure.noPool }
        let token = isDollar ? YourAccountOp.dollar(on: net) : YourAccountOp.eth
        let followed = YourAccountChain.Followed()
        let sent = try await YourAccountChain.$following.withValue(followed) {
            try await YourAccountChain.privateCalls(ride.calls, on: net, reason: String(localized: "Move to private"),
                                                    spending: [.init(network: net, token: token, amount: spends, to: to, toName: nil)],
                                                    stage: report)
        }
        let hash: String?
        switch sent.outcome {
        case .landed(let tx, _): hash = tx
        case .pending: hash = nil
        case .dryRun: throw YourAccountChain.Failure(message: String(localized: "This send could not be written"))
        }
        PrivateMoneyStore.shared.add(ride.keep)
        if hash == nil, let id = followed.id, let account = PrivateOnEthereum.owner {
            PrivatePending.shared.add(.init(id: id, chainId: net.chainId, account: account, nonceKey: SafeABI.hex(followed.nonceKey),
                                            nonce: followed.nonce, at: Date(), commitment: ride.keep.commitment, title: title,
                                            reserved: nil, toPrivate: true))
        }
        deposited = ride.keep.commitment
        return hash
    }

    /// The ETH kept back for the network fee, rounded up.
    var feeKept: String? { reserve.flatMap { PrivateMoney.numberUp($0, decimals: 18) } }

    /// Every amount the sentence offers, ETH's then each dollar's. To a
    /// tag, USDC alone, and only what zk.money takes: over its fee, under its cap.
    var options: [(symbol: String, amount: String)] {
        if tag != nil {
            return dollarChoices("USDC").filter { Self.tagTakes($0) }.map { ("USDC", $0) }
        }
        return choices.map { ("ETH", $0) } + dollarPools.flatMap { pool in dollarChoices(pool.symbol).map { (pool.symbol, $0) } }
    }

    /// Whether a deposit takes this many USDC (`ZkMoneyWire.payRefusal`).
    static func tagTakes(_ usdc: String) -> Bool {
        ZkMoneyWire.payRefusal(chainId: 1, token: ZkMoneyWire.usdc, usd: Double(usdc)) == nil
    }

    /// Pays `tag` (or an address, `tag` nil): to a tag, the amount moves to
    /// USDC's if it was ETH's.
    func pay(tag newTag: String?, address: String? = nil) {
        tag = newTag
        link = nil
        recipient = newTag == nil ? address : nil
        if newTag != nil { destination = PrivacyNetwork.ethereum.chainId }
        if newTag != nil, symbol != "USDC", options.contains(where: { $0.symbol == "USDC" }) {
            pick("", of: "USDC")
        }
    }

    /// Pays a new claim link: its address is the recipient, in ETH or USDC.
    func payLink() throws {
        let made = try ClaimLinks.shared.make()
        tag = nil
        link = made
        recipient = made.address
        // One still owed money is finished where it began, in what it was to hold.
        if let owed = ClaimLinks.owed(made) {
            destination = owed.chainId
            let token = made.asked ?? owed.token
            if symbol != token { pick("", of: token) }
        }
        // An address send may have been pointed where a link can't be claimed.
        if ClaimLink.name(destination) == nil { destination = PrivacyNetwork.ethereum.chainId }
        if !Self.linkHolds(symbol), options.contains(where: { $0.symbol == "ETH" }) { pick("", of: "ETH") }
    }

    /// What a claim link may hold.
    static func linkHolds(_ symbol: String) -> Bool { symbol == "ETH" || symbol == "USDC" }

    /// **A USDC LINK CARRIES ITS CLAIM'S GAS (2026-12-18).** The private ETH
    /// that goes to the link beside the USDC, base units: the claim's gas on
    /// Ethereum (`ClaimLink.gasBeside`), or to Base what Across carries and
    /// its sender's deposit (`ClaimLink.awayGasBeside`). Its own relayer fee
    /// is `quotedFee`. Nil until read (`readLinkGas`), or for another send.
    private(set) var linkGas: String?

    func readLinkGas() async {
        guard mode == .send, onEthereum, link != nil, symbol == "USDC", !DemoMode.isActive,
              let fees = try? await PrivateRPC.fees(network) else {
            linkGas = nil
            return
        }
        linkGas = away ? ClaimLink.awayGasBeside(homeMaxFee: String(fees.maxFee), depositGas: FreshTx.awayGas)
            : ClaimLink.gasBeside(maxFee: String(fees.maxFee))
    }

    /// The ETH beside a USDC link and its withdrawal's relayer fee. Nil until read.
    var linkGasWithFee: String? {
        guard let gas = linkGas.flatMap({ Decimal(string: $0) }), let fee = quotedFee.flatMap({ Decimal(string: $0) }) else { return nil }
        return PrivateMoney.plain(gas + fee)
    }

    /// What a USDC link takes from your private ETH: its gas and that
    /// withdrawal's relayer fee, and to Base the USDC's own sender gas. Nil
    /// until read.
    var linkGasTotal: String? {
        guard let gas = linkGas.flatMap({ Decimal(string: $0) }), let fee = quotedFee.flatMap({ Decimal(string: $0) }) else { return nil }
        // An earlier try's gas is at the link, or on its way to it.
        var total = link.map(ClaimLinks.shared.gasWent) == true ? Decimal(0) : gas + fee
        if away {
            guard let more = awayGas.flatMap({ Decimal(string: $0) }) else { return nil }
            total += more
        }
        return PrivateMoney.plain(total)
    }

    /// A USDC link your private ETH can't carry the gas of.
    var linkGasShort: Bool {
        guard link != nil, symbol == "USDC", finishing == nil, let need = linkGasTotal.flatMap({ Decimal(string: $0) }) else { return false }
        return (Decimal(string: PrivateMoneyStore.shared.spendable(chainId: network.chainId, symbol: "ETH")) ?? 0) < need
    }

    /// **ANY AMOUNT, NOT ONLY THE STEPS (2026-11-25, user: "this private
    /// send doesn't let me choose custom amount or in usd. we can't have
    /// that!").** The most this token can move, base units: sending, the
    /// approved balance less the relayer's fee; moving in, what the account
    /// holds less the gas kept. Nil until read.
    var most: String? {
        // Finishing, the amount has left already: what is held now does not bound it.
        if let left = finishing?.amount { return left }
        let units: Decimal?
        switch mode {
        case .send:
            // **MAX IS EVERY NOTE, IN ONE SEND (2026-11-28; user, 2026-11-27:
            // "max should be all notes").** 0xBow prices a send by the notes
            // it spends: the largest `maxInputs` notes less one fee for them.
            guard let fee = (isDollar ? dollars[symbol]?.maxFee : maxFee).flatMap({ Decimal(string: $0) })
                    ?? fee.flatMap({ Decimal(string: $0) }) else { return nil }
            let held = PrivateMoneyStore.shared.maxSpend(chainId: network.chainId, symbol: symbol, limit: Self.maxInputs).worths
            units = held.reduce(Decimal(0), +) - fee
        case .deposit:
            if isDollar { units = dollarBalance.flatMap { Decimal(string: $0) }.map { max($0 - gasFromDollar, 0) } }
            else { units = balance.flatMap { b in reserve.map { (Decimal(string: b) ?? 0) - (Decimal(string: $0) ?? 0) } } }
        }
        guard let units, units > 0 else { return units == nil ? nil : "0" }
        return PrivateMoney.plain(units)
    }

    /// The network's fee can be paid in its dollar.
    private static func takesDollarGas(_ net: YourAccountOp.Network) -> Bool { net.usdcGas != nil || net.pimlicoGas != nil }

    /// With no ETH there to pay the fee it comes out of the dollar itself,
    /// so Max keeps a quarter of one back (the fee is cents).
    private var gasFromDollar: Decimal {
        guard origin != nil, let have = balance.flatMap({ Decimal(string: $0) }),
              let need = reserve.flatMap({ Decimal(string: $0) }), have < need else { return 0 }
        return 250_000
    }

    /// **MAX'S FALLBACK, ONE NOTE PER SEND (2026-11-27).** Should 0xBow's
    /// relayer refuse a multi-note send, Max sends a note at a time: the
    /// notes worth more than a send's fee.
    var maxParts: [Decimal] {
        guard mode == .send, onEthereum, let fee = fee.flatMap({ Decimal(string: $0) }) else { return [] }
        return PrivateMoneyStore.shared.noteWorths(chainId: network.chainId, symbol: symbol).filter { $0 > fee }
    }

    /// The capsule's first step: Face ID, opening the account, reading the pool.
    static var preparingStep: PrivateSendSteps.Step {
        PrivateSendSteps.Step(key: .checking, running: String(localized: "Preparing your private send"),
                              done: String(localized: "Prepared"))
    }

    /// Which send of how many is going, while Max sends its notes.
    private(set) var part: (Int, Int)? { didSet { watcher?(self) } }

    /// The least this token may move: the pool's smallest deposit moving
    /// in, else anything over nothing. Base units.
    var least: String {
        guard mode == .deposit, onEthereum else { return "1" }
        return leastIn(symbol) ?? "1"
    }

    /// **AN EARLIER SEND TO THE SAME PLACE IS FINISHED, NOT SENT AGAIN.**
    /// To Base or Robinhood, a send whose withdrawal went out and
    /// whose deposit did not: the next send there goes from what already
    /// left, so the sentence names that, never a new amount.
    var finishing: PrivateSendAway.Pending? {
        guard away, tag == nil, let to = recipient, PrivateMoney.isAddress(to),
              let p = PrivateSendAway.earlier(to: destination, payee: to) else { return nil }
        // A USDC link whose gas went and whose USDC has not left: the send goes
        // on from there, and its amount is still yours to say.
        if link != nil, p.symbol == nil ? link?.asked == "USDC" : (p.handedAt == nil && p.withdrawal.isEmpty) { return nil }
        return p
    }

    /// The earlier send's token and amount become the sentence's, so what
    /// it says is what goes (an earlier send kept before its amount was
    /// keeps the sentence's, and `runEthereum` records what went).
    func adoptFinishing() {
        guard let p = finishing else { return }
        symbol = p.symbol ?? "ETH"
        if let units = p.amount, let shown = Self.plain(units, decimals: decimals) { amount = shown }
    }

    /// **A DOLLAR SEND AWAY PAYS ITS GAS IN PRIVATE ETH.** About
    /// what `PrivateSendAway.sendDollar` takes from your private ETH, base
    /// units: the gas, half again, plus its own withdrawal's relayer fee.
    /// Nil until read (`readAwayGas`), or where it is not that send.
    private(set) var awayGas: String?

    func readAwayGas() async {
        guard away, symbol == "USDC", !DemoMode.isActive, let quotedFee, let fee = Decimal(string: quotedFee),
              let home = PrivacyNetwork.forChain(FreshTx.homeChain), let fees = try? await PrivateRPC.fees(home) else {
            awayGas = nil
            return
        }
        awayGas = PrivateMoney.plain(PrivateSendAway.dollarGas(maxFee: fees.maxFee) + fee)
    }

    /// Base units as a typed figure ("0.0123"), every place kept.
    static func plain(_ units: String, decimals: Int) -> String? {
        guard var whole = Decimal(string: units) else { return nil }
        for _ in 0..<decimals { whole /= 10 }
        return NSDecimalNumber(decimal: whole).stringValue
    }

    /// A figure someone typed stands through a read (2026-11-26, user: "i
    /// can't enter .03 it jumps to .002": Try again swapped it for a step).
    private func typed(_ figure: String) -> Bool {
        (Decimal(string: figure) ?? 0) > 0
    }

    /// Whether `units` (base units) is the most this token can move: Max, or
    /// within a hair of it.
    func isMax(_ units: String) -> Bool {
        guard let top = most.flatMap({ Decimal(string: $0) }), let u = Decimal(string: units) else { return false }
        // Max is drawn rounded down to the keys' places (six for ETH, two
        // for a dollar): within one of those of the top is Max (2026-11-27,
        // on the phone: Max picked, "won't let me send").
        var hair = Decimal(1)
        for _ in 0..<max(decimals - (isDollar ? 2 : 6), 0) { hair *= 10 }
        return u >= top - hair
    }

    /// A typed amount the move can take.
    var amountFits: Bool {
        // Finishing, nothing more leaves your private balance.
        if finishing != nil { return true }
        guard let units = PrivateMoney.baseUnits(amount, decimals: decimals).flatMap({ Decimal(string: $0) }), units > 0,
              let top = most.flatMap({ Decimal(string: $0) }) else { return false }
        // Over one note, only Max: it alone sends a note per send.
        return units <= top && units >= (Decimal(string: least) ?? 1) && feeLeast == nil
    }

    /// The least this send may be at today's fee, base units, when the amount
    /// is under it; nil when it goes, or the fee is not read. Said before the
    /// hold: refused after the proof, it cost minutes and blamed the quote.
    var feeLeast: String? {
        guard mode == .send, onEthereum, finishing == nil, let fee = feeShown.flatMap({ Decimal(string: $0) }),
              let units = PrivateMoney.baseUnits(amount, decimals: decimals).flatMap({ Decimal(string: $0) }), units > 0 else { return nil }
        let least = RelayFeeRule.least(fee: fee)
        return units < least ? PrivateMoney.plain(least) : nil
    }

    /// Picks `step` of `token` (the glass box's row).
    func pick(_ step: String, of token: String) {
        symbol = token
        amount = step
        if token != "ETH" && token != "USDC" { destination = PrivacyNetwork.ethereum.chainId }
    }

    /// Switch on, a new recipient: asks the keystore whether they hold a
    /// private account, so the line can say where it goes.
    func checkRecipient() async {
        // A deposit address is nobody's private account: paid out, always.
        if tag != nil { balanceToBalance = false; return }
        guard let to = recipient, PrivateMoney.isAddress(to), !DemoMode.isActive else { balanceToBalance = nil; return }
        // **TO YOURSELF IS ALWAYS PAID OUT (user, 2026-11-26: "i just sent
        // from privacy pools to my safe and it says arrives in private
        // balance").** Your own account HAS a private account, so a transfer
        // moved your ETH from your private balance into your private balance,
        // a fee for nothing. Your public account or your co-signer is paid out.
        if Self.isYours(to) { balanceToBalance = false; return }
        balanceToBalance = nil
        let has = await PrivateOnEthereum.hasPrivateAccount(to, on: network)
        guard recipient == to else { return }
        balanceToBalance = has
        #if DEBUG
        NSLog("privateMove| recipient | %@ | %@", YourAccount.short(to),
              has.map { $0 ? "has a private account" : "no private account" } ?? "not answered")
        #endif
    }

    /// Your public account, its private owner or your co-signer.
    static func isYours(_ address: String) -> Bool {
        let a = address.lowercased()
        return [YourAccountKey.address, PrivateOnEthereum.owner].compactMap { $0?.lowercased() }.contains(a)
            || YourAccountFacts.coSigners.contains { $0.lowercased() == a }
    }

    var choices: [String] {
        switch mode {
        case .deposit:
            guard let balance, let reserve else { return [] }
            if onEthereum {
                return suggested(symbol: "ETH", ladder: PrivateMoney.mainnetLadder) {
                    PrivateMoney.choices(balance: balance, reserve: reserve, ladder: $0, minimum: minimum ?? "0")
                }
            }
            return PrivateMoney.choices(balance: balance, reserve: reserve)
        case .send:
            // What one send can spend (`maxSpend`), less the relayer's fee on
            // all of it (the fee is paid from the notes, beside the amount).
            let held = onEthereum
                ? PrivateMoney.plain(PrivateMoneyStore.shared.maxSpend(chainId: network.chainId, symbol: "ETH", limit: Self.maxInputs).worths.reduce(0, +))
                : PrivateMoneyStore.shared.spendable(chainId: network.chainId)
            if onEthereum {
                guard let reserve = maxFee ?? quotedFee else { return [] }
                return PrivateMoney.choices(balance: held, reserve: reserve, ladder: PrivateMoney.mainnetLadder)
            }
            return PrivateMoney.choices(balance: held,
                                        reserve: PrivateMoney.relayFee(held, terms: terms ?? PrivateMoney.measuredTerms))
        }
    }

    /// The fee this send is held to, base units: Max's is priced on every note it takes.
    private var feeShown: String? {
        guard let value = PrivateMoney.baseUnits(amount, decimals: decimals), isMax(value) else { return fee }
        return (isDollar ? dollars[symbol]?.maxFee : maxFee) ?? fee
    }

    /// The relayer's fee on this amount, base units, once its terms are read.
    var fee: String? {
        if onEthereum { return isDollar ? dollars[symbol]?.fee : quotedFee }
        guard let terms, let value = PrivateMoney.baseUnits(amount, decimals: 18) else { return nil }
        return PrivateMoney.relayFee(value, terms: terms)
    }

    var busy: Bool {
        switch stage {
        case .opening, .preparing, .registering, .proving, .sending, .reading: true
        default: false
        }
    }

    /// Past the tap: Move's verbs wait for it to finish.
    var acting: Bool { busy && stage != .reading }

    /// Which read is the latest: a read the switch overtook (the mode
    /// changed and a new read began) leaves the stage to the one after it.
    @ObservationIgnored private var reads = 0

    func read() async {
        reads += 1
        let mine = reads
        if onEthereum { await readEthereum(mine); return }
        #if DEBUG
        if mode == .send { await readSend(mine); return }
        // The demo reaches nothing: its sentence stands on a pretended
        // balance, and the act says it works once you leave the demo.
        if DemoMode.isActive {
            balance = "50000000000000000"
            reserve = "0"
            stage = .ready
            return
        }
        stage = .reading
        do {
            sender = try PrivacyTestnetSender.ensure()
            var have = try await PrivacyTestnetSender.balance()
            // `-movePrivateBalance <wei>`: the sentence as if the sender held
            // that much, so it can be seen with no funds; `run` refuses.
            if let pretend = Self.pretend { have = pretend }
            let price = try await PrivacyTestnetSender.gasPrice()
            guard mine == reads else { return }
            balance = have
            reserve = PrivateMoney.reserve(gasPrice: price)
            let options = choices
            if options.isEmpty {
                stage = .needsFunds(sender ?? "")
            } else {
                if !typed(amount), !options.contains(amount) { amount = options[min(2, options.count - 1)] }
                stage = .ready
            }
            #if DEBUG
            NSLog("privateMove| read | sender %@ | balance %@ | reserve %@ | %d choices",
                  sender ?? "-", have, reserve ?? "-", options.count)
            #endif
        } catch {
            guard mine == reads else { return }
            stage = .failed(Self.words(error))
        }
        #else
        stage = .failed(String(localized: "Not in this build"))
        #endif
    }

    #if DEBUG
    static var pretend: String? {
        UserDefaults.standard.string(forKey: "movePrivateBalance").flatMap { $0.allSatisfy(\.isNumber) && !$0.isEmpty ? $0 : nil }
    }
    #endif

    /// Switch on: what is spendable, and the relayer's terms.
    private func readSend(_ mine: Int) async {
        stage = .reading
        let options = choices
        guard !options.isEmpty else { stage = .nothingPrivate; return }
        if !DemoMode.isActive, terms == nil,
           let url = URL(string: PrivacyNetwork.sepolia.relayerUrl + "/v1/details/evm/\(PrivacyNetwork.sepolia.chainId)"),
           let (data, http) = await IngestSupport.sendRequest(URLRequest(url: url), service: PrivacyEngine.service),
           http.statusCode == 200 {
            terms = PrivateMoney.relayerTerms(data)
        }
        guard mine == reads else { return }
        stage = .ready
        #if DEBUG
        NSLog("privateMove| send read | %d choices | fee %@ bps", options.count, terms.map { String($0.feeBPS) } ?? "-")
        #endif
    }

    /// On Ethereum: into your private balance, what your
    /// account holds after the gas a first move keeps back, in the pool's
    /// smallest deposit or more; from it, what is approved after the
    /// relayer's quoted fee.
    private func readEthereum(_ mine: Int) async {
        if DemoMode.isActive {
            balance = "50000000000000000"
            reserve = "0"
            minimum = "4000000000000000"
            quotedFee = "60000000000000"
            // The relayer's fee measured 2026-11-18 (0.0006 ETH at 0.56 gwei,
            // about $1.40), so the demo never shows a fee nobody pays.
            for pool in dollarPools { dollars[pool.symbol, default: Dollar()].fee = "1400000" }
            // Moving in, what the demo's account holds where it leaves from.
            if mode == .deposit {
                let there = origin ?? YourAccountOp.ethereum
                let held = YourAccountDemo.held(on: there)
                if let eth = held.first(where: { $0.token.contract == nil })?.units { balance = eth }
                for pool in dollarPools {
                    let word = pool.symbol == "USDC" ? there.dollarSymbol : pool.symbol
                    dollars[pool.symbol, default: Dollar()].balance = held.first { $0.token.symbol == word }?.units ?? "0"
                    dollars[pool.symbol, default: Dollar()].minimum = "10000000"
                }
            }
            // A tag is paid in USDC, on the demo too.
            if mode == .send, tag != nil {
                guard let first = options.first else {
                    stage = .failed(String(localized: "zk.money tags take USDC; Privacy Pools has none"))
                    return
                }
                if symbol != first.symbol { pick("", of: first.symbol) }
                stage = .ready
                return
            }
            stage = choices.isEmpty ? (mode == .send ? .nothingPrivate : .ready) : .ready
            return
        }
        stage = .reading
        guard let account = PrivateOnEthereum.owner else {
            stage = .failed(String(localized: "Set up your account first"))
            return
        }
        sender = account
        let net = PrivateOnEthereum.accountNetwork
        let pool = network.yieldPool(for: Self.eth)
        if mode == .send {
            // The rates, ETH's quote and USDC's, at once (2026-11-27: one after
            // another over Tor, "reading Ethereum" took most of a minute).
            let asked = Date()
            let held = dollarPools.filter { PrivateMoneyStore.shared.spendable(chainId: network.chainId, symbol: $0.symbol) != "0" }
            let net = network
            async let rates: Void = PrivateMoneyStore.shared.readYield()
            // Max's fee is priced on the notes it spends (2026-11-28); a quote
            // for one note prices a send that fits one.
            let ethMax = PrivateMoneyStore.shared.maxSpend(chainId: network.chainId, symbol: "ETH", limit: Self.maxInputs)
            async let ethQuote: Quote = pool != nil ? Self.relayerQuote(pool!, network: net) : .noPool
            async let ethMaxQuote: Quote = pool != nil && ethMax.inputs > 1
                ? Self.relayerQuote(pool!, network: net, inputs: ethMax.inputs, outputs: ethMax.outputs) : .noPool
            async let dollarQuotes = Self.dollarFees(held, network: net)
            let (quote, maxQuote, dollarAnswers, _) = await (ethQuote, ethMaxQuote, dollarQuotes, rates)
            relayerDirect = URL(string: network.relayerUrl)?.host().map { TorFallback.shared.happened($0, since: asked) } ?? false
            if case .fee(let fee) = quote { quotedFee = fee } else { quotedFee = nil }
            if case .fee(let fee) = maxQuote { maxFee = fee } else { maxFee = nil }
            for (dollar, fees) in dollarAnswers {
                dollars[dollar, default: Dollar()].fee = fees.fee
                dollars[dollar, default: Dollar()].maxFee = fees.max
            }
            guard mine == reads else { return }
            let options = self.options
            // A tag is paid in private USDC alone.
            if tag != nil, options.isEmpty {
                stage = .failed(String(localized: "zk.money tags take USDC; Privacy Pools has none"))
                return
            }
            // Nothing private yet is said as that, never as the relayer's
            // silence (user, with nothing deposited: "0xBow's relayer did not
            // answer"): the quote only matters for what there is to send.
            // An earlier send is finished from what left, so an empty balance does not stop it.
            guard !options.isEmpty || finishing != nil else {
                let store = PrivateMoneyStore.shared
                let nothing = store.spendable(chainId: network.chainId) == "0"
                    && dollarPools.allSatisfy { store.spendable(chainId: network.chainId, symbol: $0.symbol) == "0" }
                stage = nothing ? .nothingPrivate : (quote.failure(on: network).map(Stage.failed) ?? .nothingPrivate)
                return
            }
            // **A SEND NEVER FILLS ITS OWN AMOUNT (2026-12-12, user: "yes,
            // leave it empty").** The third step was taken from a list that
            // starts with ETH's, so a USDC pick could open on ETH. The token
            // you tapped stays; only one with nothing to send gives way.
            if !options.contains(where: { $0.symbol == symbol }), let first = options.first {
                pick("", of: first.symbol)
            }
            stage = .ready
            #if DEBUG
            NSLog("privateMove| ethereum send read | %d choices | fee %@ wei", options.count, quotedFee ?? "-")
            #endif
            return
        }
        // Moving in from Base or Robinhood, what is there and its gas; the
        // pool's terms are Ethereum's either way.
        let leaves = origin
        let there = leaves ?? net
        async let rates: Void = PrivateMoneyStore.shared.readYield(including: network)
        async let held = YourAccountChain.balance(there, YourAccountOp.eth, of: account)
        async let price = try? YourAccountChain.rpc(there, "eth_gasPrice", []) as? String
        async let terms = pool != nil ? PrivateOnEthereum.terms(pool!) : nil
        async let dollarReads = Self.dollarHoldings(dollarPools, on: there, of: account)
        let (have, gas, config, _, read) = await (held, price, terms, rates, dollarReads)
        guard mine == reads else { return }
        guard let have, let gas, let config, config.enabled else {
            stage = .failed(String(localized: "\(leaves?.name ?? "Ethereum") could not be reached"))
            return
        }
        balance = have
        reserve = PrivateMoney.reserve(gasPrice: PrivateMoney.decimal(hex: gas))
        minimum = config.minimum
        for (dollar, figures) in read {
            dollars[dollar, default: Dollar()].balance = figures.balance
            dollars[dollar, default: Dollar()].minimum = figures.minimum
        }
        let options = self.options
        if options.isEmpty {
            stage = .needsFunds(account)
        } else {
            // **THE TOKEN YOU PICKED STAYS, AND NO AMOUNT IS FILLED IN
            // (2026-12-17, as a send's since 12-12).** Moving in took the
            // first of a list that starts with ETH's, so USDC picked in Send
            // opened Privacy Pools on ETH, with an amount nobody typed.
            if !options.contains(where: { $0.symbol == symbol }), let first = options.first {
                pick("", of: first.symbol)
            }
            stage = .ready
        }
        #if DEBUG
        NSLog("privateMove| ethereum read | %@ | balance %@ | reserve %@ | minimum %@ | %d choices",
              YourAccount.short(account), have, reserve ?? "-", config.minimum, options.count)
        #endif
    }

    /// Each dollar's relayer fees for a send, one note and Max's, at once.
    static func dollarFees(_ pools: [PrivacyNetwork.YieldPool],
                           network: PrivacyNetwork) async -> [String: (fee: String?, max: String?)] {
        await withTaskGroup(of: (String, String?, String?).self) { group in
            for pool in pools {
                let most = PrivateMoneyStore.shared.maxSpend(chainId: network.chainId, symbol: pool.symbol, limit: maxInputs)
                group.addTask {
                    async let one = relayerFee(pool, network: network)
                    async let all: String? = most.inputs > 1
                        ? relayerFee(pool, network: network, inputs: most.inputs, outputs: most.outputs) : nil
                    return (pool.symbol, await one, await all)
                }
            }
            var out: [String: (fee: String?, max: String?)] = [:]
            for await (symbol, fee, max) in group { out[symbol] = (fee, max) }
            return out
        }
    }

    /// What your account holds of each dollar and its pool's smallest
    /// deposit, at once.
    static func dollarHoldings(_ pools: [PrivacyNetwork.YieldPool], on net: YourAccountOp.Network,
                               of account: String) async -> [String: (balance: String?, minimum: String?)] {
        await withTaskGroup(of: (String, String?, String?).self) { group in
            for pool in pools {
                group.addTask {
                    let token = net.chainId == PrivacyNetwork.ethereum.chainId
                        ? YourAccountOp.Token(symbol: pool.symbol, decimals: pool.underlyingDecimals, contract: pool.underlying)
                        : YourAccountOp.dollar(on: net)
                    async let held = YourAccountChain.balance(net, token, of: account)
                    async let floor = minimumBudget(pool)
                    return (pool.symbol, await held, await floor)
                }
            }
            var out: [String: (balance: String?, minimum: String?)] = [:]
            for await (symbol, held, floor) in group { out[symbol] = (held, floor) }
            return out
        }
    }

    /// A yield pool's smallest deposit in its token, read live.
    static func minimumBudget(_ pool: PrivacyNetwork.YieldPool) async -> String? {
        guard let config = await PrivateOnEthereum.terms(pool), config.enabled,
              let answer = await PrivateOnEthereum.ethCall(to: pool.share, data: PrivateYield.exchangeRateCall),
              let rate = PrivateYield.word(answer, 0), rate != "0" else { return nil }
        return FreshAddress.minimumBudget(minimumShares: config.minimum, exchangeRate: rate, shareDecimals: pool.shareDecimals)
    }

    /// The relayer's fee for a withdrawal from `pool`, in ETH base units:
    /// its own quote (uncommitted: nothing is signed), in shares, at the
    /// share's rate. The fee is the relayer's gas at today's price, so one
    /// quote serves every amount, and it names no address (`feeQuoteBody`).
    static func relayerFee(_ pool: PrivacyNetwork.YieldPool, network: PrivacyNetwork,
                           inputs: Int = 1, outputs: Int = 1) async -> String? {
        if case .fee(let fee) = await relayerQuote(pool, network: network, inputs: inputs, outputs: outputs) { return fee }
        return nil
    }

    /// What the relayer said to a quote: its fee, a refusal (another status,
    /// or an answer with no fee in it), or nothing at all.
    enum Quote: Equatable {
        case fee(String)
        case refused
        case unanswered
        /// No yield pool for ETH on this network: the relayer was not asked.
        case noPool

        /// The sentence's words for a quote that is not a fee.
        func failure(on network: PrivacyNetwork) -> String? {
            switch self {
            case .fee: nil
            case .refused: String(localized: "Privacy Pools would not price it")
            case .unanswered: String(localized: "Privacy Pools did not answer")
            case .noPool: String(localized: "Private ETH is not served on \(network.name)")
            }
        }
    }

    /// The quote, through Tor. The relayer's front end answers some Tor
    /// exits with nothing, so no answer gets two more circuits
    /// before it is an outage, as the engine's own relayer requests do.
    static func relayerQuote(_ pool: PrivacyNetwork.YieldPool, network: PrivacyNetwork,
                             inputs: Int = 1, outputs: Int = 1) async -> Quote {
        func worth(_ shares: String) -> Quote {
            guard let rate = PrivateMoneyStore.shared.rates[pool.share.lowercased()] else { return .fee(shares) }
            return PrivateYield.underlying(shares: shares, exchangeRate: rate, shareDecimals: pool.shareDecimals).map(Quote.fee) ?? .unanswered
        }
        // A rehearsal's fee: 0.00005 ETH, or ten cents.
        if followRehearsed { return worth((pool.native ? "5" : "10000") + String(repeating: "0", count: pool.shareDecimals - 5)) }
        guard let url = URL(string: network.relayerUrl + "/v1/quote/evm/\(network.chainId)/receive") else { return .unanswered }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // The notes it spends and makes, as 0xBow prices since 2026-11-20,
        // and no address: not yours, not the payee's.
        let body = PrivateMoney.feeQuoteBody(asset: pool.share, inputs: inputs, outputs: outputs)
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        var answer: (Data, HTTPURLResponse)?
        for _ in 0..<3 where answer == nil {
            answer = await IngestSupport.sendRequest(request, service: PrivacyEngine.service)
        }
        guard let (data, http) = answer else { return .unanswered }
        // The relayer answers a quote 201 Created (measured 2026-11-18;
        // every quote read "refused" while this asked for 200).
        guard (200..<300).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let shares = json["feeAmount"] as? String, shares.allSatisfy(\.isNumber), !shares.isEmpty else { return .refused }
        return worth(shares)
    }

    /// The act: a deposit, or switch on a relayed withdrawal.
    func run() async {
        runBegan = Date()
        // zk.money's deposit addresses are Ethereum's.
        if tag != nil, !onEthereum {
            stage = .failed(String(localized: "zk.money takes DAI, USDC or USDT on Ethereum"))
            return
        }
        // Where a private send goes is known before anything is proved:
        // asked again if the node had not answered, and never
        // paid out publicly on a guess.
        if mode == .send, !DemoMode.isActive, balanceToBalance == nil {
            await checkRecipient()
            guard balanceToBalance != nil else {
                stage = .failed(network.isTest ? String(localized: "Sepolia could not be reached") : String(localized: "Ethereum could not be reached"))
                return
            }
        }
        if onEthereum { await runEthereum(); return }
        // Sepolia's flows hold the engine from the open to the send (finding 8).
        if mode == .send { await PrivacyEngine.exclusive { await runSend() }; return }
        await PrivacyEngine.exclusive { await runDeposit() }
    }

    /// On Ethereum: your account's Face ID operation into the yield pool, or
    /// a relayed send from your private balance.
    private func runEthereum() async {
        if DemoMode.isActive {
            stage = .failed(YourAccountDemo.actsLater)
            return
        }
        // Finishing an earlier send kept before its amount was:
        // nothing is typed and nothing new leaves, so no figure is needed.
        guard let value = PrivateMoney.baseUnits(amount, decimals: decimals) ?? (mode == .send && away && finishing != nil ? "0" : nil)
        else { return }
        let token = tokenId
        let started = Date()
        deposited = nil
        linkGasSent = nil
        paidAt = nil
        handedOver = false
        // This run's own steps: another of Privacy Pools' may be out too.
        var ran: Date?
        do {
            if mode == .send {
                let to: String
                if let tag {
                    // Asked now, fresh: a deposit address
                    // is single-use, and only USDC goes to one from here.
                    guard symbol == "USDC", Self.tagTakes(amount) else {
                        stage = .failed(ZkMoneyWire.payRefusal(chainId: 1, token: symbol == "USDC" ? ZkMoneyWire.usdc : nil,
                                                               usd: Double(amount)) ?? String(localized: "zk.money takes DAI, USDC or USDT on Ethereum"))
                        return
                    }
                    stage = .preparing
                    guard case .address(let deposit) = await ZkMoney.depositAddress(tag: tag) else {
                        stage = .failed(String(localized: "zk.money's resolver didn't answer. Try again in a minute."))
                        return
                    }
                    to = deposit
                    paidAt = deposit
                    #if DEBUG
                    NSLog("privateMove| tag | %@ | deposit %@", tag, YourAccount.short(deposit))
                    #endif
                } else if let made = link {
                    guard Self.linkHolds(symbol) else { stage = .failed(String(localized: "A link holds ETH or USDC")); return }
                    // Paid anywhere else, it could never be shown or claimed.
                    guard ClaimLink.name(destination) != nil else {
                        stage = .failed(String(localized: "A link goes to Ethereum or Base"))
                        return
                    }
                    if symbol == "USDC", linkGas == nil { await readLinkGas() }
                    guard symbol == "ETH" || linkGas != nil else {
                        stage = .failed(String(localized: "Ethereum could not be reached"))
                        return
                    }
                    stage = .preparing
                    let (readied, standing) = try await ClaimLinks.shared.ready(made, on: destination, token: symbol == "USDC" ? "USDC" : nil)
                    link = readied
                    recipient = readied.address
                    to = readied.address
                    // An earlier try's money is there: the link is shown, and nothing more goes.
                    if standing == .paid {
                        if let shown = Self.plain(readied.held ?? "0", decimals: decimals) { amount = shown }
                        stage = .done("")
                        return
                    }
                    // **ITS GAS GOES FIRST (2026-12-18):** a link holding
                    // USDC and no ETH could be neither claimed nor taken back.
                    // Gas an earlier try sent is not sent twice.
                    if symbol == "USDC", let gas = linkGas {
                        if standing != .gasOnly {
                            // The fee `linkGasTotal` named, asked for now if it was not read.
                            var fee = quotedFee
                            if fee == nil, let pool = network.yieldPool(for: Self.eth) { fee = await Self.relayerFee(pool, network: network) }
                            guard let quote = fee else {
                                throw YourAccountChain.Failure(message: String(localized: "Privacy Pools did not answer"))
                            }
                            stage = .sending
                            if away {
                                _ = try await PrivateSendAway.send(amount: gas, symbol: "ETH", to: destination, payee: to, gasQuote: quote) { _ in }
                            } else {
                                _ = try await PrivateOnEthereum.send(token: PrivateMove.eth, amount: gas, to: to, gasQuote: quote)
                            }
                            #if DEBUG
                            NSLog("privateMove| link gas | %@ wei | %@", gas, YourAccount.short(to))
                            #endif
                        }
                        linkGasSent = readied
                    }
                } else {
                    guard let r = recipient, PrivateMoney.isAddress(r) else { return }
                    to = r
                }
                if away {
                    adoptFinishing()
                    stage = .opening
                    let sent = try await PrivateSendAway.send(amount: value, symbol: symbol, to: destination, payee: to, feeShown: feeShown) { [weak self] _ in
                        self?.stage = .sending
                    }
                    // **WHAT WENT IS WHAT ACTIVITY SAYS:** an
                    // earlier send finished sends its own amount, not the typed one.
                    symbol = sent.symbol
                    if let shown = Self.plain(sent.amount, decimals: decimals) { amount = shown }
                    stage = .done(sent.hash)
                    return
                }
                // Waiting on the engine (a background read may hold it) says so.
                stage = .preparing
                let maxing = tag == nil && balanceToBalance != true && isMax(value)
                // One send; Max falls back to a note per send only if refused.
                let parts = 1
                part = nil
                defer { part = nil }
                // **ONE CAPSULE FOR EVERY PRIVATE SEND (2026-11-27, user: "go
                // ahead and merge the toasts"):** Privacy Pools' steps run in
                // `PrivateSendSteps`, so behind its sheet the shell's capsule
                // draws it as it does Railgun's and Aztec's. It notifies by
                // itself (`announce`), so the run is quiet.
                let steps = PrivateSendSteps.shared
                steps.forget(.move)
                let clock = steps.begin(.move, plan: .init(steps: [Self.preparingStep, .proving, .sent(.ethereum)]), quiet: true)
                ran = clock
                let hash = try await PrivateOnEthereum.send(token: token, amount: value, to: to,
                                                            balanceToBalance: tag == nil && balanceToBalance == true,
                                                            // The page asks what a withdrawal costs, so a send inside
                                                            // the pool is not held to it.
                                                            feeShown: tag == nil && balanceToBalance == true ? nil : feeShown,
                                                            announce: true,
                                                            // Max sends what the notes hold, fee quoted now (2026-11-26).
                                                            upTo: maxing,
                                                            parts: parts,
                                                            recount: { [weak self] in self?.maxParts.count ?? 1 },
                                                            // Said Sent, then reverted on Ethereum (website-v2 #125).
                                                            reverted: { [weak self] tx, words in
                    if self?.stage == .done(tx) { self?.stage = .failed(words) }
                },
                                                            step: { [weak self] s in
                    await MainActor.run {
                        switch s {
                        case .opening: self?.stage = .opening
                        case .preparing: self?.stage = .preparing
                        case .proving:
                            self?.stage = .proving
                            self?.handedOver = false
                            steps.mark(.proving, from: .privacyPools)
                        case .sending:
                            self?.stage = .sending
                            self?.handedOver = true
                            steps.mark(.sent, from: .privacyPools)
                        case .part(let k, let n):
                            self?.part = (k, n)
                            steps.setPart(k, of: n, from: .privacyPools)
                        case .relayed(let tx):
                            self?.stage = .done(tx)
                            steps.finish(from: .privacyPools, started: clock)
                        }
                    }
                })
                steps.finish(from: .privacyPools, started: clock)
                stage = .done(hash)
            } else {
                stage = .preparing
                // **A MOVE IN HAS THE CAPSULE TOO (2026-12-23).** Closing its
                // sheet left nothing on screen saying it was still going.
                let steps = PrivateSendSteps.shared
                steps.forget(.move)
                let clock = steps.begin(.move, plan: .init(steps: [.checking, .proving, .signing(onThisPhone: true),
                                                       .init(key: .sent, running: String(localized: "Sending on \(sourceName)"),
                                                             done: String(localized: "Sent on \(sourceName)"))]), quiet: true)
                ran = clock
                // **FACE ID AT THE HOLD, AS EARN AND PUBLIC SEND ASK IT.** It
                // came after the proof, so the sheet stood on "Preparing…" for
                // all of it. Passed, nothing after asks anyone and the sheet
                // steps aside; the signature takes what it passed. Answered
                // before the proof starts, so turned down ends it at once.
                let unlock = YourAccountKey.unlockAhead(reason: String(localized: "Move to private"))
                defer {
                    unlock?.context.invalidate()
                    faceIDPassed = false
                }
                if let unlock {
                    stage = .opening
                    guard await unlock.passed() else {
                        let words = String(localized: "Not sent")
                        Self.failedIn = Resume(origin: origin, symbol: symbol, amount: amount)
                        steps.fail(words, from: .privacyPools, started: clock, complete: true)
                        stage = .failed(words)
                        return
                    }
                    faceIDPassed = true
                    stage = .preparing
                }
                let report: @Sendable (YourAccountChain.Stage) async -> Void = { [weak self] s in
                    await MainActor.run {
                        switch s {
                        case .preparing: self?.stage = .preparing
                        case .signing, .cosigning:
                            // Passed at the hold, Face ID is not asked for again.
                            if self?.faceIDPassed != true { self?.stage = .opening }
                            steps.mark(.signing, from: .privacyPools)
                        case .sending, .landing:
                            self?.stage = .sending
                            steps.mark(.sent, from: .privacyPools)
                        }
                    }
                }
                let proving = { [weak self] in
                    self?.stage = .proving
                    steps.mark(.proving, from: .privacyPools)
                }
                let went = word(symbol)
                if let origin {
                    proving()
                    let figure = PrivateMoney.figure(value, decimals: decimals, symbol: went)
                    let hash = try await YourAccountKey.$ahead.withValue(unlock) {
                        try await runCrossing(from: origin, title: PrivateMoney.activityTitle(figure: figure, to: nil), stage: report)
                    }
                    steps.finish(from: .privacyPools, started: clock)
                    HomeMoneyAsk.shared.wentPrivate(went)
                    stage = .done(hash ?? "")
                    return
                }
                let made = try await YourAccountKey.$ahead.withValue(unlock) {
                    try await PrivateOnEthereum.deposit(token: token, budget: value, context: nil, stage: report, proving: proving)
                }
                steps.finish(from: .privacyPools, started: clock)
                HomeMoneyAsk.shared.wentPrivate(went)
                // Kept whether or not Ethereum named its transaction (finding 2):
                // the sentence follows the note by its commitment. **NO HASH,
                // NO ACTIVITY ROW:** `.done("")` lands nothing
                // (`MovePrivateSentence.land`), so no row is keyed on "".
                deposited = made.commitment
                stage = .done(made.tx ?? "")
                await PrivateMoneyStore.shared.refresh(force: true)
            }
            #if DEBUG
            NSLog("privateMove| ethereum | %@ | %@ %@ | %d s", mode == .send ? (balanceToBalance == true ? "balance to balance" : "sent") : "deposited",
                  amount, symbol, Int(Date().timeIntervalSince(started)))
            #endif
        } catch {
            // A USDC link whose gas went and whose USDC did not holds ETH.
            if let sent = linkGasSent { ClaimLinks.shared.gasOnly(sent) }
            Self.failedIn = mode == .deposit ? Resume(origin: origin, symbol: symbol, amount: amount) : nil
            let words = failureWords(error, network: network)
            if let ran { PrivateSendSteps.shared.fail(words, from: .privacyPools, started: ran, complete: true) }
            stage = .failed(words)
            // It may have gone, and only the balance will say: read again now.
            if mode == .send, MoveFailure.mayHaveGone(words) { Task { await PrivateWatch.findNotes(context: nil, force: true) } }
            #if DEBUG
            NSLog("privateMove| ethereum failed | %@", String(describing: error))
            #endif
        }
        linkGasSent = nil
    }

    /// A USDC link whose gas has gone, while its USDC goes.
    private var linkGasSent: ClaimLink.Link?

    private func runSend() async {
        #if DEBUG
        if DemoMode.isActive {
            stage = .failed(YourAccountDemo.actsLater)
            return
        }
        guard let to = recipient, PrivateMoney.isAddress(to),
              let value = PrivateMoney.baseUnits(amount, decimals: 18), let hex = PrivateMoney.hex(value) else { return }
        let engine = PrivacyEngine.shared
        let started = Date()
        do {
            // One withdrawal spends from one account: the
            // current root's when it covers the amount and its fee, else the
            // one that does.
            let fee = PrivateMoney.relayFee(value, terms: terms ?? PrivateMoney.measuredTerms)
            guard let account = PrivateMoneyStore.shared.account(toSpend: value, fee: fee, chainId: PrivacyNetwork.sepolia.chainId) else {
                stage = .failed(String(localized: "Your approved private balance does not cover it"))
                return
            }
            stage = .opening
            try await PrivateAccount.open(account, reason: String(localized: "Send from Privacy Pools"))
            stage = .preparing
            // The notes as the pool holds them: what is spendable is theirs.
            let found = try await engine.discover()
            PrivateMoneyStore.shared.reconcile(found, root: account == PrivateRoot.legacy ? nil : account)
            stage = .proving
            // Balance to balance when they hold a private account,
            // else paid out to the address.
            let spend = balanceToBalance == true ? try await engine.prepareTransfer(tokenId: PrivateMove.eth, amount: hex, to: to)
                : try await engine.prepareWithdraw(tokenId: PrivateMove.eth, amount: hex, to: to)
            #if DEBUG
            NSLog("privateMove| proved %@ | %d ms", balanceToBalance == true ? "transfer" : "withdraw", spend.ms)
            #endif
            stage = .sending
            let relayed = try await engine.relay(handle: spend.handle)
            stage = .done(relayed.tx)
            #if DEBUG
            NSLog("privateMove| relayed | %@ | %@ | %@ ETH | %d s", balanceToBalance == true ? "balance to balance" : "paid out",
                  relayed.tx, amount, Int(Date().timeIntervalSince(started)))
            #endif
            if let after = try? await engine.discover() {
                PrivateMoneyStore.shared.reconcile(after, root: account == PrivateRoot.legacy ? nil : account)
            }
        } catch {
            stage = .failed(failureWords(error))
            #if DEBUG
            NSLog("privateMove| failed | %@", String(describing: error))
            #endif
        }
        #endif
    }

    private func runDeposit() async {
        #if DEBUG
        if DemoMode.isActive {
            stage = .failed(YourAccountDemo.actsLater)
            return
        }
        if Self.pretend != nil {
            stage = .failed(String(localized: "Not enough Sepolia ETH"))
            #if DEBUG
            NSLog("privateMove| refused | -movePrivateBalance is a pretended balance")
            #endif
            return
        }
        guard let value = PrivateMoney.baseUnits(amount, decimals: 18), let hex = PrivateMoney.hex(value) else { return }
        let engine = PrivacyEngine.shared
        let started = Date()
        do {
            // New money goes to the current root's account, the
            // one a new phone gets back; the root is made the first time.
            let account = try PrivateRootKey.ensure()
            stage = .opening
            // Opened every time: a page a probe or another account opened
            // may name another owner.
            try await PrivateAccount.open(account, reason: String(localized: "Move to private"))
            stage = .preparing
            try await PrivateAccount.registerIfNeeded(account) { [weak self] i in self?.stage = .registering(i) }
            stage = .proving
            let deposit = try await engine.prepareDeposit(tokenId: PrivateMove.eth, value: hex)
            #if DEBUG
            NSLog("privateMove| proved | %@ | %d ms", deposit.proofs.map { "\($0.circuit ?? "?") \($0.ms) ms" }.joined(separator: ", "), deposit.ms)
            #endif
            stage = .sending
            for approval in deposit.approvals { _ = try await PrivacyTestnetSender.send(approval) }
            let hash = try await PrivacyTestnetSender.send(deposit.tx)
            PrivateMoneyStore.shared.add(.init(commitment: deposit.commitment, label: deposit.label, labelHash: deposit.labelHash,
                                               symbol: "ETH", amount: value, decimals: 18, chainId: PrivacyNetwork.sepolia.chainId,
                                               tx: hash, at: Date(), status: .waiting, root: account))
            #if DEBUG
            NSLog("privateMove| deposited | %@ | %@ ETH | label hash %@ | %d s",
                  hash, amount, deposit.labelHash, Int(Date().timeIntervalSince(started)))
            #endif
            // Round-ups due on Sepolia ride the send you confirmed.
            await Self.moveRoundUps(engine: engine, context: context)
            stage = .done(hash)
            await PrivateMoneyStore.shared.refresh(force: true)
        } catch {
            stage = .failed(Self.words(error))
            #if DEBUG
            NSLog("privateMove| failed | %@", String(describing: error))
            #endif
        }
        #endif
    }

    static let eth = "0xEeeeeEeeeEeEeeEeEeEeeEEEeeeeEeeeeeeeEEeE"

    /// Where a move lands its Activity row; the sentence sets it.
    @ObservationIgnored var context: ModelContext?

    /// The note the last deposit on Ethereum kept, by its commitment: the
    /// sentence follows it whether or not a transaction was named (finding 2).
    var deposited: String?

    // MARK: - Round-ups into your private balance

    /// **THE CHANGE MOVES TOGETHER.** When round-ups move privately and what
    /// is counted on Sepolia has reached `RoundUps.privateMoveAt`, a send the
    /// owner signs carries ONE more deposit: everything counted, its own note
    /// (0xBow labels each deposit, so one per send would tie each send to its
    /// change). The engine is open (the deposit's own Face ID). Done, the
    /// count starts again and Activity says "0.00012 ETH round-ups to your
    /// private balance". A failure leaves the change counting for the next.
    /// Returns the deposit's hash.
    @discardableResult
    static func moveRoundUps(engine: PrivacyEngine, context: ModelContext?) async -> String? {
        #if DEBUG
        let chain = PrivacyNetwork.sepolia.chainId
        let setting = RoundUps.setting
        guard setting.movesPrivately, RoundUps.applies(setting, on: chain),
              RoundUps.privateRoute(on: chain) == .deposit,
              let batch = RoundUps.privateMove(saved: RoundUps.privateSaved(on: chain), at: RoundUps.privateMoveAt),
              let hex = PrivateMoney.hex(batch) else { return nil }
        do {
            let deposit = try await engine.prepareDeposit(tokenId: eth, value: hex)
            for approval in deposit.approvals { _ = try await PrivacyTestnetSender.send(approval) }
            let hash = try await PrivacyTestnetSender.send(deposit.tx)
            RoundUps.setPrivateSaved("0", on: chain)
            PrivateMoneyStore.shared.add(.init(commitment: deposit.commitment, label: deposit.label, labelHash: deposit.labelHash,
                                               symbol: "ETH", amount: batch, decimals: 18, chainId: chain,
                                               tx: hash, at: Date(), status: .waiting, root: PrivateRootKey.currentID))
            let figure = PrivateMoney.figure(batch, decimals: 18, symbol: "ETH")
            if let context { PrivateActivity.land(hash: hash, title: PrivateMoney.roundUpsTitle(figure: figure), context: context) }
            #if DEBUG
            NSLog("roundUpsPrivate| moved | %@ | %@ wei | label hash %@", hash, batch, deposit.labelHash)
            #endif
            return hash
        } catch {
            #if DEBUG
            NSLog("roundUpsPrivate| kept counting | %@", String(describing: error))
            #endif
            return nil
        }
        #else
        return nil
        #endif
    }

    #if DEBUG
    /// `-roundUpsPrivateMove YES`: the same move with nothing else sent —
    /// the seed (Face ID), the account opened, the keystore set up if it is
    /// not, then the batch. On Sepolia nothing sends publicly (your account is
    /// not there), so this is the move's own door for a probe.
    static func moveRoundUpsNow(context: ModelContext?) async {
        await PrivacyEngine.exclusive { await moveRoundUpsAlone(context: context) }
    }

    private static func moveRoundUpsAlone(context: ModelContext?) async {
        do {
            // Into the current root's account.
            let account = try PrivateRootKey.ensure()
            let engine = PrivacyEngine.shared
            try await PrivateAccount.open(account, reason: String(localized: "Move to private"))
            try await PrivateAccount.registerIfNeeded(account)
            let hash = await moveRoundUps(engine: engine, context: context)
            #if DEBUG
            NSLog("roundUpsPrivate| probe | %@", hash ?? "nothing moved")
            #endif
        } catch {
            #if DEBUG
            NSLog("roundUpsPrivate| probe failed | %@", String(describing: error))
            #endif
        }
    }
    #endif

    /// What `words` says of an engine failure it has no words of its own
    /// for. A fresh address's move names its step instead.
    /// The reason in a relayer's refusal ("HTTP 400: Bad Request: {…}"):
    /// the body's `message`, `error` or `reason`, or nil.
    /// The relayer's quote no longer stands: it expired, or gas rose past it
    /// while the phone proved. Nothing went out; a fresh quote and proof fix it.
    static func staleFee(_ f: PrivacyEngineWire.Failure) -> Bool {
        RelayerRefusal.kind(f.message) == .budgetShort ? false
            : f.name == "FeeCommitmentExpired" || (f.name == "RelayerRejected" && RelayerRefusal.kind(f.message) == .staleFee)
    }

    /// The relayer would not price several notes in one send (its gas budget,
    /// or a proof spending more notes than it quoted): Max's cue to send one
    /// note at a time (2026-11-28).
    static func multiNoteRefused(_ f: PrivacyEngineWire.Failure) -> Bool {
        guard f.name == "RelayerRejected" else { return false }
        return RelayerRefusal.kind(f.message) == .budgetShort
            || f.message.range(of: #"input(s| notes?)\b.{0,60}(quote|priced)|spends more"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// The approved set moved under the proof before it went out: prove again.
    static func staleRoot(_ f: PrivacyEngineWire.Failure) -> Bool {
        f.name.hasPrefix("Relayer") && RelayerRefusal.kind(f.message) == .staleRoot
    }

    /// The relayer asked us to slow down (HTTP 429): nothing went.
    static func throttled(_ f: PrivacyEngineWire.Failure) -> Bool {
        f.name.hasPrefix("Relayer") && (f.message.contains("HTTP 429") || f.message.localizedCaseInsensitiveContains("Too Many Requests"))
    }

    static func relayerReason(_ message: String) -> String? {
        guard let brace = message.firstIndex(of: "{"),
              let data = String(message[brace...]).data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            // A body cut short is no JSON (2026-11-27: the reason drew as
            // raw braces): its message, as far as it goes.
            guard let r = message.range(of: #""message"\s*:\s*"([^"]+)"#, options: .regularExpression) else { return nil }
            let m = message[r].split(separator: "\"", maxSplits: 3, omittingEmptySubsequences: false)
            return m.count > 3 ? String(m[3].prefix(160)) : nil
        }
        func text(_ v: Any?) -> String? {
            if let s = v as? String, !s.isEmpty { return s }
            if let d = v as? [String: Any] { return text(d["message"]) ?? text(d["reason"]) }
            return nil
        }
        return (text(json["message"]) ?? text(json["error"]) ?? text(json["reason"])).map { String($0.prefix(160)) }
    }

    static var engineFallback: String { String(localized: "The private account could not be opened") }

    /// A failure in the sentence's words: short, and what to do where there is something.
    static func words(_ error: Error, network: PrivacyNetwork = .sepolia) -> String {
        if let failure = error as? YourAccountChain.Failure { return failure.message }
        if let failure = error as? PrivateSendAway.Failure {
            switch failure {
            case .notServed: return String(localized: "ETH or USDC, to an address")
            case .onItsWay: return String(localized: "On its way to a one-time address. Try again to finish it.")
            case .across(let why): return why
            case .gas: return String(localized: "Across's deposit would cost more gas than expected")
            case .earlierSend: return String(localized: "An earlier send to another network is still on its way")
            }
        }
        if let failure = error as? PrivateOnEthereum.Failure {
            return failure == .noAccount ? String(localized: "Set up your account first")
                : String(localized: "This could not be written, so nothing was signed")
        }
        if case PrivateOnEthereum.Failure.partly(let sent, let of, let why) = error {
            return String(localized: "\(sent) of \(of) sends went. The rest stays private: \(why)")
        }
        if let failure = error as? PrivacyEngineWire.Failure {
            #if DEBUG
            NSLog("privateMove| engine | %@ | %@", failure.name, failure.message)
            #endif
            if let said = PoolsSwap.words(failure) { return said }
            // **EVERY REFUSAL IN WORDS (2026-11-28):** 0xBow's relayer's
            // answers sorted as 0xBow's own site sorts them (`RelayerRefusal`).
            if failure.name.hasPrefix("Relayer") || failure.name == "FeeCommitmentExpired",
               let said = RelayerRefusal.kind(failure.message).map(RelayerRefusal.words) {
                return said
            }
            // The engine's own name rides the words (2026-11-26: a send
            // failed on the phone as "could not be opened", and no log
            // reaches here): what to report is on the screen.
            // Refused is not silent (2026-11-26, user: "one time i get
            // rejected"): the relayer's own reason, as it gave it.
            if throttled(failure) {
                return String(localized: "Privacy Pools is busy. Nothing sent. Retry in a minute.")
            }
            if staleFee(failure) {
                return String(localized: "Gas rose past the fee quoted. Nothing sent. Retry.")
            }
            if failure.name == "RelayerRejected" {
                let why = relayerReason(failure.message)
                return why.map { String(localized: "Privacy Pools refused it: \($0)") }
                    ?? String(localized: "Privacy Pools refused it") + " (\(failure.message.prefix(160)))"
            }
            if failure.name.hasPrefix("Relayer") {
                return String(localized: "Privacy Pools did not answer") + " (\(failure.name))"
            }
            if failure.name.localizedCaseInsensitiveContains("BelowMinimum") {
                return String(localized: "Below the pool's smallest deposit")
            }
            if failure.message.localizedCaseInsensitiveContains("does not cover")
                || failure.message.localizedCaseInsensitiveContains("insufficient") {
                return String(localized: "Your approved private balance does not cover it")
            }
            return engineFallback + " (\(failure.name))"
        }
        #if DEBUG
        if let failure = error as? PrivacyTestnetSender.Failure {
            switch failure {
            case .reverted: return String(localized: "Sepolia refused the move")
            case .timedOut: return String(localized: "Sepolia has not confirmed it yet")
            case .refused(let why):
                #if DEBUG
                NSLog("privateMove| refused | %@", why)
                #endif
                return why.localizedCaseInsensitiveContains("insufficient")
                    ? String(localized: "Not enough Sepolia ETH") : String(localized: "Sepolia refused the move")
            default: return String(localized: "Sepolia could not be reached")
            }
        }
        #endif
        if error is PrivacyPoolsKey.Failure || error is PrivateRootKey.Failure {
            return String(localized: "Face ID did not open the private account")
        }
        if let failure = error as? YourAccountChain.Failure { return failure.message }
        return network.isTest ? String(localized: "Sepolia could not be reached") : String(localized: "Ethereum could not be reached")
    }
}

// MARK: - 0xBow's relayer, in words (BEGIN RelayerRefusal)

/// **WHAT 0XBOW'S RELAYER SAID, SORTED (2026-11-28, user: "do all" of
/// "word every relayer refusal").** The relayer answers a refusal in its own
/// text; 0xBow's site sorts it into a handful of cases
/// (privacy-pools-website-v2, services/transfer-outcome.ts) and so does this,
/// each said as what happened, whether anything went, and what to do. Every
/// case but `answersACopy` is a refusal before anything was sent. Foundation
/// only, so `private-money-selftest.sh` compiles it alone.
enum RelayerRefusal: Equatable {
    /// HTTP 429: it is throttling this phone.
    case busy
    /// It prices every send at a fixed gas budget below what this one needs:
    /// a fresh quote fails the same way ("relayer prices it at N gas").
    case budgetShort
    /// Gas moved past the quote while the phone proved: a fresh quote fixes it.
    case staleFee
    /// A send spending the same money is still pending on its side.
    case inFlight
    /// Its own wallet cannot pay gas: an outage on its side.
    case outOfGas
    /// The approved set moved while it proved (`PoolVault_InvalidASPRoot`,
    /// selector `0xbc158616`; 0xBow, privacy-pools-website-v2 #125): proving
    /// again on today's set fixes it.
    case staleRoot
    /// It simulated the send and Ethereum would revert it (`PoolVault_…`).
    case wouldRevert(String?)
    /// The amount is under its own fee: a swap's is near three sends' worth.
    case underFee
    /// No relayer answered the quote.
    case unreachable

    static func kind(_ message: String) -> RelayerRefusal? {
        func has(_ pattern: String) -> Bool {
            message.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
        }
        if has(#"\bHTTP 429\b|Too Many Requests"#) { return .busy }
        // Before the stale fee: both open with "no longer covers".
        if has(#"relayer prices it at \d+ gas|relayer's gas budget is raised"#) { return .budgetShort }
        if has(#"quoted relay fee no longer covers|FeeCommitmentExpired|Fee commitment expired"#) { return .staleFee }
        if has(#"nullifier.{0,80}already in-flight"#) { return .inFlight }
        if has(#"relayer's wallet cannot cover gas"#)
            || (has(#"Relay failed:"#) && has(#"exceeds the balance of the account|insufficient funds for gas \* price \+ value"#)) {
            return .outOfGas
        }
        // Before the revert: it is one, with a fix of its own.
        if has(#"InvalidASPRoot|0xbc158616"#) { return .staleRoot }
        if has(#"PoolVault transact failed|The contract function .?transact.? reverted|PoolVault_[A-Za-z]+"#) {
            let name = message.range(of: #"PoolVault_[A-Za-z]+"#, options: .regularExpression)
                .map { String(message[$0].dropFirst("PoolVault_".count)) }
            return .wouldRevert(name)
        }
        // Before no answer: this is one, and a retry draws it again.
        if has(#"relay fee \(\d+\) exceeds withdrawal amount"#) { return .underFee }
        if has(#"failed to quote|relayers failed"#) { return .unreachable }
        return nil
    }

    /// Whether a second copy of the same send draws this answer. A relay whose
    /// answer was lost is asked again, so the first copy may have gone.
    var answersACopy: Bool {
        switch self {
        case .inFlight, .wouldRevert: true
        case .busy, .budgetShort, .staleFee, .outOfGas, .staleRoot, .underFee, .unreachable: false
        }
    }

    static func words(_ kind: RelayerRefusal) -> String {
        switch kind {
        case .underFee: String(localized: "The sending fee is over half of the amount. Nothing sent.")
        case .busy: String(localized: "Privacy Pools is busy. Nothing sent. Retry in a minute.")
        case .budgetShort: String(localized: "Gas is above what Privacy Pools pays. Nothing sent. Try later.")
        case .staleFee: String(localized: "Gas rose past the fee quoted. Nothing sent. Retry.")
        case .inFlight: String(localized: "An earlier send is still on its way. Wait for your balance.")
        case .outOfGas: String(localized: "Privacy Pools can't pay Ethereum gas now. Nothing sent. Try later.")
        case .staleRoot: String(localized: "Privacy Pools' approvals just updated. Nothing was sent: try again.")
        case .wouldRevert(let name):
            name.map { String(localized: "Ethereum would refuse it (\($0)). It may be on its way already: wait for your balance.") }
                ?? String(localized: "Ethereum would refuse it. It may be on its way already: wait for your balance.")
        case .unreachable: String(localized: "Privacy Pools didn't answer. Nothing sent. Retry in a minute.")
        }
    }
}
// (END RelayerRefusal)
