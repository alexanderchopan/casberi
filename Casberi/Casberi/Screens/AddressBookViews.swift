import SwiftUI
import SwiftData
import UIKit

/// The address book's shared pieces (2026-07-21): the kind mark, the
/// copy button every row carries, the name-an-address sheet, and the address
/// card behind a tap.

extension AddressBook.Entry {
    /// "…44b1 · 12 together · Contract" — the address, how much you've
    /// dealt with it, and what it turned out to be, when each is known. A
    /// `.wallet` says nothing extra: a wallet is the unmarked case, and
    /// labelling it would put a word on every row that differentiates none.
    ///
    /// `activity` is how many landed things name this address (`AddressActivity`)
    /// — added 2026-08-01, and placed AHEAD of the kind on purpose. The kind is
    /// already drawn: `AddressMark` gives a wallet a round face and everything
    /// else a square glyph, which is the whole reason that mark exists. What
    /// the row could not say is the only fact that makes this a relationships
    /// list rather than a list of strings — how much you've actually dealt with
    /// them. It's also the "Most active" sort's evidence: that sort reordered
    /// rows with nothing on screen explaining why, which reads as arbitrary.
    ///
    /// The short form is dropped when the ROW'S OWN NAME already is it
    /// (2026-08-13). `WalletStore.add`/`addBulk` file a bare
    /// address under `shortAddress` so every watched wallet is findable in its
    /// own book — a display fallback, not a name — and this line then repeated
    /// it directly underneath, so an unnamed wallet read "…44b1 / …44b1 · 12
    /// together". Asked through `isAutoName` rather than `name == short`,
    /// which is that function's whole reason for existing: the tail-only
    /// ruling (2026-08-12) means books already on disk hold the legacy
    /// `0x9a2E…44b1` spelling, and an equality test would call those a name
    /// the person chose and keep printing both.
    ///
    /// When dropping it leaves NOTHING — an unnamed address with no history,
    /// no resolved kind and no provenance — the line is ABSENT (seen
    /// on a device). It used to bring the short form back, which on a row whose
    /// NAME is already that short form printed the same string twice, one line
    /// under the other. That shape was masked while every such row also carried
    /// an activity clause; the roster passes `activity: nil` by ruling
    /// that a setup screen draws no readings, so it became the common case on
    /// exactly the rows a new person sees first. So it returns nil now —
    /// `AddressCard.summaryLine`'s own "stays absent rather than printing an
    /// empty line", which this doc has named as the better answer since it was
    /// written and deferred as "worth doing, not worth entangling this with".
    ///
    /// Only that one shape goes absent: a row keeps its short form whenever the
    /// name is a real name, because there the address is the second fact rather
    /// than the same fact again.
    /// `activity` gained its DATE on 2026-08-22. "12 together"
    /// reads identically whether the last of those twelve was on Tuesday or
    /// in 2023, so the count alone could not separate a correspondent from a
    /// stranger — which is the distinction a book of forty is read for. The
    /// phrase is `AddressBookShape.lastPhrase`'s, stated only when there is a
    /// count to attach it to: a date with no dealings behind it would be
    /// describing something the count says didn't happen.
    /// `standingIn` is a name the ADDRESS set for itself that the row is
    /// drawing in place of an auto name. It makes the row a named
    /// one, which is what brings the short form back to this line: once the
    /// name reads `ross.wei`, the address is the second fact rather than the
    /// same fact twice, which is the exact condition the `autoNamed` rule
    /// below was written for.
    func subline(activity: AddressActivity.Summary?,
                 standingIn: String? = nil) -> String? {
        // A CONTACT or a SOCIAL profile says NOTHING under its name (user
        // ruling, 2026-08-27, on a device: *"i don't think we need the subtext
        // for them, just makes it clunky to read"*). Everything the line could
        // have carried is either already drawn or not worth a line: the source
        // is the dot on the face, there is no address, no activity count, and
        // no kind word that isn't a restatement. A name and a face is what a
        // contacts app row is, and this is that row.
        guard !kind.isMonogram else { return nil }
        var parts: [String] = []
        // A CONTACT or a SOCIAL profile has no address, so it has no short
        // form worth printing — `short` of `bluesky:you` is the namespaced KEY
        // this app invented to file the row, and putting it on screen is
        // showing somebody our bookkeeping (seen on a device, 2026-08-27: the
        // rows read "bluesky:you · Bluesky · you"). Their provenance says
        // where they are from, which is the fact the short form was standing
        // in for everywhere else.
        let autoNamed = standingIn == nil
            && (kind.isMonogram || WalletStore.isAutoName(name, for: address))
        if !autoNamed { parts.append(short) }
        if let activity, activity.count > 0 {
            parts.append(String(localized: "\(activity.count) together"))
            // WHEN left the subline for the trailing edge — the
            // column ruling, applied to the book: identity reads down the left,
            // recency down the right, so a stale contact is found by scanning
            // one edge instead of parsing every line.
            // The phrase is `AddressBookShape.lastPhrase`'s, spelled once.
        }
        // A Bitcoin address's "kind" is its script type (Legacy/P2SH/Native
        // SegWit/Taproot) — a different axis than `kind.label`'s who-vs-
        // machinery question, read straight off the encoding, free
        // (2026-07-27). `kind.label` stays nil for a Bitcoin address (there's
        // no `eth_getCode` to ask), so the two never collide.
        if let label = kind.label { parts.append(label) }
        else if let script = BitcoinAddress.scriptKind(address) ?? BitcoinHD.kindWord(address) {
            parts.append(script)
        }
        if let provenance { parts.append(provenance) }
        guard parts.isEmpty else { return parts.joined(separator: " · ") }
        // Nothing else to say. An auto-named row's own NAME is this string, so
        // returning it prints one fact twice; a real name makes it the second
        // fact and it stands.
        return autoNamed ? nil : short
    }
}


/// What an address IS, as a mark. A wallet is a WHO — it wears the same
/// identicon face the watched wallets and transfer stages use, so the same
/// address looks the same everywhere. Everything else is machinery and wears a
/// square glyph, which is what lets a fifty-row book separate people from
/// contracts with no grouping UI at all.
struct AddressMark: View {
    let entry: AddressBook.Entry
    var size: CGFloat = DS.Face.list

    var body: some View {
        Group {
            if let glyph = entry.kind.glyph {
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .fill(DS.fillFaint)
                    .frame(width: size, height: size)
                    .overlay {
                        Image(systemName: glyph)
                            .dsMarkGlyph(size)
                            .foregroundStyle(DS.textSecondary)
                    }
            } else if entry.kind.isMonogram {
                // A CONTACT or a SOCIAL profile — a who with no
                // address behind it. `WalletFace` derives its pattern from the
                // address, so handing it `contact:AB12…` would draw a
                // confident identicon of a string nobody will ever see: noise
                // wearing the costume of identity (fake status, in pixels).
                //
                // **THEIR OWN PICTURE, ELSE A SILHOUETTE** (user ruling,
                // 2026-08-27, on a device: *"it looks weird when the letter
                // repeats as the avatar eg U for uma. also we already have
                // their avatar so presumably it would show there. for ones we
                // don't we should just use the silhouette icon"*). The
                // monogram was a letter restating the first letter of the word
                // beside it — a mark that adds nothing, twice per row. A
                // silhouette says the one true thing instead: this is a
                // person, and we have no picture of them.
                Circle()
                    .fill(DS.fillFaint)
                    .frame(width: size, height: size)
                    .overlay {
                        Image(systemName: "person.fill")
                            .dsMarkGlyph(size, scale: DSMarkScale.silhouette, weight: .regular)
                            .foregroundStyle(DS.textTertiary)
                    }
                    .overlay {
                        if let raw = entry.avatarURL, let url = URL(string: raw) {
                            AvatarImage(url: url)   // failure/empty: the silhouette shows through
                            .animation(DS.Motion.standard, value: raw)
                        }
                    }
                    .clipShape(Circle())
            } else {
                // CIRCULAR (2026-08-21). This view's own header has
                // said "a wallet is a WHO … everything else is machinery and
                // wears a square glyph" from the start, and the roster shelf drew
                // it that way — but every OTHER use of this mark took
                // `WalletFace`'s squircle default, so in the list a wallet and
                // a contract were both rounded rectangles and the whole
                // round-vs-square rule came down to colour-vs-gray. The face
                // is now the same shape wherever an address is a person: the
                // shelf, the book row, the group deck, the address card, the
                // preview under the field. The same ruling, one screen down —
                // "the best way to make it simple is things being the same."
                // THEIR PICTURE OVER THE IDENTICON (2026-09-25): a wallet
                // whose person has a face — an ENS avatar, a Bluesky
                // picture the join verified onto it — wears it, and
                // the identicon shows through until it loads or if it never
                // does. The branch above already did this for a social row;
                // a wallet-led contact ignored `avatarURL` entirely, so every
                // merged person in Addresses drew a pattern.
                WalletFace(address: entry.address, size: size, circular: true)
                    .overlay {
                        if let raw = entry.avatarURL, let url = URL(string: raw) {
                            AvatarImage(url: url)
                            .animation(DS.Motion.standard, value: raw)
                        }
                    }
                    .clipShape(Circle())
            }
        }
        // WHERE IT WAS MET, on the face itself (user ruling —
        // "vibenet maybe we don't need a badge if its an attribute someone
        // could just filter for it? … or the icon could replace the avatar
        // they have for their accounts but that may get wonky").
        //
        // The badge, and NOT the replacement: taking the face away to mark a
        // network is exactly the mislabelling the badge exists to undo, one axis
        // over. And not a filter chip either — a filter answers "show me only
        // vibenet", while the question you have mid-scan is "what is THIS
        // row", which only something on the row can answer.
        //
        // A dot, not a glyph: at `DS.Face.list` a mark inside 12pt is a smudge,
        // and the colour IS the statement — Base's own blue, the hue the
        // vibenet seat already wears everywhere else in the app.
        // **NO BADGE ON THE FACE** (user ruling, 2026-08-27, arrived at in
        // three steps on a device: *"it just needs some use of the vibenet
        // icon"* → *"i don't want those colored dots"* → *"tbh i don't think
        // we need a vibenet badge do we?"*).
        //
        // The answer is no, and the reason is the same rule that took the
        // monogram off these faces an hour earlier: a vibenet row already
        // prints "Vibenet" as its subline, so a badge says one word twice an
        // inch apart (read-it-twice). The coloured version failed on
        // its own terms besides — two sources shipped the same purple, so the
        // dot that existed to separate them could not — and merging a person's
        // accounts into one entry (`AddressBookPeople.merged`, since deleted) removed the
        // disambiguation job that was its last argument.
        //
        // What a face carries here is identity and nothing else: their
        // picture, or an identicon of their address, or a silhouette.
        // The kind reveal (2026-07-22). Detection lands
        // asynchronously — `eth_getCode` answers a beat after the row is on
        // screen — and the mark used to hard-swap from face to square glyph.
        // Now it turns over: the app worked out WHAT this address is while you
        // were looking at it, and that's a real moment, so it gets shown.
        // Keyed on the kind so nothing replays on a scroll or a rename.
        .transition(.scale(scale: 0.82).combined(with: .opacity))
        .id(entry.kind)
        .animation(DS.Motion.standard, value: entry.kind)
    }

