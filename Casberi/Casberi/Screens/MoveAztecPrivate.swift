import SwiftUI
import Observation

/// **YOUR PRIVATE BALANCE ON AZTEC, IN SEND.** The
/// same sentence 0xBow's private balance has (`MovePrivateSentence`), for
/// your Aztec account:
///
/// - **In** (`.deposit`): picked as "Your private account · Aztec" among
///   Send's recipients. "Send 2 USDC to your private account on Aztec." Your
///   Safe deposits through Shield (USDC or WETH), gas riding along in the
///   same operation when the account needs it; the claim on Aztec follows.
///   Or it says what stands in the way: "Fund …ca8d on Ethereum first.", or
///   "Shield needs a Human Passport score of 20 first." with Human Passport in
///   the foot (the only door a Casberi Safe has to a score).
/// - **From** (`.send`): picked as "Aztec · Private" in Send's networks.
///   "Send 2 USDC from your private account on Aztec to …4f38." An Aztec
///   address is a private send inside Aztec; an Ethereum address, anyone's,
///   is out through Shield, finished from Needs you. Either asks the
///   co-signer first (`AztecCoSign`).
///
/// No chips, no direction to choose: the place you send to or from says it.
@MainActor
@Observable
final class AztecMove {
    enum Mode: Equatable { case deposit, send }

    enum Stage: Equatable {
        case reading
        /// Your Safe holds too little to move in (or gas is short and it
        /// holds no AZTEC for it).
        case needsFunds(address: String)
        /// Shield will not take it: below the Passport score, or sanctioned.
        case shieldNo(score: Int, threshold: Int, sanctioned: Bool)
        /// Nothing private on Aztec to send from yet.
        case nothingPrivate
        /// Your Aztec account has no gas for a send of its own.
        case needsGas
        /// Gas was added and Aztec has not carried it yet: minutes.
        case gasComing
        case ready
        case working(String)
        case done(String)
        case failed(String)
    }

    /// A token you can move, and how much of it, base units.
    struct Holding: Equatable, Identifiable {
        let symbol: String
        let units: String
        var id: String { symbol }
    }

    var mode: Mode = .deposit
    var stage: Stage = .reading
    var symbol = "USDC"
    var amount = ""
    var recipient: String?
    /// **PAY MANY ON AZTEC (user: "lets do the pay to multiple
    /// addresses on aztec").** The payments Add another kept, in the order
    /// kept; the line being written is `recipient` and `amount`. One token
    /// for all; each its own amount, typed as typed, read in the token's
    /// places when sent.
    struct Pay: Identifiable, Equatable {
        let id = UUID()
        let recipient: String
        let amount: String
    }
    private(set) var pays: [Pay] = []
    /// One Aztec transaction carries five calls at most (Aztec's
    /// `APP_MAX_CALLS`, 5 in v6.0.0): five payments, the line included.
    static let maxPays = 5
    private(set) var holdings: [Holding] = []
    /// What the Safe holds on Ethereum, base units, by symbol.
    private(set) var safeHeld: [String: String] = [:]
    /// What your account alone holds, before a co-signer's is counted in
    /// `safeHeld`: a gas sale is your account's own.
    private var ownHeld: [String: String] = [:]
    /// Whether a deposit brings gas along (the account is short of it).
    private(set) var bringsGas = false
    /// The last private send was paid from the account's own Fee Juice, in
    /// the open: the done line says so, never a quiet downgrade.
    private(set) var paidInTheOpen = false

