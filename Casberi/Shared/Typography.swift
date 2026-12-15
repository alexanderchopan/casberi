import SwiftUI

/// The type ramp — **FIVE SIZES, ONE FAMILY** (prd §532, 2026-08-29).
///
/// ## What changed and why
///
/// This file used to carry sixteen distinct point sizes (9 · 10 · 11 · 12 · 13
/// · 14 · 16 · 18 · 20 · 22 · 24 · 28 · 34 · 40 · 48 · 148), and **1,562 of the
/// app's ~1,900 `dsText` calls sat in five rungs spanning 11–18pt** — steps of
/// one and two points, which is 8–14% and therefore below the threshold where a
/// size step reads as RANK. It reads as wobble instead, which this file's own
/// `rowTitle17` note already said in as many words ("17 and 18 don't separate,
/// they wobble") and then never generalised: `label11` shipped one point under
/// `label12` for months, in the same rows.
///
/// The ramp is now the usual five, at a ratio of about 1.5 throughout:
///
///     12  caption   metadata, chips, tags, timestamps
///     17  body      running text, row titles (semibold), a row's figure (bold)
///     24  title     a card's name
///     40  head      the one head on a tray, a sheet or a room
///     64  crown     money, one per surface (§506)
///
/// Steps: 1.42 · 1.41 · 1.67 · 1.60. The span from caption to crown is 5.3×,
/// against roughly 4.4× before — **further apart AND fewer**, which is the whole
/// move. Hierarchy that used to be attempted with a point or two of size is
/// carried by the three ink tiers (`DS.textPrimary`/`Secondary`/`Tertiary`) and
/// by weight, which is a bigger vocabulary than the sizes ever were: five sizes
/// × three tiers × four weights.
///
/// **The crown had to move 48 → 64.** Left at 48 it sits 1.2× from a 40pt head
/// — the same crowding this pass exists to delete, relocated to the top of the
/// ramp. At 64 the biggest number in the app is unmistakably the biggest thing
/// in the app, and §506's "one crown per surface" gets easier to hold.
///
/// ## The family
///
/// **Figtree, which was already the brand** — `website/styles.css` has embedded
/// it as a variable TTF and set the whole site in it since the site existed,
/// while the app ran on SF. The marketing surface and the product disagreed
/// about what the brand looks like, and the product was the one that was wrong.
/// The five static weights in `Shared/Fonts/` are instanced from **that same
/// file**, so the app and the site are byte-identical rather than merely
/// similar.
///
/// It is OFL-licensed (free commercially, embeddable, the font itself may not
/// be resold), 200KB for five weights, and it carries `tnum` — tabular figures,
/// which a money app cannot do without and which `dsTabularDigits` needs.
///
/// `Shared/` is synchronized into all three targets, so the app, the share
/// extension and the widgets all carry the font and all read this file. Each
/// registers it in its own `Info.plist` under `UIAppFonts`; an extension does
/// not inherit the host app's registration.
///
/// **`rounded` is gone.** SF Rounded was the display face and SF Pro Text the
/// functional one (the 2026-07-09 rule); with one family there is no second
/// face to switch to, which is what prd §190 ("we have different fonts", fixed
/// with ONE font) was reaching for. `monospaced` survives and still resolves to
/// SF Mono — Figtree has no monospaced cut, and a mono rung is a second FAMILY
/// on purpose, for log lines and device codes.
///
/// **It fails safe.** `Font.custom` falls back to the system face if
/// registration ever fails, so a broken bundle is plain-looking, never blank.
///
/// ## Dynamic Type
///
/// Unchanged in shape: every style scales via `UIFontMetrics` against its
/// nearest system text style, and the scaled result is handed to
/// `Font.custom(_:fixedSize:)` — `fixedSize` precisely BECAUSE the scaling has
/// already happened here, where `size:` would scale it a second time.
///
/// **Accessibility Bold Text is not free with a custom family.** SF answers
/// `legibilityWeight` by itself; Figtree does not, so the modifier maps the
/// weight up a step when the setting is on. Without that mapping the setting
/// silently does nothing, which is the dead-control class §83 bans.
struct DSTextStyle {
    /// One step up for a row's own sizes (`dsLargerRows`): 12→15, 15→17,
    /// 17→20. Headings and figures are left as they are.
    var larger: DSTextStyle {
        func up(_ size: CGFloat, _ lineHeight: CGFloat, _ relative: UIFont.TextStyle) -> DSTextStyle {
            DSTextStyle(size: size, weight: weight, tracking: tracking, lineHeight: lineHeight,
                        relative: relative, monospaced: monospaced, macScales: macScales)
        }
        switch size {
        case 12: return up(15, 20, .subheadline)
        case 15: return up(17, 22, .body)
        case 17: return up(20, 25, .title3)
        default: return self
        }
    }

