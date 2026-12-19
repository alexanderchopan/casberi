import Foundation
import Security
import SwiftData
import WebKit

/// The corpus's convergence onto a renamed seat's current name (prd §647,
/// 2026-09-08) — `Corpus.renamedSources` applied to the rows and to the bridge
/// record, at EVERY launch.
///
/// ## Why this is not a migration
///
/// It was one. §629's rename shipped as `RootShell`'s migration v9: one pass
/// over the corpus, gated on the `migrations.version` stamp in `UserDefaults`,
/// i.e. once per install, ever. That is the right shape for a fact about data
/// that is already on the device and the WRONG shape for this store, which
/// mirrors to CloudKit — a row landed on another device, or sitting unmerged in
/// the iCloud zone, arrives whenever it arrives, and every one that lands after
/// the stamp is written keeps the old name for good. A second device still on
/// an older build re-lands them indefinitely. The migration did not merely miss
/// some rows; it could not have caught them, because it answered a question
/// about data that had not arrived yet.
///
/// It reached a device exactly as its own comment predicted it would if it were
/// skipped — *"there is a random tile in the nav bar. looks like ethers gegota
/// and should be in the wallet room! icon missing too"*: no seat, so no
/// category, so the chip escaped `CategoryFold` and drew as a bare circle
/// beside a row of category words, wearing `BridgeGlyph`'s `app` fallback.
///
/// ## Why RESOLUTION being tolerant is not enough on its own
///
/// `Corpus.canonicalSource` (read by `BridgeCatalog.seatNameBySource`,
/// `BridgeIcon`, `BridgeGlyph` and `DS.brandHue`) already fixes what a stale row
/// LOOKS like, on the frame it arrives, with nothing having swept anything —
/// and that half is what makes a mid-session CloudKit merge render correctly.
/// But a ROOM is entered by `Thing.source`, and the surfaces that decide what a
/// room draws compare that string to a seat's own identity (`FeedScreen`'s room
/// heads, each `source ==` a seat's own constant; the venue switcher's scopes). Every
/// one of those would have to learn the alias independently, which is the
/// cross-file promise `Thing.swift`'s own corollary 4 was written about. So the
/// strings converge instead, and only display is tolerant.
///
/// ## The bound
///
/// One `fetchCount` per entry in `Corpus.renamedSources` (three today), on an
/// indexed `source ==` predicate, behind the first paint. Rows are only
/// materialised when a count comes back non-zero, which in the steady state is
/// never. NOT MEASURED on a device — the claim here is structural (two counted
/// reads whose fetch is skipped when they answer zero), and that is the only
/// claim it is entitled to make until a launch is sampled.
enum SourceRename {
    /// Rewrite every row still carrying a renamed seat's old `source` — and,
    /// where the rename moved the ref namespace too, its `sourceRef` prefix —
    /// and point the bridge record at the current name. Returns how many rows
    /// moved: zero on every launch but the one that finds stragglers.
    ///
    /// Runs BEFORE `SyncReconcile.dedupeBySourceRef` at the call site, so an
    /// old-named row and its new-named twin (both carrying the same
    /// `sourceRef`) collapse in the same pass rather than the next launch.
    ///
    /// ## `source ==` is a complete key for the REF too (prd §650)
    ///
    /// The fetch keys on the source alone and rewrites the ref off the rows it
    /// gets back, which is only sound if no build ever wrote the NEW source
    /// beside the OLD prefix. For the one entry that has a prefix it is a
    /// checked fact, not an assumption: a2618a2 (2026-07-13) moved
    /// `Thing.source` and the ref prefix in the same commit, so the two have
    /// never disagreed in a row this app wrote. A future rename that lets them
    /// drift apart must key on the ref instead, and the entry that does it owes
    /// its own note here.
    ///
    /// The alternative — a second fetch predicated on the ref prefix — is
    /// deliberately NOT taken. `sourceRef` is optional, and combining `?? ""`
    /// with `.starts(with:)` inside a `#Predicate` has no precedent in this
    /// tree; migration v6 refused to be the first to find out whether that
    /// combination traps, and a sweep that runs on EVERY launch is a worse
    /// place to find out than a one-shot was.
    @MainActor
    @discardableResult
    static func sweep(context: ModelContext) -> Int {
        var moved = 0
        for (old, rename) in Corpus.renamedSources {
            let descriptor = FetchDescriptor<Thing>(predicate: #Predicate { $0.source == old })
            // Counted first: the whole point of running this every launch is
            // that the launch it finds nothing must cost a count and not a
            // fetch.
            guard let count = try? context.fetchCount(descriptor), count > 0 else { continue }
            let rows = (try? context.fetch(descriptor)) ?? []
            for thing in rows where thing.isLive {
                thing.source = rename.current
                // The ref namespace, when the rename took it along. Converging
                // the source alone would leave the row half-way: it would find
                // its seat, its room and its mark, and stay invisible to every
                // consumer that matches the ref EXACTLY — for the one entry
                // that has a prefix, `TokenWatch.add`'s already-watching guard
                // (so the same coin lands twice), the search list's
                // already-watched filter, and `TokenQuickRoute.watchedThing`
                // (so a held token you watch reads as merely held).
                if let prefix = rename.refPrefix,
                   let ref = thing.sourceRef, ref.hasPrefix(prefix.old) {
                    thing.sourceRef = prefix.current + String(ref.dropFirst(prefix.old.count))
                }
                moved += 1
            }
        }
        // SAVED HERE, not by a caller. The one-shot this replaces sat inside
        // the migration block and rode ITS `saveHonestly()`; this runs on every
        // launch, where that block does not run at all, so a sweep that left
        // the save to somebody else would rewrite the rows in memory and lose
        // them — the same correct-looking screen for one session, wrong again
        // on the next launch.
        if moved > 0 { _ = context.saveHonestly() }
        return moved
    }

    /// The seat record's own name. Separate from the rows because it is a
    /// different store (`BridgeStore`'s JSON, not SwiftData) and free to run —
    /// `BridgeStore.rename` returns immediately when the name already matches,
    /// so this costs a walk of ~25 in-memory bridges and no write.
    ///
    /// Keyed by SEAT ID, not by the old name, so this is correct for a seat
    /// renamed twice and for one whose record was written by a build that never
    /// knew the old name at all.
    ///
    /// ## An id CAN change, and one did — the bound on what this fixes (§650)
    ///
    /// §647 justified the id key by saying an id never changes. That is false:
    /// a2618a2 re-keyed the token-watch seat `"dexscreener"` → `"tokens"` along
    /// with its name. So a record written before 2026-07-13 is not merely
    /// mis-named, it is UNREACHABLE from here — no entry below can find it, and
    /// adding one would not help, because this renames a record it locates by
    /// id and that id is the thing that moved.
    ///
    /// Left unfixed ON PURPOSE, with the consequence stated rather than
    /// implied. `AppsScreen` joins a stored bridge to its offer BY NAME
    /// (`$0.name == offer.name`), so such a record leaves Tokens reading
    /// disconnected while its own phantom is still inside `connectedCount`.
    /// Three things make it a different problem from the corpus one, not a
    /// smaller instance of it: `BridgeStore` is a LOCAL JSON file and does not
    /// mirror, so §647's whole argument — that a one-shot cannot be complete
    /// because rows keep arriving — does not apply to it and a one-shot WOULD
    /// be complete here; the repair is a RE-KEY, which `BridgeStore` has no
    /// operation for (renaming the record alone would leave a seat that looks
    /// connected and whose Disconnect removes nothing, i.e. trade a wrong
    /// label for a §83 dead control); and it can only exist on a device that
    /// connected the seat in the six days between the first TestFlight upload
    /// (2026-07-07) and the rename. Worth doing; not worth doing as a silent
    /// rider on a ruling about the corpus.
    @MainActor
    static func sweepSeats(_ store: BridgeStore) {
        for (id, name) in seatNames { store.rename(id, to: name) }
        // EVERY record under a renamed source takes its current name, and
        // twins merge (prd §1147, user: "in Settings under apps / Testnets…
        // both are called Frames Devnet"): Frames Devnet became Hegotá Frames
        // with no `seatNames` entry, so its records kept the old name, and
        // two of them drew as two rows in Settings › Apps.
        store.convergeNames(Corpus.canonicalSource)
        // Their health records follow the name every reader asks for
        // (prd §1564, the Privacy → Privacy.com rename).
        BridgeHealth.adoptCatalogNames(Corpus.renamedSources.mapValues(\.current))
        // Health records filed under a seat id move to the catalog name every
        // reader asks for (prd §1163). The four import riders' records are
        // dropped, not moved: they were stamped by calls that carry no key
        // (a public page, an avatar CDN, an expiring export link), so moving
        // them would say a working sign-in needs reconnecting. A live door's
        // real refusal under the same id re-stamps on its next read.
        BridgeHealth.adoptCatalogNames(healthSeatNames)
        ["instagram", "tiktok", "x", "snapchat"].forEach(BridgeHealth.forget)
    }

    /// Seat id → catalog name for every bridge `NetworkReach` spelled by id
    /// before prd §1163. Closed: the registry's audit now refuses an id, so
    /// nothing new is ever filed under one.
    private static let healthSeatNames: [String: String] = [
        "appstoreconnect": "App Store Connect", "aws": "AWS",
        "binance": "Binance", "cardpointers": "CardPointers",
        "cloudflare": "Cloudflare", "dodopayments": "Dodo Payments",
        "geminiExchange": "Gemini Exchange", "l2beat": "ETHBEAT",
        "pagerduty": "PagerDuty", "polar": "Polar",
        "posthog": "PostHog", "pypi": "PyPI", "sentry": "Sentry",
        "slack": "Slack",
        "stripe": "Stripe", "vercel": "Vercel", "walletbeat": "Walletbeat",
        "wise": "Wise",
    ]

    /// Seat id → the name that seat answers to now. Only seats that have been
    /// renamed need an entry; every other bridge record was written under its
    /// current name and has nothing to correct.
    private static let seatNames: [String: String] = [
        // Tokens became Markets (2026-09-29); the id stayed "tokens".
        "tokens": TokenWatch.source,
    ]

    /// Stocktwits' WATCHED TICKERS converge onto Markets (2026-09-29), at
    /// EVERY launch, for `sweepVoice`'s reason. The watches move — a row keyed
    /// `stocktwits:sym:` — and keep that ref, the stock namespace `StockWatch`
    /// still writes. The traders' takes are DELETED (user: drop them): a take
    /// is a mirror of a ticker you watch, and §286 already ruled that such a
    /// mirror goes when its follow stops explaining it. Left under the retired
    /// source they would also make this count non-zero forever, so every
    /// launch would pay a fetch.
    ///
    /// NOT `Corpus.renamedSources`: that table moves every row of a source,
    /// and here half of them must not follow.
    @MainActor
    @discardableResult
    static func sweepStockWatches(context: ModelContext, store: BridgeStore) -> Int {
        // The seat records first, and on EVERY launch: `BridgeStore` is local
        // and does not mirror, so a device whose rows another device already
        // moved finds nothing below to sweep and would otherwise keep a
        // phantom Stocktwits seat and never register Markets. Both calls are
        // in-memory and return at once when there is nothing to change.
        if store.bridges.contains(where: { $0.id == "stocktwits" }) {
            store.remove("stocktwits")
            TokenWatch.registerBridge(store: store, context: context)
        }
        let descriptor = FetchDescriptor<Thing>(predicate: #Predicate { $0.source == "Stocktwits" })
        guard let count = try? context.fetchCount(descriptor), count > 0 else { return 0 }
        var moved = 0
        var dropped: [Thing] = []
        for thing in (try? context.fetch(descriptor)) ?? [] where thing.isLive {
            if (thing.sourceRef ?? "").hasPrefix(StockWatch.refPrefix) {
                thing.source = TokenWatch.source
                moved += 1
            } else {
                dropped.append(thing)
            }
        }
        SpotlightIndex.remove(ids: dropped.map(\.id))
        for thing in dropped { context.delete(thing) }
        if moved > 0 || !dropped.isEmpty { _ = context.saveHonestly() }
        // The watches it held keep Markets connected.
        if moved > 0 { TokenWatch.registerBridge(store: store, context: context) }
        return moved
    }

    /// Voice notes converge onto `You` (prd §972), at EVERY launch.
    ///
    /// A voice note's source was "Voice" from 2026-07-06 — a source with no
    /// seat, filed under Notes by hand, which drew a "Voice" room in the tray
    /// and split the kind in two once the note sheet began keeping voice notes
    /// under `You`. The name is retired: every voice note is a note of yours,
    /// in the Notes room, with the kept-note anatomy.
    ///
    /// NOT `Corpus.renamedSources`, whose values must be live offers
    /// (`source-alias-audit.py` check A) — `You` is no seat, and bending that
    /// table would weaken the check that caught a real stranded seat. The
    /// SHAPE is the same one for the same reason: rows from another device
    /// still on an older build, or unmerged in the iCloud zone, land after any
    /// one-shot has run. One counted read on an indexed `source ==` predicate,
    /// and a fetch only when it answers non-zero — which in the steady state
    /// is never.
    @MainActor
    @discardableResult
    static func sweepVoice(context: ModelContext) -> Int {
        let descriptor = FetchDescriptor<Thing>(predicate: #Predicate { $0.source == "Voice" })
        guard let count = try? context.fetchCount(descriptor), count > 0 else { return 0 }
        var moved = 0
        for thing in (try? context.fetch(descriptor)) ?? [] where thing.isLive {
            thing.source = NoteSheetSource.keptSource
            moved += 1
        }
        // Saved here for the reason `sweep` saves its own: this runs on every
        // launch, where the migration block that used to carry saves does not.
        if moved > 0 { _ = context.saveHonestly() }
        return moved
    }

    // MARK: - Seats that were deleted (prd §1038)

    /// The seats the 2026-10-01 ruling deleted — Altana, Reddit and three
    /// devnets (user: "devnets, lets get rid of these: altana, hegota utxo,
    /// vibenet, hegota privacy", then "may as well get rid of reddit") — and
    /// the two devnets' earlier names (§629, §685), so a row landed before a
    /// rename goes with the rest. Every one is also in `Corpus.retiredSources`,
    /// which keeps a row arriving mid-session from earning a chip before the
    /// next launch sweeps it; `category-fold-selftest.sh` holds the two lists
    /// together.
    ///
    /// Deals, Shopify and Cursor joined them the same day (prd §1049): the two
    /// shopping seats followed someone else's catalogue and nobody would use
    /// them, and Cursor went with them. Nostr joined them 2026-10-05 (user:
    /// "remove nostr"); its relay client went with Lightning, below.
    /// Farcaster joined them the same day (prd §1110, user: "remove
    /// farcaster"): the seat, its casts, channels, likes and signer grants.
    /// Hegotá Frames joined them 2026-10-08 (prd §1206, user: "the reality is
    /// we could drop frames today b/c nobody really uses it"), with the name
    /// it wore before §685's rename. It landed no rows of its own, so this is
    /// for its seat record, its address-book tag, its defaults and its keys.
    /// Gnosis Pay joined them 2026-10-15 (prd §1318, user: "they are
    /// deprecating it"): the seat record and its card spends
    /// (`gnosispay:spend:` refs, all under the source "Gnosis Pay").
    /// Lightning joined them 2026-11-09 (user: "we can get rid of
    /// Lightning"): the seat record, its settled payments (`lightning:` refs
    /// under the source "Lightning"), its balance defaults and the Nostr
    /// Wallet Connect string in the vault. Bitcoin on chain is the Wallet's
    /// and stays. Logos joined them 2026-11-25 with the Testnets category
    /// (user: "retire the testnets category and logos bc we aren't doing
    /// anything else with it anymore"): its seat record, its rows (`logos:`
    /// refs under the source "Logos"), its watch list, node and Observer
    /// pairings in defaults, and its signing key and Observer secrets.
    static let droppedSources: Set<String> = [
        "Altana", "Base Vibenet", "Hegotá UTXO", "Hegotá Privacy", "Reddit",
        "Ethrex Hegot\u{00e1}", "Ethrex Privacy", "Hegota Devnet", "Privacy Devnet",
        "Deals", "Shopify", "Cursor", "Nostr", "Farcaster",
        // 1Claw's grants (retired §638): their sheet went with prd §1187.
        "1Claw",
        "Hegotá Frames", "Frames Devnet",
        "Gnosis Pay",
        // Markets (prd §1529): its follows, alert rows and the names its
        // rows were stored under before the renames.
        "Markets", "Tokens", "Dexscreener",
        // Aztec's testnet room (prd §1688): its seat record and the
        // sequencer rows it landed. Mainnet staking's rows are the Wallet's.
        "Aztec",
        // Lightning (2026-11-09): its seat record and settled payments.
        "Lightning",
        // Logos (2026-11-25): its seat record and every row it landed.
        "Logos",
        // The builders' scope (2026-12-05): the thirteen apps cut from the
        // catalogue, their seat records and every row they landed.
        "Apple Health", "Strava", "Garmin", "Apple Music", "Spotify", "Duolingo", "Kindle", "Readwise", "Raindrop", "Bankr", "Radicle", "Splits", "ETH Validators",
        // Money only (2026-12-19): the fifty-seven apps that are not about
        // money, under every source their rows were written with. The
        // person's own rows (notes, shares, dropped files, shared pictures),
        // the two share homes and the contacts are not theirs.
        "Photos", "Calendar", "Reminders", "Gmail", "iCloud Mail", "ChatGPT",
        "Claude", "Claude Code", "Gemini", "Venice", "Apple Intelligence",
        "OpenRouter", "Grok", "NEAR AI", "Muse", "Your own model", "GitHub",
        "GitLab", "Hugging Face", "Linear", "Notion", "PostHog", "Slack",
        "Trello", "Jira", "Cloudflare", "Sentry", "Vercel", "PagerDuty",
        "npm", "PyPI", "AWS", "YouTube", "Cal.com", "Calendly", "Todoist",
        "Pinterest", "Apple Journal", "Day One", "RSS", "Telegram",
        "Bluesky", "Instagram", "Threads", "Snapchat", "TikTok", "X",
        "Steam", "Obsidian", "Fileverse", "Files", "Dropbox", "Twitch",
        "Substack", "NerdWallet", "Bookmarks", "Podcasts",
    ]

    /// The address-book network tags those seats wrote (`AddressBook.Network`
    /// held all four until the same day, and `frames` until prd §1206).
    private static let droppedNetworks = ["vibenet", "hegota", "altana", "privacydevnet", "frames"]

    /// Every `UserDefaults` key those seats wrote begins with one of these —
    /// their watch lists, live-state caches, signer addresses, the Privacy
    /// devnet's sampled value history, Reddit's follows; Deals' source
    /// toggles (`deals.sources.v1`), Shopify's store list
    /// (`shopify.stores.v1`) and the throttle stamp of Cursor's pull-request
    /// pass (`heal.due.cursor.pullRequests`); Nostr's watched accounts,
    /// hashtags and heal stamp (`nostr.accounts`, `nostr.hashtags`,
    /// `nostr.lastHeal`); Farcaster's accounts, channels, heal stamp,
    /// follower ledgers and signer cursors (`farcaster.`); Hegotá Frames'
    /// watch list, live-state cache, chain record, sent log, signer addresses
    /// and passkey public key (`frames.`); Gnosis Pay's per-wallet scan
    /// cursors and its card-account evidence mark (`gnosispay.cursor.`,
    /// `gnosispay.accounts`).
    private static let droppedDefaultsPrefixes = [
        "altana.", "vibenet.", "hegota.", "privacydevnet.",
        "room.value.history.privacyDevnet", "feed.reddit",
        "deals.", "shopify.", "heal.due.cursor.", "nostr.", "farcaster.",
        "frames.", "gnosispay.",
        // Markets (prd §1529): price alerts. Not `tokens.watch.`, the
        // watchlist's order and sort: v13 cleared Markets' own, and the order
        // is written again, so a later pass would clear the person's.
        "markets.",
        // Aztec's testnet room (prd §1688), key by key: `aztec.stake.` is
        // mainnet staking's walk (`AztecStaking`) and must survive.
        "aztec.sequencers.", "aztec.readings.", "aztec.network.", "aztec.chain.",
        "aztec.readAt.", "aztec.resetSeen.", "aztec.followsNetwork.", "aztec.accounts.",
        "aztec.feeJuice.", "aztec.stakes.", "aztec.schedule.", "aztec.stakeSymbol.",
        "aztec.signer.", "room.value.history.Aztec",
        // Lightning (2026-11-09): the last balance read and its time
        // (`lightning.balance.msats`, `lightning.balance.at`).
        "lightning.",
        // Logos (2026-11-25): its watch list, balances, cursor, node and its
        // snapshot, genesis, token names, holdings, reset record, signer
        // account id, Observer pairings and chat names (`logos.`), and the
        // value history its room sampled.
        "logos.", "room.value.history.Logos",
        // Subscriptions for mail (prd §2064): the senders added by hand, and
        // the ledgers of which mail was asked for its list headers.
        "mailSubscriptions.", "mail.gmail.listHeaders", "mail.gmail.lastListHeaders",
        "mail.icloudmail.listHeaders", "mail.icloudmail.lastListHeaders",
        // Privacy Pools' cover store (prd §397), deleted with the head that
        // read it (prd §1738): the live set sizes and the landing snapshots.
        // The seat's cursors and watchlist (`privacypools.` otherwise) stay.
        "privacypools.cover.",
        // The builders' scope (2026-12-05): Duolingo's remembered profile
        // (`duolingo.live.`) and its sweep's throttle.
        "duolingo.live.", "heal.due.duolingo.live",
        // …and Splits' standing balances and its seen flag (`splits.`), the
        // validator indices ETH Validators followed, Radicle's seed, repos,
        // names and snapshots (`radicle.`), and Bankr's act switch and its
        // DEBUG fake replies.
        "splits.", "eth.validators", "radicle.", "bankr.canAct", "bankrFake",
        // …and the connect bloom's seen flag (`bloom.seen.<source>`,
        // `MainSurface`) of every app the cut took, Peer's included.
        "bloom.seen.Apple Health", "bloom.seen.Strava", "bloom.seen.Garmin",
        "bloom.seen.Apple Music", "bloom.seen.Spotify", "bloom.seen.Duolingo",
        "bloom.seen.Kindle", "bloom.seen.Readwise", "bloom.seen.Raindrop",
        "bloom.seen.Bankr", "bloom.seen.Radicle", "bloom.seen.Splits",
        "bloom.seen.ETH Validators", "bloom.seen.Peer",
        // Money only (2026-12-19). Each prefix is a namespace only a cut app
        // wrote. `x.live.` and not `x.`; `feed.youtube` and its siblings and
        // not `feed.`, which holds the Feed's last-seen stamps.
        "agent.model.", "agent.modelfacts.", "agent.budget.", "aws.",
        "bluesky.", "calendars.", "cloudflare.", "dropbox.",
        "feed.podcasts", "feed.substack", "feed.telegram", "feed.youtube",
        "filesFolder.", "fileverse.", "github.", "hf.", "instagram.",
        "mail.gmail.", "mail.icloudmail.", "nerdwallet.", "obsidian.",
        "openrouter.", "ownmodel.", "pagerduty.", "photos.backfill.",
        "pinterest.", "pkg.", "posthog.", "rss.", "sentry.", "slack.",
        "steam.", "telegram.", "threads.live.", "tiktok.live.", "twitch.",
        "x.live.", "youtube.",
    ]

    /// The cut apps' settings that share a namespace with a kept one, so they
    /// go by their whole name. `bloom.seen.<source>` and
    /// `feed.lastSeen.<source>` are built from `droppedSources`.
    private static let droppedDefaultsKeys = [
        "agent.librarian", "agent.spend.v1", "agentModel", "agentLibrarianModel",
        "byok.provider", "ask.destination.recent", "social.likers",
        "notion.body.asked", "todoist.completions.since", "reading.find.recents",
        "heal.due.calendar", "heal.due.claudecode.cloud", "heal.due.files",
        "heal.due.fileverse", "heal.due.instagram.captions",
        "heal.due.instagram.live", "heal.due.openrouter.credits",
        "heal.due.photos", "heal.due.telegram.messages",
        "heal.due.threads.live", "heal.due.tiktok.faces",
        "heal.due.tiktok.live", "heal.due.x.live",
    ]

    /// The Keychain services the devnets' signing keys lived under. Test money
    /// only — a devnet faucet's — so nothing of value goes with them.
    private static let droppedKeychainServices = [
        "casberi-hegota-signer", "casberi-privacydevnet-signer",
        "casberi-privacydevnet-notes", "casberi-vibenet-signer",
        // Hegotá Frames' signing key and its passkey account (prd §1206).
        "casberi-frames-signer", "casberi-frames-passkey",
        // The Aztec testnet signing key (prd §1276, §1688).
        "com.casberi.app.aztec.signer",
        // Logos' testnet signing key and its Observer pairings' secrets
        // (2026-11-25).
        "casberi-logos-signer", "casberi-logos-observer",
    ]

    /// Cursor's API key, in the shared token vault (`TokenBridge.tokenKey`,
    /// "token.<seat id>") rather than a service of its own. Unlike the devnet
    /// keys above, this one could spend money and write code, so it must not
    /// outlive the seat that was its only reader. Lightning's Nostr Wallet
    /// Connect string (2026-11-09) the same way: read-only by the seat's own
    /// check on save, and still a secret with no reader.
    /// The builders' scope (2026-12-05) the same way: Spotify's web-player
    /// session (`spotify.creds`) and Duolingo's (`duolingo.live.jwt`), cookies
    /// that are full account access, and Readwise's and Raindrop's tokens and
    /// Raindrop's web session; Splits' read key and Bankr's agent key.
    private static let droppedVaultKeys = ["token.cursor", "token.lightning", "spotify.creds",
                                           "duolingo.live.jwt", "token.readwise", "token.raindrop",
                                           "raindrop.web.session", "token.splits", "token.bankr-key"]
        + moneyOnlyVaultKeys

    /// Money only (2026-12-19): every credential the cut apps kept in the
    /// vault, by exact account, synced copies included. Never a prefix:
    /// `exchange.geminiExchange` is Gemini Exchange's and stays.
    private static let moneyOnlyVaultKeys = [
        // Pasted tokens and the settings that travelled beside them.
        "token.github", "token.todoist", "token.calcom", "token.calendly",
        "token.notion", "token.linear", "token.posthog", "token.trello",
        "trello.apikey", "token.cloudflare", "token.sentry", "token.vercel",
        "token.pagerduty", "token.gitlab", "token.jira", "jira.domain",
        "jira.email", "token.aws", "aws.accesskeyid", "token.steam",
        // OAuth tokens that refresh.
        "token.slack", "token.slack.refresh", "token.dropbox",
        "token.dropbox.refresh", "token.twitch", "token.twitch.refresh",
        // Model keys.
        "token.anthropic-key", "token.openai-key", "token.google-key",
        "token.venice-key", "token.openrouter-key", "token.grok-key",
        "token.nearai-key", "token.meta-key", "token.ownmodel-key",
        // Web sessions.
        "notion.web.session", "steam.web.session", "muse.web.session",
        "chatgpt.web.session", "claude.web.session", "grok.web.session",
        "gemini.web.session", "instagram.live.sessionid",
        "instagram.live.csrftoken", "instagram.live.dsUserID",
        "threads.live.cookies", "tiktok.live.cookies", "x.live.authToken",
        "x.live.ct0",
        // Mail app passwords, Telegram's database key, Fileverse's doc keys.
        "mail.gmail.password", "mail.icloudmail.password",
        "telegram.databaseKey", "fileverse.portals",
    ]

    /// The seat ids those apps' health records were filed under before §1163.
    private static let moneyOnlySeatIDs = [
        "pho", "cal", "rem", "gmail", "icloudmail", "gpt", "claude",
        "claudecode", "gemini", "venice", "appleintelligence", "openrouter",
        "grok", "nearai", "muse", "ownmodel", "github", "gitlab",
        "huggingface", "linear", "notion", "posthog", "slack", "trello",
        "jira", "cloudflare", "sentry", "vercel", "pagerduty", "npm", "pypi",
        "aws", "youtube", "calcom", "calendly", "todoist", "pinterest",
        "journal", "dayone", "rss", "telegram", "bluesky", "instagram",
        "threads", "snapchat", "tiktok", "x", "steam", "obsidian",
        "fileverse", "files", "dropbox", "twitch", "substack", "nerdwallet",
        "bookmarks", "podcasts",
    ]

    /// The sites the cut apps' sign-ins left cookies for in the default web
    /// store (the agents' pages, the web-session sheet, the seats from before
    /// §1819 gave each its own store).
    private static let moneyOnlyWebDomains = [
        "muse.ai", "chatgpt.com", "openai.com", "claude.ai", "grok.com",
        "x.ai", "notion.so", "notion.com", "steampowered.com",
        "steamcommunity.com", "fileverse.io", "x.com", "twitter.com",
        "instagram.com", "threads.com", "threads.net", "tiktok.com",
        "tiktokv.com",
    ]

    /// The health records the builders' scope (2026-12-05) leaves behind,
    /// by seat id and by catalog name.
    private static let droppedHealthRecords = [
        "music", "Apple Music", "spotify", "Spotify",
        "duolingo", "Duolingo", "kindle", "Kindle",
        "readwise", "Readwise", "raindrop", "Raindrop",
        "bankr", "Bankr", "radicle", "Radicle", "splits", "Splits",
        "ethvalidators", "ETH Validators",
    ]

    /// `.v2` since prd §1049 added three seats, `.v3` since Nostr joined,
    /// `.v4` since Farcaster joined (prd §1110), `.v5` since Hegotá Frames
    /// joined (prd §1206), `.v6` since Gnosis Pay joined (prd §1318), `.v7` since Markets joined (prd §1529), `.v8` since Aztec's testnet room joined (prd §1688), `.v9` since Lightning joined (2026-11-09), `.v10` since Logos joined (2026-11-25), `.v11` since Subscriptions for mail joined (prd §2064), `.v12` since the builders' scope cut thirteen apps (2026-12-05), `.v13` since their bloom flags joined (the same day), `.v14` since money only (2026-12-19): a device that ran the earlier pass would otherwise
    /// never clear the new seats' defaults. The work it repeats is idempotent
    /// — every delete finds nothing.
    private static let droppedLocalKey = "sourceRename.droppedSeats.local.v14"

    /// THE SIX CATEGORIES (user ruling 2026-12-05): what this device stored
    /// under the old category names moves to the new ones, once. Work is
    /// Build; Day and Notes are Life's (a stored order is also mapped on
    /// every read by `CategoryOrder.reconcile`, so Life takes the earliest
    /// slot any of the three held). Day and Notes stay the Feed's section
    /// names, so a visit counted under either stays where it is; only the
    /// category's "where you left off" moves.
    @MainActor
    static func migrateCategoryNames() {
        let key = "sourceRename.sixCategories.v1"
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: key) else { return }
        if let stored = defaults.stringArray(forKey: "chips.categoryOrder") {
            CategoryOrder.set(stored)
        }
        ChipMemory.rename(RoomAccounts.legacyWorkRoom, to: RoomAccounts.workRoom)
        CategoryFold.renameLanding(RoomAccounts.legacyWorkRoom, to: RoomAccounts.workRoom)
        CategoryFold.renameLanding(RoomAccounts.dayRoom, to: RoomAccounts.lifeRoom)
        CategoryFold.renameLanding(HomeScope.notesSection, to: RoomAccounts.lifeRoom)
        defaults.set(true, forKey: key)
    }

    /// Seats that left the catalogue while their ROWS stay readable: Peer
    /// (2026-12-05) went as an app, but its reader still names Peer trades
    /// in the Wallet's Activity, under the source "Peer", so the rows must
    /// not join `droppedSources`. Only the seat record, its health records,
    /// the seat's held-in-escrow reading and its evidence mark go, at every
    /// launch: each is an in-memory walk or a single key that writes nothing
    /// once gone. The reader's own keys (`peer.cursor.*`, `peer.openDeposits`)
    /// stay, so no prefix is swept.
    static let droppedSeatRecordsOnly: Set<String> = ["Peer"]
    private static let droppedSeatRecordLeftovers = (
        health: ["peer", "Peer"],
        defaults: ["seatHeld.peer.v1", "peer.accounts", "peer.accounts.backfilled"])

    /// Drops what the deleted seats left behind, in `sweepVoice`'s shape: the
    /// ROWS at every launch, because the store mirrors to CloudKit and a
    /// device still on an older build keeps landing them; the seat records
    /// and the address book's tags at every launch too, for the same reason
    /// and because both are in-memory walks that write nothing when there is
    /// nothing to drop. The device-local half — defaults and Keychain items,
    /// which nothing syncs and nothing will write again — runs once.
    ///
    /// Deleted, not kept the way §638's retired seats' rows are: those seats
    /// left the catalogue with their code still in the tree for a release,
    /// and these left with it gone, so a kept row would be a row no room, no
    /// sheet and no bridge can read.
    @MainActor
    @discardableResult
    static func sweepRetiredSeats(context: ModelContext, store: BridgeStore) -> Int {
        // The seat records, by NAME: Hegotá Privacy's id was "privacy", which
        // Privacy.com's seat also answers to, so an id would take the wrong one.
        let stale = store.bridges.filter { droppedSources.contains($0.name) }
        if !stale.isEmpty {
            for seat in stale { BridgeHealth.forget(seat.name) }
            store.bridges.removeAll { droppedSources.contains($0.name) }
        }
        if store.bridges.contains(where: { droppedSeatRecordsOnly.contains($0.name) }) {
            store.bridges.removeAll { droppedSeatRecordsOnly.contains($0.name) }
        }
        droppedSeatRecordLeftovers.health.forEach(BridgeHealth.forget)
        for key in droppedSeatRecordLeftovers.defaults
        where UserDefaults.standard.object(forKey: key) != nil {
            UserDefaults.standard.removeObject(forKey: key)
        }
        let book = AddressBook.shared
        for entry in book.all {
            for tag in droppedNetworks where (entry.networks ?? []).contains(tag) {
                book.removeNetwork(tag, for: entry.address)
            }
        }
        if !UserDefaults.standard.bool(forKey: droppedLocalKey) {
            // Reddit's follows first: each feed's HTTP record is keyed on the
            // feed URL, which only the follow list knows.
            struct Follow: Decodable { var feedURL: String? }
            if let data = UserDefaults.standard.data(forKey: "feed.reddit"),
               let follows = try? JSONDecoder().decode([Follow].self, from: data) {
                FeedFreshness.forget(follows.compactMap(\.feedURL).filter { !$0.isEmpty })
            }
            forgetFeedRecords()
            // Read before the vault is cleared: whether the shared Google web
            // sign-in was ever used here.
            removeWebData(google: TokenVault.get("gemini.web.session") != nil)
            removeTelegramFiles()
            let perSource = droppedSources.flatMap { ["bloom.seen.\($0)", "feed.lastSeen.\($0)"] }
            for key in droppedDefaultsKeys + perSource {
                UserDefaults.standard.removeObject(forKey: key)
            }
            for key in UserDefaults.standard.dictionaryRepresentation().keys
            where droppedDefaultsPrefixes.contains(where: { key.hasPrefix($0) }) {
                UserDefaults.standard.removeObject(forKey: key)
            }
            for service in droppedKeychainServices {
                let query: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrService as String: service,
                    kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
                ]
                SecItemDelete(query as CFDictionary)
            }
            for key in droppedVaultKeys { TokenVault.delete(key) }
            // The same senders' copy in iCloud key-value storage (prd §2064).
            for key in ["mailSubscriptions.added.v1", "mailSubscriptions.added.tombstones.v1"] {
                NSUbiquitousKeyValueStore.default.removeObject(forKey: key)
            }
            // Lightning's health record, under its seat id (pre-§1163) and
            // its catalog name: the seat record may already be gone, so the
            // by-name forget above cannot be relied on.
            ["lightning", "Lightning"].forEach(BridgeHealth.forget)
            // The builders' scope (2026-12-05): the cut seats' health records,
            // under their ids (pre-§1163) and their catalog names.
            droppedHealthRecords.forEach(BridgeHealth.forget)
            droppedSources.forEach(BridgeHealth.forget)
            moneyOnlySeatIDs.forEach(BridgeHealth.forget)
            UserDefaults.standard.set(true, forKey: droppedLocalKey)
        }
        var dropped: [Thing] = []
        for name in droppedSources {
            let descriptor = FetchDescriptor<Thing>(predicate: #Predicate { $0.source == name })
            guard let count = try? context.fetchCount(descriptor), count > 0 else { continue }
            dropped += ((try? context.fetch(descriptor)) ?? []).filter(\.isLive)
        }
        guard !dropped.isEmpty else { return 0 }
        SpotlightIndex.remove(ids: dropped.map(\.id))
        for thing in dropped { context.delete(thing) }
        _ = context.saveHonestly()
        return dropped.count
    }

    /// The HTTP records of every feed the cut apps followed, keyed on the
    /// feed address, so they are read off the follow lists before those go.
    private static func forgetFeedRecords() {
        struct Follow: Decodable { var url: String?; var feedURL: String? }
        let lists = ["rss.feeds", "feed.youtube", "feed.substack", "feed.podcasts", "feed.telegram"]
        let addresses = lists.flatMap { key -> [String] in
            guard let data = UserDefaults.standard.data(forKey: key),
                  let follows = try? JSONDecoder().decode([Follow].self, from: data) else { return [] }
            return follows.compactMap { $0.feedURL ?? $0.url }.filter { !$0.isEmpty }
        }
        FeedFreshness.forget(addresses)
    }

    /// TDLib's database and downloads. The second address is where an 882
    /// build wrote them by mistake (a percent-encoded folder name).
    private static func removeTelegramFiles() {
        let home = URL.applicationSupportDirectory.appending(path: "Telegram", directoryHint: .isDirectory)
        for directory in [home, URL(fileURLWithPath: home.path())] {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    /// The signed-in web state of the cut apps. Google's records go only where
    /// Gemini had signed in: the Aztec browser shares the default store. Never
    /// privy.io, though Fileverse signed in with it: an app's own Privy
    /// sign-in lives under it (`SeatWebStore`), and Privy is kept.
    @MainActor
    private static func removeWebData(google: Bool) {
        SeatWebStore.removeCutSeatStores()
        var domains = moneyOnlyWebDomains
        if google { domains += ["google.com", "youtube.com"] }
        let store = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        store.fetchDataRecords(ofTypes: types) { records in
            let ours = records.filter { record in
                domains.contains { record.displayName.isCookieDomain(of: $0) }
            }
            guard !ours.isEmpty else { return }
            store.removeData(ofTypes: types, for: ours) {}
        }
    }

    // MARK: - The ask, retired (2026-10-01)

    /// What the ask kept on this device, and what nothing reads any more: the
    /// kept asks and their digests, the Today brief's last document, its
    /// ledger and its scope stamps, the day's notice, Home's model-written
    /// line, the cluster names, the composer's tap counters, the agent hint's
    /// spent flag, the Mac's MCP switch — every key one of them wrote.
    static let retiredAskDefaultsPrefixes = [
        "keptAsks.", "brief.", "agent.noticed.", "home.insight.", "mcp.server.",
    ]
    static let retiredAskDefaultsKeys = [
        "cluster.names", "cluster.named.asked",
        "composer.askShownCounts", "composer.asksMadeCounts", "composer.firstKeptAsk.done",
        "agent.everRaised", "demo.mode.retiredAsksSwept.v1", "today.firstBriefShown",
    ]
    /// The MCP door's pairing token (prd §34), in the data-protection
    /// Keychain. A credential for a listener that no longer exists.
    static let retiredAskKeychainService = "com.casberi.mcp.pairing"
    /// The `sourceRef` an MCP client's save request carried (`MCPTools`,
    /// prd §34): an approval row whose Approve committed the thing it held.
    static let retiredMCPSaveMarker = "mcp.save"

    private static let retiredAskLocalKey = "sourceRename.retiredAsk.local.v1"

    /// Drops what the ask left behind, in `sweepRetiredSeats`' shape: the
    /// MCP door's save requests at EVERY launch, because the store mirrors to
    /// CloudKit and another device on an older build can still land one; the
    /// device-local half — defaults and the pairing token, which nothing syncs
    /// and nothing will write again — once.
    ///
    /// No `Thing` the person kept is touched. A kept ask, a brief, a notice
    /// and a cluster name were never rows; an answer saved as a note is the
    /// person's note and stays. A sweep, never a migration (§647), and no
    /// schema field goes (CloudKit is additive only).
    @MainActor
    @discardableResult
    static func sweepRetiredAsk(context: ModelContext) -> Int {
        if !UserDefaults.standard.bool(forKey: retiredAskLocalKey) {
            for key in UserDefaults.standard.dictionaryRepresentation().keys
            where retiredAskDefaultsPrefixes.contains(where: { key.hasPrefix($0) })
                || retiredAskDefaultsKeys.contains(key) {
                UserDefaults.standard.removeObject(forKey: key)
            }
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: retiredAskKeychainService,
            ]
            SecItemDelete(query as CFDictionary)
            UserDefaults.standard.set(true, forKey: retiredAskLocalKey)
        }
        let marker = retiredMCPSaveMarker
        let descriptor = FetchDescriptor<Thing>(predicate: #Predicate { $0.sourceRef == marker })
        guard let count = try? context.fetchCount(descriptor), count > 0 else { return 0 }
        let dropped = ((try? context.fetch(descriptor)) ?? []).filter(\.isLive)
        guard !dropped.isEmpty else { return 0 }
        SpotlightIndex.remove(ids: dropped.map(\.id))
        for thing in dropped { context.delete(thing) }
        _ = context.saveHonestly()
        return dropped.count
    }
}
