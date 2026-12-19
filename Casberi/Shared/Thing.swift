import Foundation
import SwiftData

/// The kind of a thing. Build brief §3 — v1 kinds; the schema leaves room for
/// the Alice kinds (job, run, output, skill) as load on this same model.
// `Sendable` is spelled HERE, not on the `AppEnum` extension in the app
// target's `ThingEntity.swift`, because a Sendable conformance must live in
// the type's own file — retroactively is a Swift 6 error (prd §855).
enum ThingKind: String, Codable, CaseIterable, Sendable {
    // v1 (Bob)
    case note, screenshot, chat, event, link, reminder, mail, file, voice
    // A person from Contacts — a search-only reference thing (2026-07-12): it
    // rides the corpus for lookup and the answer path, and stays out of the
    // feed so hundreds of names never bury the day's real captures.
    case contact
    // Alice load (declared now; unused until bridges prove writes)
    case job, run, output, skill
    // S10 — an agent's ask, waiting on the person. The thing IS the consent
    // surface: Approve/Deny are its verbs.
    case approval
    // Onchain — a wallet's activity lands as a thing (Zerion read bridge). A
    // swap, send, or receive is a discrete event, so it fits the feed; holdings
    // and portfolio value are synthesis, not things.
    case transaction
    // Shopping (2026-07-14) — a product you follow or watch: a gift card you
    // bought, a page you're watching for a price drop.
    // A discrete item with a price and a store, so it fits the feed like a link
    // does; its own kind gives shopping a bag glyph and a "Products" pile.
    case product
    // A home accessory's live state (a lock, a door, a sensor). RETIRED
    // 2026-09-04: the HomeKit bridge that produced these rows is gone (App
    // Review 2.5.1 — the entitlement requires a home-automation app, and
    // Casberi only ever read). The CASE STAYS: an enum case removed from a
    // persisted attribute cannot decode rows that a device still on an older
    // build, or the iCloud zone, may hand back — and `SyncReconcile.purgeRetired`
    // needs the corpus to keep parsing while it clears them.
    case accessory

    /// Set form for treemap cells ("Events" is the pile; "Event" is the thing).
    var typeTagPlural: String {
        switch self {
        case .mail, .voice: return typeTag          // uncountables stay
        default:            return typeTag + "s"
        }
    }

    /// The type tag assigned at ingestion (brief §3 — tags: type tags).
    var typeTag: String {
        switch self {
        case .note:       return "Note"
        case .screenshot: return "Screenshot"
        case .chat:       return "Chat"
        case .event:      return "Event"
        case .link:       return "Link"
        case .reminder:   return "Reminder"
        case .mail:       return "Mail"
        case .file:       return "File"
        case .voice:      return "Voice"
        case .job:        return "Job"
        case .run:        return "Run"
        case .output:     return "Output"
        case .skill:      return "Skill"
        case .approval:   return "Approval"
        case .transaction: return "Transaction"
        case .contact:    return "Contact"
        case .product:    return "Product"
        case .accessory:  return "Accessory"
        }
    }
}

/// Which corpus things surface (2026-07-12). Some sources live in the corpus
/// for search, Spotlight, the answer path AND their own room only — never as
/// All's rows, Home synthesis or a widget. Contacts is the first: a big address
/// book would bury the day's real captures. One rule, read by every surface
/// that shows the corpus, so a room-only source is declared in exactly one place.
///
/// It was search-only, with no room, until prd §818 (2026-09-18): a beta tester
/// connected Contacts and looked for it, and the one list that browsed it (the
/// address book, §690) was deleted. The room is the list; All stays clean.
enum Corpus {
    static let roomOnlySources: Set<String> = ["Contacts"]

    /// Sources that keep their STAMP but earn no chip and no room (user
    /// ruling 2026-08-02: "i say get rid of the you chip and room").
    ///
    /// "You" is the first, and for now the only one. It is `source`'s own
    /// default — the honest provenance of anything you captured yourself: the
    /// share sheet, a drop, a note — but it is not an app, and the strip is a
    /// row of apps. Three things made its room wrong rather than merely thin:
    ///
    ///   • **The rail already carries a person.** `AvatarDoor` renders
    ///     `person.crop.circle` for Settings at the head of the strip, and the
    ///     chip drew `person` (`KindGlyph`) a few slots along — one
    ///     silhouette, two meanings, on one rail. It read as "profile".
    ///   • **The room had no face and could not get one.** `FeedScreen`'s
    ///     `.you` shape is assigned and matched by nothing, so it fell through
    ///     to a plain list. §247 gave every room a hero; this room's contents
    ///     are a link, a note, a PDF and a dropped file — heterogeneous by
    ///     definition, which is the one thing a map can't be made of.
    ///   • **Nothing was reachable only there.** Unlike `roomOnlySources`
    ///     (hidden from the feed) or `bulkImportSources` (kept out of All),
    ///     every "You" thing already shows in All — so the room added scoping
    ///     and no reach, and scoping is already done better three ways: the
    ///     `.saved` mark, projects, and Find (§215).
    ///
    /// Deliberately NOT `roomOnlySources`: that hides a source from the feed
    /// altogether, and your own captures belong in All more than anything a
    /// bridge pours in. The stamp stays on the record too, where the sheet's
    /// spec table already reads "From — written by you" in plain words. This
    /// removes a ROOM, not a fact.
    /// "Contacts" joined 2026-09-24 (prd §916 amendment; retires §818's room):
    /// Apple's cards are not captures and have no room of their own — a
    /// connected book lands in Addresses under the face, and the connect
    /// toast says so. Still `roomOnlySources`, so they stay out of All.
    static let chiplessSources: Set<String> = ["You", "Contacts"]

