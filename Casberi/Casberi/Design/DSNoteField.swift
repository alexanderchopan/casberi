import SwiftUI

/// **ONE LINE OF YOUR OWN ABOUT A THING (owner, 2026-12-23: "one note per
/// thing").** Written in place, on a transaction's sheet and an app's page: it
/// stands empty as "Add a note" and grows as you type. The caller owns the
/// saving, the focus and the insets.
struct DSNoteField: View {
    @Binding var text: String
    /// How far it grows before it scrolls.
    let lines: ClosedRange<Int>
    let minHeight: CGFloat

    var body: some View {
        TextField(String(localized: "Add a note"), text: $text, axis: .vertical)
            .dsText(.body20)
            .foregroundStyle(DS.textPrimary)
            .tint(DS.pickInk)
            .lineLimit(lines)
            .textInputAutocapitalization(.sentences)
            .frame(minHeight: minHeight)
    }
}
