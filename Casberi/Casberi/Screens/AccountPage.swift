import SwiftUI
import SwiftData

/// ONE account page for every bridge (2026-09-06) — the chassis
/// `BridgeSetupPage` was, rebuilt to the anatomy the user ruled over four
/// mockups, and the first surface of the account-manager direction.
///
/// Top to bottom, all on the page background, no cards and no slab fills —
/// the only filled element is the input field:
///
/// 1. **Header**, centered and airy: the brand mark, the name as display
///    text, one state line with a dot ("Reading · 8m ago" in blue, "Not
///    connected", "Needs reconnecting · <reason>" in red), and a small
///    tertiary meta line when a fact is known.
/// 2. **The act field, always first** — "adding should always be first so a
///    user has a way to do what they want to do." Not connected: it IS the
///    connect form. Connected: the add/search field. Needs reconnecting:
///    "Paste a new token". **It draws ROWS, not slabs** (
///    `Design/DSAccountAct.swift`): the door, the entry and the verb are the
///    same 56pt row anatomy as the facts below them.
/// 3. **Plain rows** — Activity (opens the room), Your key (where it lives,
///    never a character of it), **Notes** — an ENTRY ROW, the note itself
///    in the title column, inline and visible on the page, growing as it is
///    typed or pasted (the filled box is gone, its reason —
///    "they may have an actual note to paste" — kept). **No "What it
///    reaches" row** (user: "we already have 'what it reaches' in
///    settings") — the ONE registry is the privacy screen's, where a person
///    goes to ask that question about the whole app; the per-account copy
///    asked it again, once per account, on the page whose job is connecting.
///    **No "Who may read it"** (user: "it is really confusing and
///    no one cares, we already in settings give receipts") — the marks
///    block, the caption and the sheet are deleted; the reader store and its
///    enforcement stand, defaulting to every reader, until they are retired.
/// 4. **Your things stand on a plate**, one a set, its name over it, as on
///    every other page: More, then what you follow. The form that connects
///    stands on the page, with no box round it.
/// 5. **Following** — the account's own rows, active this week first,
///    then Quiet; ONE removal verb, "Remove".
/// 6. **Exits** — Pause reading, Disconnect.
///
/// The rejected variants are recorded so nobody restores them: cards
/// and slabs ("looks like a SaaS tool"), tabs, a Yours section, showing any
/// part of the token, privacy slogans on a reach row, and "room" as a word.
///
/// **The slot order is the chassis, not an audit.** An earlier change made the order a
/// property of each screen's body and audited it; here the adopter fills two
/// closures (`act`, `more`) and hands over data for the rest, so the order
/// cannot be got wrong by a screen at all. `scripts/account-page-selftest.sh`
/// guards what the type cannot: that every adopter says "Remove", that no
/// adopter draws a slab section, that the readers filter is wired at every
/// model hand-off — the FILTER, which stands; its per-account control is
/// deleted.
struct AccountPage<Act: View, More: View, KeySheet: View>: View {
    /// Inside a sheet's stack the next step pushes.
    @Environment(\.dsInSheetStack) private var inSheetStack
    /// The catalog name — mark, title, reach registry lookup.
    let name: String
    /// The BridgeStore seat id — notes and the visit stamp key on it.
    let seatID: String
    /// The `Thing.source` this seat lands rows under. NOT the catalog name
    /// where the two differ (`RoomDoor`'s rule) — the Activity row opens it.
    let source: String
    let state: AccountPageShape.State
    /// HOW this seat connects — the fact the chip on `BridgeSetupHeader`
    /// carried, and the one thing the state line cannot say: "Not connected"
    /// does not tell you whether you are about to paste a key, point at an
    /// export, or type a name. Drawn only while not connected, because once it
    /// is connected the answer is in the past and the state line is the news.
    /// A plain glyph and a word rather than the chip, since the page has no
    /// chips (the "You" pill is a fact about a person, not furniture).
    var mode: BridgeSetupMode? = nil
    /// A provider-reported expiry, when one exists. None does today.
    var keyExpires: Date? = nil
    /// Whether a "Your key" row is drawn at all — keyed bridges only.
    var keyed = false
    /// Whether this seat lands `Thing`s at all.
    ///
    /// FALSE for the rowless seats (the nine, and every agent key): a
    /// Venice key answers questions and stores nothing, an exchange reports a
    /// balance and lands no row. For those the Activity row would read "0
    /// today · 0 this week" about a seat that will never have a count — the
    /// number-about-nothing, one row under a state line saying it is
    /// working. ("Who may read it" carried the second half of this argument
    /// — it would have offered to shut readers out of a corpus with nothing
    /// in it — until a change deleted that block outright; the flag now governs
    /// the Activity row alone.)
    var lands = true
    /// How THIS app connects, under the name while it is not connected,
    /// where the mode's own line would be wrong: Tacit's sign-in is your
    /// co-signer's wallet, not "their site". nil keeps the mode's line.
    var connectLine: String? = nil
    /// WHAT THIS APP READS, one sentence under the tiles on every app page
    /// (user, 2026-12-06: "if some still do then we can add a line for what
    /// pages read"). nil takes `AppReads.line(for: name)`; a page reached on
    /// another app's behalf (a card app's Wallet page) says so here.
    var reads: String? = nil
    /// The rows under "Watching". The caller composes them from its own
    /// store; the chassis sorts and labels them.
    var rows: [AccountPageShape.Row] = []
    /// What is typed in the act field, so the roster below can answer the
    /// same keystrokes (one bar, two jobs). The adopter owns
    /// the text because the field is its own; the chassis only reads it.
    var query: String = ""
    /// Removing a roster row, where removing one is a thing a person can do.
    /// NIL where it is not — a seat whose rows are its own apps or its own
    /// repositories has a roster to READ, and a swipe offering to remove one
    /// would be the dead control with a destructive tint on it.
    var onRemoveRow: ((String) -> Void)? = nil
    /// Tap on a row — the person or repo profile where one exists. Rows
    /// with no destination are reads, not controls.
    var onOpenRow: ((String) -> Void)? = nil
    /// An EXTRA menu item on a roster row, above Remove — for a verb only one
    /// seat has (Tokens' "Move to front", in the manual sort). `AnyView`
    /// rather than a fourth generic parameter, because a generic with no
    /// inferable default would force every one of the ~40 call sites to spell
    /// out a type they do not use.
    var rowMenu: ((String) -> AnyView)? = nil
    /// Which cards push inside a sheet's stack rather than rising:
    /// a card that is a page does; a web sign-in keeps its own sheet.
    var cardPushes: (String) -> Bool = { _ in false }
    /// A SHEET only this seat can compose, raised through the page's ONE
    /// presentation (`.card`). L2BEAT's risk assessment and Walletbeat's
    /// review are screens of their own that no other seat has; a second
    /// `.sheet` modifier on this view is exactly what broke `FeedScreen`'s
    /// first tap once, so they come through the same door. `AnyView` for
    /// `rowMenu`'s reason.
    var cardSheet: ((String) -> AnyView)? = nil
    /// THE SEAT'S OWN ACTS AS TILES: Sign in, Get key — the ways
    /// in that only this seat has. They lead the row; the chassis adds Open,
    /// Website and Pause after them, four at most.
    var tiles: [AccountTile] = []
    /// **THE ROW DOES THE THING (user: "ok row does the thing").**
    /// A sign-in page that is not connected starts its sign-in as it opens,
    /// as a key page puts the caret in its field: the tap that
    /// opened the page was the ask. Once per opening; a sign-in closed
    /// unfinished leaves the page, and its tile, to start again.
    var signIn: (() -> Void)? = nil
    /// The disconnect's teardown — clears the bridge's own store, so the
    /// next foreground can't re-register the seat (`BridgeDisconnectSection`).
    var teardown: () -> Void
    var disconnectNote: String? = nil
    /// One presentation for the whole screen (the third-time-paid-for rule):
    /// the adopter owns the state so it can raise a profile from a row tap,
    /// and the chassis raises the key sheet through the same door.
    @Binding var sheet: AccountPageSheet?
    @ViewBuilder var act: () -> Act
    /// Second acts that only exist once the first has happened (GitHub's
    /// feed picker, a starter-pack door). Drawn under the act field, on the
    /// page's own ground: the chassis applies `plainAccountRow()` to whatever
    /// comes back, so an adopter cannot hand back a row with a separator and
    /// system insets while every row around it has neither. An adopter that
    /// needs a filled shape here is drawing a slab that was ruled out.
    @ViewBuilder var more: () -> More
    /// The "Your key" sheet's content — the paste field, from the adopter,
    /// because the verb that stores a key is the bridge's own.
    @ViewBuilder var keySheet: () -> KeySheet