    /// Sources whose SEAT left the catalog and whose rows are kept (prd §638,
    /// 2026-09-06 — the Markets category is deleted: "i want to get away from
    /// crypto bullshit but wallets and the other stuff in them are
    /// important"). Six, not seven: Stocktwits was listed here for one
    /// commit and came back under Wallet the same day (§638's amendment) —
    /// a stock is not the crypto the ruling was about.
    ///
    /// The bridge files stay in the tree for one release so a connected seat
    /// is not stranded — its rows still sync and still read in All — but the
    /// seat has no catalog entry, no chip, no room and no deep-link door.
    /// Declared HERE rather than derived from `BridgeCatalog` (which the
    /// share extension cannot see) so `earnsRoom` stays the one rule every
    /// surface reads; a source in this set and in the catalog at once would
    /// be a seat you can connect and never open, which `category-fold-selftest`
    /// refuses.
    static let retiredSources: Set<String> = [
        "Kalshi", "Polymarket", "GeckoTerminal", "Circle x402",
        "1Claw", "Open Food Facts",
        // OpenSea joined them 2026-09-06 (§638's second amendment) — it
        // survived the category's deletion by a day, then went for the same
        // reason the other six did.
        "OpenSea",
        // Stocktwits joined them 2026-09-29: its watched tickers moved into
        // Markets (`SourceRename.sweepStockWatches`) and its traders' takes
        // stopped landing (user: "combine it as part of tokens and call that
        // app 'markets'", the takes dropped).
        "Stocktwits",
        // Five seats left the catalogue 2026-10-01 — three devnets, Altana and
        // Reddit — and, unlike the ones above, their rows go too:
        // `SourceRename.sweepRetiredSeats` deletes them at every launch. Listed
        // here as well so a row that syncs in from a device on an older build
        // earns no chip or room before the next launch sweeps it. The two
        // devnets' earlier names (§629, §685) are here for the same reason.
        "Altana", "Base Vibenet", "Hegotá UTXO", "Hegotá Privacy", "Reddit",
        "Ethrex Hegot\u{00e1}", "Ethrex Privacy", "Hegota Devnet", "Privacy Devnet",
        // Three more the same way (prd §1049): Deals and Shopify followed
        // someone else's catalogue and nobody would use them; Cursor went
        // with them.
        "Deals", "Shopify", "Cursor",
        // Nostr the same way (2026-10-05, user: "remove nostr").
        "Nostr",
        // Farcaster the same way (prd §1110, user: "remove farcaster").
        "Farcaster",
        // Hegotá Frames the same way (prd §1206, user: "the reality is we
        // could drop frames today b/c nobody really uses it"), with its
        // name before §685's rename.
        "Hegotá Frames", "Frames Devnet",
        // Gnosis Pay the same way (prd §1318, user: "they are deprecating
        // it"); the card head it shared stays for the other onchain cards.
        "Gnosis Pay",
        // Markets the same way (prd §1529, user: "i do want to cut it"), with
        // the two names its rows were stored under before the renames.
        "Markets", "Tokens", "Dexscreener",
        // Aztec's testnet room the same way (prd §1688, user: "ok delete the
        // testnet room"); Aztec mainnet's rows are the Wallet's.
        "Aztec",
        // Lightning the same way (2026-11-09, user: "we can get rid of
        // Lightning"); Bitcoin on chain is the Wallet's and stays.
        "Lightning",
        // Logos the same way (2026-11-25, user: "retire the testnets
        // category and logos bc we aren't doing anything else with it
        // anymore"), and the Testnets category with it.
        "Logos",
        // The builders' scope (2026-12-05, user: "a wallet for builders who
        // use crypto"): thirteen apps left the catalogue the same way.
        "Apple Health", "Strava", "Garmin", "Apple Music", "Spotify", "Duolingo", "Kindle", "Readwise", "Raindrop", "Bankr", "Radicle", "Splits", "ETH Validators",
        // Money only (2026-12-19): every app that is not about money, swept
        // by `SourceRename.sweepRetiredSeats`.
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

    /// Sources whose SEAT WAS RENAMED, and the name it answers to now
    /// (prd §647, 2026-09-08).
    ///
    /// An offer's name is also its rows' `source` string, so renaming a seat
    /// strands every row landed under the old one: `BridgeCatalog.offer(forSource:)`
    /// answers nil, so the row resolves to NO SEAT — no category (its chip
    /// escapes the fold and sits in the dock as a bare circle beside a row of
    /// category words), no mark (`BridgeGlyph.symbol`'s `app` fallback, a blank
    /// rounded square), and the seat itself reads as disconnected on the Apps
    /// screen. Reported from a device exactly that way: *"there is a random tile
    /// in the nav bar. looks like ethers gegota and should be in the wallet
    /// room! icon missing too"*.
    ///
    /// **A ONE-SHOT MIGRATION CANNOT BE THE ANSWER, AND THAT IS THE WHOLE
    /// REASON THIS TABLE EXISTS.** §629's rename shipped as migration v9 in
    /// `RootShell` — a single pass over the corpus, gated on a `UserDefaults`
    /// version stamp, i.e. once per install. The store MIRRORS TO CLOUDKIT: a
    /// row landed on another device, or sitting in the iCloud zone unmerged,
    /// arrives whenever it arrives, and every one that lands after that stamp
    /// is written keeps the old name FOREVER — the migration has already run
    /// and will never run again. A second device still on an older build
    /// re-lands them indefinitely. So the migration was not merely incomplete;
    /// its shape could not be complete, because it answers a question about
    /// data that had not arrived yet.
    ///
    /// What replaces it is two layers, and both are needed:
    ///
    ///   • **Resolution is tolerant.** `canonicalSource` below folds an old name
    ///     onto its seat, and `BridgeCatalog.seatNameBySource` reads it — so a
    ///     row that arrives mid-session gets its category, its fold and its mark
    ///     on the frame it lands, with nothing having swept anything.
    ///   • **The corpus converges.** `SourceRename.sweep` runs at EVERY launch
    ///     off this same table (never a version stamp), so stragglers are
    ///     rewritten rather than merely rendered correctly. That matters because
    ///     a room is entered by `Thing.source` and a `source ==` comparison
    ///     against a seat's own identity — `FeedScreen`'s room heads, the venue
    ///     switcher's scopes — cannot be made tolerant without teaching every
    ///     one of them the alias.
    ///
    /// Declared HERE, beside `retiredSources`, for that table's own stated
    /// reason: the share extension cannot see `BridgeCatalog`, and a rename is
    /// the same KIND of fact — one rule about source strings, read by every
    /// surface. A key must NOT be a live offer name and every value MUST be
    /// one; `scripts/source-alias-audit.py` fails the build otherwise, because
    /// an alias pointing at nothing is the exact bug it exists to close, wearing
    /// a fix's clothes.
    ///
    /// ## Some renames moved the ref NAMESPACE too (prd §650, 2026-09-08)
    ///
    /// A seat's rows are keyed by a `sourceRef` in the seat's own namespace,
    /// and a rename that took the namespace with it leaves the row wrong in a
    /// SECOND way that the name alone does not describe. Converging only the
    /// source would land a row half-way — right seat, right room, right mark,
    /// and still invisible to every consumer that matches the ref exactly.
    /// So an entry may carry the prefix pair, and `SourceRename.sweep` rewrites
    /// both in the one pass.
    static let renamedSources: [String: Rename] = [
        // (prd §685's "Frames Devnet" → "Hegotá Frames" left with the seat,
        // prd §1206: both names are in `retiredSources`, and the retired
        // seats' sweep deletes their rows.)
        // Dexscreener → Tokens → Markets (prd §650, 2026-09-29) are gone with
        // Markets (prd §1529): all three names are in `droppedSources`, and
        // the retired seats' sweep deletes their rows.
        // The card seat takes the company's own name (prd §1564): "Privacy"
        // alone read as the word, beside Privacy Pools and the Privacy page.
        // Its key, seat id and ref namespace stay `privacy`.
        "Privacy": Rename(current: "Privacy.com"),
        // L2BEAT renamed itself ETHBEAT (2026-11-04, prd §1699). Its seat id,
        // ref namespace and defaults stay `l2beat`.
        "L2BEAT": Rename(current: "ETHBEAT"),
        // The product's name, not the company's (prd §1718, user: "0xBow is
        // the company and the product is Privacy Pools"). Rows always
        // carried `source: "Privacy Pools"`; this keeps anything stamped
        // with the old seat name resolving. Seat id, ref namespace and
        // defaults stay `privacypools`.
        "0xBow Privacy Pools": Rename(current: "Privacy Pools"),
    ]

    /// A renamed seat: what it answers to now, and — when the rename moved the
    /// rows' ref namespace as well — the `sourceRef` prefix pair.
    ///
    /// The pair is ONE optional value rather than two optional strings so that
    /// "both halves or neither" is a thing the type refuses to express wrongly,
    /// not a rule an audit has to police.
    struct Rename: Sendable {
        /// The seat's name today. MUST be a live `Offer(name:)` — check A.
        let current: String
        /// The rows' ref namespace, when it moved with the name. `nil` when
        /// only the name changed, which is the ordinary case.
        let refPrefix: RefPrefix?

        struct RefPrefix: Sendable {
            /// The namespace rows were keyed under before the rename. Must be
            /// written NOWHERE in the tree today — check I; aliasing a live
            /// namespace would rewrite rows that are already correct.
            let old: String
            /// The namespace they are keyed under now. Must be a namespace the
            /// tree really writes — check H.
            let current: String
        }

        init(current: String, refPrefix: RefPrefix? = nil) {
            self.current = current
            self.refPrefix = refPrefix
        }
    }

    /// The name a source answers to today. Identity for everything the table
    /// has never heard of, which is every source but the handful above.
    static func canonicalSource(_ source: String) -> String {
        renamedSources[source]?.current ?? source
    }

    /// Does this source get a chip in the strip, a room behind it, and a
    /// `casberi://feed/source/…` door pointing at it? Read by every surface
    /// that offers a source as a destination, so the answer is declared once.
    static func earnsRoom(_ source: String) -> Bool {
        !chiplessSources.contains(source) && !retiredSources.contains(source)
    }

    /// Sources that arrive in BULK from a file you exported yourself —
    /// thousands of things in one pass, dated across years (2026-07-31).
    ///
    /// They keep their own room and their source chip, unlike
    /// `roomOnlySources` above; what they must never do is enter the ALL
    /// feed, where a single import would bury every real capture the day it
    /// ran — the same failure the address-book rule exists to prevent, one
    /// step short of hiding the source entirely. All gets ONE receipt
    /// instead (`isImportReceipt`), and the room holds everything.
    static let bulkImportSources: Set<String> = ["Instagram", "Snapchat", "TikTok", "X", "Telegram"]

    /// Ref namespaces whose rows arrived LIVE, one at a time, even though
    /// their source is a bulk-import source (2026-08-23, prd §456).
    ///
    /// Telegram is the first seat with BOTH shapes under one source: you
    /// follow public channels (a drip of a few posts a day, exactly like
    /// Substack or YouTube) and you can also import a Desktop export
    /// (thousands of rows dated across years). The two want opposite things
    /// from the All feed, and `bulkImportSources` is per-SOURCE, so without
    /// this the seat has to pick one and be wrong about the other: either a
    /// followed channel is a strictly worse Substack whose posts only appear
    /// if you go looking for them, or one import buries every real capture the
    /// day it ran.
    ///
    /// The distinction is already written on every row — a followed post is
    /// `telegram:post:…`, an imported one is `telegram:chat:…` /
    /// `telegram:saved:…` — so it needs no new stored property and no CloudKit
    /// deploy, and it cannot drift from the truth the way a flag set at
    /// landing time could.
    ///
    /// **X joined on 2026-09-12 (prd §704), and its entry corrects a fact
    /// this doc stated as permanent.** The line above used to end "Instagram,
    /// Snapchat, TikTok and X have no live half to let through" — true when
    /// written and false since §701 gave X a live notifications door. The
    /// shape is Telegram's exactly: a notice arrives one at a time, a few a
    /// day, while an archive import lands fifteen years at once, and the two
    /// halves are already told apart by the ref namespace `XLiveNotifications`
    /// deliberately kept separate from the archive importer's. Without this a
    /// notification was kept out of All — so the one X row that IS news
    /// appeared only if you went looking for it — and, one consequence over,
    /// the thing sheet called it an archive row and wrote "From your X
    /// archive." under a notice that arrived four minutes ago.
    ///
    /// **Instagram joined on 2026-09-14 (prd §733)**, one day after §726 gave
    /// it a live door whose notices land under `ig-live:notif:` — and it was
    /// §704's miss a second time: the door shipped, the prefix never reached
    /// this set, and every notice was kept out of All and introduced as
    /// "From your Instagram archive."
    ///
    /// **TikTok joined the same day (prd §731)** with its Activity inbox,
    /// under `tiktok:live:notif:`. Snapchat has no live half.
    ///
    /// **Keyed by SOURCE, and that is the fix for a second, quieter miss.**
    /// `ImportRemoval.hasLiveHalf` used to infer the owner from the spelling
    /// (`prefix.hasPrefix(source.lowercased() + ":")`), which holds for
    /// `telegram:post:` and for nothing else: `x-live:` is not `x:` and
    /// `ig-live:` is not `instagram:`, so both seats took the SQL-count fast
    /// path and "Remove import" offered to remove live notices it then
    /// (correctly) stepped over. Renaming the namespaces into their source's
    /// family would have needed a rewrite of every landed, CloudKit-synced
    /// row; naming the owner here needs none.
    ///
    /// **Messages joined both seats (prd §1244)**: a conversation read off the
    /// live DM inbox lands under `x-live:dm:` / `ig-live:dm:`, never the
    /// export's `x:dm:` / `instagram:dm:`, so it reaches All and "Remove
    /// import" steps over it.
    static let liveRefPrefixesBySource: [String: Set<String>] = [
        // Your chats through TDLib (prd §1575), beside the followed channels.
        "Telegram": ["telegram:post:", "telegram:dm:"],
        // The Following timeline's posts (prd §1582) are live too.
        "X": ["x-live:notif:", "x-live:dm:", "x-live:post:"],
        "Instagram": ["ig-live:notif:", "ig-live:dm:"],
        "TikTok": ["tiktok:live:notif:"],
    ]

    /// Every live namespace, whatever its source — what `arrivedLive` reads.
    /// Derived, never spelled twice.
    static let liveRefPrefixes: Set<String> = Set(liveRefPrefixesBySource.values.joined())

    /// Did this row arrive live rather than out of an imported file?
    static func arrivedLive(_ thing: Thing) -> Bool {
        guard let ref = thing.sourceRef else { return false }
        return liveRefPrefixes.contains { ref.hasPrefix($0) }
    }

    /// Seats whose `.transaction` rows are a CARD PURCHASE — money you spent,
    /// stamped with a real `priceValue`/`priceCurrency` rather than a formatted
    /// substring inside a title (2026-08-06, prd §317).
    ///
    /// Declared once because two readers must agree about it: the "what did I
    /// spend?" ask and the money-flow composer's card leg. A wallet transfer is
    /// deliberately absent — it moves money without buying anything, and
    /// folding it in here would total a swap as shopping.
    ///
    /// **Membership is a data test, not a judgement about the seat**: a member
    /// lands `.transaction` rows carrying `priceValue` AND `priceCurrency`.
    /// Adding a seat that doesn't is worse than leaving it out — its rows would
    /// pass the source filter, then be dropped for want of a number, and the
    /// answer would state a total that silently excluded them.
    ///
    /// Two deliberate absences, each for its own reason:
    ///   · **Privacy.com** — a real card, and since 2026-08-06 its rows ARE
    ///     `.transaction` carrying a real `priceValue`/`priceCurrency` in USD,
    ///     so the old reason (an amount readable only by re-parsing the title)
    ///     is gone. What keeps it out now is that the arithmetic would be
    ///     WRONG rather than absent, which is worse: a RETURN is unmeasured —
    ///     the read filters `result=APPROVED` and the amount falls back from
    ///     `settled_amount` to `amount`, so a refund lands wearing its positive
    ///     authorization amount and reads as a purchase, while the card leg
    ///     subtracts only on a `Refund` tag Privacy doesn't carry — the trap
    ///     `KeptAskComposers.moneyFlow` names for Apple Wallet, which lands
    ///     refunds stamped positive and tagged. Measure a return with
    ///     `-privacyProbe` against a live key, then join.
    ///   · **Stripe** — `StripeRoomSource` documents why its amounts can't do
    ///     arithmetic either, and it wouldn't belong regardless: it reads
    ///     strangers paying you, not you paying anyone.
    ///
    /// **The REVENUE seats are out by definition, not by measurement**
    /// (2026-09-01, prd §558). Dodo Payments and Polar both land `.transaction`
    /// rows carrying a real `priceValue` AND `priceCurrency`, so both pass the
    /// data test above and the question of joining reads as open until it is
    /// answered here. It isn't open: Stripe's second reason governs all three —
    /// money ARRIVING is not money SPENT, and folding a Merchant of Record's
    /// takings into "what did I spend?" would answer that question with the
    /// opposite sign. A revenue seat's own figure belongs on its own room head
    /// (`DodoPaymentsRoom`), never in this set.
    /// **MetaMask Card was MISSING until 2026-09-21 (prd §868)** — §857 landed
    /// the seat, §858 gave it the shared room head, and neither joined it here.
    /// It passes the data test above outright (`.transaction` rows carrying a
    /// real `priceValue` and `priceCurrency`), so its absence was an omission
    /// rather than one of the reasoned exclusions below, and it failed the way
    /// this whole set exists to prevent: "what did I spend?" answered with a
    /// total that silently left a card out, and a money-flow card leg that did
    /// the same. Found while giving ether.fi Cash the same head — the third
    /// seat was in the set and the second was not.
    ///
    /// Gnosis Pay left the set with its seat (prd §1318).
    ///
    /// Plasma One (prd §1311) joins as an onchain card. Its rows are a
    /// DAY's settlement rather than a purchase, which every total here sums
    /// correctly — the money is the same money — and only a COUNT of them
    /// would be wrong, which is why its head counts days.
    static let cardSpendSources: Set<String> =
        ["Apple Wallet", "MetaMask Card", "ether.fi", "Plasma One"]

    /// The stable ref of a source's import receipt. Stable ON PURPOSE: a
    /// second import must UPDATE the one receipt rather than stack another,
    /// so All never accumulates a pile of "you imported" rows.
    static func importReceiptRef(source: String) -> String {
        "import:receipt:" + source.lowercased()
    }

    /// Does this thing belong in the unfiltered All feed? Everything does,
    /// except a bulk-import source's own things — and its receipt is the one
    /// exception to that exception.
    static func showsInAll(_ thing: Thing) -> Bool {
        guard bulkImportSources.contains(thing.source) else { return true }
        // A row this source received live is not part of the dump the rule
        // above exists to keep out (prd §456).
        if arrivedLive(thing) { return true }
        return isImportReceipt(thing)
    }

    /// Is this the app's own "you imported N things" row? It sits in the
    /// source's room as well as in All (see `ImportReceipt`), which makes it
    /// the one thing there that isn't something the person did — so every
    /// aggregate over a room excludes it: it would add a phantom day to a
    /// calendar year, and its `.note` body ("312 saved · 1,204 comments")
    /// would otherwise be read for topics alongside real writing.
    static func isImportReceipt(_ thing: Thing) -> Bool {
        guard bulkImportSources.contains(thing.source) else { return false }
        return thing.sourceRef == importReceiptRef(source: thing.source)
    }

    /// The things a surface (Feed, Home) should show — the corpus minus the
    /// room-only sources, except inside that source's own `room`.
    static func surfaced(_ things: [Thing], room: String? = nil) -> [Thing] {
        things.filter { !roomOnlySources.contains($0.source) || $0.source == room }
    }

    /// Is there ANY surfaced thing — without building the surfaced array.
    /// `surfaced(...).isEmpty` allocates a full filtered copy of the whole
    /// corpus just to ask a yes/no; the feed body did that twice per eval for
    /// its empty-state branch, on every one of the hundreds of context merges
    /// a cold CloudKit import fires (PERF 2026-07-29). `contains` short-
    /// circuits on the first surfaced thing — which, since search-only sources
    /// are rare, is almost always the very first element.
    static func hasSurfaced(_ things: [Thing], room: String? = nil) -> Bool {
        things.contains { !roomOnlySources.contains($0.source) || $0.source == room }
    }

    /// How many things exist, without materialising one — a SQL `COUNT`.
    ///
    /// One home for an expression that had grown five copies (2026-08-12).
    /// Two of them are load-bearing beyond tidiness: `FeedScreen` and
    /// `MainSurface` use this as the CHANGE SIGNAL their `.task(id:)` and
    /// `onChange(of:)` key on, because the obvious alternative — a bounded
    /// `@Query`'s `.count` — both materialises the fetch in its getter and,
    /// past the bound, stops changing at all. See `FeedScreen.corpusRevision`.
    static func count(in context: ModelContext) -> Int {
        (try? context.fetchCount(FetchDescriptor<Thing>())) ?? 0
    }
}

/// A mark on a thing. Things enter unmarked (`none`); inference proposes through
/// `suggested`, one tap admits. Build brief §3.
enum Mark: String, Codable, CaseIterable {
    case none, todo, doing, done, saved, suggested
}

/// Provenance travels with every thing (brief §3). For Bob most fields are nil;
/// for Alice `agent` / `run` / `machine` make "which agent broke the build" a
/// query (PRD S2).
struct Provenance: Codable, Hashable {
    var app: String
    var agent: String?
    var run: String?
    var machine: String?
}

/// A post referenced BY a thing — the cast it quotes, or the cast it replies
/// under (2026-07-16). One shape for both: a face, a handle, the words, and
/// the permalink a tap follows. Stored as a Codable value on the model, the
/// way `Provenance` is — a quote is one compound fact, not four loose columns.
///
/// `text` is the referenced post's FULL text, not a title line: the card that
/// renders it clamps at read time (a quote is context, so it shows a few lines
/// and stops), and clamping at ingest would throw away words the sheet may
/// later want.
struct SocialCard: Codable, Hashable, Identifiable {
    /// Computed, so it never enters the encoded form — the protocol ref when
    /// there is one, else whatever else distinguishes this card.
    var id: String { ref ?? url ?? "\(handle):\(text)" }

