import Foundation

/// **WHAT A ROW ON ACTIVITY ADDS TO ITS DAY AND ITS WINDOW (prd §2039).**
/// Activity's box says the window's money out and in, and every day's header
/// its net; both sum the same entries, so the box, the days and the rows can
/// never disagree.
///
/// A row counts as money only when it went out of you or came in to you, in
/// dollars: a move between your own places (a paired leg, a swap, into or
/// out of a private place) stayed yours and adds nothing, and a token with
/// no price is left out rather than guessed. Every row still counts as a
/// transaction.
///
/// Foundation-only and pure: `CasberiTests/WalletActivityMoneyTests`.
enum WalletActivityMoney {

    struct Entry: Equatable {
        let at: Date
        /// The row's dollars, unsigned; nil when it has no price.
        let usd: Double?
        /// nil: not a transfer (a Safe row, a registration).
        let received: Bool?
        /// The money stayed yours: a paired leg, a swap, a private place.
        let stayed: Bool
    }

    /// The signed dollars an entry adds: + in, − out, nil when it adds none.
    static func signed(_ e: Entry) -> Double? {
        guard !e.stayed, let received = e.received, let usd = e.usd,
              usd.isFinite, usd > 0 else { return nil }
        return received ? usd : -usd
    }

    struct Flow: Equatable {
        var inUSD: Double = 0
        var outUSD: Double = 0
        /// How many entries carried dollars.
        var priced = 0
        /// How many went out of you or came in with no price: left out of
        /// the dollars, and said so (the 2026-12-08 walk: a day's total
        /// left them out silently).
        var unpriced = 0
        var net: Double { inUSD - outUSD }
    }

    static func flow(_ entries: [Entry]) -> Flow {
        var flow = Flow()
        for e in entries {
            guard let s = signed(e) else {
                if !e.stayed, e.received != nil { flow.unpriced += 1 }
                continue
            }
            flow.priced += 1
            if s > 0 { flow.inUSD += s } else { flow.outUSD -= s }
        }
        return flow
    }

    /// Under this many money rows a month sizes nothing: two rows are each
    /// "half the month" and neither is news.
    static let sizedFrom = 5

    /// **SIZE IS THE AMOUNT (user, 2026-12-07).** Each money row's share of
    /// its calendar month's money, in and out together; what stayed yours and
    /// what has no price earn none.
    static func monthShares<Key: Hashable>(_ entries: [Key: Entry],
                                           calendar: Calendar = .current) -> [Key: Double] {
        var months: [DateComponents: [(Key, Double)]] = [:]
        for (key, entry) in entries {
            guard let money = signed(entry) else { continue }
            months[calendar.dateComponents([.year, .month], from: entry.at), default: []]
                .append((key, abs(money)))
        }
        // The oldest month held is likely held in part (the stream loads
        // back from today), and a part's shares read too large: it sizes
        // nothing while a later month stands beside it.
        let oldest = months.count > 1
            ? months.keys.min { ($0.year ?? 0, $0.month ?? 0) < ($1.year ?? 0, $1.month ?? 0) } : nil
        var shares: [Key: Double] = [:]
        for (month, rows) in months where rows.count >= sizedFrom && month != oldest {
            let total = rows.reduce(0) { $0 + $1.1 }
            guard total > 0 else { continue }
            for (key, usd) in rows { shares[key] = usd / total }
        }
        return shares
    }

    /// A day's net, for its header: nil when nothing in it was money, or
    /// when what went out and what came in cancel to under a cent (§83: a
    /// figure that reads as nothing has no sign).
    static func dayNet(_ entries: [Entry]) -> Double? {
        let flow = flow(entries)
        guard flow.priced > 0, abs(flow.net) >= 0.005 else { return nil }
        return flow.net
    }

    /// How many of a day's rows were money with no price, for its header.
    static func dayUnpriced(_ entries: [Entry]) -> Int { flow(entries).unpriced }
}
