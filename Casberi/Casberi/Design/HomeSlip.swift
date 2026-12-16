import SwiftUI

/// **HOME'S MONEY IS ON A SLIP (user, 2026-12-12, of the mock with every
/// line on it: "ok build it").** The balance and its lines stand on one
/// piece of the receipts' paper, a card with rounded corners above the five
/// places (owner, 2026-12-14: the places that do not add up left the paper,
/// and the tear went with the marker loop: "people will laugh"). The paper is drawn
/// behind the head's own list rows, a part a row, so each line keeps its
/// door, its pitch and the scroll's anchor. Nothing on it says the balance
/// is fine: a line at its foot speaks only when a reading is behind.
struct HomeSlipPaper: View {
    /// `whole` is a card with nothing to say at its foot.
    enum Part { case head, line, foot, whole }
    let part: Part

    /// The feed's own grey (owner, 2026-12-15: "the bubbles aren't as dark as
    /// they are in the feed"); what asks for you alone keeps the lighter one.
    static let fill = DSBubble.news
    /// The space under the card, before the five places.
    static let gap: CGFloat = DS.Space.s2
    /// How far a shape runs past its row so the clip takes its other end.
    private static let over: CGFloat = DS.Space.s8

    /// The paper stands a margin outside the rows' column, so no word moves.
    /// The feed's bubbles share this edge (`DSThreadRun`).
    static var margin: CGFloat { DSRoomChassis.rowInset - DS.Space.s4 }
    /// **THE BALANCE IS THE FIRST MESSAGE (owner, 2026-12-14, canvas "Home as
    /// a chat", E).** A bubble never spans the thread, so the paper stops
    /// this far short of where the rows end, and its words with it.
    /// The places' bubble stops as far short of the other edge.
    /// Its words then start in the holdings' names' column, over them.
    static let short: CGFloat = DS.Mark.row + DS.Space.s4
    /// Where a line on the paper ends.
    static var lineTrailing: CGFloat { DSRoomChassis.rowInset + moneyShort }
    /// The balance ends where the holdings card under it does (2026-12-16):
    /// 18pt short of it, the two edges read as a miss, not as a bubble. A
    /// larger figure too (owner, 2026-12-15: "you can make the balance bigger no?").
    static let moneyShort: CGFloat = 0
    /// The bubble's corner, a step rounder than the feed's for its size.
    static let corner: CGFloat = 28

    var body: some View {
        paper
            .padding(.leading, Self.margin)
            .padding(.trailing, Self.margin + Self.moneyShort)
    }

    @ViewBuilder
    private var paper: some View {
        switch part {
        case .head:
            UnevenRoundedRectangle(topLeadingRadius: Self.corner, topTrailingRadius: Self.corner, style: .continuous)
                .fill(Self.fill)
                .padding(.bottom, -Self.over)
                .clipped()
                .padding(.top, DS.Space.s2)
        case .whole:
            UnevenRoundedRectangle(topLeadingRadius: Self.corner, bottomLeadingRadius: Self.corner / 4,
                                   bottomTrailingRadius: Self.corner, topTrailingRadius: Self.corner, style: .continuous)
                .fill(Self.fill)
                .padding(.top, DS.Space.s2)
                .padding(.bottom, Self.gap)
        case .line:
            Rectangle().fill(Self.fill)
        case .foot:
            // Never torn (owner, 2026-12-14: "no torn marks"): a told
            // bubble's foot, its point at the leading corner.
            // Circular, never continuous: a continuous corner starts half
            // again as high, above this short row, and the line over it
            // left a step in the edge.
            UnevenRoundedRectangle(bottomLeadingRadius: Self.corner / 4, bottomTrailingRadius: Self.corner, style: .circular)
                .fill(Self.fill)
                .padding(.top, -Self.over)
                .clipped()
                .padding(.bottom, Self.gap)
        }
    }
}

extension View {
    /// A head row on Home's slip.
    func homeSlipRow(_ part: HomeSlipPaper.Part = .line) -> some View {
        listRowBackground(HomeSlipPaper(part: part))
    }
}
