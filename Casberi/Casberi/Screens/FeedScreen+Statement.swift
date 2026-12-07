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
        let words = Self.statementWords(page, window: reading.window, mask: mask)
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            // A past month names itself over the slip; the comparison is
            // Spent's line, inside the slip (2026-12-07).
            if let month = words.month {
                Text(verbatim: month)
                    .dsText(.fact15).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            MoveReceiptPaper(tilts: false) {
                VStack(spacing: 0) {
                    AccountLine(label: WalletSection.placesLabel(alone: page.subscriptions.isEmpty),
                                value: mask ?? Self.statementMoney(page.rest), ink: DS.textPrimary,
                                end: page.places.isEmpty ? .states : .opens,
                                action: page.places.isEmpty ? nil : { chrome.walletSection = .places })
                    // What charged in the window, not a month's worth: the
                    // Subscriptions page's head is that (polish sweep, 2026-12-07).
                    AccountLine(label: Self.statementSubscriptionsLabel,
                                value: mask ?? Self.statementMoney(page.recurring), ink: DS.textPrimary,
                                end: .opens, action: { chrome.walletSection = .subscriptions })
                    // Fees and Came in only when there is something (product.md).
                    if page.feesTotal > 0 || !page.fees.isEmpty {
                    AccountLine(label: WalletSection.fees.label, value: mask ?? Self.statementMoney(page.feesTotal), ink: DS.textPrimary,
                                end: page.fees.isEmpty ? .states : .opens,
                                action: page.fees.isEmpty ? nil : { chrome.walletSection = .fees })
                    }
                    // The total: semibold, as a receipt sets it, and in the
                    // doors' column (user, 2026-12-07: "isn't indented on the
                    // right the same"). Never green: green is money that came
                    // in or went up, and this went out.
                    AccountLine(label: String(localized: "Spent"),
                                value: mask ?? Self.statementMoney(spent), ink: DS.textPrimary,
                                strong: true, aligns: true)
                    if let against = words.against {
                        MoveReceiptPaperLine(name: against, ink: DS.textSecondary)
                    }
                    if reading.cameIn > 0 {
                        AccountLine(label: String(localized: "Came in"),
                                    value: mask ?? Self.statementMoney(reading.cameIn),
                                    ink: DS.textSecondary, labelInk: DS.textSecondary, aligns: true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
    }

    /// A past month's name over the slip ("All of November"), and the
    /// comparison Spent's line carries ("$280 less than by now in
    /// November"); under Hide balances no comparison.
    static func statementWords(_ reading: Spending.Reading, window: Spending.Window,
                               now: Date = .now, mask: String?) -> (month: String?, against: String?) {
        let past = SpendingReading.shared.month != nil
        let at = SpendingReading.clock(month: SpendingReading.shared.month, now: now)
        let month = past ? String(localized: "All of \(at.formatted(.dateTime.month(.wide)))") : nil
        guard mask == nil, let earlier = reading.earlier else { return (month, nil) }
        let against = spendingAgainst(reading.total, earlier: earlier, window: window, now: at, point: !past)
        return (month, against.prefix(1).uppercased() + against.dropFirst())
    }

    /// The slip's money: cents on every line, as a receipt prints them
    /// (polish sweep, 2026-12-07: "$1,144" stood over "$51.97").
    static func statementMoney(_ usd: Double) -> String {
        usd.formatted(.currency(code: "USD").precision(.fractionLength(2)))
    }

    /// Subscriptions on the slip is what charged in the window; the page's
    /// head is a month's worth, so the line says which it is.
    static var statementSubscriptionsLabel: String { String(localized: "Subscriptions charged") }

    /// **EARLIER:** the months as bars, this one white, then each past month
    /// as a line, newest first, each a door to that month's statement.
    @ViewBuilder
    var walletStatementEarlier: some View {
        let months = SpendingReading.shared.months
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        if months.count > 1, SpendingReading.shared.month == nil {
            walletCard(String(localized: "Earlier"), glyph: WalletSection.spending.glyph) {
                // The chart height every page's figure uses, plus the
                // month names; a bar opens its month (2026-12-07).
                StatementMonthBars(months: months) { month in
                    withAnimation(DS.Motion.standard) { SpendingReading.shared.show(month: month.start) }
                }
                    .frame(height: DSRoomChassis.figureHeight + 20)
                    .padding(.top, DS.Space.s3)
                    .padding(.bottom, DS.Space.s2)
                    .walletListRow()
                // Each past month is a door to its own statement (the board's
                // chevrons): the page reads that month whole, back returns.
                ForEach(months.dropLast().reversed(), id: \.start) { month in
                    AccountLine(label: month.start.formatted(.dateTime.month(.wide)),
                                value: mask ?? Self.statementMoney(month.usd), ink: DS.textPrimary,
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
        // Numerals for every count, one column (polish sweep, 2026-12-07).
        count == 1 ? String(localized: "1 visit") : String(localized: "\(count) visits")
    }

    // MARK: - Fees: the figure and its words, then by network

    @ViewBuilder
    var walletFeesFigure: some View {
        let reading = SpendingReading.shared
        let page = reading.page
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let now = SpendingReading.clock(month: reading.month, now: .now)
        // **MOCKUP A (user, 2026-12-07: "for fees lets do A"):** what the
        // window is, the figure, its sends, then the comparison on its own
        // line, green when fees came down; the window trails (prd §1731).
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Text(verbatim: Self.feesWindowName(reading.window, month: reading.month, now: now))
                .dsText(.fact15).foregroundStyle(DS.textSecondary)
            Text(verbatim: mask ?? AppleWalletRoom.money(page.feesTotal, "USD"))
                .dsText(.price40).monospacedDigit().foregroundStyle(DS.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText(value: page.feesTotal))
            Text(verbatim: Self.feesWords(page, window: reading.window, now: now, mask: mask))
                .dsText(.fact15).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if mask == nil, let earlier = page.earlierFees, earlier > 0 {
                Text(verbatim: Self.spendingAgainst(page.feesTotal, earlier: earlier, window: reading.window,
                                                    now: now, point: false))
                    .dsText(.fact15).fontWeight(.semibold)
                    .foregroundStyle(page.feesTotal < earlier ? DS.confirmInk : DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if reading.month == nil {
                HStack {
                    Spacer(minLength: 0)
                    DSRangeChips(ranges: Spending.Window.allCases, range: reading.window,
                                 label: WalletSpendingFigure.label, slim: true, reads: true) { picked in
                        withAnimation(DS.Motion.standard) { SpendingReading.shared.pick(picked) }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.top, DS.Space.s2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    /// "Fees in December", "Fees this week", "Fees in November" on a past month.
    static func feesWindowName(_ window: Spending.Window, month: Date?, now: Date) -> String {
        if window == .week && month == nil { return String(localized: "Fees this week") }
        let name = (month ?? now).formatted(.dateTime.month(.wide))
        return String(localized: "Fees in \(name)")
    }

    /// "14 sends · 89¢ a send"; under Hide balances the count alone. The
    /// comparison is its own line under it (mockup A, 2026-12-07).
    static func feesWords(_ page: Spending.Reading, window: Spending.Window,
                          now: Date = .now, mask: String?) -> String {
        let sends = page.fees.reduce(0) { $0 + $1.count }
        var parts = [statementSends(sends)]
        guard mask == nil else { return parts[0] }
        if sends > 0 {
            parts.append(String(localized: "\(spendingFeeEach(page.feesTotal / Double(sends))) a send"))
        }
        return parts.joined(separator: " · ")
    }

    /// A network's bundled mark by its name (`MoveSentence.networkMark`'s
    /// set), else its first letter on a disc.
    @ViewBuilder
    static func feeNetworkMark(_ name: String) -> some View {
        let key = name.lowercased().replacingOccurrences(of: " ", with: "")
        let asset = key == "ethereum" ? "brand-eth" : "brand-l2b-" + key
        if UIImage(named: asset) != nil {
            Image(asset).resizable().scaledToFill()
                .frame(width: DS.Face.row, height: DS.Face.row)
                .clipShape(Circle())
                .accessibilityHidden(true)
        } else {
            Text(verbatim: String(name.prefix(1)))
                .dsText(.badgeInitial12).foregroundStyle(DS.textSecondary)
                .frame(width: DS.Face.row, height: DS.Face.row)
                .background(Circle().fill(DS.fillFaint))
                .accessibilityHidden(true)
        }
    }

    static func statementSends(_ count: Int) -> String {
        count == 1 ? String(localized: "1 send") : String(localized: "\(count) sends")
    }

    /// A network's fees: its name and dollars, its sends and what one cost
    /// there, and its share of the window's fees as a bar.
    func statementFeeRow(_ network: Spending.Place, rank: Int, of total: Double, mask: String?) -> some View {
        let share = total > 0 ? min(1, network.usd / total) : 0
        let each = network.count > 0 && mask == nil
            ? " · " + String(localized: "\(Self.spendingFeeEach(network.usd / Double(network.count))) a send") : ""
        let percent = mask == nil ? " · " + HoldingsTreemapLayout.percent(share) : ""
        // Each network wears its mark, and the bar stands in the words'
        // column under it (mockup A, 2026-12-07).
        return HStack(alignment: .center, spacing: DS.Space.s3) {
            Self.feeNetworkMark(network.name)
            VStack(alignment: .leading, spacing: 0) {
                DSPushRowLabel(title: Text(verbatim: network.name),
                               subtitle: Text(verbatim: Self.statementSends(network.count) + each + percent),
                               fact: Text(verbatim: mask ?? AppleWalletRoom.money(network.usd, "USD")),
                               factTone: DS.textPrimary, opens: false, factFits: true)
                ShareBar(fraction: share, index: rank, fill: DS.textPrimary, reduceMotion: reduceMotion)
                    .frame(height: 6)
                    .padding(.bottom, DS.Space.s2)
                    .accessibilityHidden(true)
            }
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
            // **THE DAYS ARE THE LIST (2026-12-07):** no section name over
            // the day names; each day and its sends stand as one stack, so a
            // day of one send reads as one unit, not two loose rows. The
            // figure at the title's rung, on its line (polish sweep).
            Section {
                ForEach(Self.roundUpsDays(entries), id: \.day) { group in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                            Text(verbatim: group.day).dsText(.heading20).foregroundStyle(DS.headInk)
                            Spacer(minLength: DS.Space.s2)
                            // A day of one send says its sum on the row alone.
                            if group.entries.count > 1 {
                                Text(verbatim: mask ?? "+" + AppleWalletRoom.money(group.total, "USD"))
                                    .dsText(.fact15).foregroundStyle(DS.textSecondary)
                                    .monospacedDigit().lineLimit(1)
                            }
                        }
                        .padding(.top, DS.Space.s4)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                        ForEach(group.entries) { entry in
                            DSFeedRow(name: entry.words, line: nil) {
                                EmptyView()
                            } trailing: {
                                walletRowFigure(mask ?? "+" + AppleWalletRoom.money(entry.change, "USD"))
                            }
                            .accessibilityElement(children: .combine)
                            .walletRowPitch()
                        }
                    }
                    .walletStackRow()
                }
            }
            .environment(\.feedSectionPanelFilled, false)
        }
    }

    /// Round-ups' entries by day, newest first as the ledger keeps them: the
    /// day's words, its sum, its entries.
    static func roundUpsDays(_ entries: [RoundUpsLedger.Entry], now: Date = .now)
        -> [(day: String, total: Double, entries: [RoundUpsLedger.Entry])] {
        var out: [(day: String, total: Double, entries: [RoundUpsLedger.Entry])] = []
        for entry in entries {
            let day = statementDay(entry.at, now: now)
            if let i = out.firstIndex(where: { $0.day == day }) {
                out[i].total += entry.change
                out[i].entries.append(entry)
            } else {
                out.append((day, entry.change, [entry]))
            }
        }
        return out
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
        // The figure leads, as on every Wallet page; the ring became a bar
        // under it, so the list starts on the first screen (2026-12-07).
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                Text(verbatim: mask ?? AppleWalletRoom.money(waiting, "USD"))
                    .dsText(.price28).monospacedDigit().foregroundStyle(DS.textPrimary)
                // What is left to go stands at the bar's end, at the
                // sentence's size, never a caption under it (2026-12-07).
                HStack(spacing: DS.Space.s3) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(DS.fillFaint)
                            Capsule().fill(DS.textPrimary)
                                .frame(width: progress > 0 ? max(8, geo.size.width * progress) : 0)
                        }
                    }
                    .frame(height: 8)
                    if mask == nil {
                        Text(verbatim: String(localized: "\(AppleWalletRoom.money(max(0, target - waiting), "USD")) to go"))
                            .dsText(.fact15).foregroundStyle(DS.textSecondary)
                            .monospacedDigit().lineLimit(1).fixedSize()
                    }
                }
            }
            .chartArrival(index: 0, reduceMotion: reduceMotion)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: Self.spendingRoundUpWaiting(waiting, mask: mask)))
            Text(verbatim: String(localized: "Set aside on Aave, earning. At \(RoundUpsPot.targetWords) it moves into your private balance."))
                .dsText(.fact15).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, DS.Space.s2)
    }
}

/// The months as bars, oldest first: past months grey, this one white, each
/// named under it. Heights share one scale; the rows under them say the
/// figures.
struct StatementMonthBars: View {
    let months: [Spending.Month]
    /// A past month's bar opens it, as its row under the chart does.
    var onOpen: (Spending.Month) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let top = max(months.map(\.usd).max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: DS.Space.s3) {
            ForEach(Array(months.enumerated()), id: \.element.start) { i, month in
                let last = i == months.count - 1
                let column = VStack(spacing: DS.Space.s1) {
                    GeometryReader { geo in
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(last ? DS.textPrimary : DS.fillStrong)
                                .frame(height: Self.height(month.usd, of: top, in: geo.size.height))
                        }
                    }
                    // This month is the only bar with no row under the
                    // chart, and it is not over: it says so.
                    Text(verbatim: last ? String(localized: "So far")
                                        : month.start.formatted(.dateTime.month(.abbreviated)))
                        .dsText(.subhead12)
                        .foregroundStyle(last ? DS.textPrimary : DS.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                Group {
                    if last {
                        column
                    } else {
                        Button {
                            DSHaptic.selection()
                            onOpen(month)
                        } label: { column }
                        .buttonStyle(PressSpring())
                        .accessibilityLabel(Text(verbatim: month.start.formatted(.dateTime.month(.wide))))
                    }
                }
                .chartArrival(index: i, reduceMotion: reduceMotion)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Spent each month"))
    }

    /// A month that spent anything stands clear of the floor (polish sweep,
    /// 2026-12-07: $33 beside $1,196 drew as the empty floor's 4pt).
    static func height(_ usd: Double, of top: Double, in room: CGFloat) -> CGFloat {
        let scaled = room * usd / top
        return usd > 0 ? max(10, scaled) : 4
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
