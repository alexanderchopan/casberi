import SwiftUI

/// THE ROOM CHASSIS — the geometry Wallet and Vibenet share (prd §491).
///
/// Both rooms are the same machine: one fixed box holding a figure, an account
/// rail under it, a scope switcher under that, then content. Both already share
/// the PARTS — `FaceScopeRail` draws the faces in both, `DSSectionSwitcher` the
/// chips — and until this file they shared none of the SPACING between them.
///
/// **That is why they drifted, and why measuring was the wrong fix.** Wallet
/// lays its chassis out as `List` sections with `listRowInsets`; Vibenet as a
/// `VStack` with padding, inheriting `stackedRoom`'s `s6` card separation. Two
/// hand-tuned stacks cannot stay equal — reported three times in one session
/// ("the toggle bar is in the wrong place", then "they are NOT the same"), and
/// each time the fix was another measurement rather than a shared number. A
/// room that has to be re-measured to match is a room that will drift again the
/// next time either side is touched.
///
/// So the numbers live here, once, and both call sites read them. Nothing about
/// how each room COMPOSES its chassis changes — Wallet keeps its sections and
/// Vibenet its stack, because those are load-bearing for other reasons — but
/// the distances between the three pieces can no longer disagree.
///
/// **What this deliberately does NOT own**: the figures themselves, the rail's
/// own internals, and the switcher's. Those are already one component each. It
/// owns exactly the gaps, which were the only thing with two owners.
enum DSRoomChassis {

    /// The fixed box every scope's figure draws into.
    ///
    /// FIXED, never fitted, and spelled rather than measured — a measured
    /// height settles the bar a frame LATE, which is the same walk arriving
    /// slower. The box holds the crown OR the scope's figure, never both
    /// stacked: Wallet's Positions scope opens "Deposited $61,000" in place of
    /// the wallet total, and a room that draws its crown AND a figure is a room
    /// whose bar sits a third of a screen lower than the one it copied.
    ///
    /// **210 → 300 (prd §588, user: "the lists we have below the rail are long
    /// and the crown charts are short … make the charts crown area larger, move
    /// the rail down, and have less of the list above the fold. as long as
    /// three items show user can scroll below the fold").**
    ///
    /// This REVERSES the direction §483 and §495 pushed and does not overturn
    /// their reasoning, which is worth being precise about because both were
    /// answering a real complaint. §483 shortened the wallet sparkline to 96
    /// "to buy a third transaction row above the fold"; §495 closed ~22pt of
    /// air between the three chassis gaps for the same row. Both treated the
    /// list as the thing being bought and the drawing as what pays. That was
    /// right while the drawing was the smaller claim; it stopped being right
    /// once every scope in four rooms had a drawing built to fill this box.
    /// The figure is why the room is opened. It had a fifth of the screen.
    ///
    /// **The arithmetic, because "three rows" is a number.** §495 measured the
    /// chrome above the first row at 535pt of an 874pt screen, 48pt of which is
    /// the demo banner no install has — so ~487 shipping, leaving 387pt of
    /// list, of which the floating agent bar covers ~98. At the ~90pt a
    /// two-line row costs that is 3.2 rows; at 300 it is 2.2, which is BELOW
    /// the floor the user set.
    ///
    /// **So this constant does not stand alone: it is paid for by the row.**
    /// §588's other half puts the three devnet rooms on `WalletRow`'s single
    /// anatomy at ~56pt, which takes the same 199pt of clear list to 3.5 rows.
    /// Growing the box without shrinking the row spends a row this ruling
    /// promised to keep — if either half is ever reverted, revert both.
    ///
    /// Every figure that DERIVES from `figureSlot` grows for free, which is
    /// what §548's "a figure whose cells are `figureSlot` divided by its own
    /// row count cannot overflow" bought in advance. A figure that hard-codes
    /// a height instead does not shrink or clip — it leaves a band of dead air
    /// at the bottom of a top-aligned box, which is the silent failure to look
    /// for when reading any screenshot of this change.
    ///
    /// **300 → 220 (prd §1102, user: "i hate when there is empty space in it
    /// b/c it is a waste of the screen").** Measured over 77 text leads in the
    /// demo: the median used 168pt of the box and 72 left air. At 220 the
    /// average air halves (108 → 52pt), the 22 taller leads step down the fit
    /// ladder as it already does, and every room's tiles stand ~80pt higher,
    /// at one y. Sheets do not follow: they take `sheetArtHeight`.
    static let visualSlot: CGFloat = 220

