import SwiftUI

/// **A MOVE BEHIND ITS SHEET IS A SLIP OF PAPER (user, 2026-12-06, of the
/// mock "the toast is paper from the start": "that is great!").** The same
/// paper Activity's receipt is printed on (`DS.receiptPaper`), coming up out
/// of the bottom edge of the screen as a printer feeds it: its mark, what is
/// moving and to whom at its head, then two lines at most: the steps done
/// folded into one with a green tick, and the one under way with the pick's
/// dot and its seconds. One waiting on you is the pick's pink; a failure is
/// amber with its reason. Each new line comes up from the edge in one smooth
/// pull (2026-12-06, of the reel: "less polished than the mockups"; four
/// hard steps read as dropped frames). Landed, the stamp lands beside the
/// amount and the paper gives under it; then it lifts off its roll, the
/// teeth showing at the edge it left, rests, and falls.
struct MoveSlip: View {
    /// The steps reached, two at most; none on money that arrived.
    let lines: [Line]
    let started: Date
    let head: MoveStepCapsule.SlipHead
    /// Pressed on once the move is over (prd §83: never before).
    let stamp: String?
    /// Torn off at the edge: the roll it came from drops away, and its end
    /// is teeth.
    let torn: Bool
    /// Money came in: the figure and the stamp take green, as on every
    /// receipt.
    var gain = false

    init(run: PrivateSendSteps.Run, now: Date, head: MoveStepCapsule.SlipHead, stamp: String?, torn: Bool) {
        self.lines = Self.lines(run, now: now)
        self.started = run.started
        self.head = head
        self.stamp = stamp
        self.torn = torn
    }

