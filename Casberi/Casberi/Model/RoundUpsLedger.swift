import Foundation

/// **ROUND-UPS, WHERE IT CAME FROM (2026-12-07, the canvas's "Round-ups
/// page (2)").** Each send that rounded up, its words and the change it set
/// aside, newest first, kept on this phone. A move into your private balance
/// marks what went (`moved`) and keeps it listed: the month's count is what
/// you rounded up, as Statement's is what you spent, so neither a move nor
/// spending lowers it (owner, 2026-12-16).
///
/// Persisted through `DefaultsWrite` (no `UserDefaults` write on
/// the main thread's lock); readers read the in-memory copy.
@MainActor
enum RoundUpsLedger {
    struct Entry: Codable, Equatable, Identifiable {
        var id = UUID()
        var at: Date
        /// The send as Face ID asked it: "Send 24.10 USDC to ana.eth".
        var words: String
        /// The change it set aside, in dollars.
        var change: Double
        /// A single send's recipient and amount ("ana.eth", "24.10 USDC"),
        /// so the row names who you paid and says what under it (user,
        /// 2026-12-09); a swap's token, a Buy's shop. Nil for a batch, and
        /// entries kept before.
        var to: String? = nil
        var amount: String? = nil
        /// Its change has gone into your private balance; nil, still waiting.
        var moved: Bool? = nil

        /// The row's name: who you paid or the pair you swapped, else the
        /// sentence. An entry kept before `to` has only its sentence, so a
        /// swap's pair is read out of it: "Swap 100.465123 TAC for at
        /// lea…" ran off its row and never said what for (2026-12-16).
        var name: String { to ?? RoundUpsLedger.pair(words) ?? words }
    }

    /// "TAC → USDC" from "Swap 100.465123 TAC for at least 12 USDC" or from
    /// "Swap 5 USDC on Base for 4.9 USDG on Robinhood"; nil for any other.
    nonisolated static func pair(_ words: String) -> String? {
        guard let m = words.wholeMatch(of: #/Swap \S+ (\S+)(?: on .+)? for (?:at least )?\S+ (\S+)(?: on .+)?/#) else { return nil }
        return "\(m.1) → \(m.2)"
    }

    static let key = "roundUps.ledger.v1"
    /// Enough for a pot that fills a cent at a time; older entries drop.
    static let cap = 200

    private static var cache: [Entry]?

    static var entries: [Entry] {
        if let cache { return cache }
        let read = UserDefaults.standard.data(forKey: key)
            .flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
        cache = read
        return read
    }

    /// What the page lists: the demo's own sends on the demo, summing to its
    /// $6.20 (`RoundUpsPot.demoPot`), else what this phone kept.
    static var shown: [Entry] { YourAccountDemo.isOn ? demo() : entries }

    static func demo(now: Date = .now) -> [Entry] {
        let day: TimeInterval = 86_400
        return [
            entry(now.addingTimeInterval(-2 * 3600), send("24.10", to: "ana.eth"), 0.90),
            entry(now.addingTimeInterval(-day), send("41.35", to: "Dmitri"), 0.65),
            entry(now.addingTimeInterval(-3 * day), send("18.25", to: "Maya"), 0.75),
            entry(now.addingTimeInterval(-5 * day), send("120.10", to: "quillmark.eth"), 0.90),
            entry(now.addingTimeInterval(-6 * day), send("7.40", to: "Sam"), 0.60),
            entry(now.addingTimeInterval(-8 * day), send("55.60", to: "Ana"), 0.40),
            entry(now.addingTimeInterval(-9 * day), send("12.20", to: "Leo"), 0.80),
            entry(now.addingTimeInterval(-11 * day), send("30.35", to: "Priya"), 0.65),
            entry(now.addingTimeInterval(-12 * day), send("8.45", to: "Maya"), 0.55),
        ]
    }

    /// The change still set aside or owed, newest first.
    static var waiting: [Entry] { shown.filter { $0.moved != true } }

    /// What you rounded up this calendar month. Back to nothing on the 1st,
    /// as Statement's month is.
    static func month(now: Date = .now, calendar: Calendar = .current) -> [Entry] {
        shown.filter { calendar.isDate($0.at, equalTo: now, toGranularity: .month) }
    }

    /// A demo send in Face ID's own words (`faceIDWords`).
    private static func send(_ amount: String, to who: String) -> (words: String, to: String, amount: String) {
        (String(localized: "Send \(amount) \("USDC") to \(who)"), who, "\(amount) USDC")
    }

    private static func entry(_ at: Date, _ send: (words: String, to: String, amount: String), _ change: Double) -> Entry {
        Entry(at: at, words: send.words, change: change, to: send.to, amount: send.amount)
    }

    /// A send rounded up: keep what it set aside.
    static func add(words: String, change: Double, to: String? = nil, amount: String? = nil, at: Date = .now) {
        guard change.isFinite, change >= 0.005 else { return }
        // New change counts again: Home's "now private" has been said.
        RoundUpsPot.savedOnHome = nil
        var next = [Entry(at: at, words: words, change: change, to: to, amount: amount)] + entries
        if next.count > cap { next.removeLast(next.count - cap) }
        save(next)
    }

    /// Round-ups moved into your private balance, or was withdrawn: every send is marked but
    /// those whose change did not go with it, still `leaving` dollars.
    static func moved(leaving: Double) {
        let open = entries.filter { $0.moved != true }
        let stay = Set(open.prefix(RoundUpsPot.kept(open.map(\.change), leaving: leaving)).map(\.id))
        save(entries.map { e in
            var e = e
            if !stay.contains(e.id) { e.moved = true }
            return e
        })
    }

    private static func save(_ next: [Entry]) {
        cache = next
        if next.isEmpty {
            DefaultsWrite.remove(key)
        } else if let data = try? JSONEncoder().encode(next) {
            DefaultsWrite.set(data, forKey: key)
        }
        // Home's month and the page follow at once.
        SpendingReading.shared.rereadRoundUps()
    }
}
