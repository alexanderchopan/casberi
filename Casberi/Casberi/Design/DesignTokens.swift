import SwiftUI

/// The token layer. Ported from the prototype's `src/index.css` `:root` block
/// and reconciled against build brief §8, which is treated as law.
///
/// Rules this layer enforces (brief §8):
///   • Every value routes through a token. Components hold zero raw hex.
///   • One tint (`DS.tint`) for charts and in-text links; one pick ink
///     (`DS.pickInk`) for state and verbs; a door is grey.
///   • One sheet surface token for cards, tiles, trays. Washes are dead.
///   • Text ramp: primary (white) / secondary (60%) / tertiary (30%).
///   • Color carries identity, state, or magnitude — never decoration.
///     Magnitude = a neutral lightness ramp scaled by count (`DS.ink(magnitude:)`,
///     2026-08-10 — supersedes the tinted wash on every treemap, and the
///     per-token brand hue on the wallet's holdings map; see `DS.ink`'s own doc).
///
/// RECONCILIATION NOTE (flagged for M0 review): the prototype CSS renders
/// cards at radius 18 / sheets 22, but brief §8 *and* PRD design-principle 1
/// both state cards 10 / sheets 16 / app-icons 22.37%. The user set §8 as law,
/// so the radius tokens below follow §8. `control` (12) and `pill` come from
/// the prototype for the values §8 does not name.
enum DS {

    // MARK: - Surfaces & grays  (dark / light)

    /// Page background — live-themed (mode, curated color, photo-implies-dark).
    static var page: Color { themedPage }
    /// Elevated background (nav glass base, some tiles).
    static let background100  = Color.adaptive(dark: DSGrey.card, light: "#ffffff")
    /// The one sheet-surface token — cards, tiles, trays. Brief §8.
    ///
    /// **INK SINCE 2026-08-31 (`#111113` → `#000000` in dark; light
    /// is unchanged, it was already `#ffffff`).** The user ruled the gray card
    /// out of the app three times before this one landed — "our cards on the
    /// day brief now are too gray too" (which bought `inkCard`, deleted with the plates), then
    /// `surfaceRaised`'s turn, then, of the sweep that only killed
    /// `surfaceRaised`: *"you are still showing me the same bullshit gray … i
    /// want it to be all ink."* This token is what was left, and it is the
    /// card fill behind `dsCard`, `dsWidgetSurface`, `dsSheetSurface` and
    /// `DSTray`'s own background (and the old `dsListCardRow`, since made bare),
    /// so it was every gray card in the app at once.
    ///
    /// **The swap is only safe because the POUR came with it.** At `#000` on
    /// the default `#000` page a card has no tonal step left and `cardShadow`
    /// is black-on-black, so the fill alone would erase every card in the
    /// app. `dsElevatedSurface` now lays `DS.pourInk` across the top of the
    /// shape it fills — which is not a new idea but an existing rule applied
    /// where it had not been ("a card, a sheet head or a page gets a top the
    /// same way everywhere"), and is exactly what makes "This phone's
    /// account" — the card the user pointed at as correct — read as an object
    /// on ink. Every card in the app is now that card.
    ///
    /// Kept at three tokens rather than folded into `inkGround`: this is the
    /// CARD, that is the GROUND, and a card is allowed to stop being ink some
    /// day without dragging the ground with it.
    static let surfaceSheet   = Color.adaptive(dark: "#000000", light: "#ffffff")
    /// A tray over a page: a card in front, so its edge shows on black.
    static let surfaceTray    = Color.adaptive(dark: DSGrey.card, light: "#ffffff")

    /// A grouped-LIST row's fill. Its List row is bare since
    /// the no-plates ruling (`dsListRow`); what still reads it is the ring a row's mark wears
    /// in L2BEAT and Walletbeat.
    ///
    /// It exists because a list row is the one card that cannot take the pour:
    /// `listRowBackground` paints PER ROW, so a pour there stripes a lit top
    /// onto every row of a section instead of onto the section. With no pour
    /// and no tonal step a settings list would be invisible black-on-black, so
    /// this keeps the old `inkCard` dark value — 3% luminance, "enough edge to group
    /// a section on an OLED, not enough body to read as a gray box", which is
    /// the user's own earlier ruling on exactly this question — and takes
    /// `#ffffff` in light, where that token's `#f2f2f7` would vanish into the
    /// light page it matches.
    static let surfaceListRow = Color.adaptive(dark: "#08080a", light: "#ffffff")

    /// The neutral tone for an `IconChip` badge with no real identity or
    /// state to preview (2026-08-10 — the same "unknown gets no invented
    /// color" ruling `TokenHue`/`brandHue` follow, one level up). FIXED
    /// rather than adaptive: the badge grammar pairs this with either a
    /// SOLID fill + white glyph or a soft wash, both of which need to stay
    /// legible in both themes the way a real brand hue does — not swap
    /// toward an unreadable pastel in light mode the way the UI grays do.
    /// Apple's own systemGray, which is built for exactly this "works
    /// against anything" job.
    static let neutralBadge = Color.fixed("#6e6e73")

    /// The two STEP hues no other token names. A transaction step's
    /// colour says what the step DID, and three of the five already had a
    /// token (`confirm` / `tint` / `attention`); these two were spelled as raw
    /// `Color(red:green:blue:)` inside `RoomFramesFigure`, the last invented
    /// hues outside `Design/`. Same values, now named where colours live.
    /// FIXED for `neutralBadge`'s reason: they sit on strips and legend
    /// swatches that must read the same in both themes.
    static let stepVault  = Color.fixed("#4dc7eb")
    static let stepVerify = Color.fixed("#8c78ed")

    /// The RANK hues — categories with no state to say and no
    /// identity to borrow: a distribution's fifth and sixth segments. Were two
    /// spellings of one idea, a raw hex array inside the theme river (deleted,
    /// with the chip peek) and `.purple` / `.pink` inside
    /// `DistributionHero`; one palette now, read by index. FIXED for
    /// `neutralBadge`'s reason: they are fills and legend swatches that must
    /// read the same in both themes. Blue, purple, green, orange, pink.
    static let rankHues: [Color] = [
        Color.fixed("#4a9eff"), Color.fixed("#b06bff"), Color.fixed("#33c48d"),
        Color.fixed("#f2a33c"), Color.fixed("#ff7a9c"),
    ]

    static let gray100  = Color.adaptive(dark: DSGrey.lifted, light: "#e5e5ea")
    static let gray200  = Color.adaptive(dark: "#3a3a3c", light: "#d1d1d6")
    static let gray300  = Color.adaptive(dark: "#48484a", light: "#c7c7cc")
    static let gray400  = Color.adaptive(dark: "#545458a6", light: "#3c3c434a")
    static let gray600  = Color.adaptive(dark: "#5a5a5e", light: "#aeaeb2")

    // MARK: - Text ramp  (primary / secondary / tertiary)

    /// True while a vivid background (bright primary or photo) is in force —
    /// the quiet 60/30 ramp that works on black washes out against loud color,
    /// so the ramp brightens (ruling 2026-07-06, "hard to read").
    private static var vividBackground: Bool {
        ThemeStore.shared.backgroundPhoto != nil
            || ThemeStore.shared.background.name != "Default"
    }

    /// True when the person has asked the system for higher contrast — the
    /// ramp answers it by climbing (see the ratios on each tier below).
    private static var moreContrast: Bool { ContrastStore.shared.increased }

    /// Primary text — 100%. Brief §8: "white". 21:1 / 18.8:1.
    static let textPrimary    = Color.adaptive(dark: "#ffffff", light: "#000000")

    /// Secondary text. Contrast pass 2026-07-21: dark held at 60% (6.2:1, was
    /// already clear), LIGHT raised 60% → 84%. Apple's own `secondaryLabel`
    /// value measured 3.3:1 on our light page — under the 4.5:1 body-text bar,
    /// and this tier carries real sentences, not hints. 5.9:1 now.
    static var textSecondary: Color {
        if moreContrast {
            return Color.adaptive(dark: "#ebebf5c9", light: "#3c3c43")     // 10.1:1 / 9.1:1
        }
        return vividBackground
            ? Color.adaptive(dark: "#ffffffd9", light: "#000000c6")
            : Color.adaptive(dark: "#ebebf599", light: "#3c3c43d6")        //  6.2:1 / 5.9:1
    }

    /// Tertiary text — row metadata (timestamps, source names), placeholders,
    /// disabled glyphs. Contrast pass 2026-07-21: raised HARD, dark 30% → 49%
    /// and light 30% → 74%. At 30% this measured 2.3:1 dark and 1.7:1 light —
    /// the worst failure in the app, and it was reading `subhead15` metadata in
    /// every feed row, so it was informational text wearing a hint's tone.
    /// The tier stays visibly quieter than secondary; it is no longer unreadable.
    static var textTertiary: Color {
        if moreContrast {
            return Color.adaptive(dark: "#ebebf5a4", light: "#3c3c43e7")   //  7.0:1 / 7.0:1
        }
        return vividBackground
            ? Color.adaptive(dark: "#ffffff99", light: "#00000099")
            : Color.adaptive(dark: "#ebebf57e", light: "#3c3c43bd")        //  4.5:1 / 4.5:1
    }

