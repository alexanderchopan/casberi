import SwiftUI
import SwiftData
import PhotosUI

/// Settings — the small stuff behind the avatar in the Apps nav bar: your
/// photo, Data, Theme. One parcel of rows in the feed's own grammar (ruling
/// 2026-07-21, supersedes the tile grid: seven one-fact entries couldn't fill
/// uniform tiles, and every neighboring surface — the feed, the Apps page,
/// this screen's own detail trays — already speaks rows). Pushed from Apps,
/// not a tab of its own (2026-07-06 restructure).
/// The settings rows — the third SECTION of the Accounts screen since prd
/// §796 (Manage | Connect | Settings), drawn by `AppsScreen` under its
/// switcher. It was its own pushed screen (`SettingsScreen`) behind the dock's
/// face until then; the face opens Accounts now, and Settings is one pick
/// away inside it, so this view is the rows, the colophon and the sheets they
/// open, and nothing of a screen's own: no head, no scroll, no page.
struct SettingsRows: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Environment(BridgeStore.self) private var bridgeStore
    @Environment(HomeRoute.self) private var route
    /// Re-injected into every sheet these rows raise — see `presented(_:)`.
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.scenePhase) private var scenePhase
    /// These rows ARE the pane's folder (prd §1405): a page stacks on it.
    @Environment(\.dsInPane) private var inPane
    /// Drives the Data tile's badge: a green lock on device, a blue cloud once
    /// the person turns iCloud sync on.
    @AppStorage("icloud.sync") private var icloudSync = false
    @AppStorage(OpenOn.key) private var opensOn = OpenOn.wallet.rawValue
    /// Private Cloud Compute answering the composer (prd §833) — the switch
    /// the deleted Apple Intelligence seat page held, now a row that flips.
    @AppStorage(AskModel.enabledKey) private var appleIntelligenceOn = false
    /// The highest round number the corpus has been congratulated for, so a
    /// crossing is celebrated once and never re-celebrated on the next open.
    @AppStorage("settings.thingsRung") private var celebratedRung = 0
    @State private var rungBounce = 0
    @State private var languageOpen = false
    @State private var detail: AccountDetail?
    /// How the rows draw (prd §1208c): as rows, as the Settings box's grid,
    /// or only the colophon under that box.
    var style: Style = .rows
    enum Style { case rows, box, colophon, tiles, lines, bubbles }
    /// Raises the Nodes tray; set on the Account page alone (prd §1835).
    var openNodes: (() -> Void)? = nil
    /// The rows Settings' App page draws (money only, 2026-12-19): Data and
    /// Notifications are bubbles of their own there, and Nodes is Privacy's.
    var appOnly = false

    /// What the Notifications row says without being opened (prd §1237):
    /// which of the two switches are on.
    private var notifySummary: String {
        let s = Notifications.settings
        guard s.anyOn else { return String(localized: "Off") }
        let on = Notifications.Settings.switches.filter { s.isOn($0) }
            .map { String(localized: String.LocalizationValue($0)) }
        return ListFormatter.localizedString(byJoining: on)
    }

    /// A row's page: in the Accounts pane where the shell has one (prd §876),
    /// else the sheet it has always raised. One decision, read by six rows.
    ///
    /// **And pushed inside Settings' own sheet on the phone (prd §1238)**:
    /// one sheet at a time, the next step a page with Back.
    private func open(_ page: SettingsPage, sheet: () -> Void) {
        if route.paneHostsPushes {
            DSHaptic.tap()
            // From the folder in the pane a page STACKS, so Back returns to
            // the folder (prd §1405); from the list it replaces (§876).
            if inPane { route.push(.settingsPage(page)) }
            else { route.fromAccountsList { route.push(.settingsPage(page)) } }
        } else if route.sheet != nil || SettingsHome.bandSearches {
            // On the phone a setting is a page pushed beside Sources (prd
            // §1321), never a sheet over it.
            DSHaptic.tap()
            route.push(.settingsPage(page))
        } else {
            sheet()
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // One parcel, no group headers — every row in one A–Z field. (A
            // big avatar hero lived here for an hour on 2026-07-10 and was
            // rejected: personalization paints your SPACE — it never builds a
            // profile of you.)
            switch style {
            case .rows:
                rowList(allRows)
                colophon
            case .lines:
                // Account's App plate (prd §1937): one line each, the
                // colophon under the plate, drawn by `.colophon`.
                lineList(allRows)
            case .bubbles:
                // Settings' App page (mock E, 2026-12-21).
                bubbleList(allRows)
            case .box:
                boxGrid(allRows)
            case .colophon:
                colophon
                    // The page's last line ends a band's height above the
                    // bottom (design pass D36): at the end of the scroll the
                    // title capsule, the seat's height, covered the version.
                    .padding(.bottom, DSDock.seatClearance)
            case .tiles:
                tileGrid(allRows)
                colophon
            }
        }
            .onAppear { readCounts(); markMilestone(); if openNodes != nil { OwnNodeModel.shared.load() } }
            // The count is re-read when the app comes back to this screen —
            // a sweep may have landed things while it was away — and never
            // in between: one COUNT per return, not one per bridge landing.
            .onChange(of: scenePhase) { _, phase in if phase == .active { readCounts() } }
            // `onDismiss` re-reads the mirrored counts (prd §628): a tray
            // that changed what a row states must not leave the row stale
            // (§83's fake status).
            .sheet(item: $detail, onDismiss: { readCounts() }) {
                presented(AccountDetailSheet(detail: $0))
            }
            .sheet(isPresented: $languageOpen) { presented(LanguagePickerSheet()) }
            #if DEBUG
            // Debug hook: `simctl launch ... -deeplink casberi://account
            // -accountDetail data` opens that detail sheet for screenshots.
            .onAppear {
                // Through `open` like a click, so on the Mac the hooks prove
                // the PANE path the person takes (prd §876), not a sheet.
                // The colophon under the Settings box answers none of them.
                guard style != .colophon else { return }
                if let raw = UserDefaults.standard.string(forKey: "accountDetail"),
                   let which = AccountDetail(rawValue: raw),
                   let page = SettingsPage(rawValue: raw) {
                    open(page) { detail = which }
                }
            }
            #endif
        .tint(DS.pickInk)
    }

    /// **EVERY SHEET THESE ROWS RAISE CARRIES THE SHELL'S ENVIRONMENT WITH
    /// IT** (prd §872, 2026-09-21) — `RootShell.rootPresented`'s rule, and
    /// `MainSurface`'s copy of it for the connect form, reaching the third
    /// place that never went through either.
    ///
    /// A sheet is hosted in its OWN `PresentationHostingController`, and on
    /// Catalyst that host evaluates the presented content's *presentation*
    /// preference (`bridgedPresentation` — what nested sheet or dialog the
    /// content wants) in a graph the presenter's `.environment(…)` has not
    /// reached. So `AccountDetailSheet`'s required
    /// `@Environment(BridgeStore.self)` read a value that was not there and
    /// trapped before a frame was drawn: *"No Observable object of type
    /// BridgeStore found"*, EXC_BREAKPOINT on the main thread, every case of
    /// the sheet, on the shipped Mac build as well as a dev one. Tapping
    /// Notifications, or Agents on this Mac, or Data in Accounts → Settings
    /// killed the app.
    ///
    /// **Why iOS never saw it, which is what made it invisible for so long.**
    /// There the same sheet inherits the presenter's environment and the
    /// preference read finds it; `verify.sh`'s screen sweep opens these very
    /// cases and passes. The platform difference is real, and it is why the
    /// gate for this lives in `verify-mac.sh` (its "Account detail sheets"
    /// step) rather than beside the iOS sweep.
    ///
    /// **And why only SOME sheets fell over**, so the next reader doesn't
    /// re-derive it: the trap needs the content to BOTH read a non-optional
    /// Observable environment AND carry a nested presentation of its own (the
    /// thing `bridgedPresentation` is being asked about). `CategoryOrderSheet`
    /// reads `ShellChrome` and survives because it presents nothing;
    /// `AccountDetailSheet` has a sub-page sheet, a file importer and three
    /// confirmation dialogs hanging off its tray. `DiagnosticsScreen` already
    /// names half of this rule from the other side — it holds
    /// `@Environment(FeedFilter.self)` OPTIONAL "because this screen is
    /// presented as a SHEET". That is a view defending itself; this is the
    /// presenter doing its job, and it is the half that scales.
    ///
    /// Applied to all four sheets, not only the one that crashed: a rule that
    /// covers the sheet you remember is the rule that fails on the fifth.
    private func presented(_ content: some View) -> some View {
        content
            .environment(bridgeStore)
            .environment(chrome)
            .environment(route)
            .environment(\.locale, LanguageStore.shared.locale)
            .padSheet()
    }

    private struct RowSpec {
        let title: String
        let value: String
        /// What the row's end promises (prd §767).
        var trail: AccountRow.Trail = .opens
        var avatar: UIImage? = nil
        /// The Avatar row always shows the photo seat — the photo once set,
        /// the Casberi mark before (it marks where the photo lands).
        var avatarSeat = false
        /// The row's leading glyph-in-a-squircle (the Data row's trust mark) —
        /// the same colored mark the Apps page speaks, at row size.
        var badge: (symbol: String, color: Color)? = nil
        /// The trailing fact leads with a live number worth watching arrive —
        /// it rolls up from zero instead of simply being there.
        var countsUp = false
        /// Bump to make the badge give one bounce (a milestone crossing).
        var bounce = 0
        /// A row that flips (`.flips`) as Account's line draws it: its two
        /// words, and whether the second is lit (prd §1944).
        var flip: (words: (String, String), second: Bool)? = nil
        var action: () -> Void = {}
    }

    /// The Data row's count — read ONCE per appearance, never per body
    /// evaluation (prd §628, 2026-09-06).
    ///
    /// This was a computed property running `fetchCount` — a SQL `COUNT` over
    /// the whole store — and it was reached from `primaryRows`, i.e. from the
    /// body. Build 525's CPU-resource report on a real phone put this exact
    /// chain (`SettingsScreen.body` → `allRows` → `primaryRows` → SwiftData →
    /// CoreData) at 21 of the main thread's 31 samples while the app burned
    /// 90 seconds of CPU in 131: the person was sitting on the Diagnostics
    /// sheet, a foreground sweep was landing bridges underneath, every landing
    /// invalidated this body through the stores it observes, and every
    /// evaluation counted the corpus again. Two watchdog kills sat on top of
    /// the same evenings' sweeps. A settings row does not need a live count;
    /// it needs the count when the screen opens, and again when the app comes
    /// back to it.
    @State private var thingCount = 0
    @State private var storeNewer: String?
    private func readCounts() {
        thingCount = (try? modelContext.fetchCount(FetchDescriptor<Thing>())) ?? 0
    }

    /// A corpus passing a round number is a real crossing, and this is the one
    /// screen that states the count — so the lock gives one bounce the first
    /// time we can say it, then never again for that rung. The ladder is
    /// `MilestoneLadder`'s (1-2-5 × powers of ten from 100), reused rather
    /// than reinvented for the same reason it exists there: "every 1,000" is
    /// noise for a large corpus and unreachable for a new one. Nothing is
    /// claimed if nothing was crossed — an open with no new rung is silent.
    private func markMilestone() {
        let rung = MilestoneLadder.reached(thingCount)
        guard rung > celebratedRung else { return }
        celebratedRung = rung
        rungBounce += 1
    }

    /// Group one — your things and their state. A–Z.
    private var primaryRows: [RowSpec] {
        [
            // NO NAME ROW (prd §1860, user: "if we add it to the account page
            // should we remove it from settings?"): these rows close Account's
            // page, whose box above is the face and the name, and a tap there
            // asks §1835's question. One page, one door.
            // "Data" (user ruling 2026-08-24, reversing the 2026-07-24 ruling
            // that made it "Privacy") — still the ONE home for all of it: where
            // your things live (on device / iCloud + ADP), what leaves this
            // iPhone ("What this app reaches"), previews, and the two deletes.
            // Nothing about the row's CONTENT changed; only its name. The
            // internal case has been `.data` throughout, so the label now
            // matches what the code has always called it. The badge still
            // previews sync STATE — a green on-device lock or the blue cloud —
            // which is itself the privacy fact at a glance.
            RowSpec(title: "Data", value: String(localized: "\(thingCount) things · on device"),
                    badge: icloudSync ? ("icloud.fill", DS.textPrimary) : ("lock.iphone", DS.textPrimary),
                    countsUp: true,
                    bounce: rungBounce,
                    action: { open(.data) { detail = .data } }),
        ].sorted { $0.title < $1.title }
    }

    /// Group two — the app itself: housekeeping, rarely visited. A–Z.
    private var secondaryRows: [RowSpec] {
        let rows: [RowSpec] = [
            // The category chips' order (prd §533) — the ONE thing about the
            // source strip that was never earned by anything the person did.
            // The categories sat in a hand-authored constant, so this hands
            // that constant over. The trailing fact previews the setting the
            // way Theme's and Color's do — the first three chips, in the order
            // they will actually appear.
            //
            // Feed order left Settings for the Feed's own Reorder tile
            // (prd §1345, user: "this means removing it from the settings menu").
            // A binary choice earns a tap, not a tray with one empty screen's
            // worth of nothing below two chips (report 2026-07-09) — the row
            // itself flips, and the icon states which way.
            RowSpec(title: "Theme",
                    value: ThemeStore.shared.summary,
                    trail: .flips,
                    badge: (ThemeStore.shared.isLight ? "sun.max.fill" : "moon.fill", DS.textPrimary),
                    flip: ((String(localized: "Dark"), String(localized: "Light")), ThemeStore.shared.isLight),
                    action: {
                        DSHaptic.tap()
                        withAnimation(DS.Motion.standard) { ThemeStore.shared.isLight.toggle() }
                    }),
            // Where the app opens (`OpenOn`): two choices, so the row flips
            // as Theme does and its glyph is the place's own tab mark.
            RowSpec(title: "Open on",
                    value: (OpenOn(rawValue: opensOn) ?? .wallet).label,
                    trail: .flips,
                    badge: ((OpenOn(rawValue: opensOn) ?? .wallet) == .wallet
                                ? ScopeTileGlyph.wallets : ScopeTileGlyph.activity, DS.textPrimary),
                    flip: ((OpenOn.wallet.label, OpenOn.feed.label), (OpenOn(rawValue: opensOn) ?? .wallet) == .feed),
                    action: {
                        DSHaptic.tap()
                        withAnimation(DS.Motion.standard) {
                            opensOn = (OpenOn(rawValue: opensOn) ?? .wallet).flipped.rawValue
                        }
                    }),
            // Notifications (prd §306) — three classes, not a per-bridge list.
            // The trailing fact names what is actually on, so the row answers
            // "will this thing interrupt me" without opening it.
            RowSpec(title: "Notifications",
                    value: notifySummary,
                    // A fixed accent regardless of what's actually on — the
                    // badge previews no state here, so it takes the neutral
                    // tone (2026-08-10, was DS.tint).
                    badge: ("bell.badge.fill", DS.textPrimary),
                    action: { open(.notifications) { detail = .notifications } }),
            // The app's own language — an override that switches Casberi live,
            // on top of the device language (LanguageStore). One tap opens the
            // tray; the trailing fact states the language in force.
            RowSpec(title: "Language",
                    value: LanguageStore.shared.summary,
                    badge: ("globe", DS.textPrimary),
                    action: { open(.language) { languageOpen = true } }),
        ] + nodesRows + appleIntelligenceRows + [
            // "YOUR KEY" IS GONE FROM THIS SCREEN (prd §871, user: "we have a
            // setting in settings for 'your key'. why do we really need it
            // there? For every other thing, the user goes and connects on the
            // accounts page, so it just seems confusing").
            //
            // It was the ask's row (prd §67), and the ask has been dark since
            // §697b — but the reason it survived §718's hiding rule is that it
            // was the ONLY door to three keys: Anthropic, OpenAI and Google
            // had no seat of their own, because the catalog tiles of those
            // names are the chat importers. Those three pages carry the key
            // now (`ClaudeImportScreen` and its two siblings, §871), which
            // leaves this row saying a second time what nine account pages
            // already say, in the one place the app connects nothing else.
            //
            // The two things it alone held went with it rather than being
            // dropped: `AgentLibrarianRow` moved onto the ACTIVE key's own
            // page, and the Mac's MCP listener got a row of its own here —
            // until the listener itself went with the ask (2026-10-01).
            // "What you can do" (2026-07-11 as "How it works") sat here until
            // 2026-09-10 — a sheet holding one sentence, reached from a row
            // saying "New here? Start here". Deleted with the sheet (user: "it's
            // not helpful", prd §672): the intro cover says the sentence over
            // the demo on first launch, and a settings row is not the place to
            // say it again.
            // Support returns (2026-07-28) now that a real channel exists
            // behind it — privacy@casberi.app is a monitored inbox, not the
            // unread mailbox the 2026-07-05 removal ruling objected to. One
            // tap, one honest action: it opens Mail, nothing more (no sheet,
            // no version restated — that's Updates' job).
            RowSpec(title: "Support",
                    value: "privacy@casberi.app",
                    trail: .leaves,
                    badge: ("envelope", DS.textPrimary),
                    action: {
                        DSHaptic.tap()
                        if let url = URL(string: "mailto:privacy@casberi.app?subject=Casberi%20feedback") {
                            openURL(url)
                        }
                    }),
            // Casberi's license and every library's it ships (prd §1508):
            // Reown's SDK requires its notice and its license in the app.
            // The first screen's story again (owner, 2026-12-22: "it would be
            // useful perhaps in the settings / app section as 'intro'").
            RowSpec(title: "Intro",
                    value: String(localized: "Play"),
                    badge: ("play.fill", DS.textPrimary),
                    action: { DSHaptic.tap(); chrome.introReplay = true }),
            RowSpec(title: "Licenses",
                    value: "GPL 3",
                    badge: ("doc.text", DS.textPrimary),
                    action: { open(.licenses) { detail = .licenses } }),
        ]
        // Diagnostics left Settings (user, 2026-10-10: "doesn't seem we need
        // it anymore") and was deleted on 2026-10-21 (user: "remove diagnostics").
        // The phone's Home is one page (prd §1843), and the Mac has no Home
        // (prd §1893): nothing to open on.
        return rows.filter { !((PhoneHome.isOn || !WalletHere.isOn) && $0.title == "Open on") }
            .sorted { $0.title < $1.title }
    }

    /// **SEE THE DEMO IS DELETED FROM SETTINGS (prd §1236, user: "i think we
    /// remove it less is more").** The row stood only for an install with
    /// nothing connected; the demo stays a mode the first run leads into.
    /// Every row in one A–Z field — the You/App groups are retired.
    /// NODES IS A SETTING (prd §1835, user: "i do agree nodes moves to
    /// settings"): only someone with a node of their own ever changes it, so
    /// it left the account's Connection section for the rows that close the
    /// page. Drawn only where the page can raise its tray (`openNodes`).
    private var nodesRows: [RowSpec] {
        guard let openNodes else { return [] }
        let mine = OwnNodeModel.shared.settings.networks
        return [RowSpec(title: "Nodes",
                        value: mine == 0 ? OwnNode.publicWord
                            : mine == 1 ? String(localized: "1 of yours") : String(localized: "\(mine) of yours"),
                        badge: ("server.rack", DS.textPrimary),
                        action: { DSHaptic.selection(); openNodes() })]
    }

    /// Apple Intelligence on Private Cloud Compute answers the composer only
    /// when turned on (prd §833). Drawn only where it can answer
    /// (`AskModel.cloudAvailable`), so the row is never a dead control.
    private var appleIntelligenceRows: [RowSpec] {
        guard AskModel.cloudAvailable else { return [] }
        return [RowSpec(title: "Apple Intelligence",
                        value: appleIntelligenceOn ? String(localized: "On") : String(localized: "Off"),
                        trail: .flips,
                        badge: ("apple.intelligence", DS.textPrimary),
                        flip: ((String(localized: "Off"), String(localized: "On")), appleIntelligenceOn),
                        action: {
                            DSHaptic.tap()
                            withAnimation(DS.Motion.standard) { appleIntelligenceOn.toggle() }
                        })]
    }

    private var allRows: [RowSpec] {
        (primaryRows + secondaryRows)
            .filter { !appOnly || !["Data", "Notifications", "Nodes"].contains($0.title) }
            .sorted { $0.title < $1.title }
    }

    /// The colophon — mark, name, build — at the very foot of Settings, below
    /// the last row rather than inside a group, because it is a signature and
    /// not a setting.
    ///
    /// It is deliberately NOT a control. §83 bans dead controls, and this is
    /// the distinction that keeps it honest: a control carries an affordance
    /// (a tile surface, a chevron, a tap target) and must then do something.
    /// This carries none, so nothing about it offers to be pressed. The one
    /// place a logo may sit doing nothing is the bottom of Settings, where the
    /// question it answers — what is this, and which build am I on — is real.
    private var colophon: some View {
        VStack(spacing: DS.Space.s2) {
            // The icon on your Home Screen, and the name under it (prd §2050):
            // the wordmark's c was the arm the icon left in November.
            CasberiAppIcon(size: DS.Mark.tile)
                .accessibilityHidden(true)
            Text(verbatim: "Casberi")
                .dsText(.heading20)
                .foregroundStyle(DS.textPrimary)
                .accessibilityHidden(true)
            Text(buildLine)
                .dsText(.subhead15)
                .foregroundStyle(DS.textTertiary)
                // One label, so VoiceOver reads a signature instead of three orphans.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Casberi, \(buildLine)"))
            // Behind the store (prd §1104): the one place a person checks
            // their version says the newer one and opens the App Store.
            if let newer = storeNewer {
                Button {
                    openURL(StoreVersion.storeURL)
                } label: {
                    Text("Update to \(newer)")
                        .dsText(.subhead15)
                        .fontWeight(.semibold)
                        .foregroundStyle(CasberiMark.pink)
                }
                .buttonStyle(RowPress())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, DS.Space.s6)
        .onAppear { storeNewer = StoreVersion.cachedNewer() }
    }

    /// Marketing version and build, the pair a bug report needs. Both are read
    /// from the bundle rather than typed, so a shipped build can never claim a
    /// number it isn't.
    private var buildLine: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return String(localized: "Version \(v) (\(b))")
    }

    /// The rows, spaced and pressed as the app rows above them are
    /// (`AppsScreen.flatCatalogList`: `s1` between rows, `PressSpring` under
    /// the finger). No horizontal inset of its own — the Accounts screen's
    /// content already carries the page's (prd §590, the same lesson one
    /// section over).
    /// THE SETTINGS BOX (prd §1208c, user: "make it be the actual settings
    /// that are in the settings menu"): every setting two across, glyph and
    /// word, as Sources' counts and Markets' categories stand; each opens
    /// what its row opens.
    private func boxGrid(_ rows: [RowSpec]) -> some View {
        DSCountGrid(items: rows.count) {
            ForEach(rows, id: \.title) { row in
                DSCountTile(count: nil, label: String(localized: String.LocalizationValue(row.title)),
                            glyph: Self.glyph(row), isOn: false, inline: true, action: row.action)
            }
        }
    }

    /// **EACH SETTING IS A TILE, AS AN APP IS (prd §1321, user: "perhaps
    /// each setting could be a tile like an app").** Casberi's folder in
    /// Sources springs open on these: the glyph on an icon's squircle, the
    /// name under it, four across; each opens what its row opens.
    private func tileGrid(_ rows: [RowSpec]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: DS.Space.s2, alignment: .top), count: 4),
                  alignment: .center, spacing: DS.Space.s4) {
            ForEach(rows, id: \.title) { row in
                Button(action: row.action) {
                    VStack(spacing: DS.Space.s1) {
                        let side = DS.Face.seat + 12
                        Image(systemName: Self.glyph(row))
                            .dsGlyph(.title, weight: .regular)
                            .contentTransition(.symbolEffect(.replace))
                            .foregroundStyle(DS.brandInk)
                            .frame(width: side, height: side)
                            .background(DS.fillFaint, in: RoundedRectangle(cornerRadius: DS.Radius.appIcon(side),
                                                                           style: .continuous))
                        Text(LocalizedStringKey(row.title))
                            .dsText(.label15)
                            .foregroundStyle(DS.textPrimary)
                            // Two lines between words, never inside one.
                            .lineLimit(row.title.contains(" ") ? 2 : 1)
                            .minimumScaleFactor(0.7)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressSpring())
                .accessibilityLabel(Text(LocalizedStringKey(row.title)))
            }
        }
    }

    /// Each setting's glyph in the box.
    private static func glyph(_ row: RowSpec) -> String {
        switch row.title {
        // The tile wears the place it opens on, so a tap shows its answer.
        case "Open on": row.badge?.0 ?? ScopeTileGlyph.wallets
        case "Apps": "square.grid.2x2"
        case "Name": "person.crop.circle"
        case "Data": "externaldrive"
        case "Feed order": "arrow.up.arrow.down"
        case "Theme": "circle.lefthalf.filled"
        case "Notifications": "bell"
        case "Language": "globe"
        case "Support": "questionmark.circle"
        case "Licenses": "doc.text"
        case "Nodes": "server.rack"
        case "Apple Intelligence": "apple.intelligence"
        default: "sparkles"
        }
    }

    /// **A SETTING IS A LINE (prd §1937, §1944):** its name, its value grey
    /// at the trailing edge, and its end saying what a tap does: the
    /// chevron where it opens, the arrow where it leaves the app, and a
    /// row that flips is its two words on one track, the lit one the
    /// setting, with no value beside it.
    private func lineList(_ rows: [RowSpec]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows, id: \.title) { row in
                let label = String(localized: String.LocalizationValue(row.title))
                if row.trail == .flips, let flip = row.flip {
                    AccountLine(label: label, value: nil) {
                        AccountSwitch(words: flip.words, second: flip.second) { _ in row.action() }
                    }
                } else {
                    AccountLine(label: label, value: row.value,
                                end: row.trail == .leaves ? .leaves : .opens, action: row.action)
                }
            }
        }
    }

    /// The App page's settings on one plate, as every Settings page lists
    /// them (2026-12-22; it was a bubble each): name, value and its end; a
    /// row that flips keeps its two words.
    private func bubbleList(_ rows: [RowSpec]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows, id: \.title) { row in
                let name = Text(LocalizedStringKey(row.title))
                    .dsText(.body20).foregroundStyle(DS.textPrimary).lineLimit(1)
                if row.trail == .flips, let flip = row.flip {
                    HStack(spacing: DS.Space.s3) {
                        name
                        Spacer(minLength: DS.Space.s2)
                        AccountSwitch(words: flip.words, second: flip.second) { _ in row.action() }
                    }
                    .settingsLine()
                } else {
                    Button {
                        DSHaptic.selection()
                        row.action()
                    } label: {
                        HStack(spacing: DS.Space.s3) {
                            name.fixedSize(horizontal: true, vertical: false)
                            Spacer(minLength: DS.Space.s2)
                            Text(verbatim: row.value).dsText(.body20).foregroundStyle(DS.textSecondary)
                                .lineLimit(1).truncationMode(.middle)
                            Image(systemName: row.trail == .leaves ? "arrow.up.right" : "chevron.right")
                                .dsGlyph(.subhead).foregroundStyle(DS.textTertiary)
                                .accessibilityHidden(true)
                        }
                        .settingsLine()
                    }
                    .buttonStyle(RowPress())
                }
            }
        }
        .settingsPlate()
    }

    private func rowList(_ rows: [RowSpec]) -> some View {
        VStack(spacing: DS.Space.s1) {
            ForEach(rows, id: \.title) { row in
                Button(action: row.action) {
                    AccountRow(title: row.title, value: row.value,
                               trail: row.trail,
                               avatar: row.avatar,
                               avatarSeat: row.avatarSeat,
                               badge: row.badge,
                               countsUp: row.countsUp,
                               bounce: row.bounce)
                }
                .buttonStyle(PressSpring())
            }
        }
        .padding(.vertical, DS.Space.s2)
    }
}

