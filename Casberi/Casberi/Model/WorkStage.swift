import Foundation

/// The receipt behind a Work row (2026-08-12, user: "less like a database
/// field, more like a receipt").
///
/// **The problem this solves.** No Work seat's rows had a sheet
/// anatomy of their own. Every one fell through `walletStage == nil` to
/// the generic path — title, a link-preview card, and a two-row label/value
/// grid reading "Site" and "From: in your things". That grid is
/// the database field the user is describing, and on a Work row it is very
/// nearly the whole sheet.
///
/// **Why the material was already there.** Each bridge composes a sentence
/// and then joins it into ONE string, because `Thing.title` is one slot:
/// `"Rejected · Casberi 1.4"`. That join is
/// also why a ruling said the outcome must LEAD — `titleLine` clamps at 80 and
/// the tail is what the clamp eats. So the parts exist; they were flattened
/// on the way in. This type puts them back on separate rungs, the same move
/// was made when the wallet transfer stage became a ledger.
///
/// **THE CENTRAL RULE: the outcome is read from a STABLE signal, never from
/// the title.** Every `leadClause` in this codebase is `String(localized:)`,
/// so it is written in whatever language the device was in WHEN THE ROW
/// LANDED. There is already a ruling on exactly this: parse the title
/// back and "change the language and every past failure silently reads as a
/// success", which is the fake status in the most expensive possible
/// place. So `tone` and `statusWord` are derived from things that cannot
/// drift — the English facet tags the bridges already land and the raw state
/// encoded inside a `sourceRef` (`asc:version:<id>:REJECTED`).
///
/// The localized clause is used for ONE cosmetic job, described at
/// `subject(strippingClause:)`: removing a duplicate word from the headline
/// when it happens to match the current language. It fails safe — a
/// mismatched prefix leaves the title whole — and it can never change what
/// this type says HAPPENED.
///
/// Foundation-only by design (no SwiftUI, no SwiftData, no `Thing`), so
/// `scripts/work-stage-selftest.sh` can compile it WHOLE and unmodified —
/// the `ASCShape`/`StripeShape` precedent. That matters
/// more here than usual: a mis-derived receipt renders as a perfectly
/// good-looking sheet, so a build, a screen sweep and every probe pass while
/// the sheet quietly states the wrong outcome.
enum WorkStage {

    // MARK: - Tone

    /// The register a Work outcome speaks in. Four, not five: this is state
    /// colour (the "a gain wears green" ruling), so each one has to earn
    /// a distinct meaning a person can act on.
    enum Tone: String {
        /// It broke, or it went against you. `DS.destructive`.
        case failed
        /// It is on somebody else's desk, or it stopped. `DS.attention`.
        case waiting
        /// It finished, and finishing was the good outcome. `DS.confirm`.
        case landed
        /// Something happened and it carries no verdict. Plain text colour —
        /// deliberately NOT a fifth hue, because a row with nothing to say
        /// about how it went should not be wearing a colour that implies it
        /// does.
        case neutral
    }

    /// What the hero rung is made of, which decides how it is set.
    ///
    /// The wallet's stage has one answer (a signed amount, `price40`) because
    /// a transfer's hero IS a number. A Work hero is usually a sentence, so
    /// the default is words at a reading weight; the exceptions each have a
    /// reason that isn't taste.
    enum Face: String {
        /// A version, a subscription, a customer's name. The default.
        case words
        /// Money moving — the module doctrine's own standing exception, and
        /// the one Work face that inherits the wallet's hero rung.
        case money
        /// A star rating: the verdict itself, already five glyphs.
        case stars
    }

    // MARK: - The reading

    /// One row's receipt. `nil` fields are "we have nothing true to say",
    /// never a placeholder — a slab row that invents a project is the fake
    /// status this codebase bans, and it renders indistinguishably from a
    /// correct one.
    struct Reading: Equatable {
        /// The outcome as a word, in the app's own voice ("Build failed").
        /// Nil when the row carries no verdict at all.
        var statusWord: String?
        var tone: Tone
        /// The headline — what you actually read.
        var subject: String
        var face: Face
    }

    // MARK: - Entry

