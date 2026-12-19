import Foundation
import SwiftData
import UIKit

/// The FURNISHED demo corpus (2026-08-07) — one room per source, each carrying
/// the fields that room's own hero reads.
///
/// `DemoCorpus` seeds 35 things across eight sources, which was the whole app
/// when it was written. Since then every room grew a hero — a topic treemap, a
/// leaderboard, a mood rail, a thumbnail wall, a year grid — and the agent's
/// panel (§334) gathers those figures onto one surface. None of it could ever
/// appear on a dev simulator, because **a hero is composed from STORED FIELDS,
/// not from a row's existence**: a leaderboard needs `authorHandle`, a treemap
/// needs `ocrTopics`, a wall needs `previewImageURL`, a flow band needs
/// `transferDirection` + `transferUSD`, a merchant board needs `priceValue` +
/// `priceCurrency`. A seed that sets only title/source renders as a plain
/// `BandRow` list — the §313 X failure, in every room at once.
///
/// So this is a table of ROOMS, not of rows, and each entry exists to make one
/// named figure draw. Three rules it keeps:
///
///   • **DEBUG-gated by `DemoState.seedsDemoData`**, like `DemoCorpus` — never
///     a release build, never a `-fresh YES` install, never an install that
///     went through onboarding (the 2026-07-07 ruling: the empty states are
///     the product too, and fake approvals read as real).
///   • **Deterministic.** No `Date.now` arithmetic that lands on a random
///     hour, no shuffles: the same install produces the same panel, because a
///     surface that reshuffles between two opens over identical data reads as
///     broken (`AgentPanel.rank`'s own reasoning).
///   • **No network, ever.** Every picture is a bundled sample addressed as
///     `sample:pic-<key>` (or `sample:demo-shot-N` for a screenshot's own
///     ref); `RemoteImageLoader` resolves that scheme in DEBUG. One picture
///     per row: no two rows share one (`DemoPictureTests`, prd §890).
///     A demo that hotlinks images is a demo that breaks on a plane, and a
///     host literal here would be an undeclared reach
///     (`scripts/network-reach-audit.sh`).
///
/// It is idempotent by a stored VERSION rather than by checking each row: bump
/// `version` when the table changes and the next dev launch re-seeds. `clear`
/// removes everything it owns, keyed on the ref namespaces below.
enum DemoSeedAll {

    /// Bump to re-seed on the next dev launch.
    ///
    /// **Sat at 1 from the day it was written until 2026-08-17**, through
    /// dozens of table changes — so `seedIfNeeded` short-circuited on every
    /// launch of every dev install that had ever seeded, and the DEBUG
    /// auto-seed path silently served a corpus years of edits out of date.
    /// It never bit hard because the doors people actually use (`-demoSeed
    /// force`, `-demoEnter`) both bypass this guard, which is exactly why
    /// nothing ever pointed at it.
    ///
    /// Deliberately still a HAND-BUMPED integer. A fingerprint derived from
    /// the table would never go stale, and was declined twice over: Swift's
    /// `hashValue` is randomly seeded per process, so the obvious spelling is
    /// not even stable across two launches of the same binary; and a
    /// fingerprint that DOES change re-runs `seed`, which is an insert path,
    /// on a corpus that may already hold those rows. Getting that wrong
    /// double-seeds a dev install rather than failing loudly. The honest
    /// version of "make it mechanical" here is a check that the stamp moved
    /// when the table did, not a stamp that moves itself.
    static let version = 17
    private static let versionKey = "demo.fullSeed.version"

    /// The three demo-watched tokens — (symbol, name, price, ref index),
    /// pulled up to a shared constant (2026-08-11) so `TokenPulse.seedDemo`
    /// can seed the SAME refs `rooms()` lands things under, rather than a
    /// second copy that can drift from it (the demo-parity discipline this
    /// file's own header states as a rule).
    /// `marketCap` is what fills `TokenRow`'s vitals line ("SOL · $83.1B
    /// cap"); a real Dexscreener read always carries one, so seeding nil left
    /// every demo row's second line blank (2026-08-12).
    static let tokenSeeds: [(symbol: String, name: String, price: Double,
                             marketCap: Double, dayOffset: Double)] = [
        ("ETH", "Ethereum", 3_180, 383_000_000_000, 1),
        ("SOL", "Solana", 176, 83_100_000_000, 2),
        // Chainlink, not Degen (user, 2026-10-11: "can we remove degen from
        // our demo and replace it with another token? i hate that token").
        ("LINK", "Chainlink", 17.9, 11_600_000_000, 5),
    ]

    /// The `sourceRef` namespaces this seeder owns — what `clear` deletes.
    ///
    /// Two of them are NOT `demo:` and can't be: `ScreenshotIngest`'s sample
    /// resolver keys on `sample:demo-shot-`, and `FilesIngest.isImageRef`
    /// refuses anything that isn't `files:<path>.<image ext>` — which is
    /// exactly the test the Files room's treemap membership runs. A ref is
    /// data other code parses, so the demo joins those namespaces rather than
    /// inventing its own and rendering as an unhealed room.
    /// `import:receipt:` is here for a fourth reason again: a bulk room's
    /// receipt is identified by an EXACT ref (`Corpus.importReceiptRef`), so
    /// the demo cannot namespace it. On a DEBUG dev install that ref can only
    /// belong to a demo import or to one the developer ran themselves, and
    /// `clear` is a debug verb — but it is the one prefix here that could reach
    /// a row this file did not write.
    /// `cloudflare:cert:demo` is here for the SAME reason as the first two —
    /// `CloudflareRunwaySource.item(ref:)` matches `hasPrefix("cloudflare:
    /// cert:")` exactly, so `infra()`'s two rows can't carry a `demo:` ref and
    /// still compose. The `demo` suffix on the id (`cloudflare:cert:demo0`)
    /// is what keeps this scoped to rows this file actually wrote, since a
    /// real connected Cloudflare account's OWN cert refs share the same
    /// prefix (`cloudflare:cert:<real zone id>`) and must never be swept up
    /// by `clear`/`teardown`.
    static let refPrefixes = ["demo:", "sample:demo-shot-", "files:demo/",
                              // The person's OWN posts wear the real bridge's
                              // prefix (see `social()`), so the inbound half
                              // can find them — and so teardown needs it or
                              // they outlive the demo. `fc:demo:` stays for
                              // the casts a demo poured before the Farcaster
                              // seat was retired (prd §1110).
                              "fc:demo:", "bsky:demo:",
                              // The live doors' demo notices (Instagram,
                              // TikTok, Threads) wear their real seats' refs so
                              // Social's rows and faces read them; the `demo-`
                              // infix keeps teardown off a real notice. Missing
                              // until 2026-10-15, so they outlived Exit on a
                              // new person's Feed (found walking a first run).
                              "ig-live:notif:demo-", "tiktok:live:notif:demo-",
                              "threads-live:notif:demo-",
                              "import:receipt:", "cloudflare:cert:demo",
                              // The agent rooms' demo conversations (2026-09-20)
                              // carry the REAL `agentchat:` prefix, because
                              // `AgentChatView` fences its query on it and a
                              // `demo:` ref would land a row the Chat tile
                              // cannot see. The `demo-` infix keeps teardown off
                              // a conversation the developer actually had.
                              "agentchat:demo-",
                              // The MetaMask Card head's demo spends (prd §858)
                              // wear the real seat's `metamaskcard:spend:` shape
                              // so `MetaMaskCardRoomSource` counts them; the
                              // `demo` infix keeps teardown off a real swipe.
                              "metamaskcard:spend:demo",
                              // Plasma One's demo days (prd §1311) wear the
                              // real `plasmaone:day:` shape for the same reason.
                              "plasmaone:day:demo",
                              // The ether.fi Cash head's demo spends (prd §868),
                              // for the same reason one line up: they left the
                              // blanket `demo:` family to wear the real seat's
                              // `etherficash:spend:` shape, which is what
                              // `CardSpendSeat` tells a card purchase from the
                              // unstake and risk rows sharing that room. The
                              // `demo` infix keeps teardown off a real swipe.
                              "etherficash:spend:demo",
                              // The GitHub feed's demo rows (prd §674 — one
                              // feed, a tag per row) carry the real bridge's
                              // `gh:` shape so `GitHubRoom` recognises them,
                              // so teardown and the freshness re-stamp need
                              // these or they outlive the demo. Both are
                              // demo-specific (they carry `demo`), so a real
                              // notification (`gh:notif:<id>`) is never touched.
                              "gh:demo", "gh:notif:demo",
                              // The three finance seats of §780b/§780c. Their
                              // demo rows carry the REAL bridges' ref shapes
                              // (`AcornsLive.refPrefix`, `RocketMoneyLive`'s,
                              // `NerdWalletBridge`'s) so each seat's own
                              // dedupe recognises them — which means teardown
                              // needs these three or they outlive the demo,
                              // indistinguishable from a real landed balance.
                              "acorns:", "rocketmoney:",
                              // Privy's demo rows carry the real seat's ref
                              // shapes (`privy:app:`, `privy:tx:`) so its own
                              // dedupe recognises them — so teardown needs them
                              // too (prd §803g).
                              "privy:app:", "privy:tx:",
                              // AWS/Polar/Dodo (2026-08-31, prd §484's check
                              // G) — same reasoning as GitHub above: their
                              // rows carry the REAL bridges' ref shapes,
                              // because each head matches on them literally,
                              // so exit() and the freshness re-stamp both
                              // need these or the rows outlive the demo and
                              // freeze in place looking like real ones.
                              "aws:", "polar:", "dodopayments:",
                              // Wise (prd §778) — the same reasoning again:
                              // its rows carry the REAL bridge's
                              // `wise:transfer:` shape so the seat's own
                              // dedupe and heal recognise them, so exit() and
                              // the freshness re-stamp need this entry or they
                              // outlive the demo looking like real transfers.
                              "wise:transfer:demo",
                              // SimpleFIN (prd §1663) — the real seat's
                              // escaped ref shape with "demo" as the bank.
                              "simplefin:txn:demo",
                              // Peer/Privacy Pools rows carry the REAL
                              // bridges' own ref prefixes (2026-08-10, so
                              // their room heads' ref-shape matching
                              // recognises them) rather than the generic
                              // "demo:" family every other seed uses — so
                              // exit() needs its own entries or these rows
                              // outlive the demo, indistinguishable from a
                              // real synced deposit/fill.
                              // …including the RAGEQUIT that closes the loop
                              // (2026-08-17, prd §397). Without its own entry
                              // the exit row outlives the demo AND goes on
                              // joining to nothing, which is the one shape
                              // that could make a real deposit read
                              // "Reclaimed" on evidence that isn't real.
                              // Telegram (prd §456), the same reasoning a
                              // fourth time, and here it cuts both ways: the
                              // channel posts MUST carry the real
                              // `telegram:post:` shape or `Corpus.arrivedLive`
                              // never lets them into All and the demo shows
                              // the wrong behaviour for the one rule this seat
                              // exists to prove — while a bare real prefix in
                              // teardown would delete a REAL followed
                              // channel's rows off a lived-in install. Hence
                              // a demo marker inside the real shape, so both
                              // halves are exact.
                              "telegram:post:demo-", "telegram:saved:demo-",
                              // The chats moved from the export's shape to the
                              // live read's (prd §1635); the old spelling stays
                              // so a demo poured before it still leaves whole.
                              "telegram:chat:demo-", "telegram:dm:demo-",
                              // X's live notices (prd §707) — Telegram's case
                              // exactly, on the second seat to hold both
                              // shapes at once. The demo notice must carry the
                              // real `x-live:notif:` namespace or
                              // `Corpus.arrivedLive` reads it as archive: kept
                              // out of All, and the sheet introduces a notice
                              // hours old as "From your X archive." A bare
                              // real prefix in teardown would delete a REAL
                              // person's notifications, so the demo marker
                              // sits INSIDE the real shape and both halves
                              // stay exact.
                              "x-live:notif:demo-",
                              // X's Following posts and chats (prd §1582,
                              // §1244): the same marker inside the real shape.
                              "x-live:post:demo-", "x-live:dm:demo-",
                              // Instagram's and TikTok's live notices (prd
                              // §832), X's case exactly: the real namespace
                              // with the demo marker inside it.
                              "ig-live:notif:demo-", "tiktok:live:notif:demo-",
                              "peer:demo", "privacypools:dep:demo",
                              "privacypools:ragequit:demo",
                              // GitLab's two families (prd §911): the real
                              // seat's ref shapes with the demo marker inside.
                              "gitlab:issue:demo", "gitlab:mr:demo",
                              // Walletbeat (prd §419) carries the REAL ref
                              // shapes for the same reason as GitLab above —
                              // the room head joins a watch to its stored card
                              // by the wallet id inside the ref, so a "demo"
                              // segment would make every seeded wallet resolve
                              // to no directory entry and draw as unrated.
                              "walletbeat:wallet:", "walletbeat:news:",
                              "walletbeat:rev:",
                              // L2BEAT (prd §428) carries the REAL ref shapes for
                              // Walletbeat's exact reason above — the room head joins
                              // a watch to its assessment by the project id inside the
                              // ref, so a "demo" segment would make every seeded chain
                              // resolve to no directory entry and draw as unassessed.
                              "l2beat:chain:", "l2beat:news:", "l2beat:rev:",
                              // The two PostHog WATCH rows (2026-08-10) carry
                              // the real `posthog:metric:` shape for
                              // the same reason — no "demo" segment is
                              // possible here since the event name itself
                              // must be real for the room head to read it.
                              // Scoped to the EXACT two names the demo uses
                              // (never a bare "posthog:metric:" prefix, which
                              // would sweep up a real custom watch) — the
                              // PostHog left the catalogue (money only,
                              // 2026-12-19); kept so a demo poured before
                              // it still unwinds completely.
                              "posthog:metric:signed_up",
                              "posthog:metric:doc_exported",
                              // Retired 2026-09-30 (the demo's app stopped
                              // being Casberi), kept so a demo poured before
                              // the rename still unwinds completely.
                              "posthog:metric:answer_asked",
                              // Railgun rows (2026-08-11) carry the real
                              // "railgun:shield:"/"railgun:unshield:" prefix
                              // for the same ref-shape-matching reason as
                              // Peer/Privacy Pools above.
                              "railgun:shield:demo", "railgun:unshield:demo",
                              // KEPT PAST prd §638 (2026-09-06), when the
                              // Open Food Facts and 1Claw seats left the
                              // catalog and this seeder stopped writing their
                              // rows: a demo poured by an OLDER build still
                              // carries them, and exit() walks this list, so
                              // dropping the entries here would orphan those
                              // rows on every install that updated mid-demo
                              // — the §510a class exactly. (Stocktwits left
                              // with them for one commit and came back under
                              // Wallet the same day; its rows are seeded
                              // again below.)
                              // Stock watches join the REAL namespace —
                              // `StockWatch.watchedSymbols` reads Markets'
                              // stocks by that exact prefix, so a "demo:"
                              // ref would land rows the setup screen cannot
                              // see. EXACT refs, never the bare prefix, for
                              // the PostHog reason above: a real watch on one
                              // of these three symbols must survive demo exit.
                              StockWatch.symbolRef("AAPL"),
                              StockWatch.symbolRef("NVDA"),
                              StockWatch.symbolRef("TSLA"),
                              // The purchase seats (2026-08-12, prd §368) carry
                              // the REAL ref shapes for the Peer/Privacy Pools
                              // reason exactly: `PurchaseStage.archetype` forks
                              // on those prefixes, so a "demo:" ref would leave
                              // every seeded receipt wearing the generic sheet
                              // and the category would look unbuilt in the one
                              // place anyone can see it without an account.
                              // They keep a "demo" SEGMENT, so nothing real can
                              // collide with them.
                              "privacy:txn:demo", "bitrefill:order:demo",
                              "bitrefill:invoice:demo",
                              // Open Food Facts keys on the barcode itself and
                              // there is nowhere to put a "demo" segment — the
                              // ref IS the product's code, and the scanned
                              // card's own barcode rung reads it back. EXACT
                              // refs, never a bare "off:" prefix, for the
                              // PostHog/Stocktwits reason above: a real scan of
                              // one of these three products must survive demo
                              // exit, and a bare prefix would take every scan
                              // in the corpus with it.
                              "off:5060403320102", "off:8717677332304",
                              "off:5391520941016",
                              // The demo vault. Scoped to its own FOLDER,
                              // never the bare "obsidian:" prefix, so exiting
                              // the demo can never delete a real vault's
                              // notes — `files:demo/`'s shape, same reason.
                              "obsidian:demo-vault/",
                              // Fileverse's demo docs (prd §1346): the REAL
                              // `fileverse:<portal>:<id>` shape on a portal
                              // named `0xdemo`, which no real contract address
                              // (0x and forty hex) can ever be.
                              "fileverse:0xdemo:",
                              // App Store Connect joins the REAL `asc:` shapes
                              // because `WorkStage.ascOutcome` parses the ref
                              // itself. EXACT refs, never a bare "asc:" prefix
                              // — the PostHog/Stocktwits reason: a real
                              // version, review or build row must survive.
                              "asc:version:demo1:IN_REVIEW", "asc:review:demo1",
                              "asc:build:demo285", "asc:buildexpiry:demo274",
                              "asc:build:demo286", "asc:review:demo2",
                              // The approval joins the REAL `wallet:approval:`
                              // namespace because `WalletPrepare.applies`
                              // parses it. The "demo" segment keeps it clear
                              // of a real grant (the `peer:demo` shape).
                              "wallet:approval:demo",
                              // **The three families that were MISSING until
                              // 2026-08-17.** Each joins a real namespace for
                              // the `peer:demo` reason above and each kept a
                              // "demo" segment, so the seeder was right — it
                              // was this list that was short, and the failure
                              // is silent in the worst direction: `clear`
                              // walks these prefixes, so the rows outlived
                              // every exit, and `restampIfStale` walks the
                              // same list, so they also froze in place while
                              // the other ~390 rows moved forward.
                              //
                              // Safe is the one that mattered most, because
                              // `teardown` DOES call `SafeBridge
                              // .clearDemoSnapshot()`: the head went and the
                              // rows stayed, leaving orphans still tagged
                              // "Your turn" and "Ready to execute" with
                              // nothing behind them to be your turn AT. A
                              // demo that cannot be left is the one promise
                              // `DemoBanner` makes out loud.
                              "wallet:safe:eth:demo", "1claw:policy:demo",
                              // Bitcoin keys on the demo wallet address, so
                              // the prefix stops before it — `bitcoin:settled:`
                              // alone would take a real settled transfer with
                              // it, the bare-prefix trap the PostHog and
                              // Stocktwits entries above are scoped against.
                              "bitcoin:settled:\(demoWallet):demo",
                              // Dropbox joins the real namespace so its images
                              // can satisfy `FilesBridge.isStoredPicture`
                              // (2026-08-17) — scoped to the demo FOLDER, never
                              // the bare `dropbox:` prefix, which would take a
                              // real connected folder's rows with it.
                              "dropbox:demo/"] + escapedPrefixes

