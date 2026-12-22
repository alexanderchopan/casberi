import Foundation
import SwiftData

/// The token bridges (2026-07-07) — GitHub, Todoist and the rest.
/// Each of these apps hands its users a personal access token in settings;
/// pasting it here is the sanctioned client-side way in — no OAuth server,
/// no secrets of ours to hold. The token goes to the Keychain (TokenVault)
/// and every fetch goes straight from this iPhone to the app's own API.
enum TokenBridge: String, CaseIterable, Identifiable {
    case bitrefill = "Bitrefill"
    case privacy  = "Privacy.com"
    /// Wise (2026-09-16, prd §778) — the multi-currency account, over a
    /// personal API token the person mints read-only in their own settings.
    /// Its sweep is its own because the credential is a token PLUS a resolved
    /// profile id (`WiseAuth.configured`), and because a transfer's status
    /// changes after it lands. See `WiseAuth`.
    case wise     = "Wise"
    /// SimpleFIN (2026-11-02, prd §1663) — the person's banks and cards,
    /// through a SimpleFIN Bridge subscription they pay for themselves. The
    /// "token" is a one-time Setup Token the screen CLAIMS for an Access URL,
    /// and the bridge caps reads at about 24 a day, so its sweep and screen
    /// are its own. See `SimpleFINAuth`.
    case simplefin = "SimpleFIN"
    case stripe   = "Stripe"
    /// Polar (2026-08-30) — a developer-first Merchant of Record, Stripe's
    /// doctrine exactly (see `PolarAccount`'s type doc): only money whose
    /// MOVEMENT is the news lands, never an individual payment. Grouped
    /// **Work**, deliberately not Wallet like `dodoPayments` below — the
    /// group follows the BEHAVIOR (alarms rarely vs. lands every payment),
    /// not the category.
    case polar    = "Polar"
    /// A Merchant-of-Record payment processor — the "Stripe alternative"
    /// indie/AI-first products bill through. See `DodoPaymentsAccount`'s type
    /// doc for why this bridge lands every payment (unlike Stripe's own
    /// tally-avoidance rule) and why it diffs a window rather than following
    /// a cursor.
    case dodoPayments = "Dodo Payments"
    /// The only bridge here that takes THREE credentials and signs its own
    /// requests — see `ASCAuth`. It rides `TokenBridge` for the vault slot and
    /// the seat id, and routes to its own `Destination`.
    case appStoreConnect = "App Store Connect"

    var id: String { rawValue }

    /// BridgeStore id, and the connected-strip route.
    var bridgeID: String {
        switch self {
        case .bitrefill: "bitrefill"
        case .privacy:  "privacy"
        case .wise:     "wise"
        case .simplefin: "simplefin"
        case .stripe:   "stripe"
        case .polar:    "polar"
        case .dodoPayments: "dodopayments"
        case .appStoreConnect: "appstoreconnect"
        }
    }

    var tokenKey: String { "token.\(bridgeID)" }
    var connected: Bool { credential != nil }

    /// What every read sends: the pasted key.
    var credential: String? { TokenVault.get(tokenKey) }

