import SwiftUI

/// **YOUR NOTE ON A TRANSACTION (the owner, 2026-12-23: "one note per
/// thing").** One line under the receipt, written in place as an app's note
/// is on its page (`AccountPage.notesRow`): it stands empty as "Add a note"
/// and holds what you wrote, always on the sheet, never a tap away.
///
/// Its own view so the sheet gains no state: the read is this row's
/// `onAppear`, and every keystroke saves (`TransactionNotes`). Return ends
/// the note, since a note is one line.
struct TransactionNoteRow: View {
    /// The record's `sourceRef`.
    let ref: String

    @State private var note = ""
    @State private var read = false
    @FocusState private var writing: Bool

    var body: some View {
        TextField(String(localized: "Add a note"), text: $note, axis: .vertical)
            .dsText(.body20)
            .foregroundStyle(DS.textPrimary)
            .tint(DS.pickInk)
            .lineLimit(1...4)
            .textInputAutocapitalization(.sentences)
            .focused($writing)
            .frame(minHeight: DSFeed.headHeight)
            .padding(.horizontal, DSRoomChassis.leadInset + DS.Space.s1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onAppear {
                guard !read else { return }
                read = true
                note = TransactionNotes.note(for: ref) ?? ""
            }
            .onChange(of: note) { _, now in
                guard read else { return }
                if now.contains(where: \.isNewline) {
                    note = TransactionNotes.tidy(now)
                    writing = false
                    return
                }
                if now.count > TransactionNotes.limit {
                    note = String(now.prefix(TransactionNotes.limit))
                    return
                }
                TransactionNotes.set(now, for: ref)
            }
            // Notes lists it, and may be the page under this sheet.
            .onDisappear { AttachedNotes.shared.reload() }
            .accessibilityLabel(Text("Note"))
    }
}
