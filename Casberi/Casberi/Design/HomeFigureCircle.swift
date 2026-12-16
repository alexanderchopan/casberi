import SwiftUI

/// **A new figure on Transactions is circled, once (owner, 2026-12-14:
/// "literally around the transactions line when there is a new transaction
/// and the amount changes", and "i want it in the same release").** When the
/// day's figure on Home differs from the last one you were shown, a grey
/// marker loop draws itself round it, holds a beat and fades. It marks the
/// moment, never the place: at rest nothing is drawn, so Home keeps "no
/// tear, no loop" (design-system.md). A masked figure (Hide balances) is
/// never circled, and the first figure an install sees is taken as seen.
struct HomeFigureCircle: ViewModifier {
    /// The figure's words; a change in them is the news.
    let words: String?
    /// How far over and under the figure the loop runs. A large figure's own
    /// line has that air already, and its name stands right above it.
    var air: CGFloat = DS.Space.s2
    /// How far past its sides: less beside a chevron.
    var sides: CGFloat = DS.Space.s3
    /// Where the last figure shown is kept; each figure circled has its own.
    var seenKey = Self.seenKey
    /// The words are news whenever they stand (Round-ups gone private), so
    /// the first is circled too, and their leaving is forgotten.
    var always = false

    @Environment(\.accessibilityReduceMotion) private var still
    @State private var drawn: CGFloat = 0
    @State private var shown: Double = 0
    @State private var run = 0

    /// The figure last circled or taken as seen, across launches.
    static let seenKey = "home.figureCircle.seen"

    func body(content: Content) -> some View {
        content.overlay {
            HomeMarkerPath()
                .trim(from: 0, to: drawn)
                .stroke(HomeMarkerPath.ink, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .padding(.horizontal, -sides)
                .padding(.vertical, -air)
                .opacity(shown)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .onAppear { compare(words) }
        .onChange(of: words) { _, now in compare(now) }
    }

    private func compare(_ now: String?) {
        if now == nil, always { DefaultsWrite.remove(seenKey) }
        guard let now, !now.contains(BalancePrivacy.mask) else { return }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "figureCircleSample") {
            NSLog("figureCircle: sample %@", now)
            play(after: 3)
            return
        }
        #endif
        let seen = UserDefaults.standard.data(forKey: seenKey).flatMap { String(data: $0, encoding: .utf8) }
        DefaultsWrite.set(Data(now.utf8), forKey: seenKey)
        guard seen != now, seen != nil || always else { return }
        NSLog("figureCircle: %@ → %@", seen ?? "-", now)
        play(after: 0.6)
    }

    private func play(after delay: Double) {
        run += 1
        let mine = run
        drawn = still ? 1 : 0
        shown = 0
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            guard mine == run else { return }
            DSHaptic.selection()
            if still {
                withAnimation(.easeOut(duration: 0.25)) { shown = 1 }
            } else {
                shown = 1
                withAnimation(.easeInOut(duration: 0.7)) { drawn = 1 }
            }
            try? await Task.sleep(for: .seconds(2.2))
            guard mine == run else { return }
            withAnimation(DS.Motion.fade) { shown = 0 }
        }
    }
}

extension View {
    /// Circle this figure once, when its words change (`HomeFigureCircle`).
    func homeFigureCircle(_ words: String?, air: CGFloat = DS.Space.s2) -> some View {
        modifier(HomeFigureCircle(words: words, air: air))
    }

    /// Round-ups' row on Home, the once its money turned private.
    func homeSavedCircle(_ words: String?) -> some View {
        modifier(HomeFigureCircle(words: words, air: DS.Space.s1, sides: DS.Space.s2,
                                  seenKey: "home.savedCircle.seen", always: true))
    }
}

/// A hand's loop: it wanders, its corners are uneven, its end runs past its
/// start. The wander is a fixed seed, so the same figure is circled the same
/// way every time.
struct HomeMarkerPath: Shape {
    /// systemGray2: dark on black, light on white.
    static let ink = Color.adaptive(dark: "#636366", light: "#aeaeb2")

    func path(in rect: CGRect) -> Path {
        let m: CGFloat = 2, step: CGFloat = 6
        let r = min(14, rect.height / 2 - m)
        let (w, h) = (rect.width, rect.height)
        guard r > 2, w > 2 * (r + m) else { return Path() }
        var pts: [CGPoint] = []
        func line(_ a: CGPoint, _ b: CGPoint) {
            let n = max(2, Int(hypot(b.x - a.x, b.y - a.y) / step))
            for i in 0..<n {
                let t = CGFloat(i) / CGFloat(n)
                pts.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
            }
        }
        func arc(_ c: CGPoint, _ a0: CGFloat, _ a1: CGFloat) {
            for i in 0..<6 {
                let t = a0 + (a1 - a0) * CGFloat(i) / 5
                pts.append(CGPoint(x: c.x + r * cos(t), y: c.y + r * sin(t)))
            }
        }
        line(CGPoint(x: m + r, y: m), CGPoint(x: w - m - r, y: m))
        arc(CGPoint(x: w - m - r, y: m + r), -.pi / 2, 0)
        line(CGPoint(x: w - m, y: m + r), CGPoint(x: w - m, y: h - m - r))
        arc(CGPoint(x: w - m - r, y: h - m - r), 0, .pi / 2)
        line(CGPoint(x: w - m - r, y: h - m), CGPoint(x: m + r, y: h - m))
        arc(CGPoint(x: m + r, y: h - m - r), .pi / 2, .pi)
        line(CGPoint(x: m, y: h - m - r), CGPoint(x: m, y: m + r))
        arc(CGPoint(x: m + r, y: m + r), .pi, 1.5 * .pi)
        // The hand carries on past where it began, a little lower.
        pts += pts[1..<min(pts.count, 6)].map { CGPoint(x: $0.x + 2, y: $0.y + 2) }

        var rng = Wander(seed: 7)
        var off: CGFloat = 0
        let amp: CGFloat = 2.4
        let drawn = pts.map { p -> CGPoint in
            off += rng.next(-amp, amp) * 0.5
            off *= 0.85
            return CGPoint(x: rect.minX + p.x + off * rng.next(0.6, 1), y: rect.minY + p.y + off)
        }
        var path = Path()
        path.move(to: drawn[0])
        for i in 1..<(drawn.count - 1) {
            let mid = CGPoint(x: (drawn[i].x + drawn[i + 1].x) / 2, y: (drawn[i].y + drawn[i + 1].y) / 2)
            path.addQuadCurve(to: mid, control: drawn[i])
        }
        return path
    }

    /// SplitMix64: the same wander from the same seed, on every device.
    private struct Wander {
        var state: UInt64
        init(seed: UInt64) { state = seed }
        mutating func next(_ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            z ^= z >> 31
            return lo + (hi - lo) * CGFloat(Double(z >> 11) / Double(1 << 53))
        }
    }
}

/// The marker on the one row that asks for it; every other row as it was.
struct HomeSavedCircle: ViewModifier {
    let words: String??

    func body(content: Content) -> some View {
        if let words { content.homeSavedCircle(words) } else { content }
    }
}
