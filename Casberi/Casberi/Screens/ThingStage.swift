import SwiftUI

/// What survived the stage (prd §369, 2026-08-12).
///
/// This file used to hold the thing sheet's three wallet HEROES — a party/arrow
/// tableau for Sent/Received (2026-07-16), relaid out as a ledger (2026-08-04),
/// plus separate centred tableaus for Moved and Swapped. All three were gated on
/// `kind == .transaction && source == "Wallet"`, which is why eleven other money
/// families had no hero at all, and the two that stayed centred never got the
/// ledger's treatment — one sheet, two visual grammars.
///
/// `MoneyReceipt` replaces all three. What remains here is what still had a job:
///
///   · **`MovedStage`** — the parser only. A self-move's counterparty is your
///     OWN watched wallet, which already has a name, so the sheet's Name disc
///     must stand down; this is how it knows.
///   · **`SwapStage`** — the parser only. A swap's two legs are what
///     `MoneyCommentary.rate` divides, and its " → " is a delimiter the bridge
///     itself writes, not prose.
///   · **`VerbDial`** — never wallet-specific; every sheet in the app uses it.
///
/// `TransferStage` went with its view: the receipt reads
/// `transferDirection`/`transferAmount`/`transferCounterparty` straight off the
/// record, so the title-parsing fallback that type existed for is gone.

/// A self-transfer between the person's own watched wallets — the "Moved 0.5
/// ETH · Main → Cold" title `WalletIngest` builds when both legs are watched
/// (2026-07-15). Parsed from the title because a self-move stores no
/// direction/amount fields: there is no single direction to store, so the title
/// IS the structured record here.
struct MovedStage {
    /// "0.5 ETH", or the bare asset when the leg carried no value.
    let amount: String
    let fromLabel: String
    let toLabel: String
    /// The real hex addresses behind the labels — two different wallets that
    /// happen to share a label prefix must not draw the same face. Resolved
    /// from `thing.walletAddress`/`counterpartyAddress`, both real since
    /// `WalletIngest`'s Moved arm stamps the counterparty like every other
    /// transfer (2026-07-21 fix; the first cut passed the label strings into
    /// `WalletFace`, fabricating an identicon from text no address ever made).
    let fromAddress: String
    let toAddress: String

    init?(_ thing: Thing) {
        guard thing.kind == .transaction, thing.source == "Wallet",
              thing.title.hasPrefix("Moved "),
              let mine = thing.walletAddress, !mine.isEmpty,
              let other = thing.counterpartyAddress, !other.isEmpty
        else { return nil }
        let rest = String(thing.title.dropFirst("Moved ".count))
        guard let sep = rest.range(of: " · "),
              let arrow = rest.range(of: " → ", range: sep.upperBound..<rest.endIndex)
        else { return nil }
        amount = String(rest[..<sep.lowerBound])
        fromLabel = String(rest[sep.upperBound..<arrow.lowerBound])
        toLabel = String(rest[arrow.upperBound...])
        // The title's word order, matched back to whichever wallet's CURRENT
        // label produced it. A rename since this thing landed can break the
        // match (the title is frozen, the label isn't) — falls back to
        // mine→other, a deterministic guess rather than a crash; worst case the
        // two sides are swapped, never a wrong address.
        let mineLabel = WalletStore.shared.label(forAddress: mine) ?? WalletStore.shortAddress(mine)
        if fromLabel == mineLabel {
            fromAddress = mine; toAddress = other
        } else if toLabel == mineLabel {
            fromAddress = other; toAddress = mine
        } else {
            fromAddress = mine; toAddress = other
        }
    }
}

/// A trade folded from a matched send+receive on one hash — "Swapped 0.5 ETH →
/// 1,200 USDC on Uniswap" (`WalletIngest.swapThing`). Two assets change hands,
/// not one signed amount, so a swap stores no direction/amount pair; the title's
/// own " → " is the delimiter the bridge writes, and the only thing read out of
/// it is two numbers to divide.
struct SwapStage {
    let outAmount: String
    let inAmount: String
    let venue: String?

    init?(_ thing: Thing) {
        guard thing.kind == .transaction, thing.source == "Wallet",
              thing.title.hasPrefix("Swapped ") else { return nil }
        var rest = String(thing.title.dropFirst("Swapped ".count))
        if let onRange = rest.range(of: " on ") {
            venue = String(rest[onRange.upperBound...])
            rest = String(rest[..<onRange.lowerBound])
        } else {
            venue = nil
        }
        guard let arrow = rest.range(of: " → ") else { return nil }
        outAmount = String(rest[..<arrow.lowerBound])
        inAmount = String(rest[arrow.upperBound...])
    }
}

