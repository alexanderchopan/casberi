# Improve Casberi — the deep dive (2026-12-11)

Six read-only audits of `main` (5b9c32265): the status of yesterday's
spec, field crashes and reliability, the Feed and reading loop (capture →
read), growth and first run, engineering health, and private payments. Every finding below
was checked in the code, the crash logs or App Store Connect; nothing
ruled, parked or already fixed is repeated. Paths are relative to
`Casberi/Casberi/` unless they start with `scripts/`, `website/` or
`ShareExtension/`. **Decide** marks a call that is yours.

Sizes: S an hour or two, M a day, L more.

## 0. Where yesterday's spec stands

`f9068fc62` and `347c0a098` built almost all of it. Of the 44 items, 35
are done. Still open:

- **#14** Aztec's Finish is still claimed from your public account, which
  links the private exit to you. (Decide, M–L)
- **#11** Optimism and Polygon approvals are skipped, and only NSLog says
  so (`WalletApprovals.swift:440`). Risks should say "Not read". S
- **#19** The old device-only Privacy Pools seed reminder returns nil in
  Release (`FeedScreen+Scroll.swift:2158`). S
- **#22** Three amber nights on the swap pools still doesn't fail a ship. S
- **#28** Circuits stay warm for Privacy Pools only; Railgun, Aztec and
  Tacit still reload theirs. M
- **#40, #44** are partly done: Feed titles at AX sizes are still one
  line, and Apps search rows still aren't built on `DSFeedRow`. S

From the design pass, **D33** is still open: Account says Privacy Pools
runs on Base, Ethereum and Robinhood (`ReceivePools.names`), while Send
offers it on Ethereum only (`MoveSentence.swift:6569`). A §83 break in a
money flow. S. Also open: D32 (two hand-spelled network lists), D56
(the article sheet's day word drawn white), D58/D59 (toast padding).

## 1. Crashes in the field (fix first)

Device logs synced from your iPhone
(`~/Library/Logs/CrashReporter/MobileDevice/`, all 2026-12-09) show 6
crashes plus 3 resource kills on builds 1144–1147, the App Store build
included.

1. **Tor shutting down inside the app kills it: 4 of the 6 crashes.**
   Builds 1147 (two) and 1146 abort in `tor_free_all → tor_mutex_*`;
   1146 and 1144 die of EXC_GUARD "CLOSE on file descriptor" inside
   `tor_main_configuration_free`. After `tor_run_main` returns,
   `TorClient.swift:118-125` frees the config, and `TorHealth.maxRuns = 3`
   lets tor run again in the same process. Tor's own embedding notes
   (bug 23847) warn that a second run may crash. Fix: never let tor exit
   or restart in-process (`maxRuns = 1`; recover with NEWNYM or a reset
   over the control port), leak the config instead of freeing it, close
   the control fd in one place, and count exits in MetricKit. M
2. **Killed for holding a lock while suspended (0xdead10cc), build 1147.**
   SQLite was checkpointing the WAL of `default.store` in the app-group
   folder (`Shared/SharedStore.swift:321`) at suspension. Only
   `MoveKeepsGoing.swift:15` uses `beginBackgroundTask`. Fix: on
   `.background`, open a background task, save, checkpoint, then end the
   task. M
3. **A `Thing` read after an `await` traps if it was deleted meanwhile.**
   This crashed 4.0 (build 1157, simulator) in `Thing.kind` via
   `SpendingSource.swift:97→105→116`. The same pattern appears in
   `SubscriptionsSource.swift:70-78`, `FilesBridge.swift:610-684` and
   `EmbeddingIndex.swift:457-469` (which writes after the await). Fix:
   take values or ids before the await, or check liveness again after it,
   and teach `swiftdata-liveness-audit.py` to catch a fetched array used
   after an `await`. S–M
4. **About 1 GB of disk writes in 67 s, and 97% CPU for 93 s,** on 1146
   and 1147 (App Store). The heaviest stack is a SwiftData save. These
   can't be symbolicated locally, because `scripts/testflight.sh:95`
   deletes `~/CasberiBuild` and its dSYMs on every ship. Fix: keep
   `dSYMs/` per build, symbolicate these three reports, then find the
   loop that saves. M
5. **The Telegram faces field never reached Production.**
   `CD_authorAvatarData` has been "OWED in both environments" since 11-02
   (`docs/cloudkit-deploy.md:141`), and the field is written at
   `LiveMessagesLanding.swift:63`. Fix: import and promote it, and make
   `cloudkit-schema-audit.py --live production` a ship gate whenever
   `Thing.swift` changes. S
6. **The share extension decodes the whole image** before making its
   thumbnail (`ShareExtension/ShareViewController.swift:104`). A 48 MP
   photo is about 190 MB decoded, which can exceed the extension's 120 MB
   limit and end in "Couldn't save" or a crash. Fix: downsample first
   with ImageIO, as the file path already does. S
7. **Move's 63 untracked `Task {}`s** (`MoveSentence.swift`, one stored
   handle) restart reads on every return to the app and keep running
   after the page closes. Fix: use `.task(id:)`, or keep the handles and
   cancel them on disappear. M