    /// The four families that were MISSING from `refPrefixes` until 2026-08-28 (prd §510a),
    /// hoisted into their own list because `sweepEscapedRows` has to name
    /// exactly these and nothing else — and naming them twice is how the two
    /// halves of a repair start disagreeing.
    ///
    /// Found from a user report: a new install showed four CardPointers offers
    /// for a seat that had never been connected, with no way to remove them (a
    /// disconnected seat offers no Disconnect verb). Each joins a real
    /// namespace for the `peer:demo` reason `refPrefixes` gives above — and
    /// `clear` walks that list, so every one of them outlived every exit,
    /// indistinguishable from a real synced row, and froze in place besides
    /// (`restampIfStale` walks the same list). The fifth instance of exactly
    /// this class.
    static let escapedPrefixes: [String] = [
        // CardPointers keeps a "demo" segment inside the real
        // `cardpointers:offer:` shape, so nothing a real account could land
        // collides with it.
        "cardpointers:offer:demo",
        // The wallet's three reconciling deadlines (2026-08-17) — landed under
        // `source: "Wallet"` with the real bridges' shapes so each bridge
        // reconciles its own row. Two are scoped by the demo WALLET, which is
        // exact. The ENS one cannot be: `wallet:ensexpiry:` keys on the NAME,
        // so it is listed as an exact ref and carries the PostHog/Stocktwits
        // accepted risk — somebody watching `quillmark.eth` themselves would lose
        // that row on demo exit.
        "aerodrome:vote:\(demoWallet):",
        "hyperliquid:unlock:\(demoWallet):",
        "wallet:ensexpiry:quillmark.eth",
        // The ENS seat's follows (prd §534) — the Stocktwits reason exactly:
        // `ENSWatch.follow` builds the same ref a real follow would, so a
        // real follow of one of these three names must survive demo exit.
        // The moment ref carries a timestamp and cannot be escaped exactly;
        // it is scoped by name instead, which is still narrower than the
        // bare "ens:" prefix every OTHER followed name sits under.
        ENSName.ref(for: "nick.eth"),
        ENSName.ref(for: "quillmark.eth"),
        "ens:registered:uma.eth:",
    ]

    /// Ref shapes the demo used to write and no longer does (prd §510a).
    ///
    /// **`refPrefixes` has only ever known the CURRENT spelling**, and this
    /// seeder has re-spelled refs repeatedly — every time for a good reason
    /// (§349's Peer/Privacy Pools, §401's Radicle: a
    /// gate keyed on a real ref shape cannot be satisfied by a `demo:` row).
    /// Each of those renames orphaned whatever the PREVIOUS build had already
    /// landed: `clear` walks today's list, the old rows match nothing in it,
    /// and they outlive every exit — on the device and, because the store is
    /// mirrored, in the CloudKit zone that a fresh install pulls from.
    ///
    /// So a rename is a teardown change too, and the entry is retired here
    /// rather than deleted. Every one is scoped tightly enough that nothing
    /// real can match it.
    static let retiredPrefixes: [String] = [
        // Radicle's demo repository id, before §401 replaced it with a
        // deliberately fake `zDEMO…` one. This RID was MEASURED — a real
        // repository — which is exactly why the `:demo` row segment is kept in
        // the prefix: somebody genuinely following this repo must not lose
        // their rows. Two entries because the kind sits before the rid.
        "radicle:patch:rad:z3gqcJUoA1n9HaHKufZs5FCSGazv5:demo",
        "radicle:issue:rad:z3gqcJUoA1n9HaHKufZs5FCSGazv5:demo",
        // `DemoCorpus`'s four wallet rows, under both spellings it shipped
        // ("Zerion" was the source before the wallet read was ours). EXACT
        // refs, never a `wallet:` prefix — `WalletIngest` writes `wallet:<uid>`
        // for every real transfer, and a prefix here would empty a real
        // wallet room. That seeder is DEBUG-only, so these reach a released
        // install by ONE route: a dev simulator signed into the same iCloud
        // account, which mirrors them like anything else.
        "wallet:0xa1", "wallet:0xa2", "wallet:0xa3", "wallet:0xa4",
        "zerion:0xa1", "zerion:0xa2", "zerion:0xa3", "zerion:0xa4",
        // …and its one Bankr fixture, from before that seat existed.
        "bankr:ask-01",
        // The builders' scope (2026-12-05) deleted Splits and Radicle; their
        // demo rows wore the real seats' ref shapes, so a build that seeded
        // them is swept by these until every install has run once.
        "splits:account:demo", "splits:tx:demo",
        "radicle:patch:rad:zDEMO", "radicle:issue:rad:zDEMO",
    ]

    /// The repair for installs that already carry them (prd §510a, 2026-08-28).
    ///
    /// Fixing `refPrefixes` fixes every exit from today on and reaches NOTHING
    /// already on a device — the exit that dropped these rows has already run,
    /// and the store is CloudKit-mirrored, so on a fresh install they arrive
    /// from the zone looking exactly like real synced rows. That is what the
    /// report described: four CardPointers offers on an install that had never
    /// connected the seat, and no door to remove them, because a seat that was
    /// never connected offers no Disconnect.
    ///
    /// Deletes `escapedPrefixes` and `retiredPrefixes` — never the whole
    /// `refPrefixes` list, which would take a legitimately seeded demo apart —
    /// and refuses while a demo is live, since in that state these rows are
    /// exactly the demo the person is looking at. Returns the number removed.
    ///
    /// CHUNKED, so the walk is interruptible (PERF 2026-09-01, perf-spec
    /// P5.4). The fetch is unqualified — a `sourceRef` prefix test is not
    /// something a `#Predicate` can carry across ~30 prefixes — so this is a
    /// whole-corpus walk on the main actor, running 400ms after the first
    /// frame from the migration block. It is once per install, which bounds
    /// how OFTEN it costs and not how MUCH: the install it runs on is
    /// precisely the one whose corpus has just arrived from the zone.
    ///
    /// Same rows, same prefixes, same single save. Only the WALK is sliced,
    /// never the fetch (`AgentOpenCache.scanPaged`'s ruling — no index on the
    /// sort key, so paging re-sorts per page). The delete runs after the last
    /// yield with nothing suspending in between, so the one `.live` filter
    /// there covers it (corollary 6's own condition); the collect loop
    /// re-checks per row, since a heal can delete one mid-walk and reading
    /// `sourceRef` off a tombstone traps.
    @MainActor
    @discardableResult
    static func sweepEscapedRows(_ context: ModelContext, chunk: Int = 1500) async -> Int {
        guard !DemoMode.isActive else { return 0 }
        let sweep = escapedPrefixes + retiredPrefixes
        let all = (try? context.fetch(FetchDescriptor<Thing>())) ?? []
        var orphans: [Thing] = []
        var i = 0
        while i < all.count {
            let end = min(i + chunk, all.count)
            for n in i..<end where all[n].isLive {
                guard let ref = all[n].sourceRef else { continue }
                if sweep.contains(where: { ref.hasPrefix($0) }) { orphans.append(all[n]) }
            }
            i = end
            if i < all.count { await Task.yield() }
        }
        let doomed = orphans.filter(\.isLive)
        for thing in doomed { context.delete(thing) }
        if !doomed.isEmpty { context.saveHonestly() }
        return doomed.count
    }

    // MARK: - Entry point

    /// Seed unless this exact version is already in. Safe to call on every
    /// launch; costs one UserDefaults read when there's nothing to do.
    @MainActor
    static func seedIfNeeded(_ context: ModelContext) {
        guard DemoState.seedsDemoData else { return }
        guard UserDefaults.standard.integer(forKey: versionKey) != version else { return }
        seed(context)
        UserDefaults.standard.set(version, forKey: versionKey)
    }

    /// The demo's Telegram chats under the export's shape, from before they
    /// took the live read's (prd §1635): the same chats under a new ref, so a
    /// demo in progress would draw each twice. Deleted by their own prefix,
    /// never by absence from a read.
    @MainActor
    private static func dropExportShapedChats(_ stored: [Thing], _ context: ModelContext) {
        for thing in stored where thing.isLive
            && thing.sourceRef?.hasPrefix("telegram:chat:demo-") == true {
            context.delete(thing)
        }
    }

    /// Insert the rooms and the bridge state the room heads read.
    ///
    /// Deduped on `sourceRef` the way every real ingest is, and for the same
    /// reason: `-demoSeed force` exists so an edit to the table can be checked
    /// without reinstalling, and without this a second run files a second copy
    /// of every row. That is not merely untidy — a leaderboard's SUBTITLE sums
    /// the rows it counted, so five forced runs read "43,875 saved messages"
    /// over five identical bars. Caught exactly that way on the sim.
    @MainActor
    static func seed(_ context: ModelContext) {
        let stored = (try? context.fetch(FetchDescriptor<Thing>())) ?? []
        dropExportShapedChats(stored, context)
        let landed = Set(stored.compactMap(\.sourceRef))
        for thing in rooms() where !landed.contains(thing.sourceRef ?? "") {
            context.insert(thing)
        }
        context.saveHonestly()
        refreshLanded(context)
        seedBridgeState()
    }

    /// Bring every landed demo row's DRAWN fields up to the current table
    /// (prd §1005). Returns how many rows moved.
    ///
    /// `seed` and the pour both skip a ref already in the store — correctly,
    /// or a second run files a second copy — so a row poured before a table
    /// change kept what it was poured with for as long as the person stayed
    /// in the demo. That is how §890's one-picture-per-row fix never reached
    /// a store poured before it: GitHub issues still wore football stadiums,
    /// Telegram's grid still held two, and §915's subject-first titles still
    /// read "Mentioned you · casberi/app · seed…". Only what a row DRAWS is
    /// copied; dates stay the restamp's, and read and pin state stay yours.
    @MainActor
    @discardableResult
    static func refreshLanded(_ context: ModelContext) -> Int {
        var fresh: [String: Thing] = [:]
        for thing in rooms() {
            if let ref = thing.sourceRef, fresh[ref] == nil { fresh[ref] = thing }
        }
        let all = (try? context.fetch(FetchDescriptor<Thing>())) ?? []
        var moved = 0
        for thing in all {
            guard let ref = thing.sourceRef, let now = fresh[ref] else { continue }
            var changed = false
            func take<V: Equatable>(_ path: ReferenceWritableKeyPath<Thing, V>) {
                if thing[keyPath: path] != now[keyPath: path] {
                    thing[keyPath: path] = now[keyPath: path]
                    changed = true
                }
            }
            take(\.title)
            take(\.content)
            take(\.summary)
            take(\.postText)
            take(\.authorHandle)
            take(\.previewImageURL)
            take(\.imageURLs)
            take(\.previewImageData)
            // What a room reads as its subject, and the words a row quotes
            // (prd §1026): without these an older pour kept every topic map
            // and quoted post the table no longer holds.
            take(\.ocrTopics)
            take(\.enrichedText)
            take(\.postAuthor)
            take(\.quote)
            take(\.parent)
            // A watch's anchor is drawn too ("+8.4% since you followed"): a
            // token swapped in the table (Degen → Chainlink) kept the old
            // one's price and read +252,012%.
            take(\.watchPriceUsd)
            if changed { moved += 1 }
        }
        if moved > 0 { context.saveHonestly() }
        return moved
    }

    /// Remove everything this seeder owns — things and the state it planted.
    /// Returns the row count deleted.
    @MainActor
    @discardableResult
    static func clear(_ context: ModelContext) -> Int {
        let all = (try? context.fetch(FetchDescriptor<Thing>())) ?? []
        let mine = all.filter { thing in
            guard let ref = thing.sourceRef else { return false }
            return refPrefixes.contains { ref.hasPrefix($0) }
        }
        for thing in mine { context.delete(thing) }
        context.saveHonestly()
        UserDefaults.standard.removeObject(forKey: versionKey)
        return mine.count
    }

    // MARK: - Teardown

    /// The rooms whose visit history `seedBridgeState` plants, hoisted so the
    /// seed and the unseed read ONE list. Split apart they drift, and the
    /// failure is silent in the direction that matters: a room dropped from
    /// the seed keeps its affinity forever, so the panel goes on ranking a
    /// room the demo no longer furnishes.
    ///
    /// Affinity is the panel's PRIMARY sort inside a grade (`AgentPanel.rank`),
    /// so with none of it the tiles fall back to alphabetical — which reads as
    /// arbitrary and, worse, starves whole figure kinds: the three mood rails
    /// in the app all sat below the twenty-tile cap behind rooms whose only
    /// advantage was their name. These are the rooms a demo should lead with,
    /// and they cover every figure the panel can draw.
    ///
    static let demoVisits: [String: Int] = [
        "Privacy Pools": 4, "Apple Wallet": 3,
    ]

