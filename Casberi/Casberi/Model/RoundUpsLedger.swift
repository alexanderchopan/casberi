import Foundation

/// **ROUND-UPS, WHERE IT CAME FROM (2026-12-07, the canvas's "Round-ups
/// page (2)").** `RoundUpsPot.pot` is one number; this is what made it up:
/// each send that rounded up, its words and the change it set aside, newest
/// first, kept on this phone. A move into your private balance empties it,
/// so the list is always what the ring holds now.
///
/// Persisted through `DefaultsWrite` (prd §721: no `UserDefaults` write on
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
            Entry(at: now.addingTimeInterval(-2 * 3600), words: send("24.10", to: "ana.eth"), change: 0.90),
            Entry(at: now.addingTimeInterval(-day), words: send("41.35", to: "Dmitri"), change: 0.65),
            Entry(at: now.addingTimeInterval(-3 * day), words: send("18.25", to: "Maya"), change: 0.75),
            Entry(at: now.addingTimeInterval(-5 * day), words: send("120.10", to: "quillmark.eth"), change: 0.90),
            Entry(at: now.addingTimeInterval(-6 * day), words: send("7.40", to: "Sam"), change: 0.60),
            Entry(at: now.addingTimeInterval(-8 * day), words: send("55.60", to: "Ana"), change: 0.40),
            Entry(at: now.addingTimeInterval(-9 * day), words: send("12.20", to: "Leo"), change: 0.80),
            Entry(at: now.addingTimeInterval(-11 * day), words: send("30.35", to: "Priya"), change: 0.65),
            Entry(at: now.addingTimeInterval(-12 * day), words: send("8.45", to: "Maya"), change: 0.55),
        ]
    }

    /// A demo send in Face ID's own words (`faceIDWords`).
    private static func send(_ amount: String, to who: String) -> String {
        String(localized: "Send \(amount) \("USDC") to \(who)")
    }

    /// A send rounded up: keep what it set aside.
    static func add(words: String, change: Double, at: Date = .now) {
        guard change.isFinite, change >= 0.005 else { return }
        var next = [Entry(at: at, words: words, change: change)] + entries
        if next.count > cap { next.removeLast(next.count - cap) }
        save(next)
    }

    /// Round-ups moved into your private balance: the ring starts again.
    static func clear() { save([]) }

    private static func save(_ next: [Entry]) {
        cache = next
        if next.isEmpty {
            DefaultsWrite.remove(key)
        } else if let data = try? JSONEncoder().encode(next) {
            DefaultsWrite.set(data, forKey: key)
        }
    }
}
