import SwiftUI

/// **THE + OPENS INTO THE BAR (owner, 2026-12-23, of the canvas "Casberi
/// toasts": "ya do c").** A toast and a landed move are one glass bar at the
/// foot. Between the + and Move it had 222 points, and with a mark and a
/// chevron about 120 were left for words, so "SOL → ETH" broke in two and
/// read as an error. On Home the +'s own disc stretches into the bar while
/// it speaks and closes back when it is done; everywhere else the bar comes
/// up from the edge. Either way it runs from the page's margin to Move.
struct FootBar: ViewModifier {
    @Environment(\.footBarOpen) private var open

    func body(content: Content) -> some View {
        FootBarLayout(open: open) {
            content
                .padding(.horizontal, DS.Space.s4)
                .padding(.vertical, DS.Space.s2)
                .frame(maxWidth: .infinity, minHeight: HomePlusGlyph.side, alignment: .leading)
                .modifier(FootBarShows(open: open, from: 0.45, to: 1))
        }
        .overlay(alignment: .bottomLeading) {
            // The + it opened from, still there under the first of it.
            Image(systemName: "plus")
                .dsGlyph(.body)
                .foregroundStyle(DS.textPrimary)
                .frame(width: HomePlusGlyph.side, height: HomePlusGlyph.side)
                .modifier(FootBarShows(open: open, from: 0.35, to: 0))
                .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: HomePlusGlyph.side / 2, style: .continuous))
        .dsGlass(cornerRadius: HomePlusGlyph.side / 2, tint: PlaceTabBar.lens)
    }
}

/// The words are laid out once, at the bar's full width, and the glass grows
/// over them: sized to the growing glass they would rewrap at every frame.
private struct FootBarLayout: Layout {
    var open: Double

    var animatableData: Double {
        get { open }
        set { open = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let words = subviews.first else { return .zero }
        let full = words.sizeThatFits(proposal)
        let side = HomePlusGlyph.side
        return CGSize(width: max(side, side + (full.width - side) * open),
                      height: max(side, side + (full.height - side) * open))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.minX, y: bounds.maxY), anchor: .bottomLeading, proposal: proposal)
    }
}

/// The + is gone before the words come, so the two are never read at once.
/// Animatable, because a curve asked for at the two ends alone is a straight
/// line between them.
private struct FootBarShows: ViewModifier, Animatable {
    var open: Double
    let from: Double
    let to: Double

    var animatableData: Double {
        get { open }
        set { open = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity(min(1, max(0, (open - from) / (to - from))))
    }
}

/// The bar's foot is the +'s own, so the two are one disc when it is closed.
/// `other` is its lift on the iPad and the Mac.
struct FootBarSeat: ViewModifier {
    let other: CGFloat

    @ViewBuilder func body(content: Content) -> some View {
        if PhoneHome.isOn {
            // Follows the fold in a modifier of its own, never in the shell's
            // body (`DSDock.SeatInset`).
            content.modifier(DSDock.SeatInset())
        } else {
            content.padding(.bottom, other)
        }
    }
}

/// How the bar arrives and leaves: out of the + and back into it where the +
/// stands, up from the edge where it does not, a fade under Reduce Motion.
struct FootBarArrival: Transition {
    let fromPlus: Bool
    let reduceMotion: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        let here = phase.isIdentity
        content
            .environment(\.footBarOpen, here || !fromPlus || reduceMotion ? 1 : 0)
            .offset(y: here || fromPlus || reduceMotion ? 0 : 140)
            // From the + the glass never fades: it is the +'s own.
            .opacity(here ? 1 : fromPlus && !reduceMotion ? 0.99 : 0)
    }
}

/// The bar's words: one word large, then its detail small. The line breaks
/// where the meaning does, never where the room runs out.
struct FootBarWords<Trailing: View>: View {
    let word: String
    var detail: String?
    var done = false
    var ink: Color = DS.textPrimary
    var detailInk: Color = DS.textSecondary
    @ViewBuilder var trailing: Trailing

    /// A message with no detail is a word up to here, and a sentence past it.
    static var wordLimit: Int { 26 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                Text(verbatim: DSProse.unorphaned(word))
                    .dsText(detail != nil || word.count <= Self.wordLimit ? .heading20 : .body20)
                    .foregroundStyle(ink)
                    // A failure says why: three lines before it is cut.
                    .lineLimit(3)
                trailing
            }
            if let detail {
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s1) {
                    if done {
                        Image(systemName: "checkmark")
                            .dsGlyph(.caption, weight: .semibold)
                            .foregroundStyle(DS.confirmInk)
                            .accessibilityHidden(true)
                    }
                    Text(verbatim: DSProse.unorphaned(detail))
                        .dsText(.label15)
                        .foregroundStyle(detailInk)
                }
            }
        }
        // Wraps, never shrinks (owner, 2026-12-18).
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension FootBarWords where Trailing == EmptyView {
    init(word: String, detail: String?, done: Bool = false, ink: Color = DS.textPrimary) {
        self.init(word: word, detail: detail, done: done, ink: ink) { EmptyView() }
    }
}

private struct FootBarOpenKey: EnvironmentKey {
    static let defaultValue: Double = 1
}

extension EnvironmentValues {
    /// How far the bar has opened out of the +: 0 the disc, 1 the bar.
    var footBarOpen: Double {
        get { self[FootBarOpenKey.self] }
        set { self[FootBarOpenKey.self] = newValue }
    }
}
