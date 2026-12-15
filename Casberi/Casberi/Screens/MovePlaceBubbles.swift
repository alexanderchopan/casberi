import SwiftUI

/// **SEND'S FROM FILTERS IN BUBBLES (2026-12-12, user: "dude that is so
/// cool"; "definitely want the second row").** Private or Public first, then
/// that side's places over the list. A bubble narrows the list, and only a row
/// picks. The same bubble again brings everything back. Send's and Swap's
/// From (2026-12-14, user: "a user is picking what from their existing
/// holdings to swap out of same like in send").
struct MovePlaceBubbles: View {
    let places: [MoveTokenPlace]
    @State private var side: String?
    @State private var place: String?

    var body: some View {
        let held = places.filter { !$0.choices.isEmpty }
        let sides = held.compactMap(\.group).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        // A side or place that has since emptied filters nothing.
        let side = side.flatMap { sides.contains($0) ? $0 : nil }
        let onSide = held.filter { $0.group == side }
        let place = place.flatMap { p in onSide.contains { $0.id == p } ? p : nil }
        let shown = held.filter { place != nil ? $0.id == place : side == nil || $0.group == side }
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            if sides.count > 1 {
                FlowLayout(spacing: DS.Space.s2) {
                    ForEach(sides, id: \.self) { s in
                        DSBubbleChip(words: s, on: side == s) {
                            self.side = side == s ? nil : s
                            self.place = nil
                        }
                    }
                }
                if onSide.count > 1 {
                    FlowLayout(spacing: DS.Space.s2) {
                        ForEach(onSide) { p in
                            DSBubbleChip(words: p.title ?? "", mark: p.mark, on: place == p.id) {
                                self.place = place == p.id ? nil : p.id
                            }
                        }
                    }
                }
            }
            MoveTokenGrid(places: shown, folds: true)
        }
    }
}
