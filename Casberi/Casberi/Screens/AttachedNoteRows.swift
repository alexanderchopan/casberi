import SwiftUI

/// **A NOTE ON A THING, IN NOTES (owner, 2026-12-23).** The bubble a note of
/// yours is (`NoteBubbleRow`): what you wrote, and under it, grey, the name
/// of what it is on. It opens that thing, where the note is written.
struct AttachedNoteRows: View {
    let notes: [AttachedNote]
    let open: (AttachedNote) -> Void

    var body: some View {
        if !notes.isEmpty {
            Section {
                ForEach(notes) { note in
                    Button { open(note) } label: { bubble(note) }
                        .buttonStyle(RowPress())
                        .accessibilityHint(Text("Opens what the note is on"))
                        .feedRowBackground()
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: DSBubble.gap, leading: DSRoomChassis.rowInset,
                                                  bottom: DSBubble.gap, trailing: DSRoomChassis.rowInset))
                }
            }
        }
    }

    private func bubble(_ note: AttachedNote) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.hair) {
            Text(verbatim: note.text)
                .lineSpacing(0)
                .dsText(.body20)
                .foregroundStyle(DS.textPrimary)
                .lineLimit(DSThreadBubble.lines)
                .multilineTextAlignment(.leading)
            Text(verbatim: note.name)
                .dsText(.subhead15)
                .foregroundStyle(DS.textSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, DSThreadBubble.padH)
        .padding(.vertical, DSThreadBubble.padV)
        .background(DSBubble.quiet, in: DSBubble.says(DSThreadBubble.radius, yours: true, run: .init()))
        .padding(.leading, NoteBubbleRow.otherSide)
        .padding(.trailing, HomeSlipPaper.margin - DSRoomChassis.rowInset)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