    /// **THE SEND BEHIND ITS SHEET.** A send within Aztec asks
    /// for Face ID and the co-signer, then needs nobody while it is checked,
    /// proved and sent (34 s and 75 s on the user's phone). So the sheet
    /// closes at that point and the move is kept here: the shell's capsule
    /// draws its steps, and Move opened on Aztec again shows this same
    /// sentence, running or failed, never a second one beside it.
    static var kept: AztecMove?
    /// **THE KEPT SEND IS ITS OWN RECIPIENT'S.** A send
    /// kept behind its sheet, running or failed, is the sentence Move opens
    /// on only for a recipient it pays (the line or a kept payment): one
    /// picked for someone else came back as the old send. nil asks for none
    /// (Send opened with no recipient, or the capsule's own door).
    static func kept(for recipient: String?) -> AztecMove? {
        guard let kept else { return nil }
        guard let recipient else { return kept }
        let wanted = recipient.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let paid = (kept.recipient.map { [$0] } ?? []) + kept.pays.map(\.recipient)
        return paid.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == wanted } ? kept : nil
    }
    /// Closes the sheet; nil where the sentence is a page, which stays.
    var onAway: (() -> Void)?
    /// Another send is still going behind its sheet.
    private var anotherIsGoing: Bool {
        guard let other = Self.kept, other !== self, case .working = other.stage else { return false }
        return true
    }
    /// **GAS BOUGHT WITH WHAT YOU MOVE.** Gas rides along and
    /// your account holds too little AZTEC for it: a little of the token
    /// being moved is sold for it in the same operation.
    var buysGas: Bool {
        bringsGas && (Decimal(string: safeHeld["AZTEC"] ?? "0") ?? 0) < (Decimal(string: AztecGas.rideAlong) ?? 0)
    }
    /// What that sale takes of the picked token, base units; nil when gas is
    /// not bought, or while a price is still being read.
    var gasSale: String? {
        guard mode == .deposit, buysGas else { return nil }
        return AztecGas.saleUnits(sellPrice: prices[symbol], aztecPrice: prices["AZTEC"], decimals: decimals)
    }
    private(set) var maxUSD: Double?
    /// Your co-signer, when Shield scores it and not your account: the
    /// deposit is then the co-signer's own.
    private(set) var viaCoSigner: String?
    /// Your co-signer, eligible or not, and Shield's score for it: the way
    /// in names them as steps when Shield says no.
    private(set) var coSigner: String?
    private(set) var coSignerScore: Int?
    /// What the co-signer already lets Shield's portal take, by symbol, and
    /// whether your account sends with both keys: the asks it will make,
    /// counted before the hold.
    private(set) var coSignerAllowance: [String: Decimal] = [:]
    private(set) var bothKeys = false
    /// Your Shield key and what it may still move today, in dollars:
    /// the way in for everyone.
    private(set) var keyOption: String?
    private(set) var keyLeft: Double?
    /// The co-signer's own limit, when it carries a score: the fallback past
    /// the key's day.
    private(set) var coSignerMax: Double?

    /// **THIS IPHONE FIRST (user: "why should you need a cosigner
    /// to put money INTO aztec").** The move-in goes through your Shield key
    /// whenever what it moves fits what the key has left today; past that,
    /// through your co-signer when Shield scores it.
    var viaKey: String? {
        guard mode == .deposit, let key = keyOption, let left = keyLeft else { return nil }
        guard viaCoSigner != nil else { return key }
        return (amountUSD ?? 0) <= left ? key : nil
    }

    /// A send out fits this iPhone's day out: Shield's $100 less
    /// what this phone counted going out today. The co-signer past it.
    var outFitsKey: Bool {
        guard mode == .send, ShieldKey.address != nil, let usd = amountUSD else { return false }
        return usd <= max(0, 100 - ShieldKey.movedOutToday())
    }

    /// What the sentence moves, in dollars; nil while unpriced.
    var amountUSD: Double? {
        guard let units, let n = Decimal(string: units) else { return nil }
        let whole = NSDecimalNumber(decimal: n / pow(10, decimals)).doubleValue
        if symbol == "USDC" { return whole }
        return prices[symbol].map { whole * $0 }
    }

    /// **THE STEPS, SAID BEFORE THE HOLD (user: "i always feel
    /// confused how i put money into it").** How many times your co-signer's
    /// wallet will ask: Shield's sign-in (unless one stands), the portal's
    /// approval (unless it already may take this much), the deposit, and the
    /// hand-over when your account sends with both keys. Nil until read.
    var coSignerAsks: Int? {
        guard mode == .deposit, viaKey == nil, let via = viaCoSigner, let units, let wanted = Decimal(string: units) else { return nil }
        var asks = 1
        if !ShieldBridge.signedIn(via) { asks += 1 }
        if (coSignerAllowance[symbol] ?? 0) < wanted { asks += 1 }
        if bothKeys { asks += 1 }
        return asks
    }

    // MARK: - In dollars (as Railgun's)

    /// USD per coin, by symbol: USDC, WETH (at ETH's price), AZTEC.
    private(set) var prices: [String: Double] = [:]
    /// Aztec's minimum fee per unit of L2 gas, in Fee Juice's smallest unit.
    private(set) var feePerL2Gas: Decimal?
    /// Ethereum's gas price, wei, for a move-in signed by Your account.
    private(set) var gasPriceWei: Decimal?
    /// When this sentence began reading, for "Getting your private balance
    /// ready · 12 s" in the foot (real seconds, as Railgun's).
    private(set) var readingSince: Date?

    /// Shield's cut, both ways: 0.5% (its own page).
    static let shieldBps = 50
    /// A private send's gas on Aztec: one transfer used 644K to 742K
    /// (twelve fee-bearing mainnet blocks read 2026-11-08); the higher, rounded.
    static let sendMana = 750_000
    /// An exit through Shield burns and messages Ethereum: more than a send.
    static let exitMana = 1_400_000
    /// A move-in on Ethereum: Shield's deposit used 170K to 175K (its portal's
    /// own deposits, read 2026-11-09), plus Your account's approve and its own
    /// overhead (~120K, measured 2026-11-03); gas riding along adds its
    /// portal's deposit and approve.
    static let depositGas = 350_000
    static let gasAlongGas = 150_000
    /// Buying that gas first: a hand-over and one swap through
    /// two Uniswap v4 pools. An estimate, not measured from a move of ours.
    static let gasBuyGas = 250_000

    static func usd(_ value: Double) -> String {
        value.formatted(.currency(code: "USD").precision(.fractionLength(2)))
    }

    /// Base units of a token in dollars.
    func dollars(_ units: String, symbol: String) -> Double? {
        guard let price = prices[symbol], let u = Decimal(string: units) else { return nil }
        let places = symbol == "USDC" ? 6 : 18
        return NSDecimalNumber(decimal: u / pow(10, places)).doubleValue * price
    }

    /// "You have $120.00": the head of the amount's menu.
    var haveLine: String? {
        guard let available else { return nil }
        return dollars(available, symbol: symbol).map { String(localized: "You have \(Self.usd($0))") }
            ?? String(localized: "You have \(PrivateMoney.figure(available, decimals: decimals, symbol: symbol))")
    }

    /// The line under the sentence: "$25.00 · you have $120.00".
    /// No price: what you have, in the token.
    var amountLine: String? {
        guard let available else { return nil }
        var parts: [String] = []
        if let units, (Decimal(string: units) ?? 0) > 0, let usd = dollars(units, symbol: symbol) { parts.append(Self.usd(usd)) }
        parts.append(dollars(available, symbol: symbol).map { String(localized: "you have \(Self.usd($0))") }
                     ?? String(localized: "you have \(PrivateMoney.figure(available, decimals: decimals, symbol: symbol))"))
        return MoveSentence.lineCase(parts.joined(separator: " · "))
    }

    /// Half · All (Railgun's without its floor):
    /// each types its amount, exact; one Shield would refuse is not drawn.
    /// 25% · 50% · Max, as every amount's (`MoveQuickKeys.shares`).
    enum Pick: CaseIterable { case quarter, half, all }

    func amount(for pick: Pick) -> String? {
        guard let available, let held = Decimal(string: available), held > 0 else { return nil }
        var value: Decimal
        switch pick {
        case .quarter:
            var part = held / 4, down = Decimal()
            NSDecimalRound(&down, &part, 0, .down)
            value = down
        case .half:
            var half = held / 2, down = Decimal()
            NSDecimalRound(&down, &half, 0, .down)
            value = down
        // All leaves what gas is bought with, and is not
        // offered until that is priced: it would be a figure that fails.
        case .all:
            if mode == .deposit, buysGas, gasSale == nil { return nil }
            value = held - (gasSale.flatMap { Decimal(string: $0) } ?? 0)
        }
        guard value > 0 else { return nil }
        if mode == .deposit, symbol == "USDC", let maxUSD, value > Decimal(maxUSD) * 1_000_000 { return nil }
        // At the keys' places, rounded down: a Max the keypad cannot hold
        // read as more than you have (the review of 2026-11-27).
        var whole = value / pow(10, decimals), cut = Decimal()
        NSDecimalRound(&cut, &whole, min(decimals, 6), .down)
        return NSDecimalNumber(decimal: cut).stringValue
    }

    /// What this move costs, in dollars and its parts (the shape
    /// of Railgun's `Cost`): Shield's cut where Shield carries it, then the
    /// gas: Aztec's from your Fee Juice, Ethereum's from your account, and
    /// 30 AZTEC when gas rides along. nil where a price is missing: the foot
    /// then says Shield's percentage, as before.
    var cost: PrivateCost? {
        guard amountOK, let units else { return nil }
        var usd = 0.0
        var parts: [PrivateCost.Part] = []
        func aztecGas(_ mana: Int) -> Double? {
            guard let feePerL2Gas, let aztec = prices["AZTEC"] else { return nil }
            let fj = Decimal(mana) * feePerL2Gas / pow(10, 18)
            return NSDecimalNumber(decimal: fj).doubleValue * aztec
        }
        func shieldCut() -> Bool {
            var raw = (Decimal(string: units) ?? 0) * Decimal(Self.shieldBps) / 10_000, cut = Decimal()
            NSDecimalRound(&cut, &raw, 0, .down)
            let text = NSDecimalNumber(decimal: cut).stringValue
            guard let cutUSD = dollars(text, symbol: symbol) else { return false }
            usd += cutUSD
            parts.append(.init(words: String(localized: "Shield"), figure: PrivateCost.figure(cutUSD), brand: "Shield"))
            return true
        }
        switch mode {
        case .deposit:
            guard shieldCut(), let gasPriceWei, let eth = prices["WETH"] else { return nil }
            let gas = Decimal(Self.depositGas + (bringsGas ? Self.gasAlongGas : 0) + (buysGas ? Self.gasBuyGas : 0)) * gasPriceWei / pow(10, 18)
            let gasUSD = NSDecimalNumber(decimal: gas).doubleValue * eth
            usd += gasUSD
            parts.append(.init(words: String(localized: "Gas from your account"), figure: PrivateCost.figure(gasUSD)))
            if buysGas {
                // Bought with a little of what you move.
                guard let sale = gasSale, let along = dollars(sale, symbol: symbol) else { return nil }
                usd += along
                parts.append(.init(words: String(localized: "Private gas"),
                                   figure: PrivateCost.figure(along)))
            } else if bringsGas {
                guard let along = dollars(AztecGas.rideAlong, symbol: "AZTEC") else { return nil }
                usd += along
                parts.append(.init(words: String(localized: "Private gas"), figure: PrivateCost.figure(along)))
            }
        case .send where toEthereum:
            guard shieldCut(), let gas = aztecGas(Self.exitMana) else { return nil }
            usd += gas
            parts.append(.init(words: Self.gasWords, figure: PrivateCost.figure(gas)))
        case .send:
            guard let gas = aztecGas(Self.sendMana) else { return nil }
            usd += gas
            parts.append(.init(words: Self.gasWords, figure: PrivateCost.figure(gas)))
        }
        return PrivateCost(usd: usd, parts: parts)
    }

    /// What reaches the recipient of a send out through Shield, base units:
    /// the amount less Shield's cut, rounded as the cost rounds it.
    static func afterShield(_ units: String) -> String {
        let whole = Decimal(string: units) ?? 0
        var raw = whole * Decimal(shieldBps) / 10_000, cut = Decimal()
        NSDecimalRound(&cut, &raw, 0, .down)
        return NSDecimalNumber(decimal: whole - cut).stringValue
    }

    /// Out to an Ethereum address that is not your own account, with no
    /// private ETH to claim it from a one-time address: Finish withdraws it
    /// from your account, so the payout is linked to you on Ethereum
    /// (`ShieldBridge.finish`; item 51, 2026-12-11).
    var finishLinksYou: Bool {
        guard mode == .send, toEthereum, let recipient else { return false }
        return recipient.lowercased() != YourAccountKey.address?.lowercased() && claimUnlinked == false
    }

    /// Whether this payment's claim goes through a one-time address
    /// (`ShieldBridge.claimsUnlinked`); nil until read, when nothing is said.
    var claimUnlinked: Bool?
    /// What `claimUnlinked` was read for.
    var claimRead: String { mode == .send && toEthereum ? recipient ?? "" : "" }
    func readClaim() async {
        guard !claimRead.isEmpty, !DemoMode.isActive, let recipient else { claimUnlinked = nil; return }
        claimUnlinked = await ShieldBridge.claimsUnlinked(recipient)
    }

    /// A send's gas on Aztec: "Private gas" when the private fee contract
    /// pays it, else the account's own Fee Juice, which names it.
    @MainActor static var gasWords: String {
        AztecGas.paysPrivately ? String(localized: "Private gas") : "Fee Juice"  // its own token's name: a short label keeps the figure on its line (review item 5)
    }


    #if DEBUG
    /// For `CasberiTests`: a sentence's inputs, no network.
    func seedForTests(mode: Mode, symbol: String, held: String, amount: String, recipient: String? = nil,
                      prices: [String: Double], feePerL2Gas: Decimal?, gasPriceWei: Decimal?,
                      maxUSD: Double? = nil, bringsGas: Bool = false, safeAZTEC: String = AztecGas.rideAlong) {
        self.mode = mode
        self.symbol = symbol
        self.safeHeld = ["AZTEC": safeAZTEC]
        self.holdings = [Holding(symbol: symbol, units: held)]
        self.amount = amount
        self.recipient = recipient
        self.prices = prices
        self.feePerL2Gas = feePerL2Gas
        self.gasPriceWei = gasPriceWei
        self.maxUSD = maxUSD
        self.bringsGas = bringsGas
    }
    #endif

    /// Prices, and the fees a cost is made of; read with the balances, never
    /// holding up the sentence.
    private func readCosts() async {
        var found: [String: Double] = [:]
        let mainnet = await MainnetPrices.prices(for: ["usdc", "eth"])
        if let usdc = mainnet["usdc"] { found["USDC"] = usdc }
        if let eth = mainnet["eth"] { found["WETH"] = eth; found["ETH"] = eth }
        let aztec = await DefiLlamaPrices.prices(for: [("eth-mainnet", AztecGas.token)])
        if let p = aztec.values.first?.price { found["AZTEC"] = p }
        prices = found
        switch mode {
        case .deposit:
            if let hex = try? await YourAccountChain.rpc(YourAccountOp.ethereum, "eth_gasPrice", []) as? String {
                gasPriceWei = ShieldBridge.decimal(hex: String(hex.dropFirst(2))).flatMap { Decimal(string: $0) }
            }
        case .send:
            guard AztecProver.isAvailable,
                  let fees = try? await AztecEngine.shared.call("minFees") as? [String: Any],
                  let l2 = fees["l2"] as? String else { return }
            feePerL2Gas = Decimal(string: l2)
        }
    }

    var decimals: Int { symbol == "USDC" ? 6 : 18 }
    /// Shield's asset for the picked token: ETH goes in as WETH, wrapped
    /// first.
    var asset: ShieldBridge.Asset? { ShieldBridge.assets.first { $0.symbol == (wraps ? "WETH" : symbol) } }
    /// Plain ETH picked: the move wraps it into WETH first.
    var wraps: Bool { mode == .deposit && symbol == "ETH" }
    /// What was typed, in base units: a comma is a decimal point, a leading
    /// point reads as "0.", and a trailing point (mid-typing) is ignored.
    var units: String? { units(of: amount) }
    /// `typed` in base units, as `units` reads the line's amount.
    func units(of typed: String) -> String? {
        var typed = typed.replacingOccurrences(of: ",", with: ".")
        if typed.hasSuffix(".") { typed.removeLast() }
        // ".5" is half (user: "the send button stays inactive").
        if typed.hasPrefix(".") { typed = "0" + typed }
        return PrivateMoney.baseUnits(typed, decimals: decimals)
    }
    /// How much of the picked token there is to move, base units.
    var available: String? { holdings.first { $0.symbol == symbol }?.units }

    /// **ANY AMOUNT (user: "we don't want a fixed list we want be
    /// able to add whatever user wants").** The amount is typed; what stands
    /// in its way is said, never a list of allowed amounts: more than you
    /// hold, or more than Shield moves for your score.
    enum AmountProblem: Equatable {
        case moreThanHeld(String)
        /// You hold it, but not with what buys gas beside it:
        /// the most that leaves room.
        case leavesNoGas(String)
        case overShieldCap(Int)
        /// Over Shield's screening tier, through your Shield key.
        case overDailyCap(Int)
    }
    /// What the kept payments take, base units.
    var paysUnits: Decimal {
        pays.reduce(Decimal(0)) { $0 + (units(of: $1.amount).flatMap { Decimal(string: $0) } ?? 0) }
    }
    /// Every payment of the transaction, the line last: (to, base units).
    var allPays: [(to: String, units: String)]? {
        guard let recipient, let units else { return nil }
        var out: [(to: String, units: String)] = []
        for p in pays {
            guard let u = self.units(of: p.amount) else { return nil }
            out.append((p.recipient, u))
        }
        return out + [(recipient, units)]
    }
    /// **FASTER SENDS (2026-11-28):** the payments a send within Aztec would
    /// make, as the engine's warm-up takes them, once they are whole; nil
    /// while anything is missing. Its change re-measures (the view's task).
    var warmPlan: String? {
        guard mode == .send, stage == .ready, toAztec, amountOK, let every = allPays,
              let json = try? JSONSerialization.data(withJSONObject: every.map { ["to": $0.to.lowercased(), "units": $0.units] }),
              let text = String(data: json, encoding: .utf8) else { return nil }
        return symbol + "|" + text
    }

    /// Everything the send does before its proof, done while the person is
    /// still on the page: how it will pay, measured once by the engine, used
    /// by the send if nothing changed (`warmSend`, main.js). Never asks Face
    /// ID; a failure only means the send measures for itself.
    func warm() async {
        guard let plan = warmPlan, let bar = plan.firstIndex(of: "|") else { return }
        try? await Task.sleep(for: .milliseconds(600))
        guard !Task.isCancelled, warmPlan == plan else { return }
        _ = try? await AztecEngine.shared.call("warmSend", [String(plan[..<bar]), String(plan[plan.index(after: bar)...]), AztecGas.unminted])
    }

    /// Add another keeps the line and starts the next: an Aztec
    /// account on the line, an amount that fits, room for one more.
    var canAddAnother: Bool {
        mode == .send && stage == .ready && toAztec && amountOK && pays.count < Self.maxPays - 1
    }
    func addAnother() {
        guard canAddAnother, let recipient else { return }
        pays.append(Pay(recipient: recipient, amount: amount))
        self.recipient = nil
        amount = ""
    }
    func removePay(_ id: UUID) { pays.removeAll { $0.id == id } }

    /// The last failure was Shield asking for a Human Passport score.
    private(set) var failedForScore = false

    var amountProblem: AmountProblem? {
        guard let units, var want = Decimal(string: units), want > 0 else { return nil }
        // What the kept payments take comes first.
        want += paysUnits
        if let available, let have = Decimal(string: available), want > have {
            return .moreThanHeld(PrivateMoney.figure(available, decimals: decimals, symbol: symbol))
        }
        if let available, let have = Decimal(string: available), let sale = gasSale.flatMap({ Decimal(string: $0) }), want + sale > have {
            let most = max(have - sale, 0)
            return .leavesNoGas(PrivateMoney.figure(NSDecimalNumber(decimal: most).stringValue, decimals: decimals, symbol: symbol))
        }
        // Shield's cap is in dollars: USDC is read as dollars; WETH's is
        // Shield's to refuse, as there is no price here to read it by.
        if mode == .deposit, symbol == "USDC", let maxUSD, want > Decimal(maxUSD) * 1_000_000 {
            return viaCoSigner == nil ? .overDailyCap(Int(maxUSD)) : .overShieldCap(Int(maxUSD))
        }
        return nil
    }
    var amountOK: Bool { units != nil && amountProblem == nil }
    var acting: Bool { if case .working = stage { true } else { false } }
    /// The words of a move under way, for its amount's bars (`MovePrivateCover`).
    var stageWords: String? { if case .working(let words) = stage { words } else { nil } }
    var isDone: Bool { if case .done = stage { true } else { false } }

    /// Whether `recipient` is an Aztec account (a private send) or an
    /// Ethereum address (out through Shield).
    var toAztec: Bool { recipient.map(AztecAddressText.isAztec) ?? false }
    var toEthereum: Bool { recipient.map(PrivateMoney.isAddress) ?? false }

    /// Whether Aztec takes this token from your public account.
    static func takes(_ symbol: String) -> Bool { ["ETH", "USDC", "WETH"].contains(symbol) }

    /// Picks the token; the typed amount stays.
    func pick(_ symbol: String) {
        self.symbol = symbol
    }

    /// The picked token stays if it is still held; else the first held.
    private func keepPick() {
        if !holdings.contains(where: { $0.symbol == symbol }), let first = holdings.first { symbol = first.symbol }
    }

    /// Where the move stands: balances, Shield's word, the account's gas.
    func read() async {
        // Read afresh, it is a sentence like any other again.
        if Self.kept === self { Self.kept = nil }
        stage = .reading
        readingSince = .now
        defer { readingSince = nil }
        #if DEBUG
        // `-aztecWayInSample none|<score>`: Shield says no, with no co-signer
        // or one short of the score, so the steps are seen with nothing
        // asked of Shield. The address is made up.
        if mode == .deposit, let sample = UserDefaults.standard.string(forKey: "aztecWayInSample") {
            holdings = [Holding(symbol: "USDC", units: "25000000")]
            symbol = "USDC"
            if amount.isEmpty { amount = "20" }
            // `key`: no co-signer, the move-in goes through your Shield key.
            if sample == "key" {
                // ETH and WETH as their own choices.
                holdings = [Holding(symbol: "USDC", units: "25000000"), Holding(symbol: "ETH", units: "40000000000000000"),
                            Holding(symbol: "WETH", units: "10000000000000000")]
                keyOption = "0x0000000000000000000000000000000000005e1d"
                keyLeft = 100
                maxUSD = 100
                prices = ["USDC": 1, "ETH": 3000, "WETH": 3000, "AZTEC": 0.0124]
                stage = .ready
                NSLog("[Casberi] aztecWayIn| sample | key")
                return
            }
            coSigner = sample == "none" ? nil : "0x0000000000000000000000000000000000002725"
            coSignerScore = Int(sample)
            stage = .shieldNo(score: coSignerScore ?? 0, threshold: 20, sanctioned: false)
            NSLog("[Casberi] aztecWayIn| sample | %@", sample)
            return
        }
        #endif
        if DemoMode.isActive {
            // Moving in, the token picked stands here too (2026-12-23).
            holdings = [Holding(symbol: "USDC", units: "25000000")]
                + (mode == .deposit ? [Holding(symbol: "ETH", units: "40000000000000000")] : [])
            keepPick()
            if amount.isEmpty, mode == .send { amount = "2" }
            // The demo's cost is a sample, as Railgun's demo fee is.
            prices = ["USDC": 1, "ETH": 3000, "WETH": 3000, "AZTEC": 0.0124]
            feePerL2Gas = 2_186_613_113_685
            gasPriceWei = 400_000_000
            // The steps' row counts a co-signer's asks; made up.
            if mode == .deposit { keyOption = "0x0000000000000000000000000000000000005e1d"; keyLeft = 100; maxUSD = 100 }
            #if DEBUG
            // `-aztecGasSample needed|coming|rides|buys`: a send with no gas,
            // or its gas on its way; a move-in bringing gas you hold, or
            // buying it with what you move (2026-12-15).
            switch (mode, UserDefaults.standard.string(forKey: "aztecGasSample")) {
            case (.send, "needed"): stage = .needsGas; return
            case (.send, "coming"): stage = .gasComing; return
            case (.deposit, "rides"): bringsGas = true; safeHeld = ["AZTEC": AztecGas.rideAlong]
            case (.deposit, "buys"): bringsGas = true; safeHeld = [:]
            default: break
            }
            // `-aztecPaysSample YES`: two payments kept and a third on the
            // line, made-up Aztec accounts.
            if mode == .send, UserDefaults.standard.bool(forKey: "aztecPaysSample"), pays.isEmpty {
                pays = [Pay(recipient: "0x" + String(repeating: "1a", count: 32), amount: "5"),
                        Pay(recipient: "0x" + String(repeating: "2b", count: 32), amount: "3")]
                recipient = "0x" + String(repeating: "3c", count: 32)
            }
            #endif
            stage = .ready
            return
        }
        Task { await readCosts() }
        guard let safe = YourAccountKey.address else { stage = .failed(String(localized: "There is no account on this iPhone")); return }
        switch mode {
        case .deposit:
            // **EVERY READ OF YOUR ACCOUNT AT ONCE:** Shield's word on it,
            // each asset it holds, its ETH, its AZTEC and its co-signer need
            // no other's answer (each a round trip over Tor).
            async let safeStanding = ShieldBridge.eligibility(safe)
            async let heldRead = Self.heldAll(at: safe)
            async let wrappableRead = Self.wrappableETH(at: safe)
            async let aztecRead = Self.balance(of: AztecGas.token, at: safe)
            async let signersRead = try? YourAccountChain.knownSigners(YourAccountOp.ethereum, safe)
            var held = await heldRead
            // **PLAIN ETH IS ITS OWN CHOICE (user: "if user holds
            // weth it needs to say weth", "we can't call weth eth").** ETH is
            // wrapped into WETH in the move itself; WETH goes in as it is.
            // A little ETH stays back for the moves' own gas.
            let wrappable = await wrappableRead
            if wrappable > 0 { held["ETH"] = NSDecimalNumber(decimal: wrappable).stringValue }
            held["AZTEC"] = await aztecRead
            ownHeld = held
            bringsGas = AztecProver.isAvailable && AztecGas.ridesAlong
            guard let standing = await safeStanding else { stage = .failed(String(localized: "Shield did not answer")); return }
            // **YOUR CO-SIGNER, WHEN SHIELD SCORES IT.** A Safe
            // cannot link accounts on Human Passport's page; your co-signer
            // can. When your account is not eligible and your co-signer is,
            // the deposit is the co-signer's, and what it holds counts too
            // (your account moves it the rest).
            // **ALWAYS THE CO-SIGNER.** Shield's sign-in takes one
            // key's signature (256 characters at most); a Safe answers with
            // its owners' and the contract's, so it can never sign in, even
            // where Shield's screening tier calls it eligible (measured
            // 2026-11-18: the Safe "eligible", method none, up to $100).
            viaCoSigner = nil
            coSigner = nil
            coSignerScore = nil
            coSignerAllowance = [:]
            bothKeys = false
            keyOption = nil
            keyLeft = nil
            coSignerMax = nil
            let account = standing
            // Your Shield key's standing is asked beside the co-signer's,
            // once your account is known not to be sanctioned (never before:
            // a sanctioned account's key is not named to Shield).
            let keyAddress = account.sanctioned ? nil : ShieldKey.address
            let keyStanding = Task { () -> ShieldBridge.Eligibility? in
                guard let keyAddress else { return nil }
                return await ShieldBridge.eligibility(keyAddress)
            }
            if !standing.sanctioned, let found = await signersRead?.first {
                // Remembered short of the score too: the way in names it.
                coSigner = found
                if let theirs = await ShieldBridge.eligibility(found) {
                    coSignerScore = Int(theirs.score)
                    if theirs.eligible, !theirs.sanctioned {
                        viaCoSigner = found
                        coSignerMax = theirs.maxUSD
                        // Its allowances, the threshold and what it holds, at once.
                        async let allowancesRead = Self.allowancesAll(owner: found)
                        async let thresholdRead = try? YourAccountChain.knownThreshold(YourAccountOp.ethereum, safe)
                        async let theirsHeld = Self.heldAll(at: found)
                        for (symbol, units) in await allowancesRead { coSignerAllowance[symbol] = Decimal(string: units) ?? 0 }
                        bothKeys = ((await thresholdRead) ?? 1) >= 2
                        for (symbol, units) in await theirsHeld {
                            let more = Decimal(string: units) ?? 0
                            held[symbol] = NSDecimalNumber(decimal: (Decimal(string: held[symbol] ?? "0") ?? 0) + more).stringValue
                        }
                    }
                }
            }
            // **YOUR SHIELD KEY, FOR EVERYONE.** Up to
            // Shield's screening tier a day, less what it moved today; what
            // the key holds counts too (a move that stopped half way is
            // finished by the next).
            if let key = keyAddress, let mine = await keyStanding.value, mine.eligible, !mine.sanctioned {
                let left = max(0, mine.screeningUSD - ShieldKey.movedToday())
                if left > 0 || viaCoSigner == nil {
                    keyOption = key
                    keyLeft = left
                }
                for (symbol, units) in await Self.heldAll(at: key) {
                    let more = Decimal(string: units) ?? 0
                    held[symbol] = NSDecimalNumber(decimal: (Decimal(string: held[symbol] ?? "0") ?? 0) + more).stringValue
                }
            }
            safeHeld = held
            holdings = depositHoldings(held)
            maxUSD = viaCoSigner != nil ? coSignerMax : keyLeft
            if account.sanctioned || (viaCoSigner == nil && keyOption == nil) {
                stage = .shieldNo(score: AztecWayIn.shownScore(coSignerScore: coSignerScore, accountScore: Int(standing.score)),
                                  threshold: Int(standing.threshold), sanctioned: standing.sanctioned)
                return
            }
            // Holding no AZTEC stops nobody: gas is bought with what you move.
            if holdings.isEmpty { stage = .needsFunds(address: safe); return }
            keepPick()
            stage = .ready
        case .send:
            // **WHAT IT LAST READ, AT ONCE (user: "why does
            // 'reading aztec' take so long?" — the engine's start and sync, a
            // minute or two measured).** The stored balance stands while the
            // engine refreshes behind it; a move already under way is never
            // taken back to ready.
            let store = AztecAccountStore.shared
            func fill() {
                holdings = store.privateHeld.compactMap { h -> Holding? in
                    guard let units = h.privateUnits, let have = Decimal(string: units), have > 0, h.decimals != nil else { return nil }
                    return Holding(symbol: h.name, units: units)
                }
            }
            fill()
            if !holdings.isEmpty, !AztecGas.needed, !AztecGas.coming { keepPick(); stage = .ready }
            if AztecProver.isAvailable { await store.refresh() }
            guard stage == .reading || stage == .ready else { return }
            fill()
            if holdings.isEmpty { stage = .nothingPrivate; return }
            keepPick()
            if AztecGas.needed { stage = .needsGas; return }
            if AztecGas.coming { stage = .gasComing; return }
            stage = .ready
        }
    }

    private func depositHoldings(_ held: [String: String]) -> [Holding] {
        // USDC, then plain ETH, then WETH: each by its own name.
        ["USDC", "ETH", "WETH"].compactMap { symbol -> Holding? in
            guard let units = held[symbol], let have = Decimal(string: units), have > 0 else { return nil }
            return Holding(symbol: symbol, units: units)
        }
    }

    /// ETH kept back from wrapping for the moves' own gas: the
    /// operation, and the ETH your account hands its Shield key or
    /// co-signer for their two sends.
    static let ethReserve: Decimal = 1_000_000_000_000_000   // 0.001 ETH

    /// Your account's plain ETH a move in may wrap, base units: its balance
    /// less `ethReserve`, never below zero.
    static func wrappableETH(at owner: String) async -> Decimal {
        guard let hex = try? await YourAccountChain.rpc(YourAccountOp.ethereum, "eth_getBalance", [owner, "latest"]) as? String,
              let units = ShieldBridge.decimal(hex: String(hex.dropFirst(2))), let wei = Decimal(string: units) else { return 0 }
        return max(0, wei - ethReserve)
    }

    /// Each Shield asset's balance at `owner`, by symbol, asked at once.
    private static func heldAll(at owner: String) async -> [String: String] {
        await withTaskGroup(of: (String, String).self) { group in
            for asset in ShieldBridge.assets {
                let symbol = asset.symbol, token = asset.ethToken
                group.addTask { (symbol, await Self.balance(of: token, at: owner)) }
            }
            var out: [String: String] = [:]
            for await (symbol, units) in group { out[symbol] = units }
            return out
        }
    }

    /// What `owner` lets each Shield asset's portal take, by symbol, at once.
    private static func allowancesAll(owner: String) async -> [String: String] {
        await withTaskGroup(of: (String, String).self) { group in
            for asset in ShieldBridge.assets {
                let symbol = asset.symbol, token = asset.ethToken, portal = asset.portal
                group.addTask { (symbol, await ShieldBridge.allowance(of: token, owner: owner, spender: portal)) }
            }
            var out: [String: String] = [:]
            for await (symbol, units) in group { out[symbol] = units }
            return out
        }
    }

    /// An ERC-20 balance on Ethereum, base units, or "0".
    static func balance(of token: String, at owner: String) async -> String {
        await balanceRead(of: token, at: owner) ?? "0"
    }

    /// The same, nil when Ethereum did not answer.
    static func balanceRead(of token: String, at owner: String) async -> String? {
        let data = "0x70a08231" + String(repeating: "0", count: 24) + owner.lowercased().dropFirst(2)
        guard let answer = try? await YourAccountChain.rpc(YourAccountOp.ethereum, "eth_call", [["to": token, "data": data], "latest"]) as? String,
              answer.count > 2 else { return nil }
        return ShieldBridge.decimal(hex: String(answer.dropFirst(2)))
    }

    /// Private sends Aztec's node took whose block this phone has not seen,
    /// and when each was taken. Kept, since Casberi may close before the block.
    private static let unseenKey = "aztec.unseenSends.v1"
    private static var unseen: [String: Date] = UserDefaults.standard.data(forKey: unseenKey)
        .flatMap { try? JSONDecoder().decode([String: Date].self, from: $0) } ?? [:] {
        didSet { if let data = try? JSONEncoder().encode(unseen) { DefaultsWrite.set(data, forKey: unseenKey) } }
    }

    /// **WRITTEN WHEN AZTEC TAKES IT.** Nothing reads a private send back, and
    /// iOS may end the engine or Casberi while its block is awaited, so its
    /// Activity row is landed before that wait. The engine says what it sent.
    static func sent(_ body: [String: Any]) {
        guard let tx = body["tx"] as? String, let symbol = body["symbol"] as? String,
              let list = body["pays"] as? [[String: Any]] else { return }
        unseen[tx] = .now
        land(tx, symbol: symbol, pays: list.compactMap { pay in
            guard let to = pay["to"] as? String, let units = pay["units"] as? String else { return nil }
            return (to: to, units: units)
        })
    }

    /// One private send's Activity row, once whoever asks.
    private static func land(_ tx: String, symbol: String, pays: [(to: String, units: String)]) {
        guard !tx.isEmpty, let first = pays.first, let context = SharedStore.live?.mainContext else { return }
        let total = pays.reduce(Decimal(0)) { $0 + (Decimal(string: $1.units) ?? 0) }
        let figure = PrivateMoney.figure(NSDecimalNumber(decimal: total).stringValue,
                                         decimals: AztecAccountStore.decimals(symbol), symbol: symbol)
        let who = pays.count > 1 ? String(localized: "\(pays.count) people")
            : AddressBook.shared.entry(for: first.to)?.name ?? AddressTail.short(first.to)
        PrivateActivity.landAztec(hash: tx, title: PrivateMoney.activityTitle(figure: figure, to: who, on: "Aztec"), context: context)
    }

    /// How long Aztec has to show a send it took before "gone" is believed, as
    /// an exit's (`ShieldBridge.state(of:)`): a node that has not heard of a
    /// transaction yet says the same as one that dropped it.
    private static let goneAfter: TimeInterval = 1800

    /// A send whose block was never seen: its row goes only if Aztec says
    /// nothing in it stands. Any other answer keeps the row and ends the
    /// asking; no answer is asked again (`AztecAccountStore.warm`).
    static func askUnseen() async {
        for (tx, at) in unseen where Date.now.timeIntervalSince(at) > goneAfter {
            guard let answer = try? await AztecEngine.shared.call("txGone", [tx]) as? [String: Any],
                  let gone = answer["gone"] as? Bool else { continue }
            if gone {
                guard unseen[tx] != nil, let context = SharedStore.live?.mainContext else { continue }
                PrivateActivity.drop(ref: PrivateMoney.activityPrefix + tx.lowercased(), in: context)
            }
            unseen[tx] = nil
        }
    }

    /// Aztec moved to a new rollup, which has heard of none of these and would
    /// call every one gone: their rows stand.
    static func forgetUnseen() { unseen = [:] }

    /// The move, as the sentence says it.
    func run() async {
        guard stage == .ready, amountOK, let units, let asset else { return }
        // One send at a time: the engine proves one, and its words name no
        // send. A move-in is signed on Ethereum and may go meanwhile.
        guard mode != .send || !anotherIsGoing else { stage = .failed(String(localized: "A send is still on its way")); return }
        // Left mid-flight, it goes on for the time iOS gives.
        let keeps = MoveKeepsGoing("Aztec")
        defer { keeps.end() }
        let steps = PrivateSendSteps.shared
        // Last send's rows go; this send's start at its own tap.
        steps.forget(.move)
        let report: @Sendable (YourAccountChain.Stage) async -> Void = { s in
            await MainActor.run {
                self.stage = .working(s == .signing ? String(localized: "Confirm with Face ID") : String(localized: "Sending…"))
                switch s {
                case .signing, .cosigning: steps.mark(.signing)
                case .sending, .landing: steps.mark(.sent)
                case .preparing: break
                }
            }
        }
        do {
            switch mode {
            case .deposit:
                stage = .working(String(localized: "Checking…"))
                // A move-in is signed on Ethereum, not proved, as
                // Railgun's is: Checking · Signing · Sent on Ethereum.
                steps.begin(.move, plan: .signed(.ethereum, onThisPhone: viaKey != nil))
                let gas = try await gasPlan(asset)
                if viaKey != nil { do {
                    let moved = amountUSD
                    // **BEHIND ITS SHEET ONCE FACE ID HAS ANSWERED (2026-11-27,
                    // amends the send-behind-its-sheet rule):** through your Shield key nothing
                    // after Face ID asks anyone; the capsule says the rest.
                    let faceID = String(localized: "Confirm with Face ID")
                    var asked = false
                    let sent = try await ShieldBridge.depositFromKey(asset, units: units, gas: gas, sale: buysGas ? gasSale : nil, wraps: wraps) { words in
                        self.stage = .working(words)
                        if words == faceID { asked = true; steps.mark(.signing) }
                        else if asked, Self.kept !== self {
                            steps.mark(.sent)
                            if let onAway = self.onAway, steps.sendAway(from: .aztec, landed: String(localized: "Moved into Aztec")) {
                                Self.kept = self
                                onAway()
                            }
                        }
                    }
                    // Counted against the key's day.
                    if let moved { ShieldKey.noteMoved(moved) }
                    if Self.kept === self, steps.away != nil { steps.finishAway(); Self.kept = nil } else { steps.finish() }
                    HomeMoneyAsk.shared.wentPrivate(symbol)
                    stage = .done(sent.transaction)
                    break
                } catch let refused as ShieldBridge.Failure where refused.overLimit {
                    // **IN AS OUT.** Shield counts every limit it signed and
                    // ties a key to the first Aztec account it signs in for;
                    // your co-signer's are its own. Shield says so before
                    // anything is signed or sent. With none, its reason stands.
                    guard viaCoSigner != nil else { throw refused }
                    stage = .working(String(localized: "Checking…"))
                    steps.begin(.move, plan: .signed(.ethereum, onThisPhone: false))
                } }
                guard let coSigner = viaCoSigner else { return }
                let sent = try await ShieldBridge.depositFromCoSigner(asset, units: units, coSigner: coSigner, gas: gas, sale: buysGas ? gasSale : nil, wraps: wraps) { words in
                    self.stage = .working(words)
                }
                steps.finish()
                HomeMoneyAsk.shared.wentPrivate(symbol)
                stage = .done(sent.transaction)
            case .send:
                guard let recipient, toAztec || toEthereum else { return }
                // **ONE HOLD, ONE SEND (user, 2026-11-29: "it repeats").** The
                // stage left `.ready` through Face ID and the co-signer's read,
                // so "Hold to send" stayed on the foot and a second hold sent
                // the same payment again: two transactions, two rows. Off
                // `.ready` before the first await, a second hold finds no word.
                stage = .working(String(localized: "Confirm with Face ID"))
                if toAztec {
                    try await PrivateRootKey.unlock(reason: String(localized: "Send privately on Aztec"))
                    // Your co-signer reads every payment.
                    let every = allPays ?? [(recipient, units)]
                    try await AztecCoSign.approve(every.map {
                        String(localized: "Send \(PrivateMoney.figure($0.units, decimals: decimals, symbol: symbol)) on Aztec to \($0.to)")
                    }.joined(separator: "; "))
                    // The rows' clock starts at the tap, before a cold engine
                    // has said anything.
                    steps.begin(.move, plan: .send(.aztec))
                    stage = .working(String(localized: "Sending…"))
                    // Every ask is answered: the rest needs nobody, so the
                    // sheet goes and the shell's capsule says the rest.
                    if let onAway, steps.sendAway(from: .aztec, landed: PrivateSendSteps.Place.aztec.sent) {
                        Self.kept = self
                        onAway()
                    }
                    // One transaction, every payment in it.
                    let out: [String: Any]?
                    do {
                        if every.count > 1 {
                            let list = every.map { ["to": $0.to.lowercased(), "units": $0.units] }
                            guard let json = try? JSONSerialization.data(withJSONObject: list), let text = String(data: json, encoding: .utf8) else {
                                throw AztecGas.Failure(message: String(localized: "This move could not be written"))
                            }
                            out = try await AztecEngine.shared.call("sendPrivatelyMany", [symbol, text, AztecGas.unminted]) as? [String: Any]
                        } else {
                            out = try await AztecEngine.shared.call("sendPrivately", [symbol, recipient.lowercased(), units, AztecGas.unminted]) as? [String: Any]
                        }
                    } catch {
                        Task { @MainActor in
                            try? await Task.sleep(for: .seconds(Self.goneAfter + 5))
                            await Self.askUnseen()
                        }
                        throw error
                    }
                    let tx = out?["tx"] as? String ?? ""
                    Self.unseen[tx] = nil
                    Self.land(tx, symbol: symbol, pays: every)
                    AztecGas.spent(by: out)
                    // The engine says "done" itself; a send it handed back
                    // without the word is done all the same.
                    steps.finish(from: .aztec)
                    paidInTheOpen = (out?["paid"] as? String) == "own"
                    AztecPaid.record(every.map(\.to))
                    stage = .done(out?["tx"] as? String ?? "")
                } else if toEthereum {
                    steps.begin(.move, plan: .send(.ethereum), from: .aztec)
                    stage = .working(String(localized: "Sending…"))
                    // **OUT TO ETHEREUM GOES BEHIND ITS SHEET TOO (2026-11-27,
                    // user: "shouldn't this sheet close", amends the send-behind-its-sheet rule):**
                    // once Face ID and your co-signer answered, the proof and
                    // the send need nobody, as a send within Aztec.
                    let exit = try await ShieldBridge.exit(asset, units: units, to: recipient, usd: amountUSD, saidLinked: finishLinksYou) { [weak self] in
                        guard let self, let onAway = self.onAway,
                              steps.sendAway(from: .aztec, landed: String(localized: "On its way: claim it on Home in about an hour")) else { return }
                        Self.kept = self
                        onAway()
                    }
                    PrivatePaid.record(recipient)
                    // Out to Ethereum, its row at once too, naming
                    // what the recipient gets: the amount less Shield's 0.5%,
                    // never the gross.
                    if !exit.transaction.isEmpty, let context = SharedStore.live?.mainContext {
                        PrivateActivity.landAztec(hash: exit.transaction,
                                                  title: PrivateMoney.activityTitle(figure: PrivateMoney.figure(Self.afterShield(units), decimals: decimals, symbol: symbol),
                                                                                    to: AddressBook.shared.entry(for: recipient)?.name ?? AddressTail.short(recipient),
                                                                                    on: "Ethereum"),
                                                  context: context)
                    }
                    if Self.kept === self, steps.away != nil { steps.finishAway(); Self.kept = nil } else { steps.finish() }
                    stage = .done(exit.transaction)
                }
                await AztecAccountStore.shared.refresh()
            }
            if Self.kept === self { Self.kept = nil }
            DSHaptic.success()
        } catch {
            // The rows keep the failure on the step it reached,
            // in the sheet or behind it.
            // Your account's own failure is final only once Ethereum shows
            // nothing moved (`YourAccountChain`); any other says what the
            // step it reached allows (`MoveFailure`).
            let sure = error is YourAccountChain.Failure
            let raw = AztecEngine.words(error)
            let next = AztecEngine.next(error)
            if Self.kept === self, steps.away != nil { steps.failAway(raw, nothingMoved: sure, next: next) }
            else { steps.fail(raw, nothingMoved: sure, next: next) }
            let words = steps.shown(raw)
            failedForScore = (error as? ShieldBridge.Failure)?.forScore ?? false
            stage = .failed(words)
            if Self.kept === self { DSHaptic.failure() }
        }
    }

    /// The gas a move-in brings along, when it brings any: the
    /// AZTEC your account holds, or, holding too little, bought with a little
    /// of the token being moved.
    private func gasPlan(_ asset: ShieldBridge.Asset) async throws -> AztecGas.Plan? {
        guard bringsGas else { return nil }
        guard buysGas else { return try await AztecGas.plan(units: AztecGas.rideAlong) }
        guard let safe = YourAccountKey.address, let sale = gasSale else {
            throw AztecGas.Failure(message: String(localized: "Gas for Aztec could not be priced just now. Try again."))
        }
        // The sale is your account's own, even when your co-signer deposits:
        // it must hold that much itself.
        guard (Decimal(string: ownHeld[symbol] ?? "0") ?? 0) >= (Decimal(string: sale) ?? 0) else {
            throw AztecGas.Failure(message: String(localized: "Your account needs some \(symbol) for Aztec gas"))
        }
        let sell = YourAccountOp.Token(symbol: asset.symbol, decimals: asset.decimals, contract: asset.ethToken)
        return try await AztecGas.plan(selling: sell, units: sale, account: safe)
    }

    /// Claims what Aztec has carried (`AztecArrivals`: the Wallet's open and
    /// Holdings ask too, one pass at a time).
    func settle() async { await AztecArrivals.settle() }

    var waiting: Bool { AztecArrivals.waiting }
}

