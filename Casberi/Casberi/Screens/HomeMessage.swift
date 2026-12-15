import Foundation

/// **A MESSAGE LOOKS LIKE WHAT IT IS (owner, 2026-12-14, canvas "Home as a
/// chat", E: "ok lets try E").** Every bubble on Home was one grey shape with
/// a mark and a line, so a sale, a photo and a to-do read alike. In a chat a
/// payment arrives as its amount, a picture as a picture, and a person's
/// words under their name. This decides which of those a row is; the bubble
/// draws it (`DSThreadSpeaking`, `DSThreadBubble`).
enum HomeMessage {
    /// A sale's amount and who or what it was: "Ada Lovelace · $49.00" is
    /// "$49.00" over "Ada Lovelace". Only money that came in: a refund or a
    /// dispute drawn this large would read as a sale (§83).
    static func sale(title: String, tags: [String], priced: Bool) -> (figure: String, words: String)? {
        guard priced, tags.contains("Sale") || tags.contains("Payment"),
              let parts = MoneyClause.split(title) else { return nil }
        return (parts.amount, parts.title)
    }

    /// What waits on you, when it is money: "£200 → €235 · Deposit" is
    /// "£200 → €235" over "Deposit". Nil for words.
    static func ask(_ title: String) -> (figure: String, words: String)? {
        let parts = title.components(separatedBy: " · ")
        guard let first = parts.first, first.components(separatedBy: " → ").allSatisfy(MoneyClause.isFigure) else { return nil }
        return (first, parts.dropFirst().joined(separator: " · "))
    }

    /// One of the Wallet's moves as its amount: what a swap brought over what
    /// it took, a send's or a receive's amount under the other side's name.
    /// `mark` is whose art can lead it. Nil where the row says it better.
    static func move(_ title: String) -> (name: String, figure: String, words: String, mark: String)? {
        if let legs = WalletRowWords.swapLegs(title) {
            guard let amount = legs.inn.amount else { return nil }
            let gave = [legs.out.amount, legs.out.symbol].compactMap { $0 }.joined(separator: " ")
            return (legs.venue ?? String(localized: "Swapped"), "\(amount) \(legs.inn.symbol)",
                    String(localized: "for \(gave)"), legs.venue ?? legs.inn.symbol)
        }
        // A card's charge is the place and its sum: "Blue Bottle · $6.50".
        let parts = title.components(separatedBy: " · ")
        if parts.count == 2, MoneyClause.isFigure(parts[1]) { return (parts[0], parts[1], "", "") }
        guard let read = WalletRowWords.read(title), let act = read.act, let figure = read.figure,
              act == .received || act == .sent else { return nil }
        let amount = figure.trimmingCharacters(in: CharacterSet(charactersIn: "+−-"))
        let symbol = amount.components(separatedBy: " ").last ?? amount
        if read.nameIsAsset { return (read.clause ?? read.name, amount, "", symbol) }
        return (act == .received ? String(localized: "From \(read.name)") : String(localized: "To \(read.name)"), amount, "", read.name)
    }

