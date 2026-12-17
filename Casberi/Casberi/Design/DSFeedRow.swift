import SwiftUI

/// THE FEED ROW — one anatomy for every row a room draws (prd §744, 2026-09-15,
/// user: "awesome do it all", on the spec "one shape every row uses: picture on
/// the left, name and time, one line, maybe some tiles").
///
/// Before this the feed had twenty row structs, each written the day its source
/// landed. `feed-row-skeleton-audit.py` (§586) had found five of them agreeing
/// on a skeleton by accident; the other fifteen put the lead at 26, 36, 38, 44
/// or 56pt, the name at 12, 13 or 17pt, the picture on the left, the right or
/// under the name, and the count or the time wherever there was room. Scanned
/// down All, that read as nine different apps. The user's word was "vibecoded".
///
/// ANATOMY, top to bottom, and nothing else:
///
///     lead      46pt (`DS.Mark.row`, prd §1017) centred in a 60pt head:
///               a source mark, or a person's face
///     name      17pt primary, ONE line (prd §902) · trailing slot on its baseline
///     line      12pt secondary — who, where, the count, the excerpt
///     below     tiles at 44pt (`DS.Mark.tile`), a post's words and media,
///               a reading's bars — anything that is the row's CONTENT
///
/// **The lead is always one size, so the text column has ONE left edge from the
/// top of a room to the bottom.** The user caught the one exception in the
/// mock before a line of this existed ("why doesn't the social post … have the
/// same indentation as the rest. it should"). A face is drawn at
/// `Face.rowCircle` inside the same frame, as `BandRow` always did.
///
/// **What a row may vary is WHAT it puts in the slots, never where they are.**
/// A post puts its words below; a token puts its price in the trailing slot; a
/// strip puts its tiles below. None of them moves the time, the lead or the
/// name.
///
/// FLAT BY LAW: a plain `HStack`/`VStack` of `Text`, no `AnyView`, no erasure.
/// This draws for every visible row of the app's hottest scroll, and the
/// first-frame stack overflow in CLAUDE.md was paid three times by depth.
struct DSFeedRow<Lead: View, Trailing: View, Below: View>: View {
    let name: String
    /// The next event on a calendar room — the one place weight carries a fact.
    var emphasized = false
    /// A done reminder: tertiary and struck, as `BandRow` drew it.
    var done = false
    /// `BandRow`'s ripple: a retitle cross-fades, staggered down the run.
    var ripple = 0
    /// ONE `Text`, so a clause can carry its own ink (a source's legible hue,
    /// an attention word) without an `HStack` of siblings that SwiftUI squeezes
    /// one of into a one-word column — `WalletRow.subtitleText`'s lesson (§588).
    var line: Text? = nil
    var lineLines = 2
    /// The lead is a PICTURE of the thing (a screenshot, a photo, an
    /// article's image), not who or where it came from. Under an app header
    /// it moves to the trailing edge as a thumbnail, as a notification
    /// carries its attachment (prd §1103b); any other lead is dropped there.
    var leadIsPicture = false
    /// The PERSON this item is by — whose post, mention, like, follow or
    /// push. Under an app header their face rides inline before the title at
    /// the badge's size (prd §1103c, user: "i like A", and for GitHub "the
    /// face is useful"), whatever the lead is: a liked photo keeps its
    /// thumbnail on the right AND the liker's face. Ignored in a room, where
    /// the row's own lead says who.
    var face: String? = nil
    /// The trailing slot stands beside the name AND its line, centred, not on
    /// the name's line alone. For a trailing taller than one line of text (a
    /// watched row's price over its move): on the name's line it pushed the
    /// line a whole figure below its name.
    var trailingBesideLine = false
    /// The title and line are words the person wrote (a note of yours), drawn
    /// in New York; the trailing slot keeps the app's face.
    var yourWords = false
    /// The line under a title of yours is the app's word, not yours ("Voice
    /// note"): it keeps the app's face.
    var appLine = false
    @ViewBuilder var lead: Lead
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var below: Below

