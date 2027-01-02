import SwiftUI
import SwiftData
import CryptoKit
import LocalAuthentication

/// **YOUR PRIVATE BALANCE ON ETHEREUM, FOR EVERY OTHER TOKEN.** The sentence Move draws when the token is neither ETH nor USDC:
/// Railgun holds it, and the person never chose that.
///
/// - **In** (`.deposit`): picked as "Your private balance · Ethereum" with a
///   token on Ethereum already in the sentence. "Send 12 DAI to your private
///   balance on Ethereum." Your account approves and shields in one Face ID
///   operation (`RailgunPocket.shield`). The amount is typed;
///   it moves in at $10 worth or more, and a token Casberi
///   cannot price is not offered.
/// - **Out** (`.takeBack`): picked from a Railgun row (Send's token list,
///   Holdings). "Send 400 DAI from your private balance to your account."
///   your account sends it. To someone else ("…to ...e07a.") a Railgun
///   broadcaster sends it, paid inside Railgun in a token it takes, so no
///   account of yours is on the transaction. A wallet
///   holding none of those tokens is offered a little ETH for fees first.
///
/// The foot says what Railgun takes, read from its proxy (item 6), and
/// "Powered by Railgun".
@MainActor
@Observable
final class RailgunMove {
    enum Mode: Equatable { case deposit, takeBack, swap }

    /// What a private swap buys: a token Railgun holds on
    /// Ethereum, never ETH or USDC, which are Privacy Pools'.
    struct Buy: Equatable, Identifiable {
        let contract: String
        let symbol: String
        let decimals: Int
        var id: String { contract.lowercased() }
    }

    static let buyable: [Buy] = FreshTx.railgunSwapBuys.map { Buy(contract: $0.contract, symbol: $0.symbol, decimals: $0.decimals) }

    /// What opened the sentence: a token, and which way.
    struct Opening: Equatable {
        var contract: String?
        var takeBack: Bool
        /// Out to someone else; nil is your account.
        var recipient: String? = nil
        /// A swap inside your private balance.
        var swap = false
    }

    enum Stage: Equatable {
        case reading
        /// Under the $10 minimum to move in, or nothing private to take back.
        case nothing
        /// A send to someone else, asking a broadcaster what it costs.
        case quoting
        /// A send to someone else with nothing to pay a broadcaster in.
        case needsFees
        case ready
        case working(String)
        case done(String)
        case failed(String)
    }

    /// What moves: a token and the typed amount of it.
    struct Option: Equatable {
        let contract: String
        let symbol: String
        let decimals: Int
        /// Base units, decimal.
        let units: String
    }

    /// A token that can move, and how much of it there is.
    struct Holding: Equatable, Identifiable {
        let contract: String
        let symbol: String
        let decimals: Int
        /// Base units, decimal.
        let units: String
        let price: Double?
        var id: String { contract.lowercased() }
    }

    /// **ANY AMOUNT (user: "it should let me enter in a custom
    /// amount").** What stands in a typed amount's way is said, never a list
    /// of allowed amounts.
    enum AmountProblem: Equatable {
        case moreThanHeld(String)
        /// Moving in under $10 worth.
        case underMinimum
    }

    var mode: Mode = .deposit
    var stage: Stage = .reading
    /// The token asked for when the sentence opened.
    var wanted: String?
    private(set) var holdings: [Holding] = []
    /// The token picked, by contract.
    private(set) var token: String?
    /// The amount, typed.
    var amount = ""
    private(set) var feeBps: Int?
    /// Out to someone else; nil, or your own account's
    /// address, is taking it back.
    var recipient: String?

