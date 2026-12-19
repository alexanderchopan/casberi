import Foundation

/// **A SOURCE'S ROW LOOKS LIKE ITS APP (prd §1645).** The Feed's one-line
/// row keeps the one signature you would know a source by, drawn in Casberi's
/// own type and inks, never the app's chrome or its brand colour:
///
///   • a row that says how it went wears it in the status inks (`WorkStage`)
///   • an App Store review is its stars
///   • an ENS name's days left are the figure at the edge (prd §1648)
///
/// **A look draws only a fact the bridge stored.** Where the fact is missing
/// the row stays `.plain` (§83).
///
/// THE ONE TABLE. Every look is decided here and nowhere else, as
/// `SocialRoom.rowKind` decides a social row: a new app is a case in this
/// function, never a new row design. Foundation-only, so
/// `scripts/feed-look-selftest.sh` compiles it as shipped.
enum FeedLook: Equatable {
    case plain
    /// A row's verdict (`WorkStage.outcome`), at the row's edge.
    case status(title: String, Status)
    /// An App Store review: its title, who wrote it, its stars out of five.
    case review(title: String, by: String?, stars: Int)
    /// One figure at the row's edge: days.
    case figure(title: String, figure: String, style: FigureStyle)

    /// How a `.figure` is set: quiet, or amber for a countdown you need to
    /// act on.
    enum FigureStyle: Equatable { case quiet, attention }

    struct Status: Equatable {
        let word: String
        let tone: Tone
    }

    /// `WorkStage.Tone`'s inks, by name: red, amber, green, plain.
    enum Tone: String { case failed, waiting, landed, neutral }

    /// What the table reads, as plain values so it compiles without SwiftData.
    struct Facts {
        var source: String
        var title: String
        var tags: [String] = []
        /// `WorkStage.outcome`, mapped to this table's tones.
        var workOutcome: Status? = nil
        /// The row carries a stored price: money keeps its column (§900),
        /// and a verdict beside it would push the figure into the title.
        var hasPrice = false
        /// `Thing.authorHandle`: a reviewer, a name.
        var authorHandle: String? = nil
        /// `Thing.dueAt`: an ENS name's expiry.
        var dueAt: Date? = nil
        /// What a countdown counts from.
        var now: Date = .now
    }

    /// The sources whose looks read `authorHandle`.
    static let handleSources: Set<String> = ["App Store Connect", "ENS"]

    static func of(_ f: Facts) -> FeedLook {
        let title = f.title.trimmingCharacters(in: .whitespacesAndNewlines)

        if f.source == "App Store Connect", f.tags.contains("Review"), let split = review(title) {
            let by = f.authorHandle?.trimmingCharacters(in: .whitespaces)
            return .review(title: split.name, by: by?.isEmpty == false ? by : nil, stars: split.stars)
        }

        // A name you watch counts down to its expiry; the stored title never
        // says "in N days", which would be wrong by morning. A lapsed name
        // keeps its title, which already says so.
        if f.source == "ENS", let due = f.dueAt, due > f.now,
           let name = f.authorHandle?.trimmingCharacters(in: .whitespaces), !name.isEmpty {
            let figure = daysUntil(due, from: f.now)
            return .figure(title: name, figure: figure,
                           style: f.tags.contains("Expiring") ? .attention : .quiet)
        }

        if !f.hasPrice, let outcome = f.workOutcome, outcome.tone != .neutral, !title.isEmpty {
            return .status(title: droppingStatus(title, word: outcome.word), outcome)
        }

        return .plain
    }

    /// The title without a lead clause the status word already says (the tap
    /// walk, 2026-12-11): PagerDuty's rows read "Resolved after 22 minutes ·
    /// quillmark-sync · Queue…" beside "Resolved", the incident cut off. The
    /// sheet strips it the same way (`WorkStage.subject`); a title that is
    /// only the clause keeps it.
    static func droppingStatus(_ title: String, word: String) -> String {
        guard let sep = title.range(of: " · ") else { return title }
        let head = title[..<sep.lowerBound]
        guard head == word || head.hasPrefix(word + " ") else { return title }
        let rest = title[sep.upperBound...].trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? title : rest
    }

    // MARK: - The parsers, each over a stored string

    /// "Finally — ★★★★☆ · Quillmark" → ("Finally", 4). The stars are the
    /// only rating stored; a review with none stays plain.
    static func review(_ title: String) -> (name: String, stars: Int)? {
        let seam = TitleSeam.split(title)
        guard let line = seam.line else { return nil }
        let name = seam.name.trimmingCharacters(in: .whitespaces)
        let run = line.trimmingCharacters(in: .whitespaces).prefix { $0 == "★" || $0 == "☆" }
        let stars = run.filter { $0 == "★" }.count
        guard !name.isEmpty, run.count == 5 else { return nil }
        return (name, stars)
    }

    /// Whole days to a date: "Today", "1 day", "23 days".
    static func daysUntil(_ date: Date, from now: Date) -> String {
        let days = Int((date.timeIntervalSince(now) / 86_400).rounded(.down))
        switch days {
        case ..<1: return String(localized: "Today")
        case 1:    return String(localized: "1 day")
        default:   return String(localized: "\(days) days")
        }
    }
}

extension FeedLook {
    /// **A STATE IS SAID ONCE (prd §1818).** A title that leads or ends with
    /// the very word the row draws at its right gives that clause up:
    /// "Regressed · quillmark-web" beside "Regressed" reads "quillmark-web".
    /// Only a whole clause at a ` · ` seam, matched without case, and never
    /// the whole title.
    static func saidOnce(_ title: String, _ word: String?) -> String {
        guard let word, !word.isEmpty else { return title }
        let seam = " · "
        let parts = title.components(separatedBy: seam)
        guard parts.count > 1 else { return title }
        func same(_ part: String) -> Bool {
            part.trimmingCharacters(in: .whitespaces).compare(word, options: .caseInsensitive) == .orderedSame
        }
        if let first = parts.first, same(first) { return parts.dropFirst().joined(separator: seam) }
        if let last = parts.last, same(last) { return parts.dropLast().joined(separator: seam) }
        return title
    }
}
