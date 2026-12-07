import SwiftUI

/// **STATEMENT (2026-12-06, was Spending).** The month as a statement: one
/// straight torn slip — Places and Subscriptions, what they add up to as
/// Spent, then Fees and what came in — each line a door to its own page,
/// and under it Earlier, the last six months as bars and rows. Round-ups is
/// not on it: it is Home's row, never part of Spent.
extension FeedScreen {

    /// The slip's line pitch.
    static let statementPitch: CGFloat = 28

    /// **THE SLIP, IN THE BOX.** The window's words over a straight strip of
    /// Move's receipt paper (`MoveReceiptTornEdge`, no tilt: it is a page's
    /// statement, not a receipt just printed).
    @ViewBuilder
    var walletStatementFigure: some View {
        let reading = SpendingReading.shared
        let page = reading.page
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            Text(verbatim: Self.statementWords(page, window: reading.window, mask: mask))
                .dsText(.fact15).foregroundStyle(DS.textSecondary)
                .lineLimit(2)
            VStack(spacing: 0) {
                statementLine(WalletSection.placesLabel(alone: page.subscriptions.isEmpty), figure: mask ?? AppleWalletRoom.money(page.rest, "USD"),
                              opens: !page.places.isEmpty) { chrome.walletSection = .places }
                statementLine(WalletSection.subscriptions.label,
                              figure: mask ?? AppleWalletRoom.money(page.recurring, "USD"),
                              opens: true) { chrome.walletSection = .subscriptions }
                HStack {
                    Text("Spent").dsText(.heading20).fontWeight(.heavy)
                    Spacer(minLength: DS.Space.s2)
                    Text(verbatim: mask ?? AppleWalletRoom.money(page.total, "USD"))
                        .dsText(.heading20).fontWeight(.heavy).monospacedDigit()
                        .contentTransition(.numericText(value: page.total))
                }
                .foregroundStyle(DS.textPrimary)
                .frame(minHeight: Self.statementPitch + DS.Space.s2)
                .accessibilityElement(children: .combine)
                // Fees and Came in stand outside Spent, and only when there
                // is something to say: a $0.00 line is a line about nothing.
                if !page.fees.isEmpty {
                    statementLine(WalletSection.fees.label, figure: mask ?? AppleWalletRoom.money(page.feesTotal, "USD"),
                                  opens: true) { chrome.walletSection = .fees }
                }
                if reading.cameIn >= 0.005 {
                    statementLine(String(localized: "Came in"), figure: mask ?? AppleWalletRoom.money(reading.cameIn, "USD"),
                                  opens: false) {}
                }
            }
            .padding(.horizontal, MoveReceiptPaperMetrics.inset)
            .padding(.top, DS.Space.s2)
            .padding(.bottom, DS.Space.s2 + MoveReceiptTornEdge.depth)
            .background(DS.receiptPaper, in: MoveReceiptTornEdge())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
    }

    /// One line of the slip: a grey name, a white figure, and a chevron when
    /// it opens a page. A line with nothing behind it is a fact, no chevron
    /// and no press (prd §83).
    @ViewBuilder
    private func statementLine(_ name: String, figure: String, opens: Bool,
                               action: @escaping () -> Void) -> some View {
        let row = HStack(spacing: DS.Space.s2) {
            Text(verbatim: name).dsText(.fact15).foregroundStyle(DS.textSecondary)
            Spacer(minLength: DS.Space.s2)
            Text(verbatim: figure).dsText(.fact15).monospacedDigit().foregroundStyle(DS.textPrimary)
            if opens {
                Image(systemName: "chevron.right")
                    .dsGlyph(.tick, weight: .bold)
                    .foregroundStyle(DS.textSecondary)
            }
        }
        .frame(minHeight: Self.statementPitch)
        .contentShape(Rectangle())
        .dsTapTarget()
        if opens {
            Button {
                DSHaptic.selection()
                action()
            } label: { row }
            .buttonStyle(RowPress())
        } else {
            row.accessibilityElement(children: .combine)
        }
    }

    /// "December so far · $280 less than this point in November", "This
    /// week so far" — against the same point, as every Spending figure is;
    /// under Hide balances the window alone.
    static func statementWords(_ reading: Spending.Reading, window: Spending.Window,
                               now: Date = .now, mask: String?) -> String {
        let lead: String
        switch window {
        case .month: lead = String(localized: "\(now.formatted(.dateTime.month(.wide))) so far")
        case .week: lead = String(localized: "This week so far")
        }
        guard mask == nil, let earlier = reading.earlier else { return lead }
        return "\(lead) · \(spendingAgainst(reading.total, earlier: earlier, window: window, now: now, point: true))"
    }

    /// **EARLIER:** the months the reading holds as bars, this one last and
    /// white, then each month as a row, newest first. Facts, never doors:
    /// no page holds a past month.
    @ViewBuilder
    var walletStatementEarlier: some View {
        let months = SpendingReading.shared.months
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        if months.count > 1 {
            walletCard(String(localized: "Earlier"), glyph: WalletSection.spending.glyph) {
                StatementMonthBars(months: months)
                    .frame(height: 96)
                    .padding(.vertical, DS.Space.s2)
                    .walletListRow()
                ForEach(months.dropLast().reversed(), id: \.start) { month in
                    HStack {
                        Text(verbatim: month.start.formatted(.dateTime.month(.wide)))
                            .dsText(.fact15).foregroundStyle(DS.textPrimary)
                        Spacer(minLength: DS.Space.s2)
                        Text(verbatim: mask ?? AppleWalletRoom.money(month.usd, "USD"))
                            .dsText(.price17).monospacedDigit().foregroundStyle(DS.textPrimary)
                    }
                    .accessibilityElement(children: .combine)
                    .walletListRow()
                }
            }
        }
    }
}

/// Six months as bars, oldest first: past months grey, this one white, each
/// named under it by its first letter. Heights share one scale; no figures
/// on the bars (the rows say them).
struct StatementMonthBars: View {
    let months: [Spending.Month]

    var body: some View {
        let top = max(months.map(\.usd).max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: DS.Space.s3) {
            ForEach(Array(months.enumerated()), id: \.element.start) { i, month in
                let last = i == months.count - 1
                VStack(spacing: DS.Space.s1) {
                    GeometryReader { geo in
                        VStack {
                            Spacer(minLength: 0)
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(last ? DS.textPrimary : DS.textTertiary)
                                .frame(width: min(geo.size.width, 28),
                                       height: max(2, geo.size.height * month.usd / top))
                                .frame(maxWidth: .infinity)
                        }
                    }
                    Text(verbatim: month.start.formatted(.dateTime.month(.narrow)))
                        .dsText(.subhead12)
                        .foregroundStyle(last ? DS.textPrimary : DS.textTertiary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Spent each month"))
    }
}