    /// **Why a TESTNET address needs no mark of its own here** (user, when the
    /// badge came off: *"my concern was its a testnet address and don't want
    /// anyone to send funds, but we don't send funds"*).
    ///
    /// Right on both halves, and the second is what settles it: this app has
    /// no send path at all — watching can never move funds, which is the
    /// promise `WalletConnectBridge` proves with an empty methods list. So the
    /// hazard is not somebody spending here; it is somebody COPYING a devnet
    /// address out of here and pasting it into a wallet that can.
    ///
    /// That path is guarded by WORDS at the two places it passes through, and
    /// words are the right instrument because the risk is a misreading rather
    /// than a mis-tap: the row's subline says "Vibenet", and the card's kind
    /// line says it directly above the copy pill you would reach for. A badge
    /// added a third statement, one inch from the first, saying nothing the
    /// other two do not.
}

/// Copy — the book's most-used verb, so it rides every row instead of hiding
/// one level down. States the outcome in place (the app's own "a control says
/// what happens, then says it happened" grammar) rather than firing a toast
/// from a list row.
struct CopyAddressButton: View {
    /// How the verb is drawn. Three shapes because it appears in three kinds
    /// of place, and the middle one is not a variant of either neighbour.
    enum Style {
        /// A bare glyph on a faint square — a row's trailing affordance.
        case compact
        /// The word alone, no ground. For a control that already sits inside
        /// a filled container (`WalletScreen.manualPairingCard`), where a
        /// second fill would nest two grounds.
        case inline
        // `pill` (glyph and word in a capsule) is GONE:
        // the address card's copy is `DSCopyRow` now, a row.
    }

    let address: String
    var style: Style = .compact
    /// The pill's ink. Every caller takes the app tint now — the address card
    /// used to hand in that address's own hue so the pill, the `See all` link
    /// and the verb bar wore one identity, and that went with the pour
    /// (2026-08-22). Kept as a parameter rather than hard-wired: it is a
    /// reusable control, and the next caller may have a real reason.
    var tint: Color = DS.pickInk
    @State private var copied = false