struct MoveAztecPrivateSentence<Head: View>: View {
    let move: AztecMove
    var inTray = false
    /// Leaves the sentence: back to Send's recipients (`pickRecipient`) or
    /// its networks (`switchOff`), as 0xBow's does.
    var leave: (MovePrivateLeave) -> Void = { _ in }
    @ViewBuilder let head: () -> Head

    private enum Blank { case token, recipient, amount }
    @State private var open: Blank?
    /// What stands against the Ethereum address it pays.
    @State private var check = MoveSendCheck()
    private var payee: String? {
        guard move.mode == .send, move.toEthereum, let to = move.recipient, !PrivateMove.isYours(to) else { return nil }
        return to
    }
    /// What this page has asked, for Back (`MoveStepTrail`).
    @State private var trail = MoveStepTrail<Blank>()
    /// $ | token on the amount (2026-11-27, user: "the amount also doesn't
    /// have the toggle"), USDC aside: a dollar is a dollar.
    @State private var inDollars = false
    @State private var dollars = ""
    /// The cost's list stands in the rows' place.
    @State private var typed = ""
    @State private var notAnAddress = false
    @State private var copied = false
    @State private var passport = false
    /// The Aztec account being named, and the name typed.
    @State private var saving: String?
    @State private var savingName = ""
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Done folds the page into Activity (`MoveDone`).
    @State private var folding = false

