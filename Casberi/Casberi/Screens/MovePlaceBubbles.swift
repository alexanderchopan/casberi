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
                        bubble(s, mark: nil, on: side == s) {
                            self.side = side == s ? nil : s
                            self.place = nil
                        }
                    }
                }
                if onSide.count > 1 {
                    FlowLayout(spacing: DS.Space.s2) {
                        ForEach(onSide) { p in
                            bubble(p.title ?? "", mark: p.mark, on: place == p.id) {
                                self.place = place == p.id ? nil : p.id
                            }
                        }
                    }
                }
            }
            MoveTokenGrid(places: shown, folds: true)
        }
    }

    private func bubble(_ words: String, mark: String?, on: Bool, act: @escaping () -> Void) -> some View {
        Button {
            DSHaptic.selection()
            withAnimation(DS.Motion.standard) { act() }
        } label: {
            HStack(spacing: DS.Space.s2) {
                if let mark {
                    Image(mark).resizable().scaledToFill()
                        .frame(width: DS.Mark.row, height: DS.Mark.row)
                        .clipShape(Circle())
                }
                Text(verbatim: words).dsText(.heading17)
                    .foregroundStyle(on ? DS.page : DS.textPrimary)
            }
            .padding(.horizontal, DS.Space.s4)
            // 46 either way, a mark's row or a word's.
            .padding(.vertical, mark == nil ? DS.Space.s3 : DS.Space.s2)
            .background(on ? DS.textPrimary : DSBubble.lifted, in: DSBubble.reply())
            .contentShape(Rectangle())
        }
        .buttonStyle(PressSpring())
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}