    var body: some View {
        Button {
            DSPasteboard.copySensitive(address)
            DSHaptic.tap()
            withAnimation(DS.Motion.standard) { copied = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                withAnimation(DS.Motion.standard) { copied = false }
            }
        } label: {
            Group {
                switch style {
                case .inline:
                    Text(copied ? "Copied" : "Copy")
                        .dsText(.subhead15)
                        .foregroundStyle(copied ? DS.confirmInk : tint)
                        // A bare word is as tall as its text — floored.
                        .dsTapTarget()
                case .compact:
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .dsSymbolSwap(copied)
                        .dsGlyph(.caption)
                        .foregroundStyle(copied ? DS.confirm : DS.textSecondary)
                        .frame(width: 28, height: 28)
                        .dsWell(cornerRadius: DS.Radius.inner)
                        // DRAWN 28, TARGETED 44.
                        .dsTapTarget(RoundedRectangle(cornerRadius: DS.Radius.inner, style: .continuous))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressSpring())
        .dsHover()
        .accessibilityLabel(copied ? "Address copied" : "Copy address")
        // The compact form is a bare glyph, so the tooltip names the verb
        // and its object; the worded forms say less.
        .dsTooltip(copied ? String(localized: "Address copied")
                          : String(localized: "Copy address"))
    }
}

/// The address's chunks, wrapped and CENTRED.
///
/// `FlowLayout` (`ThingSheetView`) is leading-aligned and takes one spacing for
/// both axes; an address block needs its rows centred under the name and a
/// tight row gap against a wide column gap, so this is its own layout rather
/// than a parameter added to that one — the two answer different questions and
/// a shared one would grow a mode switch nobody reads.
///
/// It must WRAP and never truncate: this is the one screen where a hidden
/// character is a different address.
private struct AddressChunkFlow: Layout {
    var columnSpacing: CGFloat
    var rowSpacing: CGFloat

    private struct Run { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func runs(_ subviews: Subviews, width: CGFloat) -> [Run] {
        var out: [Run] = []
        var run = Run()
        for (i, view) in subviews.enumerated() {
            let size = view.sizeThatFits(.unspecified)
            let added = run.indices.isEmpty ? size.width : run.width + columnSpacing + size.width
            if added > width, !run.indices.isEmpty {
                out.append(run)
                run = Run()
                run.indices = [i]; run.width = size.width; run.height = size.height
            } else {
                run.indices.append(i)
                run.width = added
                run.height = max(run.height, size.height)
            }
        }
        if !run.indices.isEmpty { out.append(run) }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews,
                      cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = runs(subviews, width: width)
        let height = rows.reduce(0) { $0 + $1.height } + rowSpacing * CGFloat(max(0, rows.count - 1))
        let widest = rows.map(\.width).max() ?? 0
        return CGSize(width: min(width, max(widest, 0)), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize,
                       subviews: Subviews, cache: inout ()) {
        let rows = runs(subviews, width: bounds.width)
        var y = bounds.minY
        for row in rows {
            var x = bounds.minX + (bounds.width - row.width) / 2
            for i in row.indices {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2),
                                  proposal: .unspecified)
                x += size.width + columnSpacing
            }
            y += row.height + rowSpacing
        }
    }
}

/// The address card — one address, everything the app honestly
/// knows about it: its name, what it is, the address itself with Copy, and
/// your own history together, pulled from the corpus. Purely informational —
/// watching lives solely on the book row's own star, so the same
/// setting isn't a control in two places at once.
///
/// The history section is what makes this Casberi's rather than a contacts
/// app: landed transfers already carry `counterpartyAddress`, so the card can
/// show the relationship the corpus already recorded — without one extra
/// request.
/// Everything the corpus knows about one address, newest first — the shared
/// rule behind both the card's six-row preview and its "See all" screen, so
/// the two can never show different sets. Two kinds of belonging:
///   • a Wallet transaction where this address was the COUNTERPARTY (the
///     original "your history together" — someone you transacted with), and
///   • a Peer fill or Privacy Pools deposit MADE BY this address:
///     those seats ride the watched wallets and have no separate home, so a
///     watched wallet's own fills and deposits live on its address-book card.
/// `walletAddress` is the owner both bridges stamp on every thing they land.
// What belongs to an address now lives in `AddressActivity` (2026-08-01), so
// the Wallet manager's "Most active" sort, this card's own count, and the
// name-this-address nudge can no longer disagree about what activity means —
// they did, and the sort was the one that was wrong.

struct AddressCard: View {
    let entry: AddressBook.Entry
    /// Send to this address: supplied by a host that can close
    /// itself and raise Move after; nil draws no tile.
    var onSend: ((String) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    /// The sentence and the undo an unwatch owes — see
    /// `overflowMenu`. Re-added deliberately: a change retired this card's
    /// `bridges` environment on the grounds that an unread `@Environment` is a
    /// standing claim about a dependency that is not real, and this one IS.
    @Environment(ShellChrome.self) private var chrome
    // `scheme` retired here 2026-08-28 with the identity wash it read the
    // receipt's pour opacity for — the sheet is ink now (see `identityBlock`),
    // and the same reasoning the `bridges` note below gives applies: an unread
    // `@Environment` is a standing claim that this sheet depends on something
    // it does not.
    // `bridges` is back: the unwatch this card raises drops the
    // seats that rode the wallet (Safe, Privy) at once, through the catalog
    // store. It was retired while the card watched nothing.
    @Environment(BridgeStore.self) private var bridges
    private var book = AddressBook.shared
    /// Naming happens IN PLACE now — see `nameField`.
    @State private var editingName = false
    /// The bar's Name asks who this is first (a tray).
    @State private var askingWho = false
    @FocusState private var nameFocused: Bool
    @State private var nameDraft = ""
    /// The note field's draft (2026-08-27, the address-book unification) —
    /// see `noteBlock`.
    @State private var noteDraft = ""
    @FocusState private var noteFocused: Bool
    /// Bumped when a rename actually rewrote landed titles — the history rows
    /// stagger their cross-fade off it. See `rename(to:)`.
    @State private var renameCascade = 0
    /// What this address can move right now. nil until the read
    /// answers — the section simply isn't there yet, rather than claiming a
    /// zero it hasn't earned.
    @State private var exposure: WalletApprovalExposure?

    /// The primary names this address has set, filled by the task
    /// below. Empty until the read answers AND when it answered nothing —
    /// which is fine here precisely because both draw the same thing: no row.
    /// The distinction that matters (asked vs never asked) is kept by
    /// `AddressNames`, which is what stops the read being bought again.
    @State private var primaryNames: [AddressNames.Entry] = []

    /// WHETHER THIS ADDRESS BELONGS TO A VERIFIED HUMAN, READ off
    /// the store rather than copied into `@State` (`/code-review`, 2026-09-16).
    ///
    /// A copy taken after `fill` returned was wrong whenever the same address
    /// was already in flight from another surface — `fill` returns immediately
    /// then, so the card copied `.unknown` and kept it for the whole visit even
    /// as the answer landed. `WorldIDSource` is `@Observable`, so reading it
    /// here is what makes the line appear the moment anybody's read answers.
    /// A dictionary lookup, not a fetch — nothing here reaches the network
    /// (build 525's rule); the read is bought by the task below.
    ///
    /// `.unknown` and `.absent` both draw NOTHING — World ID's book holding no
    /// verification for an address is the ordinary answer for almost every
    /// address on earth, and drawing it would read as a claim about the person.
    private var worldStatus: WorldID.Status {
        WorldIDSource.shared.status(for: entry.address)
    }

    /// THE NAME THAT ARRIVED WHILE YOU WERE LOOKING — the one
    /// string `AddressArrivingName` types in, and nil on every visit where
    /// nothing was learned.
    ///
    /// It holds the STRING rather than a flag, and that is the whole of its
    /// correctness: `nameField`'s resting text is rebuilt by `.id(shownName)`
    /// on any later rename too, so a flag would type back a name you had just
    /// typed yourself — the app performing your own act. Comparing the string
    /// types exactly the one that came off the wire.
    @State private var arrivedName: String?

    /// A COPY JUST HAPPENED (2026-08-27). Two pieces of state
    /// because they answer two different questions and one of them is a fact:
    /// `copyToken` runs the sweep (decoration, dropped under Reduce Motion),
    /// `copyOpen` unfolds the house short form into the whole address for a
    /// beat (information, which Reduce Motion must not take away).
    ///
    /// The unfold exists because the row draws `current.short` and copies
    /// `current.address` — deliberately, and its own comment says so — which
    /// leaves the one screen whose subject is an address never showing the
    /// middle of it. Copying is the moment that gap matters most, since the
    /// next thing that string touches is somewhere that moves money.
    @State private var copyToken = 0
    @State private var copyOpen = false

    init(entry: AddressBook.Entry, onSend: ((String) -> Void)? = nil) {
        self.entry = entry
        self.onSend = onSend
    }

    /// Live, so a rename or a kind landing repaints the card.
    private var current: AddressBook.Entry { book.entry(for: entry.address) ?? entry }

    /// Whether the book actually HOLDS this address (2026-08-20).
    ///
    /// The card can be opened for one it doesn't: the connections card's nodes
    /// became doors (a follow-up), and a connected address nobody has
    /// ever named is precisely the one worth opening — so the entry handed in
    /// may be ephemeral, invented for the trip. Everything here still reads
    /// correctly off it; the only line that would LIE is `addedAt`, which
    /// would print "named today" about an address that was never named.
    private var isInBook: Bool { book.entry(for: entry.address) != nil }

    /// The corpus's own record of this address — counterparty transactions
    /// plus its own Peer/Pool activity (see `AddressActivity`), newest first.
    private var history: [Thing] {
        AddressActivity.history(for: entry.address, in: modelContext)
    }

    /// How far the sheet has been scrolled, for the header/nav hand-off below.
    /// Zero until the first geometry callback, so a sheet that never scrolls
    /// never shows a title.
    @State private var scrolled: CGFloat = 0

    var body: some View {
        DSSheetStack {
            ScrollView {
                // ONE fetch per body pass (2026-08-22). `history` is
                // a computed property that walks the corpus, and it had two
                // readers before this pass and would have had three after —
                // the same cost, one screen down, arriving the same way it did
                // there. A `let` in the builder rather than `@State`, so no
                // reader can ever be handed an array older than this pass.
                let things = history
                VStack(spacing: 0) {
                    identityHeader
                    lookalikeBand
                    // THE CONSUMER SIGNATURE — one row of equal
                    // tiles under the identity, which is what every profile
                    // people already know puts there. It replaces the Copy
                    // pill that used to hide in the identity block and the
                    // explorer link buried in the overflow menu: the two verbs
                    // this sheet is opened for, at the size of verbs.
                    actionTiles
                    reachSection
                    noteBlock
                    spine(things)
                    // Room for the pinned verb bar. `DS.Hit.min` plus the
                    // bar's own padding — spelled from the token so the two
                    // cannot drift apart.
                    Color.clear.frame(height: DS.Space.s4)
                }
            }
            .scrollIndicators(.hidden)
            .dsAdaptiveContentWidth()
            // The name hands off to the nav title as the header leaves
            // (2026-08-22). The subject of this sheet is an
            // identity, and until now it left the screen entirely the moment
            // you started reading the history that belongs to it. The fade
            // ends as the head's line clears the bar (`titleReveal`), so the
            // two never both read as the title.
            .onScrollGeometryChange(for: CGFloat.self) { geo in
                max(0, geo.contentOffset.y + geo.contentInsets.top)
            } action: { _, new in
                guard abs(scrolled - new) > 1 else { return }
                scrolled = new
            }
            .dsPageBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(shownName)
                        .dsText(.heading20)
                        .foregroundStyle(DS.textPrimary)
                        .lineLimit(1)
                        .opacity(titleReveal)
                        .accessibilityHidden(titleReveal < 0.5)
                }
            }
            .dsSheetDismiss { dismiss() }
            // Someone you have, or a new name; the card stands in a stack,
            // so the tray pushes inside it.
            .dsOneSheet(isPresented: $askingWho, pushes: true) {
                AddToContactTray(address: entry.address) { beginRename() }
                    .environment(chrome)
            }
            .task { await AddressKind.detect(entry.address) }
            // A READ BOUGHT BY AN INTENT (the `AddressNames` rule): opening
            // this card is what asks World Chain, and a row scrolling past
            // never does. Whatever is already known draws on the first frame
            // because the line reads the store; `fill` returns having asked
            // nothing when the answer is fresh.
            .task(id: entry.address) {
                await WorldIDSource.shared.fill(entry.address)
            }
            .task {
                exposure = await WalletApprovalExposure.forSpender(entry.address,
                                                                   context: modelContext)
            }
            .task(id: entry.address) {
                // Shown first from whatever is already known, so a second
                // visit draws the names on the first frame instead of
                // flickering them in. `fill` returns immediately when the
                // answer is fresh, so the common case buys nothing.
                let names = AddressNames.shared
                primaryNames = names.names(for: entry.address) ?? []
                // What the card was standing under BEFORE it asked — nil when
                // the address had nothing known, which is the only state an
                // arrival can come out of.
                let before = primaryNames.first?.name
                await names.fill(entry.address)
                let after = names.names(for: entry.address) ?? []
                // AN ARRIVAL, not a redraw. Three conditions and
                // each rules out a different non-event: nothing was known a
                // moment ago, something is now, and the card is standing under
                // an auto name — so the string that landed is the one the
                // title is about to start showing. On a second visit `fill`
                // returns from cache having asked nothing and `before` already
                // holds the name, so nothing types, which is right: nothing
                // was learned.
                if unnamed, before == nil, let landed = after.first?.name {
                    arrivedName = landed
                }
                withAnimation(DS.Motion.standard) {
                    primaryNames = after
                }
            }
        }
        .presentationBackground(DS.surfaceSheet)
        .dsColorScheme()
        // Declared HERE rather than at its call sites (2026-08-20): this
        // card is presented from the thing sheet's face tap AND the wallet
        // book, both inside a `switch`, so a call-site size would have to
        // be written twice and could drift. The corner rides with it
        // — this card was the last presented sheet in the app still
        // taking whatever corner the system happened to give it.
        .dsNavSheet()
    }

    /// 0 while the head's line is still on screen, 1 once it has cleared the
    /// bar: the mark's own height under the air over it, faded in over the
    /// last stretch.
    private var titleReveal: Double {
        let cleared = Self.headTop + DS.Face.shelf
        let fade = DS.Space.s6
        return min(1, max(0, (scrolled - (cleared - fade)) / fade))
    }

    // MARK: - Identity

    /// The mark, the name and what it is: everything answering "who is
    /// this", as the held token's sheet leads: the mark and the name on one
    /// line from the left, the kind under them in grey. A sheet about one
    /// thing opens the same way whether the thing is a token, a subscription
    /// or an address, so the eye starts in one place on all of them.
    ///
    /// It composes its own line, not a shared head, for one reason: this head
    /// is partly a control. Naming happens in place (`nameField`), because
    /// naming is the act this card exists for and an alert covered the
    /// retitle sweeping down the history, so the title is a field and no
    /// head that takes a `String` can hold it.
    ///
    /// The address's own hue stays on the mark and nowhere else: the mark is
    /// made of the address, so there the colour is identity. Behind it, it
    /// would be a tint with nothing to say.
    private var identityHeader: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: DS.Space.s3) {
                // THE FACE IS MADE OF THE ADDRESS: see `AddressReveal`.
                AddressMark(entry: current, size: DS.Face.shelf)
                    .addressFaceReveal(hue: pourHue, isFace: current.kind.glyph == nil)
                    // Entering at the size the row drew it. Outside the
                    // reveal, so the ring grows with the face.
                    .addressHeroArrival(size: DS.Face.shelf)
                nameField
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let stamp = identityStamp {
                    // What this address is to you, a quiet word at the end of
                    // the name's line: neither state is one to act on, so it
                    // takes no ink of its own. It leaves when the state does:
                    // naming an address ends "Not kept" in the same beat the
                    // title changes.
                    Text(stamp)
                        .dsText(.label15)
                        .foregroundStyle(DS.textSecondary)
                        .lineLimit(1)
                        .fixedSize()
                        .transition(.opacity)
                }
            }
            .animation(DS.Motion.standard, value: identityStamp)
            // What kind of thing this is, under the name. A person whose
            // accounts are listed below says nothing here, and draws no line.
            if !kindLine.isEmpty {
                Text(kindLine)
                    .dsText(.label15).foregroundStyle(DS.textSecondary)
                    .padding(.top, DS.Space.s1)
            }
            bitcoinVintageLine
            worldIDLine
                .animation(DS.Motion.standard, value: worldStatus)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DSRoomChassis.leadInset)
        .padding(.top, Self.headTop)
        .padding(.bottom, DS.Space.s6)
    }

    /// The air over the head, under the sheet's bar.
    private static let headTop: CGFloat = DS.Space.s2

    /// The state worth stamping on an identity — one of your own five, or a
    /// row you are looking at without having kept it. Neutral ink either way:
    /// neither is a thing to act on, which is the bar `DSSheetHead` sets for
    /// spending `DS.attention` on a stamp.
    private var identityStamp: String? {
        if isWatched { return String(localized: "Following") }
        // "Not kept" is a state an ADDRESS can be in — you met it and have not
        // named it. A contact or a social profile is never "kept" and is not
        // meant to be (`AddressBookPeople`: they are shown, not stored), so the
        // stamp read as a warning about a row that is working exactly as
        // designed (seen on a device).
        if !isInBook, !current.kind.isMonogram { return String(localized: "Not kept") }
        return nil
    }

    /// Rename, and the door out of the book — the two verbs that are not this
    /// screen's decision.
    ///
    /// The secondary verbs ride a "More" tile at the end of `actionTiles`, in
    /// the content: nothing that acts sits at the top of a screen, and this menu was a top-leading toolbar item until a later change.
    ///
    /// Drawn only when it holds a row (`hasOverflow`) — an empty menu is a
    /// dead control.
    private var hasOverflow: Bool {
        canRename || isWatched
            || (WalletStore.shared.canWatchMore && !current.kind.isMonogram)
            || (isInBook && !isWatched)
    }

    private var overflowMenu: some View {
        Menu {
            // Absent, never disabled, for a contact or a social profile — a
            // dead menu row is a dead control with a longer press (see
            // `canRename`).
            if canRename {
                Button { beginRename() } label: { Label("Rename", systemImage: "pencil") }
            }
            // THE WATCH VERB IS BACK, AS A MENU ROW (2026-08-29),
            // partially reversing the removal of the pinned watch bar.
            //
            // The removal was right that a READING surface must not fetch, and the
            // pinned bar it deleted was a full-width control on a card whose
            // job is to state. What the deletion cost only became visible once
            // a change gave the book its single omnibox: watching then had exactly
            // ONE entrance in the whole app — the paste preview — and
            // `previewAddress` only fires for an address or a resolvable ENS
            // name. So an address ALREADY in your book could not be watched at
            // all: typing its name surfaced the row and offered nothing, and
            // the only route was to copy the address out of the card and paste
            // it back into the field you had just left.
            //
            // A secondary verb in an overflow menu is not the bar that was
            // deleted. It is also where the earlier note already said this
            // belonged — "inside a group the watch verb belongs on the
            // address's own card".
            //
            // **BOTH directions, one implementation.** Stopping a watch prunes
            // this wallet's landed rows, decides whether the book entry leaves
            // with it, and owes a sentence and an undo for both — so it is
            // `WalletUnwatch.perform` here exactly as it is on the book row. A
            // second copy would be two answers to one question.
            //
            // The pair is what makes the verb discoverable at all:
            // a plain TAP on a row opens this card, where both directions are
            // named in words. Before it, unwatching was a swipe or a
            // long-press and nothing else — reported as *"it's not clear how
            // you unwatch an address, I guess you long press"*.
            //
            // Absent, never disabled, in the two states Watch cannot act: the
            // roster is full, or the row is a contact or social profile with no
            // chain to read. Neither on the Mac, which carries no wallet:
            // the list it would change is the phone's too.
            if WalletHere.isOn, isWatched {
                Button(role: .destructive) {
                    WalletUnwatch.perform(current, context: modelContext, chrome: chrome, bridges: bridges)
                } label: { Label("Unfollow", systemImage: "minus.circle") }
            } else if WalletHere.isOn, WalletStore.shared.canWatchMore, !current.kind.isMonogram {
                Button {
                    // The BOOK's address, which is the resolved form — the same
                    // identity this card has been showing. A PLACEHOLDER
                    // name is not carried across as a roster label: it would
                    // pin `…44b1` as a chosen word and defeat the fold on
                    // the way back out.
                    let placeholder = WalletStore.isAutoName(current.name, for: current.address)
                    if WalletStore.shared.add(current.address,
                                              label: placeholder ? "" : current.name) {
                        DSHaptic.success()
                    }
                } label: { Label("Follow", systemImage: "eye") }
            }
            // The explorer is NOT offered here: the Explorer tile beside this
            // menu is the one door out (one verb in one place).
            // NOT OFFERED FOR A WATCHED ADDRESS. `WalletStore.add`
            // guarantees every watched wallet is also a book entry, so removing
            // the entry under a live watch leaves a wallet the app reads and
            // cannot name — and the very next sync would file it again under a
            // placeholder, which is a verb that undoes itself. Stop watching
            // first; the fold above takes the placeholder with it.
            if isInBook, !isWatched {
                Button(role: .destructive) {
                    rename(to: "")
                } label: { Label("Remove from Contacts", systemImage: "trash") }
            }
        } label: {
            Text("More")
                .dsText(.label15)
                .foregroundStyle(DS.textSecondary)
                .frame(minHeight: DS.Hit.min)
                .contentShape(Rectangle())
        }
        .dsHover()
        .accessibilityLabel(Text("More"))
    }

    /// THE NAME, EDITED WHERE IT STANDS (2026-08-22).
    ///
    /// **Why the alert had to go.** Naming is the act this card exists for —
    /// `rename(to:)`'s own header says a name "rewrites every transaction
    /// you've ever had with this address, all at once, and that is the entire
    /// argument for naming anything", and a change built the cascade that shows it
    /// sweeping down the history. An `.alert` covers the card while you type,
    /// so the cascade ran under a dimmed screen behind a dialog and was over
    /// by the time the dialog dismissed. The one moment the card was built
    /// around could not be watched from the card.
    ///
    /// Committing on BLUR as well as on submit, because a sheet has a dozen
    /// ways to leave a field and losing a typed name to any of them is the
    /// worse failure. `commitName` is idempotent for exactly that reason —
    /// submit drops focus, so both paths fire on every hardware return.
    ///
    /// The pencil appears only while the name is a PLACEHOLDER the app minted
    /// (`WalletStore.isAutoName` — `…44b1`, not something anybody typed),
    /// which is precisely when naming is the thing to do. Once it carries a
    /// real name the invitation would be chrome on the hero, and the labelled
    /// verb still lives in the overflow menu.
    @ViewBuilder
    private var nameField: some View {
        if editingName {
            // At the name's own rung and from the left, where the name
            // stood: the rename edits the thing, it does not replace it with
            // a control somewhere else.
            TextField("Name", text: $nameDraft)
                .dsText(.heading24)
                .foregroundStyle(DS.textPrimary)
                .multilineTextAlignment(.leading)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($nameFocused)
                .onSubmit { commitName() }
                .padding(.horizontal, DS.Space.s3)
                .frame(minHeight: DS.Hit.min)
                .dsWell(cornerRadius: DS.Radius.inner, recessed: true)
                .onAppear {
                    // One turn later: a `@FocusState` set in the same turn the
                    // field first appears is read before the field exists to
                    // take it, and the keyboard silently never rises.
                    DispatchQueue.main.async { nameFocused = true }
                }
                .onChange(of: nameFocused) { _, focused in
                    if !focused { commitName() }
                }
        } else {
            Button { beginRename() } label: {
                HStack(spacing: DS.Space.s2) {
                    // The NAME reveal (2026-08-01) — `AddressMark`'s kind
                    // turn-over applied to the other half of the
                    // question. An address added bare stands under its own
                    // short form; a beat later reverse ENS answers, or a
                    // typed `.eth` resolves and `reconcileAliases` re-keys
                    // the row, and the card learns what to call it while
                    // you are looking at it.
                    //
                    // …and when what answered is the ADDRESS ITSELF, it is
                    // WRITTEN IN rather than cross-faded. The two
                    // treatments run together and read as one moment: the
                    // scale swap carries the placeholder out while the name
                    // types itself over the space it left. See
                    // `AddressArrivingName` for why only an arrival types.
                    AddressArrivingName(name: shownName,
                                        style: .heading24,
                                        typeOn: shownName == arrivedName)
                        // One line beside the mark: a long name shrinks a
                        // step, then ends at its tail.
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                        .id(shownName)
                        .animation(DS.Motion.standard, value: shownName)
                    if unnamed, canRename {
                        // THE INVITATION RETIRES. The pencil is
                        // here because naming is the thing to do, so the
                        // moment it is done the mark has nothing left to ask
                        // for — and it used to vanish between two frames,
                        // which is the one part of naming that the card could
                        // show and did not. It leaves the way the star flight
                        // and the kind turn-over leave: as an object, not as a
                        // value snapping.
                        Image(systemName: "pencil")
                            .dsGlyph(.caption)
                            .foregroundStyle(DS.textTertiary)
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                .animation(DS.Motion.standard, value: unnamed)
                .contentShape(Rectangle())
                .dsTapTarget()
            }
            .buttonStyle(RowPress())
            // A contact's or a profile's name is not ours to rewrite
            // (`canRename`), so the tap is removed rather than left to do
            // nothing — a dead control, in the one place the card is stating who somebody
            // is. `allowsHitTesting` rather than `.disabled`, which would dim
            // the name itself and make a perfectly good title read as inert.
            .allowsHitTesting(canRename)
            .accessibilityLabel(Text(shownName))
            .accessibilityHint(canRename ? Text("Rename this address") : Text(""))
        }
    }

    /// Whether this address is still standing under a name the app minted for
    /// it rather than one anybody chose. `isAutoName` and never a comparison
    /// against `shortAddress` — books written before the tail-only ruling hold
    /// the old spelling, and that function is the only thing that knows both.
    private var unnamed: Bool {
        WalletStore.isAutoName(current.name, for: current.address)
    }

    /// The name the ADDRESS set for itself, drawn in place of an auto name
    /// — the row's rule, so a row reading `ross.wei` opens a card
    /// that says the same thing rather than falling back to `…5a20`.
    ///
    /// `unnamed` still governs the pencil, and correctly: a name the address
    /// chose is not a name YOU chose, so the offer to give it one stands.
    private var standingIn: String? {
        guard unnamed else { return nil }
        return primaryNames.first?.name
    }

    /// An auto name is drawn in TODAY's spelling (`...5a20`),
    /// whatever spelling an older build stored.
    private var shownName: String { standingIn ?? (unnamed ? current.short : current.name) }

    /// Whether this card may be renamed at all.
    ///
    /// A CONTACT and a SOCIAL profile are shut, and not because writing them
    /// is hard: their name belongs to the source that holds them — Apple's
    /// address book, or the person's own profile — and `AddressBook.setName`
    /// on one would mint a persisted, iCloud-synced ledger entry keyed
    /// `contact:AB12…`, which is neither an address nor anything the phone
    /// book would ever agree with. The name in front of you is theirs; this
    /// book is showing it, not keeping it.
    private var canRename: Bool { !current.kind.isMonogram }

    private func beginRename() {
        guard canRename else { return }
        nameDraft = current.name
        DSHaptic.tap()
        withAnimation(DS.Motion.standard) { editingName = true }
    }

    /// Idempotent on purpose — submit drops focus, so both the `onSubmit` and
    /// the `onChange` fire for one hardware return.
    private func commitName() {
        guard editingName else { return }
        withAnimation(DS.Motion.standard) { editingName = false }
        nameFocused = false
        let typed = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard typed != current.name else { return }
        rename(to: typed)
    }

    /// THE ADDRESS, WHOLE (2026-08-22).
    ///
    /// **It was a middle-truncated capsule and that could never work here.**
    /// `truncationMode(.middle)` at 390pt cannot show forty-two characters, so
    /// the one screen that exists to tell two look-alike addresses apart was
    /// hiding precisely the characters they differ in — the same objection
    /// `lookalikeBand` prints both addresses in full to answer.
    ///
    /// So it wraps instead: ten groups of four, centred, every character
    /// present. The groups are what make it readable — forty-two unbroken
    /// characters is a wall, and a person checking an address checks it in
    /// chunks whether the app offers them or not.
    ///
    /// The first and last group sit one ramp step brighter because they are
    /// the ones every other surface shows (`WalletStore.shortAddress`), so the
    /// eye can find its footing before reading the middle.
    /// EVERY ACCOUNT ITS OWN BLOCK (user: *"what i am saying is an
    /// account needs multiple address blocks"*).
    ///
    /// A merged person is reached in several places, and each of those is a
    /// value somebody may want the way they want an address: labelled, legible,
    /// and copyable on its own. So this is the address block repeated per
    /// account rather than a list of sentences about them — the anatomy a
    /// contacts app uses for somebody's three phone numbers, which is the same
    /// problem.
    ///
    /// The value is monospaced like an address for the same reason an address
    /// is: these are identifiers to be compared character by character, not
    /// names to be read. Each carries its own
    /// copy verb, because copying "their Farcaster handle" is a different act
    /// from copying "their Bluesky handle" and one pill could only ever do one
    /// of them.
    /// **WAYS TO REACH THEM, AS ONE GROUP** (user: *"think
    /// about how Fantastical and Cardhop does its addresses"*).
    ///
    /// Cardhop's grammar exactly, and it is the fix for what the user called
    /// a database: the VALUE leads at reading size and the source is the small
    /// label above it — the inverse of a label column with mono values, which
    /// is a fact table however well it is spaced. The rows stand on no plate
    /// and are separated by air rather than by dividers (no
    /// hairlines, ever); each carries a round icon disc and its own copy on
    /// the trailing edge.
    ///
    /// The row is a real HIT TARGET — the whole row copies — because in a
    /// contacts app tapping the number is how you use it; the trailing glyph
    /// says so rather than being the only place that works.
    @ViewBuilder
    private var reachSection: some View {
        let lines = reachLines
        if !lines.isEmpty {
            VStack(spacing: 0) {
                ForEach(lines, id: \.value) { line in
                    // A NEW WAY TO REACH THEM ARRIVING. The names
                    // land asynchronously — the card is already on screen when
                    // a registry answers — so this list GROWS while you read
                    // it, and the row used to appear between two frames. The
                    // same arrival the title types in, said once more in the
                    // place it changes what you can do: there is now a name
                    // here you can copy.
                    //
                    // The insertion is animated by the `withAnimation` around
                    // `primaryNames` in the card's own task, not by a modifier
                    // here — a transition needs a driving animation and this
                    // list must NOT animate its own rebuild, or the address
                    // row would scale every time the copy unfold redraws it.
                    Button {
                        didCopy(line.clipboard)
                    } label: {
                        HStack(spacing: DS.Space.s3) {
                            // Bare and pink: no disc behind it.
                            Image(systemName: line.glyph)
                                .dsGlyph(.body)
                                .foregroundStyle(DS.brandInk)
                                .frame(width: 38, height: 38)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(line.label)
                                    .dsText(.subhead15)
                                    .foregroundStyle(DS.textTertiary)
                                    .lineLimit(1)
                                // The value at READING size, in the rung's own
                                // weight — this is the fact the row
                                // exists for.
                                Text(line.value)
                                    .dsText(line.monospaced ? .mono20 : .body20)
                                    .foregroundStyle(DS.textPrimary)
                                    .textSelection(.enabled)
                                    .lineLimit(2)
                                    .truncationMode(.middle)
                                    // The light runs through the characters
                                    // that were copied, in the hue the face is
                                    // worked out from.
                                    .addressCopySweep(token: copyToken, hue: pourHue)
                            }
                            Spacer(minLength: DS.Space.s2)
                            Image(systemName: "doc.on.doc")
                                .dsGlyph(.caption)
                                .foregroundStyle(DS.textTertiary)
                        }
                        .padding(.vertical, DS.Space.s2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                    .dsHover()
                    .accessibilityLabel(Text("\(line.label), \(line.value). Copy"))
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
                }
            }
            // On no plate: the rows stand in the sheet's column.
            .padding(.horizontal, DSRoomChassis.leadInset)
            .padding(.bottom, DS.Space.s6)
            // The unfold and the fold back, on the app's own spring.
            .animation(DS.Motion.standard, value: copyOpen)
        }
    }

    /// One row per way to reach this entry. A person's accounts when the row
    /// carries them, else the address itself — so a plain wallet gets the same
    /// anatomy as a merged person rather than a different screen.
    private var reachLines: [ReachLine] {
        if let accounts = current.accounts, !accounts.isEmpty {
            return accounts.map { line in
                // "Source · value", split on the FIRST separator — a source
                // name never contains one, a handle might.
                let parts = line.components(separatedBy: " · ")
                let label = parts.first ?? line
                let value = parts.count > 1
                    ? parts.dropFirst().joined(separator: " · ") : ""
                return ReachLine(label: label, value: value,
                                 copyValue: nil,
                                 glyph: Self.reachGlyph(for: label),
                                 // A handle is a NAME and reads as one; only
                                 // a hex or base58 string needs the mono face
                                 // that makes character-by-character
                                 // comparison possible.
                                 monospaced: ENS.isHexAddress(value) || value.count > 24)
            }.filter { !$0.value.isEmpty }
        }
        guard !current.kind.isMonogram else { return [] }
        // The HOUSE SHORT FORM for a hex address (seen on a device): the full
        // forty characters wrap to two dense mono lines and dominate the card,
        // and every other surface in this app names an address by its tail.
        // Copying is unaffected — the row and the Copy tile both put the WHOLE
        // address on the clipboard, which is what the earlier "never elide a
        // value you can copy" ruling was protecting. That ruling stands where
        // it was made: a handle or a pubkey, which has no house short form and
        // is read character by character, is still carried whole.
        let hex = ENS.isHexAddress(current.address)
        // …EXCEPT for the beat after a copy: the short form
        // unfolds into the whole address, which is what the clipboard just
        // took. It folds back on its own — this is an answer to a verb, not a
        // second way to read the card.
        let address = ReachLine(label: AddressBookPeople.addressLabel(for: current),
                                value: hex && !copyOpen ? current.short : current.address,
                                copyValue: current.address,
                                glyph: "cube", monospaced: true)
        // WHAT THIS ADDRESS CALLS ITSELF — its primary name on ENS,
        // Wei and Gwei, each a genuine way to reach it and so a row of this
        // list rather than a card of its own.
        //
        // They sit AFTER the address deliberately, and not only for reading
        // order: `actionTiles` copies `reachLines.first`, so the Copy tile
        // must keep meaning the address.
        //
        // No row is drawn for a service that answered nothing, and none is
        // drawn before the read returns — an address with no names and one we
        // have not asked about must not look alike.
        return [address] + primaryNames.map { entry in
            ReachLine(label: entry.label, value: entry.name,
                      copyValue: entry.name,
                      // A name is read as a word, not compared character by
                      // character, so it takes the reading face — this list's
                      // own rule for a handle, one row up.
                      glyph: "at", monospaced: false)
        }
    }

    /// One way to reach this entry. `copyValue` is what the clipboard gets and
    /// defaults to what is drawn — they differ only where the row shows a
    /// short form of something longer.
    struct ReachLine {
        let label: String
        let value: String
        var copyValue: String?
        let glyph: String
        let monospaced: Bool
        var clipboard: String { copyValue ?? value }
    }

    /// The disc's glyph per source. A shape rather than a brand mark: at 16pt
    /// a bundled logo is a smudge (the badge lesson, earlier the same day),
    /// and these read as categories — a chain, a person, a place.
    static func reachGlyph(for label: String) -> String {
        switch label {
        case "Bluesky", "Twitch": return "at"
        case "Contacts": return "person.crop.circle"
        default:         return "cube"
        }
    }

    /// **THE ACTION TILES** — equal tiles under the identity,
    /// the shape every consumer profile puts there.
    ///
    /// It replaces two things that were hiding: the Copy pill, which sat
    /// inside the identity block at the weight of a caption, and the explorer
    /// link, which was a row in the overflow menu. Those are the two verbs
    /// this sheet is opened for; they get to look like verbs.
    ///
    /// A tile is ABSENT rather than disabled when its verb cannot run — a
    /// person with no address has nothing to copy and no explorer to open,
    /// so the row simply narrows.
    /// The last tile is `overflowMenu`, the card's secondary verbs.
    @ViewBuilder
    private var actionTiles: some View {
        let copyValue = reachLines.first?.clipboard
        // What you can do with an address is one bar of keys, the
        // likeliest first, as a contact's page has (`DSVerbKeys`). The glyph
        // tiles and the pinned slab were this card's own parts.
        VStack(alignment: .trailing, spacing: DS.Space.s2) {
            if hasOverflow { overflowMenu }
            DSVerbKeys(keys: replies(copyValue))
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.horizontal, DS.Space.s4)
        .padding(.bottom, DS.Space.s6)
    }

    private func replies(_ copyValue: String?) -> [DSVerbKeys.Key] {
        var out: [DSVerbKeys.Key] = []
        if let onSend, ContactSheet.sendable(current.address) {
            out.append(.init(id: "send", word: String(localized: "Send")) { onSend(current.address) })
        }
        if let copyValue {
            out.append(.init(id: "copy", word: String(localized: "Copy")) { didCopy(copyValue) })
        }
        if bottomBarShown {
            // Who is this: someone you have, else the name in place.
            out.append(.init(id: "name", word: String(localized: "Name")) {
                if canRename, AddToContact.asks(for: entry.address) { askingWho = true } else { beginRename() }
            })
        }
        if let link = explorerLink {
            out.append(.init(id: "explorer", word: String(localized: "Explorer")) { openURL(link.url) })
        }
        return out
    }

    /// EVERY copy on this card runs through here — the tile's and
    /// the reach row's — so the two most-used verbs on the screen cannot come
    /// to answer differently, which is exactly what had happened: the row's
    /// own `CopyAddressButton` says "Copied" in place and the tile said
    /// nothing at all.
    private func didCopy(_ value: String) {
        DSPasteboard.copy(value)
        DSHaptic.tap()
        copyToken &+= 1
        // The unfold is offered only where something is actually folded. A
        // handle, an email or a pubkey is drawn whole already (`reachLines`
        // elides the HEX short form and nothing else), so opening one would be
        // an animation that changes no character on screen.
        guard value == current.address, ENS.isHexAddress(current.address) else { return }
        let token = copyToken
        withAnimation(DS.Motion.standard) { copyOpen = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            // A second copy inside the window owns the fold — otherwise the
            // first one's timer closes the second one's answer early.
            guard copyToken == token else { return }
            withAnimation(DS.Motion.standard) { copyOpen = false }
        }
    }

    private var addressBlock: some View {
        let chunks = AddressSpine.chunks(current.address)
        return AddressChunkFlow(columnSpacing: DS.Space.s2, rowSpacing: 1) {
            ForEach(Array(chunks.enumerated()), id: \.offset) { index, chunk in
                Text(verbatim: chunk)
                    .dsText(.mono20)
                    .foregroundStyle(index == 0 || index == chunks.count - 1
                                     ? DS.textSecondary : DS.textTertiary)
                    // Ends first, middle after — `AddressEndsFirst`'s reading,
                    // rebuilt per chunk because a horizontal mask over a
                    // WRAPPING container would uncover the middle of each line
                    // rather than the ends of the address.
                    .addressChunkReveal(index: index, count: chunks.count)
            }
        }
        .frame(maxWidth: 300)
        .padding(.horizontal, DS.Space.s4)
        // One string to VoiceOver: reading it as ten labels puts a pause every
        // four characters, which on this screen is a different address.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(current.address))
    }

    /// Copy — a ROW under the address (it was `CopyAddressButton`'s
    /// `.pill`, a glyph and word in a faint capsule).
    ///
    /// It used to take this address's own hue, along with `See all` and the
    /// verb bar, so the whole card read as one identity. That went with the
    /// pour (2026-08-22, user ruling): a control in a per-address colour is a
    /// control whose colour means nothing you can act on. The identity colour
    /// stays where it IS the identity — the face and its ring.
    private var copyPill: some View {
        DSCopyRow(value: current.address, label: "Copy address")
    }


    /// A wallet is a who and owns a hue; a contract or a Safe is machinery and
    /// borrows the app's. Mirrors the mark's own round-vs-square rule, so the
    /// card's color says the same thing its face does.
    ///
    /// A SMART ACCOUNT sits with the whos (2026-08-03) — it's
    /// somebody's wallet that happens to be made of code, and it keeps its
    /// identicon face for exactly that reason (see `AddressBook.Kind.glyph`).
    /// Colour has to agree with the face, or the card would say two things.
    ///
    /// **The name is now historical.** There is no pour on this sheet since
    /// 2026-08-22, and no control takes this colour either — only the face and
    /// the ring that draws it, which is the one place the colour is the
    /// address's identity rather than decoration.
    private var pourHue: Color {
        switch current.kind {
        case .wallet, .unknown, .smartAccount: return WalletFace.tint(for: current.address)
        case .contract, .safe, .key:  return DS.brandInk
        // A CONTACT or a SOCIAL profile is a who, so it sits with the faces —
        // but its "address" is a namespaced key rather than a real one, so the
        // hue is derived from the NAME. That keeps the pour behind the paper
        // this person's own colour without pretending the key it was
        // derived from means anything.
        case .contact, .social: return WalletFace.tint(for: current.name)
        }
    }

    /// A Bitcoin address's balance and the age of its oldest unspent piece
    /// (2026-07-27) — the one fact this app can state about a Bitcoin
    /// holding that it structurally cannot state about any other asset it
    /// reads. An ETH balance is a single number with no history inside it; a
    /// Bitcoin balance is a pile of individually dated UTXOs, so "how long
    /// have you held this" is answerable here and nowhere else.
    ///
    /// A standing line, never a moment: it moves DOWN when a spend consumes
    /// the oldest piece, and celebrating that would be exactly the kind of
    /// congratulation the floor ruling forbids. Renders nothing at all
    /// until the sweep has actually cached both facts — an address card that
    /// has never synced says nothing rather than guessing.
    @ViewBuilder
    private var bitcoinVintageLine: some View {
        if BitcoinAddress.isWatchable(current.address),
           let sats = BitcoinBridge.cachedBalanceSats(for: current.address), sats > 0 {
            // A BTC balance is a balance. The vintage beside it is
            // not — "oldest piece from March 2017" says when, not how much,
            // and it is the whole point of the line.
            let amount = BalancePrivacy.shared.value(BitcoinBridge.formatAmount(sats: sats))
            if let since = BitcoinBridge.vintage(for: current.address) {
                Text("\(amount) · oldest piece from \(since.formatted(.dateTime.month(.wide).year()))")
                    .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(verbatim: amount)
                    .dsText(.subhead15).foregroundStyle(DS.textSecondary)
            }
        }
    }

    /// WORLD ID, WHEN THERE IS ONE.
    ///
    /// One line of type under the kind line, in the quiet tier where this card
    /// already keeps facts about the address rather than about you. It is not
    /// a stamp: the stamp slot above the face holds a state of YOURS ("Not
    /// kept", "Watched"), and this is somebody else's fact.
    ///
    /// Two of the four statuses draw nothing. `.absent` is deliberate and is
    /// the whole honesty of the feature — see `WorldID`'s header. A LAPSED
    /// mark is drawn, because "was verified, and it ran out" is a different
    /// fact from "never was", and the date is what says so.
    @ViewBuilder
    private var worldIDLine: some View {
        switch worldStatus {
        case .verified(let until):
            Text("Verified human · World ID until \(until.formatted(.dateTime.month(.wide).year()))")
                .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
        case .lapsed(let at):
            Text("World ID verification lapsed \(at.formatted(.dateTime.month(.wide).year()))")
                .dsText(.subhead15).foregroundStyle(DS.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
        case .absent, .unknown:
            EmptyView()
        }
    }

    /// What it is, and where it came from — the naming DATE has moved to the
    /// details list. It was the weakest of the three facts and it
    /// sat last, which reads as the punchline of the line introducing the
    /// person. An address reached through a door rather than through the book
    /// still says so here, because that one changes what the screen can claim.
    private var kindLine: String {
        // THE MISSING FACT, RESTORED AS A FACT. The watch bar
        // left this card with the star, and with it the only place the sheet
        // said whether this is one of your own five — opened from the spine or
        // a transfer, a wallet you watch read as any stranger. A reading
        // surface may STATE; it may not fetch — so this is one clause on the
        // kind line and there is deliberately no control anywhere near it
        // (the negative guard stands: `outcome(ofAdding:)` lives in the
        // roster and nowhere else). It REPLACES the kind word rather than
        // joining it: "Wallet · One of your wallets" says wallet twice.
        // The WATCHED and NOT-KEPT clauses moved to the paper's stamp
        // — they are states, the stamp is where a state goes, and
        // saying them here as well is read-it-twice.
        var parts: [String] = []
        // A contact or a social profile says nothing about kind — its
        // provenance ("Contacts", "Bluesky · @uma") already names what it is,
        // and "Wallet" would be a fabrication on both.
        if !current.kind.isMonogram {
            // A World App account says so. The evidence is its World
            // App username, forward-verified — the module a World App wallet
            // carries is Safe's standard 4337 module and proves nothing on its
            // own. A contract or a key never becomes one.
            let isWorldApp = primaryNames.contains { $0.label == NameResolve.worldAppLabel }
                && current.kind != .contract && current.kind != .key
            parts.append(isWorldApp ? String(localized: "World App account")
                         : current.kind.label
                         ?? BitcoinAddress.scriptKind(current.address)
                         ?? BitcoinHD.kindWord(current.address)
                         ?? String(localized: "Wallet"))
        }
        // A person whose accounts are listed as BLOCKS below says nothing
        // here: `provenance` is the first source's name, and the block right
        // under it is labelled with that same word (read-it-twice,
        // seen on a device as "Uma / Bluesky / Bluesky · uma").
        if let provenance = current.provenance, (current.accounts ?? []).isEmpty {
            parts.append(provenance)
        }
        return parts.joined(separator: " · ")
    }

    /// A fact about the ROSTER, read to be stated and never to be changed —
    /// matched through the resolution cache like every other watch test
    /// (2026-07-25: a book entry holds the RESOLVED address while a watch may
    /// hold the spelling it was added under).
    private var isWatched: Bool {
        let store = WalletStore.shared
        return store.addresses.contains {
            store.scopeMatches(current.address, scope: $0.address)
        }
    }

    // MARK: - Trouble

    /// The address(es) already in this book that PRINT the same as this one
    /// (2026-08-01), as a FIELD rather than a card, with the
    /// comparison MADE rather than asked for (2026-08-22).
    ///
    /// It stands on the page with no ground of its own (user: "remove
    /// that red background"): the words are red, like the thing sheet's
    /// transfer warning, and that is what sets it apart from the rows around it.
    /// Both addresses print in full and un-truncated, which is the only form
    /// of this warning anyone can act on.
    ///
    /// **It used to end on "compare every character before you copy",
    /// which is the app handing back the one job it is better at.** Forty-two
    /// characters is past what anybody checks honestly, and the check people
    /// actually perform — glance at the ends — is precisely the one a
    /// poisoning address is BUILT to survive. So `AddressDiff` finds where the
    /// two part, the shared head and the shared tail dim because they are the
    /// parts that cannot help, and the first character that differs wears a
    /// marker. For the poisoning shape that is character 3, so telling them
    /// apart costs one glance instead of forty-two.
    ///
    /// It says what the app knows and stops. It does NOT accuse either side of
    /// being the impostor: the book cannot know which one you meant, and a
    /// wrong accusation on a security notice is worse than none. The marker is
    /// therefore the same on both addresses — it points at a POSITION, never at
    /// a culprit.
    @ViewBuilder
    private var lookalikeBand: some View {
        let twins = book.lookalikes(of: current.address)
        if !twins.isEmpty {
            let fold = foldsCase(twins.map(\.address))
            let mine = AddressDiff.combined(current.address, against: twins.map(\.address),
                                            foldCase: fold)
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                HStack(spacing: DS.Space.s2) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .dsGlyph(.subhead)
                        .foregroundStyle(DS.destructive)
                    Text("Another address looks just like this one")
                        .dsText(.heading20)
                        .foregroundStyle(DS.destructiveInk)
                }
                Text(partingLine(mine, twins: twins.count))
                    .dsText(.subhead15).foregroundStyle(DS.destructiveInk)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    diffRow(String(localized: "This one"), current.address, mine)
                    ForEach(twins) { twin in
                        diffRow(twin.name, twin.address,
                                AddressDiff.compare(twin.address, with: current.address,
                                                    foldCase: fold))
                    }
                }
                .padding(.top, DS.Space.s1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DSRoomChassis.leadInset)
            .padding(.vertical, DS.Space.s3)
        }
    }

    /// One labelled address, drawn as its diff runs.
    ///
    /// The runs are `AddressDiff`'s, never this view's — the comparison is
    /// harness-proven and a second spelling of it here is a second answer.
    /// Concatenated into ONE `Text` so the characters flow and wrap as a single
    /// string: an `HStack` of runs would let the line break between them and
    /// put a space where the address has none, which on this screen is a
    /// different address.
    private func diffRow(_ label: String, _ address: String,
                         _ comparison: AddressDiff.Comparison) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .dsText(.label15).foregroundStyle(DS.textTertiary)
            AddressDiff.segments(of: address, comparison: comparison)
                .reduce(Text(verbatim: "")) { acc, segment in
                    acc + inked(segment)
                }
                .dsText(.mono20)
                .fixedSize(horizontal: false, vertical: true)
                // The whole address, read out as one string. Splitting it into
                // runs for VoiceOver would read the marker as a pause in the
                // middle of an address.
                .accessibilityLabel(Text(address))
        }
    }

    /// A run's ink. Shared characters recede, the parting character is the
    /// only thing carrying colour, and everything after it is ordinary text.
    ///
    /// The marker is `DS.destructive` because the band is, and because the
    /// alternative — the address's own hue — would give the two look-alikes
    /// two different markers and imply the colours mean something about which
    /// is which.
    private func inked(_ segment: AddressDiff.Segment) -> Text {
        switch segment.run {
        case .shared:
            return Text(verbatim: segment.text).foregroundStyle(DS.textTertiary)
        case .pivot:
            return Text(verbatim: segment.text)
                .foregroundStyle(DS.destructiveInk)
                // The one character that parts them: a fact, so it takes the
                // medium weight as well as the ink.
                .fontWeight(.medium)
        case .differing:
            return Text(verbatim: segment.text).foregroundStyle(DS.textPrimary)
        }
    }

    /// The sentence over the two addresses — the fact, then where to look.
    ///
    /// Nil-safe on the pivot rather than force-unwrapped: two entries the book
    /// calls look-alikes cannot be character-identical, and the screen this
    /// runs on is the one where a crash is least acceptable, so the impossible
    /// case gets the old sentence rather than a trap.
    /// Several twins get the general sentence, not a number. `combined` takes
    /// the EARLIEST parting across them while each twin row is marked from its
    /// own pairwise comparison, so naming one character would point at a
    /// position some of the visible markers do not occupy — the sentence and
    /// the ink disagreeing on the one screen whose entire job is telling you
    /// exactly where to look.
    private func partingLine(_ comparison: AddressDiff.Comparison,
                             twins: Int) -> String {
        guard twins == 1, let position = comparison.pivotPosition else {
            return String(localized: "Same short form, different address. First difference marked.")
        }
        return String(localized: "Same short form. They differ from character \(position).")
    }

    /// Whether a case difference between these addresses is a difference at
    /// all.
    ///
    /// EIP-55 encodes a checksum in the CASE of a hex address's letters, so one
    /// address legitimately prints `0xAbC…` here and `0xabc…` there — comparing
    /// those raw marks character 3 on two spellings of the SAME money. Base58
    /// (Solana, Bitcoin) is the reverse: case is the value, and folding it
    /// hides a real difference.
    ///
    /// EVERY side must be hex, not just this one: one base58 twin in the set
    /// and the fold would erase the case differences it carries. The test is
    /// `ENS.isHexAddress`, the app's own, so this can never drift from what
    /// `AddressSafety` means by a hex address.
    private func foldsCase(_ others: [String]) -> Bool {
        ENS.isHexAddress(current.address) && others.allSatisfy(ENS.isHexAddress)
    }

    // MARK: - The spine

    /// ONE DATED RUN, IN ONE BUBBLE: see `AddressSpine`.
    ///
    /// Every dated fact about this address, newest first: what it can move
    /// right now, each transfer, the door to the whole history, and where the
    /// relationship starts. A transfer is a list's own row (`DSFeedRow`: the
    /// face, what happened, its day, the amount), so a move reads here as it
    /// does in Transactions; the facts around the transfers are quiet lines
    /// in the same bubble. The dots and the rail they hung on are gone: the
    /// bubble already says these rows are one run.
    ///
    /// **No `Thing` reaches this view tree.** `spineEvents` reduces every row
    /// to value types at the boundary, so a row deleted under the card leaves
    /// nothing here to invalidate.
    @ViewBuilder
    private func spine(_ things: [Thing]) -> some View {
        let events = spineEvents(things)
        if !events.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                // The section's name at the left edge, its rows in one bubble
                // under it, as a page's sections stand.
                Text("Activity")
                    .dsText(.heading24)
                    .foregroundStyle(DS.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                        spineEvent(event, index: index)
                    }
                }
                .dsListCard()
            }
            .padding(.horizontal, DSRoomChassis.leadInset)
            .padding(.top, DSRoomChassis.sectionGap)
        }
        // A young card says what will arrive: just named, nothing landed, it
        // was a head over an empty sheet. One quiet sentence states what
        // fills the space, never a count of nothing. Never for a person with
        // no address: a profile will never have a transfer, so promising one
        // is a claim about a thing that cannot happen.
        if things.isEmpty, !current.kind.isMonogram {
            DSFootnote(prose: unnamed
                 ? String(localized: "Transfers with this address land here as they arrive.")
                 : String(localized: "Transfers with \(current.name) land here as they arrive."))
                // The one place a young card visibly learns its name. A
                // cross-fade, not the title's typewriter: this sentence adopts
                // a word you supplied, and typing your own name back at you is
                // the app performing your act (`AddressArrivingName`'s rule).
                .contentTransition(.opacity)
                .animation(DS.Motion.standard, value: current.name)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DSRoomChassis.leadInset)
                .padding(.top, DS.Space.s4)
        }
    }

    /// One event in the bubble: a transfer as a row, anything else as a line.
    private func spineEvent(_ event: AddressSpine.Event, index: Int) -> some View {
        spineContent(event)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, rowAir(event))
            // A beat at a time down the run, so a long history arrives in
            // order and not all at once.
            .settleIn(delay: 0.05 + Double(index) * 0.04)
    }

    /// A transfer keeps the air every list row has; a line of words takes
    /// the air a fact's line takes.
    private func rowAir(_ event: AddressSpine.Event) -> CGFloat {
        if case .transfer = event { return FeedScreen.rowAir }
        return DS.Space.s2
    }

    @ViewBuilder
    private func spineContent(_ event: AddressSpine.Event) -> some View {
        switch event {
        case .standing(let standing):  standingContent(standing)
        case .transfer(let transfer):  transferContent(transfer)
        case .fold(let line, let total): foldContent(line: line, total: total)
        case .root(let eyebrow, let sentence): rootContent(eyebrow: eyebrow,
                                                           sentence: sentence)
        }
    }

    /// WHAT THIS ADDRESS CAN MOVE RIGHT NOW, leading the run.
    ///
    /// Four states and three of them are absences that must not be confused:
    /// the read hasn't answered (`nil`: no event at all, since an exposure
    /// that was not read cannot be claimed), it answered with no live grants
    /// (no event: an address that can move nothing is the common case, and a
    /// "nothing to worry about" line on every contact is chrome), it answered
    /// with grants nobody could price (the caption, no figure), and it
    /// answered with a real figure.
    ///
    /// Every number is the approvals card's and none is recomputed here, so
    /// the two can never state the same grant two ways.
    private func standingContent(_ standing: AddressSpine.Standing) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Standing · now")
                .dsText(.label15).foregroundStyle(DS.attentionInk)
            if let figure = standing.figure {
                Text(figure)
                    .dsText(.heading24).foregroundStyle(DS.textPrimary)
                    .monospacedDigit()
                    .padding(.top, DS.Space.s1)
            }
            Text(standing.caption)
                .dsText(.body20).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, DS.Space.s1)
        }
        .accessibilityElement(children: .combine)
    }

    /// One transfer, as a list draws one: this address's face, what happened
    /// over its day, the stamped amount trailing. The amount is UNSIGNED: the
    /// verb beside it says `Sent`, so a minus states direction twice. It wears
    /// no state colour, because green on an inbound transfer congratulates
    /// you for being paid back and congratulates you identically for being
    /// dusted.
    private func transferContent(_ transfer: AddressSpine.Transfer) -> some View {
        DSFeedRow(name: transfer.lead,
                  // The rename cascade (see `rename(to:)`): each row picks up
                  // the new name a beat after the one above it.
                  ripple: transfer.cascadeStep,
                  line: Text(verbatim: AddressSpine.meta(transfer.date, walletName: transfer.walletName))) {
            AddressMark(entry: current, size: DS.Mark.row)
                .accessibilityHidden(true)
        } trailing: {
            if let amount = transfer.amount {
                Text(verbatim: amount)
                    .dsText(.price20).foregroundStyle(DS.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .animation(DS.Motion.standard.delay(Double(transfer.cascadeStep) * 0.06),
                   value: renameCascade)
        .accessibilityElement(children: .combine)
    }

    /// What the preview hid, and the door to all of it.
    private func foldContent(line: String, total: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
            Text(line)
                .dsText(.subhead15).foregroundStyle(DS.textSecondary)
            Spacer(minLength: DS.Space.s2)
            NavigationLink {
                AddressHistoryScreen(entry: current)
            } label: {
                Text("See all \(total)")
                    .dsText(.subhead15)
                    .foregroundStyle(DS.textSecondary)
                    .contentShape(Rectangle())
                    .dsTapTarget()
            }
            .buttonStyle(RowPress())
            .dsHover()
        }
    }

    /// The oldest thing the app honestly knows: where the relationship
    /// starts, said quietly under the rows it began.
    private func rootContent(eyebrow: String, sentence: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.hair) {
            Text(eyebrow)
                .dsText(.label15).foregroundStyle(DS.textSecondary)
            Text(sentence)
                .dsText(.body20).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Building the spine

    /// Every event, off the ONE fetch the body already made.
    ///
    /// `.isLive` at this boundary and nowhere below it: the reduction hands
    /// back value types, so no `Thing` survives into the view tree and there is
    /// nothing downstream for a delete to invalidate.
    private func spineEvents(_ things: [Thing]) -> [AddressSpine.Event] {
        let live = things.filter(\.isLive)
        let names = walletNames()
        let subject = AddressBook.key(for: current.address)
        let hidden = BalancePrivacy.shared.withheld
        let transfers = live.enumerated().map { index, thing -> AddressSpine.Transfer in
            // Between two wallets you watch the title says who to who; on one of
            // their own pages it is sent there or received from there.
            let moved = MovedStage(thing)
            let parts = AddressHistoryRow.parts(direction: moved.map { AddressBook.key(for: $0.toAddress) == subject ? "sent" : "received" }
                                                    ?? thing.transferDirection,
                                                amount: moved?.amount ?? thing.transferAmount,
                                                fallbackTitle: WalletValue.title(thing),
                                                hidden: hidden,
                                                mask: BalancePrivacy.mask)
            return AddressSpine.Transfer(id: thing.id.uuidString,
                                         date: thing.capturedAt,
                                         lead: parts.lead,
                                         amount: parts.amount,
                                         walletName: sideOfMine(thing, subject: subject,
                                                                names: names),
                                         cascadeStep: index)
        }
        return AddressSpine.events(standing: standing(),
                                   transfers: transfers,
                                   total: transfers.count,
                                   root: root(transfers))
    }

    /// Your watched wallets by identity key — built ONCE per pass rather than
    /// searched per row, since a hundred-row history would otherwise walk the
    /// watch list a hundred times to answer the same five questions.
    ///
    /// **Empty below two watched wallets**, which is `AddressConnections`' own
    /// floor and the comparison's: with one wallet every counterparty reaches it by
    /// definition, so naming it on every line states a fact that is true of
    /// every address in the book and says nothing about this one.
    private func walletNames() -> [String: String] {
        let watched = WalletStore.shared.addresses
        guard watched.count > 1 else { return [:] }
        var map: [String: String] = [:]
        for wallet in watched {
            map[AddressBook.key(for: wallet.address)] =
                wallet.label.isEmpty ? wallet.short : wallet.label
        }
        return map
    }

    /// Which of YOUR wallets was on the other side of this row.
    ///
    /// Only `Wallet` rows count: Peer and Privacy Pools stamp `walletAddress`
    /// with the SUBJECT's own address (see `AddressActivity.key`), so counting
    /// those would caption a fill with the name of the address you are looking
    /// at. A self-transfer is dropped for the reason `walletLegs` always
    /// dropped it — a wallet that transferred to itself is not somebody it
    /// dealt with.
    private func sideOfMine(_ thing: Thing, subject: String,
                            names: [String: String]) -> String? {
        guard !names.isEmpty, thing.source == "Wallet",
              let owner = thing.walletAddress, !owner.isEmpty else { return nil }
        let key = AddressBook.key(for: owner)
        guard key != subject else { return nil }
        return names[key]
    }

    /// The standing permission, or nothing.
    ///
    /// The figure is `WalletValue.exactMoney` — the hide-balances-gated formatter — and
    /// it is applied HERE rather than inside `AddressSpine` precisely so
    /// `hide-balances-audit.py` can see the gate at the call site.
    private func standing() -> AddressSpine.Standing? {
        guard let exposure, !exposure.isEmpty else { return nil }
        let grants = exposure.all.map {
            (stateLine: $0.stateLine, granted: $0.grantedAt, priced: $0.usd != nil)
        }
        return AddressSpine.Standing(
            figure: exposure.priced.isEmpty ? nil : WalletValue.exactMoney(exposure.total),
            caption: AddressSpine.standingCaption(grants))
    }

    /// Where the relationship starts.
    ///
    /// A named entry roots on the day you named it; an entry still standing
    /// under a placeholder the app minted roots on the day it turned up. An
    /// address reached through a door and never added (the connections card's
    /// nodes became doors) has no `addedAt` worth printing —
    /// it would say "named today" about an address nobody named — so it roots
    /// on its history or on nothing at all.
    private func root(_ transfers: [AddressSpine.Transfer]) -> AddressSpine.Root {
        if isInBook, !unnamed { return .named(at: current.addedAt,
                                              provenance: current.provenance) }
        if let oldest = transfers.last {
            return .appeared(at: oldest.date, walletName: oldest.walletName)
        }
        if isInBook { return .unnamed(at: current.addedAt) }
        return .none
    }

    /// The person's free-text note on this address (2026-08-27, the
    /// address-book unification) — the one field on this card that isn't a
    /// fact the chain or the corpus supplied.
    ///
    /// Saved on BLUR, not per keystroke: `AddressBook` encodes and pushes the
    /// whole book to iCloud on every write (`entries`' own `didSet`), so a
    /// note that saved every character typed would be forty pushes for one
    /// sentence. Only for an entry actually IN the book — `setNote` is a
    /// no-op for one that isn't, and a door reached ephemerally (the
    /// connections card's nodes) has nowhere to keep a note until it's named.
    /// **A FIRST-CLASS SECTION, NOT A FIELD** (user: *"we want the
    /// notes field to be first class citizen too, not like some random empty
    /// box"*).
    ///
    /// It was a caption over a filled well — which is the anatomy of a FORM
    /// CONTROL, and reads as one whether it holds anything or not: an empty
    /// well is a box asking to be filled, sitting on a page that is otherwise
    /// content. So it takes the same rounded section header the history below
    /// it takes, the text sits at READING size directly on the page with no
    /// ground of its own, and the empty state keeps the header and offers one
    /// tinted line rather than an empty rectangle.
    ///
    /// The field is still a `TextField` — tapping the text is what edits it,
    /// which is what a note in a contacts app does — but it wears no box, so
    /// what you see is the note rather than the container.
    ///
    /// Saved on BLUR, not per keystroke: `AddressBook` encodes and pushes the
    /// whole book to iCloud on every write (`entries`' own `didSet`), so a
    /// note that saved every character typed would be forty pushes for one
    /// sentence. Only for an entry actually IN the book — `setNote` is a
    /// no-op for one that isn't, and a door reached ephemerally (the
    /// connections card's nodes) has nowhere to keep a note until it's named.
    @ViewBuilder
    private var noteBlock: some View {
        if isInBook {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Notes")
                        .dsText(.heading24)
                        .foregroundStyle(DS.textPrimary)
                    Spacer(minLength: DS.Space.s2)
                    // The header's own verb — present only once there is
                    // something to edit, since an empty note's own line
                    // already says what tapping it does.
                    if !(current.note ?? "").isEmpty, !noteFocused {
                        Button {
                            DSHaptic.tap()
                            noteFocused = true
                        } label: {
                            Text("Edit")
                                .dsText(.subhead15)
                                .foregroundStyle(DS.pickInk)
                                .frame(minWidth: DS.Hit.min, minHeight: DS.Hit.min, alignment: .trailing).contentShape(Rectangle())
                        }
                        .buttonStyle(RowPress())
                        .dsHover()
                    }
                }
                TextField("Add a note…", text: $noteDraft, axis: .vertical)
                    .dsText(.reading20)
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(1...8)
                    .focused($noteFocused)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DSRoomChassis.leadInset)
            .padding(.top, DSRoomChassis.sectionGap)
            .onAppear { noteDraft = current.note ?? "" }
            .onChange(of: current.note) { _, new in
                // A remote sync can land a note underneath an open draft —
                // only take it while the field isn't focused, so an iCloud
                // pull can never overwrite what's mid-type here.
                if !noteFocused { noteDraft = new ?? "" }
            }
            .onChange(of: noteFocused) { was, focused in
                if was, !focused { book.setNote(noteDraft, for: entry.address) }
            }
        }
    }

    // MARK: - The door out

    /// The door out, per family (2026-08-01). It used to be Etherscan or
    /// nothing — the refusal was right (a Solana address on Etherscan is a
    /// dead link) but the conclusion wasn't: the fix for a wrong explorer is
    /// the right explorer. Each family gets the one that can actually serve it,
    /// and an address belonging to none still gets no door.
    ///
    /// Bitcoin is checked BEFORE Solana: a legacy/P2SH Bitcoin address is
    /// base58-shaped too and occupies the same band `SNS.isAddress` accepts —
    /// the same ordering trap the manager's own `watch()` pays for.
    private var explorerLink: (label: String, url: URL)? {
        let address = current.address
        // Ethereum routes through the chain table `WalletIngest` already
        // owns, so the host lives in exactly one place (`WalletSafety` reads
        // it the same way) rather than being spelled again here.
        if ENS.isHexAddress(address),
           let string = WalletIngest.explorerAddressURL(forNetwork: "eth-mainnet",
                                                        address: address),
           let url = URL(string: string) {
            return (String(localized: "View on Etherscan"), url)
        }
        if BitcoinAddress.isAddress(address),
           let url = URL(string: "https://mempool.space/address/\(address)") {
            return (String(localized: "View on mempool.space"), url)
        }
        // Solana is spelled out rather than routed through the chain table:
        // Solscan's address pages are `/account/`, so the table's `/tx/` →
        // `/address/` rewrite would build a dead link.
        if SNS.isAddress(address),
           let url = URL(string: "https://solscan.io/account/\(address)") {
            return (String(localized: "View on Solscan"), url)
        }
        return nil
    }

    // MARK: - The verb

    // `watchPillShown` retired here 2026-08-24 with the watch verb
    // itself. It answered "does this address have a watch decision at all",
    // which is a question this card no longer asks: watching is membership of
    // the roster on `WalletScreen`, not a property of a person, and a card in
    // the book is a reading surface — the one thing it must not do is change
    // what the app fetches.

    /// Whether the pinned bar is drawn at all.
    ///
    /// Naming is available for EVERY kind, including machinery: a contract you
    /// deal with is worth calling "Uniswap router", and `rename` rewrites its
    /// landed titles exactly the same way. So the bar is now exactly the naming
    /// verb, and it is drawn precisely when there is a name missing.
    private var bottomBarShown: Bool {
        if editingName { return false }
        return unnamed
    }

    /// THE VERB THIS SCREEN NEVER HAD, PINNED, and
    /// ANSWERING THE SCREEN'S OWN STATE.
    ///
    /// The address card is where you decide what an address is to you — it
    /// carries the name, the groups, the live approvals, the whole history —
    /// and it finally got the one decision that changes anything. It
    /// then put that decision mid-scroll, so by the time the history had
    /// finished making the case for watching, the verb was off screen. A
    /// pinned bar keeps it at thumb height for the whole argument.
    ///
    /// **The bar got a second verb, because the most common card in the
    /// book is one where watching is not the thing to do.** An address that
    /// turned up in a transfer yesterday, has no name and has nothing to
    /// report is the overwhelmingly common case; the watch list is capped at
    /// five, so four out of five of these will never take that verb, while
    /// naming is free, immediate, and rewrites every row you have with them.
    /// So an unnamed address's bar names it and watching moves to the overflow
    /// menu — one verb in one place, never the same setting in two.
    ///
    /// It is not drawn AT ALL while the name field is open: the field IS the
    /// verb then, and a bar under the keyboard repeating it is the dead
    /// control the honesty rule bans wearing a full-width tint.
    ///
    /// Three watch states and no dead control. Watching offers to stop;
    /// not-watching offers to start; at the cap it says so plainly and stays
    /// inert rather than raising an alert that repeats a fact it could have
    /// printed. A CONTRACT gets no watch bar: `WalletStore` can technically
    /// watch one, but a contract has no holdings and no feed of its own, so
    /// offering it would be an invitation to spend one of five slots on
    /// nothing.
    ///
    /// It wears the APP TINT, like every other call to action in the app.
    /// It used to wear the address's own hue on the reasoning that at this
    /// size a tinted button IS the person; the ruling that removed the pour
    /// took that with it (2026-08-22). A per-address colour on a control says
    /// nothing a person can act on, and at full width it read as a brand.
    @ViewBuilder
    private var bottomBar: some View {
        if bottomBarShown {
            DSSlabButton(title: "Name this address") {
                // Who is this: someone you have, else the name in place.
                // The pencil still names directly.
                if canRename, AddToContact.asks(for: entry.address) { askingWho = true } else { beginRename() }
            }
            .padding(.horizontal, DS.Space.s4)
            .padding(.top, DS.Space.s3)
            .padding(.bottom, DS.Space.s2)
            // INK, not glass (2026-08-22, user ruling). `.ultraThinMaterial`
            // over a dark sheet renders as a lighter grey slab, so the bar
            // announced itself with a hard edge against the black above it —
            // The no-lines law broken by a material rather than by a stroke.
            // The page's own ink separates it from nothing, which is the
            // point: the bar is part of the sheet, not a layer over it.
            .background(DS.themedPage)
        }
    }

    // `watchBarButton` retired here 2026-08-24. An earlier ruling pinned the
    // watch verb at thumb height so the history could make its case for it, and
    // A later one gave the bar a second verb because most cards are ones where naming
    // is the thing to do. Both readings survive; the verb does not. Watching is
    // the roster's membership now, so this card's bar is the naming verb alone,
    // drawn by `DSSlabButton` — `barButton`, the capsule it replaced,
    // had one caller.

    // `isWatching` / `watchMenuItem` / `toggleWatch` retired here 2026-08-24.
    // The whole watch decision left this card with the star: a book
    // entry is somebody you have dealt with, and what the app READS is the
    // five-slot roster on `WalletScreen`. Nothing on a reading surface changes
    // what gets fetched any more, which is the property that finally separated
    // these two screens rather than relocating the crossing.

    /// Naming, and the history catching up (2026-08-01).
    ///
    /// **The moment this card was missing.** A name isn't a label on one row —
    /// it rewrites every transaction you've ever had with this address, all at
    /// once, and that is the entire argument for naming anything. The card
    /// already had those transactions on screen and changed them silently, so
    /// the one thing worth seeing happened invisibly.
    ///
    /// `renameCascade` is bumped after the rewrite lands; the history rows
    /// stagger their cross-fade off it (see `historyRow`), so the change reads
    /// as sweeping down the list rather than as a redraw. Nothing is claimed
    /// if nothing changed: a rename that rewrote no titles simply doesn't
    /// cascade — which now includes every row the card split, since a
    /// split row has no counterparty clause left to rewrite.
    private func rename(to name: String) {
        // A WATCHED WALLET IS RENAMED THROUGH THE ROSTER (2026-08-29).
        //
        // `WalletStore.rename` writes BOTH — the roster label and, through its
        // own cascade, the book — while `book.setName` writes only the book.
        // Before the two lists became one, that gap was covered by the pinned block's own rename
        // alert, which called the roster door; deleting the block made this
        // card the only place a watched wallet is named, and going through the
        // book alone would leave `WatchedAddress.label` stale forever.
        //
        // It is not cosmetic: that label is what the face rail's caption, the
        // feed's wallet tags and a self-transfer's title all read, so the app
        // would show the new name in the book and the old one everywhere money
        // is described.
        let store = WalletStore.shared
        if let watch = store.addresses.first(where: {
            store.scopeMatches(entry.address, scope: $0.address)
        }) {
            store.rename(watch.id, to: name)
        } else {
            book.setName(name, for: entry.address)
        }
        let changed = CounterpartyRetitle.applyCurrentName(for: entry.address,
                                                           in: modelContext)
        DSHaptic.success()
        guard changed > 0 else { return }
        withAnimation(DS.Motion.standard) { renameCascade += 1 }
    }
}

