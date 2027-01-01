import SwiftUI
import SwiftData

/// **A PRIVATE SEND'S STEPS AS ROWS.** One view for every
/// private balance (Aztec's and Railgun's), so the two read the same: a step
/// that is done wears the confirm check and its own seconds, the one running
/// the spinner and its seconds so far, the next an empty circle. A failed run
/// draws its reason on the step it failed at, in attention ink (Try again is
/// the caller's act). It takes no place on screen of its own: the caller
/// puts it under the sentence or in the foot.
///
/// `confirmed` leads with a done row that has no seconds, for what the person
/// did before the clock started ("Confirmed with Face ID").
struct PrivateStepRows: View {
    let run: PrivateSendSteps.Run
    var confirmed: String? = nil

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                if let confirmed {
                    line(.done, words: confirmed, time: nil)
                }
                ForEach(run.plan.steps.indices, id: \.self) { i in
                    row(i, now: context.date)
                }
            }
        }
    }

    enum Phase { case done, now, next, failed }

    static func phase(_ i: Int, of run: PrivateSendSteps.Run) -> Phase {
        let current = run.currentIndex
        if run.ok == true { return .done }
        if run.ok == false, i == current { return .failed }
        return i < current ? .done : i == current && run.isRunning ? .now : .next
    }

    static func seconds(_ from: Date, _ to: Date) -> String {
        String(localized: "\(max(0, Int(to.timeIntervalSince(from).rounded()))) s")
    }

    @ViewBuilder private func row(_ i: Int, now: Date) -> some View {
        let step = run.plan.steps[i]
        let phase = Self.phase(i, of: run)
        let span = run.span(i)
        let time: String? = switch phase {
        case .done: span.start.flatMap { s in span.end.map { Self.seconds(s, $0) } }
        case .now: span.start.map { Self.seconds($0, now) }
        case .next, .failed: nil
        }
        let words = switch phase {
        case .done: step.done
        case .failed: run.reason ?? (run.swap ? String(localized: "Not swapped") : String(localized: "Not sent"))
        case .now, .next: i == run.currentIndex ? run.unseen ?? step.running : step.running
        }
        line(phase, words: words, time: time)
    }

    private func line(_ phase: Phase, words: String, time: String?) -> some View {
        DSStepRow(mark: Self.mark(phase), title: words,
                  ink: phase == .now ? DS.textPrimary : phase == .done ? DS.textSecondary
                      : phase == .failed ? DS.attentionInk : DS.textTertiary,
                  // Wraps, never "…" (the review of 2026-11-27).
                  lineLimit: phase == .failed ? 3 : 2,
                  fact: time)
    }

    static func mark(_ phase: Phase) -> DSStepMark {
        switch phase {
        case .done: .done
        case .now: .now
        case .next: .next
        case .failed: .failed
        }
    }
}

/// **THE RING IS THE PROGRESS.** One arc per step around the
/// destination's mark: a step done is drawn, the one under way breathes, one
/// to come is faint. Landed, every arc is the confirm green; failed, the
/// step it failed at is amber; waiting on you, pink. It is the spinner, the
/// steps and the result at once, and never a percentage it cannot know.
struct StepRing: View {
    let run: PrivateSendSteps.Run
    let subject: StepSubject
    static let side: CGFloat = 44
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false

    var body: some View {
        let count = max(1, run.plan.steps.count)
        let current = run.currentIndex
        // A network's mark is a disc, an app's a squircle: the ring follows.
        let shape = RoundedRectangle(cornerRadius: subject.brand == nil ? Self.side / 2 : 13, style: .continuous)
        let gap: CGFloat = count > 1 ? 0.022 : 0
        ZStack {
            ForEach(0..<count, id: \.self) { i in
                shape
                    .trim(from: CGFloat(i) / CGFloat(count) + gap, to: CGFloat(i + 1) / CGFloat(count) - gap)
                    .stroke(ink(i, current: current), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .opacity(i == current && run.isRunning && run.waitingOnYou == nil && dim ? 0.3 : 1)
            }
            if subject.brand != nil || subject.network != nil {
                MoveRowMark(network: subject.network, brand: subject.brand, size: 30)
            } else {
                Image(systemName: "arrow.up.arrow.down").dsGlyph(.body).foregroundStyle(DS.textSecondary)
            }
        }
        .frame(width: Self.side, height: Self.side)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(DS.Motion.breathe) { dim = true }
        }
        .accessibilityHidden(true)
    }

    private func ink(_ i: Int, current: Int) -> Color {
        if run.ok == true { return DS.confirm }
        if i < current { return DS.textPrimary }
        guard i == current else { return DS.textTertiary.opacity(0.45) }
        if run.ok == false { return DS.attention }
        return run.waitingOnYou != nil ? DS.moveInk : DS.textPrimary
    }
}