    /// Between secondary and tertiary (CSS gray-800). Raised on the same pass.
    static var textQuaternary: Color {
        moreContrast
            ? Color.adaptive(dark: "#ebebf5c9", light: "#3c3c43")           // 10.1:1 / 9.1:1
            : Color.adaptive(dark: "#ebebf58c", light: "#3c3c43c9")         //  5.4:1 / 5.1:1
    }

    /// **WHAT APPS SAY ON HOME (2026-12-15, owner, over four real screens:
    /// "it's a bit jarring and competes w/ the stuff in the balance area").**
    /// The feed's words were regular weight in the money's own white and read
    /// as bold beside it. A step under primary, well over secondary, which is
    /// the app's name over them. What needs you keeps `textPrimary`.
    static var newsInk: Color {
        moreContrast || vividBackground ? textPrimary
            : Color.adaptive(dark: "#ebebf5cc", light: "#3a3a3c")
    }

    // MARK: - Fills

    /// ONE NOTCH LIGHTER IN DARK now (was `#ffffff0a`, 4%): at 4%
    /// over black the lead's well measured ~1.1:1 against the page and read
    /// as a smudge rather than a container. 10% is Apple's grouped-dark
    /// ground (`#1c1c1e`) to within a shade, and it reaches every well at
    /// once because there is one token. Light is untouched.
    static let fillFaint  = Color.adaptive(dark: "#ffffff1a", light: "#00000008")
    /// A step under `fillFaint` in the dark: Home's cards, which
    /// stand right under the holdings map and read as more of its tiles at
    /// the map's own fill (user: "the tiles are too gray, it makes them
    /// bleed into the treemap").
    ///
    /// **DARKER AGAIN (user: "we can make the gray cards on home
    /// darker too"; "on the phone they are much lighter than they are on the
    /// sim").** 6% white read as a grey slab on the phone's OLED, where black
    /// is black; 4% keeps the card's edge and lets the map above lead.
    static let fillQuiet  = Color.adaptive(dark: "#ffffff0a", light: "#00000008")
    static let fillLine   = Color.adaptive(dark: "#ffffff1a", light: "#00000014")
    static let fillStrong = Color.adaptive(dark: "#ffffff29", light: "#00000024")

    /// RETIRED THE NIGHT IT SHIPPED — no caller (2026-08-16). The subdued
    /// four-stop gradient for bare-word chips: approved from a mock ("that
    /// apple style color where it's multi colored font", then "a bit more
    /// subdued"), wired into both strips, and judged on device within the
    /// hour — "the blue chips worked better than these words … it's too hard
    /// to see." A bare 12pt word in a half-saturation ramp over the black
    /// crown has no edge to find; the capsule was doing more work than it
    /// looked like. Kept as the experiment's record, the dormant-not-deleted
    /// shape: if multicolour type comes back, it comes back at DISPLAY size,
    /// where the ramp has room to read — not on the smallest interactive
    /// label in the app.
    static var chipGradient: AnyShapeStyle {
        ContrastStore.shared.increased
            ? AnyShapeStyle(textSecondary)
            : AnyShapeStyle(LinearGradient(
                colors: [Color.fixed("#7fa6d9"), Color.fixed("#a08cc8"),
                         Color.fixed("#c48ba0"), Color.fixed("#c9a77e")],
                startPoint: .leading, endPoint: .trailing))
    }

    // MARK: - Elevation ladder  (2026-07-12 — depth by tone, never by line)

    /// A recessed WELL — cover/chart/media backings that sit BELOW the card
    /// plane. In dark it steps toward the page (darker than `surfaceSheet`);
    /// in light it dips back to a soft gray under the white card. The tonal
    /// step alone carries the recess — no inner stroke (that reads as a line).
    static let surfaceWell   = Color.adaptive(dark: "#080809", light: "#e9e9ef")
    /// The ambient shadow a card casts to lift off the page. Not a hairline:
    /// soft, wide, low-opacity — the iOS-native way a surface says "surface".
    /// Heavy in dark (a `#111` card on `#000` needs it), whisper-light in light.
    static let cardShadow    = Color.adaptive(dark: "#0000008c", light: "#0000001f")

    /// A RAISED grouping container — the mirror of `surfaceWell`, for a box
    /// drawn ON a sheet whose job is to be SEEN as holding its contents rather
    /// than to sit behind them (user ruling 2026-08-11, the sources tray's
    /// category cards; see `SourcesTray.slotFill`).
    ///
    /// The two rungs are NOT interchangeable and the choice is about what the
    /// box is for: a well is a backing you look INTO (a chart, a cover, a media
    /// frame), so it recedes; this is a container holding the primary tappable
    /// content of its screen, so it must not sit below the plane that content
    /// lives on.
    ///
    /// **The two themes carry the lift differently, and that is forced rather
    /// than chosen.** In dark it steps away from `surfaceSheet` toward the
    /// light and the tone alone does the work. In LIGHT there is no room above
    /// `#ffffff`, so the fill can only break the plane and the lift itself is
    /// carried by `raisedShadow` — which is still the ladder's own rule ("tone
    /// AND a soft ambient shadow"), with the two halves weighted per theme
    /// instead of split evenly.
    ///
    /// **Opaque on purpose, though it is exactly `fillFaint` composited over
    /// `surfaceSheet`.** A translucent fill DOUBLES wherever two pieces of one
    /// bridged card overlap, and `SourcesTray` bridges a multi-column card by
    /// overlapping its slot pieces into the gap between them — so the alpha
    /// form paints a stripe of doubled density down the middle of every wide
    /// card. That is a hairline drawn by accident, in the app that has zero
    /// exceptions to the no-line rule. Reach for `fillFaint` when the fill is
    /// drawn once; reach for this when it is drawn in pieces.
    ///
    /// **NO LIVE CALLER SINCE 2026-08-31 — THIS IS THE GRAY.** The
    /// user ruled it out of the app by sight ("we have this gray colored card
    /// — i want that gone from everywhere in the app. should be the dark ink
    /// one we are using"), and the sweep that followed found nine sites and
    /// converted every one BY ANATOMY rather than by token: a PAPER (a pour, a
    /// clipped silhouette, `raisedShadow`) takes `DS.inkGround`; a card or row
    /// on a page takes `DS.surfaceSheet`; a RING punching a surface out takes
    /// whatever surface it punches. Two of the nine were latent bugs the sweep
    /// surfaced rather than caused — `AltanaRoomCard`'s face ring drew this
    /// gray over a `surfaceSheet` card, and `FeedLedeCard`'s no-deck fallback
    /// was the one row in the feed run not wearing the feed's own token.
    ///
    /// Kept, not deleted, on `MoneyReceipt.Hue`'s precedent: the elevation
    /// ladder's raised rung is a real idea with a written rationale above, and
    /// deleting it to save an unused constant makes the day this is reversed a
    /// re-derivation instead of a one-line day. **Do not reach for it** — a new
    /// raised container wants `dsWell()`, `surfaceSheet`, or the ink paper.
    static let surfaceRaised = Color.adaptive(dark: "#1a1a1c", light: "#f8f8f8")
    /// A move's paper: its receipt (`MoveReceiptPaper`), the slip behind
    /// its sheet (`MoveSlip`), Ready, and every toast (`ToastWindow`). The
    /// SAME colour as Account's plates (`SectionPanel.fill`; user,
    /// 2026-12-06: "same color as the account plates"), a step off the page
    /// in either theme, so its torn end reads.
    ///
    /// **LIGHT IS A STEP UNDER WHITE:** at `#ffffff` the paper was the Move
    /// sheet itself and its plate and torn edge vanished. It is a list's pale
    /// grey, and its shade and torn end tell it from the white under it.
    ///
    /// **`#1c1c1e` IN DARK (user, 2026-12-12: "do you think our slips are
    /// too dark").** At `#111113` the paper and its torn edge nearly left the
    /// black page.
    static let receiptPaper = Color.adaptive(dark: DSGrey.card, light: DSPale.well)

    /// The lift under a `surfaceRaised` container. **Transparent in DARK on
    /// purpose** — `cardShadow` is calibrated for a card on the BLACK page,
    /// and that same heavy black halo around a `#1a1a1c` card on a `#111113`
    /// sheet reads as a stroke drawn around the card rather than as air under
    /// it, which is the one thing the ladder exists to avoid. In dark the
    /// tonal step is the whole signal; in light it is the only signal.
    static let raisedShadow  = Color.adaptive(dark: "#00000000", light: "#0000001f")

    // MARK: - Tint (one accent)  — brief §8, principle 2