8. A ForEach copy SIGSEGV in `walletPageSections`
   (`FeedScreen+ShapedSections.swift:477`, simulator Debug 1147). Rule out
   a stale build with a clean one first, per the gotcha. S

## 2. Capture → read

Saved links are no longer a feature (owner, 2026-12-11), but the share
extension still ships and still keeps a shared link as a Media row
("Saved to Media", `Shared/ShareHome.swift`). Items 9, 11, 12 and 14 of
the first draft (link bodies, double fetch, retries, a paste row) are
dropped with it.

9. **Decide: take links out of the share extension,** or keep them. If
   links are gone, a shared link should be refused like anything else
   with no home, and `LinkTitle`/`LinkHeal`/`FeedArticleText`'s share
   arms deleted with it ("a feature deleted from the surface is deleted
   from the model"). S–M
10. **Some captures land nowhere you can see them.** Shortcuts saves as
    source "Shortcuts" (`Model/CasberiIntents.swift:23`) and iPad drops
    save as "You" (`Shell/RootShell.swift:3219`). Neither has a
    category, so Home, Apps search and Notes all drop them, while the
    intent says "It's in your feed." Fix: route both through
    `ShareHome`, and set `capture.landed`. S–M
13. **A voice note can lose its recording.** The audio is deleted before
    the save (`Shell/NoteCaptureSheet.swift:878` vs `:900`), and a
    recorder that fails to start (`Model/VoiceCapture.swift:142`,
    `try?`) still shows the recording UI. Fix: delete only after a
    successful save, and say so when recording can't start. S
15. **Search finds words only in your newest 400 things**
    (`Shell/LibrarySearch.swift:434`); titles are searched across
    everything. With Bluesky and GitHub landing, 400 is a few days, so an
    article from two weeks ago can't be found by its text. Use a store
    predicate with a fetch limit, or Core Spotlight. M
16. **Screenshot healing runs on the main thread over every Photos row**
    on each foreground (`Model/ScreenshotIngest.swift:388`); shots with no
    text stay candidates forever. Move the scan off main and mark them
    done. M
17. Smaller: of several shares made before the next open, only the last
    reaches Spotlight (`RootShell.swift:3267`, `fetchLimit = 1`). "Kept
    before" looks at only the newest 300 (`ThingSheetView.swift:5411`).
    An iPad drop decodes the full image on main (`RootShell.swift:3221`).
    Home sorts each category twice per pass (`FeedScreen+Scroll.swift:169,218`). S

## 3. Posted: the Feed reaches you

18. **Decide: Feed notifications can't arrive while Casberi is closed.**
    The only background refresh (`Model/WalletBackgroundRefresh.swift:74`)
    reads holdings and Safe. No Feed app is read in the background, and in
    the foreground banners are suppressed (`Notifications.swift:805`). A
    GitHub review request or a Bluesky reply reaches you only once you
    open the app. Fix: a bounded background read of the "to you" endpoints
    (Bluesky and GitHub notifications). L
19. **Home and notifications use two rules for "needs you."** Home counts
    Claude Code "Needs you"/"Failed" and Bluesky replies
    (`FeedScreen+Scroll.swift:704`). The sweep uses `WorkAsk.asks` only,
    so a Claude Code ask never notifies. Meanwhile new followers notify,
    and every rise in a post's likes buzzes again
    (`Notifications.swift:647`, `BlueskyIngest.swift:484`), which goes
    against product.md's "only what is addressed to you". Fix: one
    `NeedsYou` rule for both, and drop the follower and like banners. S–M
20. **Decide: after days away, Home hides how much came in.** One row per
    app, no count (`AppGroups.rowCap = 1`), and a row opens the app's page
    rather than the thing (two taps to read). A grey "12 new" fact, and
    open the sheet straight away when there's only one new thing. M
21. **Decide: the Feed widget is today-only** ("Open Casberi to see
    today" after midnight, `CasberiWidgets/FeedWidget.swift:96`), while
    Home shows each app's newest of any day. Make them match. S
22. Accessibility: a row's "new" state is weight only, and VoiceOver
    hears only "app, words" (`FeedScreen+Scroll.swift:417`). The share
    pill announces nothing and uses fixed 17pt text. The deadline banner
    isn't localized (`NotifySweep.swift:113`). S

## 4. Growth: the store page says the truth and is counted

Funnel 11-03 → 12-10: about 3,736 impressions, 700 page views, 109 first
downloads and 64 redownloads. Search converts 21% of page views;
browse converts 2%. Downloads spike in the weeks you post. 4.0 is
**live**.

23. **The live 4.0 description says "a map of what you hold" and "Also
    on Mac".** Home has no map, and the Mac isn't shipped. Promotional
    text is empty. Remove the two lines (they need the next version) and
    write the promo text now (editable without review) with
    `asc-copy.py apply --field promotionalText`. S
24. **Decide: the Mac app is still for sale at 3.0.36** and its listing
    sells Markets, the demo, stocks and "90 apps". Remove it from sale,
    or replace the description with a short, accurate one. S
25. **Downloads can't be traced to their source.** App referrer brings
    60% of downloads, and X is a visible referrer, but there are no
    campaigns. Add `?pt=129130687&ct=website` to the site's buttons, use
    `ct=x` in posts, and save both campaigns in App Store Connect. S
26. **casberi.app links unfurl with no image, and Safari shows no install
    banner.** `website/index.html` still carries the "add og:image when
    the domain is live" note. Add a 1200×630 PNG with `og:image` and
    `twitter:card`, plus `apple-itunes-app`. S
27. **Keywords waste space:** "feed" repeats the subtitle, and "ai",
    "agent", "reader" and "budget" are off scope. Swap in on-scope words
    (self custody, multisig, safe, aztec, railgun, base, notifications)
    with the next version. S
28. **Decide: the store page is English only,** while the app ships
    es, ja, ko and zh-Hans. Each locale adds its own subtitle and
    keywords. Add es-MX/es-ES, ja and ko store localizations. M
29. **Browse barely converts, and nothing has been tested.** Run one free
    Product Page Optimization test on the first screenshot, and build one
    custom product page for the X traffic. M
30. **Decide: outreach is unblocked.** 4.0 is approved. Refresh the
    drafts (the launch thread still says 34 apps) and send them with
    campaign links. S
31. **Retention is never read.** Add the App Sessions and
    Installs/Deletions reports to `asc-report.py funnel`; 64 redownloads
    against 109 first downloads is unexplained. M
32. **A wallet-only user may never be asked for a rating:**
    `RatingAsk.shouldAsk` needs a connected app. Check with
    `-ratingAskProbe YES` on a wallet-only install; if it's 0, count your
    own account once it has a transaction. S
33. **Decide: someone with no crypto and no apps** lands on a $0 wallet
    with the Feed's start box below it. At $0 with nothing connected,
    offer Buy with a card next to Receive, and put the start box first. M

## 5. Engineering: keep the pass fast and the tree clean

34. **The rule-sheet budget has 198 bytes left** (`.claude/CLAUDE.md` +
    `docs/hooks/index.md` = 102,202 of 102,400). The next hook line from
    any session fails verify. Move the ~40 paragraph entries in the hooks
    index to `docs/hooks/<area>.md`, one line each. S
35. **Verify doubled: 6 → 11 → 14 min median** (October → November →
    December, 135 runs; the worst were 21 and 26 min). Three harnesses
    are the critical path because each recompiles once per mutation:
    `direct-swap` (774 s median), `private-money` (523 s, re-run 99
    times since 12-05) and `across-swap` (415 s). Split them by subject
    so the skip cache hits, compile mutants in parallel, or move the
    mutation half to nightly. M
36. **`private-money-selftest` fails most** (10 times since 12-01) on
    greps of Move's wording, so every Move refactor trips it. Assert
    behaviour in `CasberiTests` instead. M
37. **The nightly is red and unread.** Journeys `subscription` has failed
    every night since 12-05, and `spending` and `stoptracking` fail too.
    There's no iOS ledger row since 11-28. Walletbeat and ETHBEAT
    snapshots are 55 and 43 nights stale; Peer has warned for 60. Fix the
    journeys for the current screens or retire them, write one iOS row a
    night, and refresh both snapshots before the next ship. S–M
38. **`MoveSentence.swift` is 12,722 lines with 214 commits in 30
    days.** Split it per verb (Send, Swap, Earn, Buy, the shared clause
    layout). This also helps item 7 and compile time. L
39. **About 30 GB of build folders:** `CasberiDD-*` (20 GB),
    `CasberiReleaseDD` (3.4 GB), `.build-dd-txslip/` in the repo (3.9 GB,
    untracked and not ignored), 711 verify runs in `scripts/output`
    (1.8 GB), 13 worktrees (about 3.5 GB, most from before December), and
    `tools/aztec-signer` (774 MB, unused; Aztec testnet is cut). Prune
    them, ignore `.build-dd*/`, and have verify keep the last N runs. S
40. **`website/blocks.html:1072` loads Farcaster's SDK from esm.sh at
    runtime** (unpinned third-party JS; Farcaster is cut). Remove it,
    along with its icon and `.well-known/farcaster.json`. S
41. Smaller: add `-warn-long-function-bodies=200` and
    `-warn-long-expression-type-checking=200` to Debug to find slow
    type-checks. CLAUDE.md says "~93 harnesses", but there are 215.
    `design-motion-audit`'s exemptions grew from 6 to 9. S

Checked and sound: every background task has an expiration handler;
nothing uses `DispatchQueue.main.sync`; every async function taking a
ModelContext is `@MainActor`; every timer is invalidated; schema changes
are additive only; cut apps leave no hosts or models behind (only
comments); docs drift is near zero (all 248 hooks, every doc path and 30
symbols resolve); every audit has a self-test; the bundled engines are
current.

## 6. Private payments made easier

Replaces the first draft's general features (owner: "none of those are
helpful; anything for wallet transactions that make it easier doing
private payments"). Two audits: every private send in the code, walked
end to end, and how the best privacy wallets pay (Fluidkey, Umbra,
Railway, Zashi, Cake Wallet, Hinkal, Payy, Penumbra, Kohaku). Nothing
parked is proposed (request links, gas tank, viewing keys,
Railgun-to-Aztec, Peer, Earn extras, QR, cost basis), and Move's look is
untouched. Paths under `Casberi/Casberi/Screens/` unless named.

**Today, to pay someone privately you have to know which place can pay
whom.** The address you type decides it: a 0zk is Railgun's alone, an
Aztec address Aztec's, `tacit1` or a `.wei` record Tacit's (TAC only),
and a plain 0x stays private only through Privacy Pools when that person
has a Privacy Pools account. Every place needs money moved in first,
then a wait (Railgun about an hour, Privacy Pools' review 15 min to
hours, "Wait a day" for fresh deposits), then a second, separate send
that nothing remembers.

42. **Bug: a Railgun row ignores the 0zk you typed and sends back to
    you.** The guards `sendsFromRailgun`, `railgunPayee`,
    `sendsFromTacit` and `sendsFromAztec` (`MoveSentence.swift:4676-4719`)
    are defined but called nowhere since the pad rewrite on 12-05
    (`98376693d`; the last caller went in `86e6e7606`). From's Railgun row
    calls `goRailgun(.takeBack, recipient: resolved?.address)` (`:6798`),
    and with a 0zk, an Aztec address or an unread name in To, `resolved`
    is nil, so it's a take-back. Privacy Pools' rows also drop a typed
    0zk, Aztec or Tacit address (`goPrivate`). Fix: filter From's rows
    through the guards and pass `railgunPayee`. Confirm on the simulator
    first. S
43. **Pay when it's private.** "Pay Ana $50 privately" from public or
    unapproved money becomes one act: move in now, keep {who, amount,
    token, place} on the phone, and when Railgun's screening or 0xBow's
    approval lands (`readyToUse` already notifies), say "Ready to pay Ana
    $50", and one tap opens the filled send for the hold and Face ID.
    It removes "Then send again" (`MoveRailgunPrivate.swift:794`), "Send
    to Privacy Pools first" (`MovePrivate.swift:358`), "Wait a day"
    (`:1039`) and remembering the payment for an hour. Never sends
    without a fresh hold. M
44. **Every "nothing here" opens a filled door.** "Move $50 into Railgun
    to pay this 0zk", picked from the holding that covers it, where today
    the foot is empty: "Nothing private to take back yet"
    (`MoveRailgunPrivate.swift:1269`), "Nothing private to send on Aztec
    yet" (`MoveAztecPrivate.swift:1154`, `:1701`), Privacy Pools'
    (`MovePrivate.swift:996`). Same pattern as "Get ETH on <network>".
    Pairs with 43. S
45. **Say at To whether it stays private.** Typing a friend's name or 0x
    shows "Has a Privacy Pools account · stays private" or "Will be
    public when it arrives" on To itself; today that answer appears only
    after you pick Privacy Pools (`PrivateMove.swift:397-416`). Run
    `hasPrivateAccount` when To resolves. S
46. **Decide: one line per place that can pay this person,** under To,
    before From: "Privacy Pools · stays private · ~1 min · $0.40",
    "Aztec · on Ethereum in ~1 h · you claim · linked to you". Each
    place's cost and arrival facts already exist, but only inside its own
    sentence, so the Aztec-to-0x trap (`MoveAztecPrivate.swift:352`,
    `:1097`) is found only after choosing it. Listed by place, not
    ranked, so "nothing is picked for you" holds. M
47. **One person, all their addresses.** Typing "Ana" finds her 0x, 0zk,
    Aztec and Tacit addresses, so a private address is pasted once.
    Today a name resolves to a 0x only (`MoveSentence.swift:11304`), and
    saved Aztec accounts appear only inside Aztec's sheet
    (`MoveAztecPrivate.swift:1454`), not in Send's To beside Railgun's and
    Tacit's (`:7236`). Join book entries under one contact (the
    `-contactJoin` pattern). M
48. **Private addresses on names.** `ana.eth` or `ana.wei` pays her 0zk or
    Aztec account, as `.wei` already does for Tacit
    (`WeiNamesSource.tacitAddress`). The model is Fluidkey's draft ENSIP
    (`stealth-meta-address[<scheme>]`, Sept 2026, not yet merged); no
    0zk record standard exists. Decide the record keys; publish yours from
    Receive. S
49. **Decide: move money that lands in public into private,** as Cake
    Wallet does for Zcash and Zashi 2.0 prompts in one tap. A rule you
    set once on Receive ("move USDC that arrives into Privacy Pools"),
    run by the background pass, each move still on your hold, or a Needs
    you row "$120 arrived in public · Move to private". M
50. **One wait, not two, for Railgun's fee.** Moving a token Railgun's
    broadcasters don't take (DAI and the like) now means: shield, an
    hour, "add ETH", another hour (`MoveRailgunPrivate.swift:794`,
    `:1364`). Add the ~$10 of WETH to the same move-in, in the same Face
    ID (`RailgunPocket.addFees`). One-off and asked for by this payment,
    unlike the parked gas tank. Decide. S–M
51. **Decide: paying a 0x from Aztec without linking you.** When the
    money is also in Privacy Pools or Railgun, say so at 46; when it
    isn't, hand the recipient their claim (anyone may withdraw from the
    portal and it pays only the recipient, `WalletAztecExitAsks.swift:6`)
    instead of claiming from your public account. Not measured. M
    **Ruled 2026-12-11:** no claim links. Releasing the money from Aztec's
    portal shows two addresses on Ethereum: where it goes, and who paid the
    fee to release it. Casberi pays that fee from a new one-time address,
    funded from your private money (as a private exit's new address is), so
    only the recipient and an untraceable address show. With no private ETH
    to fund it, Send says before sending that the payment shows your public
    account. In code: "unlinked claim"; no name in the app. Next, after
    measuring the funding on Sepolia.
52. **A fresh 0zk per person who pays you.** L2BEAT advises it, and Cake
    Wallet (Monero) and Penumbra do it per payment. Receive hands out a
    new Railgun address per contact or per request, all spent from one
    balance, so payers can't link each other. S–M
53. **Private places stay synced in the background,** so a send is
    ready when the app opens. The real wait before a private send is the
    scan and tree catch-up, more than the proof (Cake Wallet's
    background sync, Namada's resumable shielded sync). Run Railgun's
    and Privacy Pools' reads in the background refresh. M
54. **Several 0zk recipients in one Railgun send,** as Aztec already
    allows (`MoveAztecPrivate.swift:55`). Today it's one send at a time
    ("A send is still on its way", `MoveRailgunPrivate.swift:845`), and a
    proof each. M
55. **The wording at dead ends names the payment, not the place.**
    "Nothing in Railgun to pay …e07a", not "take back"; a typed `tacit1`
    with no TAC says "No TAC to pay this Tacit address" instead of
    nothing (`MoveSentence.swift:7093`); an Aztec address in To isn't
    called malformed (`:11236`; check on the simulator). S

Seen elsewhere and left out: Fluidkey's per-lookup stealth Safe and
Hinkal's public-to-public private send (both need the provider's server
or relayer to receive), Zashi CrossPay (NEAR's solvers; refunds leaked
to public addresses), Payy's note-in-a-link (close to the parked request
links), shielded-pool rewards (a protocol feature, not a wallet's).

## Order

**Done 2026-12-11:** 1 (tor runs once and is never stopped or freed in
the app), 34 (Notes, Tacit, notifications and widgets moved out of the
index: 97.1 of 102.4 KB), 5 (the field was already live in both
environments, 64 of 64; the doc is corrected and `testflight.sh` now
reads Production before archiving). 23's promo text is live (your three
lines); the description's two false lines wait for the next version.
**This week:** 2–4 and 6 (the rest of the crashes), 10 and 13 (captures that vanish), 19, 25–26, 37, 39, D33 and #11.
**Then:** 35–36 (a faster pass), 15–16, 7 and 38 together.
**Private payments, ruled 2026-12-11:** 42, 50 and 55 done (From lists
only a place that can pay what To names; fee ETH rides a Railgun move-in
when Railgun holds no WETH or USDC; the dead ends name the payment).
Yes: 45 (on Privacy Pools' title in From, since To has no second line;
awaiting the wording's OK), 51, 54 (three or four people a send: Railgun's
circuits take five outputs, change and the fee among them). Dropped: 52 (a
new 0zk is a new wallet, a pot of its own, never one balance), 43 (low value), 44 (a
take-back with nothing private isn't a door), 46 (Receive already says
it), 47, 49 (overkill). 48: only Tacit is read from a name today
(`WeiNamesSource.swift:70`); no 0zk or Aztec record exists to read.
**Yours to decide:** 9, 18, 20, 21, 24, 28, 30, 33, 48, and #14 from yesterday.
