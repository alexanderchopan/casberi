import SwiftUI

/// **THE BUBBLE YOU TAP GROWS INTO THE PAGE'S CARD (owner, 2026-12-23: "do
/// pages grow out of what you tapped").** A bubble on Home opened its page
/// and the page slid in beside it, a second place arriving. Now the tapped
/// bubble's grey grows from where it stood to where the page's opening card
/// stands (`DSOpening`), over the page as it arrives, and leaves once the
/// card is under it; the figure makes the same trip on top (`FigureFlight`).
///
/// One way only: going back, the page leaves as it did. Nothing waits for
/// it. Off under Reduce Motion and at accessibility sizes, and with no
/// bubble to grow from (a door elsewhere) the page opens as it always did.
@MainActor @Observable
final class CardGrow {
    static let shared = CardGrow()

    struct Run: Equatable {
        let id: Int
        let from: CGRect
        /// Where it lands, kept to the card as the page settles under it.
        var to: CGRect
    }

    /// The card in the air, drawn by `CardGrowLayer`.
    private(set) var run: Run?

    /// Where a page's opening card last stood: every page's stands at one
    /// top and one width (`DSOpening`), so the growth starts for it at the
    /// tap and is put right as the page lays out.
    @ObservationIgnored private var opening: CGRect?
    @ObservationIgnored private var arrived = false
    @ObservationIgnored private var count = 0

    static let time = 0.34

    /// A bubble was tapped, standing here: it grows at once (a growth that
    /// waited for the page began after the page was there).
    func leave(_ rect: CGRect) {
        guard rect.height > 8 else { return }
        let wide = UIScreen.main.bounds.width
        let to = opening ?? CGRect(x: 13, y: 134, width: wide - 26, height: 100)
        count += 1
        let id = count
        arrived = false
        run = Run(id: id, from: rect, to: to)
        Task { @MainActor in
            // No opening card came: the door led elsewhere.
            try? await Task.sleep(for: .milliseconds(220))
            if run?.id == id, !arrived { run = nil; return }
            try? await Task.sleep(for: .seconds(Self.time - 0.2))
            if run?.id == id { run = nil }
        }
    }

    /// Where the page's opening card stands, newest layout.
    func stands(_ rect: CGRect) {
        guard rect.height > 8, rect.minX > -1, rect.maxX < UIScreen.main.bounds.width + 1 else { return }
        opening = rect
        if run != nil, run?.to != rect { run?.to = rect }
    }

    /// A page's opening card appeared.
    func arrive() { arrived = true }
}

/// The card in the air, over the pages and under the flying figure.
struct CardGrowLayer: View {
    var body: some View {
        ZStack {
            if let run = CardGrow.shared.run {
                // There at the tap, whole; it only leaves by fading.
                GrowingCard(run: run).id(run.id).transition(.asymmetric(insertion: .identity, removal: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.14), value: CardGrow.shared.run?.id)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct GrowingCard: View {
    let run: CardGrow.Run
    @State private var grown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let space = geo.frame(in: .global).origin
            // Reduce Motion: it stands where it lands and never travels.
            let at = grown || reduceMotion ? run.to : run.from
            WalletCardFace.shape
                .fill(WalletCardFace.front)
                .frame(width: at.width, height: at.height)
                .offset(x: at.minX - space.x, y: at.minY - space.y)
        }
        .onAppear { withAnimation(reduceMotion ? nil : .spring(duration: CardGrow.time, bounce: 0.08)) { grown = true } }
        .animation(reduceMotion ? nil : .spring(duration: 0.25, bounce: 0), value: run.to)
    }
}

/// Where one bubble stands, for its button to say as it is tapped. A tap
/// read on the bubble itself took the button's own.
@MainActor final class CardGrowSpot {
    fileprivate var rect = CGRect.zero
    func leave() { CardGrow.shared.leave(rect) }
}

private struct CardGrowSource: ViewModifier {
    let spot: CardGrowSpot

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { spot.rect = $0 }
    }
}

private struct CardGrowTarget: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.cardGrowOff) private var off

    @ViewBuilder
    func body(content: Content) -> some View {
        if off { content } else { target(content) }
    }

    private func target(_ content: Content) -> some View {
        content
            // The card in the air stands in for this one until it lands, so
            // its words are never seen, covered, then seen again.
            .opacity(CardGrow.shared.run == nil ? 1 : 0)
            .animation(.easeOut(duration: 0.14), value: CardGrow.shared.run == nil)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { CardGrow.shared.stands($0) }
            .onAppear { if !reduceMotion, !typeSize.isAccessibilitySize { CardGrow.shared.arrive() } }
    }
}

extension EnvironmentValues {
    /// A card in Home's chat: no page opens on it, so nothing grows to it and
    /// it stays where it is while a page's card is in the air.
    @Entry var cardGrowOff = false
}

extension View {
    /// A bubble on Home whose page opens on a card: its grey grows into it.
    func cardGrowSource(_ spot: CardGrowSpot) -> some View { modifier(CardGrowSource(spot: spot)) }
    /// A page's opening card, where a tapped bubble's grey lands.
    func cardGrowTarget() -> some View { modifier(CardGrowTarget()) }
}
