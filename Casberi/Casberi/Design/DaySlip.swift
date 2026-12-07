import SwiftUI

/// **A DAY ON A SLIP (2026-12-07).** The user: "what if each section in the
/// transaction list was on a slip w/ torn edges" — then "yea do it". On
/// Transactions every settled day is a receipt: a day is a run of List
/// rows, so the slip is painted piece by piece as each row's background
/// (through `FeedRowBackground`): the header's piece opens it, the rows
/// carry it, the last row's piece tears it with Statement's teeth
/// (`MoveReceiptTornEdge`). Under way and Needs you stay off the paper:
/// that money is still moving. The second exception to the no-plates law
/// (design-system.md), after Account's.
enum DaySlip {
    enum Part { case head, middle, tail, whole }

    /// The gap above a slip: the air between days stands OUTSIDE the paper.
    static let gap: CGFloat = DS.Space.s4
    /// The paper's margin at the screen's edges.
    static let margin: CGFloat = DS.Space.s2
    /// Under the last row, so its words clear the teeth.
    static let tail: CGFloat = DS.Space.s2 + MoveReceiptTornEdge.depth
}

/// One row's piece of the day's slip.
struct DaySlipPiece: View {
    let part: DaySlip.Part
    /// Air above the paper on a head piece (the gap between days).
    var above: CGFloat = 0

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear
            switch part {
            case .middle:
                Rectangle().fill(DS.receiptPaper)
            case .head:
                UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6, style: .continuous)
                    .fill(DS.receiptPaper)
                    .padding(.top, above)
            case .tail:
                MoveReceiptTornEdge().fill(DS.receiptPaper)
            case .whole:
                MoveReceiptTornEdge().fill(DS.receiptPaper)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6, style: .continuous))
                    .padding(.top, above)
            }
        }
        .padding(.horizontal, DaySlip.margin)
    }
}

struct DaySlipSlot: Equatable {
    let part: DaySlip.Part
    let above: CGFloat
}

private struct DaySlipPieceKey: EnvironmentKey {
    static let defaultValue: DaySlipSlot? = nil
}

extension EnvironmentValues {
    /// This row's piece of its day's slip, read by `FeedRowBackground`.
    var daySlipPiece: DaySlipSlot? {
        get { self[DaySlipPieceKey.self] }
        set { self[DaySlipPieceKey.self] = newValue }
    }
}

extension View {
    /// Paints this row's piece of its day's slip; nil paints none.
    func daySlip(_ part: DaySlip.Part?, above: CGFloat = 0) -> some View {
        environment(\.daySlipPiece, part.map { DaySlipSlot(part: $0, above: above) })
    }
}
