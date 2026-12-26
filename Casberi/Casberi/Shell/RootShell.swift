import SwiftUI
import SwiftData
import CoreSpotlight
import WidgetKit
import UIKit
import StoreKit

/// The shell (2026-07-13, drastic restructure: no tabs). `MainSurface` is the
/// one destination — a fixed chip header over a body that swaps between the
/// board (Pinned) and the feed. The composer is a FAB floating over it,
/// content scrolls under the floating stack. The phone frame from the
/// prototype is demo chrome and is dropped — the shell fills the device
/// (brief §7).
struct RootShell: View {
    @Environment(\.modelContext) private var modelContext
    @State private var bridges = BridgeStore()
    @State private var chrome = ShellChrome()
    /// Read-only, for the Mac window title (see the `onChange` below) — the
    /// feed's own scope, the same value the chip strip is bound to.
    /// Everything this WINDOW owns (multi-window, 2026-08-02) — navigation,
    /// the source filter and the pane's selection. `@State`, so a second
    /// window gets its own; see `SceneState` for why the `.shared` statics
    /// these replaced were deleted rather than kept as a convenience.
    @State private var sceneState = SceneState()
    private var filter: FeedFilter { sceneState.filter }
    /// THIS window's scene, read off the view's own UIWindow rather than
    /// asked of `UIApplication` (see `WindowSceneReader`).
    @State private var windowScene: UIWindowScene?
    /// Something is over the room — the keyboard walk stands down (see the
    /// `walkModalOpen` hand-off below). A property, not an expression in the
    /// modifier chain: six `||` operands there put `RootShell`'s body past
    /// the type-checker's limit the day the note sheet joined them.
    private var modalUp: Bool {
        chrome.noteOpen || deepLinkThing != nil
            || safeAsk != nil || !onboarded || ClaimReceived.shared.opened != nil
    }
    @State private var deepLinkThing: Thing?
    /// Open a thing by one of the shell's own doors — Spotlight,
    /// `casberi://thing/<id>`, the pane handing one back, `-openThing`. A
    /// NOTE OF YOURS opens on its page, as a row's tap does; the
    /// rest in the shell's sheet. Decided once, here, so a note whose lock
    /// comes off inside the sheet is not pulled out from under it.
    private func openFromShell(_ thing: Thing?) {
        guard let thing else { return }
        if thing.isLive { ActivitySeen.shared.mark(thing.id) }
        if FeedScreen.opensAsPage(thing) {
            chrome.editNote(thing.id, typing: false)
        } else {
            deepLinkThing = thing
        }
    }
    /// The claim link that opened the app, bound by name so the sheet
    /// audit can read its presentation.
    @Bindable private var claimReceived = ClaimReceived.shared
    /// A paired app's ask — the first waiting one, mounted here
    /// because the relay can ring on any screen.
    @State private var safeAsk: SafePeer.PendingAsk?
    @AppStorage("onboarded") private var onboarded = false
    /// Mirrors `DemoMode.isActive` so the standing demo mark appears and
    /// disappears with the mode — its layer is in `body`, beside the seat.
    /// Reads the SAME store `DemoMode` writes: under
    /// `-storeScratch` that is a per-process suite, so a harness run still
    /// shows its own mark while writing nothing into the person's defaults.
    @AppStorage("demo.mode.active", store: ScratchDefaults.standard)
    private var demoActive = false
    /// Set by the onboarding CTA, consumed by the cover's onDismiss: the
    /// catalog push must wait until the cover is fully DOWN. Pushing while
    /// the cover still stood raced its dismissal, and SwiftUI intermittently
    /// drops a navigationDestination push made under a presented cover — the
    /// same drop class as `-openSettings` at launch (audit 2026-07-13); the
    /// user saw it as "Browse the catalog sometimes doesn't work" (2026-07-17).
    @AppStorage("privacy.hidePreviews") private var hidePreviews = true
    @AppStorage("firstThingSaved") private var firstThingSaved = false
    /// The bar's teaching grace (2026-07-31). `AgentBar` rests COMPACT now —
    /// but a bar that has never been used should still say what it is once, so
    /// it wears its own name until the verb it names has been used on this
    /// device, then hugs its mark forever. Persisted, unlike the
    /// session-scoped `agentEverOpened` above: the words are a first-run
    /// explanation, and re-explaining on every cold launch is what made them
    /// permanent furniture in the first place.
    ///
    // `sources.everOpened` is DELETED: it spent the agent bar's
    // one-time teaching label, and both the bar and the label are gone.
    /// A drag is over the window and a drop would land (one flag per payload
    /// type `dropDestination` accepts) — drives `DropGlow`'s edge answer.
    @State private var dropTargetedURL = false
    @State private var dropTargetedText = false
    @Environment(\.scenePhase) private var scenePhase
    /// Apple's rating sheet, asked for from `askForRatingIfDue`.
    @Environment(\.requestReview) private var requestReview
    @State private var hasBeenActive = false
    /// **THE SHELL IS NOT BUILT FOR A SCENE CONNECTED IN THE BACKGROUND**
    /// (build 534's watchdog). False only on a background launch —
    /// see `BackgroundLaunch` for why that fact is read from the SCENE at this
    /// very line rather than stamped earlier in the app delegate (build 537
    /// tried the earlier stamp and blanked the Mac), and why building this tree
    /// at 16% CPU is an eight-second bill against a ten-second wall. It flips
    /// true on the first sign of a foreground and never flips back: a mount is
    /// the ordinary cold-launch build, one frame earlier than the person can
    /// see, and UNMOUNTING on background would be the root-invalidation hang all
    /// over again — the thing the privacy cover became a window to avoid.
    @State private var shellMounted = !BackgroundLaunch.isBackgroundLaunch
    /// Debounce for `handleActivation`'s two Mac launch-time doors — see its
    /// note. Distant past so the first activation always passes.
    @State private var lastActivation = Date.distantPast
    /// iPad (2026-07-25). The floating agent cluster lives in THIS ZStack,
    /// which is deliberately outside `MainSurface`'s safe-area insets (ruling
    /// 6 — the bar rides every screen this app can push, not just the feed),
    /// so it has to restate the shell's two columns itself to float clear of
    /// them. `PadShellInsets` is where that arithmetic lives.
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var shellWidth: CGFloat = 0
    private var padShell: PadShellInsets {
        // A PUSHED room (Apps, Settings, a bridge form) covers the detail
        // pane — the rail is outside the stack and survives, the pane is
        // inside it and doesn't. So the bar reserves the pane's space only
        // while the pane is actually on screen; otherwise it hangs left of
        // centre over a room that runs the full width beside the rail.
        PadShellInsets(regular: horizontalSizeClass == .regular,
                       width: shellWidth,
                       paneVisible: sceneState.route.path.isEmpty)
    }
    /// What the dock's seat goes back to, or nil while it is the face. A push
    /// pops (the Mac's). **On the phone the face is always the
    /// face**: every category is a stop in
    /// the walk, so nothing is a level in and nothing needs a ‹.
    private var seatBack: (() -> Void)? {
        if !sceneState.route.path.isEmpty { return { sceneState.route.goBack() } }
        return nil
    }

    /// A tab pressed: the place's own door, the one its tile and
    /// the face took before. The Feed's, pressed on the Feed, returns to the
    /// top (the face's rule); Library is Sources' place.
    private func openPlaceTab(_ tab: PlaceTab) {
        PlaceTab.open(tab, chrome: chrome, route: sceneState.route)
    }


