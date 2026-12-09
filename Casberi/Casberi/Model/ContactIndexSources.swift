import Foundation
import SwiftData

/// The stores the contact index is built FROM, and the verified links they
/// already imply (prd §916, `docs/specs/addresses-spec.md` sections 2.4 and 3).
///
/// This is the impure half of `ContactIndex`: it reads the wallet book, the
/// social watch lists, the corpus's contacts and GitHub people, the feed
/// follows, and the names `AddressNames` has verified — and hands
/// `ContactIndex.build` a list of seeds. Nothing here is persisted; the one
/// thing written is a VERIFIED edge into the ledger, which is re-derivable
/// and recorded only so the mirror can carry it to a device without the seat.
///
/// Every read is main-actor because every store is (`IngestSupport` rule: a
/// function handed the main `ModelContext` is `@MainActor`).
@MainActor
enum ContactIndexSources {

    /// The contacts as of the last `rebuild()`. Empty until one has run —
    /// and it runs on the probe and on a foreground sweep (step 3), never
    /// from a body (§628).
    /// One snapshot, assigned whole on the main actor and READ from anywhere:
    /// `WalletIngest.knownLabel` is a synchronous, nonisolated lookup the
    /// sheet makes, so the reader takes the pair together and never indexes
    /// one half against the other's stale copy.
    nonisolated(unsafe) private static var snapshot: (contacts: [Contact], byKey: [String: Int]) = ([], [:])
    static var contacts: [Contact] { snapshot.contacts }

    /// A card key back to the card's OWN ref (`contact:<CNContact id>`, case
    /// kept): keys fold case, and the corpus stores the ref as Contacts
    /// spells it, so a face or a fact that wants the card's thing needs the
    /// original spelling. Written by `seeds`, read from anywhere.
    nonisolated(unsafe) private static var cardRefs: [String: String] = [:]
    nonisolated static func cardRef(forKey key: String) -> String? { cardRefs[key] }

    // MARK: - Seeds