    /// **THE HEIGHT OF EVERY ROOM'S LEAD (prd §760, user: "you know how wallet
    /// and devnets use a template that is slot at the top? i'd like all rooms
    /// to have that same dimension for their lead so it looks uniform").**
    ///
    /// The wallet family's head was `visualSlot` inside `DSRoomScopeChrome`'s
    /// `s2` of vertical padding — this is that block's outer height, spelled
    /// from the same two terms. §757 has since let the wallet family's HOME
    /// crown drop the slot's floor, so on Home it is a ceiling there and a
    /// fixed height everywhere else.
    /// Every other room's lead takes it: a `Head` card, the insight heroes and
    /// the cover. A lead with less to say keeps the air under it; one with more
    /// gives up whole rows through `LeadFit` and counts them.
    static let leadHeight: CGFloat = visualSlot + 2 * DS.Space.s2

    /// **THE BOX INSIDE THE WELL — what every lead's content is sized to
    /// (prd §919).** `leadHeight` less the well's own `s4` above and below.
    /// It was spelled `leadHeight - 2 * DS.Space.s4` at ten sites; one
    /// spelling. (The demo pill's share left it in §1005: the room reserves
    /// the pill's band above its title now, so the well keeps all of itself.)
    @MainActor static var leadBox: CGFloat { leadHeight - 2 * DS.Space.s4 }

    /// **A SHEET'S PICTURE WELL, APART FROM THE ROOM BOX (prd §1102).** The
    /// sheets borrowed `leadHeight` for their art; the room box shrank so a
    /// room wastes less screen, and a sheet is where a thing is seen at size,
    /// so the sheets keep the height they had.
    static let sheetArtHeight: CGFloat = 316

    // **THE THREE GAPS WERE TIGHTENED ONE RUNG (prd §495, user: "should we
    // move the silouhette rail and the toggle rail higher on both vibenet and
    // wallet to let more of the lists show" → "just a tiny bit higher… so
    // maybe one more row of lists shows").**
    //
    // MEASURED FIRST, because the answer to "one more row" is a number: the
    // chrome above the first row is 535pt of an 874pt screen — 61% — and a
    // two-line event row is ~90pt. So a whole extra row costs ~85pt, and the
    // only place that much slack exists is `visualSlot`, which every scope's
    // drawing was just made to fill.
    //
    // What is FREE is the air: these three gaps plus the switcher's own
    // vertical padding come to ~22pt with nothing behind them. That is a
    // quarter of a row, and it reads as more than it measures because four
    // separate gaps close at once. The slot is deliberately untouched.
    //
    // **The slot is no longer untouched — §588 grew it, in the opposite
    // direction to this paragraph.** The three gaps stay closed: air with
    // nothing behind it is still worth nothing, and that half of §495 is not
    // reversed by anything. What is reversed is the premise that the list is
    // what the chrome should be spent on. See `visualSlot`'s own note.
    //
    // Worth knowing when reading any screenshot of this: the 48pt demo banner
    // is not in a real install, so a shipping room already shows half a row
    // more than the demo does.

    /// Figure → account rail.
    static let railGap: CGFloat = DS.Space.s1

    /// Account rail → scope switcher.
    ///
    /// Tighter than `railGap` on purpose: the rail and the switcher are two
    /// controls that scope the same room, and they read as a pair rather than
    /// as two unrelated strips.
    ///
    /// It stays EQUAL to `railGap` rather than smaller: at `s1` the two are
    /// already as close as the ramp goes, and the pairing it exists to state
    /// is carried by both being the tightest gap on the page while
    /// `contentGap` below them is the widest.
    static let switcherGap: CGFloat = DS.Space.s1

    /// Scope switcher → the first thing it scopes.
    ///
    /// The widest of the three, and the only one that is a SEPARATION rather
    /// than a grouping: everything above it is chrome about the room, and
    /// everything below is the room.
    ///
    /// It keeps its rung while the two above drop one, so the separation it
    /// states gets STRONGER rather than weaker as the group tightens — which
    /// is the whole point of tightening a group rather than the page.
    ///
    /// **s2 → s3 (user, 2026-09-10: "the create button is overlapping the
    /// rail").** It was not overlapping — it was 8pt below a glass slab whose
    /// own inner gaps are 4 — so a separation stood only twice as far apart as
    /// the groupings inside the thing it separates, and under a filled tile
    /// with a shadow that reads as contact. The rule above is unchanged and is
    /// the reason for the direction: this gap says "chrome ends here", and it
    /// has to out-state `slabPadding` by more than a hair to
    /// do it.
    static let contentGap: CGFloat = DS.Space.s3