    /// Undo everything `seed` did — the rows AND the state it planted.
    ///
    /// The mirror of `seed`, and it lives beside it deliberately: `clear`
    /// alone deletes the Things and leaves the demo wallet watched, its
    /// balance curve on disk, a seller table and a visit history — so "exit the demo" landed on an empty feed wearing five
    /// furnished rooms and a $12,480 crown. That is worse than not exiting,
    /// because the corpus is gone and the numbers above it are not.
    ///
    /// Every unwind here is BY NAME rather than a blanket wipe: this is
    /// reachable from a dev install that also holds real watched wallets and
    /// real readings, and leaving the demo must never cost those.
    /// Returns the row count deleted.
    @MainActor
    @discardableResult
    static func teardown(_ context: ModelContext) -> Int {
        let rows = clear(context)

        // The wallet, and only the one this file added. `WalletStore.remove`
        // drops the history key with the address (see its `addresses`
        // observer), so the curve needs no separate delete — but a wallet the
        // person watched themselves keeps both.
        for wallet in demoWallets {
            if let index = WalletStore.shared.addresses
                .firstIndex(where: { $0.address.lowercased() == wallet.address.lowercased() }) {
                WalletStore.shared.remove(at: IndexSet(integer: index))
            }
            // ITS NAME GOES WITH IT (user, 2026-10-14: "6 yes please fix"):
            // `add(label:)` wrote "Everyday", "Savings" and "Hardware" into
            // the book, which outlived the watch, so Sources counted them as
            // People after Exit and Start here lost steps a new person should
            // see (§1166's "not looked into"). Only while the name is still
            // the demo's, so a real name on the same address stays.
            if AddressBook.shared.entry(for: wallet.address)?.name == wallet.label {
                AddressBook.shared.remove(wallet.address)
            }
        }

        ChipMemory.forgetDemo(Array(demoVisits.keys))
        // The x402 seller reading, by key rather than through its own type:
        // the bridge is deleted (2026-09-06), and an older pour's blob would
        // otherwise outlive both the demo and the code that wrote it.
        for key in ["x402.state.v1", "x402.categories.v1"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
        // The other eleven wallet-riding seats' marks (prd §484). BY WALLET,
        // never a blanket clear of the key: a dev install may have real
        // evidence for the same protocol at a real address, and this is the
        // one demo mark that governs whether a seat exists at all.
        for evidence in walletSeatEvidence { evidence.forget(demoWallet) }
        // Apple Wallet's own bespoke connected flag, and App Store Connect's
        // planted standing — one global cache, no per-account key: a real
        // Apple Wallet or App Store Connect bridge answers to the same name
        // and there is no per-account key to tell a demo estate from a real
        // one, which is exactly what `demoReentryAvailable`'s gate exists to
        // keep off a lived-in install.
        AppleWalletBridge.connected = false
        ASCState.apps = [:]
        ASCState.standing = [:]
        ASCState.lastRead = nil
        // Same shape, same reasoning (2026-08-31): a dev install can hold a
        // real Polar connection under these very keys, so each is cleared to
        // its own empty rather than by a blanket wipe.
        PolarState.set(PolarState.Reading())
        UserDefaults.standard.removeObject(forKey: "polar.orgName")
        UserDefaults.standard.removeObject(forKey: "polar.orgSlug")
        // BY NAME (prd §401), same reasoning: a dev install may watch these very
        // wallets for real through this same store.
        WalletbeatState.forgetDemo(demoWalletbeatIDs)
        WalletbeatIncidentBook.forgetDemo(demoWalletbeatSlugs)
        // BY NAME (prd §534), same reasoning: a dev install may be reading a
        // real "nick.eth" or "quillmark.eth" through this same store.
        ENSState.forgetDemo(["nick.eth", "quillmark.eth", "uma.eth"])
        // BY NAME (prd §401), same reasoning. `L2beatState` is deliberately NOT
        // touched: the demo seeds no assessment into it — the bundled directory
        // already answers for every chain, which is exactly what a device that
        // has never synced sees, so the demo shows the real first-run state.
        L2beatMilestoneBook.forgetDemo(demoL2beatKeys)
        SafeBridge.clearDemoSnapshot()
        forgetAddressBook()
        // `clear` REMOVES the version stamp, which is right for the dev verb
        // it was written for (`-demoSeed clear`, where the next launch should
        // re-furnish). Leaving the demo is the opposite intent, and on a DEBUG
        // install `seedIfNeeded` would re-seed every room on the very next
        // launch — an exit that silently undoes itself. Stamping the current
        // version says "this one is handled" without touching `clear`'s
        // meaning for the harness.
        UserDefaults.standard.set(version, forKey: versionKey)
        return rows
    }

    // MARK: - Clock

    /// `daysAgo` days back, at `hour` local, on a stable minute.
    ///
    /// Anchored to a DAY boundary rather than a raw hour offset, for
    /// `DemoCorpus.stampDeadlines`' reason: a screen audit runs at an
    /// arbitrary time of day, and `now - 20h` drifts across midnight into a
    /// different bucket on every run. The minute is derived from the hour so
    /// the day dial (§337) shows a spread rather than marks on the hour lines.
    private static func at(_ daysAgo: Double, _ hour: Int) -> Date {
        let cal = Calendar.current
        let now = Date.now
        let day = cal.startOfDay(for: now.addingTimeInterval(-daysAgo * 86_400))
        let raw = day.addingTimeInterval(Double(hour) * 3600 + Double((hour * 17) % 60) * 60)
        // HOME IS TODAY (prd §1136i, user: "this IS the demo … it needs to
        // be fully seeded"): the table's last two days — yesterday and today,
        // whatever their hours — fold into today, in order, all before now,
        // so Home's Today is full at any hour and nothing the table meant as
        // past lands in Coming up. A row the table dates AHEAD (a negative
        // `daysAgo`) stays ahead.
        guard daysAgo >= 0, daysAgo < 2 else { return raw }
        let today = cal.startOfDay(for: now)
        guard let yesterday = cal.date(byAdding: .day, value: -1, to: today),
              let tomorrow = cal.date(byAdding: .day, value: 1, to: today) else { return raw }
        let share = min(max(raw.timeIntervalSince(yesterday) / tomorrow.timeIntervalSince(yesterday), 0), 1)
        let span = max(now.timeIntervalSince(today) - 120, 0)
        return today.addingTimeInterval(60 + share * span)
    }

    // MARK: - Row builder

    /// One seeded row. `tune` sets the fields that make a room's hero draw —
    /// they are all post-init properties on `Thing`, which is why this takes a
    /// closure rather than growing thirty parameters.

    private static func row(_ kind: ThingKind, _ title: String,
                            source: String, ref: String,
                            days: Double, hour: Int = 10,
                            content: String = "", tags: [String] = [],
                            _ tune: ((Thing) -> Void)? = nil) -> Thing {
        let when = at(days, hour)
        let thing = Thing(kind: kind, title: title, content: content, source: source,
                          createdAt: when, capturedAt: when, tags: tags,
                          sourceRef: ref)
        tune?(thing)
        return thing
    }

    /// A row's own picture, as the URL string `RemoteImageLoader` resolves in
    /// DEBUG — keyed by SUBJECT, one bundled asset per key (2026-09-23, prd
    /// §890). This was `art(_ n: Int)`, cycling `n % 4` through four bundled
    /// football photos, so every picture in the demo was one of four and a
    /// person scrolling any two rooms saw the same luchador mask behind a
    /// tram timetable, an album and a Notion page. The keys and what each
    /// picture shows are `scripts/demo-art/pictures.py`; `DemoPictureTests`
    /// fails if two rows share one or a key has no asset.
    private static func art(_ key: String) -> String { "sample:pic-\(key)" }

    /// The bundled product stills, generated by
    /// `scripts/make-demo-art.swift`. Bitrefill's two orders take 1–2,
    /// matching that script's own `products` order — so a row and the still
    /// it opens can't drift apart without the script being re-run.
    ///
    /// Separate from `art(_:)` on purpose: a product still is a thing being
    /// sold, drawn as one (a linen apron illustrated by a stock portrait was
    /// reported from the room itself, 2026-08-11).
    private static func productArt(_ n: Int) -> String { "sample:product-\(n)" }

    /// The demo cast's profile pictures — see `scripts/make-demo-art.swift`.
    /// Both social stores hydrate a real `avatarURL` for every watched
    /// account, and every landed post carries its author's, so a demo without
    /// them draws the source's brand glyph where the app draws a person.
    /// A demo person's face. The leading "@" is stripped because handles are
    /// stored BOTH ways across the corpus — X's archive keeps the "@" and the
    /// social bridges don't — and an asset called `sample:avatar-@lindsey`
    /// resolves to nothing at all, which renders as the source glyph and reads
    /// exactly like a person who has no picture.
    private static func avatarArt(_ handle: String) -> String {
        "sample:avatar-\(handle.hasPrefix("@") ? String(handle.dropFirst()) : handle)"
    }

    /// The same picture as stored bytes, for the rooms that draw pixels from
    /// the corpus rather than a URL (Photos, Files, Snapchat memories).
    private static func pixels(_ key: String) -> Data? {
        stored(art(key))
    }

    /// A bundled picture's bytes, re-encoded the way an ingest stores them.
    private static func stored(_ ref: String) -> Data? {
        UIImage.demoSample(for: ref)?.jpegData(compressionQuality: 0.7)
    }

    /// A cast face as STORED BYTES, for the rows whose picture rides
    /// `previewImageData` rather than a `sample:` ref — `ContactsIngest`
    /// stamps `CNContact.thumbnailImageData` there, so that is the field the
    /// contact card reads and the only one a face can arrive by.
    ///
    /// PNG, never JPEG: the avataaars faces are circle-styled with transparent
    /// corners, and a JPEG has no alpha, so a re-encoded face arrives on a
    /// black square (the generator's own lesson, one file over).
    private static func facePixels(_ handle: String) -> Data? {
        UIImage.demoSample(for: "sample:avatar-\(handle)")?.pngData()
    }

    /// The import receipt a bulk-import room needs so ALL shows one row for it
    /// instead of the whole archive (`Corpus.showsInAll`).
    private static func receipt(_ source: String, _ line: String, count: Int, days: Double) -> Thing {
        // As `ImportReceipt.land` titles it (prd §1863): the count, never
        // the app's name again under its own header.
        row(.note, "Imported \(count) things", source: source,
            ref: Corpus.importReceiptRef(source: source),
            days: days, hour: 9, content: line)
    }

    // MARK: - The rooms

    /// Plant the state the three stored-state heads read, from `DemoMode`'s
    /// pour — internal shim over the private seeder below, so the state is in
    /// place BEFORE the rows arrive (a room head that lands after its own
    /// rows reads as a late correction rather than an app filling up).
    @MainActor
    static func seedBridgeStateForDemo() { seedBridgeState() }

    /// Internal so `DemoMode` can pour these in chunks rather than landing
    /// them all in one transaction — see `DemoMode.pourIfNeeded`.
    // MARK: - Walletbeat (prd §419)

    /// The wallets the demo says you use.
    ///
    /// THREE, chosen to exercise the coverage gate rather than to flatter the card:
    /// Rabby and MetaMask are two of only six wallets Walletbeat has examined in depth,
    /// and Ledger is one of the many it has barely started on. Seeding three well-rated
    /// wallets would demo a feature that does not exist — measured 2026-08-20, sixteen of
    /// the 32 rated wallets have under a quarter of their attributes judged, so "not rated
    /// yet" is the COMMON row and the demo has to show it.
    static let demoWalletbeatIDs = ["rabby", "metamask", "ledger"]

    /// The sentence a demo wallet's row leads with — Walletbeat's own, taken from the same
    /// seeded ratings the report card draws, so the two can never disagree.
    private static func walletbeatDemoLead(_ id: String) -> String? {
        guard let attributes = WalletbeatDirectory.demoAttributes[id],
              let entry = WalletbeatDirectory.wallets.first(where: { $0.id == id })
        else { return nil }
        let card = WalletbeatCard(
            walletID: id, name: entry.name, hardware: entry.hardware, stage: entry.stage,
            lastUpdated: entry.updated, site: nil, attributes: attributes,
            fetchedAt: Date(timeIntervalSince1970: 1_787_000_000))
        if case .finding(let attribute) = card.lead, !attribute.explanation.isEmpty {
            return attribute.explanation
        }
        return nil
    }

    /// CardPointers (prd §420) — offers on two cards, spread so the room's
    /// head has something true to lead with on the first open: one inside the
    /// week (so the deadline headline fires) and one further out. A demo whose
    /// offers all expired in one week would make the head correctly decline
    /// and `verify.sh`'s room-head coverage read that decline as a gap — the
    /// §375 X lesson, two rooms over.
    ///
    /// **It seeds all THREE of the room's groups (prd §487)**, because a demo
    /// that fills one of them proves only that one exists: a dated pair for
    /// "Coming up", one live offer CardPointers gave no expiry for ("No end
    /// date"), and one finished for "Not active". The last is the one worth
    /// having — before §487 a spent coupon was indistinguishable from a live
    /// dateless one, and a demo that seeds no finished offer cannot show that
    /// it now is. Note the old comment here claimed the Hilton row was
    /// "snoozed" while the seed only left it undated; the two groups are
    /// separate now, so it says what it does.
    private static func cardPointers() -> [Thing] {
        [
            ("Amex Gold · Amazon", "cardpointers:offer:demo1", 4.0, "$10 back on $50+", Mark.none),
            ("Amex Gold · Shell", "cardpointers:offer:demo2", 19.0, "20% back, up to $8", Mark.none),
            ("Chase Sapphire · Uber", "cardpointers:offer:demo3", 0.0, "$5 back on rides", Mark.none),
            ("Chase Sapphire · Hilton", "cardpointers:offer:demo4", 0.0, "$50 back on $250+", Mark.done),
        ].map { title, ref, dueInDays, terms, mark in
            row(.reminder, title, source: "CardPointers", ref: ref, days: 1.0, hour: 9) { thing in
                thing.summary = terms
                thing.authorHandle = title.components(separatedBy: " · ").first
                thing.mark = mark
                // A finished offer keeps no deadline, exactly as
                // `CardPointersIngest.heal` leaves it.
                if dueInDays > 0, mark != .done { thing.dueAt = at(-dueInDays, 12) }
            }
        }
    }

    private static func walletbeat() -> [Thing] {
        var out: [Thing] = []

        out += [
            ("rabby", "Rabby", 0.0),
            ("metamask", "MetaMask", 0.0),
            ("ledger", "Ledger Wallet", 0.0),
        ].map { id, name, days in
            row(.link, name, source: "Walletbeat",
                ref: WalletbeatWatch.walletRef(id),
                days: days, hour: 9,
                content: "https://\(WalletbeatHost.site)/\(id)/",
                tags: ["Watchlist", id == "ledger" ? "Hardware" : "Software"]) { thing in
                thing.authorHandle = id
                // DERIVED from the seeded ratings, never hand-written.
                //
                // The first cut hardcoded these and put "MetaMask hides some transaction
                // fees" on MetaMask's row — which is RABBY's finding. A fabricated
                // finding attributed to a real company, inside the one feature built to
                // stop exactly that (§83). Deriving it also keeps the row and the report
                // card naming the same finding, which hand-written copy cannot promise.
                thing.summary = walletbeatDemoLead(id)
            }
        }

        // REAL incidents, with their REAL statuses. Deliberately no fabricated
        // "unresolved" row: the open-incident branch is worth demoing, but not at the
        // price of the demo asserting that a named company currently has an unpatched
        // vulnerability it does not have.
        out.append(
            row(.link, "Silent Signature Extraction Vulnerability in Rabby Browser Extension",
                source: "Walletbeat", ref: "walletbeat:news:rabby-silent-signature-extraction",
                days: 1.0, hour: 14,
                content: "https://\(WalletbeatHost.site)/news/",
                tags: ["Vulnerability", "Rabby"]) { thing in
                thing.authorHandle = "rabby"
                thing.summary = "A malicious app could queue a fund-draining signature request hidden by a Chrome pop-under bug, and unlocking the wallet signed it without the request ever being seen. Rabby shipped a fix; no funds were reported lost."
            })

        out.append(
            row(.link, "Serious · Unauthorized Access to SafePal Customer Order Information",
                source: "Walletbeat", ref: "walletbeat:news:safepal-customer-order-data-exposure",
                days: 4.0, hour: 11,
                content: "https://\(WalletbeatHost.site)/news/",
                tags: ["Data breach"]) { thing in
                thing.summary = "An authorization flaw in SafePal's order-tracking plug-in allowed unauthorized access to customer order records, including shipping details."
            })

        out.append(
            row(.link, "Customer Data Exposed in Trezor Shipping Provider Incident",
                source: "Walletbeat", ref: "walletbeat:news:trezor-shipmonk-data-breach",
                days: 7.0, hour: 16,
                content: "https://\(WalletbeatHost.site)/news/",
                tags: ["Data breach"]) { thing in
                thing.summary = "A fulfillment partner's breach exposed buyer names and addresses. Keys and devices were untouched — the risk is phishing that knows your name."
            })

        // The INCIDENT BOOK, which nothing seeded until now (prd §422) — so the
        // sheet's fact card, the row's "you use this" marker and the directory's
        // unresolved flag all read a store that was empty in the demo, and the
        // sheet-anatomy check passed over a head drawing nothing beneath it. The
        // teardown half already existed (`WalletbeatIncidentBook.forgetDemo`,
        // §401) with nothing to forget.
        //
        // REAL statuses, holding the ruling above: every one of these was fixed
        // or contained, so nothing here claims a named company currently has an
        // unpatched hole. That means the OPEN branch stays undemoed — correct,
        // and the reason `verify.sh` cannot cover the notification this feeds.
        seedWalletbeatIncidents()

        // A revision, so the third row shape in this room is demoed too.
        out.append(
            row(.link, "Walletbeat changed its rating of Rabby's app isolation",
                source: "Walletbeat", ref: "walletbeat:rev:rabby:appIsolation:FAIL:2026-07-20",
                days: 2.0, hour: 10,
                content: "https://\(WalletbeatHost.site)/rabby/",
                tags: ["Rating"]) { thing in
                thing.authorHandle = "rabby"
                thing.summary = "Rabby does not have an option to create a new account as part of the app connection flow."
            })

        return out
    }

    /// The slugs this demo plants in `WalletbeatIncidentBook`, so the teardown can
    /// take exactly those and leave a dev install's real incidents alone (§401).
    static let demoWalletbeatSlugs = [
        "rabby-silent-signature-extraction",
        "safepal-customer-order-data-exposure",
        "trezor-shipmonk-data-breach",
    ]

    // MARK: - ENS (prd §534)

    /// Three followed names, each a different rung of the ladder — the same
    /// reason `WalletbeatDirectory`'s three demo wallets cover three verdicts
    /// rather than three copies of one. A flat "all three expiring soon" demo
    /// would never show the feature the seat exists for: the ninety days after
    /// expiry where only the owner can still renew.
    ///
    /// Real refs, spelled through `ENSName`'s own builder — and listed in
    /// `refPrefixes` as EXACT refs, the Stocktwits/PostHog reason: a real
    /// follow of one of these three names must survive demo exit.
    private static func ens() -> [Thing] {
        var out: [Thing] = []

        // ACTIVE, well outside the horizon — the ordinary state most followed
        // names sit in most of the time, so the room isn't wall-to-wall alarm.
        out.append(row(.link, "nick.eth", source: "ENS", ref: ENSName.ref(for: "nick.eth"),
                       days: 30, hour: 9, content: "https://app.ens.domains/name/nick.eth",
                       tags: ["Watchlist"]) { thing in
            thing.authorHandle = "nick.eth"
            thing.title = ENSName.title(name: "nick.eth",
                                        expiry: Date.now.addingTimeInterval(400 * 86_400))
            thing.dueAt = ENSName.nextCliff(expiry: Date.now.addingTimeInterval(400 * 86_400))
        })

        // GRACE — expired inside the window only its owner can still renew.
        // The state neither `ENSExpiry` nor any wallet screen has ever shown,
        // and the whole reason this seat exists rather than riding the wallet.
        let graceExpiry = Date.now.addingTimeInterval(-20 * 86_400)
        out.append(row(.link, "quillmark.eth", source: "ENS", ref: ENSName.ref(for: "quillmark.eth"),
                       days: 20, hour: 11, content: "https://app.ens.domains/name/quillmark.eth",
                       tags: ["Watchlist", "Grace"]) { thing in
            thing.authorHandle = "quillmark.eth"
            thing.title = ENSName.title(name: "quillmark.eth", expiry: graceExpiry)
            thing.dueAt = ENSName.nextCliff(expiry: graceExpiry)
        })

        // A name you were WAITING ON, taken. The moment neither ENS.com nor a
        // wallet screen tells anyone — this is a name nobody here owns.
        let registeredAt = Date.now.addingTimeInterval(-3 * 86_400)
        let registeredExpiry = registeredAt.addingTimeInterval(365 * 86_400)
        out.append(row(.link, "uma.eth registered", source: "ENS",
                       // A FIXED tail, never the clock: the pour skips a row
                       // whose ref has landed, so an epoch here added another
                       // copy on every demo entry (18 in Activity, 2026-10-28).
                       // Still under `escapedPrefixes`' `ens:registered:uma.eth:`.
                       ref: "ens:registered:uma.eth:demo",
                       days: 3, hour: 8,
                       content: "https://app.ens.domains/name/uma.eth",
                       tags: ["Registered"]) { thing in
            thing.authorHandle = "uma.eth"
            thing.title = "uma.eth was registered — it expires \(ENSName.dateWord(registeredExpiry, from: registeredAt))"
        })

        return out
    }

    // MARK: - L2BEAT (prd §428)

    /// The chains the demo says you use.
    ///
    /// Read from the SNAPSHOT's own list rather than re-spelled here, so the demo and the
    /// generator can never disagree about which three the bundle was built around.
    /// `scripts/l2beat-snapshot.py` picks them to exercise the range rather than to
    /// flatter the card: one on a higher rung, one at the bottom with a flagged sequencer,
    /// and Arbitrum because its exit window is the measured second-reading case.
    static var demoL2beatIDs: [String] { L2beatDirectory.demoChains }

    /// How many of L2BEAT's recorded incidents the demo lands.
    ///
    /// Six, which at the time of writing reaches back about three months — far enough that
    /// the room's 90-day window has something in it AND something outside it, which is the
    /// pair the head's two branches need to be worth demoing.
    private static let demoL2beatIncidentCount = 6

    /// The incidents the demo lands: the newest few across the whole registry, plus the
    /// newest for each watched chain so the risk card's "On record" section is not empty.
    ///
    /// DERIVED FROM THE BUNDLE, never hand-written — the rule the Walletbeat demo lead
    /// already follows, and stronger here because these are real companies and real
    /// outages. Their REAL dates are kept too, so the timeline is the one the feature
    /// actually produces rather than three rows invented to look recent.
    private static var demoL2beatMilestones: [L2beatMilestone] {
        let all = L2beatDirectory.seededIncidents
        var picked = Array(all.prefix(demoL2beatIncidentCount))
        var seen = Set(picked.map(\.ref))
        for id in demoL2beatIDs {
            guard let hit = all.first(where: { $0.projectID == id }),
                  seen.insert(hit.ref).inserted
            else { continue }
            picked.append(hit)
        }
        return picked
    }

    /// The keys this demo plants in `L2beatMilestoneBook`, so the teardown can take
    /// exactly those and leave a dev install's real milestones alone (§401).
    static var demoL2beatKeys: [String] {
        demoL2beatMilestones.map { String($0.ref.dropFirst(L2beatIdentity.newsPrefix.count)) }
    }

    private static func l2beat() -> [Thing] {
        var out: [Thing] = []

        out += demoL2beatIDs.compactMap { id -> Thing? in
            guard let project = L2beatDirectory.project(id) else { return nil }
            var tags = ["Watchlist", project.layer.label]
            if let stage = project.stage, stage != .notApplicable { tags.append(stage.label) }
            return row(.link, project.name, source: "ETHBEAT",
                       ref: L2beatWatch.chainRef(id),
                       days: 0.0, hour: 9,
                       content: project.pageURL?.absoluteString ?? "",
                       tags: tags) { thing in
                thing.authorHandle = id
                // DERIVED from the bundled assessment, never hand-written — the same rule
                // the Walletbeat demo lead follows, and for the same reason: a fabricated
                // finding attributed to a real chain, inside the one feature built to stop
                // exactly that (§83). Deriving it also keeps the row and the risk card
                // naming the same finding, which hand-written copy cannot promise.
                if case .finding(let risk) = project.lead, !risk.worstExplanation.isEmpty {
                    thing.summary = risk.worstExplanation
                }
            }
        }

        // REAL incidents at their REAL dates, derived from the bundle. Nothing here is
        // invented, so the demo cannot claim an outage a named chain did not have.
        for milestone in demoL2beatMilestones {
            let project = L2beatDirectory.project(milestone.projectID)
            var tags = [L2beatMilestoneKind.incident.label]
            if let project { tags.append(project.name) }
            let daysAgo = max(Date.now.timeIntervalSince(milestone.date) / 86_400, 0)
            out.append(
                row(.link, L2beatIngest.milestoneTitle(milestone, project: project),
                    source: "ETHBEAT", ref: milestone.ref,
                    days: daysAgo, hour: 13,
                    content: milestone.url ?? project?.pageURL?.absoluteString ?? "",
                    tags: tags) { thing in
                    thing.authorHandle = milestone.projectID
                    thing.summary = milestone.summary
                    thing.externalLink = project?.pageURL?.absoluteString
                })
        }

        // The MILESTONE BOOK, so the sheet's fact card and the directory's incident flag
        // read a store that is actually populated — the gap §422 found in Walletbeat's own
        // demo, closed here on the first pass rather than three days later.
        seedL2beatMilestones()

        // A stage move, so the third row shape in this room is demoed too — and the one
        // that is the whole reason to follow this registry. REAL: Base really did reach
        // Stage 1, which is why the bundled snapshot has it there.
        if let base = L2beatDirectory.project("base"), let stage = base.stage {
            let day = "2026-08-19"
            out.append(
                row(.link, L2beatIngest.revisionTitle(
                        project: base, change: .stage(before: .stage0, after: stage)),
                    source: "ETHBEAT",
                    ref: "\(L2beatIdentity.revisionPrefix)base:\(L2beatSheet.stageSubject):\(L2beatSheet.token(for: stage)):\(day)",
                    days: 2.0, hour: 10,
                    content: base.pageURL?.absoluteString ?? "",
                    tags: ["Rating", "Stage"]) { thing in
                    thing.authorHandle = "base"
                    thing.summary = stage.meaning
                })
        }

        return out
    }

    private static func seedL2beatMilestones() {
        for milestone in demoL2beatMilestones {
            L2beatMilestoneBook.record(
                milestone, projectName: L2beatDirectory.project(milestone.projectID)?.name)
        }
    }

    private static func seedWalletbeatIncidents() {
        // Severities match the ROW TITLES above and cannot drift from them by
        // accident: `WalletbeatIngest.incidentTitle` prefixes "Serious · " at
        // exactly `.high`, which is why SafePal's demo row wears that word and
        // the other two do not.
        let facts: [WalletbeatIncident] = [
            WalletbeatIncident(
                slug: "rabby-silent-signature-extraction",
                title: "Silent Signature Extraction Vulnerability in Rabby Browser Extension",
                summary: "A malicious app could queue a fund-draining signature request hidden by a Chrome pop-under bug.",
                type: .vulnerability, severity: .medium, status: .resolved,
                publishedAt: Date().addingTimeInterval(-1 * 86_400), updatedAt: nil,
                wallets: ["rabby"], fundsImpacted: false,
                sources: [WalletbeatSource(label: "Rabby security advisory",
                                           url: "https://\(WalletbeatHost.site)/news/")]),
            WalletbeatIncident(
                slug: "safepal-customer-order-data-exposure",
                title: "Unauthorized Access to SafePal Customer Order Information",
                summary: "An authorization flaw in SafePal's order-tracking plug-in exposed customer order records.",
                type: .dataBreach, severity: .high, status: .mitigated,
                publishedAt: Date().addingTimeInterval(-4 * 86_400), updatedAt: nil,
                // Legitimately EMPTY — SafePal is not a wallet Walletbeat rates,
                // which is the documented real case and the one that proves the
                // marker declines rather than guessing.
                wallets: [], fundsImpacted: false,
                sources: [WalletbeatSource(label: "Disclosure",
                                           url: "https://\(WalletbeatHost.site)/news/")]),
            WalletbeatIncident(
                slug: "trezor-shipmonk-data-breach",
                title: "Customer Data Exposed in Trezor Shipping Provider Incident",
                summary: "A fulfillment partner's breach exposed buyer names and addresses.",
                type: .dataBreach, severity: .medium, status: .resolved,
                publishedAt: Date().addingTimeInterval(-7 * 86_400), updatedAt: nil,
                wallets: ["trezor"], fundsImpacted: false,
                sources: [WalletbeatSource(label: "Trezor statement",
                                           url: "https://\(WalletbeatHost.site)/news/")]),
        ]
        for incident in facts { WalletbeatIncidentBook.record(incident) }
    }

    static func rooms() -> [Thing] {
        var out: [Thing] = []
        out += ownCaptures()
        out += watchesAndShops()
        out += walletRoom()
        out += walletbeat()
        out += ens()
        out += l2beat()
        out += cardPointers()
        out += appleWallet()
        out += cards()
        out += work()
        out += writing()
        return out
    }

    // MARK: Rooms that lead with a topic treemap

    /// The counterparties the wallet transfers name, and the synthetic address
    /// each one owns (2026-08-11). Ordered as the address book should read.
    ///
    /// `kind` is not decoration — the book draws a face for a `wallet`, the
    /// machinery mark for a `contract`, and its own mark for a `safe`, so the
    /// three named here are what make the demo exercise all three rather than
    /// twelve identical rows. Assigned by what each counterparty really IS: a
    /// person or an exchange deposit address is a wallet, a router or an
    /// orchestrator is a contract, and the household's shared account is a
    /// Safe. (That Safe was "Gnosis Pay" until prd §1318 removed the seat.)
    static let demoCounterparties: [(name: String, kind: AddressBook.Kind)] = [
        ("Sam", .wallet), ("Mia", .wallet), ("Coinbase", .wallet),
        ("Stripe", .wallet), ("Bitrefill", .wallet),
        ("Uniswap", .contract), ("Peer", .contract),
        ("Household Safe", .safe),
    ]

    /// Counterparties an earlier demo named and this one no longer does. Still
    /// FIXTURES (`AddressBook.fixtureKeys`) and still unwound by
    /// `forgetAddressBook`, because a book seeded by an older build keeps the
    /// entry: dropping the name from both would turn a demo's synthetic
    /// address into a contact nobody typed (prd §549). "Gnosis Pay" left with
    /// its seat (prd §1318).
    static let retiredDemoCounterparties = ["Gnosis Pay"]

    /// One stable synthetic address per counterparty NAME — same name, same
    /// address, every time, so a landed row and its book entry are the same
    /// address rather than two that merely look alike. Derived from the name's
    /// own hash rather than a table of literals so a new counterparty above
    /// needs nothing else.
    static func counterpartyAddress(for name: String) -> String {
        // A stable, deterministic digest of the name — `hashValue` is seeded
        // per process and would hand back a different address every launch,
        // which for an address is not a cosmetic difference: rows landed on
        // one launch would stop matching the book on the next.
        var digest: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in name.utf8 {
            digest = (digest ^ UInt64(byte)) &* 0x0000_0100_0000_01B3
        }
        return "0x" + String(repeating: "0", count: 24)
            + String(format: "%016lx", digest)
    }

    /// Names those counterparties in the address book, so the wallet's people
    /// have faces and the connections card has nodes to draw (2026-08-11).
    ///
    /// Found by probing the demo's own book: `1 named · 1/5 watched`, that one
    /// being the demo wallet itself. Every transfer carried a counterparty
    /// NAME on the row, so the feed read correctly, and nothing that reads the
    /// BOOK — a saved name, a face, `AddressConnections`' whole graph — had a
    /// single entry to draw. The rows were never the gap; the book was.
    ///
    /// `setName` MERGES by design (it fills provenance/kind without erasing a
    /// rename), so this is safe on a dev install that already names one of
    /// these addresses — and the addresses are synthetic, so a real book can't
    /// collide with them anyway.
    @MainActor
    static func seedAddressBook() {
        for party in demoCounterparties {
            _ = AddressBook.shared.setName(party.name,
                                           for: counterpartyAddress(for: party.name),
                                           kind: party.kind)
        }
        // FACES for the two counterparties who are PEOPLE (2026-08-12). Sam
        // and Mia have a face in every social room and were identicons in the
        // one room that calls them by name — the same person, twice, and only
        // one of them recognizable.
        //
        // People only, deliberately. An ENS avatar is a picture somebody set
        // on their own name, so Coinbase, Stripe and Bitrefill keep their
        // identicons (a venue is not a face), and Uniswap, Peer and the
        // household Safe are contracts — `AddressKind` already draws those
        // as machinery, and putting a face on one would say a person is
        // standing behind an address that nobody stands behind.
        WalletStore.shared.seedDemoAvatars(
            Dictionary(uniqueKeysWithValues: demoFacedParties.map {
                (counterpartyAddress(for: $0), avatarArt($0.lowercased()))
            }))
    }

    /// The counterparties who are people, and so have a face. Named once so
    /// the seed and its unwind can never disagree about who they are.
    static let demoFacedParties = ["Sam", "Mia"]

    /// Unwinds `seedAddressBook`, BY ADDRESS — never a blanket wipe, since a
    /// dev install's book holds real people under the same store.
    @MainActor
    static func forgetAddressBook() {
        for name in demoCounterparties.map(\.name) + retiredDemoCounterparties {
            AddressBook.shared.remove(counterpartyAddress(for: name))
        }
        WalletStore.shared.forgetDemoAvatars(demoFacedParties.map(counterpartyAddress(for:)))
    }

    /// What the person captured THEMSELVES — the share sheet, a drop, a paste
    /// (2026-08-11). `source: "You"` is `Thing`'s own default and the honest
    /// provenance of every own-capture; it is `chiplessSources`, so these earn
    /// no chip and no room by the 2026-08-02 ruling, and land in All where
    /// your own things belong.
    ///
    /// **These were seeded as `source: "Apple Notes"` for one day and that was
    /// wrong** — a demo-parity audit read "Apple Notes is a catalog offer with
    /// no demo seat" as a gap and furnished one, without checking whether the
    /// real app ever creates that seat. It deliberately never does:
    /// `NotesShareScreen` is an INSTRUCTION CARD, not a bridge — its own intro
    /// says "there is nothing to connect", and unlike its neighbours (Day One,
    /// Apple Journal, Bookmarks) it calls no `registerConnected`. iOS never
    /// tells a share extension which app a share came from, so a note shared
    /// out of Apple Notes lands exactly like any other own-capture, under
    /// "You" — which is what these rows now say. The catalog entry is right to
    /// exist and right to stay; the demo was claiming a connected state the
    /// screen behind it explicitly refuses to claim (§83's fake status).
    private static func ownCaptures() -> [Thing] {
        // **A note's body is not its title (2026-08-17).** These rows shipped
        // with `content` set to the title, so every one of them rendered an
        // excerpt that restated the line above it — the thinnest possible row,
        // in the one room that models what YOUR OWN saves look like.
        //
        // The fix is parity, not enrichment: `RootShell.keepAnswer` lands a
        // real capture as `Thing(kind: .note, title:, content: text, source:
        // "You")` and stamps nothing else — no tags, no image, no handle — so
        // these carry a real body and nothing more. Checked against that path
        // before writing, which is the rule this pass had to learn: whether a
        // demo room is thin is answered by the bridge, never by comparing it
        // to a richer room next door.
        //
        // They are also what `ScreenshotTopics.prose` reads for the All room's
        // map, so a body that is a duplicated title contributed a term that
        // was already the row's own name.
        let notes: [(String, String, Double)] = [
            ("Packing list",
             "Passport, chargers, the grey jacket. Swim stuff if the pool is open — check.",
             3),
            ("Wifi passwords",
             "Flat: the usual one. Studio: ask Uma, hers rotates monthly.",
             8),
            ("Gift ideas",
             "Sam — the Lisbon cookbook. Mia — proper secateurs, hers are shot.",
             14),
            ("Book recs from Sam",
             "The one about the lighthouse keeper, and anything by the Norwegian essayist.",
             21),
            ("Standup talking points",
             "Ship the export fix. Flag the Thursday review moving. Ask about the joinery quote.",
             26),
            ("Recipe — weeknight pasta",
             "Anchovy, garlic, chilli, breadcrumbs. Twenty minutes, one pan, no cream.",
             34),
            ("Car maintenance log",
             "Tyres rotated at 41,200. Next service due around 46,000 or spring.",
             48),
            // Mentions a link the Bookmarks room saved, so the thing sheet's
            // "points at" ties have one to draw (census 2026-09-05: no demo
            // link row pointed at anything; §1026 moved the saved link here).
            ("Saturday walk",
             "Start at https://en.wikipedia.org/wiki/Bauhaus_Archive before the courtyards.",
             0.4),
        ]
        return notes.enumerated().map { i, n in
            row(.note, n.0, source: "You", ref: "demo:own:\(i)",
                days: n.2, hour: 21, content: n.1)
        }
    }

    // MARK: Watches and shops — the stock and token watchlists, the drops, the stores

    /// Was `markets()` until 2026-09-06 (prd §638): the GeckoTerminal
    /// trending rows, the Open Food Facts scans and the Circle x402 sellers
    /// were seeded here and are gone with their seats. What stays is what
    /// still has a seat — Stocktwits and Tokens (Wallet now); Shopify and
    /// Deals left with theirs (prd §1049). The Stocktwits rows left for one commit and came
    /// back the same day with the seat (§638's amendment); the OpenSea drops
    /// went the other way, surviving that ruling by a day and leaving with
    /// its second amendment.
    private static func watchesAndShops() -> [Thing] {
        // Markets is deleted (prd §1529): no watched tickers or tokens. The
        // refs above stay in `refPrefixes`, so a demo poured by an older
        // build still leaves cleanly.
        []
    }

    // MARK: Wallet — the flow band, the curve, the approvals, the pools

    /// The flow band needs BOTH sides priced (`WalletFlow.minPricedShare`), a
    /// direction on every leg, and no security flag — an unpriced or one-sided
    /// window is declined by design, which is exactly what an under-seeded
    /// wallet looks like.
    /// THE THREE TRANSFERS MADE TO FOOL YOU (prd §1107) — one each, so every
    /// count on the Security tile's checkup has a row behind it. Each lands
    /// the shape `WalletIngest` lands for that attack and then goes through
    /// the SHIPPED flagger for it, so the flag is the rule's verdict, never
    /// the seed's (§368): if a rule changed and stopped matching, the row
    /// would land unflagged and the count would honestly fall to zero.
    ///
    /// - **Address poisoning**: zero USDC into Savings, an hour after Savings
    ///   paid Sam, from an address that ends like Sam's. The anchor is what
    ///   `knownGoodCounterparties` would hand the rule for Savings — an
    ///   address it SENT to, and one the book names.
    /// - **A fake token**: a swap that bought "ÚЅDС" (the measured capture:
    ///   an accented U, a Cyrillic Ѕ and С). A swap is the arm that lands it;
    ///   a received airdrop of an unheld token is dropped before any flag.
    /// - **A fake transfer**: a `Transfer` event naming Everyday as the
    ///   sender of a token it never held and nobody prices.
    /// Three ordinary trades on Uniswap (prd §1373), so a swap's receipt and
    /// its token's other trades have something real to draw: the live swap
    /// arm's shape, its explorer link the content, the router the counterparty.
    private static func trades() -> [Thing] {
        let router = "0x3fc91a3afd70395cd496c647d5a6cc9d4b2b7fad"
        let legs: [(String, Double, Int, Double, String)] = [
            ("Swapped 1,240 USDC → 0.4962 ETH on Uniswap", 0.2, 9, 1_240, "7c1e"),
            ("Swapped 0.25 ETH → 640.18 USDC on Uniswap", 6, 18, 640, "a93b"),
            ("Swapped 500 USDC → 0.2041 ETH on Uniswap", 12, 11, 500, "05d2"),
        ]
        return legs.enumerated().map { i, leg in
            let hash = "0x" + String(repeating: leg.4, count: 16)
            return row(.transaction, leg.0, source: "Wallet",
                       ref: "demo:wallet:trade:\(i)", days: leg.1, hour: leg.2,
                       content: "https://basescan.org/tx/" + hash) { t in
                t.walletAddress = demoWallet
                t.counterpartyAddress = router
                t.transferCounterparty = "Uniswap"
                t.transferUSD = leg.3
            }
        }
    }

    /// A stranger's cents, as every public address gets them (user,
    /// 2026-12-09): Transactions folds them into one grey row (`WalletDust`).
    private static func dustArrivals() -> [Thing] {
        let senders = ["0x51c0e3a9d27b84f6c1e09a3d5b78f2c4e6a1d9b3",
                       "0xc7a29e04b5d3f18a6e2c90b47d1f5a3e8c6b2d40",
                       "0x2e9b7f41a6c0d35e8b14f9a2c7d6e03b5a8f1c94"]
        let legs: [(String, Double, Int)] = [("0.01 USDC", 0.01, 6), ("0.000004 ETH", 0.01, 7), ("0.02 USDC", 0.02, 8)]
        return legs.enumerated().map { i, leg in
            row(.transaction, "Received \(leg.0)", source: "Wallet",
                ref: "demo:wallet:tiny:\(i)", days: 1, hour: leg.2,
                content: "Base · \(leg.0)") { t in
                // Your account: the watched wallets are followed, and a
                // followed wallet's moves stand in Following only (§1969).
                t.walletAddress = YourAccountDemo.address
                t.transferDirection = "received"
                t.transferAmount = leg.0
                t.transferUSD = leg.1
                t.counterpartyAddress = senders[i]
            }
        }
    }

    private static func flaggedMoves() -> [Thing] {
        let savings = demoWallets[1].address
        let sam = counterpartyAddress(for: "Sam")
        let poisoner = "0x9e41c7b20d5fa8e36b0c47d1a2f9e85c3b7d" + String(sam.suffix(4))
        let poisoning = row(.transaction, "Received 0 USDC", source: "Wallet",
                            ref: "demo:wallet:flag:poisoning", days: 7, hour: 13,
                            content: "Base · USDC") { t in
            t.walletAddress = savings
            t.transferDirection = "received"
            t.transferAmount = "0 USDC"
            t.counterpartyAddress = poisoner
            MainActor.assumeIsolated {
                WalletSafety.flagPoisoning(t, knownGood: [sam])
            }
        }
        let spoof = "ÚЅDС"
        let swap = row(.transaction, "Swapped 0.05 ETH → 160 \(spoof)", source: "Wallet",
                       ref: "demo:wallet:flag:symbol", days: 15, hour: 20,
                       content: "Base · Swap") { t in
            t.walletAddress = demoWallet
            // An unknown router: no name, so no " on …" clause, as the live
            // swap arm leaves it.
            t.counterpartyAddress = "0xa71c3e9b52d84f06c1e7a39b2d5f804e6c3a1b97"
            MainActor.assumeIsolated {
                WalletSafety.flagSpoofedSymbol(t, symbols: ["ETH", spoof])
            }
        }
        let fake = row(.transaction, "Sent 25,000 BASEDROP", source: "Wallet",
                       ref: "demo:wallet:flag:spam", days: 10, hour: 4,
                       content: "Base · BASEDROP") { t in
            t.walletAddress = demoWallet
            t.transferDirection = "sent"
            t.transferAmount = "25,000 BASEDROP"
            t.counterpartyAddress = "0x3f8a2c91e07b4d56a1c9e2f7b48d03a6c5e19f72"
            MainActor.assumeIsolated {
                // Held: the two Base tokens the demo's own books hold (WETH
                // and USDC, `WalletDemoState`); the price read ran and named
                // nothing for this one, and the token's own contract sent
                // the transaction.
                WalletSafety.flagFakeTransfer(
                    t, contract: "0x6d2e1b9a4c7f30e85a1d9c42b7e6f03a18c5d9e4",
                    category: "erc20",
                    held: ["0x4200000000000000000000000000000000000006",
                           "0x833589fcd6edb6e08f4c7c32d4f71b54bda02913"],
                    pricedUSD: nil, priceWasRead: true, sentByWallet: false)
                // Both directions, as ingest does: this symbol is plain.
                WalletSafety.flagSpoofedSymbol(t, symbols: ["BASEDROP"])
            }
        }
        return [poisoning, swap, fake]
    }

    /// zk.money's and Tacit's moves (prd §1273, §1281), so the demo shows what
    /// the Wallet names in a private pool: neither is a seat, both are a
    /// watched wallet's own Ethereum transfers that live ingest retitles, so
    /// these carry exactly what `WalletIngest` stamps on such a leg — the
    /// title from `Tacit.title` and the zk.money venue grammar, the name in
    /// `transferCounterparty`, the dated note in `enrichedText`, and a
    /// counterparty only where it is a contract the app knows by address
    /// (zk.money's v6 portal pays withdrawals; a deposit goes to a
    /// single-use address no one would recognise, so it carries none).
    private static func privateMoves() -> [Thing] {
        let wallet = demoWallets[0].address
        let zkPortal = "0xdf410ad448a0f7165181fbdb32f8896f4a0d9449"
        let moves: [(title: String, received: Bool, amount: String, name: String,
                     counterparty: String?, usd: Double, days: Double, hour: Int)] = [
            (Tacit.title(.withdrew, amount: "0.15", asset: "ETH"), true, "0.15 ETH",
             Tacit.name, Tacit.evmPool, 477, 1, 11),
            ("Withdrew 120 DAI from \(ZkMoney.name)", true, "120 DAI",
             ZkMoney.name, zkPortal, 120, 2, 16),
            (Tacit.title(.deposited, amount: "0.40", asset: "ETH"), false, "0.40 ETH",
             Tacit.name, Tacit.evmPool, 1_272, 8, 20),
            ("Deposited 500 DAI into \(ZkMoney.name)", false, "500 DAI",
             ZkMoney.name, nil, 500, 10, 19),
        ]
        return moves.enumerated().map { i, m in
            row(.transaction, m.title, source: "Wallet", ref: "demo:wallet:private:\(i)",
                days: m.days, hour: m.hour, content: "Ethereum · \(m.name)") { t in
                t.walletAddress = wallet
                t.transferDirection = m.received ? "received" : "sent"
                t.transferAmount = m.amount
                t.transferCounterparty = m.name
                t.counterpartyAddress = m.counterparty
                t.transferUSD = m.usd
                t.enrichedText = m.name == Tacit.name ? Tacit.note : ZkMoney.note(portal: nil)
                // Money into a private pool is not money spent: live, the
                // deposit address is recognised as zk.money's and Spending
                // skips it as machinery; here, with no address, the read's
                // own word for the call keeps it out (`Spending` counts only
                // plain sends).
                if !m.received, m.counterparty == nil { SpendingSource.stampOperation(t, "deposit") }
            }
        }
    }

    private static func walletRoom() -> [Thing] {
        var out: [Thing] = []
        let moves: [(Bool, String, String, Double, Double)] = [
            (true,  "0.42 ETH",   "Coinbase",  1_336, 2),
            (false, "1,200 USDC", "Uniswap",   1_200, 3),
            (true,  "2,400 USDC", "Peer",      2_400, 5),
            (false, "0.15 ETH",   "Sam",         477, 7),
            (true,  "0.30 ETH",   "Coinbase",    954, 11),
            (false, "600 USDC",   "Bitrefill",   600, 13),
            (true,  "850 USDC",   "Stripe",      850, 16),
            (false, "0.08 ETH",   "Uniswap",     254, 19),
            (true,  "0.25 ETH",   "Mia",         795, 22),
            (false, "300 USDC",   "Household Safe", 300, 25),
            (true,  "1,000 USDC", "Peer",      1_000, 27),
            (false, "0.05 ETH",   "Sam",         159, 29),
            // Spending's examples (the Wallet Home): an exchange deposit
            // this month, and early-September sends so "than this point in
            // September" compares against something.
            (false, "500 USDC",   "Coinbase",    500, 4),
            (false, "250 USDC",   "Bitrefill",   250, 34),
            (false, "0.10 ETH",   "Mia",         318, 36),
        ]
        out += moves.enumerated().map { i, m in
            let verb = m.0 ? "Received" : "Sent"
            return row(.transaction, "\(verb) \(m.1) \(m.0 ? "from" : "to") \(m.2)",
                       source: "Wallet", ref: "demo:wallet:tx:\(i)", days: m.4, hour: 9 + (i % 12),
                       content: "Base · \(m.2)") { t in
                // Spread across the watched wallets (2026-08-11) — see
                // `walletFor(move:)`. Every row keyed to one wallet made the
                // face shelf's other two faces open empty rooms.
                t.walletAddress = walletFor(move: i)
                t.transferDirection = m.0 ? "received" : "sent"
                t.transferAmount = m.1
                t.transferCounterparty = m.2
                // Keyed on the NAME, not the row index (2026-08-11). Indexed
                // addresses gave one counterparty a different address per
                // transfer, so "Sam" was two strangers to anything reading
                // addresses rather than the title — the address book couldn't
                // name them, and `AddressConnections` drew each as its own
                // node. One name, one address: the rows and the book below
                // now agree by construction.
                t.counterpartyAddress = counterpartyAddress(for: m.2)
                t.transferUSD = m.3
                // The gas a send paid (prd §1476), a few cents on Base as
                // Zerion prices it, so Spending's Fees row draws in the demo.
                if !m.0 { SpendingSource.stampFee(t, 0.004 + Double(i % 5) * 0.003, network: "Base") }
            }
        }
        // A send to an address nobody named: Spending's place is the short
        // address, as the row's own line draws it.
        let stranger = "0x2f60c8e1d4b7a39051e6f2c7d80b14a5e93fa91c"
        out.append(row(.transaction, "Sent 150 USDC to \(WalletStore.shortAddress(stranger))",
                       source: "Wallet", ref: "demo:wallet:tx:stranger", days: 6, hour: 18,
                       content: "Base · \(WalletStore.shortAddress(stranger))") { t in
            t.walletAddress = walletFor(move: 0)
            t.transferDirection = "sent"
            t.transferAmount = "150 USDC"
            t.counterpartyAddress = stranger
            t.transferUSD = 150
            SpendingSource.stampFee(t, 0.011, network: "Base")
        })
        // Two round-up buys this month (prd §1523): the change reached $5
        // and bought ETH on Base through a Relay deposit address, so
        // Spending's Round-ups door draws, beside the $2.60 still waiting
        // (`YourAccountDemo`), and neither counts as spending.
        for (i, days) in [3.0, 14.0].enumerated() {
            let deposit = "0x7e1a\(i)c0de5e7d0f4a9b2c6e8d1f3a5b7c9e0d2f\(i)"
            out.append(row(.transaction, "Sent 5 USDC to Relay",
                           source: "Wallet", ref: "demo:wallet:roundup:\(i)", days: days, hour: 12,
                           content: "Base · Relay · round-up \(i)") { t in
                t.walletAddress = walletFor(move: 0)
                t.transferDirection = "sent"
                t.transferAmount = "5 USDC"
                t.transferCounterparty = "Relay"
                t.counterpartyAddress = deposit
                t.transferUSD = 5
                SpendingSource.stampFee(t, 0.004, network: "Base")
                SpendingSource.stampRoundUp(t, symbol: "ETH", network: "Base")
            })
        }
        // A move between two of the person's own wallets (prd §1078): both
        // legs land, as they do live, and Home draws them as one row.
        let everyday = demoWallets[0], savings = demoWallets[1]
        for (index, sent) in [true, false].enumerated() {
            let here = sent ? everyday : savings
            let there = sent ? savings : everyday
            out.append(row(.transaction, sent ? "Sent 0.5 ETH to \(there.label)" : "Received 0.5 ETH from \(there.label)",
                           source: "Wallet", ref: "demo:wallet:own:\(index)", days: 1, hour: 15,
                           content: "Base · \(there.label)") { t in
                t.walletAddress = here.address
                t.transferDirection = sent ? "sent" : "received"
                t.transferAmount = "0.5 ETH"
                t.transferCounterparty = there.label
                t.counterpartyAddress = there.address.lowercased()
                t.transferUSD = 1_590
            })
        }
        out += privateMoves()
        out += flaggedMoves()
        out += dustArrivals()
        out += trades()
        // An approval, so the wallet room's exposure card has something real.
        // `.transaction` and a REAL `wallet:approval:` ref (2026-08-12).
        // `WalletApprovals` lands an approval as a `.transaction`, and the
        // demo landed `.approval` — a kind whose sheet is the agent's CONSENT
        // surface, Approve and Deny, for a row that in the app is a read-only
        // record of something that already happened onchain.
        //
        // The ref mattered as much: `WalletPrepare.applies` gates the whole
        // prepare card on `hasPrefix("wallet:approval:")` PLUS a wallet and a
        // counterparty address, so on `demo:wallet:approval:0` the card — the
        // live allowance read, the revoke calldata, the fee quote — could
        // never draw. The seventh instance of a gate keyed on a ref shape
        // that a `demo:` row cannot satisfy.
        out.append(row(.transaction, "Uniswap can spend your USDC", source: "Wallet",
                       ref: "wallet:approval:demo:0", days: 6, hour: 14,
                       content: "https://revoke.cash/address/\(demoWallet)") { t in
            t.walletAddress = demoWallet
            t.counterpartyAddress = counterpartyAddress(for: "Uniswap")
            t.grantedAt = at(6, 14)
        })
        // A MINT AND A BURN, so the two void marks have something to draw
        // (2026-08-28, prd §516). `WalletActionMark` gives each its own glyph
        // off the `"minted"`/`"burned"` shape the void arm stamps, and until
        // this pair existed the demo carried only sent and received — so two
        // of the five marks the history screen can draw were unreachable on
        // any corpus this project can show itself. No counterparty and no
        // amount, exactly as `WalletVerbs.voidVerb`'s own arm lands them: the
        // other side is the void, which is not an address you can meet again.
        for (i, m) in [(true, "Minted Quillmark Genesis #12", 4.0),
                       (false, "Burned 0.7500 PEPE", 9.0)].enumerated() {
            out.append(row(.transaction, m.1, source: "Wallet",
                           ref: "demo:wallet:void:\(i)", days: m.2, hour: 11 + i,
                           content: "Base · mint") { t in
                t.walletAddress = walletFor(move: i)
                t.transferDirection = m.0 ? "minted" : "burned"
            })
        }
        // THE WALLET'S RECONCILING DEADLINES (2026-08-17). Four bridges land a
        // `dueAt` row under `source: "Wallet"` — ENS name expiry, the Bitcoin
        // halving, a staked-HYPE unlock and Aerodrome's weekly vote — and the
        // demo had NONE of them, so the wallet's entire forward-looking half
        // was missing: nothing in the runway, nothing in the "Needs you" tile,
        // nothing for `NotifySweep.deadlineNear` to find. The room read as a
        // pure ledger of things that already happened, which is half of what
        // the app's wallet actually is.
        //
        // REAL REF SHAPES, not `demo:` — each of these bridges reconciles its
        // own row by ref on every pass, and the eighth instance of a gate keyed
        // on a ref shape a `demo:` row cannot satisfy is not one worth adding.
        // Dates sit at the spacing each deadline really has: a vote closes
        // this week, an unlock in a month, a name in a season, a halving years
        // out — which is also what gives the runway a real span to draw.
        let deadlines: [(title: String, ref: String, due: Double, tag: String)] = [
            ("Aerodrome vote closes", "aerodrome:vote:\(demoWallet):4821", -3, "Onchain"),
            ("Staked HYPE unlocks", "hyperliquid:unlock:\(demoWallet):0xvalidator", -29, "Onchain"),
            ("quillmark.eth expires", "wallet:ensexpiry:quillmark.eth", -96, "Onchain"),
        ]
        out += deadlines.map { d in
            row(.transaction, d.title, source: "Wallet", ref: d.ref,
                days: 4, hour: 11, tags: [d.tag]) { t in
                t.walletAddress = demoWallet
                t.dueAt = at(d.due, 11)
            }
        }
        // Bitcoin is the ONLY wallet path that stamps a fiat figure on a
        // transfer (`priceValue`/`priceCurrency`, from the sats and the spot
        // price), so without a BTC row the demo could not draw a money receipt
        // carrying a second reading in dollars — §363's anatomy at its fullest.
        // `transferVenue` carries the BLOCK, which is Bitcoin's own named
        // moment and renders through `ThingStage` with no new UI.
        out.append(row(.transaction, "Received 0.0250 BTC", source: "Wallet",
                       ref: "bitcoin:settled:\(demoWallet):demo0", days: 11, hour: 15,
                       content: "https://mempool.space/tx/demo0", tags: ["Onchain"]) { t in
            t.walletAddress = demoWallet
            t.transferDirection = "received"
            t.transferAmount = "0.0250 BTC"
            t.transferVenue = "Block 959,701"
            t.priceValue = 2_640.0
            t.priceCurrency = "USD"
        })
        // Privacy Pools rides the watched wallet; its rail reads the state TAG
        // `PrivacyPoolsBridge.retag` maintains, never the title's words.
        // TWO assets on purpose (prd §397): the room states what is in the
        // pools per asset and must NEVER sum across them, and a single-asset
        // demo cannot show the difference between a card that respects that
        // and one that adds 0.86 to 400. The reclaimed pair below is the
        // other deliberate shape — see `poolExits`.
        // `amount` is ONE string, spent twice — the title says it and
        // `transferAmount` stamps it (2026-08-26). They have to be the same
        // characters, not merely the same number: `BandRow`'s money column
        // lifts the figure out of the sentence by SUBSTRING, so a seed whose
        // title reads "0.1500 ETH" and whose stamp reads "0.15 ETH" prints the
        // amount twice in the demo while the real bridge, which builds both
        // from one `WalletIngest.format`, prints it once.
        let pools: [(label: String, amount: String, state: String,
                     days: Double, symbol: String, value: Double)] = [
            ("demo0", "0.0700 ETH", "Pending",     2,  "ETH",  0.07),
            ("demo1", "0.1200 ETH", "Pending",     9,  "ETH",  0.12),
            ("demo2", "250 USDC", "Cleared",     13, "USDC", 250),
            ("demo3", "0.2500 ETH", "Cleared",     17, "ETH",  0.25),
            ("demo4", "0.0400 ETH", "Cleared",     24, "ETH",  0.04),
            ("demo5", "0.3000 ETH", "Needs proof", 31, "ETH",  0.30),
            // Reclaimed: still TAGGED `Declined`, deliberately. Its ragequit
            // row below is what turns it `Reclaimed` on the card, so the demo
            // exercises the §397 join — evidence beating a stale tag — rather
            // than pre-baking the answer into the tag and proving nothing.
            ("demo6", "0.1500 ETH", "Declined",    38, "ETH",  0.15),
            ("demo7", "0.0900 ETH", "Cleared",     45, "ETH",  0.09),
        ]
        out += pools.map { p in
            // The ref must carry `PrivacyPoolsRoom.depositPrefix` — the room
            // head's `row(ref:tags:)` matches on that exact prefix, and a
            // `"demo:"`-prefixed ref (the family every other seed uses) falls
            // through as unrecognised, silently zeroing this card. Found
            // building the room-head coverage check (2026-08-10): all six
            // seeded deposits were landing and going straight to `nil`.
            row(.transaction, "Put \(p.amount) into Privacy Pools", source: "Privacy Pools",
                ref: PrivacyPoolsRoom.depositPrefix + p.label,
                days: p.days, hour: 20, content: "Ethereum · Privacy Pools",
                tags: ["Shielded", p.state]) { t in
                t.walletAddress = demoWallet
                // The amount as DATA (prd §369) — the receipt states a figure
                // only from a stamped field, never by parsing the title, so
                // without this the demo's deposits lead with their title and
                // the sheet's headline number never draws.
                t.transferAmount = p.amount
                // The side, so the room draws its ledger column (2026-08-26) —
                // the same stamp `PrivacyPoolsBridge` makes. Money into the
                // pool is money out of the wallet.
                t.transferDirection = "sent"
                // …and the structured pair the ROOM reads (prd §397). Without
                // it every demo deposit is `unpriced`, the holdings line never
                // draws, and the cover line has no asset to join against —
                // three readings silently absent from the demo while the card
                // still looks complete.
                t.priceValue = p.value
                t.priceCurrency = p.symbol
                t.enrichedText = "The \(p.symbol) pool holds about "
                    + "\(p.symbol == "USDC" ? "700" : "3,900") accepted deposits."
            }
        }
        // The exit that closes the loop. Same label as `demo6`, which is what
        // joins them — `PrivacyPoolsRoom.reclaimedLabels` keys on exactly this.
        out.append(row(.transaction, "Reclaimed 0.1500 ETH from Privacy Pools",
                       source: "Privacy Pools",
                       ref: PrivacyPoolsRoom.reclaimedPrefix + "demo6",
                       days: 35, hour: 20, content: "Ethereum · Privacy Pools") { t in
            t.walletAddress = demoWallet
            t.transferAmount = "0.1500 ETH"
            t.transferDirection = "received"
            t.priceValue = 0.15
            t.priceCurrency = "ETH"
        })
        // ONE DEPOSIT WITH NO STATE TAG (2026-08-26, prd §486) — a pre-§311
        // deposit, the shape every real long-lived depositor has and the demo
        // had none of. It is what makes the split bar fall short of the full
        // width and what puts the "Unknown" row in the legend, so the reading
        // that closed §486's complaint — the gap in the bar being labelled
        // rather than explained in a footnote — is exercised on the corpus the
        // demo actually shows. Without it the demo's bar is always full and
        // that row can only be seen by someone who happens to have an old
        // deposit of their own.
        //
        // It carries no `priceValue` either, which is the same honesty one
        // reading over: it lands in `unpriced` and the money line's caption
        // says so, rather than the demo quietly presenting a partial figure as
        // a total.
        out.append(row(.transaction, "Put 0.0500 ETH into Privacy Pools",
                       source: "Privacy Pools",
                       ref: PrivacyPoolsRoom.depositPrefix + "demo8",
                       days: 52, hour: 20, content: "Ethereum · Privacy Pools",
                       tags: ["Shielded"]) { t in
            t.walletAddress = demoWallet
            t.transferAmount = "0.0500 ETH"
            t.transferDirection = "sent"
        })
        // Peer ranks on the funding RAIL, stamped on `authorHandle`.
        let fills: [(String, String, Double)] = [
            ("Bought 250 USDC with Venmo on Peer", "Venmo", 3),
            ("Bought 100 USDC with Cash App on Peer", "Cash App", 8),
            ("Bought 500 USDC with Venmo on Peer", "Venmo", 15),
            ("Bought 75 USDC with Revolut on Peer", "Revolut", 26),
            ("Bought 300 USDC with Cash App on Peer", "Cash App", 38),
        ]
        out += fills.enumerated().map { i, f in
            // Plain descriptive content, matching every sibling `.transaction`
            // row in this room (`moves`/`pools` above both use "Base · …") —
            // not a fabricated basescan.org tx link (P4, 2026-08-07): a real
            // host with a fake hash reads as "transaction not found" on a
            // trusted explorer, which is a sharper dead door than most.
            // Ref must carry the real bare `"peer:"` prefix (never
            // `"peer:sell:"`/`"peer:expired:"`, which mean something else),
            // or it reads as one of those — the same `"demo:"`-prefix miss
            // as the Privacy Pools fix above.
            row(.transaction, f.0, source: "Peer", ref: "peer:demo\(i)", days: f.2, hour: 12,
                content: "Base · \(f.1)") { t in
                t.authorHandle = f.1
                t.walletAddress = demoWallet
            }
        }
        // Railgun's moves carry `priceValue`/`priceCurrency` as DATA and the
        // bridge's own `"railgun:shield:"`/`"railgun:unshield:"` ref prefix,
        // as a real move lands.
        // `amount` is ONE string spent twice — see the Privacy Pools seed
        // above for why the title and the stamp have to be the same
        // characters rather than the same number.
        let railgunMoves: [(amount: String, verb: String, symbol: String,
                            value: Double, days: Double)] = [
            ("0.4000 ETH", "shield", "ETH", 0.4000, 6),
            ("500 DAI", "shield", "DAI", 500, 14),
            ("0.1500 ETH", "unshield", "ETH", 0.1500, 23),
        ]
        out += railgunMoves.enumerated().map { i, r in
            let title = r.verb == "shield"
                ? "Shielded \(r.amount) into Railgun"
                : "Received \(r.amount) from Railgun"
            return row(.transaction, title, source: "Railgun",
                ref: "railgun:\(r.verb):demo\(i)",
                days: r.days, hour: 21, content: "Ethereum · zk-SNARK") { t in
                t.walletAddress = demoWallet
                t.transferDirection = r.verb == "shield" ? "sent" : "received"
                // The amount as the ROW reads it (2026-08-26). The bridge has
                // stamped this since it shipped; the demo never did, so every
                // seeded Railgun move kept its figure inside its sentence and
                // the room's new ledger column drew on no row at all.
                t.transferAmount = r.amount
                t.priceValue = r.value
                t.priceCurrency = r.symbol
                if r.verb == "unshield" {
                    t.enrichedText = "Railgun can't tell you who sent this — inside the pool the sender is private by design."
                }
            }
        }
        // Safe gained its own source (2026-08-11, riding a Safe multisig's
        // pending-signature queue) — was "Wallet" before that, like Aave/
        // Morpho still are. Title shape and ref match `SafeBridge.swift`'s
        // real "N of M signatures collected on … — waiting on others / —
        // your signature is needed", `"wallet:safe:<chainSeg>:<txHash>"`.
        //
        // Four rows, not two, since 2026-08-17 — the demo has to be able to
        // SHOW the three states the head distinguishes, or the states ship
        // unseen (the standing demo-parity rule, and `verify.sh`'s room-head
        // check reads this corpus). Titles and tags match `SafeBridge.rowFace`
        // exactly, including the fully-signed face, which is a different
        // sentence and a different tag rather than "3 of 3".
        let safeTxs: [(title: String, tags: [String], days: Double)] = [
            ("2 of 3 signatures collected on a transfer of 1,500 USDC to payroll.eth — your signature is needed",
             ["Your turn"], 5),
            ("Fully signed — a transfer of 900 USDC to vendor.eth is ready to execute",
             ["Ready to execute"], 4),
            ("1 of 3 signatures collected on an approval for Uniswap to spend 2,000 USDC — waiting on others",
             [], 9),
            // The rival: same Safe, same nonce as the row above it. Only one of
            // the two can ever execute, which is the fact §238 could state in
            // the sheet and the head could not until the nonce was tracked.
            ("1 of 3 signatures collected on an approval for Uniswap to spend 0 USDC — waiting on others",
             [], 6),
        ]
        out += safeTxs.enumerated().map { i, s in
            // The queue in the Safe app, as a real row links (prd §1334), so
            // the sheet's Safe tile is there in the demo too.
            row(.transaction, s.title, source: "Safe", ref: "wallet:safe:eth:demo\(i)",
                days: s.days, hour: 15,
                content: "https://app.safe.global/transactions/queue?safe=eth:\(demoWallet)") { t in
                t.walletAddress = demoWallet
                t.tags = s.tags
            }
        }
        return out
    }

    /// Apple Wallet's board ranks merchants by share of settled spend — the one
    /// source in the app that sees a merchant NAME, which is why the room leads
    /// with WHO rather than when.
    private static func appleWallet() -> [Thing] {
        let spends: [(String, Double, Double)] = [
            ("Whole Foods", 84.20, 1), ("Whole Foods", 61.05, 8), ("Whole Foods", 73.40, 15),
            ("Apple", 12.99, 2), ("Apple", 12.99, 32),
            ("Uber", 24.30, 3), ("Uber", 18.75, 11), ("Uber", 31.10, 20),
            ("Blue Bottle", 6.50, 4), ("Blue Bottle", 6.50, 9), ("Blue Bottle", 7.25, 18),
            ("Delta", 412.00, 26),
            // The Subscriptions tile's charges (prd §1105): three a month
            // each, so `AppleWalletRoom.recurringSeries` believes the
            // cadence, and Notion's last one up two dollars inside the
            // price-rise window. The renewals fall across the next five weeks.
            ("Claude", 20.00, 6), ("Claude", 20.00, 36), ("Claude", 20.00, 66),
            ("Notion", 12.00, 10), ("Notion", 10.00, 40), ("Notion", 10.00, 70),
            ("Linear", 10.00, 16), ("Linear", 10.00, 46), ("Linear", 10.00, 76),
            ("iCloud+", 2.99, 3), ("iCloud+", 2.99, 33), ("iCloud+", 2.99, 63),
            // Two charges a month apart (prd §1161): not yet a subscription,
            // so Track a subscription offers it, as it offers Apple above.
            ("Spotify", 11.99, 12), ("Spotify", 11.99, 42),
        ]
        // Notion's rise as `AppleWalletBridge.landChanges` lands it, through
        // the shipped shaper's title and ref.
        let rise = AppleWalletRoom.Creep(merchant: "Notion", was: 10, now: 12,
                                         currency: "USD", at: at(10, 13))
        let riseRow = row(.note, AppleWalletRoom.creepLine(rise), source: "Apple Wallet",
                          // `demo:` first, so leaving the demo clears it and
                          // never a real price rise (the shaper's ref after it).
                          ref: "demo:" + AppleWalletRoom.creepRef(rise), days: 10, hour: 13,
                          tags: ["Price rise"]) { t in
            t.transferCounterparty = rise.merchant
            t.priceValue = rise.now
            t.priceCurrency = rise.currency
        }
        return [riseRow] + spends.enumerated().map { i, s in
            row(.transaction, "\(s.0) · $\(String(format: "%.2f", s.1))",
                source: "Apple Wallet", ref: "demo:applewallet:\(i)", days: s.2, hour: 12 + (i % 8),
                content: "Apple Card") { t in
                t.priceValue = s.1
                t.priceCurrency = "USD"
                t.transferCounterparty = s.0
                // The way and the amount, as `AppleWalletBridge` lands a
                // spend (prd §2039): Activity draws it in the move row's
                // two lines, never the feed row's one.
                t.transferDirection = "sent"
                t.transferAmount = AppleWalletRoom.money(s.1, "USD")
                // The account as DATA (prd §369) — the receipt's "on Apple
                // Card, ending 4821" line reads `authorHandle`, and taking it
                // back out of the joined `enrichedText` blob below would mean
                // guessing which component is which.
                t.authorHandle = "Apple Card, ending 4821"
                // The receipt's state stamps — and its TEAR, which is flat
                // while an amount can still change. Without a pending and a
                // refunded row in the demo, two of the three states this seat
                // can be in never draw anywhere (the §369 parity rule: a demo
                // that furnishes only the happy path proves only the happy
                // path). The newest row is the pending one, so it is the one
                // an opened demo lands on.
                if i == 0 { t.tags = ["Card", "Pending"] }
                else if i == 1 { t.tags = ["Card", "Refund"] }
                else { t.tags = ["Card"] }
                t.enrichedText = "\(s.0.uppercased()) #\(4000 + i)"
            }
        }
    }

    /// The onchain cards. The spends are spread across at least two
    /// calendar months on purpose, though the reason is now HISTORY rather
    /// than a live requirement: these rows were shaped for
    /// `FeedInsight.cardMonths`, a spend-by-month leaderboard that was deleted
    /// with the rest of the ranked boards ("we were trying to add
    /// visualization data just for the sake of it").
    ///
    /// **The spread is a live requirement again, for every card (prd §868).**
    /// Gnosis Pay's own head superseded that board (the seat itself went in
    /// prd §1318); MetaMask Card joined it in §858 and ether.fi Cash in §868,
    /// so every one of these seats now leads with `CardSpendRoom`'s head —
    /// whose history strip draws nothing below TWO calendar months,
    /// deliberately, because a one-column history is not a history. A demo
    /// whose spends all landed in one month would show heads with the strip
    /// silently missing, which reads as an unbuilt feature rather than as a
    /// young room.
    ///
    /// It also still reads better: a card feed that all lands in one month
    /// reads as a burst rather than a habit, which is the wrong impression of
    /// what these seats are for.
    ///
    /// **MetaMask Card's rows name NO MERCHANT, and that is the seat's own
    /// ceiling shown rather than papered over (prd §857).** Its siblings once
    /// titled their rows "Supermarket · €42.80", which the real bridges
    /// cannot land either — the merchant is not on the chain for any of the
    /// cards. Leaving that inherited liberty in place for a seat whose whole
    /// documented boundary is "amounts and timing only" would make the demo
    /// advertise a statement the app cannot produce, which is §83 arriving
    /// through the one surface anyone can see without an account. So these
    /// read exactly as the shipped bridge writes them: "Spent $12.40 with
    /// MetaMask Card".
    private static func cards() -> [Thing] {
        var out: [Thing] = []
        // Dollars, not euros, because the card's lists are dollar stablecoins
        // (USDC, USDT, mUSD, aUSDC, amUSD) plus EURe and GBPe — and `content`
        // names the chain and the token the way the real row's explorer link
        // implies, so the demo says WHICH stablecoin paid, on WHICH chain.
        //
        // BOTH chains appear, because the seat reads both and a demo showing
        // one would leave the other looking unbuilt — the §368 lesson about
        // demo rows that skip a real branch.
        let metamask: [(Double, Double, String)] = [
            (12.40, 1, "Linea · USDC"), (7.85, 6, "Base · USDC"),
            (104.00, 17, "Linea · mUSD"), (23.15, 33, "Base · USDC"),
            (9.60, 47, "Linea · USDC"), (58.30, 64, "Linea · USDC"),
        ]
        out += metamask.enumerated().map { i, m in
            row(.transaction,
                "Spent $\(String(format: "%.2f", m.0)) with MetaMask Card",
                // A STRING LITERAL, not `MetaMaskCardBridge.source`, and the
                // reason is a check rather than a style: `demo-parity-audit.py`
                // keys every row on a literal `source:` and cannot resolve a
                // constant, so a row written through one is not audited — it
                // passes by being invisible. That exact miss is recorded in
                // that script's own comments (a row written `source: f.source`,
                // 2026-08-17).
                source: "MetaMask Card",
                ref: "metamaskcard:spend:demo\(i)", days: m.1, hour: 11,
                content: m.2) { t in
                t.priceValue = m.0
                t.priceCurrency = "USD"
                t.transferAmount = "\(String(format: "%.2f", m.0)) "
                    + (m.2.split(separator: "·").last.map { $0.trimmingCharacters(in: .whitespaces) } ?? "USDC")
                t.transferDirection = "sent"
                t.walletAddress = demoWallet
            }
        }
        // Plasma One, as the shipped bridge writes it (prd §1311): ONE ROW A
        // DAY, titled as a settlement and never as a purchase, USDT0 in
        // dollars, the day's parts kept as rowless facts so the demo row is
        // the real row's shape down to what a grown day holds.
        let plasmaOne: [(Double, Double, Int)] = [
            (246.31, 0, 2), (58.22, 1, 1), (412.90, 3, 2), (19.00, 5, 1),
            (133.75, 9, 1), (71.40, 15, 2), (26.11, 22, 1), (305.60, 38, 1),
        ]
        out += plasmaOne.enumerated().map { i, d in
            row(.transaction,
                "Settled $\(String(format: "%.2f", d.0)) of card spending",
                source: "Plasma One",
                ref: "plasmaone:day:demo\(i)", days: d.1, hour: 12,
                content: "https://plasmascan.to/tx/0xdemo\(i)") { t in
                t.priceValue = d.0
                t.priceCurrency = "USD"
                t.transferAmount = "\(String(format: "%.2f", d.0)) USDT0"
                t.transferDirection = "sent"
                t.walletAddress = demoWallet
                let at = Int(t.capturedAt.timeIntervalSince1970)
                let share = (d.0 / Double(d.2) * 100).rounded() / 100
                t.facts = (0..<d.2).map { p in
                    let amount = p == d.2 - 1 ? ((d.0 - share * Double(d.2 - 1)) * 100).rounded() / 100 : share
                    return ThingFact("Settlement", "0xdemo\(i):\(p)|\(amount)|\(at)", .settlement).encoded
                }
            }
        }
        // ether.fi Cash, read exactly as the shipped bridge writes it — the
        // same correction MetaMask Card's rows above carry, applied to the
        // seat that still had the inherited liberty (prd §868). The merchant
        // is not on the chain for any of the three cards, so a demo row
        // titled "Coffee · $4.20" advertised a statement this app cannot
        // produce, in the one surface anyone can see without an account.
        //
        // **The ref is the REAL namespace now, and that was load-bearing
        // twice.** `demo:etherfi:<n>` matched neither
        // `PurchaseStage.purchaseRefs` — so every seeded row fell past the
        // money receipt and kept the generic sheet, §368's miss left standing
        // for this one seat — nor `EtherFiCash.spendRefPrefix`, which is how
        // `EtherFiCashRoomSource` tells a card spend from the unstake and risk
        // rows sharing this room, so the demo would have shown no head at all.
        //
        // One row is on CREDIT: this seat is the only card that can borrow to
        // pay, the bridge says which in the title, and a demo of five debits
        // would leave the feature's own sentence undrawn.
        // The oldest row is 62 days back, PAST the 60-day bar
        // `CardSpendRoom.knowsPriorWindow` sets — as its two siblings' oldest
        // rows already were (MetaMask Card's is 64). It stopped at 52 while nothing read
        // these dates, so the newest seat's head would have been the only one
        // of the three saying "not watching long enough to compare", from an
        // accident rather than a decision. Two rows sit in the prior window so
        // the comparison is a proportion and not a leap from almost nothing.
        let etherfi: [(Double, Double, Bool)] = [
            (4.20, 2, false), (88.10, 12, true), (39.60, 27, false),
            (54.00, 38, false), (22.50, 47, false), (17.00, 62, false),
        ]
        out += etherfi.enumerated().map { i, e in
            let money = "$\(String(format: "%.2f", e.0))"
            return row(.transaction,
                       e.2 ? "Spent \(money) with ether.fi Cash — on credit"
                           : "Spent \(money) with ether.fi Cash",
                       // A STRING LITERAL for `demo-parity-audit.py`'s sake,
                       // exactly as MetaMask Card's rows above explain.
                       source: "ether.fi",
                       ref: "etherficash:spend:demo\(i)", days: e.1, hour: 16,
                       content: "USD · Optimism") { t in
                t.priceValue = e.0
                t.priceCurrency = "USD"
                t.transferAmount = money
                t.transferDirection = "sent"
                t.walletAddress = demoWallet
            }
        }
        // REAL ref shapes, and the fields the receipt reads (2026-08-12, prd
        // §368). Both seats used `demo:<seat>:<n>`, which matches none of
        // `PurchaseStage.purchaseRefs` — so every one of these rows fell
        // straight past the receipt and kept the generic sheet, and the whole
        // category would have looked unbuilt in the one place anyone can see
        // it without an account. Same failure as the Peer / Privacy Pools room
        // heads, which dropped every seeded row for exactly this reason.
        //
        // Netflix appears FOUR times on purpose: the recurrence sentence
        // ("You've paid Netflix.com 4 times · $12.99 every time since…") needs
        // more than one charge to the same merchant, and an unchanged amount
        // is the branch that says the most.
        let card: [(String, Double, Double, Bool)] = [
            ("Netflix.com", 12.99, 4, true), ("Spotify", 10.99, 14, true),
            ("Figma", 15.00, 24, false), ("Netflix.com", 12.99, 35, true),
            ("Netflix.com", 12.99, 66, true), ("Netflix.com", 12.99, 96, true),
        ]
        out += card.enumerated().map { i, c in
            row(.transaction, "\(c.0) · $\(String(format: "%.2f", c.1))",
                source: "Privacy.com", ref: "privacy:txn:demo\(i)",
                days: c.2, hour: 8, content: "https://privacy.com/account",
                // `Settled` vs `Pending` is the §317 distinction this pass gave
                // Privacy — the newest charge is deliberately unsettled, since
                // an authorization that can still change is the state the badge
                // exists to say and the state a demo would otherwise never show.
                tags: ["Card", c.3 ? "Settled" : "Pending"]) { t in
                t.priceValue = c.1
                t.priceCurrency = "USD"
                t.transferCounterparty = c.0
            }
        }
        // An ORDER and a REFILL, which are two different receipts: one names
        // the merchant, the other names the rail the money came in on. Both
        // ride `transferCounterparty` — one field, one meaning ("the other
        // side of the money"), with the verb telling them apart.
        let orders: [(String, Double, String, Double)] = [
            ("Amazon.com", 25, "EUR", 6), ("Uber", 50, "USD", 20),
        ]
        out += orders.enumerated().map { i, o in
            row(.link, "\(o.0) · \(o.2 == "EUR" ? "€" : "$")\(Int(o.1))",
                source: "Bitrefill", ref: "bitrefill:order:demo\(i)",
                days: o.3, hour: 19, content: "https://www.bitrefill.com/account/orders",
                tags: ["Delivered"]) { t in
                t.priceValue = o.1
                t.priceCurrency = o.2
                t.transferCounterparty = o.0
                // Its own still (1, 2 — a gift card and a ride), never
                // another row's: this once read a Shopify arrival's, so an
                // Amazon order wore the ceramic mug and an Uber ride the
                // chopping board, both a second time.
                t.previewImageURL = productArt(i + 1)
            }
        }
        out.append(
            row(.link, "Balance refill · €100 in bitcoin", source: "Bitrefill",
                ref: "bitrefill:invoice:demo0", days: 34, hour: 19,
                content: "https://www.bitrefill.com/account/invoices") { t in
                t.priceValue = 100
                t.priceCurrency = "EUR"
                t.transferCounterparty = "Bitcoin"
            })
        // Wise (prd §778). REAL ref shape (`wise:transfer:<id>`) and REAL
        // titles — every one is what `WiseShape.rowTitle` would compose for
        // that transfer, including `AppleWalletRoom.money`'s own rule that an
        // amount of 100 or more drops its decimals. A demo row wearing a title
        // the shipped shaper would never produce is a mock of a feature rather
        // than the feature, which is the §368 failure this file already paid
        // for once.
        //
        // Four rows because the seat's whole news is the STATE MOVING: one
        // completed, one still sending and one returned are the three branches
        // of `WiseShape.stage`, and a demo that only ever showed "Sent" would
        // hide the two that matter. `content` stays empty because Wise
        // publishes no per-transfer permalink — the shipped bridge sets none
        // either, and inventing one here would be a door that goes nowhere.
        let wise: [(String, Double, String, [String], String, Double)] = [
            ("Sent · £820 → €961 · Rent", 820, "GBP", ["Transfer"], "sent", 5),
            ("Sending · £120 → €141 · Invoice 204", 120, "GBP",
             ["Transfer", "Pending"], "sent", 1),
            ("Sent · £45.00 → $57.10", 45, "GBP", ["Transfer"], "sent", 19),
            ("Returned · £300 → €351", 300, "GBP",
             ["Transfer", "Returned"], "received", 41),
            // Wise holding a transfer until you act (`hasActiveIssues`), so
            // the Wallet's Needs you carries something off chain.
            ("Needs attention · £200 → €235 · Deposit", 200, "GBP",
             ["Transfer", "Pending", WiseShape.stuckTag], "sent", 0.2),
        ]
        out += wise.enumerated().map { i, w in
            // Each with its page in Wise, as a real transfer lands (§912), so
            // the sheet's Wise tile is there in the demo too (prd §1332).
            row(.transaction, w.0, source: "Wise", ref: "wise:transfer:demo\(i)",
                days: w.5, hour: 11,
                content: "https://wise.com/transactions/activities/by-resource/TRANSFER/demo\(i)",
                tags: w.3) { t in
                t.priceValue = w.1
                t.priceCurrency = w.2
                t.transferDirection = w.4
            }
        }

        // SimpleFIN (prd §1663). A bank's rows as the seat lands them: shops
        // carry Purchase or Refund (Spending reads those), a paycheck is a
        // Deposit, a card payment off checking carries neither, so Spending
        // never counts the card twice. The bank is Chase (prd §1702), its
        // connection id "demo", and it wears Chase's own mark (`bankMark`,
        // its App Store icon, bundled), as a real bank wears the icon off
        // its own site — never SimpleFIN's.
        let bank: [(String, String, Double, [String], String, String, Double)] = [
            ("Blue Bottle · $6.50", "Blue Bottle", 6.50, ["Purchase"], "sent", "Chase · Sapphire", 0.3),
            ("Trader Joe's · $52.10", "Trader Joe's", 52.10, ["Purchase"], "sent", "Chase · Sapphire", 1.4),
            ("Received · Northwind Payroll · $3,200.00", "Northwind Payroll", 3_200, ["Deposit"], "received",
             "Chase · Total Checking", 4),
            ("Chase Card Payment · $612.00", "Chase Card Payment", 612, [], "sent", "Chase · Total Checking", 5),
            // The card's own end of it, as the bank posts both: one move.
            ("Received · Payment Thank You · $612.00", "Payment Thank You", 612, ["Deposit"], "received",
             "Chase · Sapphire", 5),
        ]
        out += bank.enumerated().map { i, x in
            row(.transaction, x.0, source: "SimpleFIN", ref: "simplefin:txn:demo:\(i)",
                days: x.6, hour: 12, tags: x.3) { t in
                t.transferCounterparty = x.1
                t.transferDirection = x.4
                t.transferAmount = AppleWalletRoom.money(x.2, "USD")
                t.priceValue = x.2
                t.priceCurrency = "USD"
                t.authorHandle = x.5
            }
        }

        // Privy (prd §803g) — the apps that made a wallet, dated when each was
        // made, and what moved in two of them. The room's own head reads
        // `PrivyHomeStore`, which a demo never fills, so what the demo shows of
        // Privy is its ROWS: the app wallets and their activity.
        // MADE-UP APPS WITH DRAWN MARKS (prd §1338): six real products drew
        // the stack glyph, because the demo never reads Privy's logos, and a
        // drawn logo on a real product would be a forgery.
        let privyApps: [(String, String, Double)] = [
            ("Tidepool", "tidepool", 640), ("Lantern", "lantern", 430), ("Kitebox", "kitebox", 300),
            ("Mossline", "mossline", 210), ("Pebble Arcade", "pebble-arcade", 120), ("Sundial", "sundial", 40),
        ]
        out += privyApps.enumerated().map { i, app in
            row(.event, app.0, source: "Privy", ref: "privy:app:demo\(i)",
                days: app.2, hour: 11) { t in
                t.content = "...a41\(i)"
                t.previewImageURL = art("privy-\(app.1)")
            }
        }
        let privyMoves: [(String, String, Bool, Double, Double)] = [
            ("Received 12.40 USDC", "Tidepool", true, 12.40, 6),
            ("Sent 0.004145 ETH", "Tidepool", false, 15.90, 12),
            ("Received 38.20 USDC", "Tidepool", true, 38.20, 24),
            ("Received 0.02 ETH", "Lantern", true, 76.50, 31),
        ]
        out += privyMoves.enumerated().map { i, move in
            row(.transaction, move.0, source: "Privy",
                ref: "privy:tx:demo\(i):0xdemo\(i):\(move.2 ? "in" : "out"):tok",
                days: move.4, hour: 15) { t in
                t.authorHandle = move.1
                t.transferDirection = move.2 ? "received" : "sent"
                t.transferAmount = move.0.replacingOccurrences(of: "Received ", with: "")
                    .replacingOccurrences(of: "Sent ", with: "")
                t.transferUSD = move.3
            }
        }

        // The three finance seats of §780b/§780c. Acorns and Rocket Money land
        // READINGS (`.note`) rather than transactions — their shipped ingests
        // land one row per account and per subscription, updated in place,
        // because a balance and a subscription are STATES and not events.
        // NerdWallet lands links, like every other feed seat.
        let acorns: [(String, Double)] = [
            ("Invest — $3,481.22", 3481.22),
            ("Later — $1,140.06", 1140.06),
            ("Checking — $191.40", 191.40),
        ]
        out += acorns.enumerated().map { i, a in
            row(.note, a.0, source: "Acorns", ref: "acorns:/v1/accounts:demo\(i)",
                days: 0, hour: 9) { t in
                t.authorHandle = "Acorns"
                t.priceValue = a.1
                t.priceCurrency = "USD"
            }
        }

        let rocket: [(String, Double, Double)] = [
            ("Netflix — $22.99", 22.99, 3),
            ("Spotify — $11.99", 11.99, 9),
            ("iCloud+ — $9.99", 9.99, 14),
            ("Gym — $48.00", 48.00, 21),
        ]
        out += rocket.enumerated().map { i, r in
            row(.note, r.0, source: "Rocket Money",
                ref: "rocketmoney:demo\(i)", days: r.2, hour: 8) { t in
                t.authorHandle = "Rocket Money"
                t.priceValue = r.1
                t.priceCurrency = "USD"
                // The next charge, as Rocket Money's own read dates a bill
                // (prd §1618 item 9): without it the demo's bills were no
                // subscriptions at all, and its pick's box said so.
                t.dueAt = Date().addingTimeInterval((30 - r.2) * 86_400)
            }
        }

        return out
    }

    // MARK: Work — the rooms whose rows are one-line facts

    private static func work() -> [Thing] {
        var out: [Thing] = []
        // REAL `asc:` ref shapes (2026-08-12). `WorkStage.ascOutcome` reads the
        // outcome STRAIGHT OUT OF THE REF — `asc:version:<id>:<STATE>` — and
        // `WorkStage.face` gives the `stars` face only to `asc:review:`. On
        // `demo:asc:N` refs both tests fail, so App Store Connect produced no
        // Work reading at all and the star face was unreachable: the whole
        // point of that seat (where is my build, what did a reviewer say) was
        // furnished in the feed and dead in the sheet.
        //
        // The fourth time this exact class has bitten — Peer, Privacy Pools
        // and the Obsidian vault were the others. A gate that keys on a ref
        // shape cannot be satisfied by a row that merely looks right.
        let asc: [(String, String, Double)] = [
            ("In review · Quillmark 1.4", "asc:version:demo1:IN_REVIEW", 1),
            ("★★★★★ \"Opens before I lose the thought\"", "asc:review:demo1", 3),
            ("Build 285 ready to test", "asc:build:demo285", 2),
            ("Build 274 expires in 9 days", "asc:buildexpiry:demo274", 5),
            ("Build 286 ready to test", "asc:build:demo286", 0.5),
            ("★★★★☆ \"Wish it synced to my Mac faster\"", "asc:review:demo2", 6),
        ]
        out += asc.enumerated().map { i, a in
            row(.link, a.0, source: "App Store Connect", ref: a.1,
                days: a.2, hour: 10, content: "Quillmark · iOS") { t in
                if i == 1 { t.summary = "I write more because it opens instantly and gets out of the way."
                            t.authorHandle = "grid_walker" }
                if i == 3 { t.dueAt = at(-9, 12) }
            }
        }
        // `.link`, NOT `.transaction`, and priced (2026-08-12). Stripe's rows
        // are Work rows: `StripeBridge` lands `kind: .link` with a tag and a
        // `priceValue`/`priceCurrency` pair, and `WorkStage.face` gives a
        // priced Stripe row the `money` face — the one Work face that inherits
        // the wallet's hero rung.
        //
        // The demo had them as `.transaction`, which is worse than a missing
        // face: `MoneyReceiptSource.receipt` gates on exactly that kind, so
        // every demo Stripe row drew a MONEY RECEIPT — an anatomy §369 built
        // for the nine wallet sources and never for Stripe — while
        // `ThingSheetView.workReading` stands down whenever a receipt exists.
        // So the demo showed the wrong anatomy AND suppressed the right one,
        // and both halves rendered perfectly. Parity runs in both directions:
        // the demo must not show what the app cannot.
        let stripe: [(title: String, days: Double, tag: String, amount: Double?)] = [
            ("Payout paid · $4,120.00", 2, "Payout", 4_120),
            ("Dispute opened · $89.00", 4, "Dispute", 89),
            ("Subscription canceled · Pro monthly", 11, "Churn", nil),
        ]
        out += stripe.enumerated().map { i, s in
            // The outcome tag stays FIRST — `StripeRoomSource` and
            // `WorkStage.outcome` key on it. "Alert" rides second on the
            // dispute (2026-09-05): it is one of the two themes
            // `BriefLedger.seedDemo` claims the corpus carries, and until
            // then nothing wore it, so `showtag:Alert` composed nil.
            row(.link, s.title, source: "Stripe", ref: "demo:stripe:\(i)",
                days: s.days, hour: 13, tags: [s.tag] + (s.tag == "Dispute" ? ["Alert"] : [])) { t in
                if let amount = s.amount {
                    t.priceValue = amount
                    t.priceCurrency = "USD"
                }
                // The dispute wears the SAME markers `StripeBridge` stamps on a
                // real one — `tag: "Dispute"` plus the evidence `dueAt`
                // (2026-08-10). Without the tag it had a deadline and nothing
                // else, so `NotifySweep.classify` answered nil and the demo
                // could not show the alerts callout at all: the row read as a
                // dispute to a human and as an ordinary transaction to every
                // piece of code that asks what it is. That is the §334 seat
                // problem one level down — a demo row that furnishes the feed
                // but exercises none of the logic keyed off it — and it is why
                // a demo row should carry a real bridge's markers, not just its
                // words.
                // The evidence deadline a real dispute carries — the tag now
                // rides the row's own `tags:` above, so this sets only the
                // clock (2026-08-10's reasoning, unchanged).
                if i == 1 { t.dueAt = at(-5, 17) }
            }
        }
        // Polar (same pass). Every Polar row is a `.link` — even the dispute,
        // which carries a `dueAt` and would look like a `.reminder` from the
        // outside; the demo matches the bridge rather than the intuition.
        // The dispute is what makes the head compose at all: its source reads
        // `dueAt` inside a [-14, +90] day window on a row tagged "Dispute",
        // and its item id IS the row's `sourceRef`, so the tap has to land.
        out.append(row(.link, "Quillmark Pro · $29.00", source: "Polar",
                       ref: "polar:order:0a9b7c6d-1e2f-4a3b-8c9d-0e1f2a3b4c5d",
                       days: 0.6, hour: 11,
                       content: "https://polar.sh/dashboard/quillmark/sales",
                       tags: ["Sale", "New subscriber"]) { t in
            t.priceValue = 29
            t.priceCurrency = "USD"
        })
        out.append(row(.link, "Refund · $29.00", source: "Polar",
                       ref: "polar:refund:3c4d5e6f-7a8b-4c9d-0e1f-2a3b4c5d6e7f",
                       days: 3, hour: 14,
                       content: "https://polar.sh/dashboard/quillmark/finance/refunds",
                       tags: ["Refund"]) { t in
            t.priceValue = 29
            t.priceCurrency = "USD"
        })
        out.append(row(.link, "Dispute opened · $49.00 — evidence due \(demoShortDay(9))",
                       source: "Polar",
                       ref: "polar:dispute:8b7a6c5d-4e3f-4a2b-9c8d-7e6f5a4b3c2d:opened",
                       days: 1.5, hour: 10,
                       content: "https://polar.sh/dashboard/quillmark/finance/refunds",
                       tags: ["Dispute", "Opened"]) { t in
            t.priceValue = 49
            t.priceCurrency = "USD"
            t.dueAt = at(-9, 12)
        })

        // Dodo Payments (same pass; gained a room head 2026-09-01, prd §558).
        // These four rows are chosen to make `DodoPaymentsRoom` compose all
        // three of its readings rather than only the one it leads with: a
        // payment and a settled refund give the window a NET ($49 - $12), the
        // failed subscription gives the retry rail its dot, and the dispute
        // gives the trouble rung — which is what the headline actually states,
        // since an open dispute outranks everything (§349). Payments and
        // refunds are `.transaction`; a subscription alarm is a `.reminder` and
        // carries `dueAt` only while the status is still recoverable, which
        // "failed" is. The dispute's ref must keep the `:opened` suffix — that
        // is what `DodoPaymentsRoomSource.openDisputes` joins on, and without
        // it the row lands and the head correctly reports no open dispute.
        out.append(row(.transaction, "Ada Lovelace · $49.00",
                       source: "Dodo Payments",
                       ref: "dodopayments:payment:pay_7f3a9c2e5b1d",
                       days: 0.3, hour: 12,
                       content: DodoPaymentsAccount.dashboardURL,
                       tags: ["Payment"]) { t in
            t.priceValue = 49
            t.priceCurrency = "USD"
            t.transferCounterparty = "Ada Lovelace"
        })
        out.append(row(.transaction, "Refund · $12.00",
                       source: "Dodo Payments",
                       ref: "dodopayments:refund:ref_2b8e4d6a0c9f",
                       days: 4, hour: 15,
                       content: DodoPaymentsAccount.dashboardURL,
                       tags: ["Refund"]) { t in
            t.priceValue = 12
            t.priceCurrency = "USD"
        })
        out.append(row(.reminder, "Grace Hopper — Subscription payment failed",
                       source: "Dodo Payments",
                       ref: "dodopayments:subscription:sub_5c1f7a3b9e2d:failed",
                       days: 1, hour: 9,
                       content: DodoPaymentsAccount.dashboardURL,
                       tags: ["Subscription", "Failed"]) { t in
            t.dueAt = at(-4, 12)
            t.transferCounterparty = "Grace Hopper"
        })
        out.append(row(.reminder, "Dispute opened · $29.00",
                       source: "Dodo Payments",
                       ref: "dodopayments:dispute:dis_9a2c4e6b8d0f:opened",
                       days: 2, hour: 11,
                       content: DodoPaymentsAccount.dashboardURL,
                       tags: ["Dispute", "Opened"]) { t in
            t.priceValue = 29
            t.priceCurrency = "USD"
        })
        return out
    }

    /// `yyyy-MM-dd` for a day the demo seeded, in the same calendar `at(_:_:)`
    /// uses — AWS keys a cost anomaly by calendar day, and a ref built from a
    /// differently-zoned formatter matches nothing.
    private static func demoDayStamp(_ daysAgo: Double) -> String {
        let f = DateFormatter()
        f.calendar = Calendar.current
        f.timeZone = Calendar.current.timeZone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: at(daysAgo, 8))
    }

