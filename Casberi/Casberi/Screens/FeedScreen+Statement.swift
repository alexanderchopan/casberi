import SwiftUI

/// **STATEMENT (2026-12-06, was Spending), drawn to the canvas "Activity —
/// information architecture options" (2026-12-07).** The month as a
/// statement: the window's words, then Move's receipt paper set straight
/// (`MoveReceiptPaper`, `tilts: false`) holding `AccountLine`s — Places,
/// Subscriptions and Fees, each a door; Spent, what they add up to; what
/// came in, a paper line — and By month under it: the months as bars, then as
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
        // **THE FIGURE, THEN WHAT MAKES IT (owner, 2026-12-15, retiring the
        // slip):** Spent said to you, and the pages it adds up from answering
        // on your side, as Home's five places answer the balance.
        VStack(alignment: .leading, spacing: DSBubble.gap) {
            DSOpening {
                DSTypedHead(caption: words.month.map { String(localized: "Spent in \($0)") } ?? String(localized: "Spent"),
                            figure: mask ?? Self.statementMoney(spent), line: words.against)
                if reading.cameIn > 0 {
                    Text(verbatim: String(localized: "Came in") + " " + (mask ?? Self.statementMoney(reading.cameIn)))
                        .dsText(.fact15).monospacedDigit().foregroundStyle(DS.textSecondary)
                }
            }
            VStack(spacing: 0) {
                statementPlace(WalletSection.placesLabel(alone: page.subscriptions.isEmpty),
                               figure: mask ?? Self.statementMoney(page.rest),
                               opens: page.places.isEmpty ? nil : .places)
                // What charged in the window, not a month's worth: the
                // Subscriptions page's head is that (polish sweep, 2026-12-07).
                statementPlace(Self.statementSubscriptionsLabel,
                               figure: mask ?? Self.statementMoney(page.recurring), opens: .subscriptions)
                // Fees only when there are some (product.md).
                if page.feesTotal > 0 || !page.fees.isEmpty {
                    statementPlace(WalletSection.fees.label, figure: mask ?? Self.statementMoney(page.feesTotal),
                                   opens: page.fees.isEmpty ? nil : .fees)
                }
            }
            .padding(.horizontal, DS.Space.s4)
            .padding(.vertical, DS.Space.s2)
            .background(DSBubble.lifted, in: DSBubble.reply(HomeSlipPaper.corner))
            .bubbleArrives(1, from: DSBubble.dealt)
            .environment(\.dsThreadTrailing, true)
            .padding(.leading, HomeSlipPaper.short)
        }
        .dsOpeningEdge()
        .id(reading.month)
        .transition(.opacity)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
    }

    /// One line of Statement's reply: a page and what it came to, its figure
    /// grey as Home's places set theirs. With nothing in it, it opens nothing.
    @ViewBuilder
    private func statementPlace(_ name: String, figure: String, opens: WalletSection?) -> some View {
        let line = ViewThatFits(in: .horizontal) {
            HStack(spacing: DS.Space.s2) {
                statementPlaceName(name).fixedSize()
                Spacer(minLength: DS.Space.s2)
                statementPlaceFigure(figure, opens: opens != nil)
            }
            // The largest sizes: the figure under its name, nothing cut.
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                statementPlaceName(name)
                statementPlaceFigure(figure, opens: opens != nil)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: DSFeed.headHeight)
        .contentShape(Rectangle())
        if let opens {
            Button {
                DSHaptic.selection()
                chrome.walletSection = opens
            } label: { line }
            .buttonStyle(RowPress())
        } else {
            line.accessibilityElement(children: .combine)
        }
    }

    private func statementPlaceName(_ name: String) -> some View {
        Text(verbatim: name).dsText(.body17).fontWeight(.medium).foregroundStyle(DS.textPrimary)
            .lineLimit(1).minimumScaleFactor(0.7)
    }

    private func statementPlaceFigure(_ figure: String, opens: Bool) -> some View {
        HStack(spacing: DS.Space.s2) {
            Text(verbatim: figure).dsText(.body17).monospacedDigit().foregroundStyle(DS.textSecondary)
                .lineLimit(1).fixedSize()
            if opens {
                Image(systemName: "chevron.right")
                    .dsGlyph(.tick, weight: .bold)
                    .foregroundStyle(DS.textSecondary)
                    .accessibilityHidden(true)
            }
        }
    }

    /// A past month's name over the slip ("All of November"), and the
    /// comparison Spent's line carries ("$280 less than by now in
    /// November"); under Hide balances no comparison.
    static func statementWords(_ reading: Spending.Reading, window: Spending.Window,
                               now: Date = .now, mask: String?) -> (month: String?, against: String?) {
        let past = SpendingReading.shared.month != nil
        let at = SpendingReading.clock(month: SpendingReading.shared.month, now: now)
        // The month's name, for Spent's label; none for a week.
        let month = past || window == .month ? at.formatted(.dateTime.month(.wide)) : nil
        guard mask == nil, let earlier = reading.earlier else { return (month, nil) }
        let against = spendingAgainst(reading.total, earlier: earlier, window: window, now: at, point: !past)
        return (month, against.prefix(1).uppercased() + against.dropFirst())
    }

    /// The slip's money: cents on every line, as a receipt prints them
    /// (polish sweep, 2026-12-07: "$1,144" stood over "$51.97").
    static func statementMoney(_ usd: Double) -> String {
        // Whole dollars, as Home says them (2026-12-15); cents only where
        // they are most of the figure.
        usd.formatted(.currency(code: "USD").precision(.fractionLength(abs(usd) < 10 ? 2 : 0)))
    }

    /// Subscriptions on the slip is what charged in the window; the page's
    /// head is a month's worth, so the line says which it is.
    static var statementSubscriptionsLabel: String { String(localized: "Subscriptions charged") }

    /// **BY MONTH (was Earlier):** the months as bars, this one a step
    /// brighter, then each past month
    /// as a line, newest first, each a door to that month's statement.
    @ViewBuilder
    var walletStatementEarlier: some View {
        let months = SpendingReading.shared.months
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        if months.count > 1, SpendingReading.shared.month == nil {
            // **"BY MONTH", NOT "EARLIER" (design pass D13, owner
            // 2026-12-10):** the chart holds this month too.
            walletCard(String(localized: "By month"), glyph: WalletSection.spending.glyph, bubbled: false) {
                // The chart height every page's figure uses, plus the
                // month names; a bar opens its month (2026-12-07).
                StatementMonthBars(months: months, mask: mask) { month in
                    withAnimation(DS.Motion.standard) { SpendingReading.shared.show(month: month.start) }
                }
                    .frame(height: StatementMonthBars.height)
                    .padding(.top, DS.Space.s3)
                    .padding(.bottom, DS.Space.s2)
                    .walletListRow()
                // **THE BARS ARE THE LIST (owner, 2026-12-15):** each wears
                // its sum and opens its month, so the rows that said both
                // again are gone. They stand at accessibility sizes only,
                // where a sum cannot fit over a bar.
                ForEach(typeSize.isAccessibilitySize ? months.dropLast().reversed() : [], id: \.start) { month in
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

    /// **PLACES' HEAD IS TYPE, THEN TWO CHARTS (owner, 2026-12-10, the
    /// canvas's option C, over 2026-12-07's type alone).** The figure and
    /// where the most went, then Most money (names at their size) and Most
    /// transactions (a dot each); a tap on a place turns the head to it
    /// (`PlacesHead`). The list under it is the rest.
    var walletPlacesFigure: some View {
        let reading = SpendingReading.shared
        return PlacesHead(places: reading.page.places,
                          total: reading.page.rest,
                          caption: Self.placesCaption(reading.window, month: reading.month),
                          when: Self.placesWhen(reading.window, month: reading.month),
                          mask: BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil)
    }

    /// The focused place's caption tail: "this month", "this week", "in November".
    static func placesWhen(_ window: Spending.Window, month: Date?) -> String {
        if let month {
            return String(localized: "in \(month.formatted(.dateTime.month(.wide)))")
        }
        return window == .week ? String(localized: "this week") : String(localized: "this month")
    }

    /// "Spent at places this month", "this week", or "in November" on a past month.
    static func placesCaption(_ window: Spending.Window, month: Date?) -> String {
        if let month {
            return String(localized: "Spent at places in \(month.formatted(.dateTime.month(.wide)))")
        }
        return window == .week ? String(localized: "Spent at places this week")
                               : String(localized: "Spent at places this month")
    }

    /// One charge in Places' History: the place's face and name, its day
    /// and what paid it, the dollars. It opens the place's charges in a tray.
    /// A Feed row is its own door and draws no chevron (prd §1272).
    func statementChargeRow(_ charge: Spending.Charge, place: Spending.Place?, mask: String?) -> some View {
        let line = [Self.statementDay(charge.at), charge.via].compactMap { $0 }.joined(separator: " · ")
        let face = place ?? Spending.Place(name: charge.place, usd: charge.usd, count: 1, address: charge.address)
        return Button {
            DSHaptic.selection()
            feedSheet = .spendingPlace(face.name)
        } label: {
            DSFeedRow(name: face.name, line: Text(verbatim: line)) {
                PlaceFace(place: face)
            } trailing: {
                Text(verbatim: mask ?? AppleWalletRoom.money(charge.usd, "USD"))
                    .dsText(.price17).monospacedDigit().foregroundStyle(DS.textPrimary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .walletListRow()
    }

    static func statementTransactions(_ count: Int) -> String {
        // Numerals for every count, one column (polish sweep, 2026-12-07).
        count == 1 ? String(localized: "1 transaction") : String(localized: "\(count) transactions")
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
        let charted = page.feesRunning.contains(where: { $0.running.count > 1 }) && page.feesTotal > 0
        VStack(alignment: .leading, spacing: DSBubble.gap) {
        DSOpening(wide: charted, spacing: DS.Space.s1) {
            DSTypedHead(caption: Self.feesWindowName(reading.window, month: reading.month, now: now),
                        figure: mask ?? AppleWalletRoom.money(page.feesTotal, "USD"),
                        line: Self.feesWords(page, window: reading.window, now: now, mask: mask))
            if mask == nil, let earlier = page.earlierFees, earlier > 0 {
                Text(verbatim: Self.spendingAgainst(page.feesTotal, earlier: earlier, window: reading.window,
                                                    now: now, point: false))
                    .dsText(.fact15).fontWeight(.semibold)
                    .foregroundStyle(page.feesTotal < earlier ? DS.confirmInk : DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // **STACKED BY NETWORK (user, 2026-12-07: "for fees, i like the
            // stacked"):** the window's fees as they added up, a band a
            // network, each band ending in its network's mark.
            if charted {
                FeesLinesChart(bands: page.feesRunning)
                    .frame(height: FeesLinesChart.height)
                    .padding(.top, DS.Space.s3)
                    .chartArrival(index: 0, reduceMotion: reduceMotion)
                    .accessibilityHidden(true)
            }
        }
            // A month with no sends has no week to pick either: the chips go
            // (Fable's pass, 2026-12-09). On Week they stay, the way back.
            if reading.month == nil,
               !(reading.read && page.fees.isEmpty && reading.window == .month) {
                DSRangeChips(ranges: Spending.Window.allCases, range: reading.window,
                             label: WalletSpendingFigure.label, bubbles: true) { picked in
                    SpendingReading.shared.pick(picked)
                }
            }
        }
        .dsOpeningEdge()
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
        // Nothing sent is said in words, never "0 sends" (2026-12-07).
        if sends == 0 {
            return window == .week ? String(localized: "No sends yet this week")
                                   : String(localized: "No sends yet this month")
        }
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
    static func feeNetworkMark(_ name: String, size: CGFloat = DS.Face.row) -> some View {
        let key = name.lowercased().replacingOccurrences(of: " ", with: "")
        let asset = key == "ethereum" ? "brand-eth" : "brand-l2b-" + key
        if UIImage(named: asset) != nil {
            Image(asset).resizable().scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
                .accessibilityHidden(true)
        } else {
            Text(verbatim: String(name.prefix(1)))
                .dsText(.badgeInitial12).foregroundStyle(DS.textSecondary)
                .minimumScaleFactor(0.6)
                .frame(width: size, height: size)
                .background(Circle().fill(DS.fillFaint))
                .accessibilityHidden(true)
        }
    }

    static func statementSends(_ count: Int) -> String {
        count == 1 ? String(localized: "1 send") : String(localized: "\(count) sends")
    }

    /// A network's fees: its name and dollars, its sends, what one cost
    /// there and its share; the chart above draws the share (2026-12-07).
    func statementFeeRow(_ network: Spending.Place, of total: Double, mask: String?) -> some View {
        let share = total > 0 ? min(1, network.usd / total) : 0
        let each = network.count > 0 && mask == nil
            ? " · " + String(localized: "\(Self.spendingFeeEach(network.usd / Double(network.count))) a send") : ""
        // A share short of all never reads "100%" beside another's "1%".
        let percent = mask == nil
            ? " · " + (share < 1 && share >= 0.995 ? "99%" : HoldingsTreemapLayout.percent(share)) : ""
        // Each network wears its mark, and the bar stands in the words'
        // column under it (mockup A, 2026-12-07).
        return HStack(alignment: .center, spacing: DS.Space.s3) {
            Self.feeNetworkMark(network.name)
            DSPushRowLabel(title: Text(verbatim: network.name),
                           subtitle: Text(verbatim: Self.statementSends(network.count) + each + percent),
                           // Under a cent is "<1¢", never "$0.00" (§83).
                           fact: Text(verbatim: mask ?? (network.usd < 0.01 ? Self.spendingFeeEach(network.usd)
                                                                         : AppleWalletRoom.money(network.usd, "USD"))),
                           factTone: DS.textPrimary, opens: false, factFits: true)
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
        let earlier = Self.roundUpsEarlier(waiting: SpendingReading.shared.page.roundUpsWaiting, entries: entries)
        if !entries.isEmpty || earlier != nil {
            // **A MONTH A HEADING, THE DAY IN THE ROW (best-wallet spec 35,
            // user 2026-12-09):** a round-up is one send's change, so most
            // days held one, and a day heading stood over every row. The
            // month heads its sends; each row's grey line says its day.
            Section {
                ForEach(Self.roundUpsMonths(entries), id: \.month) { group in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                            Text(verbatim: group.month).dsText(.heading20).foregroundStyle(DS.headInk)
                            Spacer(minLength: DS.Space.s2)
                            // A month of one send says its sum on the row alone.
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
                            DSFeedRow(name: entry.name, line: Text(verbatim: [entry.amount, Self.statementDay(entry.at)].compactMap { $0 }.joined(separator: " · "))) {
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
                // **WHAT CAME BEFORE THE LIST (2026-12-08, user: "fix
                // roundups"):** the ledger began on 2026-12-07, so change set
                // aside before then has no send to name; it is one row, never
                // a page that says $8 and lists nothing.
                if let earlier {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Earlier").dsText(.heading20).foregroundStyle(DS.headInk)
                            .padding(.top, DS.Space.s4)
                            .accessibilityAddTraits(.isHeader)
                        DSFeedRow(name: String(localized: "Sends before this list began"), line: nil) {
                            EmptyView()
                        } trailing: {
                            walletRowFigure(mask ?? "+" + AppleWalletRoom.money(earlier, "USD"))
                        }
                        .accessibilityElement(children: .combine)
                        .walletRowPitch()
                    }
                    .walletStackRow()
                }
            }
            .environment(\.feedSectionPanelFilled, false)
        }
    }

    /// What Round-ups holds beyond the sends it kept: change set aside before
    /// the ledger began. Nil under a cent.
    static func roundUpsEarlier(waiting: Double, entries: [RoundUpsLedger.Entry]) -> Double? {
        let rest = waiting - entries.reduce(0) { $0 + $1.change }
        return rest.isFinite && rest >= 0.01 ? rest : nil
    }

    /// Round-ups' entries by day, newest first as the ledger keeps them: the
    /// day's words, its sum, its entries.
    static func roundUpsMonths(_ entries: [RoundUpsLedger.Entry], now: Date = .now)
        -> [(month: String, total: Double, entries: [RoundUpsLedger.Entry])] {
        var out: [(month: String, total: Double, entries: [RoundUpsLedger.Entry])] = []
        for entry in entries {
            let month = statementMonth(entry.at, now: now)
            if let i = out.firstIndex(where: { $0.month == month }) {
                out[i].total += entry.change
                out[i].entries.append(entry)
            } else {
                out.append((month, entry.change, [entry]))
            }
        }
        return out
    }

    /// "December", or "December 2025" for a month of another year.
    static func statementMonth(_ at: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        calendar.component(.year, from: at) == calendar.component(.year, from: now)
            ? at.formatted(.dateTime.month(.wide))
            : at.formatted(.dateTime.month(.wide).year())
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
        DSOpening(wide: true) {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                RoundUpsSavedFigure(waiting: waiting, mask: mask)
                // **THE HEAP (user, 2026-12-07: "it's more fun"):** every
                // send's change since Round-ups last moved, a coin as big
                // as its cents, dropped in a pile.
                // Change from before the list is one coin, the oldest.
                let earlier = Self.roundUpsEarlier(waiting: waiting, entries: RoundUpsLedger.shown)
                let changes = RoundUpsLedger.shown.prefix(CoinHeap.most - (earlier == nil ? 0 : 1)).map(\.change)
                    + (earlier.map { [$0] } ?? [])
                if !changes.isEmpty {
                    RoundUpsHeap(changes: changes, labelled: mask == nil, reduceMotion: reduceMotion)
                        .frame(height: RoundUpsHeap.height(changes.count))
                }
                // What is left to go stands at the bar's end, at the
                // sentence's size, never a caption under it (2026-12-07).
                HStack(spacing: DS.Space.s3) {
                    // The app's one bar (Activity sweep, 2026-12-07).
                    // While "Saved" stands the bar is the goal reached.
                    let showing = RoundUpsSavedShow.shared.saved != nil
                    ShareBar(fraction: showing ? 1 : progress, fill: DS.textPrimary, reduceMotion: reduceMotion)
                        .animation(reduceMotion ? nil : ChartEntrance.roll, value: showing)
                    if mask == nil, !showing {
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
        .dsOpeningEdge()
    }
}

/// The months as bars, oldest first: past months in pour ink, this one a
/// step brighter, each
/// named under it. Heights share one scale; the rows under them say the
/// figures.
struct StatementMonthBars: View {
    let months: [Spending.Month]
    /// A past month's bar opens it.
    /// Hide balances: the bars stand, their sums do not.
    var mask: String? = nil
    var onOpen: (Spending.Month) -> Void = { _ in }
    @Environment(\.dynamicTypeSize) private var typeSize
    static let height: CGFloat = DSRoomChassis.figureHeight + 84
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
                            if mask == nil, !typeSize.isAccessibilitySize {
                                Text(verbatim: FeedScreen.statementMoney(month.usd))
                                    .dsText(.fact15).monospacedDigit()
                                    .foregroundStyle(last ? DS.textPrimary : DS.textSecondary)
                                    .lineLimit(1).minimumScaleFactor(0.6)
                                    .frame(height: Self.sum)
                            }
                            // **POUR INK, THIS MONTH A STEP BRIGHTER (design
                            // pass D12, owner 2026-12-10):** a white bar
                            // outshouted the statement's figure.
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                // On the page's ground since the bubble went
                                // (time is a ledger): greys that show on
                                // black, this month a step brighter, never
                                // white (D12).
                                .fill(last ? DS.textSecondary : DS.textTertiary.opacity(0.55))
                                .frame(height: Self.height(month.usd, of: top, in: geo.size.height - Self.sum))
                        }
                    }
                    // Its month, in white: the slip over the chart says
                    // "so far", and "So far" under "Earlier" read as a
                    // contradiction (the 2026-12-08 walk).
                    Text(verbatim: month.start.formatted(.dateTime.month(.abbreviated)))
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
                        .accessibilityValue(Text(verbatim: mask ?? FeedScreen.statementMoney(month.usd)))
                    }
                }
                .chartArrival(index: i, reduceMotion: reduceMotion)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Spent each month"))
    }

    /// The sum's own line over its bar.
    private static let sum: CGFloat = 24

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

/// **REACHING THE GOAL IS STAMPED (delight pass, 2026-12-07).** The first
/// time the page is opened after Round-ups moved into your private balance,
/// the figure is what moved, "Saved" lands beside it in green, and after a
/// beat it rolls down to what is waiting now. Once per move.
struct RoundUpsSavedFigure: View {
    let waiting: Double
    let mask: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let show = RoundUpsSavedShow.shared
        HStack(alignment: .bottom, spacing: DS.Space.s3) {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
            Text("Set aside").dsText(.fact15).foregroundStyle(DS.textSecondary).lineLimit(1)
            Text(verbatim: mask ?? AppleWalletRoom.money(show.saved ?? waiting, "USD"))
                .dsText(.price40).monospacedDigit().foregroundStyle(DS.textPrimary)
                .contentTransition(reduceMotion ? .identity : .numericText(value: show.saved ?? waiting))
            }
            Spacer(minLength: 0)
            if show.stamped {
                MoveReceiptStamp(word: String(localized: "Saved"), ink: DS.confirmInk)
                    .transition(reduceMotion ? .opacity : .scale(scale: 1.7).combined(with: .opacity))
            }
        }
        .onAppear { if mask == nil { show.playIfNeeded(reduceMotion: reduceMotion) } }
    }
}

/// The show's state, outside the view: the page's head is built again when
/// its rows land, and a `@State` there forgot the stamp mid-show.
@MainActor @Observable
final class RoundUpsSavedShow {
    static let shared = RoundUpsSavedShow()
    /// What moved, while its stamp stands.
    private(set) var saved: Double?
    private(set) var stamped = false
    private var playing = false
    #if DEBUG
    private var sampled = false
    #endif

    func playIfNeeded(reduceMotion: Bool) {
        guard !playing else { return }
        var moved = RoundUpsPot.savedUnseen.map(RoundUpsPot.dollars)
        #if DEBUG
        if !sampled, let usd = Double(UserDefaults.standard.string(forKey: "roundUpsSavedSample") ?? "") {
            moved = usd
            sampled = true
        }
        #endif
        guard let moved, moved > 0 else { return }
        RoundUpsPot.savedUnseen = nil
        playing = true
        NSLog("[Casberi] roundUpsSaved: %.2f", moved)
        saved = moved
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation(reduceMotion ? .linear(duration: 0.2) : .spring(duration: 0.3, bounce: 0.4)) { stamped = true }
            DSHaptic.lift()
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation(reduceMotion ? nil : ChartEntrance.roll) { saved = nil }
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation(.easeOut(duration: 0.5)) { stamped = false }
            playing = false
        }
    }
}