    /// The page inset the chassis and its figures share.
    static let inset: CGFloat = DS.Space.s4

    /// **THE ROWS' COLUMN, AND EVERY LEAD STANDS IN IT (prd §763).** A feed row
    /// sits at `s4 + s3` from the screen edge, and so did the cover and the
    /// wallet crown; a head and an insight hero sat 3pt further in. One
    /// spelling, so the left edge is the same from the top of a room to the
    /// bottom.
    static let leadInset: CGFloat = DS.Space.s4 + DS.Space.s3
    /// **ROUND THINGS ALIGN BY THEIR CENTRES, BOXES BY THEIR EDGES (user,
    /// 2026-09-26).** For one build the rows took the outer line (`inset`), so
    /// the row icons' LEFT edges met the face's — and the face, nearly twice
    /// an icon's size, read 10pt off, because the eye compares the centres of
    /// round things. The rows stand in `leadInset` again (the icons line up
    /// with the words inside the lead card), and the face is centred on the
    /// same column (`rowLeadCentre`, read by `DSDock.clusterInset`). Boxes —
    /// the card, the tiles, the tray — keep the outer line; the title stands
    /// in the rows' column since prd §1471 (`titleIndent`).
    static let rowInset: CGFloat = leadInset
    /// A section name's glyph column (user, 2026-10-23: "look how all this stuff
    /// has different indentation on the headers"): a 17pt symbol centered in one
    /// width, so every section's name starts at one x.
    ///
    /// **THE ROW'S LEAD COLUMN AND GAP (prd §1496, user: "should these share
    /// same indent? we have places like this where the title doesn't carry
    /// same indent as row below it").** It was 26 wide with an 8pt gap, so a
    /// name started at 34 while the rows under it — a 30pt lead and a 12pt
    /// gap (`DSFeedRow`, `DSPushRow`, `walletDoorLead`) — started their words
    /// at 42, and the glyph sat 2pt off the lead's centre. Now the header's
    /// glyph is centred over the row's mark and its name starts where every
    /// row's title starts. `section-glyph-audit.py` holds both.
    static let headGlyph: CGFloat = DS.Mark.row
    /// The gap from a section's glyph to its name: the row's, mark to words.
    static let headGap: CGFloat = DS.Space.s3
    /// What a title row adds to the outer line its callers pad it by, so the
    /// screen's name stands in the rows' column (prd §1471).
    static let titleIndent: CGFloat = leadInset - inset
    /// The centre of a feed row's lead mark, measured from the screen edge.
    static var rowLeadCentre: CGFloat { rowInset + DS.Mark.row / 2 }
    /// The leading inset that centres a mark of `size` on `rowLeadCentre` —
    /// the wallet lists' 36pt marks sat 5pt right of the feed's 26pt ones.
    static func rowInset(forMark size: CGFloat) -> CGFloat { rowLeadCentre - size / 2 }

    /// The air under every lead, before the first day (prd §763). The cover
    /// carried `s4` and a head carried nothing, so the first divider landed
    /// at a different y per room. The lead owns this and the list owns the
    /// rest.
    static let leadGap: CGFloat = DS.Space.s4

    /// **ONE GAP BETWEEN SECTIONS (prd §1386, the 2026-10-17 design audit,
    /// finding 6).** When §1382 dropped the panels' fill, their air stayed on
    /// both sides of every seam, and the List's own section spacing stood
    /// between each of the three Sections a panel is made of: about 190pt of
    /// nothing between "More from Notes" and "Social". The gap is this one
    /// number, from the last row's bottom to the next header's cap, carried
    /// by the header's own air; the List's section spacing is zero and the
    /// panel's foot has no height while it draws no fill.
    static let sectionGap: CGFloat = DS.Space.s8