    let size: CGFloat
    let weight: Font.Weight
    let tracking: CGFloat
    let lineHeight: CGFloat
    /// Anchor for Dynamic Type scaling.
    var relative: UIFont.TextStyle = .body
    /// SF Mono rather than the brand family — log lines, device codes, the one
    /// place character grouping matters more than the brand does.
    var monospaced = false

    /// Does this rung take the Mac's point scale? True for everything the APP
    /// draws; false for the `widget*` rungs, which draw into WidgetKit tiles
    /// whose point dimensions are identical on both platforms — shrinking text
    /// inside a fixed tile is not density, it is a smaller tile's worth of
    /// words in a tile that did not get smaller. Enforced by
    /// `scripts/design-ramp-audit.py`, so a new widget rung cannot forget it.
    var macScales = true

    /// The Mac's own point scale (prd §631).
    ///
    /// `TARGETED_DEVICE_FAMILY` includes family 6 (Optimized for Mac), so a
    /// point here is an AppKit point at 1:1 — the app's 17pt reading band
    /// renders at a true 17 beside a system whose own list text is 13. That
    /// gap is the single largest remaining "stretched iPad app" tell, and it
    /// is the same lever `DS.Space` already pulled once for the AIR between
    /// things (2026-07-28, 15–20% tighter): one global multiplier, so every
    /// proportion in the ramp survives intact rather than rungs being
    /// re-judged one at a time.
    ///
    /// **0.88, not 0.76.** Matching macOS's 13pt body exactly would undo prd
    /// §211, which raised this app's reading band deliberately and for
    /// reasons that do not change with the platform. 0.88 takes 17→15,
    /// 24→21, 40→35, 64→56 and 12→11 — denser than a phone, still larger
    /// than the system, which is where a reading app belongs.
    ///
    /// **It cannot clip, and that is why it is safe unseen.** Several
    /// components in this app pin literal frame heights; text getting SMALLER
    /// inside a fixed frame leaves air, where text getting bigger would cut.
    /// The direction of this change is the forgiving one.
    ///
    /// `dsGlyph` takes the same factor (see below) — a glyph that held its
    /// size while its label shrank would break the icon↔label pairing §359's
    /// ramp exists to hold.
    ///
    /// **0.76 since prd §1406 (2026-10-18), measured against Mail and Notes
    /// at the default window:** the Feed's title drew at 30pt and a row at
    /// 15pt; Mail's and Notes' column titles sit at 24–26 and their rows at
    /// the system's 13. 0.76 takes 34→26 and 17→13 — the lowest the lever
    /// goes without the rows undershooting the system, which is the line the
    /// paragraph above drew. 0.72 would put the title at 24 exactly and the
    /// rows at 12, under it.
    static let macScale: CGFloat = 0.76

    /// **NOTHING DRAWS UNDER 11pt ON THE MAC (prd §1742).** 0.76 was chosen
    /// for the title and the rows (34→26, 17→13) and took the 12pt rungs to
    /// 9: the app's name over every Feed row, every time, the rail's words.
    /// macOS's own smallest label is 10–11pt, and Figtree at 9 beside it read
    /// as fine print. A rung under the floor on the phone keeps its own size.
    static let macFloor: CGFloat = 11