/// The whole of an address's history — the "See all" drill-down from the
/// card's own six-row preview (`AddressCard.historySection`). Same fetch, no
/// cap; a push, not a sheet, since it's a closer look at data the card
/// already showed a slice of, not a new top-level surface.
struct AddressHistoryScreen: View {
    let entry: AddressBook.Entry
    @Environment(\.modelContext) private var modelContext

    private var history: [Thing] {
        AddressActivity.history(for: entry.address, in: modelContext)
    }

    /// The history in month buckets, newest first — headers the CARD
    /// deliberately does not draw (2026-08-22).
    ///
    /// The card's six rows each carry their own date in the trailing slot, so
    /// a header there would say it twice; at two hundred rows a header is the
    /// only thing that makes the list scannable, so this is not an
    /// inconsistency between the two surfaces but the same rule answered at
    /// two different lengths.
    ///
    /// `.live` at the boundary, per corollary 4 — this hands arrays onward.
    private var months: [(key: Date, rows: [Thing])] {
        var order: [Date] = []
        var buckets: [Date: [Thing]] = [:]
        let calendar = Calendar.current
        for thing in history where thing.isLive {
            let month = calendar.date(from: calendar.dateComponents([.year, .month],
                                                                    from: thing.capturedAt))
                ?? thing.capturedAt
            if buckets[month] == nil { order.append(month) }
            buckets[month, default: []].append(thing)
        }
        return order.map { ($0, buckets[$0] ?? []) }
    }

