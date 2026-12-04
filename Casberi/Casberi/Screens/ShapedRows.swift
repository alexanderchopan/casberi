import SwiftUI
import Photos
import CryptoKit

/// Shaped Feed rows (docs/archive/handoff-shaped-feeds.md) — when one source is in
/// force the feed takes that source's native shape; "All" renders kind-aware
/// rows that borrow a whisper of their source's shape. These are the row
/// views; FeedScreen dispatches them and keeps day groups, swipes, pins, the
/// sheet, and the write-confirm ruling intact around them.
///
/// Discipline (the doc's rule 2): rows keep height and rhythm. Only
/// `.approval` breaks rhythm — the consent card.

// MARK: - The band row (B2b ruling 2026-07-06)

/// THE feed row: one line on a field of its kind's color. The icon says
/// where it came from, the wash says what it is, the right stack carries
/// time over the project name — plain tinted text, never a chip (a chip
/// means tappable; this is a label). Every kind, same anatomy.
struct BandRow: View {
    let thing: Thing
    var emphasized: Bool = false
    /// A perishable thing that is live RIGHT NOW (a Twitch stream) — the
    /// right stack carries a green dot + "Live" instead of a timestamp.
    /// Honest by construction: the caller derives it from the source's own
    /// current-live set, never from the row's age.
    var live: Bool = false
    /// The wallet room's ledger reading (prd §158, 2026-07-21): the moved
    /// amount leaves the sentence and becomes a right-aligned figure, so a
    /// stream of transactions scans as a column of magnitudes instead of a
    /// column of prose. Opt-in — only the Wallet shape asks for it.
    ///
    /// The figure is the ASSET amount ("+0.4 ETH"), never a dollar value:
    /// nothing on a landed transfer records what it was worth at the time, and
    /// pricing a past transfer at today's rate would be a number the record
    /// can't support. It's the same fact the title used to carry, moved — not
    /// a second fact invented for the column.
    var moneyColumn: Bool = false
    /// The Notes room's clock (prd §969): the room draws one plain list with
    /// no day dividers, so each row carries its own time at the trailing
    /// edge — Apple Notes' and Messages' grammar. Nil everywhere else: a
    /// row's age went in §902, because the day header already says when.
    var stamp: Date? = nil
    /// The Notes room's second line for a note of yours (prd §983): what it
    /// says under its title (`NotePreview`), in place of the line a bridge's
    /// row carries. Only the Notes room asks, and only for a note of yours.
    var notePreview: Bool = false
    /// Where this row sits in its run, for the naming RIPPLE (prd §171,
    /// 2026-07-22): renaming a counterparty rewrites every landed transfer
    /// with that address, and the rewrite used to happen invisibly. Now each
    /// row crossfades its title as the change reaches it, a beat behind the
    /// row above — you type one word and watch it travel back through months
    /// of your own history. Modulo'd so a long feed still finishes the sweep
    /// quickly.
    var rippleIndex: Int = 0
    /// A screenshot Vision found NO words in (prd §218, 2026-07-25). Such a row
    /// used to wear the dead label "Screenshot"; it now drops the title
    /// entirely and gives the picture the room the words would have had —
    /// because the picture IS the content, and it's the only row you have to
    /// look at to know what it is. Opt-in from the feed, which owns the
    /// minority gate: past half a day's rows these fall back to the ordinary
    /// band, or the All feed would quietly become the Photos grid.
    var imageOnly: Bool = false
    /// The day's ONE picture read at size (prd §254, 2026-07-31). A post's
    /// photo and an article's art ride this row as a 26pt thumb — small enough
    /// that a day of them is a column of specks, and the picture is the one
    /// thing in that row you can't get from the words. The feed promotes a
    /// single row per day (see `FeedScreen.wideArtIDs`) to the art size the
    /// media rooms already ship, so each day opens with something to look at.
    ///
    /// It grows the art in place rather than restacking the row: the band is
    /// the one row anatomy (ruling 2026-07-06), and a full-width banner under
    /// the title would be a second one. Never collides with `imageOnly` —
    /// that gate is wordless screenshots, which carry no identity leader and
    /// so can never satisfy `artRidesBesideIdentity`.
    var wideArt: Bool = false

    private var done: Bool { thing.mark == .done }

    /// Whether this thing's own picture rides BESIDE an identity leader — a
    /// post with a photo, an RSS story with art (the "both" pattern in the
    /// body below: the face or publisher mark leads, the picture follows the
    /// title). The row's art is then genuinely a PICTURE, never an identity or
    /// a logo, which is what makes it safe to enlarge.
    ///
    /// Static so the feed can ask the same question when it picks the day's
    /// wide row without restating the rule — one definition, so the gate and
    /// the render can't drift into disagreeing about which rows qualify.
    static func artRidesBesideIdentity(_ thing: Thing) -> Bool {
        guard faceSources.contains(thing.source)
                || publisherMarkSources.contains(thing.source) else { return false }
        guard let avatar = thing.authorAvatarURL, !avatar.isEmpty else { return false }
        guard let art = thing.previewImageURL, !art.isEmpty else { return false }
        // A LIVE-STREAM FRAME IS PERISHABLE, and giving Twitch a face
        // (2026-08-14) is what made that this function's problem: until then
        // the frame could only ever reach the LEADING slot, where the chain
        // below refuses it once the stream is over ("never a stale frame
        // masquerading as a live one"). With a face leading, the frame moves
        // here — to a slot that had never needed the rule, since a publisher's
        // article art and a post's photo don't expire. Same source of truth as
        // `FeedScreen.isLive`: the bridge's own live set, never the row's age.
        // An ended stream keeps its face and simply shows no picture.
        if thing.source == "Twitch" {
            return thing.sourceRef.map { TwitchIngest.liveRefs.contains($0) } ?? false
        }
        return true
    }

    /// The signed amount for the money column, when this row has one. Only
    /// directional transfers qualify: a swap and a self-move have two legs and
    /// no single signed number, so they keep their full sentence and no column
    /// (`transferDirection` is nil for both, by the field's own contract).
    private var moneyAmount: (text: String, received: Bool)? {
        guard moneyColumn, let direction = thing.transferDirection,
              let amount = thing.transferAmount, !amount.isEmpty,
              direction == "received" || direction == "sent",
              // A title that carries the figure keeps it (prd §1386): the
              // column said it twice and truncated the title to do so.
              !thing.title.contains(amount) else { return nil }
        let received = direction == "received"
        return ("\(received ? "+" : "−")\(amount)", received)
    }

    /// The trailing label — which wallet a transaction came from when more
    /// than one is watched, or a source-specific fact (2026-07-09; the tag
    /// lookup that used to lead this dropped 2026-07-23 — a thing's own
    /// project tag no longer surfaces on the row. Tags aren't always
    /// accurate for a glance (a bridge-assigned literal like "Watchlist" or
    /// "NFT" sits on EVERY row from that source, so it stopped being a
    /// distinguishing fact and started being noise) or necessary (the agent
    /// and the Themes treemap still read `thing.tags` in full — this is a
    /// display choice, not a data one). Same slot, same voice, so two
    /// watched wallets don't read as one indistinguishable stream.
    private var project: String? {
        // Which watched wallet a transaction came from, when more than one is
        // watched — keyed on the FIELD (walletAddress), not the source name,
        // so every wallet-riding seat (Wallet, Peer, the next one) carries
        // the label without joining a case list (review 2026-07-17).
        if let wallet = WalletStore.shared.label(forAddress: thing.walletAddress) {
            return wallet
        }
        // WHO IT'S FROM, for mail (2026-08-14). Keyed on the KIND, not a list
        // of source names — the wallet check above is keyed on its field for
        // the same reason, so a second mail bridge is covered the day it lands.
        //
        // A mail row leads with an INITIAL CIRCLE, not an avatar (email carries
        // no picture), and a single letter identifies almost nothing: Amazon,
        // Anna and an airline all draw "A". So unlike Twitch or Stocktwits —
        // where the leading avatar really is the person and a name beside it
        // would be the icon's word twin — the sender's name here is absent
        // from the row entirely. The title is the subject; the sender lives on
        // `authorHandle`, or on older rows only inside "From …" on `content`,
        // which `mailSender` already reads for the circle.
        if thing.kind == .mail, let sender = mailSender { return sender }
        switch thing.source {
        // Which app wallet the money moved in (prd §803f) — the row's lead is
        // the app's logo, and its name is the word the logo cannot say.
        case "Privy":
            return thing.authorHandle
        // Which Splits account the money moved in (prd §820) — the title
        // already names the counterparty and amount; the account is the one
        // fact it does not carry.
        case "Splits":
            return thing.authorHandle
        // Which bank account the money moved in (prd §1663).
        case "SimpleFIN":
            return thing.authorHandle
        // WHY a post is here beats WHO posted it in this slot (2026-07-16): a
        // liked cast, a channel cast, and your own post used to read
        // identically, and the row already leads with the author's FACE — so
        // the word that differentiates is "Liked", "/design", "Mentions you",
        // not the handle a second time. A post with no such reason (an account
        // you watch simply posted) falls through to the handle rule, unchanged.
        case "Bluesky":
            if let why = SocialThread.contextLabel(for: thing) { return why }
            return BlueskyStore.shared.rowLabel(for: thing.authorHandle)
        // Slack carries a context label too (every landed thing IS a mention,
        // so this always resolves) but stays out of the `isSocial` set above —
        // no watched-account roster to fall back to, no thread reader, no
        // profile card. Just the one line `contextLabel` already knows how to
        // say (`Model/SocialBridge.swift`).
        case "Slack":
            return SocialThread.contextLabel(for: thing)
        // WHO WROTE IT beats where it's from in this slot (2026-08-06) — the
        // same ruling the social rows above have kept since 2026-07-16, for
        // the same reason. An RSS row already LEADS with the publisher's own
        // mark (`publisherIconURL`), so naming the publisher here is the
        // icon's word twin: true, but a second telling of a fact the row has
        // already told. The writer is the fact the row cannot otherwise carry,
        // and on a multi-author publication it is the only thing separating
        // one story from the next.
        //
        // Safe to prefer because `postAuthor` is never the publisher wearing a
        // different hat: `FeedParser.author` returns nil for an author that
        // merely repeats the feed's own name (case-insensitively), which is
        // precisely why a YouTube entry — whose `<author><name>` IS its
        // channel — files nothing here. So this can only ever swap a duplicate
        // for a differentiator, never a name for the same name.
        //
        // Falls back to the publisher, unchanged, for the feeds that name
        // nobody (most of them) and for rows that landed before the name was
        // captured — no row loses its label.
        //
        // ITS SIBLINGS JOINED 2026-08-14, and they are not new rules — they
        // are this one, finally applied where it always belonged. Substack,
        // Podcasts and YouTube are RSS wearing different names: the same
        // parser, the same `<image>` element, the same `authorHandle =
        // feedName` stamped at creation (`FeedFollowBridges`). They landed
        // that name for the FILTER and drew it nowhere, so the app's
        // highest-traffic reading rooms said nothing at all in this slot — a
        // wall of headlines with no way to tell which channel, publication or
        // show any of them came from.
        //
        // Each lands on a different side of the author/publisher fork above,
        // and the fork handles them all without a case of its own: a Substack
        // post names its writer when the publication has several, and a
        // YouTube entry names nobody (its
        // `<author><name>` IS the channel, so `FeedParser.author` correctly
        // files nothing) and falls through to the channel — which is the one
        // fact those rows cannot otherwise carry, since YouTube advertises no
        // feed icon and its rows lead with the video's own thumbnail.
        // Telegram (prd §456): a channel post's `postAuthor` is set only
        // when the channel FORWARDED somebody, so this correctly names the
        // original author on a forward and the channel itself otherwise.
        case "RSS", "Substack", "Podcasts", "YouTube", "Telegram":
            if let author = thing.postAuthor?.trimmingCharacters(in: .whitespaces),
               !author.isEmpty { return author }
            let name = thing.authorHandle ?? ""; return name.isEmpty ? nil : name
        // WHICH ONE IT IS — the container a row belongs to (2026-08-14, user
        // ruling: "name the thing, not the class").
        //
        // A Kindle row's title is the HIGHLIGHT itself and its `authorHandle`
        // is the work, so without this a shelf of highlights is a wall of
        // disembodied sentences — the strongest case in this slot, since the
        // label is what makes the row legible rather than merely richer. A
        // TikTok row's title is the caption and its handle is the creator,
        // stamped by the faces pass (`-tiktokFaces`), so the label fills in
        // when that runs and is simply absent until then.
        //
        // The rule these two answer to, and the reason Spotify and Apple Music
        // are NOT here despite stamping the same field: name a THING that has
        // a proper name, never a class — and never a fact the row already
        // tells. Both of those build their title as "Track — Artist", so the
        // artist here would print it twice; Steam's title is literally "Played <game>"; an
        // Instagram save's handle IS its title; and Twitch and Stocktwits both
        // lead with that person's own avatar, which is the icon's word twin
        // the RSS fork above exists to avoid. Kalshi is the class case: its
        // category never reaches the row, and its one stored tag is
        // "Watchlist" — on every row, which is the noise the 2026-07-23 ruling
        // removed from this slot in the first place.
        case "TikTok":
            let name = thing.authorHandle?.trimmingCharacters(in: .whitespaces) ?? ""
            return name.isEmpty ? nil : name
        // WHICH BOOK a highlight came from — the two highlight rooms, whose
        // rows are otherwise disembodied sentences.
        //
        // Readwise joined 2026-08-14 for the same reason as Kindle and by a
        // different field: it builds the identical "Book — Author" string but
        // puts it on `content` (where it is prose that groups a book's
        // highlights), so nothing drew it as a word. Its rows DO lead with the
        // book's cover, but a cover at 26pt is a colored square, not a title —
        // the initial-circle argument for mail above, one room over.
        //
        // THE AUTHOR IS TRIMMED OFF, both rooms. The stored string keeps it —
        // it is the grouping key the rooms rank by, and this is display only —
        // but the book alone identifies the work, and the pair is the one
        // value this slot has ever held that is long enough to truncate. Split
        // on the separator each importer builds in ONE place (`" — "`), never
        // parsed out of a localized string; a book whose own title contains
        // that separator loses its tail, which costs a few characters of a
        // label rather than a wrong fact.
        case "Kindle", "Readwise":
            let work = thing.source == "Readwise" ? thing.content : (thing.authorHandle ?? "")
            let book = TitleSeam.name(work).trimmingCharacters(in: .whitespaces)
            return book.isEmpty ? nil : book
        // WHAT THE ROW IS (user ruling, 2026-09-11) — "Pull request", "Issue",
        // "Release", "Star", "Gist", "Activity", "Watching". The GitHub room is
        // a plain feed now: no head card, no chip strip, no sections of its own,
        // so the only thing differentiating a release from a starred repo from
        // a review request was the words at the front of a title. This slot is
        // where that fact goes, and this slot exactly — a chip would promise a
        // tap (the 2026-07-06 band ruling) and a second line on the row would
        // be a second row anatomy.
        //
        // It DISPLACES "Swift · ★1.2k", which is the trade the ruling makes:
        // the language and the star count are facts about a repo, true of every
        // row from it and therefore not distinguishing — the exact noise this
        // slot's own doc above says killed the project tag in 2026-07-23. They
        // are still stored, still indexed, and still drawn on the thing sheet.
        case "GitHub":
            return GitHubRowTag.word(ref: thing.sourceRef, url: thing.content)
        // Peer rides the Wallet address (the wallet-label check above already
        // covers the >1-watched-wallet case); with just one wallet watched
        // that slot sits empty, so a single-wallet Peer row instead names the
        // fiat rail — "Cash App", "Venmo" — parsed off the title's own fixed
        // "… with <method> on Peer" template (`PeerBridge.title(for:story:)`
        // is the only place that string is built, so the parse is exact, not
        // a heuristic). No structured field carries the method separately.
        // WHO IS SELLING IT (2026-08-12, prd §368) — the brand. The bridge
        // stamped `authorHandle` since it shipped and this slot had no case
        // for it, so the fact was in the store, in the index, in the demo
        // seed, and on no screen. (Shopify and Deals shared this case until
        // they were deleted, prd §1049; Open Food Facts' kept rows still
        // read it.)
        //
        // It is the same "the row cannot otherwise carry this" reasoning the
        // RSS case above states. Deliberately NOT extended to Privacy or
        // Bitrefill, whose merchant leads their own title — naming it here
        // would print it twice on one row.
        case "Open Food Facts":
            let name = thing.authorHandle?.trimmingCharacters(in: .whitespaces) ?? ""
            return name.isEmpty ? nil : name
        case "Peer":
            guard let start = thing.title.range(of: " with "),
                  let end = thing.title.range(of: " on Peer", range: start.upperBound..<thing.title.endIndex)
            else { return nil }
            return String(thing.title[start.upperBound..<end.lowerBound])
        // WHICH ACT IT WAS, for the two bulk rooms that mix several and could
        // say so with none of them (2026-08-14).
        //
        // Both stamp the fact already — X's §308 facets and Snapchat's §309
        // tags — and both landed it for the FILTER, so it reached the ask and
        // the retriever and never the row. In the All feed that is the whole
        // difference between a sentence you wrote and a sentence you liked,
        // shown identically.
        //
        // This does NOT reopen the 2026-07-23 ruling that pulled the project
        // tag out of this slot. That was pulled because a bridge-assigned
        // literal ("Watchlist", "NFT") sits on EVERY row from its source, so it
        // stopped distinguishing anything and became noise. These vary WITHIN
        // their source, which is the property that ruling actually required.
        //
        // Each stays silent on its own default, `contextLabel`'s own grammar:
        // name what's unusual, say nothing for the plain case, where the row
        // already reads as what it is. So an ordinary X post gets no label —
        // "Post" on most of an archive is the noise the ruling warned about,
        // one word further on. Snapchat has no default: a saved chat and a
        // memory are two different things arriving in one room, so both speak.
        //
        // Matched against the RAW tag, never a localized one — the importers
        // write these as fixed English identifiers (`tags = [row.replyTo == nil
        // ? "Post" : "Reply"]`), so a translated build must still match.
        case "X":
            if let why = SocialThread.contextLabel(for: thing) { return why }
            return thing.tags.contains("Reply") ? String(localized: "Reply") : nil
        case "Snapchat":
            if thing.tags.contains("Memory") { return String(localized: "Memory") }
            return thing.tags.contains("Conversation")
                ? String(localized: "Conversation") : nil
        default:          return nil
        }
    }