    /// Everything the reading is derived from. A plain value rather than a
    /// `Thing` so the whole type stays Foundation-only and the harness can
    /// compile it as shipped.
    struct Row {
        var source: String
        var sourceRef: String?
        var title: String
        var tags: [String]
        var hasPrice: Bool

        init(source: String, sourceRef: String? = nil, title: String,
             tags: [String] = [], hasPrice: Bool = false) {
            self.source = source
            self.sourceRef = sourceRef
            self.title = title
            self.tags = tags
            self.hasPrice = hasPrice
        }
    }

    /// The reading, or nil when this row is not a Work row we can speak about.
    ///
    /// Nil is a real answer and the common one for a seat we have no shape
    /// for — the sheet then renders exactly as it does today, which is why
    /// this can land without touching the seats it doesn't cover.
    static func reading(_ row: Row) -> Reading? {
        guard let (word, tone) = outcome(row) else { return nil }
        return Reading(statusWord: word,
                       tone: tone,
                       subject: subject(row, strippingClause: word),
                       face: face(row))
    }

    // MARK: - Outcome  (stable signals only)

    /// The verdict, from signals that cannot drift with the device language.
    ///
    /// Keyed on (source, tag) rather than tag alone, and that is load-bearing:
    /// a "Subscription" that "Failed" is a failed payment on Polar, while Stripe
    /// says the same event as "Dunning". A tag-only table would answer one
    /// seat with another's words.
    static func outcome(_ row: Row) -> (String, Tone)? {
        let tags = Set(row.tags)
        switch row.source {

        // ── Money archetype ──
        case "Stripe":
            return stripeOutcome(tags)

        // ── Verdict archetype ──
        case "App Store Connect":
            return ascOutcome(row)

        // ── Seller archetype: a sale, a refund, a dispute (sheet sweep,
        //    2026-10-16 — these fell to the plain frame, which headlined the
        //    dashboard's host and said nothing the row knew) ──
        case "Polar", "Dodo Payments":
            return sellerOutcome(tags)

        default:
            return nil
        }
    }

    /// Stripe's shape tag says WHICH kind of money event this is; for the two
    /// that have a direction, the direction is landed as its own tag by this
    /// pass (the facet-tag precedent) so it survives a language change.
    private static func stripeOutcome(_ tags: Set<String>) -> (String, Tone)? {
        if tags.contains("Dispute") {
            if tags.contains("Won")  { return (word("Dispute won"), .landed) }
            if tags.contains("Lost") { return (word("Dispute lost"), .failed) }
            // An open dispute is the flagship: money challenged, clock running.
            return (word("Dispute opened"), .failed)
        }
        if tags.contains("Payout") {
            return tags.contains("Failed")
                ? (word("Payout failed"), .failed)
                : (word("Paid out"), .landed)
        }
        if tags.contains("Dunning") {
            return tags.contains("Recovered")
                ? (word("Payment recovered"), .landed)
                : (word("Payment failed"), .failed)
        }
        if tags.contains("Churn")   { return (word("Subscription canceled"), .waiting) }
        if tags.contains("Silence") { return (word("Payments stopped"), .waiting) }
        if tags.contains("Runway")  { return (word("Runway low"), .waiting) }
        return nil
    }

    /// Polar's and Dodo Payments' rows, by the shape tag their bridges stamp.
    private static func sellerOutcome(_ tags: Set<String>) -> (String, Tone)? {
        if tags.contains("Dispute") {
            if tags.contains("Won")  { return (word("Dispute won"), .landed) }
            if tags.contains("Lost") { return (word("Dispute lost"), .failed) }
            return (word("Dispute opened"), .failed)
        }
        if tags.contains("Refund") { return (word("Refunded"), .neutral) }
        if tags.contains("Subscription"), tags.contains("Failed") {
            return (word("Payment failed"), .failed)
        }
        if tags.contains("Sale") || tags.contains("Payment") { return (word("Paid"), .landed) }
        return nil
    }