    var body: some View {
        // **A RECEIPT, AS EVERY VERB'S, IN AZTEC'S INK.**
        deck
        .moveSendCheck(payee, into: $check)
        // Send opens whole: its facts and deck clip in the short sheet.
        .onAppear { chrome.moveTall = true }
        .onChange(of: open) { _, now in if now != nil { chrome.moveTall = true } }
        .onChange(of: open, initial: true) { _, now in trail.opened(now) }
        // The deck opens on the keys once read: never an empty panel under a
        // sentence that asks how much (as Earn's).
        .onChange(of: live, initial: true) { _, on in
            if on, open == nil, move.amount.isEmpty, move.mode == .deposit || move.recipient != nil {
                withAnimation(DS.Motion.standard) { open = .amount }
            }
        }
        // A send kept behind its sheet is shown as it stands, running or
        // failed, never read over.
        .task(id: move.mode) {
            #if DEBUG || TESTS
            let fill = PhoneTests.take()
            if let to = fill?.to { move.recipient = to }
            #endif
            if AztecMove.kept !== move { await move.read() }
            // A route's part.
            if move.mode == .deposit, let part = RouteDesk.shared.take(.aztec, symbol: move.symbol) {
                move.amount = part
                open = nil
            }
            #if DEBUG || TESTS
            // Only onto the token it names: a page that lacks it stays empty.
            if let fill, let a = fill.amount, fill.token == nil || move.holdings.contains(where: { $0.symbol == fill.token }) {
                if let t = fill.token { move.pick(t) }
                move.amount = a
                open = nil
            }
            #endif
        }
        // Measured while you choose, so the send after Face ID goes straight
        // to its proof (2026-11-28, faster sends).
        .task(id: move.warmPlan) { await move.warm() }
        .task(id: move.claimRead) { await move.readClaim() }
        // The gas this send was waiting for is there.
        .onChange(of: AztecGas.coming) { _, coming in
            if !coming, move.stage == .gasComing { Task { await move.read() } }
        }
        .onAppear { if AztecMove.kept === move { PrivateSendSteps.shared.bringBack() } }
        // Another token types in its own unit first.
        .onChange(of: move.symbol) { _, _ in inDollars = false; dollars = "" }
        .onDisappear {
            // Put away by hand: behind its sheet from here, or as soon as
            // Face ID has answered.
            if moment != nil, case .working = move.stage, AztecMove.kept == nil {
                if PrivateSendSteps.shared.run?.at[.sent] == nil || move.viaKey == nil {
                    move.onAway = {}
                } else if PrivateSendSteps.shared.sendAway(from: .aztec, landed: String(localized: "Moved into Aztec")) {
                    AztecMove.kept = move
                }
                return
            }
            guard AztecMove.kept === move else { return }
            if case .working = move.stage {
                PrivateSendSteps.shared.sendAway(from: .aztec, landed: PrivateSendSteps.Place.aztec.sent)
            } else {
                // A failure seen is put away with its sheet.
                AztecMove.kept = nil
                PrivateSendSteps.shared.forget(.move)
            }
        }
        // What Aztec has carried is claimed while the sentence stands.
        .task {
            guard AztecProver.isAvailable, !DemoMode.isActive else { return }
            while !Task.isCancelled {
                if move.waiting { await move.settle() }
                try? await Task.sleep(for: .seconds(30))
            }
        }
        .alert("Save this Aztec account", isPresented: Binding(get: { saving != nil }, set: { if !$0 { saving = nil } })) {
            TextField("Name", text: $savingName)
            Button("Save") {
                if let address = saving, !savingName.trimmingCharacters(in: .whitespaces).isEmpty {
                    AddressBook.shared.setName(savingName, for: address, networks: ["aztec"])
                    DSHaptic.success()
                }
                saving = nil
            }
            Button("Cancel", role: .cancel) { saving = nil }
        } message: {
            Text(verbatim: saving.map { AddressTail.short($0) } ?? "")
        }
        // Back from Human Passport, Shield is asked again. While the page is
        // open the co-signer's score is read under it.
        .sheet(isPresented: $passport, onDismiss: { Task { await move.read() } }) {
            AztecBrowserView(url: HumanPassport.site, ethereum: true, throughTor: true,
                             above: move.coSigner.map { address in
                                 AnyView(PassportScoreBand(address: address, threshold: shieldThreshold) { passport = false })
                             })
                .presentationDragIndicator(.visible)
        }
    }