    var handle: String
    var text: String
    var avatarURL: String?
    /// The web permalink — what Open follows.
    var url: String?
    /// The PROTOCOL ref, in `Thing.sourceRef` form ("fc:<hash>",
    /// "bsky:<at-uri>") — what reading this post's own replies needs, so a tap
    /// can walk the thread in-app. The web permalink can't stand in: a
    /// Farcaster one carries only the first 10 characters of the hash.
    var ref: String? = nil
}

/// One part a bridge read, kept as a part (2026-08-12, prd §365).
///
/// It exists because of a pattern the Life sheets made impossible to ignore:
/// **every Life bridge joined its facts into a display string at ingest and
/// threw the parts away.** `ContactsIngest.line(for:)` produced
/// `"Designer · Studio · ana@studio.com"`; `HomeKitIngest.line(for:home:)`
/// produced `"Lock · Front door · Reachable"`; `ScheduleIngest.eventLine`
/// produced `"14:00 · Studio"`. A sheet handed one of those can only reprint
/// it — which is exactly why the thing sheets read like a database row printed
/// as a sentence, with not one character of it tappable.
///
/// Deliberately ONE field rather than a column per source. A `place`, a
/// `jobTitle`, a `roomName`, a `distanceMeters` and a `reachable` would be five
/// additive fields today and five more the next time a bridge lands something
/// structured — and every one of them is a CloudKit Production deploy before it
/// syncs (see `docs/cloudkit-deploy.md`). The parts share one shape: a short
/// label, a value, and what tapping it should do.
///
/// `action` is what keeps this from being the spec table it replaces. A row
/// that can only be read is `.none`; a phone number is `.call`; an address is
/// `.map`. The VIEW decides how to draw a kind, so the bridge never has to know
/// about `tel:` — and a fact whose action can't be honoured simply renders as a
/// fact, never as a control that does nothing (the §83 rule).
///
/// Encoded as one string per fact so it can ride a `[String]` — the same
/// additive array shape `tags`/`ocrTopics`/`wikilinks` already use, which
/// SwiftData infers with no migration stage. The separator is US (U+001F),
/// which no label, value or action can contain: it is not typeable, does not
/// survive a copy-paste, and is the standard answer to exactly this. A fact
/// that fails to decode is DROPPED rather than rendered half-read — a row
/// saying "Lock" with no label is worse than no row.
struct ThingFact: Hashable, Identifiable, Sendable {
    /// What tapping the fact does. `none` is the common case and the default:
    /// most facts are facts.
    enum Action: String, Sendable {
        case none, call, mail, map, web
        /// A number with a unit — drawn as a metric, never as a label/value
        /// row. A run's distance, not its location.
        case metric
        /// Live state (HomeKit's reachability) — drawn as a pill whose tone is
        /// the state, never as grey prose. `value` is the state's own word and
        /// `label` is what was checked.
        case state
        /// This moment has no clock: an all-day event.
        ///
        /// It is an ACTION rather than a `Thing` column because it is a
        /// display instruction and nothing else — EventKit reports an all-day
        /// event's start as midnight, so a reader with only the dates draws
        /// "00:00" and states a time nobody meant. `endAt` cannot carry the
        /// signal either: it is deliberately nil for these, since EventKit's
        /// end is the last instant of the final day and a range of
        /// "00:00 – 23:59" is the same wrong answer wearing two clocks.
        ///
        /// The forward-compat behaviour is the reason this shape is safe: a
        /// build that predates this case decodes it to `.none` (see
        /// `init(encoded:)`) and draws it as an ordinary fact row reading
        /// "When · All day", which is still true.
        case allDay
        /// A checklist item's reminder (prd §1022): `label` the item's
        /// words, `value` the reminder's identifier and its time
        /// (`NoteReminders`). Drawn at the item, never as a fact row.
        case reminder
        /// When a note of yours was last changed by hand (prd §1100): `value`
        /// ISO 8601, read by the note page's date line (`NoteEdits`), never
        /// drawn as a fact row.
        case edited
        /// Retired (prd §2064): a mailing list's key and its way out, on mail
        /// landed before Subscriptions for mail was deleted. Nothing writes or
        /// reads them; the cases stay so those facts are never drawn as rows.
        case list
        case unsubscribe
        /// One part of a card's day (prd §1311): `value` the settlement's
        /// `<tx>:<logIndex>`, so a day's row can take a second settlement
        /// without ever counting one twice (`PlasmaOneSettlement.newParts`).
        /// Never drawn as a fact row.
        case settlement
        /// What the read called the transaction a sent wallet leg belongs
        /// to, when it was not a plain send (prd §1330): `value` Zerion's
        /// operation type, "trade", "deposit", "execute". Read by Spending
        /// (`SpendingSource.operation(of:)`), never drawn as a fact row.
        case operation
        /// What a sent wallet leg's transaction cost in gas (prd §1476):
        /// `label` the network's name, `value` the fee in USD as a plain
        /// number. Read by Spending's Fees row (`SpendingSource.fee(of:)`),
        /// never drawn as a fact row.
        case fee
        /// A sent wallet leg that was a round-up's buy (prd §1523): `label`
        /// the token it bought, `value` the network it lands on. Read by
        /// Spending's Round-ups door (`SpendingSource.roundUp(of:)`), which
        /// also keeps it out of the total; never drawn as a fact row.
        case roundUp
        /// When each message of a conversation was sent (prd §1635): `value`
        /// epoch seconds, space-separated, aligned to the transcript's LAST
        /// lines (`LiveMessages.Merge.times`). Read by the chat's bubbles
        /// for their day and time stamps, never drawn as a fact row.
        case sent
        /// How many saw a channel post, as its page counted at the last read
        /// (prd §1637): `value` the page's own word ("1.63M"), never a number
        /// (`TelegramChannel` rule 7). Read by the post's views line, never
        /// drawn as a fact row.
        case views
        /// A channel's subscribers as its page counted them at the read that
        /// landed the post (prd §1637): `value` the page's word ("9.21M").
        /// Read by the channel's Earlier rows, never drawn as a fact row.
        case subscribers