    /// The one tint. Routed through `ThemeStore` so the swap ("pink one line
    /// away") is a runtime choice; reading it in a body tracks the store.
    static var tint: Color { themedTint }
    /// Tint at rest-chip opacity.
    static var tintDim: Color { themedTintDim }

    // MARK: - The pick  — one ink

    /// **THE ONE INK OF A PICK (the 2026-10-17 design audit: two
    /// inks both meant "picked").** Pink says STATE and VERB: the tab you are
    /// on, the picked count or tile, today's disc, a tick, a star, a cursor,
    /// "Follow", "Add", "Change". A DOOR is grey with its chevron (`DSMoreRow`,
    /// "See all", "Show more", a row that pushes), because a place to go is not
    /// a thing that is on. `DS.tint` stays for the theme's charts and for links
    /// inside running text only, plus the Exit demo pill (`DSDemoMark`, ruled
    /// blue on purpose). Equal to `brandInk` — one hue, one meaning — under its
    /// own name so the pick can turn in one line. `ds-template-audit.py` check
    /// E holds `Screens/` to it.
    static var pickInk: Color { brandInk }
    /// What stands on a `pickInk` fill: the page under a white one.
    static var onPickInk: Color {
        inkGround
    }
    /// Words and marks over a picture, a video or a saturated fill (the demo
    /// pill's blue): white in both themes, because what is under them does
    /// not change with the theme. Never on the page or a plate, where white
    /// reads white-on-white in light mode (`handrolled-audit.py` kind `ink`).
    static let overArtInk = Color.white
    /// **PINK IS MOVE AND WHAT IS NEW (owner, 2026-12-15).** Everywhere else
    /// a mark or a verb is the page's ink. Move's own marks, words and cursor
    /// take this.
    static var moveInk: Color {
        if vividBackground { return textPrimary }
        return Color.adaptive(dark: moreContrast ? "#ff5c70" : "#fb3a53",
                              light: moreContrast ? "#b80d28" : "#e0193a")
    }
    /// The dot on what is new.
    static var newInk: Color { moveInk }
    /// A switch that is on: a grey its white knob reads on.
    static let toggleTint = Color.adaptive(dark: "#8e8e93", light: "#3a3a3c")
    /// **AZTEC IS A DIFFERENT WORLD, AND LOOKS IT (user,
    /// 2026-11-13: "when doing anything aztec it shoudl be clear it's a
    /// different world", then "yes it's own color").** Where a screen is
    /// Aztec's, this takes the pick's place: its words, its glyphs, its act.
    /// The lime of the AZTEC mark the app already draws; darker on the light
    /// page, where the lime itself cannot be read.
    static var aztecInk: Color { Color.adaptive(dark: "#c8fa00", light: "#4f6b00") }
    /// Aztec's fill for the one act on an Aztec sheet: the lime itself on
    /// either page, with black on it (white cannot be read on lime).
    static let aztecFill = Color.fixed("#c8fa00")
    static let onAztecFill = Color.black
    /// The pick's wash — `pickInk` at `tintDim`'s opacity — for a ground that
    /// says picked (the section switcher's slide, a face rail's circle, a verb
    /// disc's rest).
    static var pickDim: Color { pickInk.opacity(0.16) }

    /// Magnitude fill — tint at opacity scaled by a normalized count `t ∈ [0,1]`.
    /// Treemaps and project fills only (color rule: magnitude, not decoration).
    static func tint(magnitude t: Double) -> Color { wash(tint, magnitude: t) }

    /// The same magnitude ramp over a colour that ISN'T the tint — the one
    /// case being a cell that carries STATE as well as magnitude (an
    /// undeclared host on the receipts map wears `attention`). Shared rather
    /// than re-spelled at the call site so the two washes can never land on
    /// different opacity curves and read as different amounts of the same
    /// thing.
    static func wash(_ color: Color, magnitude t: Double) -> Color {
        color.opacity(0.06 + 0.22 * min(max(t, 0), 1))
    }

