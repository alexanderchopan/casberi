import SwiftUI
import SwiftData

// The room's shape: which native shape a source takes, split out of
// FeedScreen.swift (prd §718). Nothing here changed but the file it lives
// in and, where another file reads a member, its access level.
extension FeedScreen {
    /// Whether a source renders as the PLAIN shape — no bespoke head or
    /// layout of its own — so the demo census can tell "this room leads with
    /// rows because nothing else is defined for it" from a real gap.
    static func rendersPlain(_ source: String) -> Bool { Shape(source: source) == .plain }

    /// The shape a source takes when its chip is in force.
    enum Shape {
        case all, photos, wallet, ledger, calendar, chat, reminders, notes, you, media, appStoreConnect, cardPointers, walletbeat, l2beat, plain

        /// Rooms whose lead is a GRID of pictures, and which therefore earn the
        /// wide content cap on a regular-width window (2026-08-17).
        ///
        /// Membership is "does this room draw a picture wall", not "does this
        /// room contain images".
        var widensForPictures: Bool {
            switch self {
            case .photos, .media: return true
            default: return false
            }
        }

        /// Whether this shape can lead with a cover (`ledeListRow`) at all
        /// (prd §906). A QUIET head — one with only its sentence — gives way
        /// to the cover, which carries the sentence as its note (§760); in a
        /// shape with no cover path that hand-off left the room with no
        /// lead of any kind (Railgun with no tokens, CardPointers with no
        /// deadlines). Where nothing can carry the line, the head stands.
        var carriesCover: Bool {
            switch self {
            case .ledger, .calendar, .reminders,
                 .cardPointers, .walletbeat, .l2beat, .wallet: return false
            default: return true
            }
        }
        init(source: String) {
            switch source {
            case "All":                 self = .all
            case "Photos":              self = .photos
            // App Store Connect, 2026-08-06 — its own shape for ONE row type:
            // a customer review is somebody else's words about your work, and
            // `.plain` drew it as an 80-character title with the text stored
            // and never rendered (the §313 X finding, one room over). Verdicts
            // and builds keep the band — they are one-line facts, and giving
            // them a card would spend the room's emphasis on the rows that
            // need it least.
            case ASCShape.source:       self = .appStoreConnect
            case "Wallet":              self = .wallet
            // The WALLET-RIDING money rooms (prd §485, 2026-08-26). Both had NO case
            // here, so they fell to `.plain` and drew the band's generic
            // sentence row — in rooms whose every row is a transfer, with the
            // amount and the direction already stamped on it
            // (`transferAmount`/`transferDirection`, since prd §369 and §397)
            // and `BandRow.moneyColumn` already built to read exactly that
            // pair. So the figure sat inside an 80-character sentence, and a
            // column of moves scanned as a column of prose where the wallet
            // room beside them has scanned as a ledger since §158.
            //
            // `.ledger` rather than `.wallet`: that shape carries the wallet
            // room's whole apparatus — its section switcher, its crown, its
            // tiles, its warnings — and these rooms have a head of their own.
            // What they share with it is one row anatomy and one flag.
            //
            // A non-transfer row in these rooms is unaffected by construction:
            // Privacy Pools' proof-required ALERT carries no
            // `transferDirection`, so `moneyAmount` returns nil and it keeps
            // its full sentence. The flag is opt-in per ROW, not per room.
            //
            // THE ONCHAIN CARDS ARE DELIBERATELY NOT HERE, and the reason is
            // data, not taste: a card's title states the spend in FIAT ("Spent
            // $12.40 with MetaMask Card") while its `transferAmount` is the
            // TOKEN amount ("12.40 USDC") — two spellings of one figure — so `titleText`'s
            // strip can never match and the row would print the amount twice,
            // in two units. Its honest column is the fiat one, which means
            // teaching the money column to prefer `priceValue`/`priceCurrency`
            // for a real ISO currency; that changes what §374's mask reads
            // (the trailing SYMBOL of `transferAmount`) and belongs in its own
            // pass rather than riding this one.
            //
            // The LITERALS — `demo-selftest.py`'s check F reads this switch to prove every
            // shape has a seeded source, and it resolves only three
            // indirections by name.
            case "Railgun", "Privacy Pools": self = .ledger
            case "Calendar":            self = .calendar
            // CardPointers, 2026-08-26 (prd §487) — the x402 finding again,
            // six rooms later and with the same three symptoms. It had no case
            // here, so `.plain` drew a `BandRow` per offer: one glyph, the
            // `Card · Merchant` title, and a trailing timestamp that is
            // `capturedAt` — which the ingest stamps `.now`, so every row in
            // the room shared one time under one "Today" header. The two facts
            // that make an offer an offer were on the row's own model and on
            // no screen: the terms on `summary` (which `BandRow` never reads)
            // and the deadline on `dueAt` (which only the head drew, for one
            // offer). Its own case rather than `.reminders`, whose band is a
            // one-line fact — an offer is three.
            //
            // The LITERAL — `demo-selftest.py`'s
            // check F reads this switch to prove every shape has a seeded
            // source, and it resolves only three indirections by name.
            case "CardPointers":        self = .cardPointers
            // The LITERAL, for the same reason as the line above.
            case "Walletbeat":          self = .walletbeat
            // The LITERAL, for the same reason as `case "Walletbeat"` above —
            // `demo-selftest.py`'s check F reads this switch by name.
            case "ETHBEAT":              self = .l2beat
            case "Reminders":           self = .reminders
            case "Notes":               self = .notes
            case "You":                 self = .you
            // The media room (prd §219, 2026-07-25): art at the medium's own
            // proportions instead of the All feed's 26pt square.
            case _ where MediaShape.isMediaFeed(source): self = .media
            default:                    self = .plain
            }
        }
    }
    var shape: Shape { Shape(source: source) }

    /// The design a row draws in. A merged room's own rows take the room's
    /// shape; a folded app's row (prd §1048, step 4) keeps its own where its
    /// own says something the room's does not — CardPointers' offer terms and
    /// deadline. Every other folded row reads as the room's ledger, which is
    /// already how card spends and transfers want to look.
    func rowShape(_ thing: Thing) -> Shape {
        // **THE FEED'S WALLET SECTION READS AS THE WALLET (prd §1343, user:
        // "fix rows").** A money row in the Feed keeps the ledger's band, its
        // amount pulled out to the right, as on the Wallet's own lists.
        // The Feed's Notes section reads as the Notes page (prd §1347).
        if source == "All", Pinboard.inRoom(thing) { return Shape(source: Pinboard.room) }
        if source == "All", BridgeCatalog.category(forSource: thing.source) == CategoryFold.walletRoom {
            if case .cardPointers = Shape(source: thing.source) { return .cardPointers }
            return .wallet
        }
        guard RoomAccounts.rides(room: source, source: thing.source) else { return shape }
        // Outside the Wallet a folded app's row keeps its own design: a
        // rating change reads as one in Reading, an article as an article.
        guard source == CategoryFold.walletRoom else { return Shape(source: thing.source) }
        if case .cardPointers = Shape(source: thing.source) { return .cardPointers }
        return shape
    }
}