        /// Kept on the thing for a reader elsewhere, never drawn as a label
        /// and value row (`FactRows` skips these).
        var isRowless: Bool {
            switch self {
            case .reminder, .edited, .list, .unsubscribe, .settlement, .operation, .fee, .roundUp,
                 .sent, .views, .subscribers: return true
            default: return false
            }
        }
    }

    var id: String { "\(label)\u{1F}\(value)" }

    /// Sentence case, one or two words ("Mobile", "Room", "Pace"). Never
    /// ALL-CAPS — the design law bans caps eyebrows and this is drawn as one.
    var label: String
    var value: String
    var action: Action = .none

    private static let sep = "\u{1F}"

    var encoded: String { [label, value, action.rawValue].joined(separator: Self.sep) }

    /// nil for anything that isn't exactly three non-empty-labelled parts.
    /// An unknown action decodes to `.none` rather than dropping the fact —
    /// a build that predates a new action should still show the words.
    init?(encoded: String) {
        let parts = encoded.components(separatedBy: Self.sep)
        guard parts.count == 3, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
        self.label = parts[0]
        self.value = parts[1]
        self.action = Action(rawValue: parts[2]) ?? .none
    }

    init(_ label: String, _ value: String, _ action: Action = .none) {
        self.label = label
        self.value = value
        self.action = action
    }
}

/// The one container. Notes, screenshots, chats, events, links — and later
/// jobs, runs, outputs, skills — all land here as a `Thing` (PRD S1).
///
/// CloudKit compatibility (M1): every stored property carries a default value
/// and no property is a `@Attribute(.unique)` — SwiftData's CloudKit mirroring
/// requires both (a unique constraint has no CloudKit equivalent; a defaultless
/// non-optional can't be reconciled). The custom `init` still sets everything;
/// the defaults exist for the schema, not for callers.
@Model
final class Thing {
    /// Local B-tree indexes on the columns the hot fetches sort and filter by
    /// (2026-09-01, perf spec P5.1). `#Index` is `@available(iOS 18, …)` and
    /// this target deploys to 18.0, so it needs no availability gate — checked
    /// against the SDK's own `SwiftData.swiftinterface`, not remembered.
    ///
    /// **This is not a schema migration and not a CloudKit ship.** An index
    /// declares no stored property, so it mints no `CD_*` field, needs no row
    /// in `docs/cloudkit-schema.ckdb`, and needs no `ThingSchemaVN` stage:
    /// `ThingSchemaVersioning`'s own rule names a rename, a type change, or a
    /// removed property whose data must move, and an index is none of the
    /// three. It is also NOT `#Unique`, which sits beside it in the API and IS
    /// banned under CloudKit mirroring (see the class doc above) — an index
    /// constrains nothing, it only tells SQLite where to look.
    ///
    /// Each one names the read it exists for:
    ///
    ///   · **`capturedAt`** — every room sorts on it, descending, as do both
    ///     `EmbeddingIndex` sweeps. Its absence is already on record as a
    ///     decision rather than an oversight: `AgentOpenCache` refused to page
    ///     its corpus walk because "`Thing.capturedAt` carries no index, so
    ///     every page would re-sort the whole table." This retroactively
    ///     legalises that paging.
    ///   · **`source, capturedAt`** — the compound is what a SOURCE room
    ///     actually asks (`WHERE source = ? ORDER BY capturedAt DESC`), which
    ///     one index answers in a single ordered walk instead of a filter and
    ///     then a sort. **There is deliberately NO standalone `source` index**:
    ///     a B-tree already serves an equality test on its LEADING column, so
    ///     the bare `source ==` reads — `MainSurface.newestPerSource`, once per
    ///     source seat, and `existingSourceRefs(_:source:)` — are covered by
    ///     this one. A second index on the same leading column would buy
    ///     nothing and still be paid for on every insert.
    ///   · **`sourceRef`** — the dedupe key, and the most-repeated lookup in
    ///     the app. `IngestSupport.existingSourceRefs` is called from 76 sites
    ///     and runs on every ingest pass of every bridge, and 32 more files
    ///     point-look-up a single `sourceRef == ref`. Every one of those was a
    ///     table scan.
    ///   · **`pinnedAt`** — the pinned room is `WHERE pinnedAt != nil ORDER BY
    ///     pinnedAt DESC` and is deliberately UNBOUNDED (a ceiling there could
    ///     hide a row you pinned on purpose), and `Pinboard.hasAny` asks the
    ///     same predicate on mount, foreground and arrival. Nearly every row is
    ///     nil, which is the shape an index answers best and a scan worst.
    ///
    /// **THE KNOWN COST, stated because it is real: an index is paid on every
    /// WRITE, and this app's writes arrive in bursts.** A bulk import lands
    /// thousands of rows in one afternoon through `ImportCommit` — a chunk is a
    /// commit — and every insert now maintains four B-trees instead of none.
    /// There is also a one-time build when an existing store first opens
    /// against this schema, which lands on a launch nobody chose.
    ///
    /// **Both costs are UNMEASURED on this host**, and so is the read win: no
    /// number here has been taken on real hardware in Release (perf spec P0).
    /// If an import or a launch gets slower, this is the first thing to A/B —
    /// interleaved, on a drained corpus, per the spec's method rule 2.
    #Index<Thing>([\.capturedAt], [\.source, \.capturedAt], [\.sourceRef], [\.pinnedAt])

