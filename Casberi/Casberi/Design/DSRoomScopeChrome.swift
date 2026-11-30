import SwiftUI

/// THE WALLET FAMILY'S CHROME — the box, the tiles, the account menu, in that
/// order on every page (prd §1039, 2026-10-01, user approving the merge
/// mockup; it amends §750's "head, Actions, Readings").
///
/// **Every other room's anatomy: box · tiles · "whose" menu · list.** §750
/// gave Wallet, Frames and Logos a Home of their own — the head, then an
/// Actions block of verb rows, then an Overview of `DSScopeRows` that said the
/// tiles a second time as rows, and NO list. The merge deletes both blocks:
///
///   1. **the box** — the room's crown on Home (the figure, the chart, its
///      range chips), the section's figure everywhere else, one fixed box
///      (prd §765, §936);
///   2. **the tiles** — the four scopes, Home first then A–Z
///      (`DSScopeTiles.alphabetical`; the Wallet keeps its own order, prd
///      §1686), and no verb (prd §1107, §1108);
///   3. **the account pick** (prd §936), published as `ShellChrome.accountRail`
///      and drawn in the rooms tray's folder since prd §1133 deleted the pill;
///   4. **the list** — the room's own, drawn by the room under this chrome:
///      on Home, what moved (the deleted Activity tile's list).
///
/// **No verb is a tile (prd §1107, §1108).** A room's verb is the first row of
/// the Accounts menu (`accountAction`) or a row in its own list.
///
/// **NOTHING STANDS ON A PLATE (prd §757, §758).** The box is the head
/// template's well; the tiles are the grid's own flat fills.
///
/// The account rail is NOT drawn here: the room publishes its accounts to
/// `ShellChrome.accountRail`, and the shell draws them where the iPad and Mac
/// rail stands (§750, §936).
struct DSRoomScopeChrome<Scope: DSTileScope, Crown: View, Figure: View>: View {
    @Environment(ShellChrome.self) private var chrome

    /// The room this chrome stands in — the key the published rail carries.
    let source: String
    /// A section's page risen as a sheet (prd §1220): its box only, no tiles,
    /// and the account rail left to the page underneath.
    var pinned: Bool = false
    let sections: [Scope]
    let active: Scope
    let home: Scope
    var attention: Set<Scope> = []
    /// Scopes with nothing for the account picked, drawn in place and not
    /// taking a tap (`DSScopeTiles.inert`, prd §1078).
    var inert: Set<Scope> = []
    /// The tiles as doors, with no backing (`DSScopeTiles.bare`, prd §1252).
    var bare: Bool = false
    /// A row longer than four scrolls sideways, the next tile peeking
    /// (`DSScopeTiles.scrollsColumns`, prd §1328; the Wallet's five since
    /// §1468). Never a second row.
    var scrollsColumns: Bool = false
    /// Extra height for Home's box alone (prd §1807): the Wallet's Home
    /// leads with the map, the line and the switch, and has no tiles under
    /// it for a taller box to move.
    var homeExtra: CGFloat = 0
    /// The page showing draws no box (prd §1809): its title, then its rows.
    /// Only where nothing stands under the box for its absence to move.
    var boxless: Bool = false
    /// The box takes its figure's height, for a page whose figure is one
    /// line and has no tiles under it to move (prd §2028).
    var hugsLead: Bool = false
    let onPick: (Scope) -> Void

    let accounts: [DSAccountSlot]
    let scope: String?
    let onPickAccount: (String?) -> Void
    /// An act the Accounts pill's list leads with (prd §1107).
    var accountAction: DSRoomAction? = nil

    @ViewBuilder let crown: (DSAccountSlot) -> Crown
    /// The section's own drawing, off Home. Drawn HERE, in the box the crown
    /// takes on Home, never as a sibling `Section` above the chrome (prd §765).
    @ViewBuilder let figure: (Scope) -> Figure
    /// Where the box draws (prd §1403): the lead stands in the pane where
    /// there is one, the tiles and the menu in the list; the pane's instance
    /// publishes no rail.
    @Environment(\.dsRoomBoxPlace) private var boxPlace

    /// The slot the crown draws: the one in scope, else the "All" slot, else
    /// the only one.
    private var showing: DSAccountSlot? {
        accounts.first { $0.isShowing(scope) }
            ?? accounts.first { $0.id.isEmpty }
            ?? accounts.first
    }

    /// Whether this instance owns the published rail: never the pane's box.
    private var publishes: Bool { !pinned && boxPlace != .paneBox }

    var body: some View {
        content
            .onAppear { if publishes { publish() } }
            .onChange(of: accounts) { _, _ in if publishes { publish() } }
            .onChange(of: scope) { _, _ in if publishes { publish() } }
            .onDisappear {
                if publishes, chrome.accountRail?.source == source { chrome.accountRail = nil }
            }
    }