    var body: some View {
        List {
            ForEach(months, id: \.key) { month in
                Section {
                    // UNPINNED (2026-08-29) — a ROW, not a `header:`. `.plain` pins
                    // section headers and `.scrollContentBackground(.hidden)` takes
                    // away the material the system would lend the pinned one, so the
                    // month floated on top of the transfers scrolling under it. Same
                    // fix, same reasoning as the feed's day headers. The Section's own
                    // `listRowInsets` below already governs this row, so the column is
                    // unchanged.
                    Text(month.key.formatted(.dateTime.month(.wide).year()))
                        .dsText(.label15).foregroundStyle(DS.textSecondary)
                        .textCase(nil)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    // `.keyed` per the CLAUDE.md rule against keying a ForEach
                    // on a derived array of raw `Thing` refs — see
                    // `ThingRowKeying.swift`.
                    ForEach(month.rows.keyed) { row in
                        // Corollary 3 (build 176) — see `ThingRowKeying`.
                        if let thing = row.live {
                            // The action, not the kind — this
                            // list is every kind `.transaction` too.
                            let act = WalletActionMark.action(
                                direction: thing.transferDirection,
                                sourceRef: thing.sourceRef)
                            HStack(spacing: DS.Space.s3) {
                                KindGlyph(kind: thing.kind, size: 26,
                                          tint: Color(hex: act.hex),
                                          symbol: act.symbol)
                                // The FULL title here, counterparty clause and
                                // all — unlike the card, this screen is not
                                // itself the counterparty, and it is where
                                // the rename cascade keeps a stage.
                                if let moved = MovedStage(thing) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("Moved \(moved.shown)").dsText(.subhead15)
                                            .foregroundStyle(DS.textPrimary).lineLimit(1)
                                        Text(verbatim: moved.pair).dsText(.label15)
                                            .foregroundStyle(DS.textSecondary).lineLimit(1)
                                    }
                                } else {
                                    Text(WalletValue.title(thing)).dsText(.subhead15)
                                        .foregroundStyle(DS.textPrimary).lineLimit(2)
                                }
                                Spacer(minLength: DS.Space.s2)
                                Text(thing.capturedAt.formatted(.dateTime.month(.abbreviated).day()))
                                    .dsText(.label15).foregroundStyle(DS.textTertiary)
                            }
                        }
                    }
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
                .listRowInsets(EdgeInsets(top: 0, leading: DS.Space.s4,
                                          bottom: 0, trailing: DS.Space.s4))
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .dsPageBackground()
        .navigationTitle(entry.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

