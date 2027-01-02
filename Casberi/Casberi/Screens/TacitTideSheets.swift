import SwiftUI

/// **ETH INTO THE TIDE POOL, from Earn · Deposit.** Starfish's Add, for a
/// share of a pair: To the pool, From your ETH, Amount on Move's keys, then
/// what the share is worth and what it cost to get there, and Hold.
struct TacitTideJoinSheet: View {
    let slot: Int
    let leave: () -> Void
    @Bindable private var tide = TacitTide.shared
    @Environment(ShellChrome.self) private var chrome
    @State private var amount = ""
    @State private var inDollars = false
    @State private var dollars = ""
    @State private var keys = true
    /// Whose ETH: yours, or another wallet's.
    @State private var choosing = false
    /// A tick, where getting in gives up enough to ask.
    @State private var ticked = false
    @State private var held: Double?

    private var name: String { TacitTide.pool(slot)?.name ?? "" }
    /// The pair's other token: its price is what a share can lose by.
    private var token: String { name.split(separator: "/").first.map(String.init) ?? name }
    private var price: Double? { TacitAccount.shared.ethPrice }
    private var coSigner: String? { YourAccountFacts.coSigners.first }
    private var busy: Bool { TacitTide.busy(tide.join) }
    /// Max leaves a little ETH for the send's own gas, as Starfish's does.
    private var most: Double { max(0, (held ?? 0) - 0.0005) }
    private var typed: Double? { Double(amount.replacingOccurrences(of: ",", with: ".")) }
    private var tooMuch: Bool { held != nil && (typed ?? 0) > most + 1e-12 }
    private var worth: Double? { if case .quoted(let eth, _) = tide.join { eth } else { nil } }
    /// What going in gives up: Tacit's fee, the pair's price and its swap.
    private var cost: Double { max(0, (typed ?? 0) - (worth ?? 0)) }
    private var costPercent: Int { typed.map { $0 > 0 ? Int((cost / $0 * 100).rounded()) : 0 } ?? 0 }
    private var asks: Bool { worth != nil && costPercent >= 5 }

    var body: some View {
        MoveReceiptDeck(title: String(localized: "Deposit"), inTray: true, backDisabled: busy, paper: !keys && !choosing && !amount.isEmpty,
                        stamp: tide.join == .sent ? String(localized: "Sent") : nil, back: {
            withAnimation(DS.Motion.standard) { leave() }
        }, lines: {
            MoveReceiptSteps(steps: steps, disabled: busy)
        }, content: {
            Group {
                if choosing, !busy {
                    MoveDeckScroll { MoveTokenGrid(places: [payers]) }.padding(.horizontal, MovePad.inset)
                } else if keys, !busy {
                    MoveDeckKeys {
                        MoveQuickKeys(keys: MoveQuickKeys.shares.map { p in
                            let text = TacitShieldSheet.maxText(most * Double(p) / 100)
                            return .share(p, on: most > 0 && amount == text) { inDollars = false; amount = text; withAnimation(DS.Motion.standard) { keys = false } }
                        }, disabled: most <= 0)
                        MoveKeypad(text: inDollars ? Binding(get: { dollars }, set: {
                                       dollars = $0
                                       amount = MoveDollars.units(fromUSD: $0, price: price, places: 8)
                                   }) : $amount,
                                   places: inDollars ? 2 : 8, keyHeight: MoveSentence.bigKeyHeight, big: true)
                    }
                } else {
                    MoveDeckScroll { receipt }
                }
            }
        }, word: { foot })
        .animation(DS.Motion.standard, value: keys)
        .animation(DS.Motion.standard, value: choosing)
        .onAppear { chrome.moveTall = true }
        .onChange(of: amount) { ticked = false; tide.dropQuotes() }
        .onDisappear { tide.end() }
        .task {
            if DemoMode.isActive { held = 0.4; return }
            guard let me = YourAccountKey.address else { return }
            let eth = await YourAccountTokens.held(me, on: YourAccountOp.ethereum).first { $0.token.contract == nil && $0.token.symbol == "ETH" }
            held = eth.flatMap { Double($0.units) }.map { $0 / 1e18 } ?? 0
        }
        #if DEBUG || TESTS
        .task { if let f = PhoneTests.take(), let a = f.amount { amount = a; keys = false } }
        #endif
        #if DEBUG && targetEnvironment(simulator)
        // A run ticks what a person would: its amount has a most already.
        .onChange(of: asks) { _, now in if now, PhoneTests.runs { ticked = true } }
        #endif
        #if DEBUG
        .task {
            guard DemoMode.isActive, let v = UserDefaults.standard.string(forKey: "tideAmount"), let n = Double(v) else { return }
            amount = v
            keys = false
            try? await Task.sleep(for: .milliseconds(400))
            tide.sampleQuote(join: n)
        }
        #endif
    }

