import SwiftUI

/// **HOME'S LIST CLOSES INTO A RECEIPT.** You get one as you leave: the
/// figures gather onto torn paper, and it drops away as Home comes back over
/// them. Only on the way out, so it is seen once a visit and the opening is
/// quick. What you keep (contacts, notes, settings) is no receipt's, and fades.
///
/// Six tenths of a second, and the fall starts while Home is still sliding: at
/// 0.8 it was a wait, at 0.5 a touch quick, and under 0.4 nobody could tell
/// what fell. Nothing waits on it;
/// Home takes a tap throughout.
@MainActor
@Observable
final class HomeListSlip {
    static let shared = HomeListSlip()

    struct Line: Identifiable, Equatable {
        let id: HomeChat.Row
        var name: String
        var figure: String?
        var ink: Color
        /// Its middle, on the screen.
        var y: CGFloat = 0
    }

    /// The rows as they stand, read as the list is put away. Never observed:
    /// it is written on every frame of a scroll.
    @ObservationIgnored fileprivate var standing: [HomeChat.Row: Line] = [:]
    fileprivate(set) var lines: [Line] = []
    /// Which fall this is, so an earlier one's end never clears a later one.
    fileprivate(set) var run = 0
    var on: Bool { !lines.isEmpty }

    /// Taken off the page as the ✕ is tapped. Nothing is drawn with Reduce
    /// Motion on, at the largest type (its rows are two lines each), or for a
    /// list too short to read as a receipt: it closes as it always has.
    func tear() {
        let type = UIApplication.shared.preferredContentSizeCategory
        guard !UIAccessibility.isReduceMotionEnabled, !type.isAccessibilityCategory else { return }
        let read = HomeChat.shared.rows.compactMap { standing[$0] }
        guard read.count > 2 else { return }
        run += 1
        lines = read
    }

    func gone(_ which: Int? = nil) {
        guard on, which == nil || which == run else { return }
        lines = []
    }
}

/// What a row of the list says and where it stands, kept for its receipt.
struct HomeSlipReads: ViewModifier {
    let row: HomeChat.Row?
    let name: String
    let figure: String?
    let ink: Color

    func body(content: Content) -> some View {
        if let row {
            content
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midY } action: { y in
                    HomeListSlip.shared.standing[row, default: line(row)].y = y
                }
                .onChange(of: line(row), initial: true) { _, now in
                    let y = HomeListSlip.shared.standing[row]?.y ?? 0
                    HomeListSlip.shared.standing[row] = now
                    HomeListSlip.shared.standing[row]?.y = y
                }
                .onDisappear { HomeListSlip.shared.standing[row] = nil }
        } else {
            content
        }
    }

    private func line(_ row: HomeChat.Row) -> HomeListSlip.Line {
        .init(id: row, name: name, figure: figure, ink: ink)
    }
}

extension View {
    /// What the list holds that is no receipt's goes as the paper forms.
    func leavesWithSlip() -> some View {
        opacity(HomeListSlip.shared.on ? 0 : 1)
            .animation(DS.Motion.handOver, value: HomeListSlip.shared.on)
    }
}

/// The paper, over Home and under the +.
struct HomeListSlipLayer: View {
    static let seconds = 0.6

    var body: some View {
        let slip = HomeListSlip.shared
        GeometryReader { page in
            if slip.on {
                let frame = page.frame(in: .global)
                HomeListSlipFall(lines: slip.lines, top: frame.minY, tall: frame.height, run: slip.run)
                    .id(slip.run)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct HomeListSlipFall: View {
    let lines: [HomeListSlip.Line]
    let top: CGFloat
    let tall: CGFloat
    let run: Int
    @State private var progress: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title3) private var pitch: CGFloat = 29

    var body: some View {
        HomeListSlipPaper(progress: progress, lines: lines, top: top, tall: tall, pitch: pitch)
            .onAppear {
                // Turned on since the tap: no fall.
                guard !reduceMotion else { HomeListSlip.shared.gone(run); return }
                withAnimation(DS.Motion.progress(HomeListSlipLayer.seconds)) { progress = 1 } completion: {
                    HomeListSlip.shared.gone(run)
                }
            }
    }
}

/// One clock, 0 to 1: the lines gather, the paper forms under them, and it
/// tips and falls past the foot.
private struct HomeListSlipPaper: View, Animatable {
    var progress: CGFloat
    let lines: [HomeListSlip.Line]
    let top: CGFloat
    let tall: CGFloat
    let pitch: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    /// How far along one part is, between two moments of the clock.
    private func part(_ from: CGFloat, _ to: CGFloat) -> CGFloat { min(1, max(0, (progress - from) / (to - from))) }

    var body: some View {
        let inset = MoveReceiptPaperMetrics.inset
        let gathered = 1 - pow(1 - part(0.03, 0.34), 3)
        let tip = part(0.42, 0.88)
        let rest = tall * 0.32
        let fall = pow(part(0.37, 1), 2.1) * (tall - rest + 80)
        // Each line from where it stood to its place on the strip.
        let ys = lines.enumerated().map { n, line in
            let from = min(tall + 60, max(-60, line.y - top))
            return from + (rest + inset + pitch * (CGFloat(n) + 0.5) - from) * gathered
        }
        let head = (ys.first ?? 0) - pitch / 2 - inset
        let foot = (ys.last ?? 0) + pitch / 2 + inset + MoveReceiptTornEdge.depth
        ZStack(alignment: .top) {
            Color.clear
                .background { MoveReceiptTornEdge().fill(DS.receiptPaper).overlay(MoveReceiptFoot(edge: MoveReceiptTornEdge())) }
                .cardEdge(outline: MoveReceiptTornEdge())
                .opacity(part(0, 0.14))
            ForEach(Array(lines.enumerated()), id: \.element.id) { n, line in
                HStack(spacing: DS.Space.s2) {
                    // The names close up over the marks' column.
                    Text(verbatim: line.name).dsText(.heading20).fontWeight(.medium).foregroundStyle(DS.textPrimary)
                        .padding(.leading, (DS.Mark.row + DS.Space.s4) * (1 - gathered))
                    Spacer(minLength: 0)
                    if let figure = line.figure {
                        Text(verbatim: figure).dsText(.price20).monospacedDigit().foregroundStyle(line.ink)
                    }
                }
                .lineLimit(1)
                .padding(.horizontal, HomeThread.lead)
                .frame(height: pitch)
                .offset(y: ys[n] - head - pitch / 2)
            }
        }
        .frame(height: max(1, foot - head), alignment: .top)
        // Torn off by hand, so it goes down crooked.
        .rotationEffect(.degrees(3.2 * tip * tip * (3 - 2 * tip)))
        .padding(.horizontal, HomeThread.edge)
        .offset(y: head + fall)
    }
}