    private var live: Bool { move.stage == .ready }
    /// Nothing left to choose, so the page is a slip: a slip with a blank on
    /// it is not a record of a move.
    private var settled: Bool {
        (DemoMode.isActive || move.units != nil) && (move.mode == .deposit || move.toAztec || move.toEthereum)
    }
    private var failed: Bool { if case .failed = move.stage { true } else { false } }

    /// The Aztec accounts this send paid that the book has no name for.
    private var unsavedAztec: [String] {
        let paid = move.pays.map(\.recipient) + (move.recipient.map { [$0] } ?? [])
        var seen = Set<String>()
        return paid.filter { AztecAddressText.isAztec($0) && AddressBook.shared.entry(for: $0) == nil && seen.insert($0.lowercased()).inserted }
    }

    /// The facts, the cost a row of them.
    private var receipt: some View {
        // **THE TOKEN LEADS THE RECEIPT, AS SEND'S DOES:** Home's
        // row, what leaves and where from; the facts under it.
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            // The token and its amount are the receipt's lines.
            MoveCostRows(cost: live && move.amountOK ? move.cost : nil, lead: .network(move.mode == .deposit || move.toEthereum ? Self.ethereumMark : nil)) {
                let facts = facts
                MoveDeckFacts(facts: facts)
            }
        }
    }

    /// **THE FACTS UNDER THE SENTENCE:** what the rows said that
    /// is not a choice. Where it goes and comes from, its network, who signs,
    /// what Shield takes, and who carries it.
    private var facts: [MoveDeckFacts.Fact] {
        switch move.stage {
        case .ready: break
        default: return []
        }
        var out: [MoveDeckFacts.Fact] = []
        // **NOTHING THE SENTENCE SAYS:** it names the token,
        // the account and Aztec; the receipt says where the money comes from.
        if move.mode == .deposit {
            out.append(.init(name: String(localized: "From"), value: String(localized: "Your public account"), lead: .network(Self.ethereumMark)))
            if live, move.viaKey != nil {
                out.append(.init(name: String(localized: "Signs"), value: String(localized: "This iPhone"), lead: .symbol(DS.isPad ? "ipad" : "iphone")))
            } else if live, let asks = move.coSignerAsks {
                out.append(.init(name: String(localized: "Co-signer"),
                                 value: asks == 1 ? String(localized: "Signs once") : String(localized: "Signs \(asks) times"), lead: .symbol("key.fill")))
            }
        } else {
            // It reaches Aztec, or goes out to Ethereum: named by
            // the recipient once there is one.
            // Until then From's own line says both, and this row said it again.
            if reachKnown {
                out.append(.init(name: String(localized: "Reaches"), value: move.toEthereum ? "Ethereum" : "Aztec", ink: DS.aztecInk,
                                 lead: move.toEthereum ? .network(Self.ethereumMark) : .brand("Aztec")))
            }
            // **A FIRST PAYMENT IS SAID (2026-12-11).** It opens a handshake
            // tagged from the recipient's address, so it shows they were
            // paid, never by whom or how much (AztecPaid).
            if firstPayment {
                out.append(.init(name: String(localized: "A first payment hides who paid and how much"), lead: .none))
            }
            // Out to Ethereum: who signs in to Shield.
            if live, move.toEthereum {
                out.append(move.outFitsKey
                           ? .init(name: String(localized: "Signs"), value: String(localized: "This iPhone"), lead: .symbol(DS.isPad ? "ipad" : "iphone"))
                           : .init(name: String(localized: "Over $100 a day"), value: String(localized: "Your co-signer signs"), lead: .symbol("key.fill")))
            }
            // **FINISH IS YOURS, IN THE OPEN.** The portal's
            // withdraw is sent from your account, so a payout to someone else
            // links your public account to it on Ethereum. Said, as a fact.
            if live, move.finishLinksYou {
                out.append(.init(name: String(localized: "Claimed from your public account, so it's linked to you"), lead: .none))
            }
        }
        if live, move.mode == .deposit || reachKnown {
            let aztec = move.mode == .send && !move.toEthereum
            out.append(.init(name: String(localized: "Through"), value: aztec ? "Aztec" : "Shield", lead: .brand(aztec ? "Aztec" : "Shield")))
        }
        return out
    }

    private static var ethereumMark: String? { MoveSentence.networkMark(YourAccountOp.ethereum) }

    /// Someone is picked, so a send has one place it goes.
    private var reachKnown: Bool { move.toEthereum || move.toAztec || !move.pays.isEmpty }

    private var isDone: Bool { if case .done = move.stage { true } else { false } }

    private var leadsWithVerb: Bool {
        switch move.stage {
        // A failure keeps the sentence's own verb: "Send" drew twice (above
        // and inside), found by the Railgun session on the simulator.
        case .ready, .working, .failed: true
        default: false
        }
    }

    private var figure: String {
        // Several payments say their total.
        let line = Decimal(string: move.units ?? "0") ?? 0
        return PrivateMoney.figure(NSDecimalNumber(decimal: line + move.paysUnits).stringValue, decimals: move.decimals, symbol: move.symbol)
    }

    /// **ADD ANOTHER IN THE FOOT, BESIDE BACK (as Send's).**
    private var addAnotherWord: some View {
        MoveAddAnotherWord(hint: Text("Keeps this payment and starts the next")) {
            withAnimation(DS.Motion.standard) { move.addAnother(); open = .recipient }
            DSHaptic.selection()
        }
    }

    // MARK: - The sentence

    @ViewBuilder private var sentence: some View {
        switch move.stage {
        case .reading:
            MovePhrase(String(localized: "Reading Aztec…"), ink: DS.textSecondary)
        case .needsFunds(let address):
            MoveClause(glue: String(localized: "Fund")) {
                Button { copy(address) } label: { MoveWord(YourAccount.short(address), ink: DS.aztecInk) }
                    .buttonStyle(RowPress())
                    .accessibilityHint(Text("Copies the address"))
            }
            MovePhrase(String(localized: "Ethereum"), glue: String(localized: "on"))
            MovePhrase(String(localized: "first."))
        case .shieldNo(_, _, true):
            MovePhrase(String(localized: "Shield will not move money for this account."), ink: DS.textPrimary)
        case .nothingPrivate:
            MovePhrase(String(localized: "Nothing private to send on Aztec yet."), ink: DS.textSecondary)
        // **WHAT IS MISSING IS A ROW, NOT THE SENTENCE.** The
        // sentence keeps saying the move; an amber row under the rows says
        // what it waits on, and the button is the fix.
        case .shieldNo, .needsGas, .gasComing:
            head()
            if move.mode == .deposit {
                MovePhrase("Aztec.", glue: String(localized: "to"), ink: DS.aztecInk)
            } else {
                MovePhrase("Aztec.", glue: String(localized: "from"), ink: DS.aztecInk)
            }
        default:
            if !isDone { head() }
            if move.stage == .ready {
                if !move.amount.isEmpty { MoveClause { MoveWord(move.amount, ink: DS.aztecInk) } }
                MoveClause {
                    Button { toggle(.token) } label: {
                        MoveWord(move.symbol, ink: MoveSentence.settledInk)
                    }
                    .buttonStyle(RowPress())
                    .accessibilityLabel(Text("Token, \(move.symbol)"))
                    .accessibilityHint(Text("Picks the token"))
                }
            } else {
                MoveClause(glue: isDone ? String(localized: "Sent") : nil) {
                    MoveWord(figure, ink: DS.textPrimary)
                        .accessibilityLabel(Text("Amount, \(figure)"))
                }
            }
            if move.mode == .deposit {
                // "Your private balance", as on Ethereum: in Move
                // a balance is where money sits; "account" stays where it
                // has an address and apps (Your account, Receive).
                MoveWordsClause(glue: String(localized: "to"), words: "Aztec.",
                                ink: move.stage == .ready ? DS.aztecInk : DS.textPrimary,
                                action: { if move.stage == .ready { leave(.pickRecipient) } },
                                hint: Text("Picks the address"))
            } else {
                MoveWordsClause(glue: String(localized: "from"), words: "Aztec",
                                ink: move.stage == .ready ? DS.aztecInk : DS.textPrimary,
                                action: { if move.stage == .ready { leave(.switchOff) } },
                                hint: Text("Picks where it comes from"))
                MoveClause(glue: String(localized: "to")) { recipientWord }
            }
        }
    }

    @ViewBuilder private var recipientWord: some View {
        let live = move.stage == .ready
        Button { if live { toggle(.recipient) } } label: {
            Group {
                if !move.pays.isEmpty, move.recipient != nil {
                    // Several payments: how many.
                    MoveWord(String(localized: "\(move.pays.count + 1) people."), ink: MoveSentence.settledInk)
                } else if let to = move.recipient {
                    MoveWord(AddressTail.short(to) + ".", ink: MoveSentence.settledInk)
                } else {
                    MoveWord(String(localized: "address."), ink: open == .recipient ? DS.aztecInk : DS.textTertiary)
                }
            }
        }
        .buttonStyle(RowPress())
        .accessibilityLabel(Text(move.recipient.map { "To \($0)" } ?? String(localized: "Pick an address")))
    }

    // MARK: - The line

    @ViewBuilder private var line: some View {
        switch move.stage {
        case .ready, .working:
            if stepsRun != nil {
                // The steps stand in the foot; the sentence stands alone.
                EmptyView()
            } else if move.stage == .ready, !move.pays.isEmpty, move.recipient != nil, !move.toAztec {
                // Several payments are Aztec to Aztec only.
                Text("Several payments go to Aztec accounts only").dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            } else if move.stage == .ready, let problem = move.amountProblem {
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text(verbatim: problemLine(problem)).dsText(.body20).foregroundStyle(DS.attentionInk)
                        .fixedSize(horizontal: false, vertical: true)
                    // Where the score is named, its door.
                    if case .overDailyCap = problem { HumanPassportDoor { passport = true } }
                }
            } else if move.stage == .ready {
                // The amount in dollars and two choices (as
                // Railgun's); what it costs is the foot's.
                // What you have and Half · All are the amount's menu.
                EmptyView()
            } else {
                Text(verbatim: readyLine).dsText(.body20).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .needsFunds:
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                Text(verbatim: fundsLine).dsText(.body20).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                checkAgain
            }
        case .shieldNo(let score, let threshold, let sanctioned):
            // **THE WAY IN, AS STEPS.** Not "Shield needs 20 ·
            // Yours 0": what to do, in order, the act always the next one.
            if !sanctioned {
                AztecWayInRows(coSigner: move.coSigner, score: score, threshold: threshold, maxUSD: move.maxUSD)
            }
        case .needsGas:
            // The deck's facts, and the cost priced now, never a figure
            // written in (the review of 2026-11-27).
            MoveDeckFacts(facts: [
                .init(name: String(localized: "Gas"), value: String(localized: "Needed first"), ink: DS.attentionInk, lead: .status("exclamationmark.circle.fill", DS.attention)),
                .init(name: String(localized: "Cost"), value: move.prices["AZTEC"].map {
                    String(localized: "30 AZTEC, about \((30 * $0).formatted(.currency(code: "USD").precision(.fractionLength(2)))), plus Ethereum gas")
                } ?? String(localized: "30 AZTEC, plus Ethereum gas"), lead: .token("AZTEC")),
            ])
        case .gasComing:
            MoveDeckFacts(facts: [.init(name: String(localized: "Gas"), value: String(localized: "On its way"), lead: .token("AZTEC"))])
        case .failed(let words):
            // A failure the rows carry is said once, on its step.
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                if stepsRun == nil {
                    Text(verbatim: words).dsText(.body20).foregroundStyle(DS.attentionInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // Shield's score named, on the rows or here: its door.
                if move.failedForScore { HumanPassportDoor { passport = true } }
            }
        case .done:
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                PrivateFinishLines(headline: finishHeadline, note: finishNote)
                    .onAppear { chrome.rain(sources: ["Wallet"]) }
                // **SAVE WHO YOU PAID:** each Aztec account sent
                // to that has no name yet, one row each.
                ForEach(unsavedAztec, id: \.self) { address in
                    Button {
                        savingName = ""
                        saving = address
                    } label: {
                        HStack(spacing: DS.Space.s2) {
                            Text("Save \(AddressTail.short(address))").dsText(.heading20)
                                .foregroundStyle(DS.aztecInk)
                            Spacer(minLength: DS.Space.s2)
                        }
                        .frame(minHeight: DSFeed.headHeight)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                    .accessibilityHint(Text("Saves this Aztec account by a name you give"))
                }
            }
        default:
            EmptyView()
        }
    }

    /// A send to Aztec accounts with someone this phone has not paid before.
    private var firstPayment: Bool {
        guard move.mode == .send, !move.toEthereum else { return false }
        let to = (move.recipient.map { [$0] } ?? []) + move.pays.map(\.recipient)
        return !to.isEmpty && AztecPaid.anyFirst(to)
    }

    private var readyLine: String {
        if case .working(let words) = move.stage { return words }
        switch move.mode {
        case .deposit:
            let gas = move.bringsGas ? String(localized: "with 30 AZTEC of private gas") : nil
            // Who moves it, said once, when it is not your account:
            // Shield takes it from the wallet it scored.
            let who = move.viaCoSigner.map { String(localized: "From your co-signer (\(AddressTail.short($0)))") }
            // **NO PROMISED WAITS (2026-12-18, aztec-experience-spec item 9).**
            // "5 to 15 minutes" and "about 20 seconds" were said where about
            // 60 s was measured end to end: the row says when it lands instead.
            return [who, String(localized: "Through Shield"), String(localized: "0.5% fee"), gas]
                .compactMap { $0 }.joined(separator: " · ")
        case .send:
            if move.toEthereum {
                return [String(localized: "Through Shield"), String(localized: "0.5% fee"), String(localized: "then claim on Ethereum")]
                    .joined(separator: " · ")
            }
            // A first payment shows the recipient was paid (2026-12-11), so
            // only who sent it, what and how much are promised then.
            return firstPayment ? String(localized: "Who sent it, what and how much stay private")
                : String(localized: "Who, what and how much stay private")
        }
    }

    private func problemLine(_ problem: AztecMove.AmountProblem) -> String {
        switch problem {
        case .moreThanHeld(let have): String(localized: "You have \(have).")
        case .leavesNoGas(let most): String(localized: "Up to \(most): a little buys gas for Aztec.")
        case .overShieldCap(let cap): String(localized: "Shield moves up to $\(cap) at a time for your score.")
        case .overDailyCap(let cap): String(localized: "$\(cap) more today. Beyond that, a co-signer with Human Passport 20.")
        }
    }

    /// Gas is bought with what you move, so holding no AZTEC
    /// stops nobody here: only holding nothing Shield moves does.
    private var fundsLine: String {
        String(localized: "Shield moves USDC, ETH or WETH from your public Ethereum account.")
    }

    /// How long the send took, tap to block, so the next wait feels known.
    private var sentTotal: Int? {
        guard let run = PrivateSendSteps.shared.run, run.kind == .move, run.ok == true else { return nil }
        return run.total
    }

    /// The finish's first line: what went and where it is.
    private var finishHeadline: String {
        let what = [move.amount, move.symbol].filter { !$0.isEmpty }.joined(separator: " ")
        switch move.mode {
        case .deposit: return PrivateFinish.headline(what, to: .yours("Aztec"), onItsWay: true)
        case .send:
            // Pay many: each its own amount, so the count.
            if !move.pays.isEmpty {
                let count = move.pays.count + (move.recipient == nil ? 0 : 1)
                return String(localized: "Paid \(count) Aztec accounts, privately")
            }
            guard let to = move.recipient else { return String(localized: "Sent privately") }
            if move.toEthereum {
                return PrivateFinish.headline(what, to: PrivateMove.isYours(to) ? .yourPublic : .theirPublic(PrivateFinish.who(to)), onItsWay: true)
            }
            // **PROPOSED IS NOT FINAL (aztec-experience-spec item 9).** The
            // engine returns at `proposed`; its block is not checkpointed to
            // Ethereum yet, so the send is on its way, not gone.
            return PrivateFinish.headline(what, to: .theirPrivate(PrivateFinish.who(to)), onItsWay: true)
        }
    }

    /// Under it, grey: what is left, what was paid in the open, or how long it took.
    private var finishNote: String? {
        switch move.mode {
        case .deposit: String(localized: "Aztec carries it in minutes.")
        case .send:
            // Said as what happens and what you do (2026-11-27, user: "i don't
            // think that is clear"): ready in an hour, told, one tap on Home.
            move.toEthereum ? String(localized: "Claimable on Ethereum in about an hour. Tap Claim on Home.")
                : move.paidInTheOpen ? String(localized: "Its gas was paid by your public account, in the open.")
                : PrivateFinish.took(sentTotal)
        }
    }

    // MARK: - Choices

    private func toggle(_ blank: Blank) {
        guard live else { return }
        withAnimation(DS.Motion.standard) { open = open == blank ? nil : blank }
        DSHaptic.selection()
    }

    /// The tokens there are to move, each with how much.
    /// Move's one token list: your private account's tokens, on
    /// Aztec, as tiles.
    private var tokens: some View {
        MoveTokenGrid(places: [MoveTokenPlace(id: "aztec", choices: move.holdings.map { holding in
            let places = holding.symbol == "USDC" ? 6 : 18
            // Going in, the tokens are on Ethereum: said so.
            return MoveTokenChoice(id: holding.symbol, symbol: holding.symbol, network: move.mode == .deposit ? "Ethereum" : "Aztec",
                                   badge: move.mode == .deposit ? MoveSentence.networkMark(chainId: 1) : "brand-aztec",
                                   sub: PrivateMoney.figure(holding.units, decimals: places, symbol: ""),
                                   picked: holding.symbol == move.symbol) {
                withAnimation(DS.Motion.standard) { move.pick(holding.symbol); open = nil }
            }
        })])
    }

    /// An Aztec account (a private send) or an Ethereum address (out
    /// through Shield), typed or pasted.
    @ViewBuilder private var recipients: some View {
        // **YOUR ADDRESSES FIRST (user: "it doesn't suggest my
        // existing addresses" — "it should").** Your account on Ethereum
        // (an exit to yourself), then the address book as Send's To lists it,
        // filtered by what is typed; the field and Paste stay for anyone else.
        ForEach(suggestions, id: \.address) { s in
            Button { take(s.address) } label: {
                HStack(spacing: DS.Space.s3) {
                    WalletFace(address: s.address, size: DS.Face.list, circular: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: s.name).dsText(MoveSentence.choiceRung).foregroundStyle(DS.textPrimary)
                            .lineLimit(1).minimumScaleFactor(0.5)
                        Text(verbatim: s.line).dsText(.body20).foregroundStyle(DS.textSecondary).lineLimit(1)
                    }
                    Spacer(minLength: DS.Space.s2)
                }
                .frame(minHeight: MoveDeck.rowHeight)  // every Move row, 40pt
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
        }
        if notAnAddress {
            Text("That isn't an Aztec or Ethereum address").dsText(.body20).foregroundStyle(DS.attentionInk)
                .padding(.top, DS.Space.s2)
        }
        TextField(text: $typed, prompt: Text("0x…").foregroundStyle(DS.textTertiary)) { Text("Address") }
            .dsText(.body20)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .movePaste(typed.isEmpty, ink: DS.aztecInk) { take(UIPasteboard.general.string ?? "") }
            .moveFieldBar()
            .padding(.vertical, DS.Space.s1)
            .onSubmit { take(typed) }
    }

    private struct Suggestion { let name: String; let line: String; let address: String }

    /// Your account, then the book's Ethereum addresses.
    private var suggestions: [Suggestion] {
        let q = typed.trimmingCharacters(in: .whitespaces).lowercased()
        let typingAnAddress = AztecAddressText.isAztec(q) || PrivateMoney.isAddress(q)
        guard !typingAnAddress else { return [] }
        // **YOUR SAVED AZTEC ACCOUNTS FIRST**, by the name you gave.
        var out: [Suggestion] = AddressBook.shared.aztecAccounts
            .filter { q.isEmpty || $0.name.lowercased().contains(q) || $0.address.lowercased().hasPrefix(q) }
            .prefix(20)
            .map { Suggestion(name: $0.name, line: "Aztec · " + AddressTail.short($0.address), address: $0.address) }
        // Several payments go to Aztec accounts only: the rest
        // are Ethereum addresses, so none is offered.
        guard move.pays.isEmpty else { return out }
        let mine = YourAccountKey.address
        let yours = String(localized: "Your public account")
        if let mine, q.isEmpty || yours.lowercased().contains(q) || mine.lowercased().hasPrefix(q) {
            out.append(Suggestion(name: yours, line: String(localized: "Ethereum · \(AddressTail.short(mine))"), address: mine))
        }
        for e in AddressBook.shared.all where ENS.isHexAddress(e.address)
            && !(mine.map { WalletWatch.sameAddress($0, e.address) } ?? false)
            && (q.isEmpty || e.name.lowercased().contains(q) || e.address.lowercased().hasPrefix(q)) {
            // Every row names its place: an Ethereum Ana is a
            // send out, never mistaken for an Aztec one.
            out.append(Suggestion(name: e.name, line: "Ethereum · " + AddressTail.short(e.address), address: EIP55.checksum(e.address)))
            if out.count >= 20 { break }
        }
        return out
    }

    private func take(_ raw: String) {
        let address = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard AztecAddressText.isAztec(address) || PrivateMoney.isAddress(address) else {
            typed = address
            DSHaptic.failure()
            withAnimation(DS.Motion.standard) { notAnAddress = !address.isEmpty }
            return
        }
        notAnAddress = false
        withAnimation(DS.Motion.standard) { move.recipient = address; open = nil }
        DSHaptic.selection()
    }

    // MARK: - The foot

    private var ready: Bool {
        move.stage == .ready && move.amountOK && (move.mode == .deposit || move.toAztec || move.toEthereum)
            // Several payments are Aztec to Aztec only.
            && (move.pays.isEmpty || move.toAztec) && !DemoMode.isActive
    }

    /// This sentence's send, while it works, once it failed with its steps, and
    /// once it is done: the rows stand in the foot above the act.
    private var stepsRun: PrivateSendSteps.Run? {
        guard let run = PrivateSendSteps.shared.run, run.kind == .move else { return nil }
        switch move.stage {
        case .working: return run
        case .failed: return run.ok == false ? run : nil
        case .done: return run.ok == true ? run : nil
        default: return nil
        }
    }

    @Environment(\.moveBack) private var back
    @Environment(\.makesPrivate) private var makesPrivate

    /// Private once Aztec has carried this deposit and it is claimed here.
    private var moment: MakePrivateMoment? {
        guard makesPrivate, move.mode == .deposit else { return nil }
        let phase: MakePrivateMoment.Phase = switch move.stage {
        case .working: .working
        case .done(let hash):
            AztecAccountStore.shared.snapshot.shield?.first { $0.transaction.lowercased() == hash.lowercased() }?.claimed == true ? .inside : .sent
        default: .rest
        }
        // Shield shows the key on this phone, or your co-signer, never the
        // account that filled it.
        return MakePrivateMoment(place: .aztec, symbol: move.symbol, steps: steps, phase: phase,
                                 sender: move.viaKey ?? move.viaCoSigner)
    }

    /// **AZTEC'S DECK (as Earn's):** the steps on Home's
    /// panel, the list or Move's keys under them, the foot's word held to act.
    private var deck: some View {
        MoveReceiptDeck(title: makesPrivate ? MakePrivateChat.title : String(localized: "Send"), inTray: inTray, backDisabled: move.acting, paper: open == nil && ((live && settled) || move.acting || failed || isDone),
                        stamp: isDone ? String(localized: "Sent") : nil, back: {
            withAnimation(DS.Motion.standard) {
                if live, let step = trail.before(open) { open = step } else { open = nil; back?() }
            }
        }, lead: move.canAddAnother ? AnyView(addAnotherWord) : nil, folding: folding, moment: moment, lines: {
            // **THE LINES STAND WHILE IT GOES, AS PUBLIC SEND'S.**
            // A failure keeps them, still, as every deck's.
            if live || move.acting || failed || isDone {
                MoveReceiptSteps(steps: steps, disabled: move.acting || failed || isDone)
            }
        }, content: {
                Group {
                    if open == .amount, live {
                        // **BIG KEYS, AT THE SAME HEIGHT AS SEND'S**,
                        // Half and All their top row.
                        MoveDeckKeys {
                            let quick = AztecMove.Pick.allCases.compactMap { p in move.amount(for: p).map { (p, $0) } }
                            if !quick.isEmpty {
                                MoveQuickKeys(keys: quick.map { p, value in
                                    MoveQuickKeys.Key.share(p == .quarter ? 25 : p == .half ? 50 : 100, on: move.amount == value) { inDollars = false; move.amount = value; withAnimation(DS.Motion.standard) { open = nil } }
                                })
                            }
                            MoveKeypad(text: inDollars
                                           ? Binding(get: { dollars }, set: {
                                               dollars = $0
                                               move.amount = MoveDollars.units(fromUSD: $0, price: aztecPrice, places: min(move.decimals, 6))
                                           })
                                           : Binding(get: { move.amount }, set: { move.amount = $0 }),
                                       places: inDollars ? 2 : min(move.decimals, 6),
                                       keyHeight: MoveSentence.bigKeyHeight, big: true)
                        }
                    } else if open == .token, live {
                        MoveDeckScroll { tokens }
                    } else if open == .recipient, live {
                        MoveDeckScroll { recipients }
                    } else if live {
                        // **THE RECEIPT IS THE DECK'S:** nothing
                        // open, what it is and costs, as Send's Ready.
                        MoveDeckScroll {
                            VStack(alignment: .leading, spacing: 0) {
                                MoveSendWarnings(check: check) { take($0) }
                                receipt
                            }
                        }
                    } else {
                        // Reading, blocked, working, done: with no lines
                        // over it, the sentence says where it stands.
                        MoveDeckStatus(linesStand: move.acting || failed || isDone, sentence: { sentence }) {
                            if let run = stepsRun {
                                // Face ID came before a send's clock; a move-in signs inside it.
                                PrivateStepRows(run: run, confirmed: move.mode == .send ? String(localized: "Confirmed with Face ID") : nil)
                                    .transition(.opacity)
                            } else if move.stage == .reading, move.mode == .send, let since = move.readingSince {
                                PrivateWarmingRow(since: since).transition(.opacity)
                            }
                            if stepsRun == nil, !facts.isEmpty { receipt }
                            line
                        }
                    }
                }
        }, word: { footWord })
        .animation(DS.Motion.standard, value: open)
        // Ready, working, done and failed cross over as public Send's do:
        // set bare in the model, they cut (2026-12-08).
        .animation(DS.Motion.standard, value: move.acting)
        .animation(DS.Motion.standard, value: isDone)
        .animation(DS.Motion.standard, value: failed)
    }

    @Environment(\.horizontalSizeClass) private var sizeClass

    /// To (where it goes: back to Send's recipients for a move-in), Token,
    /// Amount; a send from Aztec asks To in its own list.
    /// Today's price of the token picked (the move reads them), for $ | token.
    private var aztecPrice: Double? { move.prices[move.symbol].flatMap { $0 > 0 ? $0 : nil } }

    private var steps: [MoveDeckStep] {
        var out: [MoveDeckStep] = []
        // **THE SENTENCE'S WORDS ARE THE LINES, AZTEC'S IN ITS INK.*
        // *
        if move.mode == .deposit {
            out.append(MoveDeckStep(id: "to", word: String(localized: "To"), answered: true,
                                    value: "Aztec", aztec: true, glyph: "diamond",
                                    note: MoveSentence.aztecInRule) { leave(.pickRecipient) })
        } else {
            out.append(MoveDeckStep(id: "from", word: String(localized: "From"), answered: true,
                                    value: "Aztec", aztec: true, glyph: "diamond",
                                    // Several payments stay on Aztec.
                                    note: move.pays.isEmpty ? MoveSentence.aztecSendRule : MoveSentence.aztecRule) { leave(.switchOff) })
            // The payments Add another kept, each with its ×.
            for pay in move.pays {
                out.append(MoveDeckStep(id: "pay-\(pay.id.uuidString)", word: String(localized: "To"), answered: true,
                                        value: "\(AddressBook.shared.name(for: pay.recipient) ?? AddressTail.short(pay.recipient)) · \(pay.amount) \(move.symbol)",
                                        remove: { withAnimation(DS.Motion.standard) { move.removePay(pay.id) } },
                                        face: pay.recipient) {})
            }
            // A saved account is called by its name.
            out.append(MoveDeckStep(id: "to", word: move.pays.isEmpty ? String(localized: "To") : String(localized: "And"),
                                    on: open == .recipient,
                                    answered: move.recipient != nil,
                                    // The name keeps the address's tail, to check by.
                                    value: move.recipient.map { to in
                                        AddressBook.shared.entry(for: to).map { "\($0.name) · \(AddressTail.short(to))" } ?? AddressTail.short(to)
                                    },
                                    // A chosen recipient wears its face, as Privacy
                                    // Pools' and Railgun's To do; never the "+".
                                    face: move.recipient) { toggle(.recipient) })
            // **NAME IT BEFORE IT GOES (from the Railgun session's
            // addresses-by-name work):** the sheet goes behind once Face ID answers, so the
            // done state's Save is seldom seen. An unsaved Aztec account on
            // the line has a Name line that saves it now.
            if let to = move.recipient, AztecAddressText.isAztec(to), AddressBook.shared.entry(for: to) == nil {
                out.append(MoveDeckStep(id: "name", word: String(localized: "Name"), value: String(localized: "Save"), glyph: "person.crop.circle.badge.plus") {
                    savingName = ""
                    saving = to
                })
            }
        }
        let place = move.mode == .deposit ? "Ethereum" : "Aztec"
        out.append(MoveDeckStep(id: "token", word: String(localized: "Token"), on: open == .token, answered: true,
                                value: "\(move.symbol) · \(place)",
                                mark: MoveRowMark(token: move.symbol, network: move.mode == .deposit ? MoveSentence.networkMark(chainId: 1) : nil),
                                aztec: move.mode == .send) { toggle(.token) })
        out.append(MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: open == .amount,
                                answered: !move.amount.isEmpty,
                                value: open == .amount && inDollars ? "$" + (dollars.isEmpty ? "0" : MoveSentence.grouped(dollars))
                                    : move.amount.isEmpty ? (open == .amount ? "0 \(move.symbol)" : nil) : "\(MoveSentence.grouped(move.amount)) \(move.symbol)",
                                accessory: aztecPrice == nil || MoveSentence.isDollar(symbol: move.symbol) ? nil
                                    : AnyView(MoveUnitFlip(symbol: move.symbol, dollars: inDollars, tokens: move.amount, price: aztecPrice) { on in
                                        withAnimation(DS.Motion.standard) {
                                            inDollars = on
                                            if on { dollars = MoveDollars.usd(from: move.amount, price: aztecPrice) }
                                        }
                                    }),
                                // Its own line, "$25.00 · you have $120.00", under the field.
                                fieldNote: move.amountLine.map { line in
                                    let over = (Decimal(string: move.units ?? "0") ?? 0) > (Decimal(string: move.available ?? "0") ?? 0)
                                    // Typed in dollars, the token it works out to.
                                    let worked = inDollars && !over && !move.amount.isEmpty
                                    return (text: worked ? "≈ \(move.amount) \(move.symbol)" : line, ink: over ? DS.attentionInk : DS.textSecondary)
                                }, warn: blocked != nil,
                                cover: MovePrivateCover.working(from: move.mode == .send, to: move.mode == .deposit || move.toAztec, stage: move.stageWords, done: move.isDone),
                                // Several payments say their total.
                                slip: move.pays.isEmpty ? .tokens(move.amount, move.symbol, price: aztecPrice) : .init(lead: figure)) { toggle(.amount) })
        return out
    }

    /// **THE FOOT SAYS WHY IT CAN'T ACT:** said where the act
    /// would be, amber, while the keys are down; typing, the field says it.
    private var blocked: String? {
        guard open != .amount, move.stage == .ready, let units = move.units.flatMap({ Decimal(string: $0) }), units > 0,
              units > (Decimal(string: move.available ?? "0") ?? 0) else { return nil }
        return String(localized: "More than you have")
    }

    /// **THE FOOT'S ONE WORD:** Hold to send in Aztec's
    /// ink; the stage while it works; what unblocks it; Done or Try again.
    @ViewBuilder private var footWord: some View {
        switch move.stage {
        case .needsFunds(let address):
            MoveFootWord(word: copied ? String(localized: "Copied") : String(localized: "Copy address"), ink: DS.aztecInk) { copy(address) }
        case .shieldNo(let score, let threshold, let sanctioned):
            // The act is the next step.
            if !sanctioned {
                switch AztecWayIn.next(coSigner: move.coSigner, score: score, threshold: threshold) {
                case .coSigner:
                    MoveFootWord(word: String(localized: "Add a co-signer"), ink: DS.aztecInk) {
                        DSHaptic.selection()
                        chrome.moveTray = false
                        chrome.openYourAccount(at: FeedScreen.SecurityAnchor.account.id)
                    }
                case .score, .send:
                    MoveFootWord(word: String(localized: "Raise your score"), ink: DS.aztecInk) { passport = true }
                }
            }
        case .needsGas:
            // It buys gas: money moves on a hold, as every other act (2026-12-08).
            MoveHoldWord(word: String(localized: "Hold to add gas"), ink: DS.aztecInk, enabled: !DemoMode.isActive) {
                Task {
                    move.stage = .working(String(localized: "Confirm with Face ID"))
                    // Gas is not the send: the sentence waits for it and
                    // then offers its hold (it said "Sent privately" here
                    // with nothing sent, 2026-12-15).
                    do { _ = try await AztecGas.topUp { _ in }; await move.read() }
                    catch { move.stage = .failed(AztecEngine.words(error)) }
                }
            }
        case .done:
            MoveFootWord(word: String(localized: "Done"), ink: DS.aztecInk) {
                MoveDone.fold(inTray: inTray, reduceMotion: reduceMotion, folding: $folding, chrome: chrome) { leave(.switchOff) }
            }
        case .failed:
            MoveFootWord(word: String(localized: "Try again"), ink: DS.aztecInk) { Task { await move.read() } }
        case .working:
            MoveFootWord(word: footVerb, ink: DS.textSecondary,
                         glyph: footVerb == String(localized: "Confirm with Face ID") ? "faceid" : nil)
        case .gasComing:
            MoveFootWord(word: String(localized: "Ready in a few minutes"), ink: DS.textSecondary)
        case .reading, .nothingPrivate:
            EmptyView()
        case _ where blocked != nil:
            MoveFootWord(word: blocked ?? "", ink: DS.attentionInk)
        case .ready where move.units == nil:
            // **THE FOOT NAMES WHAT IS MISSING, as public Send's
            // does:** never a grey Hold to send that says nothing. The demo
            // too, as Privacy Pools' page does: "Not in the demo" is the
            // hold's answer, so it waits until there is an amount to hold on.
            MoveFootWord(word: String(localized: "Choose an amount"), asks: true) { toggle(.amount) }
        case .ready where !DemoMode.isActive && move.mode != .deposit && !move.toAztec && !move.toEthereum:
            MoveFootWord(word: String(localized: "Choose an address"), asks: true) { toggle(.recipient) }
        default:
            MoveHoldWord(word: DemoMode.isActive ? String(localized: "Not in the demo")
                            : moment == nil ? check.holdWord : MakePrivateMoment.holdWord,
                         ink: check.holdInk(DS.aztecInk), enabled: ready && check.covers(payee), hides: moment != nil) {
                open = nil
                move.onAway = inTray ? { chrome.moveTray = false } : nil
                // Making money private stays to its end, which is worth seeing.
                if moment != nil { move.onAway = nil }
                Task { await move.run() }
            }
            // A warning that lands mid-hold starts the hold again.
            .id(check.holdID)
        }
    }

    private var checkAgain: some View {
        Button {
            Task { await move.read() }
            DSHaptic.selection()
        } label: {
            Text("Check again").dsText(.heading24).foregroundStyle(DS.textPrimary)
                .lineLimit(1).fixedSize().frame(minHeight: 48)
        }
        .buttonStyle(RowPress())
    }

    /// Shield's score for the deposit, as Shield said it (20 today).
    private var shieldThreshold: Int {
        if case .shieldNo(_, let threshold, _) = move.stage { return threshold }
        return 20
    }

    private var footVerb: String {
        if case .working(let words) = move.stage { return words }
        return String(localized: "Send")
    }

    private func copy(_ address: String) {
        DSPasteboard.copy(address)
        DSHaptic.tap()
        withAnimation(DS.Motion.standard) { copied = true }
    }
}

enum AztecAddressText {
    /// An Aztec account's address: `0x` and 64 hex characters.
    static func isAztec(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespaces).lowercased()
        return t.hasPrefix("0x") && t.count == 66 && t.dropFirst(2).allSatisfy(\.isHexDigit)
    }
}