    /// This rung's point size on THIS platform, before Dynamic Type. Rounded
    /// to a whole point: fractional sizes render, but the ramp's own rungs are
    /// integers everywhere else and a half point buys nothing.
    var platformSize: CGFloat {
        #if targetEnvironment(macCatalyst)
        macScales ? Self.macSize(size) : size
        #else
        size
        #endif
    }

    /// A phone size on the Mac: scaled, never under the floor, never over
    /// the phone's own.
    static func macSize(_ size: CGFloat) -> CGFloat {
        min(size, max(macFloor, (size * macScale).rounded()))
    }

    /// The line box, scaled with the size so leading stays proportional.
    var platformLineHeight: CGFloat {
        #if targetEnvironment(macCatalyst)
        macScales ? (lineHeight * Self.macSize(size) / size).rounded() : lineHeight
        #else
        lineHeight
        #endif
    }

    /// SwiftUI `lineSpacing` is additive over the font's intrinsic leading; this
    /// approximates the CSS line-height without measuring UIFont metrics.
    var lineSpacing: CGFloat { max(0, platformLineHeight - platformSize * 1.18) }

    /// The Dynamic-Type-scaled `Font` alone, for call sites that can't use the
    /// `dsText` view modifier — e.g. a segment inside a concatenated `Text`
    /// (`Text + Text`), which requires `Text`'s own `.font(_:)` overload to
    /// stay `Text`-typed rather than erasing to `some View`.
    ///
    /// Deliberately does NOT read `legibilityWeight`: it is a plain computed
    /// property with no view context to read an environment from. A concatenated
    /// segment therefore keeps its ramp weight under Accessibility Bold Text —
    /// stated here rather than discovered later.
    var scaledFont: Font {
        let scaled = UIFontMetrics(forTextStyle: relative).scaledValue(for: platformSize)
        return DSFont.font(size: scaled, weight: weight, monospaced: monospaced)
    }
}

/// The family, and the weight→face table (prd §532).
///
/// **Five faces, resolved BY NAME rather than by trait.** The five statics are
/// instanced with typographic family/subfamily names (name IDs 16/17) so
/// CoreText groups them under one "Figtree" family — which is what lets the
/// app's `.dsText(.x).fontWeight(.y)` idiom keep working at its ~250 call
/// sites. A rung's OWN weight never depends on that grouping: it names the
/// PostScript face outright, so it is exact whatever CoreText decides.
enum DSFont {
    /// PostScript names, as generated into `Shared/Fonts/`.
    static let regular   = "Figtree-Regular"
    static let medium    = "Figtree-Medium"
    static let semibold  = "Figtree-SemiBold"
    static let bold      = "Figtree-Bold"
    static let extraBold = "Figtree-ExtraBold"

    /// Only five weights are shipped, so lighter-than-regular maps to regular
    /// and heavier-than-extrabold maps to extrabold. Nothing in the ramp asks
    /// for either, but a `.fontWeight` override at a call site can.
    static func name(for weight: Font.Weight) -> String {
        switch weight {
        case .ultraLight, .thin, .light: return regular
        case .regular:                   return regular
        case .medium:                    return medium
        case .semibold:                  return semibold
        case .bold:                      return bold
        case .heavy, .black:             return extraBold
        default:                         return regular
        }
    }

    /// One step up the shipped ladder — the Accessibility Bold Text answer.
    static func bolder(_ weight: Font.Weight) -> Font.Weight {
        switch weight {
        case .ultraLight, .thin, .light, .regular: return .medium
        case .medium:                              return .semibold
        case .semibold:                            return .bold
        default:                                   return .heavy
        }
    }

    static func font(size: CGFloat, weight: Font.Weight, monospaced: Bool,
                     yourWords: Bool = false) -> Font {
        if monospaced { return .system(size: size, weight: weight, design: .monospaced) }
        // Words you wrote take Apple's serif, New York, at the rung's size
        // and weight; everything the app brought in stays Figtree.
        if yourWords { return .system(size: size, weight: weight, design: .serif) }
        return .custom(name(for: weight), fixedSize: size)
    }
}

