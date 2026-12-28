import SwiftUI

/// **ONE DOOR TO THE REST OF A LIST (the 2026-10-17 design audit,
/// finding 2: "More" had three bodies).** A capped list ends in one row:
/// grey words and a chevron, at the rows' own inset, a full target tall,
/// whether it adds rows in place ("More from Notes"), opens the whole list
/// ("See all 11") or folds it back ("Show fewer", no chevron: it goes
/// nowhere). Never centred, never on a disc, never in the tint: a door is a
/// place to go, not a thing that is on. `DSMoreLink` stays for
/// the small count-link beside a label; a row under a list is this.
struct DSMoreRow: View {
    let title: Text
    var opens = true
    let action: () -> Void

    var body: some View {
        Button {
            DSHaptic.selection()
            action()
        } label: {
            HStack(spacing: DS.Space.s1) {
                title
                    .dsText(.body20)
                    .monospacedDigit()
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if opens {
                    Image(systemName: "chevron.right")
                        .dsGlyph(.tick, weight: .bold)
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(DS.textSecondary)
            .frame(minHeight: DSFeed.headHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
    }
}
