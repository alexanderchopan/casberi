import Foundation
import SwiftData

/// **ONE PRIVATE BALANCE FOR ANOTHER, INSIDE PRIVACY POOLS (2026-12-14, user:
/// "it's great to have private swaps").** ETH, USDC and USDT: 0xBow's relayer
/// takes your approved notes out, swaps through LI.FI (the one exchange its
/// swap contract allows) and puts what came back into a new note of yours, in
/// one transaction. Your account never appears, and nothing is sent unless the
/// new note is worth at least what the page showed.
///
/// The swapped money is a new deposit, so it waits for 0xBow's approval as
/// every deposit does; the page says so before you hold.
///
/// A model and page of their own (as Tacit's swap), not a third mode of the
/// private send: nothing here has a recipient.
@MainActor @Observable
final class PoolsSwap {
    static let shared = PoolsSwap()
    private init() {}

    enum Step: Equatable {
        case ready, quoting, opening, preparing, proving, sending, done
        case failed(String)
    }

    /// A quote in the tokens' own base units, decimal.
    struct Quote: Equatable {
        /// What leaves your balance, the relayer's fee inside it.
        let spent: String
        /// The relayer's fee, in the token sold.
        let fee: String
        let gets: String
        /// Under it, nothing is sent.
        let atLeast: String
        /// The part of the swapped money the exchange and the price keep,
        /// against DeFiLlama's price; nil where no one else priced it.
        var under: Double?
        var refused: String?
    }

    private(set) var step: Step = .ready {
        didSet { if step != oldValue { Self.follow(step) } }
    }
    private(set) var quote: Quote?
    /// What the quote is for.
    private(set) var from: String?
    private(set) var to: String?
    private(set) var amount = ""
    /// Closes Move once Face ID is given; nil where the page stays.
    var onAway: (() -> Void)?

    // MARK: - What it can swap

    private static var network: PrivacyNetwork { .ethereum }

    static func pool(_ symbol: String) -> PrivacyNetwork.YieldPool? { network.yield.first { $0.symbol == symbol } }

    /// Whether a private `symbol` on `chainId` can be swapped here.
    static func offers(_ symbol: String, chainId: Int = 1) -> Bool {
        PrivateMainnet.on && network.relaySwaps != nil && chainId == network.chainId && pool(symbol) != nil
    }

    /// What `symbol` swaps to, inside the pool.
    static func buys(_ symbol: String) -> [PrivacyNetwork.YieldPool] { network.yield.filter { $0.symbol != symbol } }

    /// The approved balance of `symbol`, base units: the notes, or the demo's.
    static func have(_ symbol: String) -> String {
        let store = PrivateMoneyStore.shared
        return DemoMode.isActive
            ? PrivateMoney.spendable(store.shownNotes, chainId: network.chainId, symbol: symbol, rates: store.rates)
            : store.spendable(chainId: network.chainId, symbol: symbol)
    }

    struct Held { let symbol: String, figure: String, usd: Double? }

    /// The rows Swap's From lists under Privacy Pools.
    static var held: [Held] {
        guard PrivateMainnet.on, network.relaySwaps != nil else { return [] }
        let prices = PrivateMoneyStore.shared.shownPrices
        return network.yield.compactMap { p in
            let units = have(p.symbol)
            guard units != "0", !units.isEmpty else { return nil }
            let whole = value(units, p)
            // The amount alone, as Send's Privacy Pools rows and Swap's
            // Railgun rows under it say theirs: the symbol leads the row
            // ("ETH 0.29 ETH" stood in Swap's From, 2026-12-17 walk).
            return Held(symbol: p.symbol, figure: RailgunHoldings.figure(units, decimals: p.underlyingDecimals),
                        usd: whole.flatMap { w in prices[p.symbol.lowercased()].map { w * $0 } })
        }
    }

    /// Base units as a whole-token number, for dollars only.
    static func value(_ units: String, _ pool: PrivacyNetwork.YieldPool) -> Double? {
        Double(units).map { $0 / pow(10, Double(pool.underlyingDecimals)) }
    }

    var pair: String { "\(from ?? "ETH") → \(to ?? "USDC")" }

    var busy: Bool {
        switch step {
        case .opening, .preparing, .proving, .sending: true
        default: false
        }
    }

    func reset() {
        guard !busy else { return }
        step = .ready; quote = nil; to = nil; amount = ""
    }

    func shows(from: String, to: String?, amount: String) -> Bool {
        self.from == from && self.to == to && self.amount == amount
    }

    // MARK: - The quote

