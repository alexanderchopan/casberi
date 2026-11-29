import Foundation

/// **HOLDINGS, TWO WAYS (prd §2015, user, 2026-11-28: "oh my god yes! places
/// vs assets").** Places is where the money is (Accounts, Public by network,
/// Private by place, prd §1718, §1973); Assets is what it is: one row per
/// token across every place. The page opens on Places.
enum HoldingsLens: String, CaseIterable, Identifiable {
    case places, assets
    var id: String { rawValue }
    var label: String {
        switch self {
        case .places: String(localized: "Places")
        case .assets: String(localized: "Assets")
        }
    }
    static let defaultsKey = "holdings.lens.v1"
}

/// The pure half of Holdings' two lenses: what folds, what repeats, and how
/// a token's rows across places become one asset. Foundation only
/// (`scripts/holdings-assets-selftest.sh` compiles it whole).
enum HoldingsAssets {
    /// One holding of one token in one place.
    struct Entry: Equatable, Identifiable {
        let symbol: String
        /// Where it sits: a network ("Base"), a private place ("Tacit"), a
        /// venue ("Aave"), an account's name.
        let place: String
        /// One grey word after the place: "Private", the network, a state.
        var fact: String? = nil
        var amount: Double? = nil
        let usd: Double
        /// False for money the total does not count (being checked, not
        /// approved, public on Aztec): shown grey, never summed.
        var counted = true
        var id: String { [symbol, place, fact ?? ""].joined(separator: "|") }
    }

    /// One token across every place it sits in.
    struct Asset: Equatable, Identifiable {
        let symbol: String
        /// What the total counts of it.
        let usd: Double
        /// How many you hold, only when every counted entry says.
        let amount: Double?
        /// By worth, biggest first; uncounted last.
        let entries: [Entry]
        var id: String { symbol.uppercased() }
    }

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
            let amounts = counted.compactMap(\.amount)
            let sorted = all.sorted { a, b in
                a.counted != b.counted ? a.counted : a.usd > b.usd
            }
            return Asset(symbol: first.symbol,
                         usd: counted.reduce(0) { $0 + $1.usd },
                         amount: !counted.isEmpty && amounts.count == counted.count ? amounts.reduce(0, +) : nil,
                         entries: sorted)
        }
        .sorted { $0.usd > $1.usd }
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

    /// The amount says what the dollars already say ("USDC 248" beside
    /// "$248"): within half a percent. Such a row drops the amount.
    static func repeatsDollars(amount: Double, usd: Double) -> Bool {
        guard usd > 0, amount > 0 else { return false }
        return abs(amount - usd) / usd < 0.005
    }

    /// The band's segment widths: each its share of `width` less the gaps,
    /// none thinner than `floor`, summing to what the gaps leave.
    static func bandWidths(_ usds: [Double], width: Double, gap: Double = 4, floor: Double = 14) -> [Double] {
        let n = usds.count
        guard n > 0 else { return [] }
        let room = max(0, width - gap * Double(n - 1))
        let total = usds.reduce(0) { $0 + max(0, $1) }
        guard total > 0, room > floor * Double(n) else { return Array(repeating: room / Double(n), count: n) }
        // Floors first, then what is left by share among those above it.
        var widths = usds.map { max(0, $0) / total * room }
        for _ in 0..<n {
            let low = widths.indices.filter { widths[$0] < floor }
            guard !low.isEmpty else { break }
            let high = widths.indices.filter { widths[$0] > floor }
            let need = low.reduce(0) { $0 + (floor - widths[$1]) }
            let spare = high.reduce(0) { $0 + (widths[$1] - floor) }
            guard spare > 0 else { break }
            for i in low { widths[i] = floor }
            for i in high { widths[i] -= need * (widths[i] - floor) / spare }
        }
        return widths
    }

    /// What a band tap does to the shut sections: a tap on the one section
    /// standing alone opens them all; any other leaves it alone.
    static func solo(_ id: String, of sections: [String], shut: Set<String>) -> Set<String> {
        let open = sections.filter { !shut.contains($0) }
        if open == [id] { return [] }
        return Set(sections.filter { $0 != id })
    }
}