    /// App Store Connect encodes the RAW state in its own ref
    /// (`asc:version:<id>:REJECTED`), which is the strongest stable signal any
    /// Work seat carries — Apple's own constant, never localized, already
    /// stored. Builds do the same (`asc:build:<id>:VALID`).
    private static func ascOutcome(_ row: Row) -> (String, Tone)? {
        guard let ref = row.sourceRef else { return nil }
        if ref.hasPrefix("asc:version:"), let raw = ref.split(separator: ":").last {
            switch String(raw) {
            case "REJECTED":                     return (word("Rejected"), .failed)
            case "METADATA_REJECTED":            return (word("Metadata rejected"), .failed)
            case "INVALID_BINARY":               return (word("Invalid binary"), .failed)
            case "IN_REVIEW":                    return (word("In review"), .waiting)
            case "PENDING_CONTRACT":             return (word("Blocked — a contract needs signing"), .waiting)
            case "WAITING_FOR_EXPORT_COMPLIANCE":return (word("Waiting on export compliance"), .waiting)
            case "REMOVED_FROM_SALE":            return (word("Removed from sale"), .failed)
            case "ACCEPTED":                     return (word("Approved"), .landed)
            case "PENDING_DEVELOPER_RELEASE":    return (word("Approved — yours to release"), .landed)
            case "PENDING_APPLE_RELEASE":        return (word("Approved — Apple is releasing it"), .landed)
            case "READY_FOR_SALE", "READY_FOR_DISTRIBUTION":
                                                 return (word("Live on the App Store"), .landed)
            default:                             return nil
            }
        }
        if ref.hasPrefix("asc:build:"), let raw = ref.split(separator: ":").last {
            switch String(raw) {
            case "VALID":   return (word("Ready to test"), .landed)
            case "FAILED":  return (word("Failed processing"), .failed)
            case "INVALID": return (word("Invalid build"), .failed)
            default:        return nil
            }
        }
        // A customer review's verdict is its rating, which already leads the
        // title as five glyphs — the stars ARE the status line, so there is no
        // word to add and adding one would say it twice.
        if ref.hasPrefix("asc:review:") { return (word("Review"), .neutral) }
        if ref.hasPrefix("asc:buildexpiry:") { return (word("Expiring"), .waiting) }
        return nil
    }

    // MARK: - Subject

    /// The headline: the title, minus a leading clause it is already saying.
    ///
    /// **This is cosmetic and fails safe, and that is the whole reason it is
    /// allowed to touch the title at all.** The verdict has already been
    /// decided above from a stable signal. All this does is avoid printing
    /// the same word twice when the status line and the stored title agree —
    /// so a row that landed in another language simply keeps its title whole,
    /// which is mildly redundant and never wrong. Nothing downstream reads
    /// this to decide what happened.
    ///
    /// Matched against the CURRENT localization of the clause, prefix-only,
    /// and only when a separator follows it — `"Rejected · Casberi 1.4"`
    /// strips, while a review genuinely titled `"Rejected my refund"`
    /// does not, because the word is the start of a sentence rather than a
    /// clause of its own.
    static func subject(_ row: Row, strippingClause clause: String?) -> String {
        var title = row.title.trimmingCharacters(in: .whitespaces)
        if let clause, !clause.isEmpty {
            // A stored clause can carry more than the word ("Dispute won
            // after 2 weeks"), so the match is on the stored prefix up to the
            // separator rather than on the bare word.
            title = dropLeadingSegment(title) { $0 == clause || $0.hasPrefix(clause + " ") }
        }
        return title
    }

    /// Drop `title`'s first " · " segment when `matches` accepts it.
    ///
    /// Never strips a title down to nothing: a row whose whole title IS its
    /// clause (a Stripe silence) keeps it, because a
    /// blank hero is worse than a repeated word.
    private static func dropLeadingSegment(_ title: String,
                                           matches: (String) -> Bool) -> String {
        guard let sep = title.range(of: " · ") else { return title }
        let head = String(title[title.startIndex..<sep.lowerBound])
        guard matches(head) else { return title }
        let rest = String(title[sep.upperBound...]).trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? title : rest
    }

    /// The clause the strip actually removed, when it carried more than the
    /// status word does.
    static func statusDetail(_ row: Row, clause: String?) -> String? {
        guard let clause, let sep = row.title.range(of: " · ") else { return nil }
        let head = String(row.title[row.title.startIndex..<sep.lowerBound])
        guard head.hasPrefix(clause + " ") else { return nil }
        return head
    }