    /// "Sep 12" — the abbreviated month/day Polar prints inside a dispute
    /// title, so the seeded title reads exactly as a landed one would.
    /// "September 14" — the form `NSDataDetector` resolves to the coming
    /// occurrence, which `ScreenshotFacts.dates` accepts (future, within a year).
    private static func demoLongDay(_ daysAhead: Double) -> String {
        at(-daysAhead, 12).formatted(.dateTime.month(.wide).day())
    }

    private static func demoShortDay(_ daysAhead: Double) -> String {
        at(-daysAhead, 12).formatted(.dateTime.month(.abbreviated).day())
    }

    // MARK: Writing and chats — the rooms that lead with a year grid

    /// Heatmap rooms need SPREAD, not volume: `AgentPanel.richness` scores a
    /// pulse on its LIVE DAYS, so twenty entries on one day rank below eight
    /// across eight weeks — and a grid with one bright smudge reads as a bug.
    private static func writing() -> [Thing] {
        var out: [Thing] = []
        out += (0..<3).map { i in
            // A voice note is a note of yours, under `You` (prd §972), titled
            // by its first words and timed by its span, as a recording is
            // (prd §987) — its words ARE its page since prd §1099, so a
            // placeholder line ("transcribed on device") would be a status
            // the demo made up.
            let words = [
                "Idea for the onboarding: open on the demo instead of the empty room, then let the first pin teach the long press.",
                "Shopping list. Oat milk, lemons, the good coffee, and something for Sunday lunch.",
                "Note to self, call Nils about the Lisbon flat before Friday.",
            ][i]
            return row(.voice, IngestSupport.titleLine(words),
                       source: "You", ref: "demo:voice:\(i)", days: Double(1 + i * 4), hour: 8,
                       content: words) { t in
                t.endAt = t.capturedAt.addingTimeInterval(Double([24, 11, 6][i]))
            }
        }
        return out
    }

