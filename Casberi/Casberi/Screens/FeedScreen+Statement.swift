import SwiftUI

/// **STATEMENT (2026-12-06, was Spending), drawn to the canvas "Activity —
/// information architecture options" (2026-12-07).** The month as a
/// statement: the window's words, then Move's receipt paper set straight
/// (`MoveReceiptPaper`, `tilts: false`) holding `AccountLine`s — Places,
/// Subscriptions and Fees, each a door; Spent, what they add up to; what
/// came in, a paper line — and Earlier under it: the months as bars, then as
/// lines. Every piece is a template: nothing here is drawn by hand. Round-ups is Home's row, never on the slip and
/// never part of Spent. Places, Fees and Round-ups each lead with their own
/// figure, never the statement's.
extension FeedScreen {


    /// **SPENT IS THE SLIP'S LINES ADDED UP:** places, subscriptions and the
    /// network fees your sends paid. Round-ups are kept, never spent.
    static func statementSpent(_ reading: Spending.Reading) -> Double {
        reading.total + reading.feesTotal
    }

    /// Home's Statement line: "$539 in December", the slip's Spent.
    static func statementSpentWords(_ reading: Spending.Reading, window: Spending.Window,
                                    now: Date = .now, mask: String?) -> String {
        var spent = reading
        spent.total = statementSpent(reading)
        return spendingTotal(spent, window: window, now: now, mask: mask)
    }

    // MARK: - Statement

