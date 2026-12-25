import SwiftUI

// MARK: - What is left of the room head

/// The head card template and its eight app cards are gone: no page on the
/// phone was handed a head. What stays is the spacing other blocks share.
extension DSRoomChassis {

    /// THE HEIGHT OF EVERY HEAD'S DRAWING (user: "it would be nice if
    /// they are all the same size … should all the charts be the same size on
    /// the chart rooms"). A runway rail, a span strip and a metric disc drew at
    /// 33, 38 and 56pt, so two chart rooms side by side never read as siblings.
    /// Each now draws into this box, and its axis words sit under it.
    ///
    /// 56 is the metric disc's own size (`AssetRosterSlot.markSize`), the one
    /// drawing that could not shrink without losing its curve. A strip's
    /// columns grow to fill it; a rail's track sits at its middle. The wallet
    /// and devnet rooms draw into `visualSlot` and are not governed by this.
    static let figureHeight: CGFloat = 56
}

private struct DSRoomHeadInWellKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var dsRoomHeadInWell: Bool {
        get { self[DSRoomHeadInWellKey.self] }
        set { self[DSRoomHeadInWellKey.self] = newValue }
    }
}

extension View {
    /// The head's own block: the inset and the full width. One definition, so a
    /// scoped head (Privacy Pools) and every `DSRoomChassis.Head` are laid out
    /// the same.
    ///
    /// **IT DRAWS NO PLATE (user: "again here, we don't want cards
    /// that are like this").** It was `dsRoomHeadCard()` and it applied
    /// `dsWidgetSurface` — the elevated card. That surface has now been taken
    /// off every other kind of block in the app, one report at a time: the feed's
    /// row plates, the reading cover's own deck, every account
    /// page, the wallet family's Actions and Readings. The head
    /// was the last, and it is the biggest — a Safe room's head is a number, a
    /// warning and three rows, so the plate was a card the height of half a
    /// screen.
    ///
    /// **The words stand in the rows' column.** The change kept both halves
    /// of the `s4` padding so removing the plate moved nothing sideways; that
    /// left a head's words 3pt further in than every feed row under it. The
    /// horizontal half is `s3` now — `dsRoomHeadPlacement`'s `s4` plus this is
    /// `DSRoomChassis.leadInset`, the rows' own edge. The vertical half stays,
    /// and `LeadFit`'s box is spelled against it.
    ///
    /// **THE WELL IS WITHDRAWN (user: "Go with no well
    /// everywhere").** The box keeps every point of its size and place — the
    /// padding below is the slot's, so the words still stand at `leadInset`
    /// and the tiles at one y — and draws no fill: the thing in it stands on
    /// the page like the rows under it. What was said of the well, kept for
    /// the geometry it set:
    ///
    /// **AND IT SITS IN A WELL (user: "proposed with the well").**
    /// Not a plate: the no-lift rule stands, and `dsWell` is the RECESSED
    /// rung it names as outside that rule — a faint fill, no shadow, no edge.
    /// The one-height rule gave every lead one height and nothing drew it, so a short head
    /// read as a line and a gap. The well is that box made visible, in every
    /// room at once because every lead's layout is this one definition: its
    /// edge is `DSRoomChassis.inset` from the screen, the words stand `s3`
    /// inside it at `leadInset`, the rows' column.
    func dsRoomHeadBlock() -> some View {
        modifier(DSRoomHeadWell())
    }

    /// Where a head stands in the feed. `FeedScreen.insightSection` presents
    /// every head edge-to-edge on purpose, so the margin is the head's — the
    /// Altana head that ran flush to both screen edges is what happens
    /// when a card forgets it.
    ///
    /// **And the air under it is the lead's.** Every lead — a head,
    /// a hero, the cover — ends `leadGap` above the first day, so the divider
    /// lands at one y in every room.
    func dsRoomHeadPlacement(top: CGFloat = DS.Space.s2) -> some View {
        modifier(DSRoomHeadPlacement(top: top))
    }
}

struct DSRoomHeadPlacement: ViewModifier {
    let top: CGFloat
    @Environment(\.dsRoomHeadInWell) private var inWell
    func body(content: Content) -> some View {
        if inWell {
            content
        } else {
            content
                .padding(.horizontal, DS.Space.s4)
                .padding(.top, top)
                .padding(.bottom, DSRoomChassis.leadGap)
        }
    }
}

/// `dsRoomHeadBlock`'s body, as a modifier so it can read where it stands.
struct DSRoomHeadWell: ViewModifier {
    @Environment(\.dsRoomHeadInWell) private var inWell
    func body(content: Content) -> some View {
        if inWell {
            content.frame(maxWidth: .infinity, alignment: .leading)
        } else {
            content
                .padding(.horizontal, DS.Space.s3)
                .padding(.top, DS.Space.s4)
                .padding(.bottom, DS.Space.s4)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
