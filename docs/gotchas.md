# SwiftUI, UIKit and simulator gotchas — the long form

CLAUDE.md keeps one line per gotcha: the rule and where it bites. This file keeps each entry in full — the build it cost, the measurement, the reasoning — verbatim as it stood in CLAUDE.md.

## Moved from CLAUDE.md (2026-09-14)

Verbatim. CLAUDE.md now carries a one-line index entry for each, pointing here.

- **`booted` is ambiguous with two simulators up** (2026-07-21): a second Claude session boots its own device, and from that moment every `xcrun simctl … booted` (install, launch, screenshot) may resolve to THEIR device — as can computer-use/simulator-MCP taps, which pick the frontmost. The symptom reads as a stale build: your new strings are in the binary, the screen shows the old UI, and the app randomly leaves the foreground (they terminated it). Pin the udid on every call (`xcrun simctl list devices booted` to get it, then `xcrun simctl launch <udid> …` and the simulator tool's own `udid:` argument) the moment a second device appears.
- **Verify the INSTALLED binary, not just the newest one** (2026-07-16): `ls -dt` globs across EVERY `Casberi-*` DerivedData dir, so when a second Claude session is building concurrently it can serve you THEIR app — which silently lacks your probe hooks. The symptom is maddening: `probeArgs:` logs your args correctly, and the hooks just never fire (they're absent from the binary, so `string(forKey:)` finds nothing to match). Three runs were misdiagnosed as rate limits and regressions before this was spotted. Check the bundle you actually installed: `strings "$(xcrun simctl get_app_container booted com.casberi.app app)/Casberi" | grep -c '^myHookKey$'` — 1 means it's really there. Concurrent sessions also share one build DB (`database is locked` → just retry until it clears).
- **A quick action is REGISTERED on the app delegate and DELIVERED to the scene delegate (2026-08-14).** `application(_:performActionFor:completionHandler:)` is never called in a scene-based app — which every SwiftUI `App` is; the action goes to `windowScene(_:performActionFor:)`, and a COLD launch arrives as `UIScene.ConnectionOptions.shortcutItem`. Shipped broken for eleven days and looked healthy, because registering and handling are different delegates. `Shell/QuickActions.swift` owns both doors; the durable flag and the `QuickAction.received` notification are both needed, and neither is reachable by any harness here. **STANDING RULE: for any UIKit hook concerning the SCENE — quick actions, state restoration, cold-launch URL/activity continuation — check which delegate the current lifecycle delivers it to before writing the handler; getting it wrong fails silently, and silent here reads as "the app opened normally".**
- **A feed ROW never carries a presentation of its own — one screen, one `.sheet` (third time paid for, 2026-07-28).** `FeedScreen` presents through exactly ONE `.sheet(item: $feedSheet)` (`FeedSheetRoute`) because five sibling `.sheet` modifiers on the screen made the first tap silently self-dismiss. The same rule reaches DOWN the tree: a `.sheet` attached to a view INSIDE a `List` row resolves to the same presenting UIViewController, so the row's tap starts the thing sheet and the row's own sheet modifier tears it back down mid-transition — the sheet rises PART WAY and closes again. Symptom, user-reported: "opening fc feed items doesn't work, it opens half way and closes". Cause: the 2026-07-27 social pass moved `ReplyingToLine` and `SocialQuoteCard` — both `Button` + `.sheet(isPresented:)`, correct inside `ThingSheetView`, which is itself a presented sheet — into `PostCard`/`SocialThreadCard`, i.e. into feed rows. Farcaster wore it worst because nearly every cast it lands has a parent or a quote (channel casts, mentions and likes are mostly replies), so nearly every fc row grew the extra sheet. THE RULE: a row is a read with ONE gesture (tap → the thing sheet, ruling 2026-07-16); anything walkable inside it renders as context (`allowsHitTesting(false)`), and the walk lives in the sheet, which routes through its own single presentation (`ThingSheetView.walkingTo`). A component used in BOTH places takes a flag (`SocialQuoteCard.walkable`) rather than presenting unconditionally.
- **Decorative motion during a refresh must be CoreAnimation, not SwiftUI** (2026-07-28, user: "the rain pour always lags on pages"). SwiftUI interpolates `.offset`/`.opacity` per frame on the MAIN actor — and every ingest in this app is `@MainActor` (inserts/deletes on the main context, each re-emitting the feed's `@Query`), so a pull-to-refresh delight animates in exactly the window where the main thread is least able to draw it. It stuttered by construction, every time. `Design/TileRain.swift` now deals `CALayer` tiles with a `CAAnimationGroup` (position + opacity, `beginTime` for the stagger, `.backwards` fill), which the render server drives out of process — smooth while the main thread is blocked solid. Corollary from the same fix: ONE gesture deals ONE shower. `refreshFeed()` bumped `chrome.refreshPulse` a second time a few ms after `.refreshable` already had, re-dealing the in-flight drops over the same identities.
- A SwiftData `#Predicate<Thing> { $0.tags.contains(x) }` (`tags` is a transformable `[String]` attribute) COMPILES clean but crashes at RUNTIME — EXC_BAD_ACCESS/SIGSEGV inside CoreData's `_NSCoreDataStringSearch` mid-SQLite-fetch (found 2026-07-21 scoping `ProjectDetailScreen`'s `@Query` to a project's tag as a perf win; reproduced by opening a project, confirmed via crash report, reverted). Plain string-equality predicates (`$0.source == source`) are fine and already used throughout `Model/IngestSupport.swift` — the crash is specific to `.contains` on an array-typed attribute, which SwiftData can't safely push down to SQL here. Filter tag membership in Swift AFTER an unscoped fetch instead; don't reintroduce a tags-array predicate without verifying against a real on-device fetch first.
- `navigationDestination(item:)` gates on VALUE EQUALITY, and SwiftUI writes its own `nil` back into that binding when the pushed screen dismisses — the catalogue-door mint-stamp saga (user: "I have to click it a few times", 2026-07-22). SUPERSEDED 2026-07-22: `HomeRoute` no longer uses `navigationDestination(item:)` at all. Multiple sibling item bindings anchored to the same `NavigationStack` root turned out not to nest — pushing a bridge setup screen (`bridgePush`) while the Apps door (`push`) was open silently dropped Apps out of the real stack, so the native back chevron on a connect screen (Coinbase, Kalshi, …) landed on the Feed instead of the Apps catalog it was opened from. The fix: ONE ordered array, `HomeRoute.path: [HomeRoute.Node]`, bound to `NavigationStack(path:)` in `MainSurface` and resolved via a single `navigationDestination(for: HomeRoute.Node.self)`. Appending is never gated by value equality, so the old mint-stamp workaround (`HomeRoute.Push`, a struct pairing a door with a mint stamp) is gone too — every `path.append` is a real array mutation SwiftUI has never seen before, and an early push sitting in `path` before the stack mounts renders correctly on the first frame (read directly, not edge-triggered) with no re-landing dance. Corollary: a plain (valueless) `NavigationLink { Destination() }` pushes a frame the bound `path` array doesn't track — appending to `path` while one is on top drops it (the stack resyncs to `path`'s own count). Any screen that might later have something pushed onto it via `HomeRoute` needs its OWN entry pushed through `route.path` (`NavigationLink(value:)` against a `HomeRoute.Node` case), not a plain NavigationLink — see `AppsScreen.swift`'s `catalogTap`. (The product page that was this rule's own example is deleted.)
- **The first frame walks a deep SwiftUI tree and has overflowed the main stack THREE times (2026-07-10, 07-13, 07-15).** It reads as infinite recursion and is not. Two build settings are load-bearing and must not be removed without ~10 install+cold-launch cycles (`scripts/verify.sh` automates exactly that): `OTHER_LDFLAGS -Wl,-stack_size,0x800000` (8MB main stack) and `ENABLE_DEBUG_DYLIB = NO`. **THE RULE, paid for three times: if it recurs, FLATTEN the composition tree, not more stack** — any new card at an EAGER screen HEAD renders flat; the generic `Widget`/`Row` path (~12 levels/row) is fine deeper in a scroll but too deep to stack at the head. → docs/prd.md
- **A `ModelContext` walked OFF the main actor is a SIGSEGV that reads like the liveness class and is not it (2026-09-05).** `SpotlightIndex.reindexAll` was not `@MainActor`, so `await SpotlightIndex.reindexAll(context: modelContext)` at launch hopped to the cooperative pool and walked the main context from a background thread while the main thread built the feed off it — two `EXC_BAD_ACCESS` reports in one afternoon, inside SwiftData under `Thing.tags.getter`, faulting thread `com.apple.root.user-initiated-qos.cooperative`, main thread in `MainSurface.things.getter`. No delete anywhere, just the wrong thread; timing-dependent, so it survived every launch cycle the pass runs. THE RULE: any `async` function handed the main `ModelContext` is `@MainActor`; read the FAULTING THREAD's queue name in a report before reaching for the liveness corollaries.
- **A root-level `.redacted` (or any root `@State` write) on BACKGROUND is a scene-update watchdog kill (2026-09-05).** Builds 511 and 521 died `0x8BADF00D`; the 10s allowance is WALL CLOCK and a backgrounded app is throttled (measured: 10.279s at **16%** CPU), so a ~1.5s render exceeds it. **THE RULE: the app-switcher cover is `Shell/PrivacyCover.swift`'s opaque `UIWindow` at `.alert + 1` — never a modifier on the shell — and nothing writes root-view `@State` on a scene-phase change.** Mechanical as check D of `scripts/privacy-cover-audit.py`. Unreachable by every harness here.
- **A BACKGROUND LAUNCH still connects the scene, and building the shell there is the same watchdog (2026-09-07).** Build 534 died `0x8BADF00D` 43s old, never on screen — a `BGAppRefreshTask` had launched the app and the window scene connected anyway. **THE RULE: `BackgroundLaunch` asks the SCENE (`connectedScenes` + `activationState`), NOT `UIApplication.applicationState` in `didFinishLaunchingWithOptions`** — that value is derived from scenes, none connected at that callback, so it reads `.background` on EVERY launch and build 537 shipped a blank Mac window. Four mount doors, and it NEVER unmounts (tearing down on background is the root-invalidation hang again); anything arriving without a window stays ABOVE the gate. `scripts/background-launch-audit.py`; no machine here can background-launch anything.
- **A ROOM MATERIALISED ITS OWN `@Query` FOUR TIMES PER BODY PASS (2026-09-08).** Build 537 died `0x8BADF00D` process-exit, and it is the one watchdog of this family whose report symbolicates — `FeedScreen.roomBody.getter`, with `SwiftData` → `Encodable.encode(to:)` under it. **Reading a `@Query` array is a FETCH PLUS A PER-MODEL `Codable` SNAPSHOT, and it is not cached between reads.** THE RULE: **bind the room's array ONCE per body pass and answer every derived question from that binding** — never re-read the query for a yes/no, never fetch one to key an ANIMATION, and never read it to build a `.task(id:)` key for a task that will return (`corpusRevision`'s own ruling, owed to every key). Mechanical as `scripts/query-read-audit.py`; its companion report, build 534, is a scene-update watchdog whose stack is one LAYOUT pass and which carries no Casberi frame and no surviving dSYM, so it names no view. → docs/verify.md
- **A SHEET DRAG LAYS OUT ITS HOSTING VIEW SYNCHRONOUSLY, ON EVERY OFFSET — so a `List` behind a sheet must draw a BOUNDED number of rows (2026-09-08).** Build 539's `0x8BADF00D`, the fourth of the root-invalidation hang's family and the first a finger started; `PersonRoomScreen` drew every row about one person, unbounded, and SwiftUI's per-row index walk makes one update O(rows × sections). `Model/RowWindow.swift` is the bound → docs/verify.md
- **A `UserDefaults` WRITE INSIDE A LOCK IS A DEADLOCK WITH EVERY VIEW BODY (2026-09-14).** `UserDefaults.set` posts `didChangeNotification` synchronously on the calling thread, and any app with an `@AppStorage` has SwiftUI's observer on it: `userDefaultsDidChange` → `Update.enqueueAction` → the update lock EVERY BODY HOLDS. So a sweep holding `BridgeHealth.lock` and writing defaults inside it deadlocks against any body reading the same store — all 55 account pages do, through `AccountPageState.of`. Build 570's `0x8BADF00D`, reported as *"touching the app catalog icon in top is inactive and leads to crashing on multiple pages"*: the door was fine, the main thread was dead, so every control on every page was. **THE RULE: nothing inside a lock the main thread can contend may call out to observers — persist through `Model/DefaultsWrite.swift` (one serial queue, keeping the same-key ordering the write was inside the lock FOR).** Mechanical as `scripts/defaults-lock-audit.py`; unreachable by every harness and probe here
- **Chrome pinned INSIDE an `.id()` subtree is destroyed by the very transition it commands (2026-08-11).** A `.safeAreaInset` declared on `FeedScreen` (which carries `.id(filter.source)`) dies on every room change — so `CategoryVenueSwitcher`'s `matchedGeometryEffect` namespace died with it and its documented travel could never once have happened. Nothing LOOKED broken, which is why two passes missed it. **THE RULE: a control that PERSISTS ACROSS a room change mounts on the shell (`MainSurface.roomControls`), never on the screen it sits above** — staying inside the `NavigationStack` and self-gating. Mechanical in `category-fold-selftest.sh`. **Corollary: `.id()` is not free chrome-wise — before adding a `safeAreaInset`, ask whether the screen outlives the interaction the inset drives.**
- **`.fontWeight()` after `.dsText()` DOES work — measured, not assumed (2026-08-11).** `dsText` applies an explicit `.font(.system(size:weight:))`, so an outer weight modifier looks like a plausible no-op, and two shipped controls (the wallet face rail, `CategoryVenueSwitcher`) depend on that combination for their selection weight. Rendered `ImageRenderer` widths for the same string at 12pt: medium **47.0**, semibold **48.0**, font-then-fontWeight **48.0**. It overrides. Recorded because the plausible-but-wrong version of this ("the inner font wins") would have declared two working controls broken and prompted a pointless refactor of the type ramp — the cheap instrument (a 12-line `swift` script) settled it in one run.
- **An `NLEmbedding` is not safe to call from two threads at once — ONE INFERENCE AT A TIME, process-wide (build 281, 2026-08-07).** Builds 280/281 shipped and crashed with two threads inside `CoreNLP::SentenceEmbedding::fillStringVector` at once; the design ASKS for it on every foreground (the backfill is deliberately off the main actor, the query side never leaves main). Proven: 3/3 dead unlocked, 3/3 survivors over 12,000 inferences locked. **THE RULE: every compute call (`vector(for:)`, `neighbors(for:)`, `distance`) goes through `EmbeddingIndex.serialized { }` — ONE gate for EVERY model, not one per instance** (both stacks share `fillWordVectors`, so per-object locking leaves the cross-object case open). **A SERIAL QUEUE, not an `NSLock`** — a mutex is not fair and the first cut traded the crash for a 2.5s main-thread stall (NSLock p95 280–347ms, max 2573ms; serial queue max 15ms). Mechanical in `ondevice-selftest.sh`; invisible to every check here, since the simulator ships no on-device model. It also reads exactly like the SwiftData liveness class and is not it — read the frames the report names. → docs/hooks/system.md
- **A `private` nested type reached from another file ONLY through a signature type-checks, then crashes swift-frontend.** Moving FeedScreen's wallet room to an extension file left `RunPosition` private; the moved code never names it, only calls `cardRunPositions` (which returns `[RunPosition]`). LLVM's verifier died on *"Global is external, but doesn't have external or weak linkage!"* with no diagnostic naming the fix. Open every nested type a moved signature mentions, and a harness that reads a split file by path must read every half

