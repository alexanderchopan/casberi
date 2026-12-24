import SwiftUI

/// **A NOTE ON A THING, IN NOTES (owner, 2026-12-23).** The bubble a note of
/// yours is (`NoteBubbleRow`): what you wrote, and under it, grey, the name
/// of what it is on. It opens that thing, where the note is written.
struct AttachedNoteRows: View {
    let notes: [AttachedNote]
    /// On the phone each is a slip in the pocket (`NotePocket`), counted on
    /// from the slips over it.
    var slips = false
    var from = 0
    let open: (AttachedNote) -> Void

    var body: some View {
        if !notes.isEmpty {
            Section {
                ForEach(Array(notes.enumerated()), id: \.element.id) { at, note in
                    Button { open(note) } label: {
                        if slips { slip(note, index: from + at) } else { bubble(note) }
                    }
                        .buttonStyle(RowPress())
                        .accessibilityHint(Text("Opens what the note is on"))
                        .feedRowBackground()
                        .listRowSeparator(.hidden)
                        .listRowInsets(slips ? NotePocket.insets
                                       : EdgeInsets(top: DSBubble.gap, leading: DSRoomChassis.rowInset,
                                                    bottom: DSBubble.gap, trailing: DSRoomChassis.rowInset))
                }
            }
        }
    }

    /// What it says, and what it is on in grey at the slip's end.
    private func slip(_ note: AttachedNote, index: Int) -> some View {
        NoteSlip(index: index) {
            Text(verbatim: note.text)
                .dsText(.body20)
                .foregroundStyle(DS.textPrimary)
                .lineLimit(1)
            Spacer(minLength: DS.Space.s2)
            Text(verbatim: note.name)
                .dsText(.subhead15)
                .foregroundStyle(DS.textSecondary)
                .lineLimit(1)
                .layoutPriority(-1)
        }
        .accessibilityElement(children: .combine)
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