    /// **THE ONE PICTURE HEIGHT INSIDE A LEAD (prd §766).** The cover's art was
    /// 176pt, which left a two-line title and nothing else once the box had a
    /// footer to hold. At 120 the eyebrow, the title and the foot all fit, and
    /// the words under a picture start where a pictureless lead's body starts.
    /// A lead that IS a picture (the anniversary photo, a live stream) fills
    /// the whole well instead and takes no part of this.
    ///
    /// **120 → 88 with the box (prd §1102):** the eyebrow and two lines still
    /// fit under it in the 204pt box.
    static let leadArtHeight: CGFloat = 88

    // MARK: - The fused rail (prd §547, 2026-09-01)

    /// **THE RAIL AND THE SWITCHER ARE ONE OBJECT NOW** (user, 2026-09-01:
    /// *"what if we made the silouheet row and the scope rail seem like more of
    /// a component together"*).
    ///
    /// `railGap`/`switcherGap` above are what remains of the old answer: two
    /// strips, tuned closer and closer together in the hope that proximity
    /// would read as pairing. It never did, and measuring was the wrong fix for
    /// the same reason it was the wrong fix for the chassis itself — the two
    /// controls disagreed on all three things that make a component read as
    /// one, and no gap can settle that. They had different BLEED (the rail full
    /// bleed at `leading: 0`, the switcher inset 18), different SHAPE (circles
    /// with captions against a glass capsule of pills), and different
    /// SELECTION (a 0.7 recession plus a semibold caption against a travelling
    /// tint capsule) — stacked directly on top of each other, four points
    /// apart.
    ///
    /// So they share a container, an inset and one selection shape. What each
    /// deck DOES is untouched: the rail still scopes by address, the switcher
    /// still scopes by reading, and both keep their own scroll.
    ///
    /// **The padding is `s1` and that is a borrowed number, not a new one** —
    /// `DSSectionSwitcher` has always drawn `.padding(4)` inside its own glass
    /// capsule, so the slab is packed exactly as the control it absorbs was.
    /// It also happens to be what keeps the fused object at the height the two
    /// separate strips came to, which is the honest result stated plainly:
    /// this ruling fuses, it does not shrink. How much chrome stands above the
    /// first row is a different question and stays open.
    static let slabPadding: CGFloat = DS.Space.s1

    // `slabDeckGap` is deleted with `DSRoomRailSlab` (prd §747): it spaced
    // that slab's two decks and nothing else. `slabPadding` survives because
    // `slabInnerRadius` derives from it, and `slabRadius` because the shell
    // and the face rail still draw glass at it.

    /// The slab's own corner — `DS.Radius.widget`, because that is the rung for
    /// an object of this size and this is not a new kind of thing.
    static let slabRadius: CGFloat = DS.Radius.widget

    /// **The one selection shape, in BOTH decks** — a face slot and a scope chip
    /// are filled by the same rounded rect at the same radius, so "this is the
    /// pick" is one mark in a control that used to carry two.
    ///
    /// CONCENTRIC, never typed: `DS.Radius.nested` is what keeps the fill's arc
    /// parallel to the slab's own the whole way round, and it is why this reads
    /// as inset rather than as a second box that happens to overlap. It also
    /// tracks the platform for free — Mac's tighter `s1`… does not differ, but
    /// the derivation costs nothing and the day either term is re-tuned the two
    /// stay concentric by construction.
    static var slabInnerRadius: CGFloat {
        DS.Radius.nested(parent: slabRadius, inset: slabPadding)
    }

    /// **THE INSET INSIDE THE ROOM CARD'S OWN ROOT** — the one that makes a
    /// card's content land on the same leading as a feed ROW (prd §495).
    ///
    /// Derived, never typed, and the derivation is the whole point. A shaped
    /// feed row leads at `DS.Space.s4 + DS.Space.s3` (27pt), and the room card
    /// already carries `DS.Space.s4` at its root — so `s3` is what closes the
    /// gap, and if either term is ever re-tuned the two stay equal by
    /// construction rather than by somebody remembering.
    ///
    /// **This corrects a fix made in the wrong direction earlier the same
    /// night.** The card's figures had been applying `inset` INSIDE that root
    /// (30pt total) while `VibenetAccountDetail` applied nothing (15pt), and
    /// removing the double took the figures to 15 — which aligned them with
    /// the detail and pulled BOTH 12pt away from the rows they sit above. The
    /// doubling was real; 15 was not the number to land on. Measured, not
    /// eyeballed: the pixel scan was too noisy to settle it and the row's own
    /// `listRowInsets` was exact.
    ///
    /// **ZERO NOW (prd §1731).** §766's well took `s3` of its own outside the
    /// slot, so this `s3` was the doubling again: a box's number, chart and
    /// picker stood at 46 over rows at 32, and a treemap stopped 14pt short
    /// of the rows' trailing edge. The well's `s3` is the one that closes the
    /// gap; the slot adds nothing.
    static let contentInset: CGFloat = 0

