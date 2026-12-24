import SwiftUI
import SwiftData

/// The Addresses list — the fourth segment under the face (prd §916 and its
/// amendment; `docs/specs/addresses-spec.md` section 1).
///
/// A DIRECTORY, not a feed: it has no time, so it takes the Accounts screen's
/// own anatomy — the shared search field above, the dock's category chips as
/// filters, rows — and never the room chassis. One row per `Contact`, built at
/// read time by `ContactIndexSources.rebuild` from the stores that already
/// hold the identities; nothing here is stored.
///
/// **The row is one line** (owner, 2026-12-21, canvas "one list in two
/// places"): the face, the name, and what they are reached at trailing, an
/// address's tail. Never a company or a role (user, 2026-09-25), no money
/// (user, 2026-08-21), no counts (§345), and no seat marks: the same wallet
/// badge stood on every row and said nothing. A wallet nobody has named
/// carries `Name` there instead, so the group is the nudge.
///
/// **The chips.** A contact stands in every dock category one of its
/// identities belongs to — a wallet with a Bluesky handle is under Wallet
/// AND Social — and a chip is drawn only for a category that holds somebody,
/// so a selected chip never stands over an empty list (the Accounts rule).
struct AddressesSection: View {
    /// Inside a sheet's stack the next step pushes (prd §1238).
    @Environment(\.dsInSheetStack) private var inSheetStack
    /// The Accounts screen's search field, shared; the query filters the rows
    /// live over every identity a row carries. It is a filter, not a
    /// resolver (§690: a new address is asked for on the seat pages).
    let query: String

    @Environment(\.modelContext) private var modelContext
    @State private var contacts: [Contact] = []
    /// Owned by `AddressesScreen` since prd §960: on the phone the tiles ride
    /// the capsule beside the seat, which is mounted on the SCREEN (the list
    /// is scroll content, and a capsule on it would sit at the list's end).
    @Binding var scope: AddressScope
    /// The scopes this list holds, handed up for that capsule.
    /// Opens a biller's subscription over the screen that holds this list
    /// (Settings, prd §1143), instead of leaving for the Wallet. Declared
    /// before `onScopes`, so a trailing closure still means `onScopes`.
    var openPlan: ((String) -> Void)? = nil
    /// Keeps somebody by hand: the first disc of the faces.
    var onNew: () -> Void = {}
    var onScopes: ([AddressScope]) -> Void = { _ in }
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var opened: Contact?
    /// The wallet the naming alert is naming — a `Not named yet` row's own
    /// `Name`, or the resolver's bare address.
    @State private var namingAddress: String?
    /// A `Name` that asks who it is first (prd §1967): someone you have,
    /// or the naming alert.
    @State private var askingWho: WhoIs?
    /// What the search RESOLVED (2026-09-25): an address, a name or a handle
    /// typed or pasted that matches nobody here, asked of web3.bio and drawn
    /// as one row with its doors and the corpus's own history under it.
    @State private var resolved: Resolved?
    @State private var resolvedWithYou: [ContactSheet.WithYouRow] = []
    @Environment(ShellChrome.self) private var chrome
    @Environment(HomeRoute.self) private var route
    @Environment(BridgeStore.self) private var bridges
    /// The one "Same person?" the list may draw (section 3): the newest live
    /// suggestion whose two ends are both here, with the model's sentence
    /// under it when the phone can give one.
    @State private var suggestion: ContactLink?
    @State private var verdict: String?
    @State private var naming = false
    @State private var draft = ""
    /// The "Same person?" sheet's pair (the one row's door) — an ITEM, so a
    /// suggestion that clears between the tap and the present raises nothing
    /// rather than an empty sheet (review, 2026-09-25).
    @State private var asked: AskedPair?
    /// What the row body reads per contact, computed ONCE in `refresh()` so a
    /// row carries values and never walks its identities per render (§626).
    @State private var extras: [String: RowExtras] = [:]

    struct AskedPair: Identifiable {
        let link: ContactLink
        let a: Contact
        let b: Contact
        var id: String { link.pairKey }
    }