    /// Step one, as a door instead of a sentence (prd §218, 2026-07-25).
    ///
    /// Every one of these screens used to open with "Open &lt;url&gt;…" set in
    /// body text — an instruction to do something the app was perfectly able
    /// to do for you, and which you then retyped into Safari by hand. It's now
    /// the screen's one filled slab, and `steps` below picks up from step two.
    /// The URL is the page the copy already named, never a guess: each was
    /// checked live 2026-07-25 (`bitrefill.com` answers curl with a 403 from
    /// its bot filter, not a 404 — it's the address its own docs give).
    var setupURL: URL? {
        switch self {
        case .bitrefill: URL(string: "https://www.bitrefill.com/account/developers")
        case .privacy:   URL(string: "https://app.privacy.com/account")
        // Wise's settings ROOT, not a per-tab path: the API-tokens page
        // sits behind "Integrations and tools" and its URL has moved at
        // least once, so the step below names the tab (Dodo Payments'
        // reasoning — a door that 404s is worse than one that needs a
        // click).
        case .wise:      URL(string: "https://wise.com/settings/")
        // The API-keys page itself: the step below only has to name the scope.
        // The bridge's own "create" page: where a Setup Token is made, and
        // where a person with no subscription is asked for one first.
        case .simplefin: URL(string: SimpleFINShape.createURL)
        case .stripe:    URL(string: "https://dashboard.stripe.com/apikeys")
        // Polar's own redirect helper — resolves to the signed-in org's
        // settings without needing that org's slug, which isn't known until
        // after a token exists. The token itself lives under a "Developers"
        // section on that page (named in the step below).
        case .polar:     URL(string: "https://polar.sh/to/dashboard/settings")
        // The dashboard ROOT, deliberately: no per-tab path is
        // confirmed (the docs describe "Developer → API Keys" in prose, never
        // a URL), and a door that 404s is worse than one that needs a tab
        // click — the step below names the tab to look for.
        case .dodoPayments: URL(string: "https://app.dodopayments.com")
        // The Integrations tab, which is where the key, the key ID and the
        // issuer ID all live on one page — the three things this screen asks
        // for, in the order it asks for them.
        case .appStoreConnect:
            URL(string: "https://appstoreconnect.apple.com/access/integrations/api")
        }
    }

    /// The door's VERB — what you're going to get, in words short enough that
    /// no translation wraps them. This replaced `setupURLLabel` ("Open
    /// dashboard.stripe.com → API keys"), whose one line tried to be both the
    /// verb and the route map and ran edge to edge inside the slab (reported
    /// 2026-08-14 as "the words barely fit in the CTA"). The address renders
    /// beneath the verb (`doorHost`), and a tab trail lives in the step that
    /// follows — or nowhere, when the URL lands on the tab directly.
    var doorTitle: String {
        switch self {
        case .bitrefill, .privacy, .stripe, .polar, .appStoreConnect,
             .dodoPayments:
            String(localized: "Get your API key")
        case .wise:      String(localized: "Get your API token")
        case .simplefin: String(localized: "Open SimpleFIN")
        }
    }