    /// `-openRoom "<Source>"` scopes the feed to one source's room.
    ///
    /// Added 2026-08-27 with the Hegotá seat, and generally useful: a source
    /// room is reachable ONLY by tapping its chip, and a chip folded into a
    /// category sits two taps behind a venue switcher. No headless run
    /// can make either tap, so until now the only way to look at a room was by
    /// hand — which is how the Hegotá room reached a device drawing the
    /// prediction-market book with every static check green.
    ///
    /// Takes the real `Thing.source` string, never the catalog's display name
    /// (`RoomDoor`'s own distinction): the two differ wherever the catalog
    /// brands a seat more fully than its bridge stamps it, and the wrong one
    /// lands on a room that can never hold a row.
    @MainActor
    private func openRoomIfRequested() {
        guard let room = UserDefaults.standard.string(forKey: "openRoom"),
              !room.isEmpty else { return }
        NSLog("[Casberi] openRoom: %@", room)
        chrome.sourceRequest = room
        #if DEBUG
        // A room named like its dock category ("Wallet") resolves through the
        // category's venues, which are not listed yet at mount, so the first
        // request lands nowhere. Ask once more when they are; a repeat of a
        // request that already landed is a no-op (`go(to:)`'s same-source
        // guard).
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            NSLog("[Casberi] openRoom again: %@", room)
            chrome.sourceRequest = room
        }
        // `-openSection <raw>` lands on one of a wallet-family room's tiles
        // — the section raw value, set on every room that has it,
        // after the room has mounted, so a capture needs no tap.
        if let raw = UserDefaults.standard.string(forKey: "openSection"), !raw.isEmpty {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(4))
                NSLog("[Casberi] openSection: %@", raw)
                // A verb tile is never a page; the wallet family
                // has none since the four-tile changes.
                if let s = WalletSection(rawValue: raw) {
                    if PhoneHome.isOn, s != .home, room == CategoryFold.walletRoom {
                        // On the phone a Wallet page is opened from
                        // Home exactly as Home's own rows open it
                        // (`homeOpen`), never by asking for the room a second
                        // time: that walk is no person's, and a capture of it
                        // showed defects no tap could reach (2026-11-28).
                        chrome.openWalletPage(s, fromActivity: nil, keepingScope: true)
                    } else {
                        chrome.landWallet(on: s)
                    }
                }
                // `-watchedToken <id>`: which token `watchedToken` shows.
                if raw == WalletSection.watchedToken.rawValue {
                    chrome.watchedTokenID = UserDefaults.standard.string(forKey: "watchedToken")
                    NSLog("[Casberi] watchedToken: %@", chrome.watchedTokenID ?? "none")
                }
                // And a Tokens company pack, by its category name ("Work").
                if let s = TokensScope.all.first(where: { $0.category == raw }) { chrome.tokensScope = s }
                // Work's Coming up, for the room sweep.
                if let s = WorkScope(rawValue: raw), !s.isVerb { chrome.workScope = s }
                // Media's Play, Read and Subscriptions.
                if let s = MediaScope(rawValue: raw) { chrome.mediaScope = s }
            }
        }
        // `-serviceDoor "plan:<plan name>"` takes a service
        // door from wherever the launch stands (`ShellChrome.open`), the walk
        // a tap on "Subscription in Wallet", "What you pay" or a plan's
        // "Writes …" row makes: the other room, its Subscriptions tile, the
        // sheet. A capture has no tap.
        if let raw = UserDefaults.standard.string(forKey: "serviceDoor"), !raw.isEmpty {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(8))
                NSLog("[Casberi] serviceDoor: %@", raw)
                if raw.hasPrefix("plan:") {
                    chrome.open(.plan(Subscriptions.key(String(raw.dropFirst(5)))))
                }
            }
        }
        // `-roomScope "<room>|seat:<Name>"` picks an app in a merged room's
        // menu at launch, as `-walletScope` does for the Wallet, so the room
        // sweep can capture every app pick with no tap.
        if let raw = UserDefaults.standard.string(forKey: "roomScope"), !raw.isEmpty {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(4))
                let parts = raw.split(separator: "|", maxSplits: 1).map(String.init)
                guard parts.count == 2 else { return }
                NSLog("[Casberi] roomScope: %@", raw)
                chrome.mergedScope[parts[0]] = parts[1]
            }
        }
        // `-walletScope <address | seat:Name>` picks an account in the Wallet's
        // menu at launch, so an app pick is captured with no tap.
        if let raw = UserDefaults.standard.string(forKey: "walletScope"), !raw.isEmpty {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(4))
                NSLog("[Casberi] walletScope: %@", raw)
                chrome.walletScope = raw
            }
        }
        #endif
    }

    var body: some View {
        shell
            // Whose money the Wallet opens on is settled before the room
            // first draws, so a cold open reads once.
            .onAppear { WalletWhoseSwitch.applyLaunchChoice(chrome) }
    }

    private var shell: some View {
        shellPhaseAware
        // The agent is a full-screen ZStack layer now (docs/archive/agent-brief.md
        // ruling 3), rendered above in `shell`'s own ZStack — no more sheet.
        // A fresh composer open is a fresh answer conversation — drop the prior
        // transcript so one conversation's turns never bleed into the next
        // (ConversationModel). Follow-ups WITHIN this open carry context.
        // Anything raised over the shell owns the keyboard — see
        // `ShellChrome.canWalk`. A menu item holding a bare Return or ↓ would
        // take those keys away from a composer field, a tray, or a sheet's own
        // Escape otherwise. ONE expression over every presentation this view
        // owns, rather than a handler per flag each re-ORing the others.
        .onChange(of: modalUp, initial: true) { _, modal in
            chrome.walkModalOpen = modal
        }
        // THE LIVE ASK. `initial: true` for the sponsor sheet's
        // reason: an ask can be waiting before this view mounts.
        .onChange(of: SafePeer.state.asks.first?.id, initial: true) { _, _ in
            // The Mac carries no wallet: no ask rises there.
            safeAsk = WalletHere.isOn ? SafePeer.state.asks.first : nil
        }
        // The note sheet's two triggers — ONE modifier, because this
        // chain is at the type-checker's edge and two more tipped it over.
        .modifier(NoteSheetHooks(newNote: chrome.newNote, chrome: chrome))
        #if targetEnvironment(macCatalyst)
        // THE MAC'S OWN SWEEP CLOCK. Everywhere else, alarms ride
        // two doors: `WalletBackgroundRefresh`'s `BGAppRefreshTask`, and the
        // activation pass. Neither reaches a Mac that is simply LEFT OPEN.
        // BGTaskScheduler is nominally available under Catalyst and does not
        // run on a desk the way it does on a phone in a pocket; the activation
        // pass fires on focus-in, so it fires when you come BACK — and a Mac
        // app is characteristically never left. Somebody working in Casberi
        // all afternoon got exactly one sweep, at the moment they arrived,
        // which is the moment they least needed telling. A dispute deadline
        // that fell due at 2pm waited for tomorrow's cmd-tab.
        //
        // Re-running is safe by construction rather than by hope: `NotifySweep`
        // spends each plan against its own ledger, so a plan already announced
        // is dropped on every later pass — that is the same property the
        // activation door already relies on, since it and the background task
        // deliberately share one body.
        //
        // An hour matches `WalletBackgroundRefresh.schedule`'s own
        // `earliestBeginDate`, so the two platforms ask for the same cadence
        // and only the delivery differs.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60 * 60))
                guard !Task.isCancelled else { return }
                await WalletBackgroundRefresh.runNotifySweep()
            }
        }
        #endif
        #if targetEnvironment(macCatalyst)
        // The window title says where you are (Mac polish, 2026-07-28) — it
        // said "Casberi" always, which wastes the one piece of Mac chrome
        // that iPhone has no equivalent of. `filter.source` is the exact
        // value the chip strip is already bound to, so this can't drift
        // from what the feed is actually showing.
        .onChange(of: filter.source, initial: true) { _, _ in
            updateMacWindowTitle()
        }
        // The demo's mark is the window title, and the Casberi
        // menu's Exit Demo leaves it the way the pill's Exit did.
        .modifier(MacDemoWatch(demoActive: demoActive, exitRequest: chrome.demoExitRequest,
                               onTitle: updateMacWindowTitle, onExit: exitDemoFromMenu))
        #endif
        // The grammar is heard by a LEAF, not by this body (2026-09-06) —
        // `.sensoryFeedback(trigger:)` reads its counter wherever it is
        // attached, and on the shell that meant every buzz invalidated the
        // whole shell. See `DSHapticSink`.
        .background(DSHapticSink())
        // The icon's long press lands here (`QuickActions`).
        .modifier(QuickActionLanding(chrome: chrome))
        .environment(bridges)
        .environment(chrome)
        // Mac menu bar commands (2026-07-28) read `chrome` back through this
        // — see ShellChromeFocusedKey.
        .focusedSceneValue(\.shellChrome, chrome)
        // The three per-window stores, for screens (environment) and for the
        // menu bar (focused value — a command fires from outside every
        // window's hierarchy and must be told which window it meant).
        .environment(sceneState.route)
        .environment(sceneState.filter)
        .environment(sceneState.detail)
        .focusedSceneValue(\.sceneState, sceneState)
        .background(WindowSceneReader { scene in
            windowScene = scene
            applyMacWindowChrome(to: scene)
            ToastWindow.install(on: scene, chrome: chrome)
            #if DEBUG
            if PhoneTests.asked { PhoneTestsWindow.show(in: chrome, on: scene) }
            #endif
        })
        // The app-language override, applied to the whole tree: reading the
        // observable store here means picking a language repaints every `Text`
        // from its `.lproj` live, no relaunch (LanguageStore).
        .environment(\.locale, LanguageStore.shared.locale)
        // **Mode is the person's, on BOTH platforms (2026-09-22, user ruling —
        // reverses the Catalyst half of 2026-07-28).**
        //
        // Mac used to pass `nil` here so the window followed the SYSTEM'S
        // appearance, on the reasoning that a forced-dark window on a
        // light-mode Mac is the "doesn't feel native" gap Mac users notice
        // first. The line under it claimed the rest followed along for free:
        // "every `Color.adaptive` call reads the ACTUAL rendered
        // `userInterfaceStyle` trait already … so the whole app's color
        // system follows with no other change."
        //
        // That was true of every `Color.adaptive` token and FALSE of the one
        // that paints the page. `DS.themedPage` is not adaptive — it reads
        // `ThemeStore.shared.isLight` directly, because it also has to answer
        // for the background photo and the six chosen hues, which no trait
        // knows about. So the app had two sources of truth for "is it light",
        // and on a dark-appearance Mac with the app's Theme set to Light they
        // disagreed: the page painted LIGHT from the store while every word on
        // it resolved WHITE from the trait. Reported as "light mode is messed
        // up" — a settings screen of white text on a white page.
        //
        // Following the system was also quietly making the Theme row a dead
        // control on Mac: it moved the page and nothing else.
        //
        // The fix is one source of truth, and the person's own choice is the
        // one that wins — the same sentence on both platforms.
        .preferredColorScheme(
            ThemeStore.shared.isLight && ThemeStore.shared.backgroundPhoto == nil ? .light : .dark
        )
        // casberi:// deep links — widgets and App Intents route through these.
        // casberi://home|feed|account switch tabs; casberi://thing/latest opens
        // the newest thing's sheet (the widget-tap route).
        .onOpenURL { route($0) }
        .onAppear {
            // A paired Safe app can ring while the app is anywhere:
            // subscribe at launch when this phone holds a key. No key, no
            // relay socket — the peer never starts for a phone that signs
            // nothing.
            // The Mac carries no wallet: no peer there.
            if WalletHere.isOn { SafePeer.startIfNeeded { modelContext } }
            // Landing (2026-07-13, simplified 2026-07-20 — the Pinned board
            // retired, docs/archive/agent-brief.md rulings 11-12; reverted to
            // "always All" 2026-07-28 per user feedback — the Pinned board amendment
            // that persisted "wherever you left it" is undone). Deep links
            // and debug hooks below can still override this within the same
            // launch.
            // Honesty rule: if CasberiApp had to degrade the store open this
            // launch (SharedStore.containerWithFallback), say so once instead
            // of silently showing an empty/unsynced corpus.
            if let reason = SharedStore.degradeReason {
                chrome.flash(reason, tone: .failure, seconds: 4)
            }
            // Sync freshness (2026-07-28): CloudKit mirroring otherwise only
            // catches up on foreground — its silent push has nowhere to land
            // without a device token. This just asks for one; no alert/sound/
            // badge is requested and nothing is ever shown to the person
            // (Casberi never interrupts, by ruling) — it only lets a save on
            // another device reach this one sooner than the next launch.
            if SharedStore.cloudSyncActive {
                UIApplication.shared.registerForRemoteNotifications()
            }
            // Perf pass: log init→ready (first content appearance) once per
            // process. `ready` = this onAppear, i.e. the first frame's view tree
            // is assembled — read by scripts/perf.sh, not an in-app surface.
            // Always in DEBUG; in Release only under `-launchTimer YES`, so the
            // shipping build can be measured without ever logging for a real
            // person (see `LaunchClock.reports`).
            if !LaunchClock.didLog, LaunchClock.reports {
                LaunchClock.didLog = true
                let ms = Int(Date().timeIntervalSince(LaunchClock.start) * 1000)
                NSLog("[Casberi] launchTimer init→ready %dms", ms)
            }
            // The same instant, reported to MetricKit instead of the console —
            // so this number arrives from real devices in Release without
            // anybody holding one (docs/specs/perf-spec.md P0). OUTSIDE the
            // `LaunchClock.reports` gate on purpose: that gate exists so a
            // shipped build never LOGS for a real person, and a signpost is not
            // a log — it is the measurement the gate was blocking.
            AppSignposts.endLaunch()
            // Spotlight mirrors the store; launch reconciles (covers things
            // the share extension made while the app was closed). The fetch
            // reads the main-actor store, so it stays on the main actor — a
            // detached background task sharing this ModelContext races the
            // screens' own reads and crashes SwiftData. The CoreSpotlight
            // calls it makes are non-blocking, so this is cheap on main.
            Task { @MainActor in
                // Yield past the first frame (2026-07-24 perf): none of this
                // block is needed for the UI to function — Spotlight donation,
                // duplicate cleanup, and the one-time migrations are all
                // housekeeping. Letting the first paint land before this runs
                // on the main actor keeps cold launch snappy; it also widens
                // the gap before the dedupe delete (already crash-safe via the
                // KeyedThing value-keying) touches the store.
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
                // INTERRUPTIBLE, not shorter (PERF 2026-09-01, perf-spec
                // P5.4). Yielding past the first frame was only half the
                // answer: 400ms later is exactly when the person starts
                // scrolling, and until now each of these held the main actor
                // for a whole-corpus walk in one uninterruptible call. Each
                // one below is chunked with a `Task.yield()` between chunks
                // (`ImportCommit`'s shape), so the same total work becomes a
                // run of short blocks the run loop can draw between. Nothing
                // was truncated and no `fetchLimit` was added — a scan that
                // silently stops short is a different bug, not a fix.
                //
                // NOT MEASURED. No number has been taken before or after; the
                // claim here is structural (the work no longer runs in one
                // block), which is the only claim this change is entitled to
                // make until a scroll is sampled on the reference corpus.
                //
                // Every launch: Spotlight reconciles and CloudKit-merge
                // duplicates collapse (covers extension writes + sync merges).
                // BEHIND THE FIRST PAINT (2026-09-06, `FirstPaint`): nothing
                // here is visible, and on the main actor it queued the first
                // commit behind itself.
                await FirstPaint.painted()
                // EVERY LAUNCH, BEFORE THE DEDUPE (2026-09-08): the
                // rows of a seat that was RENAMED converge onto its current
                // name. This is deliberately NOT one of the migrations below —
                // see `SourceRename` for why a version-stamped one-shot could
                // not have been complete against a CloudKit-mirrored store, and
                // reached a device as a bare unfoldable chip wearing no mark.
                // Before the dedupe so an old-named row and its new-named twin,
                // which share a `sourceRef`, collapse in the same pass.
                SourceRename.sweep(context: modelContext)
                SourceRename.sweepSeats(bridges)
                // Voice notes under the retired "Voice" source converge onto
                // `You`, in the same every-launch shape.
                SourceRename.sweepVoice(context: modelContext)
                // A deleted key's "This phone (…)" name, left by builds that
                // never took it away.
                AddressBook.shared.forgetPhoneKeys(signer: SignerKey.address(), enclaveExists: SafeEnclaveKey.exists)
                // Round-ups' old counts become owed, once.
                RoundUpsPot.migrate()
                // Work, Day and Notes as stored names, once (the six
                // categories, 2026-12-05).
                SourceRename.migrateCategoryNames()
                // Markets' sweeps (Stocktwits into Markets, coin converge, dead
                // logos, removed alerts) went with Markets; its
                // rows go through `sweepRetiredSeats` below.
                // The seats deleted 2026-10-01: their rows, seat
                // records, address-book tags, defaults and devnet keys.
                SourceRename.sweepRetiredSeats(context: modelContext, store: bridges)
                // What the ask left behind (2026-10-01): its defaults, the MCP
                // pairing token, and any MCP save request still in the store.
                SourceRename.sweepRetiredAsk(context: modelContext)
                // The spend limit's key and plans, once.
                YourAccountKey.forgetSpendLimit()
                // What an unfollowed wallet or Safe left behind:
                // the unwatched queue, and every detected Safe no follow
                // reaches any more, with its rows and its tracked queue.
                FollowPrune.sweepUnfollowed(context: modelContext)
                // The faces of the people who hold an address,
                // from the map the last index build kept: a fetch per card.
                HolderPhotos.shared.warm(context: modelContext)
                // A zk.money claim secret whose row is gone leaves this
                // device's Keychain. One fetch per kept secret: a
                // handful at most.
                var liveClaims = Set<UUID>()
                for id in ZkMoneyClaims.keptIDs
                where (try? modelContext.fetchCount(FetchDescriptor<Thing>(predicate: #Predicate { $0.id == id }))) ?? 1 > 0 {
                    liveClaims.insert(id)
                }
                ZkMoneyClaims.prune(keeping: liveClaims)
                // Every voice note's length, and a few notes' words read back
                // with their times. Its own task: a read is seconds
                // of on-device work, and nothing below waits on it.
                let voiceContext = modelContext
                Task { @MainActor in await VoiceHeal.run(context: voiceContext) }
                #if DEBUG
                // `[wall]` because these now yield: the figure is elapsed
                // time across the suspensions, not main-actor time held, and
                // it is NOT comparable with the pre-2026-09-01 numbers in
                // each run's own `perf.txt` under the old label. Expect it
                // to read HIGHER while the thing it measures gets better —
                // which is exactly the misreading a renamed label prevents.
                await LaunchPerf.timeAsync("SpotlightIndex.reindexAll[wall]") {
                    await SpotlightIndex.reindexAll(context: modelContext)
                }
                await LaunchPerf.timeAsync("SyncReconcile.dedupe[wall]") {
                    await SyncReconcile.dedupeBySourceRef(context: modelContext)
                }
                #else
                await SpotlightIndex.reindexAll(context: modelContext)
                await SyncReconcile.dedupeBySourceRef(context: modelContext)
                #endif
                // The pages search makes, in Spotlight,
                // once a day: the people you deal with and the apps you have.
                if !SpotlightIndex.pagesFresh {
                    let people = ContactIndexSources.rebuild(context: modelContext)
                    SpotlightIndex.indexPages(people: people,
                                              apps: bridges.bridges.filter { $0.status != .paused }.map(\.name))
                }

                // One-time migrations run once per install (bump the version
                // when adding one) — steady-state launches skip the scans.
                let migrationsKey = "migrations.version"
                let migrationsCurrent = 10
                let migrationsStored = UserDefaults.standard.integer(forKey: migrationsKey)
                if migrationsStored < migrationsCurrent {
                    if migrationsStored < 1 {
                        // Migration v1 also purged sample things left by the retired
                        // demo-seed path; `Thing.isSample` is gone now (nothing set it
                        // true, and every container that reached v1 already purged),
                        // so lightweight migration simply drops the column.
                        // The 2026-07-06 rename that moved voice notes from
                        // "You" to "Voice" is DELETED: the name is
                        // retired and `SourceRename.sweepVoice` moves them back
                        // at every launch. Left here, it would undo that sweep
                        // on a fresh install's first launch.
                        // One-time move (2026-07-07): voice audio used to live as
                        // loose files keyed by sourceRef; it belongs in the store
                        // so sync carries it. Load each file in, then remove it.
                        //
                        // CHUNKED (PERF 2026-09-01): the only unqualified fetch
                        // in this block — `kind` is a transformable-backed
                        // column this file has no `#Predicate` precedent for,
                        // so the filter is in Swift and the walk is the whole
                        // corpus. It also does file I/O per row, which is the
                        // one thing here that is genuinely slow rather than
                        // merely numerous. Same rows, same files, same moves;
                        // only the walk is sliced. Liveness: `voiceThings` is
                        // now held across yields, so each row is re-checked
                        // inside its chunk before `kind`/`audio`/`sourceRef`
                        // are read (corollary 6).
                        let voiceThings = (try? modelContext.fetch(FetchDescriptor<Thing>())) ?? []
                        var v = 0
                        while v < voiceThings.count {
                            let end = min(v + 500, voiceThings.count)
                            for n in v..<end where voiceThings[n].isLive {
                                let thing = voiceThings[n]
                                guard thing.kind == .voice, thing.audio == nil,
                                      let ref = thing.sourceRef,
                                      let url = VoiceCapture.audioURL(for: ref),
                                      let data = try? Data(contentsOf: url) else { continue }
                                thing.audio = data
                                try? FileManager.default.removeItem(at: url)
                            }
                            v = end
                            if v < voiceThings.count { await Task.yield() }
                        }
                        // One-time retitle (2026-07-07): early screenshot ingests
                        // carried the timestamp in the title — pure noise.
                        let noisy = (try? modelContext.fetch(FetchDescriptor<Thing>(
                            predicate: #Predicate { $0.title.starts(with: "Screenshot · ") }
                        ))) ?? []
                        for thing in noisy { thing.title = "Screenshot"; thing.embedding = nil }
                    }
                    // MIGRATION v2 IS GONE (2026-12-05): it cleared a bad
                    // cover off every Apple Music row, and Apple Music left
                    // the catalogue; `SourceRename.sweepRetiredSeats` drops
                    // those rows at every launch.
                    // MIGRATION v3 IS GONE, AND ITS ABSENCE IS THE FIX (2026-09-08) — the second of this family, and the
                    // one that also moved a ref. It renamed the token-watch
                    // seat's rows from "Dexscreener" to "Tokens" and rewrote
                    // their `dexscreener:` ref prefix to `tokens:`, once per
                    // install. The finding below applies unchanged: the store
                    // mirrors to CloudKit, so a row that arrives after the
                    // stamp is written keeps BOTH old strings forever. The
                    // source half read as the renamed seat's own symptom (no seat, so no
                    // fold and no mark); the ref half is worse, because it
                    // renders perfectly — `TokenWatch.add`'s already-watching
                    // guard misses the row and the same coin lands a SECOND
                    // time. `Corpus.renamedSources` carries the prefix pair now
                    // and `SourceRename.sweep` above rewrites both at EVERY
                    // launch. `migrationsCurrent` stays 9, for the same reason.
                    if migrationsStored < 5 {
                        // One-time re-write (2026-08-02): keychain
                        // accessibility is fixed when an item is ADDED, so keys
                        // stored by an earlier build keep the old
                        // backup-restorable policy until they're written again —
                        // which, for a key you paste once, is never.
                        _ = TokenVault.migrateToDeviceOnly()
                    }
                    if migrationsStored < 6 {
                        // One-time re-source (2026-08-11, `SafeBridge`'s own
                        // top-of-file doc) — the Dexscreener→Tokens rename's
                        // shape, minus the ref rewrite: every already-landed
                        // Safe row carries a `wallet:safe*` ref that never
                        // changed, so only `.source` moves, from "Wallet" to
                        // `SafeBridge.sourceName`. Fetched by the plain,
                        // well-worn `source ==` equality and filtered on the
                        // ref prefix IN SWIFT rather than inside the
                        // predicate — `sourceRef` is optional, and this file
                        // has no precedent combining `?? ""` with
                        // `.starts(with:)` inside a `#Predicate`; a one-time
                        // migration is exactly the wrong place to be the
                        // first to find out that combination traps.
                        let wallet = (try? modelContext.fetch(FetchDescriptor<Thing>(
                            predicate: #Predicate { $0.source == "Wallet" }
                        ))) ?? []
                        for thing in wallet where thing.sourceRef?.hasPrefix("wallet:safe") == true {
                            thing.source = SafeBridge.sourceName
                        }
                    }
                    if migrationsStored < 7 {
                        // One-time sweep (2026-08-28) — the demo rows that
                        // outlived every exit. Four families landed under real
                        // namespaces and were never added to
                        // `DemoSeedAll.refPrefixes`, so `clear` walked past
                        // them: CardPointers' four offers, a keystore's keys, and
                        // the wallet's three reconciling deadlines. Reported
                        // as a NEW install showing CardPointers offers for a
                        // seat that had never been connected — which is the
                        // CloudKit half of the bug, since the store mirrors
                        // and a fresh install pulls the orphans back out of
                        // the zone looking exactly like real synced rows. No
                        // door existed to remove them: a seat that was never
                        // connected offers no Disconnect.
                        //
                        // It also sweeps the shapes the demo USED to write and
                        // no longer does — `refPrefixes` has only ever known
                        // the current spelling, so every rename (Radicle's
                        // measured repository id, `DemoCorpus`'s wallet rows)
                        // orphaned whatever the previous build had landed.
                        //
                        // Fixing the prefix list alone reaches nothing already
                        // landed, so this is the repair for devices that have
                        // them today. It refuses while a demo is live.
                        _ = await DemoSeedAll.sweepEscapedRows(modelContext)
                    }
                    if migrationsStored < 8 {
                        // One-time removal (2026-09-04): the HomeKit bridge is
                        // gone. App Review rejected 1.0.11 under guideline
                        // 2.5.1 — the HomeKit entitlement is for apps whose
                        // purpose is home automation, and Casberi only ever
                        // read accessory names and reachability into its
                        // search index. The entitlement, the framework and the
                        // catalog seat went with it.
                        //
                        // The ROWS have to go too, and not merely because they
                        // are tidy to remove: nothing will ever refresh them
                        // again. Every HomeKit row is pure LIVE STATE — the
                        // ingest re-read reachability on each foreground and
                        // reconciled unpaired accessories away — so a row left
                        // behind is a lock that says "Reachable" forever,
                        // which is the fake status in the one place
                        // somebody might act on it. A stale row is worse here
                        // than for any activity bridge.
                        //
                        // Deleted by SOURCE, which also takes the demo's three
                        // `demo:homekit:` rows (they land under the same
                        // source). `.accessory` stays a `ThingKind`: an enum
                        // case removed from a persisted attribute cannot
                        // decode a row that a device still on 1.0.11, or the
                        // iCloud zone, hands back mid-purge.
                        //
                        // The delete MIRRORS, which is the point — it clears
                        // the rows off every device rather than leaving each
                        // one to be swept whenever it next updates. A device
                        // still on an older build will re-land them until it
                        // updates too; that is self-limiting and preferable to
                        // leaving them.
                        let accessories = (try? modelContext.fetch(FetchDescriptor<Thing>(
                            predicate: #Predicate { $0.source == "HomeKit" }
                        ))) ?? []
                        var gone: [UUID] = []
                        for thing in accessories where thing.isLive {
                            gone.append(thing.id)
                            modelContext.delete(thing)
                        }
                        if !gone.isEmpty { SpotlightIndex.remove(ids: gone) }
                        // The seat itself. Without this the Apps screen keeps a
                        // connected row for an offer the catalog no longer
                        // lists — a dead control that opens nothing.
                        bridges.remove("homekit")
                    }
                    // MIGRATION v9 IS GONE, AND ITS ABSENCE IS THE FIX (2026-09-08). It renamed the two ethrex seats'
                    // rows exactly once per install, which is the wrong
                    // shape for a store that mirrors to CloudKit: every row that
                    // arrived after the stamp was written kept the old name
                    // forever, resolved to no seat, and drew as a bare chip with
                    // no mark. `SourceRename.sweep` above does the same work off
                    // `Corpus.renamedSources` at EVERY launch, so a straggler is
                    // caught whenever it lands. `migrationsCurrent` stays 9 on
                    // purpose — the stamp is a stored value on real devices, and
                    // nothing is gained by moving it.
                    if migrationsStored < 10 {
                        // One-time removal (2026-12-10): the dev corpus a DEBUG
                        // build poured into a REAL store before `seedsDemoData`
                        // was held to the simulator and scratch runs. Its rows
                        // mirrored through iCloud, so every device carries them;
                        // deleting through the context tombstones them there
                        // too. Refuses while a demo is live or this install
                        // seeds on purpose (a dev simulator).
                        if !DemoMode.isActive && !DemoState.seedsDemoData {
                            let corpus = DemoCorpus.clear(modelContext)
                            let seeded = DemoSeedAll.clear(modelContext)
                            NSLog("[Casberi] devFixtureSweep: corpus=%d seeded=%d", corpus, seeded)
                        }
                    }
                    modelContext.saveHonestly()
                    UserDefaults.standard.set(migrationsCurrent, forKey: migrationsKey)
                }
            }
            #if DEBUG
            // The launch-arg connect-and-sync probes (-chatgptImport,
            // -tokenBridge, -fcName, -bskyHandle, -rssFeed) share one shape —
            // one dispatch table in ProbeHooks.
            ProbeHooks.runAll(context: modelContext)
            #endif
            #if DEBUG
            // `-seatAttention "<App>"` — mark an app's seat broken, adding the
            // seat first if it has none, so Home's reconnect rows
            // and the empty screen's door can be seen without a real key going
            // bad. Here, not in `ProbeHooks`, for `-demoEnter`'s reason: it
            // needs THE live `BridgeStore` — a second instance's write is
            // saved over by the first mutation of this one. The status line is
            // not `BridgeHealth`'s own, whose reconcile clears only its own.
            if let name = UserDefaults.standard.string(forKey: "seatAttention"), !name.isEmpty {
                let id = TokenBridge(rawValue: name)?.bridgeID ?? name.lowercased()
                if !bridges.bridges.contains(where: { $0.name == name }) {
                    bridges.registerConnected(id: id, name: name, proof: "Seeded")
                }
                let seatID = bridges.bridges.first { $0.name == name }?.id ?? id
                bridges.markAttention(seatID, statusLine: "Seeded break (-seatAttention)")
                NSLog("seatAttention: %@ marked", name)
            }
            #endif
            #if DEBUG
            // `-demoEnter YES` — enter the demo headlessly, without walking
            // onboarding, for the screenshot pipeline and the screen-audit
            // skill (2026-08-07). Lives HERE rather than in `ProbeHooks`
            // because `DemoMode.begin` needs a `BridgeStore`, which that
            // file's dispatch table doesn't carry — every hook there gets
            // only `(String, ModelContext)`. Pours immediately rather than
            // waiting for the next activation, so one launch is enough.
            if UserDefaults.standard.bool(forKey: "demoEnter") {
                DemoMode.begin(store: bridges)
                Task { @MainActor in
                    await DemoMode.pourIfNeeded(context: modelContext)
                    // The activation's own re-stamp returns at once while
                    // this pour holds `pouring`, so date the store here (#292).
                    await DemoMode.restampIfStale(context: modelContext)
                    NSLog("[Casberi] demoEnter: ready")
                }
            }
            // `-demoExit <s>` — take the pill's Exit after a delay, so where
            // leaving lands can be seen with no tap.
            let demoExitDelay = UserDefaults.standard.double(forKey: "demoExit")
            if demoExitDelay > 0 {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(demoExitDelay))
                    DemoLeave.run(context: modelContext, store: bridges, route: sceneState.route,
                                  filter: sceneState.filter, chrome: chrome)
                    try? await Task.sleep(for: .seconds(2))
                    NSLog("[Casberi] demoExit: source=%@ sheet=%@", sceneState.filter.source,
                          String(describing: sceneState.route.sheet))
                }
            }
            // `-demoProbe YES` — one NSLog per fact, the `-todayProbe`
            // truncation lesson (a joined multi-line message gets cut by the
            // log reader). Waits a beat so a `-demoEnter` on the SAME launch
            // has landed its rows first.
            // `-demoCensus YES` — every surface, one launch, over the poured
            // demo (see `Shell/DemoCensus.swift`). Lives beside `-demoEnter`
            // for its reason: it needs the `BridgeStore`.
            if UserDefaults.standard.bool(forKey: "demoCensus") {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(3))
                    await DemoCensus.run(context: modelContext, store: bridges)
                }
            }
            if UserDefaults.standard.bool(forKey: "demoProbe") {
                Task { @MainActor in
                    // WAIT FOR THE POUR, NOT FOR THREE SECONDS (2026-09-06).
                    // The count was read at a fixed 3s, and on the Mac the
                    // pour is still landing then — `verify-mac.sh`'s ≥250
                    // gate read 276, 180 and 84 on three runs of the same
                    // seed, and failed two of them. `DemoMode.pourOutstanding`
                    // is the app's own answer to "is it done"; the ceiling is
                    // for a pour that never finishes, which is a real failure
                    // this should then report as a low count rather than hang.
                    try? await Task.sleep(for: .seconds(3))
                    var waited = 0
                    while DemoMode.pourOutstanding, waited < 90 {
                        try? await Task.sleep(for: .seconds(1))
                        waited += 1
                    }
                    let count = (try? modelContext.fetchCount(FetchDescriptor<Thing>())) ?? 0
                    NSLog("[Casberi] demoProbe| active=%@ hasSeen=%@ pending=%@ things=%d",
                          DemoMode.isActive ? "YES" : "NO",
                          DemoMode.hasSeen ? "YES" : "NO",
                          UserDefaults.standard.bool(forKey: "demo.mode.pourPending") ? "YES" : "NO",
                          count)
                    NSLog("[Casberi] demoProbe| seats=%d", bridges.bridges.count)
                }
            }
            #endif
            // Debug hook: `simctl launch ... -deeplink casberi://feed` lands in
            // UserDefaults; routes without the system open-in dialog.
            #if DEBUG
            NSLog("[Casberi] On-device model: %@", OnDeviceModel.availabilityLine)
            // `-claimLinkOpen eth|usdc|empty|base|setup|own`: the sheet a
            // claim link opening the app raises, over made-up balances.
            if let kind = UserDefaults.standard.string(forKey: "claimLinkOpen"), !kind.isEmpty {
                UserDefaults.standard.removeObject(forKey: "claimLinkOpen")
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(2))
                    ClaimReceived.shared.sample(kind)
                }
            }
            if let raw = UserDefaults.standard.string(forKey: "deeplink"),
               let url = URL(string: raw) {
                UserDefaults.standard.removeObject(forKey: "deeplink")
                route(url)
            }
            // `-saveLink "<url>"` keeps a link exactly as a paste would
            // (`Capture.thing(from:)`, source You) — a headless way to land a
            // YouTube link for the in-sheet player. Once per URL.
            if let raw = UserDefaults.standard.string(forKey: "saveLink"), !raw.isEmpty,
               let thing = Capture.thing(from: raw) {
                let content = thing.content
                var d = FetchDescriptor<Thing>(predicate: #Predicate { $0.content == content })
                d.fetchLimit = 1
                if ((try? modelContext.fetch(d)) ?? []).isEmpty || ZkMoneyLink.scrub(raw).secrets.first != nil {
                    modelContext.insert(thing)
                    if thing.kind == .link { ZkMoneyClaims.commit(thing) }
                    modelContext.saveHonestly()
                }
                NSLog("[Casberi] saveLink: %@ (%@)", thing.title, content)
            }
            // `-openThing "<title prefix>"` opens the newest thing whose title
            // starts with the prefix — the sheet-by-content route for headless
            // sheet checks (a UUID changes every install; a title doesn't).
            if let prefix = UserDefaults.standard.string(forKey: "openThing"),
               !prefix.isEmpty {
                let all = (try? modelContext.fetch(FetchDescriptor<Thing>(
                    sortBy: [SortDescriptor(\.capturedAt, order: .reverse)]
                ))) ?? []
                let match = all.first { $0.title.hasPrefix(prefix) }
                // On iPad the pane is where a thing opens, so the hook has to
                // go there too — otherwise the probe verifies a route no tap
                // takes. It waits on the shell's first layout rather than a
                // magic delay: `paneActive` is written by `MainSurface` from
                // its own measured width, so before the first geometry pass
                // it reads false in a way that means "not measured", not "no
                // pane" — and the hook would take the sheet on a device that
                // has one.
                // `-openThingDelay <s>` re-fetches after a wait instead of
                // using the mount-time `all` above (2026-08-14). The fetch
                // above runs BEFORE any async seed lands, so pairing
                // `-openThing` with `-demoEnter` in ONE launch always logged
                // "no match" — and on the Mac the usual two-launch answer is
                // unavailable, because `-storeScratch` keys its directory to
                // the process id, so the second launch opens an empty store.
                // Used by scripts/mac-appstore-capture.sh so a source room's
                // detail pane shows that room's own thing rather than the
                // newest thing overall. The zero-delay path below is
                // deliberately left exactly as it was.
                let openDelay = UserDefaults.standard.double(forKey: "openThingDelay")
                if openDelay > 0 {
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(openDelay))
                        await sceneState.detail.awaitLayout()
                        let late = (try? modelContext.fetch(FetchDescriptor<Thing>(
                            sortBy: [SortDescriptor(\.capturedAt, order: .reverse)]
                        ))) ?? []
                        guard let hit = late.first(where: { $0.title.hasPrefix(prefix) }),
                              hit.isLive else {
                            NSLog("[Casberi] openThing: no match for %@ (after %.1fs)",
                                  prefix, openDelay)
                            return
                        }
                        let inPane = sceneState.detail.present(hit)
                        if !inPane { openFromShell(hit) }
                        NSLog("[Casberi] openThing: %@ (%@)", hit.title,
                              inPane ? "pane" : "sheet")
                    }
                } else {
                Task { @MainActor in
                    await sceneState.detail.awaitLayout()
                    guard let match, match.isLive else {
                        NSLog("[Casberi] openThing: no match for %@", prefix)
                        return
                    }
                    let inPane = sceneState.detail.present(match)
                    if !inPane { openFromShell(match) }
                    NSLog("[Casberi] openThing: %@ (%@)", match.title,
                          inPane ? "pane" : "sheet")
                }
                }
            }
            // `-openSettings YES` lands on the Accounts screen's Settings
            // section (it pushed a Settings screen before). Lives HERE, not a screen's
            // own onAppear — content-first landing is now the ONLY landing
            // (the Pinned board it used to have to out-race retired
            // 2026-07-20), so there's only ever one surface to time against.
            // This onAppear runs after the whole tree mounts — same proven
            // timing as the `-deeplink` hook above.
            // Settings is its own screen again (a section of
            // Accounts for a while before that), so the hook presents it outright;
            // `-openAddresses YES` is the same shape one word over.
            // Settings is Casberi's own page again (the apps
            // are their own door, Apps), so `-accountDetail`, read in
            // `SettingsRows`, stands on the screen this presents.
            // `-openTray YES` / `-traySearch "<words>"`: Search is Library's
            // field, so the hooks that raised the tray present
            // Library; `LibrarySearch` focuses the field and types.
            if UserDefaults.standard.bool(forKey: "openTray")
                || UserDefaults.standard.string(forKey: "traySearch") != nil {
                sceneState.route.present(.casberi)
            }
            if UserDefaults.standard.bool(forKey: "openSettings") {
                // Settings are on the Account page.
                // `-openDelay <s>` (DEBUG) holds this and `-openRoom` until a
                // demo poured in the same launch has landed: the Mac's store
                // captures pour into a fresh scratch store every launch, and a
                // screen opened at mount reads it empty.
                let wait = UserDefaults.standard.double(forKey: "openDelay")
                if wait > 0 {
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(wait))
                        chrome.openSettings()
                    }
                } else {
                    chrome.openSettings()
                }
            }
            // `-openSafe YES` — the Safe screen itself, for
            // `-pairVerifyProbe` and `-safeSignPreview`: Safe's catalogue door
            // leads to the Wallet, and its own screen opens only once connected.
            // `-ownNode "<chainId>|<url>"|clear`: check an address
            // as the Nodes page does and keep it only if it answers for that
            // chain; `clear` forgets every address.
            if let spec = UserDefaults.standard.string(forKey: "ownNode"), !spec.isEmpty {
                if spec == "clear" {
                    OwnNodeStore.save(OwnNode.Settings())
                    NSLog("[Casberi] ownNode: cleared")
                } else {
                    let parts = spec.split(separator: "|", maxSplits: 1).map(String.init)
                    if parts.count == 2, let chain = Int(parts[0]) {
                        Task {
                            let (verdict, url) = await OwnNodeStore.check(parts[1], chainId: chain)
                            var s = OwnNodeStore.settings
                            if case .answers = verdict, let url { s.nodes[String(chain)] = url; OwnNodeStore.save(s) }
                            NSLog("[Casberi] ownNode: %@ → %@", parts[1], OwnNode.words(verdict, network: String(chain), expected: chain).text)
                        }
                    }
                }
            }
            if UserDefaults.standard.bool(forKey: "openSafe") {
                sceneState.route.pushBridge(.safe)
                NSLog("[Casberi] openSafe: pushed")
            }
            // `-openAddresses YES` lands on Library › Contacts, the Contacts
            // app's page since Library's box was deleted (2026-10-30).
            if UserDefaults.standard.bool(forKey: "openAddresses") {
                // `-contactsQuery "<words>"` lands with the search typed.
                // Pushed straight, as `-openReach` presents its page: the
                // landing it set waited for Apps' page, which this launch
                // never mounts, so the hook stood on Home (2026-12-05).
                sceneState.route.push(.contacts(UserDefaults.standard.string(forKey: "contactsQuery") ?? ""))
                NSLog("[Casberi] openAddresses: pushed")
            }
            // `-openReach YES` — the reach screen, the same shape.
            // `-seedReceipts YES` records a week's worth of receipts through
            // the ledger's own recorder first, one host of them undeclared, so
            // the merged rows and the finding can be seen on a fresh install.
            if UserDefaults.standard.bool(forKey: "seedReceipts") {
                for (host, count) in [("api.zerion.io", 214), ("api.web3.bio", 88),
                                      ("api.stripe.com", 41), ("api.anthropic.com", 3),
                                      ("tracker.example.net", 2)] {
                    for _ in 0..<count { NetworkLedger.shared.record(host: host) }
                }
                NSLog("seedReceipts| \(NetworkLedger.shared.snapshot().count) hosts")
            }
            if UserDefaults.standard.bool(forKey: "openReach") {
                sceneState.route.present(.reach)
            }
            // `-openRoom "<Source>"` scopes the feed to one source's room.
            // Extracted to a method rather than inlined: adding it inline tipped
            // this already-enormous view expression past the type-checker's
            // budget ("unable to type-check this expression in reasonable
            // time"), which is a compile FAILURE rather than a slow build.
            if UserDefaults.standard.double(forKey: "openDelay") > 0 {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(UserDefaults.standard.double(forKey: "openDelay")))
                    openRoomIfRequested()
                }
            } else {
                openRoomIfRequested()
            }
            // **`-openSources` IS DELETED with the folder it opened,
            // and `-openAddressBook` went with the screen.** Both
            // sides of a rebase conflict landed on main unresolved — the
            // markers shipped, so `main` could not build. Resolved here the way
            // both rulings say: neither hook exists, so neither block does.
            // `-openAppsDelay <s>` pushes the store after a delay — records
            // "tapping the grid door" (the zoom plays on the real push path).
            let appsDelay = UserDefaults.standard.double(forKey: "openAppsDelay")
            if appsDelay > 0 {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(appsDelay))
                    withAnimation(DS.Motion.standard) { sceneState.route.present(.apps) }
                }
            }
            // `-rainPulse <s>` bumps the refresh pulse after a delay — plays
            // the pull-to-refresh delight (avatar spin + the tile shower)
            // without a gesture, for headless verification and screen
            // recordings. **It was `-berryPulse` until (2026-09-08)**
            // — grep that name in anything written before today; the shower
            // has rained no berries since the rain became app tiles, and the app's mark is an
            // octopus rather than a berry in the first place.
            let rainDelay = UserDefaults.standard.double(forKey: "rainPulse")
            if rainDelay > 0 {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(rainDelay))
                    // The roster a real All-feed pull would set.
                    // On a device with nothing connected this is EMPTY, which
                    // now deals nothing rather than berries — that is
                    // the honest reading (no source was asked), and it is why
                    // the log says the count.
                    let roster = BridgeRefresh.roster(store: bridges)
                    chrome.rain(sources: roster)
                    NSLog("[Casberi] rainPulse: dealt \(roster.count) tiles")
                }
            }
            // `-leadCycleProbe <s>`: after the delay, LAND one
            // Trello-sourced thing so its row appears while you look (the
            // lead turns to the Work glyph and back), then three seconds later
            // MOVE its title in place (the second cycle). Both NSLog. The
            // source needs a dock category ("You" has none and would not turn)
            // and must land as ONE row: Calendar was tried first and folded
            // with the demo's other events, and a fold's lead never
            // cycles.
            let cycleDelay = UserDefaults.standard.double(forKey: "leadCycleProbe")
            if cycleDelay > 0 {
                Task { @MainActor in
                    // Earlier runs' probe rows go first: three on one day
                    // grouped, and a grouped lead never turns (a grouped row's trap).
                    clearLeadCycleProbes(in: modelContext)
                    try? await Task.sleep(for: .seconds(cycleDelay))
                    // `-leadCycleFace YES`: land a Slack message
                    // from a PERSON, whose lead rests on the sender's initial
                    // and turns to Slack's mark and back; the Trello row rests
                    // on its own mark and turns to Work's glyph. Both in Work.
                    let face = UserDefaults.standard.bool(forKey: "leadCycleFace")
                    let probe = Thing(kind: .note, title: "Lead cycle probe",
                                      content: "", source: face ? "Slack" : "Trello",
                                      sourceRef: "leadCycleProbe:\(Date.now.timeIntervalSince1970)")
                    if face { probe.authorHandle = "Ana Ruiz" }
                    modelContext.insert(probe)
                    try? modelContext.save()
                    NSLog("[Casberi] leadCycle: landed \(probe.id)")
                    // After the landing's cycle has come back (about 2.7s),
                    // so the move turns it a second time rather than being
                    // swallowed by the first: one cycle, never a switch.
                    try? await Task.sleep(for: .seconds(4))
                    probe.title = "Lead cycle probe · moved"
                    try? modelContext.save()
                    NSLog("[Casberi] leadCycle: moved \(probe.id)")
                }
            }
            // `-groupProbe YES` — is the REAL app-group container reachable and
            // writable (scripts/verify-mac.sh). The check 22 Mac builds needed
            // and no gate had.
            //
            // Every Mac build ever shipped fell all the way down
            // `containerWithFallback`'s ladder to the EPHEMERAL in-memory store,
            // because the container was asked for by the unprefixed group id
            // that macOS does not grant (see `SharedStore.containerGroupID`).
            // Nothing a Mac user saved survived a relaunch. It was invisible
            // from outside — the app launches, paints, and behaves normally for
            // one session — and no gate could see it either, because
            // `verify-mac.sh` launches EVERY run with `-storeScratch YES`,
            // which opens a store at a temp path and never touches the group
            // container at all.
            //
            // So this probe deliberately runs ALONGSIDE `-storeScratch`, rather
            // than the gate dropping that flag: an un-scratched DEBUG launch
            // would open the REAL corpus of whoever is running the harness and
            // forward-migrate it (the whole reason `-storeScratch` exists), and
            // a check that endangers the daily driver's data is not one anybody
            // will keep running. The group id and its URL are independent of
            // which store file is opened, so probing them under scratch is both
            // safe and faithful: hand `containerURL` an id the sandbox never
            // granted and the write below fails, which is exactly the bug.
            //
            // Writes and deletes one empty file, so it proves the grant rather
            // than inferring it from a path that merely looks right — the whole
            // trap here is that the wrong path looks perfectly real until
            // something tries to write to it.
            if UserDefaults.standard.bool(forKey: "groupProbe") {
                let id = SharedStore.containerGroupID
                let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
                var writable = false
                if let url {
                    let probe = url.appendingPathComponent(".casberi-groupProbe")
                    writable = ((try? Data().write(to: probe)) != nil)
                    try? FileManager.default.removeItem(at: probe)
                }
                NSLog("[Casberi] groupProbe| id=%@ writable=%@ url=%@",
                      id, writable ? "YES" : "NO", url?.path ?? "nil")
            }
            // Debug hook (the Mac harness's screenshot, scripts/verify-mac.sh):
            // `-macSnapshot <name>` renders the key window as <name>.png after
            // `-snapshotDelay <s>` (default 4s) and NSLogs the full path for
            // the script to copy out. Exists because the Mac has no
            // `simctl io screenshot`, and `screencapture` needs a Screen
            // Recording grant a headless nightly can't click through — an app
            // rendering its own window needs no permission at all.
            //
            // It writes into the APP GROUP container, and that is load-bearing
            // rather than tidiness. The obvious home is
            // `FileManager.default.temporaryDirectory` — inside
            // `~/Library/Containers/com.casberi.app/Data`, which macOS TCC
            // protects as app data. An interactive terminal usually holds that
            // access, so the first version of this worked perfectly by hand
            // and then failed on the very first launchd run with
            // `cp: Operation not permitted` (2026-08-01). Measured from a real
            // LaunchAgent: app container read DENIED, group container read OK.
            // So the group container is the one directory both a sandboxed app
            // can write and an unattended job can read.
            //
            // The harness cannot DELETE these (group-container writes are
            // denied to it too), so names are reused and overwritten rather
            // than made unique — the set stays as small as the sweep's screen
            // list. Freshness is guaranteed by the caller waiting for THIS
            // run's "wrote" line, not by clearing the file first.
            if let snapName = UserDefaults.standard.string(forKey: "macSnapshot") {
                let snapDelay = UserDefaults.standard.double(forKey: "snapshotDelay")
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(snapDelay > 0 ? snapDelay : 4))
                    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                    guard let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow)
                            ?? scenes.first?.windows.first
                    else { NSLog("[Casberi] macSnapshot: no window"); return }
                    let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                    }
                    guard let data = image.pngData() else {
                        NSLog("[Casberi] macSnapshot: FAILED png encode"); return
                    }
                    // macOS resolves an app group ONLY by its team-prefixed id
                    // — the same divergence Casberi-Catalyst.entitlements
                    // documents for keychain groups. Handing `containerURL`
                    // the bare "group.com.casberi.app" here returned a path
                    // OUTSIDE the sandbox grant, so `createDirectory` was
                    // denied and the write failed with the memorably unhelpful
                    // "The file home.png doesn't exist" (2026-08-01). Try
                    // prefixed first, keep the bare id as the iOS-shaped
                    // fallback, and log whichever directory won so the next
                    // failure names itself instead of needing this rediscovered.
                    // Team-prefixed first (macOS), bare second (the iOS shape).
                    let groupIDs = ["35428TQK3S." + SharedStore.appGroup, SharedStore.appGroup]
                    let base = groupIDs.lazy
                        .compactMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
                        .first { FileManager.default.fileExists(atPath: $0.path) }
                    let dir = (base ?? FileManager.default.temporaryDirectory)
                        .appendingPathComponent("HarnessSnapshots")
                    do {
                        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                        let url = dir.appendingPathComponent(snapName).appendingPathExtension("png")
                        try data.write(to: url)
                        NSLog("[Casberi] macSnapshot: wrote %@", url.path)
                    } catch {
                        NSLog("[Casberi] macSnapshot: FAILED dir=%@ %@", dir.path, error.localizedDescription)
                    }
                }
            }
            // Debug hook: `-rankSweep "q1|q2|q3"` — run `Retriever.rank` over
            // the real corpus for SEVERAL queries in ONE launch, logging each
            // query's hit count and top three titles (`rankSweep|` per query,
            // one NSLog each — the `-todayProbe` truncation lesson).
            //
            // It exists because the thing worth measuring here is a RANKING,
            // and a ranking can only be judged by comparing queries that should
            // answer against queries that shouldn't. `-findProbe` takes one
            // query per launch, so a twelve-query set across three candidate
            // floors is thirty-six launches and ten minutes — long enough that
            // in practice the comparison never gets run, which is how 0.62
            // stayed unexamined. Pairs with `-semanticFloor <n>`: same corpus,
            // same queries, one variable.
            //
            // Retrieval only — no model, no composer, nothing written.
            if let spec = UserDefaults.standard.string(forKey: "rankSweep"), !spec.isEmpty {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(400))
                    var descriptor = FetchDescriptor<Thing>(
                        sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
                    descriptor.fetchLimit = 2000
                    let corpus = (try? modelContext.fetch(descriptor)) ?? []
                    NSLog("[Casberi] rankSweep: floor=%.2f corpus=%d",
                          Retriever.semanticQualifyFloor, corpus.count)
                    for query in spec.split(separator: "|").map(String.init) {
                        let hits = Retriever.rank(query, in: corpus, isPoolRefinement: false)
                        let top = hits.prefix(3).map(\.title).joined(separator: " ⁄ ")
                        NSLog("[Casberi] rankSweep| %@ → %d | %@", query, hits.count, top)
                    }
                }
            }
            // Debug hook: `-linkTitleProbe <url>` exercises the title fetch
            // headlessly — NSLogs what a pasted link would be renamed to.
            if let raw = UserDefaults.standard.string(forKey: "linkTitleProbe"),
               let url = URL(string: raw) {
                Task { @MainActor in
                    let title = await LinkTitle.fetch(url)
                    NSLog("LinkTitle probe: %@", title ?? "FAILED")
                }
            }
            // Debug hook: `-linkHealProbe "<url>[,<url>…]"` (2026-09-22) —
            // lands each URL as a link YOU saved whose enrichment never ran
            // (the URL as its title, no picture: the offline-at-capture
            // shape), then runs `LinkHeal`'s pass over it and NSLogs one
            // `linkHeal|` line per row plus the report. The rows stay, so the
            // feed shows what the pass gave them. A URL already saved is left.
            if let raw = UserDefaults.standard.string(forKey: "linkHealProbe") {
                Task { @MainActor in
                    for url in raw.split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces) })
                    where URL(string: url) != nil {
                        let taken = FetchDescriptor<Thing>(predicate: #Predicate { $0.content == url })
                        guard ((try? modelContext.fetchCount(taken)) ?? 0) == 0 else { continue }
                        modelContext.insert(Thing(kind: .link, title: url, content: url, source: "You"))
                    }
                    modelContext.saveHonestly()
                    let r = await LinkHeal.sweep(context: modelContext, limit: 20, trace: true)
                    NSLog("[Casberi] linkHealProbe considered=%d healed=%d missed=%d",
                          r.considered, r.healed, r.missed)
                }
            }
            // Debug hook: `-linkBodyProbe <url>` exercises the readable-body
            // fetch headlessly — NSLogs the lede that would land in a saved
            // link's `enrichedText` for the answer path to reach.
            if let raw = UserDefaults.standard.string(forKey: "linkBodyProbe"),
               let url = URL(string: raw) {
                Task { @MainActor in
                    let body = await LinkTitle.fetchReadable(url)
                    NSLog("[Casberi] linkBodyProbe(%@) → %@", raw,
                          body ?? "FAILED (nothing readable)")
                }
            }
            // Debug hook: `-oembedProbe <url>` asks an allowlisted host what a
            // link is (`OEmbed`) and NSLogs every field it answered with — the
            // measure tool for a path authored against provider docs with no
            // egress to any of them. One line, four facts: a "handled=NO" says
            // the host isn't in the table, a "FAILED" says it is and the
            // endpoint didn't answer, and those are different bugs.
            if let raw = UserDefaults.standard.string(forKey: "oembedProbe"),
               let url = URL(string: raw) {
                Task { @MainActor in
                    guard OEmbed.handles(url) else {
                        NSLog("[Casberi] oembedProbe(%@) → handled=NO (host not allowlisted)", raw)
                        return
                    }
                    guard let embed = await OEmbed.resolve(url) else {
                        NSLog("[Casberi] oembedProbe(%@) → FAILED (no usable answer)", raw)
                        return
                    }
                    NSLog("[Casberi] oembedProbe(%@) → provider=%@ author=%@ thumb=%@",
                          raw, embed.providerName ?? "-", embed.authorName ?? "-",
                          embed.thumbnailURL ?? "-")
                    NSLog("[Casberi] oembedProbe title → %@",
                          OEmbed.title(embed, host: url.host()) ?? "-")
                    NSLog("[Casberi] oembedProbe enrichedText → %@",
                          OEmbed.enrichedText(embed) ?? "-")
                }
            }
            // Debug hook: `-appleIntelligenceProbe YES|"<prompt>"` —
            // Private Cloud Compute's availability, the seat's switch, and one
            // real call straight to it, whatever the switch says. NSLogs
            // `appleIntelligence|` lines; the call's error names the refusal
            // (no entitlement, quota, network) where a composer answer would
            // silently fall back to the phone.
            if let raw = UserDefaults.standard.string(forKey: "appleIntelligenceProbe") {
                Task { @MainActor in
                    for line in await AskModel.probe(prompt: raw == "YES" ? nil : raw) {
                        NSLog("[Casberi] appleIntelligence| %@", line)
                    }
                }
            }
            #endif
        }
        // A Spotlight result opens the thing itself, not the app's front door.
        // A universal link (`applinks:casberi.app`): claim links only.
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
            if let url = activity.webpageURL { route(url) }
        }
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            guard let idString = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String else { return }
            // A page ("Everything with Rui") opens the page.
            if idString.hasPrefix(SpotlightIndex.pagePrefix) {
                if ContactIndexSources.contacts.isEmpty { _ = ContactIndexSources.rebuild(context: modelContext) }
                if let q = SpotlightIndex.page(for: idString) { openPage(q) }
                return
            }
            guard let id = UUID(uuidString: idString) else { return }
            let all = (try? modelContext.fetch(FetchDescriptor<Thing>(
                predicate: #Predicate { $0.id == id }
            ))) ?? []
            if let thing = all.first {
                sceneState.route.path = []   // land on the record, not a stale store push
                sceneState.filter.source = "All"
                openFromShell(thing)
            }
        }
        // Mac window resize (2026-07-28): the detail pane hands off a thing
        // it can no longer render instead of discarding it — see
        // `PadDetailSelection.displaced`.
        .onChange(of: sceneState.detail.displaced) { _, thing in
            guard let thing else { return }
            openFromShell(thing)
            sceneState.detail.displaced = nil
        }
        .sheet(item: $deepLinkThing) { thing in
            rootPresented(ThingSheetView(thing: thing))
        }
        // A claim link opening the app (docs/specs/claim-links-spec.md):
        // yours opens its own sheet, someone's offers to claim it.
        .sheet(item: $claimReceived.opened, onDismiss: {
            if ClaimReceived.shared.opened == nil { ClaimReceived.shared.forget() }
        }) { opened in
            rootPresented(ClaimOpenedSheet(opened: opened))
        }
        // AN APP PICKED FROM THE FACE RISES AS A SHEET.
        .modifier(AppSheetHost(chrome: chrome, sceneState: sceneState,
                               bridges: bridges, modelContext: modelContext))
        .sheet(item: $safeAsk) { ask in
            rootPresented(SafeAskSheet(ask: ask, paired: true))
        }
        // THE FIRST-LAUNCH COVER IS GONE (2026-09-05). It was a
        // `.fullScreenCover` on `!onboarded` presenting `HowItWorksSheet` with
        // two doors, and it pinned the demo pour to its `onDismiss`. The
        // greeting is `IntroCover` now, a layer of `shellBase`'s own ZStack
        // over the feed while the demo pours beneath it — see that file for
        // why nothing precedes content any more, and `shellBase` for the mount.
    }

    /// Split from `shell` (2026-07-28): the scene-phase / redaction / geometry
    /// handlers are their own stage so the type-checker isn't asked to unify one
    /// 800-line modifier chain in a single expression — a cold, uncached build
    /// (a clean checkout, or a TestFlight archive) timed out here every time,
    /// even though a warm incremental build never re-typechecks an unchanged
    /// file and so never showed it. Same view, same order, just staged.
    private var shellPhaseAware: some View {
        shellBase
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { shellWidth = $0 }
        // Privacy as the default (goal 6): leaving the app covers the corpus,
        // so the app-switcher snapshot shows the mark rather than content. The
        // person can turn it off in Privacy (Hide previews). The cover is a
        // WINDOW, not a modifier on this tree — see `PrivacyCover`, which
        // carries the two watchdog reports that moved it there.
        .onChange(of: scenePhase) { _, phase in
            // MOUNT DOOR ONE. Any phase that is not `.background`
            // means a person is about to see this window, so the shell is
            // built — including `.inactive`, which is where a foreground
            // transition passes through and therefore the earliest honest
            // moment. Above the activation branch on purpose: `handleActivation`
            // drives stores the shell reads, and a build that starts one turn
            // sooner is a build that has already read them.
            if phase != .background { shellMounted = true }
            // The one light follows the phone only while someone is looking.
            if phase == .active { CardLight.shared.start() } else { CardLight.shared.stop() }
            if phase == .active {
                // The phone's activation door. On Mac Catalyst the LAUNCH
                // transition never arrives here — the scene is already
                // .active before SwiftUI attaches this observer (measured
                // 2026-08-01: no Mac run's log ever carried the activation
                // spans — no bridge refresh, no whisper, no pane brief,
                // ever). Later transitions DO deliver on Catalyst, so this
                // branch is gated rather than trusted: the Mac takes the
                // UIKit notification door below for every activation, and
                // each platform having exactly one door is what keeps the
                // work from double-running.
                guard !ProcessInfo.processInfo.isMacCatalystApp else { return }
                handleActivation()
            } else {
                handleDeactivation(phase: phase)
            }
        }
        // The Mac's activation door (2026-08-01): AppKit posts this on every
        // focus-in — launch included, cmd-tab back included — and it is the
        // only activation signal that reliably reaches a Catalyst scene (see
        // the scenePhase note above). Focus-in is also the Mac's natural
        // refresh cadence, standing in for the phone's constant foregrounds.
        .onReceive(NotificationCenter.default.publisher(
            for: UIApplication.didBecomeActiveNotification)) { _ in
            // MOUNT DOOR THREE (added the day the gate blanked the
            // Mac). Above the platform guard on purpose: this is the ONE
            // activation signal a Catalyst launch reliably posts, so on Mac it
            // is not a third belt but the first door that opens at all.
            shellMounted = true
            guard ProcessInfo.processInfo.isMacCatalystApp else { return }
            handleActivation()
        }
        // Launch coverage for the same door: if activation happened before
        // the subscription above existed (the exact failure mode that hid
        // the scenePhase transition), the state is already .active at attach
        // and the notification will never re-post — read it directly once.
        .task {
            // MOUNT DOOR FOUR, and the one that cannot be missed:
            // it does not wait for a notification or a transition, it READS the
            // live state once this view is attached. If the app is foreground
            // by then, no signal is owed and none can be lost — which is the
            // failure the other three doors each turned out to have on some
            // platform. Ungated by platform: a door that only exists on Mac is
            // how the first cut of this gate shipped.
            if UIApplication.shared.applicationState != .background { shellMounted = true }
            // A launch that is already active owes no phase change.
            if UIApplication.shared.applicationState == .active { CardLight.shared.start() }
            // TOR AT THE SHELL'S FIRST ATTACH (2026-12-10, improve spec item
            // 26): ahead of activation, which waits out the launch's first
            // frame, and every first wallet read waits on the bootstrap. The
            // same guards as `handleActivation`'s start, which stays (a later
            // foreground); `start()` is idempotent, a thread and a return.
            if WalletHere.isOn, UIApplication.shared.applicationState != .background,
               !WalletStore.shared.addresses.isEmpty, !DemoMode.isActive {
                TorClient.shared.start()
            }
            guard ProcessInfo.processInfo.isMacCatalystApp,
                  UIApplication.shared.applicationState == .active else { return }
            handleActivation()
        }
        // MOUNT DOOR TWO. UIKit posts this BEFORE the scene phase
        // moves off `.background`, so on the one path that matters — a
        // background-launched process the person then opens — the shell starts
        // building at the earliest signal there is. Belt and braces with the
        // door above rather than a replacement for it: this notification is
        // app-wide and the phase is the scene's own, and the flag is idempotent,
        // so whichever arrives first wins and the second is a no-op.
        .onReceive(NotificationCenter.default.publisher(
            for: UIApplication.willEnterForegroundNotification)) { _ in
            shellMounted = true
        }
    }

    /// **THE RATING ASK.** Records today as a day of real use,
    /// then — once the rule in `RatingAsk` says so, a few seconds into the
    /// foreground and with a still hand — asks for Apple's rating sheet, and
    /// remembers the version that asked. Apple decides whether it shows.
    @MainActor
    private func askForRatingIfDue() {
        let defaults = UserDefaults.standard
        let demo = DemoMode.isActive
        let connected = bridges.connectedCount
        let before = defaults.stringArray(forKey: RatingAsk.daysKey) ?? []
        let days = RatingAsk.recording(RatingAsk.dayKey(.now), to: before, connected: connected, demo: demo)
        if days != before { defaults.set(days, forKey: RatingAsk.daysKey) }
        let version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? ""
        let ruleSays = RatingAsk.shouldAsk(days: days, connected: connected, demo: demo,
                                           askedVersion: defaults.string(forKey: RatingAsk.askedKey),
                                           version: version)
        #if DEBUG
        // `-ratingAskProbe YES`: ask on this foreground whatever the rule
        // says, so Apple's sheet can be seen (Debug always shows it).
        let probe = defaults.bool(forKey: "ratingAskProbe")
        NSLog("[Casberi] ratingAsk| days=%ld connected=%ld demo=%@ asked=%@ version=%@ → %@",
              Set(days).count, connected, demo ? "YES" : "NO",
              defaults.string(forKey: RatingAsk.askedKey) ?? "-", version,
              ruleSays ? "ask" : probe ? "ask (probe)" : "wait")
        #else
        let probe = false
        #endif
        guard ruleSays || probe else { return }
        Task { @MainActor in
            // Not over the opening frames, and never under a finger.
            try? await Task.sleep(for: .seconds(4))
            await GestureGate.idle()
            guard scenePhase == .active else { return }
            defaults.set(version, forKey: RatingAsk.askedKey)
            requestReview()
            #if DEBUG
            NSLog("[Casberi] ratingAsk| asked")
            #endif
        }
    }

    /// Everything one foreground/activation runs — split from the scenePhase
    /// observer (2026-08-01) so the Mac's notification door and the phone's
    /// scenePhase door share one body. Debounced because the Mac has two
    /// launch-time doors (the `.task` fallback and the notification) and a
    /// window that can flip focus rapidly; one activation per couple of
    /// seconds is plenty, and on the phone the debounce is invisible for the
    /// WORK — but never for the privacy cover, which is why lowering it is
    /// hoisted above the guard (2026-08-29, see below).
    @MainActor
    private func handleActivation() {
        // LOWER THE COVER FIRST, OUTSIDE THE DEBOUNCE. `handleDeactivation`
        // raises it on ANY non-active phase — a Control Centre pull, a
        // Notification Centre swipe, a system alert, a two-second peek at the
        // app switcher — and this is the only place that ever clears it.
        // Sitting below the guard meant any return inside two seconds
        // swallowed the clear and left the WHOLE APP hidden, with no way back
        // except leaving again and waiting out the window. Reported 2026-08-29
        // as "the app is loading very slowly": nothing was loading, the corpus
        // was on screen the entire time wearing `.placeholder` (the cover was
        // a root `.redacted` then — see `PrivacyCover`). The debounce exists
        // to stop the activation WORK double-running (the Mac's two launch
        // doors); it was never meant to gate a visual state.
        //
        // Unconditional, and NOT guarded by a `@State` flag. The flag this
        // replaced (`redactNow`) lived on the ROOT view, so writing it
        // invalidated the whole body on every foreground and every background
        // — the exact cost `PrivacyCover` exists to remove. Returning
        // crossfades the cover away; `hide()` is a no-op when none is up.
        PrivacyCover.hide(on: windowScene)
        guard Date.now.timeIntervalSince(lastActivation) > 2 else { return }
        lastActivation = .now
        let firstActivation = !hasBeenActive
        // Guarded: this is `@State` on the ROOT view, so a redundant write on
        // every single foreground re-evaluates the whole shell body for
        // nothing. Same reasoning as `redactNow`'s removal above.
        if !hasBeenActive { hasBeenActive = true }
        // Freeze the away window — the All feed's "new since
        // you were away" grounds on it; things landing from here on are
        // arriving while you're present.
        AppVisit.markOpened()
        askForRatingIfDue()
        // What Move will ask, asked now: Tor's circuits open and
        // your tokens read before Move is.
        // Tor connects while the app draws, not when the first wallet read
        // asks for it, and on ACTIVATION, not after the 250ms
        // (first: 800ms) hold that keeps the sweep out of the launch's frames
        // (docs/specs/wallet-perf-spec.md A3): every wallet read waits on its
        // bootstrap. It starts a thread and returns; free once started; no
        // wallet, no Tor.
        // None of it on the Mac, which carries no wallet.
        if WalletHere.isOn {
            if !WalletStore.shared.addresses.isEmpty, !DemoMode.isActive { TorClient.shared.start() }
            MoveWarm.start()
        }
        // A STRANDED POUR resumes here (2026-08-07, found while writing the
        // spec for this feature's next pass). `pourIfNeeded` originally had
        // ONE call site — the onboarding cover's `onDismiss` — on the
        // assumption that a kill mid-pour would resume "on the next
        // launch". It never could: `onboarded` is already true by the time
        // the pour starts, so the cover never presents again and
        // `onDismiss` never fires. The person was left in demo mode (banner
        // up, seats connected) over a half-poured corpus, forever. This is
        // unconditional and safe — `pourIfNeeded` returns immediately unless
        // `demo.mode.pourPending` is actually set, which only a genuine
        // interruption leaves behind. Chained with the FRESHNESS re-stamp in
        // the same Task, sequentially — a pour that just landed rows has
        // nothing stale to fix, and running both against the context from
        // one Task avoids two independent writers touching it in the same
        // window.
        Task { @MainActor in
            // NOT while the first-run cover is up (2026-09-05): the cover
            // owns the pour then — it starts it after its own first painted
            // frame and lifts when the rows have landed. Started from here at
            // activation (~1.2s, before anything has painted) it took the
            // pour away from the cover, whose await then returned at once on
            // the "already pouring" guard and lifted onto an empty feed.
            guard onboarded else { return }
            await DemoMode.pourIfNeeded(context: modelContext)
            await DemoMode.restampIfStale(context: modelContext)
            NoteLock.resealAfterMerge(context: modelContext)
            WalletSafety.flagOldSentLookalikes(context: modelContext)
        }
        // (The placeholder crossfade used to live here — it is hoisted to the
        // top of this function now, above the debounce guard.)
        // The heavier foreground work — polling every connected bridge
        // (`refreshAllConnected` includes a SYNCHRONOUS Photos fetch),
        // the embedding backfill, and the insight/kept-ask/whisper
        // recompute — is deferred past the launch ANIMATION on the
        // FIRST activation (2026-07-24 perf, user report "loading
        // hangs / the coins-flip stutters"): running it as the opening
        // frames paint stalled the main thread mid-animation. A later
        // foreground has no launch animation to protect, so it runs
        // immediately.
        // The landings' save waits for a still hand too — the
        // gate lives in the app, the coalescer in `Shared/`, so the app
        // hands it over here. Idempotent; a static, set on every activation.
        SaveCoalescer.holdForHand = { await GestureGate.idle() }
        // Every save stamps its inserted things' ARRIVAL, so a
        // row lead can tell a landing from the corpus. Idempotent.
        LandingLedger.install()
        let runForegroundWork: @MainActor () -> Void = {
            // **NOTHING BELOW RUNS UNDER A FINGER (2026-09-09).** The
            // sweep, the index backfills and the detectors all land on the main
            // actor, and a foreground that arrives while a person is already
            // scrolling used to pay them inside the frames of that scroll. One
            // gate for all of it: wait for the hand to be still, capped so a
            // flick that never quite settles cannot starve the sweep.
            Task { @MainActor in
                await GestureGate.idle()

                // Connected bridges are cheap to poll — every foreground
                // refreshes them all (one place, reusable from screens).
                #if DEBUG
                LaunchPerf.time("refreshAllConnected") {
                    BridgeRefresh.refreshAllConnected(context: modelContext, store: bridges)
                }
                #else
                BridgeRefresh.refreshAllConnected(context: modelContext, store: bridges)
                #endif
                // Tracked money records, brought up to date.
                // HERE and not in the background sweep, deliberately: this is the
                // pass that really re-read the sources, and a Live Activity's
                // "checked 2h ago" is a claim about the SOURCE, not about our own
                // store. See `MoneyActivityDriver.sync`.
                Task { await MoneyActivityDriver.sync(context: modelContext) }
                // TAC's price, keyless, so a Tacit balance moves with it
                // without your co-signer signing.
                Task { await TacitAccount.shared.readPriceIfStale() }
                // Make private's public pool logs, ahead of the hold.
                Task { await TacitAccount.shared.warmIfStale() }
                // A newer build on the App Store is said ONCE per release;
                // Settings keeps saying it under the version.
                Task { @MainActor in
                    guard onboarded, let newer = await StoreVersion.unannouncedNewer() else { return }
                    chrome.flash(String(localized: "Casberi \(newer) is out"),
                                 action: .init(label: String(localized: "Update")) {
                                     UIApplication.shared.open(StoreVersion.storeURL)
                                 }, seconds: 6)
                }
                #if DEBUG
                // `-toastSample "<word>[|<detail>][|failure]"`: raise one toast 5s
                // after mount, held 8s, to look at it (2026-12-07).
                if let sample = UserDefaults.standard.string(forKey: "toastSample") {
                    let parts = sample.components(separatedBy: "|")
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(5))
                        NSLog("toastSample: %@", sample)
                        chrome.flash(parts[0], detail: parts.dropFirst().first { $0 != "failure" }, tone: parts.contains("failure") ? .failure : .neutral, seconds: 8)
                    }
                }
                #endif
                // Build the on-device semantic index for anything new or
                // not yet embedded — a bounded background sweep, so Ask can
                // retrieve by meaning, not just shared words.
                EmbeddingIndex.backfill(context: modelContext)
                // Stamp what each new thing can REACH (a phone number, an
                // address) once, instead of re-detecting it per row per
                // render — same bounded-sweep shape as the
                // embedding backfill above, and deliberately in the same
                // deferred block: it is the work the launch window exists
                // to keep clear. Its scans hop off the main actor themselves
                // (2026-08-06) — on it, 150 rows of `NSDataDetector` was a
                // stall in exactly this window, every foreground.
                Task { @MainActor in
                    await SweepClock.measure("verbs.detect") {
                        await VerbDetection.backfill(context: modelContext)
                    }
                }
                // The two model-fed sweeps (2026-08-02) — both bounded
                // to a handful of rows per foreground, both no-ops without Apple
                // Intelligence, and both deliberately behind the cheap
                // deterministic sweeps above: a long transcript's digest and a
                // screenshot's name are worth having, never worth delaying the
                // index everything else reads.
                Task { @MainActor in
                    await FirstPaint.painted()
                    await ThreadDigest.sweep(context: modelContext)
                    await ScreenshotNaming.sweep(context: modelContext)
                }
                // The wallet widget's payloads. This block also ran
                // the Noticed line, the notice, the cluster names, the kept-ask
                // digests and the Today brief until they went with the ask
                // (2026-10-01); the widget publish is what is left of it.
                Task { @MainActor in
                  // On the sweep clock (2026-08-06) because it is main-actor work
                  // in the same window as the bridge sweep — a 600-row
                  // materialization — so a report that showed only the sweep
                  // would send whoever reads it to optimize the smaller half.
                  // Behind the first paint (2026-09-06): this fetch's transformable
                  // decoding was 61% of the main thread in the pre-paint window.
                  await FirstPaint.painted()
                  // A COLD LAUNCH WAITS A BEAT MORE (PERF 2026-09-08).
                  // Nothing below is drawn by the feed, and the fetch hydrates
                  // 600 rows in the seconds a person starts scrolling in. On a
                  // later foreground the corpus is warm and this runs at once.
                  if firstActivation { try? await Task.sleep(for: .seconds(2.5)) }
                  await SweepClock.measure("widget.publish") {
                    // Today's alone: the tile draws nothing older.
                    let day = Calendar.current.startOfDay(for: .now)
                    var d = FetchDescriptor<Thing>(
                        predicate: #Predicate { $0.capturedAt >= day },
                        sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
                    d.fetchLimit = 600
                    #if DEBUG
                    let surfaced = LaunchPerf.time("widgetFetch600") {
                        Corpus.surfaced((try? modelContext.fetch(d)) ?? [])
                    }
                    LaunchPerf.time("widgetPublish") { WidgetPublish.publishAll(things: surfaced, context: modelContext) }
                    #else
                    let surfaced = Corpus.surfaced((try? modelContext.fetch(d)) ?? [])
                    WidgetPublish.publishAll(things: surfaced, context: modelContext)
                    #endif
                  }
                }
        
            }
}
        // Deferred on EVERY activation since 2026-08-06, not just the first.
        // A return has no launch animation to protect, which is why this block
        // used to run inline there — but it has something better worth
        // protecting: the person is looking at a rendered feed and is about to
        // scroll it, and this is a 600-row materialization plus three composes
        // plus ~45 bridge slots landing on the main actor at the exact instant
        // they touch the screen. That was the "lags when I come back" half of
        // the post-271 report. The shorter delay is the crossfade's length —
        // long enough to clear the frame, short enough that nothing feels
        // withheld.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(firstActivation ? 800 : 250))
            // Bracketed at the CALL SITE, not inside the closure: the sleep
            // above is the deferral this pass exists to keep, and timing it
            // would measure the fix rather than the work.
            AppSignposts.beginForegroundSweep()
            defer { AppSignposts.endForegroundSweep() }
            // `StoredPixels` is no longer flushed here (2026-09-08): the five
            // writers that can replace a drawn picture forget their own row,
            // and a nil is remembered for a minute at most — so a return to
            // the app no longer re-decodes every visible picture on main.
            defer { ShareTargetMemo.flush() }
            runForegroundWork()
        }
        // Retire an Apple Intelligence seat this build can no longer honour
        // — build 633 let people turn on a seat whose first
        // question crashed the app, and the gate that fixes that would
        // otherwise strand them on a connected row no door can reach.
        bridges.retireAppleIntelligenceIfUnavailable()
        // Resnapshot hand-off state so the thing sheet's "Add to <app>"
        // verbs only show apps the person connected AND has installed.
        HandOffState.refresh(connected: Set(
            bridges.bridges.filter { $0.status == .connected }
                .map { $0.name.lowercased() }))
        let group = UserDefaults(suiteName: SharedStore.appGroup)
        // A Quick Note — the note control or the Siri shortcut
        // left a flag: raise the note sheet, the New tile's own door.
        if group?.bool(forKey: "note.request") == true {
            group?.removeObject(forKey: "note.request")
            chrome.newNote += 1
        }
        // Everything with… from Shortcuts: the words'
        // page, through the same door as its link.
        if let words = group?.string(forKey: "everything.request") {
            group?.removeObject(forKey: "everything.request")
            var c = URLComponents()
            c.scheme = "casberi"; c.host = "everything"
            c.queryItems = [URLQueryItem(name: "q", value: words)]
            if let url = c.url { route(url) }
        }
        // A notification was tapped. The tap left the link rather
        // than opening it, because a notification can COLD-LAUNCH the app and
        // `onOpenURL` routing isn't guaranteed live at that instant — the same
        // reason the Control Center flags above are flags.
        if let link = Notifications.pendingLink() {
            route(link)
        }
        // Sweep for anything worth telling them about. Runs on foreground as
        // well as in the background task so the two can't drift, and because a
        // person who opens the app rarely may never get a background run at
        // all.
        Task { @MainActor in await WalletBackgroundRefresh.runNotifySweep() }
        // A share-extension capture landed while we were away. Its
        // write IS in the store file, but @Query never hears a
        // foreign process's save (SwiftData; Apple's pattern is a
        // foreground reconcile — forums thread 764290), so shared
        // things stayed invisible until relaunch (2026-07-11).
        if group?.bool(forKey: "capture.landed") == true {
            group?.removeObject(forKey: "capture.landed")
            nudgeAfterExternalCapture()
        }
    }

    /// The leaving half of the scenePhase observer. Unlike the ACTIVATION
    /// transition, Catalyst DOES deliver these (measured 2026-08-01: a
    /// headless launch that lost focus redacted its pane to placeholder
    /// bars) — only the launch-time activation precedes the observer.
    @MainActor
    private func handleDeactivation(phase: ScenePhase) {
        // The cover is an app-switcher-snapshot concern. A Mac window stays
        // VISIBLE while unfocused, so blanking it on every focus-out reads
        // as the app breaking — and before the 2026-08-01 activation fix it
        // never happened there (`hasBeenActive` could not become true), so
        // skipping Catalyst also preserves the Mac's long-standing behavior.
        if hasBeenActive && (hidePreviews || PrivacyCover.secretsShowing > 0)
            && !ProcessInfo.processInfo.isMacCatalystApp { PrivacyCover.show(on: windowScene) }
        if phase == .background {
            // A save the coalescer is still holding is written now, before
            // the process can be reaped with it pending.
            SaveCoalescer.flushNow()
            // The away clock starts — the next foreground reads it.
            AppVisit.markClosed()
            // Ask iOS to sample wallet holdings while we're away, so
            // the value line densifies between opens (no-op without a
            // watched wallet; the OS decides if it ever runs).
            // Neither on the Mac, which carries no wallet.
            if WalletHere.isOn {
                WalletBackgroundRefresh.schedule()
                // …and the private watch, while a fresh address or a waiting
                // deposit could change.
                PrivateWatchTask.schedule()
                // …and Railgun's sync, while the phone charges.
                RailgunSyncTask.schedule()
                // …and any Aztec deposit still waiting to be claimed.
                AztecClaimTask.schedule()
            }
            // The "new since last seen" boundary a row's time tints against
            // (`ShapedRows.newSinceLastSeen`). Born as the hero widget's
            // new-ring stamp (2026-07-13); the key keeps its name.
            UserDefaults(suiteName: SharedStore.appGroup)?
                .set(Date.now.timeIntervalSince1970, forKey: "widget.lastSeen")
        }
    }

    /// The gate. One branch or the other, never both — a
    /// `_ConditionalContent`, so the closed side costs a page of colour and
    /// nothing else, and the open side is built exactly the way a cold launch
    /// builds it.
    ///
    /// The closed branch still paints `DSPageBackground` rather than
    /// `Color.clear`: this window is not on screen, but the moment it is asked
    /// to be, the frame between the mount flag and the first real commit
    /// should be the app's own page and not a white flash.
    ///
    /// **What stays OUTSIDE this gate is the point.** Every handler on
    /// `shell`/`shellPhaseAware` — `onOpenURL`, the Spotlight continuation, the
    /// scene-phase observers, the quick-action door — is mounted on a
    /// background launch exactly as before, so nothing that can arrive while
    /// the app is awake without a window can be dropped by the gate. What is
    /// withheld is only the drawing: `MainSurface` and its whole-corpus
    /// `@Query`, the navigation stack, the dock, the agent cluster.
    @ViewBuilder
    private var shellBase: some View {
        if shellMounted {
            shellContent
        } else {
            DSPageBackground()
        }
    }

    private var shellContent: some View {
        ZStack(alignment: .bottom) {
            // The first-paint signal (`FirstPaint`), one pixel, never hit.
            FirstPaintMarker()
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            // The themed page — the same field each screen paints for itself
            // (NavigationStack's backing is opaque, so photo rendering lives
            // inside the screens via dsPageBackground; this is the base coat).
            DSPageBackground()

            // Content — records paint, generated surfaces stream (brief §5).
            // Anything dropped on the shell lands as a thing (capture: drop).
            MainSurface()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // The demo's marking is a LAYER of this stack now (
                // below the seat), not an inset on this surface: an inset
                // moved every room's lead and a push covered it.
                // The demo's drain — see `ShellChrome.demoLeaving`.
                .opacity(chrome.demoLeaving ? 0 : 1)
                .animation(DS.Motion.standard, value: chrome.demoLeaving)
                .dropDestination(for: URL.self) { urls, _ in
                    guard let url = urls.first else { return false }
                    if url.isFileURL {
                        saveDroppedFile(url)
                    } else {
                        saveDropped(url.absoluteString)
                    }
                    return true
                } isTargeted: { dropTargetedURL = $0 }
                .dropDestination(for: String.self) { strings, _ in
                    guard let text = strings.first else { return false }
                    saveDropped(text)
                    return true
                } isTargeted: { dropTargetedText = $0 }
                // The window answers the drag (Mac delight, 2026-08-03): a
                // soft tint glow at the edges while a drop would land — the
                // drop target saying so BEFORE release, where the old flow's
                // first feedback was the toast after. See `DropGlow`.
                .overlay {
                    DropGlow(active: dropTargetedURL || dropTargetedText)
                }

            // The phone and the iPad draw the toast in its own window, above
            // every sheet (`ToastWindow`); the Mac draws it here.
            if !ToastWindow.usesWindow { ToastLayer(chrome: chrome) }

            // A send that goes on behind its sheet: over the
            // band, under every sheet, drawn only while there is one.
            MoveStepCapsule(overHome: sceneState.route.path.isEmpty && !chrome.moveMenu,
                            onShell: sceneState.route.path.isEmpty)
                .environment(chrome)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                // Seated as the toast is, inside the safe area: glass since
                // 2026-12-22, it no longer feeds up out of the screen's edge.
                .modifier(FootBarSeat(other: MoveStepCapsule.overBand))
                .zIndex(2)

            // The capture flight: a proxy card glides from the capture
            // point to the "All" chip, then it pulses once.
            if let flight = chrome.flight {
                CaptureFlight(flight: flight, target: chrome.feedTabFrame) {
                    chrome.flight = nil
                    // The landing beat — the All chip catches the capture
                    // (the old landedPulse reader died with the tab bar;
                    // the catch bob is the same promise, kept again).
                    chrome.chipCaught("All")
                }
                .zIndex(2)
            }
            // The agent's bar (docs/archive/agent-brief.md ruling 6) — hosted HERE,
            // not on MainSurface, so it rides every screen this app can push
            // (Apps, Settings, a bridge setup form), not just MainSurface's
            // own root the way the FAB it replaces used to. The berry
            // breathes while some kept ask changed and the agent hasn't been
            // raised yet THIS LAUNCH (a plain, session-scoped flag — distinct
            // from `KeptAskStore`'s own PER-ASK persisted "seen" dot, which
            // renders on the pills once risen, not here).
            // Hidden entirely once risen (2026-07-20) — `agentMorph` needs
            // exactly one side of the matched pair present at a time, and a
            // bar sitting inert under the risen sheet was dead weight anyway.
            // The sources panel — a LAYER of this ZStack, not a `.sheet` and not
            // an `.overlay` on the chain (2026-08-16).
            //
            // Not a sheet, because a sheet presents in its own context and the
            // glass cannot sample the feed across it — the whole reason this
            // tray spent four builds looking grey.
            //
            // And placed HERE, before the floating cluster below, so the agent
            // bar keeps drawing on TOP of the panel (user: "make it so when it
            // is selected the fab is still showing and user could tap the fab
            // to dismiss it"). As an `.overlay` the panel covered the bar
            // outright, which left a raised tray with its own opener hidden
            // underneath it. Z-order is the whole fix: the bar is later in this
            // stack, so it stays visible AND hittable, and its own action
            // toggles.
            //
            // `rootPresented` STAYS, and assuming it could go cost a crash: a
            // ZStack layer inside `shell` is still ABOVE the `.environment(...)`
            // injections applied to `shell` itself, so the panel launched with
            // no `BridgeStore` and died on its first read — "No Observable
            // object of type BridgeStore found", on every open, with a clean
            // compile and every static audit green. The helper is about
            // position in the chain, not about sheets.
            // The sources tray's presentation block was DELETED in the dock
            // amendment. Every feed is a chip in the dock now and the four
            // doors that are not a feed open as a row above it (`DoorsStrip`,
            // rendered by `MainSurface.roomControls`), so nothing is raised
            // over the shell here any more — "not in a tray" was the ruling.
            // The cluster stands down for the sources panel too (2026-08-16,
            // user: "if you can drag the panel to close it then the fab
            // doesn't need to be showing").
            //
            // It was briefly shown OVER the panel, on the reasoning that a
            // visible opener is a visible closer. The user's own follow-up
            // killed it and was right on three counts: the bar sits
            // bottom-trailing, so on a fuller corpus a chip lands under it and
            // becomes a source you can see and cannot tap; keeping it clear
            // cost 76pt of panel height, about a whole row at rest; and the
            // panel already has TWO ways out that the sheet never gave us for
            // free — the hand-built drag-to-dismiss and the tap-catcher. A
            // third door, floating on top of the surface it closes, is noise.
            //
            // What was actually lost with the sheet was DETENTS — dragging UP
            // to full height — not drag-to-dismiss, which is rebuilt in
            // `SourcesOverlay`. Those two got conflated for a moment here.
            // The rooms tray that stood here is deleted
            // because Search is Library's field.

            // Move's screen stands under the band: a layer before
            // the cluster, so the button that shuts it stands over it.
            MoveMenuLayer()
            // The floating cluster (whisper + bar) renders as one
            // coordinated glass system (2026-07-23) — the container gives
            // both elements a SHARED backdrop sample, so as feed content
            // scrolls behind the pair they lens the same field consistently
            // instead of each sampling on its own. Spacing is 0 ON PURPOSE:
            // a non-zero spacing would let the two shapes MERGE into a
            // liquid bridge, and the whisper is deliberately inset a step
            // narrower to read as SEPARATE from the bar (2026-07-22, the
            // double-bar ruling) — coordinated, not fused.
            DSGlassContainer(spacing: 0) {
            // **LEADING since (2026-09-03).** The 2026-08-07 ruling
            // that moved this cluster off the centre of the bottom edge
            // stands whole — centred chrome sat over the middle of the
            // reading column, which is the one column this app exists to
            // serve — and only the corner changed, because the bottom edge
            // now holds the source dock and the bar is its first seat
            // (user: "fab became one of them but was first and fixed on
            // the left").
            //
            // The reach argument the trailing corner was chosen on is not
            // reversed so much as spent differently: the strip that was
            // hardest to reach is down here now, so the whole of the app's
            // navigation is in the thumb zone and the corner is decided by
            // reading order instead — a dock is read from its fixed end,
            // and in an LTR layout that end is the left.
            //
            // `.leading` rather than a hard left edge, so an RTL layout
            // gets the mirrored corner for free — unchanged, and now
            // load-bearing on both sides, since `MainSurface` reserves the
            // seat with a `.padding(.leading,)` that mirrors too.
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                // THE HINT AND THE BAR ARE BOTH GONE (
                // 2026-09-11). `AgentHintCapsule` taught the hold that
                // raised the agent, and `AgentBar` was the agent's own
                // seat; the ask is deprecated, so what stands in the
                // dock's leading seat is your face — Accounts since
                // a while ago (Settings until then; it is a door in the
                // Accounts head row now). The
                // catalogue stood beside it for a few hours, went
                // to the strip's tail and is DELETED there:
                // the face is the one fixed mark and the one
                // door to Accounts, and the places scroll.
                //
                // No zoom anchor, and none anywhere now: the `.zoom` into
                // Apps was declared in `MainSurface` against ITS namespace
                // and grew out of the tail tile's glyph, which was later taken
                // with the tile.
                // On a pushed screen the seat is the way back,
                // so no screen needs a back chevron at its top edge.
                //
                // **Where the rail stands, this seat is ONLY the way back
                // (user: "we can't have two account faces so
                // make the bottom one the back button").** The rail heads
                // itself with the face (`SourceChips(onAccounts:)`), so a
                // resting seat here drew a second door to Accounts in the
                // same frame. With nothing pushed there is nowhere to go
                // back to, and a seat that did nothing would be a
                // dead control — so it is not mounted at all.
                // THE PLACES ARE TABS: on the phone, with
                // nothing pushed, the band is the tab bar and Search; a
                // pushed page keeps the seat as its way back.
                if padShell.railInset == 0, sceneState.route.path.isEmpty {
                    VStack(alignment: .trailing, spacing: DS.Space.s3) {
                        // The demo's mark rides the page's title row now
                        // (`demoTagOnTitle`), never the band:
                        // the bar unfolds across the width and would meet it.
                        PlaceTabBar(open: openPlaceTab)
                    }
                } else if padShell.railInset == 0 || !sceneState.route.path.isEmpty {
                    PushedFoot(moves: padShell.railInset == 0 && sceneState.route.path.last != .move,
                               open: { openPlaceTab(.move) }) {
                    DockDoors(onAccounts: {
                                  // THE FACE GOES TO THE FEED (
                                  // amends the earlier face and tray rulings on the
                                  // phone): the band is three places, the
                                  // Feed, the tray (the bar) and the
                                  // Wallet. On the Feed it returns to the
                                  // top; with the tray up it closes it.
                                  // The rail's face on iPad and Mac still
                                  // opens the tray (`SourceChips`).
                                  DSHaptic.selection()
                                  withAnimation(DS.Motion.standard) {
                                      chrome.goToFeed()
                                  }
                              },
                              onBack: seatBack)
                    }
                        // The band's Search bar and Wallet button went
                        // when Search is a tab and the Wallet is
                        // one, so the face alone stands here, as the way back.
                }
            }
            }
            // Pinned to the trailing edge (2026-08-07). The iPad cap the
            // two frames here used to carry moved ONTO the whisper capsule
            // above, which is the only element that still wants a width —
            // the bar hugs its own controls now, so at 1376pt it is a
            // corner pill rather than the mile-long bar with a placeholder
            // floating in it that the cap was written for.
            //
            // The insets are unchanged and still load-bearing: this ZStack
            // sits OUTSIDE MainSurface's safe-area insets, so the rail and
            // pane widths have to be restated here for the cluster to float
            // over the feed it belongs to rather than over the detail pane's
            // content — and on iPad the TRAILING inset is what now decides
            // which edge "the corner" means, which is exactly why that
            // arithmetic lives in `PadLayout` and not inline.
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, padShell.railInset)
            .padding(.trailing, padShell.paneInset)
            // The bar's leading is the RAIL's seat, not the window's
            // margin — see `DSDock.clusterInset`, which both this
            // and `agentSeat` read so the bar cannot drift onto the glass
            // bar's own edge again.
            .padding(.leading, DSDock.clusterInset)
            .modifier(DSDock.SeatCentre())
            .padding(.trailing, DS.Space.s4)
            // Aligned to the chip row's CENTRE, not to the bottom edge
            // (the folder amendment) — see `DSDock.agentBottomInset` for why a
            // shared bottom padding leaves the bar sitting 6pt low, and why
            // the number has to follow the fold.
            .modifier(DSDock.SeatInset())
            // THE KEYBOARD COVERS THE SEAT TOO. Both halves of
            // the dock or neither: this cluster is hosted here and the
            // band is a `safeAreaInset` inside the stack, so a keyboard
            // that lifted one and not the other would part the face from
            // the row it leads. The full-height pin that makes this work
            // is INSIDE the modifier — see `dsStaysUnderKeyboard`, which
            // says why the opt-out alone was not enough.
            .dsStaysUnderKeyboard()
            .transition(.opacity)

            // THE DEMO'S STANDING MARK, over everything but the cover.
            // Hosted HERE, beside the seat and outside the
            // `NavigationStack`, so it survives a push — as `MainSurface`'s
            // top inset, for a time, every pushed screen in the demo carried
            // no marking at all. An OVERLAY, never an inset, so nothing on the
            // page moves for it; the lead's well absorbs it (`DSDemoMark`) and
            // a pushed screen reserves it (`dsDemoMarkClearance`).
            // `rootPresented` for the cover's reason, plus the route and the
            // filter the exit resets.
            // `DemoCapture` is the one capture door.
            if demoActive && !DemoCapture.hidesMarking && !DSDemoMark.inBand && !DSDemoMark.inWindowTitle {
                rootPresented(DemoBanner())
                    .environment(sceneState.route)
                    .environment(sceneState.filter)
                    .padding(.top, DSDemoMark.pillTop)
                    .padding(.leading, padShell.railInset)
                    .padding(.leading, DS.Space.s4)
                    .padding(.trailing, DS.Space.s4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    // The demo's drain, with the surface (`ShellChrome.demoLeaving`).
                    .opacity(chrome.demoLeaving ? 0 : 1)
                    .animation(DS.Motion.standard, value: chrome.demoLeaving)
                    .transition(.opacity)
            }

            // THE FIRST SCREEN, over the feed (2026-09-05). A layer here rather
            // than a `.fullScreenCover`, for the sources panel's own reason:
            // a cover presents in its own context, and the whole point
            // of `IntroCover` is that the demo is seen pouring THROUGH it. Last
            // in the stack so it sits over the dock, the bar and the banner —
            // there is nothing to reach under it until it lifts.
            // `rootPresented` is load-bearing here too: a layer of this ZStack
            // is above the `.environment(...)` injections on `shell`, and the
            // cover reads `BridgeStore` to begin the demo.
            if !onboarded {
                rootPresented(IntroCover {
                    withAnimation(DS.Motion.standard) { onboarded = true }
                    sceneState.filter.source = "All"
                    sceneState.filter.tag = "All"
                    // **THE COVER LIFTS INTO THE WALLET (user: "we
                    // need to put user in the wallet create account flow").**
                    // A new person landed on Home under a grey card and six
                    // app icons, and took Casberi for an apps app. The account
                    // is made here and its walk rises at once; put away, Home
                    // is under it. Nobody with an account to bring back, and
                    // never the demo (`makeIfFresh`'s own guards).
                    // Home mounts under the cover and may have made it already.
                    let fresh = YourAccountFirstOpen.makeIfFresh() ?? YourAccountKey.address.flatMap {
                        YourAccountFirstOpen.madeHere($0) && YourAccountFirstOpen.setupPending($0) ? $0 : nil
                    }
                    if WalletHere.isOn, fresh != nil {
                        chrome.moveWalk = true
                        chrome.moveTray = true
                        #if DEBUG
                        NSLog("firstRun: cover lifted into the walk")
                        #endif
                    }
                    // The pour lands HERE, with the cover out of the way, so
                    // the feed is watched filling rather than revealed already
                    // full — and so the ~15s of main-thread work it costs
                    // cannot starve the cover's own first frame (2026-09-05,
                    // measured; see `IntroCover`). Safe to fire
                    // unconditionally — it returns immediately unless a pour
                    // is actually pending.
                    // Belt and braces: the cover pours under itself now (see
                    // `IntroCover`), and this returns at once unless a pour
                    // is still pending — a skip-ahead tap mid-pour, say.
                    Task { @MainActor in await DemoMode.pourIfNeeded(context: modelContext) }
                })
                .zIndex(10)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            // The story again, from Settings › App (owner, 2026-12-22): it
            // plays over the app and lifts back to where you were.
            if onboarded, chrome.introReplay {
                rootPresented(IntroCover(replay: true) {
                    withAnimation(DS.Motion.standard) { chrome.introReplay = false }
                })
                .zIndex(10)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // THE NOTE SHEET — its own view, one identifier here.
            noteLayer
        }
    }


    /// THE NOTE SHEET: the composer's shape with the ask's parts
    /// gone, hosted as the agent is — a layer, never a system sheet — so it
    /// rises over the room and the dock alike. Built fresh on every raise,
    /// like the composer, so a kept note's draft never leaks into the next.
    /// While a sheet stands (Notes rises as one) a layer here would
    /// open UNDER it, so the sheet raises the page instead (`noteCover`).
    @ViewBuilder private var noteLayer: some View {
        if chrome.noteOpen && !NoteHost.sheetStands(chrome: chrome, route: sceneState.route) {
            NotePageLayer(chrome: chrome)
            // From the New tile, the page grows out of the tile;
            // any other way in rises from the bottom as before.
            .transition(noteEntrance)
            .zIndex(3)
        }
    }

    private var noteEntrance: AnyTransition {
        let screen = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen.bounds.size ?? .zero
        guard !UIAccessibility.isReduceMotionEnabled, let anchor = DSTileOrigin.recent(in: screen) else {
            return .move(edge: .bottom).combined(with: .opacity)
        }
        return .asymmetric(insertion: .scale(scale: 0.08, anchor: anchor).combined(with: .opacity),
                           removal: .move(edge: .bottom).combined(with: .opacity))
    }

    // `toggleDoors` is DELETED with the octopus's folder (
    // 2026-09-11): there is nothing left to toggle. Settings and Accounts are
    // drawn in the dock (`DockDoors`); `chrome.sourcesRequest`, the
    // `-openSources` probe hook and the Mac menu item that all reached this
    // are gone with it.

    /// Everything the shell hands its own tree, re-applied to a ROOT-PRESENTED
    /// sheet or cover — whose content hangs OUTSIDE the chain those modifiers
    /// wrap (fullScreenCover doesn't even reliably inherit `\.locale`). One
    /// door for all of it, because per-sheet hand-wiring is exactly how the
    /// token sheet crashed on 2026-07-17: the thing sheet had been handed
    /// chrome-adjacent pieces but not bridges, and a required
    /// `@Environment(BridgeStore.self)` under it was a mount-time fatal. Any
    /// new root sheet/cover goes through here; any new shell-wide environment
    /// object gets added HERE, not to individual sheets.
    ///
    /// NOTE it does NOT re-apply `dsSensoryFeedback()`, deliberately: the trays
    /// raised through here carry their own (`DSTray`), and a second listener in
    /// the same presentation would buzz twice. A root sheet that is not a tray
    /// and fires its own `DSHaptic` calls needs one — see `Haptics.swift`.
    private func rootPresented(_ content: some View) -> some View {
        content
            .environment(bridges)
            .environment(chrome)
            .environment(\.locale, LanguageStore.shared.locale)
            .padSheet()
    }

    /// casberi:// routing — one place, used by onOpenURL and the debug hook.
    /// Raise a page made from words over wherever the shell stands; over a
    /// sheet still closing, a second one is refused, so it waits.
    private func openPage(_ q: PivotQuery) {
        if sceneState.route.sheet != nil || deepLinkThing != nil {
            sceneState.route.path = []
            deepLinkThing = nil
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450))
                chrome.pivot = q
            }
        } else {
            chrome.pivot = q
        }
    }

    private func route(_ url: URL) {
        // A deep link lands you AT a destination, not back in a store the route
        // singleton still holds from an earlier visit. apps/settings re-set it
        // below. Cleared only for a link this app answers (Fable review
        // 2026-12-19): any page could fire `casberi://x` and pop the person
        // out of whatever they had open.
        // A claim link (a universal link to casberi.app/claim): its key is
        // in the fragment, so the URL is never logged.
        if url.scheme == "https" {
            chrome.homeAdding = nil
            ClaimReceived.shared.open(url.absoluteString)
            return
        }
        // No file opens here: the app registers no document type.
        if url.isFileURL { return }
        let answered: Set<String> = ["home", "feed", "account", "apps", "settings", "room", "note",
                                     "everything", "person", "thing", "pair"]
        guard let host = url.host(), answered.contains(host) else { return }
        // The + covers the screen: where a link leads would open behind it.
        chrome.homeAdding = nil
        sceneState.route.path = []
        switch url.host() {
        // casberi://home is back-compat (the app was a Home tab, then a
        // board) — it now lands on the All feed, ruling 11.
        case "home":    sceneState.filter.source = "All"; sceneState.filter.tag = "All"
        case "feed":
            sceneState.filter.source = "All"
            sceneState.filter.tag = "All"
            // casberi://feed/type/Link — Home's kind bar lands here filtered.
            // casberi://feed/source/Zerion — lands in that source's shape.
            let parts = url.pathComponents.filter { $0 != "/" }
            if parts.count == 2, parts[0] == "type" {
                sceneState.filter.tag = parts[1]
            } else if parts.count == 2, parts[0] == "source" {
                // A source with no room lands on All rather than on a page
                // nothing can light (ruling 2026-08-02, `Corpus.chiplessSources`).
                // Nothing in the app mints such a link any more — the sheet's
                // eyebrow stopped being a door for these — but an old one, or a
                // hand-typed one, must not strand the strip with no chip lit.
                sceneState.filter.source = Corpus.earnsRoom(parts[1]) ? parts[1] : "All"
            }
        // Apps is reached through the shared doors now — push it directly,
        // wherever the chip header currently sits (back-compat for
        // casberi://apps and //account).
        case "account", "apps":
            sceneState.route.present(.apps)
        case "settings":
            // Casberi's own settings: the Account page, at its Settings
            // card; the apps are casberi://apps.
            chrome.openSettings()
        // casberi://room/<category | Your notes> — the Category widget's
        // door (2026-10-04): the room a tray pick lands in. On a cold launch
        // a category's apps are not listed yet and the first ask lands
        // nowhere — or, before the surface mounts, is never seen, since the
        // same value set again is no change. So it asks again, cleared first,
        // twice at most, unless you have moved since.
        case "room":
            guard let asked = url.pathComponents.filter({ $0 != "/" }).first else { return }
            // Work became Build (2026-12-05); Day and Notes are Life's Feed
            // sections and land on themselves.
            let room = asked == RoomAccounts.legacyWorkRoom ? RoomAccounts.workRoom : asked
            chrome.routedRequest = nil
            chrome.sourceRequest = room
            let before = sceneState.filter.source
            Task { @MainActor in
                for wait in [2.0, 3.0] {
                    try? await Task.sleep(for: .seconds(wait))
                    // A category the Feed already scrolled to
                    // moves no filter, so "you have not moved" is not a miss.
                    guard sceneState.filter.source == before, chrome.routedRequest != room else { return }
                    chrome.sourceRequest = nil
                    try? await Task.sleep(for: .milliseconds(50))
                    chrome.sourceRequest = room
                }
            }
        // casberi://note — a new note, the Quick Note's door by
        // link: the New tile's own raise, wherever the shell stands.
        case "note":
            chrome.newNote += 1
        // casberi://everything?q=<words> — the page the words make,
        // the door Shortcuts' Everything with… opens.
        case "everything":
            let words = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "q" }?.value ?? ""
            guard !words.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            if ContactIndexSources.contacts.isEmpty { _ = ContactIndexSources.rebuild(context: modelContext) }
            let apps = bridges.bridges.filter { $0.status != .paused }.map(\.name)
            let q = PivotCompose.resolve(words, apps: apps, categories: CategoryOrder.current).first
                ?? PivotQuery(subject: .words(words))
            openPage(q)
        // casberi://brief — the agent, raised onto the brief (2026-07-25).
        // `casberi://brief` and `casberi://ask?q=` are GONE with the ask
        // (2026-10-01; dark before that). Nothing mints either any more,
        // and an old link falls to `default` and opens nothing, as it did
        // while they were gated.
        case "thing":
            sceneState.filter.source = "All"
            let part = url.pathComponents.filter { $0 != "/" }.first
            if part == "latest" {
                // The newest thing KEPT, never one dated ahead: a calendar
                // event weeks away sorts above everything you saved today.
                let now = Date()
                var latest = FetchDescriptor<Thing>(
                    predicate: #Predicate { $0.capturedAt <= now },
                    sortBy: [SortDescriptor(\.capturedAt, order: .reverse)]
                )
                latest.fetchLimit = 1
                openFromShell((try? modelContext.fetch(latest))?.first)
            } else if let part, let uuid = UUID(uuidString: part) {
                openFromShell((try? modelContext.fetch(FetchDescriptor<Thing>(
                    predicate: #Predicate { $0.id == uuid }
                )))?.first)
            }
        // casberi://pair?uri=<wc:…> — a WalletConnect pairing link handed to
        // this phone as a signer. Pairs and lands on the Safe page,
        // where the session and the ask show; a link that is not a pairing
        // link says so.
        case "pair":
            guard let uri = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first(where: { $0.name == "uri" })?.value else { return }
            // Safe is no app now, so no catalogue door: the
            // link pushes the Safe page itself, as `-openSafe` does.
            sceneState.route.pushBridge(.safe)
            Task { @MainActor in
                if case .failure(let error) = await SafePeer.pair(uri: uri, fromLink: true, context: { modelContext }) {
                    chrome.flash(SafeScreen.pairSentence(error), tone: .failure)
                }
            }
        default: break
        }
    }

    // MARK: - Screens

    // MARK: - Capture

    /// A local file dropped in from Finder/Safari/Mail — genuinely a Mac-only
    /// path (2026-07-28): iOS has nowhere to drag a file FROM into this app
    /// except Files itself, which already rides its own connected bridge.
    /// `Capture.thing(from:)` would otherwise run the file:// path through
    /// its URL/text detector and most likely miss (NSDataDetector targets
    /// web links), saving a `.note` whose body is a bare filesystem path —
    /// the same wrong answer FilesBridge exists to avoid for a WATCHED
    /// folder. One-shot, like a paste or a screenshot: this reads what's
    /// here at drop time; there's no folder bookmark to re-sync from later,
    /// because Finder handed us one file, not a folder to watch.
    private func saveDroppedFile(_ url: URL) {
        let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "gif", "webp", "tiff", "bmp"]
        let textExtensions: Set<String> = [
            "txt", "md", "markdown", "csv", "tsv", "json", "log", "yaml", "yml",
            "xml", "html", "htm", "rtf", "swift", "py", "js", "ts", "css",
        ]
        let ext = url.pathExtension.lowercased()
        let size = Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        let byteLine = ByteCountFormatter.string(fromByteCount: size, countStyle: .file)

        let thing = Thing(kind: .file, title: url.lastPathComponent, content: byteLine,
                          source: "You", sourceRef: "dropped:\(UUID().uuidString)")

        if imageExtensions.contains(ext), let data = try? Data(contentsOf: url),
           let image = UIImage(data: data) {
            // Same target ScreenshotIngest's own thumbnail uses (~480pt,
            // q0.7) — one size, so every previewImageData reader
            // (ThingContent, the Home tray) already knows how to draw it.
            let maxSide: CGFloat = 480
            let scale = min(1, maxSide / max(image.size.width, image.size.height))
            let target = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1   // downscale render — device scale would triple the byte count for nothing
            let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: target))
            }
            thing.previewImageData = resized.jpegData(compressionQuality: 0.7)
        } else if textExtensions.contains(ext), let body = try? String(contentsOf: url, encoding: .utf8) {
            thing.content = String(body.prefix(300))
        }

        modelContext.insert(thing)
        modelContext.saveHonestly()
        SpotlightIndex.index([thing])
        land(thing, undoable: true)
    }

    /// Dropped text or a link — same path as the composer, same proof. The
    /// composer's parse card was consent; a drop had none, so its toast
    /// carries Undo.
    private func saveDropped(_ text: String) {
        guard let thing = Capture.thing(from: text) else { return }
        modelContext.insert(thing)
        if thing.kind == .link { ZkMoneyClaims.commit(thing) }
        modelContext.saveHonestly()
        SpotlightIndex.index([thing])
        land(thing, undoable: true)
        Task { @MainActor in await LinkTitle.enrich(thing, context: modelContext) }
    }

    /// Makes the share extension's writes visible without a relaunch:
    /// re-assigning a stored property marks an object dirty, the save posts
    /// this context's didSave, and every @Query re-runs — and a fresh fetch
    /// DOES read rows another process committed. Net data change: none.
    /// The newest thing also gets its missed Spotlight pass (the extension
    /// process never indexes).
    private func nudgeAfterExternalCapture() {
        var descriptor = FetchDescriptor<Thing>(
            sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        descriptor.fetchLimit = 1
        guard let newest = try? modelContext.fetch(descriptor).first else { return }
        newest.tags = newest.tags
        modelContext.saveHonestly()
        SpotlightIndex.index([newest])
        CorpusSignal.shared.bump()
    }


    /// Every save ends here: toast, and — unless the person is already
    /// watching the record (any feed shape), where the new row IS the
    /// arrival — the proxy-card flight to the "All" chip. The very first
    /// thing ever gets its own toast and always flies. The toast's
    /// `.success` tone carries the haptic, so every caller's commit is felt
    /// exactly once, here.
    private func land(_ thing: Thing, undoable: Bool = false) {
        let first = !firstThingSaved
        if first { firstThingSaved = true }

        if undoable && !first {
            let id = thing.id
            chrome.flash("Saved", tone: .success, action: .init(label: "Undo") {
                undoCapture(id: id)
            }, seconds: 4)
        } else {
            // After a demo, "Your first thing" is the one line that isn't
            // true — the person has just spent minutes among hundreds of
            // things. What is new is that this one is THEIRS, so say that
            // instead. (The demo's own rows never reach `land`; they are
            // poured straight into the context, which is why `first` is still
            // waiting here at all.)
            let firstLine = DemoMode.hasSeen
                ? String(localized: "That one's yours")
                : String(localized: "Your first thing")
            chrome.flash(first ? firstLine : "Saved", tone: .success)
        }

        // "Watching the record" used to mean either feed shape (Pinned or
        // All); the board retired 2026-07-20, so All is the one shape left.
        if sceneState.filter.source == "All" || first {
            chrome.flight = ShellChrome.Flight(kind: thing.kind, title: thing.title)
        }
    }

    /// The drop-toast's Undo: the thing goes, Spotlight forgets it.
    private func undoCapture(id: UUID) {
        let all = (try? modelContext.fetch(FetchDescriptor<Thing>(
            predicate: #Predicate { $0.id == id }
        ))) ?? []
        guard let thing = all.first else { return }
        modelContext.delete(thing)
        modelContext.saveHonestly()
        SpotlightIndex.remove(ids: [id])
        withAnimation(DS.Motion.standard) {
            chrome.toast = nil
            chrome.toastAction = nil
        }
    }

    #if targetEnvironment(macCatalyst)
    /// Mac window chrome for THIS window, applied the moment its scene is
    /// known (2026-08-02).
    ///
    /// SwiftUI's `.frame(minWidth:)` on the WindowGroup's root does NOT
    /// constrain a Catalyst NSWindow — verified live 2026-07-28: the window
    /// drags straight past it, the chip strip overlapping the title bar well
    /// before the intended floor. `UIWindowScene.sizeRestrictions` is the real
    /// Catalyst API (AppKit-native apps use the SwiftUI modifier; a Catalyst
    /// window is still fundamentally a UIWindowScene).
    ///
    /// The floor comes from `PadLayout.macMinWindowSize` now, and that fixed a
    /// live bug: this call read a hardcoded 560 while CasberiApp's frame read
    /// `560 + railWidth`, and since only THIS one binds, the window's real
    /// floor sat 88pt under its stated intent from the day the rail landed —
    /// a 472pt content column, exactly what the frame's own comment believed
    /// it had prevented.
    ///
    /// Driven by `WindowSceneReader` rather than `onAppear`, for two reasons:
    /// the old code asked `UIApplication` for "the first foreground-active
    /// scene", which with two windows open can be the OTHER one (restricting
    /// it twice and this one never); and it fired once with no retry, so a
    /// scene that wasn't foreground-active at that instant was never
    /// restricted at all.
    private func applyMacWindowChrome(to scene: UIWindowScene) {
        scene.sizeRestrictions?.minimumSize = PadLayout.macMinWindowSize
        // **The window is one surface, top to bottom (2026-08-17).** Every
        // other pixel of this app is painted by the design system — the page
        // background, the crown pour, the six bleed hues — and the title bar
        // was the one strip of the window that was not. Hiding the title (and
        // owning no toolbar, which this app deliberately does not —
        // the chip rail IS the navigation) collapses that strip and lets the
        // page, and its pour, run to the top edge behind floating window
        // buttons.
        //
        // `windowScene.title` is STILL SET, on every source change, and that
        // is the half worth keeping: the name is what Mission Control, the
        // Window menu and ⌘` cycling read. What goes is the drawn bar, not the
        // window's identity — so nothing that identifies a window is lost, and
        // a person with three windows open can still tell them apart
        // everywhere the system names them.
        scene.titlebar?.titleVisibility = .hidden
        scene.titlebar?.toolbar = nil
        #if DEBUG
        applyMacWindowSizeOverride(to: scene)
        #endif
        updateMacWindowTitle()
    }

    #if DEBUG
    /// `-macWindowSize <W>x<H>` — pin THIS window to a size on launch.
    ///
    /// The Mac's layout branches on measured width (`PadLayout.railWidth`,
    /// `readingMaxWidth`, `minWidthForPane`) and every one of those branches is
    /// invisible from a screenshot of the size the window happens to open at.
    /// Until this existed the only way to see a narrow Mac window was to drag
    /// one by hand, which a headless run cannot do and which produces no record
    /// — so a resize bug could only ever be reported, never measured. Pairs
    /// with `-macSnapshot`: one launch per width gives a real before/after.
    ///
    /// It lowers `minimumSize` first, deliberately. `requestGeometryUpdate`
    /// CLAMPS to the restriction rather than refusing, so asking for a width
    /// below the floor without this returns "success" and silently hands back
    /// the floor — the harness would then measure the wrong window and report
    /// the layout as fine. Going below the shipped floor is the whole point of
    /// a floor test, and this is DEBUG-only, so no shipped window can reach it.
    private func applyMacWindowSizeOverride(to scene: UIWindowScene) {
        guard let spec = UserDefaults.standard.string(forKey: "macWindowSize") else { return }
        let parts = spec.lowercased().split(separator: "x")
        guard parts.count == 2, let w = Double(parts[0]), let h = Double(parts[1]),
              w > 200, h > 200 else {
            NSLog("[Casberi] macWindowSize: unreadable %@ (want WxH, e.g. 620x800)", spec)
            return
        }
        scene.sizeRestrictions?.minimumSize = CGSize(width: min(w, PadLayout.macMinWindowSize.width),
                                                     height: min(h, PadLayout.macMinWindowSize.height))
        let frame = CGRect(x: 40, y: 40, width: w, height: h)
        let ask = { [weak scene] in
            scene?.requestGeometryUpdate(.Mac(systemFrame: frame)) { error in
                NSLog("[Casberi] macWindowSize: REFUSED %.0fx%.0f — %@", w, h, error.localizedDescription)
            }
        }
        ask()
        // …and again after the window has settled. macOS RESTORES a window's
        // last frame, and that restore lands AFTER scene connection: measured
        // 2026-08-12, a launch asking for 1120 logged `padLayout: width=1120`
        // and then `width=780` — the previous run's remembered size — so the
        // snapshot showed a width nobody had asked for while the log said the
        // ask succeeded. The second ask is what makes the requested width the
        // one the harness actually measures.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1200))
            ask()
        }
        NSLog("[Casberi] macWindowSize: asked %.0fx%.0f", w, h)
    }
    #endif
    #else
    private func applyMacWindowChrome(to scene: UIWindowScene) {}
    #endif

    #if targetEnvironment(macCatalyst)
    /// `nil` reverts the title bar to the app's own display name (Info.plist
    /// `CFBundleDisplayName`) — the "All" case, so an unscoped feed reads as
    /// plain "Casberi" exactly as it always has.
    /// Exit Demo, from the Casberi menu.
    private func exitDemoFromMenu() {
        DemoLeave.run(context: modelContext, store: bridges, route: sceneState.route,
                      filter: sceneState.filter, chrome: chrome)
    }

    private func updateMacWindowTitle() {
        // THIS window's scene (multi-window, 2026-08-02). The old
        // `connectedScenes.first(where: .foregroundActive)` lookup answered
        // "whichever window is frontmost", so with two open, one window
        // changing source retitled the other.
        let room = filter.source == "All" ? nil : filter.source
        // THE DEMO'S MARK: the title bar is drawn for the demo's
        // length and says what the pill said; Exit Demo is in the Casberi menu.
        // The bar stays hidden: drawn, it gave the window a top
        // safe area the pane's column could not paint, a seam across the
        // pane. The title still names the demo everywhere the system names
        // a window; the mark you see is the rail's foot (`PlaceRail`).
        if DSDemoMark.inWindowTitle, DSDemoMark.marking {
            windowScene?.title = [room, String(localized: "Demo · Not your things")]
                .compactMap { $0 }.joined(separator: " — ")
        } else {
            windowScene?.title = room
        }
    }
    #endif

    // The toast is `ToastPill` / `ToastLayer` (Shell/ToastWindow.swift).

}