extension DSTextStyle {
    // ============================================================= 64 · CROWN
    /// The one figure that IS the surface — the wallet total, a room's headline
    /// number. **One per card, sheet or room** (§506): the hierarchy this makes
    /// is WITHIN a surface, and you never see two crowns at once, so a second
    /// room having its own flattens nothing while a second on the SAME surface
    /// is the real defect.
    static let price64 = DSTextStyle(size: 64, weight: .heavy, tracking: 0, lineHeight: 64, relative: .largeTitle)
    /// Home's balance on the phone (2026-12-15, was `price52`): the one large
    /// thing on Home. It fills its bubble whatever it has of digits: a short
    /// figure stands at this size, a longer one steps down whole.
    static let price104 = DSTextStyle(size: 104, weight: .heavy, tracking: 0, lineHeight: 104, relative: .largeTitle)
    /// Move's main verbs.
    static let price52 = DSTextStyle(size: 52, weight: .heavy, tracking: 0, lineHeight: 56, relative: .largeTitle)

    // ============================================================== 40 · HEAD
    /// The head of a tray, a sheet or a room — the rung that says WHERE YOU
    /// ARE. Line height is 1.0: a head is one or two words and tight leading is
    /// what makes two lines read as one object rather than as a paragraph.
    /// The day brief's opening sentence takes it too: a lede IS the head of
    /// the document it opens (it was `heading28`, an identical rung under a
    /// second name, until prd §762).
    static let heading40 = DSTextStyle(size: 40, weight: .heavy, tracking: 0, lineHeight: 40, relative: .largeTitle)
    /// Money at head size — a figure that leads a card without being its crown.
    static let price40 = DSTextStyle(size: 40, weight: .heavy, tracking: 0, lineHeight: 40, relative: .largeTitle)
    /// A device-flow user code: the one string on its screen, read aloud off
    /// the glass and typed into another device. Monospaced so the character
    /// groups stay even, and head-sized because it IS the screen.
    static let monoCode40 = DSTextStyle(size: 40, weight: .bold, tracking: 0, lineHeight: 44, relative: .largeTitle, monospaced: true)

    // ============================================================ 34 · SCREEN
    /// A SCREEN'S NAME (prd §915), and nothing else. Apple's large title at
    /// Apple's size: the one rung above a section (`heading24`) and below the
    /// head's statement (`heading40`), so a screen, its sections and its
    /// switcher stand on three rungs instead of one. `DSRoomTitleRow` draws
    /// it.
    static let heading34 = DSTextStyle(size: 34, weight: .bold, tracking: 0, lineHeight: 41, relative: .largeTitle)

    // ============================================================ 32 · SENTENCE
    /// MOVE'S SENTENCE (prd §1888): one quiet paragraph, regular weight, so
    /// it reads as words, not as a heading broken into pieces.
    static let sentence32 = DSTextStyle(size: 32, weight: .regular, tracking: 0, lineHeight: 38, relative: .largeTitle)

    // ============================================================ 28 · LEAD
    /// A room lead's statement when it has room to grow (prd §1006): the
    /// large tier of `FeedLedeCard`'s fit ladder. It was `heading40`, so the
    /// card set its words above the screen's own name (`heading34`) and the
    /// page's hierarchy inverted on every room. Under the screen's name, over
    /// a section's (`heading24`). `heading28` was retired by §762 as a second
    /// name for 40; this is a different size, so the name is free again.
    static let heading28 = DSTextStyle(size: 28, weight: .bold, tracking: 0, lineHeight: 34, relative: .title1)
    /// Money at the lead's size: a Holdings row worth a tenth of its view
    /// (prd §2055). Bold, as every price under 40 is, so a figure never
    /// weighs less than the `price17` rows under it.
    static let price28 = DSTextStyle(size: 28, weight: .bold, tracking: 0, lineHeight: 34, relative: .title1)

    // ============================================================= 24 · TITLE
    /// A section's name, a card's name, and a card's figure beside it: a
    /// number and a name are peers (`stat24` was this rung under a second name, folded in by §2083).
    static let heading24 = DSTextStyle(size: 24, weight: .bold, tracking: 0, lineHeight: 28, relative: .title2)

