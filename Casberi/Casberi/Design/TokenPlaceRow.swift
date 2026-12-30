import SwiftUI

/// One place a token is in, on its page: the place's mark, its name, and what
/// is there. Every token page draws its places with this row, so they read as
/// one, and a place wears the mark it wears on Home.
struct TokenPlaceRow: View {
    let name: String
    let figure: String
    /// The place's bundled mark; nil draws the one its name has.
    var mark: String? = nil

    var body: some View {
        HStack(alignment: .center, spacing: DS.Space.s3) {
            Group {
                if let mark {
                    DSPlaceMark(mark: mark)
                } else {
                    AssetMark(name: name, size: DS.Mark.row)
                }
            }
            .accessibilityHidden(true)
            Text(verbatim: name).dsText(.body20).foregroundStyle(DS.textPrimary).lineLimit(1)
            Spacer(minLength: DS.Space.s2)
            Text(verbatim: figure).dsText(.price20)
                .foregroundStyle(DS.textPrimary).monospacedDigit()
        }
        // A row with a mark stands a finger tall: at a fact line's height
        // the marks touched.
        .frame(minHeight: DS.Hit.min)
        .accessibilityElement(children: .combine)
    }
}
