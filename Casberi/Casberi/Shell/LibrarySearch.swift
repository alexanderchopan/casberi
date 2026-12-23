import SwiftUI
import SwiftData

/// **SEARCH IS LIBRARY'S FIELD (prd §1715; user, 2026-11-07: "honestly i feel
/// like search is so infrequently used … i do think we can get rid of the
/// search").** The rooms tray (prd §930–§1714) that held the one search as a
/// layer under the band is deleted with its tab: this is that search, drawn
/// as Library's field and the rows under it. Library is "my apps and me",
/// the place you already go to find an app, so the field that found every
/// app grew into the one search: typing finds apps, accounts, people,
/// calendars, notes, holdings and things, grouped by category
/// (`TraySearch`, prd §1171, §1185); an exact name leads and Return opens
/// it (§1589); a person, an app or a time becomes a token and makes a page
/// (§1211); Return with nothing else hands the words to Find (§215). Focused
/// and empty it offers your recent searches and Try. ⌘F on the Mac opens
/// Library and focuses it (`ShellChrome.librarySearch`).
///
/// Every landing is the one the tray made: a room through
/// `ShellChrome.sourceRequest`, an account page through `route.openAccount`,
/// a person or a calendar on its page in Library (`SettingsLanding`), a thing
/// through its deep link.
struct LibrarySearch: View {
    /// Whether the search has the page: focused, or holding words or a token.
    /// Library hides its folders while it does.
    @Binding var active: Bool
    @Environment(ShellChrome.self) private var chrome
    @Environment(HomeRoute.self) private var route
    @Environment(FeedFilter.self) private var filter
    @Environment(BridgeStore.self) private var bridges
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL

    /// A result's mark: the Feed row's own lead (prd §1733, retiring §1094's
    /// 44pt disc). A hit is a row like any other, in the rows' column; the
    /// row is still hit across its whole 52pt pitch.
    static let icon: CGFloat = DS.Face.row

