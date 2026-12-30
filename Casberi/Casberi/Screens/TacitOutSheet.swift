import SwiftUI

/// **BACK TO PUBLIC.** Tacit's other Send, drawn inside Move as
/// Make private is (`TacitShieldSheet`): private TAC on the Tacit chain back to
/// your Casberi account or your co-signer. To, Token, Amount with Max, Fee,
/// then three steps: Proved on this phone, Tacit takes it, Collected by your
/// account with Face ID. TAC owed from an earlier try leads with Collect.
struct TacitOutSheet: View {
    @Bindable var out = TacitOut.shared
    @Bindable var account = TacitAccount.shared
    var leave: () -> Void
    /// Another Tacit account: a private send, not back to public.
    var payTo: String? = nil
    /// The .wei name `payTo` was found by.
    var payName: String? = nil
    /// Someone else's Ethereum address, paid in the open from your private
    /// TAC (2026-12-14): the send names them, never you.
    var elseTo: String? = nil
    /// The name `elseTo` was found by.
    var elseName: String? = nil
    /// Pays another address in its place: the one a lookalike imitated.
    var payInstead: ((String) -> Void)? = nil
    /// The least that can be finished once it lands, in TAC (a Starfish box).
    var atLeast: Double? = nil
    /// The amount Again fills in.
    var startAmount: String? = nil
    /// Opened from Earn: Earn · Deposit · Withdraw in the title's place.
    var header: AnyView? = nil
    @State private var amount = ""
    /// $ | TAC (`TacitDollars`).
    @State private var inDollars = false
    @State private var dollars = ""
    @State private var toCoSigner = false
    /// The Tacit address being named after a send.
    @State private var saving: String?
    @State private var savingName = ""

    private var coSigner: String? { YourAccountFacts.coSigners.first }
    private var yourAccount: String? { YourAccountKey.address }
    private var to: String? { elseTo ?? (toCoSigner ? coSigner : yourAccount) }
    /// Who a send to someone else goes to: their name, else the tail.
    private var elseWho: String? {
        paying.map { AddressBook.shared.name(for: $0) ?? ($0 == elseTo ? elseName : nil) ?? AddressTail.short($0) }
    }
    /// A send under way keeps who it pays, however the page was opened again.
    private var paying: String? { sending ? out.elseTo : elseTo }
    /// What stands against `elseTo`; a Starfish box is your own.
    @State private var check = MoveSendCheck()
    private var payee: String? { elseName == "Starfish" ? nil : elseTo }
    private var held: Double { account.reading?.privateTAC ?? 0 }
    /// What can go: held, and no more than the quote's most once read.
    private var most: Double {
        guard let m = out.quote?.most.flatMap(TacitEngineWire.tac) else { return held }
        return min(held, NSDecimalNumber(decimal: m).doubleValue)
    }
    private var tac: Double? { Double(amount.replacingOccurrences(of: ",", with: ".")) }

    @Environment(\.moveBack) private var moveBack
    @Environment(ShellChrome.self) private var chrome
    /// The step whose list or keys stand in the deck.
    @State private var open: Open? = .amount
    private enum Open { case amount, to }

