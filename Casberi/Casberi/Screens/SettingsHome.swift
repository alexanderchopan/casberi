import SwiftUI
import SwiftData
import EventKit

/// SOURCES, THE MASTER LIST (prd §1136 items 3–6, user: "i do feel some
/// master list … is lacking"; "people can 'add' in these settings"; then "lets
/// call 'settings' 'sources' i think sources makes more sense now"). Its
/// place keeps `HomeScope.Place.settings` and the `.casberi` door, so every
/// deep link and ⌘, that opened Settings opens it.
///
/// Everything you've connected, each row opening its own settings page:
/// Casberi pinned first (its own options, as today's Settings), then your
/// apps, the people behind your accounts, and what sends you things. It
/// replaces the Apps and Addresses places.
///
/// **NO BOX (user, 2026-10-30: "this whole section … is confusing and just
/// makes the app feel harder to use … we don't really need it").** Library
/// is its title and the folders. The counts box and the eight lists it
/// switched between are deleted: what you follow, your mail lists and your
/// subscriptions list in their rooms (§1217), the cards and the wallets in
/// the Wallet, the apps are the folders, and the two that lived nowhere else
/// are their apps' pages: Contacts (`ContactsPage`, in Social's folder) and
/// Calendar (`CalendarsPage`, in Day's).
struct SettingsHome: View {
    @Environment(BridgeStore.self) private var bridges
    @Environment(ShellChrome.self) private var chrome
    @Environment(HomeRoute.self) private var route
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var sizeClass

    #if DEBUG
    /// `-connectTap` fires once a launch, not at every mount.
    @MainActor static var connectTapped = false
    #endif
    /// Library's field is the one search (prd §1715): while it has the page
    /// (focused, or holding words) the folders step aside for its rows.
    @State private var searching = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The Track tray of an app that needs only a name (prd §1119), raised
    /// by a door that named it (prd §1234; the Apps screen's until then).
    @State private var trackPick: TrackPick?
    /// Aztec's directory, raised from the Wallet folder (prd §1700m).
    /// Aztec's directory, or one app you have connected (prd §1757), in Casberi's browser.
    @State private var aztecLink: AztecAppLink?
    /// **APPS STANDS UNDER ACTIVITY TOO (prd §1839).** The same view in
    /// three shapes: its own page (`.page`); Activity's panel, its heading,
    /// field and folders with no title (`.panel`); and the folder that panel
    /// springs, drawn over Activity's whole page (`.folder`), since a list
    /// row cannot hold it. The panel and the folder share one binding.
    enum Mode { case page, panel, folder }
    var mode: Mode = .page
    var sharedFolder: Binding<String?>? = nil
    /// The folder sprung open over the page (prd §1316).
    @State private var openFolder: String?
    private var folder: Binding<String?> { sharedFolder ?? $openFolder }
    /// The apps last opened from Library, for its Recent row (prd §1733);
    /// read when the page appears, never in a body (§628).
    @State private var recents: [String] = []
    /// The category a door named (`route.openCategory`, prd §1300): its
    /// folder springs open once the page has risen, then lets go.
    @State private var landCategory: String?

    var body: some View {
        switch mode {
        case .page:   pageBody
        case .panel:  panelBody
        case .folder: risesOnActivity(folderOverlay)
        }
    }

