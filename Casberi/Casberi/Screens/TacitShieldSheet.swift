import SwiftUI

/// MAKE TAC PRIVATE, AS A SEND (the canvas "Make TAC
/// private, quieter", user: "Build it").
///
/// Send's own rows, every fact a row with a figure, no sentences: To Tacit,
/// Token TAC, Amount with Max, Fee; then You get and Arrives. Held, it turns
/// into three steps in place (Proved, Your wallet signs, Tacit takes it), and
/// the page's Private shows the deposit Arriving until the chain takes it.
struct TacitShieldSheet: View {
    @Bindable var shield = TacitShield.shared
    @Bindable var account = TacitAccount.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(ShellChrome.self) private var chrome
    @State private var amount = ""
    /// $ | TAC (`TacitDollars`).
    @State private var inDollars = false
    @State private var dollars = ""
    @State private var source: TacitShield.Source?
    /// The TAC a swap just bought (`TacitAfterSwap`), and the amount it filled in.
    @State private var wanted: String?
    @State private var filled = ""
    /// Drawn inside Move, over Send's sentence, not as a sheet:
    /// its foot leads with Move's way back, and Done goes back to Move.
    var leave: (() -> Void)? = nil
    /// Opened from Earn: Earn · Deposit · Withdraw in the title's place.
    var header: AnyView? = nil

    private var coSigner: String? { YourAccountFacts.coSigners.first }
    /// Your public TAC is being read again (`readPublic`).
    @State private var readingPublic = false
    private var walletHeld: Double { account.reading?.publicTAC ?? 0 }
    private var accountHeld: Double { account.reading?.accountTAC ?? 0 }
    /// Where it comes from: your Casberi account first when it holds TAC
    /// (what Buy TAC buys), else your wallet; a choice only when both do.
    private var from: TacitShield.Source { source ?? (accountHeld > 0 ? .account : .wallet) }
    private var held: Double { from == .account ? accountHeld : walletHeld }
    private var tac: Double? { Double(amount.replacingOccurrences(of: ",", with: ".")) }

    @Environment(\.moveBack) private var moveBack
    @Environment(\.makesPrivate) private var makesPrivate
    /// The step whose list or keys stand in the deck.
    @State private var open: Open? = .amount
    private enum Open { case amount, from }

