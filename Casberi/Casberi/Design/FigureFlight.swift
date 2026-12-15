import SwiftUI

/// **THE FIGURE YOU TAP BECOMES THE PAGE'S FIGURE (owner, 2026-12-15).** Home
/// says "$1,240 in December" and Statement opens on "$1,240": one number, so
/// it makes the trip. It leaves the row you tapped, grows, and lands where the
/// page's opening bubble says it; going back by the title it shrinks home.
///
/// It flies only where both ends say the same figure: a page that opens on
/// another (Transactions' In and Out) slides in as it always did, because a
/// number turning into a different number in flight would say it changed.
/// Nothing waits for it: the page is there, live, under it. Off under Reduce
/// Motion, at accessibility sizes and while balances are hidden; a swipe
/// carries the page with the finger and needs no second motion.
@MainActor @Observable
final class FigureFlight {
    static let shared = FigureFlight()

    struct Flight: Equatable {
        let id: Int
        let words: String
        let ink: Color
        let from: CGRect
        /// Where it lands, kept to the row as the page settles under it.
        var to: CGRect
        let key: String
        let landsIn: String
    }

    /// The figure in the air, drawn by `FigureFlightLayer`.
    private(set) var flight: Flight?

    private struct Pending { let words: String; let rect: CGRect; let at: Date }
    @ObservationIgnored private var pending: Pending?
    @ObservationIgnored private var count = 0
    /// Where each figure on screen stands, newest layout.
    @ObservationIgnored private var places: [String: CGRect] = [:]
    @ObservationIgnored private var landing = false

    func stands(_ key: String, at rect: CGRect) {
        places[key] = rect
        guard let now = flight, now.key == key, rect.height > 8 else { return }
        let to = Self.slice(rect, Self.part(of: now.landsIn, figure: now.words) ?? (true, 1))
        if to != now.to { flight?.to = to }
    }

    /// What was just tapped, for a page still reading to say until it has
    /// read: the figure Home said a moment ago, never a guess.
    var carried: String? {
        guard let pending, Date.now.timeIntervalSince(pending.at) < 1.2 else { return nil }
        return pending.words
    }
    /// A figure landed moments ago: the page does not roll it up again.
    var justLanded: Bool { landing || carried != nil || landedAt.map { Date.now.timeIntervalSince($0) < 4 } ?? false }
    @ObservationIgnored private var landedAt: Date?

    /// A figure was tapped, or the page it opened is being left.
    func leave(_ key: String, words: String) {
        // The page being left says its own figure or none.
        openingFigure = nil
        guard let rect = places[key], rect.height > 8, !words.contains(BalancePrivacy.mask) else { pending = nil; return }
        pending = Pending(words: words, rect: rect, at: .now)
    }

    /// Home by the title: the opening's figure leaves, and the row on Home
    /// that says the same one takes it.
    func goHome() {
        guard let figure = openingFigure else { pending = nil; return }
        leave(DSTypedHead.place, words: figure)
    }
    @ObservationIgnored private var openingFigure: String?

    /// A figure appeared. It takes the trip where it is what left.
    func arrive(_ key: String, figure: String, words: String, ink: Color) {
        if key == DSTypedHead.place { openingFigure = figure }
        guard !landing, let leaving = pending, Date.now.timeIntervalSince(leaving.at) < 1.2,
              let part = Self.part(of: leaving.words, figure: figure) else { return }
        pending = nil
        landing = true
        count += 1
        let id = count
        Task { @MainActor in
            // The layout settles first: a page arrives from the edge.
            try? await Task.sleep(for: .milliseconds(40))
            landing = false
            guard let whole = places[key], whole.height > 8, whole.minX > -1,
                  whole.maxX < UIScreen.main.bounds.width + 1 else { return }
            let from = Self.slice(leaving.rect, part)
            let to = Self.slice(whole, Self.part(of: words, figure: figure) ?? (true, 1))
            flight = Flight(id: id, words: figure, ink: ink, from: from, to: to, key: key, landsIn: words)
            landedAt = .now
            try? await Task.sleep(for: .milliseconds(460))
            if flight?.id == id { flight = nil }
        }
    }

    nonisolated private static func slice(_ rect: CGRect, _ part: (leads: Bool, share: CGFloat)) -> CGRect {
        let width = rect.width * part.share
        return CGRect(x: part.leads ? rect.minX : rect.maxX - width, y: rect.minY, width: width, height: rect.height)
    }

    /// Whether this figure is in the air, so where it lands stays empty.
    func flying(_ figure: String) -> Bool { flight?.words == figure }

    /// Where a figure stands in the words that hold it, as a share of their
    /// width: "$1,240" leads "$1,240 in December" and ends "ETH +2.1%".
    nonisolated static func part(of words: String, figure: String) -> (leads: Bool, share: CGFloat)? {
        guard !figure.isEmpty else { return nil }
        if words == figure { return (true, 1) }
        let share = CGFloat(figure.count) / CGFloat(words.count)
        if words.hasPrefix(figure + " ") { return (true, share) }
        if words.hasSuffix(" " + figure) { return (false, share) }
        return nil
    }
}

/// The figure in the air, over the pages and under nothing you can touch.
struct FigureFlightLayer: View {
    var body: some View {
        if let flight = FigureFlight.shared.flight {
            FlyingFigure(flight: flight).id(flight.id)
        }
    }
}

private struct FlyingFigure: View {
    let flight: FigureFlight.Flight
    @State private var landed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let space = geo.frame(in: .global).origin
            let at = landed ? flight.to : flight.from
            // Drawn at the opening's rung and scaled, so its type never steps.
            let large = flight.key == DSTypedHead.place ? flight.to : flight.from
            Text(verbatim: flight.words)
                .dsText(.price40)
                .monospacedDigit()
                .foregroundStyle(flight.ink)
                .lineLimit(1)
                .fixedSize()
                .scaleEffect(at.height / max(large.height, 1), anchor: .topLeading)
                .offset(x: at.minX - space.x, y: at.minY - space.y)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { withAnimation(reduceMotion ? nil : .spring(duration: 0.42, bounce: 0.08)) { landed = true } }
        .animation(.spring(duration: 0.25, bounce: 0), value: flight.to)
    }
}

private struct FigurePlace: ViewModifier {
    let key: String
    let figure: String?
    let words: String?
    let ink: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private var on: Bool { figure != nil && !reduceMotion && !typeSize.isAccessibilitySize }

    func body(content: Content) -> some View {
        if on, let figure {
            content
                .opacity(FigureFlight.shared.flying(figure) ? 0 : 1)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { rect in
                    FigureFlight.shared.stands(key, at: rect)
                }
                .onAppear { FigureFlight.shared.arrive(key, figure: figure, words: words ?? figure, ink: ink) }
                // A reading that lands after its page still takes the trip.
                .onChange(of: figure) { _, now in FigureFlight.shared.arrive(key, figure: now, words: words ?? now, ink: ink) }
        } else {
            content
        }
    }
}

extension View {
    /// This view is a figure that can make the trip between Home and the page
    /// it opens. `figure` is the number alone, nil where
    /// there is none; `words` is all the view says, where it says more.
    func figurePlace(_ key: String, figure: String?, words: String? = nil, ink: Color = DS.textPrimary) -> some View {
        modifier(FigurePlace(key: key, figure: figure, words: words, ink: ink))
    }
}
