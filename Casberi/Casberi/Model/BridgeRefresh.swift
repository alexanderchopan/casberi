import Foundation
import SwiftData

/// One foreground refresh for every connected polling bridge (RSS, Bluesky,
/// Pinterest, and each connected token bridge). RootShell fires it on
/// scenePhase → .active; screens can reuse it (e.g. pull-to-refresh) instead of
/// repeating the guard-then-Task shape per bridge. Each bridge refreshes
/// independently, fire-and-forget, on the main actor.
@MainActor
enum BridgeRefresh {
    /// Spreads a foreground refresh's ~45 independent bridge Tasks instead of
    /// firing every one in the same instant (2026-07-15 — no cap or stagger
    /// existed before this). Each bridge still refreshes fully independently —
    /// this only delays ITS OWN first `await`, never queues one bridge behind
    /// another — so a slow bridge still can't block a fast one.
    ///
    /// Two paces since 2026-08-06 (the post-271 "laggy at open" report, see
    /// `SweepClock`): the AUTOMATIC scenePhase sweep holds the whole pass for
    /// a lead-in — past the first-scroll moment it used to land on — and then
    /// spaces slots 120ms apart, since every slot's decode+insert half runs on
    /// the main actor and 40ms packed all ~45 of them into the opening two
    /// seconds. A pull-to-refresh keeps the original 0ms lead-in and 40ms
    /// spacing: the gesture's contract is immediacy, and the person is
    /// watching the spinner, not scrolling.
    ///
    /// The delay arrives ALREADY COMPUTED (`slot()` returns milliseconds, not
    /// an index) so a pass's pace is fixed at the instant it dispatches. Read
    /// from shared state in here instead, a pull-to-refresh landing while an
    /// automatic sweep is still staggering would re-pace that sweep's
    /// not-yet-woken slots to the pull's own 0/40 — collapsing the thirty
    /// still to come into one burst, which is precisely the stall the lead-in
    /// exists to prevent, arriving at the one moment nobody would look for it.
    private static func stagger(_ delayMs: Int) async {
        guard delayMs > 0 else { return }
        try? await Task.sleep(for: .milliseconds(delayMs))
    }

    /// One bridge pass's task, with the coalescer's flag raised (PERF,
    /// 2026-09-08). Every slot below is `landingTask { … }` rather than
    /// `Task { … }` so that each pass's end-of-pass `saveHonestly()` — and
    /// any it makes from a child task — is one REQUEST to `SaveCoalescer`
    /// rather than one save, and ~45 saves a sweep (each re-running every
    /// mounted `@Query`) become a handful. The task-local is inherited by
    /// child tasks and unstructured `Task {}`s, never by `Task.detached`,
    /// which is what a bridge's pure-compute hops use. Nothing else changes:
    /// still fire-and-forget, still the main actor, still independent.
    @discardableResult
    static func landingTask(_ work: @escaping @MainActor @Sendable () async -> Void) -> Task<Void, Never> {
        Task { @MainActor in
            // Home's typing bubble ends with the sweep's last slot (`SweepAsking`).
            let counted = SweepAsking.shared.began()
            defer { SweepAsking.shared.ended(counted) }
            await SaveCoalescer.$landing.withValue(true) { await work() }
        }
    }

    /// When the whole sweep last ran — a rapid background→active bounce
    /// (a notification glance, Face ID, control center) used to re-fire all
    /// ~25 bridges every time (2026-07-21: no cooldown existed at all). The
    /// per-bridge `running` guards only stop a bridge overlapping ITSELF;
    /// they never stopped back-to-back sweeps.
    private static var lastSweep: Date?
    /// Whether the room last landed on was the Wallet (`FeedScreen.streamBlock`
    /// writes it on every land). It orders the sweep's wallet slot and
    /// nothing else, so a wrong guess costs a few seconds, never a read.
    static var walletShown = false
    private static let minSweepInterval: TimeInterval = 45