    /// A social post leads with its author's avatar — a face is always the
    /// identity, whether you follow one person or ten (2026-07-10, user: "I
    /// thought Farcaster/Bluesky showed the avatar of the person you follow").
    /// Unlike the @handle LABEL (redundant with one account, so it stays gated
    /// to >1), the avatar is never redundant — it's who posted.
    /// The sources whose leading slot is a FACE — drawn circular, because it's
    /// a person. Named once: `artRidesBesideIdentity` unions it with the
    /// publisher-mark sources below, so adding a network can't leave the two
    /// disagreeing about whether that network's rows have an identity leader.
    ///
    /// STOCKTWITS AND GITHUB JOINED IN 2026-08-12, and their absence was the
    /// same bug twice: each of those bridges stamps `authorAvatarURL` on every
    /// row it lands — `StocktwitsBridge` from the poster, `GitHubFeeds` from
    /// the event's own actor — and this set is the ONLY thing that lets the
    /// leading slot draw it. So two rooms fetched a face, stored it, and
    /// rendered the app glyph instead, which is the doc note right above:
    /// "the avatar is never redundant — it's who posted."
    ///
    /// TWITCH JOINED 2026-08-14, with a bridge change beside it: the streams
    /// payload names a channel and carries no picture of the person, so the
    /// avatar is one batched `helix/users` read (`TwitchIngest`). A stream row
    /// already holds its live FRAME on `previewImageURL`, so this is the
    /// "both" pattern — the streamer's face leads, the frame rides after the
    /// title — rather than a swap.
    ///
    /// X, INSTAGRAM, TIKTOK AND THREADS JOINED 2026-10-29, the same bug a
    /// third time (user: "in the X room it shows all the posts cleanly but no
    /// avatars of who it is from"): each live door stamps the author's or
    /// actor's face, and the rows drew the app's glyph.
    static let faceSources: Set<String> = [
        "Bluesky", "Stocktwits", "GitHub", "Twitch",
        "X", "Instagram", "TikTok", "Threads",
    ]
    /// The sources whose leading slot is a publisher's MARK — a logo, so a
    /// squircle, not a circle.
    ///
    /// HUGGING FACE IS A MARK, NOT A FACE (2026-08-14): the name on a model
    /// row is the org that published it — Google, Kyutai, Meta — and the hub
    /// serves that org's logo. Drawing a company's logo in a circle would say
    /// a person posted it, which is the same distinction the RSS entry above
    /// already draws for a publication. A Daily Paper's `authorHandle` is a
    /// human author's NAME with no hub account behind it, so those rows carry
    /// no avatar and keep the glyph — correctly, since we have no picture of
    /// them and inventing one would be the §83 fake-status rule in the one
    /// place it is easiest to get away with.
    ///
    /// THE FEED-FOLLOW ROOMS JOINED 2026-08-14 alongside a bridge change
    /// (`FeedFollowBridges` now keeps `parsed.iconURL`): a Substack's logo, a
    /// show's cover art. They are RSS wearing different names — the same
    /// parser, the same `<image>`/`<icon>` element
    /// — and their absence here was the whole reason a reading room drew
    /// publishers while a Substack room drew four identical orange glyphs.
    /// YouTube is IN the set but its feed advertises no icon, so its rows keep
    /// the video thumbnail they already lead with; see `FeedFollowBridges` for
    /// why the favicon fallback is refused there.
    static let publisherMarkSources: Set<String> = [
        "RSS", "Hugging Face", "Substack", "YouTube", "Podcasts",
        "Telegram",
    ]

    private var identityAvatarURL: String? { Self.identityAvatarURL(thing) }

    static func identityAvatarURL(_ thing: Thing) -> String? {
        // A Telegram chat with one person leads with their face (prd §1575),
        // never the channel mark below. Read off the handle the row already
        // holds, so a conversation landed before faces has one too.
        if thing.source == "Telegram",
           thing.sourceRef?.hasPrefix(TelegramMessages.refPrefix) == true {
            return thing.authorHandle.map(TelegramMessages.face(handle:))
        }
        guard let avatar = thing.authorAvatarURL, !avatar.isEmpty else { return nil }
        return faceSources.contains(thing.source) ? avatar : nil
    }

    /// **WHO A THING IS BY, as one picture (prd §1865).** A followed
    /// account's face, else — on a network that draws posts, where a notice
    /// leads with the liked picture — its author's avatar. Nil for a thing
    /// by no one: a move, a mail, a page. A chat asks `ChatFaceMark`, which
    /// also draws a face kept as bytes. Activity's row leads with this face,
    /// its app on the corner.
    static func personFace(_ thing: Thing) -> String? {
        if let avatar = identityAvatarURL(thing) { return avatar }
        guard SocialRoom.drawsPosts(thing.source),
              let avatar = thing.authorAvatarURL, !avatar.isEmpty else { return nil }
        return avatar
    }

    /// An RSS row leads with its PUBLISHER's mark — Reuters, a blog — the way
    /// a social post leads with a face: where it came from, always shown, so
    /// one glance separates the sources in a mixed feed. The article's own
    /// image (previewImageURL) then rides AFTER the title, the "both" pattern
    /// posts already use. The icon URL is stamped onto authorAvatarURL at
    /// ingest (the feed's channel logo, else the site's favicon); a squircle,
    /// not a circle — a logo, not a face. nil (or a dead URL) keeps the RSS
    /// glyph.
    private var publisherIconURL: String? {
        guard Self.publisherMarkSources.contains(thing.source),
              let icon = thing.authorAvatarURL, !icon.isEmpty else { return nil }
        return icon
    }

    /// The ref families of a protocol's own rows on the Wallet seat — a vote,
    /// an unlock, a position (`AerodromeDeFi`, `HyperliquidDeFi`) — and the
    /// protocol each names. Such a row is ABOUT the protocol, so its mark
    /// leads, not the wallet's identicon.
    static let protocolRefFamilies: [String: String] = [
        "aerodrome": "Aerodrome", "hyperliquid": "Hyperliquid",
    ]

    /// The bundled mark of the brand this row is about, when it names one:
    /// a protocol's dated row on the Wallet seat, and a Bitrefill order's
    /// merchant ("Amazon.com", "Uber"), whose product still is a picture of
    /// a gift card where the merchant's own mark says who it is for. Nil for
    /// a name with no mark, which keeps the row's own lead.
    private var brandMark: String? {
        guard let ref = thing.sourceRef else { return nil }
        if thing.source == "Wallet", let colon = ref.firstIndex(of: ":"),
           let name = Self.protocolRefFamilies[String(ref[..<colon])] {
            return SubscriptionFace.mark(for: name)
        }
        // A send to a payment-app handle leads with the app (prd §2036).
        if thing.source == "Wallet", ref.hasPrefix(WalletPeerSends.refPrefix), let app = thing.transferVenue {
            return SubscriptionFace.mark(for: app)
        }
        if thing.source == "Bitrefill", ref.hasPrefix("bitrefill:order:"),
           let merchant = thing.transferCounterparty, !merchant.isEmpty {
            return SubscriptionFace.mark(for: merchant)
        }
        return nil
    }

    /// **A MOVE A PROTOCOL CARRIED LEADS WITH WHAT IT DID (prd §1685).** A
    /// swap on Uniswap led with your wallet's face, a deposit into Privacy
    /// Pools with the pool's mark, which reads as the token that moved; the
    /// action glyph leads and the protocol rides its corner. A card spend's
    /// subject is the card (§1311).
    private var carrier: String? {
        guard thing.kind == .transaction, !WalletCards.isSpend(thing) else { return nil }
        return ProtocolMark.mark(counterparty: thing.transferCounterparty,
                                 venue: thing.transferVenue, source: thing.source)
    }

    /// **WHO YOU DEALT WITH, WHEN THEY HAVE A FACE (prd §1552, user: "yes,
    /// show the counterparty's avatar too").** A Wallet row leads with the
    /// other side when it is your own account or set a picture with its name
    /// (ENS, else a linked name's); the line still says which wallet. A
    /// counterparty with no picture leaves the lead to the wallet's face.
    private var counterpartyFaceAddress: String? {
        guard thing.source == "Wallet", let cp = thing.counterpartyAddress,
              ENS.isHexAddress(cp), WalletFace.hasPicture(cp) else { return nil }
        return cp
    }

    /// What the row did, when its words dropped the verb for the glyph
    /// (`WalletRowWords`, prd §1987); the money column's rows only.
    private var wordsAct: WalletActionMark.Action? {
        moneyColumn ? WalletRowWords.read(titleText)?.act : nil
    }

    /// The watched wallet a Wallet row wears the face of — the twin of its
    /// label, shown only when more than one wallet is watched.
    private var walletFaceAddress: String? {
        guard thing.source == "Wallet", WalletStore.shared.addresses.count > 1,
              let addr = thing.walletAddress, !addr.isEmpty else { return nil }
        return addr
    }

    /// The sources whose person is NAMED but has no picture we may fetch —
    /// they lead with an initial circle, the mail treatment below (2026-08-14).
    ///
    /// Slack is the case that defines the set, and it is a CONSENT limit
    /// rather than a missing field: this bridge holds exactly one user scope,
    /// `search:read`, which its setup screen names out loud. A profile picture
    /// is `users:read` — a second scope, asked of everyone already connected,
    /// to decorate a row. The message names who mentioned you; a letter in a
    /// circle says that much honestly and costs nothing. If the scope is ever
    /// widened for its own reasons, move "Slack" to `faceSources` and stamp
    /// `authorAvatarURL` at ingest.
    static let initialCircleSources: Set<String> = ["Slack"]