    private func publish() {
        let rail = ShellChrome.AccountRail(source: source, slots: accounts,
                                           scope: scope, onPick: onPickAccount,
                                           action: accountAction)
        if chrome.accountRail != rail { chrome.accountRail = rail }
    }

    /// **THE TILES LAND AT ONE HEIGHT ON EVERY PAGE, BY CONSTRUCTION (prd §765,
    /// user: "when you click the buttons home activity etc they don't maintain
    /// their position … the bar moves up or down").** §752b claimed it from
    /// "the head and every figure share the 300pt slot", which was true of the
    /// boxes and false of the tiles: Home drew its crown INSIDE this row
    /// (padding, then `contentGap`), while every section drew its figure as a
    /// separate `Section` ABOVE it with its own row insets — 0 in Frames and
    /// Hegotá, `s3` on top in Wallet, `s4` below in the Privacy devnet, `railGap`
    /// in Vibenet — plus whatever spacing the `List` gives a section. Five rooms,
    /// five offsets, and none of them Home's. So the lead is ONE box in ONE place
    /// for both arms: the crown on Home, the section's figure everywhere else,
    /// the same frame, padding and gap before the tiles.
    @ViewBuilder
    private var content: some View {
        // **AT EVERY OTHER ROOM'S Y (prd §1102, user: "ALL buttons move up to
        // the same position").** Measured: the wallet family's box stood 10pt
        // above every other room's and its tiles 14pt above, because a room's
        // cover row sits `s2` down and keeps `leadGap` under it
        // (`ledeListRow`), while this row started at 0 with `contentGap`.
        // The same two numbers here, so the tiles land at one y everywhere.
        VStack(alignment: .leading, spacing: DSRoomChassis.leadGap) {
            // THE BOX IS THE PANE'S where there is one (prd §1403).
            if boxPlace != .listWithoutBox, !boxless { lead }
            // **THE TILES, THEN THE MENU, ON EVERY PAGE (prd §1039).** Home
            // drew Actions and the Overview rows under these until the merge;
            // the room's own list follows the chrome now, as in every room.
            // A room with one scope draws no tiles (prd §1807): a lone tile
            // picks nothing.
            if !pinned, boxPlace != .paneBox, sections.count > 1 {
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    if boxPlace == .listWithoutBox {
                        // BESIDE A PANE THE SCOPES ARE PILLS UNDER THE TITLE
                        // (prd §1407): the phone's 52pt tiles spread across a
                        // 560pt column; Mail's shape is a row of 28pt chips,
                        // the pick in the pick's ink, the rest grey (§1385).
                        HStack(spacing: DS.Space.s2) {
                            ForEach(DSScopeTiles<Scope>.alphabetical(sections, verbs: [])) { section in
                                Button {
                                    DSHaptic.selection()
                                    onPick(section)
                                } label: {
                                    Chip(text: section.label, selected: section == active,
                                         ink: section == active ? DS.pickInk : DS.textSecondary)
                                        .opacity(inert.contains(section) ? 0.4 : 1)
                                }
                                .buttonStyle(PressSpring())
                                .disabled(inert.contains(section))
                                .accessibilityAddTraits(section == active ? [.isButton, .isSelected] : .isButton)
                            }
                            Spacer(minLength: 0)
                        }
                    } else {
                        DSScopeTiles(sections: sections, active: active, attention: attention,
                                     scrollsColumns: scrollsColumns, inert: inert, bare: bare,
                                     onPick: onPick)
                    }
                    accountLine
                }
                .padding(.horizontal, DSRoomChassis.inset)
                // **THE ROW AT THE FEED'S Y (prd §1349, user: "row of icons are
                // not on the same x axis as feeds, they need to be centered").**
                // Every other room's row stands `s3` under its box
                // (`dsRoomTilesListRow`, §1336); this one stood flush on
                // `leadGap`, so the wallet family's row sat higher.
                .padding(.top, DS.Space.s3)
            }
        }
        .padding(.top, DS.Space.s2)
    }

    /// The crown on Home, the section's figure off it — one fixed box either
    /// way. The `Color.clear` holds the box open when neither draws: a frame on
    /// a builder that produced nothing has no layout presence (Vibenet's
    /// measured 575 → 355pt jump), and the tiles would ride up by the slot.
    /// NO PLATE (prd §758) — the head is content, like the rows under it.
    ///
    /// **THE BOX IS THE CHASSIS', NEVER THE FIGURE'S (2026-09-15).** The drawing
    /// is an OVERLAY on a fixed box rather than a sibling in a `ZStack`: a
    /// `ZStack` takes its widest child's width, so a figure even a point wider
    /// than the well widened the well, and the tiles and account line under it
    /// with it. It happened twice in one day — the NFT grid ran the tiles to
    /// both screen edges, and the Snapshots ring moved them by a point. An
    /// overlay is proposed the box's size and can never report a size back.
    private var lead: some View {
        Group {
            if hugsLead {
                figure(active)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .roomFigureDissolve(active)
            } else {
                fixedLead
            }
        }
        // THE WELL (prd §766), the head template's own. The box is still
        // `leadHeight` — the slot and its `s2` — so no figure loses a point of
        // height; the drawing stands `s3` inside the well's edge, at the rows'
        // column, and gives up that width instead. The tiles below keep
        // `inset`, which is now the well's edge.
        .padding(.horizontal, DS.Space.s3)
        .padding(.vertical, DS.Space.s2)
        // NO WELL (prd §1381): the slot keeps its size and place, the
        // figure stands on the page.
        .padding(.horizontal, DSRoomChassis.inset)
    }

    private var fixedLead: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            // **THE BOX NEVER MOVES THE TILES (prd §936, reversed the same day;
            // user: "your buttons move positions they should not be doing
            // that").** A bar figure's box followed its content for one build
            // and the tiles under it jumped on every scope change. The box is
            // `visualSlot`, always.
            // Home may ask for more (prd §1807): with no tiles under it
            // there is nothing for a taller box to move.
            .frame(height: DSRoomChassis.visualSlot + (active == home ? homeExtra : 0))
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    if active == home {
                        if let showing { crown(showing) }
                    } else {
                        figure(active)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                // A tile pick ARRIVES (prd §1379): the slot dissolve lost its
                // last caller with Vibenet (§1038), so the Wallet's box
                // swapped in a cut. Opacity only: the box is fixed.
                .roomFigureDissolve(active)
            }
    }

    @ViewBuilder
    /// **THE PICKER MOVED TO THE TITLE ROW (prd §1066)**: the glass pill
    /// beside the room's title (§1129), drawn by `FeedScreen.roomPickPill` from the rail
    /// this chrome publishes. What stays under the tiles is the one thing the
    /// pill cannot say: a picked address, one tap from copying. A slot id is
    /// the address; "All" is "" and an app (`seat:`, prd §1048b) is not an
    /// address, so neither has one to copy.
    private var accountLine: some View {
        // Your own account's addresses (the Safe and Aztec) live in its
        // Account header (prd §1700f item 8); a followed wallet keeps its row.
        if let showing = accounts.first(where: { $0.isShowing(scope) }),
           !showing.id.isEmpty, !RoomAccounts.isSeat(showing.id), !YourAccountDemo.isYours(showing.id) {
            // Said as what it copies (user: "copy icon but user would never
            // know it is for a wallet address"): a bare glyph read as nothing.
            DSCopyRow(value: showing.id, label: "Copy address \(WalletStore.shortAddress(showing.id))")
        }
    }
}

