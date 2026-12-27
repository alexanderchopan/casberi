import Foundation

/// **WHAT YOUR PRIVATE MONEY HAS EARNED (spec 2026-12-14 item 13, owner
/// 2026-12-18).** The interest a Privacy Pools yield share has paid, said
/// beside its rate: "3.8% on Aave · earned 0.42 USDC". Interest, not profit
/// on a price: no cost basis, no P&L, no dollars.
///
/// The figure is 0xBow's, never ours: the engine hands back the SDK's
/// `earned.compute` answer per account (`earnedTotal` and its
/// `maxUnderstatement`, raw token units), and this only adds the accounts
/// up and decides whether it may be shown. 0xBow fixed the figure twice in
/// December 2026; computing it here would keep the old mistakes.
///
/// Shown only when every account's answer is "ok", the SDK's own bound
/// rounds to nothing at the shown precision (its rule: "show the figure only
/// when this rounds to zero"), and the figure itself does not round to zero.
/// Anything else is nothing: no zero, no dash, no placeholder.
///
/// Pure (Foundation only): `scripts/private-earned-selftest.sh` compiles it.
enum PrivateEarned {

    /// One account's answer for one share, as the engine sends it.
    struct Reading: Codable, Equatable, Sendable {
        let status: String
        /// `earnedTotal`, raw token units, decimal (may be slightly negative).
        var earned: String? = nil
        /// `maxUnderstatement`, raw token units, decimal.
        var bound: String? = nil
        var reason: String? = nil
    }

    /// The places a token's earned figure is shown to: two for a dollar
    /// token, four for ETH (as Tacit's "earned" rows, ≥ 0.0001).
    static func places(decimals: Int) -> Int { decimals >= 18 ? 4 : 2 }

    /// "0.42 USDC", or nil whenever the figure may not be shown.
    static func figure(_ readings: [Reading], decimals: Int, symbol: String,
                       locale: Locale = .autoupdatingCurrent) -> String? {
        guard !readings.isEmpty, (0...36).contains(decimals) else { return nil }
        var total = Decimal(0), bound = Decimal(0)
        for r in readings {
            guard r.status == "ok", let e = r.earned.flatMap({ Decimal(string: $0) }),
                  let b = r.bound.flatMap({ Decimal(string: $0) }), b >= 0 else { return nil }
            total += e
            bound += b
        }
        let places = places(decimals: decimals)
        var scale = Decimal(1)
        for _ in 0..<decimals { scale *= 10 }
        guard rounded(bound / scale, places) == 0 else { return nil }
        let shown = rounded(total / scale, places)
        guard shown > 0 else { return nil }
        let style = Decimal.FormatStyle.number.locale(locale)
        let number = places == 2 ? shown.formatted(style.precision(.fractionLength(2)))
            : shown.formatted(style.precision(.fractionLength(0...places)))
        return "\(number) \(symbol)"
    }

    /// One answer in whole tokens, for the months (`EarnedMonths`); nil
    /// unless it is sure enough to be shown.
    static func amount(_ r: Reading, decimals: Int) -> Double? {
        guard r.status == "ok", (0...36).contains(decimals), let e = r.earned.flatMap({ Decimal(string: $0) }),
              let b = r.bound.flatMap({ Decimal(string: $0) }), b >= 0 else { return nil }
        var scale = Decimal(1)
        for _ in 0..<decimals { scale *= 10 }
        guard rounded(b / scale, places(decimals: decimals)) == 0 else { return nil }
        return max(0, NSDecimalNumber(decimal: e / scale).doubleValue)
    }

    private static func rounded(_ value: Decimal, _ places: Int) -> Decimal {
        var v = value, out = Decimal()
        NSDecimalRound(&out, &v, places, .plain)
        return out
    }
}