    /// A mail row's sender — email carries no avatar, so the row leads with
    /// an initial circle instead (2026-07-10; what Mail apps themselves do).
    /// New rows carry the sender in authorHandle; older rows stored it only
    /// as "From …" content, parsed here so they get their circle without a
    /// migration.
    var mailSender: String? {
        if Self.initialCircleSources.contains(thing.source),
           let who = thing.authorHandle, !who.isEmpty { return who }
        guard thing.kind == .mail else { return nil }
        if let from = thing.authorHandle, !from.isEmpty { return from }
        if thing.content.hasPrefix("From ") {
            let from = String(thing.content.dropFirst("From ".count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return from.isEmpty ? nil : from
        }
        return nil
    }

    /// Events carry their clock time inline — the left time column died.
    ///
    /// A money-column row drops the amount from its sentence ("Received 0.4
    /// ETH from jesse.eth" → "Received from jesse.eth") because the column now
    /// says it — printing it twice was the first thing that looked wrong on
    /// screen. Display only: `thing.title` is untouched, so search, Spotlight,
    /// and the sheet all still read the full sentence.
    /// An event's start, which rode the LINE from prd §767 and stands in the
    /// trailing slot since §1472. It was glued to
    /// the title ("Joiner site visit · 11:07 AM"), so the one fact the row's
    /// mark cannot say sat in the name while the line under it said the name
    /// of the calendar the mark had already said.
    ///
    /// An all-day event has no clock (prd §1264, §1340): its midnight start
    /// read "12:00 AM" under a birthday.
    private var eventClock: String? {
        guard thing.kind == .event, !thing.factList.contains(where: { $0.action == .allDay }) else { return nil }
        return thing.capturedAt.formatted(date: .omitted, time: .shortened)
    }

    /// A voice note's LENGTH (prd §987), on the line where an event's clock
    /// stands: the one fact the waveform lead cannot say, and the one you
    /// want before pressing play. Off the stored span, so nothing decodes.
    private var voiceLength: String? {
        guard thing.kind == .voice,
              let seconds = VoiceLength.seconds(from: thing.capturedAt, to: thing.endAt)
        else { return nil }
        return VoiceLength.label(seconds)
    }

    private var titleText: String {
        if let money = titleMoney { return money.title }
        // A chat with people says its last message (prd §1641).
        if ChatFace.isPersonChat(thing), let said = ChatFace.sentence(thing) { return said }
        return thing.title
    }

    /// A payment's figure, read out of its own title (prd §900): "Ada
    /// Lovelace · $49.00" draws "Ada Lovelace" with $49.00 in the trailing
    /// slot, where a transfer's amount already stands (§158, §764), so a
    /// day's money reads as one column. Gated on the row having a stored
    /// price, so a title that merely LOOKS like it ends in money is left
    /// alone. No sign and no colour: the title says how much, and nothing on
    /// the row says which way it moved (§83). A transfer keeps its own,
    /// directional path above.
    private var titleMoney: (title: String, amount: String)? {
        guard moneyAmount == nil, thing.priceValue != nil else { return nil }
        return MoneyClause.split(thing.title)
    }

    private var countdown: String? {
        guard emphasized else { return nil }
        let mins = Int(thing.capturedAt.timeIntervalSinceNow / 60)
        guard mins >= 0 else { return nil }
        return mins < 60 ? "in \(max(1, mins)) min" : "in \(mins / 60)h"
    }

    /// What the 26pt leading slot renders — lifted out of the if/else chain
    /// so the badge can ask "is this the app glyph?" without a second
    /// property re-stating the chain's own conditions (which would drift).
    /// One definition; the `Group` below only switches on it.
    private enum Leader: Equatable {
        case avatar(String)
        /// A chat's face with no address: its stored bytes, else its
        /// initial (`ChatStoredFace`, prd §1660).
        case chatFace
        /// A watched wallet's face (`WalletFace`, prd §1551).
        case wallet(String)
        case initial(String)
        /// A brand the row is ABOUT, wearing its bundled mark (`brandMark`).
        case brand(String)
        /// A move a protocol carried: what it did, the protocol on the
        /// corner (`ProtocolMark`, prd §1685).
        case carried(String)
        /// An own act whose verb left the name: its glyph (prd §1987).
        case act(WalletActionMark.Action)
        case publisher(String)
        case thumb(String, perishable: Bool, circular: Bool)
        case screenshot
        case photoData
        /// The app glyph fallback — the one case the source badge suppresses
        /// itself for (naming the source beside the source glyph is the
        /// double-telling the badge exists to avoid).
        case glyph
    }

    /// The app header this row stands under in Home (prd §1103b).
    @Environment(\.dsGroupedSource) var groupedSource
    /// Under the Wallet's "Needs you" heading, which says what a stuck word
    /// or "your signature is needed" would (prd §1378).
    @Environment(\.dsUnderNeedsYou) private var underNeedsYou
    /// On Activity, where a row is its title alone (prd §1497).
    @Environment(\.dsTitleOnly) var titleOnly

    /// A lead that is a picture OF the thing, which under an app header rides
    /// the trailing edge as a thumbnail (prd §1103b). A face, a mark, a site's
    /// icon or a circle crop says who or where, not what, and is dropped there.
    private func isPicture(_ leader: Leader) -> Bool {
        switch leader {
        case .thumb(_, _, let circular): !circular
        case .screenshot, .photoData: true
        default: false
        }
    }

    /// Who this item is by, under an app header (prd §1103c): the face the
    /// row already leads with, else — on a network that draws posts, where a
    /// notice leads with the liked picture — its author's avatar.
    private var personFace: String? {
        guard groupedSource != nil else { return nil }
        if let avatar = identityAvatarURL { return avatar }
        guard SocialRoom.drawsPosts(thing.source),
              let avatar = thing.authorAvatarURL, !avatar.isEmpty else { return nil }
        return avatar
    }

    /// The trailing thumbnail fills the row's head; the lead stays a mark's size.
    private var pictureSize: CGFloat {
        groupedSource == nil ? DS.Mark.row : DSFeed.pictureHead
    }

    private var leader: Leader {
        // A chat with people leads with who it's with, whichever row draws it
        // (prd §1615): Snapchat's conversations stand on this row.
        if ChatFace.isPersonChat(thing) {
            if let url = ChatFace.url(thing) { return .avatar(url) }
            return .chatFace
        }
        if let avatar = identityAvatarURL {
            // Whose post this is, when several accounts are followed.
            return .avatar(avatar)
        } else if let mark = brandMark {
            return .brand(mark)
        } else if let mark = carrier {
            return .carried(mark)
        } else if let addr = counterpartyFaceAddress {
            return .wallet(addr)
        } else if let act = wordsAct {
            // **THE LEAD SAYS WHAT YOU DID (prd §1987).** The Wallet's mark on
            // the Wallet's own page said nothing; the act's glyph says the
            // verb the name gave up. Someone on the other side keeps their
            // face (above); your own wallet's face yields, the line names it.
            return .act(act)
        } else if let addr = walletFaceAddress {
            return .wallet(addr)
        } else if let sender = mailSender, SenderInitial.letter(of: sender) != nil {
            return .initial(sender)
        } else if let publisher = publisherIconURL {
            // Where the story is FROM leads the row; its picture rides
            // after the title (below), like a post's attached image.
            return .publisher(publisher)
        } else if let image = thing.previewImageURL, !image.isEmpty,
                  thing.source != "Twitch" || live {
            // A token's coin logo is circular in the fat row — keep the
            // same shape while its pulse hasn't landed yet, so the coin
            // doesn't morph squircle→circle when the price arrives. A dead
            // Twitch frame (stream ended, `live` false) falls through to the
            // glyph — never a stale frame masquerading as a live one.
            return .thumb(image, perishable: thing.source == "Twitch",
                          circular: thing.source == TokenWatch.source)
        } else if thing.kind == .screenshot, thing.sourceRef != nil {
            return .screenshot
        } else if thing.previewImageData != nil {
            // A folder-picked image (Files, 2026-07-27) carries its own
            // bytes with no PHAsset behind it — PhotoWell already reads
            // `previewImageData` before ever touching Photos, so this just
            // needs the gate widened past `.screenshot`.
            return .photoData
        } else {
            return .glyph
        }
    }

    private var leaderIsGlyph: Bool { leader == .glyph }

    /// "New since last seen" (2026-08-09) — the trailing time text tints
    /// while a row landed after your last visit, and clears on its own the
    /// next time you leave and come back. No per-row field, nothing to
    /// dismiss: this reuses the SAME app-group stamp the home-screen
    /// widget's own new-ring already writes on backgrounding
    /// (`RootShell.handleDeactivation` → `"widget.lastSeen"`) — one clock,
    /// two readers, rather than a second one that could drift from it. Zero
    /// (never backgrounded yet) reads as "nothing is new", matching the
    /// widget's own `hasNew` guard — otherwise a fresh install would tint
    /// its entire seeded corpus.
    private var newSinceLastSeen: Bool {
        // `SharedStore.groupDefaults`, not a fresh suite (prd §626): this is
        // read ~6× per row per body evaluation, and building the suite was the
        // whole cost.
        let stamp = SharedStore.groupDefaults?.double(forKey: "widget.lastSeen") ?? 0
        guard stamp > 0 else { return false }
        return thing.capturedAt.timeIntervalSince1970 > stamp
    }

    /// Reuses the notification sweep's own classifier rather than a second
    /// opinion about what counts urgent — a dispute, a deadline, a risk
    /// crossing already have exactly one definition in this app
    /// (`NotifySweep.classify`), and the row shouldn't disagree with the
    /// lock screen about which of its own things are alarms.
    ///
    /// TAKES `isNew` RATHER THAN READING IT (PERF, prd §626). As a computed
    /// property this was read twice per row per body evaluation — once through
    /// `timeInk`, once for the spoken label — and each read re-entered
    /// `newSinceLastSeen` as well. `liveBody` binds both facts once and hands
    /// them down; the short-circuit is unchanged, so a row that is not new
    /// still never reaches the classifier.
    private func isAlarmClass(isNew: Bool) -> Bool {
        isNew && NotifySweep.classify(thing, now: .now)?.cls == .alarm
    }



    /// Liveness guard (build 188 — see `ThingRowKeying.swift`). SwiftUI
    /// re-evaluates a LEAF view's body on the model's own observation,
    /// independent of the parent that made it, so a guard in the parent's
    /// `ForEach` closure cannot protect a row already in the tree. The
    /// original body moved to `liveBody`; everything it reads now sits behind
    /// this check.
    var body: some View {
        if thing.isLive {
            if ChatFace.isPersonChat(thing), let said = ChatFace.lastMessage(thing) {
                chatRow(said)
            } else {
                // A source's own look (prd §1645, `FeedLook`), else the band.
                let look = feedLook
                if look != .plain { lookRow(look) } else { liveBody }
            }
        }
    }

    /// **A CHAT IS ITS LAST MESSAGE, IN A BUBBLE (prd §1642, user,
    /// 2026-11-01: "what if the telegram messages looked like chat bubbles";
    /// of the mock, "it would need to have same indent, so remove 'climbing
    /// crew 9:58' and only one bubble").** Who it's with leads, as every row's
    /// lead does (§1615), and one bubble stands on the rows' text edge in the
    /// sheet's own fills: yours in the tint, theirs in the faint fill. No
    /// name or time above it, and never a run.
    private func chatRow(_ said: (text: String, mine: Bool)) -> some View {
        HStack(alignment: .center, spacing: DS.Space.s3) {
            if groupedSource == nil {
                leaderView
                    .frame(width: DS.Mark.row, height: DS.Mark.row)
            }
            // The last message's picture when it is a photo and the read
            // kept it (prd §1660); the word "Photo" when it did not.
            if let photo = ChatFace.lastPhoto(thing), let pixels = StoredPixels.probe(thing) {
                ChatPhotoBubble(thing: thing, pixels: pixels, photo: photo)
            } else {
                DSChatBubble(feedText: said.text, fromSelf: said.mine)
            }
        }
        .frame(minHeight: DSFeed.headHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(titleText))
    }

    @ViewBuilder private var liveBody: some View {
        // Bound once: `project` reaches a store per call, and both the line and
        // the spoken label read it (the row-cost discipline, prd §626).
        let project = self.project
        let leader = self.leader
        // Bound once for the same reason, and this pair is the more expensive
        // of the three (PERF, prd §626). Read as computed properties they cost
        // SIX `SharedStore.groupDefaults` reads and TWO `NotifySweep.classify`
        // passes per row per body evaluation: `timeInk` reads both, the weight
        // and the animation read `newSinceLastSeen` twice more, and the spoken
        // label reads both again. One read and one classify now.
        let isNew = newSinceLastSeen
        let isAlarm = isAlarmClass(isNew: isNew)
        // A price in a money row's title is what a card paid ("Whole Foods ·
        // $84.20"): money out, signed as every spend is (prd §2025).
        let titleFigure: String? = titleMoney.map { $0.amount }.map { amount in
            moneyColumn && !(amount.hasPrefix("−") || amount.hasPrefix("-") || amount.hasPrefix("+"))
                ? "−" + amount : amount
        }
        // ONE ANATOMY (prd §744). The title leads; the line says who and
        // where. `sourceBadge` still means "this room mixes sources" — what it
        // used to draw as a 17pt badge over the lead is now the line's first
        // clause, because a badge over a face was the only row in the app that
        // put two marks in the lead.
        // THE TITLE'S SEAM (prd §915): the object is the name, and the
        // qualifier the bridge appended after ` — ` is the line's first clause.
        // THE MONEY ROW'S WORDS (prd §1414): a swap or a Safe sentence is
        // read into the three slots — the pair or the act as the name, what
        // came in on the right, what went out or the count on the line — so
        // the one-line name is not cut. Any other title keeps its seam.
        let words = moneyColumn ? WalletRowWords.read(titleText) : nil
        let seam = words.map { (name: $0.name, line: $0.qualifier) } ?? TitleSeam.split(titleText)
        let name = underNeedsYou ? NeedsYouWords.name(seam.name) : seam.name
        let said = underNeedsYou ? NeedsYouWords.qualifier(seam.line) : seam.line
        // A tag payment zk.money has collected says so (prd §2054).
        let arrived = moneyColumn ? ZkMoneyArrivals.shared.word(for: thing) : nil
        let lead = [arrived ?? words?.clause, said].compactMap { $0 }
        let qualifier = lead.isEmpty ? nil : lead.joined(separator: " · ")
        DSFeedRow(name: imageOnly ? thing.source : name,
                  emphasized: emphasized, done: done, ripple: rippleIndex,
                  line: imageOnly ? nil
                      : notePreview ? previewLine
                      : line(project: project, leader: leader, qualifier: qualifier),
                  leadIsPicture: isPicture(leader),
                  face: personFace,
                  trailingBesideLine: artTrails,
                  yourWords: !imageOnly && Pinboard.isNote(thing)) {
            leaderView
                .overlay(alignment: .bottomTrailing) {
                    if thing.isFlagged {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .dsGlyph(.tick, weight: .regular)
                            .foregroundStyle(DS.destructive)
                            .padding(3)
                            .background(Circle().fill(.black.opacity(0.55)))
                    }
                }
                // ONE CYCLE (prd §901): a row that lands while you look, or
                // whose title moves in place, turns its lead over and back —
                // to the app's mark, or to its dock category's glyph when the
                // lead already is the app's mark (§1689). The ledger's rows
                // keep §171's ripple as their one motion on a retitle. The
                // landing is the thing's ARRIVAL (`LandingLedger`, §901b).
                .leadCycle(source: thing.source, id: thing.id,
                           fact: thing.title, index: rippleIndex,
                           cyclesOnChange: !moneyColumn,
                           restsOnMark: leader == .glyph)
        } trailing: {
            if artTrails, let art = thing.previewImageURL {
                // **EVERY ACTIVITY ROW IS ONE HEIGHT (prd §1810).** The
                // picture a like or a post carries rode under the name at
                // the tile's size, so those rows stood twice as tall as the
                // rest; on Activity it rides the trailing edge at the lead's.
                RemoteThumb(urlString: art, size: DS.Mark.row,
                            fallback: thing.source,
                            perishable: thing.source == "Twitch")
            } else {
            VStack(alignment: .trailing, spacing: 1) {
                // The words' figure leads (prd §1810): a card's row would
                // draw the transfer's own beside the sentence's.
                if let figure = words?.figure {
                    // Money that came in (prd §1987) in the received ink
                    // unless the symbol is flagged a look-alike; everything
                    // else in the primary ink: what left you, a move between
                    // your own accounts (§1550), a card's spend (§1810).
                    Text(figure)
                        .dsText(.fact15).fontWeight(.semibold)
                        .monospacedDigit()
                        // What stayed yours (a swap, a buy, a move) is grey
                        // and unsigned (prd §2025).
                        .foregroundStyle(words?.received == true && !thing.hasSecurityFlag("symbol") ? DS.confirmInk
                                         : words?.stayed == true && words?.spent != true ? DS.textSecondary
                                         : DS.textPrimary)
                        .lineLimit(1)
                } else if let money = moneyAmount {
                    Text(money.text)
                        .dsText(.fact15).fontWeight(.semibold)
                        .monospacedDigit()
                        .foregroundStyle(money.received && !thing.hasSecurityFlag("symbol")
                                         ? DS.confirmInk : DS.textPrimary)
                        .lineLimit(1)
                } else if let figure = titleFigure {
                    Text(figure)
                        .dsText(.fact15).fontWeight(.semibold)
                        .monospacedDigit()
                        .foregroundStyle(DS.textPrimary)
                        .lineLimit(1)
                }
                if live {
                    DSFeedLive()
                } else if let countdown {
                    // Primary ink at `label12`'s medium weight (prd §900):
                    // blue is for what you can tap, and this is a clock
                    // still ahead of you — the one time a row keeps (§902).
                    Text(countdown).dsText(.fact15).foregroundStyle(DS.textPrimary)
                } else if isAlarm {
                    // THE AGE IS GONE (prd §902 — user: "do we even need the
                    // time stamps? … who cares if it already says today").
                    // The day header says when. The one age that stays is an
                    // alarm-class arrival's, in the state's own red: a
                    // dispute or a deadline that landed since you left is a
                    // fact the row may not drop (§83).
                    LiveTimeText(date: thing.capturedAt, color: DS.destructiveInk)
                } else if let stamp {
                    // The Notes room's clock (prd §969) — the room has no day
                    // header to say when, so the row does, in the line's ink.
                    LiveTimeText(date: stamp, color: DS.textSecondary)
                } else if let eventClock {
                    // **AN EVENT'S START STANDS AT THE RIGHT EDGE (prd §1472,
                    // moving §767's line).** Every other row in the Feed keeps
                    // its time there, so Day's rows held the one clock out of
                    // the column, under the title. The trailing slot is where
                    // §902 keeps a clock, in the line's ink and size.
                    Text(eventClock)
                        .dsText(.fact15)
                        .monospacedDigit()
                        .foregroundStyle(DS.textSecondary)
                        .lineLimit(1)
                }
            }
            }
        } below: {
            if artTrails {
                // On the trailing edge (prd §1810).
            } else if imageOnly {
                // A wordless screenshot (prd §218): the picture IS the row, so
                // it takes the content slot and the name says only where from.
                PhotoWell(thing: thing)
                    .frame(width: 104, height: 58)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.control,
                                                style: .continuous))
                    .macHoverBloom()
                    .padding(.top, DS.Space.s1)
            } else if Self.artRidesBesideIdentity(thing), let art = thing.previewImageURL {
                // The art that rode BESIDE the identity (right of the title)
                // moves under the name, at the tile size every strip uses
                // (prd §730). The day's anchor (§254) keeps its wide frame.
                DSFeedTiles {
                    if wideArt {
                        RemoteArt(urlString: art,
                                  width: MediaShape.rowArtWidth(.still),
                                  height: MediaShape.rowArtHeight,
                                  fallback: thing.source,
                                  perishable: thing.source == "Twitch")
                            .overlay(alignment: .bottomLeading) {
                                if PosterFrame.isVideo(art) {
                                    VideoMark(size: 16).padding(DS.Space.s1)
                                }
                            }
                    } else {
                        RemoteThumb(urlString: art, size: DS.Mark.tile,
                                    fallback: thing.source,
                                    perishable: thing.source == "Twitch")
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ThingVoice.rowLabel(for: thing,
                                                // A swap's drawn name drops its verb for
                                                // the glyph (prd §1555); VoiceOver keeps it.
                                                title: eventClock.map { "\(titleText), \($0)" }
                                                    ?? titleFigure.map { "\(titleText), \($0)" }
                                                    ?? words?.spoken
                                                    ?? titleText,
                                                project: project, live: live,
                                                countdown: countdown,
                                                isNew: isNew,
                                                isAlarm: isAlarm))
    }

    /// The row's picture rides the trailing edge at the lead's size: on
    /// Activity, where a row is its title and nothing under it (prd §1810).
    private var artTrails: Bool {
        titleOnly && groupedSource == nil && !imageOnly && Self.artRidesBesideIdentity(thing)
    }

    /// The lead, in the ladder `leader` resolves. Always inside the anatomy's
    /// 26pt frame; a circle draws at `Face.rowCircle`, as it always did.
    @ViewBuilder var leaderView: some View {
        switch leader {
        case .avatar(let avatar):
            RemoteThumb(urlString: avatar, size: DS.Face.rowCircle,
                        fallback: thing.source, circular: true)
                // The flag outranks the app on that corner.
                .appCorner(thing.isFlagged ? nil : thing.source)
        case .wallet(let addr):
            // **THE WALLET'S OWN FACE, NEVER A BLOCKIE (prd §1551, user:
            // "make sure also an activity we are using the ENS or the Casberi
            // avatar when appropriate").** Your account wears the face you
            // picked (`YouFace`, §1487), a wallet with an ENS or World App
            // picture wears it, and the rest wear `WalletFace`'s tinted
            // mark — the same face the wallet has everywhere else.
            WalletFace(address: addr, size: DS.Face.rowCircle, circular: true)
        case .initial(let sender):
            SenderInitial(sender: sender, size: DS.Face.rowCircle)
        case .chatFace:
            ChatStoredFace(thing: thing, size: DS.Face.rowCircle)
                .appCorner(thing.isFlagged ? nil : thing.source)
        case .brand(let mark):
            BridgeIcon(name: mark, size: DS.Face.rowCircle, circular: true)
        case .carried(let mark):
            // The row's own flag outranks the badge on that corner. Its
            // words name a deposit or a withdrawal the stamp cannot (§1987).
            let act = wordsAct ?? WalletActionMark.action(direction: thing.transferDirection,
                                                          sourceRef: thing.sourceRef)
            WalletMarkView(mark: .kind(thing.kind, symbol: act.symbol, tint: Color(hex: act.hex),
                                       badge: thing.isFlagged ? nil : mark),
                           size: DS.Face.rowCircle)
        case .act(let act):
            WalletMarkView(mark: .kind(thing.kind, symbol: act.symbol, tint: Color(hex: act.hex)),
                           size: DS.Face.rowCircle)
        case .publisher(let publisher):
            RemoteThumb(urlString: publisher, size: DS.Mark.row, fallback: thing.source)
        case .thumb(let image, let perishable, let circular):
            RemoteThumb(urlString: image,
                        size: circular ? DS.Face.rowCircle : pictureSize,
                        fallback: thing.source,
                        perishable: perishable, circular: circular)
        case .screenshot, .photoData:
            PhotoWell(thing: thing, size: pictureSize)
        case .glyph:
            BridgeIcon(name: thing.source, size: DS.Mark.row,
                       symbol: BridgeIcon.noteSymbol(for: thing))
        }
    }

    /// Who and where, as ONE `Text` (prd §744): the source's name first when
    /// the room mixes sources, then the project label in its source's legible
    /// hue — the hue the trailing label wore since §240, kept on the same words.
    /// THE LINE SAYS WHAT THE LEAD CANNOT (prd §767): an event's start, then
    /// the source's name only where the lead is not already the source's own
    /// mark, then the project. A calendar row led by the Calendar mark and
    /// lined "Calendar" said one fact twice and dropped the clock into the
    /// title to make room. A face, a publisher's icon or a link's picture does
    /// not name the network, so those rows keep the name.
    /// What a note of yours says under its title (prd §983).
    private var previewLine: Text? {
        // A voice note's line leads with its length, then the words after
        // its title (prd §987, §1099): "0:42 · then the courtyards".
        let words = NotePreview.line(title: thing.title, content: thing.content,
                                     isVoice: thing.kind == .voice,
                                     isLocked: NoteLock.isLocked(thing),
                                     from: Highlight.originTitle(of: thing),
                                     length: voiceLength)
        return words.map { Text(verbatim: $0) }
    }

    private func line(project: String?, leader: Leader, qualifier: String? = nil) -> Text? {
        // THE LINE NEVER NAMES THE SOURCE (prd §902 — user: "i don't even
        // want to say the name of the source b/c we have the icon"). §767 let
        // it through where the lead was a face or a picture; the room's
        // mixture is the dock's to say, and the sheet names the source.
        // The project clause is told apart by WEIGHT, in the line's own ink
        // (prd §900). It wore the source's brand hue (2026-08-14), and on one
        // screen that made Telegram's blue a shade from the tint, so "Pavel
        // Durov" read as a link inside a row that is one tap target. Colour
        // that says where a row came from goes (§524); the lead already says
        // it.
        let labelled: Text? = project.map { p in
            Text(p).fontWeight(.medium)
        }
        // The qualifier leads the line (prd §915): what the title said after
        // its seam — the game, the board, the verb — in the line's own ink,
        // before the clock and the project.
        // An event's start left the line for the trailing slot (prd §1472).
        let parts = [qualifier.map { Text(verbatim: $0) },
                     voiceLength.map { Text(verbatim: $0).monospacedDigit() }, labelled]
            .compactMap { $0 }
        guard let first = parts.first else { return nil }
        return parts.dropFirst().reduce(first) { $0 + Text(verbatim: " · ") + $1 }
    }
}

/// ONE minute tick for the whole app (2026-07-30) — the clock every relative
/// timestamp reads.
///
/// `LiveTimeText` wrapped itself in `TimelineView(.periodic(by: 60))`, which
/// meant one independently scheduled timeline PER ROW: every row of the active
/// feed, plus both mounted pager neighbours, each waking the main thread on its
/// own 60s cadence — including the rows reading "5d", whose label cannot change
/// for another 19 hours. One shared source costs one timer and lets a row opt
/// out of the subscription entirely (see `LiveTimeText.body`).
@MainActor @Observable
final class MinuteClock {
    static let shared = MinuteClock()
    /// Bumped every 60s. Reading it in a body is what subscribes that body.
    private(set) var minute = 0
    private var timer: Timer?

    private init() {
        // `.common` mode so the tick survives a scroll — the default run-loop
        // mode is suspended while a scroll view tracks, which is exactly when
        // these labels are being looked at.
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.minute &+= 1 }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}

/// A relative time ("3m", "2h", "5d") that stays true — it re-renders each
/// minute instead of going stale with the row (§9 polish). Moved here from
/// the now-deleted ThingRow.swift (2026-07-21): BandRow is the row every
/// shaped feed actually uses, and this is the clock every one of them reads.
struct LiveTimeText: View {
    let date: Date
    var color: Color = DS.textTertiary
    private let clock = MinuteClock.shared

    /// Whether this row's label can still move within a session. Under a day,
    /// it reads minutes then hours and has to keep up; past a day it reads
    /// whole days, and the next change is up to 24 hours out — nothing a
    /// minute tick can usefully deliver. Future stamps (an event, a dated
    /// reminder) count the same distance the other way, hence `abs`.
    private var ticking: Bool { abs(date.timeIntervalSinceNow) < 86_400 }

    var body: some View {
        // The subscription IS this read: touching `clock.minute` registers
        // this body with the shared clock's observation, and skipping it
        // leaves a day-old row genuinely unsubscribed rather than merely
        // re-rendering to the same string once a minute.
        let _ = ticking ? clock.minute : 0
        let label = Self.short(date)
        // "2h" → "3h" rolls its digit (the Clock app's grammar) instead
        // of swapping — the change is the moment (motion pass 2026-07-11).
        Text(label)
            .dsText(.subhead12)
            .foregroundStyle(color)
            // TABULAR, because it ROLLS (prd §586). `.numericText()` morphs
            // one digit into the next, and on proportional digits each frame
            // of that morph is a different width — so "9m" → "10m" reflows the
            // row's trailing edge while it animates. This is the most-drawn
            // changing number in the app (every feed row has one), so it is
            // also the most visible place for that shift.
            //
            // Letters are untouched by the modifier, so "Yesterday" and "2h
            // ago" set exactly as before.
            .monospacedDigit()
            .contentTransition(.numericText())
            .animation(DS.Motion.standard, value: label)
            .accessibilityLabel(Self.spoken(date))
    }

    /// A stamp AHEAD is not an age (2026-07-27, the calendar-room pass): an
    /// event two days out ran the same arithmetic on a negative interval, hit
    /// the `max(1, …)` clamp and rendered "1m" — a row that hadn't happened
    /// yet wearing "a minute ago". Anything in the future says when it IS.
    /// Only the perishable kinds (events, dated reminders) ever carry a future
    /// `capturedAt`, so this branch is unreachable for a landed capture.
    static func short(_ date: Date) -> String {
        let s = Date.now.timeIntervalSince(date)
        return s < 0 ? String(localized: "in \(units(-s))") : units(s)
    }

    private static func units(_ s: TimeInterval) -> String {
        if s < 3600 { return "\(max(1, Int(s / 60)))m" }
        if s < 86_400 { return "\(Int(s / 3600))h" }
        return "\(Int(s / 86_400))d"
    }

    /// The same instant, said out loud. "2h" is a glance; VoiceOver reads the
    /// abbreviation as a bare letter, so the spoken form spells the unit.
    static func spoken(_ date: Date) -> String {
        let s = Date.now.timeIntervalSince(date)
        guard s >= 0 else { return String(localized: "in \(spokenUnits(-s))") }
        return String(localized: "\(spokenUnits(s)) ago")
    }

    private static func spokenUnits(_ s: TimeInterval) -> String {
        if s < 3600 {
            let m = max(1, Int(s / 60))
            return m == 1 ? String(localized: "1 minute") : String(localized: "\(m) minutes")
        }
        if s < 86_400 {
            let h = Int(s / 3600)
            return h == 1 ? String(localized: "1 hour") : String(localized: "\(h) hours")
        }
        let d = Int(s / 86_400)
        return d == 1 ? String(localized: "1 day") : String(localized: "\(d) days")
    }
}

/// A row said out loud (2026-07-21).
///
/// A feed row is one thing, so VoiceOver should hear one sentence — kind,
/// title, where it came from, why it's here, when — rather than stepping
/// through an icon, a title, a context word and a "2h" fragment as four
/// unrelated elements. Every shaped row composes its label here so the feed
/// speaks one grammar, and so a fact that is visual-only (the scam flag riding
/// the icon, the strikethrough that means done) still reaches someone who
/// never sees it.
enum ThingVoice {
    static func rowLabel(for thing: Thing, title: String, project: String? = nil,
                         live: Bool = false, countdown: String? = nil,
                         isNew: Bool = false, isAlarm: Bool = false) -> String {
        var parts: [String] = [thing.kind.typeTag, title]
        if thing.source != thing.kind.typeTag {
            parts.append(String(localized: "from \(thing.source)"))
        }
        if let project, !project.isEmpty { parts.append(project) }
        // Visual-only facts, spoken. A safety flag is a 9pt glyph on the row
        // icon and it is the whole warning — silent, it does not exist. And
        // the spoofed-symbol case is worse than visual: VoiceOver reads
        // "ÚЅDС" and "USDC" identically, so for that reader the flag is the
        // ONLY difference between the two rows.
        if thing.hasSecurityFlag("poisoning") {
            parts.append(String(localized: "Warning, possible scam address"))
        }
        if thing.hasSecurityFlag("symbol") {
            parts.append(String(localized: "Warning, this token's symbol imitates another"))
        }
        // Sighted or not, the row's own words say "Sent" — and this is the
        // only thing that says it didn't happen.
        if thing.hasSecurityFlag("spam") {
            parts.append(String(localized: "Warning, this transfer is spam, you did not send it"))
        }
        // Visual-only, same as the flags above: the tinted time text IS the
        // whole signal, so a reader who can't see color needs the word.
        if isAlarm { parts.append(String(localized: "needs attention")) }
        else if isNew { parts.append(String(localized: "new")) }
        if thing.mark == .done { parts.append(String(localized: "done")) }
        if live { parts.append(String(localized: "live now")) }
        else if let countdown, !countdown.isEmpty { parts.append(countdown) }
        else { parts.append(LiveTimeText.spoken(thing.capturedAt)) }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}


/// The fat token row (prd §102, 2026-07-17, approved mock; supersedes Option
/// A's sparkline-in-the-band): the coin leads at 38pt, the name sits over
/// "SYMBOL · $94.1B cap", and the right stack is the live price in the
/// rounded display voice over a solid state pill. The pill carries direction
/// alone, number-first, so color is never the only voice; no timestamp (a
/// watchlist row's "watched N days ago" was already ruled noise, 2026-07-15).
/// Its own struct like MusicRow/ExcerptRow — the caller (FeedScreen's
/// shapedRow) mounts it only when a pulse EXISTS and falls back to the plain
/// band + timestamp until one lands, so this view never fakes a price.
struct TokenRow: View {
    let thing: Thing
    let pulse: TokenPulse.Pulse

    /// Liveness guard (build 188 — see `ThingRowKeying.swift`). SwiftUI
    /// re-evaluates a LEAF view's body on the model's own observation,
    /// independent of the parent that made it, so a guard in the parent's
    /// `ForEach` closure cannot protect a row already in the tree. The
    /// original body moved to `liveBody`; everything it reads now sits behind
    /// this check.
    var body: some View {
        if thing.isLive { liveBody }
    }

    @ViewBuilder private var liveBody: some View {
        // ONE ANATOMY (prd §744): a 36pt disc and a semibold name made the
        // token the loudest row in any room it landed in. It keeps the one
        // thing that is its content — the price where the time would be.
        DSFeedRow(name: tokenName, line: DSFeed.line(vitals)) {
            if let image = thing.previewImageURL, !image.isEmpty {
                RemoteThumb(urlString: image, size: DS.Face.rowCircle, fallback: thing.source,
                            circular: true)
            } else {
                BridgeIcon(name: thing.source, size: DS.Mark.row)
            }
        } trailing: {
            VStack(alignment: .trailing, spacing: 1) {
                Text(TokenChartStyle.priceText(pulse.price))
                    .dsText(.price17)
                    .foregroundStyle(DS.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                TokenDeltaPill(change: pulse.change24h, label: "",
                               compact: true, solid: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(tokenName), \(TokenChartStyle.priceText(pulse.price)), \(TokenChartStyle.changeText(pulse.change24h))"))
    }

    /// "Solana" out of "Solana · $SOL" — via the format's one parser
    /// (`TokensAsk.name/symbol`), never re-split here (review 2026-07-17: a
    /// third inline parser had already drifted from the canonical one).
    private var tokenName: String { TokensAsk.name(of: thing.title) }

    /// "SOL · $94.1B cap" — the symbol plus the market size the pulse
    /// carried. FDV stands in, labeled as FDV, when the source reported no
    /// cap; neither reported → the symbol stands alone; no symbol either →
    /// no line (never an invented number).
    private var vitals: String? {
        let parsed = TokensAsk.symbol(of: thing.title)
        let symbol: String? = parsed == thing.title ? nil : parsed
        let scale: String? = if let cap = pulse.marketCap {
            "\(TokenStats.compact(cap)) cap"
        } else if let fdv = pulse.fdv {
            "\(TokenStats.compact(fdv)) FDV"
        } else { nil }
        let joined = [symbol, scale].compactMap(\.self).joined(separator: " · ")
        return joined.isEmpty ? nil : joined
    }
}


/// The 24h price line (Option A, 2026-07-10): 2pt round stroke, no axes, no
/// dots — the signed percent beneath carries the number, the line carries
/// the shape. Green up / red down is state (the color law's third permitted
/// job), matching the confirm/destructive family. Feed rows retired it for
/// the fat token anatomy (TokenRow, 2026-07-17); TokenWatchScreen's
/// management rows still wear it.
struct Sparkline: View {
    let closes: [Double]
    let up: Bool

    /// The move the curve draws, as a percentage — the only unit that is true
    /// for every row this component serves (tokens, stocks, market points).
    ///
    /// `up` is the CALLER's verdict and stays the one that decides the stroke,
    /// so the drawing is untouched; the sentence prefers the closes when they
    /// can be read, because they carry the size the flag cannot. A first close
    /// of zero yields no percentage — dividing by it would invent one — so the
    /// figure falls back to the flag's bare direction.
    private var spoken: String {
        guard let first = closes.first, let last = closes.last, first != 0 else {
            return FigureVoice.trend(direction: up ? .up : .down, move: nil)
        }
        let change = (last - first) / abs(first)
        return FigureVoice.trend(direction: .of(change: change),
                                 move: TokenChartStyle.changeText(change))
    }

    var body: some View {
        Canvas { ctx, canvasSize in
            guard closes.count >= 2,
                  let lo = closes.min(), let hi = closes.max() else { return }
            let span = hi - lo
            let inset: CGFloat = 1   // half the stroke, so peaks aren't clipped
            let stepX = (canvasSize.width - inset * 2) / CGFloat(closes.count - 1)
            var path = Path()
            for (i, close) in closes.enumerated() {
                let t = span > 0 ? (close - lo) / span : 0.5
                let point = CGPoint(
                    x: inset + CGFloat(i) * stepX,
                    y: inset + CGFloat(1 - t) * (canvasSize.height - inset * 2))
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            // A DASHED stroke when the line is down (2026-07-21): direction
            // was hue alone, and this component is reusable — the one call
            // site that pairs it with a signed number can't vouch for the
            // next. Solid-up / dashed-down survives greyscale.
            ctx.stroke(path, with: .color(up ? DS.confirm : DS.destructive),
                       style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round,
                                          dash: up ? [] : [3, 2]))
        }
        .frame(width: 46, height: 14)
        // The label carried DIRECTION and nothing else, so a curve that had
        // crept a tenth of a percent and one that had halved were the same
        // three words. The dash above already survives greyscale; this is the
        // same fact for someone who never sees the stroke at all.
        .accessibilityLabel(Text(spoken))
        // A draw-on reveal was built here and REVERTED (review 2026-07-11):
        // row @State resets on List recycling, so the wipe replayed on every
        // scroll pass — motion claiming a data arrival that didn't happen.
        // The draw-in belongs where data actually lands (the Home chart,
        // prd 36q); a row's one arrival animation is RowEntrance's.
    }
}


/// The one remote-image pipeline behind RemoteThumb and PostMedia (extracted
/// 2026-07-13 — the two views had grown twin copies of the same fetch/decode/
/// downsample/cache dance). The loader owns the shared decoded cache and the
/// session dead-URL set; the views stay thin rendering shells that decide
/// what each outcome LOOKS like (glyph fallback vs collapsed block).
@MainActor
enum RemoteImageLoader {
    enum Outcome {
        /// Decoded and downsampled. `fresh` says the bytes just arrived over
        /// the network (fade in — arrival, never a pop) as opposed to a cache
        /// hit the session already knew (assign flat — a known image
        /// re-appearing softly would read as re-loading).
        case image(UIImage, fresh: Bool)
        /// The network failed THIS attempt — an answer for this appearance
        /// only (retry on recycle), never blacklisted.
        case transientFailure
        /// The URL served non-image bytes (a delisted Steam header's 404
        /// page) — dead for the session, so scrolling stops re-fetching it.
        case dead
    }

    /// One decoded-image cache for every remote image, bounded by COST
    /// (decoded bitmap bytes): a card-width post image is ~30× a 26pt thumb,
    /// so no count limit can speak for both — RemoteThumb's old 120-entry
    /// limit was a proxy for the few-MB memory bound that cost accounting
    /// now states directly.
    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.totalCostLimit = 48 * 1024 * 1024
        return c
    }()

    /// URLs that served non-image bytes. Without this, every scroll pass
    /// over a dead-URL row re-issues the request — the CDN's 404 carries no
    /// cache headers, so URLCache stores nothing. Session-scoped on purpose:
    /// a redeploy can revive art.
    private static var dead: Set<String> = []

    /// The decoded cache keys on URL AND pixel side — one Apple Music cover
    /// renders at 26pt in the All band and 44pt in MusicRow; a URL-only key
    /// served the 78px thumb into the 132px slot, blurry for the session
    /// (review 2026-07-11).
    private static func key(_ urlString: String, _ side: CGFloat) -> NSString {
        "\(Int(side))|\(urlString)" as NSString
    }

    static func isDead(_ urlString: String) -> Bool { dead.contains(urlString) }

    // MARK: Disk cache (survives cold launch — 2026-07-24)

    /// The in-memory `cache` above is the hot path but dies with the process,
    /// so every relaunch re-downloaded every thumbnail on the first scroll.
    /// This is the backstop: downsampled thumbnails, keyed by the SAME
    /// url+pixel-side identity, written under Caches (the OS may evict it
    /// under storage pressure, which is correct for a cache) and read on a
    /// memory miss before the network. Bounded by a throttled trim.
    private static let diskDir: URL? = {
        guard let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        else { return nil }
        let dir = base.appendingPathComponent("RemoteImageCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
    private static let diskBudget = 80 * 1024 * 1024   // ~80MB of thumbnails

    private static func diskURL(_ urlString: String, _ side: CGFloat) -> URL? {
        guard let dir = diskDir else { return nil }
        // A hash of the memory key — URLs carry slashes/query and can be long,
        // so a fixed-width digest is the only safe filename. Collision-free in
        // practice (SHA-256), so a hit is never the wrong image.
        let digest = SHA256.hash(data: Data(String(key(urlString, side)).utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return dir.appendingPathComponent(name).appendingPathExtension("img")
    }

    /// Decoded downsampled image from disk, or nil. Off the main actor (this
    /// enum is nonisolated), so the file read never blocks a frame.
    private static func diskImage(_ urlString: String, _ side: CGFloat) -> UIImage? {
        guard let durl = diskURL(urlString, side),
              let data = try? Data(contentsOf: durl),
              let img = UIImage(data: data) else { return nil }
        return img
    }

    /// Persist an already-downsampled thumb. PNG when the image carries alpha
    /// (logos/icons — a JPEG would flatten transparency to black), JPEG
    /// otherwise (photos — far smaller). Best-effort; a write failure just
    /// means a future re-download.
    private static func writeDisk(_ image: UIImage, _ urlString: String, _ side: CGFloat) {
        guard let durl = diskURL(urlString, side) else { return }
        let hasAlpha: Bool = {
            guard let info = image.cgImage?.alphaInfo else { return true }
            switch info {
            case .none, .noneSkipFirst, .noneSkipLast: return false
            default: return true
            }
        }()
        guard let data = hasAlpha ? image.pngData() : image.jpegData(compressionQuality: 0.8)
        else { return }
        try? data.write(to: durl, options: .atomic)
        trimDiskIfNeeded()
    }

    private static let trimLock = NSLock()
    nonisolated(unsafe) private static var lastTrim = Date.distantPast
    /// Trim the disk cache to budget, oldest-first — throttled to at most once
    /// every few minutes and run detached so a write never waits on it.
    private static func trimDiskIfNeeded() {
        trimLock.lock()
        let due = Date.now.timeIntervalSince(lastTrim) > 300
        if due { lastTrim = .now }
        trimLock.unlock()
        guard due, let dir = diskDir else { return }
        Task.detached(priority: .utility) {
            let fm = FileManager.default
            let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
            guard let files = try? fm.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: keys) else { return }
            var entries = files.compactMap { url -> (URL, Date, Int)? in
                guard let v = try? url.resourceValues(forKeys: Set(keys)) else { return nil }
                return (url, v.contentModificationDate ?? .distantPast, v.fileSize ?? 0)
            }
            var total = entries.reduce(0) { $0 + $1.2 }
            guard total > diskBudget else { return }
            entries.sort { $0.1 < $1.1 }               // oldest first
            let target = diskBudget * 8 / 10           // trim down to 80%
            for (url, _, size) in entries where total > target {
                try? fm.removeItem(at: url)
                total -= size
            }
        }
    }

    /// The synchronous cache probe — a hit lands in the same render pass, so
    /// a recycled row never flashes its placeholder for an image the session
    /// already holds (an await, however short, is a frame).
    static func cachedImage(urlString: String, targetSide: CGFloat) -> UIImage? {
        cache.object(forKey: key(urlString, targetSide))
    }

    /// The average color of an already-loaded image — what a media head's
    /// wash is drawn from (prd §219). Costs one 1×1 redraw of a thumbnail
    /// this view already downloaded, so the tint never adds a request.
    ///
    /// Deliberately the AVERAGE, not a "dominant"/quantized pick: a k-means
    /// palette pass would be a real cost per card and, for the muddy composite
    /// of a video still, lands somewhere close to this anyway. Saturation is
    /// pushed up and lightness pulled toward the middle before it's returned,
    /// because a raw average trends grey — a wash of grey is just dirt on the
    /// card. Returns nil for an image with no drawable bitmap.
    static func averageColor(of image: UIImage) -> UIColor? {
        guard let cg = image.cgImage else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: &pixel, width: 1, height: 1,
                                  bitsPerComponent: 8, bytesPerRow: 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let raw = UIColor(red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255,
                          blue: CGFloat(pixel[2]) / 255, alpha: 1)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard raw.getHue(&h, saturation: &s, brightness: &b, alpha: &a) else { return raw }
        // A nearly colorless average has no hue worth trusting — let the caller
        // fall back to no wash rather than smearing grey over the card.
        guard s > 0.08 else { return nil }
        return UIColor(hue: h, saturation: min(1, s * 1.6),
                       brightness: min(0.85, max(0.4, b * 1.1)), alpha: 1)
    }

    /// Fetch → decode → downsample to `targetSide` pixels. `cached: false`
    /// is the perishable rule (a live-stream frame changes behind its URL):
    /// skip the decoded cache both ways so a second broadcast can't wear the
    /// first broadcast's frame, and never blacklist the URL.
    static func load(urlString: String, targetSide: CGFloat, cached: Bool = true) async -> Outcome {
        #if DEBUG
        // The demo corpus addresses BUNDLED photos through this loader
        // (`DemoSeedAll`), so a seeded mosaic, pin wall or album cover draws a
        // real picture with no request. It has to be a URL because that is what
        // `FeedInsight.Mosaic.Tile` carries — the wall is built from urls, not
        // from stored bytes — and a demo that hotlinks real images is one that
        // breaks on a plane and puts an undisclosed host in the source
        // (`scripts/network-reach-audit.sh`). Debug only: nothing ships a
        // `sample:` url, so this branch cannot fire in a release build.
        if urlString.hasPrefix("sample:"), let bundled = UIImage.demoSample(for: urlString) {
            return .image(bundled, fresh: false)
        }
        #endif
        if dead.contains(urlString) { return .dead }
        if cached, let hit = cache.object(forKey: key(urlString, targetSide)) {
            return .image(hit, fresh: false)
        }
        // Disk backstop (2026-07-24): a relaunch's first scroll paints from
        // disk instead of re-downloading. Already downsampled to `targetSide`,
        // so no re-decode-at-size cost. `fresh: false` — a known image, so it
        // assigns flat rather than fading in like a network arrival.
        if cached, let onDisk = diskImage(urlString, targetSide) {
            let cost = Int(onDisk.size.width * onDisk.size.height
                           * onDisk.scale * onDisk.scale * 4)
            cache.setObject(onDisk, forKey: key(urlString, targetSide), cost: cost)
            return .image(onDisk, fresh: false)
        }
        guard let url = URL(string: urlString),
              let (data, _) = try? await URLSession.shared.data(from: url) else {
            return .transientFailure
        }
        guard !Task.isCancelled else { return .transientFailure }
        guard let full = UIImage(data: data) else {
            if cached { dead.insert(urlString) }
            return .dead
        }
        // Downsample off the main thread — a wall of full-res images would
        // otherwise decode at display size on every scroll pass.
        let thumb: UIImage = await withCheckedContinuation { cont in
            full.prepareThumbnail(of: CGSize(width: targetSide, height: targetSide)) {
                cont.resume(returning: $0 ?? full)
            }
        }
        guard !Task.isCancelled else { return .transientFailure }
        if cached {
            let cost = Int(thumb.size.width * thumb.size.height
                           * thumb.scale * thumb.scale * 4)
            cache.setObject(thumb, forKey: key(urlString, targetSide), cost: cost)
            writeDisk(thumb, urlString, targetSide)   // survive cold launch
        }
        return .image(thumb, fresh: true)
    }
}


/// A cached remote thumbnail for a feed row — a Pinterest pin's image, loaded
/// from the URL captured at ingest, through RemoteImageLoader (downsampled to
/// the thumbnail size so a wall of full-res pins can't bloat memory). A dead
/// URL falls back to the bridge glyph — what "no image" looks like everywhere
/// else — never a gray hole (2026-07-10: a 404'd Steam header or expired
/// frame must not read worse than having no art at all).
struct RemoteThumb: View {
    let urlString: String
    // The row's face tier (the same 30pt `DS.Mark.row` names): a thumb
    // standing in a row's lead is a face (`face-ramp-audit.py`).
    var size: CGFloat = DS.Face.row
    /// The bridge whose glyph stands in when the URL turns out dead.
    var fallback: String? = nil
    /// A perishable image (a live-stream frame) changes behind its URL —
    /// RemoteImageLoader's uncached rule: skip the decoded cache and never
    /// blacklist.
    var perishable = false
    /// A circle clip instead of the app-icon squircle — for author avatars.
    var circular = false
    /// Told once the URL failed, so an owner with a face of its own (a
    /// lettered coin, `WatchFace`) can draw that instead of the glyph.
    var onFailed: (() -> Void)? = nil
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if failed || RemoteImageLoader.isDead(urlString), let fallback {
                BridgeIcon(name: fallback, size: size)
            } else {
                ZStack {
                    DS.fillFaint
                    Image(systemName: "photo")
                        .accessibilityHidden(true)
                        .font(.system(size: size * 0.4, weight: .medium))
                        .foregroundStyle(DS.textTertiary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(circular
            ? AnyShape(Circle())
            : AnyShape(RoundedRectangle(cornerRadius: DS.Radius.appIcon(size), style: .continuous)))
        .task(id: urlString) { await load() }
    }

    private func load() async {
        if RemoteImageLoader.isDead(urlString) { failed = true; onFailed?(); return }
        // Cache hit is instant and also covers a recycled row landing on a new
        // URL (its own key, so a stale pin never shows through) — no fade: an
        // already-known image re-appearing softly would read as re-loading.
        if !perishable,
           let hit = RemoteImageLoader.cachedImage(urlString: urlString, targetSide: size * 3) {
            image = hit; return
        }
        // A recycled row: drop the previous pin before the new one arrives.
        image = nil
        failed = false
        switch await RemoteImageLoader.load(urlString: urlString, targetSide: size * 3,
                                            cached: !perishable) {
        case .image(let thumb, let fresh):
            // A freshly downloaded image fades in over the placeholder —
            // arrival, never a pop (the App Store's grammar; motion pass
            // 2026-07-11). The token motion, not an ad-hoc curve; a pure
            // crossfade, so Reduce Motion needs no gate.
            if fresh { withAnimation(DS.Motion.standard) { image = thumb } }
            else { image = thumb }
        case .transientFailure:
            // Glyph now, retry on recycle. A cancelled task is not a failure
            // — leave the state for the next appearance to reset.
            failed = !Task.isCancelled
            if failed { onFailed?() }
        case .dead:
            failed = true
            onFailed?()
        }
    }
}


/// A remote image drawn at the MEDIUM's own proportions (prd §219, 2026-07-25)
/// rather than squeezed into `RemoteThumb`'s square. Same loader, same cache,
/// same dead-URL fallback — the only difference is that width and height are
/// given separately, so a 16:9 frame arrives as a frame.
///
/// `freshness` is the decay wash (`MediaShape.freshness`): art drains of color
/// as it ages down the feed. 1 is a no-op, so a caller that doesn't opt in
/// pays nothing.
struct RemoteArt: View {
    let urlString: String
    let width: CGFloat
    let height: CGFloat
    /// The bridge whose glyph stands in when the URL turns out dead.
    var fallback: String? = nil
    /// A perishable image (a live-stream frame) changes behind its URL.
    var perishable = false
    var freshness: Double = 1
    var cornerRadius: CGFloat = DS.Radius.control
    @State private var image: UIImage?
    @State private var failed = false

    /// Downsample target — the LONG side, so a wide frame isn't decoded to
    /// its height and then upscaled across.
    private var targetSide: CGFloat { max(width, height) * 3 }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if failed || RemoteImageLoader.isDead(urlString), let fallback {
                ZStack {
                    DS.fillFaint
                    BridgeIcon(name: fallback, size: min(width, height) * 0.62)
                }
            } else {
                ZStack {
                    DS.fillFaint
                    Image(systemName: "photo")
                        .accessibilityHidden(true)
                        .font(.system(size: min(width, height) * 0.34, weight: .medium))
                        .foregroundStyle(DS.textTertiary)
                }
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .saturation(freshness)
        .task(id: urlString) { await load() }
    }

    private func load() async {
        if RemoteImageLoader.isDead(urlString) { failed = true; return }
        if !perishable,
           let hit = RemoteImageLoader.cachedImage(urlString: urlString, targetSide: targetSide) {
            image = hit; return
        }
        image = nil
        failed = false
        switch await RemoteImageLoader.load(urlString: urlString, targetSide: targetSide,
                                            cached: !perishable) {
        case .image(let art, let fresh):
            if fresh { withAnimation(DS.Motion.standard) { image = art } }
            else { image = art }
        case .transientFailure:
            failed = !Task.isCancelled
        case .dead:
            failed = true
        }
    }
}


/// The media row (prd §219, 2026-07-25) — a media source's native anatomy, the
/// same permission `MusicRow` has had since 2026-07-11: in its own room the art
/// leads at the medium's real proportions instead of the All feed's 26pt
/// square. A YouTube still arrives 85×48, a Steam header 103×48, a podcast
/// cover 48×48, a Pinterest pin 32×48 — one row height, so the feed keeps a
/// single rhythm while each medium keeps its shape.
///
/// The art also carries the AGE, as saturation (`MediaShape.freshness`): the
/// top of the feed is in full color and drains as you scroll back. That's the
/// "am I behind?" read with no digit in it, and it claims nothing the record
/// can't support — it charts the item's own age, which the timestamp beside it
/// already says out loud. A live row never decays.
struct MediaRow: View {
    let thing: Thing
    let art: MediaShape.Art
    /// Live RIGHT NOW, from the source's own live set — same honesty contract
    /// as `BandRow.live`: derived from the source, never from the row's age.
    var live: Bool = false

    private var done: Bool { thing.mark == .done }

    /// The channel, show, or publication — stamped into `authorHandle` at
    /// ingest by every feed-follow bridge. Nil on a source that names nothing
    /// there (Steam: the game IS the title), and then the row simply has no
    /// subtitle rather than inventing one.
    private var byline: String? {
        guard let handle = thing.authorHandle?.trimmingCharacters(in: .whitespaces),
              !handle.isEmpty, handle != thing.title else { return nil }
        return handle
    }

    private var freshness: Double {
        live ? 1 : MediaShape.freshness(of: thing.capturedAt)
    }

    /// Liveness guard (build 188 — see `ThingRowKeying.swift`). SwiftUI
    /// re-evaluates a LEAF view's body on the model's own observation,
    /// independent of the parent that made it, so a guard in the parent's
    /// `ForEach` closure cannot protect a row already in the tree. The
    /// original body moved to `liveBody`; everything it reads now sits behind
    /// this check.
    ///
    /// MISSING until 2026-08-06, and the audit could not see it: check 5
    /// clears a struct that mentions `isLive`/`.live` anywhere in its extent,
    /// and this one's DOC COMMENT says "`BandRow.live`" — so a sentence about
    /// another row's flag stood in for a guard on this one. Exactly the
    /// negative-guard-reads-the-prose trap `cursor-selftest.sh` and
    /// `obsidian-selftest.sh` both paid for; worth fixing the audit to strip
    /// comments before matching, which is a `scripts/` change, not this file's.
    var body: some View {
        if thing.isLive { liveBody }
    }

    @ViewBuilder private var liveBody: some View {
        let byline = self.byline
        // The title's seam (prd §915): "kestrel live — Factorio" is the name
        // and the game, on the line beside the channel.
        let seam = TitleSeam.split(thing.title)
        // ONE ANATOMY (prd §744): the mark leads, the art moves under the name
        // at tile height and keeps its shape's aspect — a video frame cropped
        // square would lose the frame.
        DSFeedRow(name: seam.name, done: done, line: DSFeed.line(seam.line, byline)) {
            BridgeIcon(name: thing.source, size: DS.Mark.row)
        } trailing: {
            if live { DSFeedLive() }
        } below: {
            if let url = thing.previewImageURL, !url.isEmpty,
               thing.source != "Twitch" || live {
                DSFeedTiles {
                    RemoteArt(urlString: url,
                              width: (MediaShape.rowArtWidth(art) * DS.Mark.tile
                                      / MediaShape.rowArtHeight).rounded(),
                              height: DS.Mark.tile,
                              fallback: thing.source,
                              perishable: thing.source == "Twitch",
                              freshness: freshness)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ThingVoice.rowLabel(for: thing, title: thing.title,
                                                project: byline, live: live))
    }
}


/// Apple Music's own shape (2026-07-11): in the music room, art leads at
/// track size — the 26pt band thumb honors All's rhythm, but a source's
/// shaped feed is allowed its native anatomy, and music's native anatomy is
/// the cover. Title over artist (split from the stored "Title — Artist"),
/// time trailing; same card surface, no new colors.
struct MusicRow: View {
    let thing: Thing

    /// The stored "Title — Artist" splits at the LAST separator (the ingest
    /// appends the artist last, so an artist is the final segment). Known
    /// limit: a title that itself contains " — " with NO artist appended
    /// still splits — undetectable without a stored artist field, and
    /// catalog songs always carry an artist.
    private var parts: (title: String, artist: String?) {
        // One seam for the whole app since prd §915 (`TitleSeam`).
        let seam = TitleSeam.split(thing.title)
        return (seam.name, seam.line)
    }

    @Environment(\.colorScheme) private var scheme

    private var done: Bool { thing.mark == .done }

    /// Liveness guard (build 188 — see `ThingRowKeying.swift`). SwiftUI
    /// re-evaluates a LEAF view's body on the model's own observation,
    /// independent of the parent that made it, so a guard in the parent's
    /// `ForEach` closure cannot protect a row already in the tree. The
    /// original body moved to `liveBody`; everything it reads now sits behind
    /// this check.
    var body: some View {
        if thing.isLive { liveBody }
    }

    @ViewBuilder private var liveBody: some View {
        let parts = self.parts   // one split per render
        // ONE ANATOMY (prd §744): the album art was the 44pt lead; it is a
        // tile under the name now, and the source's mark leads like every row.
        DSFeedRow(name: parts.title, done: done,
                  line: DSFeed.line(parts.artist)) {
            BridgeIcon(name: thing.source, size: DS.Mark.row)
        } trailing: {
            EmptyView()
        } below: {
            if let art = thing.previewImageURL, !art.isEmpty {
                DSFeedTiles {
                    RemoteThumb(urlString: art, size: DS.Mark.tile, fallback: thing.source)
                }
            }
        }
    }
}

/// A mail sender's initial in a colored circle (2026-07-10) — email carries
/// no avatar, so the letter is the identity, the way Mail apps themselves
/// draw unknown senders. Hue is a pure function of the sender string (same
/// trick as the wallet faces): two senders read apart at a glance, the same
/// sender is always the same color. No network, nothing stored.
struct SenderInitial: View {
    let sender: String
    var size: CGFloat = DS.Face.row

    var body: some View {
        // A sender that IS a service we bundle a mark for (a list from Linear
        // or Notion) wears that mark, as Day's Subscriptions tile already
        // does for the same list (`SubscriptionFace.mark`); a person keeps
        // their letter.
        if let mark = SubscriptionFace.mark(for: Self.displayName(of: sender)) {
            BridgeIcon(name: mark, size: size, circular: true)
                .accessibilityLabel("From \(Self.displayName(of: sender))")
        } else {
            letterDisc
        }
    }

    private var letterDisc: some View {
        let letter = Self.letter(of: sender) ?? "?"
        let hue = Double(Self.hash(sender) % 360) / 360.0
        return Circle()
            .fill(Color(hue: hue, saturation: 0.48, brightness: 0.52))
            .frame(width: size, height: size)
            .overlay(
                Text(letter)
                    .font(.custom(DSFont.semibold, fixedSize: size * 0.5))
                    .foregroundStyle(.white)
            )
            .accessibilityLabel("From \(Self.displayName(of: sender))")
    }

    /// "Ana Torres <ana@x.com>" → "A"; "ana@x.com" → "A". nil when the
    /// sender has no letter to give (the row keeps the brand glyph then).
    static func letter(of sender: String) -> String? {
        displayName(of: sender).first { $0.isLetter || $0.isNumber }
            .map { String($0).uppercased() }
    }

    /// The human part of an address: the display name when present,
    /// otherwise the address itself (quotes and brackets stripped).
    static func displayName(of sender: String) -> String {
        var s = sender.trimmingCharacters(in: .whitespacesAndNewlines)
        if let bracket = s.firstIndex(of: "<") {
            let name = s[..<bracket].trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty { s = name } else { s = String(s[s.index(after: bracket)...].dropLast()) }
        }
        return s.trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
    }

    /// djb2 — stable per sender. Case-insensitive:
    /// "Ana <a@x>" and "ana <a@x>" are the same person, same hue.
    private static func hash(_ s: String) -> UInt64 {
        var h: UInt64 = 5381
        for b in s.lowercased().utf8 { h = (h &* 33) &+ UInt64(b) }
        return h
    }
}


// MARK: - All: kind-aware row (now the band, uniformly)


// MARK: - Approval — the consent card (the ONE rhythm-breaker)

/// An agent's ask as a card: provenance eyebrow, the ask, Approve/Deny pills.
/// The card IS the consent surface (S10) — tapping commits, no extra dialog.
struct ApprovalCard: View {
    let thing: Thing
    var onApprove: () -> Void
    var onDeny: () -> Void

    /// WHO is asking leads; when it arrived through a different app that app
    /// reads as a route after it ("the agent · via the app"), and the machine
    /// name stays in the sheet — three flat brand names explained nothing
    /// (ruling 2026-07-06). Sentence case only — no ALL-CAPS eyebrows (design
    /// law, 2026-07-08).
    private var eyebrow: String {
        let asker = thing.provenance.agent ?? thing.provenance.app
        var parts = [asker]
        if thing.provenance.app.lowercased() != asker.lowercased() {
            parts.append("via \(thing.provenance.app)")
        }
        let joined = parts.joined(separator: " · ")
        return joined.isEmpty ? joined : joined.prefix(1).uppercased() + joined.dropFirst()
    }

    /// Liveness guard (build 188 — see `ThingRowKeying.swift`). SwiftUI
    /// re-evaluates a LEAF view's body on the model's own observation,
    /// independent of the parent that made it, so a guard in the parent's
    /// `ForEach` closure cannot protect a row already in the tree. The
    /// original body moved to `liveBody`; everything it reads now sits behind
    /// this check.
    var body: some View {
        if thing.isLive { liveBody }
    }

    @ViewBuilder private var liveBody: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            Text(eyebrow)
                .dsText(.label12)
                .foregroundStyle(DS.textSecondary)
            Text(thing.title)
                .dsText(.heading17).foregroundStyle(DS.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if !thing.content.isEmpty {
                Text(thing.content)
                    .dsText(.subhead12).foregroundStyle(DS.textSecondary)
                    .lineLimit(2)
            }
            HStack(spacing: DS.Space.s2) {
                Button(action: onApprove) {
                    Text("Approve").dsText(.label12).foregroundStyle(.black)
                        .padding(.horizontal, DS.Space.s4).frame(minHeight: 32)
                        .background(DS.confirm, in: Capsule(style: .continuous))
                        .dsTapTarget(Capsule(style: .continuous))
                }
                .buttonStyle(PressSpring())
                Button(action: onDeny) {
                    Text("Deny").dsText(.label12).foregroundStyle(DS.textPrimary)
                        .padding(.horizontal, DS.Space.s4).frame(minHeight: 32)
                        .background(DS.fillFaint, in: Capsule(style: .continuous))
                        .dsTapTarget(Capsule(style: .continuous))
                }
                .buttonStyle(PressSpring())
            }
            .padding(.top, DS.Space.s1)
        }
        .padding(.vertical, DS.Space.s2)
    }
}




// MARK: - Photos: thumb-led row (All) and grid cell (Photos shape)


/// One grid cell (mock P1): the image, title riding the bottom edge over a
/// scrim, day pill on the first photo of each day.
/// One tile in a room's picture grid (prd §910): the picture in the ROOM'S
/// shape, and the caption UNDER it, never on it.
///
/// Until §910 the cell was a 148pt landscape crop of whatever it held, with
/// the day in a black capsule on its top corner and the title on a gradient
/// over its foot. A phone screen is portrait, so the crop showed the middle
/// band of every screenshot and lost the chrome that names one; the capsule
/// was a third pill next to `Chip` and `DSStamp` (§746), carrying a fact the
/// day header now carries; and the scrim put text over the one row you read
/// by looking. The day pill is gone with the grid's own days (the tiles stand
/// under the rows' header now), and the caption is `subhead12` under the
/// picture, the way the Files app draws a name.
struct PhotoCell: View {
    /// The room's cell shape: the picture the room holds decides it, not the
    /// cell.
    enum Shape {
        /// A photograph — a square, centred: Media's every picture (prd §1055),
        /// Snapchat memories, and a wordless picture post. (A screenshot's own
        /// 3:4 tile left with the Photos room, prd §1059.)
        case square
        /// A Pinterest pin — 2:3, the platform's own default, cropped from the
        /// TOP the way Pinterest's grid cuts a long pin: its headline is up
        /// there.
        case pin

        var ratio: CGFloat {
            switch self {
            case .square: 1
            case .pin: 2.0 / 3.0
            }
        }
        var anchor: Alignment { self == .square ? .center : .top }
    }

    let thing: Thing
    var shape: Shape = .square
    /// The line under the tile, or nil for none (2026-07-31, moved under the
    /// picture by prd §910). Passed in rather than always read off
    /// `thing.title`: a screenshot's title is what it SAYS, which at a tile's
    /// width the pixels cannot show; a Snapchat memory's is "Memory · Jan 3,
    /// 2019" — the day header's own fact — so that room passes the capture
    /// PLACE when the export named one, and nothing when it didn't; a file the
    /// camera named passes nothing (`FeedScreen.isCameraName`).
    var caption: String?
    /// Keep the caption's line even when this tile has none: a row in which
    /// another tile has one reserves the line on all three, so the three
    /// pictures keep one height.
    var reservesCaption = false
    /// This tile's picture is one frame of a video (2026-08-18, prd §396).
    /// Passed in rather than derived here, because the two rooms that can hold
    /// one answer the question differently — a connected folder by the file's
    /// own extension, an imported X archive by the tag the importer stamped —
    /// and a leaf view has no business knowing either.
    var video: Bool = false

    /// Liveness guard (build 188 — see `ThingRowKeying.swift`). SwiftUI
    /// re-evaluates a LEAF view's body on the model's own observation,
    /// independent of the parent that made it, so a guard in the parent's
    /// `ForEach` closure cannot protect a row already in the tree. The
    /// original body moved to `liveBody`; everything it reads now sits behind
    /// this check.
    var body: some View {
        if thing.isLive { liveBody }
    }

    @ViewBuilder private var liveBody: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            // The box is the shape's, from the column's width; the well fills
            // it (`PhotoWell`'s fill mode pins the picture to the space it is
            // given, which is what stops a `scaledToFill` image reporting its
            // own size back up and bleeding over its neighbour).
            Color.clear
                .aspectRatio(shape.ratio, contentMode: .fit)
                .overlay { PhotoWell(thing: thing, size: nil, anchor: shape.anchor) }
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
                // A poster frame says it is one. Bottom-trailing, the corner
                // nothing else claims now that the pill and the scrim are gone.
                .overlay(alignment: .bottomTrailing) {
                    if video { VideoMark(size: 22).padding(DS.Space.s2) }
                }
            if let caption, !caption.isEmpty {
                Text(caption)
                    .dsText(.subhead12).foregroundStyle(DS.textSecondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if reservesCaption {
                Text(verbatim: " ").dsText(.subhead12).hidden()
            }
        }
        // The picture notices the cursor (Mac delight, 2026-08-03) — LAST in
        // the chain so the caption blooms with the tile; the bloomed tile
        // rises over its grid neighbours (`zIndex` inside).
        .macHoverBloom()
    }
}

/// Loads the PHAsset behind a screenshot thing; honest fallback is the kind's
/// own hue field (demo things carry no asset).
struct PhotoWell: View {
    let thing: Thing
    var size: CGFloat?   // nil = fill available
    /// Which part of a picture that overflows the well survives the crop, in
    /// fill mode (prd §910): a screenshot keeps its top, a photograph its
    /// centre. Ignored by the sized (square) mode, which is a mark.
    var anchor: Alignment = .center
    /// Read a connected folder's image off the folder when the heal has not
    /// kept its picture yet (prd §1376). The sheet's well only: a grid tile
    /// asking would walk the folder once per tile.
    var readsFolder = false
    @State private var image: UIImage?
    /// The snapshot hide is `PrivacyCover`'s window since 2026-09-05, and this
    /// guard is deliberately KEPT rather than deleted with the root
    /// `.redacted` it was written for. It cost the leak it exists to stop:
    /// `.redacted(.placeholder)` blanks Text and shapes but NOT Image, so until
    /// 2026-07-25 every screenshot thumbnail survived into the app-switcher
    /// snapshot with hidePreviews ON, and nothing in the app read this
    /// environment value at all. A screenshot is the most sensitive thing this
    /// app holds (a bank balance, a private message); an opaque window covers
    /// it now, and this stays correct under any redaction anyone reintroduces.
    @Environment(\.redactionReasons) private var redaction

    /// Liveness guard (build 188 — see `ThingRowKeying.swift`). SwiftUI
    /// re-evaluates a LEAF view's body on the model's own observation,
    /// independent of the parent that made it, so a guard in the parent's
    /// `ForEach` closure cannot protect a row already in the tree. The
    /// original body moved to `liveBody`; everything it reads now sits behind
    /// this check.
    var body: some View {
        if thing.isLive { liveBody }
    }

    @ViewBuilder private var liveBody: some View {
        Group {
            if !redaction.isEmpty {
                // A plain well, the same shape and size the image would be —
                // the layout never shifts, the picture simply isn't there.
                RoundedRectangle(cornerRadius: DS.Radius.control, style: .continuous)
                    .fill(DS.fillFaint)
            } else if size != nil {
                content
            } else {
                // Fill mode (the Photos grid): `.frame(maxWidth: .infinity)` only
                // caps the SIZE the parent proposes — it doesn't stop a
                // `scaledToFill` image from reporting its own (large) intrinsic
                // size back up, which inflated the grid row's ideal width past
                // the screen and let a screenshot bleed over its neighbor cell
                // (user, 2026-07-13). A `GeometryReader` pins the image to
                // whatever space the row actually allocated, same fix already
                // proven in `GenMediaTile` for the same class of leak.
                GeometryReader { geo in
                    content.frame(width: geo.size.width, height: geo.size.height,
                                  alignment: anchor)
                }
            }
        }
        .frame(width: size, height: size)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: size != nil ? DS.Radius.appIcon(size!) : 0,
                                    style: .continuous))
        .task(id: thing.sourceRef) { await load() }
    }

    @ViewBuilder private var content: some View {
        if let image {
            Image(uiImage: image)
                .resizable().scaledToFill()
        } else {
            ZStack {
                thing.kind.hue.opacity(0.22)
                Image(systemName: "photo")
                    .accessibilityHidden(true)
                    .font(.system(size: (size ?? 100) * 0.34, weight: .medium))
                    .foregroundStyle(thing.kind.hue)
            }
        }
    }

    private func load() async {
        guard image == nil else { return }
        // Sample things carry the bundled photo — the demo shows a real
        // image, never a gray well.
        if let ref = thing.sourceRef, ref.hasPrefix("sample:") {
            image = UIImage.demoSample(for: ref)
            return
        }
        // The corpus's own copy first (saved by ScreenshotIngest.heal since
        // 2026-07-10) — instant, and it outlives the Photos original. No
        // fade: stored bytes are ready before first paint, like a bundle
        // image. Decoded through `StoredPixels` (off main, memoised) rather
        // than `UIImage(data:)` here, whose bitmap would decode at draw.
        if let stored = await StoredPixels.prepared(for: thing) {
            image = stored.image
            return
        }
        // A picture the corpus only holds by URL (a Pinterest pin): the same
        // loader and arrival grammar as `RemoteThumb`. A screenshot carries no
        // URL, so it never reaches here.
        if let url = thing.previewImageURL, !url.isEmpty {
            if case .image(let art, let fresh) = await RemoteImageLoader.load(urlString: url,
                                                                              targetSide: 600) {
                if fresh { withAnimation(DS.Motion.standard) { image = art } }
                else { image = art }
            }
            return
        }
        // A connected folder's image the heal has not reached (prd §1376):
        // the sheet reads it now, so it draws while you look.
        if let ref = thing.sourceRef, ref.hasPrefix("files:") {
            if readsFolder, await FilesIngest.fillPicture(thing),
               let stored = await StoredPixels.prepared(for: thing) {
                withAnimation(DS.Motion.standard) { image = stored.image }
            }
            return
        }
        // Only a Photos asset is left, and it is named by its reference. The
        // stored bytes above are read first because a thing with NO reference
        // can carry them: a note's picture (prd §974) drew the placeholder
        // forever when this guard stood at the top.
        guard let ref = thing.sourceRef else { return }
        let assetID = ref.replacingOccurrences(of: "phasset:", with: "")
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: [assetID], options: nil)
        guard let asset = assets.firstObject else { return }
        let side = (size ?? 300) * 3
        let loaded: UIImage? = await withCheckedContinuation { cont in
            let opts = PHImageRequestOptions()
            opts.isNetworkAccessAllowed = true   // iCloud-optimized originals
            opts.deliveryMode = .highQualityFormat
            var reported = false
            PHImageManager.default().requestImage(
                for: asset, targetSize: CGSize(width: side, height: side),
                contentMode: .aspectFill, options: opts
            ) { img, info in
                // Network-backed assets call back twice: a degraded placeholder
                // first, the real image second — waiting past the placeholder so
                // the real download isn't discarded (same fix as GenCover).
                let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                if degraded { return }
                guard !reported else { return }
                reported = true
                cont.resume(returning: img)
            }
        }
        // Same arrival grammar as RemoteThumb (one fade for every image
        // loader, review 2026-07-11) — never two grammars in one scroll.
        withAnimation(DS.Motion.standard) { image = loaded }
    }
}

// MARK: - ChatGPT / Claude: the earned takeaway card

/// Pinned or in-motion chats earn a card — the saved synthesis line IS the
/// content. No buttons (verbs live in the sheet and swipes).
struct TakeawayCard: View {
    let thing: Thing

    /// Liveness guard (build 188 — see `ThingRowKeying.swift`). SwiftUI
    /// re-evaluates a LEAF view's body on the model's own observation,
    /// independent of the parent that made it, so a guard in the parent's
    /// `ForEach` closure cannot protect a row already in the tree. The
    /// original body moved to `liveBody`; everything it reads now sits behind
    /// this check.
    var body: some View {
        if thing.isLive { liveBody }
    }

    @ViewBuilder private var liveBody: some View {
        // ONE ANATOMY (prd §744): the source's name was a 12pt eyebrow over a
        // heading; the mark says the source, the title is the name.
        DSFeedRow(name: thing.title,
                  line: DSFeed.line(thing.content), lineLines: 3) {
            BridgeIcon(name: thing.source, size: DS.Mark.row)
        } trailing: {
            EmptyView()
        }
    }
}

// Reminders retired their own check row (ruling 2026-07-25): the integration
// is read-only, so a reminder renders as the plain band like everything else —
// struck through when done, its state carried by the section it's grouped under
// (FeedScreen's reminders shape), never a check circle that writes nothing.

// MARK: - Notes / chats — the excerpt row (shaped feeds, 2026-07-13)

/// A note's point is its text; a saved conversation's is its opening line.
/// In the notes and chat shapes the row carries an excerpt under the title —
/// same band anatomy (26pt leading slot, time trailing), the body just
/// breathes below the first line. All keeps the plain band.
struct ExcerptRow: View {
    let thing: Thing
    /// How many excerpt lines this shape affords — notes read deeper (3),
    /// a chat's first line is a snippet (2).
    var lines: Int = 3

    /// The body text worth excerpting — nil when the content is empty, says
    /// only what the title already says, or is a bare URL (a link permalink is
    /// plumbing, not prose). "Bare URL" = one whitespace-free token the
    /// detector recognizes — comparing absoluteString to the raw text misses
    /// every scheme-less or normalized link (NSDataDetector rewrites what it
    /// matches).
    ///
    /// The excerpt starts BELOW the title's own line (prd §398, 2026-08-17).
    /// Every importer that names an entry after its opening line — Day One,
    /// Apple Journal, Obsidian, a shared Apple Note — stores the whole body,
    /// so this row drew that line at body size and then immediately again at
    /// subhead size. The old `text != thing.title` guard was written for
    /// exactly this and could not fire: `title` is `titleLine`'s flattened,
    /// 80-clamped output, so it almost never equals the raw body it came from.
    private var excerpt: String? {
        let text = thing.content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains(where: \.isWhitespace), Capture.detectURL(in: text) != nil {
            return nil
        }
        // A chat's transcript is stored oldest first, so its line is the
        // conversation's END — the latest messages, not the first of the last
        // sixty the importer kept (prd §1005).
        if thing.kind == .chat {
            let messages = text.split(separator: "\n").map(String.init)
            return messages.suffix(lines).joined(separator: "\n")
        }
        return IngestSupport.bodyBelowTitle(text, title: thing.title)
    }

    /// Liveness guard (build 188 — see `ThingRowKeying.swift`). SwiftUI
    /// re-evaluates a LEAF view's body on the model's own observation,
    /// independent of the parent that made it, so a guard in the parent's
    /// `ForEach` closure cannot protect a row already in the tree. The
    /// original body moved to `liveBody`; everything it reads now sits behind
    /// this check.
    var body: some View {
        if thing.isLive { liveBody }
    }

    @ViewBuilder private var liveBody: some View {
        // ONE ANATOMY (prd §744): the excerpt is the line, clamped at `lines`.
        // A chat with people is who it's with over its last message (§1615).
        let personChat = ChatFace.isPersonChat(thing)
        DSFeedRow(name: personChat ? ChatFace.name(thing) : thing.title,
                  line: DSFeed.line(personChat ? ChatFace.lastLine(thing) : excerpt),
                  lineLines: personChat ? 1 : lines) {
            if personChat {
                ChatFaceMark(thing: thing)
            } else {
                BridgeIcon(name: thing.source, size: DS.Mark.row)
            }
        } trailing: {
            // No age and no length (prd §902): a count is not a fact you
            // decide on, and the day header says when.
            EmptyView()
        } below: {
            if thing.previewImageData != nil {
                DSFeedTiles {
                    PhotoWell(thing: thing, size: DS.Mark.tile)
                }
            }
        }
    }

    /// "24 turns" for a conversation with an agent, "24 messages" for one with
    /// a person.
    ///
    /// The split reads `AgentSheet.assistant(for:)` rather than a source list
    /// of its own, so the word this row uses and the word the sheet uses can
    /// never disagree — and a fifth agent seat gets the right noun the day its
    /// speaker label lands. A Snapchat thread and an imported DM are the other
    /// half: they carry a `messageCount` too, and "turns" is the wrong word for
    /// people talking.
    ///
    /// Never drawn for a count of 1: "1 turn" over a single-prompt Gemini row
    /// is chrome restating the row's own existence.
    static func lengthLabel(count: Int, source: String) -> String {
        AgentSheet.assistant(for: source) != nil
            ? String(localized: "\(count) turns")
            : String(localized: "\(count) messages")
    }
}


// MARK: - Bluesky — the post card (shaped feeds, 2026-07-13)

/// In its own room a post reads as a post: the author leads (avatar + handle
/// + time), the text sits unclamped (ingest stores one 80-char title line),
/// and an attached image rides at card width — the 26pt thumb is All's
/// rhythm, not the post's. Same card surface; no new colors.
struct PostCard: View {
    let thing: Thing
    /// Show the post WHOLE rather than clamped (2026-08-18, prd §396a).
    ///
    /// Off by default, and on in the X room. The clamp below is right for a
    /// LIVE social room, where a row is a glance at something still happening
    /// and the sheet is one tap away — but an imported archive is not a feed.
    /// Its rows are the person's own sentences, written years ago, and the
    /// words are the entire content of the room: a post cut at six lines with
    /// no way to see that it was cut is the room failing at the one thing it
    /// exists for.
    ///
    /// Deliberately NOT flipped on for the live social rooms in the same
    /// pass. Their rows carry fetched media, quote cards and engagement lines
    /// that an archive row does not, so unclamping there changes the rhythm of
    /// a scrolling feed rather than finishing a record — a separate decision,
    /// on separate evidence.
    var whole: Bool = false

    /// Who the post is by — `SocialRoomSource.author(of:)`, which is where the
    /// three copies of this became one (prd §756). The empty-handle fallback
    /// lives there.
    /// On Activity, where a row is its title alone (prd §1497).
    @Environment(\.dsTitleOnly) private var titleOnly
    private var author: String { SocialRoomSource.author(of: thing) }

    /// The words themselves (2026-07-27, the room's own catch-up with the
    /// sheet's 2026-07-16 ruling) — the full post, never the row's 80-character
    /// `title`, in a room whose entire content IS the words. One copy since prd
    /// §756: `SocialRoomSource.words(of:)`.
    private var words: String { SocialRoomSource.words(of: thing) }

    /// How many lines the words get — nil for all of them.
    ///
    /// A LADDER, not a switch, because "the whole post" means two different
    /// sizes of object in the same room. A TWEET is bounded — 280 characters —
    /// so showing one whole costs a tall row and finishes a thought. A
    /// LONG-FORM post is not bounded in any useful way (`note-tweet.js` holds
    /// essays, and prd §375 is the pass that started importing them intact),
    /// and drawing four thousand characters inline would hand one row the
    /// entire scroll. So: whole up to a tweet, a generous excerpt past it, and
    /// the sheet for the rest.
    ///
    /// **Measured in CHARACTERS, not lines**, and the threshold is not 280.
    /// The archive importer's `clean` expanded every t.co shortening back to its real
    /// URL, so the STORED text of a 280-character tweet with three links can
    /// run past 500 while saying exactly as much as it always did. `wholeChars`
    /// is set well clear of that: the failure to avoid is a real tweet landing
    /// on the wrong rung, and the cost of being generous is one tall row.
    private var clamp: Int? {
        guard whole else { return 6 }
        return words.count <= Self.wholeChars ? nil : Self.longformLines
    }

    /// The ceiling for "this is a tweet, show it all". See `clamp`.
    static let wholeChars = 600
    /// What a post PAST that ceiling gets — an excerpt with real substance,
    /// still a row rather than a wall, with the sheet holding the rest.
    static let longformLines = 24


    /// Liveness guard (build 188 — see `ThingRowKeying.swift`). SwiftUI
    /// re-evaluates a LEAF view's body on the model's own observation,
    /// independent of the parent that made it, so a guard in the parent's
    /// `ForEach` closure cannot protect a row already in the tree. The
    /// original body moved to `liveBody`; everything it reads now sits behind
    /// this check.
    var body: some View {
        if thing.isLive { liveBody }
    }

    @ViewBuilder private var liveBody: some View {
        // ONE ANATOMY (prd §744): the person is the name, at the same 17pt and
        // the same 26pt lead as every row, so the words sit on the column's one
        // left edge. The words, the quote and the media are the row's content.
        //
        // **SAY EVERY FACT ONCE (prd §915).** A notice's words name the person
        // — "mia and 2 others liked your repost" — so a name line above them
        // said mia twice, one row apart. When the sentence names its author
        // and fits the name slot, it IS the name; the quote and the media
        // still ride below. `SocialRoom.rowSentence` is the rule.
        let ownWords = SocialRoomSource.hasOwnWords(thing)
        let sentence = SocialRoom.rowSentence(words: words, author: author, notice: !ownWords)
        // **A WORDLESS PICTURE SAYS NOTHING (2026-11-23).** A channel post or
        // archive post that is only a picture is titled the media's word
        // ("Photo", "Video") so a list has something to read; over the
        // picture itself that word is a caption saying "this is a photo".
        let wordlessPicture = !ownWords && thing.quote == nil
            && (thing.tags.contains("Photo") || thing.tags.contains("Video"))
            && (!thing.imageURLs.isEmpty || !(thing.previewImageURL ?? "").isEmpty
                || StoredPixels.probe(thing) != nil)
        // **EVERY ACTIVITY ROW IS ONE HEIGHT (prd §1810).** A notice's one
        // picture ("rui liked your video") rode under the sentence and made
        // the row twice as tall as its neighbours; on Activity it rides the
        // trailing edge at the lead's size. A post's own words, quote and
        // pictures stay under it.
        let trails: String? = titleOnly && sentence != nil && thing.quote == nil
            && thing.parent == nil && thing.imageURLs.count <= 1
            ? thing.previewImageURL.flatMap { $0.isEmpty ? nil : $0 } : nil
        DSFeedRow(name: sentence ?? author,
                  face: thing.authorAvatarURL.flatMap { $0.isEmpty ? nil : $0 },
                  trailingBesideLine: trails != nil) {
            if let avatar = thing.authorAvatarURL, !avatar.isEmpty {
                RemoteThumb(urlString: avatar, size: DS.Face.rowCircle,
                            fallback: thing.source, circular: true)
                    .appCorner(thing.source)
            } else {
                BridgeIcon(name: thing.source, size: DS.Mark.row)
            }
        } trailing: {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                if let why = SocialThread.contextLabel(for: thing) {
                    Text(why)
                        .dsText(.label12)
                        .foregroundStyle(DS.legibleInk(for: thing.source) ?? DS.textTertiary)
                        .lineLimit(1)
                }
                if thing.mark == .doing {
                    Text("Doing").dsText(.label12).foregroundStyle(DS.pickInk)
                }
            }
            if let trails {
                RemoteThumb(urlString: trails, size: DS.Mark.row, fallback: thing.source)
            }
        } below: {
            if trails == nil {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                if let parent = thing.parent {
                    ReplyingToRow(parent: parent)
                }
                if sentence == nil, !wordlessPicture {
                    Text(words)
                        .dsText(.body17).foregroundStyle(DS.textPrimary)
                        .lineLimit(clamp)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let quote = thing.quote {
                    SocialQuoteCard(card: quote, source: thing.source, walkable: false)
                }
                if thing.imageURLs.count > 1 {
                    PostImageGrid(urls: thing.imageURLs)
                } else if let media = thing.previewImageURL, !media.isEmpty {
                    PostMedia(urlString: media)
                } else if let stored = StoredPixels.probe(thing) {
                    GeometryReader { geo in
                        StoredPicture(thing, size: stored) { image in
                            Image(uiImage: image)
                                .resizable().scaledToFill()
                        }
                        .frame(width: geo.size.width, height: geo.size.height)
                    }
                    .frame(height: 160)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
                    .overlay(alignment: .bottomLeading) {
                        if thing.tags.contains("Video") {
                            VideoMark(size: 26).padding(DS.Space.s2)
                        }
                    }
                }
                if let line = SocialLikers.shared.roll(for: thing.sourceRef)?.line {
                    Text(line)
                        .dsText(.label12)
                        .foregroundStyle(DS.textTertiary)
                        .lineLimit(1)
                }
            }
            .padding(.top, 2)
            }
        }
    }
}

/// The post THIS one answers — "Replying to @alice", above the words
/// (2026-07-27). The room's own copy of `ThingSheetView`'s private
/// `replyingToRow`, with one deliberate difference: **in a row it is a
/// LABEL, not a door.**
///
/// It shipped as a `Button` carrying its own `.sheet(isPresented:)` — a
/// second presentation anchored INSIDE a `List` row, competing with
/// `FeedScreen`'s single `.sheet(item: $feedSheet)` for the same presenting
/// controller. Tapping the row then started the thing sheet and the row's
/// own sheet modifier tore it back down mid-transition: the sheet rose part
/// way and closed again ("opening fc feed items doesn't work — it opens half
/// way and closes", 2026-07-28). Farcaster wore it worst because nearly every
/// cast it lands has a parent (channel casts, mentions, and likes are mostly
/// replies), so nearly every fc row grew the extra sheet.
///
/// `FeedSheetRoute`'s doc comment already recorded this exact failure once —
/// five sibling `.sheet` modifiers on this screen made the first tap silently
/// self-dismiss, which is why the screen has exactly ONE. A row is not the
/// place to reopen that: rows keep one gesture with one meaning (ruling
/// 2026-07-16) — TAP opens the thing sheet — and walking into the parent
/// lives in that sheet, where `ThingSheetView.replyingToRow` routes through
/// the sheet's own single `walkingTo` presentation and works today.
struct ReplyingToRow: View {
    let parent: SocialCard

    var body: some View {
        HStack(spacing: DS.Space.s1) {
            Image(systemName: "arrowshape.turn.up.left")
                .accessibilityHidden(true)
                .dsText(.label12).foregroundStyle(DS.textTertiary)
            Text("Replying to @\(SocialThread.shortHandle(parent.handle))")
                .dsText(.label12).foregroundStyle(DS.textTertiary)
            Spacer(minLength: 0)
        }
        // Context, not a control: the row's own tap owns the whole card, and
        // a nested tap target here would beat it on the line it covers.
        .allowsHitTesting(false)
    }
}

/// A post's attached images at card width, when there's more than one —
/// `PostMedia` above handles the single-image case. A 2×2 grid, capped
/// visually at four cells with a "+N" overlay on the last one when there
/// are more (mirrors `ImageMosaicHero`'s tiling, at post-card scale).
struct PostImageGrid: View {
    let urls: [String]
    var height: CGFloat = 160

    private var shown: [String] { Array(urls.prefix(4)) }
    private var overflow: Int { max(0, urls.count - 4) }

    var body: some View {
        let columns = shown.count == 1 ? 1 : 2
        let rows = max(1, Int(ceil(Double(shown.count) / Double(columns))))
        GeometryReader { geo in
            let gap: CGFloat = 4
            let cellW = (geo.size.width - gap * CGFloat(columns - 1)) / CGFloat(columns)
            let cellH = (geo.size.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
            VStack(spacing: gap) {
                ForEach(0..<rows, id: \.self) { r in
                    HStack(spacing: gap) {
                        ForEach(0..<columns, id: \.self) { c in
                            let idx = r * columns + c
                            if idx < shown.count {
                                ZStack {
                                    RemoteArt(urlString: shown[idx], width: cellW, height: cellH,
                                              cornerRadius: DS.Radius.card)
                                    if idx == 3, overflow > 0 {
                                        RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                                            .fill(.black.opacity(0.45))
                                        Text("+\(overflow)")
                                            .dsText(.heading17)
                                            .foregroundStyle(.white)
                                    }
                                }
                            } else {
                                Color.clear.frame(width: cellW, height: cellH)
                            }
                        }
                    }
                }
            }
        }
        .frame(height: height)
    }
}

/// A person's own consecutive replies, read top-to-bottom as one thought
/// (item 6 of the 2026-07-27 social pass) — `ThreadFold.replies` groups a
/// chain of self-replies under its root `Thing`; this is that chain's card.
/// The header (face, name, time) is the root's, same anatomy as `PostCard`;
/// each reply is a plain line under a connecting rule, oldest to newest —
/// the order the person actually wrote it in, not the feed's newest-first.
struct SocialThreadCard: View {
    let head: Thing
    /// Handed down plain from `FeedScreen`'s fold, same render pass — wrapped
    /// into `.keyed` right below for the `ForEach`, so identity diffing never
    /// re-reads a stored property off a model a heal might have deleted
    /// between the fold and this body evaluating (`ThingRowKeying`'s rule).
    let replies: [Thing]
    /// Show every post in the chain WHOLE — `PostCard.whole`'s flag, on the
    /// card a thread folds into (2026-08-18, prd §396a).
    ///
    /// It matters MORE here than on a single post, not less: a thread is one
    /// argument split across posts, and clamping each of them turns it into a
    /// column of opening sentences that never reaches its own conclusion. Each
    /// part is a bounded tweet, so whole means whole — the same ladder, since
    /// the head of a chain can be a long-form post.
    var whole: Bool = false

    /// `PostCard.author`'s answer, from the one copy (prd §756).
    private var author: String { SocialRoomSource.author(of: head) }

    /// `PostCard.words`' answer, from the one copy (prd §756).
    private func words(_ thing: Thing) -> String { SocialRoomSource.words(of: thing) }

    /// `PostCard.clamp`'s ladder, read through that type's own constants so
    /// the two cards can never disagree about how long a tweet is.
    private func clamp(_ text: String) -> Int? {
        guard whole else { return 6 }
        return text.count <= PostCard.wholeChars ? nil : PostCard.longformLines
    }

    var body: some View {
        // ONE ANATOMY (prd §744), as `PostCard`. The 2pt rule that ran down the
        // replies is gone with it: it was a line, and nothing in this app draws
        // a line (§8). The replies are paragraphs of the same post, spaced.
        DSFeedRow(name: author,
                  face: head.authorAvatarURL.flatMap { $0.isEmpty ? nil : $0 }) {
            if let avatar = head.authorAvatarURL, !avatar.isEmpty {
                RemoteThumb(urlString: avatar, size: DS.Face.rowCircle,
                            fallback: head.source, circular: true)
                    .appCorner(head.source)
            } else {
                BridgeIcon(name: head.source, size: DS.Mark.row)
            }
        } trailing: {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                if let why = SocialThread.contextLabel(for: head) {
                    Text(why)
                        .dsText(.label12)
                        .foregroundStyle(DS.legibleInk(for: head.source) ?? DS.textTertiary)
                        .lineLimit(1)
                }
            }
        } below: {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                if let parent = head.parent {
                    ReplyingToRow(parent: parent)
                }
                let headWords = words(head)
                Text(headWords)
                    .dsText(.body17).foregroundStyle(DS.textPrimary)
                    .lineLimit(clamp(headWords))
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(replies.keyed) { item in
                    if item.thing.isLive {
                        let part = words(item.thing)
                        Text(part)
                            .dsText(.body17).foregroundStyle(DS.textPrimary)
                            .lineLimit(clamp(part))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if head.imageURLs.count > 1 {
                    PostImageGrid(urls: head.imageURLs)
                } else if let media = head.previewImageURL, !media.isEmpty {
                    PostMedia(urlString: media)
                }
            }
            .padding(.top, 2)
        }
    }
}

/// Is this picture a VIDEO's poster frame? (2026-08-06.)
///
/// `app.bsky.embed.video#view` now lands its poster on `previewImageURL`, so a
/// Bluesky video finally shows something — and a poster drawn identically to a
/// photo is a small lie: it invites the tap that expects a picture and gets a
/// still. Nothing on `Thing` records "this is a video" and nothing may be added
/// to record it, so the answer comes from the one place the fact already lives:
/// the poster is served by Bluesky's VIDEO service, on its own host, while an
/// image thumb comes from the image CDN. Both hosts are already declared, side
/// by side, in `NetworkReach`'s Bluesky endpoint — that registry is where this
/// host is known in-tree, not a guess made here.
///
/// Matched on the LABEL BOUNDARY (`==` or `.` + suffix), the rule
/// `OEmbed.endpoints` keeps for the same reason: `video.bsky.app.example.com`
/// must not read as Bluesky's video service.
///
/// FAILS CLOSED, and that asymmetry is the whole design. A video that reads as
/// a photo is exactly today's behaviour — no worse. A photo wearing a video
/// mark is a claim the record cannot support (§83), on the row where it would
/// be believed instantly. So an unrecognised host, an unparseable URL, and a
/// service that re-homes its posters all resolve to "not a video".
enum PosterFrame {
    /// Hosts that serve a video poster and nothing else.
    private static let videoHosts = ["video.bsky.app"]

    static func isVideo(_ urlString: String?) -> Bool {
        guard let raw = urlString, let host = URL(string: raw)?.host()?.lowercased(),
              !host.isEmpty else { return false }
        return videoHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}

/// The video mark — a LABEL on the art, never a control.
///
/// Reuses the anatomy `BandRow` already draws for its wallet-safety flag: an SF
/// Symbol on a dark disc, cornered on the picture. Nothing new is invented, and
/// there is no player — this app has none, and a video's real playback route is
/// the sheet's existing "Open in app" hand-off (build-brief §6, rung 2).
///
/// CORNERED, deliberately, and not a centered `play.circle.fill`. A big glyph in
/// the middle of a picture is the universal grammar for "tap to play" — it would
/// promise a player that does not exist, which is the near-dead affordance this
/// mark was added to remove, restated one size larger. In the corner it reads as
/// what it is: this picture is a video's cover. The row keeps ONE gesture — the
/// mark takes no hits, so the tap under it is still the row's own (`ReplyingToRow`
/// settled this for context inside a row).
struct VideoMark: View {
    /// The disc's diameter — stated by the caller, never defaulted, because
    /// the two pictures this rides are different sizes and a default would be
    /// right for neither.
    let size: CGFloat

    var body: some View {
        Image(systemName: "play.fill")
            .font(.system(size: size * 0.46, weight: .bold))
            .foregroundStyle(.white)
            // The triangle's own optical center sits left of the glyph box, so
            // a bare centered symbol reads off-center inside a disc.
            .offset(x: size * 0.03)
            .frame(width: size, height: size)
            .background(Circle().fill(.black.opacity(0.55)))
            .allowsHitTesting(false)
            .accessibilityLabel(Text("Video"))
    }
}

/// A post's attached image at card width. RemoteImageLoader's bytes, not
/// RemoteThumb's shell (that's a fixed-size thumb): a dead URL COLLAPSES the
/// block — the card just becomes a text post, never a gray hole (the
/// RemoteThumb honesty rule at a size where a placeholder would dominate the
/// card). The `.task` stays attached in EVERY state (review 2026-07-13):
/// parked inside the non-failed branch, a recycled row that once failed would
/// drop its own retry path and stay text-only for the session. Same reason
/// load() resets the previous URL's image/failure first — RemoteThumb's
/// recycled-row rule, kept here too.
struct PostMedia: View {
    let urlString: String
    var height: CGFloat = 160
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if failed || RemoteImageLoader.isDead(urlString) {
                // Collapsed — the card reads as a text post.
                Color.clear.frame(height: 0)
            } else if let image {
                // The known scaledToFill leak (CLAUDE.md): pin the image
                // inside a GeometryReader so its intrinsic size never
                // inflates the row.
                GeometryReader { geo in
                    Image(uiImage: image)
                        .resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                }
                .frame(height: height)
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
                // Only over a picture that actually arrived: marking the
                // placeholder or the collapsed dead-URL state would claim a
                // video for a block with nothing in it.
                .overlay(alignment: .bottomLeading) {
                    if PosterFrame.isVideo(urlString) {
                        VideoMark(size: 26).padding(DS.Space.s2)
                    }
                }
            } else {
                DS.fillFaint
                    .frame(height: height)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
            }
        }
        .task(id: urlString) { await load() }
    }

    private func load() async {
        // A recycled row: drop the previous post's state before the new URL
        // resolves — a transient failure was an answer for THAT appearance.
        image = nil
        failed = false
        if RemoteImageLoader.isDead(urlString) { return }
        // Card width is ~1080px at 3×; 640 was soft at display size.
        if let hit = RemoteImageLoader.cachedImage(urlString: urlString, targetSide: 1080) {
            image = hit; return
        }
        switch await RemoteImageLoader.load(urlString: urlString, targetSide: 1080) {
        case .image(let thumb, let fresh):
            if fresh { withAnimation(DS.Motion.standard) { image = thumb } }
            else { image = thumb }
        case .transientFailure:
            failed = !Task.isCancelled
        case .dead:
            failed = true
        }
    }
}


// MARK: - Bookmarks — the reading row (shaped feeds, 2026-07-13)

/// A saved link's native anatomy: the page's image leads at reading size when
/// it has one, the title reads at two lines, and the DOMAIN sits where a note
/// would put its excerpt — where it's from is what you scan a reading list by.
///
/// Written for a "Safari" bridge that never shipped under that name — Safari
/// and Chrome exports merged into one "Bookmarks" offer on 2026-07-28 (prd
/// §224), and `FeedScreen`'s `Shape` enum went on mapping `case "Safari"`
/// for another two weeks while `BookmarksImport` landed real `.link` things
/// as `source: "Bookmarks"` that fell through to the plain band row instead
/// of this one. Rewired 2026-08-10.
struct ReadingRow: View {
    let thing: Thing

    /// "www." stripped — the domain is identity, the subdomain is plumbing.
    private var domain: String? {
        let text = thing.content.isEmpty ? thing.title : thing.content
        guard let host = Capture.detectURL(in: text)?.host() else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// Liveness guard (build 188 — see `ThingRowKeying.swift`). SwiftUI
    /// re-evaluates a LEAF view's body on the model's own observation,
    /// independent of the parent that made it, so a guard in the parent's
    /// `ForEach` closure cannot protect a row already in the tree. The
    /// original body moved to `liveBody`; everything it reads now sits behind
    /// this check.
    var body: some View {
        if thing.isLive { liveBody }
    }

    @ViewBuilder private var liveBody: some View {
        // ONE ANATOMY (prd §744): the 56pt art on the left becomes a tile.
        DSFeedRow(name: thing.title, line: DSFeed.line(domain)) {
            BridgeIcon(name: thing.source, size: DS.Mark.row)
        } trailing: {
            EmptyView()
        } below: {
            if let art = thing.previewImageURL, !art.isEmpty {
                DSFeedTiles {
                    RemoteThumb(urlString: art, size: DS.Mark.tile, fallback: thing.source)
                }
            }
        }
    }
}


// MARK: - Shape ledes (2026-07-13: every shape earns one glanceable block)



// MARK: - App Store Connect — the review row (2026-08-06, prd §324)

/// A customer review, in the room that holds it.
///
/// The §313 X-room finding, one room over: the words are the payoff and they
/// were stored and never drawn. A review's body lands on `Thing.summary` (the
/// Cursor display-copy rule — it is the whole reason to keep the row), and
/// `.plain` rendered the row as `titleLine`'s 80-character clamp with the text
/// hidden behind a tap. Somebody wrote that about your app; it should be
/// readable without opening anything.
///
/// The stars are already at the head of the title (`ASCShape.reviewTitle`) and
/// are NOT re-drawn here. Re-deriving them would mean either parsing prose back
/// apart or storing the rating twice, and the title's own leading glyphs are
/// exactly the visual this row wants — so it draws the title it was given.
///
/// Only reviews take this shape. A verdict and a build keep the band: both are
/// one-line facts, and giving them a card would spend the room's emphasis on
/// the rows that need it least.
struct AppReviewRow: View {
    let thing: Thing

    /// What they actually wrote. Nil when the review carried only a rating and
    /// a title, which is common and is not a defect — the row is then just its
    /// title line, which is still the whole review.
    private var bodyText: String? {
        guard let text = thing.summary?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, text != thing.title else { return nil }
        return text
    }

    /// Liveness guard (build 188 — see `ThingRowKeying.swift`). SwiftUI
    /// re-evaluates a LEAF view's body on the model's own observation,
    /// independent of the parent that made it.
    var body: some View {
        if thing.isLive { liveBody }
    }

    @ViewBuilder private var liveBody: some View {
        // ONE ANATOMY (prd §744): it had no lead at all.
        DSFeedRow(name: thing.title, line: DSFeed.line(bodyText), lineLines: 6) {
            BridgeIcon(name: thing.source, size: DS.Mark.row)
        } trailing: {
            EmptyView()
        } below: {
            if let handle = thing.authorHandle, !handle.isEmpty {
                Text(handle)
                    .dsText(.label12).foregroundStyle(DS.textTertiary)
            }
        }
    }
}

// MARK: - The row's long-press preview (prd §412a, 2026-08-20)

/// What the feed row had to leave out, shown while your finger is still down.
///
/// The long-press menu has been the row's whole verb surface since 2026-07-16
/// (the both-edge swipe was measured unreachable inside a paged `TabView`), and
/// it carried NO `preview:` closure — so the system lifted a snapshot of the
/// 44pt band itself. That is the one thing a preview should never be: a bigger
/// copy of what you are already looking at.
///
/// **The grammar is `AppsScreen.PeekPreview`'s, deliberately unchanged** —
/// same 300pt card, same `surfaceSheet` ground, same `Space.s4` padding —
/// because the app peeks in more than one place and a second dialect would
/// read as a different app each time. Both of that pattern's recorded
/// lessons still apply and are already satisfied at the call site: the feed
/// row's menu is non-empty (an empty menu can suppress the preview outright),
/// and nothing here may look pressable, since the system's preview layer
/// swallows touches.
///
/// **What it adds over the row, and nothing else.** The band shows a clamped
/// title, a 26pt thumb and a time; the three things it structurally cannot are
/// the FULL title (`titleLine` cuts at 80 characters — §303's whole subject),
/// the picture at a size worth looking at, and the opening of the text. So this
/// draws exactly those. It deliberately does NOT restate the verbs (they are in
/// the menu beside it), the project, or the source badge.
///
/// **The heavy columns are read HERE on purpose.** `content` is one of the
/// inline columns the 2026-07-30 pass leaves out of the All room's
/// `propertiesToFetch`, and `previewImageData` is external storage that
/// materialises real bytes when touched — which is exactly why they belong in a
/// preview's BODY rather than in the row. `contextMenu`'s builders are
/// non-escaping and run at body-build time per row, so this view is built for
/// every row on screen; its body is not evaluated until a long-press actually
/// raises it. Keeping the struct to one stored property is what makes that
/// split free.
///
/// Liveness: corollary 5 (build 188) — a `View` storing a `Thing` guards its
/// OWN body, because SwiftUI re-evaluates a leaf on the model's own observation
/// with no involvement from the parent that built it. That matters more here
/// than in an ordinary row: a preview is raised over a live feed and can be on
/// screen while a foreground bridge sweep deletes the very row it previews.
struct RowPeek: View {
    let thing: Thing

    /// The peek card's width — `AppsScreen.PeekPreview`'s, so the two never
    /// differ by a few points in a way that reads as a rendering fault rather than a choice.
    private static let width: CGFloat = 300
    /// The picture's width, DERIVED rather than spelled: the card's own padding
    /// is a token that has already moved once (the 2026-07-25 breathing-room
    /// pass), and a hardcoded inner width would silently stop fitting.
    private var mediaWidth: CGFloat { Self.width - DS.Space.s4 * 2 }

    var body: some View {
        if thing.isLive { liveBody }
    }

    @ViewBuilder private var liveBody: some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            HStack(spacing: DS.Space.s2) {
                // A note of yours wears the note, as its row does (prd §978).
                BridgeIcon(name: thing.source, size: DS.Mark.badge,
                           symbol: BridgeIcon.noteSymbol(for: thing))
                Text(thing.source)
                    .dsText(.label12)
                    .foregroundStyle(DS.textTertiary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(thing.capturedAt.formatted(.relative(presentation: .named)))
                    .dsText(.label12)
                    .foregroundStyle(DS.textTertiary)
                    .lineLimit(1)
            }

            // The full title at reading size. `lineLimit(4)` is a frame bound,
            // not a clamp on meaning: past four lines this has stopped being a
            // title and the excerpt below is saying the same thing twice.
            if !thing.title.isEmpty {
                Text(thing.title)
                    .dsText(.reading17)
                    .foregroundStyle(DS.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(4)
            }

            media

            // The opening of the thing's own words. `summary` first — a bridge
            // that wrote one chose it as the display line (the Trello card-back
            // rule) — then `content`. Never `enrichedText`, which is
            // retrieval-only by the 2026-07-15 ruling and draws on no screen.
            if let excerpt {
                Text(excerpt)
                    .dsText(.subhead12)
                    .foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(4)
            }
        }
        .padding(DS.Space.s4)
        .frame(width: Self.width, alignment: .leading)
        .background(DS.surfaceSheet)
    }

    /// The picture, by where its bytes live. A remote URL rides `RemoteArt` at
    /// the 16:9 the media rooms already use (§219/§254 — one size for "a picture
    /// worth looking at", never a second invented here); stored bytes and
    /// screenshots ride `PhotoWell`, which brings its own liveness guard AND the
    /// `redactionReasons` opt-out — load-bearing here, because a screenshot is
    /// the most sensitive thing this app holds and a raised preview is exactly
    /// the kind of surface that survives into an app-switcher snapshot.
    @ViewBuilder private var media: some View {
        if let art = thing.previewImageURL, !art.isEmpty {
            RemoteArt(urlString: art,
                      width: mediaWidth,
                      height: (mediaWidth * 9 / 16).rounded(),
                      fallback: thing.source)
                .allowsHitTesting(false)
        } else if thing.previewImageData != nil || thing.kind == .screenshot {
            PhotoWell(thing: thing, size: mediaWidth)
                .allowsHitTesting(false)
        }
    }

    /// The first real words, or nothing. Suppressed when the title already IS
    /// the text — every importer that names an entry after its opening line
    /// stores that line as content's first line, and echoing it under the title
    /// is §398's own double-read defect arriving on a new surface.
    private var excerpt: String? {
        // A note of yours reads as its cover does: circles, never a list's
        // `- [ ]` markdown (prd §982).
        if Pinboard.isNote(thing), thing.kind == .note {
            guard !NoteLock.isLocked(thing) else { return nil }
            let body = NotePreview.body(title: thing.title, content: thing.content)
            return body.isEmpty ? nil : body
        }
        let raw = thing.summary ?? thing.content
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        guard let below = IngestSupport.bodyBelowTitle(text, title: thing.title) else { return nil }
        return below
    }
}


// MARK: - Markets — a company in a pack, a watched stock (2026-09-29)

/// A company in a pack (`CompanyPacks`): the TokenRow anatomy with the company
/// in the name's place — its first account's mark leads, "MSFT · $3.8T cap"
/// is the line, the price and its day change stand where the time would. A
/// company with no listing says n/a where the price would be and nothing
/// else (user, 2026-09-29: "we don't need to force fit something there").
/// Before a read lands the row shows the ticker alone — never a price it has
/// not read.
struct CompanyRow: View {
    let company: CompanyPacks.Company
    let quote: CompanyQuote?
    /// The company's own logo, where the row has one (a watched stock).
    var imageURL: String? = nil

    var body: some View {
        DSFeedRow(name: company.name, line: DSFeed.line(vitals)) {
            if let imageURL, !imageURL.isEmpty {
                RemoteThumb(urlString: imageURL, size: DS.Face.rowCircle,
                            fallback: TokenWatch.source, circular: true)
            } else {
                BridgeIcon(name: company.seats.first ?? company.name, size: DS.Mark.row)
            }
        } trailing: {
            if company.listing == .unlisted {
                Text(verbatim: "n/a")
                    .dsText(.price17)
                    .foregroundStyle(DS.textTertiary)
            } else if let quote {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(TokenChartStyle.priceText(quote.price))
                        .dsText(.price17)
                        .foregroundStyle(DS.textPrimary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let change = quote.change {
                        TokenDeltaPill(change: change, label: "", compact: true, solid: true)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spoken))
    }

    private var vitals: String? {
        guard let ticker = company.listing.ticker else { return nil }
        guard let cap = quote?.marketCap else { return ticker }
        return "\(ticker) · \(MoneyFormat.compactUSD(cap)) cap"
    }

    private var spoken: String {
        guard company.listing != .unlisted else {
            return String(localized: "\(company.name), not available")
        }
        return [company.name, vitals,
                quote.map { TokenChartStyle.priceText($0.price) },
                quote?.change.map(TokenChartStyle.changeText)]
            .compactMap(\.self).joined(separator: ", ")
    }
}