    /// How far the price may fall between the quote and the proof.
    static let room = Decimal(string: "0.995")!

    static func least(_ gets: String) -> String? {
        Decimal(string: gets).map { PrivateMoney.plain($0 * room) }
    }

    /// The relayer's fee is what was spent less what reached the exchange.
    static func fee(spent: String, sold: String) -> String {
        guard let a = Decimal(string: spent), let b = Decimal(string: sold), a > b else { return "0" }
        return PrivateMoney.plain(a - b)
    }

    func quote(from: String, to: String, amount: String) async {
        guard !busy, let a = Self.pool(from), let b = Self.pool(to), a != b,
              let units = PrivateMoney.baseUnits(amount, decimals: a.underlyingDecimals), let hex = PrivateMoney.hex(units) else {
            quote = nil; return
        }
        self.from = from; self.to = to; self.amount = amount
        quote = nil
        step = .quoting
        do {
            var q = try await DemoMode.isActive ? Self.demoQuote(a, b, units) : Self.read(a, b, units: units, hex: hex)
            guard shows(from: from, to: to, amount: amount), !busy else { return }
            switch SwapPriceCheck.verdict(shortfall: q.under, fees: Self.lifiFee) {
            case .refuse(let off): q.refused = SwapPriceCheck.refusal(off, network: "LI.FI")
            default: break
            }
            quote = q
            step = .ready
        } catch is CancellationError {
            return
        } catch {
            guard shows(from: from, to: to, amount: amount), !busy else { return }
            step = .failed(PrivateMove.words(error, network: Self.network))
        }
    }

    /// What LI.FI keeps of every swap.
    static let lifiFee = 0.0025

    private static func isMax(_ units: String, _ a: PrivacyNetwork.YieldPool) -> Bool {
        guard let asked = Decimal(string: units), let held = Decimal(string: have(a.symbol)) else { return false }
        return asked >= held
    }

    private static func read(_ a: PrivacyNetwork.YieldPool, _ b: PrivacyNetwork.YieldPool, units: String, hex: String) async throws -> Quote {
        async let market = prices(a, b)
        let q = try await PrivateOnEthereum.quoteSwap(.init(from: a.underlying, to: b.underlying, amount: hex, upTo: isMax(units, a) ? true : nil))
        let sold = PrivateMoney.decimal(hex: q.sold), gets = PrivateMoney.decimal(hex: q.gets)
        guard let least = least(gets) else { throw PrivateOnEthereum.Failure.noPool }
        let p = await market
        return Quote(spent: units, fee: fee(spent: units, sold: sold), gets: gets, atLeast: least,
                     under: SwapPriceCheck.shortfall(sold: sold, bought: gets, sellDecimals: a.underlyingDecimals,
                                                     buyDecimals: b.underlyingDecimals, sellUSD: p.sell, buyUSD: p.buy))
    }

    private static func prices(_ a: PrivacyNetwork.YieldPool, _ b: PrivacyNetwork.YieldPool) async -> (sell: Double?, buy: Double?) {
        guard let chain = YourAccountOp.appName(YourAccountOp.ethereum) else { return (nil, nil) }
        let found = await DefiLlamaPrices.prices(for: [(chain, a.underlying), (chain, b.underlying)])
        func price(_ c: String) -> Double? {
            found["\(chain)|\(c)"].flatMap { $0.confidence >= DefiLlamaPrices.confidenceFloor ? $0.price : nil }
        }
        return (price(a.underlying), price(b.underlying))
    }

    /// The demo reads nothing: today's shape at the demo's own prices.
    private static func demoQuote(_ a: PrivacyNetwork.YieldPool, _ b: PrivacyNetwork.YieldPool, _ units: String) -> Quote {
        let prices = PrivateMoneyStore.shared.shownPrices
        let pa = prices[a.symbol.lowercased()] ?? 1, pb = prices[b.symbol.lowercased()] ?? 1
        let feeUnits = 0.6 / pa * pow(10, Double(a.underlyingDecimals))
        let net = max((Double(units) ?? 0) - feeUnits, 0)
        let out = net / pow(10, Double(a.underlyingDecimals)) * pa / pb * 0.993 * pow(10, Double(b.underlyingDecimals))
        let gets = PrivateMoney.plain(Decimal(out))
        return Quote(spent: units, fee: PrivateMoney.plain(Decimal(feeUnits)), gets: gets, atLeast: least(gets) ?? gets, under: 0.007)
    }

    // MARK: - The swap

