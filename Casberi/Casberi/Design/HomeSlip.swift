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
    /// The space under it before the next thing.
    var air: CGFloat = HomeSlipPaper.gap
    /// The balance's green (`DS.balanceCard`), or the grey of a card with no
    /// balance on it yet.
    var ground: Color = HomeSlipPaper.fill

    /// The feed's own grey (owner, 2026-12-15: "the bubbles aren't as dark as
    /// they are in the feed"); what asks for you alone keeps the lighter one.
    static let fill = DSBubble.news
    /// **THE AIR BETWEEN TWO THINGS IS MORE THAN THE AIR INSIDE ONE (owner,
    /// 2026-12-16: "need more space between them on purpose so it looks like
    /// we aren't trying to jam" it).** Every gap on Home was the same 10pt,
    /// in a card and between two, so nothing stood apart. This is the space
    /// between cards: as wide as still leaves the balance, what you hold
    /// and Transactions whole on one screen ("needs to fit on one screen").
    static let gap: CGFloat = 20
    /// Over and under the holdings' chips alike: a pick changes the balance
    /// above them and the card below, so they stand between the two (owner,
    /// 2026-12-16; 20 over and 14 under read as the card's alone).
    static let near: CGFloat = 12
    /// A card's own air over and under its words, the same to the eye as
    /// the air beside them (`DS.Space.s4`).
    static let pad: CGFloat = DS.Space.s4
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
                .fill(ground)
                .padding(.bottom, -Self.over)
                .clipped()
        case .whole:
            UnevenRoundedRectangle(topLeadingRadius: Self.corner, bottomLeadingRadius: Self.corner / 4,
                                   bottomTrailingRadius: Self.corner, topTrailingRadius: Self.corner, style: .continuous)
                .fill(ground)
                .padding(.bottom, air)
        case .line:
            Rectangle().fill(ground)
        case .foot:
            // Never torn (owner, 2026-12-14: "no torn marks"): a told
            // bubble's foot, its point at the leading corner.
            // Circular, never continuous: a continuous corner starts half
            // again as high, above this short row, and the line over it
            // left a step in the edge.
            UnevenRoundedRectangle(bottomLeadingRadius: Self.corner / 4, bottomTrailingRadius: Self.corner, style: .circular)
                .fill(ground)
                .padding(.top, -Self.over)
                .clipped()
                .padding(.bottom, air)
        }
    }
}

extension View {
    /// A head row on Home's slip.
    func homeSlipRow(_ part: HomeSlipPaper.Part = .line, air: CGFloat = HomeSlipPaper.gap,
                     ground: Color = HomeSlipPaper.fill) -> some View {
        listRowBackground(HomeSlipPaper(part: part, air: air, ground: ground))
    }
}
