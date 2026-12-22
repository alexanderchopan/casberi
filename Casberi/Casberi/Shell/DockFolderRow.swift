import SwiftUI

/// A folder springing UP out of its chip — the Mac dock's move (user,
/// 2026-09-05: "make it behave more like an apple mac dock … more signature
/// and have personality and be easier to navigate", "I DO want this to be
/// our signature").
///
/// **Why up and not out.** The first cut of §621 opened a category IN PLACE:
/// the chip grew to hold its venues and its neighbours slid aside. It kept
/// one row, and it spent the one thing the row does not have — width. Wallet
/// has seven venues; at 44pt seats they are wider than a phone, so the tail
/// of every real folder ran off the edge, and the word that closes the folder
/// had to be scrolled to a fixed seat to survive. A dock springs a folder UP
/// for exactly this reason: the row above has the whole width, the chip
/// never moves (so the close target is where the finger just was), and the
/// motion — a capsule growing out of the chip it belongs to, on a spring with
/// a real bounce — is the personality the in-place version could not have.
///
/// **Anchored to the chip, not to the edge.** `anchorX` is the tapped chip's
/// centre in window space; the row's leading edge is placed so its first seat
/// sits over the chip, clamped inside the band, and the scale transition
/// grows from that same point at the row's bottom edge — so the folder is
/// seen to come OUT of the chip rather than to appear above it. A small tail
/// under the row points at the chip.
///
/// **Closes on pick, like a stack.** Choosing a venue moves the room and the
/// row springs back down a beat later (`MainSurface`'s hop), once the ring
/// has been seen arriving on the pick. Retapping the chip, tapping the feed
/// or swiping rooms closes it too.
struct DockSpringRow<Content: View>: View {
    /// The tapped chip's centre, window space. **nil when no folder is open**
    /// (prd §753): the row then carries the room's own seat and its faces
    /// (§754), points at nothing, and sits at the band's leading inset — a tail
    /// aimed at a chip nobody tapped would be the §649 lie told the other way
    /// round.
    let anchorX: CGFloat?
    /// The least the row may sit in from the band's leading edge — the face's
    /// column on the phone (prd §935): with the strip gone from the band, the
    /// capsule landed on the seat's own line and under the face. Zero where
    /// the rail stands, since no seat shares that edge.
    var seatClearance: CGFloat = 0
    /// The row's air off the band's bottom — the seat's own inset on the
    /// phone, so the capsule and the face share one centre line (§935).
    var bottomInset: CGFloat = DS.Space.s2
    /// Built with the anchor's x IN THE ROW'S OWN SPACE, so the content can
    /// flow out of that point (see `DockFolderRow`).
    @ViewBuilder let content: (CGFloat) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bandMinX: CGFloat = 0
    @State private var bandWidth: CGFloat = 0
    @State private var rowWidth: CGFloat = 0

    /// The first seat's half-width — the row starts this far left of the
    /// anchor so the seat is centred on the chip.
    private var seatHalf: CGFloat { DS.Hit.min / 2 }
    private var tail: CGFloat { 10 }

    private var floorLeading: CGFloat { max(DS.Space.s4, seatClearance) }

    private var leading: CGFloat {
        guard let anchorX else { return floorLeading }
        let wanted = anchorX - bandMinX - seatHalf
        let maxLeading = max(floorLeading, bandWidth - rowWidth - DS.Space.s4)
        return min(max(floorLeading, wanted), maxLeading)
    }

    /// Where along the row the anchor falls, 0…1 — measured along the
    /// CONTENT, which is what the tail's offset and the content closure need,
    /// because both live inside the content's own space.
    private var anchorShare: CGFloat {
        guard let anchorX, rowWidth > 0 else { return 0.1 }
        let x = anchorX - bandMinX - leading
        return min(max(x / rowWidth, 0.06), 0.94)
    }

    /// The same chip, as a fraction of the BAND (prd §806, 2026-09-17).
    ///
    /// **A fraction is meaningless without the thing it is a fraction OF, and
    /// these two are fractions of different widths.** `anchorShare` divides by
    /// `rowWidth`, the content's width — about 920pt with Work's twenty
    /// venues. The `.scale` transition below sits on the `ScrollView`, whose
    /// frame is `maxWidth: .infinity`, i.e. the band's ~386pt, and a
    /// `UnitPoint` resolves against the view it is applied to. Handing the
    /// content's fraction to the band's view walked the same quarter down a
    /// street a third as long: measured off a recording of Work closing, the
    /// row gathered at x 285px while its chip sat at x 754px — 143pt adrift,
    /// over empty dock. So the close read as the row shrinking away rather
    /// than going back into the chip, and a genie was drafted to say the thing
    /// this transition was already trying to say.
    ///
    /// A category whose venues FIT the band has `rowWidth == bandWidth` and
    /// the two fractions are equal, which is why this survived: it is correct
    /// on the narrow folders and wrong on exactly the wide ones where the
    /// gesture has something to tell you.
    private var bandShare: CGFloat {
        guard let anchorX, bandWidth > 0 else { return 0.1 }
        return min(max((anchorX - bandMinX) / bandWidth, 0.06), 0.94)
    }