/// **THE SEND'S CARD, for both its callers.** A row of Activity
/// on glass: the ring and the mark, who it is to over the step under way,
/// the money over the seconds. Shut (`expanded` false) it is the ring and
/// the seconds. Landed, the line says where it went; failed, the reason in
/// the attention ink and "Try again" as a word, the card being the button.
struct StepCardLabel: View {
    let run: PrivateSendSteps.Run
    let now: Date
    let subject: StepSubject
    var expanded = true
    /// What the line says once it lands; the last step's own word without it.
    var landed: String? = nil

    var body: some View {
        let failed = run.ok == false
        let done = run.ok == true
        let step = run.plan.steps[run.currentIndex]
        let waiting = run.ended == nil ? run.waitingOnYou : nil
        // Max's sends count, "2 of 3" (2026-11-27).
        let count = run.part.flatMap { k in run.parts.map { String(localized: " · \(k) of \($0)") } } ?? ""
        let line = failed ? run.reason ?? (run.swap ? String(localized: "Not swapped") : String(localized: "Not sent"))
            : run.unseen ?? waiting ?? (done ? landed ?? step.done : step.running + count)
        HStack(spacing: DS.Space.s3) {
            StepRing(run: run, subject: subject)
            if expanded {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: subject.name)
                        .dsText(.body20).foregroundStyle(DS.textPrimary)
                        .lineLimit(1)
                    Text(verbatim: line)
                        .dsText(.label15)
                        .foregroundStyle(failed ? DS.attentionInk : waiting != nil ? DS.moveInk : DS.textSecondary)
                        // Never cut off with "…" and never shrunk (owner,
                        // 2026-12-18: a shrunk long line beside full-size
                        // words "looked messy"): a step wraps to two lines,
                        // a reason to as many as it needs.
                        .lineLimit(failed ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                    if failed {
                        // A verb is a word: the card is the button.
                        // Under the reason, never beside it: a column of its
                        // own squeezed the reason to a word a line and cut it
                        // at four (2026-11-30).
                        Text("Try again").dsText(.label15).fontWeight(.semibold).foregroundStyle(DS.moveInk)
                            .padding(.top, DS.Space.s1)
                    }
                }
                Spacer(minLength: DS.Space.s2)
            }
            VStack(alignment: .trailing, spacing: 2) {
                if expanded, let amount = subject.amount {
                    Text(verbatim: amount)
                        .dsText(.price20).foregroundStyle(DS.textPrimary)
                        .monospacedDigit().lineLimit(1)
                }
                if !failed, waiting == nil || !expanded {
                    // The seconds stand apart in fixed digits, so the line
                    // never changes width as they tick.
                    Text(verbatim: PrivateStepRows.seconds(run.started, run.ended ?? now))
                        .dsText(.label15).foregroundStyle(DS.textSecondary).monospacedDigit()
                }
            }
        }
        .padding(.leading, DS.Space.s2)
        .padding(.trailing, DS.Space.s4)
        .padding(.vertical, DS.Space.s2)
        .frame(maxWidth: expanded ? 400 : nil)
        .dsGlass(cornerRadius: DS.Radius.card)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(subject.name), \(line)"))
    }
}

/// **MOVE'S SEND, BEHIND ITS SHEET (user, after a send within
/// Aztec took 34 s to prove and 75 s to send: "would be good if checking and
/// proving and then sending is in the background").** Once Face ID and the
/// co-signer have answered, the sheet closes and this floats over the tab
/// bar: the step under way and its seconds. Landed, it goes and the app's
/// own toast says so (user: "we need to have toasts when these
/// background actions complete"). A failure stays, and its tap opens the
/// sentence again with the reason on its step and Try again.
/// Mounted on the shell, and it ticks only while there is a send to draw.
///
/// **ON HOME IT IS THE ONE PLACE THAT SAYS THE MOVE,** from its first step
/// to its last word. Home's thread once said the same move in a bubble at its
/// head, which came in and went in a frame each and pushed Home down and up,
/// and the bar came up only to say the end: two places for one move. When the
/// bar has said how the move ended it goes into the month's row, which is
/// where the move now counts (`leave`).
struct MoveStepCapsule: View {
    /// Home is in front: no pushed page, no Move menu. There the bar stands
    /// only long enough for its last word to be read (`homeHolds`), since the
    /// month's row under it takes the result.
    var overHome = false
    /// No page is pushed over the shell's own.
    var onShell = false
    @State private var steps = PrivateSendSteps.shared
    @State private var railgunSync = RailgunSync.shared
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// **THE TOAST IS A SLIP OF PAPER (user, 2026-12-06, of the mock "the
    /// toast is paper from the start": "that is great!").** A move behind
    /// its sheet prints out of the bottom edge of the screen: what is
    /// moving and to whom at its head, then a line per step as it is
    /// reached, the one under way counting its seconds. Landed, the stamp
    /// lands beside the amount with a thump; it stands `holds` seconds,
    /// tears off at the edge and falls away. Failed, its line is amber with
    /// the reason, and it stays for its tap to try again.
    ///
    /// The landed move whose stamp is down, by its start.
    @State private var stamped: Date?
    /// Torn off at the edge, lifting before it falls.
    @State private var torn: Date?
    /// Leaving: into the month's row, or off the foot.
    @State private var dropped: Date?
    /// Where the bar stands on the screen.
    @State private var stands = CGRect.zero
    /// The month's row as the bar left, where Home showed it.
    @State private var into: CGRect?
    /// How long the stamped slip stands before it tears.
    static let holds: TimeInterval = 4
    /// On Home the month's row takes the result: the bar stays only long
    /// enough for its last word to be read, then goes into it.
    static let homeHolds: TimeInterval = 1.2
    /// From landing until the slip has gone: its last line, the stamp, the
    /// hold and the way out. A toast after it waits this.
    static let lands: TimeInterval = 0.45 + 0.12 + 0.6 + holds + DS.Motion.rowTrip
    /// Clear of the iPad's and the Mac's bar (62 pt and its gap). On the
    /// phone the bar's foot is the back disc's (`FootBarSeat`).
    static let overBand: CGFloat = 84
    /// The Move button's column on the phone: its disc and the gap before it.
    static let moveColumn: CGFloat = 86
    /// What the stamped slip feeds up, so its last line clears the edge.
    static let stampedLift: CGFloat = 28