/// The verb dial (B1, 2026-07-16): a thing sheet's acts. Reads pass, writes
/// confirm (the caller routes through the same confirm dialog), Share raises
/// the system share sheet with the card (`ShareTray`).
///
/// **THE ROOMS' TILES SINCE prd §1178** (user: "for the buttons on the thing
/// sheets i'd like them to be same size they are on the rooms … so we are
/// never hand rolling"): the round discs became `DSScopeTiles`, the very
/// template You's row and every room's tiles draw, every tile a verb — the
/// thing's acts in order, Name, then Share last. Four columns, as a room's.
struct VerbDial: View {
    let thing: Thing
    let verbs: [Verb]
    var onVerb: (Verb) -> Void
    /// The Name disc — present only when there's an address to name.
    var onName: (() -> Void)?
    /// THE FOURTH TILE KEEPS UP WITH IT FOR YOU (prd §1181, user: "for since
    /// we have only three tiles and a fourth is empty what can we put there …
    /// what are we trying to get people to track"): Save a person, Watch a
    /// wallet, Track a charge that repeats. Drawn only where it fits in four.
    var keep: Keep? = nil
    /// Centred under a centred head (prd §1396): the money sheet's.
    var centered: Bool = false
    /// **A POST'S ACTS ARE YOUR REPLIES (owner, 2026-12-15):** the same acts
    /// in the same cap as Move's menu sets its own, each in its whole words.
    var replies: Bool = false
    struct Keep {
        let label: String
        let glyph: String
        /// Its words in full, where there is room for them: "Follow uma".
        var whole: String? = nil
        let act: () -> Void
    }

