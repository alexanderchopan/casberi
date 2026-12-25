import SwiftUI

/// One place a token is in, on its page: the place, and what is there. Every
/// token page draws its places with this row, so they read as one.
struct TokenPlaceRow: View {
    let name: String
    let figure: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
            Text(verbatim: name).dsText(.body20).foregroundStyle(DS.textPrimary).lineLimit(1)
            Spacer(minLength: DS.Space.s2)
            Text(verbatim: figure).dsText(.price20)
                .foregroundStyle(DS.textPrimary).monospacedDigit()
        }
        .frame(minHeight: MoveReceipt.factHeight)
        .accessibilityElement(children: .combine)
    }
}