    private var steps: [MoveDeckStep] {
        [
            MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: "\(name) · Tide Pool", mark: MoveRowMark(token: name)) { leave() },
            MoveDeckStep(id: "token", word: String(localized: "Token"), on: choosing, answered: true, value: "ETH · Ethereum",
                         mark: MoveRowMark(token: "ETH", network: MoveSentence.networkMark(chainId: 1))) {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { choosing.toggle() }
            },
            MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: keys && !choosing, answered: !amount.isEmpty,
                         value: inDollars ? (dollars.isEmpty ? "" : "$\(dollars)") : (amount.isEmpty ? "" : "\(amount) ETH"),
                         accessory: price == nil ? nil : AnyView(MoveUnitFlip(symbol: "ETH", dollars: inDollars, tokens: amount, price: price) { on in
                             withAnimation(DS.Motion.standard) {
                                 inDollars = on
                                 if on { dollars = MoveDollars.usd(from: amount, price: price) }
                             }
                         }),
                         fieldNote: held.map { MoveFieldNote.against(typed: amount, have: TacitShieldSheet.maxText($0), symbol: "ETH") }
                             ?? (String(localized: "Reading your balance…"), DS.textSecondary),
                         warn: tooMuch, slip: .tokens(amount, "ETH", price: price)) {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { keys = choosing || !keys; choosing = false }
            },
        ]
    }

    /// Your ETH, or what another wallet sends to an address the pool gives.
    private var payers: MoveTokenPlace {
        MoveTokenPlace(id: "tide", choices: [
            MoveTokenChoice(id: "tide|own", symbol: "ETH", network: "Ethereum", line: String(localized: "From your account"), picked: true) {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { choosing = false }
            },
            MoveTokenChoice(id: "tide|elsewhere", symbol: "ETH", network: "Ethereum", line: String(localized: "From another wallet"), picked: false) {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) {
                    chrome.moveStarfishReceive = name
                    chrome.moveTideIn = nil
                }
            },
        ])
    }

    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            MoveDeckFacts(facts: facts)
            if asks {
                Button {
                    DSHaptic.selection()
                    ticked.toggle()
                } label: {
                    HStack(spacing: DS.Space.s2) {
                        Text("I accept giving up \(costPercent)%").dsText(.body20).foregroundStyle(ticked ? DS.moveInk : DS.textPrimary)
                        Spacer(minLength: DS.Space.s2)
                        if ticked { Image(systemName: "checkmark").dsGlyph(.body, weight: .semibold).foregroundStyle(DS.moveInk) }
                    }
                    .frame(minHeight: MoveDeck.rowHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .accessibilityAddTraits(ticked ? [.isSelected] : [])
            }
            if case .failed(let why) = tide.join {
                Text(verbatim: why).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var facts: [MoveDeckFacts.Fact] {
        (worth.map { w in
            [MoveDeckFacts.Fact(name: String(localized: "Your share"), value: TacitTide.both(w), lead: .token("ETH")),
             MoveDeckFacts.Fact(name: String(localized: "Cost"), value: TacitTide.both(cost, .toNearestOrAwayFromZero), lead: .symbol("dollarsign"))]
        } ?? []) + [
            MoveDeckFacts.Fact(name: String(localized: "Earns"), value: String(localized: "\(name) swap fees"), lead: .symbol("leaf.fill")),
            MoveDeckFacts.Fact(name: String(localized: "Risk"), value: String(localized: "Can fall if \(token) falls"), lead: .symbol("arrow.down.right")),
            MoveDeckFacts.Fact(name: String(localized: "Public"), value: String(localized: "The ETH you put in"), lead: .symbol("eye")),
            MoveDeckFacts.Fact(name: String(localized: "Arrives"), value: String(localized: "Usually within the hour"), lead: .symbol("clock.fill")),
        ]
    }

    private func review() {
        guard let coSigner else { return }
        withAnimation(DS.Motion.standard) { keys = false }
        Task { await tide.quoteJoin(slot: slot, amount: amount, coSigner: coSigner) }
    }

    @ViewBuilder private var foot: some View {
        switch tide.join {
        case .idle:
            if DemoMode.isActive {
                MoveFootWord(word: String(localized: "Not in the demo"), ink: DS.textSecondary)
            } else if tooMuch {
                MoveFootWord(word: String(localized: "More than you have"), ink: DS.attentionInk)
            } else if (typed ?? 0) > 0, coSigner != nil {
                MoveFootWord(word: String(localized: "Review")) { review() }
            } else {
                MoveFootWord(word: String(localized: "Type an amount"), ink: DS.textSecondary)
            }
        case .signing:
            MoveFootWord(word: TacitStarfish.shared.holdsKey ? String(localized: "Reading the pool…") : String(localized: "Waiting for your co-signer"), ink: DS.textSecondary)
        case .quoting: MoveFootWord(word: String(localized: "Reading the pool…"), ink: DS.textSecondary)
        case .quoted:
            MoveHoldWord(word: String(localized: "Hold to deposit"), enabled: (!asks || ticked) && !DemoMode.isActive) { Task { await tide.sendJoin() } }
        case .proving: MoveFootWord(word: String(localized: "Preparing…"), ink: DS.textSecondary)
        case .sending: MoveFootWord(word: String(localized: "Sending…"), ink: DS.textSecondary)
        case .sent: MoveFootWord(word: String(localized: "Done")) { leave() }
        case .failed: MoveFootWord(word: String(localized: "Try again")) { review() }
        }
    }
}

/// **YOUR SHARE BACK AS ETH.** The farm's Withdraw, with how much of it: From
/// the pool, To your account, 25% · 50% · Max.
struct TacitTideLeaveSheet: View {
    let slot: Int
    let leave: () -> Void
    @Bindable private var tide = TacitTide.shared
    @Environment(ShellChrome.self) private var chrome
    @State private var percent = 100

    private var name: String { TacitTide.pool(slot)?.name ?? "" }
    private var share: TacitTide.Share? { tide.held.first { $0.slot == slot } }
    private var coSigner: String? { YourAccountFacts.coSigners.first }
    private var busy: Bool { TacitTide.busy(tide.leave) }

    var body: some View {
        MoveReceiptDeck(title: String(localized: "Withdraw"), inTray: true, backDisabled: busy, paper: true,
                        stamp: tide.leave == .sent ? String(localized: "Sent") : nil, back: {
            withAnimation(DS.Motion.standard) { leave() }
        }, lines: {
            MoveReceiptSteps(steps: steps, disabled: busy)
        }, content: {
            MoveDeckScroll {
                VStack(alignment: .leading, spacing: MoveReceipt.gap) {
                    if !busy, tide.leave != .sent {
                        MoveQuickKeys(keys: MoveQuickKeys.shares.map { p in
                            .share(p, on: percent == p) { percent = p; tide.dropQuotes() }
                        }, disabled: share == nil)
                    }
                    MoveDeckFacts(facts: facts)
                    if tide.leavePartial {
                        Text("One withdrawal carries part of it. Take the rest after it lands").dsText(.body20).foregroundStyle(DS.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if case .failed(let why) = tide.leave {
                        Text(verbatim: why).dsText(.body20).foregroundStyle(DS.attentionInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }, word: { foot })
        .onAppear { chrome.moveTall = true }
        .onDisappear { tide.end() }
        #if DEBUG
        .task {
            guard DemoMode.isActive, UserDefaults.standard.string(forKey: "tideAmount") != nil else { return }
            try? await Task.sleep(for: .milliseconds(400))
            tide.sampleQuote(leave: share?.eth ?? 0)
        }
        #endif
    }

    private var steps: [MoveDeckStep] {
        let part = share.map { TacitTide.Share(slot: $0.slot, eth: $0.eth * Double(percent) / 100) }
        let words = percent == 100 ? String(localized: "All") : "\(percent)%"
        return [
            MoveDeckStep(id: "from", word: String(localized: "From"), answered: true, value: "\(name) · Tide Pool", mark: MoveRowMark(token: name), fixed: true) {},
            MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: String(localized: "Your public account"),
                         fixed: true, face: YourAccountDemo.shownAddress) {},
            MoveDeckStep(id: "amount", word: String(localized: "Amount"), answered: true,
                         value: [words, part.flatMap { tide.usd($0) }.map { MoveSentence.money($0, whole: false) }].compactMap { $0 }.joined(separator: " · "),
                         fixed: true,
                         slip: part.flatMap { tide.usd($0) }.map { .init(lead: MoveSentence.money($0), sub: words) }) {},
        ]
    }

    private var facts: [MoveDeckFacts.Fact] {
        var out: [MoveDeckFacts.Fact] = []
        if case .quoted(let about, let least) = tide.leave {
            out.append(.init(name: String(localized: "You get"), value: "≈ " + TacitTide.both(about), lead: .token("ETH")))
            if let least { out.append(.init(name: String(localized: "At least"), value: TacitTide.both(least), lead: .symbol("dollarsign"))) }
        }
        out.append(.init(name: String(localized: "Arrives"), value: String(localized: "Usually within the hour"), lead: .symbol("clock.fill")))
        return out
    }

    private func review() {
        guard let coSigner else { return }
        Task { await tide.quoteLeave(slot: slot, percent: percent, coSigner: coSigner) }
    }

    @ViewBuilder private var foot: some View {
        switch tide.leave {
        case .idle:
            if DemoMode.isActive {
                MoveFootWord(word: String(localized: "Not in the demo"), ink: DS.textSecondary)
            } else if share == nil {
                MoveFootWord(word: String(localized: "Nothing in this pool"), ink: DS.textSecondary)
            } else {
                MoveFootWord(word: String(localized: "Review")) { review() }
            }
        case .signing:
            MoveFootWord(word: TacitStarfish.shared.holdsKey ? String(localized: "Reading the pool…") : String(localized: "Waiting for your co-signer"), ink: DS.textSecondary)
        case .quoting: MoveFootWord(word: String(localized: "Reading the pool…"), ink: DS.textSecondary)
        case .quoted:
            MoveHoldWord(word: String(localized: "Hold to withdraw"), enabled: !DemoMode.isActive) { Task { await tide.sendLeave() } }
        case .proving, .sending: MoveFootWord(word: String(localized: "Preparing…"), ink: DS.textSecondary)
        case .sent: MoveFootWord(word: String(localized: "Done")) { leave() }
        case .failed: MoveFootWord(word: String(localized: "Try again")) { review() }
        }
    }
}