    /// "Uma · Slack": who said it, then where. The app alone when nobody did,
    /// or when all that is known of them is an address.
    static func speaker(_ person: String?, app: String) -> String {
        let name = (person ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !name.contains("@"), name.caseInsensitiveCompare(app) != .orderedSame else { return app }
        return "\(name) · \(app)"
    }

    /// What a person does to a post of yours. Only before one of these is a
    /// name dropped without its colon: "Stripe payout" keeps its first word.
    private static let acts = ["liked", "replied", "followed", "mentioned", "reposted", "quoted", "commented"]

    /// The words without the name the bubble already says: "Uma: new empty
    /// states" under "Uma · Slack" is "New empty states".
    static func words(_ title: String, saidBy person: String?) -> String {
        guard let person, !person.isEmpty else { return title }
        let rest: String
        if let name = title.range(of: person + ": ", options: [.anchored, .caseInsensitive]) {
            rest = title[name.upperBound...].trimmingCharacters(in: .whitespaces)
        } else if let name = title.range(of: person + " ", options: [.anchored, .caseInsensitive]),
                  acts.contains(where: { title[name.upperBound...].hasPrefix($0) }) {
            rest = String(title[name.upperBound...])
        } else {
            return title
        }
        guard let first = rest.first else { return title }
        return first.uppercased() + rest.dropFirst()
    }

    /// Who said it, for the sources that keep a person: a mail's sender, a
    /// Slack message's author, a post's. Nil everywhere else.
    @MainActor static func person(_ thing: Thing) -> String? {
        guard let handle = thing.authorHandle, !handle.isEmpty else { return nil }
        if FeedLook.mailSources.contains(thing.source) { return SenderInitial.displayName(of: handle) }
        if thing.source == "Slack" { return handle }
        guard SocialRoom.drawsPosts(thing.source), !ChatFace.isPersonChat(thing),
              BandRow.personFace(thing) != nil else { return nil }
        let name = SocialRoomSource.author(of: thing)
        // A Bluesky handle is a domain; its first part is the name.
        return name.hasSuffix(".bsky.social") ? String(name.dropLast(".bsky.social".count)) : name
    }

    // MARK: - What happened (owner, 2026-12-15, canvas "Home feed, more native")

    /// A thing you watch, which stands until you stop: a chain, a wallet app,
    /// a metric. Its row was dated when you added it, so it hid the app's own
    /// news and said only a name ("Linea").
    private static let watched = [L2beatIdentity.chainPrefix, WalletbeatIdentity.walletPrefix, PostHogWatch.metricPrefix]
    static func isWatch(_ ref: String?) -> Bool {
        guard let ref else { return false }
        return watched.contains { ref.hasPrefix($0) }
    }

    /// **WHAT HAPPENED COMES BEFORE WHAT YOU WATCH:** an app with any news
    /// gives up its watch rows, which stand only where they are all it has.
    static func happenings(_ things: [Thing]) -> [Thing] {
        guard things.contains(where: { isWatch($0.sourceRef) }) else { return things }
        let told = Set(things.filter { !isWatch($0.sourceRef) }.map(\.source))
        return things.filter { !isWatch($0.sourceRef) || !told.contains($0.source) }
    }

    /// A row's words where its title is a name or a stored shape rather than
    /// a sentence, from what the row itself holds and nothing guessed. Nil
    /// keeps the title.
    @MainActor static func news(_ thing: Thing) -> String? {
        let ref = thing.sourceRef ?? ""
        if ref.hasPrefix(L2beatIdentity.chainPrefix) {
            return stage(thing.title, tags: thing.tags) ?? watchedLine(thing)
        }
        if ref.hasPrefix(WalletbeatIdentity.walletPrefix) { return watchedLine(thing) }
        if let event = PostHogWatch.event(from: thing) {
            let reading = PostHogState.get(event)
            return count(event, series: reading.series, read: reading.fetchedAt)
        }
        if thing.source == "npm" || thing.source == "PyPI" { return released(thing.title, tags: thing.tags) }
        if ref.hasPrefix("aws:") { return aws(thing.title, ref: ref, tags: thing.tags) }
        return nil
    }

    /// "Linea is at Stage 0", off the stage its tags carry.
    static func stage(_ name: String, tags: [String]) -> String? {
        guard let stage = tags.first(where: { $0.hasPrefix("Stage ") }) else { return nil }
        return String(localized: "\(name) is at \(stage)")
    }

    /// A watched wallet app or chain with its rater's own sentence.
    private static func watchedLine(_ thing: Thing) -> String? {
        guard let line = thing.summary?.trimmingCharacters(in: .whitespacesAndNewlines), !line.isEmpty else { return nil }
        return "\(thing.title): \(line)"
    }

    /// "signed_up · 52 today": only a count read today, and only where the
    /// event fired. Nil otherwise: yesterday's number is not today's.
    static func count(_ event: String, series: [Int], read: Date?, now: Date = .now,
                      calendar: Calendar = .current) -> String? {
        guard let read, calendar.isDate(read, inSameDayAs: now), let n = series.last, n > 0 else { return nil }
        return "\(event) · " + String(localized: "\(n) today")
    }

    /// "quill-sync 1.2.0 released", where the title is a name and a version.
    static func released(_ title: String, tags: [String]) -> String? {
        guard tags.contains("Release"), !tags.contains("Deprecated"), FeedLook.release(title) != nil else { return nil }
        return String(localized: "\(title) released")
    }

    /// An alarm's state and a deploy's outcome as sentences, off the ref and
    /// the tag Amazon's own constants are kept in.
    static func aws(_ title: String, ref: String, tags: [String]) -> String? {
        let name = TitleSeam.split(title).name
        if ref.hasPrefix("aws:alarm:") {
            return ref.contains(":ALARM:") ? String(localized: "\(name) alarm went off")
                : String(localized: "\(name) alarm cleared")
        }
        if ref.hasPrefix("aws:pipeline:"), tags.contains("Failed") { return String(localized: "\(name) failed") }
        return nil
    }

    /// The words under an ask that already said what happened: "Payment
    /// failed" over "Grace Hopper — Subscription payment failed" is "Grace
    /// Hopper".
    static func under(_ ask: String, _ title: String) -> String {
        let once = FeedLook.saidOnce(title, ask)
        let parts = TitleSeam.split(once)
        guard !ask.isEmpty, let line = parts.line, line.localizedCaseInsensitiveContains(ask) else { return once }
        return parts.name
    }

    /// **A PLAN SAYS WHEN (owner, 2026-12-15).** The one time on Home: a row
    /// for something still to come says when beside its app's name, "Calendar
    /// · 10:00", "Todoist · Friday". News carries none; its section is new or
    /// it is not.
    static func when(_ thing: Thing, now: Date = .now) -> String? {
        let event = thing.kind == .event
        let allDay = event && thing.factList.contains { $0.action == .allDay }
        return when(thing.dueAt ?? thing.capturedAt, event: event, allDay: allDay, now: now)
    }

    /// A due date kept as noon or midnight is a day with no hour
    /// (`TokenBridges.allDayDate`, EventKit's date-only reminder), so it is
    /// never drawn as a time nobody set.
    static func when(_ date: Date, event: Bool, allDay: Bool, now: Date, calendar: Calendar = .current) -> String? {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: date)).day ?? 0
        guard days >= 0 else { return nil }
        let clock = calendar.dateComponents([.hour, .minute], from: date)
        let dateOnly = allDay || (!event && clock.minute == 0 && (clock.hour == 0 || clock.hour == 12))
        let time = date.formatted(date: .omitted, time: .shortened)
        switch days {
        case 0: return dateOnly ? String(localized: "Today") : time
        case 1: return dateOnly ? String(localized: "Tomorrow") : String(localized: "Tomorrow \(time)")
        default:
            let day = days < 7 ? date.formatted(.dateTime.weekday(.wide)) : date.formatted(.dateTime.month(.abbreviated).day())
            return dateOnly ? day : String(localized: "\(day), \(time)")
        }
    }

    /// **AN AGENT STILL AT IT TYPES (owner, 2026-12-15).** Only what Claude
    /// says is running, and only while that reading is fresh: a session last
    /// heard from an hour ago may have stopped since.
    static func isWorking(ref: String?, tags: [String], moved: Date, now: Date = .now) -> Bool {
        FeedLook.isCloudSession(ref) && tags.contains("Running") && now.timeIntervalSince(moved) < 3600
    }
    @MainActor static func isWorking(_ thing: Thing) -> Bool {
        isWorking(ref: thing.sourceRef, tags: thing.tags, moved: thing.capturedAt)
    }

    /// The picture a thing is, when it has one: a video's still, a game's
    /// art, a post's or a story's own picture. Never a logo, a face or a
    /// stream that ended (`BandRow.artRidesBesideIdentity`).
    @MainActor static func picture(_ thing: Thing) -> DSThreadPicture? {
        guard thing.isLive, let url = thing.previewImageURL, !url.isEmpty, !RemoteImageLoader.isDead(url) else { return nil }
        let still = thing.source == "YouTube" || thing.source == "Steam"
        guard still || BandRow.artRidesBesideIdentity(thing) else { return nil }
        return DSThreadPicture(url: url, aspect: MediaShape.art(for: thing.source)?.aspect ?? 1.6,
                               perishable: thing.source == "Twitch")
    }

    /// **ONE PICTURE A SECTION**, its newest: pictures on every row would push
    /// the next section off the screen, and Home is read by scanning.
    @MainActor static func pictured(_ rows: [Thing]) -> UUID? {
        rows.filter { picture($0) != nil }.max { $0.capturedAt < $1.capturedAt }?.id
    }
}