    // ============================================================== 20 · DAY
    /// The day over a run of rows, in the brand ink (prd §740, §1006). It was
    /// `heading24`, a card's name, so a day over one row outweighed the row;
    /// Apple sets a section over a list a step under the list's title rung.
    /// Every day header, the Calendar room's month title (§999) and the
    /// folded tail's lighter weight (§254) ride it.
    static let heading20 = DSTextStyle(size: 20, weight: .semibold, tracking: 0, lineHeight: 25, relative: .title3)
    /// Money at the day's size: a Holdings row worth a twentieth of its view
    /// (prd §2055). Bold, where `heading20` is semibold: the dollars of a
    /// bigger row never read lighter than a plain row's `price17`.
    static let price20 = DSTextStyle(size: 20, weight: .bold, tracking: 0, lineHeight: 25, relative: .title3)

    // ============================================================== 17 · BODY
    /// Emphasis at the body size — a heading inside running text, a sheet's
    /// field name. NOT a row's title: every row title is `body17` regular
    /// (prd §764), so the one heavy thing in a row is its money (`price17`).
    static let heading17 = DSTextStyle(size: 17, weight: .semibold, tracking: 0, lineHeight: 24, relative: .headline)
    /// Running text. `callout15` was this rung under a second name (it had
    /// been 16, two points under body, which read as inconsistency rather
    /// than rank) until prd §762 folded the name in.
    static let body17 = DSTextStyle(size: 17, weight: .regular, tracking: 0, lineHeight: 25, relative: .body)
    /// Long-form prose that is the whole point of its surface — a note body, a
    /// post's own words, a sheet's lead summary. Regular weight with the band's
    /// most open leading; what separates it from `body17` is air and ink, not a
    /// size nobody could see.
    static let reading17 = DSTextStyle(size: 17, weight: .regular, tracking: 0, lineHeight: 27, relative: .body)
    /// A short thing's words in the box's poster tier (prd §1734): the one
    /// regular rung above 17, so a two-line note fills the lead it stands in.
    static let reading22 = DSTextStyle(size: 22, weight: .regular, tracking: 0, lineHeight: 30, relative: .title2)
    /// A row's figure. Bold at the body size — the face and the weight carry
    /// it, so a row is TWO sizes rather than four. Anchored to `.body` like
    /// every other 17 (prd §762): on `.callout` it grew slower than the title
    /// beside it at accessibility sizes, so a row became three sizes there.
    static let price17 = DSTextStyle(size: 17, weight: .bold, tracking: 0, lineHeight: 22, relative: .body)
    /// Monospaced body — command cards, diagnostic log lines.
    static let mono17 = DSTextStyle(size: 17, weight: .regular, tracking: 0, lineHeight: 24, relative: .body, monospaced: true)
    /// A deposit address read against another wallet's, in groups of four
    /// (prd §1928): the plate's one subject.
    static let mono24 = DSTextStyle(size: 24, weight: .regular, tracking: 0, lineHeight: 34, relative: .title2, monospaced: true)