    /// The copy disc's own beat. A copy is the one verb on this dial whose
    /// whole effect is INVISIBLE — nothing opens, nothing moves, and the
    /// pasteboard is somewhere else entirely — so until now the only answer
    /// to the press was a line of text under the strip, six discs away from
    /// the finger. The glyph becomes a checkmark for a beat, where the tap
    /// landed. It is a statement of fact rather than an optimistic guess at
    /// an outcome the parent is still computing (§83): `DSPasteboard.copy`
    /// cannot fail, which is why this is the one verb that gets it.
    @State private var copied: Verb.ID?
    /// The system share sheet, raised by the Share disc.
    @State private var sharing = false
    /// In the pane the dial is the pane's header row (prd §1404).
    @Environment(\.dsInPane) private var inPane
    @Environment(ShellChrome.self) private var chrome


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
        let tiles = self.tiles
        Group {
            if inPane {
                // THE PANE'S TOOLBAR ROW (prd §1404): the tiles are published
                // to the shell, which draws them at the pane's head; nothing
                // stands here but the share sheet's host.
                Color.clear.frame(width: 0, height: 0)
                    .onAppear { publishToPane(tiles) }
                    .onChange(of: tiles.map(\.id) + tiles.map(\.glyph)) { _, _ in publishToPane(tiles) }
                    .onDisappear { chrome.clearPaneVerbs(owner: thing.id.uuidString) }
            } else if replies {
                DSReplyActs(acts: replyActs, largest: 3, pair: true)
                    .padding(.horizontal, HomeSlipPaper.margin)
            } else {
                DSScopeTiles(sections: tiles, active: SheetTile.none, verbs: Set(tiles), bare: true, centered: centered) { pick($0) }
                    // In the rows' column, as a room's tiles stand: the discs were
                    // centred and needed no inset; a grid does.
                    .padding(.horizontal, DSRoomChassis.inset)
                    .frame(maxWidth: .infinity)
            }
        }
            // The system share sheet rises, a system picker (prd §1238, §1370).
            .sheet(isPresented: $sharing) { ShareTray(thing: thing) }
            // The card is drawn before Share is pressed (prd §1371).
            .task(id: thing.id) { await ShareCardWarm.warm(thing) }
            // Bound to `copied`, so SwiftUI cancels it when the sheet goes and
            // restarts it when a second copy lands before the first has cleared.
            .task(id: copied) {
                guard copied != nil else { return }
                try? await Task.sleep(for: .milliseconds(1200))
                copied = nil
            }
    }

    /// The thing's acts, then Name, then Share: the order is the meaning
    /// (`SheetTile.keepsOrder`). A copy wears a checkmark for a beat.
    /// FOUR TILES, ONE ROW (prd §1184, user: "we only want sheets to have
    /// four tiles"): the thing's acts, at most three — two when the keep tile
    /// stands, one fewer again with Name — Copy giving way first (the share
    /// sheet copies too), then the last.
    private var shown: [Verb] {
        let room = 3 - (keep == nil ? 0 : 1) - (onName == nil ? 0 : 1)
        var acts = verbs
        while acts.count > room {
            if let copy = acts.lastIndex(where: { if case .copyText = $0.action { return true }; return false }) {
                acts.remove(at: copy)
            } else {
                acts.removeLast()
            }
        }
        return acts
    }

    private var tiles: [SheetTile] {
        var out = shown.map { verb in
            SheetTile(id: "verb:" + verb.id, label: Self.dialLabel(for: verb),
                      glyph: copied == verb.id ? "checkmark" : verb.icon)
        }
        if onName != nil { out.append(SheetTile(id: "name", label: "Name", glyph: "square.and.pencil")) }
        if let keep { out.append(SheetTile(id: "keep", label: keep.label, glyph: keep.glyph)) }
        out.append(SheetTile(id: "share", label: "Share", glyph: "square.and.arrow.up"))
        return out
    }

    /// **SHARE AND OPEN ARE THE TWO BIG ONES (owner, 2026-12-15: "share and
    /// open in are most important of the four").** The rest stand small over
    /// them, the keep first and quiet.
    private var replyActs: [DSReplyActs.Act] {
        // A hand-off says where it goes: "Open in Bluesky", never "Bluesky".
        func words(_ verb: Verb) -> String {
            guard case .openURL = verb.action, verb.label == BridgeCatalog.seatName(forSource: thing.source) else { return verb.label }
            return String(localized: "Open in \(verb.label)")
        }
        func act(_ verb: Verb) -> DSReplyActs.Act {
            .init(copied == verb.id ? String(localized: "Copied") : words(verb), id: "verb:" + verb.id) { press(verb) }
        }
        let open = shown.first { if case .openURL = $0.action { return true }; return false }
        return (keep.map { keep in [.init(keep.whole ?? keep.label, id: "keep", quiet: true, act: keep.act)] } ?? [])
            + shown.filter { $0.id != open?.id }.reversed().map(act)
            + [.init(String(localized: "Share"), id: "share") { sharing = true }]
            + (open.map { [act($0)] } ?? [])
    }

    /// The pane's row (prd §1404): the thing's first act is its own.
    private func publishToPane(_ tiles: [SheetTile]) {
        let verbs = tiles.enumerated().map { i, tile in
            ShellChrome.PaneVerb(id: tile.id, label: tile.label, glyph: tile.glyph,
                                 primary: i == 0 && tile.id.hasPrefix("verb:")) { pick(tile) }
        }
        chrome.publishPaneVerbs(verbs, owner: thing.id.uuidString)
    }

    private func pick(_ tile: SheetTile) {
        switch tile.id {
        case "name": onName?()
        case "keep": keep?.act()
        case "share": sharing = true
        default:
            guard let verb = verbs.first(where: { "verb:" + $0.id == tile.id }) else { return }
            press(verb)
        }
    }

    private func press(_ verb: Verb) {
        onVerb(verb)
        if case .copyText = verb.action { copied = verb.id }
    }

    /// The word under a disc. `shortLabel` alone collapses every hand-off to
    /// "Open", so a sheet with Directions + Photos + Call would read "Open
    /// Open Open" — the destination is the differentiator, so it's what the
    /// disc says.
    ///
    /// `"Show in "` joined the strip list on 2026-09-15 (prd §736), when the
    /// Files verb started naming the folder rather than the app. Without it
    /// "Show in Receipts" is 16 characters, falls past the 12-char gate to
    /// `shortLabel`, and reads "Files" — i.e. the disc would silently drop the
    /// one fact the deleted "From — in Receipts" row existed to carry, which
    /// is the whole of that ruling undone by a length check.
    static func dialLabel(for verb: Verb) -> String {
        for prefix in ["Open in ", "Send to ", "Add to ", "Show in "] where verb.label.hasPrefix(prefix) {
            return String(verb.label.dropFirst(prefix.count))
        }
        // NEVER A BARE "Open" (prd §364, sheet sweep 2026-10-16): "Open
        // link" and "Open thread" say what opens and fit the tile, so they
        // stand whole; only a longer label falls to `shortLabel`.
        if verb.label.hasPrefix("Copy") { return "Copy" }
        return verb.label.count <= 12 ? verb.label : verb.shortLabel
    }
}

/// One of a thing sheet's tiles (prd §1178): one of its acts, Name or Share,
/// drawn by `DSScopeTiles` like a room's. Its glyph is the act's own symbol —
/// a sheet's acts are not scopes, so they read no `ScopeTileGlyph` table —
/// and its order is the caller's.
struct SheetTile: DSTileScope {
    let id: String
    let label: String
    let glyph: String
    var summary: String { label }
    static var keepsOrder: Bool { true }

    /// The pick nothing is: every sheet tile is a verb, so none ever lights.
    static let none = SheetTile(id: "", label: "", glyph: "")
}