    /// Landed: the bar has the foot, and the back disc is out of its way.
    private var opened: Bool {
        guard PhoneHome.isOn, !chrome.moveTray, let run = steps.away else { return false }
        return run.ok == true && !rowSaysIt(run)
    }

    var body: some View {
        ZStack {
            if let run = steps.away, !rowSaysIt(run) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    slip(run, now: context.date)
                }
                .frame(maxWidth: PhoneHome.isOn ? .infinity : 400, alignment: PhoneHome.isOn ? .leading : .center)
                // The toast's own slot, margin to margin on Home.
                .padding(.leading, PhoneHome.isOn ? DS.Space.s4 : DSRoomChassis.leadInset)
                .padding(.trailing, !PhoneHome.isOn ? DSRoomChassis.leadInset
                    : chrome.homeInFront ? DS.Space.s4 : ToastPill.moveClearance)
                // It comes up out of the edge it prints from.
                .transition(FootBarArrival(reduceMotion: reduceMotion))
            }
        }
        .animation(DS.Motion.standard, value: opened)
        .onChange(of: opened, initial: true) { _, on in chrome.slipHasFoot = on }
        .animation(DS.Motion.standard, value: steps.away.map { !rowSaysIt($0) } ?? false)
        // **LANDED (amending the toast):** the stamp, the
        // hold, the tear. Under Move's sheet the slip is covered, so the
        // toast still says it there.
        .onChange(of: steps.away?.ok) { _, ok in
            guard ok == true, let run = steps.away else { return }
            let words = steps.awayLanded ?? run.plan.steps[run.currentIndex].done
            NSLog("moveStepCapsule| landed | %@", words)
            if chrome.moveTray {
                // A finish rains behind Move's sheet, where no
                // slip can be seen.
                chrome.rain(sources: ["Wallet"])
                steps.clearAway()
                chrome.flash(words)
                return
            }
            // **NO RAIN OVER A SLIP (2026-12-07):** the stamp is the
            // finish; tiles showering as it printed were two motions for
            // one event.
            land(run.started)
        }
        .onChange(of: steps.away == nil) { _, gone in
            if gone { stamped = nil; torn = nil; dropped = nil; into = nil; kept = nil }
        }
        // The month's row says what it said as the bar came up until the bar
        // reaches it (`HomeMonthHold`). A move that is over and did not land
        // has nothing to bring it, and the row is let go at once.
        .onChange(of: monthWaits, initial: true) { _, waits in
            if waits { HomeMonthHold.shared.hold(HomeChat.shared.monthSpent) } else { HomeMonthHold.shared.release() }
        }
        .onChange(of: liveSubject, initial: true) { _, live in
            guard let live, let started = steps.away?.started else { return }
            kept = (started, live)
        }
        #if DEBUG
        .task { await Self.playSample() }
        #endif
        // The first Railgun sync on this phone finished: said
        // where Move is not open; open, its row already turned to the price.
        .onChange(of: railgunSync.firstReady) { _, _ in
            guard !chrome.moveTray else { return }
            chrome.flash(String(localized: "Railgun is ready"))
            NSLog("railgunSync| first sync ready")
        }
    }

    /// **ONE PLACE SAYS IT (user, 2026-12-15: "we have two toast like things
    /// for swapping").** On Transactions the move is already a row: its step
    /// and seconds in Under way, then its day's row once it lands, so no slip
    /// stands over the list. A failure leaves the row and comes back here,
    /// for its tap to try again.
    ///
    /// Home is the other way round: the bar says the move there and Home's
    /// thread does not (`FeedScreen.homeUnderWay`), since a bubble for it
    /// moved the whole of Home twice for news the foot can carry.
    private func rowSaysIt(_ run: PrivateSendSteps.Run) -> Bool {
        guard PhoneHome.isOn, onShell, chrome.walletScope == nil else { return false }
        let transactions = chrome.walletStanding && chrome.walletSection == .activity
        return transactions && (run.isRunning || run.ok == true)
    }

    /// A move is behind its sheet and has not ended otherwise than landed.
    private var monthWaits: Bool {
        guard let run = steps.away else { return false }
        return run.isRunning || run.ok == true
    }

    /// The month's row, or the Earn key for a deposit: where Home is in front
    /// with nothing over it and the whole of it is on the screen.
    private func landsOn(deposit: Bool) -> CGRect? {
        guard PhoneHome.isOn, overHome, chrome.homeInFront, !chrome.moveTray, chrome.homeAdding == nil else { return nil }
        return PageRow.shown(deposit ? EarnLanding.key : HomeChat.Row.month.id, itself: deposit)
    }

    /// The move put money into Earn.
    private func isDeposit(_ started: Date) -> Bool {
        guard steps.awayFrom == .earn || steps.awayFrom == .tacitJoin else { return false }
        return EarnLanding.shared.took(since: started)
    }

    /// The word that ends it, felt once, a rest to read it, the way out, then
    /// the run goes.
    private func land(_ started: Date) {
        Task { @MainActor in
            // The last step's line prints first.
            try? await Task.sleep(for: .milliseconds(450))
            guard steps.away?.started == started else { return }
            withAnimation(reduceMotion ? DS.Motion.swap : DS.Motion.stamp) { stamped = started }
            try? await Task.sleep(for: .milliseconds(120))
            // The move's end is felt here and nowhere else on the bar.
            DSHaptic.paper()
            NSLog("moveStepCapsule| stamped")
            try? await Task.sleep(for: .milliseconds(600))
            // A send that reverted meanwhile stays, amber, for its tap.
            guard steps.away?.started == started, steps.away?.ok == true else { stamped = nil; return }
            if !reduceMotion { withAnimation(DS.Motion.folder) { torn = started } }
            try? await Task.sleep(for: .seconds(PhoneHome.isOn && overHome ? Self.homeHolds : Self.holds))
            guard steps.away?.started == started, steps.away?.ok == true else { stamped = nil; torn = nil; return }
            await leave(started)
            guard steps.away?.started == started, steps.away?.ok == true else { return }
            steps.clearAway()
        }
    }

    /// **THE BAR GOES INTO THE MONTH'S ROW.** Home's month is where a move
    /// now counts, so the bar that said it shrinks down into that row, and as
    /// it gets there the row's figure turns to what the month has come to and
    /// is circled, once. With the row off the screen, or Home not in front,
    /// the bar sinks off the foot on the same clock. Reduce Motion: it fades
    /// where it stands and the figure changes.
    ///
    /// **A DEPOSIT GOES INTO THE EARN KEY INSTEAD** (`EarnLanding`): the
    /// month's figure is what you spent, and it is not that.
    private func leave(_ started: Date) async {
        // Put away by hand as its rest ended: one way out, not two.
        guard dropped != started else {
            try? await Task.sleep(for: .seconds(DS.Motion.rowTrip))
            return
        }
        let deposit = isDeposit(started)
        let row = landsOn(deposit: deposit)
        into = row
        withAnimation(reduceMotion ? DS.Motion.swap : DS.Motion.sink) { dropped = started }
        NSLog("moveStepCapsule| leaves %@", row == nil ? "off the foot" : deposit ? "into Earn" : "into the month")
        try? await Task.sleep(for: .seconds(reduceMotion ? DS.Motion.duration : DS.Motion.rowTrip))
        // The row's circle and its one tick start as the figure turns
        // (`HomeFigureCircle`), with no beat after the bar.
        if row != nil, deposit { if !reduceMotion { EarnLanding.shared.pressKey() } }
        else if row != nil { HomeFigureCircle.barArrived = .now }
        HomeMonthHold.shared.release()
        HomeChat.shared.reread()
    }

    @ViewBuilder private func slip(_ run: PrivateSendSteps.Run, now: Date) -> some View {
        let head = marked(Self.head(from: steps.awayFrom, subject: subject, swap: run.swap, network: subject.networkName ?? Self.networkName(chrome)))
        let stamp = stamped == run.started ? head.stamp : nil
        let isTorn = torn == run.started
        let isDropped = dropped == run.started
        Button { tapped(run) } label: {
            MoveSlip(run: run, now: now, head: head, stamp: stamp, torn: isTorn)
        }
        .buttonStyle(PressSpring())
        // Where it stands before it is moved. On its way its own place on the
        // screen changes too, and measured then it only ever got halfway.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if dropped != run.started { stands = $0 } }
        // Glass does not tear or tilt: it goes into the row, or sinks away.
        .modifier(FootBarLeaves(gone: isDropped ? 1 : 0, own: stands, row: into, reduceMotion: reduceMotion))
        // A landed slip can be put away early: a pull down sends it on its way.
        .simultaneousGesture(DragGesture(minimumDistance: 16).onEnded { drag in
            guard run.ok == true, stamp != nil, !isDropped, drag.translation.height > 24 else { return }
            Task { @MainActor in
                await leave(run.started)
                if steps.away?.started == run.started { steps.clearAway() }
            }
        })
        .accessibilityHint(Text(run.ok == false ? "Opens the send" : "Opens Activity"))
    }

    /// The head with its subject's mark.
    private func marked(_ head: SlipHead) -> SlipHead {
        var head = head
        head.token = subject.amount.flatMap { a in a.split(separator: " ").last.map(String.init) }
            .flatMap { $0.contains(where: \.isLetter) ? $0 : nil }
        head.network = subject.network
        head.brand = subject.brand
        head.to = subject.amount == nil ? nil : subject.name
        return head
    }

    private func tapped(_ run: PrivateSendSteps.Run) {
        if run.ok == false || (run.unseen != nil && run.reason != nil && Self.keepsNoRow(steps.awayFrom)) { retry(run); return }
        DSHaptic.selection()
        guard run.ok == true else {
            // Under way: Activity holds it, its steps and its seconds. Taken
            // and not yet seen, the slip goes once looked at: what the chain
            // says later is told by `PublicPending`, not by this paper.
            if run.unseen != nil { withAnimation(DS.Motion.standard) { steps.clearAway() } }
            chrome.openWalletActivity()
            return
        }
        // Landed: its own receipt once the wallet has read it, Activity
        // until then.
        let thing = Self.landedThing(since: run.started, in: context)
        withAnimation(DS.Motion.standard) { steps.clearAway() }
        if let thing, let url = URL(string: "casberi://thing/\(thing.uuidString)") {
            openURL(url)
        } else {
            chrome.openWalletActivity()
        }
    }

    /// Whether a move that may have gone leaves nothing in Transactions: Tacit
    /// and Starfish write their row at the end, and their page holds the rest.
    static func keepsNoRow(_ source: PrivateSendSteps.Source?) -> Bool {
        switch source {
        case .tacitIn, .tacitOut, .tacitFarm, .tacitSwap, .tacitJoin, .starfishOut, .starfishSwap: true
        default: false
        }
    }

    /// The move the wallet has read since `started`: the newest money
    /// moved, sent or swapped, at or after it began.
    static func landedThing(since started: Date, in context: ModelContext) -> UUID? {
        let since = started.addingTimeInterval(-120)
        var d = FetchDescriptor<Thing>(predicate: #Predicate<Thing> { $0.capturedAt >= since && $0.transferDirection != nil },
                                       sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        d.fetchLimit = 8
        let things = ((try? context.fetch(d)) ?? []).filter { $0.isLive && $0.transferDirection != "received" }
        return things.first?.id
    }

    /// The send that failed: the sentence it came from, with its reason
    /// and Try again; with no sentence kept, only the word to put away.
    private func retry(_ run: PrivateSendSteps.Run) {
        // The sentence it came from, with its reason and Try again;
        // with no sentence kept, there is only the word to put away.
        if AztecMove.kept != nil, steps.awayFrom == .aztec {
            chrome.moveAztec = .send
            chrome.moveTray = true
        } else if let kept = RailgunMove.kept, steps.awayFrom == .railgun {
            chrome.moveRailgun = .init(contract: kept.wanted, takeBack: kept.mode != .swap, recipient: kept.recipient,
                                       swap: kept.mode == .swap)
            chrome.moveTray = true
        } else if let kept = LendMove.kept, steps.awayFrom == .earn {
            // Earn on the market that failed, the reason said again:
            // a new deck reads it fresh.
            let why = run.reason
            withAnimation(DS.Motion.standard) { steps.clearAway() }
            LendMove.opening = (kept.chainId, kept.symbol)
            LendMove.openingPot = kept.pot
            LendMove.kept = nil
            chrome.moveLend = kept.mode
            chrome.moveTray = true
            if let why { chrome.flash(why, tone: .failure, seconds: 6) }
        } else if steps.awayFrom == .tacitIn, TacitShield.shared.step == .readyToSign {
            // Proved behind the sheet: the sheet again, on
            // its steps, Hold to sign in the foot.
            withAnimation(DS.Motion.standard) { steps.bringBack() }
            chrome.moveTacitIn = true
            chrome.moveTray = true
        } else if steps.awayFrom == .tacitIn || steps.awayFrom == .tacitOut {
            // Tacit's own sheet again, the reason said once more:
            // it opens fresh, as every Move page does.
            let why = run.reason
            let into = steps.awayFrom == .tacitIn
            withAnimation(DS.Motion.standard) { steps.clearAway() }
            if into { chrome.moveTacitIn = true } else { chrome.moveTacitOut = true }
            chrome.moveTray = true
            if let why { chrome.flash(why, tone: .failure, seconds: 6) }
        } else if steps.awayFrom == .tacitFarm, let lpAsset = TacitFarmOut.shared.lpAsset {
            // The farm's Withdraw again: running, its
            // rows; failed, its reason and Try again.
            withAnimation(DS.Motion.standard) { steps.bringBack() }
            chrome.moveTacitFarm = lpAsset
            chrome.moveTray = true
        } else if steps.awayFrom == .starfishOut {
            // Starfish's Take out again, the reason said once more: it opens
            // fresh, as every Move page does.
            let why = run.reason
            let symbol = TacitStarfish.shared.takeOutSymbol
            withAnimation(DS.Motion.standard) { steps.clearAway() }
            if let symbol {
                chrome.moveStarfishOut = symbol
                chrome.moveTray = true
            }
            if let why { chrome.flash(why, tone: .failure, seconds: 6) }
        } else if steps.awayFrom == .starfishSwap {
            // Its page again on the token it sold, the reason said once more.
            let why = run.reason
            withAnimation(DS.Motion.standard) { steps.clearAway() }
            chrome.moveStarfishSwap = StarfishSwap.shared.from
            chrome.moveTray = true
            if let why { chrome.flash(why, tone: .failure, seconds: 6) }
        } else if steps.awayFrom == .tacitSwap || steps.awayFrom == .tacitJoin {
            // Swap or Earn again, the reason said once more: the page opens
            // fresh, as every Move page does.
            let why = run.reason
            let swap = steps.awayFrom == .tacitSwap
            withAnimation(DS.Motion.standard) { steps.clearAway() }
            chrome.moveAsk = swap ? "swap" : "earn"
            chrome.moveTray = true
            if let why { chrome.flash(why, tone: .failure, seconds: 6) }
        } else if steps.awayFrom == .move {
            // Move again, on the sentence it kept (`moveDraft`), the
            // reason said once more.
            let why = run.reason
            withAnimation(DS.Motion.standard) { steps.clearAway() }
            // Straight onto its verb, past the phone's menu.
            if let d = chrome.moveDraft { chrome.moveAsk = d.verb == .send ? "send" : "swap" }
            chrome.moveTray = true
            if let why { chrome.flash(why, tone: .failure, seconds: 6) }
        } else if steps.awayFrom == .poolsSwap {
            // Its page again on the token it sold, the reason said once more.
            let why = run.reason
            withAnimation(DS.Motion.standard) { steps.clearAway() }
            chrome.movePoolsSwap = PoolsSwap.shared.from
            chrome.moveTray = true
            if let why { chrome.flash(why, tone: .failure, seconds: 6) }
        } else if steps.awayFrom == .privacyPools {
            // Privacy Pools keeps no sentence: its Send again, the
            // reason said once more (the review of 2026-11-27). A move in
            // opens as it was typed (2026-12-23).
            let why = run.reason
            withAnimation(DS.Motion.standard) { steps.clearAway() }
            PrivateMove.resume = PrivateMove.failedIn
            PrivateMove.failedIn = nil
            chrome.movePrivately = PrivateMove.resume == nil ? .send : .deposit
            chrome.moveTray = true
            if let why { chrome.flash(why, tone: .failure, seconds: 6) }
        } else {
            withAnimation(DS.Motion.standard) { steps.clearAway() }
        }
    }

    /// The slip's head: what moved, and where. The stamp says how it ended,
    /// once: no line repeats it.
    struct SlipHead: Equatable {
        let title: String
        var line: String?
        let stamp: String
        /// Its mark: the token moving on its network's badge, else the
        /// network's, or the place's own.
        var token: String?
        var network: String?
        var brand: String?
        /// Who it is to, where the head is an amount.
        var to: String?
    }

    static func head(from source: PrivateSendSteps.Source?, subject: StepSubject, swap: Bool,
                     network: String?) -> SlipHead {
        switch source {
        case .move:
            if swap {
                return SlipHead(title: subject.name, line: network, stamp: String(localized: "Swapped"))
            }
            let to = network.map { String(localized: "To \(subject.name) · \($0)") } ?? String(localized: "To \(subject.name)")
            guard let amount = subject.amount else { return SlipHead(title: subject.name, line: network, stamp: String(localized: "Sent")) }
            return SlipHead(title: String(amount.drop { $0 == "−" }), line: to, stamp: String(localized: "Sent"))
        case .aztec, .railgun:
            let place = subject.brand ?? subject.name
            if subject.name != place {
                return SlipHead(title: subject.name, line: String(localized: "Privately on \(place)"),
                                stamp: swap ? String(localized: "Swapped") : String(localized: "Sent"))
            }
            return SlipHead(title: place, stamp: swap ? String(localized: "Swapped") : String(localized: "Done"))
        case .privacyPools:
            // Moving in, what went and where; a send says only its place.
            if let amount = subject.amount {
                return SlipHead(title: amount, line: String(localized: "To \(subject.name)"), stamp: String(localized: "Sent"))
            }
            return SlipHead(title: subject.name, stamp: String(localized: "Sent"))
        case .poolsSwap:
            return SlipHead(title: subject.name, line: String(localized: "Privately in Privacy Pools"), stamp: String(localized: "Swapped"))
        case .starfishSwap:
            // Handed over: what it brings is still to come.
            return SlipHead(title: subject.name, line: String(localized: "Privately in Starfish"), stamp: String(localized: "On its way"))
        case .tacitIn:
            return SlipHead(title: subject.name, stamp: String(localized: "Private"))
        case .tacitSwap:
            return SlipHead(title: subject.name, line: String(localized: "Privately on Tacit"), stamp: String(localized: "Swapped"))
        case .tacitJoin:
            return SlipHead(title: subject.name, line: String(localized: "Tacit's farm"), stamp: String(localized: "Deposited"))
        case .tacitOut, .starfishOut, .tacitFarm, .earn, nil:
            return SlipHead(title: subject.name, stamp: String(localized: "Done"))
        }
    }

    #if DEBUG
    /// `-awayReceiptSample send|swap|private|long|earn`: a move behind its sheet with
    /// nothing sent, Checking, Signing, Sending a second and a half apart,
    /// then landed, so its receipt prints out of the card (NSLogs
    /// `awayReceipt:`).
    nonisolated(unsafe) static var sample: StepSubject?
    nonisolated(unsafe) static var sampleNetwork: String?
    private static var sampled = false
    @MainActor private static func playSample() async {
        guard !sampled, let raw = UserDefaults.standard.string(forKey: "awayReceiptSample"), !raw.isEmpty else { return }
        sampled = true
        // The sample moves no money, so the month's row starts under its
        // figure and turns to it as the bar arrives.
        if raw != "earn" { HomeMonthHold.shared.sample(less: 120) }
        try? await Task.sleep(for: .seconds(6))
        let steps = PrivateSendSteps.shared
        let swap = raw == "swap"
        let source: PrivateSendSteps.Source = raw == "private" ? .railgun : raw == "earn" ? .earn : .move
        sample = raw == "private" ? StepSubject(name: "ana.eth", brand: "Railgun")
            : raw == "earn" ? StepSubject(name: "Deposit 25 USDC on Aave", network: MoveSentence.networkMark(chainId: 8453))
            : swap ? StepSubject(name: "ETH → USDC", network: MoveSentence.networkMark(chainId: 8453))
            : StepSubject(name: "ana.eth", amount: "−120 USDC", network: MoveSentence.networkMark(chainId: 8453))
        sampleNetwork = "Base"
        // `long`: a claim link's landed words, long enough to wrap (2026-12-18).
        let done = raw == "earn" ? "Deposited on Aave" : swap ? "Swapped on Base" : raw == "long" ? "0.25 ETH is on its way to your link on Ethereum, ready to share" : "Sent on Base"
        steps.forget(.move)
        steps.begin(.move, plan: .init(steps: [.checking, .signing, .init(key: .sent, running: swap ? "Swapping on Base" : "Sending on Base", done: done)]), swap: swap)
        steps.sendAway(from: source, landed: done)
        NSLog("[Casberi] awayReceipt: sample %@", raw)
        try? await Task.sleep(for: .seconds(1.5))
        steps.mark(.signing, from: source)
        try? await Task.sleep(for: .seconds(1.5))
        steps.mark(.sent, from: source)
        try? await Task.sleep(for: .seconds(1.5))
        steps.finish(from: source)
        // The demo lends $150 on Base: $25 of it is the sample's.
        if raw == "earn" { EarnLanding.shared.paid(into: "earn|8453|USDC", before: 125, added: 25) }
        NSLog("[Casberi] awayReceipt: landed")
    }
    #endif

    /// What changes when the card should open: the step, a wait, the end.
    static func beat(_ run: PrivateSendSteps.Run?) -> String? {
        run.map { "\($0.started.timeIntervalSince1970)|\($0.currentIndex)|\($0.waitingOnYou ?? "")|\($0.ok.map { $0 ? "ok" : "failed" } ?? "")" }
    }

    /// Who the send behind the sheet is to, read off the sentence its sheet
    /// kept; a place's own name where no one is named.
    /// **THE SLIP NAMES WHAT MOVES, NEVER "MOVE" (user, 2026-12-06: "i
    /// HATE that it says 'move' b/c nobody knows what that means").** The
    /// sentence is read while Move is open; once its sheet closes the draft
    /// is gone, so the subject read then is kept for the run.
    private var subject: StepSubject {
        if let live = liveSubject { return live }
        if let kept, kept.started == steps.away?.started { return kept.subject }
        return StepSubject(name: steps.away?.swap == true ? String(localized: "Swap") : String(localized: "Send"))
    }

    /// The subject read while it is still on the page.
    @State private var kept: (started: Date, subject: StepSubject)?

    private var liveSubject: StepSubject? {
        #if DEBUG
        if let sample = Self.sample { return sample }
        #endif
        if let said = steps.awaySubject { return said }
        switch steps.awayFrom {
        case .move:
            guard let d = chrome.moveDraft else { return nil }
            let network = MoveSentence.networkMark(d.network)
            if d.verb == .swap, let buy = d.buy?.token.symbol {
                return StepSubject(name: d.symbol.map { "\($0) → \(buy)" } ?? "→ \(buy)", network: network)
            }
            let to = d.to.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = to.isEmpty ? d.network.name : to.hasPrefix("0x") && to.count > 20 ? AddressTail.short(to) : to
            let amount = d.amount.contains(where: { ("1"..."9").contains($0) })
                ? (d.inDollars ? "−$\(d.amount)" : "−\(d.amount)" + (d.symbol.map { " \($0)" } ?? "")) : nil
            return StepSubject(name: name, amount: amount, network: network)
        case .aztec:
            return StepSubject(name: Self.named(AztecMove.kept?.recipient) ?? "Aztec", brand: "Aztec")
        case .railgun:
            return StepSubject(name: Self.named(RailgunMove.kept?.recipient) ?? "Railgun", brand: "Railgun")
        case .privacyPools:
            return StepSubject(name: "Privacy Pools", brand: "Privacy Pools")
        case .poolsSwap:
            return StepSubject(name: PoolsSwap.shared.pair, brand: "Privacy Pools")
        case .tacitIn, .tacitOut, .tacitFarm:
            return StepSubject(name: "Tacit", brand: "Tacit")
        case .starfishOut:
            return StepSubject(name: "Starfish", brand: "Tacit")
        case .starfishSwap:
            return StepSubject(name: StarfishSwap.shared.pair, brand: "Tacit")
        case .tacitSwap:
            return StepSubject(name: "ETH → \(TacitSwap.shared.to ?? "TAC")", brand: "Tacit")
        case .tacitJoin:
            return StepSubject(name: TacitFarmJoin.shared.name ?? "Tacit", brand: "Tacit")
        case .earn:
            // What went where: "Earn" alone did not say which way it moved.
            if let move = LendMove.kept, let m = move.market {
                return StepSubject(name: move.sentence(m), network: MoveSentence.networkMark(chainId: m.chainId))
            }
            return StepSubject(name: String(localized: "Earn"))
        case nil:
            return nil
        }
    }

    /// The network the sentence kept, by name.
    private static func networkName(_ chrome: ShellChrome) -> String? {
        #if DEBUG
        if let sampleNetwork { return sampleNetwork }
        #endif
        return chrome.moveDraft?.network.name
    }

    /// A recipient as a name: an address by its tail, a name as written.
    private static func named(_ recipient: String?) -> String? {
        guard let r = recipient?.trimmingCharacters(in: .whitespacesAndNewlines), !r.isEmpty else { return nil }
        return r.count > 20 && !r.contains(".") ? AddressTail.short(r) : r
    }
}