    @Environment(\.modelContext) private var modelContext
    @Environment(BridgeStore.self) private var store
    @Environment(ShellChrome.self) private var chrome
    @Environment(HomeRoute.self) private var route
    /// Opened while Library stood under it.
    @State private var fromLibrary = false
    @Environment(\.openURL) private var openURL

    @State private var today = 0
    /// Opened from the app's own page: the title is "<App> ·
    /// Settings" with the app the way back, not "Library".
    @State private var fromApp = false
    /// The verbs the act slot's slabs hand up as tiles.
    @State private var board = AccountTileBoard()
    @State private var week = 0
    @State private var note = ""
    /// How far the roster's window has been opened, in `RowWindow` steps.
    ///
    /// **EVERY ACCOUNT PAGE IS A `List` INSIDE A SHEET A FINGER CAN DRAG**
    /// (`MainSurface`'s one `.sheet(item: $route.connectForm)`), which is
    /// precisely build 539's watchdog one surface over: UIKit lays a sheet's
    /// hosting view out SYNCHRONOUSLY on every offset change, and SwiftUI
    /// resolves each row's index by a linear walk, so the update is
    /// O(rows × sections) per offset. An earlier change bounded the person room and left
    /// this chassis unbounded — and this page's own doc anticipates "forty
    /// repos or a hundred and forty accounts", while an OPML export drops
    /// hundreds of feeds into RSS's roster in one tap. Making the row cheaper
    /// raises the count at which it dies; not drawing the rows is the fix
    /// (`RowWindow`'s own ruling).
    @State private var windowSteps = 0
    /// A CONNECT LANDS YOU IN THE ROOM (user: "once you connect
    /// and it's successful, it redirects you to the room … automatically").
    /// Armed only while the seat is ABSENT from `BridgeStore`, never by
    /// `state` alone: a dozen adopters derive `connected` from a count or a
    /// flag they load after the page appears (`held` starts at 0), so a
    /// `state` flip on its own would also fire on opening a page you
    /// connected last week. A seat registering while the page is up is the
    /// one signal that means "this visit connected it".
    @State private var landingArmed = false
    /// Whether the page is still on screen when the landing's beat ends —
    /// a person who left in that beat is not pulled back.
    @State private var onScreen = false
    /// The act's and `more()`'s drawn heights: a slot whose
    /// slabs all rose to the tiles draws nothing, and a card around nothing
    /// would be a name over air, so a card stands only round what drew.
    @State private var actHeight: CGFloat = 0
    @State private var moreHeight: CGFloat = 0
    /// Whose account this is, read in `onAppear` and on change —
    /// never in the body.
    @State private var identity: String?

    private var seat: BridgeApp? { store.bridges.first { $0.id == seatID } }

    /// The seat is registered AND the adopter calls it connected — both,
    /// because either can land first (`registerConnected` before or after
    /// the key or the count the adopter reads).
    private var landed: Bool { seat != nil && state.connected }

    var body: some View {
        pageList
            // NOT scrolled to the act when the sheet drops to half. It was
            // tried both ways — `ScrollViewReader.scrollTo` and
            // `ScrollPosition.scrollTo(id:)` on a "room" row under the act —
            // and the request is accepted (`viewID` reads "room") while the
            // List does not move under a presented sheet, on the iOS 26
            // simulator. A finger scroll does; the room row below is what
            // gives it somewhere to go.
    }

    /// One ask per opening of the page.
    @State private var askFocus = DSAskFocus()
    /// The sign-in this opening started.
    @State private var signInStarted = false

