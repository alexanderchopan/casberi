import SwiftUI

/// **BACK TO PUBLIC (prd §1977).** Tacit's other Send, drawn inside Move as
/// Make private is (`TacitShieldSheet`): private TAC on the Tacit chain back to
/// your Casberi account or your co-signer. To, Token, Amount with Max, Fee,
/// then three steps: Proved on this phone, Tacit takes it, Collected by your
/// account with Face ID. TAC owed from an earlier try leads with Collect.
struct TacitOutSheet: View {
    @Bindable var out = TacitOut.shared
    @Bindable var account = TacitAccount.shared
    var leave: () -> Void
    /// Another Tacit account (prd §1982): a private send, not back to public.
    var payTo: String? = nil
    /// The .wei name `payTo` was found by (prd §2031).
    var payName: String? = nil
    /// The amount Again fills in (prd §1983).
    var startAmount: String? = nil
    /// Opened from Earn: Earn · Deposit · Withdraw in the title's place (prd §2005).
    var header: AnyView? = nil
    @State private var amount = ""
    /// $ | TAC (`TacitDollars`).
    @State private var inDollars = false
    @State private var dollars = ""
    @State private var toCoSigner = false
    /// **A NEW ADDRESS OF YOURS (`FreshExit`, switched off in Release):**
    /// asked for in To, then picked (never used, its key signing).
    @State private var toFresh = false
    @State private var fresh: FreshExit.Picked?
    @State private var freshFailed: String?
    /// The Tacit address being named after a send (prd §1983).
    @State private var saving: String?
    @State private var savingName = ""

    private var coSigner: String? { YourAccountFacts.coSigners.first }
    private var yourAccount: String? { YourAccountKey.address }
    private var to: String? { toFresh ? fresh?.address : toCoSigner ? coSigner : yourAccount }
    /// The new address is offered only with the switch on, out of the demo.
    private var offersFresh: Bool { FreshExit.enabled && !DemoMode.isActive && payTo == nil }
    private var held: Double { account.reading?.privateTAC ?? 0 }
    /// What can go: held, and no more than the quote's most once read.
    private var most: Double {
        guard let m = out.quote?.most.flatMap(TacitEngineWire.tac) else { return held }
        return min(held, NSDecimalNumber(decimal: m).doubleValue)
    }
    private var tac: Double? { Double(amount.replacingOccurrences(of: ",", with: ".")) }

    @Environment(\.moveBack) private var moveBack
    @Environment(ShellChrome.self) private var chrome
    /// The step whose list or keys stand in the deck (prd §1931).
    @State private var open: Open? = .amount
    private enum Open { case amount, to }

