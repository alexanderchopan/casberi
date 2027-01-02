import Foundation

/// **WHAT YOUR MONEY EARNED, MONTH BY MONTH.** Each place that pays you
/// already says what it has paid so far. Kept beside when it was read, two
/// such figures are what it paid between them, and that is all this adds up:
/// interest, rewards and fees, never a price that moved.
///
/// It would rather say too little than too much. The first figure from a
/// place counts for nothing, since nothing says which month it came in; a
/// figure that fell is a new start; and a rise too large for the place's rate
/// is money you moved in, not money it made.
///
/// Pure (Foundation only): `scripts/earned-months-selftest.sh` compiles it.
enum EarnedMonths {

    /// One thing earning, as last read.
    struct Source {
        /// The position itself: its place, its account, its token.
        let id: String
        /// The place's name, as its card says it ("Tacit").
        let place: String
        /// Earned so far, in the token.
        let total: Double
        /// The token in dollars today.
        let price: Double
        /// When it was read.
        let at: Date
        /// A claim empties the figure, so what it says after one is new. Only
        /// a fall past half is one: a figure worked out again can dip a hair,
        /// and counting it whole then would count it twice.
        var claimed = false
        /// When the figure started counting, where the place says.
        var since: Date? = nil
        /// Which part of the place it is, where the place has several ("farm").
        var part: String? = nil
        /// The most it could earn in a year, in the token; nil where the
        /// place's own figure cannot mistake a deposit for interest.
        var yearly: Double? = nil
    }

    struct Mark: Codable, Equatable {
        var total: Double
        var at: Date
    }

    struct Book: Codable, Equatable {
        /// When this phone began counting.
        var start: Date
        var marks: [String: Mark] = [:]
        /// Dollars by month ("2026-12"), by place.
        var months: [String: [String: Double]] = [:]
        /// The same dollars by month and by part. Optional: a book kept before
        /// there were parts must still open.
        var parts: [String: [String: Double]]? = nil
    }

    /// The book with today's figures in it.
    static func noting(_ sources: [Source], in book: Book, calendar: Calendar = .current) -> Book {
        var out = book
        for s in sources where s.total.isFinite && s.total >= 0 && s.price > 0 {
            guard let mark = out.marks[s.id] else {
                out.marks[s.id] = Mark(total: s.total, at: s.at)
                // Begun since this phone was counting: all of it is known.
                if let since = s.since, since >= book.start, since < s.at {
                    add(s.total, of: s, from: since, to: &out, calendar)
                }
                continue
            }
            guard s.at > mark.at else { continue }
            out.marks[s.id] = Mark(total: s.total, at: s.at)
            let rise = s.total >= mark.total ? s.total - mark.total : s.claimed && s.total < mark.total / 2 ? s.total : 0
            add(rise, of: s, from: mark.at, to: &out, calendar)
        }
        return out
    }

    /// Spreads what was earned between two readings over the months they span.
    private static func add(_ rise: Double, of s: Source, from: Date, to book: inout Book, _ calendar: Calendar) {
        let span = s.at.timeIntervalSince(from)
        guard rise > 0, span > 0 else { return }
        if let yearly = s.yearly, rise > yearly * span / (365 * 86_400) { return }
        var start = from
        while start < s.at {
            let end = min(calendar.dateInterval(of: .month, for: start)?.end ?? s.at, s.at)
            guard end > start else { return }
            let usd = rise * s.price * end.timeIntervalSince(start) / span
            book.months[key(start, calendar), default: [:]][s.place, default: 0] += usd
            if let part = s.part { book.parts = adding(usd, to: part, in: key(start, calendar), of: book.parts ?? [:]) }
            start = end
        }
    }

    private static func adding(_ usd: Double, to part: String, in month: String, of parts: [String: [String: Double]]) -> [String: [String: Double]] {
        var out = parts
        out[month, default: [:]][part, default: 0] += usd
        return out
    }

    /// What each of a place's parts earned in a month. Empty unless they come
    /// to what the place did: a month begun before the parts were kept would
    /// say less than it earned.
    static func parts(_ book: Book, of place: String, month: Date, calendar: Calendar = .current) -> [String: Double] {
        let key = key(month, calendar)
        let parts = book.parts?[key] ?? [:], whole = book.months[key]?[place] ?? 0
        return abs(parts.values.reduce(0, +) - whole) < 0.005 ? parts : [:]
    }

    static func key(_ date: Date, _ calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }

    /// A month's places, most first; none under half a cent.
    static func places(_ book: Book, month: Date, calendar: Calendar = .current) -> [(name: String, usd: Double)] {
        (book.months[key(month, calendar)] ?? [:]).filter { $0.value >= 0.005 }
            .sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map { ($0.key, $0.value) }
    }

    /// The months from the first that earned to this one, oldest first, six
    /// at most.
    static func months(_ book: Book, now: Date, calendar: Calendar = .current) -> [(start: Date, usd: Double)] {
        guard let this = calendar.dateInterval(of: .month, for: now)?.start else { return [] }
        let all = (0..<6).reversed().compactMap { calendar.date(byAdding: .month, value: -$0, to: this) }
            .map { start in (start: start, usd: places(book, month: start, calendar: calendar).reduce(0) { $0 + $1.usd }) }
        return Array(all.drop { $0.usd <= 0 })
    }
}