    /// The height `DSRoomSlot` reserves for a headline, drawn or not.
    ///
    /// `heading24`'s own line height — spelled from the ramp rather than measured,
    /// for `visualSlot`'s reason: a measured height settles the frame a frame
    /// late, which is the same walk arriving slower.
    ///
    /// **It lives HERE rather than on `DSRoomSlot` so a figure can derive from
    /// it** (2026-09-02). It was a `static var` on a GENERIC type, which is
    /// reachable only as `DSRoomSlot<SomeView>.headlineRow` — unusable enough
    /// that `VibenetRoomCard` kept its own unused copy of the number instead,
    /// and its census grid then did the one thing this constant exists to
    /// prevent: it sized itself against a guess at the room it had.
    static let headlineRow: CGFloat = 30

    /// **THE HEIGHT A FIGURE REALLY HAS**, once the reserved headline row and
    /// its gap are paid out of `visualSlot`.
    ///
    /// The number a drawing must fit, and the one it should DERIVE from rather
    /// than measure against. `DSRoomSlot` clips, so a figure that computes its
    /// own rows from a floor and hopes they fit does not fail loudly — it loses
    /// its bottom row, silently, which is the failure the vibenet census
    /// shipped (a 2×3 grid wanting ~193pt of the 166 there are, its second row
    /// cut in half). A figure whose cells are `figureSlot` divided by its own
    /// row count cannot overflow at all.
    static let figureSlot: CGFloat = visualSlot - headlineRow - DS.Space.s3

    /// **THE HEIGHT A HOME CROWN'S LINE REALLY HAS** (prd §588).
    ///
    /// A Home scope passes `reservesHeadline: false` — its crown IS the
    /// headline (§551) — so it draws into the whole of `visualSlot` rather
    /// than into `figureSlot`, and a crown's own text chrome is not the
    /// chassis's reserved row. This is that chrome, spelled with its terms so
    /// the sum can be re-checked rather than re-guessed:
    ///
    ///     reading      caption `label15` 20 + `s1` 4 + `heading24` 30  = 54
    ///     stack gap    `s1`                                         =  4
    ///     chart inset  the plot's own `.padding(.top, s1)`          =  4
    ///     stack gap    `s1`                                         =  4
    ///     range chips  `label15` 20 + 5pt padding each side         = 30
    ///     card padding `.padding(.vertical, s2)`, iOS `s2` being 10 = 20
    ///
    /// Spelled against the iOS rung deliberately: `s2` is 8 on Catalyst, so a
    /// Mac crown has 4pt MORE line than this reserves. Air, not a clip — which
    /// is the direction a floor is allowed to be wrong in.
    ///
    /// **It is a FLOOR for the line, not a fit.** The box clips, so being a
    /// few points generous costs a band of dead air and being a few points
    /// mean costs the bottom of the drawing — and §588's whole complaint was
    /// air. Which direction to be wrong in is therefore settled: generous.
    static let crownChrome: CGFloat = 116

    /// **AND THE RANGE CHIPS, WHICH `crownChrome` DOES NOT COVER (prd §688,
    /// user: "looks like the rail is touching the ranges" / "the silhouettes
    /// are coming off the top of the rail").**
    ///
    /// Two reports of one fault, measured on the simulator: the chips track's
    /// bottom sat 13px above the rail slab's own top edge and the faces inside
    /// it were flush to that edge. `crownChrome` was set when the crown drew
    /// caption, number and change — §683 gave every devnet the chips too, and
    /// nothing added their height to the budget, so the crown overflowed its
    /// box and pushed the chips down onto the rail.
    ///
    /// 5pt vertical padding each side of a `label15` segment, the 3pt track
    /// inset twice, and `s2` above the track — `DSRangeChips`' own numbers,
    /// added up rather than guessed, and generous for the same reason
    /// `crownChrome` is: the box clips, so a few points of air beats a few
    /// points off the bottom of the line.
    static let crownRangeChips: CGFloat = 46