    /// The neutral magnitude fill every treemap cell wears now (2026-08-10,
    /// user: "i don't want brand hue... we need to match [the wallet's]
    /// style" — the deep-near-black tones the wallet's own cards already sit
    /// on, "Darker" of three depths tried against a real screenshot).
    /// Supersedes `tint(magnitude:)` on every `UnitTreemap`/`MiniTreemap`
    /// cell, AND the per-token brand hue (`TokenHue`, now deleted) on the
    /// wallet's own holdings map — that ruling gave hue an identity job on
    /// this same fill, and this ruling takes it back: every treemap in the
    /// app reads as one family again, magnitude the only thing any of them
    /// say, none of them the app's tint.
    ///
    /// A flat lightness step between two neutral tones, not an opacity ramp
    /// over a hue — floor and ceiling were picked by eye against the wallet's
    /// real `surfaceSheet` (`#111113` dark / `#ffffff` light) so the
    /// brightest cell visibly lifts off the card without the board asserting
    /// itself the way the tint wash did. Because the result is always fully
    /// opaque, a caller no longer needs a `surfaceWell` base under it to keep
    /// a low-magnitude cell from vanishing into the card (the
    /// receipts map's old workaround) — harmless to keep, since ink
    /// paints over it either way.
    static func ink(magnitude t: Double) -> Color {
        let clamped = CGFloat(min(max(t, 0), 1))
        return Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .light
                ? Self.inkStep(clamped, floor: (0.9333, 0.9373, 0.9529), ceiling: (0.7843, 0.7922, 0.8196))
                : Self.inkStep(clamped, floor: (0.0745, 0.0745, 0.0863), ceiling: (0.1451, 0.1490, 0.1686))
        })
    }

    /// One lightness step, `t` of the way from `floor` to `ceiling` — the
    /// arithmetic `ink(magnitude:)` needs twice (light and dark), pulled out
    /// because a single expression combining both branches was too much for
    /// the type checker to resolve in reasonable time.
    private static func inkStep(_ t: CGFloat,
                                 floor: (CGFloat, CGFloat, CGFloat),
                                 ceiling: (CGFloat, CGFloat, CGFloat)) -> UIColor {
        UIColor(red: floor.0 + (ceiling.0 - floor.0) * t,
                green: floor.1 + (ceiling.1 - floor.1) * t,
                blue: floor.2 + (ceiling.2 - floor.2) * t,
                alpha: 1)
    }

    // MARK: - Brand  — the mark's pink, and the one line of type that shares it

    /// **The brand hue, and the only one.** `#FA2D48` — Apple Music's pink
    /// now (user: "make our octopus and the pink … the same color
    /// as apple music"; it was `#FF2D87`), the octopus mark's hoisted out of `CasberiMark` so the drawing and the one run of
    /// type that shares it cannot drift to two pinks (components hold zero
    /// raw hex, and a second copy of a hex IS a second value waiting to
    /// diverge). `CasberiMark.pink` reads this; nothing else may spell it.
    ///
    /// FIXED across themes on purpose, like `ThemeStore.accentHex`: a logo
    /// that changes colour between themes is two logos. Type wanting this hue
    /// takes `brandInk` below, which is the same hue with the contrast
    /// setting answered.
    static let brand = Color.fixed("#FA2D48")

    /// **The brand hue as INK** — on GLYPHS now (a section's
    /// symbol, a tile's, a category's mark); words take `headInk`. It was the
    /// day dividers', one notch softer than the mark.
    ///
    /// Why a colour rule that bans decoration admits this one. §8 allows
    /// identity, state or magnitude; a day header is the app's OWN voice —
    /// the one line in a feed the app writes rather than a source — so the
    /// hue is the app identifying itself, not decorating somebody else's
    /// words. That is also the whole boundary: this is never ink for a
    /// thing's title, a figure (colour on a number means direction) or
    /// anything drawn on a `deckFill` ground, where the brand hue measures
    /// ~1.8:1 and the ground changes per source.
    ///
    /// **Softer than the mark, on purpose (user: "a tiny bit too
    /// bold … soften it a little bit but still keep it hot pink").** The mark
    /// is a drawing and takes the hue at full chroma; a run of 24pt bold type
    /// in the same value shouted over the rows it was meant to divide. Ink
    /// takes the same hue angle (334°) with saturation down one notch and,
    /// on dark, brightness a hair off white-point: dark `#f5458f` (S 72,
    /// B 96 against the mark's 82/100), light `#b8306b` (S 74, B 72). Still
    /// unmistakably the brand pink beside the mark — a second REGISTER of one
    /// hue, not a second hue — and `DS.brand` stays the only spelling of the
    /// mark's own value.
    ///
    /// **Contrast, measured — and the light page does NOT take the brand hue
    /// straight.** `#f5458f` is 6.1:1 on the dark page, which is where it
    /// ships. The brand hue on the light page measures 3.1:1: legal, because
    /// `heading24` is 24pt bold and the bar for that rung is 3:1, and WRONG,
    /// because the count sitting beside it in the same header is
    /// `textTertiary` at 4.5:1. The largest word on the page would have been
    /// the least legible thing on it, which is a hierarchy upside down, not a
    /// tight pass. Light takes `#b8306b` — the hue angle held, brightness
    /// down — at 5.7:1, which clears the secondary tier it heads.
    ///
    /// Under Increase Contrast each climbs rather than staying put, because a
    /// setting that does not reach a header is the half-answered kind the honesty rule
    /// bans: dark to 7.1:1 by dropping saturation further, light to 7.0:1 by
    /// dropping brightness further. Every value holds the hue angle, so none
    /// of them reads as a second pink.
    ///
    /// **On a vivid page there is no hue to take.** One of the eight
    /// backgrounds IS pink (`#ff2d78` dark, `#ffa5c4` light) — a hair off the
    /// brand hue — so a pink divider on it is a divider you cannot see, and a
    /// photo background is worse. `vividBackground` falls the whole thing
    /// back to `textPrimary`, which is the same answer `textSecondary` and
    /// `textTertiary` already give one tier down. The hue is the app's voice;
    /// a page the person coloured themselves is louder, and losing an
    /// argument with the user's own choice is the correct outcome.
    static var brandInk: Color {
        if vividBackground { return textPrimary }
        // The page's own ink since 2026-12-15: pink is Move and what is new
        // (`moveInk`). Settings' Color went the next day (owner: "remove
        // 'color' as a setting"), so there is one ink and nothing to choose.
        return Color.adaptive(dark: "#ffffff", light: "#000000")
    }

    /// **THE INK OF A WORD THAT NAMES A PLACE (user: "white words
    /// everywhere but pink glyphs").** A screen's title, a section's name, a
    /// header's picked word, a day divider, a category's label: white in
    /// dark, black in light, as Apple's apps set them. The pink moved to the
    /// glyphs (`brandInk` on a symbol), Music's way. One token, so the words
    /// can take the hue back in one line if the ruling turns.
    static var headInk: Color { textPrimary }

    /// The fill of a main act (Move's Send and Swap), and the words on it.
    static let pickFill = Color.adaptive(dark: DSGrey.lifted, light: "#dedee3")
    static var onPickFill: Color { Color.adaptive(dark: "#ffffff", light: "#000000") }

    // The swipe's table (`swipeTable`, `swipeTableInk`) is
    // deleted with the dealt card: now the pages are one
    // strip, slid on the page's own ground in the page's own ink.

    // MARK: - Semantic state  — orange attention, red destructive, green confirm

    /// The three keep Apple's system values by default — they read as native,
    /// and they mostly paint glyphs and fills, which answer to the 3:1 bar for
    /// non-text, not 4.5:1. Under Increase Contrast each drops to a measured
    /// ≥4.5:1 variant on our light surfaces (the light values are the weak
    /// ones: system orange measures 1.8:1 and green 1.8:1 on white), so the
    /// person who asked for contrast gets it wherever these DO carry words.
    static var attention: Color {
        moreContrast ? Color.adaptive(dark: "#ffb340", light: "#9b5a00")
                     : Color.adaptive(dark: "#ff9f0a", light: "#ff9500")
    }
    static var destructive: Color {
        moreContrast ? Color.adaptive(dark: "#ff7b70", light: "#c62e25")
                     : Color.adaptive(dark: "#ff453a", light: "#ff3b30")
    }
    static var confirm: Color {
        moreContrast ? Color.adaptive(dark: "#5ce07f", light: "#1f7936")
                     : Color.adaptive(dark: "#30d158", light: "#34c759")
    }

    /// **The three as WORDS (the HIG sweep, 2026-09-29).** The hues above
    /// are right for a glyph or a fill and wrong for a word: on the light
    /// page system orange and green measure 2.2:1 and red 3.6:1, under the
    /// HIG's 4.5:1 — and 157 status words ("Live", "Under review", every
    /// error line) were drawn in them, readable only by someone who had
    /// turned on Increase Contrast. So a word takes the ink: in light it is
    /// the Increase Contrast value always (5.5:1 on white, 4.5:1 on the
    /// `surfaceWell`), in dark it is the hue unchanged (6.2:1 and up), and
    /// under Increase Contrast it is exactly the hue's own contrast value.
    /// No new colour enters the palette. A glyph or a fill keeps the hue;
    /// `status-ink-audit.py` fails a `Text` or `dsText` chain that doesn't.
    static var attentionInk: Color {
        moreContrast ? attention : Color.adaptive(dark: "#ff9f0a", light: "#9b5a00")
    }
    static var destructiveInk: Color {
        moreContrast ? destructive : Color.adaptive(dark: "#ff453a", light: "#c62e25")
    }
    static var confirmInk: Color {
        moreContrast ? confirm : Color.adaptive(dark: "#30d158", light: "#1f7936")
    }
    /// **HOME'S BALANCE IS WHITE.** A figure that is green reads as a gain,
    /// and green already means one. Its size makes it the loud thing.
    /// Named apart so Home's figures change in one place.
    static var balanceInk: Color { textPrimary }

    // MARK: - Glass & overlays  — liquid glass, brief §8 / shell spec

    static let glassBg     = Color.adaptive(dark: "#1c1c1e8c", light: "#f9f9f9b8")
    static let glassStroke = Color.adaptive(dark: "#ffffff1a", light: "#0000000f")
    /// Every glass surface's OPAQUE form under Reduce Transparency (2026-09-06,
    /// the inclusion pass). A plate one step off the page in both themes, so
    /// the chrome still reads as chrome without sampling anything beneath
    /// it. Alpha-free on purpose: the setting's whole request is that nothing
    /// shows through.
    static let glassOpaque = Color.adaptive(dark: DSGrey.card, light: "#f2f2f7")
    static let scrim       = Color.adaptive(dark: "#00000080", light: "#0000004d")

    /// The cast under a floating glass control (composer, FAB, toasts).
    /// Deliberately lighter than `cardShadow` — glass already separates itself
    /// by blur and stroke, so it needs a hint of air, not a card's lift.
    ///
    /// Both were pinned blacks (0.40 / 0.22) until 2026-08-12, i.e. dark-page
    /// casts landing on the WHITE page in light mode, where they read as a
    /// smudge under the one layer that floats over everything. The dark values
    /// are unchanged; the light pair scales by the same ratio `cardShadow`
    /// already uses between its own two halves (0.55 → 0.12).
    static let glassShadow      = Color.adaptive(dark: "#00000066", light: "#00000017")
    /// The `clear` variant's lighter cast — over a photo there is less to
    /// separate the control from, so it was always the quieter of the two.
    static let glassShadowClear = Color.adaptive(dark: "#00000038", light: "#0000000d")

    // MARK: - Spacing scale  (CSS --ds-space-*)

    // Breathing-room pass (2026-07-25). The app read a bit dense — most visibly
    // where cards stack (the wallet), but the fix belongs to the whole app, not
    // one screen: everything routes through this scale, so loosening it here is
    // the single global lever. The three CONTENT-RHYTHM rungs — inter-element
    // gaps, card padding, section spacing — step up (they carry ~90% of the
    // app's spacing: s2/s3/s4 are used ~930×), while the atomic s1 stays tight
    // so deliberate groupings (caption↔number, icon↔label) don't drift, and the
    // rare macro rungs (s6/s8) hold so already-spacious areas don't blow out.
    // Names are now identifiers, not 4pt multiples — same convention the type
    // ramp uses ("names read as intent, not pixel counts").
    enum Space {
        static let s1: CGFloat = 4    // atomic — deliberately unchanged
        /// Mac density (2026-07-28): rows and cards were sized for a
        /// fingertip, and next to a system whose own text starts at 13pt
        /// that reads as the biggest "this is a stretched iPad app" tell —
        /// bigger than any single component fix, because it's every row at
        /// once. Scoped to s2–s4 (the values already tuned once, "was X"
        /// below) — s1 and s6 stay fixed on both platforms on purpose, and
        /// the type ramp and chip sizing rulings are untouched; this only
        /// changes the AIR between things, ~15–20% tighter, so the
        /// proportions survive intact rather than the components shrinking.
        #if targetEnvironment(macCatalyst)
        static let s2: CGFloat = 8    // was 10 (iOS), was 8 before that
        static let s3: CGFloat = 12   // was 14 (iOS), was 12 before that
        static let s4: CGFloat = 15   // was 18 (iOS), was 16 before that
        #else
        static let s2: CGFloat = 10   // was 8
        static let s3: CGFloat = 14   // was 12
        static let s4: CGFloat = 18   // was 16
        #endif
        static let s6: CGFloat = 24   // macro — unchanged
        static let s8: CGFloat = 32   // macro — unchanged
        /// An optical nudge: a line set 2pt off its neighbour so it reads aligned.
        static let hair: CGFloat = 2
        /// Room under a tray's list so its last row clears the foot and keyboard.
        static let trayFoot: CGFloat = 96
    }

    // MARK: - Device naming (Mac Catalyst polish, 2026-07-31)

    /// True on the Mac Catalyst build — the one branch point every
    /// device-naming string below reads off, so it can't drift from the
    /// actual target.
    static var isMac: Bool {
        #if targetEnvironment(macCatalyst)
        true
        #else
        false
        #endif
    }

    /// True on iPad, read here once so two controls never disagree about
    /// what this device is.
    static var isPad: Bool {
        #if canImport(UIKit) && !targetEnvironment(macCatalyst)
        UIDevice.current.userInterfaceIdiom == .pad
        #else
        false
        #endif
    }

    /// The on-device noun privacy/connect copy names — every "this
    /// iPhone"/"this Mac" claim in the app is a literal, checkable promise
    /// (see `NetworkReach.swift`), so it has to name the device it's
    /// actually running on, not hardcode the phone case.
    static var device: String { isMac ? "this Mac" : isPad ? "this iPad" : "this iPhone" }

    /// Where a denied permission sends you to re-grant it — Mac Catalyst has
    /// no "iOS Settings" app, so a denial copy pointing there is a dead
    /// instruction on Mac (the honesty rule).
    static var settingsAppName: String { isMac ? "System Settings" : "iOS Settings" }

    /// How you open a row's SECOND menu, in the reader's own words.
    ///
    /// `contextMenu` is a press-and-hold under a finger and a RIGHT-CLICK under
    /// a pointer — the same modifier, two gestures — so any copy that teaches
    /// it has to say which. Two shipped strings named the touch gesture
    /// unconditionally, and both are the ONE place their feature is ever
    /// explained: the agent hint capsule, which appears once ever and teaches
    /// the surface the whole app is arranged around, and the pinboard's empty
    /// state, which is the only thing standing between a person and a room
    /// that will never fill on its own. On a Mac both told the reader to
    /// perform a gesture that does not exist.
    ///
    /// Nothing could have caught it: the strings compile, the views render,
    /// and a screenshot looks correct on whichever platform took it. One token
    /// rather than a `#if` at each site, so a third caller cannot get it
    /// wrong — and `mac-parity-audit.py` fails the build on any user-facing
    /// string that names a touch gesture without coming through here.
    /// ONE LINE on purpose: `mac-parity-audit.py` exempts the declaration by
    /// name on the literal's own line, so the definition and the words it
    /// defines have to sit together. A second literal anywhere else in this
    /// file is still a finding.
    static var secondaryGesture: String { isMac ? String(localized: "Right-click") : String(localized: "Press and hold") }

    // MARK: - Layout (iPad content width — see `dsAdaptiveContentWidth()`)

    enum Layout {
        /// The single-column content cap on iPad (regular width class).
        ///
        /// This was a flat 900 for every screen, which is the number that made
        /// the app read as a phone stretched to fit (2026-07-25): at 900 a
        /// feed row put its title and its trailing metadata ~700pt apart, and
        /// a Settings row stranded its value at the far edge of a card
        /// floating in an otherwise empty canvas. There are two jobs here, not
        /// one — a READING column (a single file of rows) and a WIDE column
        /// (a grid, which answers width with more columns instead of longer
        /// rows) — so the token split in two. See `DSContentWidth`.
        static let iPadReadingMaxWidth: CGFloat = PadLayout.readingMaxWidth
        static let iPadWideMaxWidth: CGFloat = PadLayout.wideMaxWidth
    }

    // MARK: - Faces  (round identity marks — 2026-08-11)

    /// How big a round identity mark draws: a person's avatar, a wallet's
    /// identicon, or the app icon standing in for one when there is no
    /// picture. Four tiers, because a face's size is decided by WHAT IT SITS
    /// BESIDE, not by taste.
    ///
    /// **Why this exists.** These were 16 different literals across 47 call
    /// sites (14·16·18·20·22·24·26·28·32·36·38·40·50·52·56·60), every one
    /// spelled at its own call site with no shared ramp — so two shelves doing
    /// the identical job disagreed (social's roster at 52, the wallet setup
    /// roster at 60) and two picker lists disagreed (32 and 36). That is drift,
    /// not hierarchy: nobody chose it, it accumulated one screen at a time.
    /// Asked directly whether every avatar should just be ONE size (user,
    /// 2026-08-11, "why not the same size, it would make the app more
    /// cohesive"), the answer is no for one concrete reason — see `shelf`.
    ///
    /// **Cohesion comes from a small shared ramp, not from one value.** This is
    /// the type ramp's own method (`label15`/`subhead15` are not one size
    /// either), applied to the other thing this app draws constantly.
    ///
    /// Deliberately NOT in this ramp: the source strip's chip metrics
    /// (`SourceChips.iconSize`) and the Sources Tray's, which are sized by
    /// their own grid rather than by adjacent text, and are already named
    /// constants of their own.
    enum Face {
        /// Inside a pill, or beside dense inline text — a mark, not a portrait.
        static let badge: CGFloat = 20
        /// A row's leading identity, sized to its two-line title+meta block.
        /// A face here is never the tap target; the whole row is.
        /// Now the row lead is the face button's size too: ONE
        /// circle size for every mark and face (user: "why not make the row be
        /// same size as the fab?"), with the row given room to breathe.
        ///
        /// **30 now** (user: "the rows could use smaller icons so
        /// they have more room and more rows could fit … i'd like them all to
        /// be one size … the 30 seems good"): every row, the tray and the
        /// account list wear one size; the face button keeps `seat`, a
        /// control and not a list icon.
        static let row: CGFloat = 30
        /// The optical size a full-bleed CIRCLE draws at inside the `row`
        /// SEAT (2026-08-13, user: the feed's leaders read unevenly sized).
        /// They were already one frame — the unevenness is optics: a circle
        /// at 26 covers ~79% of the 26pt squircle beside it, so every avatar
        /// sat visually lighter than the marks in its own column. Standard
        /// optical compensation: the circle draws at 28, CENTERED IN a
        /// `row`-sized frame, so the layout seat — and the row rhythm every
        /// shaped row shares — is untouched. Use it ONLY where a circle
        /// stands in a MIXED column beside squircle marks (the feed rows);
        /// an all-circle line (a venue switcher, a sheet head) has no weight
        /// mismatch to correct and stays on `row`.
        static let rowCircle: CGFloat = row
        /// A list or picker you tap through — bigger than a feed row because
        /// choosing between people is the screen's whole job.
        static let list: CGFloat = row
        /// A Transactions row's one round mark (owner, 2026-12-15). It stood
        /// at 40, over a row's; **every list wears one circle now (owner,
        /// 2026-12-21: "All 30")**, as Messages never varies the face in a list.
        static let ledger: CGFloat = row
        /// A horizontal face shelf, a profile head, a sheet's stage — every
        /// circle that stands on its own, at the face button's size (user: "it would look cohesive when you are scrolling"). It
        /// was 56; the app's standalone circles are now ONE size, `seat`,
        /// and only a circle beside a row's words is smaller (`row`).
        ///
        /// **This tier is why one universal size cannot work.** A face here is
        /// itself the tap target, so it is floored by the 44pt minimum touch
        /// target; a face at `row` sits beside 13pt text and at 44+ would stand
        /// three times the height of the words it belongs to and outshout them.
        /// One value would either break every row or break every tap.
        static let shelf: CGFloat = seat
        /// The face's own seat — the dock's face button at rest — and every
        /// button in the rooms tray, which stands at the face's size so the
        /// tray has two sizes and nothing between. It equals
        /// `DSDock.chipMark(minimized: false)`, which `dock-selftest.sh` pins
        /// as a literal. The dock's own seat stands larger now
        /// (`DSDock.agentSize`), so a 46pt face under it never matches it.
        static let seat: CGFloat = 46
        /// A sheet whose whole SUBJECT is the identity — the address card
        /// (2026-08-21). One rung above `shelf` because a shelf face
        /// is one of several and this one is alone on the screen with its own
        /// name under it; a face that leads a profile at the same size as a
        /// face in a row of five reads as a list that lost its list.
        static let profile: CGFloat = 76
        /// A thing sheet's head, centred: Apple Wallet's transaction face.
        static let sheet: CGFloat = 64
        /// A money sheet's art: the face as Apple Music's cover,
        /// the one thing on the sheet drawn large.
        static let art: CGFloat = 120
        /// The rooms tray's discs: the touch floor, because each
        /// is its own door and a row holds four. Between `row` and `seat`,
        /// and smaller than the face button above them.
        static let tray: CGFloat = Hit.min
    }

    /// The touch-target floor, as a token so a control can't drift under it
    /// (2026-08-13, the accessibility sweep).
    ///
    /// **Why a token and not a remembered number.** The rule was already
    /// written down in three places — `Face.shelf`'s own comment ("floored by
    /// the 44pt minimum touch target"), `AgentBar`'s satellite glyph ("the
    /// TARGET does not [step down] — it stays the full 44pt circle below"), and
    /// the catalogue door's 2026-07-26 lesson ("a `.frame()` around a small
    /// symbol leaves everything but its centre falling through") — and ten
    /// controls shipped under it anyway. Every one of them is INVISIBLE as a
    /// defect: the glyph draws at exactly the size it was asked to, the button
    /// works on the first try for anyone who aims well, and the miss lands on
    /// whoever aims least well. That is the same shape as every other rule in
    /// this repo that had to become a script.
    ///
    /// 44 is Apple's HIG floor, not a taste. Use `dsTapTarget()` rather than
    /// spelling a frame — it keeps the DRAWN size and grows only the target,
    /// which is the distinction the sites that regressed all got wrong.
    enum Hit {
        static let min: CGFloat = 44
    }

    /// How big an APP's own brand mark draws (`BridgeIcon`) — the catalog
    /// squircle standing for a source, a bridge, a venue. `Face` is the ramp for
    /// a PERSON; this is the ramp for a THING WITH A LOGO, and they are separate
    /// because they answer to different neighbours: a face is sized by the text
    /// beside it, a mark is sized by whether it is identifying a row, a card, or
    /// a whole screen.
    ///
    /// **Why this exists.** `BridgeIcon` was called at 14 different literal
    /// sizes (12·14·16·18·20·26·28·32·34·38·44·48·54·60·64·72) across ~40 sites,
    /// the same accumulation `Face` was pulled out of on 2026-08-11. Two
    /// findings made it worth doing rather than merely tidy:
    ///
    /// - `ShapedRows.TokenRow` drew its thumbnail at `Face.list` (36) and its
    ///   fallback mark at 38 **in the same `HStack`**, so a row's leading square
    ///   changed size depending on whether the art had loaded. Two points do not
    ///   separate, they wobble — the `rowTitle17` lesson (Typography.swift), in
    ///   a new place.
    /// - A bridge's setup header drew at 60 and its CONNECTED header at 54 —
    ///   the same screen, two states, two sizes.
    ///
    /// **The first three rungs are `Face`'s own values, deliberately.** In a row
    /// the mark and the face are interchangeable — `BridgeIcon` is already what
    /// stands in when a person has no picture — so they must not disagree, and
    /// spelling them as `Face.badge`/`.row`/`.list` makes that structural rather
    /// than a coincidence anyone could edit away.
    ///
    /// Deliberately NOT in this ramp: `SourceChips.iconSize` and the Sources
    /// Tray's (sized by their own grid — `Face`'s own carve-out), and
    /// `ShapedRows.sourceBadgeView`'s 12pt mark, which is sized by the 17pt well
    /// it overlays rather than by anything beside it.
    enum Mark {
        /// Inside a meta line — a mark against caption text, never taller than
        /// the line it sits in.
        static let inline: CGFloat = 14
        /// Beside dense inline text, or as a card's venue badge.
        static let badge: CGFloat = Face.badge
        /// A row's leading identity, sized to its title+meta block.
        static let row: CGFloat = Face.row
        /// A taller band row or a service list you read down — and the size a
        /// row's thumbnail already uses, so a mark and a picture in the same
        /// slot are the same square.
        static let list: CGFloat = Face.list
        /// A catalog cell or card where the mark IS the item's identity, not a
        /// label on it.
        static let tile: CGFloat = Face.seat
        /// A screen's own head — a product page, a setup or connected header.
        /// One rung, so the page you connect from and the page you connect on
        /// introduce themselves at the same size.
        static let hero: CGFloat = 60
    }

    // MARK: - Receipt pour  (2026-08-12; INK since 2026-08-29)

    /// **THE POUR IS INK NOW — `pourInk` below is what every paper pours, and
    /// this palette no longer reaches one** (user ruling, 2026-08-29: *"i am
    /// wondering if the app would be cleaner if we made them ink … so we can
    /// keep the shape and pour, but not have colors like blue"*, then, of the
    /// three cards proposed as exceptions: *"i don't think any of those you
    /// said keep its color need to keep color"*).
    ///
    /// Kept, not deleted, and the distinction is the whole of why this doc
    /// survives: `MoneyReceipt.Hue` is still COMPUTED — `MoneyReceiptSource`
    /// still decides that a Railgun unshield is a `.shield` and an ether.fi
    /// swipe is a `.card`, and `money-receipt-selftest.sh` still proves it
    /// nine ways. What changed is that no view PAINTS with the answer. Ripping
    /// the enum out would delete a working classification, its harness and its
    /// reasoning to save a switch nobody renders; leaving it standing costs a
    /// function and keeps the day this is reversed a one-line day.
    ///
    /// Its ONE live caller is `DSStamp.shielded`, which takes `.shield` as the
    /// stamp's INK — a word, not a wash. That is deliberately outside this
    /// ruling: the ruling is about colour poured BEHIND content, and a stamp
    /// is the content. Nothing else may call it.
    ///
    /// The original reasoning, kept because it is what the ink ruling
    /// overturned rather than contradicted — the pour encoded identity, and
    /// identity is exactly the thing the disc directly above it already says
    /// at full strength:
    ///
    /// **It encodes identity, with ONE named exception.** Every case but
    /// `.risk` is a place, never gain, loss, size or plain urgency — those
    /// stay on the amount's tone and the stamp, the same division `pourHue`
    /// already keeps on a scoped wallet room. And it is deliberately below
    /// the tint's weight: the pour is a wash the eye reads as place, not a
    /// fill the eye reads as a control.
    ///
    /// `.risk` breaks that on purpose (`MoneyReceipt.generic`'s `hue: risk ?
    /// .risk : hue`): an open position already near liquidation OVERRIDES
    /// its source's identity with `DS.attention`, because a receipt for money
    /// that might disappear needs to say so louder than it says whose it is —
    /// the one place this card agrees urgency outranks place. Audited
    /// 2026-08-24 rather than silently generalized to more cases: it is a
    /// single hand-picked exception, not a second axis the enum quietly
    /// grew.
    ///
    /// `neutral` is a real answer, not a fallback for laziness. Apple Card has
    /// no brand colour to borrow, and inventing one is exactly the lie
    /// `AssetMark` refuses one level up when it gives an unknown name a grey
    /// monogram rather than a hashed hue.
    ///
    /// Lives here rather than in the view because §8 is law: components hold
    /// zero raw hex.
    static func receiptPour(_ hue: MoneyReceipt.Hue) -> Color {
        switch hue {
        case .wallet:  return Color.adaptive(dark: "#7c3aed", light: "#7c3aed")
        case .bitcoin: return Color.adaptive(dark: "#f7931a", light: "#f7931a")
        case .shield:  return Color.adaptive(dark: "#8b7bd8", light: "#8b7bd8")
        case .safe:    return Color.adaptive(dark: "#12ff80", light: "#0a7f45")
        case .peer:    return Color.adaptive(dark: "#5b8cff", light: "#2f5fd4")
        case .railgun: return Color.adaptive(dark: "#7c8794", light: "#5b6672")
        case .card:    return Color.adaptive(dark: "#3e8f70", light: "#2f6f56")
        case .risk:    return DS.attention
        case .neutral: return DS.neutralBadge
        }
    }

    /// **THE POUR, AND THERE IS ONLY ONE** (2026-08-29) — the neutral that
    /// replaced every hue above, on the money receipt, on all seven
    /// sheet heads, on the price card and on the two page washes.
    ///
    /// **The alpha is baked into the colour on purpose.** Every previous pour
    /// took a `ColorScheme` and picked a number, which is what made
    /// `receiptPourOpacity` a shared dial four unrelated views had to remember
    /// to reach for — and `Color.adaptive` already answers the same question
    /// one layer down, in the place the rest of this file answers it. So the
    /// gradient is `pourInk` → `pourInk.opacity(0)` and no view needs the
    /// environment at all.
    ///
    /// **Why a lift in dark and a shade in light, rather than one ink.** The
    /// pour's job is to give the paper a TOP — the thing that stops a card
    /// reading as text on a page ("a jumble of text"). Light falls from
    /// above, so on a dark paper that is white arriving and on a white paper
    /// it is shadow; pouring black onto `#1a1a1c` would have drawn the top of
    /// the card as a hole, which is the retired crown pour's own reason for
    /// refusing to pour black in the light theme (the crown pour's `Ink` case) read in
    /// the mirror.
    ///
    /// **Measured against what it replaces**: a saturated hue at 0.20 and a
    /// neutral at 0.20 are not the same loudness — chroma carries most of the
    /// old pour's weight — so matching the number would have swapped a colour
    /// for a grey BAND. `0x14` (0.078) is where the lift still reads as the
    /// paper having a top and stops reading as a header.
    static let pourInk = Color.adaptive(dark: "#ffffff14", light: "#0000000d")

    // MARK: - Radii

    enum Radius {
        /// What you hold or are told: a card, a bubble, a tile, a plate.
        /// One corner, so a card and the bubble under it turn alike.
        static let card: CGFloat = 22
        /// What stands inside a card or a bubble: a picture, a well, a small
        /// control. Smaller, so it sits inside the card's own turn.
        static let inner: CGFloat = 12
        /// A sheet surface drawn by hand. A presented sheet takes the
        /// system's corner (`presentedSheet`).
        static let sheet: CGFloat = 22
        static let pill: CGFloat = 9999
        /// A bar, a swatch or a pin drawn inside a figure.
        static let mark: CGFloat = 3
        /// A floating glass panel over content (a viewer's controls, a page's foot).
        static let glass: CGFloat = 26
        /// App-icon squircle ratio — brief §8: 22.37%.
        static let appIconRatio: CGFloat = 0.2237
        static func appIcon(_ size: CGFloat) -> CGFloat { size * appIconRatio }

        /// What a PRESENTED sheet pins its top corner to — and on iOS 26,
        /// deliberately NOTHING (2026-08-20).
        ///
        /// **This does not amend §8's "sheets 16".** That law is about a sheet
        /// SURFACE WE DRAW — `dsSheetSurface`, `DSTray`, every tray and card
        /// that paints its own corner — and it is untouched: `sheet` above is
        /// unchanged and every drawn caller still reads it. This token governs
        /// only the corner UIKit draws for us on a presented sheet, which §8
        /// predates by two years and never had an opinion about.
        ///
        /// **Why nil is the right value on 26.** The display's own corner is
        /// ~55pt, and iOS 26 draws a presented sheet concentric with it — the
        /// sheet reads as a layer OF the device. A 16pt corner inside a 55pt
        /// one is not a smaller version of the same curve, it is a different
        /// curve: the margin between the two arcs swells through the bend, and
        /// the sheet reads as a card taped over the screen rather than as part
        /// of it. It is the most-opened surface in the app, so it is also the
        /// most-seen instance of that mismatch.
        ///
        /// Below 26 the system corner is the old fixed one, which the sheet
        /// token was chosen against in the first place — so the pin stays and
        /// nothing about those devices changes.
        ///
        /// A token rather than an `if #available` at each call site, because §8
        /// is law on that point too ("every value routes through a token") and
        /// three hand-spelled availability checks is how three sheets end up
        /// disagreeing about their own corner.
        static var presentedSheet: CGFloat? {
            if #available(iOS 26.0, *) { return nil }
            return sheet
        }

        /// The radius a rounded thing takes when it sits INSIDE another rounded
        /// thing — `parent − inset`, floored (2026-08-20).
        ///
        /// **Concentric, because a constant margin is the whole claim.** Two
        /// rounded rectangles nested with an even inset only LOOK evenly inset
        /// if their corners share a centre. Give the child the parent's own
        /// radius and its arc orbits wider than the gap allows, so the margin
        /// visibly swells through the corner and the pair reads as two boxes
        /// that happen to overlap. Subtract the inset and the two arcs stay
        /// parallel the whole way round.
        ///
        /// **The app already believed this; it just never said so.** The
        /// wallet's range control spelled the arithmetic inline before this
        /// existed — a 10pt track with 3pt of padding and a literal 7pt segment
        /// inside it, correct and with nothing tying the 7 to the 10 it was
        /// derived from. Naming it is what keeps the next site from guessing.
        ///
        /// **It is the app's ONLY nested pair, and that is the design working
        /// rather than a gap.** Every other rounded-inside-rounded candidate
        /// turned out to be a standalone control sitting on a page or in a List
        /// section (`AppsScreen`'s search field, `FollowImportSheet`'s filter) — no rounded parent, so no concentric
        /// correction to make. §8's no-line rule is why: the app separates
        /// depth by TONE, so content sits directly on a card instead of inside
        /// a second box drawn on it. Expect this helper to stay rare.
        ///
        /// **Deliberately NOT applied as a sweep.** The ~39 raw radius literals
        /// elsewhere in `Screens/`/`GenUI/` are almost entirely 1–7pt graphical
        /// primitives — chart bars, progress caps, sparkline ends — which are
        /// drawing values rather than nested containers, plus a handful of
        /// component radii with written reasons of their own (`PhotoViewer`'s
        /// 18, `Composer`'s 26). Rewriting those through this helper would
        /// dress up unrelated numbers as a nesting relationship they do not
        /// have. This exists for real nesting and nothing else.
        ///
        /// The floor is 4: below it a "rounded" corner is visually square, and
        /// a child inset further than its parent's radius would otherwise ask
        /// for a negative one.
        static func nested(parent: CGFloat, inset: CGFloat) -> CGFloat {
            max(4, parent - inset)
        }
    }

    // MARK: - Motion  — ~250ms, one animation per moment

    /// SPRINGS since 2026-08-04 (the microanimation pass): the original
    /// `timingCurve(0.32, 0.72, 0, 1)` — the prototype's `--ds-ease` — was a
    /// fixed-duration curve, which a second transaction mid-flight RESTARTS
    /// rather than retargets. A spring keeps its velocity when interrupted,
    /// so a chip tapped mid-slide or a chrome fold reversed halfway feels
    /// continuous instead of snapping to a new start. `duration:`/`bounce:`
    /// are tuned to read the same as the old curve at rest (fast out, soft
    /// landing, no visible overshoot at bounce 0.15) — this is a feel change
    /// only under interruption, by design. `ChartEntrance` stays its own
    /// vocabulary on purpose (its doc explains the two-cadence ruling).
    enum Motion {
        static let duration: Double = 0.25
        /// The app-wide transition spring (was the prototype's `--ds-ease`).
        static let standard = Animation.spring(duration: duration, bounce: 0.15)
        /// A travel that arrives and stops: the dock's selection
        /// fill and ring move on this, critically damped, because a selection
        /// that overshoots its tile and settles back reads as a miss. Reach
        /// for it for any INDICATOR that names a position; keep `standard`
        /// for things that appear or grow.
        static let glide = Animation.spring(duration: 0.28, bounce: 0)
        /// The dock's folder springing up out of its chip (2026-09-05) —
        /// livelier than `standard`, because the overshoot IS the personality.
        static let folder = Animation.spring(duration: 0.42, bounce: 0.32)
        /// How long `handOver` takes. What takes the place waits this long
        /// (the foot's next word, the Ready paper after the keys), so the two
        /// are never drawn together.
        static let handOverTime: Double = 0.12
        /// One thing letting go to what is already under it, a held picture
        /// (`MoveStage`) or a pick (`GlassPick`): quick, so the two never
        /// read as both.
        static let handOver = Animation.easeOut(duration: handOverTime)
        /// Press feedback — faster and livelier than a transition, because a
        /// finger is on the glass and the response has to feel attached to
        /// it. One token so every pressed control dips on the same clock.
        static let press = Animation.spring(duration: 0.2, bounce: 0.4)
        /// A disc TURNING OVER (the lead cycle). Not a spring: a
        /// spring is front-loaded, so on `standard` the 180° turn of a 26pt
        /// mark crossed its edge in TWO FRAMES at 30Hz and read as a swap,
        /// and on a 0.5s no-bounce spring still in four to six (recorded
        /// 2026-09-24, user: "so fast and kind of glitchy"). A coin turns
        /// slowest at its faces and fastest edge-on, which is an ease-in-out;
        /// no bounce, because an overshoot past the edge shows the wrong face
        /// for a frame. Reach for it for anything that turns over.
        static let turnDuration: Double = 0.6
        static let turn = Animation.easeInOut(duration: turnDuration)
        /// Paper feeding up a line (`MoveSlip`, Home's figure as money lands).
        static let slip = Animation.spring(duration: 0.42, bounce: 0.1)
        /// When a receipt's three lines are felt as its paper feeds up on
        /// `slip`, in seconds from its start (`MovePaperFeed`).
        static let slipTicks: [Double] = [0.04, 0.16, 0.28]
        /// Paper picked up off the page as its move is committed
        /// (`MovePaperHeld`): short and lively, as a hand takes it.
        static let lift = Animation.spring(duration: 0.26, bounce: 0.3)
        /// Paper put away in a pocket: slow to leave the hand, then gone.
        static let tuck = Animation.easeIn(duration: 0.38)
        /// How long a thing takes out of a row on Home or into one: a page
        /// opening from its row and closing onto it (`PageGrow`, a spring that
        /// arrives and stops, run by Core Animation), and the foot's bar.
        static let rowTrip: Double = 0.32
        /// The foot's bar leaving, into the row that takes its news or off the
        /// edge: slow to let go, then gone.
        static let sink = Animation.easeIn(duration: rowTrip)
        /// A stamp or a tick coming down on it.
        static let stamp = Animation.spring(duration: 0.3, bounce: 0.4)
        /// A highlight letting go, once it has been seen.
        static let fade = Animation.easeOut(duration: 0.5)
        /// A chart's line or a figure drawing itself in (`ChartEntrance.wipe`).
        static let draw = Animation.easeOut(duration: ChartEntrance.wipe)
        /// One thing giving way to the next in place: a list swapped under a
        /// chip, a veil lifting, a row's mark crossing over, a thing leaving
        /// ahead of the next, a level following a live reading.
        static let swap = Animation.easeOut(duration: 0.2)
        /// A card opening, or dealt: it has weight, so slower than a row, and
        /// with no bounce, since it stops at its own full height.
        static let deal = Animation.smooth(duration: 0.42)
        /// A card turned over in the hand (Receive): quicker than a disc's
        /// `turn`, since it answers a key.
        static let cardTurnDuration: Double = 0.42
        /// Its first half, off the face to the edge, quickening.
        static let cardTurnOut = Animation.easeIn(duration: cardTurnDuration / 2)
        /// Its second half, the other face round from the edge, slowing. With
        /// `cardTurnOut` the turn is slowest at its faces and never passes edge-on.
        static let cardTurnIn = Animation.easeOut(duration: cardTurnDuration / 2)
        /// How long after the card over it each card of a stack starts to turn.
        static let cardTurnStep: Double = 0.04
        /// A card's words changing as its colour does (a pick of Home's views):
        /// out by the middle, the next ones in from it, so linear.
        static let wordsSwap = Animation.linear(duration: 0.2)
        /// How long a card stays down under what landed on it: down on
        /// `press`, back on `stamp`.
        static let giveHold: Double = 0.13
        /// One frame: what is replaced where it stood.
        static let gone = Animation.linear(duration: 0.01)
        /// A glyph swelling and settling to say it is there (Home's + hint).
        static let pulse = Animation.easeInOut(duration: 0.45)
        /// Something waiting, breathing until it is done. Repeats; stop it
        /// by animating the value back with `nil`.
        static let breathe = Animation.easeInOut(duration: 0.85).repeatForever(autoreverses: true)
        /// A fill that runs at the speed of time (a hold, a level, progress).
        static func progress(_ duration: Double) -> Animation { .linear(duration: duration) }
        /// The curve a scroll-driven change follows (`.scrollTransition`):
        /// it tracks the finger, so it neither eases in nor out.
        static let follow: UnitCurve = .linear
        // `tear` WAS HERE and is deleted (2026-09-03). It was the
        // spring the receipt's teeth cut in on when a record settled while
        // somebody was looking at it; the paperless head removed the paper, so there is no
        // edge left to cut. A motion token nothing animates is how a deleted
        // treatment finds its way back, which is why it goes rather than
        // waiting here for a caller.
        //
        // The settle still has a HAPTIC (`MoneyReceiptCard`) and still turns
        // the stamp over. Only the silhouette is gone.
    }
}