    /// Activity's panel (prd §1839): Apps' heading, its one search and its
    /// folders, as the page draws them. The start row is Activity's own
    /// above the panel, so it is not drawn twice; Recent stays.
    private var panelBody: some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            Text("Apps")
                .dsText(.heading24).foregroundStyle(DS.headInk)
                .accessibilityAddTraits(.isHeader)
            LibrarySearch(active: $searching)
            if !searching {
                SourcesLibrary(folders: libraryFolders, has: isYours, needs: needsYou,
                               recents: recents.filter(isYours), starts: [],
                               open: { category in
                                   withAnimation(DS.Motion.folder) { folder.wrappedValue = category }
                               },
                               openApp: { openFromFolder($0) },
                               settings: { name in yours(name).map { app in { openPage(app) } } })
                    .padding(.top, DS.Space.s2)
            }
        }
        .onAppear { recents = LibraryRecents.load() }
        // Searching lifts the panel to the top of Activity (prd §1839), so
        // what it finds stands above the keyboard.
        .onChange(of: searching) { _, on in
            if on { chrome.feedJump = FeedScreen.appsPanelName }
        }
        .modifier(RisesOnActivity(aztecLink: $aztecLink, trackPick: $trackPick,
                                  tray: { AnyView(trackTray($0)) }))
    }

    /// What an app opened from Activity's panel or its folder raises: a
    /// connected Aztec app in Casberi's browser (prd §1757) and an app's
    /// Track tray (prd §1119). Inside Activity's list they only rise; a
    /// `navigationDestination` belongs to no lazy container.
    private func risesOnActivity<V: View>(_ content: V) -> some View {
        content.modifier(RisesOnActivity(aztecLink: $aztecLink, trackPick: $trackPick,
                                  tray: { AnyView(trackTray($0)) }))
    }

    private struct RisesOnActivity: ViewModifier {
        @Binding var aztecLink: AztecAppLink?
        @Binding var trackPick: TrackPick?
        let tray: (TrackPick) -> AnyView
        func body(content: Content) -> some View {
            content
                .sheet(item: $aztecLink) { link in
                    AztecBrowserView(url: link.url, ethereum: true, sends: true)
                        .presentationDragIndicator(.visible)
                }
                .sheet(item: $trackPick) { tray($0) }
        }
    }

    /// The open folder, over the page (prd §1316): the page's own overlay,
    /// and Activity's.
    @ViewBuilder
    private var folderOverlay: some View {
        if let category = folder.wrappedValue,
           let open = libraryFolders.first(where: { $0.category == category }) {
            SourcesOpenFolder(folder: open, has: isYours, needs: needsYou,
                              open: { openFromFolder($0) },
                              settings: { name in yours(name).map { app in { openPage(app) } } },
                              close: { withAnimation(DS.Motion.folder) { folder.wrappedValue = nil } },
                              // The Notes folder leads with the Notes
                              // page, pushed beside Library (prd §1347).
                              notesPage: category == BridgeCatalog.notesCategory
                                  ? { route.push(.notes) } : nil,
                              // The Aztec apps you have connected; no
                              // directory (prd §1757, §1821).
                              aztecApp: category == CategoryFold.walletCategory && AztecApps.tilesShown
                                  ? { app in aztecLink = URL(string: app.door).map(AztecAppLink.init(url:)) } : nil)
                .transition(folderSpring)
        }
    }

    private var pageBody: some View {
        // THE ROOM'S FRAME (prd §1136f): title, box and tiles as the same
        // three list rows every room draws, so they stand where Home's,
        // Notes' and Markets' do on every screen, by construction.
        ScrollViewReader { proxy in
        List {
            // THE TITLE IS THE WAY BACK (prd §1312): Casberi's settings
            // open inside Sources, so the title says both, "Sources ·
            // Settings", and "Sources" presses back, as the category's word
            // does over an app's pick (§1262). The "‹ Sources" row it replaces
            // stood in the content because §752 kept the top clear.
            // LIBRARY IS A TAB (prd §1327 items 2, 5): its name alone, as
            // every tab's page reads; the bar says where the others are.
            // **"HOME · APPS" ON THE PHONE (prd §1814).** Apps opens from
            // its card on Home, and the bar is Move alone: the title leads
            // with Home, pressable, as Home's own pages do.
            Group {
                if sizeClass == .compact, route.sheet == nil {
                    DSRoomTitleRow(title: PlaceTab.wallet.label, pick: String(localized: "Apps"),
                                   onTitle: {
                                       DSHaptic.selection()
                                       withAnimation(DS.Motion.standard) { chrome.openWallet() }
                                   })
                } else {
                    DSRoomTitleRow(title: String(localized: "Apps"))
                }
            }
                .demoTagOnTitle()
                .dsRoomTitleListRow(inSheet: route.sheet != nil)
            // The places' row is gone (prd §1327 item 1): they are tabs.
            Section {
                VStack(alignment: .leading, spacing: DS.Space.s6) {
                    // **SEARCH IS LIBRARY'S FIELD (prd §1715, retiring the
                    // Search tab and the tray it raised).** The field that
                    // found every app (§1245) is the one search: typing finds
                    // apps, accounts, people, notes and things, grouped by
                    // category, and the folders step aside for its rows.
                    LibrarySearch(active: $searching)
                    // THE LIBRARY (prd §1316): every category a folder,
                    // Casberi's own settings the first slot.
                    if !searching {
                        SourcesLibrary(folders: libraryFolders, has: isYours, needs: needsYou,
                                       recents: recents.filter(isYours),
                                       // The way in, until anything is yours.
                                       starts: bridges.bridges.contains { $0.status != .paused } ? []
                                           : LibraryRecents.starts.filter { name in
                                               BridgeCatalog.offers.contains { $0.name == name }
                                           },
                                       open: { category in
                                           withAnimation(DS.Motion.folder) { folder.wrappedValue = category }
                                       },
                                       openApp: { openFromFolder($0) },
                                       settings: { name in yours(name).map { app in { openPage(app) } } })
                    }
                }
                // **ONE LEFT EDGE (prd §1733):** the field, the Recent row and
                // the folders stand in the rows' column, under the title. The
                // field stood at 18, the wells at 28 and their words at 32.
                .listRowInsets(.init(top: DS.Space.s2, leading: DSRoomChassis.rowInset,
                                     bottom: DS.Space.s4, trailing: DSRoomChassis.rowInset))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            // Room for the floating bar, as every room leaves it.
            Color.clear.frame(height: ShellMetrics.floor)
                .listRowInsets(.init())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
        .dsRoomList()
        .onAppear { recents = LibraryRecents.load() }
        .onChange(of: landCategory) { _, category in
            guard let category else { return }
            #if DEBUG
            NSLog("[Casberi] sourcesCategory: %@", category)
            #endif
            Task { @MainActor in
                // After the sheet has risen, so the spring is seen.
                try? await Task.sleep(for: .milliseconds(550))
                withAnimation(DS.Motion.folder) { folder.wrappedValue = category }
                landCategory = nil
            }
        }
        // A folder springs open over the page (prd §1316).
        .overlay { folderOverlay }
        }
        .dsAdaptiveContentWidth(.reading)
        .dsPageBackground()
        .dsSoftScrollEdges()
        .navigationTitle(Text("Settings"))
        .toolbar(.hidden, for: .navigationBar)
        #if DEBUG
        .onAppear {
            // `-connectTap "<Offer name>"` — the door an unconnected app's
            // Add row in Sources › Apps takes (`offerRow`: `setup`), for
            // verify-mac's connect gate. Never a direct push: a probe on a
            // route no person takes proves the screen, never the act
            // (8f4cb144, App Store 2.1(a), build 363). It says which door it
            // took, because Mac pushes where the phone raises.
            if let name = UserDefaults.standard.string(forKey: "connectTap"), !Self.connectTapped {
                Self.connectTapped = true
                let raises = BridgeRouter.destination(forOffer: name)?.raisedByConnect == true
                    && route.sheet == nil
                NSLog("[Casberi] connectTap| %@ connect form for %@",
                      raises ? "raising" : "pushing", name)
                setup(name)
            }
        }
        #endif
        // A connected Aztec app in Casberi's browser, raised over Library (prd §1757).
        .sheet(item: $aztecLink) { link in
            AztecBrowserView(url: link.url, ethereum: true, sends: true)
                .presentationDragIndicator(.visible)
        }
        .modifier(DSOneSheet(route: $trackPick, pushes: { _ in route.sheet != nil },
                             raised: { trackTray($0) },
                             pushed: { trackTray($0).environment(\.dsInPane, true) }))
        // **A DOOR THAT ASKED FOR THE CATALOGUE LANDS HERE (prd §1234)**:
        // Sources, on Apps, and an app it named runs as its row would.
        .onChange(of: route.openSources, initial: true) { _, wanted in
            guard wanted else { return }
            // A door that named a category (Social's +, the agent's empty
            // chat) lands on its card, every app in it shown (prd §1300).
            let category = route.openCategory
            route.openSources = false
            route.openCategory = nil
            route.openConnect = false
            withAnimation(DS.Motion.standard) { searching = false }
            landCategory = category
        }
        .onChange(of: route.openOffer, initial: true) { _, name in
            guard let name else { return }
            route.openOffer = nil
            openOffer(name)
        }
        .onChange(of: chrome.settingsPick, initial: true) { _, pick in
            // Apps is one face now: the Settings folder is deleted (prd
            // §1808), so a pick only lands here.
            guard pick != nil else { return }
            chrome.settingsPick = nil
        }
        .onChange(of: chrome.settingsLanding, initial: true) { _, landing in
            // The tray's search found what Library's apps hold (prd §1171):
            // a person lands on Contacts with their name in its field, a
            // calendar on Calendars.
            guard let landing else { return }
            switch landing {
            case .contacts(let name): route.push(.contacts(name))
            case .calendars:          route.push(.calendars)
            }
            chrome.settingsLanding = nil
        }
    }

    /// A folder springs open from its tile; under Reduce Motion it fades.
    private var folderSpring: AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.7).combined(with: .opacity)
    }

    // MARK: - Acts

    @ViewBuilder
    private func trackTray(_ pick: TrackPick) -> some View {
        Group {
            if pick.room == .reading {
                ReadingFindSheet(onTracked: {})
            } else {
                FollowTrackTray(room: pick.room, seat: pick.seat, onTracked: {})
            }
        }
        .environment(chrome)
        .environment(bridges)
        .environment(route)
        .environment(\.modelContext, context)
    }

    /// An app that needs only a name, and the room its follows list in.
    struct TrackPick: Identifiable {
        let room: Following.Room
        let seat: String
        var id: String { seat }
    }

    /// An app named by a door (prd §1234): a connected one opens its page;
    /// one that needs only a name raises its Track tray; one with a page
    /// opens it; a one-tap app (Calendar, Photos, Reminders) fires the
    /// system's ask right here. Never back through `openSetup`, whose
    /// fallback for a pageless app is this.
    private func openOffer(_ name: String) {
        if let bridge = bridges.bridges.first(where: { $0.name == name }) {
            // A connected app's page is a page (prd §1321 item 2).
            route.pushBridge(BridgeRouter.destination(forID: bridge.id))
            return
        }
        guard let offer = BridgeCatalog.offers.first(where: { $0.name == name }) else { return }
        if let room = FollowingReading.trackRoom(forSeat: name) {
            trackPick = TrackPick(room: room, seat: name)
            return
        }
        if let destination = BridgeRouter.destination(forOffer: name) {
            route.openAccount(destination)
            return
        }
        BridgeConnect.connect(offer, store: bridges, context: context) { ok in
            if ok {
                // The success flash carries the one buzz (prd §1587).
                chrome.flash(BridgeConnect.landingMessage(offer), tone: .success)
            } else {
                chrome.flash("Couldn't connect \(offer.name).", tone: .failure)
            }
        }
    }

    /// An app's own page, kept in Sources (prd §1275). An app with no page
    /// (Calendar, Photos, Reminders) runs its row's act here: `openSetup`'s
    /// fallback re-presented Sources on Apps, leaving the kind you were on.
    private func setup(_ name: String) {
        if BridgeRouter.destination(forOffer: name) == nil {
            openOffer(name)
        } else {
            route.openSetup(forOffer: name)
        }
    }

    // MARK: - Apps

    /// Every app the search admits, under its category: categories A–Z,
    /// Other last; apps A–Z.
    private var appCategories: [(category: String, apps: [BridgeCatalog.Offer])] {
        let offers = BridgeCatalog.offers.filter { Self.inLibrary($0) }
        let other = String(localized: "Other")
        let byCategory = Dictionary(grouping: offers) { BridgeCatalog.category(of: $0) }
        // **A–Z (prd §1974, amending §1347's shared order).** Apps no longer
        // follows the Feed's reorder: its Feed categories read A–Z, and the
        // Wallet, drawn first as its own section, is pulled out of the list
        // by `SourcesLibrary`. Other is last.
        let named = byCategory.keys.filter { $0 != other }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return (named + (byCategory[other] == nil ? [] : [other]))
            .map { category in
                (category, (byCategory[category] ?? []).sorted {
                    $0.name.localizedStandardCompare($1.name) == .orderedAscending
                })
            }
    }

    /// The phone's band carries the one search (prd §1321).
    static var bandSearches: Bool {
        #if targetEnvironment(macCatalyst)
        false
        #else
        UIDevice.current.userInterfaceIdiom == .phone
        #endif
    }

    /// Whether an app is yours, as its row says it (a paused one is not).
    private func isYours(_ name: String) -> Bool {
        bridges.bridges.contains { $0.name == name && $0.status != .paused }
    }

    /// Whether an app of yours needs you, as its row's amber line says it.
    private func needsYou(_ name: String) -> Bool {
        bridges.bridges.contains { $0.name == name && $0.status == .attention }
    }

    /// Every category as a folder, yours first in each (prd §1316).
    private var libraryFolders: [SourcesLibrary.Folder] {
        SourcesLibrary.folders(appCategories, has: isYours, needs: needsYou)
    }

    /// An app in an open folder, as its row opens it: yours goes, the rest
    /// their way in.
    private func openFromFolder(_ name: String) {
        DSHaptic.selection()
        // CONTACTS AND CALENDAR OPEN THEIR LISTS (user, 2026-10-30): the two
        // lists Library's box held that live nowhere else are their apps'
        // pages, each with its own way in, whether or not the app is yours.
        if name == "Contacts" { route.push(.contacts("")); return }
        // Calendar of yours GOES, to its events, like every app of yours
        // (user, 2026-10-29: tapping it "just showed me what calendars i was
        // subscribed to"); the calendars list stays for one you haven't added.
        if name == "Calendar", yours(name) == nil { route.push(.calendars); return }
        if let app = yours(name) {
            openYours(app)
        } else {
            setup(name)
        }
    }

    private func yours(_ name: String) -> BridgeApp? {
        bridges.bridges.first { $0.name == name && $0.status != .paused }
    }

    /// **AN APP YOU HAVE GOES; HOLDING IT MANAGES IT (prd §1418, reverses
    /// §1050f's tap).** Library draws the App Library, where a tap opens the
    /// app, so one of yours lands where the tray's icon does: its feed rises
    /// over Library. Its page is the long press's Settings, or Casberi ›
    /// Apps. One with nowhere to go (`landsNothing`) or one that needs you
    /// opens its page, the step it needs next.
    private func openYours(_ app: BridgeApp) {
        // What you open here leads the Recent row next time (prd §1733).
        recents = LibraryRecents.add(app.name, to: recents)
        if app.status == .attention || LiveRoomSources.landsNothing.contains(app.name) {
            openPage(app)
        } else {
            chrome.sourceRequest = Self.landing(forApp: app)
        }
    }

    /// An app's own page, pushed beside Library (prd §1321 item 2); only a
    /// connect form rises.
    private func openPage(_ app: BridgeApp) {
        route.pushBridge(BridgeRouter.destination(forID: app.id))
    }

    /// The source a tap on one of your apps asks for: its seat's in a merged
    /// room, as the tray's icon asks (`RoomsTray.appItem`), else its own.
    static func landing(forApp app: BridgeApp) -> String {
        if let offer = BridgeCatalog.offers.first(where: { $0.name == app.name }),
           let room = RoomAccounts.room(ofCategory: BridgeCatalog.category(of: offer)),
           let seat = RoomAccounts.seats(for: room).first(where: { $0.name == app.name }) {
            return seat.source ?? seat.name
        }
        return BridgeRouter.roomSource(forID: app.id) ?? app.name
    }

    /// The built-ins are not apps you add: Markets is automatic (§1167),
    /// and the Wallet seat is the wallets you follow, added by the Wallets
    /// count's plus (user: "wallet should no longer be a tile in the wallet
    /// folder").
    static func inLibrary(_ offer: BridgeCatalog.Offer) -> Bool {
        BridgeCatalog.category(of: offer) != HomeScope.markets && offer.name != "Wallet"
    }

    /// One catalogue app by name: yours wears its state and opens its page,
    /// one you could add says Add and opens the page its Connect stands on.
    ///
    /// In a category's card (`card`, prd §1253) a row takes the Feed's
    /// anatomy: the 46pt mark, the name over its state, no chevron.
    @ViewBuilder
    private func offerRow(_ name: String, card: Bool = false) -> some View {
        if let app = bridges.bridges.first(where: { $0.name == name && $0.status != .paused }) {
            appRow(app, card: card)
        } else if card {
            DSPushRow(title: Text(verbatim: name), subtitle: Text("Add"),
                      subtitleTone: DS.pickInk, opens: false) {
                setup(name)
            } leading: {
                BridgeIcon(name: name, size: DS.Face.row)
                    // A row's mark is the row size (§1071), in the Feed's own lead column
                    // (`DS.Mark.row`, `DSFeedRow.leadSize`), so every list on Sources starts on one line.
                    .frame(width: DS.Mark.row, height: DS.Mark.row)
            }
        } else {
            DSPushRow(title: Text(verbatim: name), fact: Text("Add"), factTone: DS.pickInk) {
                setup(name)
            } leading: {
                BridgeIcon(name: name, size: DS.Mark.row)
            }
        }
    }

    /// One line, as iOS Settings draws a row (prd §1157): the name, then its
    /// state at the trailing edge before the chevron, so the 30pt icon is as
    /// tall as the row's words.
    @ViewBuilder
    private func appRow(_ app: BridgeApp, card: Bool = false) -> some View {
        let tone = app.status == .attention ? DS.attentionInk : DS.textTertiary
        // As its folder icon opens (prd §1418): it goes, and its page is the
        // long press's.
        let open = { openYours(app) }
        Group {
        if card {
            DSPushRow(title: Text(verbatim: app.name), subtitle: Text(verbatim: app.statusLine),
                      subtitleTone: tone, opens: false, action: open) {
                BridgeIcon(name: app.name, size: DS.Face.row)
                    // A row's mark is the row size (§1071), in the Feed's own lead column
                    // (`DS.Mark.row`, `DSFeedRow.leadSize`), so every list on Sources starts on one line.
                    .frame(width: DS.Mark.row, height: DS.Mark.row)
            }
        } else {
            DSPushRow(title: Text(verbatim: app.name),
                      fact: Text(verbatim: app.statusLine), factTone: tone, action: open) {
                BridgeIcon(name: app.name, size: DS.Mark.row)
            }
        }
        }
        .contextMenu { AppMenu(open: open, settings: { openPage(app) }) }
    }
}