    static var leadSize: CGFloat { DS.Mark.row }

    /// THE HEAD EVERY ROW SHARES (prd §902, 2026-09-23 — user: "ok make the
    /// change in terms of height"). A 52pt block the lead is CENTRED in: the
    /// title on one line, the line on one line, and the same height whether
    /// the row has a line or not, so the marks form a column and a scan down
    /// All meets one rhythm instead of rows of 44, 60 and 82. With the list's
    /// `FeedScreen.rowAir` either side the pitch is 60. It is a MINIMUM: a
    /// row whose line runs to several lines (an excerpt, a report) grows,
    /// like a row whose content rides below. A post's words and picture, a
    /// music row's tiles, a fold's art — all of that is `below`, under the
    /// head and untouched.
    /// 60 since prd §1017 (the 46pt lead with 7pt of air either side); 44
    /// since §1071, the 30pt lead with the same 7pt, so a third more rows fit
    /// a screen — and 44 is the tap minimum, so no row gets smaller than a
    /// finger.
    static var headHeight: CGFloat { DSFeed.headHeight }

    /// The app this row stands for on Home (prd §1103a, §1157). Home draws
    /// the app's icon as the lead, beside the app's name over these words, as
    /// a notification does (`FeedScreen.shapedListRow`), so EVERY row there
    /// draws no lead of its own — a mark, a face or a picture alike — and its
    /// words start at the column's left edge, under the app's name.
    @Environment(\.dsGroupedSource) private var groupedSource
    /// The Feed draws the title and the app's icon and nothing under them
    /// (prd §1497, user: "it should just be the title and the app icons so
    /// it is cleaner"): the line is dropped wherever this is set.
    @Environment(\.dsTitleOnly) private var titleOnly
    @Environment(\.dsFeedLine) private var lineStyle
    /// At accessibility sizes the fact stands under the words, whole (the
    /// page pass, 2026-12-09: "$4,…" beside a cut name on an iPhone SE).
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dsThread) private var thread
    /// A thread whose bubbles carry their line under the words (Risks'
    /// "What you rely on"); Home's stay titles alone.
    @Environment(\.dsThreadLine) private var threadLine
    @Environment(\.dsThreadInside) private var inside
    @Environment(\.dsThreadInk) private var wordsInk
    @Environment(\.dsThreadName) private var opening

    /// The line this row draws, nil on the Feed (prd §1497).
    private var shownLine: Text? { titleOnly ? nil : line }

    var body: some View {
        if thread, !typeSize.isAccessibilitySize {
            // A thread's row: the speaker's mark, then its words in a bubble
            // that hugs them (`DSThreadBubble`). Under an app's own icon
            // (`dsGroupedSource`) that icon is the speaker already.
            HStack(alignment: .bottom, spacing: DS.Space.s2) {
                if inside, groupedSource == nil {
                    // Home: the mark inside, its app's name over the words
                    // (`DSThreadSpeaking`).
                    DSThreadSpeaking { lead } words: { threadWords }
                        .modifier(DSThreadBubble())
                } else {
                    if groupedSource == nil {
                        lead
                            .frame(width: Self.leadSize, height: Self.leadSize)
                    }
                    threadWords
                        .modifier(DSThreadBubble())
                }
            }
            // A margin, not a `Spacer`: a spacer took a share of the row and
            // wrapped a title that fit (`DSThreadBubble.lines`).
            .padding(.trailing, DS.Space.s6)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            plain
        }
    }

    /// A thread bubble's words, their fact, and the line where it is kept.
    private var threadWords: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                // An ask already said by the name over it ("Dispute opened")
                // leaves the fact alone, at the words' edge.
                if !shownName.isEmpty { title }
                trailing
            }
            if threadLine, let line = shownLine {
                styledLine(line, lines: DSThreadBubble.lines)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var plain: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Under an app header the thumbnail's top meets the words' top
            // (prd §1103b), so every item starts the same distance under its
            // label, picture or not.
            HStack(alignment: groupedSource == nil ? .center : .top, spacing: DS.Space.s3) {
                if groupedSource == nil {
                    lead
                        .frame(width: Self.leadSize, height: Self.leadSize)
                }
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 2) {
                        title
                        if let line = shownLine {
                            styledLine(line)
                        }
                        trailing
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else if trailingBesideLine {
                    HStack(alignment: .center, spacing: DS.Space.s2) {
                        VStack(alignment: .leading, spacing: 2) {
                            title
                            if let line = shownLine {
                                styledLine(line)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        trailing
                    }
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                            title
                                .frame(maxWidth: .infinity, alignment: .leading)
                            // ONE fact, or none (prd §902): money, a clock still
                            // ahead of you, or Live. A row's age went — the day
                            // header already says when — and so did a fold's
                            // count (§902) and then the fold's stacked plate
                            // (§903): a fold looks like any row.
                            trailing
                        }
                        if let line = shownLine {
                            styledLine(line)
                        }
                    }
                }
                if groupedSource != nil, leadIsPicture {
                    lead
                }
            }
            // On Home the row is as tall as its words (prd §1136j, user: "is
            // this a lot of space between rows you only see four on the home
            // screen"): it draws no lead, so the 44pt head a lead needs only
            // pushed air between this app and the next. The app's name over
            // it and the icon beside it (§1157) keep the cell taller than a
            // finger.
            // A title-only row is the ledger's (prd §1955): Home reads down.
            .frame(minHeight: groupedSource == nil ? Self.headHeight : 0,
                   alignment: groupedSource == nil ? .center : .top)
            below
                .padding(.leading, groupedSource == nil ? Self.leadSize + DS.Space.s3 : 0)
        }
    }

    /// The title as it is drawn: an ask's words once, separators held.
    private var shownName: String {
        guard thread else { return name }
        guard let opening, opening.asks else { return name.seamBound }
        return (name == opening.name ? "" : HomeMessage.under(opening.name, name)).seamBound
    }

    /// **THREE LINES, NEVER CUT (owner, 2026-12-16: "we CANNOT have
    /// truncation", then "wrap to two lines"; a headline needed three).** Rows went to 20pt, and
    /// §902's one line ("don't wrap them") cut most titles; a title takes a
    /// second line when it needs one.
    private var title: some View {
        HStack(alignment: .center, spacing: DS.Space.s2) {
            if let groupedSource, let face {
                RemoteThumb(urlString: face, size: DS.Face.badge,
                            fallback: groupedSource, circular: true)
            }
            Text(verbatim: shownName)
                .lineSpacing(thread ? DSThreadBubble.leading : 0)
                .dsText(.body20)
                .environment(\.dsYourWords, yourWords)
                .fontWeight(emphasized ? .medium : .regular)
                .foregroundStyle(done ? DS.textTertiary : thread ? wordsInk : DS.textPrimary)
                .strikethrough(done, color: DS.textTertiary)
                .lineLimit(thread ? DSThreadBubble.lines : 3)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .animation(DS.Motion.standard.delay(Double(ripple % 8) * 0.045),
                           value: name)
        }
    }

    private func styledLine(_ line: Text, lines: Int? = nil) -> some View {
        line
            .dsText(lineStyle)
            .environment(\.dsYourWords, yourWords && !appLine)
            .foregroundStyle(done ? DS.textTertiary : DS.textSecondary)
            .lineLimit(lines ?? lineLines)
            // A `List` cell measured the line at one line and cut it
            // ("these should have two lines"): ask its height.
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// THE LEAD FOR A ROW THAT COUNTS A KIND OF THING rather than showing one
/// (prd §763): a glyph on a faint 26pt disc, so a head's ranked rows share
/// the feed row's leading column.
struct DSGlyphLead: View {
    let glyph: String
    /// Ink for a glyph that states a STATE (prd §767) — Settings' on-device
    /// lock, a saved key. Everything else stays primary.
    var tint: Color = DS.textPrimary
    /// Bump for one bounce (a milestone the row just crossed).
    var bounce = 0
    /// The disc's size — the feed lead's by default; a contact's face when
    /// `LeadCycle` turns one (the Addresses list).
    var size: CGFloat = DS.Mark.row
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().fill(DS.fillFaint)
                .frame(width: size, height: size)
            Image(dsSymbol: glyph)
                .accessibilityHidden(true)
                // The rung follows the disc: `caption` in the 26pt feed lead,
                // `subhead` in a 36pt face — a 12pt glyph in a 36pt disc read
                // as a speck (review, 2026-09-25).
                .dsGlyph(size >= DS.Face.list ? .subhead : .caption, weight: .semibold)
                .foregroundStyle(tint)
                // A row that flips in place (Theme) swaps its glyph; a glyph
                // that never changes never transitions.
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace.downUp))
                .symbolEffect(.bounce, value: bounce)
        }
    }
}