/// One account in a room of the wallet family: what the rail captions it, what
/// the pushed header names it, and the face it wears. `id` is the address, or
/// `""` for "All".
struct DSAccountSlot: Identifiable, Equatable {
    let id: String
    let name: String
    let sub: String?
    let faces: [FaceScopeRail.Item.Face]
    /// The picker's section for this slot, nil for none. A devnet splits "On
    /// this phone" from "Watching"; a room that sets none draws a flat menu.
    var group: String? = nil
    /// A glyph drawn on the note's mark in place of a face (prd §1099): the
    /// Notes room's two kinds, which are not apps with a brand.
    var symbol: String? = nil
    /// Draw `symbol` as a You door (prd §1127): the brand pink on the raised
    /// disc, the tray's own You row in a list. Drawn on the "All" slot too,
    /// because Home is a door of its own.
    var brandDisc: Bool = false
}

extension DSAccountSlot {
    /// **THE PICKER'S ON THIS PHONE / WATCHING SECTIONS (prd §964)** for a
    /// devnet, where this phone holds keys: "All" stays first and ungrouped,
    /// this phone's accounts follow, then the ones you watch.
    static func groupedByPhone(_ slots: [DSAccountSlot],
                               onPhone: (String) -> Bool) -> [DSAccountSlot] {
        let accounts = slots.filter { !$0.id.isEmpty }.map { slot -> (DSAccountSlot, Bool) in
            var slot = slot
            let held = onPhone(slot.id)
            slot.group = held ? String(localized: "On this phone") : String(localized: "Following")
            return (slot, held)
        }
        return slots.filter { $0.id.isEmpty }
            + accounts.filter { $0.1 }.map { $0.0 }
            + accounts.filter { !$0.1 }.map { $0.0 }
    }

    func isShowing(_ scope: String?) -> Bool {
        guard let scope, !scope.isEmpty else { return id.isEmpty }
        return id.caseInsensitiveCompare(scope) == .orderedSame
    }
}