    /// **THE SEND BEHIND ITS SHEET (as Aztec's).** A send to
    /// someone asks for Face ID, then needs nobody while it is proved and
    /// handed to a broadcaster. So the sheet closes at that point and the
    /// move is kept here: the shell's capsule draws its steps, a toast says
    /// it landed, and Move opened on it again shows this same sentence.
    /// Moving in and taking back are signed by your account after, and stay.
    static var kept: RailgunMove?
    #if DEBUG
    /// `-railgunExitSample YES` (DEBUG, demo only): a shield of 25 of the
    /// picked token three hours ago, so the take-back's exit-match line shows
    /// (`ExitMatch`). The demo sends nothing (`run()`).
    static var exitSample: Bool { DemoMode.isActive && UserDefaults.standard.bool(forKey: "railgunExitSample") }
    static var sampleShields: [ExitMatch.Deposit] {
        exitSample ? [ExitMatch.Deposit(amount: 25, at: .now.addingTimeInterval(-3 * 3600))] : []
    }
    #else
    static var exitSample: Bool { false }
    static var sampleShields: [ExitMatch.Deposit] { [] }
    #endif
    /// **THE KEPT SEND IS ITS OWN RECIPIENT'S.** A send
    /// kept behind its sheet, running or failed, is the sentence Move opens
    /// on only for the recipient it was written to: one picked for someone
    /// else came back as the old send, To and all. nil asks for none (the
    /// capsule's own door passes the kept recipient).
    static func kept(for recipient: String?) -> RailgunMove? {
        guard let kept else { return nil }
        guard let recipient else { return kept }
        let wanted = recipient.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        // A send paying several is any of theirs.
        let paid = (kept.recipient.map { [$0] } ?? []) + kept.pays.map(\.recipient)
        return paid.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == wanted } ? kept : nil
    }
    /// Closes the sheet; nil where the sentence is a page, which stays.
    var onAway: (() -> Void)?
    /// Another send is still proving behind its sheet: the engine proves
    /// one at a time, and its words name no send.
    private var anotherIsGoing: Bool {
        guard let other = Self.kept, other !== self, case .working = other.stage else { return false }
        return true
    }
    /// What the toast says when a send behind its sheet lands.
    static var landedWords: String { String(localized: "Sent privately") }
    /// This move's: a swap lands as one; an unshield to a public
    /// address lands as sent to it, never "privately".
    private var landed: String {
        if mode == .swap { return String(localized: "Swapped privately") }
        if !toPrivate, toSomeoneElse, let recipient { return String(localized: "Sent to \(AddressBook.shared.name(for: recipient) ?? AddressTail.short(recipient))") }
        return Self.landedWords
    }

    /// **SAID BY WHAT HAPPENED.** A 0zk send stays inside
    /// Railgun: sent privately. An unshield to a public address puts the
    /// amount and the recipient on Ethereum in the open (only the sender is
    /// hidden): sent to its tail. To your own account: back in it.
    var sentWords: String {
        if toPrivate { return String(localized: "Sent privately.") }
        if toSomeoneElse, let recipient { return String(localized: "Sent to \(AddressBook.shared.name(for: recipient) ?? AddressTail.short(recipient)).") }
        return String(localized: "Back in your account.")
    }
    /// The broadcaster's terms for the picked amount.
    private(set) var quote: RailgunEngineWire.Quote?
    /// A private swap's: what it buys, and its plan once priced.
    var buy: Buy?
    private(set) var swapPlan: RailgunPocket.SwapPlan?
    /// The plan it was signed on, which the slip keeps to the end.
    private var sentPlan: RailgunPocket.SwapPlan?
    /// The demo's swap: what comes back, priced off its own numbers.
    private(set) var demoBack: String?
    /// What For offers: every listed token but the one sold.
    var buyChoices: [Buy] { Self.buyable.filter { $0.contract.lowercased() != token?.lowercased() } }
    /// "about 0.0063 WBTC": what comes back into your private balance.
    var getsWords: String? {
        guard let buy else { return nil }
        if let demoBack { return "≈ \(demoBack) \(buy.symbol)" }
        guard let plan = swapPlan ?? sentPlan else { return nil }
        return "≈ \(RailgunHoldings.figure(plan.buyBack, decimals: buy.decimals)) \(buy.symbol)"
    }
    /// The fee token's symbol and decimals, for the line.
    private var feeToken: (symbol: String, decimals: Int)?
    /// No broadcaster can carry it (none answered, or nothing to pay one
    /// in), and your private ETH pays a fresh sender's gas.
    private(set) var viaFresh = false

    /// The token you hold on Ethereum worth the most, when none reaches the
    /// $10 floor: the sentence names it.
    struct Short: Equatable { let symbol: String; let usd: Double }
    private(set) var underFloor: Short?
    /// Gas now (wei) and ETH's price, for the cost line.
    private var gasPriceWei: Decimal?
    private var ethUSD: Double?

    /// A send to someone else: a broadcaster sends it, never your account.
    var toSomeoneElse: Bool {
        guard mode == .takeBack else { return false }
        if toPrivate { return true }
        guard let recipient, PrivateMoney.isAddress(recipient) else { return false }
        return recipient.lowercased() != YourAccountKey.address?.lowercased()
    }

    /// To someone's private balance on Railgun: the send stays
    /// inside Railgun, a broadcaster (or a fresh sender) carrying it.
    var toPrivate: Bool { mode == .takeBack && (recipient.map(RailgunSwap.isPrivateAddress) == true || !pays.isEmpty) }

    /// **PAY SEVERAL PEOPLE IN ONE SEND (2026-12-11, as Aztec's).**
    /// The payments Add another kept, in the order kept; the line being
    /// written is `recipient` and `amount`. One token for all, each its own
    /// amount, one proof: Railgun's circuit carries five outputs, so three
    /// people at most (`RailgunPocket.maxAlso`).
    struct Pay: Identifiable, Equatable {
        let id = UUID()
        let recipient: String
        /// As typed, in the token.
        let amount: String
        /// Base units, decimal.
        let units: String
    }
    private(set) var pays: [Pay] = []

    /// The kept payments' total, in base units.
    var paysUnits: Decimal { pays.reduce(Decimal(0)) { $0 + (Decimal(string: $1.units) ?? 0) } }

    /// Add another keeps the line and starts the next: a 0zk on the line,
    /// an amount that fits, room for one more.
    var canAddAnother: Bool {
        toPrivate && recipient != nil && stage == .ready && amountOK && pays.count < RailgunPocket.maxAlso
    }
    func addAnother() {
        guard canAddAnother, let recipient, let units else { return }
        pays.append(Pay(recipient: recipient, amount: amount, units: units))
        self.recipient = nil
        amount = ""
        amountChanged()
    }
    func removePay(_ id: UUID) {
        pays.removeAll { $0.id == id }
        amountChanged()
    }
    /// The next line's 0zk, typed or picked in the sheet.
    func setNext(_ address: String) {
        recipient = address.trimmingCharacters(in: .whitespacesAndNewlines)
        amountChanged()
    }
    /// The finish was ETH for fees moving in, not this send.
    private(set) var feesAdded = false
    /// A note only the receiver can read.
    var note = ""
    private(set) var transferPlan: RailgunPocket.TransferPlan?

    /// **NO FLOOR MOVING IN (2026-11-27, user: "we should remove the
    /// railgun minimum"):** the $10 was Privacy Pools' minimum copied over;
    /// Railgun has none of its own. Kept as a figure, zero, so the
    /// checks that read it stand.
    static var floorUSD: Double { 0 }

    var holding: Holding? { holdings.first { $0.contract.lowercased() == token?.lowercased() } }

    /// What was typed, in the token's base units: a comma is a decimal
    /// point, and a trailing point (mid-typing) is ignored.
    var units: String? {
        guard let holding else { return nil }
        var typed = amount.replacingOccurrences(of: ",", with: ".")
        if typed.hasSuffix(".") { typed.removeLast() }
        return PrivateMoney.baseUnits(typed, decimals: holding.decimals)
    }

    /// The token and the typed amount, once there is more than nothing.
    var picked: Option? {
        guard let h = holding, let units, let want = Decimal(string: units), want > 0 else { return nil }
        return Option(contract: h.contract, symbol: h.symbol, decimals: h.decimals, units: units)
    }

    var amountProblem: AmountProblem? {
        guard let h = holding, let units, let want = Decimal(string: units), want > 0 else { return nil }
        if let have = Decimal(string: h.units), want + paysUnits > have {
            return .moreThanHeld(RailgunHoldings.figure(h.units, decimals: h.decimals) + " " + h.symbol)
        }
        if mode == .deposit, !RailgunRouting.meetsFloor(units: units, decimals: h.decimals, price: h.price, floorUSD: Self.floorUSD) {
            return .underMinimum
        }
        return nil
    }

    var amountOK: Bool { picked != nil && amountProblem == nil }

    /// Moving in, the picked token is worth less than the floor all told:
    /// what it is worth, to say so (2026-11-27).
    var pickedUnder: Double? {
        guard mode == .deposit, let h = holding, let price = h.price,
              !RailgunRouting.meetsFloor(units: h.units, decimals: h.decimals, price: price, floorUSD: Self.floorUSD) else { return nil }
        return YourAccountOp.dollars(h.units, decimals: h.decimals, price: price)
    }

    /// Picks the token; the typed amount stays.
    func pick(_ h: Holding) {
        token = h.contract
        amountChanged()
    }

    private var quoteTask: Task<Void, Never>?

    /// A new amount or token: any quote is for the old one. A send to
    /// someone else asks a broadcaster again once typing pauses.
    func amountChanged() {
        quoteTask?.cancel()
        quote = nil
        swapPlan = nil
        sentPlan = nil
        transferPlan = nil
        demoBack = nil
        switch stage {
        case .quoting, .needsFees, .failed: stage = .ready
        case .ready: break
        default: return
        }
        // A swap is priced once what it buys is picked, as a send to
        // someone else is once typing pauses.
        guard toSomeoneElse || (mode == .swap && buy != nil), amountOK else { return }
        stage = .quoting
        quoteTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            await self?.requote()
        }
    }

    var acting: Bool { if case .working = stage { true } else { false } }
    /// The words of a move under way, for its amount's bars (`MovePrivateCover`).
    var stageWords: String? { if case .working(let words) = stage { words } else { nil } }
    var isDone: Bool { if case .done = stage { true } else { false } }

    /// Reads what can move: your account's tokens on Ethereum (in) or your
    /// Railgun wallet's spendable tokens (back), and Railgun's fee.
    func read() async {
        if Self.kept === self { Self.kept = nil }
        stage = .reading
        quoteTask?.cancel()
        quote = nil
        // The demo reads nothing: 0.05 gwei and $3,000 an ETH.
        let demo = DemoMode.isActive
        let signature = mode == .deposit ? "shieldFee()" : "unshieldFee()"
        async let fee = Self.readFee(signature)
        async let gas: Decimal? = demo ? Decimal(50_000_000) : RailgunPocket.gasPriceWei()
        async let eth: Double? = demo ? 3_000 : Self.ethPrice()
        // What the account holds (a move in) or the private prices (out or
        // a swap), beside the fee, gas and ETH's price: neither needs them.
        let holder = YourAccountKey.address
        async let heldRead = mode == .deposit && !demo && holder != nil
            ? YourAccountTokens.held(holder ?? "", on: YourAccountOp.ethereum) : []
        async let pricesRead: Void = mode == .deposit ? () : RailgunHoldings.shared.readPrices()
        feeBps = await fee
        gasPriceWei = await gas
        ethUSD = await eth
        underFloor = nil
        var found: [Holding] = []
        var under: [Holding] = []
        switch mode {
        case .deposit where DemoMode.isActive:
            // The demo's account holds only ETH and USDC on Ethereum; its
            // sentence shows DAI moving in, at $1, and sends nothing.
            // `-railgunDemoUnder YES` holds $7.52 of it, under the floor.
            let under = UserDefaults.standard.bool(forKey: "railgunDemoUnder")
            if under {
                underFloor = Short(symbol: "DAI", usd: 7.52)
            } else {
                found = [Holding(contract: RailgunHoldings.demo[0].contract, symbol: "DAI", decimals: 18,
                                 units: "120000000000000000000", price: 1)]
            }
        case .deposit:
            guard holder != nil else {
                stage = .nothing; return
            }
            let net = YourAccountOp.ethereum
            // Every token Railgun takes, ETH and USDC too (2026-11-27, user:
            // "user should be able to have the choice"). ETH keeps back the
            // gas its own shield spends.
            for h in await heldRead {
                let native = h.token.contract == nil && h.token.symbol.uppercased() == "ETH"
                guard let contract = native ? RailgunRouting.eth : h.token.contract,
                      RailgunRouting.goesToRailgun(symbol: h.token.symbol, contract: native ? nil : contract, chainId: net.chainId),
                      let price = h.price, price > 0 else {
                    privateLog("moveRailgun| in | skipped %@ | %@", h.token.symbol, h.price == nil ? "no price" : "not taken")
                    continue
                }
                var units = h.units
                if native, let held = Decimal(string: h.units) {
                    let gas = (gasPriceWei ?? Decimal(2_000_000_000)) * Decimal(400_000) * 2
                    let left = held - gas
                    units = left > 0 ? PrivateMoney.plain(left) : "0"
                }
                // **UNDER THE FLOOR IS LISTED, AND SAYS WHY (2026-11-27,
                // user: "they should be able to pick the token from the list
                // and then get an error").** Listed after those that can go.
                let usd = YourAccountOp.dollars(units, decimals: h.token.decimals, price: price)
                if !RailgunRouting.meetsFloor(units: units, decimals: h.token.decimals, price: price, floorUSD: Self.floorUSD) {
                    if usd >= 0.01, usd > (underFloor?.usd ?? 0) { underFloor = Short(symbol: h.token.symbol, usd: usd) }
                    guard usd >= 0.01 else { continue }
                    under.append(Holding(contract: contract, symbol: h.token.symbol, decimals: h.token.decimals,
                                         units: units, price: price))
                    continue
                }
                found.append(Holding(contract: contract, symbol: h.token.symbol, decimals: h.token.decimals,
                                     units: units, price: price))
            }
            found += under
        case .takeBack, .swap:
            let store = RailgunHoldings.shared
            // Prices for the dollars and the cost, never a sync,
            // read beside the fee above.
            await pricesRead
            found = store.spendableShown.map {
                Holding(contract: $0.contract, symbol: $0.symbol, decimals: $0.decimals,
                        units: $0.spendable, price: store.price($0))
            }
        }
        holdings = found
        let keep = found.first { $0.contract.lowercased() == token?.lowercased() }
            ?? found.first { $0.contract.lowercased() == wanted?.lowercased() }
            ?? found.first
        token = keep?.contract
        if DemoMode.isActive, amount.isEmpty { amount = "25" }
        // The demo's swap, and a rehearsed one, buys WBTC, so its sentence
        // reads whole.
        if DemoMode.isActive || followRehearsed, mode == .swap, buy == nil { buy = Self.buyable.first { $0.symbol == "WBTC" } }
        stage = keep == nil ? .nothing : .ready
        amountChanged()
        #if DEBUG
        if DemoMode.isActive, UserDefaults.standard.string(forKey: "railgunStepsPreview") != nil {
            Task { await previewSteps() }
        }
        #endif
    }

    /// Asks a broadcaster what sending the picked amount costs. The demo
    /// asks nothing: its fee is 0.14 USDC.
    func requote() async {
        if mode == .swap { await requoteSwap(); return }
        if toPrivate { await requoteTransfer(); return }
        guard let picked, let to = recipient, toSomeoneElse else { return }
        quote = nil
        viaFresh = false
        stage = .quoting
        if DemoMode.isActive {
            // `-railgunDemoFresh YES` shows the fresh sender's line.
            viaFresh = UserDefaults.standard.bool(forKey: "railgunDemoFresh")
            stage = .ready
            return
        }
        do {
            let q = try await RailgunPocket.quote(token: picked.contract, amount: picked.units, to: to)
            guard self.picked == picked else { return }
            // The fee is named or the send is not offered: the
            // holdings reading, else the token's own record.
            if let held = RailgunHoldings.shared.shown.first(where: { $0.id == q.feeToken.lowercased() }) {
                feeToken = (held.symbol, held.decimals)
            } else if let listed = await YourAccountTokens.lookUp(q.feeToken, on: YourAccountOp.ethereum) {
                feeToken = (listed.token.symbol, listed.token.decimals)
            } else {
                feeToken = nil
            }
            // Its price, for the cost in dollars; WETH
            // reads ETH's.
            feePriceUSD = nil
            if let symbol = feeToken?.symbol.lowercased(), symbol != "weth" {
                let prices = await MainnetPrices.prices(for: [symbol])
                feePriceUSD = prices[symbol] ?? prices[symbol.uppercased()]
            }
            guard self.picked == picked else { return }
            quote = q
            stage = feeToken == nil ? .failed(String(localized: "Railgun did not answer. Nothing was sent.")) : .ready
        } catch let failure as RailgunPocket.Failure where [.noFeeToken, .feeTokenPending, .noBroadcaster].contains(failure) {
            // A fresh sender carries it when your private ETH pays its gas.
            let covered = await RailgunPocket.privateGasCovers()
            guard self.picked == picked else { return }
            if covered {
                viaFresh = true
                stage = .ready
            } else {
                stage = failure == .noFeeToken ? .needsFees : .failed(Self.words(failure))
            }
        } catch {
            guard self.picked == picked else { return }
            stage = .failed(Self.words(error))
        }
    }

    /// Prices the swap: the route for what reaches the adapter,
    /// what comes back after Railgun's two fees, and who carries it. The
    /// demo prices it off its own numbers and sends nothing.
    private func requoteSwap() async {
        guard let picked, let buy else { return }
        swapPlan = nil
        sentPlan = nil
        demoBack = nil
        viaFresh = false
        stage = .quoting
        #if DEBUG
        // `-railgunFirstSyncPreview <percent>`: the first sync's
        // row in the demo, held there; nothing syncs.
        if DemoMode.isActive, let shown = UserDefaults.standard.string(forKey: "railgunFirstSyncPreview") {
            RailgunSync.shared.since = .now.addingTimeInterval(-95)
            RailgunSync.shared.firstTime = true
            RailgunSync.shared.heard("progress utxo Scanning \(Int(shown) ?? 40)%")
            return
        }
        #endif
        if DemoMode.isActive {
            // The demo's own prices (2026-11-18's), less Railgun's two fees.
            let prices: [String: Double] = ["DAI": 1, "USDT": 1, "WBTC": 63_300, "WETH": 1_768, "LINK": 14.5, "UNI": 7.2, "AAVE": 160]
            if let sell = prices[picked.symbol], let get = prices[buy.symbol],
               let sold = Double(picked.units).map({ $0 / pow(10, Double(picked.decimals)) }) {
                demoBack = (sold * sell / get * 0.995).formatted(.number.precision(.significantDigits(1...4)))
            }
            stage = .ready
            return
        }
        do {
            let plan = try await RailgunPocket.quoteSwap(
                sell: YourAccountOp.Token(symbol: picked.symbol, decimals: picked.decimals, contract: picked.contract),
                buy: YourAccountOp.Token(symbol: buy.symbol, decimals: buy.decimals, contract: buy.contract),
                amount: picked.units)
            guard self.picked == picked, self.buy == buy else { return }
            if let b = plan.broadcast {
                if let held = RailgunHoldings.shared.shown.first(where: { $0.id == b.feeToken.lowercased() }) {
                    feeToken = (held.symbol, held.decimals)
                } else if let listed = await YourAccountTokens.lookUp(b.feeToken, on: YourAccountOp.ethereum) {
                    feeToken = (listed.token.symbol, listed.token.decimals)
                } else {
                    feeToken = nil
                }
                feePriceUSD = nil
                if let symbol = feeToken?.symbol.lowercased(), symbol != "weth" {
                    let prices = await MainnetPrices.prices(for: [symbol])
                    feePriceUSD = prices[symbol] ?? prices[symbol.uppercased()]
                }
            }
            viaFresh = plan.broadcast == nil
            sentPlan = nil
            swapPlan = plan
            stage = !viaFresh && feeToken == nil ? .failed(String(localized: "Railgun did not answer. Nothing was sent.")) : .ready
        } catch {
            guard self.picked == picked, self.buy == buy else { return }
            stage = .failed(Self.words(error))
        }
    }

    /// Prices a send to a private address. The demo asks
    /// nothing: its fee is 0.14 USDC.
    private func requoteTransfer() async {
        guard let picked, let to = recipient else { return }
        transferPlan = nil
        viaFresh = false
        stage = .quoting
        if DemoMode.isActive { stage = .ready; return }
        do {
            let kept = pays
            let plan = try await RailgunPocket.quoteTransfer(token: picked.contract, amount: picked.units, to: to, memo: note,
                                                             also: kept.map { (to: $0.recipient, amount: $0.units) })
            guard self.picked == picked, recipient == to, pays == kept else { return }
            if let b = plan.broadcast {
                if let held = RailgunHoldings.shared.shown.first(where: { $0.id == b.feeToken.lowercased() }) {
                    feeToken = (held.symbol, held.decimals)
                } else if let listed = await YourAccountTokens.lookUp(b.feeToken, on: YourAccountOp.ethereum) {
                    feeToken = (listed.token.symbol, listed.token.decimals)
                } else {
                    feeToken = nil
                }
                feePriceUSD = nil
                if let symbol = feeToken?.symbol.lowercased(), symbol != "weth" {
                    let prices = await MainnetPrices.prices(for: [symbol])
                    feePriceUSD = prices[symbol] ?? prices[symbol.uppercased()]
                }
            }
            viaFresh = plan.broadcast == nil
            transferPlan = plan
            stage = !viaFresh && feeToken == nil ? .failed(String(localized: "Railgun did not answer. Nothing was sent.")) : .ready
        } catch {
            guard self.picked == picked, recipient == to else { return }
            stage = .failed(Self.words(error))
        }
    }

    // MARK: - In dollars

    static func ethPrice() async -> Double? {
        let prices = await MainnetPrices.prices(for: ["eth"])
        return prices["eth"] ?? prices["ETH"]
    }

    /// "$10": the floor, as the sentence says it.
    static var floorText: String {
        floorUSD.formatted(.currency(code: "USD").precision(.fractionLength(0)))
    }

    /// "$25.00": the one way this sentence writes dollars.
    static func usd(_ value: Double) -> String {
        value.formatted(.currency(code: "USD").precision(.fractionLength(2)))
    }

    /// A token amount in base units, written whole and exact ("7.525").
    static func plain(_ units: Decimal, decimals: Int, places: Int? = nil) -> String {
        var whole = units / pow(10, decimals), cut = Decimal()
        NSDecimalRound(&cut, &whole, places ?? decimals, .down)
        return NSDecimalNumber(decimal: cut).stringValue
    }

    /// The typed amount in dollars, where the token has a price.
    var amountUSD: Double? {
        guard let h = holding, let price = h.price, let units, (Decimal(string: units) ?? 0) > 0 else { return nil }
        return YourAccountOp.dollars(units, decimals: h.decimals, price: price)
    }

    /// "You have $120.00": the head of the amount's menu.
    var haveLine: String? {
        guard let h = holding else { return nil }
        return h.price.map { String(localized: "You have \(Self.usd(YourAccountOp.dollars(h.units, decimals: h.decimals, price: $0)))") }
            ?? String(localized: "You have \(RailgunHoldings.figure(h.units, decimals: h.decimals) + " " + h.symbol)")
    }

    /// The line under the sentence: "$25.00 · from $10 · you have $120.00".
    /// No price: what you have, in the token.
    var amountLine: String? {
        guard let h = holding else { return nil }
        let have: String = h.price.map { String(localized: "you have \(Self.usd(YourAccountOp.dollars(h.units, decimals: h.decimals, price: $0)))") }
            ?? String(localized: "you have \(RailgunHoldings.figure(h.units, decimals: h.decimals) + " " + h.symbol)")
        var parts: [String] = []
        if let amountUSD { parts.append(Self.usd(amountUSD)) }
        if mode == .deposit, Self.floorUSD > 0 { parts.append(String(localized: "\(Self.floorText) or more")) }
        parts.append(have)
        return MoveSentence.lineCase(parts.joined(separator: " · "))
    }

    /// The amounts a chip types: $10 worth (moving in only, where the token
    /// has a price), half, all. Exact, in the token's own places.
    enum Pick: CaseIterable { case floor, quarter, half, all }

    func amount(for pick: Pick) -> String? {
        guard let h = holding, let held = Decimal(string: h.units), held > 0 else { return nil }
        switch pick {
        case .floor:
            guard mode == .deposit, Self.floorUSD > 0, let price = h.price, price > 0 else { return nil }
            // $10 worth, rounded UP at six places so it never falls short.
            var tokens = Decimal(Self.floorUSD) / Decimal(price), up = Decimal()
            NSDecimalRound(&up, &tokens, min(h.decimals, 6), .up)
            guard up * pow(10, h.decimals) <= held else { return nil }
            return NSDecimalNumber(decimal: up).stringValue
        case .quarter:
            var part = held / 4, down = Decimal()
            NSDecimalRound(&down, &part, 0, .down)
            guard down > 0 else { return nil }
            return Self.plain(down, decimals: h.decimals, places: min(h.decimals, 6))
        case .half:
            var half = held / 2, down = Decimal()
            NSDecimalRound(&down, &half, 0, .down)
            guard down > 0 else { return nil }
            // Half under the floor is no choice moving in.
            if mode == .deposit, !RailgunRouting.meetsFloor(units: NSDecimalNumber(decimal: down).stringValue,
                                                            decimals: h.decimals, price: h.price, floorUSD: Self.floorUSD) { return nil }
            return Self.plain(down, decimals: h.decimals, places: min(h.decimals, 6))
        case .all:
            // At the keys' places, rounded down: a Max the keypad cannot
            // hold read as more than you have (the review of 2026-11-27).
            return Self.plain(held, decimals: h.decimals, places: min(h.decimals, 6))
        }
    }

    /// What this move costs, in dollars and in its parts:
    /// Railgun's cut of the amount, then whoever pays the gas — your
    /// account, a broadcaster in its fee token, or your private ETH for a
    /// fresh sender. nil where a price is missing: the line then says
    /// Railgun's percentage, as before.
    var cost: PrivateCost? {
        func gasUSD(_ gas: Int, plus extraWei: Decimal = 0) -> Double? {
            guard let gasPriceWei, let ethUSD else { return nil }
            let wei = Decimal(gas) * gasPriceWei + extraWei
            return NSDecimalNumber(decimal: wei / pow(10, 18)).doubleValue * ethUSD
        }
        // **A 0ZK SEND UNSHIELDS NOTHING.** It stays
        // inside Railgun (`transact` with no unshield), so Railgun's cut of
        // an unshield is never taken: the cost is who carries it, alone. A
        // fresh sender is brought `railgunSendGas` at today's price
        // (`senderGasCost`, the most the send may use) and the relayer's fee,
        // never the unshield's measured 520K.
        if toPrivate {
            guard picked != nil else { return nil }
            if viaFresh {
                guard let gas = gasUSD(FreshTx.railgunSendGas, plus: RailgunPocket.lastRelayerFeeWei ?? 0) else { return nil }
                return PrivateCost(usd: gas, parts: [.init(words: String(localized: "Gas from private ETH"),
                                                           figure: PrivateCost.figure(gas))])
            }
            guard let feeUSD = broadcasterFeeUSD else { return nil }
            return PrivateCost(usd: feeUSD, parts: [.init(words: String(localized: "Sending fee"), figure: PrivateCost.figure(feeUSD))])
        }
        guard let picked, let h = holding, let price = h.price, let bps = feeBps,
              let units = Decimal(string: picked.units) else { return nil }
        var cutUnits = units * Decimal(bps) / 10_000, cut = Decimal()
        NSDecimalRound(&cut, &cutUnits, 0, .down)
        let cutText = NSDecimalNumber(decimal: cut).stringValue
        var usd = YourAccountOp.dollars(cutText, decimals: h.decimals, price: price)
        var parts = [PrivateCost.Part(words: String(localized: "Railgun"),
                               figure: PrivateCost.figure(usd), brand: "Railgun")]
        switch mode {
        case .deposit:
            guard let gas = gasUSD(RailgunPocket.shieldGas * (feesAlong == nil ? 1 : 2)) else { return nil }
            usd += gas
            parts.append(.init(words: String(localized: "Gas from your account"), figure: PrivateCost.figure(gas)))
            // Not a cost: it stays yours, in Railgun, for the first send's fee.
            if let fees = feesAlong, let ethUSD {
                let feeUSD = NSDecimalNumber(decimal: fees / pow(10, 18)).doubleValue * ethUSD
                parts.append(.init(words: String(localized: "ETH for fees, stays yours"),
                                   figure: PrivateCost.figure(feeUSD)))
            }
        case .takeBack where toSomeoneElse && viaFresh:
            guard let gas = gasUSD(RailgunPocket.unshieldGas, plus: RailgunPocket.lastRelayerFeeWei ?? 0) else { return nil }
            usd += gas
            parts.append(.init(words: String(localized: "Gas from private ETH"),
                               figure: PrivateCost.figure(gas)))
        case .takeBack where toSomeoneElse:
            guard let feeUSD = broadcasterFeeUSD else { return nil }
            usd += feeUSD
            parts.append(.init(words: String(localized: "Sending fee"), figure: PrivateCost.figure(feeUSD)))
        case .takeBack:
            guard let gas = gasUSD(RailgunPocket.unshieldGas) else { return nil }
            usd += gas
            parts.append(.init(words: String(localized: "Gas from your account"), figure: PrivateCost.figure(gas)))
        case .swap:
            // Railgun takes its fee twice: out to the exchange and back in.
            usd *= 2
            parts[0] = .init(words: String(localized: "Railgun, both ways"),
                             figure: PrivateCost.figure(usd), brand: "Railgun")
            if viaFresh {
                guard let gas = gasUSD(FreshTx.railgunSwapGas, plus: RailgunPocket.lastRelayerFeeWei ?? 0) else { return nil }
                usd += gas
                parts.append(.init(words: String(localized: "Gas from private ETH"),
                                   figure: PrivateCost.figure(gas)))
            } else {
                guard let feeUSD = broadcasterFeeUSD else { return nil }
                usd += feeUSD
                parts.append(.init(words: String(localized: "Sending fee"), figure: PrivateCost.figure(feeUSD)))
            }
        }
        return PrivateCost(usd: usd, parts: parts)
    }

    /// The broadcaster's fee in dollars: WETH at ETH's price, any other fee
    /// token at its own (`feePriceUSD`, read with the quote).
    private var broadcasterFeeUSD: Double? {
        if DemoMode.isActive, toSomeoneElse || mode == .swap { return mode == .swap ? 0.93 : 0.14 }
        guard let fee = broadcastFee, let feeToken else { return nil }
        let price = feeToken.symbol.uppercased() == "WETH" ? ethUSD : feePriceUSD
        guard let price else { return nil }
        return YourAccountOp.dollars(PrivateMoney.decimal(hex: fee), decimals: feeToken.decimals, price: price)
    }
    private var feePriceUSD: Double?

    /// The broadcaster's fee as the line says it: "0.14 USDC".
    var feeWords: String? {
        if DemoMode.isActive, toSomeoneElse || mode == .swap { return mode == .swap ? "0.00053 WETH" : "0.14 USDC" }
        guard let fee = broadcastFee, let feeToken else { return nil }
        return RailgunHoldings.figure(PrivateMoney.decimal(hex: fee), decimals: feeToken.decimals) + " " + feeToken.symbol
    }

    /// The broadcaster's fee, hex base units: a send's or a swap's.
    private var broadcastFee: String? { quote?.fee ?? swapPlan?.broadcast?.fee ?? transferPlan?.broadcast?.fee }

    /// About $10 of ETH in wei, whole, at `price`.
    static func feesWei(price: Double) -> Decimal {
        var wei = Decimal(RailgunRouting.nice(RailgunRouting.floorUSD / price)) * pow(10, 18), whole = Decimal()
        NSDecimalRound(&whole, &wei, 0, .up)
        return whole
    }

    /// **FEES RIDE THE MOVE-IN (2026-12-11, owner: "yes").** Moving in a
    /// token no broadcaster takes, with no WETH or USDC in Railgun, brings
    /// about $10 of ETH along in the same Face ID, when your account holds
    /// that much beside the gas: one hour's wait, not two. nil otherwise.
    var feesAlong: Decimal? {
        guard mode == .deposit, let picked, let ethUSD, ethUSD > 0,
              RailgunRouting.addsFees(movingIn: picked.contract,
                                      held: RailgunHoldings.shared.reading.filter { (Decimal(string: $0.amount) ?? 0) > 0 }.map(\.contract)) else { return nil }
        let wei = Self.feesWei(price: ethUSD)
        let ethHeld = holdings.first { $0.contract.lowercased() == RailgunRouting.eth }.flatMap { Decimal(string: $0.units) } ?? 0
        // Twice the fee: the gas for the move-in comes out of the same ETH.
        return ethHeld >= wei * 2 ? wei : nil
    }

    /// About $10 of ETH, as WETH, for broadcasters' fees.
    func addFees() async {
        feesAdded = false
        guard !DemoMode.isActive else { return }
        do {
            let prices = await MainnetPrices.prices(for: ["eth"])
            guard let price = prices["eth"] ?? prices["ETH"], price > 0 else {
                stage = .failed(String(localized: "Couldn't price ETH. Nothing was sent.")); return
            }
            let whole = Self.feesWei(price: price)
            // A shield like any move-in: its rows are signed.
            PrivateSendSteps.shared.forget(.move)
            unlockedFirst = false
            clock = PrivateSendSteps.shared.begin(.move, plan: .signed(.ethereum))
            stage = .working(String(localized: "Sending…"))
            let added = try await RailgunPocket.addFees(wei: NSDecimalNumber(decimal: whole).stringValue, clock: { [weak self] in self?.clock }) { [weak self] s in
                await self?.say(s)
            }
            if added == nil { notSeen(); return }
            PrivateSendSteps.shared.finish()
            feesAdded = true
            stage = .done(String(localized: "Private in about an hour. Then send again."))
            RailgunHoldings.shared.afterMove()
        } catch {
            PrivateSendSteps.shared.fail(Self.words(error), complete: true)
            stage = .failed(Self.words(error))
        }
    }

    /// Railgun's fee off its proxy (`shieldFee()`/`unshieldFee()`, basis
    /// points), never a constant. The demo reads nothing:
    /// 25, the value measured on 2026-11-07.
    static func readFee(_ signature: String) async -> Int? {
        if DemoMode.isActive { return 25 }
        guard let hex = try? await YourAccountChain.ethCall(YourAccountOp.ethereum, to: RailgunPocket.proxy,
                                                           data: YourAccount.sel(signature)) else { return nil }
        return Int(PrivateMoney.decimal(hex: hex))
    }

    /// Moves it: in through your account's shield, or back to your account.
    /// **THE STEPS, AS AZTEC'S.** One model and
    /// one set of rows for every private send (`PrivateSendSteps`,
    /// `PrivateStepRows`), standing in the foot over the act. A move-in is
    /// signed: Checking · Signing · Sent on Ethereum. A send to someone is
    /// proved after Face ID: Checking · Proving on this iPhone · Sent on
    /// Ethereum. Taking back is proved, then signed by your account. The
    /// engine says when a proof starts and a send leaves (`step` lines);
    /// your account's stages say the signing.
    static let takeBackPlan = PrivateSendSteps.Plan(steps: [.checking, .proving, signingAway, .sent(.ethereum)])
    /// Its signing, said as what you do: behind the sheet, the capsule asks
    /// for Face ID in these words (2026-11-27, user: "the toast could say
    /// opening faceid or whatever").
    static let signingAway = PrivateSendSteps.Step(key: .signing, running: String(localized: "Confirm with Face ID"),
                                                   done: String(localized: "Signed"))
    /// A swap's: said as swapped, never as sent.
    static let swapStepsPlan = PrivateSendSteps.Plan(steps: [.checking, .proving, swapped])
    static let swapped = PrivateSendSteps.Step(key: .sent, running: String(localized: "Swapping on Ethereum"),
                                               done: String(localized: "Swapped on Ethereum"))
    /// A new address of yours carries it: its first step is the
    /// gas coming from your private ETH, said as that, never "Checking"
    /// (user, 2026-11-18: "shouldn't it say better things than checking").
    static let payingGas = PrivateSendSteps.Step(key: .checking, running: String(localized: "Paying gas from your private ETH"),
                                                 done: String(localized: "Paid gas from your private ETH"))
    static let swapFreshPlan = PrivateSendSteps.Plan(steps: [payingGas, .proving, swapped])
    @MainActor static var sendFreshPlan: PrivateSendSteps.Plan {
        PrivateSendSteps.Plan(steps: [payingGas, .proving, .sent(.ethereum)])
    }

    /// Moves it: in through your account's shield, or back to your account.
    func run() async {
        feesAdded = false
        unseen = false
        clock = nil
        guard let picked, amountOK, !DemoMode.isActive else { return }
        guard mode == .deposit || !anotherIsGoing else { stage = .failed(String(localized: "A send is still on its way")); return }
        let steps = PrivateSendSteps.shared
        // Last send's rows go; this send's start with it.
        steps.forget(.move)
        unlockedFirst = false
        do {
            switch mode {
            case .deposit:
                clock = steps.begin(.move, plan: .signed(.ethereum))
                stage = .working(String(localized: "Sending…"))
                let fees = feesAlong.map { NSDecimalNumber(decimal: $0).stringValue }
                let shielded = try await RailgunPocket.shield(token: picked.contract, amount: picked.units, feesWei: fees, clock: { [weak self] in self?.clock }) { [weak self] s in
                    await self?.say(s)
                }
                if shielded == nil { notSeen(); return }
                if Self.kept === self, steps.away != nil { steps.finishAway(); Self.kept = nil } else { steps.finish() }
                HomeMoneyAsk.shared.wentPrivate(picked.symbol)
                stage = .done(String(localized: "Private in about an hour."))
            case .takeBack where toPrivate && viaFresh:
                guard let plan = transferPlan else { return }
                stage = .working(String(localized: "Confirm with Face ID"))
                let hash = try await RailgunPocket.transferFromFresh(plan, unlocked: { [weak self] in self?.started(Self.sendFreshPlan, away: true) }) { _ in }
                try await Self.mined(hash)
                // What the one-time sender did not spend goes back.
                Task { await RailgunPocket.sweepLeftovers() }
                finishSteps()
                stage = .done(String(localized: "Sent privately."))
            case .takeBack where toPrivate:
                guard let plan = transferPlan else { return }
                stage = .working(String(localized: "Confirm with Face ID"))
                let hash = try await RailgunPocket.transfer(plan, unlocked: { [weak self] in self?.started(.send(.ethereum), away: true) })
                transferPlan = nil
                try await Self.mined(hash)
                finishSteps()
                stage = .done(String(localized: "Sent privately."))
            case .takeBack where toSomeoneElse && viaFresh:
                stage = .working(String(localized: "Confirm with Face ID"))
                let hash = try await RailgunPocket.sendFromFresh(token: picked.contract, amount: picked.units, to: recipient ?? "",
                                                          unlocked: { [weak self] in self?.started(Self.sendFreshPlan, away: true) }) { _ in }
                try await Self.mined(hash)
                if let recipient { PrivatePaid.record(recipient) }
                // What the one-time sender did not spend goes back.
                Task { await RailgunPocket.sweepLeftovers() }
                finishSteps()
                stage = .done(sentWords)
            case .takeBack where toSomeoneElse:
                guard let q = quote else { return }
                stage = .working(String(localized: "Confirm with Face ID"))
                let hash = try await RailgunPocket.send(q, unlocked: { [weak self] in self?.started(.send(.ethereum), away: true) })
                quote = nil
                try await Self.mined(hash)
                if let recipient { PrivatePaid.record(recipient) }
                finishSteps()
                stage = .done(sentWords)
            case .swap where viaFresh:
                guard let plan = swapPlan else { return }
                stage = .working(String(localized: "Confirm with Face ID"))
                let hash = try await RailgunPocket.swapFromFresh(plan, unlocked: { [weak self] in self?.started(Self.swapFreshPlan, away: true) }) { _ in }
                try await Self.mined(hash)
                // What the one-time sender did not spend goes back.
                Task { await RailgunPocket.sweepLeftovers() }
                finishSteps()
                stage = .done(String(localized: "Swapped privately."))
            case .swap:
                guard let plan = swapPlan else { return }
                stage = .working(String(localized: "Confirm with Face ID"))
                let hash = try await RailgunPocket.swap(plan, unlocked: { [weak self] in self?.started(Self.swapStepsPlan, away: true) })
                sentPlan = plan
                swapPlan = nil
                try await Self.mined(hash)
                finishSteps()
                stage = .done(String(localized: "Swapped privately."))
            case .takeBack:
                guard let account = YourAccountKey.address else { stage = .failed(String(localized: "No account on this iPhone")); return }
                stage = .working(String(localized: "Confirm with Face ID"))
                let back = try await RailgunPocket.send(token: picked.contract, amount: picked.units, to: account,
                                                 // **BEHIND THE SHEET TOO (2026-11-27, user: "can't we
                                                 // still fix it so the sheet doesn't have to be open?",
                                                 // amends the send-behind-its-sheet rule):** your account signs with
                                                 // Face ID, which iOS draws over anything; no co-signer.
                                                 unlocked: { [weak self] in self?.started(Self.takeBackPlan, away: true) },
                                                 clock: { [weak self] in self?.clock }) { [weak self] s in
                    await self?.say(s)
                }
                if back == nil { notSeen(); return }
                if Self.kept === self, steps.away != nil { steps.finishAway() } else { steps.finish() }
                stage = .done(String(localized: "Back in your account."))
            }
            if Self.kept === self { Self.kept = nil }
            DSHaptic.success()
            RailgunHoldings.shared.afterMove()
        } catch {
            // The rows keep the failure on the step it reached,
            // in the sheet or behind it.
            if Self.kept === self, steps.away != nil { steps.failAway(Self.words(error), complete: true) } else { steps.fail(Self.words(error), complete: true) }
            stage = .failed(Self.words(error))
            if Self.kept === self { DSHaptic.failure() }
            // Read again, so the balance it says to check is today's.
            if Self.mayLand(error) { RailgunHoldings.shared.afterMove() }
            // A broadcaster that turned it down sent nothing, and the engine
            // passes it over now: priced again at once, the next way and its
            // cost are on the sheet, so the next tap is the one that goes
            // (user, 2026-11-18: "fix the two taps").
            if (error as? RailgunEngineWire.Failure)?.name == "BroadcastRefused" {
                if mode == .swap { await requoteSwap() }
                else if toPrivate { await requoteTransfer() }
                else if toSomeoneElse { await requote() }
            }
        }
    }

    /// A send that threw with its transaction handed over: it may still land.
    static func mayLand(_ error: Error) -> Bool {
        if case .notMined? = error as? RailgunPocket.Failure { return true }
        return (error as? RailgunEngineWire.Failure)?.name == "BroadcastUnconfirmed"
    }

    /// **"SWAPPED" IS SAID ONCE IT IS IN A BLOCK.** A send was
    /// called done when it was handed over; MEV Blocker kept one it could
    /// never mine and the sheet said "Swapped" (2026-11-18). Its receipt is
    /// waited for: a revert is a failure, and four minutes with no block is
    /// said as such, never as done.
    static func mined(_ hash: String) async throws {
        guard let network = PrivacyNetwork.forChain(FreshTx.railgunChain) else { return }
        do {
            guard try await FreshSigner.landed(hash, on: network) else { throw RailgunPocket.Failure.notMined }
        } catch FreshSigner.Failure.reverted {
            throw RailgunPocket.Failure.failedOnChain
        }
    }

    /// Ethereum took it and has not shown it yet: said as that, never as
    /// done; `PublicPending` follows it from here (2026-12-15).
    private(set) var unseen = false
    /// This move's own steps, by when they began.
    @ObservationIgnored private var clock: Date?
    private func notSeen() {
        unseen = true
        PrivateSendSteps.shared.unseen(String(localized: "Not seen yet · checking"), from: .railgun, started: clock)
        stage = .done("")
        if Self.kept === self { Self.kept = nil }
        RailgunHoldings.shared.afterMove()
    }

    /// The send came back good: behind its sheet, or in it.
    private func finishSteps() {
        let steps = PrivateSendSteps.shared
        if Self.kept === self, steps.away != nil { steps.finishAway() } else { steps.finish() }
    }

    /// The sheet closed over a send still going.
    func goAway() {
        PrivateSendSteps.shared.sendAway(from: .railgun, landed: landed)
    }

    #if DEBUG
    /// `-railgunStepsPreview send|in|fail`: in the demo,
    /// plays one run through the real model, sentence and foot: a send to
    /// someone (Face ID, checking 2 s, proving 8 s, handed over), a move-in
    /// (checking, signing, sent), or a send that fails while proving. Nothing
    /// is sent; NSLogs each step.
    func previewSteps() async {
        guard DemoMode.isActive, let kind = UserDefaults.standard.string(forKey: "railgunStepsPreview") else { return }
        let steps = PrivateSendSteps.shared
        func step(_ key: PrivateSendSteps.Key, after s: Double) async {
            try? await Task.sleep(for: .seconds(s))
            steps.mark(key, from: .railgun)
            NSLog("railgunStepsPreview| %@ | %@ | %@", kind, key.rawValue, steps.away != nil ? "behind the sheet" : "in the sheet")
        }
        try? await Task.sleep(for: .seconds(3))
        steps.forget(.move)
        unlockedFirst = false
        if kind == "in" {
            steps.begin(.move, plan: .signed(.ethereum))
            stage = .working(String(localized: "Sending…"))
            await step(.signing, after: 2)
            await step(.sent, after: 3)
            try? await Task.sleep(for: .seconds(6))
            steps.finish()
            stage = .done(String(localized: "Private in about an hour."))
            return
        }
        // As a real send to someone: behind its sheet from here.
        started(.send(.ethereum), away: true)
        await step(.proving, after: 2)
        if kind == "fail" {
            try? await Task.sleep(for: .seconds(5))
            let words = Self.words(RailgunPocket.Failure.noBroadcaster)
            if Self.kept === self, steps.away != nil { steps.failAway(words, complete: true) } else { steps.fail(words, complete: true) }
            stage = .failed(words)
            return
        }
        await step(.sent, after: 8)
        try? await Task.sleep(for: .seconds(3))
        finishSteps()
        stage = .done(String(localized: "Sent privately."))
        if Self.kept === self { Self.kept = nil }
    }
    #endif

    /// Face ID said yes: the rows' clock starts, and "Confirmed with Face
    /// ID" leads them.
    private func started(_ plan: PrivateSendSteps.Plan, away: Bool = false) {
        unlockedFirst = true
        clock = PrivateSendSteps.shared.begin(.move, plan: plan, swap: mode == .swap)
        stage = .working(String(localized: "Sending…"))
        // Face ID was the last ask: the rest needs nobody, so the sheet
        // goes and the shell's capsule says the rest.
        if away, let onAway, PrivateSendSteps.shared.sendAway(from: .railgun, landed: landed) {
            Self.kept = self
            onAway()
        }
    }

    /// Face ID came before this send's clock (a send out, never a move-in).
    private(set) var unlockedFirst = false

    /// Your account's stages: its Face ID and co-signer are the Signing
    /// step, its sending the Sent one.
    private func say(_ s: YourAccountChain.Stage) {
        let steps = PrivateSendSteps.shared
        // Behind its sheet, the marks go to the capsule's run.
        let away: PrivateSendSteps.Source? = Self.kept === self ? .railgun : nil
        switch s {
        case .preparing: break
        case .signing:
            steps.mark(.signing, from: away)
            stage = .working(String(localized: "Confirm with Face ID"))
        case .cosigning:
            steps.mark(.signing, from: away)
            stage = .working(String(localized: "Waiting for your co-signer"))
        case .sending, .landing:
            steps.mark(.sent, from: away)
            stage = .working(String(localized: "Sending…"))
            // **MOVING IN GOES BEHIND ITS SHEET TOO (2026-11-27, user: "we
            // want the toast banners here too", amends the send-behind-its-sheet rule):** Face
            // ID was the last ask; the capsule says the rest.
            if mode == .deposit, Self.kept !== self, let onAway,
               steps.sendAway(from: .railgun, landed: String(localized: "Moved into Railgun")) {
                Self.kept = self
                onAway()
            }
        }
    }

    /// Says what went wrong: your account's own reason (Face ID,
    /// gas, Ethereum), never folded into "Railgun did not answer", and the
    /// cause logged whatever the words.
    static func words(_ error: Error) -> String {
        privateLog("railgunMove| failed | %@", String(describing: error))
        // The broadcaster may already have it: never "nothing was sent". No
        // Transactions row is written for a private send or swap, so the
        // balance is what tells.
        if (error as? RailgunEngineWire.Failure)?.name == "BroadcastUnconfirmed" {
            return String(localized: "Not confirmed. Check your Railgun balance before resending.")
        }
        if case .notMined? = error as? RailgunPocket.Failure {
            return String(localized: "Not in a block after 4 minutes. Check your Railgun balance first.")
        }
        if case .failedOnChain? = error as? RailgunPocket.Failure {
            return String(localized: "It failed on Ethereum. Your tokens did not move.")
        }
        // Gas rose past what the new address was given: never signed.
        if case .refused(let why)? = error as? FreshSigner.Failure, why.hasPrefix("its gas rose") {
            return String(localized: "Gas rose while it was paid. Nothing was sent. Try again.")
        }
        // The dry run reverted: never signed.
        if case .reverted(_)? = error as? FreshSigner.Failure {
            return String(localized: "Ethereum would have turned it down. Nothing was sent.")
        }
        // It answered, and refused: nothing went out.
        if let refusal = error as? RailgunEngineWire.Failure, refusal.name == "BroadcastRefused" {
            // Our fee was under its gas: the next quote is higher, and shown.
            if refusal.message.localizedCaseInsensitiveContains("gas cost is too high") {
                return String(localized: "Fee too low for gas. Nothing sent. Check the new fee.")
            }
            return String(localized: "Refused on the way. Nothing sent. The next try takes another way.")
        }
        if let failure = error as? YourAccountChain.Failure { return failure.message }
        if error is PrivateRootKey.Failure {
            return String(localized: "Face ID did not open the private account")
        }
        if error is URLError {
            return String(localized: "Ethereum could not be reached")
        }
        // A signature your account's key did not make.
        if error is YourAccountKey.Failure || error is LAError || error is CryptoKitError {
            return String(localized: "Face ID did not sign it. Nothing was sent.")
        }
        // What the engine met, told apart: only silence is "did not answer".
        if let failure = error as? RailgunEngineWire.Failure {
            return switch RailgunTrouble.of(name: failure.name, message: failure.message) {
            case .noTor: String(localized: "Tor did not connect. Nothing was sent.")
            case .stopped: String(localized: "iOS stopped Railgun partway. Nothing was sent.")
            case .noAnswer: String(localized: "Railgun did not answer. Nothing was sent.")
            case .refused: String(localized: "Railgun could not prepare this. Nothing was sent.")
            }
        }
        return switch error as? RailgunPocket.Failure {
        case .untrusted?: String(localized: "Railgun's records did not check out. Nothing was sent.")
        case .nothingSpendable?: String(localized: "Not private yet: Railgun lists it in about an hour.")
        case .notRailgun?: String(localized: "That was not Railgun's call. Nothing was sent.")
        case .noAccount?: String(localized: "No account on this iPhone")
        case .noRoot?, .curve?: String(localized: "Face ID did not open the private account")
        case .noBroadcaster?: String(localized: "Railgun did not answer. Nothing was sent.")
        case .feeNotCovered?: String(localized: "Nothing left for the sending fee. Send less.")
        case .feeTooHigh?: String(localized: "Sending fee far above normal. Nothing sent. Try later.")
        case .noFeeToken?: String(localized: "The sending fee is paid in WETH or USDC; Railgun has neither.")
        case .feeTokenPending?: String(localized: "Your ETH for fees is private in about an hour. Send then.")
        case .noPrivateGas?: String(localized: "Railgun did not answer, and private ETH is too low for gas. Nothing sent.")
        case .gasOnItsWay?: String(localized: "Gas is coming from your private ETH. Retry in a minute.")
        case .ownAddress?: String(localized: "That's your own Railgun address")
        case .toPrivacyPools?: String(localized: "Privacy Pools takes nothing from Railgun. Nothing sent.")
        case .notYourShield?: String(localized: "From an account not on this iPhone. Nothing sent.")
        case .notReturnable?: String(localized: "Railgun has approved it since. It's private now.")
        default: String(localized: "Railgun did not answer. Nothing was sent.")
        }
    }
}