    var body: some View {
        // **IN A SCROLL VIEW, SO THE ROW CAN NEVER BE WIDER THAN THE BAND**
        // (measured 2026-09-05): Wallet's nine venues make a row wider than
        // a phone, and a child wider than its proposal grows the band's
        // VStack past the screen — which then CENTRES its children, dragging
        // the whole dock strip ~250pt to the left on every open. A scroll
        // view takes exactly the width it is offered and lets the row run
        // past the edge inside it, which is also the Mac stack's answer to a
        // folder with more in it than fits.
        ScrollView(.horizontal, showsIndicators: false) {
            content(rowWidth * anchorShare)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
                // The tail — a rounded diamond under the row, pointing at the chip.
                .overlay(alignment: .bottomLeading) {
                    if anchorX != nil {
                        RoundedRectangle(cornerRadius: DS.Radius.mark, style: .continuous)
                            .fill(DS.fillStrong)
                            .frame(width: tail, height: tail)
                            .rotationEffect(.degrees(45))
                            .offset(x: rowWidth * anchorShare - tail / 2, y: tail / 2)
                            .allowsHitTesting(false)
                    }
                }
                .padding(.leading, leading)
                .padding(.trailing, DS.Space.s4)
                .padding(.bottom, bottomInset)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollClipDisabled()
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            bandMinX = frame.minX
            bandWidth = frame.width
        }
        // `bandShare`, NEVER `anchorShare` (prd §806): this modifier is on the
        // scroll view, so the UnitPoint is resolved against the BAND's width.
        .transition(reduceMotion
                    ? .opacity
                    : .scale(scale: 0.3, anchor: UnitPoint(x: bandShare, y: 1.15))
                        .combined(with: .opacity))
    }
}

/// The venues of one open category, as a row of marks in a capsule — the
/// content `DockSpringRow` springs up. Marks, not words, and no captions
/// (the venue switcher's own grammar): a recognisable mark in a circle, the
/// lit one ringed, a broken one dashed.
///
/// **THE ROOM'S FACES RIDE THE SAME CAPSULE, AFTER THE VENUES (prd §753,
/// user: "b seems most like a mac dock", then "lets go with B").** They were a
/// third glass strip above this one — two pills of circles stacked over the
/// dock, one pointing and one not, which read as one object repeated. Where
/// you are (the venues) leads, so the tail still lands on a venue over the
/// chip; who you are looking at (the faces) follows a gap. Either half may be
/// empty: a room with one account leaves the venues alone, and a closed folder
/// leaves ONE venue — the room you are standing in (prd §754), never none. The
/// capsule scrolls sideways inside `DockSpringRow`, which is what a long roster
/// needs.
struct DockFolderRow<Faces: View>: View {
    let venues: [String]
    /// False when the venues ride a capsule the faces already hold up (prd
    /// §823): they are part of the room's row at rest, not a folder dealt out
    /// of a chip nobody tapped, so they sit in their seats from the first frame.
    var springs: Bool = true
    /// The room you are standing in — the lit venue.
    let standing: String
    /// **THE ROOM YOU ARE STANDING IN, ALONE AT THE CAPSULE'S HEAD WHILE THE
    /// FOLDER IS SHUT (prd §754, user: "this isn't how we designed the dock,
    /// how a user know they're on forecastor").** Nil when the folder is open,
    /// because `venues` then carries this seat lit among its siblings, and nil
    /// in a room the catalogue gives no category.
    ///
    /// The capsule drew the faces alone once the folder stopped opening on
    /// arrival (2026-09-06): a pill of avatars over a dock whose lit tile said
    /// `Social`, which names the category and never the room. Farcaster and
    /// Bluesky are one tile, so nothing on the screen said which of the two
    /// you were reading. The venues lead in this capsule by §753, and
    /// they lead whether or not the folder is up — one seat when it is shut,
    /// the category's when it is open.
    var lead: String? = nil
    /// Springs the standing room's folder — the lead seat's whole act, and the
    /// same act its dock tile performs (§83: the lit seat may not be a control
    /// that does nothing, and `folderVenue` returns early on the lit one).
    var onOpenFolder: () -> Void = {}
    /// The folder's name, for VoiceOver's group label.
    var category: String = ""
    var compact: Bool = false
    /// The chip's x in this row's space — where the venues flow out from.
    var anchorLocalX: CGFloat = 0
    let onPick: (String) -> Void
    /// The room's face rail, drawn `inFolder` — see the note on the type.
    @ViewBuilder let faces: () -> Faces

