import SwiftUI

/// **GLASS SINCE 2026-12-22 (see the body); what follows is how it stood as
/// paper, kept for the steps it still says.**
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
    /// The steps reached, two at most.
    let lines: [Line]
    let started: Date
    let head: MoveStepCapsule.SlipHead
    /// Pressed on once the move is over (never before).
    let stamp: String?
    /// Torn off at the edge: the roll it came from drops away, and its end
    /// is teeth.
    let torn: Bool
    init(run: PrivateSendSteps.Run, now: Date, head: MoveStepCapsule.SlipHead, stamp: String?, torn: Bool) {
        self.lines = Self.lines(run, now: now)
        self.started = run.started
        self.head = head
        self.stamp = stamp
        self.torn = torn
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far the paper runs on below its last line, past the screen's
    /// edge, while it is still on the roll.
    static let roll: CGFloat = 240
    /// The mark at its head.
    static let mark: CGFloat = 36

    var body: some View {
        let line = lines.first
        let ends = line?.tone == .done
        HStack(alignment: .center, spacing: DS.Space.s2) {
            mark
            // One word large, the money small under it (owner, 2026-12-23):
            // "SOL → ETH" large broke in two and read as an error.
            VStack(alignment: .leading, spacing: 0) {
                words
                    .id(landed ? 1000 : line?.id ?? 0)
                    .transition(reduceMotion ? .opacity : .push(from: .bottom))
            }
            .clipped()
            Spacer(minLength: 0)
            if stamp != nil {
                // The bar is the door to its receipt, where the paper is.
                Image(systemName: "chevron.right")
                    .dsGlyph(.tick, weight: .bold)
                    .foregroundStyle(DS.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        // **GLASS, THE TOAST'S OWN BAR (owner, 2026-12-22: "we could make
        // them look like the search bar on imessage").**
        .modifier(FootBar())
        // The word lands: the bar gives under it, once.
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
        // The last one has none: the end is felt once, as its word lands
        // (`MoveStepCapsule.land`), and a tick before it made that two.
        .animation(reduceMotion ? nil : DS.Motion.slip, value: (lines.first?.id ?? 0) + (stamp == nil ? 0 : 1000))
        .sensoryFeedback(trigger: lines.first?.id) { _, _ in ends ? nil : .selection }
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
        enum Tone { case done, now, waiting, unsure, failed }
        /// Its place on the paper: a line changes its words where it stands.
        let id: Int
        let words: String
        /// The step or its end in one word, when there is one.
        var word: String?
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
            let not = run.swap ? String(localized: "Not swapped") : String(localized: "Not sent")
            return [Line(id: id + 2, words: run.reason ?? not, word: run.reason == nil ? nil : not, tone: .failed)]
        } else if let unseen = run.unseen {
            // Taken, not yet seen on chain: still being checked, so no
            // stamp and no seconds (improve spec 2026-12-10, item 1).
            // One a refusal left in doubt says so in the status ink.
            return [Line(id: id + 2, words: unseen, tone: run.reason == nil ? .now : .unsure)]
        } else if let waiting = run.waitingOnYou {
            return [Line(id: id + 3, words: waiting, tone: .waiting)]
        }
        return [Line(id: id, words: step.running + count, word: word(step).map { $0 + count },
                     trailing: PrivateStepRows.seconds(run.started, now), tone: .now)]
    }
}

extension MoveSlip {
    /// A swap's two tokens, read off its name ("SOL → ETH").
    private var pair: (from: String, to: String)? {
        let sides = head.title.components(separatedBy: "→").map { $0.trimmingCharacters(in: .whitespaces) }
        guard sides.count == 2, !sides[1].isEmpty else { return nil }
        return (sides[0], sides[1])
    }

    /// It landed: said once, in the stamp's word, from the moment it is known
    /// (it read "ETH to USDC", then flipped to "Swapped" half a second later).
    private var landed: Bool { stamp != nil || lines.first?.tone == .done }

    /// The money and who has it, in words: a pair is never an arrow that can
    /// be left at the end of a line.
    private var what: String {
        if let pair {
            return pair.from.isEmpty ? pair.to : String(localized: "\(pair.from) to \(pair.to)")
        }
        if let to = head.to { return String(localized: "\(head.title) to \(to)") }
        return !landed ? head.title : head.line.map { "\(head.title) · \($0)" } ?? head.title
    }

    @ViewBuilder private var mark: some View {
        if head.brand == nil, let pair, !pair.from.isEmpty {
            HStack(spacing: -14) {
                AssetMark(name: pair.from, size: DS.Mark.row)
                AssetMark(name: pair.to, size: DS.Mark.row)
                    .background(Circle().fill(DS.page).padding(-2))
            }
            .accessibilityHidden(true)
        } else if head.brand != nil || head.network != nil || head.token != nil {
            MoveRowMark(token: head.token, network: head.network, brand: head.brand, size: DS.Mark.row)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var words: some View {
        if landed {
            FootBarWords(word: head.stamp, detail: what, done: true)
        } else if let line = lines.first {
            switch line.tone {
            case .now, .done:
                if let word = line.word {
                    FootBarWords(word: word, detail: what) { seconds(line) }
                } else {
                    // A step that says more than its kind keeps its own words.
                    FootBarWords(word: what, detail: line.words) { seconds(line) }
                }
            case .waiting:
                FootBarWords(word: what, detail: line.words, detailInk: DS.moveInk) { EmptyView() }
            case .unsure:
                FootBarWords(word: what, detail: line.words, detailInk: DS.attentionInk) { EmptyView() }
            case .failed:
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    FootBarWords(word: line.word ?? line.words, detail: line.word == nil ? what : line.words,
                                 ink: DS.attentionInk) { EmptyView() }
                    // A verb is a word: the slip is the button.
                    Text("Try again").dsText(.label15).fontWeight(.semibold).foregroundStyle(DS.moveInk)
                }
            }
        }
    }

    /// Fixed digits, so the word beside them never moves.
    @ViewBuilder private func seconds(_ line: Line) -> some View {
        if let trailing = line.trailing {
            Text(verbatim: trailing)
                .dsText(.label15)
                .foregroundStyle(DS.textSecondary)
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(reduceMotion ? nil : .default, value: trailing)
        }
    }

    /// The step in one word, where that word is all it says: "Swapping on
    /// Base" is Swapping, "Paying gas from your private ETH" is not Checking.
    static func word(_ step: PrivateSendSteps.Step) -> String? {
        let words: [String] = switch step.key {
        case .checking: [String(localized: "Checking")]
        case .proving: [String(localized: "Preparing")]
        case .signing: [String(localized: "Signing")]
        case .sent: [String(localized: "Swapping"), String(localized: "Sending")]
        default: []
        }
        return words.first { step.running.hasPrefix($0) }
    }
}

/// The slip's outline: a clean top with rounded corners, and below, the
/// roll running on, or once torn, teeth.
struct MoveSlipEdge: Shape {
    var torn: Bool
    private static let tooth: CGFloat = 13

    func path(in rect: CGRect) -> Path {
        // The bubbles' shoulders (A1, 2026-12-10), drawn once for every paper.
        var p = MoveReceiptTornEdge.shoulders(in: rect)
        guard torn else {
            p.closeSubpath()
            return p
        }
        let depth = MoveReceiptTornEdge.depth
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