/// The §1 proxy card: KindGlyph + truncated title, gliding from above the
/// bar to the "All" chip, shrinking and fading. One keyframe pair.
private struct CaptureFlight: View {
    let flight: ShellChrome.Flight
    let target: CGRect
    var onDone: () -> Void
    @State private var flown = false
    /// Reduce Motion skips the flight entirely (2026-08-04): the
    /// proxy card exists ONLY to travel, so a still one is a card that appears
    /// over the feed for a third of a second and vanishes. `onDone` still
    /// fires, so the toast and the corpus behave identically.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let start = CGPoint(x: geo.size.width / 2, y: geo.size.height - 160)
            let end = target == .zero
                ? start
                : CGPoint(x: target.midX - geo.frame(in: .global).minX,
                          y: target.midY - geo.frame(in: .global).minY)
            HStack(spacing: DS.Space.s2) {
                KindGlyph(kind: flight.kind, size: 24)
                Text(flight.title)
                    .dsText(.subhead15).foregroundStyle(DS.textPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, DS.Space.s3)
            .padding(.vertical, DS.Space.s2)
            .dsInkFill()
            .frame(maxWidth: geo.size.width * 0.75)
            .scaleEffect(flown ? 0.3 : 1)
            .opacity(flown ? 0 : 1)
            .position(flown ? end : start)
            .onAppear {
                guard !reduceMotion else { onDone(); return }
                withAnimation(DS.Motion.standard) { flown = true }
                Task {
                    try? await Task.sleep(for: .milliseconds(Int(DS.Motion.duration * 1000) + 50))
                    onDone()
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// The safe-area inset the scrolling screens leave for the floating stack.
enum ShellMetrics {
    /// 120 was tuned for iPhone, where the gap is real space taken from a
    /// screen that has none to spare. Mac has no such scarcity, and at a
    /// window near its 480pt minimum height that same 120 read as content
    /// crowding right up against the bar (Mac polish, 2026-07-28) — more
    /// clearance costs Mac nothing, so it gets some. The bar stays floating
    /// glass either way (docs/build-brief.md §8: "the whole point of
    /// dropping the tab bar") — this widens its margin, not its design.
    static var bottomInset: CGFloat {
        ProcessInfo.processInfo.isMacCatalystApp ? 160 : 120
    }
    static let topInset: CGFloat = DS.Space.s2

    /// The air under a page's last row (user, 2026-12-03: "i barely have
    /// anything on my screen yet it scrolls and makes the title hidden").
    /// On the phone it is what the Move button covers and no more, so a page
    /// scrolls only once a row would sit under it.
    static var floor: CGFloat { PhoneHome.isOn ? 60 : bottomInset - 40 }
}

/// The shell's raised pages: a page made from words and Move's tray. Each
/// carries the Feed's whole environment, because a sheet inherits none on
/// Catalyst. A modifier of its own, so `RootShell`'s body stays
/// inside the type-checker's budget. (An app's own sheet, is
/// gone: on the phone an app's page pushes, and nothing raised it.)
private struct AppSheetHost: ViewModifier {
    let chrome: ShellChrome
    let sceneState: SceneState
    let bridges: BridgeStore
    let modelContext: ModelContext

    func body(content: Content) -> some View {
        content
        // A PAGE MADE FROM WORDS: the tray's "Everything with…"
        // rises here, with the same environment as an app's sheet.
        .sheet(item: Binding(get: { chrome.pivot }, set: { chrome.pivot = $0 })) { query in
            PivotPage(start: query)
                .dsRaisedStack()
                .environment(sceneState.route)
                .environment(sceneState.filter)
                .environment(sceneState.detail)
                .environment(bridges)
                .environment(chrome)
                .environment(\.modelContext, modelContext)
                .environment(\.locale, LanguageStore.shared.locale)
                .presentationDragIndicator(.visible)
                .presentationBackground(DS.themedPage)
                .padSheet()
        }
        #if DEBUG
        // `-pivot "<words>"` composes the first page the words resolve to,
        // 6s after mount (NSLogs `pivot:` and each offer).
        .task {
            guard let words = UserDefaults.standard.string(forKey: "pivot") else { return }
            try? await Task.sleep(for: .seconds(6))
            _ = ContactIndexSources.rebuild(context: modelContext)
            let apps = bridges.bridges.filter { $0.status != .paused }.map(\.name)
            let offers = PivotCompose.resolve(words, apps: apps, categories: CategoryOrder.current)
            for q in offers { NSLog("[Casberi] pivot| %@ | %@", words, q.offer) }
            if let first = offers.first {
                let found = PivotCompose.things(for: first, context: modelContext)
                NSLog("[Casberi] pivot: %@ | %d things | %d related", first.offer, found.count,
                      PivotCompose.related(found, excluding: first).count)
                chrome.pivot = first
            }
        }
        #endif
        // Move, as a tray.
        .modifier(MoveTrayPresenter(chrome: chrome, route: sceneState.route, bridges: bridges, context: modelContext))
    }
}

#if targetEnvironment(macCatalyst)
/// The demo's two Mac hooks, as ONE modifier on the shell's
/// chain: the window title follows the demo in and out, and the Casberi
/// menu's Exit Demo leaves it. A struct of its own because the shell's chain
/// is at the type-checker's budget — two more `onChange` closures on it
/// tipped an unrelated DEBUG probe over (2026-10-18).
private struct MacDemoWatch: ViewModifier {
    let demoActive: Bool
    let exitRequest: Int
    let onTitle: () -> Void
    let onExit: () -> Void

    func body(content: Content) -> some View {
        content
            .onChange(of: demoActive) { _, _ in onTitle() }
            .onChange(of: exitRequest) { _, _ in onExit() }
    }
}
#endif

/// Opens what the icon's long press asked for (`QuickActions`): at once on a
/// running app, a beat after mount on a cold launch, so the Wallet has its
/// accounts before a page is asked of it. Leaves any sheet first.
private struct QuickActionLanding: ViewModifier {
    let chrome: ShellChrome

    func body(content: Content) -> some View {
        content
            .task {
                try? await Task.sleep(for: .seconds(1))
                land()
            }
            .onReceive(NotificationCenter.default.publisher(for: QuickActions.received)) { _ in land() }
    }

    @MainActor private func land() {
        guard let kind = QuickActions.pending else { return }
        NSLog("[Casberi] quickAction: landing %@", kind.rawValue)
        QuickActions.pending = nil
        switch kind {
        case .move: chrome.moveTray = true
        case .risks: chrome.openWalletPage(.threats, fromActivity: nil)
        case .transactions: chrome.openWalletPage(.activity, fromActivity: nil)
        case .privacy: break
        }
    }
}

/// `-leadCycleProbe`'s earlier rows, deleted before it lands another (DEBUG
/// probe only): three on one day grouped, and a grouped lead never turns.
@MainActor private func clearLeadCycleProbes(in context: ModelContext) {
    for source in ["Trello", "Slack"] {
        let rows = (try? context.fetch(FetchDescriptor<Thing>(
            predicate: #Predicate { $0.source == source }))) ?? []
        for row in rows where row.sourceRef?.hasPrefix("leadCycleProbe:") == true {
            context.delete(row)
        }
    }
    try? context.save()
}
