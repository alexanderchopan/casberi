import SwiftUI

/// **HOME'S DOORS ARE WORDS (prd §1850, user, of the bar of buttons: "the
/// glass is probably totally all wrong bc those are actual pages someone
/// goes to"; of this: "the chevrons are a great touch").** Account, Risks and
/// Apps are places, so each is drawn as the balance over them already is: a
/// word and a grey chevron (§1815, §1838). No disc, no bar, no glyph.
///
/// A door changes only to say something: Risks takes the attention ink and
/// a count while a finding is unseen, and Account takes it while its setup
/// waits (§1004: the word takes the ink, the chevron keeps the hue).
struct DSHomeDoor: View {
    enum Tone: Equatable {
        /// Nothing to say: a white word, a grey chevron.
        case rest
        /// Something waits on you behind this door.
        case attention
    }

    let name: String
    var tone: Tone = .rest
    /// How many wait behind it, after the word; nil draws none.
    var count: Int? = nil
    /// Home's own: the doors lead the page, quiet (2026-12-09, user: the
    /// balance "doesn't feel special. everything around it is white and
    /// bold"): grey, medium, `body17`, so the green balance is the one
    /// loud thing. Elsewhere a door is a white `body17`, bold.
    var title = false

    var body: some View {
        HStack(spacing: DS.Space.s1) {
            Text(verbatim: name)
            if let count, count > 0 {
                Text(verbatim: "\(count)").monospacedDigit()
            }
            Image(systemName: "chevron.right")
                .dsGlyph(.tick, weight: .bold)
                .foregroundStyle(tone == .attention ? DS.attention : DS.textSecondary)
                .padding(.leading, 2)
                .accessibilityHidden(true)
        }
        .dsText(.body17)
        .fontWeight(title ? .medium : .bold)
        .foregroundStyle(tone == .attention ? DS.attentionInk : title ? DS.textSecondary : DS.textPrimary)
        .lineLimit(1)
        // **A DOOR IS NEVER SHRUNK OR CUT (2026-11-28, #563).** At the largest
        // text sizes the doors shrank by different amounts and then cut
        // ("Accou…"); the row wraps instead (`homeAccountLine`).
        .fixedSize()
        .frame(minHeight: DS.Hit.min)
        .contentShape(Rectangle())
        .animation(DS.Motion.standard, value: tone)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        // "3 unseen", never a bare number (spec 2026-12-10).
        .accessibilityValue(count.flatMap { $0 > 0 ? Text("\($0) unseen") : nil } ?? Text(verbatim: ""))
        .accessibilityAddTraits(.isButton)
    }
}

/// **THE FEED'S SECTIONS, AS CIRCLES (prd §1850, over §1843's jump chips).**
/// One circle a section standing on the page, its word under it: Needs you
/// wears how many wait, the Wallet its glyph, and a category the mark of the
/// app whose row leads it. A circle jumps to its section.
///
/// **A RING SAYS UNSEEN, NEVER "SOMETHING IS HERE" (owner, 2026-12-14, over
/// §1850's "the circles shouldn't have rings b/c they always are new
/// stuff").** The newest thing always stands, so a ring lights only for one
/// you have not seen, and goes out once you reach its section
/// (`ActivitySeen.rings`), as a story's does once you have looked.
struct DSHomeCircle<Face: View>: View {
    let name: String
    var tone: DSHomeDoor.Tone = .rest
    /// The things its section draws that could be new.
    var ids: [UUID] = []
    @ViewBuilder var face: Face