    /// **WHAT IS LEFT OF THE BOX FOR A CROWN'S LINE — chips included (prd §688
    /// amendment, 2026-09-14, user: "7d and watched is clipping").**
    ///
    /// §688 added `crownRangeChips` and spent it in `RoomHomeCrown`, the shared
    /// template. The WALLET room does not go through that template — it builds
    /// `WalletBalanceHeadline` itself — and it read the bare `crownChart`
    /// constant, which budgets `crownChrome` alone. So the one room that has
    /// drawn range chips the longest was the one room still paying nothing for
    /// them: its line took the whole box and pushed the track out through
    /// `DSRoomSlot`'s clip, which is the report above. `RoomActivityChart` drew
    /// the same chips against the same bare budget one tab over.
    ///
    /// A constant could not be right for both cases — the chips are not always
    /// offered (a record with one honest window draws none, §83's dead control)
    /// — so this asks, and there is nothing left for a caller to get wrong but
    /// the question it is answering.
    static func crownChart(box: CGFloat = DSRoomChassis.visualSlot, chips: Bool) -> CGFloat {
        crownLine(box: box, chrome: crownChrome + (chips ? crownRangeChips : 0))
    }

    /// **A CROWN'S LINE, GIVEN ITS BOX AND ITS OWN CHROME** (prd §588).
    ///
    /// Two arguments rather than one shared constant, and both are
    /// load-bearing — worth saying, because "one number for all three crowns"
    /// was tried first and is wrong.
    ///
    /// **The BOX differs by whether the room reserves a headline.** Wallet and
    /// vibenet open Home with `reservesHeadline: false` — the crown IS the
    /// headline (§551) — so they draw into the whole of `visualSlot`. Hegotá
    /// passes a headline, so its figure draws into `figureSlot`, 44pt less. A
    /// single constant sized for one is either air or a clip in the other.
    ///
    /// **The CHROME differs by what each crown draws around its line.** Wallet
    /// carries a range strip and vibenet deliberately does not (§491), which
    /// is 30pt on its own. Forcing all three to one number measured 36–58pt of
    /// dead air in two of them — the precise thing §588 exists to remove, so
    /// spending it to make the constants look tidier would be answering the
    /// complaint with the complaint.
    ///
    /// What IS shared is the EXPRESSION. Every crown says
    /// `crownLine(box:chrome:)` with its own two terms spelled beside it, so
    /// the day this slot moves again all three move with it and no room can be
    /// left behind — which is the failure this whole ruling is cleaning up.
    static func crownLine(box: CGFloat, chrome: CGFloat) -> CGFloat {
        max(0, box - chrome)
    }

}

/// THE SLOT ITSELF — one definition of the box every room scope draws into
/// (prd §495, user: *"Wallet and Vibenet should use same template"*, then
/// *"one template"*).
///
/// **Shared COMPONENTS were never a shared TEMPLATE, and that is what kept
/// breaking.** `DSRoomChassis` owned four distances and `DSSectionSwitcher`
/// owned a control; neither owned the COMPOSITION. So Wallet built its
/// chassis from `List` sections with `listRowInsets` and vibenet from a
/// `VStack` with negative paddings, and inside vibenet alone five scopes
/// filled the same fixed box five different ways — one drawing its own
/// headline, one passing it to the chassis, one passing nil and faking the
/// settings-gear clearance with 44pt of padding. The box never moved, so
/// every screenshot said the toggle bar was where it should be; what moved
/// was the drawing INSIDE the box, which reshapes the whole region above the
/// bar and is indistinguishable from the bar moving. Reported three times.
///
/// This is the box: fixed height, one horizontal inset, top-aligned, clipped,
/// and a headline row that is RESERVED whether or not a headline is drawn.
///
/// **Reserving the row unconditionally is the load-bearing part.** It makes
/// every scope's drawing begin at the same y. (It also cleared the room's
/// settings gear, until §937 deleted that control.)
struct DSRoomSlot<Figure: View>: View {
    /// The scope's own headline, or nil where the drawing names itself. The
    /// ROW is reserved either way — see the type's own note.
    let headline: String?
    /// Whether to reserve the headline row at all.
    ///
    /// **True for a figure that draws below a heading; FALSE for one that IS
    /// the heading** (prd §495). Both rooms' Home scopes lead with the crown —
    /// a figure that occupies exactly the role a headline plays — so
    /// reserving a blank row above it pushes the crown 30pt down the screen
    /// and misaligns it with every other scope's headline, which is the
    /// opposite of what reserving the row is for.
    ///
    /// Since §551 the crown draws at the SAME RUNG as the headline it stands
    /// in for, which is what makes "stands in the row" true optically as well
    /// as structurally — at `price64` it stood in the row and was still 40pt
    /// taller than every scope it aligned with.
    ///
    /// The guarantee the row exists to give is that every scope's FIRST PIXEL
    /// lands at the same y. A crown honours that by standing in the row, not
    /// by standing under it.
    ///
    /// **THE RULE: reserve the row only where the CHASSIS draws the
    /// headline.** Vibenet's figures pass theirs in, so the chassis owns that
    /// line and must keep room for it. Wallet's name themselves inside their
    /// own drawing, so reserving a row above them leaves a blank band AND
    /// takes 42pt from a figure sized for the whole slot — which clipped the
    /// holdings treemap and the NFT quad along their bottom edge the first
    /// time this shipped, because the quad derives its cell size from
    /// `DSRoomChassis.visualSlot` directly rather than from what it is
    /// offered.
    var reservesHeadline: Bool = true
    /// Extra height over the fixed box, for the one lead the chrome lets
    /// stand taller (`DSRoomScopeChrome.homeExtra`, prd §1807).
    var extra: CGFloat = 0
    /// The slot takes its figure's own height (prd §2028): Holdings' balance
    /// with no line under it yet is one number, and the fixed box under it
    /// was an empty band. Only a page with no tiles under its box may ask.
    var hugs: Bool = false
    @ViewBuilder let figure: () -> Figure