    /// **MOVE'S DECK, AS RAILGUN'S:** To, From, Token and
    /// Amount as the sentence's chips, the amount on Move's own keys, then
    /// the receipt; while it goes, its steps.
    var body: some View {
        MoveReceiptDeck(title: makesPrivate ? MakePrivateChat.title : header != nil ? String(localized: "Deposit") : String(localized: "Send"), inTray: true, backDisabled: busy, paper: paper, back: {
            withAnimation(DS.Motion.standard) {
                if let moveBack { moveBack() } else if let leave { leave() } else { dismiss() }
            }
        }, header: header, moment: moment, lines: {
            // **THE LINES STAND WHILE IT GOES, AS EVERY PRIVATE SEND'S
            // (2026-12-12, user: "tacit should be the same as every other").**
            if !sending || going || paper { MoveReceiptSteps(steps: deckSteps, disabled: sending) }
        }, content: {
            Group {
                if open == .amount, !sending {
                    MoveDeckKeys {
                        MoveQuickKeys(keys: MoveQuickKeys.shares.map { p in
                            let text = Self.maxText(held * Double(p) / 100)
                            return .share(p, on: held > 0 && amount == text) { inDollars = false; amount = text; withAnimation(DS.Motion.standard) { open = nil } }
                        }, disabled: held <= 0)
                        MoveKeypad(text: inDollars ? Binding(get: { dollars }, set: { dollars = $0; amount = TacitDollars.tac(fromUSD: $0) }) : $amount,
                                   places: inDollars ? 2 : 8, keyHeight: MoveSentence.bigKeyHeight, big: true)
                    }
                } else if open == .from, !sending {
                    deckList { DSBubbleStack { fromChoices } }
                } else if sending {
                    // **THE SHARED STEPS (2026-11-27, the Move review: Tacit
                    // drew its own rows):** the sentence and `PrivateStepRows`,
                    // as Railgun's and Aztec's sends draw theirs.
                    MoveDeckStatus(linesStand: going || paper, sentence: { MovePhrase(sentenceWords) }) {
                        if let run = stepsRun { PrivateStepRows(run: run).transition(.opacity) }
                    }
                } else {
                    deckList { receipt }
                }
            }
        }, word: { foot })
        .animation(DS.Motion.standard, value: open)
        .task(id: amount) {
            // A quote follows the amount, a beat after the last keystroke.
            try? await Task.sleep(for: .milliseconds(500))
            guard !sending, let tac, tac > 0, tac <= held else { return }
            await shield.quote(tac: tac)
        }
        // The shared steps follow the shield's own (2026-11-27).
        .onChange(of: shield.step) { _, now in follow(now) }
        // In Move's tray the send goes behind it.
        // Making money private stays to its end, which is worth seeing; put
        // away by hand, it goes on behind from there.
        .onAppear { shield.onAway = chrome.moveTray && !makesPrivate ? { chrome.moveTray = false } : nil }
        .onDisappear {
            guard moment?.phase == .working else { return }
            beginIfAhead()
            PrivateSendSteps.shared.sendAway(from: .tacitIn, landed: String(localized: "Made private on Tacit"))
        }
        // Its proof done behind the sheet, the page comes back by itself
        // while you are in Casberi with Move closed.
        .onAppear {
            let chrome = chrome
            TacitShield.onReadyToSign = {
                guard UIApplication.shared.applicationState == .active, !chrome.moveTray else { return }
                PrivateSendSteps.shared.bringBack()
                chrome.moveTacitIn = true
                chrome.moveTray = true
            }
        }
        // Opens empty, as every Move page does: Max is a key (2026-11-27).
        // After a swap that bought TAC it opens on what you bought.
        .onAppear {
            shield.reset()
            wanted = TacitAfterSwap.opening
            TacitAfterSwap.opening = nil
            takeWanted()
        }
        .onChange(of: accountHeld) { takeWanted() }
        // A route's part, from your account.
        .task { if let part = RouteDesk.shared.take(.tacit, symbol: "TAC") { amount = part; source = .account; open = nil } }
        #if DEBUG || TESTS
        .task { if let f = PhoneTests.take(), let a = f.amount { amount = a; source = .account; open = nil } }
        #endif
        // The rate the receipt says, read once an hour.
        .task { await TacitAccount.shared.readChainYield() }
        // Ethereum's gas, for the fee in dollars (2026-11-27).
        .task { await TacitAccount.shared.readGasPrice() }
        // **YOUR PUBLIC TAC, READ AS THE SHEET OPENS (user, 2026-11-27: "i
        // am told i don't have any tac").** The last reading may never have
        // read it; until this read answers, the sheet says it is reading.
        .task {
            guard !DemoMode.isActive else { return }
            readingPublic = true
            await account.readPublic()
            readingPublic = false
        }
    }

    /// The bought amount, never more than your account holds, and only while
    /// you have not changed it: a read that lands later fills it again.
    private func takeWanted() {
        guard let tac = wanted.flatMap(Double.init), accountHeld > 0, amount == filled else { return }
        source = .account
        filled = Self.maxText(min(tac, accountHeld))
        amount = filled
    }

    private var busy: Bool {
        switch shield.step {
        case .opening, .proving, .readyToSign, .signing, .handing: true
        default: false
        }
    }

    // MARK: - The deck

    /// Private once the Tacit chain has taken it.
    private var moment: MakePrivateMoment? {
        guard makesPrivate else { return nil }
        let phase: MakePrivateMoment.Phase = switch shield.step {
        case .opening, .proving, .signing, .handing: .working
        case .arriving: .sent
        case .landed: .inside
        default: .rest
        }
        return MakePrivateMoment(place: .tacit, symbol: "TAC", steps: deckSteps, phase: phase,
                                 sender: from == .account ? YourAccountKey.address : coSigner)
    }

    /// The amount's digits scramble while the proof is made.
    private var provingCover: MovePrivateCover {
        let proven = switch shield.step { case .readyToSign, .signing, .handing, .arriving, .landed: true; default: false }
        return MovePrivateCover(from: false, to: true, working: shield.step == .proving, proven: proven)
    }

    /// Answered, and on through the end: the page is the slip.
    private var paper: Bool { (open == nil || sending) && !amount.isEmpty }