    @Environment(BridgeStore.self) private var bridges
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionNS
    /// False on the first frame: every venue sits at the anchor, small and
    /// clear, then springs to its seat. **All of them together since prd §678**
    /// — see the `.animation` in `body`. The cascade this used to carry was
    /// bounded to six seats by §668 (Work's twenty dealt for over a second)
    /// and is now gone entirely, because a slab sized by seats that have not
    /// arrived is a black bar over the feed.
    @State private var flowed = false

    private var markSize: CGFloat { compact ? DS.Face.row : DS.Face.list }
    private static var seatPitch: CGFloat { DS.Hit.min + 2 }

    /// **THE BROKEN SET, ONE PASS PER BODY (prd §668).** `folderVenue` asked
    /// `bridges.bridges.contains { … }` per venue — a linear scan of the whole
    /// store for each of up to twenty marks, on every body build, and this row
    /// rebuilds whenever the room lands (`standing` changes). One filter over
    /// the store, then one `Set` membership per venue.
    private var brokenVenues: Set<String> {
        let attention = Set(bridges.bridges.lazy.filter { $0.status == .attention }.map(\.name))
        guard !attention.isEmpty else { return [] }
        return Set(venues.filter { attention.contains(BridgeCatalog.seatName(forSource: $0)) })
    }