/// The press feel for tappable tiles and pills: a soft spring dip, matching
/// iOS's own control feedback (polish 2026-07-07; on `DS.Motion.press` since
/// the 2026-08-04 spring unification).
///
/// **EVERY `Button` WEARS THIS OR `RowPress` (2026-09-28).** A
/// control that is its own shape — a disc, a chip, a face, a kind tile, a
/// pack cell, a slab card — dips here; a control the width of its column, or
/// a bare word, settles and dims through `RowPress`. `.buttonStyle(.plain)`
/// on a Button is an instant dim with no motion, and 196 of them stood in
/// the rooms until that pass; `ds-template-audit.py` check D fails one now.
struct PressSpring: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(DS.Motion.press, value: configuration.isPressed)
    }
}

/// The press feel for a PHOTOGRAPH (2026-08-14): the picture LIFTS
/// under the finger — up a touch, a soft shadow — the Photos-app register,
/// where every other tile in the app dips. A picture is a thing you pick up;
/// a control is a thing you push. Same one press clock (`DS.Motion.press`).
/// The shadow rides `DS.cardShadow` so it belongs to both themes.
struct PressLift: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 1.04 : 1)
            .shadow(color: DS.cardShadow.opacity(configuration.isPressed ? 1 : 0),
                    radius: configuration.isPressed ? 10 : 0,
                    y: configuration.isPressed ? 4 : 0)
            .animation(DS.Motion.press, value: configuration.isPressed)
    }
}