    /// **MOVE'S DECK, AS RAILGUN'S:** the lines are the
    /// sentence's words as chips, the amount on Move's own keys, then the
    /// receipt; while it goes, its steps; at the end, where it landed.
    var body: some View {
        MoveReceiptDeck(title: header != nil ? String(localized: "Withdraw") : String(localized: "Send"), inTray: true, backDisabled: out.inFlight, paper: paper,
                        stamp: out.step == .done && !out.paidPending ? String(localized: "Sent") : nil, back: {
            withAnimation(DS.Motion.standard) { moveBack?() ?? leave() }
        }, header: header, lines: {
            // **THE LINES STAND WHILE IT GOES, AS EVERY PRIVATE SEND'S
            // (2026-12-12, user: "tacit should be the same as every other").**
            if !sending || out.inFlight || paper { MoveReceiptSteps(steps: deckSteps, disabled: sending) }
        }, content: {
            Group {
                if open == .amount, !sending {
                    MoveDeckKeys {
                        MoveQuickKeys(keys: MoveQuickKeys.shares.map { p in
                            let text = TacitShieldSheet.maxText(most * Double(p) / 100)
                            return .share(p, on: most > 0 && amount == text) { inDollars = false; amount = text; withAnimation(DS.Motion.standard) { open = nil } }
                        }, disabled: most <= 0)
                        MoveKeypad(text: inDollars ? Binding(get: { dollars }, set: { dollars = $0; amount = TacitDollars.tac(fromUSD: $0) }) : $amount,
                                   places: inDollars ? 2 : 8, keyHeight: MoveSentence.bigKeyHeight, big: true)
                    }
                } else if open == .to, !sending {
                    deckList { DSBubbleStack { toChoices } }
                } else if sending {
                    // **THE SHARED STEPS (2026-11-27, the Move review: Tacit
                    // drew its own rows):** the sentence and `PrivateStepRows`,
                    // as Railgun's and Aztec's sends draw theirs; the finish
                    // under them.
                    MoveDeckStatus(linesStand: out.inFlight || paper, sentence: { MovePhrase(sentenceWords) }) {
                        if let run = stepsRun { PrivateStepRows(run: run).transition(.opacity) }
                        slowBlock
                        finish
                    }
                } else {
                    deckList { receipt }
                }
            }
        }, word: { foot })
        .animation(DS.Motion.standard, value: open)
        .moveSendCheck(payee, into: $check)
        .dsNameAlert("Save this Tacit address", isPresented: Binding(holding: $saving), text: $savingName,
                     message: Text(verbatim: saving.map { AddressTail.short($0) } ?? ""),
                     save: {
            if let address = saving, !savingName.trimmingCharacters(in: .whitespaces).isEmpty {
                AddressBook.shared.setName(savingName, for: address, networks: ["tacit"])
                DSHaptic.success()
            }
            saving = nil
        }, cancel: { saving = nil })
        // **THE SCAN STARTS WITH THE SHEET (2026-11-27, user: "it says
        // reading the fee, which takes a while, a long while").** A quote
        // scans the chain for your notes first; the engine keeps what it
        // scanned, so one scan while you type makes your own quote quick.
        .task {
            guard TacitEngine.shared.isOpen, out.quote == nil, !DemoMode.isActive else { return }
            let t = Date()
            _ = try? await (payTo == nil ? TacitEngine.shared.outQuote(units: 1) : TacitEngine.shared.payQuote(units: 1))
            NSLog("tacitOut| scanned ahead in %.1f s", Date().timeIntervalSince(t))
        }
        .task(id: amount) {
            try? await Task.sleep(for: .milliseconds(500))
            guard !sending, let tac, tac > 0, tac <= held else { return }
            await out.quote(tac: tac)
        }
        // **MAX IS WHAT CAN GO, NOT WHAT YOU HOLD (user, 2026-12-10: "it
        // worked but then said this … something about doing max").** Before
        // the account opens, Max is the whole balance; the hold opens it and
        // reads the most that can go, under it by the fee, and the send
        // stopped. Max then becomes that most, ready to hold again.
        .onChange(of: out.step) { _, step in
            guard case .failed(let why) = step, why == TacitOut.Stop.moreThanCanGo.words,
                  amount == TacitShieldSheet.maxText(held), out.quote?.most != nil, most > 0, most < held else { return }
            let fits = TacitShieldSheet.maxText(most)
            inDollars = false
            out.reset()
            amount = fits
        }
        .task(id: to) {
            // What is owed to someone else is never yours to claim.
            if let to, elseTo == nil { await out.readOwed(to) }
        }
        // The rate Withdraw says, read once an hour.
        #if DEBUG || TESTS
        .task { if let f = PhoneTests.take(), let a = f.amount { amount = a; open = nil } }
        #endif
        .task { if payTo == nil, elseTo == nil { await TacitAccount.shared.readChainYield() } }
        // In Move's tray the send goes behind it.
        .onAppear {
            out.sheetUp = true
            out.onAway = chrome.moveTray ? { chrome.moveTray = false } : nil
        }
        .onDisappear {
            out.sheetUp = false
            out.onAway = nil
        }
        .onAppear {
            // A finished send keeps its receipt for its own page. On another
            // person's it would say they were paid.
            if out.step == .done, out.payTo != payTo || out.elseTo?.lowercased() != elseTo?.lowercased() { out.finish() }
            // Reset while it still knows who the last one paid.
            out.reset()
            // A send under way keeps who it pays.
            if !out.inFlight { out.payTo = payTo }
            // And now that it is someone else: what was handed before was not
            // theirs, so a failure here is tried again, never said to be done.
            if payTo != nil { out.reset() }
            // Again fills its amount; otherwise it opens empty, as every Move
            // page does: Max is a key (2026-11-27).
            if amount.isEmpty, let startAmount { amount = startAmount }
        }
    }