    private var deckSteps: [MoveDeckStep] {
        var out: [MoveDeckStep] = [
            MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: "Tacit", glyph: "lock.fill") {
                if let leave { leave() }
            },
        ]
        if walletHeld > 0, accountHeld > 0 {
            out.append(MoveDeckStep(id: "from", word: String(localized: "From"), on: open == .from, answered: true,
                                    value: from == .account ? String(localized: "Your public account") : String(localized: "Co-signer"),
                                    // Whose it is, never the "+" of one still to choose (2026-12-15).
                                    face: from == .account ? YourAccountDemo.shownAddress : coSigner) { toggle(.from) })
        }
        out.append(MoveDeckStep(id: "token", word: String(localized: "Token"), answered: true,
                                value: "TAC · Ethereum", mark: MoveRowMark(token: "TAC"), fixed: true) {})
        out.append(MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: open == .amount, answered: !amount.isEmpty,
                                value: TacitDollars.value(amount: amount, dollars: dollars, inDollars: inDollars, typing: open == .amount),
                                accessory: TacitDollars.price == nil ? nil : AnyView(MoveUnitFlip(symbol: "TAC", dollars: inDollars, tokens: amount, price: TacitDollars.price) { on in
                                    withAnimation(DS.Motion.standard) {
                                        inDollars = on
                                        if on { dollars = TacitDollars.usd(fromTAC: amount) }
                                    }
                                }),
                                fieldNote: TacitDollars.note(amount: amount, have: Self.maxText(held), inDollars: inDollars), warn: blocked != nil,
                                cover: provingCover, slip: .tokens(amount, "TAC", price: TacitDollars.price)) { toggle(.amount) })
        return out
    }

    private func toggle(_ o: Open) {
        DSHaptic.selection()
        withAnimation(DS.Motion.standard) { open = open == o ? nil : o }
    }

    private func deckList<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        let body = content()
        return MoveDeckScroll { body }
    }

    /// Where the TAC leaves from: your Casberi account or your co-signer.
    @ViewBuilder private var fromChoices: some View {
        fromRow(String(localized: "Your public account"), detail: TacitAccountRows.amount(accountHeld) + " TAC", picked: from == .account) { pick(.account) }
        fromRow(String(localized: "Co-signer"), detail: TacitAccountRows.amount(walletHeld) + " TAC", picked: from == .wallet) { pick(.wallet) }
    }

    private func fromRow(_ name: String, detail: String, picked: Bool, act: @escaping () -> Void) -> some View {
        Button {
            act()
            withAnimation(DS.Motion.standard) { open = .amount }
        } label: {
            HStack(spacing: DS.Space.s2) {
                Text(verbatim: name).dsText(.body20).foregroundStyle(picked ? DS.moveInk : DS.textPrimary)
                Spacer(minLength: DS.Space.s2)
                Text(verbatim: detail).dsText(.body20).monospacedDigit().foregroundStyle(DS.textSecondary)
                if picked { Image(systemName: "checkmark").dsGlyph(.body, weight: .semibold).foregroundStyle(DS.moveInk) }
            }
            .frame(minHeight: MoveDeck.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityAddTraits(picked ? [.isSelected] : [])
    }

    /// The receipt under the lines: the fee, what lands and when, as every
    /// private send's facts (`MoveDeckFacts`).
    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            MoveDeckFacts(facts: [
                // What lands leads, as a swap's does.
                // What is not yet quoted is left out, never drawn as a dash.
                arrivesWords.map { MoveDeckFacts.Fact(name: String(localized: "You get"), value: $0, lead: .token("TAC")) },
                feeWords.map { MoveDeckFacts.Fact(name: String(localized: "Fee"), value: $0, lead: .symbol("dollarsign")) },
                MoveDeckFacts.Fact(name: String(localized: "Arrives"), value: String(localized: "In a minute"), lead: .symbol("clock.fill")),
            ].compactMap { $0 } + earnFacts)
            if case .failed(let why) = shield.step {
                // A failure in the attention ink, as every private send's.
                Text(verbatim: PrivateSendSteps.shared.shown(why)).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Still on its way: sending, and not yet landed.
    private var going: Bool { if case .landed = shield.step { false } else { sending } }

    private var sending: Bool {
        switch shield.step {
        case .opening, .proving, .readyToSign, .signing, .handing, .arriving, .landed: return true
        default: return false
        }
    }

    private func pick(_ s: TacitShield.Source) {
        DSHaptic.selection()
        source = s
        amount = Self.maxText(held)
    }

    /// **FEE AND YOU GET AGREE.** Both ways prove the same
    /// deposit (`shieldProve`), and the chain takes its fee from its shares
    /// either way: `arrives` is the amount less `quote.fee`. So the Fee says
    /// that cut on both. From your wallet the leader's sweep fee is paid on
    /// top in TAC (the permit's value is the amount plus it), so it adds in;
    /// from your Casberi account there is no sweep, and the send pays its
    /// own gas, as every send does.
    /// In dollars, as every Earn page says its fee (user, 2026-11-27):
    /// Tacit's cut, the sweep's from your co-signer's wallet, or your
    /// account's own send's gas from your Casberi account.
    private var feeWords: String? {
        guard let q = shield.quote, let cut = TacitPermit.number(q.fee) else { return nil }
        let chain = NSDecimalNumber(decimal: cut / pow(Decimal(10), 8)).doubleValue
        if from == .account {
            return account.feeCost(tac: chain, accountGas: true)?.amount ?? Self.tacText(chain)
        }
        guard let sweep = TacitPermit.number(q.sweepFee) else { return nil }
        let tac = chain + NSDecimalNumber(decimal: sweep / pow(Decimal(10), 18)).doubleValue
        return account.feeCost(tac: tac)?.amount ?? Self.tacText(tac)
    }

    /// **WHAT IT EARNS (user: "add the rate to tacit's make
    /// private sheet too").** What a share of the Tacit chain earned, as
    /// Olla's says it, and what a year of it would add to what
    /// arrives at that rate: figures, never a promise.
    private var earnFacts: [MoveDeckFacts.Fact] {
        guard let r = account.reading, let rate = account.earnRateOver(r), let pct = AaveLend.rateOnly(rate.apy) else { return [] }
        var out: [MoveDeckFacts.Fact] = [
            .init(name: String(localized: "Last \(rate.days) days"), value: String(localized: "\(pct) a year"), lead: .symbol("chart.line.uptrend.xyaxis")),
            // How it comes back, as Aave's and Olla's say:
            // back to public lands in a few minutes (`TacitOutSheet`).
            .init(name: String(localized: "Take back"), value: String(localized: "Any time, in minutes"), lead: .none),
        ]
        if let q = shield.quote, let arrives = TacitEngineWire.tac(q.arrives) {
            let year = NSDecimalNumber(decimal: arrives).doubleValue * rate.apy
            if year >= 0.0001 {
                let usd = account.tacPrice.map { LendMove.usd(year * $0) }
                out.append(.init(name: String(localized: "A year at that rate"),
                                 value: "≈ " + (usd ?? Self.tacText(year)), lead: .token("TAC")))
            }
        }
        return out
    }

    private var arrivesWords: String? {
        guard let q = shield.quote, let arrives = TacitEngineWire.tac(q.arrives) else { return nil }
        return Self.tacText(NSDecimalNumber(decimal: arrives).doubleValue)
    }

    /// All of it, never a hair more: rounded DOWN to the chain's eight
    /// places, no grouping, so the field parses back to at most what is held
    /// (Max wrote 4 significant digits rounded to nearest, and 1.7899 became
    /// 1.79: "More than it holds").
    /// Plain digits with a "." whatever the phone's locale (2026-11-27: a
    /// comma locale wrote "1,5", which the keys refuse to extend).
    static func maxText(_ held: Double) -> String {
        guard held > 0, var exact = Decimal(string: "\(held)") else { return "0" }
        var down = Decimal()
        NSDecimalRound(&down, &exact, 8, .down)
        return NSDecimalNumber(decimal: down).stringValue
    }

    static func tacText(_ v: Double) -> String {
        "\(v.formatted(.number.precision(.significantDigits(1...4)))) TAC"
    }

    // MARK: - Sending

    /// "1.5 TAC to Tacit", the sentence over the steps.
    private var sentenceWords: String {
        String(localized: "\(TacitAccountRows.amount(Double(shield.units) / 1e8)) TAC to Tacit")
    }

    /// Proved on this phone, the co-signer signs, Tacit takes it. Quiet: the
    /// shield says its own ending, never as Railgun's.
    @MainActor static var plan: PrivateSendSteps.Plan {
        PrivateSendSteps.Plan(steps: [
            .proving,
            .signing(onThisPhone: false),
            PrivateSendSteps.Step(key: .sent, running: String(localized: "Tacit is taking it"), done: String(localized: "Tacit took it")),
        ])
    }

    /// The run the steps draw, while this send goes.
    private var stepsRun: PrivateSendSteps.Run? {
        guard let run = PrivateSendSteps.shared.run, run.kind == .move, run.plan == Self.plan else { return nil }
        return run
    }

    /// The shield's step, told to the shared run.
    private func follow(_ step: TacitShield.Step) {
        let steps = PrivateSendSteps.shared
        switch step {
        case .proving:
            if stepsRun?.isRunning != true {
                steps.forget(.move)
                steps.begin(.move, plan: Self.plan, quiet: true)
                // **THE PROOF GOES BEHIND THE SHEET:** it can take
                // minutes and asks nobody; it waits at Ready to sign.
                if let onAway = shield.onAway, steps.sendAway(from: .tacitIn, landed: String(localized: "Made private on Tacit")) {
                    onAway()
                }
            }
        case .readyToSign:
            DSHaptic.success()
        case .signing:
            beginIfAhead()
            steps.mark(.signing)
        case .handing:
            beginIfAhead()
            steps.mark(.sent)
            // The co-signer has signed: nothing more asks you.
            if let onAway = shield.onAway, steps.sendAway(from: .tacitIn, landed: String(localized: "Made private on Tacit")) {
                onAway()
            }
        case .arriving, .landed: steps.finish()
        case .failed(let why): steps.fail(why)
        default: break
        }
    }

    /// A proof made while you read the fee never says Proving:
    /// the run begins at the first step after the hold instead.
    private func beginIfAhead() {
        let steps = PrivateSendSteps.shared
        guard stepsRun?.isRunning != true, !(steps.awayFrom == .tacitIn && steps.away?.isRunning == true) else { return }
        steps.forget(.move)
        steps.begin(.move, plan: Self.plan, quiet: true)
    }

    // MARK: - The foot

    /// **THE FOOT SAYS WHY IT CAN'T ACT:** said where the act
    /// would be, amber, while the keys are down; typing, the field says it.
    private var blocked: String? {
        guard open != .amount, TacitDollars.note(amount: amount, have: Self.maxText(held), inDollars: false)?.ink == DS.attentionInk else { return nil }
        return String(localized: "More than you have")
    }

    @ViewBuilder private var foot: some View {
        Group {
            switch shield.step {
            case .ready where blocked != nil:
                MoveFootWord(word: blocked ?? "", ink: DS.attentionInk)
            case .ready:
                MoveHoldWord(word: DemoMode.isActive ? String(localized: "Not in the demo")
                                : moment == nil ? String(localized: "Hold to send") : MakePrivateMoment.holdWord,
                             enabled: canSend, hides: moment != nil) {
                    guard let coSigner else { return }
                    Task { await shield.send(coSigner: coSigner, from: from) }
                }
            case .arriving, .landed:
                MoveFootWord(word: String(localized: "Done")) { if let leave { leave() } else { dismiss() } }
            case .failed:
                MoveFootWord(word: String(localized: "Try again")) {
                    shield.reset()
                    if let tac { Task { await shield.quote(tac: tac) } }
                }
            case .opening:
                // Your wallet signs Tacit's message: the account opens here.
                MoveFootWord(word: TacitAccount.shared.openingWord, ink: DS.textSecondary)
            case .proving:
                MoveFootWord(word: String(localized: "Preparing…"), ink: DS.textSecondary)
            case .readyToSign:
                MoveHoldWord(word: String(localized: "Hold to sign"), enabled: true) { shield.signNow() }
            case .signing:
                MoveFootWord(word: String(localized: "Waiting for your co-signer"), ink: DS.textSecondary)
            case .handing:
                MoveFootWord(word: String(localized: "Sending…"), ink: DS.textSecondary)
            default:
                if !TacitEngine.shared.isOpen, !DemoMode.isActive, let coSigner, (tac ?? 0) > 0, (tac ?? 0) <= held {
                    // Closed, the account is opened here, then quoted: never a
                    // word that asks you to go and do it.
                    // Connect, Tacit's own word: your
                    // wallet signs, and the fee is read the moment the account
                    // is open, not after every balance is.
                    MoveFootWord(word: String(localized: "Connect")) {
                        Task { await account.open(coSigner: coSigner) }
                        Task {
                            for _ in 0..<360 where !TacitEngine.shared.isOpen {
                                try? await Task.sleep(for: .milliseconds(500))
                            }
                            if TacitEngine.shared.isOpen, let tac { await shield.quote(tac: tac) }
                        }
                    }
                } else {
                    MoveFootWord(word: footWaiting, ink: DS.textSecondary)
                }
            }
        }
    }

    private var canSend: Bool {
        // Open or not: the account opens at the hold.
        guard !DemoMode.isActive, coSigner != nil, let tac, tac > 0, tac <= held, shield.quote != nil else { return false }
        return true
    }

    private var footWaiting: String {
        if readingPublic, held <= 0 { return String(localized: "Reading your TAC") }
        guard let tac, tac > 0 else { return String(localized: "Type an amount") }
        if tac > held { return String(localized: "More than it holds") }
        switch account.phase {
        case .connecting: return String(localized: "Connecting")
        case .signing: return String(localized: "Co-signer signs")
        default: break
        }
        return String(localized: "Reading the fee…")
    }
}
