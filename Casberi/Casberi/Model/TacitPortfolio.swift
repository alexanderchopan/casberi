import Foundation

/// **WHAT TACIT'S BUBBLE ON HOME SAYS.** It is the door to the Tacit
/// portfolio, so it always has something to say: what you earned since you
/// last opened the page, a farm you are in that stops paying, or the page's
/// own name. Opening the page is looking, so the news is said once.
///
/// It names a token and never dollars: a price that moved would read as money
/// earned.
///
/// Pure (Foundation only): `scripts/tacit-portfolio-selftest.sh` compiles it.
enum TacitPortfolio {
    /// A farm you are in, as its rewards end.
    struct Ending: Equatable {
        let pair: String
        /// "Jan 24", as the phone writes a day.
        let day: String
        let ended: Bool
        var key: String { "\(pair)|\(day)|\(ended)" }
    }

    /// What stands now: earned so far by place and token
    /// ("farm|TAC"), and the farms ending.
    struct Now: Equatable {
        let account: String
        var earned: [String: Double] = [:]
        var endings: [Ending] = []
    }

    /// What stood when the page was last open.
    struct Seen: Codable, Equatable {
        var account = ""
        var earned: [String: Double] = [:]
        var endings: [String] = []
    }

    enum News: Equatable {
        case none
        case earned(amount: Double, symbol: String)
        case ending(Ending)
    }

    /// Under a cent is not news.
    static let floor = 0.01

    /// "TAC" of "farm|TAC".
    static func token(_ key: String) -> String { key.split(separator: "|").last.map(String.init) ?? key }

    /// A farm that ends comes first: it has a day. Then the token that earned
    /// most since, by what it is worth; one with no price says nothing.
    static func news(_ now: Now, seen: Seen, prices: [String: Double]) -> News {
        let seen = seen.account == now.account ? seen : Seen()
        if let ending = now.endings.first(where: { !seen.endings.contains($0.key) }) { return .ending(ending) }
        var risen: [String: Double] = [:]
        for (key, total) in now.earned { risen[token(key), default: 0] += max(0, total - (seen.earned[key] ?? 0)) }
        let rises = risen.compactMap { symbol, rise -> (symbol: String, amount: Double, usd: Double)? in
            guard rise > 0, let price = prices[symbol], rise * price >= floor else { return nil }
            return (symbol, rise, rise * price)
        }
        guard let most = rises.max(by: { ($0.usd, $1.symbol) < ($1.usd, $0.symbol) }) else { return .none }
        return .earned(amount: most.amount, symbol: most.symbol)
    }

    /// The page was open on this.
    static func looked(_ now: Now) -> Seen {
        Seen(account: now.account, earned: now.earned, endings: now.endings.map(\.key))
    }

    /// A claim empties a farm's figure, so what it says after one is new: the
    /// mark falls with it, or nothing would be news until it was passed again.
    static func settled(_ seen: Seen, now: Now) -> Seen {
        guard seen.account == now.account else { return seen }
        var out = seen
        for (symbol, total) in seen.earned {
            if let now = now.earned[symbol], now < total { out.earned[symbol] = now }
        }
        return out
    }
}