    /// The address under the verb — DERIVED from `setupURL`, never a second
    /// table, so the button stays checkable against the address bar it opens
    /// and can't drift from where the door actually goes.
    var doorHost: String {
        guard let host = setupURL?.host else { return "" }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// What's left after the door — and since prd §729, ONLY what the door's
    /// title and the fields beneath it don't already say. "Copy it and paste
    /// it below" sat over a field holding out a Paste on eighteen of these;
    /// "Create a key" sat under a door reading "Get your API key". Most seats
    /// have no steps now. What survives is a choice made on the provider's
    /// site that nothing on this page can make for you — a scope, a role, a
    /// template, a menu path the landing page does not open onto.
    ///
    /// Before that: what's left after the door — stated plainly, step by step. Rendered
    /// UNNUMBERED on screen (ruling 2026-08-14): the door does step one
    /// itself, so numerals starting at 2 sent the eye hunting for a missing 1;
    /// two short lines in reading order need no numbers at all.
    ///
    /// A step never re-types the field beneath it (§220). Cal.com's steps
    /// used to spell out the key prefix — "it starts with cal_live_" — which
    /// is exactly what `placeholder` shows a line lower (audit, 2026-07-31).
    /// 1Claw's did the same until its seat was deleted (2026-09-06).
    var steps: [String] {
        switch self {
        case .bitrefill: []
        case .privacy: [
            "Needs a paid plan"]
        // The tab is named because the landing page does not open onto it;
        // the scope is named because Wise offers a write grade and this
        // seat has no use for it.
        case .wise: [
            "Integrations and tools → API tokens",
            "Read-only is enough"]
        // The subscription is named because it is the person's to pay
        // (prd §1663), and the order because a token made before any bank
        // is connected reads nothing.
        case .simplefin: [
            "About $1.50 a month, paid to them",
            "Connect your bank there, then make a Setup Token"]
        // The six scopes are NOT named here — the checklist directly beneath
        // this step is the list, and naming them twice on one screen is §220's
        // "a step that was already on screen twice" (user, seeing the built
        // screen: "THAT IS A LOT OF TEXT ON THE STRIPE PAGE", 2026-07-31).
        // Same for the test-mode refusal, which the placeholder shows and the
        // failure sentence explains at the moment it actually matters.
        case .stripe: [
            "A restricted key with only these reads:"]
        // The three scopes are NOT named here — Stripe's/PostHog's exact
        // reasoning: this bridge owns its own screen and renders a
        // `DSCheckList` under this step, so naming them twice is §220's "a
        // step that was already on screen twice".
        case .polar: [
            "Developers → New Token, only these scopes:"]
        // The read-only box IS named here, the Cloudflare/PagerDuty reason: a
        // `.token` bridge renders the generic `TokenSetupScreen`, which has
        // no checklist, so this step is the only place it can be said —
        // leaving it unsaid means minting a key that can issue refunds.
        case .dodoPayments: [
            "Leave write off"]
        // FOUR steps, not two, and this is the only bridge here that needs
        // them — Apple hands back three separate values and a downloadable
        // file, and the download happens ONCE (the `.p8` can never be
        // re-downloaded, which is worth its own step). The role is named
        // because it is the only lever a person has over reach, and because
        // App Store Connect owns its own screen the checklist beneath step 2
        // carries the reads rather than this step naming them twice (§220,
        // the PostHog/Stripe precedent).
        // TWO steps (prd §729 cut the third: the Key ID and Issuer ID fields
        // already name what is on that page). Before that, the fourth was "Paste all three below", which
        // is §220's own example of a step re-typing what is already on screen
        // (three labelled fields sit directly beneath it). The role is named
        // because it is the only lever anyone has over reach; the checklist
        // under it says what that role lets Casberi see, so this step doesn't.
        case .appStoreConnect: [
            "Use the Developer role — the narrowest",
            "Download the .p8. Apple only offers it once."]
        }
    }

    var placeholder: String {
        switch self {
        case .bitrefill: "API key"
        case .privacy:  "API key"
        case .wise:     "API token"
        case .simplefin: "Setup Token"
        case .stripe:   "rk_live_…"
        // No confirmed prefix from Polar's docs — Organization Access
        // Tokens are described in prose with no example string shown, so a
        // guessed prefix would read as a validation rule (the Vercel
        // reasoning: a placeholder showing the wrong prefix reads as a rule
        // and would have someone believing a perfectly good token is wrong).
        case .polar:    "Organization access token"
        // No confirmed prefix from Dodo's docs (the Vercel reasoning)
        // — the closest fact found is "typically prefixed live_" for a live
        // key, which "typically" is too weak to assert as a validation cue.
        case .dodoPayments: "API key"
        // WAS `-----BEGIN PRIVATE KEY-----`, Apple's own marker, on the theory
        // that showing the file's first line hinted the whole file goes in. It
        // did the opposite (report, 2026-08-14): a field whose placeholder is a
        // PEM header reads as a LABEL for something already there, not as an
        // empty box waiting for a paste, and the one person who worked it out
        // had to open the `.p8` in a desktop text editor to find out what to
        // copy. The screen reads the file directly now, so this field is the
        // fallback and says so in words.
        case .appStoreConnect: "Or paste the .p8 contents"
        }
    }

    /// What this bridge calls the thing you pasted — for the connected
    /// state's line about how it's connected (prd §186). Each venue's own
    /// word, the way `placeholder` and `steps` already are: telling someone
    /// their "key" is stored when the site called it a secret is a small lie
    /// that costs trust on the one screen that's about trust.
    var credentialNoun: String {
        switch self {
        case .bitrefill: "API key"
        case .privacy:  "API key"
        case .wise:     "API token"
        case .simplefin: "Setup Token"
        case .stripe:   "restricted key"
        case .polar:    "organization access token"
        case .dodoPayments: "API key"
        case .appStoreConnect: "private key"
        }
    }

    /// What lands, for proof lines: "12 highlights in".
    var noun: String {
        switch self {
        case .bitrefill: "orders"
        case .privacy:  "purchases"
        case .wise:     "transfers"
        case .simplefin: "transactions"
        case .stripe:   "updates"
        case .polar:    "updates"
        // Payments, refunds, disputes and subscription changes have no
        // shared noun — Stripe's/PostHog's own answer to the identical
        // problem.
        case .dodoPayments: "updates"
        // Four shapes with no shared noun — "verdicts, reviews and builds"
        // would be a list, and "items" says nothing. "updates" is Stripe's
        // and PostHog's answer to the same problem.
        case .appStoreConnect: "updates"
        }
    }

    /// The `Thing.source` this bridge stamps on every row it lands — i.e. the
    /// room `RoomDoor` opens (prd §460).
    ///
    /// It is `rawValue` for all twenty-two, VERIFIED case by case against each
    /// bridge's own `source:` literal rather than assumed from the fact that
    /// the names match today. The assumption is the dangerous half: a seat
    /// whose bridge stamps something else gets a door onto a room that does
    /// not exist, which renders as a tap that quietly lands you in an empty
    /// feed — the §83 fault the door was built to fix, one step later. Guarded
    /// mechanically by `setup-copy-audit.py` check 6, so this cannot drift
    /// silently the day a case is added.
    ///
    /// Deliberately NOT `BridgeCatalog.offer(forSource:)` run backwards: that
    /// function matches an offer whose name merely ENDS with the source
    /// ("Privacy Pools" for "Privacy Pools"), which has no inverse.
    var source: String { rawValue }


    // **NO `canLine`, DELETED (prd §799, 2026-09-17).** Twenty-five sentences,
    // 575 words, handed to `BridgeStore.registerConnected(can:)` — and `can`
    // is drawn in exactly one place, `BridgeDetailScreen`, which only the
    // demo's seats reach (`BridgeRouter.destination(forID:)` falls there for
    // an id `rows` has never heard of, and every keyed bridge has a row). So
    // the read-only promise was written, guarded and kept current where no
    // person could read it. It has one home now, and that home is on screen:
    // `NetworkReach`'s purpose for the service, drawn in Settings (§702). The
    // App Store Connect conduct guard reads it there — see
    // `scripts/appstoreconnect-selftest.sh`.

    /// What an EMPTY but SUCCESSFUL read means, for the bridges where empty is
    /// a state worth explaining rather than good news (2026-08-03, prd §291).
    ///
    /// "Up to date" is perfectly true of a Trello account with nothing assigned
    /// to you, and perfectly useless: the token worked, the read worked, and
    /// the screen is indistinguishable from a broken connection. Trello earns
    /// this because its emptiness has a CAUSE the person can act on —
    /// `/members/me/cards` returns only cards you are a member of, and plenty
    /// of boards never use member assignment at all, so a working connection
    /// really can land nothing.
    ///
    /// Nil for every other bridge on purpose. An empty Todoist means you have
    /// no open tasks, which is self-evident and arguably the point; a sentence
    /// there would be explaining nothing. Add a case only when empty is
    /// genuinely ambiguous.
    var emptyReadNote: String? {
        switch self {
        // Wise earns one for the ceiling rather than for the quiet: somebody
        // who spends on a Wise CARD and sends nothing will read empty forever
        // with a perfectly good token, and without this that is
        // indistinguishable from a broken connection.
        case .wise:
            String(localized: "Wise answered — no transfers in that window.")
        // A new or quiet product legitimately reads empty for a while — the
        // 30-day window and the "only successes/changes land" rule together
        // mean a working key on a fresh account looks identical to a broken
        // one without this sentence.
        case .dodoPayments:
            String(localized: "Dodo Payments answered — no payments in the last 30 days.")
        // Since §537 sales land too, so an empty read no longer means "all
        // quiet" — on a token minted before §537 it means the sales half is
        // switched off, which is the likeliest cause by far and the one thing
        // the person can act on. Names the fix rather than reassuring.
        case .polar:
            String(localized: "Polar answered — no sales yet, and nothing needs attention. If you connected before sales arrived here, re-mint your token with Orders (read) to see them.")
        // Cloudflare's and PagerDuty's case, with an extra cause of its own.
        // Nothing lands until something HAPPENS to an app, so a shipped app in
        // a quiet week legitimately reads empty — AND a first sync deliberately
        // records where every version and build already stands without saying
        // anything, so that a decade of shipped releases doesn't land as
        // today's news. Both are the healthy answer, and both are exactly as
        // silent as a key Apple refused.
        case .appStoreConnect:
            String(localized: "Apple answered — nothing has changed. A first sync only records where everything stands.")
        default:
            nil
        }
    }

    /// Bridge-specific teardown beyond the token itself — a hook the remove
    /// path calls so a bridge that caches non-thing state (a reading, not a
    /// Thing) drops it when disconnected, and a reconnected DIFFERENT account
    /// never wears the prior one's cache. Most bridges hold nothing extra.
    ///
    /// `reconnecting` distinguishes the two callers, which until Trello landed
    /// wanted exactly the same thing (2026-08-03). Pasting a fresh token calls
    /// this FIRST, to drop the old key's cached readings before the new one is
    /// stored — but Trello's API key is not a per-token reading, it identifies
    /// the Power-Up the token is minted against, and the paste that follows is
    /// worthless without it. Clearing it on a reconnect would delete the
    /// credential the very next line depends on. An explicit Remove still
    /// takes both.
    func onRemove(reconnecting: Bool = false) {
        // Whose account it was goes with the key, on BOTH callers: a fresh
        // paste may be a different account, and its own name is asked for
        // once it connects (prd §1162).
        AccountIdentity.set(nil, for: bridgeID)
        switch self {
        case .bitrefill: BitrefillBalance.clear()
        // Cleared on BOTH callers, Cloudflare's reasoning, and the PROFILE
        // goes with it: a fresh token may name a different Wise account, and
        // a stale profile id would make every read 403 against an account
        // the new token cannot see. The screen re-resolves it on save.
        case .wise:
            WiseState.clear()
            TokenVault.delete(WiseAuth.profileVaultKey)
        // A fresh token may reach different banks.
        case .simplefin:
            SimpleFINState.clear()
        case .stripe:    StripeAccount.clear()
        // Cleared on BOTH callers, Stripe's exact reasoning: the tracked
        // dispute/subscription status maps are readings against ONE
        // organization, and a fresh token may name a different one.
        case .polar:     PolarAccount.clear()
        // Cleared on BOTH callers, Stripe's/Cloudflare's reasoning: the
        // tracked dispute/subscription status maps are readings against ONE
        // account, and a fresh key may name a different one — diffing a new
        // account's disputes against the old account's map would announce a
        // stranger's resolution as yours.
        case .dodoPayments: DodoPaymentsAccount.clear()
        // Cleared on BOTH callers: a re-paste here
        // replaces the key AND its two identifiers together (the screen asks
        // for all three), and a fresh key may name a different Apple account.
        // Diffing a new account's versions against the old account's ledger
        // would announce a stranger's rejection as yours.
        case .appStoreConnect: ASCAuth.clear()
        default:         break
        }
    }
}

enum TokenIngest {