    /// Per-heal throttle (2026-07-24 perf): the pure DELETE-SYNC passes —
    /// removing rows whose upstream item is gone (Photos/Calendar) — are
    /// cleanup, not fresh content, so they needn't run on every foreground the
    /// way the "land new items" refreshes do. Each runs at most once per
    /// `healInterval`, keyed in UserDefaults so the throttle survives relaunch.
    /// A deleted item lingering a few extra minutes is invisible; a full
    /// source-wide fetch+diff on every foreground is not free. (Bluesky/
    /// Mail heals already carry their own 1h network throttle.)
    private static let healInterval: TimeInterval = 600
    static func dueForHeal(_ key: String) -> Bool {
        let k = "heal.due.\(key)"
        let now = Date.now.timeIntervalSince1970
        guard now - UserDefaults.standard.double(forKey: k) > healInterval else { return false }
        UserDefaults.standard.set(now, forKey: k)
        return true
    }

    /// `force: true` (pull-to-refresh) always runs live, matching the
    /// gesture's own contract of bypassing every other TTL/cache in the
    /// refresh path — only the automatic scenePhase-driven sweep is gated.
    /// WHO A PULL ASKS (prd §619, 2026-09-05) — the connected seats, in the
    /// store's own order, by the name `BridgeIcon` draws. This is what the
    /// refresh shower rains as tiles, so it is defined here beside the sweep
    /// it describes rather than guessed by the view: "connected" is exactly
    /// the gate every branch of `refreshAllConnected` reads. Narrowed to one
    /// category for a folded room's pull; nil means the whole sweep.
    static func roster(store: BridgeStore, category: String? = nil) -> [String] {
        store.bridges
            .filter { $0.status == .connected }
            .map(\.name)
            .filter { category == nil || CategoryFold.isMember($0, of: category!) }
    }

    /// **THE PRIVATE PLACES A WALLET PULL ASKS, AND RAINS (prd §1712).**
    /// `roster` names a seat only once it is lit, so the Wallet's pull rained
    /// Wallet and Safe (user, 2026-11-07: "should also show the Aztec icon,
    /// not just safe", then "also include the privacy pools one and rail
    /// gun"). Each tile below stands for a read the pull makes:
    /// - **Railgun and Privacy Pools**: `WalletIngest.refresh` asks both
    ///   for every followed Ethereum address, lit or not (their sweeps are
    ///   never seat-gated, §207, §268); your private balance's notes are
    ///   asked again too (`PrivateMoneyStore.pull`).
    /// - **Aztec**: your private account, read again (`AztecAccountStore.pull`).
    /// A seat already in `roster` is not named twice. The demo rains each and
    /// reads nothing, as every demo seat does.
    static func privateRoster(after roster: [String]) -> [String] {
        var out = roster
        func add(_ name: String) { if !out.contains(name) { out.append(name) } }
        let demo = DemoMode.isActive
        let wallets = WalletStore.shared
        let followsEthereum = wallets.addresses.contains { watch in
            ENS.isHexAddress(watch.address) || wallets.resolvedForm(of: watch.address).map(ENS.isHexAddress) == true
        }
        let privateBalance = PrivateMoneyStore.shared.pull()
        if demo || followsEthereum { add("Railgun") }
        if demo || followsEthereum || privateBalance { add("Privacy Pools") }
        if AztecAccountStore.shared.pull() { add(AztecAccountStore.walletSymbol) }
        return out
    }