/// The press feel for a FEED ROW (2026-08-04). Rows can't use `PressSpring`'s
/// 0.96 dip: their card slab is a `listRowBackground`, which a ButtonStyle
/// can't reach, so a visible scale would shrink the content inside a
/// full-size slab. Instead: a near-imperceptible settle plus a dim — the
/// UIKit cell-highlight grammar, sprung. Shared here (not in FeedScreen) so
/// any future list of bare rows presses the same way.
///
/// It is now the press of every row-shaped Button in the app —
/// door rows, push rows, the devnets' account and move rows, a room head's
/// lines, a sheet's eyebrow, a text link — and the reason is the one above:
/// a full-width row dipping 4% reads as a tile, and a row is not a tile.
struct RowPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        RowPressBody(label: configuration.label, pressed: configuration.isPressed)
    }
}

/// **A PRESS INSIDE A BUBBLE IS A PILL (owner, 2026-12-10, canvas "Bubbles:
/// refine and delight", 8).** On a section's bubble a pressed row lights an
/// inner pill, its corners inset from the bubble's, instead of dimming: a
/// full-width flash would bleed to the bubble's edge. A row whose lead is
/// drawn outside its button (Home's grouped rows) says how far the pill
/// reaches back through `rowPressReach`. Anywhere else the dim stands.
private struct RowPressBody<Label: View>: View {
    let label: Label
    let pressed: Bool
    @Environment(\.feedSectionPanel) private var inPanel
    @Environment(\.feedSectionPanelFilled) private var filled
    @Environment(\.rowPressReach) private var reach
    @Environment(\.rowPressGlows) private var glows
    @Environment(\.cardInk) private var glowInk
    /// Lit from the touch, and for a moment after a quick tap lifts.
    @State private var lit = false

