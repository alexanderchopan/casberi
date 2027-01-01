import SwiftUI

/// **A PAGE'S VERBS ARE KEYS IN THE PAGE.** What you can do with the thing a
/// page is about stands under its head as bars of equal keys on the page's
/// own edges, as Home's keys stand under the balance. Hugging their words at
/// the foot, four of them wrapped into ragged lines of four widths that
/// floated over the rows and covered what was there. Every page you go to
/// for a thing you keep draws this: a token, a contact, an account you link,
/// a wallet you follow, an address, Round-ups. A sheet that reports one
/// event (a transaction, a reading, an ask) is still answered with replies
/// (`DSReplyActs`): those are answers, said once.
///
/// **ONE KEY ALONE IS NOT A BAR.** A bar is equal keys side by side; one key
/// stretched to the page's edges was a slab, while every other lone button
/// (an ask's answer, a sheet's one reply) hugs its word on your side. So one
/// key alone is drawn as that reply is.
struct DSVerbKeys: View {
    struct Key: Identifiable {
        let id: String
        let word: String
        /// Home's glyph for the same verb; nil for a key that is words alone.
        var glyph: String? = nil
        /// Nothing to do yet: grey, and it does not answer.
        var waits = false
        let act: () -> Void
    }

    let keys: [Key]
    /// The most keys one bar holds. Four, so a page's keys stand on one
    /// bar: split two and two, four keys read as a grid, which no page here
    /// draws.
    var across = 4

    /// One bar up to `across`; past that, a full bar and then the rest.
    static func bars(_ count: Int, across: Int) -> [Range<Int>] {
        guard count > 0, across > 0 else { return [] }
        return stride(from: 0, to: count, by: across).map { $0..<min($0 + across, count) }
    }

    var body: some View {
        if keys.count == 1, let only = keys.first {
            DSReplyActs(acts: [.init(only.word, id: only.id, waits: only.waits, act: only.act)], largest: 1)
        } else {
            bars
        }
    }

    private var bars: some View {
        VStack(spacing: DS.Space.s2) {
            ForEach(Self.bars(keys.count, across: across), id: \.lowerBound) { bar in
                let row = Array(keys[bar])
                // A bar wears glyphs only where every key has one, so its
                // keys always match.
                let glyphs = row.allSatisfy { $0.glyph != nil }
                HStack(spacing: MoveBarKey.seam) {
                    ForEach(row) { key in
                        MoveBarKey(word: key.word, glyph: glyphs ? key.glyph : nil, waits: key.waits,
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
