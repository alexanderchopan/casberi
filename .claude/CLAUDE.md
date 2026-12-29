# Casberi

Native iOS app: a wallet that shows you all your money, wherever it is, and moves it privately. Money only since 2026-12-19: every app it links is about money, and the feed is gone (code names like `FeedScreen` and `Thing` remain). Solo project, live on the App Store; betas ship through TestFlight. The Mac is retired (2026-12-16): don't design, verify or ship a Mac half.

This file holds only what the code can't tell you: commands, traps and the reasons behind rules. The rest is read on demand:
- `docs/product.md` and `docs/design-system.md` are the source of truth. Read the design system before UI work.
- `docs/hooks/index.md` lists the DEBUG launch-argument hooks. Grep it for the flag you need.
- `docs/verify.md` (pipeline), `docs/gotchas.md` (SwiftUI/UIKit), `docs/website.md`. `docs/README.md` maps the rest. Icon sources are in `design/app-icon/`.
- The PRD ledger is deleted (2026-12-24). A `prd §N` in an old comment names a ruling that may no longer hold: trust the code, product.md and the checks. Don't cite a rule by number or date in new comments or docs. Say the reason itself.

Most rules below are also enforced by an audit in `scripts/verify.sh`, so a breach fails the pass even if you miss the sentence.

## Principles