    @MainActor private static var running: Set<TokenBridge> = []

    /// Fetches with the stored token and lands new things. Returns the new
    /// count, or nil when there's no token, the token is rejected, or the
    /// network fails — callers word that as "check the token".
    @MainActor
    static func refresh(_ bridge: TokenBridge, context: ModelContext) async -> Int? {
        // Stripe owns its whole pass: it isn't a fetch-a-list-and-land
        // bridge. It reads a
        // CURSORED event page (so the dedupe machinery below, which re-derives
        // every known ref each pass, would be doing work the cursor already
        // did) plus a balance behind a freshness window (§216 — a balance is a
        // STATE), and it sets `dueAt` on two of its shapes, which the generic
        // path has no notion of.
        if bridge == .stripe { return await StripeIngest.refresh(context: context) }
        // Polar owns its whole pass for Stripe's exact reason: it reads
        // refunds (diffed for their nested disputes) and a status-filtered
        // subscription page rather than mirroring one incoming list, plus a
        // revenue reading behind a freshness window (§216), and it sets
        // `dueAt` on its dispute shape, which the generic path has no notion
        // of.
        if bridge == .polar { return await PolarIngest.refresh(context: context) }
        // Dodo Payments owns its whole pass, Stripe's reason from a different
        // angle: it reads four plain LISTS (no event log Dodo exposes), so it
        // diffs two of them against a locally tracked status map rather than
        // mirroring an incoming array — the generic dedupe below has no
        // notion of "this dispute's status just changed". See
        // `DodoPaymentsAccount`'s type doc.
        if bridge == .dodoPayments { return await DodoPaymentsIngest.refresh(context: context) }
        // App Store Connect owns its whole pass. It DERIVES its news by diffing per-version and per-build
        // state ledgers rather than mirroring a list, so the generic dedupe
        // below would be re-deriving what those ledgers already answered — and
        // its credential isn't a token at all but three values and a signed
        // JWT, so `TokenVault.get(bridge.tokenKey)` alone can't establish that
        // it is really connected (see `ASCAuth.configured`).
        if bridge == .appStoreConnect { return await ASCIngest.refresh(context: context) }
        // Wise owns its whole pass: a transfer's STATUS changes after it lands, and the credential is a
        // token plus a resolved profile id, so `TokenVault.get(bridge.tokenKey)`
        // alone cannot establish that it is really connected
        // (`WiseAuth.configured`).
        if bridge == .wise { return await WiseIngest.refresh(context: context) }
        // SimpleFIN owns its pass: the Access URL is checked before it reads,
        // and the bridge's daily rate gates every read (`readGap`).
        if bridge == .simplefin { return await SimpleFINIngest.refresh(context: context) }
        guard let token = bridge.credential, !running.contains(bridge) else {
            return running.contains(bridge) ? 0 : nil
        }
        running.insert(bridge)
        defer { running.remove(bridge) }

        guard let incoming = await fetch(bridge, token: token, context: context) else { return nil }

        var existing = IngestSupport.existingSourceRefs(context, among: incoming.compactMap(\.sourceRef))
        // One backfill per source string the items actually carry — no
        // assumption that a fetch is single-source, and the lazy artless
        // fetch never runs for the bridges that don't set images.
        var backfills: [String: ArtlessBackfill] = [:]
        var added = 0
        for item in incoming {
            guard let ref = item.sourceRef else { continue }
            if existing.contains(ref) {
                let backfill = backfills[item.source]
                    ?? ArtlessBackfill(context, source: item.source)
                backfills[item.source] = backfill
                // The face rides the same patch (2026-08-14). Dedupe never
                // revisits a known ref, so without this a bridge that starts
                // stamping an avatar reaches only rows landed from that day
                // on.
                backfill.patch(ref, image: item.previewImageURL,
                               face: item.authorAvatarURL, handle: item.authorHandle)
                continue
            }
            context.insert(item)
            existing.insert(ref)
            SpotlightIndex.index([item])
            added += 1
        }
        if added > 0 || backfills.values.contains(where: \.any) { context.saveHonestly() }
        return added
    }