    // =========================================================== 12 · CAPTION
    /// Running metadata — a sentence that is not the subject of its surface.
    /// The streaming "still writing" dot takes it too (was `indicator9`).
    static let subhead12 = DSTextStyle(size: 12, weight: .regular, tracking: 0, lineHeight: 17, relative: .caption1)
    /// A label, chip, tag or stamp — medium, because a caption that is a NAME
    /// rather than a sentence needs the weight to hold at this size. A row's
    /// second line, its time and its count are `subhead12` (prd §764).
    /// `label11` and `tab10` were this rung under two more names, anchored to
    /// `.caption2` — identical at the default size and LARGER than `label12`
    /// at accessibility sizes, so a row drew two caption sizes exactly where
    /// the tier exists to prevent it (prd §762).
    static let label12 = DSTextStyle(size: 12, weight: .medium, tracking: 0, lineHeight: 16, relative: .caption1)
    /// A row tile's word (prd §1336): the section titles' weight at a tile's
    /// width, so a row speaks at the page's volume, not a caption's.
    /// A row's trailing fact (prd §1818): money, a state word and a clock
    /// share the slot, and drew at 17pt bold, 12pt and 12pt. One size for
    /// the slot, under the title's and over a caption's.
    static let fact15 = DSTextStyle(size: 15, weight: .medium, tracking: 0, lineHeight: 20, relative: .subheadline)
    static let tile15 = DSTextStyle(size: 15, weight: .bold, tracking: 0, lineHeight: 19, relative: .subheadline)
    /// The dock tile's caption — the ONE rung under the 12pt caption tier
    /// (prd §662, 2026-09-09), and it is sized by the tile, not the reader.
    /// A category chip is a fixed 56pt tile with a glyph over its word, the
    /// way a tab bar item is, and "Shopping" at 12pt medium is 56pt wide — the
    /// tile itself. At 10pt it is 47. The tier was consolidated at 12 so a row
    /// never draws two caption sizes side by side; this rung is never drawn
    /// beside `label12` — every word in the strip wears it, "All" excepted,
    /// which keeps its circle and its 12 as the strip's anchor. Same
    /// reasoning as the widget block below: a fixed tile sizes its text.
    /// `caption2`-relative so it still grows with the text setting; the tile
    /// bounds it with a floor (`SourceChips.categoryTile`).
    static let dockCaption10 = DSTextStyle(size: 10, weight: .semibold, tracking: 0, lineHeight: 12, relative: .caption2)
    /// Monospaced caption.
    static let mono12 = DSTextStyle(size: 12, weight: .regular, tracking: 0, lineHeight: 16, relative: .caption1, monospaced: true)
    /// A token's fallback avatar initial when no logo art exists (GenRenderer).
    static let badgeInitial12 = DSTextStyle(size: 12, weight: .bold, tracking: 0, lineHeight: 16, relative: .caption1)

    // ======================================================== OUTSIDE THE FIVE
    // `flourish148` WAS HERE and is deleted (prd §585, 2026-09-03). Its own
    // doc named its single purpose — "the onboarding step card's giant
    // background numeral" — and that card went with the onboarding fork in
    // §563, leaving the app's loudest rung with ZERO callers.
    //
    // It was proposed for re-use, on the reasoning that a system whose
    // personality is extreme proportions should spend its biggest type once
    // somewhere. That is backwards and is the lesson worth keeping: **a figure
    // gets its size because the CONTENT wants it, not because a token exists
    // needing a home.** The two candidates were measured against that and both
    // failed — the empty feed has no figure to draw (a count of nothing), and
    // the All lede sits under the day divider that already spends §506's one
    // crown per surface. An unused rung is a fork waiting to drift back (the
    // pour's `Color?` precedent, and §583's deleted paper), so it goes.

    // ============================================== WIDGETS — THEIR OWN SCALE
    // A widget is not a phone screen. A small tile is ~155pt across and its
    // text is sized by the tile rather than by the reader's distance from it,
    // so the five sizes above do not govern here and forcing them would
    // overflow every family. **The FAMILY does govern** — these all render in
    // Figtree like everything else, so a tile and the app it opens are the same
    // product. Sizes and weights are unchanged from what shipped.
    /// The Live Activity's "Recording" chrome label and its lock-screen timer.
    static let widgetChrome15  = DSTextStyle(size: 15, weight: .semibold, tracking: 0, lineHeight: 20, relative: .subheadline, macScales: false)
    /// Dynamic Island's compact-trailing timer.
    static let widgetTimer13   = DSTextStyle(size: 13, weight: .semibold, tracking: 0, lineHeight: 18, relative: .footnote, macScales: false)
    /// The accessory-rectangular widget's eyebrow, and the hero widget's new-count ring badge.
    static let widgetEyebrow11 = DSTextStyle(size: 11, weight: .semibold, tracking: 0, lineHeight: 15, relative: .caption2, macScales: false)
    /// The accessory-rectangular widget's title line.
    static let widgetTitle14   = DSTextStyle(size: 14, weight: .bold, tracking: 0, lineHeight: 19, relative: .footnote, macScales: false)
    /// The accessory-rectangular widget's subline.
    static let widgetSubline11 = DSTextStyle(size: 11, weight: .regular, tracking: 0, lineHeight: 15, relative: .caption2, macScales: false)
    /// The default-family hero widget's title line.
    static let widgetTitle17   = DSTextStyle(size: 17, weight: .bold, tracking: 0, lineHeight: 22, relative: .callout, macScales: false)
    /// The default-family hero widget's subline.
    static let widgetSubline12 = DSTextStyle(size: 12, weight: .regular, tracking: 0, lineHeight: 16, relative: .caption1, macScales: false)
    /// A medium widget's semibold 12 — the treemap cell terms (semibold so a
    /// one-word theme reads against its own cell's fill at a glance) and the
    /// recent-item row title under them. Two names for one rung until prd §762.
    static let widgetLabel12 = DSTextStyle(size: 12, weight: .semibold, tracking: 0, lineHeight: 16, relative: .caption1, macScales: false)
    /// The LARGE family's headline — the brief's sentence gets the room the
    /// medium tile never had.
    static let widgetHeadline20 = DSTextStyle(size: 20, weight: .bold, tracking: 0, lineHeight: 25, relative: .title3, macScales: false)
    /// A widget's own figure — the wallet tile's total.
    static let widgetFigure24  = DSTextStyle(size: 24, weight: .bold, tracking: 0, lineHeight: 28, relative: .title2, macScales: false)
}

