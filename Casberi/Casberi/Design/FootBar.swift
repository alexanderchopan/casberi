import SwiftUI

/// **ONE GLASS BAR AT THE FOOT,** for a toast and for a landed move. It comes up
/// from the edge on every page, as wide as the page lets it be: with less room
/// "SOL → ETH" broke in two and read as an error.
struct FootBar: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, DS.Space.s4)
            .padding(.vertical, DS.Space.s2)
            .frame(maxWidth: .infinity, minHeight: FootDisc.side, alignment: .leading)
            .clipShape(RoundedRectangle(cornerRadius: FootDisc.side / 2, style: .continuous))
            .dsGlass(cornerRadius: FootDisc.side / 2, tint: PlaceTabBar.lens)
    }
}

/// The bar's foot is the back disc's.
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

/// How the bar arrives and leaves: up from the edge, or a fade under Reduce
/// Motion.
struct FootBarArrival: Transition {
    let reduceMotion: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .offset(y: phase.isIdentity || reduceMotion ? 0 : 140)
            .opacity(phase.isIdentity ? 1 : 0)
    }
}

/// How the bar leaves once it has said how a move ended: into the row on Home
/// that takes its news, growing smaller as it goes, or down off the foot where
/// no such row is on the screen. Either way on one clock (`DS.Motion.sink`):
/// a quick spring took it to nothing in a few frames, which read as a cut.
/// Reduce Motion: it fades where it stands.
struct FootBarLeaves: ViewModifier, Animatable {
    /// 0 standing, 1 gone.
    var gone: CGFloat
    /// Where the bar stands, and the row it goes into, on the screen.
    let own: CGRect
    let row: CGRect?
    let reduceMotion: Bool

    /// How far it sinks with no row to go into, as it rose (`FootBarArrival`).
    private static let sinks: CGFloat = 140
    /// Its size as it reaches its row, against its own.
    private static let small: CGFloat = 0.6
    /// How far along it starts to fade: read until it is most of the way.
    private static let fades: CGFloat = 0.55
    /// A key is further off and much smaller: faded that early, the bar was
    /// gone well short of it and the key went down for no reason seen.
    private static let fadesIntoKey: CGFloat = 0.85

    var animatableData: CGFloat {
        get { gone }
        set { gone = newValue }
    }

    func body(content: Content) -> some View {
        let lands = reduceMotion || own.isEmpty ? nil : row
        let way = reduceMotion ? 0 : gone
        // No wider than what it goes into.
        let small = min(Self.small, (lands?.width ?? own.width) / max(own.width, 1))
        let fades = small < Self.small ? Self.fadesIntoKey : Self.fades
        content
            .scaleEffect(lands == nil ? 1 : 1 - (1 - small) * way)
            .offset(x: (lands.map { $0.midX - own.midX } ?? 0) * way,
                    y: (lands.map { $0.midY - own.midY } ?? Self.sinks) * way)
            .opacity(Double(reduceMotion ? 1 - gone : 1 - max(0, gone - fades) / (1 - fades)))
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