    /// Money that arrived: no steps, its stamp.
    init(arrived: Date, head: MoveStepCapsule.SlipHead, stamp: String?, torn: Bool) {
        self.lines = []
        self.started = arrived
        self.head = head
        self.stamp = stamp
        self.torn = torn
        self.gain = true
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far the paper runs on below its last line, past the screen's
    /// edge, while it is still on the roll.
    static let roll: CGFloat = 240
    /// The mark at its head.
    static let mark: CGFloat = 36

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: DS.Space.s2) {
                if head.brand != nil || head.network != nil || head.token != nil {
                    MoveRowMark(token: head.token, network: head.network, brand: head.brand, size: Self.mark)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: head.title)
                        .dsText(.heading28)
                        .foregroundStyle(gain ? DS.confirmInk : DS.textPrimary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if let line = head.line {
                        Text(verbatim: line)
                            .dsText(.fact15)
                            .foregroundStyle(DS.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                // **THE NAME KEEPS ITS LINE (2026-12-07):** beside the title
                // the stamp took its room, and a swap read "ETH →…". Landed,
                // the stamp stands where the last step stood: it says what
                // that line said.
                if let stamp {
                    MoveReceiptStamp(word: stamp, ink: gain ? DS.confirmInk : DS.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.bottom, DS.Space.s1)
                        .transition(reduceMotion ? .opacity : .scale(scale: 1.7).combined(with: .opacity))
                } else {
                    // A step pushed out leaves inside the lines, never over
                    // the head. Only the lines are clipped: the stamp, tilted
                    // past its own frame, lost its corners to the clip (user,
                    // 2026-12-08: "the sent stamp is clipped").
                    VStack(alignment: .leading, spacing: DS.Space.s1) {
                        ForEach(lines) { line in
                            MoveSlipLine(line: line)
                                .transition(reduceMotion ? .opacity : .push(from: .bottom))
                        }
                    }
                    .clipped()
                }
                if stamp != nil {
                    // Landed: when it began, and the door to its receipt.
                    HStack(spacing: DS.Space.s1) {
                        Text(verbatim: started.formatted(date: .abbreviated, time: .shortened))
                            .dsText(.fact15)
                            .foregroundStyle(DS.textSecondary)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Spacer(minLength: DS.Space.s2)
                        Text("Details").dsText(.fact15).fontWeight(.semibold).foregroundStyle(DS.textPrimary)
                        Image(systemName: "chevron.right")
                            .dsGlyph(.caption, weight: .semibold)
                            .foregroundStyle(DS.textPrimary)
                            .accessibilityHidden(true)
                    }
                    .transition(.identity)
                }
            }
            .padding(.top, DS.Space.s3)
        }
        .padding(.horizontal, DS.Space.s4)
        .padding(.top, DS.Space.s3)
        .padding(.bottom, DS.Space.s3)
        .frame(maxWidth: 400, alignment: .leading)
        // **THE PAPER STARTS AT THE HEAD (user, 2026-12-08: "this toast is
        // so large. look at all that extra space at the top").** The roll
        // sat in one ZStack with the slip's outline: 240 tall, it made the
        // ZStack 240 tall, centred on the slip, and the outline filled it,
        // so ~70pt of blank paper stood over the head. Each is its own
        // background now: the outline the slip's size, the roll hung under
        // its bottom edge.
        .background {
            // The slip always ends in teeth; on the roll they are covered,
            // and show only once the roll has gone.
            MoveSlipEdge(torn: true)
                .fill(DS.receiptPaper)
                .padding(.bottom, -MoveReceiptTornEdge.depth)
        }
        .background(alignment: .bottom) {
            Rectangle()
                .fill(DS.receiptPaper)
                .frame(height: Self.roll)
                .offset(y: Self.roll + (torn ? 160 : 0))
        }
        // The stamp lands: the paper gives under it, once.
        .keyframeAnimator(initialValue: CGFloat(0), trigger: stamp != nil) { view, dip in
            view.offset(y: reduceMotion ? 0 : dip)
        } keyframes: { _ in
            KeyframeTrack {
                LinearKeyframe(0, duration: 0.1)
                LinearKeyframe(3, duration: 0.05)
                SpringKeyframe(0, duration: 0.3, spring: .snappy)
            }
        }
        // Each line feeds the paper up in one smooth pull, a tick as it comes.
        .animation(reduceMotion ? nil : .spring(duration: 0.42, bounce: 0.1), value: (lines.first?.id ?? 0) + (stamp == nil ? 0 : 1000))
        .sensoryFeedback(.selection, trigger: lines.first?.id)
        // **VOICEOVER HEARS EACH STEP AND THE LANDING (spec 2026-12-10 item
        // 34):** the slip is never focused, so each new line and the stamp
        // are said as they print.
        .onChange(of: lines.first?.id) { _, _ in
            guard stamp == nil, let words = lines.first?.words else { return }
            AccessibilityNotification.Announcement(words).post()
        }
        .onChange(of: stamp) { _, now in
            guard let now else { return }
            AccessibilityNotification.Announcement([now, head.title].joined(separator: ", ")).post()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: ([head.title, head.line, stamp].compactMap { $0 } + lines.map(\.words)).joined(separator: ", ")))
    }

    /// One printed line: what it says, what stands at its right, its ink.
    struct Line: Identifiable, Equatable {
        enum Tone { case done, now, waiting, failed }
        /// Its place on the paper: a line changes its words where it stands.
        let id: Int
        let words: String
        var trailing: String?
        let tone: Tone
    }

    /// **ONE STEP AT A TIME (user, 2026-12-06: "only one thing should show
    /// at a time eg when checked is done it is replaced with signing"):** the
    /// step under way, or how it ended; each new step pushes the last one
    /// out, in its place.
    static func lines(_ run: PrivateSendSteps.Run, now: Date) -> [Line] {
        let steps = run.plan.steps
        let last = run.ok == true ? steps.count - 1 : min(run.currentIndex, steps.count - 1)
        let count = run.part.flatMap { k in run.parts.map { String(localized: " · \(k) of \($0)") } } ?? ""
        let step = steps[max(0, last)]
        // A new id per step, so the step before leaves as this one comes.
        let id = max(0, last) * 4
        if run.ok == true {
            return [Line(id: id + 1, words: step.done, tone: .done)]
        } else if run.ok == false {
            return [Line(id: id + 2, words: run.reason ?? (run.swap ? String(localized: "Not swapped") : String(localized: "Not sent")),
                         tone: .failed)]
        } else if let unseen = run.unseen {
            // Taken, not yet seen on chain: still being checked, so no
            // stamp and no seconds (improve spec 2026-12-10, item 1).
            return [Line(id: id + 2, words: unseen, tone: .now)]
        } else if let waiting = run.waitingOnYou {
            return [Line(id: id + 3, words: waiting, tone: .waiting)]
        }
        return [Line(id: id, words: step.running + count,
                     trailing: PrivateStepRows.seconds(run.started, now), tone: .now)]
    }
}

