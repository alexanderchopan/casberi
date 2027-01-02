import SwiftUI

/// ADD TO STARFISH, AS A SEND (2026-12-16; user: "Add Deposit too").
///
/// Tacit's Make private page, for Starfish: To Starfish, a Token, the Amount
/// on Move's keys, then the receipt (You get, Fee, Arrives). ETH goes in as
/// it is; TAC, DAI and wstETH can be bought with your ETH in the same
/// transaction (Tacit's `eth-swap`, 2026-12-17), since your account is a Safe
/// and signs no token permit. Starfish's room and fee are read before
/// anything is asked of your co-signer, so a full pool says so at once.
/// Review asks your co-signer once a sitting; Hold to send proves the
/// deposit, hands it to Starfish's leader, and your account sends its one
/// transaction after Face ID.
///
/// A stablecoin you hold goes in as DAI, swapped in the same operation
/// (`StarfishStables`, 2026-12-21): you type what leaves your account. TAC you
/// hold goes in as TAC, the same way.
struct StarfishDepositSheet: View {
    @Bindable var starfish = TacitStarfish.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.moveBack) private var moveBack
    @Environment(ShellChrome.self) private var chrome
    var leave: (() -> Void)? = nil

    @State private var symbol: String
    /// Your stablecoin or TAC that pays; nil for ETH and what ETH buys.
    @State private var pay: StarfishStables.Pay?
    /// Your stablecoins and TAC on Ethereum, in base units, read when the page opens.
    @State private var stables: [String: UInt128] = [:]
    /// The node was asked three times and never said what you hold.
    @State private var unread = false
    @State private var amount = ""
    /// $ | token, as every amount on Move's keys (`MoveDollars`).
    @State private var inDollars = false
    @State private var dollars = ""
    @State private var open: Open? = .amount
    private enum Open { case token, amount }

    init(symbol: String = "ETH", leave: (() -> Void)? = nil) {
        // DAI and TAC open as bought with ETH until your own is read, but
        // from Make private or Earn it is yours that was picked.
        let mine = PrivateCompare.shared.starfish
        let pay = StarfishStables.own.first { $0.symbol.uppercased() == symbol.uppercased() && (mine || !["DAI", "TAC"].contains(symbol)) }
        _pay = State(initialValue: pay)
        _symbol = State(initialValue: pay?.enters ?? (TacitStarfish.assets[symbol] == nil ? "ETH" : symbol))
        self.leave = leave
    }

    /// The token typed: what leaves your account for a stablecoin, what
    /// arrives for a token ETH buys.
    private var typedSymbol: String { pay?.symbol ?? symbol }
    private var places: Int { min(pay?.decimals ?? 8, 8) }
    private var price: Double? { TacitStarfish.price(typedSymbol) }
    private var paysETH: Bool { symbol == "ETH" }
    private func heldAmount(_ p: StarfishStables.Pay) -> Double? { stables[p.symbol].map { Double($0) / pow(10, Double(p.decimals)) } }
    private var coSigner: String? { YourAccountFacts.coSigners.first }
    /// Your account's ETH on Ethereum, read when the page opens.
    @State private var held: Double?
    /// Max leaves a little ETH for the send's own gas; for a token bought
    /// with ETH, what that ETH buys, with room for the price to move.
    private var most: Double {
        if let pay { return heldAmount(pay) ?? 0 }
        let eth = max(0, (held ?? 0) - 0.0005)
        if paysETH { return eth }
        guard let ethPrice = TacitAccount.shared.ethPrice, let price, price > 0 else { return 0 }
        return eth * ethPrice / price * 0.97
    }
    private var typed: Double? { Double(amount.replacingOccurrences(of: ",", with: ".")) }
    private var tooMuch: Bool { (pay.map { stables[$0.symbol] != nil } ?? (held != nil)) && (typed ?? 0) > most + 1e-12 && (typed ?? 0) > 0 }

    var body: some View {
        MoveReceiptDeck(title: PrivateCompare.shared.starfish ? MakePrivateChat.title : String(localized: "Send"), inTray: true, backDisabled: starfish.depositBusy,
                        paper: open == nil && !amount.isEmpty,
                        stamp: starfish.deposit == .sent ? String(localized: "Sent") : nil, back: {
            withAnimation(DS.Motion.standard) {
                // Sent, there is nothing to choose again: Back is the way out.
                if let moveBack, starfish.deposit != .sent { moveBack() } else if let leave { leave() } else { dismiss() }
            }
        }, moment: moment, lines: {
            MoveReceiptSteps(steps: deckSteps, disabled: starfish.depositBusy)
        }, content: {
            Group {
                if open == .token, !starfish.depositBusy {
                    MoveDeckScroll { MoveTokenGrid(places: [tokenPlace]) }.padding(.horizontal, MovePad.inset)
                } else if open == .amount, !starfish.depositBusy {
                    MoveDeckKeys {
                        MoveQuickKeys(keys: MoveQuickKeys.shares.map { p in
                            let text = TacitShieldSheet.maxText(most * Double(p) / 100)
                            return .share(p, on: most > 0 && amount == text) { inDollars = false; amount = text; withAnimation(DS.Motion.standard) { open = nil } }
                        }, disabled: most <= 0)
                        MoveKeypad(text: inDollars ? Binding(get: { dollars }, set: {
                                       dollars = $0
                                       amount = MoveDollars.units(fromUSD: $0, price: price, places: places)
                                   }) : $amount,
                                   places: inDollars ? 2 : places, keyHeight: MoveSentence.bigKeyHeight, big: true)
                    }
                } else {
                    MoveDeckScroll { receipt }
                }
            }
        }, word: { foot })
        .animation(DS.Motion.standard, value: open)
        // Opens whole, as every private send: its deck clips in the short sheet.
        .onAppear { chrome.moveTall = true }
        // A new amount or token drops the quote: it is asked again on Review.
        .onChange(of: amount) { starfish.dropQuotes() }
        .onChange(of: symbol) { starfish.dropQuotes() }
        .onChange(of: pay) { starfish.dropQuotes() }
        #if DEBUG
        .task {
            // `-starfishAmount 0.05`: filled and quoted on the demo, for a reel.
            guard DemoMode.isActive, let v = UserDefaults.standard.string(forKey: "starfishAmount"), let n = Double(v) else { return }
            amount = v
            open = nil
            try? await Task.sleep(for: .milliseconds(400))
            await starfish.readTerms()
            if let pay { await starfish.sampleStable(pay, amount: n) } else { starfish.sampleQuote(takeOut: nil, amount: n, adding: symbol) }
        }
        #endif
        // A route's part.
        .task { if let part = RouteDesk.shared.take(.starfish, symbol: typedSymbol) { amount = part; open = nil } }
        #if DEBUG || TESTS
        .task { if let f = PhoneTests.take(), let a = f.amount { amount = a; open = nil } }
        #endif
        // One that finished behind a closed page is over: this page is new.
        .onAppear { if starfish.deposit == .sent { starfish.endDeposit() } }
        .onDisappear { starfish.endDeposit() }
        .onChange(of: starfish.deposit) { _, now in
            if now == .sent { sentMove = starfish.moves.last { $0.kind == .add }?.id }
        }
        .task { await starfish.readTerms() }
        .task {
            if DemoMode.isActive { held = 0.4; return }
            guard let me = YourAccountKey.address else { return }
            let eth = await YourAccountTokens.held(me, on: YourAccountOp.ethereum).first { $0.token.contract == nil && $0.token.symbol == "ETH" }
            held = eth.flatMap { Double($0.units) }.map { $0 / 1e18 } ?? 0
        }
        .task { await readStables() }
    }

    private func readStables() async {
        if DemoMode.isActive {
            stables = ["USDC": 895_000_000, "USDT": 120_000_000, "TAC": 23_850_000_000_000_000_000]
            payWithYours()
            return
        }
        guard let me = YourAccountKey.address else { return }
        // What the wallet last read stands until a node answers, so the
        // shares work at once and a read that fails leaves a balance (user,
        // 2026-12-24: "25%, 50% and Max aren't doing anything").
        let known = await YourAccountTokens.held(me, on: YourAccountOp.ethereum)
        for p in StarfishStables.own where stables[p.symbol] == nil {
            if let h = known.first(where: { $0.token.contract?.lowercased() == p.contract.lowercased() }), let u = UInt128(h.units) { stables[p.symbol] = u }
        }
        var read: [String: UInt128] = [:]
        for attempt in 0..<3 {
            let missing = StarfishStables.own.filter { read[$0.symbol] == nil }
            if missing.isEmpty { break }
            if attempt > 0 { try? await Task.sleep(for: .seconds(2)) }
            if Task.isCancelled { return }
            let got = await withTaskGroup(of: (String, UInt128?).self) { group in
                for p in missing {
                    group.addTask {
                        let units = await YourAccountChain.balance(YourAccountOp.ethereum, .init(symbol: p.symbol, decimals: p.decimals, contract: p.contract), of: me)
                        return (p.symbol, units.flatMap { UInt128($0) })
                    }
                }
                var out: [String: UInt128] = [:]
                for await (s, v) in group { out[s] = v }
                return out
            }
            read.merge(got) { _, new in new }
            stables.merge(got) { _, new in new }
        }
        unread = pay.map { stables[$0.symbol] == nil } ?? false
        if (read[symbol] ?? 0) > 0 { payWithYours() }
    }

    /// DAI or TAC you already hold pays before your ETH does.
    private func payWithYours() {
        guard ["DAI", "TAC"].contains(symbol), pay == nil, amount.isEmpty, !starfish.depositBusy, (stables[symbol] ?? 0) > 0 else { return }
        pay = StarfishStables.own.first { $0.symbol == symbol }
    }

    /// The four tokens Starfish takes: ETH as it is, the rest paid with ETH;
    /// then each stablecoin you hold, which goes in as DAI, and your TAC.
    private var tokenPlace: MoveTokenPlace {
        MoveTokenPlace(id: "starfish", choices: TacitStarfish.order.map { s in
            MoveTokenChoice(id: "starfish|" + s, symbol: s, network: "Ethereum",
                            line: s == "ETH" ? String(localized: "From your account") : String(localized: "Paid with your ETH"),
                            picked: s == symbol && pay == nil) {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) {
                    if s != symbol || pay != nil { amount = ""; dollars = "" }
                    symbol = s
                    pay = nil
                    open = .amount
                }
            }
        } + StarfishStables.own.filter { (stables[$0.symbol] ?? 0) > 0 }.map { p in
            MoveTokenChoice(id: "starfish|own|" + p.symbol, symbol: p.symbol, network: "Ethereum",
                            line: p.swaps ? String(localized: "Goes in as DAI") : String(localized: "From your account"),
                            picked: p == pay) {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) {
                    if p != pay { amount = ""; dollars = "" }
                    symbol = p.enters
                    pay = p
                    open = .amount
                }
            }
        } + [MoveTokenChoice(id: "starfish|elsewhere", symbol: symbol, network: "Ethereum", line: String(localized: "From another wallet"), picked: false) {
            // Paid from an exchange or any other wallet: an address of its
            // own for it, finished here once it is paid.
            DSHaptic.selection()
            withAnimation(DS.Motion.standard) {
                PrivateCompare.shared.back = nil
                chrome.moveStarfishReceive = symbol
                chrome.moveStarfish = nil
            }
        }])
    }

    /// The deposit this page sent, among those still landing.
    @State private var sentMove: String?
    /// The most ETH a token bought with ETH cost: what the chain shows left.
    @State private var paidAtMost: Double?

    /// Private once a Starfish block has taken it in: it leaves the moves
    /// under way then, and one refused stays among them.
    private var moment: MakePrivateMoment? {
        guard PrivateCompare.shared.starfish else { return nil }
        // Opened again over a deposit still going: this page has no amount
        // of it to draw.
        if starfish.depositBusy || starfish.deposit == .sent, amount.isEmpty { return nil }
        let refused = starfish.moves.first { $0.id == sentMove }?.refused == true
        let phase: MakePrivateMoment.Phase = switch starfish.deposit {
        case .proving, .sending: .working
        case .sent: sentMove.map { id in starfish.moves.first { $0.id == id }?.landed ?? true } == true ? .inside : .sent
        default: .rest
        }
        let shown = pay == nil && !paysETH ? paidAtMost.map { MoveSlipWords(lead: String(localized: "Up to \(TacitStarfish.amountText($0, "ETH"))")) } : nil
        return MakePrivateMoment(place: .starfish, symbol: typedSymbol, steps: deckSteps, phase: phase,
                                 sender: YourAccountKey.address, shown: shown,
                                 stopped: starfish.deposit == .sent && refused ? String(localized: "Not approved") : nil)
    }

    /// The amount's digits scramble while the proof is made, as on every
    /// private slip.
    private var provingCover: MovePrivateCover {
        let proven = switch starfish.deposit { case .sending, .sent: true; default: false }
        return MovePrivateCover(from: false, to: true, working: starfish.deposit == .proving, proven: proven)
    }

    private var tokenLine: String {
        if let pay { return pay.swaps ? String(localized: "\(pay.symbol) · goes in as DAI") : "\(pay.symbol) · Ethereum" }
        return paysETH ? "ETH · Ethereum" : String(localized: "\(symbol) · paid with ETH")
    }

    private var deckSteps: [MoveDeckStep] {
        [
            MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: "Starfish", glyph: "lock.fill") {
                if let leave { leave() }
            },
            MoveDeckStep(id: "token", word: String(localized: "Token"), on: open == .token, answered: true,
                         // The pad draws this as From: a token bought with ETH
                         // says what pays for it.
                         value: tokenLine, mark: MoveRowMark(token: typedSymbol)) {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { open = open == .token ? nil : .token }
            },
            MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: open == .amount, answered: !amount.isEmpty,
                         value: inDollars ? (dollars.isEmpty ? "" : "$\(dollars)") : (amount.isEmpty ? "" : "\(amount) \(typedSymbol)"),
                         accessory: price == nil ? nil : AnyView(MoveUnitFlip(symbol: typedSymbol, dollars: inDollars, tokens: amount, price: price) { on in
                             withAnimation(DS.Motion.standard) {
                                 inDollars = on
                                 if on { dollars = MoveDollars.usd(from: amount, price: price) }
                             }
                         }),
                         fieldNote: balanceNote,
                         warn: tooMuch,
                         cover: provingCover, slip: .tokens(amount, typedSymbol, price: price)) {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { open = open == .amount ? nil : .amount }
            },
        ]
    }

    /// What you have, under the amount. While it is being read the shares
    /// are off, and the line says why (owner: "25%, 50% and Max aren't
    /// doing anything"); typing an amount still works.
    private var balanceNote: (text: String, ink: Color)? {
        guard pay != nil || paysETH else { return nil }
        if let have = pay.map({ heldAmount($0) }) ?? held {
            return MoveFieldNote.against(typed: amount, have: TacitShieldSheet.maxText(have), symbol: typedSymbol)
        }
        return unread ? (String(localized: "Your balance couldn't be read. Type an amount"), DS.attentionInk)
            : (String(localized: "Reading your balance…"), DS.textSecondary)
    }

    /// What lands, Tacit's fee and when; for a token bought with ETH, the
    /// most it may cost. Nothing drawn unread.
    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            MoveDeckFacts(facts: quotedFacts + [
                MoveDeckFacts.Fact(name: String(localized: "Arrives"), value: starfish.arrives, lead: .symbol("clock.fill")),
            ] + (symbol == "wstETH" ? [MoveDeckFacts.Fact(name: String(localized: "Earns"), value: String(localized: "Lido's staking rate"),
                                                          lead: .symbol("leaf.fill"))] : []))
            if case .failed(let why) = starfish.deposit {
                Text(verbatim: why).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var quotedFacts: [MoveDeckFacts.Fact] {
        guard case .quoted(let arrives, let fee, let pays) = starfish.deposit else {
            // Before Review, Starfish's own fee, read with no key.
            guard let fee = starfish.terms?.fee[symbol] else { return [] }
            return [MoveDeckFacts.Fact(name: String(localized: "Fee"), value: String(localized: "About \(TacitStarfish.amountText(fee, symbol))"),
                                       lead: .symbol("dollarsign"))]
        }
        return [
            MoveDeckFacts.Fact(name: String(localized: "You get"), value: TacitStarfish.amountText(arrives, symbol), lead: .token(symbol)),
            MoveDeckFacts.Fact(name: String(localized: "Fee"), value: TacitStarfish.amountText(fee, symbol), lead: .symbol("dollarsign")),
        ] + (pays.map { [MoveDeckFacts.Fact(name: String(localized: "You pay at most"), value: TacitStarfish.amountText($0, "ETH"), lead: .token("ETH"))] } ?? [])
            // The deposit is the swap's floor; what it pays above is yours.
            + (starfish.stablePlan.flatMap { $0.change < 0.01 ? nil : [MoveDeckFacts.Fact(name: String(localized: "Back to you"), value: String(localized: "About \(TacitStarfish.amountText($0.change, "DAI"))"), lead: .token("DAI"))] } ?? [])
    }

    static func ethText(_ v: Double) -> String { TacitStarfish.amountText(v, "ETH") }

    // MARK: - The foot

    private func review() {
        guard let typed, let coSigner else { return }
        withAnimation(DS.Motion.standard) { open = nil }
        if let pay {
            Task { await starfish.quoteDeposit(paying: pay, amount: typed, coSigner: coSigner, held: stables[pay.symbol]) }
            return
        }
        Task { await starfish.quoteDeposit(symbol: symbol, amount: typed, coSigner: coSigner, ethHeld: held.map { max(0, $0 - 0.0005) }) }
    }

    @ViewBuilder private var foot: some View {
        switch starfish.deposit {
        case .idle:
            if starfish.isFull(symbol) {
                // **FULL: TOLD WHEN IT OPENS (2026-12-17).** One notification
                // when a later wallet pass reads room again.
                if starfish.roomWanted.contains(symbol) {
                    MoveFootWord(word: String(localized: "You'll be told when there's room"), ink: DS.textSecondary)
                } else {
                    MoveFootWord(word: String(localized: "Full · Tell me when there's room")) {
                        DSHaptic.selection()
                        starfish.wantRoom(symbol)
                    }
                }
            } else if DemoMode.isActive {
                MoveFootWord(word: String(localized: "Not in the demo"), ink: DS.textSecondary)
            } else if let typed, typed > 0, let stop = starfish.roomStop(symbol, amount: typed) {
                MoveFootWord(word: stop, ink: DS.attentionInk)
            } else if tooMuch, pay != nil || paysETH {
                MoveFootWord(word: String(localized: "More than you have"), ink: DS.attentionInk)
            } else if let typed, typed > 0, coSigner != nil {
                MoveFootWord(word: String(localized: "Review")) { review() }
            } else {
                MoveFootWord(word: String(localized: "Type an amount"), ink: DS.textSecondary)
            }
        case .signing:
            MoveFootWord(word: starfish.holdsKey ? String(localized: "Reading the fee…") : String(localized: "Waiting for your co-signer"), ink: DS.textSecondary)
        case .quoting:
            MoveFootWord(word: String(localized: "Reading the fee…"), ink: DS.textSecondary)
        case .quoted:
            MoveHoldWord(word: moment == nil ? String(localized: "Hold to send") : MakePrivateMoment.holdWord, enabled: true, hides: moment != nil) {
                if case .quoted(_, _, let pays?) = starfish.deposit { paidAtMost = pays }
                Task { await starfish.sendDeposit() }
            }
        case .proving:
            MoveFootWord(word: String(localized: "Preparing…"), ink: DS.textSecondary)
        case .sending:
            MoveFootWord(word: String(localized: "Sending…"), ink: DS.textSecondary)
        case .sent:
            MoveFootWord(word: String(localized: "Done")) {
                if let leave { leave() } else { dismiss() }
            }
        case .failed:
            MoveFootWord(word: String(localized: "Try again")) { review() }
        }
    }
}