    /// What the field holds (prd §1133e); cleared when the search lets go.
    @State private var query = ""
    @FocusState private var searching: Bool
    /// A taken suggestion flies into the field (prd §1208l).
    @Namespace private var tokenSpace
    /// What the search reads beyond the names it knows (prd §1171), read
    /// when the field is first focused, never in a body (§628): your notes.
    @State private var noteCorpus: [Thing] = []
    @State private var bounceTick = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            field
            if active {
                if query.trimmingCharacters(in: .whitespaces).isEmpty && tokens.isEmpty {
                    searchHome
                } else {
                    searchResults
                }
            }
        }
        .onChange(of: searching) { _, focused in
            // Read once a focus (prd §1589): a refocus after the keyboard was
            // swiped down must not read 2,000 notes again under the keys.
            if focused, kindsRead == 0 { Task { await readKinds() } }
            settle()
        }
        .onChange(of: query) { _, _ in settle() }
        .onChange(of: tokens) { _, _ in settle(); Task { await runSearch(pause: false) } }
        .onChange(of: active) { _, on in
            if !on { letGo() }
        }
        // ⌘F, the Feed's "an app" way in: the field takes the keyboard.
        .onChange(of: chrome.librarySearch) { _, _ in searching = true }
        // The search runs once the typing pauses, never in a body (prd
        // §1185), and again when the kinds it reads have landed.
        .task(id: query) { await runSearch() }
        .onChange(of: kindsRead) { _, _ in Task { await runSearch(pause: false) } }
        #if DEBUG
        // `-openTray YES` focuses the field at mount (the hook's name kept
        // for the sweeps that launch with it; RootShell presents Library),
        // and `-traySearch "<words>"` types into it: a simctl-booted
        // simulator draws no keyboard to type with.
        .task {
            let words = UserDefaults.standard.string(forKey: "traySearch")
            guard UserDefaults.standard.bool(forKey: "openTray") || words != nil else { return }
            try? await Task.sleep(for: .seconds(max(1, UserDefaults.standard.double(forKey: "openTrayDelay"))))
            NSLog("[Casberi] openTray: Library's field focused")
            searching = true
            if let words {
                await readKinds()
                query = words
                NSLog("[Casberi] traySearch: %@ | %d notes, %d holdings read", words, noteCorpus.count, holdings.count)
                for group in search(words) {
                    NSLog("[Casberi] traySearch| %@ | %@", group.title, group.hits.map(\.name).joined(separator: ", "))
                }
            }
        }
        #endif
    }

    /// The field has the page while it is focused or holds anything.
    private func settle() {
        let on = searching || !query.trimmingCharacters(in: .whitespaces).isEmpty || !tokens.isEmpty
        if active != on { withAnimation(DS.Motion.standard) { active = on } }
    }

    /// Letting go: the folders return, and what the search read is dropped
    /// so the next focus reads it fresh.
    private func letGo() {
        query = ""; tokens = []; suggestions = []; results = []; resultsFor = ""
        noteCorpus = []; holdings = []; thingCorpus = []; preview = [:]
        kindsRead = 0
    }

    /// The field: the glyph, the words and Clear, on the entry well — the
    /// one box a page draws (prd §708).
    private var field: some View {
        searchControl()
            .padding(.horizontal, DS.Space.s3)
            .frame(minHeight: DS.Hit.min)
            .background(DS.fillFaint, in: RoundedRectangle(cornerRadius: DSBubble.radius, style: .continuous))
            // The lists' edge under it.
            .dsOpeningEdge()
            .padding(.bottom, active ? DS.Space.s2 : 0)
    }

    // MARK: - Rows

    /// The categories on the dock, in the dock's own order (`CategoryOrder`,
    /// through the mirror `MainSurface` publishes for the Mac's ⌘1–9).
    ///
    /// A category is a row only while it holds a connected seat (prd §977,
    /// user: "it shouldn't be a category unless someone connects their notes
    /// apps"). Build 688 drew Notes with no marks: the Notes room's sentinel
    /// was the category's own name, so the fold made a category chip out of
    /// a room (§975). A row with no venues is that class, whatever string
    /// caused it, and this gate holds it off the tray.
    ///
    /// **Six categories (2026-12-05).** Day and Notes stood here as gathered
    /// rows while they were categories (prd §1347, §1451); they are the
    /// Feed's sections of Life now, and Life's row holds their apps.
    private var categories: [String] {
        let order = CategoryOrder.current
        let present = chrome.chipOrder.filter {
            $0 != HomeScope.markets
                && CategoryFold.isCategory($0) && !(chrome.categoryVenues[$0] ?? []).isEmpty
                // The Mac carries no wallet (prd §1893).
                && (WalletHere.isOn || !WalletHere.isWalletSource($0))
        }
        return present
            .sorted { CategoryOrder.rank(of: $0, in: order) < CategoryOrder.rank(of: $1, in: order) }
    }

    /// The category the room you are standing in belongs to.
    private var standingCategory: String? {
        let label = CategoryFold.chipLabel(for: filter.source, folded: chrome.chipOrder)
        return CategoryFold.isCategory(label) ? label : nil
    }

    /// A category's seats, in the tray's order.
    private func seats(in category: String) -> [String] {
        CategoryFold.scopes(category: category,
                            present: Set(chrome.categoryVenues[category] ?? []))
    }

    // MARK: - Merged rooms (prd §1048b)

    /// The merged room a category opens, once it has absorbed apps — keyed
    /// on `RoomAccounts`, so each category turns over the day its room
    /// merges, and an unmerged one (Work, Day…) keeps today's tray exactly.
    private func mergedRoom(in category: String) -> String? {
        seats(in: category).first { RoomAccounts.mergedRooms.contains($0) }
    }

    /// You: five doors, drawn as APP TILES in the brand pink (prd §976,
    /// user, 2026-09-28: "make the You buttons in the tray the same size as
    /// the app tiles and lets color them … maybe they all should be pink
    /// backgrounds"). They were glyphs on a faint disc, which read a size
    /// smaller than the solid brand circles beside them on the next rows
    /// even at the same 28pt — a tinted fill has no edge. Since §976a
    /// (user, after a side-by-side of four treatments: "do C") each door is
    /// a black circle with a brand-pink glyph, and the standing one (Home on
    /// the All feed, Notes in its room) fills pink with a white glyph — the
    /// fill says "you are here", so it needs no ring. The hue is §740's
    /// reading held: the app's own voice, on the one row that is entirely
    /// the app's. Manage's door is deleted (prd §958, user: "both of
    /// these buttons lead to sort of the same place"): Connect opens
    /// Accounts, and its `Connect | Manage` switcher is one tap from what
    /// Manage held.
    ///
    /// Notes is the second door, right after Home (prd §969): the room you
    /// build — the notes you write — behind a door
    /// that is ALWAYS drawn, because a door that appears only once something
    /// is in the room (§961's Pinned) is a door nobody can find the first
    /// time. An empty room draws its empty state (§769), not nothing.
    ///
    /// **Since §1012 the doors are a labelled row across the top, the share
    /// sheet's row of people** (user, choosing "1" of three: "how would apple
    /// design this"). They are the app's own places, not accounts, so they
    /// stand apart from the categories, larger, each with its word under it
    /// — five destinations nobody should have to recognise by glyph alone.
    private var youDoors: [Door] {
        let place = route.path.isEmpty ? HomeScope.Place(source: filter.source) : nil
        return doors(home: filter.source == "All" && route.path.isEmpty,
                     wallet: filter.source == CategoryFold.walletRoom && route.path.isEmpty,
                     notes: Pinboard.isPinnedRoom(filter.source) && route.path.isEmpty,
                     place: place)
    }

    /// The You row's doors, in order.
    private struct Door {
        let word: String
        let glyph: String
        var lit = false
        /// What `ChipMemory` counts a landing on this place as.
        var key: String = ""
        let act: () -> Void
    }

    private func doors(home: Bool = false, wallet: Bool = false, notes: Bool = false,
                       place: HomeScope.Place? = nil) -> [Door] {
        [
            Door(word: PlaceTab.feed.label, glyph: home ? "tray.full.fill" : ScopeTileGlyph.feed,
                 lit: home, key: "All") { pick("All") },
            // You's four places, in the tiles' order (prd §1136 item 1):
            // Home, then A–Z. Apps and Addresses are filters inside Sources
            // now, the master list of everything you've connected.
            // The Notes tile's own glyph (`ScopeTileGlyph.notes`), lit or not: the
            // bare `note` read as an empty window (user, 2026-10-06), and the
            // white disc already says which place is standing.
            Door(word: String(localized: "Notes"), glyph: ScopeTileGlyph.notes,
                 lit: notes, key: Pinboard.room) { pick(Pinboard.room) },
            Door(word: String(localized: "Settings"), glyph: ScopeTileGlyph.settings,
                 lit: place == .settings || place == .apps,
                 key: HomeScope.Place.settings.source) { openSettings() },
            // The other pole (prd §1203) closes the row (user, 2026-10-08:
            // "move the wallet to the last position … feed markets notes
            // settings wallet"): the Feed's places in its tiles' order, then
            // the Wallet, where the swipe left lands and its card begins.
            Door(word: String(localized: "Wallet"), glyph: CategoryFold.glyph(for: CategoryFold.walletCategory),
                 lit: wallet, key: CategoryFold.walletRoom) {
                pickCategory(CategoryFold.walletCategory)
            },
        ].filter { WalletHere.isOn || $0.key != CategoryFold.walletRoom }
    }

    /// The apps a row shows: a merged room's connected apps, the ones you
    /// open most first (`ChipMemory`, which counts every tray pick), the
    /// room's own A–Z after that. A category that is not one room shows its
    /// rooms; one whose only room is itself (Markets, Social) shows none.
    private func rowApps(in category: String) -> [RoomAccounts.Seat] {
        let seats: [RoomAccounts.Seat]
        if let room = mergedRoom(in: category) {
            let names = Set(bridges.bridges.filter { $0.status != .paused }.map(\.name))
            seats = RoomAccounts.connected(in: room, names: names).filter(chrome.seatShows)
        } else {
            seats = self.seats(in: category).filter { $0 != category }.map {
                RoomAccounts.Seat(name: $0, source: $0, holder: nil, group: "",
                                  mark: BridgeCatalog.seatName(forSource: $0))
            }
        }
        let weights = ChipMemory.snapshot()
        let ranked = seats.enumerated().sorted { a, b in
            let wa = ChipMemory.weight(for: a.element.source ?? a.element.name,
                                       counts: weights.counts, lastVisit: weights.lastVisit)
            let wb = ChipMemory.weight(for: b.element.source ?? b.element.name,
                                       counts: weights.counts, lastVisit: weights.lastVisit)
            return wa != wb ? wa > wb : a.offset < b.offset
        }
        return ranked.map(\.element)
    }

    /// RECENT (prd §1136 item 8): the apps you went to last, newest first,
    /// one line of six under You. Never a You door — those are one tap
    /// already — only what sits deeper: an app inside a category. Read off

    // MARK: - Search (prd §1133)

    /// **ONE SEARCH (prd §1133, §1133e, user: "i like the search tho"; "fix
    /// 1").** It filters the tray as you type, as the App Library's does:
    /// every app, account, place and category whose name holds the words,
    /// each saying where it lives, and last a row that searches your THINGS
    /// for the same words in Find. It opened Find directly until §1133e,
    /// which found everything but the apps the tray had just grown to hold.
    ///
    /// **Where it stands (prd §1176, user: "should the fab search be on the
    /// bottom of the tray instead of the top so it is closer to someones
    /// fingers?").** On the phone it is its own glass capsule beside the face,
    /// at the face's height — iOS 26's search, a capsule at the bottom edge —
    /// because the card's top, where it led until §1176, is the farthest
    /// point from the corner the tray grows out of. Typing, the face is under
    /// the keyboard (§865), so the capsule takes the card's whole width just
    /// above it and the results read down from the card's top, as
    /// Spotlight's do. Beside the rail the face is at the TOP, so there the
    /// field still leads the card (`searchField`).
    private func searchControl() -> some View {
        HStack(spacing: DS.Space.s2) {
            Image(systemName: "magnifyingglass")
                .dsGlyph(.body)
                .foregroundStyle(DS.textSecondary)
            // The tokens, before the words (prd §1211 item 4); a tap takes
            // one out.
            if !tokens.isEmpty {
                HStack(spacing: DS.Space.s1) {
                    ForEach(tokens) { token in
                        Button {
                            DSHaptic.selection()
                            tokens.removeAll { $0.id == token.id }
                        } label: {
                            Chip(text: token.label, glyph: token.glyph, selected: true)
                                .matchedGeometryEffect(id: token.id, in: tokenSpace)
                        }
                        .buttonStyle(PressSpring())
                        .accessibilityLabel(Text("Remove \(token.label)"))
                    }
                }
                .fixedSize()
                .layoutPriority(1)
            }
            TextField(tokens.isEmpty ? String(localized: "Search") : "", text: $query)
                .dsText(.body20)
                .foregroundStyle(DS.textPrimary)
                .focused($searching)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit { submit() }
            if !query.isEmpty || !tokens.isEmpty {
                Button {
                    query = ""
                    tokens = []
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .dsGlyph(.body)
                        .foregroundStyle(DS.textTertiary)
                }
                .buttonStyle(PressSpring())
                .dsTapTarget()
                .accessibilityLabel(Text("Clear"))
            }
        }
    }

    /// One thing the search can land on.
    private struct Hit: Identifiable {
        let id: String
        /// The group it stands under (prd §1185): a category, Markets or You.
        let group: String
        let name: String
        /// Other words that find it: a ticker, a coin's other names, the
        /// company that makes an app ("meta" finds Muse).
        var aliases: [String] = []
        var tier: TraySearch.Tier = .name
        /// A sentence (a thing's title) matches at a word's start only.
        var anyWord = false
        /// Matched elsewhere already (a note Find's engine found by its words).
        var given: TraySearch.Match? = nil
        /// A line under the name.
        var line: String? = nil
        var trailing: Trailing? = nil
        /// The page an "Everything" row opens, so its facts can be counted
        /// under it and Return can open it (prd §1211 item 7).
        var pivot: PivotQuery? = nil
        let mark: Mark
        let act: () -> Void
    }

    /// A search token (prd §1211 item 4): a person, an app or a time, set
    /// from a suggestion, standing in the field before the words.
    private struct SearchToken: Identifiable, Hashable {
        let id: String
        let label: String
        let glyph: String
        var subject: PivotQuery.Subject? = nil
        var span: DateInterval? = nil
    }

    /// What a hit draws at its trailing edge.
    private enum Trailing {
        /// A word: Add, for an app you could connect.
        case word(String)
        /// A figure you hold or pay, already through Hide balances.
        case money(String)
        /// Return opens it: the exact name's row (prd §1589).
        case returns
    }

    /// What a hit draws at its leading edge.
    private enum Mark {
        case face(FolderItem.Face)
        case glyph(String)
        case icon(String, symbol: String?)
        case asset(String)
        case dot(Color)
        /// A coin's, token's or stock's face from the market (prd §1467).
        case image(url: String?, lettered: String, onWhite: Bool)
    }

    /// One group of results as the tray draws it.
    private struct Found: Identifiable {
        let id: String
        let title: String
        let glyph: String?
        let hits: [Hit]
    }

    /// The search's answer, set after a pause in the typing, never in a body
    /// (prd §1185): every keystroke rebuilt every hit and ran Find's engine
    /// over your notes inside `body`, on every render.
    @State private var results: [Found] = []
    /// The words `results` answers, so "nothing" is said only once the
    /// search for these words has run.
    @State private var resultsFor = ""
    /// What you hold, read with the other kinds when the field is focused.
    @State private var holdings: [WalletPortfolio.Position] = []
    /// Bumped when the kinds have been read, so a search typed before they
    /// landed runs again with them.
    @State private var kindsRead = 0
    /// The newest things you keep (not your notes, not watched coins), read
    /// when the field is focused: the words inside them, what they mean and
    /// the word a typo meant are searched here (prd §1211 items 1–3).
    @State private var thingCorpus: [Thing] = []
    /// The tokens standing in the field, and the ones the words suggest.
    @State private var tokens: [SearchToken] = []
    @State private var suggestions: [SearchToken] = []
    /// What an empty search offers to try (item 5), read with the kinds.
    @State private var tries: [SearchToken] = []
    /// Your apps with the most this week, an empty search's first offer.
    @State private var yourApps: [String] = []
    @State private var yourAppSource: [String: String] = [:]
    /// The searches you made, newest first (item 5), read with the kinds.
    @State private var recentSearches: [String] = []
    /// The top page's counted facts, by its id (item 7).
    @State private var preview: [String: String] = [:]

    /// How many of your newest things the words are read inside.
    static let corpusSize = 400
    /// How many rows the words inside things and their meaning add.
    static let bodyCap = 6
    static let meaningCap = 3
    /// The newest things a token's page shows under its offer.
    static let tokenRows = 5

    /// How long the typing pauses before the search runs.
    static let searchPause = 140

    /// Search the words after the pause and keep the answer; a newer word
    /// cancels this one. Then read the quotes of the companies it shows.
    private func runSearch(pause: Bool = true) async {
        let words = query.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty || !tokens.isEmpty else {
            results = []
            resultsFor = ""
            suggestions = []
            return
        }
        if pause {
            try? await Task.sleep(for: .milliseconds(Self.searchPause))
            guard !Task.isCancelled else { return }
        }
        #if DEBUG
        let began = Date.now
        #endif
        var found = tokens.isEmpty ? pivotFound(words) + search(words) : tokenFound(words)
        suggestions = tokenSuggestions(words)
        resultsFor = words
        // The top page's facts, counted (prd §1211 item 7) — read once the
        // rows are drawn, so the count never holds them up.
        if let q = found.first?.hits.first?.pivot, preview[q.id] == nil {
            let rows = PivotCompose.things(for: q, context: context)
            preview[q.id] = rows.isEmpty ? String(localized: "Nothing yet")
                : PivotCompose.facts(rows, next: PivotCompose.next(in: rows))
        }
        // A page of words nothing says is not offered: it would lead with
        // "Nothing yet" over what the words did find.
        if tokens.isEmpty, let q = found.first?.hits.first?.pivot, case .words = q.subject,
           preview[q.id] == String(localized: "Nothing yet") {
            found = found.compactMap { group in
                let hits = group.hits.filter { $0.pivot?.id != q.id }
                return hits.isEmpty ? nil : Found(id: group.id, title: group.title, glyph: group.glyph, hits: hits)
            }
        }
        // **AN APP'S EXACT NAME LEADS, AND RETURN OPENS IT (prd §1589,
        // amends §1209/§1211 item 7):** the tray's first job is to get you
        // somewhere, so "spotify" puts Spotify above Everything.
        if tokens.isEmpty, let exact = exactHit(in: found, words: words) {
            found = found.compactMap { g in
                let hits = g.hits.filter { $0.id != exact.id }
                return hits.isEmpty ? nil : Found(id: g.id, title: g.title, glyph: g.glyph, hits: hits)
            }
            var top = exact
            top.trailing = .returns
            found.insert(Found(id: "exact", title: "", glyph: nil, hits: [top]), at: 0)
        }
        results = found
        #if DEBUG
        NSLog("[Casberi] traySearchTime| %@ | %d ms", words, Int(Date.now.timeIntervalSince(began) * 1000))
        #endif
    }

    /// The group the place you stand in leads with: your notes and You's
    /// places in You, Markets in Markets, a room in its category.
    private var standingGroup: String? {
        guard route.path.isEmpty, filter.source != "All" else { return nil }
        if HomeScope.contains(filter.source) { return TraySearch.you }
        return standingCategory
    }

    /// The company behind an app, as a word that finds the app ("meta" finds
    /// Muse and Instagram).
    private static func maker(_ app: String) -> [String] {
        CompanyPacks.makers[app].map { [$0.company] } ?? []
    }

    /// Everything the tray holds, as hits: You's places, each category and
    /// every app and account in it — the same items and the same acts the
    /// rows draw, so a hit lands where its icon would.
    private var nameHits: [Hit] {
        // A door that is a category is found as its category (prd §1589):
        // "wallet" was Wallet under your name and again under Wallet.
        var hits = youDoors.filter { !categories.contains($0.word) }.map { door in
            Hit(id: "you:" + door.key, group: TraySearch.you,
                name: door.word, mark: .face(.place(door.glyph)), act: door.act)
        }
        for category in categories {
            hits.append(Hit(id: "cat:" + category, group: category, name: category,
                            mark: .glyph(CategoryFold.glyph(for: category))) { pickCategory(category) })
            for item in folder(for: category).items {
                hits.append(Hit(id: category + ":" + item.id, group: category, name: item.name,
                                aliases: Self.maker(item.name), mark: .face(item.face), act: item.act))
            }
        }
        return hits
    }

    /// Settings' kinds, by name (prd §1171), each under the category it
    /// belongs to (§1185) and landing where Settings would open it; then
    /// every app you could add, under its own category.
    private var kindHits: [Hit] {
        var hits: [Hit] = []
        for room in Following.Room.allCases {
            let group = switch room {
            case .reading, .media: "Media"   // one category since prd §1204
            case .work:    RoomAccounts.workRoom
            }
            for item in FollowingReading.shared.items(for: room) {
                hits.append(Hit(id: "feed:\(room.rawValue):" + item.id, group: group, name: item.name,
                                line: item.seat, mark: .icon(item.seat, symbol: nil)) {
                    DSHaptic.selection(); close(); chrome.open(.followed(item.id, room))
                })
            }
        }
        // People (prd §1136 item 3): they live in Settings, so the search
        // finds them by name and lands on them there.
        for contact in ContactIndexSources.contacts
            where !contact.isUnnamed && !ContactIndexSources.isYours(contact) {
            hits.append(Hit(id: "person:" + contact.id, group: TraySearch.contacts, name: contact.name,
                            mark: .face(.person(contact))) { landInSettings(.contacts(contact.name)) })
        }
        for item in SubscriptionsReading.shared.items where WalletHere.isOn {
            let figure = item.amount.map {
                BalancePrivacy.shared.value(CardSpendRoom.money($0, code: item.currency))
            }
            hits.append(Hit(id: "plan:" + item.id, group: CategoryFold.walletRoom, name: item.name,
                            aliases: Self.maker(item.name), tier: .money,
                            line: item.next.map { String(localized: "Renews \($0.formatted(.dateTime.month(.abbreviated).day()))") },
                            trailing: figure.map(Trailing.money),
                            mark: .icon(item.name, symbol: nil)) { DSHaptic.selection(); close(); chrome.open(.plan(item.id)) })
        }
        hits += addHits
        return hits
    }

    /// Every catalogue app you have not connected, under its category with
    /// Add at its edge, each opening the page its Connect stands on, as the
    /// catalogue's row does (prd §1171a, §1185). Markets is a place, never an
    /// app to add (§1167).
    private var addHits: [Hit] {
        let connected = Set(bridges.bridges.filter { $0.status != .paused }.map(\.name))
        return BridgeCatalog.offers
            .filter { !connected.contains($0.name) && SettingsHome.inLibrary($0) }
            .map { offer in
                let name = offer.name
                return Hit(id: "add:" + name, group: BridgeCatalog.category(of: offer), name: name,
                           aliases: Self.maker(name), tier: .add,
                           trailing: .word(String(localized: "Add")), mark: .face(.app(name))) {
                    DSHaptic.selection()
                    close()
                    route.openSetup(forOffer: name)
                }
            }
    }

    /// Your notes whose name holds the words as you type them ("pack" finds
    /// Packing list), then the ones Find's engine finds by their words
    /// (`Retriever.find`, as Notes' search tray did, prd §1099), as things.
    /// Values are read here, after the live check, so no row touches a
    /// deleted model.
    private func noteHits(_ words: String) -> [Hit] {
        let live = noteCorpus.live
        let named = live.filter { TraySearch.match($0.title, words, anyWord: true) != nil }
        let byName = Set(named.map(\.id))
        // Find's engine reads meaning as well as words, so under four letters
        // it finds what merely looks alike ("eth" found "something").
        let found = words.count < Self.wordsFloor ? []
            : Retriever.find(words, in: live).hits.filter { !byName.contains($0.id) }.prefix(TraySearch.thingCap)
        return (named.map { ($0, false) } + found.map { ($0, true) }).compactMap { thing, byWords in
            guard thing.isLive else { return nil }
            let id = thing.id
            let line = NotePreview.line(title: thing.title, content: thing.content,
                                        isVoice: thing.kind == .voice, isLocked: NoteLock.isLocked(thing))
                ?? thing.capturedAt.formatted(date: .abbreviated, time: .omitted)
            return Hit(id: "note:" + id.uuidString, group: TraySearch.you, name: thing.title,
                       tier: byWords ? .thing : .name, anyWord: true, given: byWords ? .word : nil, line: line,
                       mark: .icon(thing.source, symbol: BridgeIcon.noteSymbol(for: thing))) {
                openThing(id)
            }
        }
    }

    /// The notes you wrote on things (`AttachedNotes`): "plumber" finds the
    /// payment whose note says so. The note is the name, what it is on the
    /// line under it, and it opens that thing.
    private var attachedHits: [Hit] {
        AttachedNotes.shared.notes.map { note in
            Hit(id: "attached:" + note.id, group: TraySearch.you, name: note.text,
                anyWord: true, line: note.name, mark: .glyph("note.text")) {
                switch note.door {
                case .thing(let id):
                    openThing(id)
                case .person(let name):
                    landInSettings(.contacts(name))
                case .app(let seat):
                    DSHaptic.selection()
                    close()
                    route.openAccount(BridgeRouter.destination(forID: seat))
                }
            }
        }
    }

    /// What you hold, one row a coin across every wallet (`WalletPortfolio`),
    /// its value at the edge through Hide balances; "ethereum" finds ETH.
    private var holdingHits: [Hit] {
        holdings.map { p in
            Hit(id: "hold:" + p.symbol, group: CategoryFold.walletRoom, name: p.symbol,
                aliases: TraySearch.aliases(forSymbol: p.symbol), tier: .money,
                line: p.holders.prefix(2).map(\.label).joined(separator: " · "),
                trailing: .money(WalletValue.money(p.usd)), mark: .asset(p.symbol)) {
                // Home, with the token's own sheet up.
                chrome.walletScope = nil
                chrome.landWallet(on: .home)
                chrome.tokenPending = p.symbol
                pick(CategoryFold.walletRoom)
            }
        }
    }

    /// Things you kept whose title has a word starting with the words — a
    /// transfer ("Sent 0.5 ETH"), a play, a mail — under the category of the
    /// app they came from, two a group at most (§1185). Read off the store by
    /// title alone, newest first; the rest of the words are Find's.
    private func thingHits(_ words: String) -> [Hit] {
        let q = TraySearch.normalized(words)
        guard q.count >= 2 else { return [] }
        let kept = NoteSheetSource.keptSource, watched = TokenWatch.source
        var seen = Set<UUID>()
        var out: [Hit] = []
        for term in [q] + TraySearch.otherNames(q) {
            var d = FetchDescriptor<Thing>(predicate: #Predicate<Thing> { $0.title.localizedStandardContains(term) },
                                           sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
            d.fetchLimit = Self.thingFetch
            for thing in (try? context.fetch(d)) ?? []
                where thing.isLive && thing.source != kept && thing.source != watched {
                guard seen.insert(thing.id).inserted, let hit = thingHit(thing) else { continue }
                out.append(hit)
            }
        }
        return out
    }

    /// One thing as a hit, under its category, opening its sheet or page;
    /// the line says where it came from and when, unless it says where the
    /// words are.
    private func thingHit(_ thing: Thing, line: String? = nil, given: TraySearch.Match? = nil) -> Hit? {
        guard thing.isLive, let group = BridgeCatalog.category(forSource: thing.source) else { return nil }
        // The Mac carries no wallet (prd §1893): no transfer is found there.
        guard WalletHere.isOn || !WalletHere.isWalletSource(thing.source) else { return nil }
        let id = thing.id
        return Hit(id: "thing:" + id.uuidString, group: group, name: thing.title,
                   tier: .thing, anyWord: true, given: given, line: line ?? Self.whence(thing),
                   mark: .icon(thing.source, symbol: nil)) { openThing(id) }
    }

    private static func whence(_ thing: Thing) -> String {
        BridgeCatalog.seatName(forSource: thing.source) + " · "
            + thing.capturedAt.formatted(.dateTime.month(.abbreviated).day())
    }

    /// THE WORDS INSIDE THINGS (prd §1211 items 1–2): a post's text, a
    /// card's back, a page's words, a screenshot's read text — the line
    /// shows them where they stand — and past four letters what the words
    /// MEAN, through Find's engine (`Retriever`), over your newest things.
    private func bodyHits(_ words: String, excluding titled: Set<String>) -> [Hit] {
        let q = TraySearch.normalized(words)
        guard q.count >= 3 else { return [] }
        let live = thingCorpus.live
        var seen = titled
        var out: [Hit] = []
        for thing in live where out.count < Self.bodyCap {
            guard let snippet = Self.snippet(of: q, in: thing),
                  seen.insert("thing:" + thing.id.uuidString).inserted,
                  let hit = thingHit(thing, line: snippet, given: .word) else { continue }
            out.append(hit)
        }
        if q.count >= Self.wordsFloor {
            var meant = 0
            for thing in Retriever.find(q, in: live).hits where meant < Self.meaningCap {
                guard seen.insert("thing:" + thing.id.uuidString).inserted,
                      let hit = thingHit(thing, given: .inside) else { continue }
                out.append(hit)
                meant += 1
            }
        }
        return out
    }

    /// The words where they stand in a thing's body, a few words either
    /// side: its post, the source's abstract, the page or picture's read
    /// text, or its own text when that is not a link.
    static func snippet(of words: String, in thing: Thing) -> String? {
        let fields = [thing.postText, thing.summary, thing.enrichedText,
                      thing.content.hasPrefix("http") ? nil : thing.content]
        for case let text? in fields where !text.isEmpty {
            guard let r = text.range(of: words, options: [.caseInsensitive, .diacriticInsensitive]) else { continue }
            let start = text.index(r.lowerBound, offsetBy: -28, limitedBy: text.startIndex) ?? text.startIndex
            let end = text.index(r.upperBound, offsetBy: 60, limitedBy: text.endIndex) ?? text.endIndex
            var out = text[start..<end].split(whereSeparator: \.isWhitespace).joined(separator: " ")
            // Whole words at the cut edges.
            if start > text.startIndex, let space = out.firstIndex(of: " ") { out = "…" + out[out.index(after: space)...] }
            if end < text.endIndex, let space = out.lastIndex(of: " ") { out = out[..<space] + "…" }
            return out
        }
        return nil
    }

    /// The word a typo meant (prd §1211 item 3): the closest one your
    /// newest things' titles use, never the words themselves.
    private func corrected(_ words: String) -> String? {
        var vocab = Set<String>()
        for thing in thingCorpus.live {
            for word in thing.title.lowercased().split(whereSeparator: { !$0.isLetter }) where word.count >= 4 {
                vocab.insert(String(word))
            }
        }
        let list = Array(vocab).sorted()
        guard let i = TraySearch.closest(words, among: list, limit: 1).first,
              list[i] != TraySearch.normalized(words).lowercased() else { return nil }
        return list[i]
    }

    /// The shortest words Find's engine searches your notes by.
    static let wordsFloor = 4

    /// How many things a word reads off the store before ranking.
    static let thingFetch = 40

    /// A pasted address: the wallet you watch, by its name, or Watch this
    /// wallet with the address already typed.
    private func addressHits(_ words: String) -> [Hit] {
        guard WalletHere.isOn, TraySearch.isEVMAddress(words) else { return [] }
        let short = WalletStore.shortAddress(words)
        if let entry = WalletStore.shared.addresses.first(where: { WalletWatch.sameAddress($0.address, words) }) {
            return [Hit(id: "addr:" + entry.address, group: CategoryFold.walletRoom,
                        name: entry.label.isEmpty ? short : entry.label, given: .exact,
                        line: entry.label.isEmpty ? nil : short, mark: .face(.wallet(entry.address))) {
                chrome.landOnAccount(entry.address)
                pick(CategoryFold.walletRoom)
            }]
        }
        return [Hit(id: "watch:" + words, group: CategoryFold.walletRoom,
                    name: String(localized: "Follow this account"), tier: .add, given: .exact,
                    line: short, mark: .glyph("plus")) {
            chrome.searchDraft = words
            chrome.walletFollowPending = true
            pick(CategoryFold.walletRoom)
        }]
    }

    /// The tray closes, then Settings rises on what was found.
    /// GENERATIVE SEARCH LEADS (prd §1209): what the words could make a
    /// page of — a person, an app you have, a category, a span, the words —
    /// each a row that composes that page over the Feed.
    private func pivotFound(_ words: String) -> [Found] {
        let apps = bridges.bridges.filter { $0.status != .paused }.map(\.name)
        // A person is offered once, as a chip above (prd §1589): "Everything
        // with Sam" as a row too said Sam three times.
        let offers = PivotCompose.resolve(words, apps: apps, categories: categories).filter {
            if case .person = $0.subject { return false }
            return true
        }
        guard !offers.isEmpty else { return [] }
        let hits = offers.map { q in
            Hit(id: "pivot:" + q.id, group: Self.pivotGroup, name: q.offerTitle,
                line: q.subject == .span ? nil : q.spanLabel, pivot: q, mark: pivotMark(q)) { openPivot(q) }
        }
        return [Found(id: Self.pivotGroup, title: String(localized: "Everything"),
                      glyph: "text.magnifyingglass", hits: hits)]
    }

    private func pivotMark(_ q: PivotQuery) -> Mark {
        switch q.subject {
        case .person: .glyph("person")
        case .app(let name): .face(.app(name))
        case .category(let name): .glyph(CategoryFold.glyph(for: name))
        case .words, .span: .glyph("text.magnifyingglass")
        }
    }

    private func openPivot(_ q: PivotQuery) {
        DSHaptic.selection()
        close()
        // Over a sheet still closing, a second one is refused.
        if route.sheet != nil || !route.path.isEmpty {
            route.path = []
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450))
                chrome.pivot = q
            }
        } else {
            chrome.pivot = q
        }
    }

    /// WITH TOKENS (prd §1211 item 4): one page — the person or app, the
    /// time, the words typed after them — offered with its facts, and its
    /// newest things under it.
    private func tokenFound(_ words: String) -> [Found] {
        let subject = tokens.lazy.compactMap(\.subject).first
        let span = tokens.first { $0.span != nil }
        guard subject != nil || span != nil else { return [] }
        var q = PivotQuery(subject: subject ?? (words.isEmpty ? .span : .words(words)),
                           span: span?.span, spanLabel: span?.label)
        if subject != nil, !words.isEmpty { q.narrow = words }
        let rows = PivotCompose.things(for: q, context: context)
        preview[q.id] = rows.isEmpty ? String(localized: "Nothing yet")
            : PivotCompose.facts(rows, next: PivotCompose.next(in: rows))
        let line = [q.subject == .span ? nil : q.spanLabel, q.narrow.map { "“\($0)”" }]
            .compactMap { $0 }.joined(separator: " · ")
        var out = [Found(id: Self.pivotGroup, title: String(localized: "Everything"), glyph: "text.magnifyingglass",
                         hits: [Hit(id: "pivot:" + q.id, group: Self.pivotGroup, name: q.offerTitle,
                                    line: line.isEmpty ? nil : line, pivot: q, mark: pivotMark(q)) { openPivot(q) }])]
        let newest = rows.prefix(Self.tokenRows).compactMap { thingHit($0) }
        if !newest.isEmpty {
            out.append(Found(id: "tokenThings", title: String(localized: "Newest"), glyph: nil, hits: newest))
        }
        return out
    }

    /// The tokens the words could be (prd §1211 item 4): people and apps
    /// they name, and a time they say or begin to — one of each kind in the
    /// field at most.
    private func tokenSuggestions(_ words: String) -> [SearchToken] {
        let folded = words.lowercased().trimmingCharacters(in: .whitespaces)
        guard folded.count >= 2 else { return [] }
        let hasSubject = tokens.contains { $0.subject != nil }
        let hasSpan = tokens.contains { $0.span != nil }
        let time = PivotWords.timeSpan(in: words)
        let rest = (time?.rest ?? words).trimmingCharacters(in: .whitespaces)
        var out: [SearchToken] = []
        if !hasSubject, rest.count >= 2 {
            let people = ContactIndexSources.contacts
                .filter { !$0.isUnnamed && !ContactIndexSources.isYours($0) }
                .compactMap { c -> (Contact, TraySearch.Match)? in
                    guard let m = TraySearch.match(c.name, rest, anyWord: true), m <= .word else { return nil }
                    return (c, m)
                }
                .sorted { $0.1 < $1.1 }
            out += people.prefix(2).map { Self.personToken($0.0.id, $0.0.name) }
            let apps = bridges.bridges.filter { $0.status != .paused }.map(\.name)
                .filter { TraySearch.match($0, rest).map { $0 <= .prefix } ?? false }
            out += apps.prefix(2).map(Self.appToken)
        }
        if !hasSpan {
            if let time {
                out.append(SearchToken(id: "span:" + time.label, label: time.label, glyph: "calendar", span: time.span))
            } else if folded.count >= 3 {
                out += Self.spanPhrases.filter { $0.hasPrefix(folded) }.compactMap(Self.spanToken)
            }
        }
        return Array(out.prefix(4))
    }

    static let spanPhrases = ["today", "yesterday", "this week", "last week", "this month", "last month"]

    private static func personToken(_ id: String, _ name: String) -> SearchToken {
        SearchToken(id: "person:" + id, label: name, glyph: "person", subject: .person(id: id, name: name))
    }

    private static func appToken(_ app: String) -> SearchToken {
        SearchToken(id: "app:" + app, label: app, glyph: "square.grid.2x2", subject: .app(app))
    }

    private static func spanToken(_ phrase: String) -> SearchToken? {
        guard let found = PivotWords.timeSpan(in: phrase) else { return nil }
        return SearchToken(id: "span:" + found.label, label: found.label, glyph: "calendar", span: found.span)
    }

    /// Take a token: the words it came from leave the field, and a time
    /// said with a name becomes its own token.
    private func take(_ token: SearchToken) {
        DSHaptic.selection()
        let time = PivotWords.timeSpan(in: query)
        if token.span != nil {
            query = time?.rest ?? ""
        } else {
            if let time, !tokens.contains(where: { $0.span != nil }) {
                tokens.append(SearchToken(id: "span:" + time.label, label: time.label, glyph: "calendar", span: time.span))
            }
            query = ""
        }
        tokens.removeAll { $0.id == token.id }
        // The person or app first, then the time, as the offer reads.
        if token.subject != nil { tokens.insert(token, at: 0) } else { tokens.append(token) }
        suggestions = []
    }

    /// What an empty search offers (prd §1211 item 5): the person you dealt
    /// with last, your busiest app this week, and two times.
    private func trySuggestions() -> [SearchToken] {
        var out: [SearchToken] = []
        let people = ContactIndexSources.contacts
            .filter { $0.kind == .person && $0.lead.kind != .wallet && !$0.isUnnamed
                && !ContactIndexSources.isYours($0) && $0.lastActedAt != nil }
        if let c = people.max(by: { ($0.lastActedAt ?? .distantPast) < ($1.lastActedAt ?? .distantPast) }) {
            out.append(Self.personToken(c.id, c.name))
        }
        let week = Date.now.addingTimeInterval(-7 * 86_400)
        let connected = Set(bridges.bridges.filter { $0.status != .paused }.map(\.name))
        var counts: [String: Int] = [:]
        for thing in thingCorpus.live where thing.capturedAt >= week {
            let app = BridgeCatalog.seatName(forSource: thing.source)
            if connected.contains(app) {
                counts[app, default: 0] += 1
                yourAppSource[app] = thing.source
            }
        }
        // Your apps as their icons (2026-12-15): three small chips were the
        // whole of an empty search.
        yourApps = counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
        out += ["yesterday", "last week"].compactMap(Self.spanToken)
        return out
    }

    static let pivotGroup = "pivot"

    /// A person or a calendar: its page in Library, where you stand.
    private func landInSettings(_ landing: SettingsLanding) {
        DSHaptic.selection()
        close()
        chrome.settingsLanding = landing
    }

    /// Open a thing's sheet or page.
    private func openThing(_ id: UUID) {
        DSHaptic.selection()
        close()
        if let url = URL(string: "casberi://thing/\(id.uuidString)") { openURL(url) }
    }

    /// Read what the kinds need once the field is focused: notes, the
    /// phone's calendars, what you hold, and the readings Settings keeps.
    private func readKinds() async {
        let you = NoteSheetSource.keptSource
        var d = FetchDescriptor<Thing>(predicate: #Predicate<Thing> { $0.source == you },
                                       sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        d.fetchLimit = 2_000
        noteCorpus = ((try? context.fetch(d)) ?? []).filter { $0.isLive && Pinboard.inRoom($0) }
        // The last reading of every wallet, never a fetch: the demo's own
        // fixture, else each wallet's stored sample (`WalletPortfolio`).
        let portfolio = DemoMode.isActive
            ? WalletPortfolio.demoFixture(account: WalletPortfolio.demoAccountHeld(scopeTo: nil, only: nil))
            : WalletPortfolio.from(groups: WalletIngest.lastKnownHoldingsByWallet())
        holdings = WalletHere.isOn ? portfolio.positions.filter { $0.usd >= 1 } : []
        // People are found from the index's snapshot, which only Settings
        // and the book built; build it here so a person is found first time.
        _ = ContactIndexSources.rebuild(context: context)
        for room in Following.Room.allCases { FollowingReading.shared.refresh(room, context: context) }
        await SubscriptionsReading.shared.refresh(context)
        let kept = NoteSheetSource.keptSource, watched = TokenWatch.source
        var recent = FetchDescriptor<Thing>(predicate: #Predicate<Thing> { $0.source != kept && $0.source != watched },
                                            sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        recent.fetchLimit = Self.corpusSize
        thingCorpus = ((try? context.fetch(recent)) ?? []).filter(\.isLive)
        AttachedNotes.shared.refresh(in: context, seats: bridges.bridges.map { ($0.id, $0.name) })
        tries = trySuggestions()
        recentSearches = TraySearchHistory.load()
        // The pages search makes, in Spotlight too (item 8), once a day.
        if !SpotlightIndex.pagesFresh {
            SpotlightIndex.indexPages(people: ContactIndexSources.contacts,
                                      apps: bridges.bridges.filter { $0.status != .paused }.map(\.name))
        }
        kindsRead += 1
    }

    /// THE HITS FOR THE WORDS, BY CATEGORY (prd §1185, user: "if i search
    /// meta it could show it in markets, day (calendar if i had), agents and
    /// so on"). Every kind becomes candidates and `TraySearch` groups them:
    /// the place you stand in first, a group holding the exact name next,
    /// then You, Markets and the dock's order. When nothing matches, the
    /// names closest to the words, under "Closest to".
    private func search(_ words: String) -> [Found] {
        let titled = thingHits(words)
        let hits = nameHits + kindHits + noteHits(words) + attachedHits
            + holdingHits + titled + bodyHits(words, excluding: Set(titled.map(\.id))) + addressHits(words)
        let candidates = hits.enumerated().map { i, hit in
            TraySearch.Candidate(index: i, group: hit.group, name: hit.name, aliases: hit.aliases,
                                 tier: hit.tier, anyWord: hit.anyWord, given: hit.given)
        }
        let groups = TraySearch.groups(candidates, query: words, standing: standingGroup,
                                       dockOrder: CategoryOrder.current)
        if !groups.isEmpty {
            return groups.map { g in
                Found(id: g.name, title: g.name == TraySearch.you ? HomeScope.title : g.name,
                      glyph: g.name == TraySearch.you ? nil
                          : g.name == TraySearch.contacts ? "person.2" : CategoryFold.glyph(for: g.name),
                      hits: g.hits.map { said(hits[$0.index], for: words) })
            }
        }
        let pool = nameHits.filter { !$0.id.hasPrefix("cat:") } + addHits
        let near = TraySearch.closest(words, among: pool.map(\.name))
        var out: [Found] = []
        // A typo in a thing's word: what the word it meant finds (item 3).
        if let fixed = corrected(words) {
            let titledFixed = thingHits(fixed)
            let found = titledFixed + bodyHits(fixed, excluding: Set(titledFixed.map(\.id)))
            if !found.isEmpty {
                out.append(Found(id: "fixed", title: String(localized: "Showing “\(fixed)”"), glyph: nil,
                                 hits: Array(found.prefix(4))))
            }
        }
        if !near.isEmpty {
            out.append(Found(id: "closest", title: String(localized: "Closest to “\(words)”"), glyph: nil,
                             hits: near.map { pool[$0] }))
        }
        return out
    }

    /// An app found through its maker says so ("meta" finds Instagram,
    /// "Made by Meta"), or the row would not say why it is there.
    private func said(_ hit: Hit, for words: String) -> Hit {
        guard TraySearch.match(hit.name, words) == nil else { return hit }
        var out = hit
        if hit.line == nil, let maker = Self.maker(hit.name).first, TraySearch.match(maker, words) != nil {
            out.line = String(localized: "Made by \(maker)")
        } else if let alias = hit.aliases.first(where: { TraySearch.match($0, words) != nil }) {
            // The other name that found it, so its bold says why (prd §1589):
            // "ethereum" lights ETH's line.
            out.line = [alias, hit.line].compactMap { $0 }.joined(separator: " · ")
        }
        return out
    }

    @ViewBuilder
    private var searchResults: some View {
        let words = query.trimmingCharacters(in: .whitespaces)
        VStack(alignment: .leading, spacing: 0) {
            // What the words could be, as tokens (prd §1211 item 4).
            if !suggestions.isEmpty {
                tokenStrip(suggestions)
                    .padding(.top, DS.Space.s2)
            }
            ForEach(Array(results.enumerated()), id: \.element.id) { index, group in
                VStack(alignment: .leading, spacing: 0) {
                if !group.title.isEmpty {
                // A group's word alone (prd §1733): the glyph beside it was
                // a second mark over rows that each wear their own.
                Text(verbatim: group.title).dsText(.label15)
                .foregroundStyle(DS.textSecondary)
                .padding(.top, DS.Space.s3)
                .accessibilityAddTraits(.isHeader)
                } else {
                    Color.clear.frame(height: DS.Space.s2)
                }
                ForEach(group.hits) { hit in hitRow(hit) }
                }
                // The groups settle in one after another (prd §1208l).
                .transition(reduceMotion ? .opacity
                            : .opacity.combined(with: .offset(y: 8))
                                .animation(DS.Motion.standard.delay(Double(min(index, 5)) * 0.04)))
            }
            // Nothing, said once the search for these words has run, then
            // Find. The market's answer stands in its group (prd §1467): no
            // look-up row to hand the words on.
            if results.isEmpty, resultsFor == words {
                Text("Nothing you have is called “\(words)”.")
                    .dsText(.body20)
                    .foregroundStyle(DS.textSecondary)
                    .padding(.top, DS.Space.s3)
                // A bank no row names is reached through SimpleFIN.
                LinkMissing { app in
                    if let yours = bridges.bridges.first(where: { $0.name == app && $0.status != .paused }) {
                        route.pushBridge(BridgeRouter.destination(forID: yours.id))
                    } else {
                        route.openSetup(forOffer: app)
                    }
                }
            }
            // Your things, through Find: the one search over everything kept.
            // **ONE DOOR TO EVERYTHING (prd §1733):** while the results lead
            // with "Everything that says …", this second row to the same
            // things is not drawn; Return still takes it.
            if !words.isEmpty, !results.contains(where: { $0.id == Self.pivotGroup }) {
            Button(action: searchThings) {
                HStack(spacing: DS.Space.s3) {
                    roundIcon("magnifyingglass", ink: DS.textPrimary, fill: DS.surfaceRaised, bounces: false)
                    Text("Search your things for “\(words)”")
                        .dsText(.body20)
                        .foregroundStyle(DS.textPrimary)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: Self.resultHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
            }
        }
    }

    /// Tokens to take, in a line that scrolls sideways.
    private func tokenStrip(_ offered: [SearchToken]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: DS.Space.s2) {
                ForEach(offered) { token in
                    Button {
                        withAnimation(reduceMotion ? DS.Motion.standard : DS.Motion.glide) {
                            take(token)
                        }
                    } label: {
                        Text(verbatim: token.label)
                            .dsText(.heading20)
                            .foregroundStyle(DS.textPrimary)
                            .padding(.horizontal, DS.Space.s3)
                            .padding(.vertical, DS.Space.s3)
                            .background(DSBubble.lifted, in: DSBubble.reply())
                            // Under Reduce Motion it fades where it goes (prd §1589).
                            .modifier(TokenFlight(id: token.id, space: tokenSpace,
                                                  isSource: !tokens.contains(token), flies: !reduceMotion))
                    }
                    .buttonStyle(PressSpring())
                }
            }
        }
        .scrollIndicators(.hidden)
        // As tall as its chips: a horizontal scroll proposed less than their
        // height and the card's glass cut their bottoms (seen, prd §1714,
        // now that Try shows every time Search opens).
        .fixedSize(horizontal: false, vertical: true)
    }

    /// AN EMPTY SEARCH TEACHES (prd §1211 item 5): what you searched lately,
    /// then what you could, each a token.
    @ViewBuilder
    private var searchHome: some View {
        if !yourApps.isEmpty {
            SourcesQuickStrip(title: String(localized: "Your apps"), apps: yourApps, adds: false, named: true,
                            needs: { _ in false }, settings: { _ in nil }) { pick(yourAppSource[$0] ?? $0) }
                .padding(.top, DS.Space.s3)
                .padding(.bottom, DS.Space.s4)
        }
        if !recentSearches.isEmpty {
            HStack {
                Text("Recent searches").dsText(.label15).foregroundStyle(DS.textSecondary)
                Spacer(minLength: 0)
                Button {
                    DSHaptic.selection()
                    recentSearches = []
                    TraySearchHistory.clear()
                } label: {
                    // Its words end on the rows' trailing column (design pass
                    // D48): a centred 44pt target left them ~7pt short.
                    Text("Clear").dsText(.label15).foregroundStyle(DS.pickInk)
                        .frame(minWidth: DS.Hit.min, minHeight: DS.Hit.min, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
            }
            .accessibilityAddTraits(.isHeader)
            ForEach(recentSearches, id: \.self) { words in
                // An address is its tail (prd §1553, design pass D47); the
                // tap still searches the whole of it.
                hitRow(Hit(id: "recent:" + words, group: "",
                           name: Self.isAddress(words) ? AddressTail.short(words) : words,
                           mark: .glyph("clock.arrow.circlepath")) {
                    DSHaptic.selection()
                    query = words
                })
            }
        }
        if !tries.isEmpty {
            Text("Try").dsText(.label15).foregroundStyle(DS.textSecondary)
                .padding(.top, recentSearches.isEmpty ? 0 : DS.Space.s3)
                .padding(.bottom, DS.Space.s2)
                .accessibilityAddTraits(.isHeader)
            tokenStrip(tries)
        }
    }

    /// A hex address (an account, an Aztec address, a contract): words a
    /// recent search draws as its tail.
    private static func isAddress(_ words: String) -> Bool {
        let q = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 42, q.lowercased().hasPrefix("0x") else { return false }
        return q.dropFirst(2).allSatisfy(\.isHexDigit)
    }

    private func submit() {
        // Results still answering older words never take Return (prd §1589).
        guard tokens.isEmpty ? resultsFor == query.trimmingCharacters(in: .whitespaces) : true else {
            searchThings()
            return
        }
        if let top = results.first?.hits.first, top.trailing.map({ if case .returns = $0 { true } else { false } }) == true {
            remember(top.name)
            top.act()
        } else if let top = results.first?.hits.first, top.pivot != nil {
            rememberSearch()
            top.act()
        } else {
            searchThings()
        }
    }

    /// Keep one name, for an empty search to offer.
    private func remember(_ name: String) {
        recentSearches = TraySearchHistory.add(name, to: recentSearches)
    }

    /// The hit whose name IS the words, among the places you can go: an app,
    /// an account or a category, never a thing, an app to add or a page.
    private func exactHit(in found: [Found], words: String) -> Hit? {
        guard !words.isEmpty else { return nil }
        // Only a place: a category, then an app, then an account — never a
        // calendar, a note, a person or a thing that shares the name.
        let named = found.filter { $0.id != Self.pivotGroup }.flatMap(\.hits).filter {
            $0.pivot == nil && $0.name.compare(words, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
        func rank(_ hit: Hit) -> Int? {
            if hit.id.hasPrefix("cat:") { return 0 }
            guard categories.contains(where: { hit.id.hasPrefix($0 + ":") }) || hit.id.hasPrefix("addr:") else { return nil }
            if case .face(let face) = hit.mark {
                switch face {
                case .app: return 1
                case .wallet: return 2
                default: return nil
                }
            }
            return nil
        }
        return named.compactMap { h in rank(h).map { (h, $0) } }.min { $0.1 < $1.1 }?.0
    }

    /// Keep the words searched, tokens first, for an empty search to offer.
    private func rememberSearch() {
        let words = (tokens.map(\.label) + [query.trimmingCharacters(in: .whitespaces)])
            .filter { !$0.isEmpty }.joined(separator: " ")
        guard !words.isEmpty else { return }
        recentSearches = TraySearchHistory.add(words, to: recentSearches)
    }

    /// The words you typed, bold where a row says them (prd §1211 item 6).
    static func marked(_ text: String, _ words: String) -> AttributedString {
        var out = AttributedString(text)
        for word in words.split(whereSeparator: \.isWhitespace) where word.count >= 2 {
            var from = out.startIndex
            while from < out.endIndex,
                  let r = out[from...].range(of: String(word), options: [.caseInsensitive, .diacriticInsensitive]) {
                out[r].inlinePresentationIntent = .stronglyEmphasized
                from = r.upperBound
            }
        }
        return out
    }

    private func hitRow(_ hit: Hit) -> some View {
        // The words these results answer, never newer ones still waiting
        // (prd §1589): bold must say why THIS row is here.
        let words = resultsFor.isEmpty ? query.trimmingCharacters(in: .whitespaces) : resultsFor
        let counted = hit.pivot.flatMap { preview[$0.id] }
        let line = [hit.line, counted].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return Button {
            // What you looked for, not the letters on the way (prd §1589):
            // a page keeps its words, a thing or an app its name.
            if hit.pivot != nil || hit.id.hasPrefix("watch:") || hit.id.hasPrefix("addr:") { rememberSearch() }
            else if !hit.id.hasPrefix("recent:") { remember(hit.name) }
            hit.act()
        } label: {
            HStack(spacing: DS.Space.s3) {
                Group {
                    switch hit.mark {
                    case .face(let face):
                        itemFace(FolderItem(id: hit.id, name: hit.name, face: face, lit: false, act: hit.act))
                    case .glyph(let glyph):
                        roundIcon(glyph, ink: DS.textPrimary, fill: DS.surfaceRaised, bounces: false)
                    case .icon(let name, let symbol):
                        BridgeIcon(name: name, size: Self.icon, circular: true, symbol: symbol)
                    case .asset(let symbol):
                        AssetMark(name: symbol, size: Self.icon)
                    case .dot(let color):
                        Circle().fill(color).frame(width: 14, height: 14)
                    case .image(let url, let lettered, let onWhite):
                        WatchFace(url: url, lettered: lettered, size: Self.icon, onWhite: onWhite)
                    }
                }
                .frame(width: Self.icon, height: Self.icon)
                // At the accessibility sizes the edge stands under the words,
                // as `DSFeedRow`'s does, so a figure is never cut (spec
                // 2026-12-10 item 44).
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 2) {
                        hitWords(hit, line: line, words: words)
                        trailing(hit.trailing)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    hitWords(hit, line: line, words: words)
                    Spacer(minLength: DS.Space.s2)
                    trailing(hit.trailing)
                }
            }
            .frame(minHeight: Self.resultHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityElement(children: .combine)
    }

    /// A hit's name over its line, the line in `DSFeedRow`'s grey.
    private func hitWords(_ hit: Hit, line: String, words: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Self.marked(hit.name, words))
                .dsText(.body20)
                .foregroundStyle(DS.textPrimary)
                .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
            if !line.isEmpty {
                Text(Self.marked(line, words))
                    .dsText(.subhead15)
                    .foregroundStyle(DS.textSecondary)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
            }
        }
    }

    /// A hit's edge: Add, a figure, or a quote with its day's move.
    @ViewBuilder
    private func trailing(_ trailing: Trailing?) -> some View {
        switch trailing {
        case .word(let word):
            // A verb at the trailing edge is one shape everywhere (spec
            // 2026-12-10 item 41): the word in the pick's ink.
            DSPushRowTrail(fact: Text(verbatim: word), factTone: DS.pickInk, opens: false)
        case .money(let figure):
            Text(verbatim: figure)
                .dsText(.price20)
                .monospacedDigit()
                .foregroundStyle(DS.textPrimary)
                .lineLimit(1)
        case .returns:
            HStack(spacing: DS.Space.s1) {
                Text("Return").dsText(.subhead15)
                Image(systemName: "return").dsGlyph(.caption)
            }
            .foregroundStyle(DS.textTertiary)
            .accessibilityHidden(true)
        case nil:
            EmptyView()
        }
    }

    static let resultHeight: CGFloat = DSFeed.headHeight + 2 * FeedScreen.rowAir

    /// Hand the words to Find and close the tray.
    private func searchThings() {
        let words = query.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return }
        DSHaptic.selection()
        rememberSearch()
        close()
        chrome.openFind(words)
    }

    static let searchHeight: CGFloat = 40

    // MARK: - A row's items (prd §1133, §1133b)

    /// Everything a row holds, all drawn (the "+N" folder that opened them
    /// is deleted, §1133b): every app and account, and the room's act.
    private struct Folder {
        var items: [FolderItem]
        var action: DSRoomAction?
    }

    private struct FolderItem: Identifiable {
        enum Face { case app(String), wallet(String), place(String), person(Contact) }
        let id: String
        let name: String
        let face: Face
        let lit: Bool
        /// An app's account page, offered on a long press (prd §1159).
        var settings: (() -> Void)? = nil
        /// An account's address: its hold copies, shows and sends (prd §1589).
        var address: String? = nil
        let act: () -> Void
    }

    /// What a category's folder holds. The Wallet's is read off the store,
    /// so it is whole from any room: your addresses, then its apps. A room standing on screen that publishes its
    /// accounts shows those; otherwise a category's apps.
    private func folder(for category: String) -> Folder {
        let standing = standingCategory == category
        let room = mergedRoom(in: category)
        if room == CategoryFold.walletRoom {
            let scope = standing ? chrome.walletScope : nil
            let addresses = WalletStore.shared.addresses.map { addr in
                FolderItem(id: addr.address,
                           name: addr.label.isEmpty ? WalletStore.shortAddress(addr.address) : addr.label,
                           face: .wallet(addr.address),
                           lit: scope?.caseInsensitiveCompare(addr.address) == .orderedSame,
                           address: addr.address) {
                    chrome.landOnAccount(addr.address)
                    pick(CategoryFold.walletRoom)
                }
            }
            let apps = rowApps(in: category).map { seat in
                let id = RoomAccounts.scopeID(seat)
                return appItem(seat, id: id, lit: scope == id)
            }
            // No act on the Wallet's row (user, 2026-10-19: "the others do
            // not"): Follow a wallet is the Wallet's own + menu, and a typed
            // address still offers it from the field.
            return Folder(items: addresses + apps, action: nil)
        }
        if standing, let rail = chrome.accountRail,
           rail.source == filter.source {
            let items = rail.slots.filter { !$0.id.isEmpty }.map { slot in
                FolderItem(id: slot.id, name: slot.name, face: Self.face(slot),
                           lit: slot.isShowing(rail.scope)) {
                    DSHaptic.selection()
                    close()
                    rail.onPick(slot.id)
                }
            }
            let action = rail.action.map { act in
                DSRoomAction(title: act.title, symbol: act.symbol) { close(); act.run() }
            }
            return Folder(items: items, action: action)
        }
        let scope = room.flatMap { chrome.mergedScope[$0] }
        let items = rowApps(in: category).map { seat in
            let id = RoomAccounts.scopeID(seat)
            let lit = standing && (room != nil ? scope == id : filter.source == seat.source)
            return appItem(seat, id: id, lit: lit)
        }
        return Folder(items: items, action: nil)
    }

    /// An app's icon: a tap lands in the room scoped to it, and a long press
    /// offers Open and Settings, its account page (prd §1159) — the page
    /// its row in Settings opens, reached from where the app is drawn.
    private func appItem(_ seat: RoomAccounts.Seat, id: String, lit: Bool) -> FolderItem {
        let bridgeID = bridges.bridges.first { $0.name == seat.name || $0.id == seat.source }?.id
            ?? BridgeRouter.id(forOffer: seat.name)
        let settings: (() -> Void)? = bridgeID.map { bridgeID in
            { accountPage(BridgeRouter.destination(forID: bridgeID)) }
        }
        return FolderItem(id: id, name: seat.name, face: .app(seat.mark), lit: lit, settings: settings) {
            pick(seat.source ?? seat.name)
        }
    }

    private static func face(_ slot: DSAccountSlot) -> FolderItem.Face {
        switch slot.faces.first {
        case .wallet(let address)?: .wallet(address)
        case .mark(_, let source)?, .avatar(_, let source)?: .app(source)
        case nil: slot.symbol.map { .place($0) } ?? .app(slot.name)
        }
    }

    /// A row: its name on a line of its own, and under it a run of icons —
    /// its lead (the category's disc, or Home's), the room's act (Follow a
    /// wallet, New account) next, never last (§1107: "it shouldn't go at the
    /// bottom b/c someone may have tons of things there"), then every item,
    /// the one showing ringed in pink, six to a line at the card's full width
    /// (prd §1133c, user: "each category starts on the line below the
    /// category, so You's six tiles all fit on one row"). The App Library's
    /// grammar: a name, then its icons in one grid; every line the same six
    /// columns, You's places on one line, a long category simply running on.
    @ViewBuilder
    private func itemFace(_ item: FolderItem) -> some View {
        switch item.face {
        case .app(let mark):
            BridgeIcon(name: mark, size: Self.icon)
                .overlay {
                    if item.lit {
                        RoundedRectangle(cornerRadius: Self.icon * 0.26, style: .continuous)
                            .stroke(DS.brand, lineWidth: 2).padding(-3)
                    }
                }
        case .wallet(let address):
            // No caption in the tray, so the face says who (prd §1388).
            WalletFace(address: address, size: Self.icon, circular: true,
                       monogram: WalletFace.monogram(label: item.name, address: address))
                .overlay { if item.lit { Circle().stroke(DS.brand, lineWidth: 2).padding(-3) } }
        case .place(let glyph):
            roundIcon(glyph, ink: DS.brand, fill: item.lit ? Color.white : DS.surfaceRaised,
                      bounces: item.lit)
        case .person(let contact):
            ContactFace(contact: contact, size: Self.icon)
        }
    }

    /// An account's hold (prd §1589): show it, copy its address, send to it.
    // MARK: - Pieces

    /// The round icon: a glyph on a plain disc, and the standing place's
    /// disc a step lighter, its glyph filled.
    private func roundIcon(_ glyph: String, ink: Color, fill: Color, bounces: Bool) -> some View {
        Circle()
            .fill(fill)
            .overlay(
                Image(systemName: glyph)
                    .dsGlyph(.subhead, weight: .medium)
                    .foregroundStyle(ink)
                    .symbolEffect(.bounce.up, value: bounces ? bounceTick : 0)
            )
            .frame(width: Self.icon, height: Self.icon)
            .animation(DS.Motion.standard, value: fill)
    }

    /// One mark's arrival in the cascade: fades and grows in, one step after
    /// the mark before it. Under Reduce Motion it is simply there.
    // MARK: - Acts

    /// Land in a room. A category label resolves through `CategoryFold.landing`
    /// inside `MainSurface`'s `sourceRequest` handler, the way a chip tap did.
    private func pick(_ target: String) {
        DSHaptic.selection()
        close()
        if !route.path.isEmpty { route.path = [] }
        chrome.lastChipTouch = Date.timeIntervalSinceReferenceDate
        chrome.sourceRequest = target
    }

    /// Casberi's own settings: the folder, as its tile opens it (§1111,
    /// §1405), through the pick Library answers.
    private func openSettings() {
        DSHaptic.selection()
        close()
        // Settings are on the Account page (prd §1808, §1809).
        chrome.openSettings()
    }

    /// Open an app's account page over where you stand (prd §1159), the way
    /// its connected row in Settings does (§1050f).
    private func accountPage(_ dest: BridgeRouter.Destination) {
        DSHaptic.selection()
        close()
        route.openAccount(dest)
    }

    /// Land in a category's room on All: its name, its disc and its "+N"
    /// say the whole category, so a pick an app made earlier is dropped.
    private func pickCategory(_ category: String) {
        if let room = mergedRoom(in: category) {
            if room == CategoryFold.walletRoom {
                chrome.walletScope = nil
                chrome.landWallet(on: .home)
            } else {
                chrome.mergedScope[room] = nil
            }
        }
        pick(category)
    }

    /// A landing lets the field go: the keyboard drops and the folders
    /// return under whatever rose.
    private func close() {
        searching = false
        withAnimation(DS.Motion.standard) { active = false }
    }
}

/// The searches the tray remembers (prd §1211 item 5), on this device only;
/// Delete everything clears them.
enum TraySearchHistory {
    static let key = "traySearch.recent"
    static let keep = 5

    static func load() -> [String] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([String].self, from: data)) ?? []
    }

    /// The list with the words first, kept to `keep`, written behind.
    static func add(_ words: String, to list: [String]) -> [String] {
        var out = list.filter { $0.caseInsensitiveCompare(words) != .orderedSame }
        out.insert(words, at: 0)
        out = Array(out.prefix(keep))
        if let data = try? JSONEncoder().encode(out) { DefaultsWrite.set(data, forKey: key) }
        return out
    }

    static func clear() { DefaultsWrite.remove(key) }
}

/// A token's flight into the field, or a fade under Reduce Motion (prd §1589).
private struct TokenFlight: ViewModifier {
    let id: String
    let space: Namespace.ID
    let isSource: Bool
    let flies: Bool
    func body(content: Content) -> some View {
        if flies {
            content.matchedGeometryEffect(id: id, in: space, isSource: isSource)
        } else {
            // The strip's own change animates it as a fade.
            content
        }
    }
}