    var id: UUID = UUID()
    var kind: ThingKind = ThingKind.note
    var title: String = ""
    var content: String = ""
    /// The app or surface the thing came from — "Calendar", "ChatGPT", "You".
    var source: String = "You"
    var createdAt: Date = Date.now
    var capturedAt: Date = Date.now
    var mark: Mark = Mark.none
    /// Type + project + user tags (brief §3). Project membership rides a tag.
    var tags: [String] = []
    var provenance: Provenance = Provenance(app: "You")
    /// Stable identifier in the source system (PHAsset id, message id, URL) —
    /// ingestion (and CloudKit merge) dedupes on it.
    var sourceRef: String? = nil
    /// Voice audio, stored by the model itself (externalStorage keeps the
    /// bytes beside the store, and CloudKit mirroring carries them as a
    /// CKAsset — the M1 sync half of voice notes).
    @Attribute(.externalStorage) var audio: Data? = nil
    /// A remote thumbnail for the feed row — a Pinterest pin's image, an Apple
    /// Music album cover — captured at ingest so the row shows it without a
    /// per-row LinkPresentation fetch
    /// (the detail sheet still does the full preview). Optional + default nil
    /// keeps CloudKit mirroring happy; it's set after init, so the initializer
    /// and its callers are untouched.
    var previewImageURL: String? = nil
    /// A screenshot's own picture, saved small into the corpus so the row
    /// survives the Photos original being deleted (2026-07-10) — the
    /// voice-audio pattern: externalStorage keeps the bytes beside the
    /// store, CloudKit mirrors them as a CKAsset. nil for everything else,
    /// and for screenshots from before this field until the heal sweep
    /// reaches them.
    @Attribute(.externalStorage) var previewImageData: Data? = nil
    /// The onchain address a Wallet transaction came from — lets a row say
    /// which watched wallet it belongs to when more than one is watched
    /// (2026-07-09). Optional + default nil keeps CloudKit mirroring happy;
    /// nil for every non-Wallet thing.
    var walletAddress: String? = nil
    /// The OTHER side of a Wallet transaction, lowercased hex (2026-07-15) — who
    /// it came from when received, where it went when sent. The title names this
    /// counterparty when it resolves to something (a watched wallet, a known
    /// contract, ENS, or a name the person gave it), but the raw hex was
    /// discarded after the title was written, so the thing sheet had nothing to
    /// bind a "name this address" verb to. Persisting it lets the person label a
    /// counterparty from the sheet (CounterpartyLabels), enriching future
    /// transfers. Optional + default nil keeps CloudKit mirroring happy; nil for
    /// native-coin transfers with no counterparty and every non-Wallet thing.
    var counterpartyAddress: String? = nil
    /// A Wallet transfer's direction as DATA — `"sent"` or `"received"`
    /// (2026-07-16). The stage (`TransferStage`) used to parse the verb back
    /// out of the title sentence; the title stays the display string, this is
    /// the fact it was built from. A raw string, not an enum, so an unknown
    /// future value from a newer synced device degrades to the title-parse
    /// fallback instead of failing the decode. Optional + default nil keeps
    /// CloudKit mirroring happy; nil for swaps and self-moves (two legs, no
    /// single direction), for every non-Wallet thing, and for transfers
    /// landed before this field — those keep parsing the title.
    var transferDirection: String? = nil
    /// The moved amount as the title leads with it — `"0.9962 ETH"` (just
    /// `"ETH"` when the value was unreadable, mirroring the title). Set
    /// beside `transferDirection`; same nils.
    var transferAmount: String? = nil
    /// The venue a Solana move rode (`"Jupiter"`) — a WHERE, not a who: the
    /// program that executed it, never a renameable counterparty (that clause
    /// lives in `transferCounterparty` and `counterpartyAddress`). nil for
    /// EVM transfers (their " on …" clause is the counterparty) and
    /// everything else.
    var transferVenue: String? = nil
    /// The counterparty's display name as the title carries it — `"Uniswap"`,
    /// `"Mom"`, a swap's router (2026-07-16). Exactly two writers, the same
    /// two that write the title's clause: ingest (the resolved name, nil when
    /// nameless) and the rename flow (`retitleWalletThings` sets this beside
    /// the rewritten title), so the field can never trail a rename. nil for
    /// every non-Wallet thing and for transfers landed before this field —
    /// those parse the title.
    var transferCounterparty: String? = nil
    /// What the moved amount was WORTH, in USD, at the moment it moved
    /// (2026-08-01) — the unit the flow band needs to put a 0.5 ETH receipt
    /// and a 300 USDC payment on one scale.
    ///
    /// Read, never computed: Zerion already prices every transfer leg it hands
    /// over (the request has always carried `currency=usd`) and the parser
    /// simply threw the number away. So this costs no extra request, and it is
    /// the price AT THE TIME rather than today's — repricing an old transfer
    /// at the current rate would quietly restate history every time the market
    /// moved.
    ///
    /// nil for: the Alchemy fallback arm (which carries no price at all), any
    /// token Zerion couldn't price, and every transfer landed before this
    /// field. `WalletFlow` counts those as unpriced and says so rather than
    /// treating them as zero. Optional + default nil keeps CloudKit mirroring
    /// happy and needs no migration (additive, per the schema-versioning rule).
    var transferUSD: Double? = nil
    /// The wallet safety signals on a landed transfer — a comma-joined SET,
    /// read through `securityFlags`/`hasSecurityFlag`, never compared as a
    /// whole string.
    ///
    /// `"poisoning"` (2026-07-20): an incoming transfer whose counterparty
    /// address fuzzily mimics one this wallet has actually sent to (same
    /// leading/trailing hex, different address), the address-poisoning scam's
    /// whole mechanism. `"symbol"` (2026-07-21, prd §160): the transferred
    /// token's SYMBOL is a confusable copy of a well-known one ("ÚЅDС" for
    /// USDC) — see `SymbolConfusables`. `"spam"` (2026-08-02): an OUTBOUND
    /// transfer of a token this wallet has never held and that nobody will
    /// price — a spam contract emitting `Transfer(you → attacker)` to buy
    /// itself a seat in your history; see `WalletSafety.flagFakeTransfer`.
    /// Any of the three, the thing still lands honestly as a transfer; a flag
    /// only adds the warning.
    ///
    /// It became a set the day the second flag existed: one transfer can be
    /// both a lookalike address AND a lookalike symbol, and a single-valued
    /// field would have silently dropped whichever arrived second.
    ///
    /// A raw string, not an enum, so an unknown future value from a newer
    /// synced device degrades to "no warning shown" instead of failing the
    /// decode. Optional + default nil keeps CloudKit mirroring happy; nil for
    /// every non-Wallet thing and for every transfer that isn't flagged.
    /// Stays a String rather than becoming an array because CHANGING this
    /// property's type is the breaking kind of change that would need a
    /// `ThingSchemaVN` stage; a comma-joined set needs none. (Adding a new
    /// optional property, like `spoofedSymbol` below, needs none either —
    /// SwiftData infers it. See `ThingSchemaVersioning`.)
    var securityFlag: String? = nil

