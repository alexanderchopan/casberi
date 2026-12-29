import SwiftUI

/// SWAP INSIDE STARFISH, from Swap's own From list and a Starfish token's
/// page. From is the token you picked, To the other two Starfish swaps, Amount
/// on Move's keys, then what you get and what it costs. The same page as the
/// swap inside Privacy Pools (`PoolsSwapSheet`); what it does is
/// `StarfishSwap`'s.
struct StarfishSwapSheet: View {
    /// ETH, DAI or wstETH.
    let from: String
    var leave: (() -> Void)? = nil
    /// Swap · Sweep in the title's place, as Swap's own page draws it.
    var header: AnyView? = nil

    @Bindable private var swap = StarfishSwap.shared
    @Bindable private var starfish = TacitStarfish.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.moveBack) private var moveBack
    @Environment(ShellChrome.self) private var chrome
    private enum Blank { case to, amount }
    @State private var open: Blank?
    /// What this page has asked, for Back (`MoveStepTrail`).
    @State private var trail = MoveStepTrail<Blank>()
    @State private var to: String?
    @State private var amount = ""
    @State private var inDollars = false
    @State private var dollars = ""

    /// `wanted`: the To picked before From, kept where Starfish swaps it.
    init(from: String, wanted: String? = nil, leave: (() -> Void)? = nil, header: AnyView? = nil) {
        self.from = from
        self.leave = leave
        self.header = header
        let kept = StarfishSwap.buys(from).first { $0 == wanted }
        _to = State(initialValue: kept)
        _open = State(initialValue: kept == nil ? .to : .amount)
    }

    private var coSigner: String? { YourAccountFacts.coSigners.first }
    private var held: Double { starfish.held(from) }
    private var price: Double? { TacitStarfish.price(from) }
    private var units: UInt64? { StarfishSwap.units(amount) }
    private var over: Bool { units.map { Double($0) / 1e8 > held + 1e-9 } ?? false }
    private var quote: StarfishSwap.Quote? { swap.shows(from: from, to: to, amount: amount) ? swap.quote : nil }
    /// Starfish's fee leaves on top, so Max leaves room for it.
    private var most: Double { max(0, held - (starfish.terms?.spend[from] ?? 0) * 1.3) }

    var body: some View {
        MoveReceiptDeck(title: String(localized: "Swap"), inTray: true, backDisabled: swap.busy, paper: open == nil && to != nil && !amount.isEmpty,
                        stamp: swap.step == .done ? String(localized: "On its way") : nil, back: {
            if swap.step != .done, let step = trail.before(open) { withAnimation(DS.Motion.standard) { open = step } } else { close() }
        },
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
        .onChange(of: open, initial: true) { _, now in trail.opened(now) }
        .task(id: "\(to ?? "")|\(amount)") {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled, !swap.busy, swap.step != .done, let to, units != nil, !over else { return }
            await swap.quote(from: from, to: to, amount: amount)
        }
        .task { await starfish.readTerms() }
        .onAppear {
            swap.reset()
            chrome.moveTall = true
            swap.onAway = chrome.moveTray ? { chrome.moveTray = false } : nil
            #if DEBUG || TESTS
            if let draft = UserDefaults.standard.string(forKey: "starfishSwapDraft")?.split(separator: ":"), draft.count == 2 {
                to = String(draft[0]); amount = String(draft[1]); open = nil
            }
            #endif
        }
        .onDisappear {
            swap.onAway = nil
            swap.reset()
            starfish.stopEngineIfIdle()
        }
    }

    private func close() {
        withAnimation(DS.Motion.standard) {
            if let moveBack { moveBack() } else if let leave { leave() } else { dismiss() }
        }
    }

    private var steps: [MoveDeckStep] {
        [
            // Both sides are inside Starfish: Tacit's mark is the badge.
            MoveDeckStep(id: "token", word: String(localized: "From"), answered: true, value: from,
                         mark: MoveRowMark(token: from, network: "brand-tacit")) { close() },
            MoveDeckStep(id: "buy", word: String(localized: "To"), on: open == .to, answered: to != nil, value: to,
                         mark: to.map { MoveRowMark(token: $0, network: "brand-tacit") }) { toggle(.to) },
            MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: open == .amount, answered: !amount.isEmpty,
                         value: inDollars ? (dollars.isEmpty ? "" : "$\(dollars)") : (amount.isEmpty ? "" : "\(amount) \(from)"),
                         accessory: price == nil ? nil : AnyView(MoveUnitFlip(symbol: from, dollars: inDollars, tokens: amount, price: price) { on in
                             withAnimation(DS.Motion.standard) {
                                 inDollars = on
                                 if on { dollars = MoveDollars.usd(from: amount, price: price) }
                             }
                         }),
                         fieldNote: MoveFieldNote.against(typed: amount, have: TacitShieldSheet.maxText(held), symbol: from),
                         warn: over, slip: .swap(gets: gets, buys: to, paying: amount, from, price: price)) { toggle(.amount) },
        ]
    }

    private func toggle(_ blank: Blank) {
        DSHaptic.selection()
        withAnimation(DS.Motion.standard) { open = open == blank ? nil : blank }
    }

    private var buyList: some View {
        MoveTokenGrid(places: [MoveTokenPlace(id: "starfish", title: "Starfish", group: String(localized: "Private"),
                                              choices: StarfishSwap.buys(from).map { b in
            MoveTokenChoice(id: b, symbol: b, network: "Starfish", badge: "brand-tacit", line: "", picked: b == to) {
                withAnimation(DS.Motion.standard) {
                    to = b
                    open = amount.isEmpty ? .amount : nil
                }
            }
        }, mark: "brand-tacit", word: nil)], folds: true)
    }

    private var keypad: some View {
        MoveDeckKeys {
            MoveQuickKeys(keys: MoveQuickKeys.shares.map { p in
                let text = TacitShieldSheet.maxText(most * Double(p) / 100)
                return .share(p, on: most > 0 && amount == text) {
                    inDollars = false
                    amount = text
                    withAnimation(DS.Motion.standard) { open = nil }
                }
            }, disabled: most <= 0)
            MoveKeypad(text: inDollars ? Binding(get: { dollars }, set: {
                           dollars = $0
                           amount = MoveDollars.units(fromUSD: $0, price: price, places: 8)
                       }) : $amount,
                       places: inDollars ? 2 : 8, keyHeight: MoveSentence.bigKeyHeight, big: true)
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

    private var gets: String? {
        guard let q = quote, q.refused == nil, let to else { return nil }
        return "≈ " + TacitStarfish.amountText(q.gets, to)
    }

    /// A cost paid in two tokens is one figure in dollars, or both.
    private func cost(_ a: Double, _ x: String, _ b: Double, _ y: String) -> String {
        if let p = TacitStarfish.price(x), let r = TacitStarfish.price(y) {
            return String(localized: "Up to \(WalletValue.exactMoney(a * p + b * r))")
        }
        return String(localized: "Up to \(TacitStarfish.amountText(a, x) + " + " + TacitStarfish.amountText(b, y))")
    }

    private var facts: [MoveDeckFacts.Fact] {
        guard let q = quote, q.refused == nil, let to else { return [] }
        var out: [MoveDeckFacts.Fact] = [
            .init(name: String(localized: "At least"), value: TacitStarfish.amountText(q.atLeast, to), lead: .token(to)),
            .init(name: String(localized: "Tacit's relay"), value: cost(q.runs, from, q.brings, to), lead: .symbol("bolt.fill")),
            .init(name: String(localized: "Starfish's fee"), value: cost(q.feeOut, from, q.feeIn, to), lead: .symbol("dollarsign")),
        ]
        if let under = q.under {
            if under > SwapPriceCheck.warnsPast {
                out.append(.init(name: String(localized: "Under the market"), value: under.formatted(.percent.precision(.fractionLength(0...1))),
                                 ink: DS.attentionInk, lead: .symbol("chart.line.downtrend.xyaxis")))
            }
        } else {
            out.append(.init(name: String(localized: "Price"), value: String(localized: "Not checked"), lead: .none))
        }
        out.append(.init(name: String(localized: "Arrives"), value: starfish.arrives, lead: .symbol("clock.fill")))
        // Tacit's relay brings it in where it can; else it takes a second hold.
        if !q.brought { out.append(.init(name: String(localized: "Then"), value: String(localized: "You finish it here"), lead: .symbol("2.circle"))) }
        return out
    }

    @ViewBuilder private var foot: some View {
        switch swap.step {
        case .signing:
            MoveFootWord(word: String(localized: "Waiting for your co-signer"), ink: DS.textSecondary)
        case .proving:
            MoveFootWord(word: DeviceWord.proving, ink: DS.textSecondary)
        case .sending:
            MoveFootWord(word: String(localized: "Handing to Starfish"), ink: DS.textSecondary)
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
                MoveFootWord(word: String(localized: "More than you have"), ink: DS.attentionInk)
            } else if let quote {
                MoveHoldWord(word: String(localized: "Hold to swap"), enabled: quote.refused == nil && coSigner != nil && !DemoMode.isActive) {
                    guard let coSigner else { return }
                    Task { await swap.swap(coSigner: coSigner) }
                }
            } else {
                MoveFootWord(word: String(localized: "Reading the price…"), ink: DS.textSecondary)
            }
        }
    }
}
