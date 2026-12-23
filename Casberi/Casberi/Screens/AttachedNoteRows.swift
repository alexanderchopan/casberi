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
        .noteBubble()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