struct MoveRailgunSentence<Head: View>: View {
    @Bindable var move: RailgunMove
    var inTray = false
    var leave: (MovePrivateLeave) -> Void = { _ in }
    @ViewBuilder let head: () -> Head

    /// The deck's open step: the token, what a swap buys, the
    /// amount on Move's keys, or the note.
    private enum Blank { case token, buy, amount, note, recipient }
    @State private var open: Blank?
    /// What stands against the Ethereum address it pays.
    @State private var check = MoveSendCheck()
    private var payee: String? {
        guard move.toSomeoneElse, let to = move.recipient, !PrivateMove.isYours(to) else { return nil }
        return to
    }
    /// What this page has asked, for Back (`MoveStepTrail`).
    @State private var trail = MoveStepTrail<Blank>()
    /// The next person's 0zk, as typed (Add another).
    @State private var typedNext = ""
    /// Your shields into Railgun, by token, for `exitMatchFact` (read in a
    /// task, never in a body).
    @State private var shields: [String: [ExitMatch.Deposit]] = [:]
    @Environment(\.modelContext) private var modelContext
    /// $ | token on the amount (2026-11-27, user: "railgun also lacks the
    /// toggle in send"), a dollar token aside.
    @State private var inDollars = false
    @State private var dollars = ""
    /// The cost's list stands in the receipt's place.
    /// The note to a private address is being written.
    @FocusState private var writing: Bool
    /// What is typed in the buy list's search, and what Uniswap's list found.
    @State private var buySearch = ""
    @State private var buyFound: [RailgunMove.Buy] = []
    /// The Railgun address being named, and the name typed.
    @State private var saving: String?
    @State private var savingName = ""
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Done folds the page into Activity (`MoveDone`).
    @State private var folding = false

