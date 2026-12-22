import Foundation

/// **"NOT NOW" (owner, 2026-12-21: "in the reply the user needs to be able to
/// dismiss too. in case they don't wanna do it").** What you put off on Home.
/// A small ask stays away until it says something new. Your account's own two
/// (setup, backup) come back after a week, or once money arrives, because
/// until then losing this phone loses the money. On this phone only.
///
/// Foundation only: `scripts/home-ask-later-selftest.sh` runs it.
enum HomeAskLaterRule {
    static let week: TimeInterval = 7 * 86_400

    struct Kept: Codable, Equatable {
        let at: Date
        /// What it said when you put it off.
        let words: String
    }

    /// Whether an ask you put off still stays away.
    static func hides(_ kept: Kept?, words: String, returns: Bool, arrived: Date?, now: Date) -> Bool {
        guard let kept, kept.words == words else { return false }
        guard returns else { return true }
        // A clock set back never hides it for longer than the week.
        guard abs(now.timeIntervalSince(kept.at)) < week else { return false }
        return arrived.map { $0 <= kept.at } ?? true
    }

    /// The newest `most`, so a long life never grows the record.
    static func trimmed(_ kept: [String: Kept], most: Int = 100) -> [String: Kept] {
        guard kept.count > most else { return kept }
        return Dictionary(uniqueKeysWithValues: kept.sorted { $0.value.at > $1.value.at }.prefix(most).map { ($0.key, $0.value) })
    }
}