private struct DSTextModifier: ViewModifier {
    let style: DSTextStyle
    // Reading the size category invalidates the view when the setting changes.
    @Environment(\.sizeCategory) private var sizeCategory
    // …and the Bold Text setting, which a custom family has to answer itself.
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.dsYourWords) private var yourWords
    @Environment(\.dsLargerRows) private var largerRows

    func body(content: Content) -> some View {
        let style = largerRows ? self.style.larger : self.style
        // Scaled for THIS view's size, so `.dynamicTypeSize(_:)` holds: read
        // off the app's setting it ignored every override (the share card's,
        // and the coins on Round-ups at the largest text, 2026-12-09).
        let scaled = UIFontMetrics(forTextStyle: style.relative)
            .scaledValue(for: style.platformSize,
                         compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(sizeCategory)))
        let weight = legibilityWeight == .bold ? DSFont.bolder(style.weight) : style.weight
        content
            .font(DSFont.font(size: scaled, weight: weight, monospaced: style.monospaced,
                              yourWords: yourWords))
            .tracking(style.tracking)
            .lineSpacing(style.lineSpacing)
    }
}

extension EnvironmentValues {
    /// Text in this subtree is words the person wrote (a note of yours), so
    /// `dsText` draws it in New York instead of Figtree.
    @Entry var dsYourWords = false
    /// **THE WALLET'S PAGES READ ONE STEP LARGER (user, 2026-12-10, canvas
    /// "The chat look, across the app", B1).** Move's bubbles speak at 24 and
    /// the lists beside them stood at 17; on every Wallet page but Home a
    /// row's words take the next rung up (`DSTextStyle.larger`), set once on
    /// the page, so Transactions, Statement, Fees, Subscriptions and every
    /// list behind a door change together and a new list cannot miss it.
    @Entry var dsLargerRows = false
}

extension View {
    /// Applies a token type style (font + tracking + line height), scaled for
    /// Dynamic Type.
    func dsText(_ style: DSTextStyle) -> some View {
        modifier(DSTextModifier(style: style))
    }

