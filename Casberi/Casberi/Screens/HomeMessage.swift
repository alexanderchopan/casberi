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
