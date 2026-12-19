import Foundation

/// Which numbers deserve to be news. A fixed "every 1,000" is wrong at both
/// ends — noise for pageviews, unreachable for a new product's signups — so
/// the ladder is 1-2-5 × powers of ten, scaled to whatever the metric's own
/// volume turns out to be, and it starts at 100 so a metric's first week
/// doesn't fire six alerts on the way up.
enum MilestoneLadder {

    static let floor = 100

    /// The rungs themselves, built once. Two hand-walked loops (one counting
    /// up, one counting down) each carried their own overflow guard and had to
    /// be kept in step; the table states the sequence — and its bound — once.
    private static let rungs: [Int] = {
        var values: [Int] = []
        var magnitude = floor
        while magnitude <= Int.max / 10 {
            for step in [1, 2, 5] { values.append(magnitude * step) }
            magnitude *= 10
        }
        return values
    }()

    /// The next rung strictly above `n`.
    static func next(after n: Int) -> Int { rungs.first { $0 > n } ?? n }

    /// The highest rung at or below `n` — 0 before the first one, which is
    /// what makes the ring's progress honest for a brand-new metric.
    static func reached(_ n: Int) -> Int { rungs.last { $0 <= n } ?? 0 }

    /// How far along this metric is between the rung it's passed and the one
    /// it's chasing, 0…1 — the roster ring's whole content.
    static func progress(_ n: Int) -> Double {
        let low = reached(n), high = next(after: n)
        guard high > low else { return 0 }
        return min(max(Double(n - low) / Double(high - low), 0), 1)
    }
}