    struct RowExtras {
        let arrival: TimeInterval?
        /// The row's line — computed once, never per render (§626).
        let line: String?
    }
    /// The wave this list stands on (`LeadCycle`'s rule): a contact whose
    /// saved `addedAt` is later than this AND fresh turns its face once. Set
    /// at the first refresh, so the book you open to is at rest and only a
    /// contact saved while you look cycles.
    @State private var waveAt: TimeInterval?

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s6) {
            if query.isEmpty {
                // Faces, then the page's one act as your reply (owner,
                // 2026-12-24, "All four"): New left the row of faces.
                VStack(alignment: .trailing, spacing: DS.Space.s3) {
                    if hasRecent { faces }
                    DSReplyActs(acts: [.init(String(localized: "New contact"), act: onNew)])
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            if !query.isEmpty, let resolved {
                resolverBlock(resolved)
            }
            if query.isEmpty, scope.name == nil, let suggestion,
               let a = Self.party(forKey: suggestion.a),
               let b = Self.party(forKey: suggestion.b) {
                suggestionRow(suggestion, a: a, b: b)
            }
            if query.isEmpty, scopes.count > 2, !DSScopeDock<AddressScope>.atBottom(sizeClass) {
                DSScopeTiles(sections: scopes, active: scope, strip: true) { picked in
                    withAnimation(DS.Motion.standard) { scope = picked }
                }
            }
            if contacts.isEmpty {
                DSEmptyState(headline: DSProse.text("Nobody here yet"),
                             words: Text("Follow an address or account, or connect Contacts."),
                             scale: .list(rows: 4))
                    .padding(.vertical, DS.Space.s4)
            } else if shown.isEmpty, resolved == nil {
                // A resolved row IS the answer to the query; "No match"
                // under it would say the opposite in the same frame.
                DSEmptyState(headline: DSProse.text("No match"),
                             words: Text("Nobody matches that."),
                             scale: .list(rows: 2))
                    .padding(.vertical, DS.Space.s4)
            } else {
                list
            }
        }
        // The index is rebuilt on appear, never in a body (§628). It reads
        // the stores and the ledger only — no network.
        .task { await refresh() }
        .onChange(of: scopes, initial: true) { _, held in onScopes(held) }
        // The resolver, debounced behind the typing: one web3.bio ask per
        // settled query, only for a query SHAPED like an address, a name or
        // a handle, and only when nobody here already carries it.
        .task(id: query) {
            resolved = nil; resolvedWithYou = []
            let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard Self.resolvable(q) else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            guard let hit = await Self.resolve(q), !Task.isCancelled,
                  !contacts.contains(where: { c in hit.keys.contains { c.has($0) } }) else { return }
            resolvedWithYou = ContactSheet.things(for: hit.contact, context: modelContext, limit: 3)
            resolved = hit
        }
        .dsNameAlert("Name this address", isPresented: $naming, text: $draft, prompt: "Name (e.g. Mom)",
                     message: Text("Stays with this address. Blank clears it."),
                     save: {
            guard let address = namingAddress else { return }
            AddressBook.shared.setName(draft, for: address)
            Task { @MainActor in await AddressKind.detect(address) }
            CounterpartyRetitle.applyCurrentName(for: address, in: modelContext)
            resolved = nil
            Task { await refresh() }
        })
        .dsOneSheet(item: $askingWho, pushes: { _ in inSheetStack }) { who in
            AddToContactTray(address: who.address) { naming = true }
                .environment(chrome)
                .onDisappear {
                    resolved = nil
                    Task { await refresh() }
                }
        }
        .dsOneSheet(item: $opened, pushes: { _ in inSheetStack }) { contact in
            ContactSheet(contact: contact) { Task { await refresh() } }
                .dsReadSheet()
        }
        .dsOneSheet(item: $asked, pushes: { _ in inSheetStack }) { pair in
            SamePersonSheet(a: pair.a, b: pair.b, whereA: Self.where(pair.a, pair.link),
                            whereB: Self.where(pair.b, pair.link), verdict: verdict) {
                ContactLinksStore.shared.confirm(pair.link.a, pair.link.b)
                asked = nil
                Task { await refresh() }
            } no: {
                ContactLinksStore.shared.decline(pair.link.a, pair.link.b)
                asked = nil
                Task { await refresh() }
            }
            .dsReadSheet()
        }
    }

    private func refresh() async {
        if waveAt == nil { waveAt = Date.timeIntervalSinceReferenceDate }
        // You are not an address you deal with (`ContactIndexSources.isYours`):
        // Manage holds your accounts, and a sheet offering to unfollow
        // yourself is a dead verb.
        // Who you deal with, and nothing of yours (prd §1392).
        contacts = ContactIndexSources.rebuild(context: modelContext)
            .filter(ContactIndexSources.isListed)
        extras = Dictionary(uniqueKeysWithValues: contacts.map {
            ($0.id, RowExtras(arrival: Self.arrival(of: $0),
                              line: Self.line(of: $0)))
        })
        // Known means a contact on THIS list: yours are built but hidden
        // (`isYours`), so a suggestion between your own accounts is never
        // offered; and two ends one contact already holds ask nothing.
        let next = ContactSuggest.next(in: ContactLinksStore.shared.ledger,
                                       known: { key in
                                           ContactIndexSources.contact(forKey: key)
                                               .map { !ContactIndexSources.isYours($0) } ?? false
                                       },
                                       joinable: Self.joinable,
                                       apart: { x, y in
                                           ContactIndexSources.contact(forKey: x)?.id
                                               != ContactIndexSources.contact(forKey: y)?.id
                                       })
        if next?.pairKey != suggestion?.pairKey { verdict = nil }
        suggestion = next
        guard let next, verdict == nil,
              let a = Self.party(forKey: next.a),
              let b = Self.party(forKey: next.b) else { return }
        // The model's sentence, on the phone, from public words only (§916
        // section 3): the names and the handles, never a number or a mailbox.
        // Names and human handles only — a hex address is
        // noise to a language model (measured: it called one "a random
        // string"), and a mailbox is not public. Only a YES is drawn: a
        // model's doubt is not a fact the row can stand on (§632).
        // A joinable end's name IS its mailbox (prd §1025), so a name with
        // an `@` is never handed over, and an end with nothing public left
        // asks the model nothing.
        let describe = { (c: Contact) in
            ((c.name.contains("@") ? [] : [c.name]) + c.identities
                .filter { [.bluesky, .github, .ens, .basename, .linea, .lens, .worldApp].contains($0.kind) }
                .map { ContactSheet.service($0.kind) + " " + $0.label })
                .joined(separator: ", ")
        }
        guard !describe(a).isEmpty, !describe(b).isEmpty else { return }
        if let answer = await ContactVerdictModel.judge(describe(a), describe(b)), answer.samePerson {
            verdict = answer.because
        }
    }

    // MARK: - The suggestion

    /// "Same person?" — ONE row in the list's own anatomy (the design pass,
    /// 2026-09-25): the two faces overlapped as the lead, the question as the
    /// title, where each end lives as the line. The tap opens
    /// `SamePersonSheet`, which holds the model's line and the two answers.
    /// It was four rows of doors before anybody appeared; now it is a row.
    private func suggestionRow(_ link: ContactLink, a: Contact, b: Contact) -> some View {
        Button {
            asked = AskedPair(link: link, a: a, b: b)
        } label: {
            HStack(spacing: DS.Space.s3) {
                PairFace(a: a, b: b)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Same person?")
                        .dsText(.body20).foregroundStyle(DS.textPrimary).lineLimit(1)
                    Text("\(Self.where(a, link)) · \(Self.where(b, link))")
                        .dsText(.subhead15).foregroundStyle(DS.textTertiary).lineLimit(1)
                }
                Spacer(minLength: DS.Space.s2)
                DSPushRowTrail()
            }
            .frame(minHeight: Self.rowPitch)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .dsListRow()
    }

    /// An identity that may join a contact without being a row of its own —
    /// a mail sender's address the inbox offered beside a card (prd §1025).
    static func joinable(_ key: String) -> Bool {
        key.hasPrefix(Identity.Kind.email.prefix) && ContactIndexSources.contact(forKey: key) == nil
    }

    /// One end of a suggestion as the row draws it: its contact, or — for a
    /// joinable address — a contact of that address alone.
    static func party(forKey key: String) -> Contact? {
        if let contact = ContactIndexSources.contact(forKey: key) { return contact }
        guard joinable(key), let identity = Identity.parse(key: key) else { return nil }
        return Contact(id: key, name: identity.body, kind: .person, identities: [identity],
                       avatar: nil, lastActedAt: nil, lastThing: nil, keywords: [])
    }

    /// "Nils on Bluesky" — the name and the service of the end the link names.
    private static func `where`(_ c: Contact, _ link: ContactLink) -> String {
        let end = c.identities.first { $0.key == link.a || $0.key == link.b } ?? c.lead
        return String(localized: "\(c.name) on \(ContactSheet.service(end.kind))")
    }

    // MARK: - The resolver (2026-09-25)

    /// What a search resolved to when nobody here matched: the row the
    /// person would get by following or naming it, drawn BEFORE they do.
    struct Resolved: Equatable {
        let query: String
        /// Lowercased hex when the query is or resolves to an address.
        let address: String?
        let name: String
        let identities: [Identity]
        let avatar: String?

        /// Every key this answer stands for, so a contact carrying any of
        /// them suppresses the row.
        var keys: [String] { identities.map(\.key) }

        /// A value `ContactFace` and `ContactSheet.things` can read.
        var contact: Contact {
            Contact(id: identities.first?.key ?? query, name: name, kind: .person,
                    identities: identities, avatar: avatar, lastActedAt: nil,
                    lastThing: nil, keywords: [])
        }
        /// Whether the name is a real one or the address's own tail.
        var isNamed: Bool { !AddressTail.isTail(name) }
    }

    /// A query worth asking about: a hex address, or a dotted name with no
    /// spaces. A person's name is not — that is the filter's job, and
    /// web3.bio would 404 on it every keystroke. Nor is an `@handle`: it
    /// asked web3.bio for a Farcaster name until the seat was retired
    /// (prd §1110).
    static func resolvable(_ q: String) -> Bool {
        if ENS.isHexAddress(q) { return true }
        // `@bob` is zk.money's spelling of bob.zk.money (prd §1767).
        if ZkMoneyWire.atTag(q) != nil { return true }
        guard !q.contains(" "), q.count >= 3, !q.hasPrefix("@") else { return false }
        return q.contains(".") && !q.hasPrefix(".") && !q.hasSuffix(".")
    }

    /// One web3.bio ask (`Web3Bio.lookup`, cached per launch, demo-gated
    /// inside). An address answers even when web3.bio holds nothing for it:
    /// a pasted address is still a row to name or follow. A name or handle
    /// that web3.bio does not know answers nil — there is nothing honest
    /// to draw for it (§83).
    @MainActor
    static func resolve(_ q: String) async -> Resolved? {
        if ENS.isHexAddress(q) {
            let address = q.lowercased()
            let records = await Web3Bio.names(for: address)
            var identities = [Identity.make(.wallet, address)]
            identities += records.compactMap(identity(for:))
            let named = identities.first { $0.kind.isNameService }?.body
                ?? records.compactMap(\.displayName).first
            return Resolved(query: q, address: address, name: named ?? WalletStore.shortAddress(address),
                            identities: identities, avatar: records.compactMap(\.avatar).first)
        }
        // **A zk.money TAG IS FOUND ON CHAIN (prd §1767).** web3.bio does not
        // know the tags, so a search for one found nobody. The name registry
        // says whether the tag is taken; a taken one is a person to save and
        // to pay. It carries no address: the wallet behind a tag is private,
        // and a payment goes to a fresh address its resolver proves.
        if let tag = ZkMoneyWire.atTag(q) ?? ZkMoneyWire.tag(q).map(ZkMoneyWire.display) {
            guard let bare = ZkMoneyWire.tag(tag), await ZkMoney.resolve(tag: bare) != nil else { return nil }
            return Resolved(query: q, address: nil, name: tag, identities: [Identity.make(.zkMoney, tag)], avatar: nil)
        }
        guard case .records(let records) = await Web3Bio.lookup(q), !records.isEmpty else { return nil }
        // An ENS name's address is the chain's, never web3.bio's (prd §1629):
        // web3.bio named ENSv2 names at their outdated address.
        let address = NameResolve.family(of: q) == .ens
            ? await ENS.resolve(q)
            : Web3Bio.forwardAddress(records, for: q)
        var identities: [Identity] = []
        if let address, ENS.isHexAddress(address) {
            identities.append(Identity.make(.wallet, address))
            identities += Web3Bio.names(records, ownedBy: address).compactMap(identity(for:))
        }
        let own = Identity.Kind.classify(primaryName: q).map { Identity.make($0, q) }
        if let own, !identities.contains(where: { $0.key == own.key }) { identities.append(own) }
        guard !identities.isEmpty else { return nil }
        return Resolved(query: q, address: address.flatMap { ENS.isHexAddress($0) ? $0.lowercased() : nil },
                        name: q.lowercased(), identities: identities,
                        avatar: records.compactMap(\.avatar).first)
    }

    /// A web3.bio record as an identity, by platform.
    private static func identity(for record: Web3Bio.Record) -> Identity? {
        switch record.platform {
        case .ens:       return Identity.make(.ens, record.identity)
        case .basenames: return Identity.make(.basename, record.identity)
        case .linea:     return Identity.make(.linea, record.identity)
        case .lens:      return Identity.make(.lens, record.identity)
        case .sns, .ethereum, .solana: return nil
        }
    }

    /// The resolved row: the face and the name in the list's own anatomy,
    /// with what web3.bio knows as its line; then its doors as rows (§746);
    /// then the newest things the corpus already holds with it.
    @ViewBuilder
    private func resolverBlock(_ hit: Resolved) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            groupWord(Text("Not in your addresses"))
            HStack(spacing: DS.Space.s3) {
                ContactFace(contact: hit.contact, size: DS.Face.list)
                Text(hit.name).dsText(.body20).foregroundStyle(DS.textPrimary).lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: DS.Space.s2)
                trail(Self.line(of: hit.contact))
            }
            .frame(minHeight: Self.rowPitch)
            .dsListRow()
            VStack(spacing: 0) {
                if WalletHere.isOn, let address = hit.address {
                    DSDoorRow(icon: "eye", title: Text("Follow \(hit.name)")) { follow(hit, address: address) }
                }
                // A tag found is someone to pay, saved or not (prd §1767):
                // Send opens on Ethereum with the tag in To. This is the
                // page, not a card, so nothing is closing under Move.
                if WalletHere.isOn, YourAccountDemo.shownAddress != nil,
                   let tag = hit.identities.first(where: { $0.kind == .zkMoney })?.body {
                    DSDoorRow(icon: "paperplane", title: Text("Pay \(hit.name)")) {
                        chrome.moveDraft = MoveSentence.sendDraft(to: tag, on: YourAccountOp.ethereum)
                        chrome.moveTray = true
                    }
                }
                DSDoorRow(icon: "person.crop.circle.badge.plus", label: "Add to Addresses") { add(hit) }
            }
            if !resolvedWithYou.isEmpty {
                Text("With you").dsText(.heading20).foregroundStyle(DS.textPrimary)
                    .padding(.top, DS.Space.s3)
                ForEach(resolvedWithYou) { row in
                    HStack(spacing: DS.Space.s3) {
                        BridgeIcon(name: row.source, size: DS.Face.row, circular: true)
                        Text(row.title).dsText(.body20).foregroundStyle(DS.textPrimary).lineLimit(1)
                        Spacer(minLength: DS.Space.s2)
                        Text(row.when.formatted(date: .abbreviated, time: .omitted))
                            .dsText(.subhead15).foregroundStyle(DS.textTertiary)
                    }
                    .frame(minHeight: DSFeed.headHeight)
                    .dsListRow()
                }
            }
        }
    }

    /// Follow, from the search — the same choke point every door funnels
    /// through (`WalletStore.outcome(ofAdding:)`), worded as a social
    /// profile's door words it: the cap still NAMES the wallet (§170).
    private func follow(_ hit: Resolved, address: String) {
        let label = hit.isNamed ? hit.name : ""
        switch WalletStore.shared.outcome(ofAdding: address, label: label) {
        case .added:
            bridges.reconcileWalletSeats()
            chrome.flash(String(localized: "Following"), detail: hit.name, tone: .success)
        case .limitReached:
            if hit.isNamed { AddressBook.shared.setName(hit.name, for: address, kind: .wallet) }
            chrome.flash(String(localized: "Saved to Addresses"), detail: String(localized: "\(hit.name). You already follow \(WalletStore.watchLimit)"))
        case .alreadyWatching, .invalid:
            chrome.flash(String(localized: "Already following"), detail: hit.name)
        }
        resolved = nil
        Task { await refresh() }
    }

    /// Name a wallet: who is it, when there is anyone to pick (§1775's tray,
    /// prd §1967), else the naming alert at once.
    private func name(_ address: String) {
        namingAddress = address; draft = ""
        if AddToContact.asks(for: address) { askingWho = WhoIs(address: address) } else { naming = true }
    }

    /// Add to Addresses (spec section 2.6): a named address lands in the
    /// wallet book under its name; a bare address asks for one; a handle
    /// with no address is saved by hand (`ContactBook`).
    private func add(_ hit: Resolved) {
        if let address = hit.address {
            guard hit.isNamed else {
                name(address)
                return
            }
            AddressBook.shared.setName(hit.name, for: address, kind: .wallet)
            Task { @MainActor in await AddressKind.detect(address) }
        } else if let own = hit.identities.first {
            ContactBook.shared.save(own, name: hit.name)
        }
        chrome.flash(String(localized: "Saved to Addresses"), detail: hit.name, tone: .success)
        resolved = nil
        Task { await refresh() }
    }

    // MARK: - Scopes

    /// The dock's categories that hold at least one contact — plus All —
    /// A–Z, as the Accounts screen's strip orders them (user, 2026-09-25:
    /// "alphabetized like they are in the rest of the pages"). Fewer than
    /// three draws no strip.
    private var scopes: [AddressScope] {
        let held = Set(contacts.flatMap(\.categories))
        return [AddressScope(name: nil)]
            // The person's category order (prd §1050j), as every glass
            // category bar reads it, not A to Z.
            + CategoryOrder.sorted(BridgeCatalog.categories.map(\.name).filter { held.contains($0) })
                .map { AddressScope(name: $0) }
    }

    /// The rows on screen: the chip's category, then the query, folded over
    /// case and diacritics and matched against the name and every identity.
    private var shown: [Contact] {
        let needle = Self.fold(query)
        return contacts.filter { contact in
            if let name = scope.name, !contact.categories.contains(name) { return false }
            guard !needle.isEmpty else { return true }
            if Self.fold(contact.name).contains(needle) { return true }
            if contact.identities.contains(where: {
                Self.fold($0.label).contains(needle) || Self.fold($0.body).contains(needle)
            }) { return true }
            // What no row draws but a search may hit: a card's company and
            // role, a wallet entry's note (2026-09-25).
            return contact.keywords.contains { Self.fold($0).contains(needle) }
        }
    }

    static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: .current)
    }

    /// One row's height: the 44pt head and 4pt of air either side, every
    /// list's pitch (prd §1496; it was 56 for 36pt faces, which are 30 since
    /// §1071, so the faces still stand apart).
    static let rowPitch: CGFloat = DSFeed.headHeight + 2 * FeedScreen.rowAir

    // MARK: - The faces

    /// **RECENT IS A ROW OF FACES (owner, 2026-12-21).** It was eight rows
    /// whose names all came again under their letters. Whoever you last
    /// dealt with, newest first; the row runs past the screen's edge, so it
    /// is seen to scroll. New is the reply under it since 2026-12-24.
    private var recent: [Contact] {
        shown.filter { ($0.lastActedAt ?? .distantPast) > Date.now.addingTimeInterval(-30 * 86400) }
            .sorted { ($0.lastActedAt ?? .distantPast) > ($1.lastActedAt ?? .distantPast) }
    }

    /// With nobody recent the row is not drawn: New was its one sure disc.
    private var hasRecent: Bool { !recent.isEmpty }

    private var faces: some View {
        let recent = recent
        return ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 0) {
                ForEach(recent, id: \.recentKey) { contact in
                    faceTile(Text(contact.name), spoken: Text(contact.name), action: { open(contact) }) {
                        ContactFace(contact: contact, size: DS.Face.shelf)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        // The first disc stands on the rows' own column, the row on the glass's
        // edges: out past the page's margin, and back in by it.
        .contentMargins(.horizontal, DS.Space.s4 - Self.faceAir, for: .scrollContent)
        .padding(.horizontal, -DS.Space.s4)
        // The Add thread's swipe back is not this row's scroll.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { chrome.sidewaysFrame = $0 }
        .onDisappear { chrome.sidewaysFrame = .zero }
    }

    /// The air either side of a face in its tile, for the name under it.
    private static let faceAir: CGFloat = DS.Space.s3

    private func faceTile<Face: View>(_ name: Text, spoken: Text, action: @escaping () -> Void,
                                      @ViewBuilder face: () -> Face) -> some View {
        Button {
            DSHaptic.tap()
            action()
        } label: {
            VStack(spacing: DS.Space.s2) {
                face()
                name.dsText(.subhead15).foregroundStyle(DS.textPrimary).lineLimit(1)
                    .padding(.horizontal, DS.Space.hair)
            }
            .frame(width: DS.Face.shelf + 2 * Self.faceAir)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressSpring())
        .dsHover()
        .accessibilityLabel(spoken)
    }

    // MARK: - The list

    /// **EVERYONE, A–Z, ONE LINE EACH (owner, 2026-12-21).** No letter heads:
    /// a word at 24pt over one or two rows was most of the page. The wallets
    /// nobody has named keep their own group at the end, under a word that
    /// says it is a to-do. A search draws them all flat, and a row that
    /// matched on an address rather than its name says which (`matchedLine`).
    private var list: some View {
        let needle = Self.fold(query)
        let rows = Self.filed(shown)
        let unnamed = needle.isEmpty ? rows.filter(\.isUnnamed) : []
        return LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(needle.isEmpty ? rows.filter { !$0.isUnnamed } : rows) { contact in
                row(contact, matched: Self.matchedLine(contact, needle: needle))
            }
            if !unnamed.isEmpty {
                groupWord(Text("Not named yet"))
                ForEach(unnamed) { contact in row(contact) }
            }
        }
        // The wave the list stands on, for `faceCycle` (§901's rule, a
        // contact's saved date in place of a thing's arrival).
        .environment(\.feedWaveAt, waveAt)
        // **ONE BUBBLE (owner, 2026-12-24, "All four"),** as every list
        // that does not run by date is: the words keep their column and the
        // bubble reaches past it.
        .padding(.vertical, DS.Space.s2)
        .padding(.horizontal, DS.Space.s4)
        .background(DSBubble.news, in: DSBubble.told())
        .padding(.horizontal, -DS.Space.s4)
    }

    /// A–Z, a name that starts with a digit or a symbol after the letters,
    /// and the unnamed last: Apple's own order.
    static func filed(_ rows: [Contact]) -> [Contact] {
        let rank: (Contact) -> Int = { $0.isUnnamed ? 2 : ($0.name.first?.isLetter == true ? 0 : 1) }
        return rows.sorted { l, r in
            let (rl, rr) = (rank(l), rank(r))
            return rl != rr ? rl < rr : l.name.localizedStandardCompare(r.name) == .orderedAscending
        }
    }

    /// A group's word, the Feed's own (`DSGroupHeader`'s rung and inset,
    /// prd §1387).
    private func groupWord(_ word: Text) -> some View {
        word
            .dsText(.heading24)
            .foregroundStyle(DS.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, DS.Space.s6)
            .padding(.bottom, DS.Space.s1)
            .accessibilityAddTraits(.isHeader)
    }

    /// While searching: the identity or keyword the query hit when the NAME
    /// did not — "why is this row here". Nil when the name itself matches,
    /// so a row found by name keeps its own line.
    static func matchedLine(_ contact: Contact, needle: String) -> String? {
        guard !needle.isEmpty, !fold(contact.name).contains(needle) else { return nil }
        if let hit = contact.identities.first(where: {
            fold($0.label).contains(needle) || fold($0.body).contains(needle)
        }) {
            return hit.kind == .contact ? nil : hit.label
        }
        return contact.keywords.first { fold($0).contains(needle) }
    }

    /// The row's line: the newest thing from or about them, else the
    /// addresses they carry that the name does not already say (never a
    /// card ref, never the name itself), at most three. Nil draws one line.
    static func line(of contact: Contact) -> String? {
        // **THE LINE SAYS WHO, NEVER WHAT MOVED (prd §1392; the 2026-08-21
        // rule: no balances in the address book).** The newest thing read
        // "Sent 0.15 ETH to Sam" under every row, a ledger wearing faces;
        // the line is the contact's identities, a biller's how it bills.
        if contact.lead.kind == .biller { return billerLine(contact) }
        let labels = contact.identities
            .filter { $0.kind != .contact
                   && fold($0.label) != fold(contact.name) && fold($0.body) != fold(contact.name) }
            .map(\.label)
        return labels.isEmpty ? nil : labels.prefix(3).joined(separator: " · ")
    }

    /// "Monthly · Renews October 29": the cadence and the next date, the
    /// facts `BillerFacts` leads with, and no amount.
    static func billerLine(_ contact: Contact) -> String? {
        guard let biller = BillersSource.byKey[contact.lead.key] else { return nil }
        var parts: [String] = []
        if let cadence = BillerFacts.cadenceWord(biller.item.cadenceDays) { parts.append(cadence) }
        if let next = biller.item.next {
            let date = next.formatted(.dateTime.month(.wide).day())
            parts.append(biller.subscription ? String(localized: "Renews \(date)")
                                             : String(localized: "Next \(date)"))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// When this contact was SAVED by hand, in `LeadCycle`'s clock: a
    /// `ContactBook` entry (only the person writes that store), or a wallet
    /// book entry with NO provenance — a seat's own naming carries one
    /// (`setName(provenance:)`), and a seat's sweep is not you adding
    /// somebody. Nil for every seat-fed row, which never cycles.
    static func arrival(of contact: Contact) -> TimeInterval? {
        var latest: Date?
        for identity in contact.identities {
            if let saved = ContactBook.shared.entries[identity.key]?.addedAt {
                latest = max(latest ?? .distantPast, saved)
            } else if identity.kind == .wallet,
                      let entry = AddressBook.shared.entry(for: identity.body),
                      entry.provenance == nil {
                latest = max(latest ?? .distantPast, entry.addedAt)
            }
        }
        return latest?.timeIntervalSinceReferenceDate
    }

    /// A biller that is a subscription opens the Wallet's sheet for it, the
    /// one page about what it charges (prd §1114); a moving bill, which the
    /// Subscriptions tile does not list, keeps its own page here, and so does
    /// everyone else.
    private func open(_ contact: Contact) {
        if contact.lead.kind == .biller,
           let biller = BillersSource.byKey[contact.lead.key], biller.subscription {
            if let openPlan {
                openPlan(biller.id)
            } else {
                route.path = []
                chrome.open(.plan(biller.id))
            }
        } else {
            opened = contact
        }
    }

    private func row(_ contact: Contact, matched: String? = nil) -> some View {
        Button {
            open(contact)
        } label: {
            HStack(spacing: DS.Space.s3) {
                ContactFace(contact: contact, size: DS.Face.list)
                    // A contact you just saved turns its face to its dock
                    // category's glyph and back, once (§901's cycle, the
                    // Addresses caller — see `LeadCycle`).
                    .faceCycle(category: contact.categories.first,
                               arrival: extras[contact.id]?.arrival,
                               fact: contact.name, size: DS.Face.list)
                // An auto-name (`…44b1`) is not a name, so it wears the
                // secondary ink.
                Text(contact.name)
                    .dsText(.body20)
                    .foregroundStyle(contact.isUnnamed ? DS.textSecondary : DS.textPrimary)
                    .lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: DS.Space.s2)
                if contact.isUnnamed, let address = contact.identities.first(where: { $0.kind == .wallet })?.body {
                    // The verb IS the row's trailing fact (§746's `init(verb:)`
                    // shape): every unnamed wallet carries its own `Name`, so
                    // the group is the nudge and no row above the list is.
                    Button {
                        name(address)
                    } label: {
                        Text("Name")
                            .dsText(.body20)
                            .foregroundStyle(DS.pickInk)
                            .frame(minHeight: DS.Hit.min)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                    .dsHover()
                } else {
                    trail(matched ?? extras[contact.id]?.line)
                }
            }
            .frame(minHeight: Self.rowPitch)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .dsListRow()
    }

    /// What a row is reached at, quiet at its end.
    @ViewBuilder
    private func trail(_ words: String?) -> some View {
        if let words {
            Text(words)
                .dsText(.subhead15)
                .foregroundStyle(DS.textTertiary)
                .lineLimit(1)
        }
    }
}

extension AddressesSection {
    /// The ground a pinned head and a mark's ring are cut from: the page's
    /// own colour — or NOTHING over a photo theme, where a flat band would be
    /// a plate on the person's picture (§782; review, 2026-09-25). A head
    /// over a photo pins transparent, and the rows show through it.
    static var ground: Color {
        ThemeStore.shared.backgroundPhoto == nil ? DS.page : .clear
    }
}

/// Two faces overlapped in one 36pt lead — the "Same person?" row's lead.
private struct PairFace: View {
    let a: Contact
    let b: Contact

    var body: some View {
        // `badge` (20pt) on the 36pt seat: the two faces sit corner to corner
        // with a 4pt overlap, so both read as faces — at `row` the second
        // covered most of the first (measured on the sim, 2026-09-25).
        ZStack(alignment: .topLeading) {
            ContactFace(contact: a, size: DS.Face.badge)
            ContactFace(contact: b, size: DS.Face.badge)
                .padding(DS.Space.hair)
                .background(Circle().fill(AddressesSection.ground))
                .offset(x: DS.Face.list - DS.Face.badge - 2, y: DS.Face.list - DS.Face.badge - 2)
        }
        .frame(width: DS.Face.list, height: DS.Face.list, alignment: .topLeading)
    }
}

/// The "Same person?" sheet: the two faces, where each lives, the model's
/// line when the phone gave one, and the two answers as rows (§746). Yes is
/// a verified edge you made; No is remembered forever for the pair.
private struct SamePersonSheet: View {
    let a: Contact
    let b: Contact
    let whereA: String
    let whereB: String
    let verdict: String?
    let yes: () -> Void
    let no: () -> Void

    var body: some View {
        // A ScrollView wearing the page ground, `ContactSheet`'s own shape: a
        // bare stack covered only itself, and the sheet's grey material showed
        // through beneath it (measured on the sim, 2026-09-25).
        ScrollView {
        VStack(alignment: .leading, spacing: DS.Space.s6) {
            HStack(spacing: DS.Space.s4) {
                ContactFace(contact: a, size: DS.Face.profile)
                ContactFace(contact: b, size: DS.Face.profile)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, DS.Space.s6)
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text("Same person?").dsText(.heading24).foregroundStyle(DS.textPrimary)
                // Each side says WHERE it is ("Nils on Bluesky and Nils on
                // Farcaster"): two bare names were the same word twice.
                Text("\(whereA) and \(whereB)")
                    .dsText(.body20).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let verdict {
                    Text(verdict).dsText(.subhead15).foregroundStyle(DS.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(spacing: DS.Space.s1) {
                DSDoorRow(icon: "checkmark.circle", label: "Yes, same person", act: yes)
                DSDoorRow(icon: "xmark.circle", label: "No", act: no)
            }
        }
        .padding(.horizontal, DS.Space.s4)
        .padding(.bottom, DS.Space.s8)
        .frame(maxWidth: .infinity, alignment: .leading)
        }
        .dsPageBackground()
    }
}

/// nil is All; otherwise a `BridgeCatalog.categories` name. The Accounts
/// screen's `CatalogScope`, one type over, for the same reasons it gives.
private extension Contact {
    /// A Recent row's identity — the contact's id in the Recent group's own
    /// namespace, so the same contact under its letter is a different row.
    var recentKey: String { "recent:" + id }
}

struct AddressScope: DSTileScope {
    let name: String?
    var id: String { name ?? "\u{1}all" }
    var label: String { name ?? String(localized: "All") }
    var glyph: String { CategoryFold.glyph(for: name ?? "All") }
    var summary: String { name ?? String(localized: "Everyone") }
}

extension Contact {
    /// The dock categories this contact stands in — one per identity kind.
    var categories: [String] {
        var out: [String] = []
        for identity in identities {
            let category: String
            switch identity.kind {
            case .wallet, .ens, .basename, .linea, .lens, .worldApp, .zkMoney: category = "Wallet"
            // A biller files where the app it bills for lives (prd §1106a).
            case .biller: category = BillersSource.category(ofMerchant: identity.body)
            case .bluesky:                                           category = "Social"
            case .github:                                            category = RoomAccounts.workRoom
            // Contacts and mail are Social's (2026-10-30, 2026-12-05).
            case .contact, .email:                                   category = "Social"
            case .feed:                                              category = "Media"   // Reading folded in, §1204
            }
            if !out.contains(category) { out.append(category) }
        }
        return out
    }
}

/// The contact's face: the avatar a seat holds, the wallet's identicon, or
/// the monogram — `AddressMark`'s own rules, through a synthesized book entry
/// so every face in the app is drawn by one view.
struct ContactFace: View {
    let contact: Contact
    var size: CGFloat = DS.Face.list
    @Environment(\.modelContext) private var modelContext
    /// The card's own photo (`ContactsIngest.healPhotos` lands the Contacts
    /// thumbnail on the thing) — read for the row on screen, decoded off
    /// main, cached by card (2026-09-25). The book already held the one
    /// picture that tells people apart, and the list drew initials over it.
    @State private var photo: UIImage?

    var body: some View {
        face.background(photoTask)
    }

    @ViewBuilder private var face: some View {
        // A wallet keeps its identicon and a contract, Safe or key its
        // glyph (`AddressMark`'s rules); everybody else with no picture
        // wears their INITIALS in the ring — forty identical grey
        // silhouettes told nobody apart (the design pass, 2026-09-25;
        // §753's rule for a face with no picture).
        if contact.kind != .person || contact.lead.kind == .wallet,
           let mark = SubscriptionFace.mark(for: contact.name) {
            // A company wears its own mark when the app knows it (prd §1106,
            // widened by §1205 from billers to every one that is not a
            // person, and to an address named for one — an exchange's deposit
            // wallet, a router, a card's Safe), as the
            // Subscriptions tile's face does; else the rules below.
            BridgeIcon(name: mark, size: size, circular: true)
        } else if let photo {
            Image(uiImage: photo)
                .resizable().scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
                .transition(.opacity)
        } else if contact.avatar == nil, contact.lead.kind != .wallet,
           contact.kind == .person || contact.kind == .organization || contact.kind == .publication {
            Circle()
                .fill(DS.fillFaint)
                .frame(width: size, height: size)
                .overlay {
                    Text(Self.initials(contact.name))
                        .dsMarkGlyph(size, rounded: true)
                        .foregroundStyle(DS.textSecondary)
                }
        } else {
            AddressMark(entry: entry, size: size)
        }
    }

    /// The photo, for a contact led by a card: cached by card key, else one
    /// fetch by the card's own ref and a decode off the main thread. A row
    /// met by scrolling pays this once; a row with no card pays nothing.
    private var photoTask: some View {
        EmptyView().task(id: contact.id) {
            guard contact.lead.kind == .contact else { return }
            let key = contact.lead.key
            if let hit = Self.photos.object(forKey: key as NSString) { photo = hit; return }
            guard let ref = ContactIndexSources.cardRef(forKey: key) else { return }
            var d = FetchDescriptor<Thing>(predicate: #Predicate { $0.sourceRef == ref && $0.source == "Contacts" })
            d.fetchLimit = 1
            guard let data = (try? modelContext.fetch(d))?.first?.previewImageData, !data.isEmpty else { return }
            let decoded = await Task.detached(priority: .utility) { UIImage(data: data)?.preparingForDisplay() }.value
            guard let decoded, !Task.isCancelled else { return }
            Self.photos.setObject(decoded, forKey: key as NSString)
            withAnimation(DS.Motion.standard) { photo = decoded }
        }
    }
    private static let photos = NSCache<NSString, UIImage>()

    /// Up to two initials: the first letters of the first two words, or
    /// the first letter alone for a handle or a one-word name.
    static func initials(_ name: String) -> String {
        let words = name.split(whereSeparator: { $0 == " " || $0 == "-" }).prefix(2)
        let letters = words.compactMap { $0.first(where: \.isLetter) }.map { String($0).uppercased() }
        return letters.isEmpty ? "#" : letters.joined()
    }

    private var entry: AddressBook.Entry {
        var kind: AddressBook.Kind
        switch contact.lead.kind {
        case .wallet, .ens, .basename, .linea, .lens, .worldApp:
            switch contact.kind {
            case .contract:     kind = .contract
            case .safe:         kind = .safe
            case .smartAccount: kind = .smartAccount
            case .key:          kind = .key
            default:            kind = .wallet
            }
        case .contact: kind = .contact
        default:       kind = .social
        }
        let wallet = contact.identities.first { $0.kind == .wallet }?.body ?? contact.lead.body
        var entry = AddressBook.Entry(address: wallet, name: contact.name, addedAt: .now, kind: kind)
        entry.avatarURL = contact.avatar
        return entry
    }
}

// MARK: - The sheet (section 1: identities as doors)

/// One contact: face, name, then every address as a row
/// with no section word above them (user, 2026-09-25) — each a door where the
/// app has one (the address card, the person's room, a profile page, a feed),
/// each line saying HOW the app knows it: verified, you confirmed, from their
/// contact card. "With you" (the things across the corpus) is the next pass.
struct ContactSheet: View {
    /// Inside a sheet's stack the next step pushes (prd §1238).
    @Environment(\.dsInSheetStack) private var inSheetStack
    let contact: Contact
    /// Called after a change this sheet made (a rename, an unfollow) so the
    /// list behind it rebuilds; the sheet dismisses itself on those.
    var onChanged: (() -> Void)? = nil
    /// False where this sheet rises over another (a transfer's): Move cannot
    /// rise under a sheet still standing, so Send and Pay are not drawn
    /// there (§83, prd §1774).
    var raisesMove = true
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(ShellChrome.self) private var chrome
    @State private var pushed: Door?
    /// "With you" (section 1): the things across the corpus that involve
    /// this contact — VALUE snapshots, never a held `[Thing]` (the liveness
    /// class in CLAUDE.md); a tap refetches by id.
    @State private var withYou: [WithYouRow] = []
    /// "Replied to you" (prd §1025): their replies to your posts, the Today
    /// widget's "who answered you" for one person. Read on open, five at most,
    /// and kept out of "With you" so no row is drawn twice.
    @State private var waiting: [WithYouRow] = []
    /// How many "With you" rows are asked for; `Show older` raises it.
    @State private var withYouLimit = 20
    @State private var openedThing: Thing?
    /// The card's reachable facts (a phone, a mailbox) for the dial — read
    /// off the Contacts thing in `.task`, never in the body (§628).
    @State private var cardPhone: String?
    @State private var cardEmail: String?
    @State private var composer: Composer?
    @State private var renaming = false
    @State private var removing = false
    @State private var draft = ""
    /// The wallets World ID's address book marks verified (prd §785): read
    /// on open, at most three, drawn as the wallet row's fact. Lapsed and
    /// absent draw nothing here — the card says the date.
    @State private var verifiedHumans: Set<String> = []

    private enum Composer: String, Identifiable {
        case messages, mail
        var id: String { rawValue }
    }

    struct WithYouRow: Identifiable, Equatable {
        let id: UUID
        let title: String
        let source: String
        let when: Date
    }

    private enum Door: Identifiable, Hashable {
        case address(AddressBook.Entry)
        var id: String {
            switch self {
            case .address(let e): return "address:\(e.address)"
            }
        }
        // A book entry is Equatable, not Hashable; the id is the identity.
        static func == (l: Door, r: Door) -> Bool { l.id == r.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    /// Pushed inside a sheet's stack (prd §1238) it brings no stack of its
    /// own; risen on its own, it does.
    var body: some View {
        // **MOVE RISES WHEN THE WHOLE SHEET HAS GONE (prd §1772).** On the
        // stack, not its first page: a wallet's card pushed over that page
        // had already made it disappear, so Send from the card closed the
        // sheet and nothing rose (seen on the simulator, 2026-11-13).
        sheetBody.onDisappear(perform: raiseMove)
    }

    private func raiseMove() {
        if let to = sending {
            sending = nil
            chrome.moveDraft = MoveSentence.sendDraft(to: to)
            chrome.moveTray = true
        } else if let tag = paying {
            paying = nil
            chrome.moveDraft = MoveSentence.sendDraft(to: tag, on: YourAccountOp.ethereum)
            chrome.moveTray = true
        }
    }

    @ViewBuilder
    private var sheetBody: some View {
        if inSheetStack {
            stackContent
        } else {
            #if targetEnvironment(macCatalyst)
            NavigationStack { stackContent }
            #else
            // Risen on its own it is a sheet, so a thing pushed from it (a
            // transfer with this person) draws the seat's back door at its
            // foot (prd §1304, §767); a bare stack left that step with none.
            NavigationStack { stackContent }
                .environment(\.dsInSheet, true)
            #endif
        }
    }

    private var stackContent: some View {
        Group {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.s6) {
                    VStack(spacing: DS.Space.s3) {
                        // Enters at the row's size and grows to its own —
                        // `AddressReveal`'s hero, for its stated reason: the
                        // zoom transition is out for sheets (§232), and a
                        // scale is the part of the flight that can be claimed
                        // honestly from here.
                        ContactFace(contact: contact, size: DS.Face.profile)
                            .addressHeroArrival(size: DS.Face.profile)
                        Text(contact.name)
                            .dsText(.heading24)
                            .foregroundStyle(DS.textPrimary)
                            .multilineTextAlignment(.center)
                        // No kind word under the name (user, 2026-09-25: "what
                        // does that even mean … his smart account presumably is
                        // in the list as wallet"): the kind shapes the face and
                        // the wallet row's own card says what the address is.
                        // No company or role either (user, same day: "that's
                        // meaningless") — they are searched, never drawn.
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, DS.Space.s6)

                    // The dial (2026-09-25): how to REACH them, as the thing
                    // sheet's own discs — Messages and Mail through the
                    // system composers (the one sanctioned write, the person
                    // taps Send), Copy where they have exactly one address.
                    // Drawn only where a disc can act (§83): no phone, no
                    // Message; the simulator has no Messages at all.
                    if !dial.isEmpty {
                        HStack(alignment: .top, spacing: DS.Space.s4 + 2) {
                            ForEach(dial, id: \.label) { disc in
                                Button(action: disc.act) {
                                    // No backing (prd §1268): the glyph pink, the
                                    // word white, as every door row's.
                                    VStack(spacing: DS.Space.s1) {
                                        Image(systemName: copied == disc.label ? "checkmark" : disc.icon)
                                            .dsGlyph(.title, weight: .regular)
                                            .foregroundStyle(DS.brandInk)
                                            .dsSymbolSwap(copied == disc.label ? "checkmark" : disc.icon)
                                            .frame(width: 52, height: 36)
                                        Text(disc.label)
                                            .dsText(.label15)
                                            .foregroundStyle(DS.textPrimary)
                                    }
                                }
                                .buttonStyle(PressSpring())
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }

                    // No section word (user, 2026-09-25: "you can't say
                    // 'identities' … doesn't even need a section descriptor"):
                    // the rows are the addresses, under the name.
                    VStack(spacing: 0) {
                        ForEach(contact.identities, id: \.key) { identity in
                            // A biller's "address" is a merchant's name, which
                            // the heading already says: it draws what it bills
                            // instead (prd §1106).
                            if identity.kind == .biller {
                                if let biller = BillersSource.byKey[identity.key] {
                                    BillerFacts(biller: biller)
                                }
                            } else {
                                identityRow(identity)
                            }
                        }
                    }
                    if !waiting.isEmpty {
                        SheetCard(name: String(localized: "Replied to you")) {
                            VStack(spacing: 0) {
                                ForEach(waiting) { row in withYouRow(row) }
                            }
                        }
                    }
                    if !withYou.isEmpty {
                        SheetCard(name: String(localized: "With you")) {
                            VStack(spacing: 0) {
                                ForEach(withYou) { row in withYouRow(row) }
                                // The door the spec named and the first pass
                                // left out: a full list stops at its cap and
                                // says so, never silently (§83).
                                if withYou.count >= withYouLimit {
                                    DSDoorRow(icon: "clock.arrow.circlepath", label: "Show older") {
                                        withYouLimit += 80
                                        let shown = Set(waiting.map(\.id))
                                        withYou = Self.things(for: contact, context: modelContext, limit: withYouLimit)
                                            .filter { !shown.contains($0.id) }
                                    }
                                }
                            }
                        }
                    }
                    // RENAME (2026-09-25) — the one verb the sheet lacked. A
                    // wallet's name goes in the wallet book and retitles its
                    // transfers; anything else the person names is a
                    // `ContactBook` save. A card's name is Apple's to change,
                    // so a card-led contact draws no row (§83).
                    // **PAY (prd §1767).** A contact with a zk.money tag is
                    // someone to pay: the verb leads the card's rows, and the
                    // tag's own row opens the same Send.
                    if let tag = contact.identities.first(where: { $0.kind == .zkMoney }), let pay = door(for: tag) {
                        DSDoorRow(icon: "paperplane", label: "Pay") { pay() }
                    }
                    if contact.lead.kind != .contact {
                        DSDoorRow(icon: "character.cursor.ibeam", label: "Rename") {
                            draft = contact.isUnnamed ? "" : contact.name
                            renaming = true
                        }
                    }
                    // REMOVE (prd §1610, user: "there doesn't seem to be a way
                    // to remove a contact"): every contact on the list, however
                    // it got there. Its wallets and saved names go, and a card
                    // or a follow that still feeds it keeps it off the list;
                    // Unfollow stays its own door.
                    if ContactIndexSources.isListed(contact) {
                        DSDoorRow(icon: "minus.circle", label: "Remove from Contacts", role: .destructive) {
                            removing = true
                        }
                    }
                }
                .padding(.horizontal, DS.Space.s4)
                .padding(.bottom, DS.Space.s8)
            }
            .dsPageBackground()
            .toolbar(.hidden, for: .navigationBar)
            .task {
                waiting = Self.waiting(for: contact, context: modelContext)
                let shown = Set(waiting.map(\.id))
                withYou = Self.things(for: contact, context: modelContext, limit: withYouLimit)
                    .filter { !shown.contains($0.id) }
                if let ref = ContactIndexSources.cardRef(forKey: contact.lead.key) {
                    let facts = Self.cardFacts(ref: ref, context: modelContext)
                    cardPhone = facts.phone; cardEmail = facts.email
                }
                // World ID, read on open for the wallets here (the card's
                // own `fill`), bounded so a Safe with many keys costs three.
                for identity in contact.identities.filter({ $0.kind == .wallet }).prefix(3) {
                    _ = await WorldIDSource.shared.fill(identity.body)
                    if case .verified = WorldIDSource.shared.status(for: identity.body) {
                        verifiedHumans.insert(identity.body)
                    }
                }
            }
            // The card always stands in a stack, its own or the one it was
            // pushed into (`body`), so a thing pushes (prd §1315).
            .dsOneSheet(item: $openedThing, pushes: { _ in true }) { thing in ThingSheetView(thing: thing) }
            .sheet(item: $composer) { which in
                switch which {
                case .messages:
                    TextComposer(body: "", attachment: nil, attachmentName: "",
                                 recipients: cardPhone.map { [$0] } ?? [])
                case .mail:
                    MailComposer(subject: "", body: "", attachment: nil, attachmentName: "",
                                 recipients: mailAddress.map { [$0] } ?? [])
                }
            }
            .confirmationDialog("Remove \(contact.name) from Contacts?", isPresented: $removing, titleVisibility: .visible) {
                Button("Remove from Contacts", role: .destructive) {
                    ContactsRemoved.shared.remove(contact)
                    // Their name leaves the transfers it titled, as a blank
                    // Rename does.
                    for identity in contact.identities where identity.kind == .wallet {
                        CounterpartyRetitle.applyCurrentName(for: identity.body, in: modelContext)
                    }
                    DSHaptic.success()
                    onChanged?()
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Naming them again brings them back.")
            }
            .dsNameAlert(contact.isUnnamed ? "Name this address" : "Rename", isPresented: $renaming, text: $draft,
                         message: contact.lead.kind == .wallet
                             ? Text("Stays with this address. Blank clears it.")
                             : Text("Blank clears it."),
                         save: { rename(draft) })
            .navigationDestination(item: $pushed) { door in
                pushedPage(door).dsSheetStep()
            }
        }
    }

    /// Its own builder: inline, the sheet's body no longer type-checked.
    @ViewBuilder
    private func pushedPage(_ door: Door) -> some View {
        switch door {
        // One wallet of several: its own card carries Send, and Move rises
        // once this sheet has gone (prd §1772).
        case .address(let entry): AddressCard(entry: entry, onSend: raisesMove ? sendFromCard : nil)
        }
    }

    /// The row states the address and the service it is on; it is a button
    /// only where a door exists (§83), else a fact. It LEADS with the seat's
    /// mark, the dock's own chip (user, 2026-09-25: "icon tiles … like the
    /// source chips we have in our dock"), and carries no line at all: not
    /// "verified" (user: "that just becomes questionable what it really
    /// means" — the tier stays in the model, where it decides merging) and
    /// not the service's name ("redundant if we are using the icon").
    @ViewBuilder
    private func identityRow(_ identity: Identity) -> some View {
        // Every row COPIES its full value from a trailing glyph (user,
        // 2026-09-25: "we need to have a way for user to see full address or
        // copy it"), the address card's own shape — the copy is felt (§867)
        // and marks its glyph for a beat. A row with a door opens on tap; one
        // without copies on tap too, so nothing on it is dead (§83). No
        // subtitle (user: "even the name of the service is redundant if we
        // are using the icon"); the mark, at the DOCK's size
        // (`DockFolderRow.markSize`, `DS.Face.list`), says the service.
        let value = identity.kind == .contact ? contact.name : identity.body
        let title = Text(identity.kind == .contact ? contact.name : identity.label)
        let mark = BridgeIcon(name: Self.mark(identity), size: DS.Face.list, circular: true)
        // The one fact a wallet row may trail: World ID's own book says a
        // verified human holds it (prd §785 — only `verified` draws here;
        // a zero is never "not a person").
        let fact: Text? = identity.kind == .wallet && verifiedHumans.contains(identity.body)
            ? Text("Verified human") : nil
        HStack(spacing: DS.Space.s2) {
            if let act = door(for: identity) {
                Button(action: act) {
                    DSPushRowLabel(title: title, fact: fact, opens: true) { mark }.contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .dsHover()
            } else {
                Button { copy(value, key: identity.key) } label: {
                    DSPushRowLabel(title: title, opens: false) { mark }.contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .dsHover()
            }
            Button {
                copy(value, key: identity.key)
            } label: {
                Image(systemName: copied == identity.key ? "checkmark" : "doc.on.doc")
                    .dsGlyph(.subhead)
                    .foregroundStyle(copied == identity.key ? DS.confirm : DS.textTertiary)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressSpring())
            .dsTapTarget()
            .accessibilityLabel(Text("Copy"))
        }
        .frame(minHeight: AddressesSection.rowPitch)
        .dsListRow()
    }

    @State private var copied: String?
    /// The tag Pay was tapped for (prd §1767): Send opens for it once this
    /// card has gone.
    @State private var paying: String?
    /// The wallet Send was tapped for (prd §1771), raised the same way.
    @State private var sending: String?

    private func copy(_ value: String, key: String) {
        DSPasteboard.copy(value)
        DSHaptic.success()
        withAnimation(DS.Motion.standard) { copied = key }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.2))
            if copied == key { withAnimation(DS.Motion.standard) { copied = nil } }
        }
    }

    // MARK: - The dial, and Rename

    private struct Disc {
        let icon: String
        let label: String
        let act: () -> Void
    }

    /// The mailbox a Mail disc addresses: the card's, else a mail identity.
    private var mailAddress: String? {
        cardEmail ?? contact.identities.first { $0.kind == .email }?.body
    }

    /// **SEND, FROM A PERSON (prd §1771).** The one address Send may open on:
    /// a contact with exactly one wallet, a 0x address Move can send to, that
    /// the book does not know as a contract or a key, with an account here to
    /// send from. Two wallets is a choice this disc cannot make, so each keeps
    /// its own page and the disc is not drawn (§83).
    private var sendAddress: String? {
        let wallets = contact.identities.filter { $0.kind == .wallet }
        guard raisesMove, wallets.count == 1, let body = wallets.first?.body, Self.sendable(body) else { return nil }
        return body
    }

    /// An address Send may open on: an account here to send from, a 0x
    /// address, and not one the book knows as a contract or a key.
    static func sendable(_ address: String) -> Bool {
        // Never on the Mac, which carries no wallet (prd §1893).
        guard WalletHere.isOn, YourAccountDemo.shownAddress != nil, ENS.isHexAddress(address) else { return false }
        let kind = AddressBook.shared.entry(for: address)?.kind
        return kind != .contract && kind != .key
    }

    private func sendFromCard(_ to: String) {
        sending = to
        dismiss()
    }

    private var dial: [Disc] {
        var out: [Disc] = []
        if let to = sendAddress {
            // Move rises once the card has gone, as Pay's does (`onDisappear`).
            out.append(Disc(icon: "arrow.up", label: String(localized: "Send")) {
                sending = to
                dismiss()
            })
        }
        if MessageCompose.canText, cardPhone != nil {
            out.append(Disc(icon: "message", label: String(localized: "Message")) { composer = .messages })
        }
        if MessageCompose.canMail, mailAddress != nil {
            out.append(Disc(icon: "envelope", label: String(localized: "Mail")) { composer = .mail })
        }
        let wallets = contact.identities.filter { $0.kind == .wallet }
        if wallets.count == 1, let one = wallets.first {
            out.append(Disc(icon: "doc.on.doc", label: String(localized: "Copy")) {
                copy(one.body, key: String(localized: "Copy"))
            })
        }
        return out
    }

    /// The card's first phone and mailbox, off its facts — one fetch by the
    /// card's own ref, read in `.task`.
    static func cardFacts(ref: String, context: ModelContext) -> (phone: String?, email: String?) {
        var d = FetchDescriptor<Thing>(predicate: #Predicate { $0.sourceRef == ref && $0.source == "Contacts" })
        d.fetchLimit = 1
        guard let thing = (try? context.fetch(d))?.first else { return (nil, nil) }
        let facts = thing.facts.compactMap(ThingFact.init(encoded:))
        return (facts.first { $0.action == .call }?.value, facts.first { $0.action == .mail }?.value)
    }

    private func rename(_ raw: String) {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        switch contact.lead.kind {
        case .wallet:
            let address = contact.lead.body
            AddressBook.shared.setName(name, for: address)
            Task { @MainActor in await AddressKind.detect(address) }
            CounterpartyRetitle.applyCurrentName(for: address, in: modelContext)
        case .contact:
            return
        default:
            ContactBook.shared.save(contact.lead, name: name)
        }
        onChanged?()
        dismiss()
    }

    // MARK: - With you

    private func withYouRow(_ row: WithYouRow) -> some View {
        Button {
            let id = row.id
            let descriptor = FetchDescriptor<Thing>(predicate: #Predicate { $0.id == id })
            openedThing = (try? modelContext.fetch(descriptor))?.first
        } label: {
            HStack(spacing: DS.Space.s3) {
                BridgeIcon(name: row.source, size: DS.Face.list, circular: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title).dsText(.body20).foregroundStyle(DS.textPrimary).lineLimit(1)
                    Text(row.when.formatted(date: .abbreviated, time: .omitted))
                        .dsText(.subhead15).foregroundStyle(DS.textTertiary)
                }
                Spacer(minLength: DS.Space.s2)
                DSPushRowTrail()
            }
            .frame(minHeight: AddressesSection.rowPitch)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .dsListRow()
    }

    /// Every thing whose `contact(for:)` would be this contact — one string
    /// predicate per identity (a `.contains` predicate traps, CLAUDE.md), the
    /// union sorted newest first and capped at 20.
    static func things(for contact: Contact, context: ModelContext, limit: Int = 20,
                       depth: Int? = nil, keep: (Thing) -> Bool = { _ in true }) -> [WithYouRow] {
        var found: [UUID: WithYouRow] = [:]
        func take(_ descriptor: FetchDescriptor<Thing>) {
            var d = descriptor
            d.sortBy = [SortDescriptor(\Thing.capturedAt, order: .reverse)]
            d.fetchLimit = depth ?? limit * 2
            for thing in (try? context.fetch(d)) ?? [] {
                if thing.sourceRef?.hasPrefix("gh:notif:") == true { continue }
                guard keep(thing) else { continue }
                found[thing.id] = WithYouRow(id: thing.id, title: thing.title,
                                             source: thing.source, when: thing.capturedAt)
            }
        }
        for identity in contact.identities {
            let body = identity.body
            switch identity.kind {
            case .wallet:
                take(FetchDescriptor(predicate: #Predicate { $0.counterpartyAddress == body }))
            case .email:
                take(FetchDescriptor(predicate: #Predicate { $0.authorEmail == body }))
            case .bluesky:
                take(FetchDescriptor(predicate: #Predicate { $0.authorHandle == body && $0.source == "Bluesky" }))
            case .github:
                take(FetchDescriptor(predicate: #Predicate { $0.authorHandle == body && $0.source == "GitHub" }))
            case .biller:
                // A merchant's charges and bills (prd §1106), matched by name
                // in Swift over each billing seat's newest rows.
                for thing in BillersSource.things(forKey: identity.key, context: context,
                                                  limit: depth ?? limit * 2, keep: keep) {
                    found[thing.id] = WithYouRow(id: thing.id, title: thing.title,
                                                 source: thing.source, when: thing.capturedAt)
                }
            case .contact, .ens, .basename, .linea, .lens, .zkMoney, .worldApp, .feed:
                continue
            }
        }
        // Screenshots that NAME them (prd §1025): the OCR text (`content`)
        // spelling one of their public handles or names — `@jesse`, a Bluesky
        // handle, `jesse.base.eth`. The newest screenshots only, matched in
        // Swift (a `.contains` predicate is the trap CLAUDE.md records), and
        // only on a whole token, so `@jess` never matches `@jessepollak`.
        let tokens = mentionTokens(of: contact)
        if !tokens.isEmpty {
            var d = FetchDescriptor<Thing>(predicate: #Predicate { $0.source == "Photos" },
                                           sortBy: [SortDescriptor(\Thing.capturedAt, order: .reverse)])
            d.fetchLimit = mentionWindow
            for thing in (try? context.fetch(d)) ?? [] where thing.kind == .screenshot && keep(thing) {
                guard mentions(thing.content, anyOf: tokens) else { continue }
                found[thing.id] = WithYouRow(id: thing.id, title: thing.title,
                                             source: thing.source, when: thing.capturedAt)
            }
        }
        return found.values.sorted { $0.when > $1.when }.prefix(limit).map { $0 }
    }

    /// How many of the newest screenshots a sheet open reads for mentions.
    static let mentionWindow = 300

    /// The words a screenshot would have to spell to be ABOUT this contact:
    /// an `@handle` for a social identity, the full name for a name service.
    /// Never a wallet's hex (a screenshot of an explorer is not a mention)
    /// and never an email (OCR of a mail header is the inbox's job).
    static func mentionTokens(of contact: Contact) -> [String] {
        var out: [String] = []
        for identity in contact.identities {
            switch identity.kind {
            case .github:             out.append("@" + identity.body)
            case .bluesky:            out.append("@" + identity.body); out.append(identity.body)
            case .ens, .basename, .linea, .lens, .zkMoney: out.append(identity.body)
            default: continue
            }
        }
        return out.filter { $0.count >= 4 }
    }

    /// A whole-token, case-folded match: the characters around the token may
    /// not continue a handle. A dot followed by more name continues it, so
    /// `@jesse` never matches `@jesse.base.eth`, a different account; a dot
    /// ending the sentence does not.
    static func mentions(_ text: String, anyOf tokens: [String]) -> Bool {
        let hay = text.lowercased()
        let continues = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-"))
        for token in tokens {
            var rest = hay[...]
            while let r = rest.range(of: token) {
                let tail = rest[r.upperBound...].unicodeScalars
                var boundaryAfter = true
                if let next = tail.first {
                    if continues.contains(next) {
                        boundaryAfter = false
                    } else if next == ".", let more = tail.dropFirst().first, continues.contains(more) {
                        boundaryAfter = false
                    }
                }
                let before = r.lowerBound > hay.startIndex ? hay[hay.index(before: r.lowerBound)] : " "
                let boundaryBefore = !(before.isLetter || before.isNumber || before == "@" || before == "."
                                       || before == "_" || before == "-")
                if boundaryBefore, boundaryAfter { return true }
                rest = rest[r.upperBound...]
            }
        }
        return false
    }

    /// Their replies to your posts — `socialContext == "reply"`, set only on
    /// the inbound read of YOUR posts (§804), the widget's own test. Not the
    /// to-do mark: a bridge sets it to mean "open" (an issue anyone filed in
    /// a repo you watch), so it cannot say a thing waits on you, and a
    /// GitHub review request arrives as a notification, which names the repo
    /// owner and never the person asking (`ContactIndex.keys`).
    static func waiting(for contact: Contact, context: ModelContext) -> [WithYouRow] {
        things(for: contact, context: context, limit: 5, depth: 200) { thing in
            thing.socialContext == "reply" && thing.mark != .done
        }
    }

    private func door(for identity: Identity) -> (() -> Void)? {
        switch identity.kind {
        case .wallet:
            let entry = AddressBook.shared.entry(for: identity.body)
                ?? AddressBook.Entry(address: identity.body, name: contact.name, addedAt: .now)
            return { pushed = .address(entry) }
        case .github:
            guard let url = URL(string: "https://github.com/\(identity.body)") else { return nil }
            return { openURL(url) }
        case .feed:
            guard let url = URL(string: identity.body) else { return nil }
            return { openURL(url) }
        case .email:
            guard let url = URL(string: "mailto:\(identity.body)") else { return nil }
            return { openURL(url) }
        // **A zk.money TAG'S DOOR IS PAY (prd §1767).** It has no public page
        // to open: its wallet is private. With an account here to send from,
        // the row opens Send on Ethereum with the tag in To, which sets up
        // the dollar you hold; with none it stays a fact that copies (§83).
        case .zkMoney:
            guard raisesMove, WalletHere.isOn, YourAccountDemo.shownAddress != nil, let bare = ZkMoneyWire.tag(identity.body) else { return nil }
            let tag = ZkMoneyWire.display(bare)
            // **MOVE RISES ONCE THE CARD HAS GONE (`onDisappear`), never on a
            // timer.** Raised 450ms after `dismiss()`, Move met this card
            // still closing, and the card was drawn again with none of the
            // shell's environment: "No Observable object of type ShellChrome"
            // (a crash on the simulator, 2026-11-12, named by asking the
            // render graph which view was updating).
            return {
                paying = tag
                dismiss()
            }
        case .contact, .ens, .basename, .linea, .lens, .worldApp, .biller, .bluesky:
            return nil
        }
    }

    /// The service an identity kind belongs to, as a word.
    static func service(_ kind: Identity.Kind) -> String {
        switch kind {
        case .contact:   return String(localized: "Contacts")
        case .email:     return String(localized: "Email")
        case .github:    return String(localized: "GitHub")
        case .wallet:    return String(localized: "Wallet")
        case .ens:       return String(localized: "ENS")
        case .basename:  return String(localized: "Base")
        case .linea:     return String(localized: "Linea")
        case .lens:      return String(localized: "Lens")
        case .zkMoney:   return String(localized: "zk.money")
        case .bluesky:   return String(localized: "Bluesky")
        case .worldApp:  return String(localized: "World App")
        case .feed:      return String(localized: "Feed")
        case .biller:    return String(localized: "Billing")
        }
    }

    /// The seat whose mark the row wears — the name `BridgeIcon` resolves,
    /// exactly as a dock chip does. A kind with no seat of its own borrows the
    /// nearest mark: a Basename wears the Wallet's, an email its provider's.
    static func mark(_ identity: Identity) -> String {
        switch identity.kind {
        case .contact:   return "Contacts"
        case .email:     return identity.body.hasSuffix("@gmail.com") ? "Gmail" : "iCloud Mail"
        case .github:    return "GitHub"
        case .wallet:    return "Wallet"
        case .ens:       return "ENS"
        case .basename:  return "Wallet"
        case .linea:     return "Linea"
        case .lens:      return "Lens"
        // zk.money has no seat of its own; it lives on Aztec (`brand-aztec`).
        case .zkMoney:   return "Aztec"
        case .bluesky:   return "Bluesky"
        case .worldApp:  return "World App"
        case .feed:      return "RSS"
        case .biller:    return "Apple Wallet"
        }
    }
}

/// The address a `Name` asks about (prd §1967), as a sheet's item.
struct WhoIs: Identifiable, Hashable {
    let address: String
    var id: String { address }
}