    private var sending: Bool {
        switch out.step {
        case .opening, .proving, .handing, .landing, .collecting, .done: return true
        default: return false
        }
    }

    // MARK: - The deck

    /// The amount's digits scramble while the proof is made.
    private var provingCover: MovePrivateCover {
        let proven = switch out.step { case .handing, .landing, .collecting, .done: true; default: false }
        return MovePrivateCover(from: true, to: payTo != nil, working: out.step == .proving, proven: proven)
    }

    /// Answered, and on through the end: the page is the slip.
    private var paper: Bool { (open == nil || sending) && !amount.isEmpty }

    private var deckSteps: [MoveDeckStep] {
        let mark = MoveRowMark(token: "TAC")
        var out: [MoveDeckStep] = [
            MoveDeckStep(id: "from", word: String(localized: "From"), answered: true, value: "Tacit", glyph: "lock.fill") { leave() },
        ]
        if let payTo {
            // A saved name keeps its tail, to check by (as Railgun's do).
            let name = (AddressBook.shared.name(for: payTo) ?? payName).map { "\($0) · \(AddressTail.short(payTo))" } ?? AddressTail.short(payTo)
            out.append(MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: name, face: payTo) { leave() })
        } else if let paying {
            // A name keeps its tail, to check by.
            let tail = AddressTail.short(paying)
            let who = elseWho.flatMap { $0 == tail ? nil : "\($0) · \(tail)" } ?? tail
            out.append(MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: who, face: paying) { leave() })
        } else {
            out.append(MoveDeckStep(id: "to", word: String(localized: "To"), on: open == .to, answered: true,
                                    value: toCoSigner ? String(localized: "Co-signer") : String(localized: "Your public account"),
                                    face: toCoSigner ? coSigner : YourAccountDemo.shownAddress) { toggle(.to) })
        }
        out.append(MoveDeckStep(id: "token", word: String(localized: "Token"), answered: true,
                                value: payTo == nil ? "TAC · Ethereum" : "TAC · Tacit chain", mark: mark, fixed: true) {})
        out.append(MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: open == .amount, answered: !amount.isEmpty,
                                value: TacitDollars.value(amount: amount, dollars: dollars, inDollars: inDollars, typing: open == .amount),
                                accessory: TacitDollars.price == nil ? nil : AnyView(MoveUnitFlip(symbol: "TAC", dollars: inDollars, tokens: amount, price: TacitDollars.price) { on in
                                    withAnimation(DS.Motion.standard) {
                                        inDollars = on
                                        if on { dollars = TacitDollars.usd(fromTAC: amount) }
                                    }
                                }),
                                fieldNote: TacitDollars.note(amount: amount, have: TacitShieldSheet.maxText(most), inDollars: inDollars), warn: blocked != nil,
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

    /// Where back to public lands: your Casberi account or your co-signer.
    @ViewBuilder private var toChoices: some View {
        // Named as Move names it everywhere.
        toRow(String(localized: "Your public account"), picked: !toCoSigner) { pick(false) }
        if coSigner != nil {
            toRow(String(localized: "Co-signer"), picked: toCoSigner) { pick(true) }
        }
    }

    private func toRow(_ name: String, picked: Bool, act: @escaping () -> Void) -> some View {
        Button {
            act()
            withAnimation(DS.Motion.standard) { open = .amount }
        } label: {
            HStack(spacing: DS.Space.s2) {
                Text(verbatim: name).dsText(.body20).foregroundStyle(picked ? DS.moveInk : DS.textPrimary)
                Spacer(minLength: DS.Space.s2)
                if picked { Image(systemName: "checkmark").dsGlyph(.body, weight: .semibold).foregroundStyle(DS.moveInk) }
            }
            .frame(minHeight: MoveDeck.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityAddTraits(picked ? [.isSelected] : [])
    }

    /// **WHAT IT EARNED, WITHDRAWING, as Aave's and Olla's say
    /// it:** the TAC the Tacit chain's fees added to your shares since this
    /// phone first knew the rate, and the rate it earns.
    private var earnFacts: [MoveDeckFacts.Fact] {
        guard let r = account.reading else { return [] }
        var out: [MoveDeckFacts.Fact] = []
        if let earned = r.earnedTAC, earned >= 0.0001, let since = r.earnedSince {
            let usd = account.tacPrice.map { LendMove.usd(earned * $0) }
            let day = since.formatted(.dateTime.month(.abbreviated).day())
            let tac = "\(TacitAccountRows.amount(earned)) TAC"
            // **ONE LINE A FACT (user, 2026-12-17: "the earned status is mis
            // aligned"):** the day joins the word, the value is one figure.
            out.append(.init(name: String(localized: "Earned since \(day)"), value: usd ?? tac, lead: .token("TAC")))
        }
        if let rate = account.earnRateOver(r), let pct = AaveLend.rateOnly(rate.apy) {
            out.append(.init(name: String(localized: "Last \(rate.days) days"), value: String(localized: "\(pct) a year"),
                             lead: .symbol("chart.line.uptrend.xyaxis")))
        }
        return out
    }

    /// **HOW HIDDEN, WHERE YOU SEND (as Privacy Pools' is):**
    /// the notes on the Tacit chain at the last reading, the crowd this
    /// send's note is one of. A row of the receipt, never a loose grey line
    /// under it (user, 2026-12-17: "the hidden amount also looks like an error").
    private var hiddenFact: [MoveDeckFacts.Fact] {
        guard let notes = account.reading?.chainNotes else { return [] }
        return [.init(name: String(localized: "Hidden among"), value: String(localized: "\(notes.formatted()) notes"), lead: .symbol("eye.slash"))]
    }

    /// The receipt under the lines: Tacit's fee and when it lands, as every
    /// private send's facts (`MoveDeckFacts`).
    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            if !check.findings.isEmpty { MoveSendWarnings(check: check) { payInstead?($0) } }
            // A fee not yet quoted is left out, never drawn as a dash.
            // To someone else it ends in the open, said as Privacy Pools' send says it.
            MoveDeckFacts(facts: (elseTo == nil ? [] : [
                MoveDeckFacts.Fact(name: String(localized: "Reaches"), value: elseName == "Starfish" ? String(localized: "Your Starfish") : String(localized: "Their public account"),
                                   lead: .symbol(elseName == "Starfish" ? "lock.fill" : "person")),
            ]) + (feeWords.map { [MoveDeckFacts.Fact(name: String(localized: "Fee"), value: $0, lead: .symbol("dollarsign"))] } ?? []) + [
                MoveDeckFacts.Fact(name: elseTo == nil ? String(localized: "Arrives") : String(localized: "Takes"),
                                   value: elseTo != nil ? String(localized: "a few minutes") : payTo == nil ? String(localized: "In a few minutes") : String(localized: "In about a minute"), lead: .symbol("clock.fill")),
            ] + (payTo == nil && elseTo == nil ? earnFacts : []) + hiddenFact)
            if case .failed(let why) = out.step {
                // A failure in the attention ink, as every private send's.
                Text(verbatim: PrivateSendSteps.shared.shown(why)).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func pick(_ coSignerPicked: Bool) {
        DSHaptic.selection()
        toCoSigner = coSignerPicked
    }

    /// Back to public, in dollars as every Earn page says its fee (user,
    /// 2026-11-27): Tacit's cut, which its own payout comes out of. A
    /// pay stays on the Tacit chain, a Send and no Ethereum fee: in TAC.
    private var feeWords: String? {
        guard let q = out.quote, let fee = TacitEngineWire.tac(q.fee) else { return nil }
        // Merging your notes first is part of what this send costs.
        let merging = q.merge.flatMap { TacitEngineWire.tac($0.fee) } ?? 0
        let tac = NSDecimalNumber(decimal: fee + merging).doubleValue
        let text = TacitShieldSheet.tacText(tac)
        return payTo == nil ? (account.feeCost(tac: tac)?.amount ?? text) : text
    }

    // MARK: - Sending

    /// "1.5 TAC to your public account", the sentence over the steps.
    private var sentenceWords: String {
        let place = payTo.map { AddressTail.short($0) } ?? elseWho ?? (toCoSigner ? String(localized: "Co-signer") : String(localized: "your public account"))
        return String(localized: "\(TacitAccountRows.amount(Double(out.units) / 1e8)) TAC to \(place)")
    }

    /// Proved on this phone, Tacit takes it, then (back to public) Tacit
    /// pays it to your address. Quiet: the send says its own ending.
    @MainActor static func plan(collects: Bool) -> PrivateSendSteps.Plan {
        var steps: [PrivateSendSteps.Step] = [
            .proving,
            PrivateSendSteps.Step(key: .sent, running: String(localized: "Tacit is taking it"), done: String(localized: "Tacit took it")),
        ]
        if collects {
            steps.append(PrivateSendSteps.Step(key: .signing, running: String(localized: "Arriving"), done: String(localized: "Arrived")))
        }
        return PrivateSendSteps.Plan(steps: steps)
    }

    /// The run the steps draw, while this send goes.
    private var stepsRun: PrivateSendSteps.Run? {
        let steps = PrivateSendSteps.shared
        // Opened again over a send behind it: its steps, from there.
        if steps.awayFrom == .tacitOut, let behind = steps.away { return behind }
        guard let run = steps.run, run.kind == .move, run.plan == Self.plan(collects: payTo == nil) else { return nil }
        return run
    }

    /// **THE WAIT IS TACIT'S (user, 2026-12-17: "it never took it"):** past
    /// five minutes on one block, said so, and that closing Casberi loses
    /// nothing: the take-out is written down and taken up again (`resume`).
    private var slowBlock: some View {
        TimelineView(.periodic(from: .now, by: 20)) { _ in
            if out.waitsOnBlock {
                Text("Between blocks. Casberi watches if you close.")
                    .dsText(.body20).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, DS.Space.s4)
            }
        }
    }

    @ViewBuilder private var finish: some View {
        // **SAY WHERE IT LANDED (user, 2026-11-25: "it said success but i
        // can't tell if it worked or not").** The amount paid out and the
        // place, and what that place now holds.
        if case .done = out.step, let paid = out.paidTAC, let payTo {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                // One finish for every private move.
                PrivateFinishLines(headline: PrivateFinish.headline("\(TacitAccountRows.amount(paid)) TAC",
                                                                    to: .theirPrivate(PrivateFinish.who(payTo))))
                    .onAppear { chrome.rain(sources: ["Wallet"]) }
                // **SAVE WHO YOU PAID (as Railgun's):** one
                // field, the address under it; the book files it as Tacit's.
                if AddressBook.shared.name(for: payTo) == nil {
                    Button {
                        savingName = payName ?? ""
                        saving = payTo
                    } label: {
                        HStack(spacing: DS.Space.s2) {
                            Text("Save \(AddressTail.short(payTo))").dsText(.heading20).foregroundStyle(DS.moveInk)
                            Spacer(minLength: DS.Space.s2)
                        }
                        .frame(minHeight: DSFeed.headHeight)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, DS.Space.s6)
        } else if case .done = out.step, let paid = out.paidTAC, let who = elseWho {
            PrivateFinishLines(headline: PrivateFinish.headline("\(TacitAccountRows.amount(paid)) TAC", to: .theirPublic(who),
                                                                onItsWay: out.paidPending))
                .onAppear { chrome.rain(sources: ["Wallet"]) }
                .padding(.top, DS.Space.s6)
        } else if case .done = out.step, let paid = out.paidTAC {
            let place = toCoSigner ? String(localized: "your co-signer") : String(localized: "your public account")
            let now = toCoSigner ? account.reading?.publicTAC : account.reading?.accountTAC
            // Sent, not yet seen: on its way, never "is in".
            PrivateFinishLines(headline: PrivateFinish.headline("\(TacitAccountRows.amount(paid)) TAC",
                                                                to: toCoSigner ? .yours(place) : .yourPublic,
                                                                onItsWay: out.paidPending),
                               note: out.paidPending ? nil : now.map { String(localized: "It holds \(TacitAccountRows.amount($0)) TAC now") })
                .onAppear { chrome.rain(sources: ["Wallet"]) }
            .padding(.top, DS.Space.s6)
        }
    }

    // MARK: - The foot

    /// **THE FOOT SAYS WHY IT CAN'T ACT:** said where the act
    /// would be, amber, while the keys are down; typing, the field says it.
    private var blocked: String? {
        guard open != .amount, TacitDollars.note(amount: amount, have: TacitShieldSheet.maxText(most), inDollars: false)?.ink == DS.attentionInk else { return nil }
        return String(localized: "More than you have")
    }

    @ViewBuilder private var foot: some View {
        Group {
            switch out.step {
            case .ready where blocked != nil:
                MoveFootWord(word: blocked ?? "", ink: DS.attentionInk)
            case .ready where whyNot != nil:
                // A grey "Hold to send" read as a hold that did not fire
                // (user, 2026-12-10): the foot says what it waits on.
                MoveFootWord(word: whyNot ?? "", ink: DS.textSecondary)
            case .ready:
                MoveHoldWord(word: DemoMode.isActive ? String(localized: "Not in the demo") : check.holdWord,
                             ink: check.holdInk(DS.moveInk), enabled: canSend && check.covers(payee)) {
                    guard let to else { return }
                    Task { await out.send(to: to) }
                }
                // A warning that lands mid-hold starts the hold again.
                .id(check.holdID)
            case .done:
                MoveFootWord(word: String(localized: "Done")) { out.finish(); leave() }
            case .failed:
                // After a withdrawal was handed, never a second one from here:
                // Collect, which reads what is owed again.
                if out.isToOthers, out.handed {
                    // Tacit has it and pays them: nothing to claim, and never a second send from here.
                    MoveFootWord(word: String(localized: "Done")) { out.finish(); leave() }
                } else if payTo == nil, elseTo == nil, out.owedWei > 0 || out.handed {
                    MoveFootWord(word: String(localized: "Claim")) { Task { await out.collectOwed() } }
                } else {
                    MoveFootWord(word: String(localized: "Try again")) {
                        out.reset()
                        if let tac { Task { await out.quote(tac: tac) } }
                    }
                }
            case .opening:
                // Your wallet signs Tacit's message: the account opens here,
                // after you have read the fee.
                // Only while it does (user, 2026-12-02: "nothing happens after
                // this", of these words long after the signature).
                MoveFootWord(word: account.openingWord, ink: DS.textSecondary)
            case .proving:
                MoveFootWord(word: TacitSpendStage.shared.words ?? String(localized: "Preparing…"), ink: DS.textSecondary)
            case .handing, .landing:
                MoveFootWord(word: String(localized: "Sending…"), ink: DS.textSecondary)
            case .collecting:
                MoveFootWord(word: String(localized: "Arriving"), ink: DS.textSecondary)
            default:
                if payTo == nil, elseTo == nil, out.owedWei > 0 {
                    // Owed from an earlier try: collected before anything new.
                    MoveFootWord(word: String(localized: "Claim")) { Task { await out.collectOwed() } }
                } else {
                    MoveFootWord(word: footWaiting, ink: DS.textSecondary)
                }
            }
        }
    }

    private var tooLittle: Bool { if let atLeast, let tac { tac < atLeast } else { false } }
    private var atLeastWords: String { String(localized: "At least \(TacitStarfish.amountText(atLeast ?? 0, "TAC"))") }

    private var canSend: Bool {
        // Open or not: the account opens at the hold.
        guard !DemoMode.isActive, to != nil, yourAccount != nil, coSigner != nil, let tac, tac > 0, tac <= most, !tooLittle,
              out.quote != nil else { return false }
        return true
    }

    /// Why the hold cannot send yet, in the foot's words; nil when it can
    /// (or in the demo, whose hold says so itself).
    private var whyNot: String? {
        guard !DemoMode.isActive, !canSend else { return nil }
        if yourAccount == nil || coSigner == nil { return String(localized: "Needs your account and co-signer") }
        guard let tac, tac > 0 else { return String(localized: "Type an amount") }
        if tac > most { return String(localized: "More than you have") }
        if tooLittle { return atLeastWords }
        if out.quote == nil { return String(localized: "Reading the fee…") }
        return nil
    }

    private var footWaiting: String {
        if DemoMode.isActive { return String(localized: "Not in the demo") }
        guard let tac, tac > 0 else { return String(localized: "Type an amount") }
        if tac > most { return String(localized: "More than it holds") }
        if tooLittle { return atLeastWords }
        return String(localized: "Reading the fee…")
    }
}