Weigh decisions by four principles, in this order: **Yours** (on device, self-custody, no servers), **Private** (private by default, private reads), **Posted** (your money and apps on one Home: what's new, what needs you, risks) and **Crafted** (calm, polished, alive). Where Yours and Private conflict, Yours wins. When a ruling trades one off, name it. `docs/product.md` "Never ships broken" turns them into 14 rules, each held by a check.

## Repository

- Work in `~/Developer/casberi`. The old iCloud copy is deprecated.
- The `origin` remote is public, and a post-commit hook auto-pushes, so every commit is world-readable at once. Never commit a secret. Real keys live in the login Keychain (`scripts/dev-keys.sh`). The only keys in the tree are public ids (Reown, Dropbox) and the shared read-only Alchemy and Zerion keys.
- You work alone, straight to `main`, with no branches or PRs. Committing is not a release. Releasing is `scripts/testflight.sh`: one build serves TestFlight and the App Store. The Tests page is in neither; `scripts/phone-tests.sh` puts it on the owner's phone.
- Several sessions share this checkout. To look at another branch, use a worktree under `.claude/worktrees/`, never `git checkout`. Don't `git stash`, because the stack is shared. To commit, stage your own paths into a temp index seeded from HEAD, never the live index.
- The pbxproj is hand-authored (objectVersion 77, file-system-synchronized groups). New files in synced folders are picked up automatically. Edit Info.plist keys and target settings directly in the pbxproj.
- Targets: **Casberi** (app), **CasberiWidgets**, **NotificationContent**. Casberi is not in the share menu: there is no share extension. Bundle id `com.casberi.app`, app group `group.com.casberi.app`. Sources live in `Casberi/Casberi/` (`Design/`, `GenUI/`, `Model/`, `Screens/`, `Shell/`), plus `Casberi/Shared/` for code compiled into both app and extension.

## Building and verifying

```sh
scripts/xcb.sh -project Casberi/Casberi.xcodeproj -scheme Casberi \
  -destination "id=$(scripts/sim-device.py)" build
```

- Build through `scripts/xcb.sh`, never bare `xcodebuild`. It holds one machine-wide lock so parallel sessions queue instead of overloading the cores. Use `XCB_NO_LOCK=1` for a cheap `-showBuildSettings`.
- Self-tests queue on their own lock (`scripts/selftest-lock.sh`). Run one that may wait in the background.
- The commit hook runs the self-tests that read what a commit stages, except those whose last run took over two minutes (private-money, direct-swap): the nightly and the verify before a ship run those once for every session. `TOUCHED_ALL=1` runs them at the commit.
- For a single change: make all the edits, do one build, run the one self-test that matches, then commit. Full `scripts/verify.sh` runs before a ship, not after every change.
- Run `verify.sh` rather than the audits you happen to remember. A build once shipped an undisclosed host because two audits were run by hand and the third was never run.
- Every check needs a `--self-test`. A check that can't show it catches something certifies nothing.
- The nightly ledger is reported, never gated on, because it describes a different commit. `scripts/live-integrations.sh` stays separate and warn-only. Don't add a keyed check to it.
- Knobs: `--build-only`, `--ios-only`, `SKIP_MAC=1 SKIP_CATALYST=1` (the Mac no longer ships), `LAUNCH_CYCLES=0`, `SKIP_LIVE=1`, `VERIFY_NO_CACHE=1`.
- Before optimising the suite, read `$OUT/step-times.tsv`. Three passes found that "verify is slow" wasn't the cost of good tests.
- The test target is `CasberiTests`, and it's the only path to `@testable import`. Anything that needs a real `ModelContext` belongs there. The `swiftc` harnesses in `scripts/` compile Foundation-only files against stubs.
- When Xcode is running with the project open, and *Settings › Intelligence › Allow external agents* is on, prefer the Xcode MCP's build, test and diagnostics tools. Read Apple docs as Markdown: append `.md` to `/documentation` URLs. For `/design` and `/tutorials`, also insert `/tutorials/data` before the path.

## Data and schema

- Schema versioning is in `Casberi/Shared/ThingSchemaVersioning.swift`. An additive `Thing` change needs nothing. A breaking change (rename, type change, removed property) needs a new `ThingSchemaVN` with a `.lightweight` stage. CloudKit supports lightweight migration only, so anything else becomes a new field plus a backfill.
- CloudKit Production is a separate ship (`docs/cloudkit-deploy.md`). TestFlight and App Store builds mirror to Production, which never auto-creates fields, and an undeployed field fails silently. A new property isn't shipped until `xcrun cktool import-schema` and the Console promotion are done.
- FoundationModels is iOS 26-only at runtime, so `#if canImport` isn't enough: use `if #available(iOS 26.0, *)`. `@Generable` types must be declared at file scope. Nested ones emit broken keypaths and corrupt the heap.

## Simulator

- Use the iPhone 17 Pro, always by UDID from `scripts/sim-device.py`. With two simulators up, `booted` can hit another session's device, so pin the udid on every `simctl` call.
- Install the newest DerivedData (`ls -dt`), then check that the installed binary is yours. A concurrent session can serve you its build.
- Typing through computer use triggers the accent picker. Use `printf … | xcrun simctl pbcopy <udid>`, then ⌘A, Delete, ⌘V.
- Clicks don't toggle switches; drag across the knob instead. Launch args don't trigger `onOpenURL`, so use `-deeplink` or `simctl openurl`. Set Dynamic Type with `xcrun simctl ui <udid> content_size`.
- On a fresh install, the demo seeds ask for Photos, Calendar and Health at launch, and the queued sheets block the UI. Pass `-onboarded YES` to skip onboarding when you deep-link.
- Scheduled and non-interactive runs can't get computer-use approval. Drive the app there with launch-arg hooks and `simctl`.
- One simulator at a time across sessions: a hook takes the turn when you use one. If it refuses, run `scripts/sim-turn.py wait` in the background. A new script that boots one calls `scripts/sim-turn.py hold $$ <udid>` first.
- Run `scripts/sim-turn.py release` when you're done. It shuts yours down.

## Dev keys

Keyed probes read real keys from the login Keychain (`scripts/dev-keys.sh list` shows names only). Fetch one only inline, through command substitution, for example `-byokKey "venice:$(scripts/dev-keys.sh get venice)"`. Never echo it, cat it or print a variable holding it, so the value never enters a transcript. If a key is missing, ask the user to run `dev-keys.sh set <name>` once.

## SwiftUI and UIKit traps already paid for

Full entries are in `docs/gotchas.md`.
- A background layer behind a `NavigationStack` never shows through. Paint `.dsPageBackground()` inside each screen, and give a `List` `.scrollContentBackground(.hidden)` too.
- One screen gets one `.sheet`. A feed row never carries a presentation of its own.
- Decorative motion during a refresh must be Core Animation (`Design/TileRain.swift`). Ingests run on the main actor and make SwiftUI motion stutter.
- `UIGraphicsImageRenderer` defaults to 3×, so pin `format.scale = 1` for downscales. A bare `Image().resizable().scaledToFill()` in a ZStack grows the stack: pin it in a GeometryReader and add `.clipped()`.
- A child `DragGesture` beats a ScrollView's vertical scroll on device. Use `swipeActions` instead.
- A silent `try?` on an EventKit write swallows denials. Surface the outcome with `ShellChrome.flash()`.
- A SwiftData `#Predicate` that calls `.contains` on `tags` compiles, then crashes at runtime. Filter tags in Swift after the fetch.
- Never key a `ForEach` on a persistent `@Model` property taken from a derived array (`docs/liveness.md`).
- `HomeRoute` is one ordered array bound to `NavigationStack(path:)`, with one `navigationDestination`.
- The first frame walks a deep tree and has overflowed the main stack three times.
- After a view's type changes, a value-copy crash in a `some View` builder means a stale Debug build until a clean build says otherwise.
- Any `async` function handed the main `ModelContext` is `@MainActor`. Walking it off main crashes with SIGSEGV.
- Nothing writes root-view `@State` on a scene-phase change. The app-switcher cover is its own `UIWindow` (`Shell/PrivacyCover.swift`).
- A background launch still connects the scene. Ask the scene's `activationState`, and never unmount the shell.
- Bind a room's `@Query` array once per body pass, because every read is a fetch.
- Keep a `List` behind a draggable sheet to a bounded number of rows (`Model/RowWindow.swift`).
- Never write `UserDefaults` while holding a lock the main thread can contend. Use `Model/DefaultsWrite.swift`.
- Route every `NLEmbedding` call through `EmbeddingIndex.serialized { }`.
- A `private` nested type reached from another file only through a signature crashes swift-frontend.
- A container that hasn't been sized proposes a placeholder, not zero, and a `List` cell born there keeps it.
- A quick action registers on the app delegate and is delivered to the scene delegate.
- A control that persists across a room change mounts on the shell (`MainSurface.roomControls`), not inside the `.id()` subtree it controls.
- A fetch or Keychain read goes in `onAppear` or `.task`, never in a body.

## Design

Read `docs/design-system.md` first. These are the rulings you'd most likely break without it.
- Messages and WhatsApp are the bar for anything that speaks: one bubble to a line, hugging its words, clear sides, one thought each, air between speakers. Read `docs/design-system.md` "The chat" before drawing a bubble.
- Use the templates before drawing anything by hand: `DSTray`, `DSFeedRow`, `DSSpinner`, `dsReadSheet`, `DSPushRow`, `DSToggleRow`, `DSEmptyState`, `DSCopyRow`, `Chip`, `DSStamp`.
- Liquid Glass goes on the floating layer only (composer, FAB, toasts), never on content.
- A set of your own things stands on a plate (`SectionPanelGroup`, `dsListCard`). A list you scroll by date or search through stands on the page. No other plates or cards, and no hairlines.
- No letter-spacing, `.kerning()` or all-caps eyebrows. Headers are sentence case, and hierarchy comes from size and weight alone.
- Every text rung is named for the size it draws, and glyphs take a `DSGlyph` rung, never a number.
- No controls at the top of the screen. Pickers, scopes and back controls go in the content or the bottom band.
- No auras: no glows, coloured shadows or halos.
- Words are white and glyphs pink. Pink means Move and new (`DS.moveInk`, `DS.newInk`). A status word takes its ink (`DS.attentionInk`, `confirmInk`, `destructiveInk`).
- Every `Button` answers the hand. A row or word wears `RowPress`, and a disc, chip, tile or slab wears `PressSpring`. Never use `.plain`.
- Allow at most one explaining sentence per screen (`DSFootnote`). Tell people at the moment something happens, rather than explaining mechanisms.
- Honesty: no dead controls and no fake status. Never quote a stale price. A change that rounds to zero gets no sign or colour. Don't claim "end-to-end encrypted" without Advanced Data Protection.
- Typing in the composer never saves. Things enter only through capture paths. A feed row's swipe actions only read, and writes need consent in the sheet; a setup list's row may swipe to Remove.
- Shorten an address to its tail (`...e07a`) through `AddressTail.short`. Join a title's parts with ` — ` only (`TitleSeam`).
- The word is "token", never "coin". Casberi's copy never says "we" or "us".
- A product or design decision edits `docs/product.md` or `docs/design-system.md` in the same commit as the code, with the reason in the commit message.

## Website (casberi.app)

A push to main that touches `website/` publishes through GitHub Pages. Full rules are in `docs/website.md`.
- `BridgeCatalog.offers` is the single source for the app catalog, the website catalog and the apps the first screen names (`scripts/catalog-sync.sh`). An app added to the catalog lands on the website in the same session: a `#catalog` cell and an `.ai-<name>` background. Then bump the `?v=` cache-busters.
- Inline website icons as base64 data URIs. Never hot-link.
- A new bridge isn't done until its API hosts are in `Model/NetworkReach.swift`. `network-reach-audit.sh` is a ship gate.

## Working mode

Work goal by goal, with the user reviewing at checkpoints. Build and verify on the simulator before presenting. The user rules on design. Run `/code-review` on the diff before their checkpoint, so mechanical findings don't use it up.