    static func seeds(context: ModelContext) -> [ContactIndex.Seed] {
        var out: [ContactIndex.Seed] = []

        // The wallet book: every named or watched address, with the kind the
        // chain check found (§294). A name the person TYPED ranks above every
        // display name; an auto-name (`…44b1`) is not a name at all.
        for entry in AddressBook.shared.all {
            let typed = !WalletStore.isAutoName(entry.name, for: entry.address)
            let kind: Contact.Kind
            switch entry.kind {
            case .contract:     kind = .contract
            case .safe:         kind = .safe
            case .smartAccount: kind = .smartAccount
            case .key:          kind = .key
            default:            kind = .person
            }
            out.append(.init(Identity.make(.wallet, entry.address),
                             name: typed ? entry.name : nil, typed: typed, kind: kind,
                             avatar: entry.avatarURL, since: entry.addedAt,
                             keywords: [entry.note ?? ""]))
        }

        for account in BlueskyStore.shared.accounts {
            out.append(.init(Identity.make(.bluesky, account.handle),
                             name: account.displayName, avatar: account.avatarURL))
        }

        // Apple contacts: things of kind `.contact`. The card's own name is
        // TYPED — it is the person's book — and a card with a company and no
        // person name is an organization.
        let contactsDescriptor = FetchDescriptor<Thing>(predicate: #Predicate { $0.source == "Contacts" })
        var refs: [String: String] = [:]
        defer { cardRefs = refs }
        for thing in (try? context.fetch(contactsDescriptor)) ?? [] {
            guard thing.kind == .contact, let ref = thing.sourceRef else { continue }
            refs[Identity.key(.contact, ref)] = ref
            let facts = thing.facts.compactMap(ThingFact.init(encoded:))
            let hasCompany = facts.contains { $0.label == "Company" }
            let company = facts.first { $0.label == "Company" }?.value
            let role = facts.first { $0.label == "Role" }?.value
            let isOrganization = hasCompany && company == thing.title
            // The company and the role are SEARCHED, never drawn (user,
            // 2026-09-25): "stripe" finds the designer at Stripe.
            out.append(.init(Identity.make(.contact, ref), name: thing.title, typed: true,
                             kind: isOrganization ? .organization : .person,
                             since: thing.capturedAt,
                             keywords: [company ?? "", role ?? ""]))
        }

        // GitHub people you watch (§519): `.link` things under the person ref.
        // Only the watch rows, by their ref's prefix: every GitHub row came
        // back before, most of a 280 ms freeze on the owner's phone
        // (2026-12-09; the predicate is `GitHubPersonWatch.watchedPeople`'s).
        let personPrefix = GitHubLinks.personRefPrefix
        let githubDescriptor = FetchDescriptor<Thing>(predicate: #Predicate {
            $0.source == "GitHub" && $0.sourceRef != nil && $0.sourceRef!.starts(with: personPrefix)
        })
        for thing in (try? context.fetch(githubDescriptor)) ?? [] {
            guard let ref = thing.sourceRef, let login = GitHubLinks.personLogin(fromRef: ref) else { continue }
            out.append(.init(Identity.make(.github, login), name: thing.title,
                             avatar: thing.authorAvatarURL, since: thing.capturedAt))
        }

        // ENS names you follow (prd §1120): a name is a party, as a wallet
        // is, so following one files it where wallets and people are. The
        // names a watched wallet resolves to arrive as verified links below.
        for name in ENSWatch.followed(context: context) {
            out.append(.init(Identity.make(.ens, name), name: name))
        }

        // What the person saved by hand (`ContactBook`, section 2.6): a
        // sender, a login, a poster, a feed — each a TYPED name, so it names
        // the contact over any seat's display name.
        for saved in ContactBook.shared.all {
            guard let identity = Identity.parse(key: saved.id) else { continue }
            out.append(.init(identity, name: saved.name, typed: true,
                             kind: identity.kind == .feed ? .publication : .person,
                             since: saved.addedAt))
        }

        // Feeds you follow are NOT addresses (prd §1118): each is listed in
        // the room it reads into (Reading's and Media's Subscriptions), and a
        // feed that was also an address stood in two places. A feed someone
        // saved by hand above stays: that is their word.

        // Billers (prd §1106): every merchant that charges you on a schedule,
        // read as the Subscriptions tile reads them. The merchant's name is
        // the card's word, not one you typed; what pays it is searched.
        for biller in BillersSource.read(context: context) {
            out.append(.init(Identity.make(.biller, biller.item.name), name: biller.item.name,
                             kind: .organization, since: biller.item.since,
                             keywords: [biller.item.paysWith ?? ""]))
        }
        return out
    }

    // MARK: - Verified links the stores already hold

    /// Tier-1 edges nothing had to ask for: every name `AddressNames`
    /// stores — each already forward-verified before it was written (§599,
    /// §916). Recorded into the ledger so the mirror carries them.
    static func discoverVerified() -> [ContactLink] {
        var out: [ContactLink] = []
        for (address, record) in AddressNames.shared.allRecords {
            let wallet = Identity.key(.wallet, address)
            for entry in record.names {
                guard let kind = Identity.Kind.classify(primaryName: entry.name) else { continue }
                out.append(ContactLink(wallet, Identity.key(kind, entry.name),
                                       tier: .verified,
                                       source: kind.isNameService ? "web3.bio" : "ens"))
            }
        }
        return out
    }

    // MARK: - Rebuild