/// A Settings row in the APP ROW's anatomy (prd §796, user: "design the row of
/// settings to look more like the rows of apps"): a 44pt tile leading, the
/// title with its fact UNDER it, and the trail. The avatar row seats the photo
/// — identity earns the image.
struct AccountRow: View {
    /// What the tap does, said at the row's end (prd §767): a door takes the
    /// chevron, a trip out of the app takes the arrow, a flip in place takes
    /// nothing — the glyph swapping is the answer.
    enum Trail { case opens, flips, leaves }

    let title: String
    let value: String
    var trail: Trail = .opens
    var avatar: UIImage? = nil
    var avatarSeat = false
    var badge: (symbol: String, color: Color)? = nil
    var countsUp = false
    var bounce = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// THE APP ROW'S ANATOMY (`AppsScreen.appRow`, prd §796): a `DS.Mark.tile`
    /// lead, a regular 17pt title, the fact at 12pt in the tertiary tier under
    /// it, then the trail; `s3` between, `s2` above and below. §764/§767 had
    /// given this row the PUSH row's shape — a 26pt disc and the fact trailing
    /// — so the settings rows and the app rows one pick away were two
    /// anatomies on one screen.
    var body: some View {
        HStack(spacing: DS.Space.s3) {
            lead
                .frame(width: DS.Mark.tile, height: DS.Mark.tile)
            VStack(alignment: .leading, spacing: 2) {
                // The title doubles as its own catalog key — localized at
                // render so the stored English still drives sort/id.
                Text(LocalizedStringKey(title))
                    .dsText(.body20)
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(1)
                if !value.isEmpty {
                    // A fact that leads with a live number arrives by counting
                    // to it (CountUpText renders any other shape plainly).
                    Group {
                        if countsUp, !reduceMotion { CountUpText(text: value) }
                        else { Text(value) }
                    }
                    .dsText(.subhead15)
                    .foregroundStyle(DS.textTertiary)
                    .lineLimit(1)
                }
            }
            Spacer(minLength: DS.Space.s2)
            switch trail {
            case .opens:  DSPushRowTrail()
            case .leaves: DSPushRowTrail(glyph: "arrow.up.right")
            case .flips:  EmptyView()
            }
        }
        .padding(.vertical, DS.Space.s2)
        .contentShape(Rectangle())
    }

