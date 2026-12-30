import SwiftData
import SwiftUI

/// **SWAP INSIDE PRIVACY POOLS (2026-12-14), from Swap's own From list.** One
/// private balance for another: From is the row you picked, To the pool's
/// other two tokens, Amount on Move's keys, then what you get, what the
/// relayer and LI.FI keep, and that the swapped money waits for 0xBow again.
/// Move's deck, as Tacit's and Railgun's private swaps (`PoolsSwap`).
struct PoolsSwapSheet: View {
    /// ETH, USDC or USDT.
    let from: String
    var leave: (() -> Void)? = nil
    /// Swap · Sweep in the title's place, as Swap's own page draws it.
    var header: AnyView? = nil

    @Bindable private var swap = PoolsSwap.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(ShellChrome.self) private var chrome
    private enum Blank { case to, amount }
    @State private var open: Blank? = .to
    @State private var to: String?
    @State private var amount = ""
    @State private var inDollars = false
    @State private var dollars = ""

    /// `wanted`: the To picked before From, kept where the pool holds it.
    init(from: String, wanted: String? = nil, leave: (() -> Void)? = nil, header: AnyView? = nil) {
        self.from = from
        self.leave = leave
        self.header = header
        let kept = PoolsSwap.buys(from).first { $0.symbol == wanted }?.symbol
        _to = State(initialValue: kept)
        _open = State(initialValue: kept == nil ? .to : .amount)
    }

    private var store: PrivateMoneyStore { .shared }
    private var pool: PrivacyNetwork.YieldPool? { PoolsSwap.pool(from) }
    private var price: Double? { store.shownPrices[from.lowercased()] }
    private var places: Int { min(pool?.underlyingDecimals ?? 6, 8) }
    private var have: String { PoolsSwap.have(from) }
    /// The whole balance as typed text, every place of it, so Max is all of it.
    private var haveText: String { share(100) }

    private var units: String? { pool.flatMap { PrivateMoney.baseUnits(amount, decimals: $0.underlyingDecimals) } }
    private var over: Bool {
        guard let u = units.flatMap({ Decimal(string: $0) }), let h = Decimal(string: have) else { return false }
        return u > h
    }
    private var quote: PoolsSwap.Quote? { swap.shows(from: from, to: to, amount: amount) ? swap.quote : nil }

    private func share(_ percent: Int) -> String {
        guard let pool, let held = Decimal(string: have), held > 0 else { return "0" }
        let part = PrivateMoney.plain(held * Decimal(percent) / 100)
        guard let whole = Decimal(string: part) else { return "0" }
        return NSDecimalNumber(decimal: whole * Decimal(sign: .plus, exponent: -pool.underlyingDecimals, significand: 1)).stringValue
    }

    var body: some View {
        MoveReceiptDeck(title: String(localized: "Swap"), inTray: true, backDisabled: swap.busy, paper: open == nil && to != nil && !amount.isEmpty,
                        stamp: swap.step == .done ? String(localized: "Swapped") : nil, back: close,
                        header: header, lines: {
            MoveReceiptSteps(steps: steps, disabled: swap.busy)
        }, content: {
            Group {
                if open == .to, !swap.busy {
                    MoveDeckScroll { buyList }
                } else if open == .amount, !swap.busy {
                    keypad
                } else {
                    MoveDeckScroll { receipt }
                }
            }
        }, word: { foot })
        .animation(DS.Motion.standard, value: open)
        .task(id: "\(to ?? "")|\(amount)") {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled, !swap.busy, let to, units != nil, !over else { return }
            await swap.quote(from: from, to: to, amount: amount)
        }
        // The account opens while you choose, so Hold asks Face ID and proves
        // at once (`PrivateOnEthereum.prewarm`).
        .task {
            guard !DemoMode.isActive else { return }
            await PrivateOnEthereum.prewarm()
        }
        .onAppear {
            swap.reset()
            chrome.moveTall = true
            swap.onAway = chrome.moveTray ? { chrome.moveTray = false } : nil
            #if DEBUG || TESTS
            if let draft = UserDefaults.standard.string(forKey: "poolsSwapDraft")?.split(separator: ":"), draft.count == 2 {
                to = String(draft[0]); amount = String(draft[1]); open = nil
            }
            #endif
        }
    }

    private func close() {
        withAnimation(DS.Motion.standard) { if let leave { leave() } else { dismiss() } }
    }