    var body: some View {
        if hugs {
            figure()
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(.horizontal, DSRoomChassis.contentInset)
        } else {
            fixed
        }
    }

    private var fixed: some View {
        VStack(alignment: .leading, spacing: 0) {
            if reservesHeadline {
                headlineRowView
            }
            figure()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, DSRoomChassis.contentInset)
        // EVERY SLOT IS THE FIXED BOX, HOME'S CROWN INCLUDED (prd §760). §757
        // let the Home crowns drop the floor; §760 gives it back, because every
        // other room's lead is now held to this height and Home is the room the
        // height was taken from.
        .frame(minHeight: DSRoomChassis.visualSlot + extra,
               maxHeight: DSRoomChassis.visualSlot + extra,
               alignment: .top)
        // Held to its height, not its width: an opening's bubble stands out
        // past the column (`dsOpeningEdge`) and was cut square.
        .mask { Rectangle().padding(.horizontal, -DSRoomChassis.rowInset) }
    }

    @ViewBuilder
    private var headlineRowView: some View {
            Group {
                if let headline {
                    Text(headline)
                        // **ONE RUNG FOR EVERY SCOPE, AND IT IS THIS ONE
                        // (prd §551, user: "the balance is in such a large
                        // font, but on all the other screens … the title is
                        // smaller. we should be consistent").**
                        //
                        // A scope headline was `heading24` while Home's crown was
                        // `price64` — TWO rungs apart on one control, so using
                        // the strip changed the type scale of the screen. The
                        // crowns come DOWN to this rung rather than this rung
                        // going up to meet them, and that direction was
                        // MEASURED rather than picked: at `price40` five of the
                        // headlines these rooms really draw do not fit the
                        // ~304pt a leading headline has beside the settings
                        // gear — "Nothing is shared" is 337pt, "Nothing
                        // deployed yet" 411, and the Accounts web's own "2
                        // accounts · 1 you don't watch yet" 646. Each would
                        // then be shrunk by its `minimumScaleFactor` to
                        // somewhere between 29 and 40pt depending on its
                        // string, which is the SAME defect wearing a smaller
                        // range: a headline whose size depends on what it
                        // happens to say.
                        //
                        // `heading24` carries every one of them at full size, and
                        // it is the rung Hegotá's room — which has never had
                        // this split, because its Home draws through this slot
                        // like every other scope — has always used.
                        .dsText(.heading24)
                        .foregroundStyle(DS.textPrimary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else {
                    // `Color.clear`, not an empty `Text`: the reserved height
                    // must be the ramp's line height rather than whatever an
                    // empty string happens to measure.
                    Color.clear
                }
            }
            .frame(height: DSRoomChassis.headlineRow, alignment: .leading)
            .padding(.bottom, DS.Space.s3)
    }
}