    // MARK: - The sheet's title (sheet sweep, 2026-10-16)

    /// The object and its qualifier, split at the one seam `TitleSeam` joins
    /// with (" — "). Spelled here so this file stays Foundation-
    /// only and compiles alone; `TitleSeam.mark` is the same string.
    static func seam(_ title: String) -> (name: String, line: String?) {
        guard let r = title.range(of: " — ") else { return (title, nil) }
        let line = String(title[r.upperBound...]).trimmingCharacters(in: .whitespaces)
        return (String(title[..<r.lowerBound]).trimmingCharacters(in: .whitespaces),
                line.isEmpty ? nil : line)
    }

    /// The sheet's TITLE and the small line under the status in its box: the
    /// item's own name (the version, the customer, the product), never the
    /// app's. Money segments leave the
    /// name — the box states the amount once, as its figure — and a line
    /// segment saying the status word again is dropped, so the state is said
    /// once. `title` is nil when the subject was nothing but money.
    static func head(_ row: Row, reading: Reading) -> (title: String?, line: String?) {
        let parts = seam(reading.subject)
        let segments = parts.name.components(separatedBy: " · ")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !isMoney($0) }
        let name = segments.isEmpty ? nil : segments.joined(separator: " · ")
        var line = parts.line?.components(separatedBy: " · ")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !isMoney($0) }
        if let status = reading.statusWord, let first = line?.first,
           first.caseInsensitiveCompare(status) == .orderedSame {
            line?.removeFirst()
        }
        let lineText = (line?.isEmpty ?? true) ? nil : line?.joined(separator: " · ")
        return (name, lineText)
    }

    /// "$29.00", "€1,204.50", "49 USD" — an amount and nothing else.
    static func isMoney(_ segment: String) -> Bool {
        let digits = segment.filter(\.isNumber)
        guard !digits.isEmpty else { return false }
        let rest = segment.unicodeScalars.filter {
            !CharacterSet.decimalDigits.contains($0) && !CharacterSet.whitespaces.contains($0)
                && !",.'−-+".unicodeScalars.contains($0)
        }
        let letters = String(String.UnicodeScalarView(rest))
        // A currency sign, or a three-letter code, is all that may remain.
        return letters.unicodeScalars.allSatisfy { CharacterSet.symbols.contains($0) || $0 == "$" }
            && !letters.isEmpty
            || (letters.count == 3 && letters == letters.uppercased()
                && letters.allSatisfy(\.isLetter))
    }

    // MARK: - Face

    static func face(_ row: Row) -> Face {
        switch row.source {
        case "Stripe": return row.hasPrice ? .money : .words
        case "Polar", "Dodo Payments": return row.hasPrice ? .money : .words
        case "App Store Connect":
            return (row.sourceRef?.hasPrefix("asc:review:") ?? false) ? .stars : .words
        default:       return .words
        }
    }

    // MARK: - Chrome

    /// Tags that name the row's SHAPE rather than the person's own taxonomy.
    ///
    /// These are our editorial marks — the same strings `outcome` reads above
    /// — so a chip strip that showed them would be printing the status line
    /// back at you in a quieter font.
    static let shapeTags: Set<String> = [
        "Failed", "Expired", "Cancelled", "Release",
        "Dispute", "Payout", "Dunning", "Churn", "Silence", "Runway",
        "Won", "Lost", "Recovered", "Review", "Build",
        "Sale", "Refund", "Payment", "Subscription", "Opened",
    ]

    /// The person's own labels: what's left after the shape marks and the
    /// kind's own type tag come out. Empty means draw no strip at all, never
    /// an empty rail.
    static func labels(_ row: Row, typeTags: Set<String>) -> [String] {
        row.tags.filter { !shapeTags.contains($0) && !typeTags.contains($0) }
    }

    /// Localization seam. Every status word this type returns is user-facing
    /// copy, and it is deliberately produced HERE rather than read off the
    /// bridges' own `leadClause`s — those are what the row was stamped with
    /// at ingest, in the language of that day, and reading them back is the
    /// translated-title bug. This says the word in the language the sheet is being read
    /// in, today.
    private static func word(_ key: String.LocalizationValue) -> String {
        String(localized: key)
    }
}