    /// The contact cards as `ContactSuggest` reads them: the name, the
    /// "Service: handle" lines, the emails — never drawn, never stored here.
    static func cards(context: ModelContext) -> [ContactSuggest.Card] {
        let descriptor = FetchDescriptor<Thing>(predicate: #Predicate { $0.source == "Contacts" })
        return ((try? context.fetch(descriptor)) ?? []).compactMap { thing in
            guard thing.kind == .contact, let ref = thing.sourceRef else { return nil }
            let facts = thing.facts.compactMap(ThingFact.init(encoded:))
            return ContactSuggest.Card(
                key: Identity.key(.contact, ref), name: thing.title,
                lines: (thing.enrichedText ?? "").split(separator: "\n").map(String.init),
                emails: facts.filter { $0.action == .mail }.map(\.value))
        }
    }

    // MARK: - Activity (the row's line, and Recent)

    /// How many of the newest things one rebuild reads. A bound, not a
    /// window: the newest thing from a contact you dealt with a year ago is
    /// still its row's line if it is in here, and Recent is the 30-day slice
    /// the list cuts itself.
    static let activityWindow = 800

    /// The corpus's newest word on every identity, in ONE walk of the newest
    /// things (2026-09-25): the title of the newest thing from or about each
    /// key, and the newest moment it dealt WITH you. Wallet transfers, mail
    /// and GitHub rows are with you by nature; a social row only when it is
    /// a notice about your post (`quote`, prd §704) — a followed account's
    /// own cast is FROM them and feeds the line, never Recent, or everybody
    /// you follow would be "recent" whenever they posted. The card itself is
    /// not a thing from the person.
    static func activity(context: ModelContext) -> [String: ContactIndex.Activity] {
        walk(context: context).activity
    }

    /// The one walk, and what it also hands the suggester: every mail sender
    /// in the window with the display name the message carried (prd §1025).
    /// No second fetch — the walk already reads `authorEmail` and `authorHandle`.
    static func walk(context: ModelContext) -> (activity: [String: ContactIndex.Activity],
                                                 senders: [ContactSuggest.Sender]) {
        var senders: [ContactSuggest.Sender] = []
        var sendersSeen = Set<String>()
        var descriptor = FetchDescriptor<Thing>(sortBy: [SortDescriptor(\Thing.capturedAt, order: .reverse)])
        descriptor.fetchLimit = activityWindow
        descriptor.propertiesToFetch = [\.source, \.kind, \.sourceRef, \.authorHandle, \.walletAddress,
                                        \.counterpartyAddress, \.authorEmail, \.title, \.capturedAt, \.quote,
                                        \.transferCounterparty, \.dueAt]
        var rows: [ContactIndex.ActivityRow] = []
        for thing in (try? context.fetch(descriptor)) ?? [] {
            guard thing.kind != .contact else { continue }
            if ["Gmail", "iCloud Mail", "Mail"].contains(thing.source),
               let email = thing.authorEmail?.lowercased(), email.contains("@"),
               let name = thing.authorHandle, !name.contains("@"), !name.isEmpty,
               sendersSeen.insert(email).inserted {
                senders.append(.init(email: email, name: name))
            }
            let notification = thing.sourceRef?.hasPrefix("gh:notif:") ?? false
            guard !notification else { continue }
            // The transfer's OWN wallet is the one it is from, never the one
            // it was with: a followed wallet's transfer is a thing from them
            // (the line), and a transfer from your own watched wallet is
            // not you dealing with yourself (Savings sat under Recent).
            let withKeys = ContactIndex.keys(
                source: thing.source, kind: thing.kind.rawValue, sourceRef: thing.sourceRef,
                authorHandle: thing.authorHandle, walletAddress: nil,
                counterpartyAddress: thing.counterpartyAddress, authorEmail: thing.authorEmail,
                isNotification: notification, merchant: BillersSource.merchant(of: thing))
            let social = thing.source == "Bluesky"
            if !withKeys.isEmpty {
                rows.append(.init(keys: withKeys, title: thing.title, at: thing.capturedAt,
                                  acted: !social || thing.quote != nil))
            }
            if let w = thing.walletAddress, w.hasPrefix("0x"), w.count == 42 {
                rows.append(.init(keys: [Identity.key(.wallet, w)], title: thing.title,
                                  at: thing.capturedAt, acted: false))
            }
        }
        return (ContactIndex.activity(rows: rows), senders)
    }

    /// What each identity says about itself (prd §1025): the Bluesky bios
    /// the watch list already holds, and the book addresses'
    /// web3.bio profiles (`ContactProfiles`). Read, never fetched.
    static func profiles() -> [ContactSuggest.Profile] {
        var out = ContactProfiles.shared.profiles
        for a in BlueskyStore.shared.accounts {
            if let bio = a.bio, !bio.isEmpty { out.append(.init(key: Identity.key(.bluesky, a.handle), bio: bio)) }
        }
        return out
    }

    /// The distinct counterparties of the month's landed transfers, newest
    /// first, at most 40 — what the sweep asks web3.bio to name.
    static func recentCounterparties(context: ModelContext) -> [String] {
        let since = Date.now.addingTimeInterval(-30 * 86400)
        var d = FetchDescriptor<Thing>(predicate: #Predicate { $0.source == "Wallet" && $0.capturedAt > since },
                                       sortBy: [SortDescriptor(\Thing.capturedAt, order: .reverse)])
        d.fetchLimit = 200
        d.propertiesToFetch = [\.counterpartyAddress, \.capturedAt]
        var out: [String] = []
        for thing in (try? context.fetch(d)) ?? [] {
            guard let c = thing.counterpartyAddress?.lowercased(), c.hasPrefix("0x"), c.count == 42,
                  !out.contains(c) else { continue }
            out.append(c)
            if out.count == 40 { break }
        }
        return out
    }

    @discardableResult
    static func rebuild(context: ModelContext) -> [Contact] {
        let store = ContactLinksStore.shared
        let seeds = seeds(context: context)
        let cards = cards(context: context)
        for link in discoverVerified() { store.record(link) }
        for link in ContactSuggest.stated(cards: cards, seeds: seeds) { store.record(link) }
        for link in ContactSuggest.suggested(cards: cards, seeds: seeds) { store.record(link) }
        let walked = walk(context: context)
        for link in ContactSuggest.claimed(profiles: profiles(), seeds: seeds) { store.record(link) }
        let book = AddressBook.shared.all.map {
            ContactSuggest.BookEntry(address: $0.address, name: $0.name, provenance: $0.provenance)
        }
        for link in ContactSuggest.fromProvenance(book, seeds: seeds) { store.record(link) }
        for link in ContactSuggest.senders(walked.senders, cards: cards) { store.record(link) }
        let built = ContactIndex.build(seeds: seeds, links: store.ledger.all,
                                       activity: walked.activity)
        var byKey: [String: Int] = [:]
        for (i, contact) in built.enumerated() {
            for identity in contact.identities { byKey[identity.key] = i }
        }
        snapshot = (built, byKey)
        // An address a card holds wears the card's photo (prd §1967).
        HolderPhotos.shared.update(from: built, context: context)
        return built
    }

    // MARK: - Yourself

    /// Whether a contact IS the person — it carries a social account marked
    /// `mine`, or anything the join verified onto one. The Addresses list is the
    /// parties behind your accounts, and you are not one of them: Manage
    /// holds your accounts, and the demo showed "you", "You" and "You" as
    /// three strangers (user, 2026-09-25). The index still BUILDS the
    /// contact, so a transfer between your own wallets keeps its name.
    static func isYours(_ contact: Contact) -> Bool {
        contact.identities.contains { yourKeys.contains($0.key) }
    }

    /// **CONTACTS IS WHO YOU DEAL WITH (prd §1392, user: "not everyone is a
    /// people, may be a contract address").** A person, a company or a
    /// contract on the other side of something of yours. Not you (`isYours`),
    /// not a wallet you follow as your own (it is Wallets' count), and not a
    /// biller (it is Subscriptions'): each already has its own place in
    /// Library, and Contacts listed them a second time under faces that
    /// were not theirs. The index still builds every one, so a transfer
    /// between your own wallets keeps its name.
    static func isListed(_ contact: Contact) -> Bool {
        if isYours(contact) { return false }
        if contact.lead.kind == .biller { return false }
        // Removed from Contacts (prd §1610), whatever still feeds it.
        if ContactsRemoved.shared.removed(contact) { return false }
        if contact.identities.contains(where: { $0.kind == .wallet && WalletStore.shared.watches($0.body) }) {
            return false
        }
        return true
    }

    /// The keys of every account marked yours, read live from the stores.
    private static var yourKeys: Set<String> {
        var out = Set<String>()
        for a in BlueskyStore.shared.accounts where a.mine {
            out.insert(Identity.make(.bluesky, a.handle).key)
        }
        return out
    }

    // MARK: - The seam (section 2.5)

    /// The contact a thing is from or about, or nil when the app holds none.
    /// Reads the LAST rebuild; it never fetches.
    nonisolated static func contact(for thing: Thing) -> Contact? {
        let keys = ContactIndex.keys(
            source: thing.source, kind: thing.kind.rawValue, sourceRef: thing.sourceRef,
            authorHandle: thing.authorHandle, walletAddress: thing.walletAddress,
            counterpartyAddress: thing.counterpartyAddress, authorEmail: thing.authorEmail,
            isNotification: thing.sourceRef?.hasPrefix("gh:notif:") ?? false)
        for key in keys { if let hit = contact(forKey: key) { return hit } }
        return nil
    }

    nonisolated static func contact(forKey key: String) -> Contact? {
        let snap = snapshot
        guard let i = snap.byKey[key], snap.contacts.indices.contains(i),
              snap.contacts[i].has(key) else { return nil }
        return snap.contacts[i]
    }

    #if DEBUG
    /// `-addressesProbe YES` — the index, rebuilt and printed: the count, the
    /// ledger by tier, then one line per contact with every identity and how
    /// it joined. Never a phone number or an email address: an email
    /// identity prints its kind and the mailbox's host only, a contact its
    /// name. One line per fact (the `-todayProbe` truncation lesson).
    static func probe(context: ModelContext) -> [String] {
        let built = rebuild(context: context)
        let ledger = ContactLinksStore.shared.ledger.all
        var lines = ["\(built.count) contacts | seeds: \(seeds(context: context).count) | links: v=\(ledger.filter { $0.tier == .verified }.count) s=\(ledger.filter { $0.tier == .suggested }.count) st=\(ledger.filter { $0.tier == .stated }.count) declined=\(ledger.filter(\.declined).count)"]
        let linked = built.filter { $0.identities.count > 1 }
        lines.append("linked: \(linked.count) of \(built.count) contacts carry more than one identity")
        // Yourself, built and then kept off the list (`isYours`).
        let yours = built.filter(isYours)
        lines.append("yours: \(yours.count) hidden from the list | \(yours.map(\.name).joined(separator: ", "))")
        // The line and Recent (2026-09-25): how many rows carry a newest
        // thing, and how many dealt with you in the last 30 days.
        let lined = built.filter { $0.lastThing != nil }.count
        let recent = built.filter { ($0.lastActedAt ?? .distantPast) > Date.now.addingTimeInterval(-30 * 86400) }.count
        lines.append("activity: \(lined) of \(built.count) carry a newest thing | recent: \(recent) dealt with you in 30 days")
        // The rules past the name match (prd §1025): which rule each live
        // suggestion came from, how many profiles web3.bio answered, how many
        // senders the walk saw, and how many contacts carry a name you gave.
        var bySource: [String: Int] = [:]
        for link in ledger where link.tier == .suggested { bySource[link.source, default: 0] += 1 }
        lines.append("suggest sources: " + bySource.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " "))
        lines.append("profiles: \(ContactProfiles.shared.count) asked, \(profiles().count) with words or links | senders: \(walk(context: context).senders.count) in the window")
        lines.append("named: \(built.filter(\.named).count) of \(built.count) carry a name you gave")
        for contact in built {
            let ids = contact.identities.map { id -> String in
                let how = id.tier.map { " (\($0.rawValue)\(id.source == "you" ? ", you" : ""))" } ?? ""
                switch id.kind {
                case .email:   return "email@\(id.body.split(separator: "@").last ?? "")\(how)"
                case .contact: return "contact\(how)"
                default:       return "\(id.kind.rawValue) \(id.label)\(how)"
                }
            }
            lines.append("contact| \(contact.name) | \(contact.kind.rawValue) | \(ids.joined(separator: " · "))")
        }
        return lines
    }
    #endif
}