/// Subscribe to a calendar by its address (prd §1137).
struct CalendarSubscribeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(ShellChrome.self) private var chrome: ShellChrome?
    @State private var link = ""
    @State private var refused: String?
    @FocusState private var focused: Bool

    var body: some View {
        DSTray(title: String(localized: "Subscribe to a calendar"), height: 300) {
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                DSSlabField(placeholder: String(localized: "webcal:// or https:// link"),
                            text: $link, actionLabel: String(localized: "Subscribe"),
                            focus: $focused, glyph: "calendar", clearable: true,
                            size: .slab, submitLabel: .go,
                            // A link is copied, never typed (prd §1588).
                            paste: { link = $0 }) { subscribe() }
                if let refused {
                    Text(refused).dsText(.label12).foregroundStyle(DS.attentionInk)
                }
                DSFootnote(Text("Its events show in Coming up and Day, not your Calendar app."))
            }
        }
        .onAppear { focused = true }
    }

    private func subscribe() {
        guard CalendarSubscriptionStore.normalized(link) != nil else {
            refused = String(localized: "That isn't a calendar link.")
            return
        }
        guard let entry = CalendarSubscriptionStore.shared.add(link) else {
            refused = String(localized: "You already subscribe to that calendar.")
            return
        }
        Task { @MainActor in await CalendarSubscriptionIngest.refresh(context: context, only: entry.id) }
        // Said, and felt once, as every add is (prd §1588).
        chrome?.flash(String(localized: "Subscribed to \(entry.displayName)"), tone: .success)
        dismiss()
    }
}

