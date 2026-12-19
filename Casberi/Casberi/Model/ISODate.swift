import Foundation

/// A tolerant ISO-8601 parse, for APIs that write microseconds (6 fractional
/// digits) or a numeric "+00:00" offset — Safe's transaction service does.
/// `ISO8601DateFormatter` accepts exactly 3 fractional digits or none, so on a
/// miss the whole fractional component is stripped and the parse retried (a
/// wrong date would otherwise fall back to `.now`).
enum ISODate {
    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func parse(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        if let d = iso.date(from: s) { return d }
        if let d = isoPlain.date(from: s) { return d }
        let stripped = s.replacingOccurrences(
            of: #"\.\d+"#, with: "", options: .regularExpression)
        return stripped == s ? nil : isoPlain.date(from: stripped)
    }
}