    /// The offending symbol exactly as the chain reported it, recorded when
    /// the `"symbol"` flag is set (2026-07-21, prd §160).
    ///
    /// Stored rather than re-derived because ingest is the only place that
    /// holds GROUND TRUTH: it flags from the raw symbol string, while a
    /// surface can only re-scan the rendered title, where the symbol sits
    /// beside a counterparty name and a venue that may themselves be
    /// non-ASCII. Re-parsing prose to recover a fact we had in hand is how
    /// the warning ends up naming the wrong token. An additive optional needs
    /// no migration stage; the text scan survives only as the fallback for
    /// transfers that landed before this field existed.
    var spoofedSymbol: String? = nil

    /// The flags on this thing, split out of the stored string. Empty when
    /// nothing is flagged — so a caller never has to reason about nil.
    var securityFlags: [String] {
        (securityFlag ?? "").split(separator: ",").map(String.init).filter { !$0.isEmpty }
    }

    /// Whether ANY signal is present — the question the row badge and the
    /// sheet's warning stack ask. A non-nil-but-empty string reads as
    /// unflagged here, which is why surfaces ask this instead of `!= nil`.
    var isFlagged: Bool {
        // Answered WITHOUT building the array (prd §626). `securityFlags`
        // allocates a split, a map and a filter, and the row badge asks this
        // per row per body evaluation — on a corpus where almost nothing is
        // flagged, so almost every one of those allocations was to prove a
        // negative. `hasSecurityFlag` already had a nil fast path; this is the
        // same fast path for the "any at all" question.
        //
        // A non-nil string of only separators still reads UNFLAGGED, which is
        // the behaviour `securityFlags`' own `filter { !$0.isEmpty }` gives
        // and the reason surfaces ask this instead of `securityFlag != nil`.
        guard let flags = securityFlag else { return false }
        return flags.contains { $0 != "," }
    }

    /// Whether one named signal is present. Every surface asks this rather
    /// than comparing `securityFlag` to a literal — the comparison that was
    /// correct while exactly one flag existed and silently wrong after.
    /// Fast path first: this runs in feed row bodies, where the answer is
    /// almost always "nothing is flagged".
    func hasSecurityFlag(_ name: String) -> Bool {
        guard let raw = securityFlag, !raw.isEmpty else { return false }
        return raw.split(separator: ",").contains { $0 == name }
    }

    /// Adds a signal, idempotently. Order is insertion order and no surface
    /// depends on it; re-flagging never duplicates.
    func addSecurityFlag(_ name: String) {
        let current = securityFlags
        guard !current.contains(name) else { return }
        securityFlag = (current + [name]).joined(separator: ",")
    }

    /// Takes one signal back, leaving the others. nil once none is left, so
    /// `isFlagged` and every "nothing is flagged" fast path read it as clean.
    func removeSecurityFlag(_ name: String) {
        let current = securityFlags
        guard current.contains(name) else { return }
        let rest = current.filter { $0 != name }
        securityFlag = rest.isEmpty ? nil : rest.joined(separator: ",")
    }

    /// The account a social post came from — the Bluesky/Farcaster handle
    /// that authored it. When more than one account of a source is watched,
    /// the row leads with that author's avatar and names them, the way a
    /// Wallet row names which address it came from (2026-07-10). Optional +
    /// default nil keeps CloudKit mirroring happy; nil for everything else.
    var authorHandle: String? = nil
    /// The sender's mailbox, `mailbox@host`, for a mail row (prd §916
    /// amendment, 2026-09-24). `authorHandle` above is the DISPLAY name when
    /// the sender set one, so a row whose sender is "Jesse Pollak" held no
    /// address anywhere and its Email door was dead — and the Addresses
    /// index could not tell that sender from the contact card. Optional +
    /// default nil (CloudKit: an additive field, deployed per
    /// docs/cloudkit-deploy.md); nil for everything that is not mail.
    var authorEmail: String? = nil
    /// That author's avatar URL — loaded into the row's leading slot (as a
    /// circle) only when more than one account is watched. nil keeps the
    /// source glyph.
    var authorAvatarURL: String? = nil
    /// A face that has no public address, as bytes (prd §1660): a private
    /// Telegram group's or a person's with no public username, read off
    /// TDLib's `chat.photo.small` (160px). A file path would point nowhere
    /// on any other device; these bytes sync. `authorAvatarURL` wins when
    /// both are set. externalStorage, as every `Data` here; nil for
    /// everything that is not such a chat. CloudKit: an additive field,
    /// deployed per docs/cloudkit-deploy.md before a release.
    @Attribute(.externalStorage) var authorAvatarData: Data? = nil
    /// A sentence-embedding vector of the thing's title+body, packed as Float32
    /// bytes — the on-device semantic index (2026-07-12), so the answer path can
    /// retrieve by MEANING, not just shared words. Derived by a lazy foreground
    /// sweep (`EmbeddingIndex`), never at the capture sites, so every bridge,
    /// CloudKit-synced thing, and the pre-existing corpus gets embedded alike.
    /// externalStorage (2026-07-15, reversed from the original inline choice):
    /// every `@Query` on `Thing` — including Home/Feed, which never read this
    /// field — was hydrating this ~2KB blob on EVERY row, because SwiftData
    /// eagerly loads inline attributes. That made it the single biggest
    /// amplifier of launch/recompose cost as the corpus grows. Retrieval
    /// (`EmbeddingIndex`, capped at 2000 things) now pays a per-thing file
    /// read instead — worse in isolation, but it only runs on an Ask, not on
    /// every Home/Feed paint. Optional + default nil keeps CloudKit mirroring
    /// happy and marks a thing as not-yet-indexed; an empty `Data` means
    /// "indexed, but unembeddable".
    @Attribute(.externalStorage) var embedding: Data? = nil

    /// Extracted supplementary text for RETRIEVAL ONLY (2026-07-15) — a saved
    /// link's readable article body, or the substance a thin title can't carry.
    /// Never shown as a tag, a title, or a feed row; read only by
    /// `EmbeddingIndex.indexText` (so the vector reflects what a thing is
    /// ABOUT), the retriever's content scan, and `answerSnippet` (so the model
    /// sees the substance, not just the title). `content` still holds the
    /// thing's own bytes — a link's URL, a note's text — so open/route logic is
    /// untouched. Setting this clears `embedding` so the sweep re-indexes on the
    /// richer text. Optional + default nil keeps CloudKit mirroring happy; nil
    /// until an enrichment pass reaches the thing.
    var enrichedText: String? = nil

    /// The SOURCE's own abstract, display-safe (2026-07-22) — an RSS/Atom
    /// item's `<summary>`, a Todoist task's description, a Linear issue's
    /// description, a Raindrop excerpt, a Readwise note. Deliberately NOT
    /// `enrichedText`: that field is text WE extracted by scraping, which is
    /// why it is retrieval-only by ruling (2026-07-15) and why
    /// `GitHubReleaseContent` re-fetches live rather than render it. This is
    /// text the source AUTHORED and handed us in its own payload — the thing a
    /// feed reader shows under the headline — so it is first-class display
    /// copy. `content` still holds the thing's own bytes (a link's URL), so
    /// open/route logic is untouched. Feeds retrieval too, via
    /// `EmbeddingIndex.indexText`. Optional + default nil: purely additive, so
    /// SwiftData infers it and no migration stage is needed.
    var summary: String? = nil

    /// A reminder's own due date, structured (2026-07-14) — the deadline the
    /// "Coming up" lane sorts on. A reminder's `capturedAt` is its CREATION
    /// time, so its deadline can't ride that field; events carry their deadline
    /// as `capturedAt` (the start) and leave this nil. Set after init by
    /// `ScheduleIngest.connectReminders` from `dueDateComponents`; nil for a
    /// reminder with no due date. A 1Claw grant's `expires_at` lands here too
    /// (a real structured deadline); other things leave it nil. Optional +
    /// default nil keeps CloudKit mirroring happy.
    var dueAt: Date? = nil