    var body: some View {
        if glows { glow } else { row }
    }

    /// **HOME SAYS IT OPENS WHEN TOUCHED (2026-12-16).** With no chevrons the
    /// press is the one sign, so what is pressed lights whole, the same for a
    /// row, a figure and a word. A tap is over before a spring is seen: the
    /// light comes at once and leaves slowly.
    private var glow: some View {
        label
            .background {
                RoundedRectangle(cornerRadius: DS.Space.s4, style: .continuous)
                    .fill(glowInk?.opacity(0.12) ?? DSBubble.lifted)
                    .padding(.horizontal, -DS.Space.s2)
                    .opacity(lit ? 1 : 0)
            }
            .onChange(of: pressed) { _, down in
                if down {
                    withAnimation(.easeOut(duration: 0.06)) { lit = true }
                } else {
                    withAnimation(.easeOut(duration: 0.3).delay(0.1)) { lit = false }
                }
            }
    }

    private var row: some View {
        let pill = inPanel && filled
        return label
            .background {
                if pill {
                    RoundedRectangle(cornerRadius: DSBubble.radius - DS.Space.s2, style: .continuous)
                        .fill(DSBubble.lifted)
                        .padding(.leading, -(reach + DS.Space.s2))
                        .padding(.trailing, -DS.Space.s2)
                        .padding(.vertical, -DS.Space.s1)
                        .opacity(pressed ? 1 : 0)
                }
            }
            .scaleEffect(!pill && pressed ? 0.99 : 1)
            .opacity(!pill && pressed ? 0.75 : 1)
            .animation(DS.Motion.press, value: pressed)
    }
}