    var body: some View {
        VStack(spacing: DS.Space.s1) {
            face
                .frame(width: DSHomeCircleMetrics.face, height: DSHomeCircleMetrics.face)
                .clipShape(Circle())
                .overlay { HomeCircleRing(ids: ids) }
                .padding(DSHomeCircleMetrics.ringReach)
                .accessibilityHidden(true)
            Text(verbatim: name)
                .dsText(.label12)
                .foregroundStyle(tone == .attention ? DS.attentionInk : DS.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(width: DSHomeCircleMetrics.column)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(ActivitySeen.shared.rings(ids) ? Text("New") : Text(verbatim: ""))
        .accessibilityAddTraits(.isButton)
    }
}

/// A circle's ring: the brand's while its section holds something new you
/// have not reached, a faint one after. It reads `ActivitySeen` itself, so a
/// ring going out redraws a ring and never the page.
struct HomeCircleRing: View {
    let ids: [UUID]

    var body: some View {
        let lit = ActivitySeen.shared.rings(ids)
        Circle()
            .strokeBorder(lit ? DS.brand : DS.fillLine,
                          lineWidth: lit ? DSHomeCircleMetrics.ring : DSHomeCircleMetrics.ring / 2)
            .padding(-DSHomeCircleMetrics.ringReach)
            .animation(DS.Motion.standard, value: lit)
    }
}

enum DSHomeCircleMetrics {
    /// The ring's line, and how far it stands out from the face: a gap as
    /// wide as the line, then the line.
    static let ring: CGFloat = 2.5
    static let ringReach: CGFloat = ring * 2
    /// The circle, and the column its word may fill. A seat's face since
    /// prd §1857 (was `hero`, 60pt): five apps fit across a phone.
    static let face: CGFloat = DS.Face.seat
    static let column: CGFloat = 60
}

/// A glyph on the quiet wash: a category's face while no app of it has a
/// mark to show.
struct DSHomeCircleGlyph: View {
    let glyph: String

    var body: some View {
        ZStack {
            Circle().fill(DS.fillFaint)
            Image(systemName: glyph)
                .dsGlyph(.title)
                .foregroundStyle(DS.brandInk)
        }
    }
}

/// **A FACT ROW (prd §1851).** Home's Holdings line and the Wallet section's
/// Watchlist line are one anatomy: the place's glyph, its name in grey, then
/// each token and its day's move in the day's ink, and the door's chevron.
/// The row opens its place; it draws no plate and no coin.
struct DSHomeFactRow: View {
    struct Item: Identifiable, Equatable {
        let id: String
        let name: String
        /// The day's move, already worded ("+1.8%"); nil while unread.
        var change: String? = nil
        var ink: Color = DS.textSecondary
    }

    let glyph: String
    let name: String
    let items: [Item]
    /// Said in the pick's ink in the items' place, when there are none.
    var verb: String? = nil
    /// The glyph stands in the rows' lead column and the name where their
    /// words start (prd §1858, user: "make the indent the same so the glyphs
    /// are aligned").
    var inRowColumns = false
    @Environment(\.dsTitleOnly) private var titleOnly

    var body: some View {
        // **A NAME IS NEVER CUT TO FIT (prd §1851).** The row drops its last
        // item until what is left stands whole; only a single item too wide
        // for the row is cut.
        ViewThatFits(in: .horizontal) {
            line(items, whole: true)
            if items.count > 2 { line(Array(items.prefix(2)), whole: true) }
            if items.count > 1 { line(Array(items.prefix(1)), whole: true) }
            line(Array(items.prefix(1)), whole: false)
        }
        .dsText(.fact15)
        .lineLimit(1)
        // Home's rows are the ledger's (prd §1955).
        .frame(maxWidth: .infinity, minHeight: DSFeed.headHeight, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func line(_ shown: [Item], whole: Bool) -> some View {
        HStack(spacing: DS.Space.s2) {
            Image(systemName: glyph)
                .dsGlyph(.subhead)
                .foregroundStyle(DS.brandInk)
                .frame(width: inRowColumns ? DSRoomChassis.headGlyph : nil)
                .padding(.trailing, inRowColumns ? DSRoomChassis.headGap - DS.Space.s2 : 0)
                .accessibilityHidden(true)
            Text(verbatim: name).foregroundStyle(DS.textSecondary).fixedSize()
            if shown.isEmpty, let verb {
                Text(verbatim: verb).foregroundStyle(DS.pickInk)
            }
            ForEach(shown) { item in
                HStack(spacing: DS.Space.s1) {
                    Text(verbatim: item.name).foregroundStyle(DS.textPrimary)
                    if let change = item.change {
                        Text(verbatim: change).monospacedDigit().foregroundStyle(item.ink).fixedSize()
                    }
                }
                .fixedSize(horizontal: whole, vertical: false)
            }
            Image(systemName: "chevron.right")
                .dsGlyph(.tick, weight: .bold)
                .foregroundStyle(DS.textSecondary)
                .accessibilityHidden(true)
        }
    }
}