    /// An SF Symbol's point size, scaled for Dynamic Type (2026-08-11).
    ///
    /// **Why this exists.** A glyph is sized with `.font(.system(size:))`, which
    /// is a FROZEN size — while every label around it goes through `dsText` and
    /// grows with the person's text setting. The app had ~150 of these, so at an
    /// accessibility size the words grew and the icons beside them did not:
    /// chevrons shrinking away from their rows, a symbol sitting a third the
    /// height of the label it belongs to. Nothing about it is visible at the
    /// default size, which is why it survived every ramp pass.
    ///
    /// The anchor is derived from the size rather than passed per call site,
    /// and that is deliberate: `relative:` is a real judgement and 150 hand-made
    /// judgements is how a ramp drifts.
    ///
    /// **A glyph stays an SF SYMBOL and therefore stays SF** (prd §532) — the
    /// brand family has no symbol set, so this is the one place two families
    /// deliberately sit side by side. It is also the thing to re-eyeball first
    /// on a device: SF's optical metrics no longer match the text beside them.
    ///
    /// **It takes a rung, never a number (prd §762).** Text went to five sizes
    /// in §532 and glyphs were left spelling their own: twenty literal sizes
    /// from 9 to 38 across 85 files, the drift `DS.Face` and `DS.Mark` were
    /// each cut to stop. A `CGFloat` parameter is what let it happen, so the
    /// parameter is the ramp and the compiler holds it.
    func dsGlyph(_ rung: DSGlyph, weight: Font.Weight = .semibold) -> some View {
        modifier(DSGlyphModifier(size: rung.rawValue, anchor: rung.anchor, weight: weight))
    }
}

/// The glyph ramp (prd §762) — an SF Symbol's size, named for the text it
/// stands beside. Seven rungs where there were twenty literals; each old size
/// went to the nearest rung (9–10 tick, 11–13 caption, 14–16 subhead, 17–19
/// body, 20–24 title, 26–30 feature, 34–38 hero), so nothing moved more than
/// two points.
enum DSGlyph: CGFloat {
    /// A status mark inside a caption line — a disclosure tick, a dot's glyph.
    case tick = 10
    /// Beside 12pt caption text: a meta line's clock, a chip's symbol.
    case caption = 12
    /// A row's secondary glyph — a chevron, a trailing state mark beside a
    /// 17pt title, one step under it so the words lead.
    case subhead = 15
    /// Beside 17pt body text, at its size: a row's leading symbol.
    case body = 17
    /// Beside a 24pt title, or a tile's glyph standing on its own.
    case title = 22
    /// A card or sheet's featured symbol — a control's big glyph, a state.
    case feature = 28
    /// The one symbol that IS the surface: an empty or finished state.
    case hero = 36

    /// Which text style a glyph of this rung sits beside, for Dynamic Type.
    var anchor: UIFont.TextStyle {
        switch self {
        case .tick:    return .caption2
        case .caption: return .caption1
        case .subhead: return .subheadline
        default:       return .body
        }
    }
}

private struct DSGlyphModifier: ViewModifier {
    let size: CGFloat
    let anchor: UIFont.TextStyle
    let weight: Font.Weight
    @Environment(\.sizeCategory) private var sizeCategory

    /// The Mac takes the ramp's own point scale (prd §631). A glyph that held
    /// its size while every label beside it shrank would break the icon↔label
    /// pairing this modifier exists to hold — the same failure in the other
    /// direction from the one that created it.
    private var platformSize: CGFloat {
        #if targetEnvironment(macCatalyst)
        (size * DSTextStyle.macScale).rounded()
        #else
        size
        #endif
    }

    func body(content: Content) -> some View {
        content.font(.system(size: UIFontMetrics(forTextStyle: anchor).scaledValue(for: platformSize),
                             weight: weight))
    }
}

/// Digits that do not reflow, conditionally (2026-08-27, prd §501).
///
/// `monospacedDigit()` takes no argument, so a caller that wants tabular
/// figures only sometimes — a countdown inside its last ten seconds, and
/// proportional for the hours before that — has no way to say so without
/// duplicating the whole `Text`. This is that switch.
///
/// **Why it is conditional at all.** Tabular digits are wider and slightly
/// looser than the proportional set, so applying them for a countdown's whole
/// run changes how every one of those rows has always been set. Applied only
/// where a per-second label would otherwise reflow under the eye, it fixes a
/// defect that exists nowhere else.
///
/// It survives the move to Figtree because Figtree ships `tnum` — verified in
/// the font's own GSUB table before the family was adopted (prd §532).
private struct TabularDigits: ViewModifier {
    let on: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if on { content.monospacedDigit() } else { content }
    }
}

extension View {
    /// Tabular figures while `on`, the font's own digits otherwise.
    func dsTabularDigits(_ on: Bool) -> some View { modifier(TabularDigits(on: on)) }
}