    /// The box, hugging what it holds: the words, then the slip, teeth and all.
    @ViewBuilder
    var walletStatementFigure: some View {
        let reading = SpendingReading.shared
        let page = reading.page
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let spent = Self.statementSpent(page)
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            Text(verbatim: Self.statementWords(page, window: reading.window, mask: mask))
                .dsText(.fact15).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            MoveReceiptPaper(tilts: false) {
                VStack(spacing: 0) {
                    AccountLine(label: WalletSection.placesLabel(alone: page.subscriptions.isEmpty),
                                value: mask ?? AppleWalletRoom.money(page.rest, "USD"), ink: DS.textPrimary,
                                end: page.places.isEmpty ? .states : .opens,
                                action: page.places.isEmpty ? nil : { chrome.walletSection = .places })
                    AccountLine(label: WalletSection.subscriptions.label,
                                value: mask ?? AppleWalletRoom.money(page.recurring, "USD"), ink: DS.textPrimary,
                                end: .opens, action: { chrome.walletSection = .subscriptions })
                    // Fees and Came in only when there is something (product.md).
                    if page.feesTotal > 0 || !page.fees.isEmpty {
                    AccountLine(label: WalletSection.fees.label, value: mask ?? AppleWalletRoom.money(page.feesTotal, "USD"), ink: DS.textPrimary,
                                end: page.fees.isEmpty ? .states : .opens,
                                action: page.fees.isEmpty ? nil : { chrome.walletSection = .fees })
                    }
                    AccountLine(label: String(localized: "Spent"),
                                value: mask ?? AppleWalletRoom.money(spent, "USD"), ink: DS.textPrimary)
                    if reading.cameIn > 0 {
                        MoveReceiptPaperLine(name: String(localized: "Came in"),
                                             value: mask ?? AppleWalletRoom.money(reading.cameIn, "USD"),
                                             ink: DS.textSecondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
    }

    /// "December so far · $280 less than this point in November", "This
    /// week so far"; under Hide balances the window alone.
    static func statementWords(_ reading: Spending.Reading, window: Spending.Window,
                               now: Date = .now, mask: String?) -> String {
        let past = SpendingReading.shared.month != nil
        let at = SpendingReading.clock(month: SpendingReading.shared.month, now: now)
        let lead: String
        switch window {
        case _ where past: lead = String(localized: "All of \(at.formatted(.dateTime.month(.wide)))")
        case .month: lead = String(localized: "\(now.formatted(.dateTime.month(.wide))) so far")
        case .week: lead = String(localized: "This week so far")
        }
        guard mask == nil, let earlier = reading.earlier else { return lead }
        return "\(lead) · \(spendingAgainst(reading.total, earlier: earlier, window: window, now: at, point: !past))"
    }

    /// **EARLIER:** the months as bars, this one white, then each past month
    /// as a line, newest first, each a door to that month's statement.
    @ViewBuilder
    var walletStatementEarlier: some View {
        let months = SpendingReading.shared.months
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        if months.count > 1, SpendingReading.shared.month == nil {
            walletCard(String(localized: "Earlier"), glyph: WalletSection.spending.glyph) {
                StatementMonthBars(months: months)
                    .frame(height: 96)
                    .padding(.top, DS.Space.s3)
                    .padding(.bottom, DS.Space.s2)
                    .walletListRow()
                // Each past month is a door to its own statement (the board's
                // chevrons): the page reads that month whole, back returns.
                ForEach(months.dropLast().reversed(), id: \.start) { month in
                    AccountLine(label: month.start.formatted(.dateTime.month(.wide)),
                                value: mask ?? AppleWalletRoom.money(month.usd, "USD"), ink: DS.textPrimary,
                                end: .opens,
                                action: { withAnimation(DS.Motion.standard) { SpendingReading.shared.show(month: month.start) } })
                        .walletListRow()
                }
            }
        }
    }

    // MARK: - Places: the figure, the line by day, then the places

    @ViewBuilder
    var walletPlacesFigure: some View {
        let reading = SpendingReading.shared
        let page = reading.page
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Text(verbatim: mask ?? AppleWalletRoom.money(page.rest, "USD"))
                .dsText(.price40).monospacedDigit().foregroundStyle(DS.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText(value: page.rest))
            if mask == nil, let earlier = page.earlierRest {
                Text(verbatim: Self.spendingAgainst(page.rest, earlier: earlier, window: reading.window,
                                                    now: SpendingReading.clock(month: reading.month, now: .now),
                                                    point: reading.month == nil))
                    .dsText(.fact15).foregroundStyle(DS.textSecondary).lineLimit(1)
            }
            if page.restRunning.count > 1 {
                TokenChartPlot(chart: TokenChart(closes: page.restRunning, price: page.rest, change: 0),
                               accent: DS.textPrimary, height: 56, pulses: false,
                               lineWidth: 2.5, fillOpacity: 0,
                               endpointDot: true, fillsToLow: true,
                               behind: page.lastRestRunning,
                               xSpan: Double(max(page.windowDays - 1, 1)))
                    .frame(height: 56)
                    .padding(.top, DS.Space.s3)
                    .padding(.trailing, 4)
                    .accessibilityElement()
                    .accessibilityLabel(Text("Spent at places, day by day"))
                HStack {
                    let at = SpendingReading.clock(month: reading.month, now: .now)
                    Text(verbatim: Self.statementAxisStart(reading.window, now: at))
                    Spacer()
                    Text(verbatim: Self.statementAxisEnd(reading.window, now: at))
                }
                .dsText(.subhead12).foregroundStyle(DS.textSecondary)
                .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    static func statementAxisStart(_ window: Spending.Window, now: Date = .now) -> String {
        guard let bounds = Spending.bounds(window, now: now) else { return "" }
        return bounds.start.formatted(.dateTime.month(.abbreviated).day())
    }

    static func statementAxisEnd(_ window: Spending.Window, now: Date = .now) -> String {
        let unit: Calendar.Component = window == .month ? .month : .weekOfYear
        guard let span = Calendar.current.dateInterval(of: unit, for: now) else { return "" }
        return span.end.addingTimeInterval(-1).formatted(.dateTime.month(.abbreviated).day())
    }

    /// A place's row on Places: its name, how many visits, what it cost.
    /// The figure above carries the comparison, so the row does not.
    /// Each place is a door: its charges, in a tray. A Feed row is its own
    /// door and draws no chevron (prd §1272).
    func statementPlaceRow(_ place: Spending.Place, mask: String?) -> some View {
        Button {
            DSHaptic.selection()
            feedSheet = .spendingPlace(place.name)
        } label: {
            SubscriptionRow(name: place.name, line: Text(verbatim: Self.statementVisits(place.count))) {
                Text(verbatim: mask ?? AppleWalletRoom.money(place.usd, "USD"))
                    .dsText(.price17).monospacedDigit().foregroundStyle(DS.textPrimary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .walletListRow()
    }

    static func statementVisits(_ count: Int) -> String {
        count == 1 ? String(localized: "One visit") : String(localized: "\(count) visits")
    }

    // MARK: - Fees: the figure and its words, then by network

    @ViewBuilder
    var walletFeesFigure: some View {
        let reading = SpendingReading.shared
        let page = reading.page
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Text(verbatim: mask ?? AppleWalletRoom.money(page.feesTotal, "USD"))
                .dsText(.price40).monospacedDigit().foregroundStyle(DS.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText(value: page.feesTotal))
            Text(verbatim: Self.feesWords(page, window: reading.window,
                                          now: SpendingReading.clock(month: reading.month, now: .now), mask: mask))
                .dsText(.fact15).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    /// "14 sends · 89¢ a send · $3 less than November"; under Hide balances
    /// the count alone.
    static func feesWords(_ page: Spending.Reading, window: Spending.Window,
                          now: Date = .now, mask: String?) -> String {
        let sends = page.fees.reduce(0) { $0 + $1.count }
        var parts = [statementSends(sends)]
        guard mask == nil else { return parts[0] }
        if sends > 0 {
            parts.append(String(localized: "\(spendingFeeEach(page.feesTotal / Double(sends))) a send"))
        }
        if let earlier = page.earlierFees, earlier > 0 {
            parts.append(spendingAgainst(page.feesTotal, earlier: earlier, window: window, now: now, point: false))
        }
        return parts.joined(separator: " · ")
    }

    static func statementSends(_ count: Int) -> String {
        count == 1 ? String(localized: "One send") : String(localized: "\(count) sends")
    }

    /// A network's fees: its name and dollars, its sends and what one cost
    /// there, and its share of the window's fees as a bar.
    func statementFeeRow(_ network: Spending.Place, rank: Int, of total: Double, mask: String?) -> some View {
        let share = total > 0 ? min(1, network.usd / total) : 0
        let each = network.count > 0 && mask == nil
            ? " · " + String(localized: "\(Self.spendingFeeEach(network.usd / Double(network.count))) a send") : ""
        return VStack(alignment: .leading, spacing: 0) {
            DSPushRowLabel(title: Text(verbatim: network.name),
                           subtitle: Text(verbatim: Self.statementSends(network.count) + each),
                           fact: Text(verbatim: mask ?? AppleWalletRoom.money(network.usd, "USD")),
                           factTone: DS.textPrimary, opens: false, factFits: true)
            ShareBar(fraction: share, index: rank, fill: DS.textPrimary, reduceMotion: reduceMotion)
                .frame(height: 6)
                .padding(.bottom, DS.Space.s2)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .walletListRow()
    }

    /// **WHERE IT CAME FROM:** each send's change since Round-ups last moved,
    /// newest first (`RoundUpsLedger`): its words, its day, the change.
    @ViewBuilder
    var walletRoundUpsFrom: some View {
        let entries = RoundUpsLedger.shown
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        if !entries.isEmpty {
            walletCard(String(localized: "Where it came from"), glyph: WalletSection.roundUps.glyph) {
                ForEach(entries) { entry in
                    DSPushRowLabel(title: Text(verbatim: entry.words),
                                   subtitle: Text(verbatim: Self.statementDay(entry.at)),
                                   fact: Text(verbatim: mask ?? "+" + AppleWalletRoom.money(entry.change, "USD")),
                                   factTone: DS.textPrimary, opens: false, factFits: true)
                        .accessibilityElement(children: .combine)
                        .walletListRow()
                }
            }
        }
    }

    /// "Today", "Yesterday", "Dec 4".
    static func statementDay(_ at: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(at, inSameDayAs: now) { return String(localized: "Today") }
        if let y = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(at, inSameDayAs: y) {
            return String(localized: "Yesterday")
        }
        return at.formatted(.dateTime.month(.abbreviated).day())
    }

    /// A door at a page's foot: `DSMoreRow`, the one door under a list.
    func statementDoor(_ words: String, action: @escaping () -> Void) -> some View {
        DSMoreRow(title: Text(verbatim: words), action: action)
            .walletListRow()
    }

    // MARK: - Round-ups: the ring and one sentence; its doors under it

    @ViewBuilder
    var walletRoundUpsFigure: some View {
        let page = SpendingReading.shared.page
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let target = max(1, RoundUpsPot.dollars(RoundUpsPot.shownTarget))
        let waiting = page.roundUpsWaiting
        let progress = min(1, max(0, waiting / target))
        VStack(spacing: DS.Space.s3) {
            ZStack {
                Circle().stroke(DS.fillFaint, lineWidth: 14)
                Circle().trim(from: 0, to: progress)
                    .stroke(DS.textPrimary, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 2) {
                    Text(verbatim: mask ?? AppleWalletRoom.money(waiting, "USD"))
                        .dsText(.price28).monospacedDigit().foregroundStyle(DS.textPrimary)
                    if mask == nil {
                        Text(verbatim: String(localized: "\(AppleWalletRoom.money(max(0, target - waiting), "USD")) to go"))
                            .dsText(.subhead12).foregroundStyle(DS.textSecondary)
                    }
                }
            }
            .frame(width: 180, height: 180)
            .chartArrival(index: 0, reduceMotion: reduceMotion)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: Self.spendingRoundUpWaiting(waiting, mask: mask)))
            Text(verbatim: String(localized: "Set aside on Aave, earning. At \(RoundUpsPot.targetWords) it moves into your private balance."))
                .dsText(.fact15).foregroundStyle(DS.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DS.Space.s2)
    }
}

/// The months as bars, oldest first: past months grey, this one white, each
/// named under it. Heights share one scale; the rows under them say the
/// figures.
struct StatementMonthBars: View {
    let months: [Spending.Month]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let top = max(months.map(\.usd).max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: DS.Space.s3) {
            ForEach(Array(months.enumerated()), id: \.element.start) { i, month in
                let last = i == months.count - 1
                VStack(spacing: DS.Space.s1) {
                    GeometryReader { geo in
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(last ? DS.textPrimary : DS.fillStrong)
                                .frame(height: max(4, geo.size.height * month.usd / top))
                        }
                    }
                    Text(verbatim: month.start.formatted(.dateTime.month(.abbreviated)))
                        .dsText(.subhead12)
                        .foregroundStyle(last ? DS.textPrimary : DS.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .chartArrival(index: i, reduceMotion: reduceMotion)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Spent each month"))
    }
}

/// **ONE PLACE (2026-12-07):** what a place charged in the window the page
/// reads, newest first: the day, what paid it, the amount.
struct StatementPlaceTray: View {
    let name: String

    var body: some View {
        let charges = SpendingReading.shared.charges(at: name)
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        DSTray(title: name, height: 460, detents: [.height(460), .large]) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(charges.enumerated()), id: \.offset) { _, charge in
                    DSPushRowLabel(title: Text(verbatim: FeedScreen.statementDay(charge.at)),
                                   subtitle: charge.via.map { Text(verbatim: $0) },
                                   fact: Text(verbatim: mask ?? AppleWalletRoom.money(charge.usd, "USD")),
                                   factTone: DS.textPrimary, opens: false, factFits: true)
                        .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