    private var steps: [MoveDeckStep] {
        [
            MoveDeckStep(id: "token", word: String(localized: "From"), answered: true, // Both sides are inside Privacy Pools, its mark the badge, as
                         // Railgun's swap (2026-12-15): never "From · Ethereum".
                         value: from,
                         mark: MoveRowMark(token: from, network: MoveReceiptSteps.placeMarks["Privacy Pools"])) { close() },
            MoveDeckStep(id: "buy", word: String(localized: "To"), on: open == .to, answered: to != nil,
                         value: to,
                         mark: to.map { MoveRowMark(token: $0, network: MoveReceiptSteps.placeMarks["Privacy Pools"]) }) { toggle(.to) },
            MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: open == .amount, answered: !amount.isEmpty,
                         value: inDollars ? (dollars.isEmpty ? "" : "$\(dollars)") : (amount.isEmpty ? "" : "\(amount) \(from)"),
                         accessory: price == nil ? nil : AnyView(MoveUnitFlip(symbol: from, dollars: inDollars, tokens: amount, price: price) { on in
                             withAnimation(DS.Motion.standard) {
                                 inDollars = on
                                 if on { dollars = MoveDollars.usd(from: amount, price: price) }
                             }
                         }),
                         fieldNote: MoveFieldNote.against(typed: amount, have: haveText, symbol: from),
                         warn: over, slip: .swap(gets: gets, buys: to, paying: amount, from, price: price)) { toggle(.amount) },
        ]
    }

    private func toggle(_ blank: Blank) {
        DSHaptic.selection()
        withAnimation(DS.Motion.standard) { open = open == blank ? nil : blank }
    }

    private var buyList: some View {
        MoveTokenGrid(places: [MoveTokenPlace(id: "pools", title: "Privacy Pools", group: String(localized: "Private"),
                                              choices: PoolsSwap.buys(from).map { b in
            MoveTokenChoice(id: b.symbol, symbol: b.symbol, network: "Ethereum", badge: MoveSentence.networkMark(chainId: 1),
                            line: "", picked: b.symbol == to) {
                withAnimation(DS.Motion.standard) {
                    to = b.symbol
                    open = amount.isEmpty ? .amount : nil
                }
            }
        }, mark: "brand-privacy-pools", word: "Ethereum")], folds: true)
    }

    private var keypad: some View {
        MoveDeckKeys {
            MoveQuickKeys(keys: MoveQuickKeys.shares.map { p in
                let text = share(p)
                return .share(p, on: have != "0" && amount == text) {
                    inDollars = false
                    amount = text
                    withAnimation(DS.Motion.standard) { open = nil }
                }
            }, disabled: have == "0")
            MoveKeypad(text: inDollars ? Binding(get: { dollars }, set: {
                           dollars = $0
                           amount = MoveDollars.units(fromUSD: $0, price: price, places: places)
                       }) : $amount,
                       places: inDollars ? 2 : places, keyHeight: MoveSentence.bigKeyHeight, big: true)
        }
    }

    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            MoveDeckFacts(facts: facts)
            if let why = failure ?? quote?.refused {
                Text(verbatim: why).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var failure: String? {
        if case .failed(let why) = swap.step { return why }
        return nil
    }

    /// Dollars to the cent; the least rounds down with it.
    private func figure(_ units: String, _ b: PrivacyNetwork.YieldPool) -> String {
        let shown = PrivateMoney.number(units, decimals: b.underlyingDecimals, places: b.native ? 5 : 2) ?? ""
        return "\(shown) \(b.symbol)"
    }

    /// What comes back, as quoted: the slip's own figure.
    private var gets: String? {
        guard let q = quote, let to, let b = PoolsSwap.pool(to) else { return nil }
        return "≈ " + figure(q.gets, b)
    }

    private var facts: [MoveDeckFacts.Fact] {
        guard let q = quote, let a = pool, let to, let b = PoolsSwap.pool(to) else { return [] }
        func money(_ units: String, _ p: PrivacyNetwork.YieldPool) -> String {
            let usd = PoolsSwap.value(units, p).flatMap { v in store.shownPrices[p.symbol.lowercased()].map { $0 * v } }
            return usd.map(WalletValue.exactMoney) ?? PrivateMoney.figure(units, decimals: p.underlyingDecimals, symbol: p.symbol)
        }
        var out: [MoveDeckFacts.Fact] = [
            .init(name: String(localized: "At least"), value: figure(q.atLeast, b), lead: .token(b.symbol)),
            .init(name: String(localized: "Sending fee"), value: money(q.fee, a), lead: .token(a.symbol)),
        ]
        if let under = q.under, under > 0 {
            let percent = (under * 100).formatted(.number.precision(.fractionLength(0...1)))
            out.append(.init(name: String(localized: "Swap cost, by LI.FI"), value: "\(percent)%",
                             ink: under > PoolsSwap.lifiFee + SwapPriceCheck.warnsPast ? DS.attentionInk : DS.textPrimary, lead: .symbol("dollarsign")))
        } else {
            out.append(.init(name: String(localized: "LI.FI"), value: "0.25%", lead: .symbol("dollarsign")))
            if q.under == nil { out.append(.init(name: String(localized: "Price"), value: String(localized: "Not checked"), lead: .none)) }
        }
        out.append(.init(name: String(localized: "Ready"), value: String(localized: "once Privacy Pools approves it"), lead: .symbol("clock.fill")))
        return out
    }

    @ViewBuilder private var foot: some View {
        switch swap.step {
        case .opening:
            MoveFootWord(word: String(localized: "Confirm with Face ID"), ink: DS.textSecondary)
        case .preparing:
            MoveFootWord(word: String(localized: "Preparing…"), ink: DS.textSecondary)
        case .proving:
            MoveFootWord(word: DeviceWord.proving, ink: DS.textSecondary)
        case .sending:
            MoveFootWord(word: String(localized: "Swapping on Ethereum"), ink: DS.textSecondary)
        case .done:
            MoveFootWord(word: String(localized: "Done")) { close() }
        case .failed:
            MoveFootWord(word: String(localized: "Try again")) {
                guard let to else { return }
                Task { await swap.quote(from: from, to: to, amount: amount) }
            }
        case .ready, .quoting:
            if to == nil {
                MoveFootWord(word: String(localized: "Choose a token"), asks: true) { open = .to }
            } else if units == nil {
                MoveFootWord(word: String(localized: "Type an amount"), ink: DS.textSecondary)
            } else if over {
                MoveFootWord(word: String(localized: "More than your private balance"), ink: DS.attentionInk)
            } else if let quote {
                MoveHoldWord(word: String(localized: "Hold to swap"), enabled: quote.refused == nil && !DemoMode.isActive) {
                    Task { await swap.swap(context: context) }
                }
            } else {
                MoveFootWord(word: String(localized: "Reading the price…"), ink: DS.textSecondary)
            }
        }
    }
}