    var body: some View {
        // **A RECEIPT, AS EVERY VERB'S.**
        deck
        .moveSendCheck(payee, into: $check)
        // **SAVE WHO YOU PAY (as Aztec's):** one field, the
        // address under it; the book files it as Railgun's.
        .alert("Save this Railgun address", isPresented: Binding(get: { saving != nil }, set: { if !$0 { saving = nil } })) {
            TextField("Name", text: $savingName)
            Button("Save") {
                if let address = saving, !savingName.trimmingCharacters(in: .whitespaces).isEmpty {
                    AddressBook.shared.setName(savingName, for: address, networks: ["railgun"])
                    DSHaptic.success()
                }
                saving = nil
            }
            Button("Cancel", role: .cancel) { saving = nil }
        } message: {
            Text(verbatim: saving.map { AddressTail.short($0) } ?? "")
        }
        // Send opens whole: its deck clips in the short sheet.
        .onAppear { chrome.moveTall = true }
        .onChange(of: open) { _, now in if now != nil { chrome.moveTall = true } }
        .onChange(of: open, initial: true) { _, now in trail.opened(now) }
        // The deck opens on the keys once read (as Earn's).
        .onChange(of: move.stage == .ready, initial: true) { _, on in
            if on, open == nil, move.amount.isEmpty { withAnimation(DS.Motion.standard) { open = .amount } }
        }
        // The token's places at most, and every figure asks again.
        // Another token types in its own unit first.
        .onChange(of: move.token) { _, _ in inDollars = false; dollars = "" }
        .onChange(of: move.amount) { _, now in
            let places = move.holding?.decimals ?? 18
            if let dot = now.firstIndex(where: { $0 == "." || $0 == "," }),
               now.distance(from: dot, to: now.endIndex) - 1 > places {
                move.amount = String(now[...now.index(dot, offsetBy: places)])
                return
            }
            move.amountChanged()
        }
        // A send kept behind its sheet is shown as it stands, running or
        // failed, never read over.
        .task(id: move.mode) {
            if RailgunMove.kept !== move { await move.read() }
            // A route's part.
            if move.mode == .deposit, let part = RouteDesk.shared.take(.railgun, symbol: move.holding?.symbol ?? "") {
                move.amount = part
                move.amountChanged()
                open = nil
            }
            #if DEBUG || TESTS
            if let d = PhoneTests.take()?.dollars, let p = move.holding?.price, p > 0 {
                move.amount = PhoneTests.plain(d / p)
                move.amountChanged()
                open = nil
            }
            #endif
        }
        .task(id: move.mode == .takeBack) { if move.mode == .takeBack { readShields() } }
        .onAppear {
            move.onAway = inTray ? { chrome.moveTray = false } : nil
            if RailgunMove.kept === move { PrivateSendSteps.shared.bringBack() }
        }
        .task(id: isDone && !move.unseen) { await watchScreening() }
        .onDisappear {
            // Put away by hand: behind its sheet from here, or as soon as
            // Face ID has answered.
            if moment != nil, case .working = move.stage, RailgunMove.kept == nil {
                if PrivateSendSteps.shared.run?.at[.sent] == nil {
                    move.onAway = {}
                } else if PrivateSendSteps.shared.sendAway(from: .railgun, landed: String(localized: "Moved into Railgun")) {
                    RailgunMove.kept = move
                }
                return
            }
            guard RailgunMove.kept === move else { return }
            if case .working = move.stage {
                move.goAway()
            } else {
                // A failure seen is put away with its sheet.
                RailgunMove.kept = nil
                PrivateSendSteps.shared.forget(.move)
            }
        }
    }

