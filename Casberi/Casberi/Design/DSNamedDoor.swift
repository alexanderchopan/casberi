import SwiftUI

/// A named door at the foot of a plate: the words and a chevron, one row.
/// `DSDoorRow` is the other shape, with a glyph and no chevron.
struct DSNamedDoor: View {
    let title: Text
    var ink: Color = DS.textPrimary
    var chevronInk: Color = DS.textSecondary
    let hint: Text
    let act: () -> Void

    var body: some View {
        Button {
            DSHaptic.selection()
            act()
        } label: {
            HStack(spacing: DS.Space.s2) {
                title.dsText(.heading20).foregroundStyle(ink)
                Spacer(minLength: DS.Space.s2)
                Image(systemName: "chevron.right").dsGlyph(.caption, weight: .semibold)
                    .foregroundStyle(chevronInk)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: DSFeed.headHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityHint(hint)
    }
}