    /// The sign-in, once, a beat after the page lands so its sheet rises over
    /// a page that is there (a presentation mid-push is dropped).
    private func startSignInIfAsked() {
        guard let signIn, !signInStarted, mode == .signIn,
              !state.connected || state.needsReconnecting else { return }
        signInStarted = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            guard onScreen else { return }
            signIn()
        }
    }

    /// The act asks for something typed: a key, or a name with no account.
    private var asksForField: Bool {
        guard !state.connected || state.needsReconnecting else { return false }
        return mode == .pasteKey || mode == .noAccount
    }

    private var doorUp: Bool {
        if case .web = sheet { return true }
        return false
    }

    private var pageList: some View {
        List {
            roomFrame
            connectCard
            // THE ROOM UNDER THE HALF SHEET. A medium detent
            // covers the bottom half, and the act — the entry row the person
            // came back to paste into — lives there. While the door is up
            // this row holds the sheet's height under the act, so a scroll
            // can bring the act clear of the sheet, the rows below pushed
            // under it. Gone the moment the sheet is.
            //
            // PHONE ONLY, on the same condition the detents are real under
            // (`DSWebSheet.dsPageSheet`): where the system sizes sheets as
            // fixed pages — iPad — no detent is honoured and background
            // interaction never engages, so this row would be half a screen
            // of empty list inside a page nobody can touch, and removing it
            // on dismiss would jerk the offset.
            if doorUp, !DSSheetSize.sizesSheets {
                Color.clear
                    .containerRelativeFrame(.vertical) { height, _ in height / 2 }
                    .plainAccountRow()
            }
            moreCard
            roster
            exits
        }
        .listStyle(.plain)
        // A card's air row is shorter than the system's 44pt floor.
        .environment(\.defaultMinListRowHeight, 0)
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        // No wash: the page's top is the room's frame now — the
        // title, the box, the tiles — and no room pours behind its box.
        .dsAdaptiveContentWidth()
        .dsPageBackground()
        .dsSoftScrollEdges()
        // The header IS the title — a nav title would say the name twice,
        // one line apart. Kept inline so a raised form's dismiss and a pushed
        // room's chevron still have a bar to sit in.
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .dsOneSheet(item: $sheet, pushes: { inSheetStack && sheetPushes($0) }) { which in
            switch which {
            case .key:
                // THE HOST WRAPS THE SHEET, NOT ITS ROW. `AccountKeySheet`
                // renders what it is handed as a `List` row, so a host placed
                // inside it hung its own `.sheet` off a row — the shape
                // CLAUDE.md records as paid for three times (a presentation
                // attached inside a row resolves to the row's controller and
                // can tear itself down mid-transition). Outside, the modifier
                // lands on the key sheet's `NavigationStack`, which is the
                // same position this page's own `.sheet` occupies.
                AccountDoorHost { AccountKeySheet(name: name) { keySheet() } }
            case .thing(let id):
                AccountThingSheet(id: id)
            case .card(let id):
                cardSheet?(id)
            case .web(let url):
                DSWebSheet(url: url) { sheet = nil }
            case .track:
                SubscriptionAddTray(prefill: .init(name: name, site: SubscriptionAddTray.siteByOffer[name]))
                    .environment(chrome)
                    .environment(store)
            }
        }
        .task(id: source) { await readCounts() }
        // Whether this app has a plan in the Wallet, for "What you pay"
        // (read here, never in a body).
        .task(id: seat == nil) {
            guard seat != nil else { return }
            await ServiceLinks.shared.refresh(modelContext, seats: store.bridges.map(\.name))
        }
        // A typed query is a new list, so it gets a new first screenful
        // — otherwise a window opened to 300 rows stays open once the
        // query clears, which is the bound gone by the back door. Guarded on
        // the value so a keystroke over an unopened window writes nothing.
        .onChange(of: query) { _, _ in if windowSteps != 0 { windowSteps = 0 } }
        .onReceive(NotificationCenter.default.publisher(for: AccountIdentity.changed)) { posted in
            guard posted.object as? String == seatID else { return }
            identity = AccountIdentity.name(for: seatID)
        }
        // Re-read when the seat changes too: a dedicated screen writes its
        // own record (Stripe's account name) as it registers.
        .onChange(of: seat?.statusLine) { _, _ in identity = AccountIdentity.name(for: seatID) }
        .onAppear {
            if let asked = route.settingsFromApp, asked == name {
                fromApp = true
                route.settingsFromApp = nil
            }
            identity = AccountIdentity.name(for: seatID)
            note = AccountNotes.note(for: seatID) ?? ""
            onScreen = true
            if seat == nil { landingArmed = true }
            // Opened from Library: the landing offers the way back.
            fromLibrary = route.shownPlace == .settings
            startSignInIfAsked()
        }
        .onChange(of: note) { _, now in AccountNotes.set(now, for: seatID) }
        // Re-armed by a Disconnect on this same visit, so connecting again
        // lands too.
        .onChange(of: seat == nil) { _, absent in if absent { landingArmed = true } }
        .onChange(of: landed) { _, now in
            guard now, landingArmed else { return }
            landingArmed = false
            // A seat that lands nothing has no room to open (the agent keys,
            // Apple Intelligence) — the same rule that hides the Activity row.
            guard lands else { return }
            // A BEAT FIRST: long enough for the state line to read
            // "Reading" and the connect's own toast to start, so the move
            // reads as the result of the connect, not as the page vanishing.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(900))
                guard onScreen, landed else { return }
                // Linked from Add: the thread under this page says so.
                if chrome.homeAdding != nil {
                    sheet = nil
                    route.closeConnectForm()
                    return
                }
                chrome.connectLanding = source
                let backToLibrary = fromLibrary
                enterRoom()
                // **ONE TAP BACK (keeps the landing):** adding
                // several apps from Library is one trip each, not a hunt.
                if backToLibrary {
                    let chrome = chrome, route = route
                    chrome.flash(String(localized: "\(name) is connected"),
                                 action: ShellChrome.ToastAction(label: String(localized: "Linked")) {
                        PlaceTab.open(.library, chrome: chrome, route: route)
                    }, seconds: 4)
                }
            }
        }
        // The visit is stamped on the way OUT: the ring a row wears is "since
        // you last looked", and looking is only over once you leave.
        .onDisappear {
            onScreen = false
            AccountVisits.stamp(seatID)
        }
    }

    /// The in-app door. Mac Catalyst has no Safari controller and
    /// a real browser window to leave open beside the app, so there every
    /// door stays the system action (`DSWebSheet`'s own reasoning).
    private var doorAction: OpenURLAction {
        OpenURLAction { url in
            guard let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" else { return .systemAction }
            #if targetEnvironment(macCatalyst)
            return .systemAction
            #else
            sheet = .web(url)
            return .handled
            #endif
        }
    }

    // MARK: - 1. The room's frame

    /// THE ROOM'S FRAME ON EVERY ACCOUNT PAGE (user: "lets apply
    /// this template now to all"): the title, the box, the tiles — a room's
    /// three rows at a room's sizes, so a setup page and a room put their box
    /// and tiles at one y. The title names the place (Apps, as Settings › Apps
    /// › GitHub); the app is in the box, the way a contact is in its card.
    @ViewBuilder private var roomFrame: some View {
        // Sources: the Apps screen is deleted, and
        // every app's page is reached from Sources.
        Group {
            if fromApp {
                // Where you stand is the app's settings; the app's name goes
                // back to its page.
                DSRoomTitleRow(title: name, pick: String(localized: "Settings"),
                               onTitle: { route.goBack() })
            } else {
                DSRoomTitleRow(title: String(localized: "Linked"), pick: name,
                               onTitle: { route.goBack() })
            }
        }
            .padding(.horizontal, DSRoomChassis.inset)
            .padding(.top, DS.Space.s2)
            .frameRow()
        // **THE HEAD IS THE WALLET'S CARD (owner, 2026-12-24).** Every setup
        // page opened on a centred mark in the room's old box; a page opens
        // on the opening card, its words from the left (`DSOpening`).
        DSOpening(spacing: DS.Space.s1) { card }
            .padding(.horizontal, HomeSlipPaper.margin)
            .padding(.top, DS.Space.s3)
            .settleIn(delay: 0.04)
            .frameRow()
        let shown = shownTiles
        if !shown.isEmpty {
            // Verbs, so none ever lights — the user, of a filled
            // primary in the mockup: "don't have it be blue if it's not
            // active".
            // One bar of keys under the card, as a contact's page and a
            // token's have (`DSVerbKeys`): as replies hugging their words
            // on the right, the page you set an account up on did not match
            // the page you open a contact on.
            DSVerbKeys(keys: shown.map { tile in
                .init(id: tile.id, word: tile.label, waits: !tile.enabled) { if tile.enabled { tile.act() } }
            }, across: 4)
            .padding(.horizontal, HomeSlipPaper.margin)
            .padding(.top, DSRoomChassis.leadGap)
            .settleIn(delay: 0.08)
            .frameRow()
        }
        if let line = reads ?? AppReads.line(for: name) {
            // In the cards' column, under their names, not the tiles'.
            DSFootnote(prose: line, scale: .page)
                .padding(.horizontal, DSRoomChassis.rowInset)
                .padding(.top, DSRoomChassis.leadGap)
                .settleIn(delay: 0.1)
                .frameRow()
        }
    }

    /// The box: the header this page always had — mark, name, whose account,
    /// the state — centred in the room's box at its one size.
    private var card: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            // The mark beside the name, at the size and in the type a
            // contact's card and a token's have: stacked over a larger name,
            // the page you link an account on opened differently from the
            // pages beside it.
            HStack(spacing: DS.Space.s3) {
                BridgeIcon(name: name, size: DS.Face.shelf, circular: true)
                Text(name)
                    .dsText(.heading24).foregroundStyle(DS.textPrimary)
                    // Two lines, never a scale: this row is born before the
                    // list has its width, and a name that may shrink kept
                    // the size it took there.
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.bottom, DS.Space.s2)
            // WHOSE ACCOUNT: "acme" under GitHub, as Settings draws
            // an Apple Account's email under its name. Only once connected —
            // a name left from a disconnected key would describe nothing here.
            if state.connected, let identity {
                Text(verbatim: identity)
                    .dsText(.body20).foregroundStyle(DS.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            // Words alone: the tone carries the state, and a dot beside
            // them was a second mark saying the same thing (user, 2026-09-24).
            Text(AccountPageShape.stateLine(state, lands: lands))
                .dsText(.subhead15).fontWeight(.medium)
                .foregroundStyle(stateTone)
                .lineLimit(1)
            if let detail = cardDetail {
                Text(detail)
                    .dsText(.label15).foregroundStyle(DS.textTertiary)
                    .lineLimit(1)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The box's last line, one fact: this week's rows (the Activity row's
    /// fact, now that Open is a tile), else the last read, else how this seat
    /// connects.
    private var cardDetail: String? {
        if lands, state.connected, !state.needsReconnecting {
            return AccountPageShape.activityFact(today: today, week: week, connected: true)
        }
        if let meta = metaLine { return meta }
        if !state.connected, let connectLine { return connectLine }
        if !state.connected, let mode { return mode.label }
        return nil
    }

    // MARK: - The tiles

    /// The seat's own acts, then the chassis': Open (its rows in their room),
    /// Website, Pause. Four at most (one row); Pause gives way
    /// first and then stands as a row in the exits.
    private var shownTiles: [AccountTile] {
        var all = tiles + board.tiles
        if lands, state.connected {
            all.append(AccountTile(id: "open", label: String(localized: "Open"),
                                   glyph: ScopeTileGlyph.open, act: openRoom))
        }
        if let url = websiteURL {
            all.append(AccountTile(id: "website", label: String(localized: "Website"),
                                   glyph: "safari", act: { openWebsite(url) }))
        }
        if let pause = pauseTile { all.append(pause) }
        return Array(all.prefix(4))
    }

    /// The app's own site, from the catalogue's domains.
    private var websiteURL: URL? {
        AppHomepages.url(for: name, derived: SubscriptionAddTray.siteByOffer[name])
    }

    /// Pause or Resume, where reading can be paused (never on a
    /// seat that lands nothing, unless it was paused before that ruling), and
    /// not while the key needs fixing — there is nothing reading to pause.
    private var pauseTile: AccountTile? {
        guard state.connected, !state.needsReconnecting,
              lands || seat?.status == .paused else { return nil }
        let paused = seat?.status == .paused
        return AccountTile(id: "pause",
                           label: paused ? String(localized: "Resume") : String(localized: "Pause"),
                           glyph: paused ? "play" : "pause",
                           act: { store.togglePause(seatID) })
    }

    private var pauseIsTile: Bool { shownTiles.contains { $0.id == "pause" } }

    private func openWebsite(_ url: URL) {
        #if targetEnvironment(macCatalyst)
        openURL(url)
        #else
        sheet = .web(url)
        #endif
    }

    private var stateTone: Color {
        switch state {
        case .reading:           DS.pickInk
        case .needsReconnecting: DS.attentionInk
        case .notConnected, .paused: DS.textTertiary
        }
    }

    /// Only facts the app HOLDS. No bridge records the day it connected, so
    /// the line leads with the last successful read (`BridgeHealth`); a run
    /// of refusals says how long the activity has been missing.
    private var metaLine: String? {
        guard state.connected else { return nil }
        let record = BridgeHealth.record(for: name)
        return AccountPageShape.metaLine(
            connectedAt: nil, keyExpires: keyExpires,
            lastRead: record?.lastOK, missingSince: record?.authFailedAt)
    }

    // MARK: - 2. The act field

    private var actSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            act()
        }
        // THE PAGE'S ONE ASK TAKES THE KEYBOARD: not connected,
        // and a key or a name is what it asks for.
        .environment(\.dsAskFocus, asksForField ? askFocus : nil)
        // EVERY DOOR IN THE ACT OPENS BESIDE THE PAGE. A slab that
        // carries its `url:` opens it through this environment, so a "Get
        // your API key" lands as the in-app Safari sheet — half or full
        // height, the rows beneath still live — instead of backgrounding the
        // app. Only web pages: an app scheme or a mailto: keeps the system
        // action. THE ACT ONLY, not the list: a feed tile in `more()` or a
        // "Renew on ENS" is a link to leave by, and catching it would also
        // light every paste row for a copy that was never a key. The key
        // sheet has its own host (`AccountDoorHost`) — a presented sheet does
        // not inherit this (verified in the simulator: the door there
        // opened real Safari until it got one).
        .environment(\.openURL, doorAction)
        // Its slabs stand as tiles under the box — the act slot
        // only, so the key sheet and `more()` draw theirs where they stand.
        .environment(\.accountTileBoard, board)
        // THE ACT DRAWS ROWS, NOT SLABS — one environment flag, so
        // all 55 screens change with their call sites untouched. See
        // `Design/DSAccountAct.swift` for what each primitive becomes.
        .dsAccountAct()
        .padding(.vertical, DS.Space.s2)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actHeight = $0 }
        .plainAccountRow()
    }

    // MARK: - The cards

    /// **THE SETUP AND THE REST ARE THE FEED'S CARDS (user: "yes
    /// i like these do it").** Until the app is connected (or while it needs
    /// reconnecting) the act stands in a Connect card; the facts and
    /// `more()` stand in a More card. Each is drawn only round rows that
    /// drew, measured, so an act whose every slab rose to the tiles leaves
    /// no empty card.
    @ViewBuilder private var connectCard: some View {
        let carded = (!state.connected || state.needsReconnecting) && actHeight > Self.drawnFloor
        if carded {
            cardTop(state.needsReconnecting ? String(localized: "Reconnect") : String(localized: "Connect"),
                    glyph: "link", air: true)
        }
        actSection
            .environment(\.feedSectionPanel, carded)
            .environment(\.accountActInset, carded ? 0 : DSActRow.inset)
        if carded { cardBottom }
    }

    @ViewBuilder private var moreCard: some View {
        let carded = hasFacts || moreHeight > Self.drawnFloor
        let rows = Group {
            more().dsAccountAct()
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { moreHeight = $0 }
                .plainAccountRow()
            factRows
        }
        if carded {
            plate(String(localized: "More")) { rows }
                .environment(\.accountActInset, 0)
        } else {
            rows.environment(\.accountActInset, DSActRow.inset)
        }
    }

    /// **WHAT IS YOURS STANDS ON A PLATE,** as Safe's keys and every Wallet
    /// page's sections do: its name over it at the left edge, how many beside
    /// it. The Connect card stays bare: it is a form, not a set.
    private func plate<Rows: View>(_ name: String, count: Int? = nil,
                                   @ViewBuilder rows: () -> Rows) -> some View {
        SectionPanelGroup(anchor: name) {
            SectionPanelName(name: name, glyph: "") {
                if let count {
                    Text(verbatim: count.formatted())
                        .dsText(.body20).monospacedDigit().foregroundStyle(DS.textSecondary)
                }
            }
        } rows: { rows() }
        .environment(\.feedSectionPanelFilled, true)
    }

    /// Taller than the act's own padding, shorter than any row.
    private static var drawnFloor: CGFloat { 24 }

    /// The card's name on its top, after the Feed's air.
    @ViewBuilder private func cardTop(_ name: String, glyph: String, air: Bool = false) -> some View {
        if air {
            Color.clear
                .frame(height: DS.Space.s4)
                .frameRow()
                .accessibilityHidden(true)
        }
        SectionPanelName(name: name, glyph: glyph)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(SectionPanel(part: .top))
    }

    private var cardBottom: some View {
        Color.clear
            .frame(height: DS.Space.s4)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(SectionPanel(part: .bottom))
            .accessibilityHidden(true)
    }

    /// Whether the More card has a fact row to hold — `factRows`' own
    /// conditions, spelled once below.
    private var hasFacts: Bool {
        planID != nil || offersTrack || state.connected
    }

    /// This app's plan in the Wallet, when the Wallet still holds it.
    private var planID: String? {
        guard seat != nil || state.connected, let id = ServiceLinks.shared.byOffer[name]?.planID,
              SubscriptionsReading.shared.items.contains(where: { $0.id == id }) else { return nil }
        return id
    }

    /// An app you can hold a plan with and have not tracked.
    private var offersTrack: Bool {
        planID == nil && (seat != nil || state.connected) && SubscriptionPlans.sells(name)
            && !SubscriptionPlans.isTracked(name, among: SubscriptionsReading.shared.items.map(\.name)
                                                  + SubscriptionStore.shared.all.map(\.name))
    }

    // MARK: - 3. Plain rows

    @ViewBuilder private var factRows: some View {
        // The Activity row is the Open tile now, its fact the box's last line.
        // WHAT YOU PAY — the door to this app's plan in the Wallet, drawn only
        // when a plan is this app's by `ServiceIdentity`'s rule and the
        // Wallet's reading still holds it. It names where the
        // figure lives and states none: what an app costs is the Wallet's.
        // Gated on the SEAT as well as `state`: the plan
        // is a fact about an app you added, true while its key needs fixing.
        if let planID {
            AccountFactRow(glyph: SubscriptionWords.planGlyph,
                           title: String(localized: "What you pay"),
                           fact: String(localized: "In Wallet"),
                           opens: true,
                           action: { openPlan(planID) })
        } else if offersTrack {
            // TRACK — an app you can hold a plan with and haven't tracked.
            // Free plans count, so the row never asks whether
            // you pay; it opens the tray on this app's price.
            AccountFactRow(glyph: SubscriptionWords.planGlyph,
                           title: SubscriptionWords.track,
                           fact: String(localized: "Free or paid"),
                           opens: true,
                           action: { sheet = .track })
        }
        if keyed, state.connected {
            AccountFactRow(glyph: "key",
                           title: String(localized: "Your key"),
                           fact: AccountPageShape.keyFact(device: DS.device, expires: keyExpires,
                                                          synced: BridgeStore.syncsKey(seatID: seatID)),
                           opens: true,
                           action: { sheet = .key })
        }
        // NOT BEFORE THERE IS AN ACCOUNT (user: "why would we have
        // a notes field before connected, that doesn't make sense"). A note is
        // a fact about a seat you have; drawn on a page with no seat it is a
        // form field asking you to annotate nothing, above the act that would
        // create the thing to annotate.
        if state.connected { notesRow }
    }

    /// CLOSE THE SHEET, THEN POP, THEN ASK — `RoomDoor`'s three writes in
    /// `RoomDoor`'s order, for `RoomDoor`'s reasons (a connect screen is
    /// raised as often as it is pushed, and the stack is BEHIND the sheet).
    private func openRoom() {
        DSHaptic.tap()
        enterRoom()
    }

    /// The three writes without the tap's haptic — the Activity row's door,
    /// and the landing a connect makes on its own, where no
    /// hand pressed anything. A door sheet still up (the provider's page in
    /// `DSWebSheet`) goes first, so the pop is not made under a presentation.
    private func enterRoom() {
        sheet = nil
        route.closeConnectForm()
        route.path = []
        chrome.sourceRequest = source
    }

    /// `enterRoom`'s three writes, then the service door: the Wallet's
    /// Subscriptions tile, and this app's plan raised over it.
    private func openPlan(_ id: String) {
        sheet = nil
        route.closeConnectForm()
        route.path = []
        chrome.open(.plan(id))
    }

    /// NOTES IS AN ENTRY ROW — the disc, then the note itself in
    /// the title column, no fill. An earlier version drew a caption over a filled box so a
    /// person could paste a real note; the box was the last gray shape on a
    /// page whose rule is that nothing is boxed (user: "they look bolted on
    /// and vibe coded"), and the user ruled the note stays INLINE — *"someone
    /// may want to come back to this page and see it, not have to click
    /// another time"*. So it is the same row as every entry on this page:
    /// one line standing empty ("Add a note"), growing to ten as it is typed
    /// or pasted, the text always on the page.
    private var notesRow: some View {
        HStack(alignment: .top, spacing: DS.Space.s3) {
            AccountFactRow.disc("note.text")
                .frame(height: AccountFactRow.height)
            DSNoteField(text: $note, lines: 1...10, minHeight: AccountFactRow.height)
        }
        .plainAccountRow()
    }

    // MARK: - 5. Watching

    @ViewBuilder private var roster: some View {
        // Filtered FIRST, then split: under a query the halves are the
        // matches' own, so "Quiet" never counts rows the person cannot see.
        let shown = AccountPageShape.matches(rows, query: query)
        let searching = !query.trimmingCharacters(in: .whitespaces).isEmpty
        // **TWO TIERS WHEN A ROSTER HAS THEM.** A directory that
        // lists what you follow AND what you have only named splits by that,
        // and its header counts only the followed; every other roster keeps
        // the active/quiet split by activity, untouched.
        let tiered = shown.contains { !$0.watched }
        let (active, quiet) = tiered
            ? (shown.filter(\.watched), shown.filter { !$0.watched })
            : AccountPageShape.split(shown)
        // BOUNDED — windowed in DRAW ORDER, then split back, so
        // the first screenful is the rows a person came to see (active this
        // week, or followed) and the tail is what gets held back. Slicing each
        // half against its own budget would draw two screenfuls, and slicing
        // only the quiet half would leave a seat with 300 active rows
        // unbounded, which is RSS's own shape after an OPML import.
        let window = RowWindow.slice(active + quiet, steps: windowSteps)
        let drawnActive = Array(window.shown.prefix(active.count))
        let drawnQuiet = Array(window.shown.dropFirst(active.count))
        if !shown.isEmpty {
            // The HEADER COUNTS ARE TOTALS, never the window's (a number
            // about nothing). "Watching · 312" over thirty rows is the honest
            // reading — the rows below it are a window, and the opener says
            // so; a count that shrank to the window would hide the 282.
            let named = searching ? AccountPageShape.yoursName : AccountPageShape.watchingName
            let total = searching ? shown.count : rows.filter(\.watched).count
            // One set stands under one name: the second plate only where the
            // roster really has two halves.
            let halves = !drawnQuiet.isEmpty && (!active.isEmpty || tiered)
            if halves {
                if !drawnActive.isEmpty {
                    plate(named, count: total) { ForEach(drawnActive) { row in rosterRow(row) } }
                }
                plate(tiered ? AccountPageShape.namedName : AccountPageShape.quietName, count: quiet.count) {
                    ForEach(drawnQuiet) { row in rosterRow(row) }
                    if window.more { opener }
                }
            } else {
                plate(named, count: total) {
                    ForEach(drawnActive + drawnQuiet) { row in rosterRow(row) }
                    if window.more { opener }
                }
            }
        }
    }

    /// A TAP, never an appearance trigger — `PersonRoomScreen`'s own note
    /// records the measurement: `List` realizes rows ahead of the viewport, so
    /// growing on `.onAppear` re-renders, appears again and runs away.
    private var opener: some View {
        Button {
            DSHaptic.tap()
            // No crossfade (2026-11-23, user: "sometimes it glitches"): an
            // animated insert faded the new rows in OVER the fading
            // door, two layers in one place for a fifth of a second.
            // The rows land below the finger, as Apple's lists do.
            var plain = Transaction()
            plain.disablesAnimations = true
            withTransaction(plain) { windowSteps += 1 }
        } label: {
            Text("Show more")
                .dsText(.subhead15)
                .foregroundStyle(DS.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, DS.Space.s4)
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .plainAccountRow()
    }

    @ViewBuilder
    private func rosterRow(_ row: AccountPageShape.Row) -> some View {
        let line = AccountRosterRow(
            row: row, fallbackIcon: name,
            subline: state.needsReconnecting ? AccountPageShape.pausedSubline : row.subline,
            open: onOpenRow.map { open in { open(row.id) } })
        // ONE swipe and ONE menu, with conditional CONTENTS rather than two
        // shapes of row: a swipe has no Mac-mouse equivalent, so the harness
        // counts the two and demands they match, and a second pair of
        // modifiers on a second branch reads to that count as a swipe with no
        // mirror. A row with nothing to remove simply offers no swipe action.
        if onRemoveRow != nil || rowMenu != nil {
            line
                .swipeActions(edge: .trailing) {
                    if let remove = onRemoveRow {
                        Button(role: .destructive) {
                            remove(row.id)
                            DSHaptic.tap()
                        } label: { Label("Remove", systemImage: "minus.circle") }
                    }
                }
                // A swipe has no Mac-mouse equivalent — right-click mirrors it.
                .contextMenu {
                    rowMenu?(row.id)
                    if let remove = onRemoveRow {
                        Button(role: .destructive) {
                            remove(row.id)
                            DSHaptic.tap()
                        } label: { Label("Remove", systemImage: "minus.circle") }
                    }
                }
                .plainAccountRow()
        } else {
            line.plainAccountRow()
        }
    }

    // MARK: - 6. Exits

    @ViewBuilder private var exits: some View {
        if state.connected {
            // No Pause on a seat that lands nothing: there is no
            // reading to pause, and pausing did not stop what the seat does
            // (a key still answered; Apple Intelligence still answered in the
            // cloud) — a control that changed a word and nothing else. A seat
            // paused before this ruling keeps Resume, so it is never stuck.
            // A row only where the tiles had no room for Pause.
            let pauseRow = (lands || seat?.status == .paused) && !pauseIsTile
            if pauseRow {
            Button {
                store.togglePause(seatID)
                DSHaptic.tap()
            } label: {
                Text(seat?.status == .paused
                     ? String(localized: "Resume reading")
                     : String(localized: "Pause reading · keeps everything"))
                    .dsText(.body20).foregroundStyle(DS.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(minHeight: AccountFactRow.height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
            .padding(.top, DS.Space.s4)
            .plainAccountRow()
            }
            BridgeDisconnectSection(bridgeID: seatID, name: source,
                                    teardown: teardown, note: disconnectNote, plain: true)
                .padding(.top, pauseRow ? 0 : DS.Space.s4)
                .plainAccountRow()
        } else if seat != nil {
            // The credential is gone but the seat is still registered — a
            // sign-in seat clears its session on a refusal (Rocket Money,
            // Acorns), and the flagged seat then kept the Accounts face's
            // alarm ring with no control on this page to answer it except
            // connecting again. Disconnect is the other honest answer.
            BridgeDisconnectSection(bridgeID: seatID, name: source,
                                    teardown: teardown, note: disconnectNote, plain: true)
                .padding(.top, DS.Space.s4)
                .plainAccountRow()
        }
    }

    // MARK: - Counts

    /// A fetch belongs in `.task`, never in a body.
    private func readCounts() async {
        let source = self.source
        let dayStart = Calendar.current.startOfDay(for: .now)
        let weekStart = Date.now.addingTimeInterval(-7 * 86_400)
        let dayD = FetchDescriptor<Thing>(predicate: #Predicate {
            $0.source == source && $0.capturedAt >= dayStart })
        let weekD = FetchDescriptor<Thing>(predicate: #Predicate {
            $0.source == source && $0.capturedAt >= weekStart })
        today = (try? modelContext.fetchCount(dayD)) ?? 0
        week = (try? modelContext.fetchCount(weekD)) ?? 0
    }
}

/// The screen's one presentation.
///
/// **`.thing` carries an ID, never a `Thing`** (the liveness class, corollary
/// 4): a roster row on a watch-list seat IS a thing — a watched ticker, a
/// followed package — and holding the model across a presentation is how a
/// sheet opens onto a row a foreground heal deleted underneath it. The sheet
/// re-reads it, and draws nothing if it has gone.
extension AccountPage {
    /// Whether a sheet this page raises pushes inside a sheet's stack.
    func sheetPushes(_ which: AccountPageSheet) -> Bool {
        if case .card(let id) = which { return cardPushes(id) }
        return which.pushes
    }
}

enum AccountPageSheet: Identifiable {
    /// Whether it pushes inside a sheet's stack: a thing, Track and the key do; a card asks its page
    /// (`cardPushes`), and the browser is the system's, so it rises.
    var pushes: Bool {
        switch self {
        case .key, .thing, .track: return true
        default: return false
        }
    }

    case key
    case thing(id: UUID)
    /// A screen only the adopting seat can compose, keyed by whatever it
    /// names its own rows with (`AccountPage.cardSheet`).
    case card(id: String)
    /// A provider's page, opened beside the rows (`DSWebSheet`).
    case web(URL)
    /// Track a subscription, opened on this app.
    case track
    var id: String {
        switch self {
        case .key: "key"
        case .track: "track"
        case .thing(let id): "thing:\(id.uuidString)"
        case .card(let id): "card:\(id)"
        case .web(let url): "web:\(url.absoluteString)"
        }
    }
}

/// A roster row's own thing sheet, resolved from its id at present time.
/// Nothing is drawn for a thing that has gone — see `AccountPageSheet`.
private struct AccountThingSheet: View {
    let id: UUID
    @Environment(\.modelContext) private var modelContext
    @State private var thing: Thing?

    var body: some View {
        // A ZStack, never a Group: an empty Group is no view at all, so its
        // `.task` never ran and the sheet rose blank (ENS's followed names).
        ZStack {
            if let thing, thing.isLive {
                ThingSheetView(thing: thing)
            }
        }
        .task {
            var descriptor = FetchDescriptor<Thing>(predicate: #Predicate { $0.id == id })
            descriptor.fetchLimit = 1
            thing = (try? modelContext.fetch(descriptor))?.first
        }
    }
}

/// The state a seat is in, from what the app holds: the vault or store says
/// whether it is connected at all; `BridgeStore` says paused or attention;
/// `BridgeHealth` says whether a key was refused and when it last read. One
/// derivation, so every adopter's dot agrees with the catalog row's.
enum AccountPageState {
    static func of(name: String, seatID: String, connected: Bool,
                   store: BridgeStore) -> AccountPageShape.State {
        guard connected else { return .notConnected }
        let seat = store.bridges.first { $0.id == seatID }
        if seat?.status == .paused { return .paused }
        if BridgeHealth.needsReconnect(name) != nil {
            return .needsReconnecting(reason: String(localized: "key refused"))
        }
        if seat?.status == .attention {
            return .needsReconnecting(reason: seat?.statusLine ?? "")
        }
        return .reading(lastRead: BridgeHealth.record(for: name)?.lastOK)
    }
}

// MARK: - Rows

/// A plain row on the page background — no card, no separator, the page's
/// own margins.
private struct PlainAccountRow: ViewModifier {
    /// Inside a card the row stands on the card's middle and in
    /// the Feed's row column.
    @Environment(\.feedSectionPanel) private var panel
    @Environment(\.feedSectionPanelFilled) private var panelFilled

    func body(content: Content) -> some View {
        let inset = panel ? DSRoomChassis.rowInset : DS.Space.s4
        return content
            .listRowSeparator(.hidden)
            .listRowBackground(panel ? AnyView(SectionPanel(part: .middle, filled: panelFilled)) : AnyView(Color.clear))
            .listRowInsets(EdgeInsets(top: 0, leading: inset, bottom: 0, trailing: inset))
    }
}

extension View {
    func plainAccountRow() -> some View { modifier(PlainAccountRow()) }

    /// A row of the room's frame: no insets, because the title, the box and
    /// the tiles each carry the room's own (`DSRoomChassis.inset`).
    fileprivate func frameRow() -> some View {
        listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
    }
}


/// disc glyph · body20 title over its subhead15 fact (`DSPushRowLabel`) ·
/// chevron only if it opens a screen. Every list's pitch, 52 (
/// it was 56), no background. A row with no action is a READ,
/// drawn without a button so nothing on it can be mistaken for a control.
struct AccountFactRow: View {
    static let height: CGFloat = DSFeed.headHeight + 2 * FeedScreen.rowAir
    let glyph: String
    let title: String
    let fact: String
    var opens = false
    var action: (() -> Void)? = nil

    var body: some View {
        if let action {
            Button {
                DSHaptic.tap()
                action()
            } label: { line }
            .buttonStyle(RowPress())
            .plainAccountRow()
        } else {
            line.plainAccountRow()
        }
    }

    /// The Feed's row: the name over its fact, no chevron.
    private var line: some View {
        DSPushRowLabel(title: Text(title), subtitle: Text(fact), opens: false) {
            Self.disc(glyph)
        }
        .frame(minHeight: Self.height)
    }

    /// The leading disc — `DSActRow`'s, so a fact row and an act row cannot
    /// drift apart (they stand in one column).
    static func disc(_ glyph: String) -> some View { DSActRow.disc(glyph) }
}

/// face · name · subline, a ring when it produced things since you last
/// looked, a "You" pill on the person's own account, NO trailing timestamp.
struct AccountRosterRow: View {
    let row: AccountPageShape.Row
    let fallbackIcon: String
    let subline: String
    var open: (() -> Void)? = nil

    var body: some View {
        if let open {
            Button {
                DSHaptic.tap()
                open()
            } label: { line }
            .buttonStyle(RowPress())
        } else {
            line
        }
    }

    /// The feed row's anatomy (`DSFeedRow`): the face in the lead, the name
    /// over its subline, "You" trailing as a fact.
    private var line: some View {
        DSFeedRow(name: row.title,
                  line: subline.isEmpty ? nil : Text(verbatim: subline),
                  lineLines: 1) {
            face
        } trailing: {
            if row.isYou {
                // A fact beside a name — the stamp, not an
                // inert chip.
                DSStamp(word: String(localized: "You"), weight: .good)
            }
        }
        .frame(minHeight: AccountFactRow.height)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(row.hasNew ? String(localized: "New since you last looked") : ""))
    }

    private var face: some View {
        Group {
            if let avatar = row.avatarURL, !avatar.isEmpty {
                RemoteThumb(urlString: avatar, size: DS.Face.list,
                            fallback: fallbackIcon, circular: true)
            } else if let address = row.faceAddress {
                // An address IS a face in this app.
                WalletFace(address: address, size: DS.Face.list, circular: true)
            } else {
                BridgeIcon(name: fallbackIcon, size: DS.Face.list, circular: true)
            }
        }
        .overlay {
            // A ring when it produced things since you last looked.
            if row.hasNew {
                Circle().strokeBorder(DS.pickInk, lineWidth: 2)
                    .padding(-2)
            }
        }
    }
}

// MARK: - Sheets

/// The "Your key" sheet — the adopter's own paste field, in a sheet that says
/// where the key goes and nothing about the key it replaces.
struct AccountKeySheet<Content: View>: View {
    let name: String
    /// The sheet's title, when "Your <name> key" is not what it holds — Your
    /// own model's form is an address first and a key only maybe.
    var title: String? = nil
    @ViewBuilder var content: () -> Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        DSSheetStack {
            List {
                content()
                    // The same block the act slot draws, so the same grammar
                    // — this sheet IS where a key is replaced, and
                    // it is the screen the report arrived on.
                    .dsAccountAct()
                    .padding(.vertical, DS.Space.s2)
                    .plainAccountRow()
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .dsPageBackground()
            .dsScreenTitle(title ?? String(localized: "Your \(name) key"))
            .dsSheetDismiss { dismiss() }
        }
        .dsNavSheet()
        .dsColorScheme()
    }
}
