import SwiftUI

/// **A NAME AND ITS FIGURE: ONE LINE, OR THE FIGURE UNDER THE NAME (the
/// page pass, 2026-12-09).** At the largest text on an iPhone SE Home read
/// "Pri… $4,… ›": the name and the money both cut, the money unreadable.
/// Where the line holds both whole it is one line; where it cannot, the
/// name stands whole and the figure (with its end mark) under it, as
/// Apple's own lists do at accessibility sizes. Money is never cut.
struct DSLineOrStack<Name: View, Figure: View>: View {
    var spacing: CGFloat = DS.Space.s2
    @ViewBuilder let name: () -> Name
    @ViewBuilder let figure: () -> Figure

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: spacing) {
                name().lineLimit(1).fixedSize()
                Spacer(minLength: spacing)
                figure().lineLimit(1).fixedSize()
            }
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                name().fixedSize(horizontal: false, vertical: true)
                HStack(spacing: spacing) {
                    figure().fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }
            .padding(.vertical, DS.Space.s1)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        }
    }
}