    private var isDone: Bool { if case .done = move.stage { true } else { false } }

    /// The recipient can be picked again while nothing is moving.
    private var picking: Bool {
        switch move.stage {
        case .ready, .quoting, .needsFees, .failed: true
        default: false
        }
    }

    /// The sentence draws the verb itself: never above it as well (a failed
    /// send drew "Send" twice).
    private var leadsWithVerb: Bool {
        switch move.stage {
        case .ready, .working, .quoting, .needsFees, .failed: true
        default: false
        }
    }

    private var figure: String {
        guard let p = move.picked else { return "" }
        return RailgunHoldings.figure(p.units, decimals: p.decimals) + " " + p.symbol
    }

    // MARK: - The sentence

    @ViewBuilder private var sentence: some View {
        switch move.stage {
        case .reading:
            MovePhrase(String(localized: "Reading…"), ink: DS.textSecondary)
        case .nothing:
            if move.mode == .deposit, let short = move.underFloor {
                // Your real number, said once.
                MovePhrase(String(localized: "Moving in starts at \(RailgunMove.floorText)."), ink: DS.textSecondary)
                MovePhrase(String(localized: "Your \(short.symbol) is \(RailgunMove.usd(short.usd))."), ink: DS.textSecondary)
            } else if move.mode != .deposit, let waiting = RailgunHoldings.shared.waiting {
                // Money that is there and waiting is never "nothing".
                if let symbol = waiting.symbol { MovePhrase(String(localized: "Your \(symbol) is in Railgun") + ".", ink: DS.textSecondary) }
                MovePhrase(waiting.words + ".", ink: DS.textSecondary)
            } else {
                MovePhrase(move.mode == .deposit
                           ? String(localized: "Nothing on Ethereum to move in yet.")
                           : move.mode == .swap ? String(localized: "Nothing private to swap yet.")
                           // Paying someone is not taking back (2026-12-11).
                           : move.recipient.map { String(localized: "Nothing in Railgun to pay \(AddressBook.shared.name(for: $0) ?? AddressTail.short($0)).") }
                           ?? String(localized: "Nothing private to take back yet."), ink: DS.textSecondary)
            }
        default:
            if !isDone { head() }
            if picking {
                // The amount typed, the token its own word.
                if !move.amount.isEmpty { MoveClause { MoveWord(move.amount, ink: MoveSentence.settledInk) } }
                MoveClause {
                    Button { toggle() } label: {
                        MoveWord(move.holding?.symbol ?? "", ink: MoveSentence.settledInk)
                    }
                    .buttonStyle(RowPress())
                    .accessibilityLabel(Text("Token, \(move.holding?.symbol ?? "")"))
                    .accessibilityHint(Text("Picks the token"))
                }
            } else {
                MoveClause(glue: isDone ? (move.mode == .swap ? String(localized: "Swapped") : String(localized: "Sent")) : nil) {
                    MoveWord(figure, ink: DS.textPrimary)
                        .accessibilityLabel(Text("Amount, \(figure)"))
                }
            }
            switch move.mode {
            case .deposit:
                MoveWordsClause(glue: String(localized: "to"), words: "Railgun",
                                ink: DS.textPrimary,
                                action: { if move.stage == .ready { leave(.pickRecipient) } },
                                hint: Text("Picks the address"))
                MovePhrase(String(localized: "Ethereum."), glue: String(localized: "on"))
            case .takeBack:
                MoveWordsClause(glue: String(localized: "from"), words: "Railgun",
                                ink: DS.textPrimary,
                                action: { if move.stage == .ready { leave(.switchOff) } },
                                hint: Text("Picks where it comes from"))
                // Your account (your account sends it), or someone else (a
                // broadcaster sends it); a tap picks who.
                MoveWordsClause(glue: String(localized: "to"),
                                words: !move.pays.isEmpty ? String(localized: "\(move.pays.count + (move.recipient == nil ? 0 : 1)) people's private balances.")
                                    : move.toPrivate ? String(localized: "\(AddressBook.shared.name(for: move.recipient ?? "") ?? YourAccount.short(move.recipient ?? ""))'s private balance.")
                                    : move.toSomeoneElse ? (AddressBook.shared.name(for: move.recipient ?? "") ?? YourAccount.short(move.recipient ?? "")) + "." : String(localized: "your account."),
                                ink: DS.textPrimary,
                                action: {
                                    guard picking else { return }
                                    leave(.pickRecipient)
                                },
                                hint: Text("Picks the address"))
            case .swap:
                // One place, named once: "Swap 400 DAI for WBTC
                // in your private balance."
                MoveWordsClause(glue: String(localized: "for"), words: move.buy?.symbol ?? String(localized: "a token"),
                                ink: move.buy == nil ? DS.textSecondary : DS.textPrimary,
                                action: { if picking { toggleBuy() } },
                                hint: Text("Picks what it buys"))
                MoveWordsClause(glue: String(localized: "in"), words: "Railgun.",
                                ink: DS.textPrimary,
                                action: { if move.stage == .ready { leave(.switchOff) } },
                                hint: Text("Picks where it comes from"))
            }
        }
    }