    /// When a moment ENDS (2026-08-12, prd §365) — an event's end, a booking's,
    /// a workout's. The one fact the Life sheets genuinely did not have.
    ///
    /// An event has carried its START as `capturedAt` since `ScheduleIngest`
    /// shipped, and `dueAt` is documented as a reminder's field, so a duration
    /// was never computable: the sheet could say "14:00" and nothing else. Not
    /// a cosmetic gap — "14:00 – 15:00 · 1 hr" is most of what a calendar entry
    /// IS, and the old `eventLine` string could not carry it because EventKit's
    /// `endDate` was never read.
    ///
    /// Set only from a real end. An all-day event leaves it nil (its end is a
    /// calendar convention, not a moment, and rendering "00:00" would be a
    /// confident wrong answer); so does anything whose duration we would have to
    /// invent. A reader shows a range only when this is present — never a start
    /// plus a guess. Optional + default nil keeps CloudKit mirroring happy.
    var endAt: Date? = nil

    /// The parts a bridge read, kept as parts rather than joined into one
    /// display string (2026-08-12, prd §365) — see `ThingFact` above for the
    /// whole reasoning, which is the reason this field exists at all.
    ///
    /// ORDER IS THE BRIDGE'S and readers must preserve it: a contact's mobile
    /// before its email is that bridge saying which one you reach for first,
    /// and re-sorting alphabetically in a view would throw away the only
    /// ranking anybody has. Empty for every thing whose source has nothing
    /// structured to say, which is most of the corpus.
    ///
    /// An additive array field like `tags`/`ocrTopics` — SwiftData infers it,
    /// no migration stage (see `ThingSchemaVersioning`).
    var facts: [String] = []

    /// `facts`, decoded, in the bridge's own order. Undecodable entries are
    /// dropped (see `ThingFact.init(encoded:)`). Every reader goes through
    /// this rather than parsing the strings itself, so the encoding has exactly
    /// one implementation to get wrong.
    var factList: [ThingFact] { facts.compactMap(ThingFact.init(encoded:)) }

    /// When a token approval was actually GRANTED on chain (2026-07-31) — the
    /// fact the Worth-a-look tray states as "Granted Mar 2024", which is what
    /// turns a live approval from a notice into a decision: a two-year-old
    /// forgotten unlimited grant is exactly what Revoke.cash exists for, while
    /// one made this morning is probably you.
    ///
    /// It exists as its own field rather than reading `capturedAt` because
    /// `capturedAt` cannot carry this honestly. `WalletApprovals` stamps the
    /// block's real time when it can read it and falls back to `.now` when it
    /// can't — fine when the date only drives sort order, but a fallback
    /// rendered as a sentence would say "Granted today" about a grant from
    /// years ago, understating the age of exactly the approvals that most
    /// deserve attention. So this is set ONLY from a real block timestamp and
    /// left nil otherwise; the tray states an age only when one is known, and
    /// approvals landed before this field existed stay silent rather than
    /// guessing. Optional + default nil keeps CloudKit mirroring happy.
    var grantedAt: Date? = nil

    /// When a screenshot's text was last read off its pixels (Vision OCR,
    /// prd §67 goal ⑤) — set even when no text was found, so text-less
    /// screenshots aren't re-read on every heal pass. nil = not yet tried.
    /// Optional + default nil keeps CloudKit mirroring happy.
    var ocrAt: Date? = nil

    /// The salient terms/names OCR lifted off a screenshot (2026-07-30) — the
    /// cells the Photos feed's "What you screenshot" treemap counts, replacing
    /// the generic capture-year heatmap. Each is a phrase that LITERALLY
    /// appears in the pixels (the honesty rule — a domain the shot shows, an
    /// organization/place/person NLTagger names), never an invented category;
    /// `ScreenshotTopics.terms` derives them from `content`, deterministically,
    /// off the model. The whole point of a screenshot is its text, so this
    /// answers "what are my screenshots ABOUT" where `ocrAt`'s heatmap only
    /// answered "when did I take them". Empty for every non-screenshot thing,
    /// for a text-less shot, and until `topicsAt` is stamped. An additive
    /// array field like `wikilinks`/`imageURLs` — SwiftData infers it, no
    /// migration stage (see `ThingSchemaVersioning`).
    var ocrTopics: [String] = []

    /// When `ocrTopics` was last extracted — set even when extraction found
    /// nothing (a text-less or term-less shot), so the backfill sweep never
    /// re-reads it, exactly the way `ocrAt` guards the OCR pass. nil = not yet
    /// tried. Optional + default nil keeps CloudKit mirroring happy.
    var topicsAt: Date? = nil

    /// A watched token's USD price the moment it was watched (2026-07-14) —
    /// the anchor for "since you watched": a number no market site can show,
    /// known locally and never back-filled. Set only by TokenWatch.add;
    /// `capturedAt` is the matching WHEN. Optional + default nil keeps
    /// CloudKit mirroring happy; nil for everything else (and for tokens
    /// watched before this field).
    var watchPriceUsd: Double? = nil

    /// A starred repo's stargazer count the moment it was starred (2026-07-14)
    /// — the anchor for "since you starred": a number GitHub itself won't show
    /// you, known locally and never back-filled. Set only by the GitHub Stars
    /// ingest; `capturedAt` is the matching WHEN. Optional + default nil keeps
    /// CloudKit mirroring happy; nil for everything else (and for stars saved
    /// before this field).
    var starCount: Int? = nil

    /// A repo's primary language ("Swift", "Rust") — carried on GitHub star and
    /// watched-repo things so the row can wear the language's canonical color.
    /// Optional + default nil keeps CloudKit mirroring happy; nil for
    /// everything else.
    var repoLanguage: String? = nil

    /// A number of money, in `priceCurrency` (2026-07-14). The row shows a
    /// formatted price in its title; this is the comparable value.
    ///
    /// **It carries three different tenses, and summing across them is wrong.**
    /// The doc used to say "nil for every non-product thing", which stopped
    /// being true the day the card seats landed:
    ///   · a PRODUCT price is CURRENT and re-checkable — the anchor that lets a
    ///     later pass say "dropped $40" (the pasted-product parser);
    ///   · a TRANSACTION amount is FINAL — what you were charged, and the only
    ///     tense `Corpus.cardSpendSources` may do arithmetic over;
    ///   · a SNAPSHOT is true only at `capturedAt` — a trending token's price
    ///     (GeckoTerminal, 2026-08-06), which must never paint as live. It is
    ///     safe there only because nothing draws `priceValue` on a `.link`
    ///     kind, and the sheet's own chart answers "what's it worth now".
    /// Optional + default nil keeps CloudKit mirroring happy; nil when the
    /// source quotes no number.
    var priceValue: Double? = nil
    /// The ISO 4217 code (`USD`, `GBP`) `priceValue` is denominated in — so a
    /// re-formatted price never guesses the currency. nil when unknown.
    var priceCurrency: String? = nil

    // MARK: - Social posts (2026-07-16)

    /// A post's FULL text — the cast/post exactly as written (2026-07-16). The
    /// `title` is still the one-line 80-char clamp every row and search reads,
    /// and `content` still holds the web permalink (so Open/Share/route logic
    /// is untouched) — but a post longer than its title used to be
    /// unrecoverable: the sheet rendered `content`, i.e. a URL string, and the
    /// words were simply gone from the app. This carries them. nil for every
    /// non-social thing, and for posts landed before this field (the refresh
    /// backfills the ones still in the page).
    var postText: String? = nil

    /// WHY a social post is here, when it isn't simply "an account you watch
    /// posted it": `"liked"` (they liked it — the save verb) or `"mention"`
    /// (it names them). nil = authored by a watched account, the plain case.
    /// A raw string, not an enum, so an unknown future value from a synced
    /// device degrades to "no marker" instead of failing the decode.
    var socialContext: String? = nil

    /// The channel/feed a post arrived through — a Farcaster channel name
    /// (`design`) or a Bluesky custom feed's display name. Orthogonal to
    /// `socialContext`: a mention can arrive in a channel. nil when the post
    /// came from an account directly.
    var channelName: String? = nil

    /// A post's engagement at LAST SYNC (2026-07-16) — what the network's own
    /// public API reported, never derived or estimated. These go stale between
    /// syncs, which is why the sheet states them as a quiet line and not a live
    /// number. nil (not 0) when the source didn't report it: a zero means "none",
    /// an absent value means "we don't know", and the honesty rule needs those
    /// to stay different.
    var likeCount: Int? = nil
    var repostCount: Int? = nil
    var replyCount: Int? = nil

    /// How many messages a landed CONVERSATION really holds (2026-07-31). Its
    /// whole reason to exist is that `content` is a clamped transcript — the
    /// Snapchat importer keeps the newest `lineCap` lines inside a byte
    /// ceiling — so counting the lines a row stores would rank a decade-long
    /// friendship level with a week-old one. This is stamped at import from
    /// the FULL parse, before the clamp, which is the only place the true
    /// number is ever in hand. nil (not 0) when the source didn't say, the
    /// same distinction the engagement counts above keep. Additive optional —
    /// SwiftData infers it, no migration stage.
    var messageCount: Int? = nil

    /// The post this one QUOTES — both networks' signature form, dropped at
    /// ingest until now (a quote-post read as a bare, contextless line).
    var quote: SocialCard? = nil

    /// The post this one REPLIES under — so the sheet can say "Replying to
    /// @…" and a landed mention (usually a reply) carries the thing it
    /// answers. nil for a top-level post.
    var parent: SocialCard? = nil