## A container that has not been sized proposes a PLACEHOLDER, and a `List` cell born there keeps it (2026-09-17)

**Symptom.** For ten frames (~0.3s) of every cold launch, the feed drew in a column
149pt wide on a 402pt screen — the cover card clipped mid-word, the day divider
squeezed — then snapped to full width. It read as "the app loads wrong for a second".

**What it is not.** Not slow layout, not a slow fetch, not the theme flip, and not the
shell: `RootShell` and `MainSurface` measure **402 on their first layout pass**. A width
probe placed at four depths found the `NavigationStack` handing its root content **36**,
and the pager's `ZStack` and the feed's `List` being BORN in that pass. The container
corrects to 402 forty milliseconds later, before anything is painted — so the container
was never what the person saw.

**What it is.** SwiftUI's `List` is a `UICollectionView`. Its first cell self-sizes
against the container it was born in, and that stale size **survives the container's
correction by another ~250ms**, because a cell is re-measured only when something forces
one. At launch the thing that forces one is the first sweep landing. The head row was
measured at 4pt (36 minus its insets), then 156, and reached its real 311 only 371ms in.

**The fix.** Upstream of the `List`: hand the room a width that is right in the FIRST
pass. A `GeometryReader` around `MainSurface.surface` is the only thing that reads a real
width in the same pass it proposes one — `.onGeometryChange` writes `@State`, which lands
a pass late, and that pass is the one that already corrects itself. `pinnedRoomWidth(_:)`
subtracts the two columns reserved outside the pinned frame (the rail's leading padding,
the detail pane's trailing inset), both derived from the measured width rather than from
`surfaceWidth`, or the same one-pass-wrong layout simply moves to iPad. Nothing is pinned
before the reader has a size.

**The rule.** Anything that measures once and caches — a `List` cell, a `ViewThatFits`
candidate, a `containerRelativeFrame` — will keep a placeholder width until something
else invalidates it. Where a screen must be right in its first painted frame, the width
comes from a reader in the same pass, never from state written during it.

**How it was found, and how to find the next one.** By recording the launch at 30fps and
measuring the content's right edge per frame, then adding a four-level width probe — not
by reasoning about the layout. Reasoning had three plausible wrong answers ready
(`dsAdaptiveContentWidth`, the pager's `pagerFrame`, a room snapshot). The same recording,
re-run after the fix, is the proof: zero narrow frames, the `List` born at 402.

## A `List`'s scroll area takes its HEIGHT in steps at a busy launch (2026-12-22)

**Symptom.** Home's money card stood cut through its second row for 0.2 to 1 s of a cold launch, then everything under it appeared at once (the owner: "home page loads terribly now").

**What it is not.** Not the card, and not its cell: both measured their full height (356 and 366) from the first pass. Not rows arriving late: the card had all four.

**What it is.** The `List`'s SwiftUI frame was 778 at once, but `onScrollGeometryChange` read the collection view's `containerSize.height` as 168, then 265, then 874, up to a second apart while the launch's ingest held the main actor. The scroll view clips to it.

**The fix.** `FeedScreen.listFrame` keeps Home at opacity 0 until the container has the list's height (`homeSeated`), with a 1.5 s give-up. With it, the head holds its skeleton until the launch's first holdings read lands (`homeFirstReadOut`), so private money alone never stands as the balance for two seconds before the public read redraws every row.

**How it was found.** Four size probes (card, cell, list, scroll geometry) in one launch log beside a recording. Reasoning from the picture had blamed the cell twice.

## Rows that LEAVE a `List` with animation make it forget its heights and jump to the top

**What you see.** Closing an answer in Home's list threw the page back to the top, then it settled somewhere else.

**What it is.** When animated removals finish, SwiftUI invalidates the collection view's layout. Every measured cell height is dropped, the content is briefly a few hundred points short, and the offset is clamped near the top. Slack under the list, a scroll straight after, or refusing the offset change (KVO) all fail: the list fights back.

**The fix.** Never insert or remove the rows. A row that opens holds its answer inside itself (`HomeAnswerSlot`) and animates its own HEIGHT, one step per frame (`HomeRowTall`, an `Animatable` modifier): animating only the content leaves the row's name drifting and its neighbours snapping. An answer nested in a row is not a `scrollTo` target, so `HomeTurnPlace.bring` scrolls to it, and only once the heights have settled.

## The first drawing of a BIG page freezes, in a release build too

**What you see.** The first Move page of a launch took 0.86 s, every later one 0.22 s.

**What it is.** SwiftUI writes a page's whole tree into one type. The first time each piece is drawn, Swift works its full name out (`swift_getTypeByMangledNameInContext`), and every modifier round a big view repeats the name of everything inside it. Thirty modifiers round Move's deck was 0.6 s. Optimizing doesn't help, and asking for the types early on another thread saved a tenth.

**The fix.** `typeSeam()` (`AnyView`) at the page's few big joints: the body under a long run of modifiers, and each large overlay. Not on rows. `sample` pauses the app when it attaches, so time an opening without it.

## `onAppear`/`onDisappear` in a `List` track CELL RECYCLING, not the viewport (2026-09-20)

A row's lifecycle callbacks fire when the collection view creates and releases its cell,
which lags the viewport by roughly a screen in each direction. **Anything that means "is
this row being LOOKED at" must use `onScrollVisibilityChange`** (iOS 18+), which answers
that question and no other.

**What it cost.** The demo lead and the demo capsule are mutually exclusive: while the
lead is on screen it IS the marking and the capsule stands down. The flag was written from
`onAppear`/`onDisappear`, so scrolling the lead just out of sight left it true — the capsule
stayed down over a fake $12,480 crown and 68 rooms of somebody else's life, with **no
marking anywhere on screen**. That is the honesty rule's continuous marking failing in exactly the place
the feature exists to fix, and nothing could see it: it builds, it renders, and both states
are correct in isolation.

**The general shape.** A lifecycle callback answers "does this view exist", and a lot of
code wants "can the person see it". They agree at rest and diverge under a finger, which is
why this reads as an intermittent bug rather than a wrong API. `demo-marking-audit.py`
check two fails a flag raised from `onAppear`, with the mutation to prove it.

Found by review, not by running it.

## A `some View` changed in one file can leave its CALLER in another file compiled against the old type (2026-09-26)

**Symptom.** Deleting a layout-neutral `.padding(.vertical, DS.Space.s2)` from the Wallet
crown (`FeedScreen.walletTilesSection`, in `FeedScreen.swift`) made the Wallet crash on every
open: `EXC_BAD_ACCESS` at `0x0000000100000008`, `swift_retain` ←
`ValueWitnesses<BridgeObjectBox>::initializeWithCopy` ← `initializeWithCopy for ForEach` ←
`ViewBuilder.buildBlock` ← `closure #4 … FeedScreen.walletScopeChromeSection` (the crown
closure, in `FeedScreen+WalletRoom.swift`) ← `DSRoomSlot.body`. Putting any padding back
"fixed" it, and the fix was committed with a comment saying the modifier could not be removed.

**Cause: the Debug build, not the code.** Inside one module, a caller in file B specialises a
`some View` function from file A to its UNDERLYING type (this is ordinary opaque-type
substitution, and it happens at `-Onone`) — so B's machine code bakes in the concrete view
type's layout. Swift 6.4's incremental build (Debug is `SWIFT_COMPILATION_MODE` incremental;
Release is `wholemodule`) treats a change to A's function BODY as private to A and recompiles
A alone, even though the body change changed the return type. B keeps copying the value with
the old layout: the `Optional` of the empty `walletTodayCard` (its `ForEach`) sat at a
different offset, so its nil tag was read as a pointer. Deleting `.padding` changes the type;
swapping `.vertical` for `.bottom` does not, which is why "any padding" matched the stale
caller and "no padding" did not.

**Measured (2026-09-26, own DerivedData, own simulator):** a CLEAN build with the padding
deleted opens the Wallet fine. Restoring the padding and building incrementally recompiled
`FeedScreen.swift` only (`SwiftCompile` lines) — and that build, of the committed tree that
"worked", crashed in the same frame. Forcing `FeedScreen+WalletRoom.o` to rebuild fixes it.

**RULE: a crash whose top app frames are a value-witness copy (`initializeWithCopy`,
`outlined copy`, `swift_retain`/`objc_retain` on a junk pointer) under a `some View` builder,
appearing right after an edit that changed a view's TYPE, is a stale build until a clean
build says otherwise.** Rebuild clean (or delete the caller file's `.o` in
`Objects-normal/arm64`) before reading any code. It cannot reach a ship: the Release archive
is whole-module. It can reach `verify.sh`, whose fixed DerivedData paths build incrementally,
as a false red.

**Why no source audit:** the "pattern" is every non-private `some View` member called from
another file — 102 of 144 in the app (extension-split screens, the `Design/` modifiers) — which
is ordinary SwiftUI. The lever that would close the class is Debug `wholemodule`: measured
2026-09-26 at ~170s per one-file rebuild against ~45–50s today, every build, every session.
**DECLINED (user, 2026-09-27)** — a rare Debug-only crash that a clean rebuild clears does not
buy a 4× slower build. Do not re-propose it.

## Moved from CLAUDE.md verbatim (2026-09-27, the context budget)

Verbatim. CLAUDE.md keeps a one-line index for each, pointing here.

- Installing for probes: pick the NEWEST DerivedData (`ls -dt ~/Library/Developer/Xcode/DerivedData/Casberi-*` — plain `ls -d` is alphabetical and served a day-old binary for 30 minutes on 2026-07-14). `runAll` NSLogs `probeArgs:` with the launch args it saw — if that line is missing or stale, you're running the wrong binary.
- **Verify the INSTALLED binary, not just the newest one.** `ls -dt` globs every `Casberi-*` DerivedData, so a concurrent session can serve you their app without your hooks. Check with `strings "$(xcrun simctl get_app_container booted com.casberi.app app)/Casberi" | grep -c '^myHookKey$'`. A `database is locked` build error clears on retry → docs/gotchas.md
- On a fresh sim install the demo seeds re-ask Photos/Calendar/Health permission at launch, and the queued sheets block everything (probes still run, but the UI is unusable and Health's ask stalls its probe). Pre-grant what simctl can (`xcrun simctl privacy booted grant photos com.casberi.app` — AFTER install; uninstall wipes grants) and tap the Health sheet once via computer-use; grants then persist for every later headless run.
- **A quick action is registered on the app delegate and DELIVERED to the scene delegate.** RULE: for any UIKit hook about the scene (quick actions, state restoration, cold-launch URL or activity), check which delegate the lifecycle delivers it to; getting it wrong fails silently → docs/gotchas.md
- **A feed row never carries a presentation of its own — one screen, one `.sheet`.** A `.sheet` inside a `List` row resolves to the same presenter and tears the thing sheet down mid-rise. Anything walkable in a row renders as context (`allowsHitTesting(false)`), and the walk lives in the sheet (`ThingSheetView.walkingTo`) → docs/gotchas.md
- **`HomeRoute` is ONE ordered array bound to `NavigationStack(path:)` and resolved by one `navigationDestination(for: HomeRoute.Node.self)`.** Sibling `navigationDestination(item:)` bindings don't nest. A plain valueless `NavigationLink` pushes a frame `path` doesn't track, so a screen that may have something pushed on it enters through `route.path` → docs/gotchas.md
- **The first frame walks a deep SwiftUI tree and has overflowed the main stack three times.** `OTHER_LDFLAGS -Wl,-stack_size,0x800000` and `ENABLE_DEBUG_DYLIB = NO` are load-bearing. If it recurs, FLATTEN the composition tree, not more stack — a card at an eager screen head renders flat → docs/gotchas.md
- **A container that has not been sized proposes a PLACEHOLDER, not zero, and a `List` cell born there keeps it (the ~0.3s narrow feed at launch).** The `NavigationStack` hands its root 36pt on the first pass; the room is pinned to a width read by a `GeometryReader` in that same pass, never to `@State` written during it → docs/gotchas.md

## A `@State` read only inside a child's body does not rebuild the row that drew it (2026-10-18)

The pane's Wallet box is a second `FeedScreen` told it is the box. Its `portfolio` landed (logged three times) and the chrome's crown — a closure `DSRoomScopeChrome`'s body runs — kept drawing "No balance yet". Reading the state in `FeedScreen.body` made the body re-evaluate, and the `List` row holding the chrome still was not rebuilt. The active page never shows this because its landing and pull remount the row for other reasons. The fix keys the chrome row on the balance in the pane (`.id("paneBalance:…")`). When a quiet instance of a shared view draws a value that lands late, key the row on the value.

## The shell's modifier chain is at the type-checker's budget (2026-10-18)

Two more `.onChange` closures on `RootShell`'s chain made the compiler give up on an UNRELATED DEBUG probe's `filter` closure ("unable to type-check this expression in reasonable time"), and moving that closure out moved the error to the next one. Add a hook to the chain as ONE `ViewModifier` struct (`MacDemoWatch`), never as two closures.

## `-macSnapshot` renders the `UIWindow`, not the title bar (2026-10-18)

The demo's mark is the window title on the Mac; it is not in the PNG, and nothing headless can see it. Check it by eye once, or read `windowScene.title` in a probe.

## A `.contextMenu` inside a `List` row answers for the whole row
Home's holdings card is one list row, so the first menu inside it opened wherever you pressed: a long press on Tacit's ETH offered "Send TAC". A line inside a composite row takes a `Menu` with `primaryAction` (`WalletRowMenu`); a line that is its own row keeps `.contextMenu`.
- A sheet shorter than the screen that raises a keyboard is pushed up frame by frame, and UIKit lays the presenter out on each frame, re-running Home's whole `List` update (Savings goal froze build 1217, 2026-12-20). Give a tray with a text field `detents: [.large]`.

## Rows fetched before an `await` are read before it
A fresh install crashed at its first open (2026-12-23): `SpendingReading.refresh` fetched its rows, awaited the currency rates, then walked the rows again, and a sample row deleted during the wait trapped on its first read (`Thing.kind`, a SwiftData assertion). `.live` at the fetch does not cover a delete that lands after it. Take every value you need from the rows before the first suspension, and use only those values past it.

## Styling every window that appears also styles UIKit's own
On iPad, UIKit adds a see-through `_UIWindowSystemOverlayWindow` that becomes visible at the normal level and rises above everything after. `CasberiApp` painted each normal-level window black at launch, so the overlay covered the app and an iPad showed only its status bar. Ask for a plain `UIWindow` (`type(of: window) == UIWindow.self`), never the level alone. The app's picture of its own window and its accessibility tree both looked perfect; only the simulator's display showed it, which is what `scripts/ipad-display-check.sh` looks at.