extension EnvironmentValues {
    /// How far a row's press pill reaches back past its button, over a lead
    /// drawn beside it.
    @Entry var rowPressReach: CGFloat = 0
    /// A press lights the whole of what it is on (Home's cards and doors).
    @Entry var rowPressGlows = false
    /// The one ink on a card filled with a brand's colour, which `cardInk`
    /// words and a press there take; nil on the app's own surfaces.
    @Entry var cardInk: Color?
    /// The card is the app's own grey, so a status word on it keeps its ink.
    @Entry var cardKeepsStatus = false
}

/// **WORDS ON A CARD TAKE THE CARD'S INK.** Quiet words are the card's ink
/// at 80% and the rest its whole ink. On a place's colour (the receipt while
/// money is made private) that is every word: the app's amber and red are
/// tuned for its own surfaces, and read at 3.7:1 on Tacit's orange. On a
/// card's own grey a status word keeps its ink (`cardKeepsStatus`), since
/// "Waiting" in white said nothing was waiting.
private struct CardInked: ViewModifier {
    let ink: Color
    @Environment(\.self) private var here

    func body(content: Content) -> some View {
        content.foregroundStyle(here.cardInk.map { card in
            let own = ink.resolve(in: here)
            if own == DS.textSecondary.resolve(in: here) { return card.opacity(0.8) }
            if here.cardKeepsStatus, [DS.attentionInk, DS.destructiveInk, DS.confirmInk].contains(where: { $0.resolve(in: here) == own }) {
                return ink
            }
            return card
        } ?? ink)
    }
}

extension View {
    /// `ink`, or on a brand's card the ink that reads there.
    func cardInked(_ ink: Color) -> some View { modifier(CardInked(ink: ink)) }
}
