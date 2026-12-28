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