    // MARK: - The line

    @ViewBuilder private var line: some View {
        switch move.stage {
        case .ready where move.amountProblem != nil:
            Text(verbatim: problemLine).dsText(.body20).foregroundStyle(DS.attentionInk)
                .fixedSize(horizontal: false, vertical: true)
        case .ready, .quoting:
            // The amount in dollars, the floor beside it, and three choices.
            // What you have and the sums are the amount's menu.
            // The floor is still said, as the Amount line's note.
            EmptyView()
        case .working(let words):
            // The steps stand in the foot; the sentence stands alone.
            if stepsRun == nil {
                Text(verbatim: words).dsText(.body20).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .nothing where move.mode == .deposit && move.underFloor != nil:
            // Get more of it: Receive, or Swap.
            if let short = move.underFloor {
                VStack(alignment: .leading, spacing: 0) {
                    DSDoorRow(icon: "arrow.down.to.line", title: Text("Receive more \(short.symbol)")) { leave(.receive) }
                    DSDoorRow(icon: "arrow.left.arrow.right", title: Text("Swap for more \(short.symbol)")) { leave(.swap) }
                }
            }
        case .failed(let words):
            // A failure the rows carry is said once, on its step.
            if stepsRun == nil {
                Text(verbatim: words).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .needsFees:
            Text("The sending fee is paid in WETH or USDC. Add about $10 of ETH.")
                .dsText(.body20).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        case .done(let words):
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                PrivateFinishLines(headline: finishHeadline, note: finishNote(words))
                    .onAppear { chrome.rain(sources: ["Wallet"]) }
                // The Railgun address this send paid, if it has no name yet.
                if let address = unsavedRecipient {
                    Button {
                        savingName = ""
                        saving = address
                    } label: {
                        HStack(spacing: DS.Space.s2) {
                            Text("Save \(AddressTail.short(address))").dsText(.heading20)
                                .foregroundStyle(DS.moveInk)
                            Spacer(minLength: DS.Space.s2)
                        }
                        .frame(minHeight: DSFeed.headHeight)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                    .accessibilityHint(Text("Saves this Railgun address by a name you give"))
                }
            }
        default:
            EmptyView()
        }
    }

    // MARK: - The cost

    /// The Cost row's cost, once the move is ready to cost.
    private var costRow: PrivateCost? {
        move.stage == .ready && move.amountOK ? move.cost : nil
    }

    /// Above the verb: what the cost buys you; the cost is a row among the
    /// choices. While a send to someone else is quoted, what it
    /// waits on, in real seconds: the wallet syncing, then the broadcasters.
    @ViewBuilder private var costLine: some View {
        if move.stage == .quoting {
            if let since = RailgunSync.shared.since {
                PrivateWarmingRow(since: since, firstTime: RailgunSync.shared.firstTime, percent: RailgunSync.shared.percent, railgun: true)
            } else {
                HStack(spacing: DS.Space.s2) {
                    DSSpinner(size: .small)
                    Text("Finding a way to send it…").dsText(.body20).foregroundStyle(DS.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            // The shared view; no price, Railgun's percentage.
            PrivateCostNote(cost: move.cost, tail: costTail, fallback: readyLine)
        }
    }

    /// What the cost buys: private in an hour (in), your account nowhere on
    /// it (to someone else); taking back says the sum alone.
    private var costTail: String? {
        switch move.mode {
        case .deposit: String(localized: "private in about an hour")
        case .takeBack where move.toPrivate: String(localized: "only they see how much")
        case .takeBack where move.toSomeoneElse: String(localized: "your account isn't on it")
        case .takeBack: nil
        // A private swap is private by name: no tail repeats it (user,
        // 2026-11-18: "it's a private swap isn't that assumed").
        case .swap: nil
        }
    }

    // MARK: - The steps

    /// This sentence's send, while it works, once it failed with its steps,
    /// and once it is done: the rows stand in the foot over the act.
    private var stepsRun: PrivateSendSteps.Run? {
        guard let run = PrivateSendSteps.shared.run, run.kind == .move else { return nil }
        switch move.stage {
        case .working: return run
        case .failed: return run.ok == false ? run : nil
        case .done: return run.ok == true ? run : nil
        default: return nil
        }
    }

    /// The finish's first line: what went and where it is. An
    /// unshield to a public address went to it, never "privately" (the audit,
    /// item 3).
    private var finishHeadline: String {
        let what = [move.amount, move.holding?.symbol ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
        if move.unseen { return String(localized: "Sent, not yet seen") }
        if move.feesAdded { return String(localized: "ETH for fees is on its way to Railgun") }
        switch move.mode {
        case .deposit: return PrivateFinish.headline(what, to: .yours("Railgun"), onItsWay: true)
        case .swap: return String(localized: "\(what) swapped privately")
        case .takeBack:
            // Several people: the whole, and how many (2026-12-11).
            if !move.pays.isEmpty, let h = move.holding {
                let all = move.paysUnits + (move.units.flatMap { Decimal(string: $0) } ?? 0)
                let whole = RailgunHoldings.figure(NSDecimalNumber(decimal: all).stringValue, decimals: h.decimals) + " " + h.symbol
                return String(localized: "\(whole) sent privately to \(move.pays.count + 1) people")
            }
            guard let to = move.recipient, move.toSomeoneElse else { return PrivateFinish.headline(what, to: .yourPublic) }
            return PrivateFinish.headline(what, to: move.toPrivate ? .theirPrivate(PrivateFinish.who(to)) : .theirPublic(PrivateFinish.who(to)))
        }
    }

    /// Under it, grey: what is left (a deposit's hour), else how long it took.
    private func finishNote(_ words: String) -> String? {
        if move.unseen { return nil }
        return move.mode == .deposit || move.feesAdded ? words : PrivateFinish.took(stepsRun?.total)
    }

    /// Where no price makes a dollar cost: Railgun's percentage and who
    /// pays the gas.
    private var readyLine: String {
        // A 0zk send unshields nothing, so Railgun takes no cut.
        let fee = move.toPrivate ? nil : move.feeBps.map { String(localized: "Railgun takes \(RailgunPocket.percent(bps: $0))") }
        switch move.mode {
        case .deposit:
            return [fee, String(localized: "private in about an hour")].compactMap { $0 }.joined(separator: " · ")
        case .takeBack where move.toSomeoneElse && move.viaFresh:
            return [fee, String(localized: "gas from your private ETH")].compactMap { $0 }.joined(separator: " · ")
        case .takeBack where move.toSomeoneElse:
            return [fee, move.feeWords.map { String(localized: "\($0) to send it") }].compactMap { $0 }.joined(separator: " · ")
        case .takeBack:
            return [fee, String(localized: "gas from your account")].compactMap { $0 }.joined(separator: " · ")
        case .swap:
            let both = move.feeBps.map { String(localized: "Railgun takes \(RailgunPocket.percent(bps: $0 * 2))") }
            return [both, move.viaFresh ? String(localized: "gas from your private ETH")
                    : move.feeWords.map { String(localized: "\($0) to send it") }].compactMap { $0 }.joined(separator: " · ")
        }
    }

    private var problemLine: String {
        switch move.amountProblem {
        case .moreThanHeld(let have)?: String(localized: "You have \(have).")
        case .underMinimum?: String(localized: "Moving to Railgun takes $10 or more.")
        case nil: ""
        }
    }

    // MARK: - Amount and token

    private func toggle(_ blank: Blank = .token) {
        guard picking else { return }
        withAnimation(DS.Motion.standard) { open = open == blank ? nil : blank }
        DSHaptic.selection()
    }

    /// **THE FACTS:** what the rows said that is not a choice,
    /// as the deck's receipt.
    private var facts: [MoveDeckFacts.Fact] {
        var out: [MoveDeckFacts.Fact] = []
        // **NOTHING THE SENTENCE SAYS:** where it goes and comes
        // from are the sentence's words, and the token's chip names Ethereum
        // ("DAI · Ethereum"), so no Network row repeats it.
        // What a swap gets back, after Railgun's two fees, leads the slip.
        // "Through Railgun" is the sentence's own word now.
        // Who sends it is a privacy fact, so it is a line of its own, never
        // the first half of the gas's.
        if move.viaFresh { out.append(.init(name: String(localized: "Sent by"), value: String(localized: "A new address"), lead: .symbol("person.crop.circle.dashed"))) }
        out.insert(contentsOf: exitMatchFacts, at: 0)
        return out
    }

    /// **AN EXIT THAT MATCHES A DEPOSIT (improve spec 2026-12-10 item 13,
    /// `ExitMatch`).** Taken back to a public address in the amount a shield
    /// of yours came in, or within a day of one. A send that stays private
    /// (0zk) is no exit.
    private var exitMatchFacts: [MoveDeckFacts.Fact] {
        guard move.mode == .takeBack, !move.toPrivate, let symbol = move.holding?.symbol,
              let exit = Decimal(string: move.amount.replacingOccurrences(of: ",", with: ".")), exit > 0,
              let found = ExitMatch.finding(exit: exit, deposits: (shields[symbol] ?? []) + RailgunMove.sampleShields, now: .now) else { return [] }
        return ExitMatch.facts(found, symbol: symbol)
    }

    /// Railgun's shields from your own account (`RailgunBridge`'s rows), the
    /// last `ExitMatch.window`, by token.
    private func readShields() {
        let mine = Set([YourAccountKey.address, YourAccountDemo.shownAddress].compactMap { $0?.lowercased() })
        guard !mine.isEmpty else { return }
        let source = RailgunBridge.sourceName
        var read = FetchDescriptor<Thing>(predicate: #Predicate { $0.source == source },
                                          sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        read.fetchLimit = 200
        let since = Date.now.addingTimeInterval(-ExitMatch.window)
        var out: [String: [ExitMatch.Deposit]] = [:]
        for thing in (try? modelContext.fetch(read)) ?? [] where thing.capturedAt >= since {
            guard thing.sourceRef?.hasPrefix("railgun:shield:") == true,
                  let owner = thing.walletAddress?.lowercased(), mine.contains(owner),
                  let symbol = thing.priceCurrency, let value = thing.priceValue, value > 0 else { continue }
            out[symbol, default: []].append(ExitMatch.Deposit(amount: Decimal(value), at: thing.capturedAt))
        }
        shields = out
    }

    private static var ethereumMark: String? { MoveSentence.networkMark(YourAccountOp.ethereum) }

    /// The deck's receipt: the facts, the cost a row of them,
    /// and where no price makes a dollar cost, Railgun's percentage.
    /// The line is the receipt's while the move is ready.
    private var lineInDeck: Bool { move.stage == .ready || move.stage == .quoting }

    private var receipt: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            // The token and its amount are the receipt's lines.
            if lineInDeck { line }
            MoveCostRows(cost: costRow, lead: .network(Self.ethereumMark)) {
                let facts = facts
                if !facts.isEmpty || costRow != nil {
                    MoveDeckFacts(facts: facts)
                }
            }
            if costRow == nil, move.stage == .ready, move.amountOK {
                Text(verbatim: readyLine).dsText(.body20).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The note, typed: at most 140 characters, which only the receiver
    /// can read; a change asks the broadcaster again, as the amount does.
    private var noteField: some View {
        TextField(text: $move.note, prompt: Text("Optional").foregroundStyle(DS.textTertiary)) { Text("Note") }
            .focused($writing)
            .onAppear { writing = true }
            .dsText(.body20)
            .multilineTextAlignment(.trailing)
            .foregroundStyle(DS.textPrimary)
            .tint(DS.moveInk)
            .submitLabel(.done)
            .onChange(of: move.note) { _, now in
                if now.count > 140 { move.note = String(now.prefix(140)); return }
                move.amountChanged()
            }
    }

    private func toggleBuy() { toggle(.buy) }

    /// What a swap can buy: Railgun's listed tokens on Ethereum, as Move's
    /// one token list, and **any token on Uniswap's list, found
    /// by name or symbol** in the same bar public Swap's
    /// For searches in. What comes back is shielded as any token is.
    private var buyList: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            TextField(String(localized: "Search"), text: $buySearch,
                      prompt: Text("Search").foregroundStyle(DS.textTertiary))
                .dsText(.body20)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .moveFieldBar()
                .task(id: buySearch) { await findBuys() }
            MoveTokenGrid(places: [MoveTokenPlace(id: "railgun", title: "Railgun", group: String(localized: "Private"), choices: shownBuys.map { b in
                MoveTokenChoice(id: b.contract, symbol: b.symbol, network: "Ethereum", badge: MoveSentence.networkMark(chainId: 1),
                                // Railgun's line above names the network.
                                line: "", picked: b == move.buy) {
                    withAnimation(DS.Motion.standard) { move.buy = b; open = .amount }
                    move.amountChanged()
                }
            // Private over Railgun's line, as Send's Token list.
            }, mark: "brand-railgun", word: "Ethereum")], folds: true, allOpen: !buySearch.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Railgun's seven with nothing typed; what Uniswap's list finds, typed.
    private var shownBuys: [RailgunMove.Buy] {
        let term = buySearch.trimmingCharacters(in: .whitespaces)
        // Never the token being sold.
        return term.isEmpty ? move.buyChoices : buyFound.filter { $0.contract.lowercased() != move.holding?.contract.lowercased() }
    }

    /// Uniswap's list on Ethereum, by what is typed, after a pause; only
    /// tokens on the list, so a look-alike is never offered unasked.
    private func findBuys() async {
        let term = buySearch.trimmingCharacters(in: .whitespaces)
        guard !term.isEmpty else { buyFound = []; return }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        let listed = await YourAccountTokens.list(YourAccountOp.ethereum, term: term)
        guard !Task.isCancelled, term == buySearch.trimmingCharacters(in: .whitespaces) else { return }
        buyFound = listed.filter(\.onList).compactMap { l in
            guard let contract = l.token.contract else { return nil }
            return RailgunMove.Buy(contract: contract, symbol: l.token.symbol, decimals: l.token.decimals)
        }.prefix(24).map { $0 }
    }

    /// $10 · Half · All: each types its amount, exact;
    /// a choice that would be under the floor, or more than you have, is
    /// not drawn.
    /// **ONE CONTROL, AS ROUND-UPS' (user, 2026-11-10: "the design needs to
    /// match how we do roundups").** Its halves share the row's width, 4 pt
    /// apart, each a `Chip` that fills, the pick crossfading
    /// (`MoveSecurity.RoundUpStepPick`'s anatomy), never small pills on the left.

    private func chipWord(_ pick: RailgunMove.Pick) -> String {
        switch pick {
        case .floor: RailgunMove.floorText
        case .quarter: "25%"
        case .half: "50%"
        case .all: String(localized: "Max")
        }
    }

    /// What your private balance holds on Railgun, as Move's one token list.
    private var tokens: some View {
        MoveTokenGrid(places: [MoveTokenPlace(id: "railgun-held", choices: move.holdings.map { h in
            MoveTokenChoice(id: h.id, symbol: h.symbol, network: "Ethereum", badge: MoveSentence.networkMark(chainId: 1),
                            sub: RailgunHoldings.figure(h.units, decimals: h.decimals), picked: h == move.holding) {
                withAnimation(DS.Motion.standard) { move.pick(h); open = .amount }
            }
        })])
    }

    /// The picked token is under Railgun's floor: the floor and your figure.
    /// **THE FOOT SAYS WHY IT CAN'T ACT:** said where the act
    /// would be, amber, while the keys are down; typing, the field says it.
    private var blocked: String? {
        guard open != .amount, move.stage == .ready else { return nil }
        if move.pickedUnder != nil { return String(localized: "\(RailgunMove.floorText) or more") }
        guard let h = move.holding,
              MoveFieldNote.against(typed: move.amount, have: MoveFieldNote.plain(units: h.units, decimals: h.decimals), symbol: h.symbol)?.ink == DS.attentionInk
        else { return nil }
        return String(localized: "More than you have")
    }

    private var underWords: String? {
        guard let usd = move.pickedUnder, let h = move.holding else { return nil }
        return String(localized: "Railgun takes \(RailgunMove.floorText) or more. Your \(h.symbol) is \(RailgunMove.usd(usd)).")
    }

    // MARK: - The foot

    private var ready: Bool {
        move.stage == .ready && move.amountOK && !DemoMode.isActive
            && (!move.toSomeoneElse || move.viaFresh || ((move.quote != nil || move.transferPlan != nil) && move.feeWords != nil))
            && (move.mode != .swap || (move.swapPlan != nil && (move.viaFresh || move.feeWords != nil)))
    }

    @Environment(\.moveBack) private var back
    @Environment(\.makesPrivate) private var makesPrivate
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// Private once Railgun has screened what this token has coming in.
    @State private var screened = false
    /// What of it was already waiting before this went, in base units.
    @State private var waitingBefore: Decimal = 0

    private var waitingNow: Decimal {
        guard let contract = move.holding?.contract.lowercased() else { return 0 }
        return RailgunHoldings.shared.pendingShown.filter { $0.contract.lowercased() == contract }
            .reduce(0) { $0 + (Decimal(string: $1.pending) ?? 0) }
    }

    private var moment: MakePrivateMoment? {
        guard makesPrivate, move.mode == .deposit else { return nil }
        let phase: MakePrivateMoment.Phase = switch move.stage {
        case .working: .working
        // Not seen on Ethereum yet is not gone.
        case .done where !move.unseen: screened ? .inside : .sent
        default: .rest
        }
        return MakePrivateMoment(place: .railgun, symbol: move.holding?.symbol ?? "", steps: steps, phase: phase,
                                 sender: YourAccountKey.address)
    }

    /// Asked while the page stands: seen waiting on top of what already was,
    /// then nothing waits. An older deposit clearing is not this one.
    private func watchScreening() async {
        guard makesPrivate, move.mode == .deposit, isDone, !move.unseen, !DemoMode.isActive else { return }
        var seen = false
        var asked = Date()
        while !Task.isCancelled {
            let waiting = waitingNow
            if waiting > waitingBefore { seen = true } else if seen, waiting == 0 { screened = true; return }
            try? await Task.sleep(for: .seconds(10))
            if Date().timeIntervalSince(asked) > 120 {
                asked = Date()
                await RailgunHoldings.shared.refresh(force: true)
            }
        }
    }

    /// **RAILGUN'S DECK (as Earn's).**
    private var deck: some View {
        MoveReceiptDeck(title: makesPrivate ? MakePrivateChat.title : move.mode == .swap ? String(localized: "Swap") : String(localized: "Send"),
                        inTray: inTray, backDisabled: move.acting, paper: open == nil && (picking || move.acting || isDone) && !move.amount.isEmpty && !(move.toPrivate && move.recipient == nil),
                        stamp: isDone ? (move.mode == .swap ? String(localized: "Swapped") : String(localized: "Sent")) : nil, back: {
            withAnimation(DS.Motion.standard) {
                if picking, let step = trail.before(open) { open = step } else { open = nil; back?() }
            }
        }, lead: move.canAddAnother ? AnyView(addAnotherWord) : nil, folding: folding, moment: moment, lines: {
            // **THE LINES STAND WHILE IT GOES, AS PUBLIC SEND'S.**
            if picking || move.acting || isDone {
                MoveReceiptSteps(steps: steps, disabled: !picking)
            }
        }, content: {
                Group {
                    if open == .amount, picking {
                        MoveDeckKeys {
                            // The quick amounts are the keys' top row.
                            let quick = RailgunMove.Pick.allCases.compactMap { p in move.amount(for: p).map { (p, $0) } }
                            if !quick.isEmpty {
                                MoveQuickKeys(keys: quick.map { p, value in
                                    p == .floor ? MoveQuickKeys.Key(id: value, word: chipWord(p), on: move.amount == value) { inDollars = false; move.amount = value; withAnimation(DS.Motion.standard) { open = nil } }
                                        : MoveQuickKeys.Key.share(p == .quarter ? 25 : p == .half ? 50 : 100, on: move.amount == value) { inDollars = false; move.amount = value; withAnimation(DS.Motion.standard) { open = nil } }
                                })
                            }
                            MoveKeypad(text: inDollars
                                           ? Binding(get: { dollars }, set: {
                                               dollars = $0
                                               move.amount = MoveDollars.units(fromUSD: $0, price: move.holding?.price,
                                                                               places: min(move.holding?.decimals ?? 6, 6))
                                           })
                                           : $move.amount,
                                       places: inDollars ? 2 : min(move.holding?.decimals ?? 6, 6),
                                       keyHeight: MoveSentence.bigKeyHeight, big: true)
                        }
                    } else if open == .token, picking {
                        listBody { tokens }
                    } else if open == .buy, picking {
                        listBody { buyList }
                    } else if open == .note, picking {
                        listBody { noteField.frame(minHeight: 48) }
                    } else if open == .recipient, picking {
                        listBody { nextRecipients }
                    } else if picking, !isDone {
                        listBody {
                            VStack(alignment: .leading, spacing: DS.Space.s2) {
                                if move.stage == .quoting { costLine.frame(maxWidth: .infinity, alignment: .leading) }
                                if !lineInDeck { line }
                                MoveSendWarnings(check: check) { known in
                                    withAnimation(DS.Motion.standard) { move.recipient = known }
                                    DSHaptic.selection()
                                    move.amountChanged()
                                }
                                receipt
                            }
                        }
                    } else {
                        // Reading, working, done: with no lines over it,
                        // the sentence says where it stands.
                        MoveDeckStatus(linesStand: move.acting || isDone, sentence: { sentence }) {
                            if let run = stepsRun {
                                PrivateStepRows(run: run, confirmed: move.unlockedFirst ? String(localized: "Confirmed with Face ID") : nil)
                                    .transition(.opacity)
                            }
                            if !lineInDeck { line }
                        }
                    }
                }
        }, word: { footWord })
        .animation(DS.Motion.standard, value: open)
        // Ready, working, done and failed cross over as public Send's do:
        // set bare in the model, they cut (2026-12-08).
        .animation(DS.Motion.standard, value: move.acting)
        .animation(DS.Motion.standard, value: isDone)
        .animation(DS.Motion.standard, value: failedNow)
    }

    private var failedNow: Bool { if case .failed = move.stage { true } else { false } }

    private func listBody<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        let body = content()
        return MoveDeckScroll { body }
    }

    /// Where it goes (back to Send's recipients), the token, what a swap
    /// buys, the amount, and the note to a private address.
    private var steps: [MoveDeckStep] {
        var out: [MoveDeckStep] = []
        // **THE SENTENCE'S WORDS ARE THE LINES.**
        switch move.mode {
        case .deposit:
            out.append(MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: "Railgun", glyph: "lock.fill") { leave(.pickRecipient) })
        case .takeBack:
            out.append(MoveDeckStep(id: "from", word: String(localized: "From"), answered: true, value: "Railgun", glyph: "lock.fill") { leave(.switchOff) })
            // A Railgun address you saved is said by its name.
            // The name keeps the address's tail, to check by (as the chip does).
            // So is a public address you saved (2026-12-15): picking ana.eth read "...ba72".
            let to = move.toPrivate || move.toSomeoneElse ? Self.said(move.recipient ?? "") : String(localized: "Your public account")
            if move.pays.isEmpty {
                out.append(MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: to,
                                        face: move.recipient ?? YourAccountDemo.shownAddress) {
                    leave(.pickRecipient)
                })
            } else {
                // The payments Add another kept, each with its × (as Aztec's).
                let symbol = move.holding?.symbol ?? ""
                for pay in move.pays {
                    out.append(MoveDeckStep(id: "pay-\(pay.id.uuidString)", word: String(localized: "To"), answered: true,
                                            value: "\(Self.said(pay.recipient)) · \(MoveSentence.grouped(pay.amount)) \(symbol)",
                                            remove: { withAnimation(DS.Motion.standard) { move.removePay(pay.id) } },
                                            face: pay.recipient) {})
                }
                out.append(MoveDeckStep(id: "to", word: String(localized: "And"), on: open == .recipient,
                                        answered: move.recipient != nil, value: move.recipient.map(Self.said),
                                        face: move.recipient) { toggle(.recipient) })
            }
        case .swap:
            break
        }
        // A swap is made inside Railgun, both sides: the place's mark is each
        // one's badge, never "From · Ethereum" (walked 2026-12-15).
        let inside = MoveReceiptSteps.placeMarks["Railgun"]
        let held = move.holding.map { MoveRowMark(token: $0.symbol, network: move.mode == .swap ? inside : MoveSentence.networkMark(chainId: 1)) }
        // A swap's two sides are From and To, as public Swap's.
        out.append(MoveDeckStep(id: "token", word: move.mode == .swap ? String(localized: "From") : String(localized: "Token"),
                                on: open == .token, answered: move.holding != nil,
                                value: move.holding.map { move.mode == .swap ? $0.symbol : "\($0.symbol) · Ethereum" }, mark: held) { toggle(.token) })
        if move.mode == .swap {
            out.append(MoveDeckStep(id: "buy", word: String(localized: "To"), on: open == .buy, answered: move.buy != nil,
                                    value: move.buy.map(\.symbol),
                                    mark: move.buy.map { MoveRowMark(token: $0.symbol, network: inside) }) { toggle(.buy) })
        }
        out.append(MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: open == .amount,
                                answered: !move.amount.isEmpty,
                                value: open == .amount && inDollars ? "$" + (dollars.isEmpty ? "0" : MoveSentence.grouped(dollars))
                                    : move.amount.isEmpty ? (open == .amount ? "0 \(move.holding?.symbol ?? "")" : nil)
                                    : "\(MoveSentence.grouped(move.amount)) \(move.holding?.symbol ?? "")",
                                // The floor is a rule no menu shows: under Amount.
                                // Under it, the foot says so instead.
                                note: move.mode == .deposit && open != .amount && move.pickedUnder == nil && RailgunMove.floorUSD > 0
                                    ? String(localized: "\(RailgunMove.floorText) or more") : nil,
                                accessory: move.holding.flatMap { h in
                                    guard (h.price ?? 0) > 0, !MoveSentence.isDollar(symbol: h.symbol) else { return nil }
                                    return AnyView(MoveUnitFlip(symbol: h.symbol, dollars: inDollars, tokens: move.amount, price: h.price) { on in
                                        withAnimation(DS.Motion.standard) {
                                            inDollars = on
                                            if on { dollars = MoveDollars.usd(from: move.amount, price: h.price) }
                                        }
                                    })
                                },
                                fieldNote: underWords.map { (text: $0, ink: DS.attentionInk) } ?? move.holding.flatMap { h in
                                    // Kept payments are spoken for: what is left is what this line has.
                                    let left = max((Decimal(string: h.units) ?? 0) - move.paysUnits, 0)
                                    let against = MoveFieldNote.against(typed: move.amount, have: MoveFieldNote.plain(units: NSDecimalNumber(decimal: left).stringValue, decimals: h.decimals),
                                                                        symbol: h.symbol)
                                    // Typed in dollars, the token it works out to.
                                    if inDollars, !move.amount.isEmpty, against?.ink != DS.attentionInk {
                                        return (text: "≈ \(move.amount) \(h.symbol)", ink: DS.textSecondary)
                                    }
                                    return against
                                }, warn: blocked != nil,
                                cover: MovePrivateCover.working(from: move.mode != .deposit, to: move.mode != .takeBack || move.toPrivate, stage: move.stageWords, done: move.isDone),
                                slip: slipWords) { toggle(.amount) })
        if move.toPrivate {
            out.append(MoveDeckStep(id: "note", word: String(localized: "Note"), on: open == .note,
                                    answered: !move.note.isEmpty, value: move.note.isEmpty ? nil : move.note) { toggle(.note) })
            // **NAME IT BEFORE IT GOES:** a send to someone
            // leaves its sheet once Face ID answers, so the receipt asks too.
            if let address = unsavedRecipient {
                out.append(MoveDeckStep(id: "name", word: String(localized: "Name"), answered: false, value: String(localized: "Save"), glyph: "person.crop.circle.badge.plus") {
                    savingName = ""
                    saving = address
                })
            }
        }
        return out
    }

    /// The slip's figure: what leaves, every payment kept in it.
    private var slipWords: MoveSlipWords? {
        guard let h = move.holding else { return nil }
        if move.mode == .swap {
            return .swap(gets: move.getsWords, buys: move.buy?.symbol, paying: move.amount, h.symbol, price: h.price)
        }
        let total = move.pays.reduce(Decimal(string: move.amount) ?? 0) { $0 + (Decimal(string: $1.amount) ?? 0) }
        return .tokens(move.pays.isEmpty ? move.amount : NSDecimalNumber(decimal: total).stringValue, h.symbol, price: h.price)
    }

    /// An address as a line says it: its name and tail, or its tail.
    private static func said(_ address: String) -> String {
        AddressBook.shared.name(for: address).map { "\($0) · \(AddressTail.short(address))" } ?? YourAccount.short(address)
    }

    /// **ADD ANOTHER IN THE FOOT, BESIDE BACK (as Aztec's).**
    private var addAnotherWord: some View {
        MoveAddAnotherWord(hint: Text("Keeps this payment in the send and starts the next one")) {
            withAnimation(DS.Motion.standard) { move.addAnother(); typedNext = ""; open = .recipient }
            DSHaptic.selection()
        }
    }

    /// The next person: your saved Railgun addresses, then the field and
    /// Paste. A 0zk only: one proof pays inside Railgun.
    @ViewBuilder private var nextRecipients: some View {
        let q = typedNext.trimmingCharacters(in: .whitespaces).lowercased()
        let taken = Set(move.pays.map { $0.recipient.lowercased() })
        let saved = RailgunSwap.isPrivateAddress(q) ? [] : AddressBook.shared.railgunAccounts
            .filter { !taken.contains($0.address.lowercased()) && (q.isEmpty || $0.name.lowercased().contains(q)) }
            .prefix(20)
        ForEach(Array(saved), id: \.address) { e in
            Button { takeNext(e.address) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: e.name).dsText(MoveSentence.choiceRung).foregroundStyle(DS.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text(verbatim: "Railgun · " + AddressTail.short(e.address)).dsText(.body20).foregroundStyle(DS.textSecondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, minHeight: MoveDeck.rowHeight, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
        }
        if nextRefused {
            Text("That isn't a Railgun address").dsText(.body20).foregroundStyle(DS.attentionInk)
                .padding(.top, DS.Space.s2)
        }
        TextField(text: $typedNext, prompt: Text(verbatim: "0zk…").foregroundStyle(DS.textTertiary)) { Text("Address") }
            .dsText(.body20)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .movePaste(typedNext.isEmpty, ink: DS.moveInk) { takeNext(UIPasteboard.general.string ?? "") }
            .moveFieldBar()
            .padding(.vertical, DS.Space.s1)
            .onSubmit { takeNext(typedNext) }
            .onChange(of: typedNext) { nextRefused = false }
    }

    /// Typed and submitted, or pasted, and not a 0zk.
    @State private var nextRefused = false

    private func takeNext(_ raw: String) {
        let address = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let taken = move.pays.contains { $0.recipient.lowercased() == address.lowercased() }
        guard RailgunSwap.isPrivateAddress(address), !taken else {
            typedNext = address
            nextRefused = true
            DSHaptic.failure()
            return
        }
        nextRefused = false
        typedNext = ""
        move.setNext(address)
        withAnimation(DS.Motion.standard) { open = .amount }
        DSHaptic.selection()
    }

    /// The Railgun address this send pays, if the book has no name for it.
    private var unsavedRecipient: String? {
        guard move.toPrivate, let address = move.recipient, AddressBook.shared.entry(for: address) == nil else { return nil }
        return address
    }

    /// **THE FOOT'S ONE WORD.**
    @ViewBuilder private var footWord: some View {
        switch move.stage {
        case .done:
            MoveFootWord(word: String(localized: "Done")) {
                MoveDone.fold(inTray: inTray, reduceMotion: reduceMotion, folding: $folding, chrome: chrome) { leave(.switchOff) }
            }
        case .failed:
            MoveFootWord(word: String(localized: "Try again")) { Task { await move.read() } }
        case .reading, .nothing:
            EmptyView()
        case .needsFees:
            // It spends ETH: money moves on a hold, as every other act (2026-12-08).
            MoveHoldWord(word: DemoMode.isActive ? String(localized: "Not in the demo") : String(localized: "Hold to add ETH for fees"),
                         enabled: !DemoMode.isActive) {
                Task { await move.addFees() }
            }
        case .working:
            MoveFootWord(word: footVerb, ink: DS.textSecondary,
                         glyph: footVerb == String(localized: "Confirm with Face ID") ? "faceid" : nil)
        case _ where blocked != nil:
            MoveFootWord(word: blocked ?? "", ink: DS.attentionInk)
        case .ready where move.toPrivate && move.recipient == nil:
            MoveFootWord(word: String(localized: "Choose an address"), asks: true) { toggle(.recipient) }
        case .ready where move.amount.isEmpty:
            // **THE FOOT NAMES WHAT IS MISSING, as public Send's
            // does:** never a grey act that says nothing. The demo too:
            // "Not in the demo" waits until there is an amount to hold on.
            MoveFootWord(word: String(localized: "Choose an amount"), asks: true) { toggle(.amount) }
        default:
            MoveHoldWord(word: DemoMode.isActive ? String(localized: "Not in the demo")
                            : move.mode == .swap ? String(localized: "Hold to swap")
                            : moment == nil ? check.holdWord : MakePrivateMoment.holdWord,
                         ink: check.holdInk(DS.moveInk), enabled: ready && check.covers(payee), hides: moment != nil) {
                open = nil
                move.onAway = inTray ? { chrome.moveTray = false } : nil
                // Making money private stays to its end, which is worth seeing.
                if moment != nil { move.onAway = nil; waitingBefore = waitingNow }
                Task { await move.run() }
            }
            // A warning that lands mid-hold starts the hold again.
            .id(check.holdID)
        }
    }

    private var footVerb: String {
        if case .working(let words) = move.stage { return words }
        return move.mode == .swap ? String(localized: "Swap") : String(localized: "Send")
    }


}