/// Where the tray's search lands in Library (prd §1171): a person on the
/// Contacts page with their name in its field, or the Calendars page.
enum SettingsLanding: Hashable {
    case contacts(String)
    case calendars
}

/// One of the phone's calendars Casberi reads (prd §1150): every event
/// calendar EventKit holds, as `ScheduleIngest` reads them all.
struct PhoneCalendar: Identifiable {
    let id: String
    let title: String
    let account: String
    let color: Color

    /// Empty without full Calendar access: nothing is read then. The demo
    /// reads its own events' calendars instead (`demo(_:)`).
    @MainActor
    static func readable(_ context: ModelContext) -> [PhoneCalendar] {
        if DemoMode.isActive { return demo(context) }
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        return EKEventStore().calendars(for: .event)
            .map { cal in
                PhoneCalendar(id: cal.calendarIdentifier, title: cal.title,
                              account: cal.source?.title ?? "",
                              color: Color(cgColor: cal.cgColor))
            }
            .sorted {
                $0.account == $1.account
                    ? $0.title.localizedStandardCompare($1.title) == .orderedAscending
                    : $0.account.localizedStandardCompare($1.account) == .orderedAscending
            }
    }
}

extension PhoneCalendar {
    /// The demo's calendars: the calendar each of its Calendar events was
    /// filed under (the tag `ScheduleIngest` writes), on one iCloud account,
    /// because the demo's person has no EventKit store to read (user: "in the
    /// demo it shows 0 calendars connected. that's gotta be wrong").
    @MainActor
    static func demo(_ context: ModelContext) -> [PhoneCalendar] {
        let source = "Calendar"
        let d = FetchDescriptor<Thing>(predicate: #Predicate<Thing> { $0.source == source })
        let titles = ((try? context.fetch(d)) ?? []).filter { $0.isLive && ($0.sourceRef ?? "").hasPrefix("demo:cal:") }
            // The kind's tag ("Event") comes first; the calendar is added last.
            .compactMap(\.tags.last)
        let colors: [Color] = [.blue, .orange, .green, .purple, .red]
        return Array(Set(titles)).sorted().enumerated().map { i, title in
            PhoneCalendar(id: "demo:" + title, title: title, account: "iCloud", color: colors[i % colors.count])
        }
    }
}

/// Contacts' index (prd §1153): the letters a list files under, stacked on
/// its trailing edge; a tap or a slide jumps to the letter under the finger,
/// a tick each time it changes. "Not named yet" draws as a dot.
struct LetterIndex: View {
    let letters: [String]
    let jump: (String) -> Void
    @State private var current: String?

    private static let pitch: CGFloat = 15

    var body: some View {
        VStack(spacing: 0) {
            ForEach(letters, id: \.self) { letter in
                Text(verbatim: letter == "…" ? "•" : letter)
                    .dsText(.dockCaption10)
                    .foregroundStyle(DS.pickInk)
                    .frame(width: 20, height: Self.pitch)
            }
        }
        .padding(.vertical, DS.Space.s1)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let i = Int((value.location.y - DS.Space.s1) / Self.pitch)
                    let letter = letters[max(0, min(letters.count - 1, i))]
                    guard letter != current else { return }
                    current = letter
                    DSHaptic.selection()
                    jump(letter)
                }
                .onEnded { _ in current = nil }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Index"))
        .accessibilityAdjustableAction { direction in
            let i = letters.firstIndex(of: current ?? letters[0]) ?? 0
            let next = direction == .increment ? min(letters.count - 1, i + 1) : max(0, i - 1)
            current = letters[next]
            jump(letters[next])
        }
    }
}
