import SwiftUI

/// **SPENDING'S BOX (prd §1468, §1480): a statement, no plate.** The
/// window's total and the line against the last window to the same point
/// (Home's own words, §1201), the running line (§1480 item 14), then the
/// window's two words as slim text (§942). Recurring, The rest and Fees
/// became the doors under the tiles (§1480 item 5). Nothing is coloured (§83).
struct WalletSpendingFigure: View {
    let reading: Spending.Reading
    let window: Spending.Window
    let onPick: (Spending.Window) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Text(verbatim: FeedScreen.spendingTotal(reading, window: window, mask: mask))
                .dsText(.heading24).foregroundStyle(DS.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .contentTransition(.numericText(value: reading.total))
                .animation(reduceMotion ? nil : DS.Motion.standard, value: reading.total)
            if let compare = FeedScreen.spendingCompare(reading, window: window, mask: mask) {
                Text(verbatim: compare)
                    .dsText(.subhead12).foregroundStyle(DS.textTertiary)
                    .lineLimit(1)
            }
            // **THE THREE ROWS ARE DOORS NOW (prd §1480 item 5):**
            // Subscriptions, Places and Fees stand under the tiles, each
            // opening its page, so the box says the window and its total.
            //
            // **THE RUNNING LINE (prd §1480 item 14):** what the window had
            // spent by each day, ending on today at the total. It takes the
            // height the box leaves, as Home's line does (§1102), and the
            // charts' tint, never a state colour (§83). A window's first
            // day is one point, and draws no line.
            //
            // **THE PACE (prd §1662):** the line spans the whole window and
            // stops at today, over the last window's line, whole, in grey.
            // So a first day draws too once there is a last window: its one
            // point, at the left, under last month's.
            if reading.running.count > 1 || !reading.lastRunning.isEmpty {
                GeometryReader { geo in
                    TokenChartPlot(chart: TokenChart(closes: reading.running,
                                                     price: reading.total, change: 0),
                                   // The Wallet's one chart ink (prd §1731,
                                   // retiring the tint here): this window
                                   // white, the last one grey behind it.
                                   accent: DS.textPrimary, height: geo.size.height, pulses: false,
                                   lineWidth: 2.6, fillOpacity: 0.1,
                                   endpointDot: true, fillsToLow: true,
                                   behind: reading.lastRunning,
                                   xSpan: Double(max(reading.windowDays - 1, 1)))
                }
                .frame(minHeight: 0, maxHeight: .infinity)
                .layoutPriority(-1)
                .padding(.top, DS.Space.s3)
                // The end dot's radius, inside the slot's clip (prd §1731).
                .padding(.trailing, 4)
                .accessibilityElement()
                .accessibilityLabel(Text("Spending so far, day by day"))
                // **THE GREY LINE'S NAME STANDS UNDER THE CHART:** inside it
                // the words sat on the baseline and the grey line's own rise
                // ran through them, so it is a line of its own, under the
                // grey line's end.
                if let pace = FeedScreen.spendingPace(reading, window: window, mask: mask) {
                    Text(verbatim: pace)
                        .dsText(.subhead12).foregroundStyle(DS.textTertiary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            } else if let pace = FeedScreen.spendingPace(reading, window: window, mask: mask) {
                // No line to label: the last window keeps its sentence.
                Text(verbatim: pace)
                    .dsText(.subhead12).foregroundStyle(DS.textTertiary)
                    .lineLimit(1)
            }
            HStack(spacing: DS.Space.s4) {
                // Yours · Everything leads the foot (prd §1526); the window
                // follows it at the left edge (design pass D8, 2026-12-10).
                WalletWhoseSwitch()
                DSRangeChips(ranges: Spending.Window.allCases, range: window,
                             label: Self.label, slim: true, reads: true, onPick: onPick)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
            }
            .padding(.top, DS.Space.s2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
    }

    /// The Fees door's line (prd §1476 item 3, §1480): "Not in the total",
    /// or "From Oct 23" while a send in the window carries no fee yet.
    static func feesLine(_ reading: Spending.Reading, mask: String?) -> String {
        guard mask == nil, let from = reading.feesFrom else { return String(localized: "Not in the total") }
        let day = from.formatted(.dateTime.month(.abbreviated).day())
        return String(localized: "From \(day) · not in the total")
    }

    static func label(_ window: Spending.Window) -> String {
        switch window {
        case .week:  return String(localized: "Week")
        case .month: return String(localized: "Month")
        }
    }
}