    static func refreshAllConnected(context: ModelContext, store: BridgeStore, force: Bool = false) {
        // THE DEMO REACHES NOTHING (2026-08-07). Not a nicety and not merely
        // privacy — the demo marks 60-odd seats connected and watches a wallet
        // address that does not exist, and the keyless wallet paths ride the
        // watched list rather than any credential. So an ungated sweep would
        // fire real RPC reads for a made-up address on somebody's first run,
        // and then write what came back: `WalletIngest` would record a fresh
        // value sample of ZERO over the seeded curve, which renders as a
        // balance that fell off a cliff — the "flat curve reads as went to
        // zero" failure `agent-panel-selftest` exists to prevent, arriving by
        // a route that self-test cannot see.
        //
        // `force` does NOT override this, unlike every other gate here: a
        // pull-to-refresh is a request for fresher data, and in the demo there
        // is no fresher data to get — only real requests and a chance to
        // corrupt the seed. Nothing about the demo is time-sensitive, so the
        // gesture costs nothing by doing nothing.
        //
        // ONE exception, and it's a re-seed not a read (2026-08-11):
        // `TokenPulse.pulses` is in-memory only, so a fresh launch/relaunch
        // starts it empty — this is the exact spot a REAL launch's sweep
        // would have refreshed it, so it's the right spot for the demo's
        // synthetic equivalent too. No network, never reads `DemoMode`'s own
        // wallet address, and it's a no-op once already seeded this process.
        if DemoMode.isActive {
            TokenPulse.shared.reseedDemoIfNeeded()
            return
        }
        if !force, let last = lastSweep, Date.now.timeIntervalSince(last) < minSweepInterval { return }
        lastSweep = .now
        // **THE MAC CARRIES NO WALLET (prd §1893):** no wallet app, account,
        // chain or private balance is read there. One constant, not
        // `WalletHere`, because the harnesses compile this file alone.
        #if targetEnvironment(macCatalyst)
        let wallet = false
        #else
        let wallet = true
        #endif
        // OFAC's sanctioned addresses for Move's checks (prd §1513): once a
        // day, whole, with an account on this phone.
        if wallet { MoveChecks.refreshSanctionsIfDue() }
        // This pass's pace, fixed here rather than read per slot — see
        // `stagger`.
        let leadInMs = force ? 0 : 1800
        let slotSpacingMs = force ? 40 : 120
        // Where this pass's time goes, when `-sweepTimer YES` asked (2026-08-06).
        // Off, this is one `Bool` read; on, it is the only view of the main-actor
        // stalls a foreground sweep causes — the thing `perf.sh` cannot see,
        // since none of its three numbers touch this path. See `SweepClock`.
        SweepClock.beginPass(force: force)
        // What the LAST pass learned about who is still letting us in — see
        // `BridgeHealth.reconcile` for why it reads the previous pass rather
        // than this one. Pure local bookkeeping over ~60 seats, no request.
        BridgeHealth.reconcile(store: store)
        // Pasted keys travel through iCloud Keychain (prd §1162): carry any
        // key an earlier build kept device-only across once, then give every
        // key that arrived from the other device its seat — before the loops
        // below, so a key that just arrived is read on this same pass.
        TokenVault.migrateToSynced()
        // A list a locked launch could not read is read now, before anything
        // below registers a seat into it (prd §1361); then, once, the seats
        // the lost list dropped come back from what their apps brought in.
        store.hydrateIfNeeded()
        // The watched wallets too, and your account back in them, every
        // foreground: a locked launch read neither (prd §1592).
        WalletStore.shared.hydrateIfNeeded()
        WalletStore.shared.keepYourAccount()
        store.restoreSeatsFromRows(context: context)
        store.reconcileKeyedSeats()
        // Returns this slot's DELAY IN MILLISECONDS, not its index — so every
        // `stagger(s)` below carries its pass's pace with it.
        var nextSlot = 0
        func slot() -> Int {
            defer { nextSlot += 1 }
            return leadInMs + nextSlot * slotSpacingMs
        }
        // Gated on BridgeStore so a never-connected bridge is never
        // silently asked.
        func connected(_ id: String) -> Bool {
            store.bridges.contains { $0.id == id && $0.status == .connected }
        }
        // Privy Home (prd §803c) — the app list changes when you sign in to a
        // new app, and each pass also re-reads a bounded set of balances, so
        // it rides the same ten-minute throttle and by-name pause.
        let privyPaused = store.bridges.contains { $0.id == PrivyHomeFeed.seatID && $0.status == .paused }
        if wallet, PrivyHomeAuth.connected, !privyPaused,
           force || BridgeRefresh.dueForHeal("privy.home") {
            let s = slot(); BridgeRefresh.landingTask { @MainActor in
                await BridgeRefresh.stagger(s)
                _ = await sweepTimed("privy.home") { await PrivyHomeLive.refresh(context: context) }
            }
        }
        // One publisher, one feed — its own slot rather than riding RSS's,
        // because a NerdWallet row is stamped `NerdWallet` and a person who
        // has not turned the seat on must pay nothing for it.
        // The two finance seats (§780b) — each sweeps only while its own
        // session is in the Keychain, so a person who never connected pays
        // nothing for either.
        if wallet, AcornsAuth.connected {
            let s = slot(); BridgeRefresh.landingTask { @MainActor in
                await BridgeRefresh.stagger(s)
                _ = await AcornsIngest.refresh(context: context)
            }
        }
        if wallet, RocketMoneyAuth.connected {
            let s = slot(); BridgeRefresh.landingTask { @MainActor in
                await BridgeRefresh.stagger(s)
                _ = await RocketMoneyIngest.refresh(context: context)
            }
        }
        // Your money on a network without the recovery key (prd §1442m): a
        // few reads per network, at most every ten minutes, and a row under
        // Needs you when this phone can fix it. Never signs: that is Face ID.
        if wallet, YourAccountKey.address != nil {
            let s = slot(); BridgeRefresh.landingTask { @MainActor in
                await BridgeRefresh.stagger(s)
                await YourAccountProtection.check()
                // Your own account, when its key reached iCloud Keychain after
                // this phone had made another (prd §2042).
                await YourAccountArrived.check()
                // Round-ups' first move, once it is on Ethereum.
                await RoundUpsFirstMove.shared.check()
                // The monthly recovery check's row (prd §1515).
                await MainActor.run { RecoveryCheckState.shared.refresh() }
            }
        }
        // What the articles actually SAY (2026-08-06) — a bounded, ledgered
        // read of the pages RSS rows already link to, into
        // retrieval-only `enrichedText`. Its own slot: it is several fetches
        // against several publishers and has no business delaying the landing
        // pass above. Self-retiring — returns at once when every recent row
        // has been read or has run out of attempts.
        if !RSSStore.shared.feeds.isEmpty {
            let s = slot(); BridgeRefresh.landingTask { @MainActor in
                await BridgeRefresh.stagger(s)
                _ = await sweepTimed("feeds.articleText") { await FeedArticleText.sweep(context: context) }
            }
        }
        // A link whose name or picture never landed, asked again (2026-09-22,
        // `LinkHeal`). Unconditional: a dropped or shared link needs no
        // connection. Self-retiring like the pass above — bounded to recent
        // rows, two tries each.
        do {
            let s = slot(); BridgeRefresh.landingTask { @MainActor in
                await BridgeRefresh.stagger(s)
                _ = await sweepTimed("links.heal") { await LinkHeal.sweep(context: context) }
            }
        }
        if connected("contacts") {
            // The bare re-scan — refresh must never re-present the permission
            // dialog; it runs only when access is already granted.
            let s = slot(); BridgeRefresh.landingTask { @MainActor in
                await BridgeRefresh.stagger(s)
                _ = await ContactsIngest.refresh(context: context)
            }
        }
        // Apple Wallet (prd §313). Gated on the bridge's OWN flag rather than
        // the catalog seat: the seat is registered by a successful read, so
        // gating on it would mean a device that connected but has nothing yet
        // never reads again. `refresh` re-checks authorization itself and
        // never re-presents the system prompt (the Contacts rule).
        if AppleWalletBridge.connected {
            let s = slot(); BridgeRefresh.landingTask { @MainActor in
                await BridgeRefresh.stagger(s)
                _ = await AppleWalletBridge.refresh(context: context, store: store)
            }
        }
        let walletTokens: Set<TokenBridge> = [.bitrefill, .privacy, .wise, .simplefin]
        for bridge in TokenBridge.allCases where bridge.connected && (wallet || !walletTokens.contains(bridge)) {
            let s = slot(); BridgeRefresh.landingTask { @MainActor in
                await BridgeRefresh.stagger(s)
                _ = await TokenIngest.refresh(bridge, context: context)
            }
        }
        // Peer & Privacy Pools ride the watched wallets automatically (prd
        // §207) — reflect that in the catalog every foreground: connected
        // while a wallet is watched, dropped when the last one goes.
        store.reconcileWalletSeats()
        // A phone that signs for a Safe reads that Safe's queue with no wallet
        // watched at all (prd §1249); with one watched, `WalletIngest.refresh`
        // below carries the phone's Safes in the same pass.
        if wallet, WalletStore.shared.addresses.isEmpty, SafeSigner.hasAnyKey {
            let s = slot(); BridgeRefresh.landingTask { @MainActor in
                await BridgeRefresh.stagger(s)
                _ = await SafeBridge.syncNow(context: context)
            }
        }
        if wallet, !WalletStore.shared.addresses.isEmpty {
            // **THE WALLET ON SCREEN GOES FIRST (docs/specs/wallet-perf-spec.md C4).**
            // Its slot sat behind some thirty others, up to ~6s after the
            // lead-in; standing on the Wallet, it takes the first slot's time
            // and no one else's slot moves.
            let s = BridgeRefresh.walletShown ? leadInMs : slot()
            BridgeRefresh.landingTask { @MainActor in
                await BridgeRefresh.stagger(s)
                _ = await WalletIngest.refresh(context: context)
                // The dates §790 fixed only going forward (prd §792).
                if BridgeRefresh.dueForHeal("wallet.transferTimes") {
                    await WalletIngest.healUntimedTransferDates(context: context)
                }
            }
            // The wallet's value-sample + faces pass (2026-07-15): fetch the
            // full holdings so a sample is recorded from a plain foreground on
            // Home, not only from the Wallet screen. Holdings sample-throttle
            // at 4h. Faces resolve here too, so a wallet wears its ENS avatar
            // before you ever open its screen.
            let s2 = slot(); BridgeRefresh.landingTask { @MainActor in
                await BridgeRefresh.stagger(s2)
                _ = await WalletIngest.topHoldingsByWallet()
                await WalletStore.shared.loadAvatars()
                // What your own wallets call themselves (prd §597) — ENS, Wei
                // and Gwei primary names, so a wallet pasted as bare hex stops
                // reading as `…44b1` everywhere. Bounded by the watch cap
                // itself (five), and by `AddressNames`' own freshness window,
                // so a foreground almost always buys nothing.
                await AddressNames.shared.fill(
                    WalletStore.shared.addresses.map(\.address))
                // Then the BOOK and the month's counterparties (2026-09-25,
                // the spec's open step): a wallet entry nobody named takes
                // its ENS or Base name and leaves `Not named yet` by itself;
                // a counterparty you dealt with this month is named before
                // its row asks. `perPassBudget` bounds the pass, the
                // freshness window makes a settled book cost nothing.
                await AddressNames.shared.fill(
                    AddressBook.shared.all.map(\.address)
                    + ContactIndexSources.recentCounterparties(context: context))
                // What the book's addresses say about themselves on web3.bio
                // (prd §1025): a bio and the handles their names link, which
                // become "Same person?" suggestions and never merges. Book
                // only, newest first, six a pass, a fortnight's freshness.
                await ContactProfiles.shared.fill(
                    AddressBook.shared.all.sorted { $0.addedAt > $1.addedAt }.map(\.address))
                // The Addresses index, after the names landed (prd §916,
                // section 2.4): stores and ledger only, no network, behind a
                // still hand so a sweep never lands inside a gesture (§666).
                await GestureGate.idle()
                ContactIndexSources.rebuild(context: context)
            }
        }
        // The watchlist's price pulse, its widget and the pinned price left
        // with Markets (prd §1529).
        if connected("walletbeat") {
            let s = slot(); BridgeRefresh.landingTask { @MainActor in
                await BridgeRefresh.stagger(s)
                _ = await WalletbeatIngest.refresh(context: context)
            }
        }
        // ENS (prd §534) — the watch lives in the corpus (the thing IS the
        // follow), the seat gates the foreground poll: a
        // person who never connected it pays nothing, and a disconnected seat
        // stays disconnected.
        if wallet, connected("ens") {
            let s = slot(); BridgeRefresh.landingTask { @MainActor in
                await BridgeRefresh.stagger(s)
                _ = await ENSIngest.refresh(context: context)
            }
        }
        if connected("l2beat") {
            let s = slot(); BridgeRefresh.landingTask { @MainActor in
                await BridgeRefresh.stagger(s)
                _ = await L2beatIngest.refresh(context: context)
            }
        }
        // CardPointers (prd §420). Gated on the SUBSCRIPTION as well as the
        // seat: every tool there refuses an account without CardPointers+, so
        // a sweep for one is a guaranteed round trip to be told no, on every
        // foreground, forever. `CardPointersIngest.refresh` re-checks the same
        // thing — this is the cheap gate, not the only one.
        if wallet, connected("cardpointers"), CardPointersAuth.isPro {
            let s = slot(); BridgeRefresh.landingTask { @MainActor in
                await BridgeRefresh.stagger(s)
                _ = await CardPointersIngest.refresh(context: context)
            }
        }
        // Every slot is now dispatched, so the pass's own dispatch window is
        // known exactly — tell the clock, or it closes the pass in the quiet
        // between two widely-staggered slots and reports half a sweep. Only
        // measurable here: `nextSlot` is this pass's real slot count, which
        // depends on what this person has connected.
        SweepClock.holdPass(for: .milliseconds(leadInMs + nextSlot * slotSpacingMs))
        // (`nextSlot` is the count, so this is the delay the NEXT slot would
        // have had — one spacing past the last real one, which is the margin
        // we want anyway.)
    }
}
