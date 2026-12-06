import SwiftUI

/// **A PRIVATE SEND'S STEPS AS ROWS (prd §1700w, §1700x).** One view for every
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
        case .now, .next: step.running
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

/// **THE AZTEC BROWSER'S CAPSULE (prd §1700w, the canvas's C).** After Approve
/// the sheet goes and the app's page waits on Casberi; this floats above the
/// page's foot while the transaction is checked, proved and handed to Aztec,
/// says "Sent to Aztec" with its seconds, and goes two seconds later. A
/// failure stays until tapped. A call that never needs a second (an
/// authorisation, no proof) never draws it. Glass: it is the floating layer.
struct AztecStepCapsule: View {
    @State private var steps = PrivateSendSteps.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let run = steps.run
            let shown = run.map { Self.shows($0, at: context.date) } ?? false
            ZStack {
                if shown, let run {
                    capsule(run, now: context.date)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(DS.Motion.standard, value: shown)
        }
    }

    /// An app's send, once it has taken a second or passed its first step;
    /// its success for two seconds after; its failure until put away.
    static func shows(_ run: PrivateSendSteps.Run, at now: Date) -> Bool {
        guard run.kind == .app else { return false }
        guard let ended = run.ended else {
            return run.currentIndex > 0 || now.timeIntervalSince(run.started) >= 1
        }
        if run.ok == false { return true }
        return run.reachedNetwork && now.timeIntervalSince(ended) < 2
    }

    /// An app's transaction names no one: Aztec is where it goes.
    static let subject = StepSubject(name: "Aztec", brand: "Aztec")

    @ViewBuilder private func capsule(_ run: PrivateSendSteps.Run, now: Date) -> some View {
        if run.ok == false {
            Button { withAnimation(DS.Motion.standard) { steps.clear() } } label: { StepCardLabel(run: run, now: now, subject: Self.subject) }
                .buttonStyle(PressSpring())
                .accessibilityHint(Text("Dismisses"))
        } else {
            StepCardLabel(run: run, now: now, subject: Self.subject).allowsHitTesting(false)
        }
    }
}

/// Who a send behind its sheet is to, how much, and whose mark it wears
/// (prd §2026): the card is the Activity row the send is about to become.
struct StepSubject: Equatable {
    /// The other side, or the pair when the money stays yours.
    var name: String
    /// The money, signed as Activity signs it; nil where none is known.
    var amount: String? = nil
    /// An app's or a place's mark, by its catalogue name (a squircle).
    var brand: String? = nil
    /// A network's bundled mark (a circle).
    var network: String? = nil
}

/// **THE RING IS THE PROGRESS (prd §2026).** One arc per step around the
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
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { dim = true }
        }
        .accessibilityHidden(true)
    }

    private func ink(_ i: Int, current: Int) -> Color {
        if run.ok == true { return DS.confirm }
        if i < current { return DS.textPrimary }
        guard i == current else { return DS.textTertiary.opacity(0.45) }
        if run.ok == false { return DS.attention }
        return run.waitingOnYou != nil ? DS.pickInk : DS.textPrimary
    }
}

/// **THE SEND'S CARD (prd §2026), for both its callers.** A row of Activity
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
            : waiting ?? (done ? landed ?? step.done : step.running + count)
        HStack(spacing: DS.Space.s3) {
            StepRing(run: run, subject: subject)
            if expanded {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: subject.name)
                        .dsText(.body17).foregroundStyle(DS.textPrimary)
                        .lineLimit(1)
                    Text(verbatim: line)
                        .dsText(.fact15)
                        .foregroundStyle(failed ? DS.attentionInk : waiting != nil ? DS.pickInk : DS.textSecondary)
                        // Never cut off with "…": a step shrinks first (the
                        // review of 2026-11-27), a reason wraps to say it all.
                        .lineLimit(failed ? nil : 1).minimumScaleFactor(failed ? 1 : 0.75)
                        .fixedSize(horizontal: false, vertical: true)
                    if failed {
                        // A verb is a word (prd §746): the card is the button.
                        // Under the reason, never beside it: a column of its
                        // own squeezed the reason to a word a line and cut it
                        // at four (2026-11-30).
                        Text("Try again").dsText(.fact15).fontWeight(.semibold).foregroundStyle(DS.pickInk)
                            .padding(.top, DS.Space.s1)
                    }
                }
                Spacer(minLength: DS.Space.s2)
            }
            VStack(alignment: .trailing, spacing: 2) {
                if expanded, let amount = subject.amount {
                    Text(verbatim: amount)
                        .dsText(.price17).foregroundStyle(DS.textPrimary)
                        .monospacedDigit().lineLimit(1)
                }
                if !failed, waiting == nil || !expanded {
                    // The seconds stand apart in fixed digits, so the line
                    // never changes width as they tick.
                    Text(verbatim: PrivateStepRows.seconds(run.started, run.ended ?? now))
                        .dsText(.fact15).foregroundStyle(DS.textSecondary).monospacedDigit()
                }
            }
        }
        .padding(.leading, DS.Space.s2)
        .padding(.trailing, DS.Space.s4)
        .padding(.vertical, DS.Space.s2)
        .frame(maxWidth: expanded ? 400 : nil)
        .dsGlass(cornerRadius: DS.Radius.widget)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(subject.name), \(line)"))
    }
}

