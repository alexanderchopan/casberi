import Foundation

/// **HOLDINGS IS ONE LIST (prd §2046, user, 2026-12-03: "i really like the one
/// list"; "if you click private you should see by place and same w/
/// public").** All is every token once; Private and Public are their places,
/// each with its tokens. The page opens on All.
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
        /// Private or Public (prd §2048): "1.5% on Aave", "Earned 2.1", a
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
        /// row opens under its place (prd §2048). Set by who lists them.
        var key = ""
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

    /// **SIZE IS WORTH (prd §2055, user, 2026-12-04: "the size is worth is
    /// interesting", then "Build both").** A row's type is as big as its
    /// share of the view it stands in: half or more is the one big row, a
    /// tenth the next rung, a twentieth the one under it, the rest the
    /// list's own size. A token on All, a place on Private or Public.
    enum Rung: Int, Comparable {
        case plain, medium, large, hero
        static func < (a: Rung, b: Rung) -> Bool { a.rawValue < b.rawValue }
    }

    /// The rung `worth` earns of `total`. Nothing counted earns none.
    static func rung(worth: Double, of total: Double) -> Rung {
        guard total > 0 else { return .plain }
        let share = worth / total
        return share >= 0.5 ? .hero : share >= 0.1 ? .large : share >= 0.05 ? .medium : .plain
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
}