    /// **MOVE'S DECK, AS RAILGUN'S (prd §1983, §1927):** the lines are the
    /// sentence's words as chips, the amount on Move's own keys, then the
    /// receipt; while it goes, its steps; at the end, where it landed.
    var body: some View {
        MoveReceiptDeck(title: String(localized: "Send"), inTray: true, backDisabled: out.inFlight, paper: open == nil && !sending, back: {
            withAnimation(DS.Motion.standard) { moveBack?() ?? leave() }
        }, header: header, lines: {
            // **THE LINES STAND WHILE IT GOES, AS EVERY PRIVATE SEND'S
            // (2026-12-12, user: "tacit should be the same as every other").**
            if !sending || out.inFlight { MoveReceiptSteps(steps: deckSteps, disabled: out.inFlight) }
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
                    deckList { DSBubbleStack(pointed: true) { toChoices } }
                } else if sending {
                    // **THE SHARED STEPS (2026-11-27, the Move review: Tacit
                    // drew its own rows):** the sentence and `PrivateStepRows`,
                    // as Railgun's and Aztec's sends draw theirs; the finish
                    // under them.
                    MoveDeckStatus(linesStand: out.inFlight, sentence: { MovePhrase(sentenceWords) }) {
                        if let run = stepsRun { PrivateStepRows(run: run).transition(.opacity) }
                        finish
                    }
                } else {
                    deckList { receipt }
                }
            }
        }, word: { foot })
        .animation(DS.Motion.standard, value: open)
        .alert("Save this Tacit address", isPresented: Binding(get: { saving != nil }, set: { if !$0 { saving = nil } })) {
            TextField("Name", text: $savingName)
            Button("Save") {
                if let address = saving, !savingName.trimmingCharacters(in: .whitespaces).isEmpty {
                    AddressBook.shared.setName(savingName, for: address, networks: ["tacit"])
                    DSHaptic.success()
                }
                saving = nil
            }
            Button("Cancel", role: .cancel) { saving = nil }
        } message: {
            Text(verbatim: saving.map { AddressTail.short($0) } ?? "")
        }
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
        // stopped. Max then becomes that most, ready to hold again (§2072).
        .onChange(of: out.step) { _, step in
            guard case .failed(let why) = step, why == TacitOut.Stop.moreThanCanGo.words,
                  amount == TacitShieldSheet.maxText(held), out.quote?.most != nil, most > 0, most < held else { return }
            let fits = TacitShieldSheet.maxText(most)
            inDollars = false
            out.reset()
            amount = fits
        }
        .task(id: to) {
            // A new address is read by nothing before it is used.
            if let to, !toFresh { await out.readOwed(to) }
        }
        // The rate Withdraw says (prd §2005), read once an hour.
        .task { if payTo == nil { await TacitAccount.shared.readChainYield() } }
        // In Move's tray the send goes behind it (prd §2003).
        .onAppear {
            out.sheetUp = true
            out.onAway = chrome.moveTray ? { chrome.moveTray = false } : nil
        }
        .onDisappear {
            out.sheetUp = false
            out.onAway = nil
        }
        .onAppear {
            // A send under way keeps who it pays.
            if !out.inFlight { out.payTo = payTo }
            out.reset()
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

    private var deckSteps: [MoveDeckStep] {
        let mark = MoveRowMark(token: "TAC")
        var out: [MoveDeckStep] = [
            MoveDeckStep(id: "from", word: String(localized: "From"), answered: true, value: "Tacit", glyph: "lock.fill") { leave() },
        ]
        if let payTo {
            // A saved name keeps its tail, to check by (as Railgun's §1965a).
            let name = (AddressBook.shared.name(for: payTo) ?? payName).map { "\($0) · \(AddressTail.short(payTo))" } ?? AddressTail.short(payTo)
            out.append(MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: name, face: payTo) { leave() })
        } else {
            out.append(MoveDeckStep(id: "to", word: String(localized: "To"), on: open == .to, answered: true,
                                    value: toFresh ? (fresh == nil ? String(localized: "Checking a new address…") : String(localized: "New address"))
                                        : toCoSigner ? String(localized: "Co-signer") : String(localized: "Your public account"),
                                    face: toCoSigner || toFresh ? nil : YourAccountDemo.shownAddress) { toggle(.to) })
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
                                fieldNote: TacitDollars.note(amount: amount, have: TacitShieldSheet.maxText(most), inDollars: inDollars), warn: blocked != nil) { toggle(.amount) })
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
        // Named as Move names it everywhere (prd §1986 item 3).
        toRow(String(localized: "Your public account"), picked: !toCoSigner && !toFresh) { pick(false) }
        if coSigner != nil {
            toRow(String(localized: "Co-signer"), picked: toCoSigner && !toFresh) { pick(true) }
        }
        if offersFresh {
            toRow(String(localized: "A new address, not linked to your deposit"), picked: toFresh) { pickFresh() }
        }
    }

    private func toRow(_ name: String, picked: Bool, act: @escaping () -> Void) -> some View {
        Button {
            act()
            withAnimation(DS.Motion.standard) { open = .amount }
        } label: {
            HStack(spacing: DS.Space.s2) {
                Text(verbatim: name).dsText(.body17).foregroundStyle(picked ? DS.pickInk : DS.textPrimary)
                Spacer(minLength: DS.Space.s2)
                if picked { Image(systemName: "checkmark").dsGlyph(.body, weight: .semibold).foregroundStyle(DS.pickInk) }
            }
            .frame(minHeight: MoveDeck.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityAddTraits(picked ? [.isSelected] : [])
    }

    /// **WHAT IT EARNED, WITHDRAWING (prd §2005), as Aave's and Olla's say
    /// it:** the TAC the Tacit chain's fees added to your shares since this
    /// phone first knew the rate, and the rate it earns.
    private var earnFacts: [MoveDeckFacts.Fact] {
        guard let r = account.reading else { return [] }
        var out: [MoveDeckFacts.Fact] = []
        if let earned = r.earnedTAC, earned >= 0.0001, let since = r.earnedSince {
            let usd = account.tacPrice.map { LendMove.usd(earned * $0) }
            let day = since.formatted(.dateTime.month(.abbreviated).day())
            let tac = "\(TacitAccountRows.amount(earned)) TAC"
            out.append(.init(name: String(localized: "Earned"),
                             value: usd.map { String(localized: "\(tac) (\($0)) since \(day)") } ?? String(localized: "\(tac) since \(day)"), lead: .token("TAC")))
        }
        if let rate = account.earnRateOver(r), let pct = AaveLend.rateOnly(rate.apy) {
            out.append(.init(name: String(localized: "Earns"), value: String(localized: "\(pct) a year · last \(rate.days) days"), lead: .none))
        }
        return out
    }

    /// The receipt under the lines: Tacit's fee and when it lands, as every
    /// private send's facts (`MoveDeckFacts`).
    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            // A fee not yet quoted is left out, never drawn as a dash.
            MoveDeckFacts(title: String(localized: "This send"), facts: (feeWords.map { [MoveDeckFacts.Fact(name: String(localized: "Fee"), value: $0, lead: .symbol("dollarsign"))] } ?? []) + [
                MoveDeckFacts.Fact(name: String(localized: "Arrives"),
                                   value: payTo == nil ? String(localized: "In a few minutes") : String(localized: "In about a minute"), lead: .symbol("clock.fill")),
            ] + (payTo == nil ? earnFacts : []))
            // **HOW HIDDEN, WHERE YOU SEND (prd §1983, as Privacy Pools'
            // §1738):** the notes on the Tacit chain at the last reading, the
            // crowd this send's note is one of. It advises, never blocks.
            if let notes = account.reading?.chainNotes {
                Text("Hidden among \(notes.formatted()) notes on the Tacit chain")
                    .dsText(.body17).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let freshFailed {
                Text(verbatim: freshFailed).dsText(.body17).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if case .failed(let why) = out.step {
                // A failure in the attention ink, as every private send's.
                Text(verbatim: PrivateSendSteps.shared.shown(why)).dsText(.body17).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func pick(_ coSignerPicked: Bool) {
        DSHaptic.selection()
        toCoSigner = coSignerPicked
        toFresh = false
        fresh = nil
        freshFailed = nil
    }

    /// A new address no exit has used; again after a try that booked one.
    private func pickFresh() {
        DSHaptic.selection()
        toFresh = true
        fresh = nil
        freshFailed = nil
        Task { @MainActor in
            do {
                let picked = try await FreshExit.pick(tokens: [TacitPocket.tacToken])
                if toFresh { fresh = picked }
            } catch {
                if toFresh { freshFailed = FreshExit.words(error) }
            }
        }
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
        let place = payTo.map { AddressTail.short($0) } ?? (out.freshTo != nil ? String(localized: "a new address of yours")
            : toCoSigner ? String(localized: "Co-signer") : String(localized: "your public account"))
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

    @ViewBuilder private var finish: some View {
        // **SAY WHERE IT LANDED (user, 2026-11-25: "it said success but i
        // can't tell if it worked or not").** The amount paid out and the
        // place, and what that place now holds.
        if case .done = out.step, let paid = out.paidTAC, let payTo {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                // One finish for every private move (prd §1990).
                PrivateFinishLines(headline: PrivateFinish.headline("\(TacitAccountRows.amount(paid)) TAC",
                                                                    to: .theirPrivate(PrivateFinish.who(payTo))))
                    .onAppear { chrome.rain(sources: ["Wallet"]) }
                // **SAVE WHO YOU PAID (prd §1983, as Railgun's §1965):** one
                // field, the address under it; the book files it as Tacit's.
                if AddressBook.shared.name(for: payTo) == nil {
                    Button {
                        savingName = payName ?? ""
                        saving = payTo
                    } label: {
                        HStack(spacing: DS.Space.s2) {
                            Text("Save \(AddressTail.short(payTo))").dsText(.heading17).foregroundStyle(DS.pickInk)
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
        } else if case .done = out.step, let paid = out.paidTAC, out.freshTo != nil {
            PrivateFinishLines(headline: PrivateFinish.headline("\(TacitAccountRows.amount(paid)) TAC",
                                                                to: .yours(String(localized: "a new address of yours"))))
                .onAppear { chrome.rain(sources: ["Wallet"]) }
                .padding(.top, DS.Space.s6)
        } else if case .done = out.step, let paid = out.paidTAC {
            let place = toCoSigner ? String(localized: "your co-signer") : String(localized: "your public account")
            let now = toCoSigner ? account.reading?.publicTAC : account.reading?.accountTAC
            // Sent, not yet seen: on its way, never "is in" (prd §1988).
            PrivateFinishLines(headline: PrivateFinish.headline("\(TacitAccountRows.amount(paid)) TAC",
                                                                to: toCoSigner ? .yours(place) : .yourPublic,
                                                                onItsWay: out.paidPending),
                               note: out.paidPending ? nil : now.map { String(localized: "It holds \(TacitAccountRows.amount($0)) TAC now") })
                .onAppear { chrome.rain(sources: ["Wallet"]) }
            .padding(.top, DS.Space.s6)
        }
    }

    // MARK: - The foot

    /// **THE FOOT SAYS WHY IT CAN'T ACT (prd §2068):** said where the act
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
                MoveHoldWord(word: DemoMode.isActive ? String(localized: "Not in the demo") : String(localized: "Hold to send"),
                             enabled: canSend) {
                    guard let to else { return }
                    let exit = toFresh ? fresh : nil
                    Task { await out.send(to: to, fresh: exit) }
                }
            case .done:
                MoveFootWord(word: String(localized: "Done")) { out.finish(); leave() }
            case .failed:
                // After a withdrawal was handed, never a second one from here:
                // Collect, which reads what is owed again.
                if payTo == nil, out.freshTo == nil, out.owedWei > 0 || out.handed {
                    MoveFootWord(word: String(localized: "Claim")) { Task { await out.collectOwed() } }
                } else {
                    MoveFootWord(word: String(localized: "Try again")) {
                        // A new address a try booked is never used twice.
                        if toFresh, let fresh, FreshExit.isExit(fresh.address) { pickFresh() }
                        out.reset()
                        if let tac { Task { await out.quote(tac: tac) } }
                    }
                }
            case .opening:
                // Your wallet signs Tacit's message: the account opens here,
                // after you have read the fee (prd §2013).
                // Only while it does (user, 2026-12-02: "nothing happens after
                // this", of these words long after the signature).
                MoveFootWord(word: account.openingWord, ink: DS.textSecondary)
            case .proving:
                MoveFootWord(word: String(localized: "Proving…"), ink: DS.textSecondary)
            case .handing, .landing:
                MoveFootWord(word: String(localized: "Sending…"), ink: DS.textSecondary)
            case .collecting:
                MoveFootWord(word: String(localized: "Arriving"), ink: DS.textSecondary)
            default:
                if payTo == nil, out.owedWei > 0, !(to.map(FreshExit.isExit) ?? false) {
                    // Owed from an earlier try: collected before anything new.
                    MoveFootWord(word: String(localized: "Claim")) { Task { await out.collectOwed() } }
                } else {
                    MoveFootWord(word: footWaiting, ink: DS.textSecondary)
                }
            }
        }
    }

    private var canSend: Bool {
        // Open or not: the account opens at the hold (prd §2013).
        guard !DemoMode.isActive, to != nil, yourAccount != nil, coSigner != nil, !toFresh || offersFresh, let tac, tac > 0, tac <= most,
              out.quote != nil else { return false }
        return true
    }

    /// Why the hold cannot send yet, in the foot's words; nil when it can
    /// (or in the demo, whose hold says so itself).
    private var whyNot: String? {
        guard !DemoMode.isActive, !canSend else { return nil }
        if yourAccount == nil || coSigner == nil { return String(localized: "Needs your account and co-signer") }
        if toFresh && (!offersFresh || fresh == nil) { return String(localized: "Checking a new address…") }
        guard let tac, tac > 0 else { return String(localized: "Type an amount") }
        if tac > most { return String(localized: "More than you have") }
        if out.quote == nil { return String(localized: "Reading the fee…") }
        return nil
    }

    private var footWaiting: String {
        if DemoMode.isActive { return String(localized: "Not in the demo") }
        guard let tac, tac > 0 else { return String(localized: "Type an amount") }
        if tac > most { return String(localized: "More than it holds") }
        return String(localized: "Reading the fee…")
    }
}
