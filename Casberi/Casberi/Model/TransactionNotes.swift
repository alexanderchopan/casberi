import Foundation

/// A private note on a transaction (2026-12-23): the one line a person
/// writes on a payment so it still means something in six months, "the
/// plumber", "Sam's half of the flat".
///
/// One note per transaction, keyed by the record's `sourceRef` (its chain
/// and hash, or a bank row's id), which a re-read of the same transaction
/// keeps. Stored as `AccountNotes` stores an app's: the app-group
/// `UserDefaults` and nowhere else. It never rides CloudKit and never
/// touches the chain: it is not a memo, and nothing on Send writes one.
/// Empty text removes the entry.
///
/// Foundation-only, so `scripts/transaction-notes-selftest.sh` compiles it
/// whole and unmodified.
enum TransactionNotes {
    static let key = "transaction.notes.v1"

    /// A note is one thought (the owner, 2026-12-23: "one note per thing"),
    /// not a page; the page is a note in Notes.
    static let limit = 280

    /// Made once: one instance for the life of the process, as
    /// `SharedStore.groupDefaults` is.
    static let defaults: UserDefaults =
        UserDefaults(suiteName: "group.com.casberi.app") ?? .standard

    static func note(for ref: String, defaults: UserDefaults? = nil) -> String? {
        guard let text = load(defaults ?? Self.defaults)[ref], !text.isEmpty else { return nil }
        return text
    }

    static func set(_ text: String, for ref: String, defaults: UserDefaults? = nil) {
        guard !ref.isEmpty else { return }
        let suite = defaults ?? Self.defaults
        var book = load(suite)
        let clean = tidy(text)
        if clean.isEmpty { book.removeValue(forKey: ref) } else { book[ref] = clean }
        if book.isEmpty { suite.removeObject(forKey: key) } else { suite.set(book, forKey: key) }
    }

    /// Every transaction that carries a note, for Notes' list and search.
    static func all(defaults: UserDefaults? = nil) -> [String: String] {
        load(defaults ?? Self.defaults)
    }

    /// One line, trimmed, within `limit`: a pasted paragraph keeps its words
    /// and loses its breaks.
    static func tidy(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return String(line.prefix(limit)).trimmingCharacters(in: .whitespaces)
    }

    private static func load(_ suite: UserDefaults) -> [String: String] {
        suite.dictionary(forKey: key) as? [String: String] ?? [:]
    }
}