    /// The two Life seats that had NO demo rows at all (prd §365) — which is
    /// exactly why their sheets could render as grey prose for as long as they
    /// did: nothing in the demo, and therefore nothing in any screenshot sweep,
    /// ever opened one.
    ///
    /// Both are `Corpus.roomOnlySources`, so these never crowd the feed —
    /// they turn up when you search, which is the whole contract of those two
    /// bridges and is worth the demo proving.
    private static func contactsAndHome() -> [Thing] {
        var out: [Thing] = []
        // The sixth field is the cast face (2026-08-26). `ContactsIngest` stamps
        // `CNContact.thumbnailImageData` onto `previewImageData`, so a real
        // address book answers a search with people you recognize; the demo's
        // three carried none, and `PersonCard` falls back to INITIALS on a grey
        // disc — two letters standing in for a person, on the one card in this
        // app whose entire subject is who somebody is.
        let people: [(String, String, String, String, String, String)] = [
            ("Ana Kovač", "Designer", "Studio", "+385 91 234 5678", "ana@studio.com", "ana"),
            ("Sam Rees", "Joiner", "Rees & Sons", "+44 7700 900 118", "sam@reesandsons.co.uk", "samrees"),
            ("Mira Novak", "Architect", "Novak Atelier", "+385 98 765 4321", "mira@novakatelier.hr", "mira"),
        ]
        out += people.enumerated().map { i, p in
            row(.contact, p.0, source: "Contacts", ref: "demo:contact:\(i)",
                days: Double(30 + i), content: "\(p.1) · \(p.2) · \(p.4)") { t in
                t.previewImageData = facePixels(p.5)
                t.facts = [
                    ThingFact("Role", p.1), ThingFact("Company", p.2),
                    ThingFact("Mobile", p.3, .call), ThingFact("Work", p.4, .mail),
                ].map(\.encoded)
            }
        }
        return out
    }