extension EnvironmentValues {
    /// Rows in this subtree draw their title and lead only, no line under
    /// the title (the Feed, prd §1497).
    @Entry var dsTitleOnly = false
    /// The line under a row's name: the Feed's 12, Activity's 15 (prd §2024).
    @Entry var dsFeedLine: DSTextStyle = .subhead15
}

/// The feed row's plain helpers, outside the generic so a call site names no
/// type parameters.
enum DSFeed {
    /// The head every row shares (prd §902, §1071, §1482): 44pt, the tap
    /// minimum. Here, off the generic, so a row drawn by hand can name it.
    ///
    /// **32 SINCE prd §1957 (user, 2026-11-23: "we need to put contacts and
    /// other places we have rows be in the same 40point … sweep the entire
    /// app").** Every row in the app is the ledger's (§1954): a one-line row
    /// stands 32pt with the list's 4pt air above and below, a 40pt pitch. It
    /// is a MINIMUM: a row with a line under its name is already 44pt of
    /// words (body20 28 + 2 + subhead15 20), so it stands taller by itself.
    /// The 30pt mark still fits (§1071).
    static let headHeight: CGFloat = 32

    /// The same head, by its older name (prd §1954).
    static let ledgerHead: CGFloat = headHeight

    /// A picture standing in a row's head (the thumbnail under an app
    /// header, §1103b): the two-line row's height, so a row with one is as
    /// tall as its words were.
    static let pictureHead: CGFloat = 44

