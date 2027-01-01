import Foundation

/// **WHAT YOU HOLD, THREE WAYS (2026-12-16, over the earlier page).** All is
/// every token once, after what your apps hold; Private and Public are their
/// places. Home's card opens on All.
enum HoldingsLens: String, CaseIterable, Identifiable {
    case all, privately = "private", publicly = "public"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: String(localized: "All")
        case .privately: String(localized: "Private")
        case .publicly: String(localized: "Public")
        }
    }
}

/// The pure half of Holdings' list: what folds, and how a token's rows
/// across places become one asset. Foundation only
/// (`scripts/holdings-assets-selftest.sh` compiles it whole).
enum HoldingsAssets {
    /// One holding of one token in one place.
    struct Entry: Equatable, Identifiable {
        let symbol: String
        /// Where it sits: a network ("Base"), a private place ("Tacit"), a
        /// venue ("Aave"), an account's name.
        let place: String
        /// One short grey fact after the place, the words its row says under
        /// Private or Public: "1.5% on Aave", "Earned 2.1", a
        /// state. Nil where the place says it all.
        var fact: String? = nil
        var amount: Double? = nil
        let usd: Double
        /// False for money the total does not count (being checked, not
        /// approved, public on Aztec): shown grey, never summed.
        var counted = true
        /// The fact is a warning or waits on you: said in amber, and by the
        /// closed row above it, so All hides nothing the places say.
        var warns = false
        /// Held in a private place, not on a network: the token page names
        /// the two apart (Networks, Private).
        var privately = false
        /// Which row it is among all that were listed, so All opens what the
        /// row opens under its place. Set by who lists them.
        var key = ""
        /// The place's own id, whose mark it wears ("base-mainnet").
        var placeID = ""
        var id: String { [symbol, place, fact ?? ""].joined(separator: "|") }
    }

    /// One token across every place it sits in.
    struct Asset: Equatable, Identifiable {
        let symbol: String
        /// What the total counts of it.
        let usd: Double
        /// By worth, biggest first; uncounted last.
        let entries: [Entry]
        var id: String { symbol.uppercased() }
        /// What it is sorted and folded by: what counts, else what is waiting
        /// to, so money being checked is never hidden among small change.
        var worth: Double { usd > 0 ? usd : entries.reduce(0) { $0 + $1.usd } }
        /// The first warning among its places, in place of where it is.
        var alert: String? { entries.first { $0.warns && $0.fact != nil }?.fact }
        /// How many you hold, only when every entry says: the row's figure
        /// where nothing is priced.
        var amount: Double? {
            let amounts = entries.compactMap(\.amount)
            return !entries.isEmpty && amounts.count == entries.count ? amounts.reduce(0, +) : nil
        }
        /// Where it is, most first: "Tacit, Privacy Pools +3".
        var places: String {
            var order: [String] = []
            var by: [String: Double] = [:]
            // What counts says where it is; only with none of it, the rest.
            let counted = entries.filter(\.counted)
            for e in counted.isEmpty ? entries : counted {
                if by[e.place] == nil { order.append(e.place) }
                by[e.place, default: 0] += e.usd
            }
            let sorted = order.enumerated().sorted { a, b in
                let x = by[a.element] ?? 0, y = by[b.element] ?? 0
                return x == y ? a.offset < b.offset : x > y
            }.map(\.element)
            let named = sorted.prefix(HoldingsAssets.placesNamed).joined(separator: ", ")
            let rest = sorted.count - HoldingsAssets.placesNamed
            return rest > 0 ? "\(named) +\(rest)" : named
        }
    }

    /// **WHAT A PRIVATE PLACE COUNTS, AND WHAT IT CAN'T.** One token with no
    /// price took its whole place out of the balance while the cards still
    /// counted that place's other tokens, so they came to more than the
    /// balance over them. The priced tokens count, and the rest are named.
    /// `usd` is nil where nothing priced is held beside an unpriced token.
    static func counted(_ held: [(symbol: String, usd: Double?)]) -> (usd: Double?, unpriced: [String]) {
        let usd = held.compactMap(\.usd).reduce(0, +)
        var unpriced: [String] = []
        for h in held where h.usd == nil && !unpriced.contains(h.symbol) { unpriced.append(h.symbol) }
        return (unpriced.isEmpty || usd >= 0.01 ? usd : nil, unpriced)
    }

    /// How many places a row names before "+N".
    static let placesNamed = 2

    /// Under this many dollars a row is small and folds.
    static let smallUnder = 10.0

    /// Entries folded to assets, biggest first. Symbols match without case
    /// ("usdc" and "USDC" are one); the first spelling seen is drawn.
    static func fold(_ entries: [Entry]) -> [Asset] {
        var order: [String] = []
        var by: [String: [Entry]] = [:]
        for e in entries {
            let key = e.symbol.uppercased()
            if by[key] == nil { order.append(key) }
            by[key, default: []].append(e)
        }
        return order.compactMap { key -> Asset? in
            guard let all = by[key], let first = all.first else { return nil }
            let counted = all.filter(\.counted)
            let sorted = all.sorted { a, b in
                a.counted != b.counted ? a.counted : a.usd > b.usd
            }
            return Asset(symbol: first.symbol,
                         usd: counted.reduce(0) { $0 + $1.usd },
                         entries: sorted)
        }
        .sorted { $0.worth > $1.worth }
    }

    /// Where a list sorted by worth folds: the index of its first small row,
    /// or nil when nothing folds. A fold hides at least two rows and leaves
    /// at least one standing, so it never hides a whole place and never
    /// swaps one row for one row.
    static func foldIndex(_ usds: [Double]) -> Int? {
        guard let at = usds.firstIndex(where: { $0 < smallUnder }) else { return nil }
        guard at >= 1, usds.count - at >= 2 else { return nil }
        return at
    }

    /// **HOME'S CARD, SHUT (2026-12-16).** Four rows (2026-12-19): Linked, your biggest
    /// tokens, then "7 more"; a fourth token where nothing is linked. A list
    /// that fits draws whole, and "More" stands only for what waits behind
    /// it (`extras`). `lines` is how many rows that comes to.
    static func shut(_ count: Int, linked: Bool, extras: Bool) -> (shown: Int, lines: Int) {
        let room = shutRows - (linked ? 1 : 0)
        let door = extras || count > room
        let shown = min(count, door ? room - 1 : room)
        return (shown, shown + (door ? 1 : 0) + (linked ? 1 : 0))
    }
    static let shutRows = 4

    /// **NEVER FEWER THAN THREE CARDS.** The empty ones behind what you hold:
    /// the tokens most arrive as, less the ones you have.
    static func empties(_ held: [String]) -> [String] {
        let have = Set(held.map { $0.uppercased() })
        return Array(["ETH", "USDC", "USDT"].filter { !have.contains($0) }.prefix(max(0, 3 - held.count)))
    }

    /// A place's height in a view of `count`: the card keeps one height, so a
    /// shorter list takes the room in its own rows, up to a limit.
    static func placePitch(_ count: Int, lines: Int, line: Double, tallest: Double) -> Double {
        guard count > 0 else { return line }
        return min(tallest, max(line, line * Double(lines) / Double(count)))
    }
}