    // MARK: - Bridge state (the room heads that read UserDefaults, not rows)

    /// The demo wallet — one address, so `combinedValueSamples` has a complete
    /// set (it only starts once EVERY watched wallet has a sample). Internal,
    /// not private (2026-08-07): `DemoMode.restampIfStale` needs this exact
    /// address to find and shift the wallet curve it seeds below — a second
    /// copy of the literal is how that drifts silently.
    static let demoWallet = "0x1a2b3c4d5e6f708192a3b4c5d6e7f8091a2b3c4d"

    /// Every wallet the demo watches, in shelf order. The FIRST is
    /// `demoWallet` — the one every seeded row, the balance curve, the Safe
    /// snapshot and the approvals all key on, so it must stay first and must
    /// stay this address. The other two exist so the face shelf (§356) has a
    /// choice to offer; `walletFor(move:)` gives each of them a real share of
    /// the transfers, because a face that opens an empty room is the dead
    /// control §83 forbids.
    ///
    /// Labels are what a person would actually type — the demo banner already
    /// says none of this is theirs, so the wallets don't have to say it again.
    static let demoWallets: [(address: String, label: String)] = [
        (demoWallet, "Everyday"),
        ("0x7f3e9b2c5a184d6e0f9b3c7a2d5e8f1b4c6a9d20", "Savings"),
        ("0x4c8d1a7e3b9f2650c8d4a1e7b3f9526048d1a7e3", "Hardware"),
    ]

