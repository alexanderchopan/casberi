import Foundation
import SwiftData

/// **MONEY THAT COMES IN WHILE RECEIVE SHOWS.** Your public account's
/// received transfers, read from the store by the notifier's own rule
/// (`MoneyArrival.pick`: no dust, nothing flagged, nothing unpriced), and the
/// payments Aztec and Tacit notice themselves. Privacy Pools' one-time
/// addresses and the one Tacit makes are not read here: each keeps what
/// reached it (`ReceiveNews`).
@MainActor
enum ReceiveArrivals {
    /// What had come in when the page opened.
    struct Mark: Equatable {
        var publicSince: Date
        var privateSince = Date()
    }

    /// Payments Aztec and Tacit noticed themselves: each knows one only as
    /// its balance rising at a reading, and says so here as it tells Activity.
    /// Railgun notices none, so its card says none.
    private static var noticed: [(place: String, figure: String, at: Date)] = []

    static func note(place: String, figure: String) {
        noticed.append((place, figure, Date()))
        if noticed.count > 8 { noticed.removeFirst() }
    }

    static func mark(_ context: ModelContext, account: String?) -> Mark {
        Mark(publicSince: account.flatMap { legs(context, account: $0).map(\.at).max() } ?? Date())
    }

    /// What came in since `mark`, and the mark moved past it. One payment is
    /// said as its token says it ("50 USDC"); several together, in dollars.
    static func take(_ context: ModelContext, account: String?, since mark: inout Mark) -> [ReceiveWords.News] {
        var found: [ReceiveWords.News] = []
        for paid in noticed where paid.at > mark.privateSince {
            found.append(.init(id: "\(paid.place):\(paid.at.timeIntervalSince1970)", place: paid.place,
                               token: MoneyArrival.symbol(ofAmount: paid.figure) ?? "", figure: paid.figure, stage: .here))
        }
        if let last = noticed.last?.at { mark.privateSince = max(mark.privateSince, last) }
        guard let account else { return found }
        let all = legs(context, account: account)
        let since = mark.publicSince
        if let arrival = MoneyArrival.pick(all.map(\.leg), since: since, earlier: 1) {
            mark.publicSince = arrival.newest
            let fresh = all.filter { MoneyArrival.pick([$0.leg], since: since, earlier: 1) != nil }
            let one = fresh.count == 1 ? fresh[0].amount : nil
            found.append(.init(id: "public:\(arrival.newest.timeIntervalSince1970)", place: "public",
                               token: Set(fresh.compactMap(\.leg.symbol)).count == 1 ? arrival.symbol : "",
                               figure: one ?? String(MoneyArrival.plus(arrival.usd).dropFirst()), stage: .here))
        }
        return found
    }

    /// Received transfers to your public account, the last day's.
    private static func legs(_ context: ModelContext, account: String) -> [(at: Date, amount: String?, leg: MoneyArrival.Leg)] {
        let received = "received"
        let since = Date().addingTimeInterval(-86_400)
        var d = FetchDescriptor<Thing>(predicate: #Predicate<Thing> { $0.transferDirection == received && $0.capturedAt > since },
                                       sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        d.fetchLimit = 50
        let mine = account.lowercased()
        return ((try? context.fetch(d)) ?? [])
            .filter { $0.isLive && $0.walletAddress?.lowercased() == mine }
            .map { t in
                (t.capturedAt, t.transferAmount,
                 MoneyArrival.Leg(at: t.capturedAt, usd: t.transferUSD,
                                  symbol: MoneyArrival.symbol(ofAmount: t.transferAmount), flagged: t.isFlagged,
                                  from: t.transferCounterparty, network: nil))
            }
    }
}
