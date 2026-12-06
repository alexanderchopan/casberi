import SwiftUI

/// **A MOVE BEHIND ITS SHEET IS A SLIP OF PAPER (user, 2026-12-06, of the
/// mock "the toast is paper from the start": "that is great!").** The same
/// paper Activity's receipt is printed on (`DS.receiptPaper`), coming up out
/// of the bottom edge of the screen as a printer feeds it: what is moving
/// and to whom at its head, then a line per step as it is reached. A step
/// done says so with a green tick; the one under way counts its seconds;
/// one waiting on you is the pick's pink; a failure is amber with its
/// reason. Landed, the stamp lands beside the amount. The top is a clean
/// edge; the teeth come only when it is torn off, at the edge it left.
struct MoveSlip: View {
    let run: PrivateSendSteps.Run
    let now: Date
    let head: MoveStepCapsule.SlipHead
    /// Pressed on once the move is over (prd §83: never before).
    let stamp: String?
    /// Torn off at the edge: its end is teeth, no longer the roll.
    let torn: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far the paper runs on below its last line, past the screen's
    /// edge, while it is still on the roll.
    static let roll: CGFloat = 240

    var body: some View {
        let lines = Self.lines(run, now: now)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: DS.Space.s2) {
                Text(verbatim: head.title)
                    .dsText(.heading28)
                    .foregroundStyle(DS.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: DS.Space.s2)
                if let stamp {
                    MoveReceiptStamp(word: stamp)
                        .transition(reduceMotion ? .opacity : .scale(scale: 1.8).combined(with: .opacity))
                }
            }
            if let line = head.line {
                Text(verbatim: line)
                    .dsText(.fact15)
                    .foregroundStyle(DS.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                ForEach(lines) { line in
                    MoveSlipLine(line: line)
                        .transition(.identity)
                }
            }
            .padding(.top, DS.Space.s2)
        }
        .padding(.horizontal, DS.Space.s4)
        .padding(.top, DS.Space.s3)
        .padding(.bottom, DS.Space.s3)
        .frame(maxWidth: 400, alignment: .leading)
        .background {
            MoveSlipEdge(torn: torn)
                .fill(DS.receiptPaper)
                .padding(.bottom, torn ? -MoveReceiptTornEdge.depth : -Self.roll)
        }
        // Each line feeds the paper up in a printer's steps, a tick each.
        .animation(reduceMotion ? nil : Animation(MoveSlipFeed()), value: lines.count)
        .sensoryFeedback(.selection, trigger: lines.count)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: ([head.title, head.line, stamp].compactMap { $0 } + lines.map(\.words)).joined(separator: ", ")))
    }

    /// One printed line: what it says, what stands at its right, its ink.
    struct Line: Identifiable, Equatable {
        enum Tone { case done, now, waiting, failed }
        let id: Int
        let words: String
        var trailing: String?
        let tone: Tone
    }

    /// The steps printed so far: every one reached, the one under way last.
    static func lines(_ run: PrivateSendSteps.Run, now: Date) -> [Line] {
        let last = run.ok == true ? run.plan.steps.count - 1 : run.currentIndex
        let count = run.part.flatMap { k in run.parts.map { String(localized: " · \(k) of \($0)") } } ?? ""
        return (0...max(0, last)).map { i in
            let step = run.plan.steps[i]
            if i < run.currentIndex || run.ok == true {
                return Line(id: i, words: step.done, tone: .done)
            }
            if run.ok == false {
                return Line(id: i, words: run.reason ?? (run.swap ? String(localized: "Not swapped") : String(localized: "Not sent")),
                            tone: .failed)
            }
            if let waiting = run.waitingOnYou {
                return Line(id: i, words: waiting, tone: .waiting)
            }
            return Line(id: i, words: step.running + count,
                        trailing: PrivateStepRows.seconds(run.started, now), tone: .now)
        }
    }
}

/// A printed line of the slip.
private struct MoveSlipLine: View {
    let line: MoveSlip.Line

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            HStack(spacing: DS.Space.s2) {
                Text(verbatim: line.words)
                    .dsText(.fact15)
                    .foregroundStyle(ink)
                    .lineLimit(line.tone == .failed ? nil : 1)
                    .minimumScaleFactor(line.tone == .failed ? 1 : 0.75)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: DS.Space.s2)
                if line.tone == .done {
                    Image(systemName: "checkmark")
                        .dsGlyph(.caption, weight: .semibold)
                        .foregroundStyle(DS.confirmInk)
                } else if let trailing = line.trailing {
                    // Fixed digits, so the line never changes width.
                    Text(verbatim: trailing)
                        .dsText(.fact15)
                        .foregroundStyle(DS.textSecondary)
                        .monospacedDigit()
                }
            }
            if line.tone == .failed {
                // A verb is a word (prd §746): the slip is the button.
                Text("Try again").dsText(.fact15).fontWeight(.semibold).foregroundStyle(DS.pickInk)
            }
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

/// A printer's feed: the paper moves in four steps, never a glide.
struct MoveSlipFeed: CustomAnimation {
    var duration: TimeInterval = 0.28
    var steps: Double = 4

    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        guard time < duration else { return nil }
        let reached = min(steps, (time / duration * steps).rounded(.down) + 1)
        return value.scaled(by: reached / steps)
    }
}