    var body: some View {
        let broken = brokenVenues
        // The container the lit venue's lens morphs within — see `folderVenue`.
        DSGlassContainer(spacing: 2) {
        HStack(spacing: 2) {
            // WHERE YOU ARE, always — one seat with the folder shut (§754),
            // the category's venues with it open. `lead` is nil whenever
            // `venues` is not, so the two never draw together.
            if let lead {
                leadSeat(lead)
            }
            venueSeats(broken: broken)
            // The gap between WHERE and WHO. Spacing, never a line (§8: no
            // hairlines); only drawn when both halves are there.
            if !venues.isEmpty || lead != nil {
                Color.clear.frame(width: DS.Space.s2, height: 1)
            }
            faces()
        }
        }
        .padding(DS.Space.hair)
        // GLASS, not a faint fill (measured 2026-09-05): the row rises above
        // the slab into the band, where the feed's rows pass behind it, and a
        // 16% wash left the marks floating over a headline. It is floating
        // chrome by §8's own definition, and glass is what the floating
        // layer wears.
        .dsGlass(cornerRadius: DS.Radius.pill)
        .clipShape(Capsule(style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("\(category) sources"))
        .onAppear { flowed = !venues.isEmpty }
        // A folder opening over faces that are already up: the seats are
        // new while the row is not, so `onAppear` has long since fired. Reset
        // on the way out and settle on the way in, or the venues would pop
        // in place rather than spring out of the chip (§621).
        .onChange(of: venues.isEmpty) { _, empty in
            flowed = !empty
        }
    }

    /// The lone standing seat, drawn while the folder is shut (prd §754).
    ///
    /// **A MARK, NO WORD** (user, 2026-09-15, choosing it over a nameplate
    /// pairing the mark with the room's name). The row is marks-only by the
    /// venue switcher's own ruling — a seat is an app the person went and
    /// connected, wearing the mark it is known by, so recognition is already
    /// paid for — and a word here would be the one caption in a capsule that
    /// has none, including under the faces beside it (§753).
    ///
    /// It wears the SAME lens as the lit venue and the same `glassEffectID`,
    /// so opening the folder does not swap one selection for another: the lens
    /// travels from this seat to wherever this seat lands among its siblings.
    private func leadSeat(_ venue: String) -> some View {
        Button {
            onOpenFolder()
        } label: {
            BridgeIcon(name: venue, size: markSize, circular: true)
                .padding(DS.Space.s1 + DS.Space.hair)
                .modifier(VenueGlass(on: true, reduceMotion: reduceMotion, ns: selectionNS,
                                     radius: (markSize + 12) / 2))
                .frame(width: DS.Hit.min, height: DS.Hit.min)
                .contentShape(Capsule(style: .circular))
                .dsHover()
        }
        .buttonStyle(PressSpring())
        .dsTooltip(venue)
        // The only naming this control has, the same as every other seat in
        // the row: the mark is the label for everyone who can read it, and
        // this is the label for everyone who cannot.
        .accessibilityLabel(venue)
        .accessibilityAddTraits(.isSelected)
        .accessibilityHint(Text("Shows the other sources in this category"))
    }

    /// The venue seats — the part of the row that flows out of the chip.
    @ViewBuilder
    private func venueSeats(broken: Set<String>) -> some View {
        ForEach(Array(venues.enumerated()), id: \.element) { i, venue in
            // THE FLOW (user, 2026-09-05: "they should flow out of the
            // chip in some springy way and feel sort of fun"): each
            // venue starts on the chip and springs to its seat, one
            // after another — the nearest first — so the row is seen
            // dealt out of the chip rather than switched on.
            let seatX = 2 + CGFloat(i) * Self.seatPitch + DS.Hit.min / 2
            let settled = flowed || reduceMotion || !springs
            folderVenue(venue, broken: broken.contains(venue))
                .scaleEffect(settled ? 1 : 0.3)
                .opacity(settled ? 1 : 0)
                .offset(x: settled ? 0 : anchorLocalX - seatX)
                // **NO CASCADE — THE ROW ARRIVES WHOLE (prd §678, user:
                // "when you click on the 'life' icon it flashes briefly
                // that black bar").** The glass slab below is sized by
                // these seats at their FULL frames — `scaleEffect`,
                // `opacity` and `offset` are render-only and change no
                // layout — so the strip is full width from its first
                // frame while the seats are still invisible behind their
                // delays. The slab's own fade beat them: measured on the
                // Life folder, frames 158-161 are a full-width dark strip
                // lying over a feed heading with two seats on it. The
                // longer the category, the longer that window, which is
                // why Life named itself.
                //
                // Every seat still springs out of the chip — the scale,
                // the fade and the offset from `anchorLocalX` are all
                // untouched, so §621's "flow out of the chip in some
                // springy way" survives. Only the CASCADE goes, and with
                // it the window in which the slab has nothing on it.
                .animation(reduceMotion ? nil : DS.Motion.folder,
                           value: settled)
        }
    }

    private func folderVenue(_ venue: String, broken: Bool) -> some View {
        let lit = venue == standing
        return Button {
            guard !lit else { return }
            DSHaptic.selection()
            onPick(venue)
        } label: {
            BridgeIcon(name: venue, size: markSize, circular: true)
                // 6pt, was 2.5 (measured 2026-09-06): at 2.5 the lens was a
                // rim a hair wider than the mark and did not read as a
                // selection against the row; a lens needs glass on either side
                // of what it frames, the way the rail's slot has.
                .padding(DS.Space.s1 + DS.Space.hair)
                // **THE LIT VENUE SITS IN A GLASS LENS (prd §637, user: "that
                // makes it more cohesive right?").** It wore the same 2.5pt
                // stroked ring the wallet rail did — the last selection in the
                // app drawn as an outline. Same treatment as the rail now: the
                // mark INSIDE an untinted glass circle, applied to the content
                // rather than behind it (iOS 26 hoists glass above content, so
                // a background lens hides what it is meant to frame), morphing
                // between venues through the row's `DSGlassContainer` by
                // `glassEffectID`. The mark keeps its own colour — §359's
                // reason a fill could never speak on a brand mark still holds,
                // and a lens says "this one" without painting it.
                .modifier(VenueGlass(on: lit, reduceMotion: reduceMotion, ns: selectionNS,
                                     radius: (markSize + 12) / 2))
                .overlay {
                    if !lit, broken {
                        Capsule(style: .circular)
                            .strokeBorder(DS.attention,
                                          style: StrokeStyle(lineWidth: 2.5, dash: [3, 3]))
                    }
                }
                // DRAWN 36, TARGETED 44 — the switcher's own correction.
                .frame(width: DS.Hit.min, height: DS.Hit.min)
                .contentShape(Capsule(style: .circular))
                .dsHover()
        }
        .buttonStyle(PressSpring())
        .dsTooltip(broken ? String(localized: "\(venue), needs reconnecting") : venue)
        .accessibilityLabel(broken ? String(localized: "\(venue), needs reconnecting") : venue)
        .accessibilityAddTraits(lit ? .isSelected : [])
    }
}

/// The lit venue's lens — `FaceScopeRail.PickGlass`'s twin (prd §637): glass
/// applied to the mark's own content, never behind it, morphing between
/// venues by id inside the row's container. Reduce Motion drops the id so the
/// lens appears rather than slides; Reduce Transparency plates it via the
/// token.
private struct VenueGlass: ViewModifier {
    let on: Bool
    let reduceMotion: Bool
    let ns: Namespace.ID
    let radius: CGFloat
    @ViewBuilder
    func body(content: Content) -> some View {
        if on {
            content.dsGlass(cornerRadius: radius,
                            glassID: reduceMotion ? nil : "venueSelection",
                            in: reduceMotion ? nil : ns)
        } else {
            content
        }
    }
}
