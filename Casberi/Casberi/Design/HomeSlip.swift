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
    enum Part { case head, line, foot }
    let part: Part

    /// The space under the card, before the five places.
    static let gap: CGFloat = DS.Space.s2
    /// How far a shape runs past its row so the clip takes its other end.
    private static let over: CGFloat = DS.Space.s8

    /// The paper stands a margin outside the rows' column, so no word moves.
    static var margin: CGFloat { DSRoomChassis.rowInset - DS.Space.s4 }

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
            // Rounded, never torn (owner, 2026-12-14: "no torn marks"):
            // the head's shoulders turned over, the same corner.
            MoveSlipEdge(torn: false)
                .fill(DS.receiptPaper)
                .rotationEffect(.degrees(180))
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

/// The dots from one of Home's five places to its figure, as an index runs
/// a title to its page (owner, 2026-12-14). Never a line: dots in the
/// tertiary ink, carrying the eye across, a quiet part of the row.
struct HomeLeader: View {
    var body: some View {
        HomeLeaderPath()
            .stroke(DS.textTertiary, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0, 7]))
            .frame(height: 2)
            // Room for a few dots at least, or the row stacks instead.
            .frame(minWidth: DS.Space.s6, maxWidth: .infinity)
            // On the words' baseline, as printed leaders sit.
            .offset(y: 5)
            .accessibilityHidden(true)
    }
}

private struct HomeLeaderPath: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + 1, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX - 1, y: rect.midY))
        return p
    }
}

