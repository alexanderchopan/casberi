import Foundation

/// A title's trailing money clause — "Ada Lovelace · $49.00" — split into the
/// title and the figure.
///
/// Payment, sale and payout bridges title their rows "<who or what> · <amount>",
/// so a column of rows put the dollars at a different x on every line and a
/// day's money could not be scanned. The row anatomy already rules that money trails the
/// title in `price20`; `BandRow` only did it for a directional transfer, which
/// carries its amount in its own field. This finds the same fact in the title.
///
/// Deliberately narrow, because a wrong split moves a word out of a title:
/// - the clause is the LAST `" · "` or `" — "` part, and the only thing in
///   it is a figure;
/// - a figure is exactly one currency symbol, leading or trailing, around
///   digits and separators — so "$ETH", "€100 in bitcoin" and
///   "$49.00 — evidence due Oct 2" all stay in their titles;
/// - something must stand before it, or the row would have no title.
///
/// Foundation only: `feed-grammar-selftest.sh` compiles it whole.
enum MoneyClause {
    static func split(_ title: String) -> (title: String, amount: String)? {
        // The later of the two separators titles use: " · " (Stripe, Polar,
        // Dodo) and " — " (Acorns' "Checking — $191.40"). Only the LAST part
        // is ever the clause, so "Dispute opened · $49.00 — evidence due"
        // ends in words and stays whole.
        let dot = title.range(of: " · ", options: .backwards)
        let dash = title.range(of: " — ", options: .backwards)
        let later = [dot, dash].compactMap { $0 }.max { $0.lowerBound < $1.lowerBound }
        guard let sep = later else { return nil }
        let head = title[..<sep.lowerBound].trimmingCharacters(in: .whitespaces)
        let tail = title[sep.upperBound...].trimmingCharacters(in: .whitespaces)
        guard !head.isEmpty, isFigure(tail) else { return nil }
        return (head, tail)
    }

    /// A balance in whole units: "$3,481.22" is "$3,481" (2026-12-15: a page
    /// whose total has no cents listed one that had). Only a figure ending in
    /// two decimals is touched, never Bitcoin, and never one under 1, which
    /// would read as nothing.
    static func whole(_ amount: String) -> String {
        guard isFigure(amount), !amount.contains("₿") else { return amount }
        let parts = amount.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[1].count == 2, let cents = Int(parts[1]) else { return amount }
        let head = parts[0].filter { $0.isASCII && $0.isNumber }
        guard let units = Int(head), units >= 1, let first = parts[0].firstIndex(where: { $0.isASCII && $0.isNumber })
        else { return amount }
        let rounded = String(units + (cents >= 50 ? 1 : 0))
        var grouped = ""
        for (i, digit) in rounded.reversed().enumerated() {
            if i > 0, i % 3 == 0, head.count < 4 || parts[0].contains(",") { grouped.append(",") }
            grouped.append(digit)
        }
        return String(parts[0][..<first]) + String(grouped.reversed())
    }

    private static let symbols: Set<Character> = ["$", "€", "£", "¥", "₩", "₹", "₿"]
    private static let separators: Set<Character> = [",", ".", " ", "\u{00A0}", "\u{202F}"]

    static func isFigure(_ text: String) -> Bool {
        var s = Substring(text)
        if let f = s.first, "+-−".contains(f) { s = s.dropFirst() }
        let leads = s.first.map { symbols.contains($0) } ?? false
        let trails = s.last.map { symbols.contains($0) } ?? false
        guard leads != trails else { return false }
        let body = (leads ? s.dropFirst() : s.dropLast())
            .trimmingCharacters(in: CharacterSet(charactersIn: " \u{00A0}\u{202F}"))
        guard let first = body.first, first.isASCII, first.isNumber,
              let last = body.last, last.isASCII, last.isNumber else { return false }
        return body.allSatisfy { ($0.isASCII && $0.isNumber) || separators.contains($0) }
    }
}
