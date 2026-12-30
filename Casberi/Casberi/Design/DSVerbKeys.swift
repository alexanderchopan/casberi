import SwiftUI

/// **A PAGE'S VERBS ARE KEYS IN THE PAGE.** What you can do with the thing a
/// page is about stands under its head as bars of equal keys on the page's
/// own edges, as Home's keys stand under the balance. Hugging their words at
/// the foot, four of them wrapped into ragged lines of four widths that
/// floated over the rows and covered what was there. A token's page and a
/// contact's draw this.
struct DSVerbKeys: View {
    struct Key: Identifiable {
        let id: String
        let word: String
        /// Home's glyph for the same verb; nil for a key that is words alone.
        var glyph: String? = nil
        let act: () -> Void
    }

    let keys: [Key]
    /// The most keys one bar holds.
    var across = 2

    /// Bars as even as they come: four at three across is two and two, never
    /// three and one.
    static func bars(_ count: Int, across: Int) -> [Range<Int>] {
        guard count > 0, across > 0 else { return [] }
        let rows = (count + across - 1) / across
        let wide = (count + rows - 1) / rows
        return stride(from: 0, to: count, by: wide).map { $0..<min($0 + wide, count) }
    }

    var body: some View {
        VStack(spacing: DS.Space.s2) {
            ForEach(Self.bars(keys.count, across: across), id: \.lowerBound) { bar in
                let row = Array(keys[bar])
                // A bar wears glyphs only where every key has one, so its
                // keys always match.
                let glyphs = row.allSatisfy { $0.glyph != nil }
                HStack(spacing: MoveBarKey.seam) {
                    ForEach(row) { key in
                        MoveBarKey(word: key.word, glyph: glyphs ? key.glyph : nil,
                                   first: key.id == row.first?.id, last: key.id == row.last?.id) {
                            DSHaptic.selection()
                            key.act()
                        }
                    }
                }
            }
        }
    }
}