    private static var plan: PrivateSendSteps.Plan {
        PrivateSendSteps.Plan(steps: [.checking, .proving, PrivateSendSteps.Step(
            key: .sent, running: String(localized: "Swapping on Ethereum"), done: String(localized: "Swapped on Ethereum"))])
    }

    /// The slip's run this swap began: a quote that fails has none, and must
    /// not end another move's.
    private static var begun = Date.distantPast

    /// Face ID given, nothing more asks you: the page goes behind and the
    /// slip prints the rest, as every private move's.
    private static func follow(_ step: Step) {
        let steps = PrivateSendSteps.shared
        switch step {
        case .opening:
            steps.forget(.move)
            begun = steps.begin(.move, plan: plan, from: .poolsSwap, swap: true, quiet: true)
        case .preparing:
            if let onAway = shared.onAway, steps.sendAway(from: .poolsSwap, landed: String(localized: "Swapped in Privacy Pools")) { onAway() }
        case .proving: steps.mark(.proving, from: .poolsSwap)
        case .sending: steps.mark(.sent, from: .poolsSwap)
        case .done: steps.finish(from: .poolsSwap, started: begun)
        case .failed(let why): steps.fail(why, from: .poolsSwap, started: begun, complete: true)
        default: break
        }
    }

    func swap(context: ModelContext) async {
        guard !DemoMode.isActive, case .ready = step, let from, let to, let a = Self.pool(from), let b = Self.pool(to),
              let q = quote, q.refused == nil, let hex = PrivateMoney.hex(q.spent), let least = PrivateMoney.hex(q.atLeast) else { return }
        step = .opening
        let began = Date()
        do {
            let (tx, made) = try await PrivateOnEthereum.swap(
                .init(from: a.underlying, to: b.underlying, amount: hex, upTo: Self.isMax(q.spent, a) ? true : nil, atLeast: least), to: b,
                reverted: { [weak self] _, words in if self?.step == .done { self?.step = .failed(words) } },
                step: { [weak self] s in
                    await MainActor.run {
                        switch s {
                        case .opening: self?.step = .opening
                        case .preparing: self?.step = .preparing
                        case .proving: self?.step = .proving
                        case .sending: self?.step = .sending
                        case .relayed: self?.step = .done
                        case .part: break
                        }
                    }
                })
            let paid = PrivateMoney.figure(q.spent, decimals: a.underlyingDecimals, symbol: a.symbol)
            let got = PrivateMoney.figure(PrivateMoney.decimal(hex: made.gets), decimals: b.underlyingDecimals, symbol: b.symbol)
            PrivateActivity.land(hash: tx, title: PrivateMoney.swapTitle(paid: paid, got: got), chainId: Self.network.chainId, context: context)
            step = .done
            await Notifications.outcome(.moveSwapped, id: "pools:" + tx, place: "Privacy Pools",
                                        body: String(localized: "\(got) is waiting for 0xBow's approval"), mark: "Privacy Pools")
        } catch {
            // A lost answer is not a refusal: the relayer may have taken it.
            let maybe = step == .sending && PrivateMove.mayHaveGone(error, since: began)
            let lost = maybe && TorFallback.shared.relayWasRefused(since: began)
            let said = lost ? String(localized: "0xBow's relayer did not answer") : PrivateMove.words(error, network: Self.network)
            let why = maybe ? MoveFailure.words(said, moved: .maybe) : said
            step = .failed(why)
            await Notifications.outcome(.moveFailed, id: "pools:swap:\(Int(Date().timeIntervalSince1970))", place: "Privacy Pools",
                                        body: maybe ? why : String(localized: "Nothing was swapped"), mark: "Privacy Pools")
        }
    }

    /// A swap's own refusals; nil for every other failure's words.
    nonisolated static func words(_ f: PrivacyEngineWire.Failure) -> String? {
        if f.message.contains("LiFi"), f.message.contains("429") {
            return String(localized: "LI.FI is busy. Nothing was swapped: try again later.")
        }
        return switch f.name {
        case "PriceMoved": String(localized: "The price fell. Nothing swapped. Try again.")
        case "SwapRouteUnavailable": String(localized: "LI.FI has no route for this amount right now")
        case "SwapQuoteFailed", "SwapQuoteMismatch": String(localized: "LI.FI did not answer. Nothing was swapped: try again.")
        case "RelayFeeExceedsMax", "NoteTooSmall": String(localized: "Too small: the relayer's fee would take too much of it")
        case "NoSwaps", "NoYieldPool": String(localized: "Privacy Pools has no swap for these two")
        default: nil
        }
    }
}