    /// Which watched wallet a given transfer belongs to. Most stay on the
    /// everyday wallet — the shelf should read as one wallet you live in and
    /// two you keep, not three equal thirds, because the first is what every
    /// other seeded reading (balance, curve, protocols) describes.
    static func walletFor(move index: Int) -> String {
        switch index {
        case 3, 8:  return demoWallets[1].address   // Sam, Mia — savings
        case 11:    return demoWallets[2].address   // the cold one, used once
        default:    return demoWallet
        }
    }

    /// Some heads compose from stored bridge state rather than corpus rows, so
    /// no amount of seeded things can make them draw — the wallet's balance
    /// curve among them. This plants
    /// exactly what each reads — no request, no key, no network.
    @MainActor
    private static func seedBridgeState() {
        // 0b · Walletbeat's stored ratings (prd §419). Without these every seeded
        // wallet reads "not read yet" and the room head draws no bars at all: a
        // reading the composer cannot see is a head that renders as nil while
        // the rows beneath it look perfectly healthy.
        // `fetchedAt` is a FIXED date, never `.now`: these seeds must be
        // deterministic, and the field is only ever compared against the refresh
        // window, never displayed.
        var walletbeatCards: [String: WalletbeatCard] = [:]
        for id in demoWalletbeatIDs {
            guard let attributes = WalletbeatDirectory.demoAttributes[id],
                  let entry = WalletbeatDirectory.wallets.first(where: { $0.id == id })
            else { continue }
            walletbeatCards[id] = WalletbeatCard(
                walletID: id, name: entry.name, hardware: entry.hardware,
                stage: entry.stage, lastUpdated: entry.updated, site: nil,
                attributes: attributes,
                fetchedAt: Date(timeIntervalSince1970: 1_787_000_000))
        }
        if !walletbeatCards.isEmpty {
            var merged = WalletbeatState.cards()
            for (id, card) in walletbeatCards { merged[id] = card }
            WalletbeatState.replace(merged)
        }

        // 1 · The wallet's balance line. Spaced 4h+ apart so `recordSample`'s
        // throttle can never fold them into one point, and the newest sits 5
        // minutes back so a real fetch (there is none on a demo sim) wouldn't
        // append a seam onto the end of it.
        // THREE watched wallets, not one (2026-08-11). The wallet scope's face
        // shelf — the avatars under the room strip, §356 — gates on
        // `wallet.addresses.count > 1`, so a demo watching a single wallet
        // built the control correctly and gave it nothing to draw: the shelf
        // never appeared, and the demo looked a generation behind the app.
        // Not new state, just under-seeded state, which is the harder kind to
        // notice — nothing is missing, a control is simply below its own floor.
        //
        // Three rather than the cap of five: enough that the shelf is a real
        // choice and the "All" pill means something, few enough that each one
        // has a believable share of the transfers below.
        // PER WALLET, not all-or-nothing (2026-08-17). This used to be gated
        // on `addresses.isEmpty`, which meant the three landed only on a store
        // that had never watched anything — so ONE leftover watch (a dev
        // simulator, a previous run, a `-walletAddress` probe) seeded ZERO of
        // them and the demo watched a single wallet again. That is exactly the
        // state `verify.sh`'s floor step has been reporting since it landed
        // ("1 watched, 3 seeded"), and why that step is warn-only: the seeding
        // was conditional on a precondition nothing guarantees, so the shelf
        // it exists to fill drew nothing on any sim that had been used.
        //
        // Safe to ask per wallet because `add` is already dedupe-aware (it
        // compares in resolved form, so a demo address present under either
        // spelling is `.alreadyWatching`, not a second row), and `exit` removes
        // these BY ADDRESS, so a real watch sitting beside them is neither
        // clobbered on the way in nor forgotten on the way out. The one case
        // this still cannot satisfy is a store already at the five-wallet cap,
        // where `add` answers `.limitReached` — correct behaviour, and a state
        // no first-time opener is ever in.
        for wallet in demoWallets {
            _ = WalletStore.shared.add(wallet.address, label: wallet.label)
        }
        let curve: [Double] = [11_240, 11_180, 11_610, 11_540, 11_890, 12_050,
                               11_960, 12_310, 12_180, 12_460, 12_400, 12_480]
        let newest = Date.now.addingTimeInterval(-300)
        // EVERY watched wallet, not just the demo one — `combinedValueSamples`
        // only starts once all of them have a line, so a dev simulator with a
        // real address already watched would otherwise get no balance curve at
        // all and the panel would silently lose its hero. Each wallet after the
        // first gets a scaled copy so the stacked line has distinct bands
        // rather than one doubled.
        for (n, entry) in WalletStore.shared.addresses.enumerated() {
            let key = WalletStore.historyKey(entry.address)
            let existing = (UserDefaults.standard.data(forKey: key))
                .flatMap { try? JSONDecoder().decode([WalletStore.ValueSample].self, from: $0) }
            // A history poured before Degen left the demo (2026-10-11) is
            // poured again, or its holdings keep the token the table dropped.
            let stale = existing?.contains { $0.holdings?["DEGEN"] != nil } ?? false
            guard (existing?.count ?? 0) < 3 || stale else { continue }
            let scale = n == 0 ? 1.0 : 1.0 / Double(n + 2)
            let samples = curve.enumerated().map { i, raw in
                let usd = raw * scale
                return WalletStore.ValueSample(
                    at: newest.addingTimeInterval(Double(i - (curve.count - 1)) * 4 * 3600),
                    usd: usd,
                    holdings: ["ETH": usd * 0.62, "USDC": usd * 0.28, "LINK": usd * 0.10])
            }
            if let data = try? JSONEncoder().encode(samples) {
                UserDefaults.standard.set(data, forKey: key)
            }
        }
        // The demo's own account, which the Wallet opens on (Yours, prd §1526)
        // and never watches (§1671): its line too, at its own size, or Home's
        // box drew a figure with no line under it.
        let yoursKey = WalletStore.historyKey(YourAccountDemo.address)
        let yoursExisting = UserDefaults.standard.data(forKey: yoursKey)
            .flatMap { try? JSONDecoder().decode([WalletStore.ValueSample].self, from: $0) }
        if (yoursExisting?.count ?? 0) < 3 {
            let samples = curve.enumerated().map { i, raw in
                let usd = raw * 0.09
                return WalletStore.ValueSample(
                    at: newest.addingTimeInterval(Double(i - (curve.count - 1)) * 4 * 3600),
                    usd: usd,
                    holdings: ["ETH": usd * 0.38, "USDC": usd * 0.33, "USDG": usd * 0.29])
            }
            if let data = try? JSONEncoder().encode(samples) {
                UserDefaults.standard.set(data, forKey: yoursKey)
            }
        }

        // 2b · Apple Wallet — the seat keeps its own bespoke `connected` flag
        // (a plain UserDefaults bool, distinct from the generic catalog
        // "connected" status `seats` grants below).
        AppleWalletBridge.connected = true

        // 2c · App Store Connect — the standing its setup screen lists. A
        // demo must never fake a REAL `.p8` key into the Keychain, so this
        // plants the state directly. Matches the alert row above ("In review ·
        // Quillmark 1.4", build 285).
        ASCState.apps = ["quillmark": "Quillmark"]
        ASCState.standing = [
            "quillmark": ASCStanding(
                appID: "quillmark", app: "Quillmark", version: "1.4",
                state: ASCVersionState.inReview.rawValue, since: at(1, 10), observed: true,
                build: "285", buildState: ASCBuildState.valid.rawValue, expires: nil),
        ]
        ASCState.lastRead = .now

        // 2e · Polar. Its head needs NO credential — it composes off this
        // reading OR off a dispute row with a `dueAt`, and the demo seeds
        // both so the card shows its full anatomy (a deadline leading, with
        // the recurring figure as the note beneath). `mrrMinor` is MINOR
        // units: 48_200 renders "$482.00".
        PolarState.set(PolarState.Reading(mrrMinor: 48_200, currency: "USD",
                                          activeSubscriptions: 1_204,
                                          fetchedAt: .now))
        UserDefaults.standard.set("Quillmark", forKey: "polar.orgName")
        UserDefaults.standard.set("quillmark", forKey: "polar.orgSlug")

        // 3 · A visit history, so the panel ranks on something.
        ChipMemory.seedDemo(demoVisits)

        // (4 was Circle x402's seller treemap, retired with the seat on
        // 2026-09-06, prd §638, and its code deleted the same day. `teardown`
        // still clears the two defaults keys it wrote, so an older pour's
        // reading does not outlive the demo — or the bridge.)

        // 6 · Safe's reading (2026-08-11; `SafeAsk` since prd §1738 deleted
        // the head) reads `SafeBridge`'s own bridge state, not the seeded
        // `.transaction` things above (`SafeRoomSource`'s own doc) — refs match the `wallet:safe:eth:demo0/1` rows in `wallet()`
        // exactly, so a tap on either ring opens the real seeded thing.
        // Nonces are the point of the last two: 44 twice is a real rival pair,
        // so the head draws them adjacent, marks both rings and says only one
        // of them can execute. `demo0` sits 5 days back so the brief's stuck-
        // signature lede (`SafeRoom.stuckFloor`, 3 days) has something true to
        // say in the demo rather than shipping unseen.
        // The OUTSTANDING OWNERS are the demo's own people (2026-09-07) —
        // `seedAddressBook` names Sam and Mia at these very addresses, so the
        // head reads "Waiting on Sam and 1 other" rather than short hex, which
        // is the §238 people ruling actually visible instead of merely coded.
        // `safeNonce: 42` is the second half: the Safe executes 42 next, so
        // `demo1` is fully signed at 43 and CANNOT be sent — it draws "Fully
        // signed — behind 1 earlier transaction" where it used to promise
        // "ready to execute", which is the queue honesty fix on screen.
        let sam = counterpartyAddress(for: "Sam")
        let mia = counterpartyAddress(for: "Mia")
        SafeBridge.seedDemoSnapshot(safeAddress: demoWallet, pending: [
            (ref: "wallet:safe:eth:demo0", have: 2, required: 3, yourTurn: true, daysAgo: 5,
             descriptionText: "a transfer of 1,500 USDC to payroll.eth", nonce: 42,
             unsignedOwners: [demoWallet]),
            (ref: "wallet:safe:eth:demo1", have: 3, required: 3, yourTurn: false, daysAgo: 4,
             descriptionText: "a transfer of 900 USDC to vendor.eth", nonce: 43,
             unsignedOwners: []),
            (ref: "wallet:safe:eth:demo2", have: 1, required: 3, yourTurn: false, daysAgo: 9,
             descriptionText: "an approval for Uniswap to spend 2,000 USDC", nonce: 44,
             unsignedOwners: [sam, mia]),
            (ref: "wallet:safe:eth:demo3", have: 1, required: 3, yourTurn: false, daysAgo: 6,
             descriptionText: "a revoke of Uniswap's spending approval", nonce: 44,
             unsignedOwners: [mia]),
        ], safeNonce: 42, owners: [demoWallet, sam, mia], threshold: 3)

        // 7 · The address book — the counterparties the transfers above name,
        // so the wallet's people have faces. See `seedAddressBook`.
        seedAddressBook()

        // 9 · The wallet-riding seats' EVIDENCE. See `seedWalletSeatEvidence`.
        seedWalletSeatEvidence()
    }