    /// EVERY image the post carries, in order (2026-07-16). `previewImageURL`
    /// stays the row's single 26pt thumb (the band's rhythm holds); this is
    /// what the sheet lays out, so a four-photo post stops losing three of
    /// them. Empty for a text-only post and for everything non-social.
    var imageURLs: [String] = []

    // MARK: - Feed-follow delight (2026-07-28, FeedFollowMoments.swift)

    /// A feed item's actual human author — distinct from `authorHandle`,
    /// which every feed-follow bridge (Substack/YouTube/Podcasts) already uses
    /// for the FEED's own identity (the channel/publication `FeedLeaderboard`
    /// groups by). Since 2026-08-06 an RSS/Substack item fills it from
    /// `<dc:creator>` or an Atom `<author><name>` — so a multi-author
    /// publication no longer collapses onto the publication's own name. An
    /// author that merely repeats the feed's name is dropped rather than
    /// stored. nil when the feed names nobody, and for posts landed before
    /// this field.
    var postAuthor: String? = nil

    /// A second URL a row carries beside its own permalink — a podcast
    /// episode's `<enclosure>` audio URL (2026-08-06), the episode itself,
    /// which the feed states and nothing else stores; a TikTok row's video, a
    /// meeting URL, a memory's download. nil when the row carries none.
    var externalLink: String? = nil

    // MARK: - Mail (2026-09-15, prd §735)

    /// The RFC 5322 `Message-ID` of a mail thing, bare (no angle brackets) —
    /// what the sheet's "From — in your inbox" row presses through to.
    ///
    /// The IMAP `UID` in `sourceRef` is a number local to one mailbox on one
    /// server: it dedupes, it reconciles, and it means nothing to Mail or to
    /// Gmail. The `Message-ID` is the message's identity everywhere, it rides
    /// the same `ENVELOPE` the subject does (RFC 3501 §7.4.2, field 10), and
    /// `IMAPClient` has parsed it since 2026-08-06 and thrown it away. This is
    /// where it stops being thrown away.
    ///
    /// Stored NORMALIZED (`MailLocation.normalizedID`), so a row either holds
    /// something that can build a door or holds nil — never a `NIL` atom or a
    /// truncated envelope wearing the shape of an address. nil for every
    /// non-mail thing, and for mail landed before this existed until the next
    /// refresh sees its UID again (`MailIngest.refresh` backfills the window
    /// it already fetched, at no extra request).
    var mailMessageID: String? = nil

    // MARK: - Notes delight (2026-07-28, NoteLinks.swift)

    /// An Obsidian note's own `[[wikilink]]` targets, captured at ingest
    /// against the FULL markdown body — before `ObsidianIngest`'s 300-char
    /// `content` clamp, so a link past that point isn't lost. Plain target
    /// titles, exactly as the vault spells them (an alias after `|` and a
    /// heading after `#` are both stripped — see `NoteLinks.extract`).
    /// Resolved against other landed notes at SHEET-OPEN time, never
    /// persisted as a Thing reference: a target may not have synced yet, or
    /// may never exist, and the vault is the only source of truth for
    /// whether it does. Empty for every non-Obsidian thing.
    var wikilinks: [String] = []

    /// A watched prediction market's settled answer (2026-07-28) — nil while
    /// the market is live, true/false once it resolved. Distinct from
    /// `dueAt` passing: a market can close without resolving (arbitration),
    /// and only an explicit settlement signal from the exchange sets this.
    /// Once set the row is a RECORD, not a watch — `PredictionPulse` stops
    /// refetching it and the watchlist stops counting it as live, so a
    /// year-old list isn't mostly dead markets. nil for everything else.
    var marketResolvedYes: Bool? = nil

    /// What a row can REACH, detected once from this thing's own text and
    /// stored (PERF 2026-08-01, prd §260) — a `tel:` URL and a maps
    /// destination, or nil when the text holds neither.
    ///
    /// These exist because detection is a property of the CONTENT, not of the
    /// render, and it was being paid as if it were the latter. Every feed row
    /// attaches a `.contextMenu`, whose builder is non-escaping and therefore
    /// runs at body-build time for EVERY row on EVERY render; it called
    /// `VerbDerivation.verbs(for:)`, which faulted the heavy `content` column
    /// and ran two `NSDataDetector` passes (address + phone) over the full
    /// text. A profile of a swipe put that at ~21% of all busy main-thread
    /// time — the single largest cost, and per-row rather than per-corpus,
    /// which is why the lag was even across rooms rather than concentrated in
    /// a big one.
    ///
    /// Stored as `String`, not `URL`: these are CheckingType results rebuilt
    /// into schemes we construct ourselves, and a String keeps the column
    /// trivially lightweight for `propertiesToFetch`.
    var detectedTel: String? = nil
    var detectedPlace: String? = nil
    /// The mailto: compose URL, detected from the same text (added 2026-08-01,
    /// prd §262). It was left computing per row by §260 because it is a regex
    /// rather than an `NSDataDetector` and looked cheap next to the other two;
    /// a Time Profiler trace of the real device measured it at **7% of all
    /// main-thread samples** — the same mistake as its two siblings, in the one
    /// function that was judged rather than measured.
    var detectedMailto: String? = nil
    /// Which detection PASS stamped this row (prd §262). `detectedAt` answers
    /// "has it been scanned", which is not enough the moment the scan learns a
    /// new field — every already-stamped row would keep the old answer forever,
    /// which is exactly what happened when `detectedMailto` joined. Bumping
    /// `VerbDetection.version` re-enrols the whole corpus in the bounded sweep
    /// without a migration or a mass write.
    var detectionVersion: Int? = nil
    /// When detection last ran. Distinct from both fields being nil, which is
    /// the common and legitimate answer ("this text holds no phone or
    /// address") — without this marker every such thing would be re-scanned
    /// forever, which is the cost this exists to remove. See
    /// `VerbDetection.backfill`.
    var detectedAt: Date? = nil

    // MARK: - Pinned (2026-08-10)

    /// When YOU pinned this thing — the app's one editorial verb over its own
    /// corpus, and the only field here a person writes directly.
    ///
    /// **Why not `Mark.saved`,** which already exists and looks free: `mark` is
    /// owned by the task bridges. Linear, GitHub, Trello and Jira all write it
    /// from their own state (`thing.mark = now.mark` on every reconcile), so
    /// pinning an issue would overwrite its state and the next sync would
    /// silently unpin it. A pin has to be a field nothing else touches.
    ///
    /// **Why a date and not a `Bool`:** the pinned room is a LIST, and a list
    /// needs an order. Pin order is when you acted, which is the whole
    /// difference between this room and every other one in the app — every
    /// other room sorts on `capturedAt`, i.e. when the thing happened. A Bool
    /// would leave the list sorted by the corpus's clock rather than yours.
    ///
    /// nil = not pinned, which is almost every row. Additive optional, so
    /// SwiftData infers it with no migration stage — but it IS a new CloudKit
    /// field, so it ships only once `CD_pinnedAt` is deployed to Production
    /// (see docs/cloudkit-deploy.md). Unpinning writes nil; nothing about a
    /// pin is permanent to the person, only the column is permanent to iCloud.
    ///
    /// **Unread since prd §1175 deleted Pin.** Nothing reads or writes it;
    /// it stays because CloudKit cannot drop a deployed field, and removing
    /// a stored property is a breaking schema change (`ThingSchemaVersioning`).
    var pinnedAt: Date? = nil

    // MARK: - Filed (2026-09-29)

    /// The Notes room folder YOU filed this thing in (prd §980), by name —
    /// a pin and a note alike, one folder at most.
    ///
    /// **Why not a tag:** `tags` is written by the bridges (`thing.tags = …`
    /// on a reconcile, Apple Wallet's and others), so a folder carried there
    /// would fall out of a pinned row on its next sync — `pinnedAt`'s reason
    /// against `mark`, one field over. **Why the name and not an id:** the
    /// folder list rides the key-value mirror and the row rides CloudKit, two
    /// channels that land in either order; a name reads on a device that has
    /// not heard of the folder yet, and an id would read as nothing.
    ///
    /// nil = not filed. Additive optional, so no migration stage — but a new
    /// CloudKit field: it ships only once `CD_folder` is deployed to
    /// Production (docs/cloudkit-deploy.md).
    var folder: String? = nil

    init(
        id: UUID = UUID(),
        kind: ThingKind,
        title: String,
        content: String = "",
        source: String,
        createdAt: Date = .now,
        capturedAt: Date = .now,
        mark: Mark = .none,
        tags: [String] = [],
        provenance: Provenance? = nil,
        sourceRef: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.content = content
        self.source = source
        self.createdAt = createdAt
        self.capturedAt = capturedAt
        self.mark = mark
        // The type tag is always present; caller-supplied tags follow.
        self.tags = ([kind.typeTag] + tags).reduced()
        self.provenance = provenance ?? Provenance(app: source)
        self.sourceRef = sourceRef
    }
}

extension Array where Element == String {
    /// De-dupes case-insensitively while preserving first-seen order.
    func reduced() -> [String] {
        var seen = Set<String>()
        return filter { seen.insert($0.lowercased()).inserted }
    }
}