/// **MOVE'S SEND, BEHIND ITS SHEET (prd §1777; user, after a send within
/// Aztec took 34 s to prove and 75 s to send: "would be good if checking and
/// proving and then sending is in the background").** Once Face ID and the
/// co-signer have answered, the sheet closes and this floats over the tab
/// bar: the step under way and its seconds. Landed, it goes and the app's
/// own toast says so (prd §1806; user: "we need to have toasts when these
/// background actions complete"). A failure stays, and its tap opens the
/// sentence again with the reason on its step and Try again.
/// Mounted on the shell, and it ticks only while there is a send to draw.
struct MoveStepCapsule: View {
    @State private var steps = PrivateSendSteps.shared
    @State private var railgunSync = RailgunSync.shared
    @Environment(ShellChrome.self) private var chrome

    /// The card stands open until then; past it, it rests as its ring and
    /// seconds (prd §2026).
    @State private var openUntil = Date.distantPast
    /// How long a step's beginning, or a tap, holds the card open.
    static let opens: TimeInterval = 2
    /// How long the landed card stays before it goes.
    static let lands: TimeInterval = 2

    var body: some View {
        ZStack {
            if let run = steps.away {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    capsule(run, now: context.date)
                }
                .frame(maxWidth: .infinity, alignment: PhoneHome.isOn ? .leading : .center)
                .padding(.leading, DSRoomChassis.leadInset)
                .padding(.trailing, PhoneHome.isOn ? Self.moveColumn : DSRoomChassis.leadInset)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(DS.Motion.standard, value: steps.away != nil)
        // **IT RESTS SMALL (prd §2026).** A card over your page for a minute
        // is a lot: it opens when a step begins, then settles to its ring.
        .onChange(of: Self.beat(steps.away)) { _, beat in
            guard beat != nil else { return }
            openUntil = Date().addingTimeInterval(Self.opens)
        }
        // **LANDED IN PLACE (prd §2026, amending §1806's toast):** the same
        // card turns green and says where it went, holds, then goes. The
        // move's own code already felt the success. Under Move's sheet the
        // card is covered, so the toast still says it there.
        .onChange(of: steps.away?.ok) { _, ok in
            guard ok == true, let run = steps.away else { return }
            let words = steps.awayLanded ?? run.plan.steps[run.currentIndex].done
            // A finish rains, behind its sheet too (prd §1990).
            chrome.rain(sources: ["Wallet"])
            NSLog("moveStepCapsule| landed | %@", words)
            if chrome.moveTray {
                steps.clearAway()
                chrome.flash(words)
                return
            }
            let started = run.started
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(Self.lands))
                guard steps.away?.started == started, steps.away?.ok == true else { return }
                withAnimation(DS.Motion.standard) { steps.clearAway() }
            }
        }
        // The first Railgun sync on this phone finished (prd §1885): said
        // where Move is not open; open, its row already turned to the price.
        .onChange(of: railgunSync.firstReady) { _, _ in
            guard !chrome.moveTray else { return }
            chrome.flash(String(localized: "Railgun is ready"))
            NSLog("railgunSync| first sync ready")
        }
    }
    /// Clear of the tab bar (62 pt and its gap), under the toast's line. On
    /// the phone the bar is Move alone (prd §1809), so the card stands in
    /// Move's own row, at the left, clear of the button (prd §2026).
    static var overBand: CGFloat { PhoneHome.isOn ? 13 : 84 }
    /// The Move button's column on the phone: its disc and the gap before it.
    static let moveColumn: CGFloat = 86

    @ViewBuilder private func capsule(_ run: PrivateSendSteps.Run, now: Date) -> some View {
        if run.ok == false {
            Button {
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
                    // Earn on the market that failed, the reason said again
                    // (prd §2003): a new deck reads it fresh.
                    let why = run.reason
                    withAnimation(DS.Motion.standard) { steps.clearAway() }
                    LendMove.opening = (kept.chainId, kept.symbol)
                    LendMove.kept = nil
                    chrome.moveLend = kept.mode
                    chrome.moveTray = true
                    if let why { chrome.flash(why, tone: .failure, seconds: 6) }
                } else if steps.awayFrom == .tacitIn, TacitShield.shared.step == .readyToSign {
                    // Proved behind the sheet (prd §2006): the sheet again, on
                    // its steps, Hold to sign in the foot.
                    withAnimation(DS.Motion.standard) { steps.bringBack() }
                    chrome.moveTacitIn = true
                    chrome.moveTray = true
                } else if steps.awayFrom == .tacitIn || steps.awayFrom == .tacitOut {
                    // Tacit's own sheet again, the reason said once more
                    // (prd §2005): it opens fresh, as every Move page does.
                    let why = run.reason
                    let into = steps.awayFrom == .tacitIn
                    withAnimation(DS.Motion.standard) { steps.clearAway() }
                    if into { chrome.moveTacitIn = true } else { chrome.moveTacitOut = true }
                    chrome.moveTray = true
                    if let why { chrome.flash(why, tone: .failure, seconds: 6) }
                } else if steps.awayFrom == .tacitFarm, let lpAsset = TacitFarmOut.shared.lpAsset {
                    // The farm's Withdraw again (prd §2006): running, its
                    // rows; failed, its reason and Try again.
                    withAnimation(DS.Motion.standard) { steps.bringBack() }
                    chrome.moveTacitFarm = lpAsset
                    chrome.moveTray = true
                } else if steps.awayFrom == .move {
                    // Move again, on the sentence it kept (`moveDraft`), the
                    // reason said once more (prd §2007).
                    let why = run.reason
                    withAnimation(DS.Motion.standard) { steps.clearAway() }
                    // Straight onto its verb, past the phone's menu.
                    if let d = chrome.moveDraft { chrome.moveAsk = d.verb == .send ? "send" : "swap" }
                    chrome.moveTray = true
                    if let why { chrome.flash(why, tone: .failure, seconds: 6) }
                } else if steps.awayFrom == .privacyPools {
                    // Privacy Pools keeps no sentence: its Send again, the
                    // reason said once more (the review of 2026-11-27).
                    let why = run.reason
                    withAnimation(DS.Motion.standard) { steps.clearAway() }
                    chrome.movePrivately = .send
                    chrome.moveTray = true
                    if let why { chrome.flash(why, tone: .failure, seconds: 6) }
                } else {
                    withAnimation(DS.Motion.standard) { steps.clearAway() }
                }
            } label: { StepCardLabel(run: run, now: now, subject: subject) }
                .buttonStyle(PressSpring())
                .accessibilityHint(Text("Opens the send"))
        } else {
            // Open while a step has just begun, while it waits on you, and
            // once it lands; shut, a tap opens it again.
            let open = run.ok == true || run.waitingOnYou != nil || now < openUntil
            Button {
                if run.ok == true {
                    // The row it became is in Activity (prd §2026).
                    withAnimation(DS.Motion.standard) { steps.clearAway() }
                    chrome.openWalletActivity()
                } else {
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) { openUntil = Date().addingTimeInterval(Self.opens * 2) }
                }
            } label: {
                StepCardLabel(run: run, now: now, subject: subject, expanded: open, landed: steps.awayLanded)
            }
            .buttonStyle(PressSpring())
            .animation(DS.Motion.standard, value: open)
            .accessibilityHint(Text(run.ok == true ? "Opens Activity" : "Shows the send"))
        }
    }

    /// What changes when the card should open: the step, a wait, the end.
    static func beat(_ run: PrivateSendSteps.Run?) -> String? {
        run.map { "\($0.started.timeIntervalSince1970)|\($0.currentIndex)|\($0.waitingOnYou ?? "")|\($0.ok.map { $0 ? "ok" : "failed" } ?? "")" }
    }

    /// Who the send behind the sheet is to, read off the sentence its sheet
    /// kept; a place's own name where no one is named (prd §2026).
    private var subject: StepSubject {
        switch steps.awayFrom {
        case .move:
            guard let d = chrome.moveDraft else { return StepSubject(name: String(localized: "Move")) }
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
        case .tacitIn, .tacitOut, .tacitFarm:
            return StepSubject(name: "Tacit", brand: "Tacit")
        case .earn:
            return StepSubject(name: String(localized: "Earn"))
        case nil:
            return StepSubject(name: String(localized: "Move"))
        }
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