    // MARK: - Per-app fetches (each is one or two GETs against the app's own API)

    @MainActor
    private static func fetch(_ bridge: TokenBridge, token: String, context: ModelContext) async -> [Thing]? {
        switch bridge {
        case .bitrefill: await BitrefillFetch.things(token: token)
        case .privacy:  await PrivacyFetch.things(token: token)
        case .stripe:   ownSweepUnreachable(.stripe)
        case .polar:    ownSweepUnreachable(.polar)
        case .dodoPayments: ownSweepUnreachable(.dodoPayments)
        case .appStoreConnect: ownSweepUnreachable(.appStoreConnect)
        case .wise:     ownSweepUnreachable(.wise)
        case .simplefin: ownSweepUnreachable(.simplefin)
        }
    }

    /// A bridge that owns its own sweep can only arrive here if the routing at
    /// the top of `refresh` was removed. It ASSERTS rather than just returning
    /// nil because in this switch's vocabulary nil means "couldn't read", which
    /// `refresh` reports to the user as "check the token" — so the silent
    /// failure would blame the credential for a wiring mistake (review,
    /// 2026-07-27). A function rather than an inline case body so the switch
    /// stays an expression.
    private static func ownSweepUnreachable(_ bridge: TokenBridge) -> [Thing]? {
        assertionFailure("\(bridge.rawValue) owns its own sweep — refresh should have routed it")
        return nil
    }

}