    /// The line from whatever clauses a row has, joined the way every row
    /// joins them. Nil when there are none, so no row draws an empty line.
    static func line(_ parts: String?...) -> Text? {
        let kept = parts.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !kept.isEmpty else { return nil }
        return Text(kept.joined(separator: " · "))
    }
}

extension DSFeedRow where Below == EmptyView {
    init(name: String, emphasized: Bool = false,
         done: Bool = false, ripple: Int = 0,
         line: Text? = nil, lineLines: Int = 2,
         leadIsPicture: Bool = false,
         face: String? = nil,
         trailingBesideLine: Bool = false,
         yourWords: Bool = false,
         appLine: Bool = false,
         @ViewBuilder lead: () -> Lead,
         @ViewBuilder trailing: () -> Trailing) {
        self.init(name: name, emphasized: emphasized,
                  done: done, ripple: ripple, line: line, lineLines: lineLines,
                  leadIsPicture: leadIsPicture, face: face, trailingBesideLine: trailingBesideLine,
                  yourWords: yourWords, appLine: appLine,
                  lead: lead, trailing: trailing, below: { EmptyView() })
    }
}

/// The trailing slot's "Live" — a stream on air, drawn where the time would be.
/// Two rows spelled it by hand.
struct DSFeedLive: View {
    var body: some View {
        // The word alone (prd §784): a green dot beside a green "Live" said
        // it twice.
        Text("Live").dsText(.label15).foregroundStyle(DS.confirmInk)
    }
}

/// A row's pictures under the name: at most three tiles at 44pt, 6pt apart
/// (prd §730). One view so a strip, a bundle and a single thing's art are the
/// same squares.
struct DSFeedTiles<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 6) { content }
            .padding(.top, DS.Space.s1)
    }
}