/// **THE MOVE BEHIND ITS SHEET, IN ACTIVITY (user, 2026-12-05: "it should be
/// in the feed in activity").** While a move runs behind its sheet
/// (`PrivateSendSteps.away`), Activity's Under way group leads with it: the
/// step under way, the steps done and its seconds. Landed, the row goes and
/// the transfer it became takes its place in the day; failed, the capsule
/// keeps it, with its tap to try again. It is a fact, not a control.
struct MoveUnderWayRow: View {
    @State private var steps = PrivateSendSteps.shared

    /// A move is running behind its sheet.
    @MainActor static var shown: Bool { PrivateSendSteps.shared.away?.isRunning == true }

    var body: some View {
        if let run = steps.away, run.isRunning {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                DSFeedRow(name: run.waitingOnYou ?? run.plan.steps[run.currentIndex].running,
                          line: Text(verbatim: Self.line(run, now: context.date))) {
                    DSSpinner(size: .small)
                } trailing: {
                    EmptyView()
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// "Checked · Signed · 12 s": the steps behind it, then the seconds.
    static func line(_ run: PrivateSendSteps.Run, now: Date) -> String {
        let done = run.plan.steps.prefix(run.currentIndex).map(\.done)
        return (done + [PrivateStepRows.seconds(run.started, now)]).joined(separator: " · ")
    }
}
