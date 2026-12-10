import Foundation

/// **A PRIVATE EXIT THAT MATCHES A DEPOSIT (improve spec 2026-12-10 item
/// 13, the owner: build it).** Money that leaves a private pool in the
/// amount it came in, or soon after it came in, is easy to tie back to its
/// deposit by anyone reading the chain: the pool hides who, never how much
/// or when. So Move's private exits (Privacy Pools' send and take back,
/// Railgun's) say it in one fact, in the attention ink, and offer an amount
/// that does not match.
///
/// - **Same amount:** within `tolerance` of a deposit into that place in the
///   last `window`, in the same token. The deposit nearest in time is named.
/// - **Soon after:** any deposit in the last `soon`, when the screen does not
///   already say it (Privacy Pools' "Wait a day" does).
/// - **The suggestion:** nine tenths of the amount, then eight, rounded to
///   two significant digits, the first that matches no deposit; none when
///   neither is simple.
///
/// Nothing is refused: it is your money and your call.
/// Pure, Foundation only: `exit-match-selftest.sh`.
enum ExitMatch {
    struct Deposit: Equatable {
        /// Whole tokens.
        let amount: Decimal
        let at: Date
    }

    enum Finding: Equatable {
        case sameAmount(ago: TimeInterval, suggest: Decimal?)
        case soonAfter(ago: TimeInterval)
    }

    static let window: TimeInterval = 30 * 86_400
    static let soon: TimeInterval = 86_400
    /// Relative: 1% either way still reads as the same amount on a chain.
    static let tolerance: Decimal = 0.01

    static func matches(_ a: Decimal, _ b: Decimal) -> Bool {
        guard a > 0, b > 0 else { return false }
        let gap = a > b ? a - b : b - a
        return gap <= b * tolerance
    }

    static func finding(exit: Decimal, deposits: [Deposit], now: Date, saysSoon: Bool = true) -> Finding? {
        guard exit > 0 else { return nil }
        let recent = deposits.filter { $0.at <= now && now.timeIntervalSince($0.at) <= window }
        if let same = recent.filter({ matches(exit, $0.amount) }).max(by: { $0.at < $1.at }) {
            return .sameAmount(ago: now.timeIntervalSince(same.at), suggest: suggestion(exit, avoiding: recent.map(\.amount)))
        }
        if saysSoon, let newest = recent.filter({ now.timeIntervalSince($0.at) <= soon }).max(by: { $0.at < $1.at }) {
            return .soonAfter(ago: now.timeIntervalSince(newest.at))
        }
        return nil
    }

    /// Nine tenths, then eight, at two significant digits; the first that
    /// matches none of `avoiding`.
    static func suggestion(_ exit: Decimal, avoiding: [Decimal]) -> Decimal? {
        for part in [Decimal(string: "0.9")!, Decimal(string: "0.8")!] {
            guard let rounded = twoDigits(exit * part), rounded > 0, rounded < exit,
                  !avoiding.contains(where: { matches(rounded, $0) }) else { continue }
            return rounded
        }
        return nil
    }

    /// `value` rounded down to two significant digits.
    static func twoDigits(_ value: Decimal) -> Decimal? {
        guard value > 0 else { return nil }
        var exponent = 0
        var v = value
        while v >= 100 { v /= 10; exponent += 1 }
        while v < 10 { v *= 10; exponent -= 1 }
        var whole = Decimal(), copy = v
        NSDecimalRound(&whole, &copy, 0, .down)
        var out = whole
        if exponent > 0 { for _ in 0..<exponent { out *= 10 } }
        if exponent < 0 { for _ in 0..<(-exponent) { out /= 10 } }
        return out
    }

    /// "2 hours ago", in the reader's language.
    static func ago(_ seconds: TimeInterval, locale: Locale = .current) -> String {
        let f = RelativeDateTimeFormatter()
        f.locale = locale
        f.unitsStyle = .full
        f.dateTimeStyle = .numeric
        return f.localizedString(fromTimeInterval: -max(60, seconds))
    }

    /// The fact's words.
    static func words(_ finding: Finding, locale: Locale = .current) -> String {
        switch finding {
        case .sameAmount(let ago, _):
            String(localized: "Same amount as your deposit \(Self.ago(ago, locale: locale)): easy to match")
        case .soonAfter(let ago):
            String(localized: "Soon after your deposit \(Self.ago(ago, locale: locale)): easy to match")
        }
    }

    /// The suggestion, as a figure the amount field takes ("0.9").
    static func suggestionText(_ finding: Finding) -> String? {
        guard case .sameAmount(_, let suggest?) = finding else { return nil }
        return NSDecimalNumber(decimal: suggest).stringValue
    }
}
