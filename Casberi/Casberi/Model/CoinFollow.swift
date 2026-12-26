import Foundation

/// A COIN FOLLOWED BY ITS OWN PRICE.
///
/// Bitcoin, Ether, Solana and every coin in the index (`CompanyPacks`'
/// `.token` listings) are followed by their CoinPaprika id (`btc-bitcoin`,
/// `eth-ethereum`, `sol-solana`) and priced from CoinPaprika's ticker: the
/// coin's price, its day move and its cap. Until now a native coin was its
/// wrapped token on one DEX (WBTC on Ethereum, wSOL) and an index coin was the
/// most liquid token wearing its symbol, so the price was one pool's and the
/// cap was the wrapper's supply.
///
/// A token followed by its contract stays a token (`TokenWatch`): the contract
/// is what the person chose. Only the wrapped forms the household names were
/// pinned to, and the index's own symbol matches from before this ruling,
/// converge onto the coin (`convergence`), on every launch.
///
/// Foundation-only and pure: `scripts/markets-selftest.sh` compiles it whole.
/// The reads live in `CoinWatch`; nothing here reaches the network.
enum CoinFollow {

    /// The coin's public page: what a followed coin's row carries as its
    /// content, what its page opens, and what `route` reads back.
    static func page(_ id: String) -> String { "https://coinpaprika.com/coin/\(id)/" }

    /// The CoinPaprika id out of a coin page link, or nil.
    static func route(from content: String) -> String? {
        guard let url = URL(string: content),
              url.host()?.hasSuffix("coinpaprika.com") == true else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count >= 2, parts[0] == "coin", !parts[1].isEmpty else { return nil }
        return parts[1]
    }

    // MARK: - CoinPaprika's answers

    /// One ticker: the price, the day move as a FRACTION (`TokenPulse`'s unit),
    /// the cap and the day's volume when CoinPaprika states them. A zero cap
    /// or volume is dropped, never drawn as "$0".
    struct Ticker: Equatable {
        let price: Double
        let change24h: Double?
        let marketCap: Double?
        let volume24h: Double?
    }

    static func tickerURL(_ id: String) -> String { "https://api.coinpaprika.com/v1/tickers/\(id)" }

    /// `GET /v1/tickers/{id}`: `quotes.USD.price`, `percent_change_24h` (a
    /// percent), `market_cap`, `volume_24h`. The ticker shape is the one
    /// `CompanyQuotes` has read since the company index.
    static func ticker(from json: Any?) -> Ticker? {
        guard let root = json as? [String: Any],
              let usd = (root["quotes"] as? [String: Any])?["USD"] as? [String: Any],
              let price = number(usd["price"]), price > 0 else { return nil }
        return Ticker(price: price,
                      change24h: number(usd["percent_change_24h"]).map { $0 / 100 },
                      marketCap: number(usd["market_cap"]).flatMap { $0 > 0 ? $0 : nil },
                      volume24h: number(usd["volume_24h"]).flatMap { $0 > 0 ? $0 : nil })
    }

    /// What a chart range asks CoinPaprika's historical ticks for, by the
    /// range's stored value (`TokenRange.rawValue`), or nil when the range is
    /// not asked at all: the hour wants five-minute ticks, which the free API
    /// does not serve (UNMEASURED, from its docs), so the hour is absent for a
    /// coin rather than drawn from coarser points.
    static func history(range: String) -> (interval: String, span: TimeInterval)? {
        switch range {
        case "1D":  return ("1h", 86_400)
        case "7D":  return ("2h", 7 * 86_400)
        case "30D": return ("1d", 30 * 86_400)
        default:    return nil
        }
    }

    /// `GET /v1/tickers/{id}/historical?start=<unix>&interval=<i>` for a range,
    /// or nil when the range is not asked.
    static func historyURL(_ id: String, range: String, now: Date) -> String? {
        guard let query = history(range: range) else { return nil }
        let start = Int(now.timeIntervalSince1970 - query.span)
        return "https://api.coinpaprika.com/v1/tickers/\(id)/historical?start=\(start)&interval=\(query.interval)"
    }

    /// The historical ticks as closes, oldest first: an array of
    /// `{timestamp, price}` (UNMEASURED, from CoinPaprika's docs), sorted by
    /// its own ISO-8601 stamp rather than trusted as ordered. Anything else,
    /// an error object included, is no closes.
    static func closes(from json: Any?) -> [Double] {
        guard let rows = json as? [[String: Any]] else { return [] }
        return rows.compactMap { row -> (String, Double)? in
            guard let stamp = row["timestamp"] as? String,
                  let price = number(row["price"]), price > 0 else { return nil }
            return (stamp, price)
        }
        .sorted { $0.0 < $1.0 }
        .map(\.1)
    }

    /// A JSON number that may arrive as a number or a string.
    static func number(_ any: Any?) -> Double? {
        if let d = any as? Double { return d }
        if let i = any as? Int { return Double(i) }
        if let s = any as? String { return Double(s) }
        return nil
    }
}
