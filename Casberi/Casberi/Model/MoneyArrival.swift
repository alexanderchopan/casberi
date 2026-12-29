import Foundation
import SwiftData

/// **MONEY ARRIVING IS SEEN ON HOME (2026-12-06, user, of the mock: "build
/// them").** When money lands in one of your accounts, the next time Home is
/// in front it lands on its card: the card it was paid to gives under it and
/// comes back, that card's figure and the balance roll only the digits that
/// changed, and what arrived stands over the balance in green for two
/// seconds (`HomeLanding`, `HomeArrivalBalance`). Where its card does not
/// stand on the view showing, the balance rolls alone. It plays once per
/// arrival; several arrivals while you were away play as one. The first
/// money an account ever gets says so, once, on a line that stays.
///
/// **WHAT COUNTS.** The notifier's own rule for money in (`NotifySweep`):
/// `transferDirection == "received"`, never flagged, priced at or over the
/// wallet's dust line. Dust is something strangers do to your wallet; it
/// does not get a show. Unpriced money does not play either: the figure it
/// would say is the one thing this needs.
struct MoneyArrival: Codable, Equatable {
    /// The newest arrival's token, its mark.
    let symbol: String
    /// What arrived, summed, in dollars at the time it moved.
    let usd: Double
    /// The newest arrival's time, which becomes the last one seen.
    let newest: Date
    /// No money had arrived before these: the first, played once.
    let first: Bool
    /// The newest arrival's sender, for the first money's line.
    let from: String?
    let network: String?

    /// One received transfer, as the pure rule reads it.
    struct Leg: Equatable {
        let at: Date
        let usd: Double?
        let symbol: String?
        let flagged: Bool
        let from: String?
        let network: String?
    }

    /// The arrivals after `since`, as one. `earlier` counts received money
    /// at or before `since`, so a first arrival is one with none before it.
    static func pick(_ legs: [Leg], since: Date, earlier: Int) -> MoneyArrival? {
        let fresh = legs.filter { leg in
            guard after(leg.at, since), !leg.flagged, let usd = leg.usd, usd >= floor else { return false }
            return leg.symbol?.isEmpty == false
        }.sorted { $0.at > $1.at }
        guard let newest = fresh.first, let symbol = newest.symbol else { return nil }
        let usd = fresh.reduce(0) { $0 + ($1.usd ?? 0) }
        return MoneyArrival(symbol: symbol, usd: usd, newest: newest.at, first: earlier == 0,
                            from: newest.from, network: newest.network)
    }

    /// Later than `since` by more than a millisecond. `seen` is stored as
    /// seconds since 1970, and that round trip can land a hair BEFORE the
    /// arrival it marked, so a plain `>` replayed it on every launch.
    static func after(_ at: Date, _ since: Date) -> Bool {
        at.timeIntervalSince(since) > 0.001
    }

    /// The wallet's dust line (`WalletIngest.holdingFloor`), spelled here so
    /// the harness compiles this file alone.
    static let floor: Double = 1.99

    /// "120 USDC" → "USDC": the token is the amount's last word.
    static func symbol(ofAmount amount: String?) -> String? {
        guard let last = amount?.split(separator: " ").last else { return nil }
        let word = String(last)
        return word.contains(where: \.isLetter) ? word : nil
    }

    /// "+$120", whole dollars as the balance draws them; "+$1.50" under ten.
    static func plus(_ usd: Double) -> String {
        let shown = usd < 10 ? String(format: "%.2f", usd) : Int(usd.rounded()).formatted()
        return "+$" + shown
    }
}

/// The half that reads the store and remembers what played.
@MainActor
enum MoneyArrivalSource {
    private static let seenKey = "moneyArrival.seen"

    /// The newest arrival already played. Unset on a first launch, where it
    /// is set to now and nothing plays: an install never replays history.
    static var seen: Date? {
        get {
            if let cached { return cached }
            guard let data = UserDefaults.standard.data(forKey: seenKey),
                  let t = try? JSONDecoder().decode(Double.self, from: data) else { return nil }
            cached = Date(timeIntervalSince1970: t)
            return cached
        }
        set {
            cached = newValue
            if let newValue, let data = try? JSONEncoder().encode(newValue.timeIntervalSince1970) {
                DefaultsWrite.set(data, forKey: seenKey)
            } else {
                DefaultsWrite.remove(seenKey)
            }
        }
    }
    private static var cached: Date?

    /// Taken and not yet shown to the end: Home's balance plays it.
    static var queued: MoneyArrival?

    /// Takes what arrived into `queued`, unless one already waits there.
    static func queueIfNeeded(_ context: ModelContext) {
        if queued == nil { queued = take(context) }
    }

    /// What arrived since the last one played, or nil. Marks it seen: the
    /// caller plays what this returns, once.
    static func take(_ context: ModelContext, now: Date = Date()) -> MoneyArrival? {
        #if DEBUG
        if let sample = sample() { return sample }
        #endif
        guard let since = seen else {
            seen = now
            return nil
        }
        let received = "received"
        let d = FetchDescriptor<Thing>(predicate: #Predicate<Thing> { $0.transferDirection == received },
                                       sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        // A wallet you follow is not your money: its transfer never prints on
        // your balance, and Home never asks to make private what you cannot move.
        let followed = FollowedNews.followed
        let things = ((try? context.fetch(d)) ?? [])
            .filter { $0.isLive && !FollowedNews.isFollowedRow($0, followed: followed) }
        let legs = things.map { t in
            MoneyArrival.Leg(at: t.capturedAt, usd: t.transferUSD,
                             symbol: MoneyArrival.symbol(ofAmount: t.transferAmount), flagged: t.isFlagged,
                             from: t.transferCounterparty,
                             network: WalletIngest.chainName(forContent: t.content))
        }
        let earlier = legs.filter { !MoneyArrival.after($0.at, since) }.count
        guard let arrival = MoneyArrival.pick(legs, since: since, earlier: earlier) else { return nil }
        seen = arrival.newest
        return arrival
    }

    #if DEBUG
    /// `-arrivalSample "<usd>:<SYMBOL>[:first][:ethereum]"`: play an arrival on the next
    /// Home, once per launch, whatever the store holds (NSLogs `arrival:`).
    private static var sampled = false
    private static func sample() -> MoneyArrival? {
        guard !sampled, let raw = UserDefaults.standard.string(forKey: "arrivalSample"), !raw.isEmpty else { return nil }
        sampled = true
        let parts = raw.split(separator: ":").map(String.init)
        guard parts.count >= 2, let usd = Double(parts[0]) else { return nil }
        NSLog("[Casberi] arrival: sample %@", raw)
        return MoneyArrival(symbol: parts[1], usd: usd, newest: Date(), first: parts.contains("first"),
                            from: "ana.eth", network: parts.contains("ethereum") ? "Ethereum" : "Base")
    }
    #endif
}