    /// The avatar row seats the photo — identity earns the image. Every other
    /// row leads with a glyph on the app icon's tile.
    @ViewBuilder private var lead: some View {
        if avatarSeat {
            AvatarSeat(avatar: avatar, size: DS.Mark.tile)
        } else if let avatar {
            Image(uiImage: avatar)
                .resizable().scaledToFill()
                .frame(width: DS.Mark.tile, height: DS.Mark.tile)
                .clipShape(Circle())
        } else if let badge {
            SettingsTile(glyph: badge.symbol, tint: badge.color, bounce: bounce)
        }
    }
}

/// A setting's lead in the APP ICON's frame (prd §796): the squircle
/// `BridgeIcon` clips a brand mark to, at the same size and radius, holding a
/// glyph on the faint fill instead of a picture — so a settings row and an
/// app row read as one list with two kinds of mark. The glyph swaps in place
/// for a row that flips (Theme) and bounces once for a milestone (Data), as
/// the 26pt disc it replaces did.
private struct SettingsTile: View {
    let glyph: String
    var tint: Color = DS.textPrimary
    var bounce = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            // No tile behind the glyph (prd §1272).
            Image(systemName: glyph)
                .accessibilityHidden(true)
                .dsGlyph(.title, weight: .medium)
                .foregroundStyle(tint)
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace.downUp))
                .symbolEffect(.bounce, value: bounce)
        }
        .frame(width: DS.Mark.tile, height: DS.Mark.tile)
    }
}

/// The photo seat — the app's own face until a photo lands, the photo after.
/// Setting your picture is the most personal act on this screen, so the swap
/// is a card turn rather than a cross-fade: one 3D flip and one success tick,
/// the moment the seal hands the seat over. Only ever on the way IN — removing
/// a photo is an undo, and an undo doesn't get a flourish.
private struct AvatarSeat: View {
    let avatar: UIImage?
    let size: CGFloat
    @State private var spin: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let avatar {
                Image(uiImage: avatar)
                    .resizable().scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else {
                CasberiSeal(size: size)
            }
        }
        .rotation3DEffect(.degrees(spin), axis: (x: 0, y: 1, z: 0))
        .onChange(of: avatar != nil) { _, has in
            guard has else { return }
            DSHaptic.success()
            guard !reduceMotion else { return }
            withAnimation(DS.Motion.turn) { spin += 360 }
        }
    }
}

/// Tile press feedback — a slight settle, like the system's.
struct DSTileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(DS.Motion.standard, value: configuration.isPressed)
    }
}