/// A printed line of the slip: its sign at the left (a tick once done, the
/// pick's dot while it runs), its words, its seconds at the right.
private struct MoveSlipLine: View {
    let line: MoveSlip.Line
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            HStack(spacing: DS.Space.s2) {
                sign
                    .frame(width: 14)
                    .accessibilityHidden(true)
                Text(verbatim: line.words)
                    .dsText(.fact15)
                    .fontWeight(line.tone == .now ? .semibold : .regular)
                    .foregroundStyle(ink)
                    .lineLimit(line.tone == .failed ? nil : 1)
                    .minimumScaleFactor(line.tone == .failed ? 1 : 0.75)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: DS.Space.s2)
                if let trailing = line.trailing {
                    // Fixed digits, so the line never changes width.
                    Text(verbatim: trailing)
                        .dsText(.fact15)
                        .foregroundStyle(DS.textSecondary)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(reduceMotion ? nil : .default, value: trailing)
                }
            }
            if line.tone == .failed {
                // A verb is a word (prd §746): the slip is the button.
                Text("Try again").dsText(.fact15).fontWeight(.semibold).foregroundStyle(DS.pickInk)
                    .padding(.leading, 14 + DS.Space.s2)
            }
        }
        // The words change at once (a crossfade laid "Sending" over "Sent");
        // the sign beside them carries the change.
        .animation(reduceMotion ? nil : DS.Motion.standard, value: line.tone)
    }

    @ViewBuilder private var sign: some View {
        switch line.tone {
        case .done:
            Image(systemName: "checkmark")
                .dsGlyph(.caption, weight: .semibold)
                .foregroundStyle(DS.confirmInk)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
        case .now, .waiting:
            Circle().fill(DS.pickInk).frame(width: 8, height: 8)
                .phaseAnimator([1.0, 0.35]) { dot, phase in
                    dot.opacity(reduceMotion ? 1 : phase)
                } animation: { _ in .easeInOut(duration: 0.7) }
        case .failed:
            Image(systemName: "exclamationmark")
                .dsGlyph(.caption, weight: .semibold)
                .foregroundStyle(DS.attentionInk)
        }
    }

    private var ink: Color {
        switch line.tone {
        case .done: DS.textSecondary
        case .now: DS.textPrimary
        case .waiting: DS.pickInk
        case .failed: DS.attentionInk
        }
    }
}

/// The slip's outline: a clean top with rounded corners, and below, the
/// roll running on, or once torn, teeth.
struct MoveSlipEdge: Shape {
    var torn: Bool
    static let corner: CGFloat = 12
    private static let tooth: CGFloat = 13

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let r = Self.corner
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control: CGPoint(x: rect.maxX, y: rect.minY))
        guard torn else {
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.closeSubpath()
            return p
        }
        let depth = MoveReceiptTornEdge.depth
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        let teeth = max(1, Int((rect.width / Self.tooth).rounded()))
        let step = rect.width / CGFloat(teeth)
        for n in 0..<teeth {
            let x = rect.maxX - CGFloat(n) * step
            p.addLine(to: CGPoint(x: x - step / 2, y: rect.maxY - depth))
            p.addLine(to: CGPoint(x: x - step, y: rect.maxY))
        }
        p.closeSubpath()
        return p
    }
}
