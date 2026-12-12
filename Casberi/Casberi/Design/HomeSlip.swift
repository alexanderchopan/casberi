import SwiftUI

/// **HOME'S MONEY IS ON A SLIP (user, 2026-12-12, of the mock with every
/// line on it: "ok build it").** The balance and its lines stand on one
/// piece of the receipts' paper, torn off above the feed. The paper is drawn
/// behind the head's own list rows, a part a row, so each line keeps its
/// door, its pitch and the scroll's anchor. Nothing on it says the balance
/// is fine: a line at its foot speaks only when a reading is behind.
struct HomeSlipPaper: View {
    enum Part { case head, line, foot }
    let part: Part

    /// The space under the torn edge, before the feed.
    static let gap: CGFloat = DS.Space.s4
    /// How far a shape runs past its row so the clip takes its other end.
    private static let over: CGFloat = DS.Space.s8

    /// The paper stands a margin outside the rows' column, so no word moves.
    private static var margin: CGFloat { DSRoomChassis.rowInset - DS.Space.s4 }

    var body: some View {
        paper.padding(.horizontal, Self.margin)
    }

    @ViewBuilder
    private var paper: some View {
        switch part {
        case .head:
            MoveSlipEdge(torn: false)
                .fill(DS.receiptPaper)
                .padding(.bottom, -Self.over)
                .clipped()
                .padding(.top, DS.Space.s2)
        case .line:
            Rectangle().fill(DS.receiptPaper)
        case .foot:
            MoveSlipEdge(torn: true)
                .fill(DS.receiptPaper)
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