    /// The evidence marks behind every `BridgeStore.walletSeats` member
    /// (2026-08-26, prd §484), and the reconcile that turns them into seats.
    ///
    /// **This fixes a latent bug as well as filling five gaps, and the bug is
    /// the more interesting half.** A wallet-riding seat is not claimed by
    /// `seatTable` alone — `reconcileWalletSeats()` re-derives all eleven from
    /// evidence and REMOVES any whose count is zero. The demo reaches no
    /// network, so it earns no evidence, and `BridgeRefresh.refreshAllConnected`
    /// returns before that reconcile while `DemoMode.isActive` — which is the
    /// only reason the demo's Peer (no seat since 2026-12-05), Privacy Pools,
    /// Railgun, card and ether.fi seats survived at all. They did not survive
    /// a visit to their own setup screens: Peer's (deleted 2026-12-05), the
    /// Privacy Pools and Railgun screens (deleted, prd §1975), `SafeScreen` and the wallet picker each call `reconcileWalletSeats()`
    /// on appear, so opening any one of them mid-demo silently stripped those
    /// seats out of the catalog. Marking the evidence makes the reconcile
    /// AGREE with the seat table instead of fighting it, everywhere it runs.
    ///
    /// It also backs the five that had no seat at all — Aave, Morpho,
    /// Hyperliquid, Aerodrome and Uniswap — which is the honest reading now
    /// that the demo really does furnish each one's book
    /// (`WalletDemoState.state`): a seat is a claim about what is connected,
    /// and every one of those five draws a card in the demo's own Positions
    /// scope. This marks them all in one place, so the next wallet-riding
    /// bridge has an obvious line to add itself to.
    ///
    /// **It marks and does not reconcile.** `reconcileWalletSeats()` needs a
    /// `BridgeStore`, which this path has none of — and calling it from
    /// `DemoMode.begin`, which does, would run BEFORE any of this, since the
    /// rows and the bridge state are poured after the mode is claimed. The
    /// seats themselves come from `seatTable` at `begin`; what this changes is
    /// that every later reconcile — a setup screen's `onAppear`, a foreground
    /// pass after the demo is left — now AGREES with that table instead of
    /// emptying it.
    ///
    /// Scoped to `demoWallet` alone rather than all three: the proof line
    /// states a COUNT, and every seeded position, deposit, fill and card
    /// spend keys on the first wallet, so "Watching 1 wallet" is the true
    /// sentence. Safe is absent on purpose — `SafeBridge.seedDemoSnapshot`
    /// marks its own detected registry (§6 above), which is what that seat
    /// counts, and a second mark here would be a second source of truth.
    /// `teardown` forgets every one of these by the same list.
    private static func seedWalletSeatEvidence() {
        for evidence in walletSeatEvidence { evidence.remember(demoWallet) }
    }

    /// Every wallet-riding seat's evidence mark, seeded together and forgotten
    /// together. ONE list, read by both halves — two copies is how a demo
    /// leaves a mark behind on the way out.
    private static let walletSeatEvidence: [WalletSeatEvidence] = [
        PrivacyPoolsBridge.evidence, RailgunBridge.evidence,
        WalletDeFi.evidence, MorphoDeFi.evidence,
        HyperliquidDeFi.evidence, AerodromeDeFi.evidence, UniswapLiquidity.evidence,
        EtherFiUnstake.evidence, EtherFiCash.evidence,
        MetaMaskCardBridge.evidence, PlasmaOneCard.evidence,
    ]

    // MARK: - Seats

    /// The catalog seats a furnished demo should show as connected.
    ///
    /// Read by `BridgeStore.init` when nothing is saved yet — the store's own
    /// demo path, widened from the original eight. Ids follow the convention
    /// the real connect screens use (a lowercased, punctuation-free name);
    /// `registerConnected` dedupes on NAME, so a later real connection to any
    /// of these reconnects the same seat rather than adding a second.
    static var seats: [BridgeApp] {
        seatTable
            .map { entry in
                BridgeApp(id: entry.0.lowercased()
                            .replacingOccurrences(of: " ", with: "")
                            .replacingOccurrences(of: ".", with: ""),
                          name: entry.0, status: .connected, statusLine: entry.1,
                          can: [entry.2])
            }
    }

    /// name · status line · the one sentence the seat says it can do.
    private static let seatTable: [(String, String, String)] = [
        ("CardPointers", "Synced 6m ago", "Reads the offers on your cards."),
        // GeckoTerminal, Open Food Facts, Circle x402, Kalshi, Polymarket,
        // 1Claw and OpenSea were seats here until 2026-09-06 (prd §638 and
        // its second amendment) — the Markets category is deleted, and a
        // demo that claims a seat the catalog does not offer is the fake
        // status check D exists to catch.
        // Peer was a seat here until 2026-12-05: no app of its own; its
        // fills still land in the Wallet's Activity.
        // Privacy Pools, Railgun and Safe were seats here until prd §1975:
        // built into Your account, no offers.
        ("MetaMask Card", "Rides your accounts", "Reads what the card settled onchain."),
        ("ether.fi", "Rides your accounts", "Reads what the card settled onchain."),
        ("Plasma One", "Rides your accounts", "Reads what the card settled each day."),
        // (Aave, Morpho, Uniswap, Hyperliquid and Aerodrome were claimed here
        // from §484 until §515 retired their seats. They are not seats any
        // more — all five land under `source: "Wallet"`, so their icons were
        // second doors to the Wallet room — and a demo that claims a seat the
        // catalog does not offer is the same fake status from the other side.
        // What they read is still furnished and still shown: `WalletDemoState`
        // gives all five a book, and the Positions scope draws it. The demo
        // parity checks moved with them, out of `KNOWN_ROWLESS_SEAT`/check M
        // and into check N, which proves that book directly.)
        // The four exchanges (2026-08-26, prd §484). NOT "Rides your accounts" —
        // an exchange is a read-only KEY, the one thing the demo will not fake
        // (see `ExchangeBridge.demoBalances`), so the proof line states the
        // verdict that bridge's whole design turns on rather than a watch it
        // does not have. Their balances merge into the crown and the treemap
        // via `WalletPortfolio.demoFixture`; they land no rows, so they are
        // `KNOWN_ROWLESS_SEAT` members too.
        ("Coinbase", "Read-only key", "Reads your balances, never trades."),
        ("Kraken", "Read-only key", "Reads your balances, never trades."),
        ("Binance", "Read-only key", "Reads your balances, never trades."),
        ("Gemini Exchange", "Read-only key", "Reads your balances, never trades."),
        ("Apple Wallet", "Synced 6m ago", "Reads Apple Card, Cash and Savings."),
        ("Privacy.com", "Synced 2h ago", "Reads your virtual-card purchases."),
        ("Bitrefill", "Synced 4h ago", "Reads your orders and refills."),
        // Wise (prd §778, 2026-09-16). The proof line counts the balances,
        // which is what `WiseWatch.registerBridge` really composes — never
        // their money, which is the Wallet's alone (prd §1111).
        ("Wise", "2 balances", "Reads your balances and transfers."),
        // SimpleFIN (prd §1663): the banks `SimpleFINWatch` names.
        ("SimpleFIN", "Chase", "Reads your banks' balances and transactions."),
        ("Tacit", "Read only", "Reads your Tacit account when your co-signer opens it."),
        // Privy (prd §803g) — how many apps made a wallet and how many are
        // funded, what `PrivyScreen.signedInLine` composes.
        ("Privy", "6 apps · 2 funded", "Reads which apps made you an account."),
        // The three finance seats of §780b/§780c. Each proof line says what
        // that seat really composes: Acorns and Rocket Money count what the
        // last read landed, never money (prd §1111), NerdWallet its sync.
        ("Acorns", "3 new", "Reads your accounts and balances."),
        ("Rocket Money", "12 new", "Reads your subscriptions and recurring bills."),
        ("Stripe", "Synced 10m ago", "Reads what your money did."),
        ("Polar", "Synced 12m ago", "Reads sales, refunds and disputes."),
        ("Dodo Payments", "Synced 5m ago", "Reads payments the moment they land."),
        ("Walletbeat", "3 wallets", "Reads public wallet reviews, keyless."),
        ("ENS", "3 names followed", "Reads when a followed name expires, keyless."),
        ("ETHBEAT", "3 chains", "Reads public layer-2 risk reviews, keyless."),
        ("App Store Connect", "In review", "Reads where your build stands."),
        // The search-only Life seat (prd §365). Its rows never enter the feed
        // by design, so the seat is the only place the demo can say it is
        // connected at all.
        ("Contacts", "Synced 6m ago", "Reads the people you know."),
    ]
}
