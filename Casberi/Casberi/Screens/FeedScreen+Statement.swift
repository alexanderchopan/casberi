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
        VStack(alignment: .leading, spacing: DS.Space.s4) {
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
                    // The month rides the total's own label, "Spent in
                    // December": no eyebrow over the slip and no "so far"
                    // (user, 2026-12-09).
                    AccountLine(label: words.month.map { String(localized: "Spent in \($0)") } ?? String(localized: "Spent"),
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
            // **A MONTH TEARS OFF (delight pass, 2026-12-07):** going to
            // another month, this sheet lifts off and falls away and that
            // month's feeds up from the edge under it.
            .id(reading.month)
            .transition(reduceMotion ? .opacity : .asymmetric(
                insertion: .move(edge: .bottom).combined(with: .opacity),
                removal: .modifier(active: StatementTear(away: true), identity: StatementTear(away: false))))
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
        // The month's name, for Spent's label; none for a week.
        let month = past || window == .month ? at.formatted(.dateTime.month(.wide)) : nil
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

    /// **PLACES' HEAD IS TYPE, AND DRAWS NO LINE (user, 2026-12-07: "why
    /// would we use the same chart as we do on transactions page").** The
    /// running line against last month was Transactions' chart again, and
    /// the comparison is said on Statement already. Places answers where:
    /// what the window spent at places, and where the most of it went. The
    /// list under it is the rest.
    @ViewBuilder
    var walletPlacesFigure: some View {
        let reading = SpendingReading.shared
        let page = reading.page
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let top = page.places.max { $0.usd < $1.usd }
        DSTypedHead(caption: Self.placesCaption(reading.window, month: reading.month),
                    figure: mask ?? AppleWalletRoom.money(page.rest, "USD"),
                    line: mask == nil && page.places.count > 1
                        ? top.map { String(localized: "\(AppleWalletRoom.money($0.usd, "USD")) of it at \($0.name)") }
                        : nil)
    }

    /// "Spent at places this month", "this week", or "in November" on a past month.
    static func placesCaption(_ window: Spending.Window, month: Date?) -> String {
        if let month {
            return String(localized: "Spent at places in \(month.formatted(.dateTime.month(.wide)))")
        }
        return window == .week ? String(localized: "Spent at places this week")
                               : String(localized: "Spent at places this month")
    }

    /// A place's row on Places: its name, how many visits, what it cost.
    /// The figure above carries the comparison, so the row does not.
    /// Each place is a door: its charges, in a tray. A Feed row is its own
    /// door and draws no chevron (prd §1272).
    /// **SIZE IS THE SHARE (user, 2026-12-07: "places is fine if we are
    /// using same type scale we are using in holdings").** A place that is a
    /// twentieth of the window's spending or more stands on Holdings' rungs,
    /// its dollars on the name's line; the rest stay the list's size.
    /// **EACH PLACE DRAWS ITS SHARE (owner, 2026-12-10: places was
    /// "boring", most of all with no icons).** A thin bar under the words, as
    /// long as the place against the window's largest, so the list reads as
    /// where the money went before a figure is read. A place that is only an
    /// address wears its holder's face (`WalletFace`: a card photo, a
    /// published avatar, else its identicon), never a letter.
    func statementPlaceRow(_ place: Spending.Place, of total: Double = 0, largest: Double = 0,
                           index: Int = 0, mask: String?) -> some View {
        let rung = HoldingsAssets.rung(worth: place.usd, of: total)
        let money = mask ?? AppleWalletRoom.money(place.usd, "USD")
        return Button {
            DSHaptic.selection()
            feedSheet = .spendingPlace(place.name)
        } label: {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                if rung > .plain {
                    HStack(spacing: DS.Space.s3) {
                        statementPlaceFace(place)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                                // Only the number grows, as on Transactions.
                                Text(verbatim: place.name)
                                    .dsText(.body17).foregroundStyle(DS.textPrimary)
                                    .lineLimit(1)
                                Spacer(minLength: DS.Space.s2)
                                Text(verbatim: money)
                                    .dsText(rung == .hero ? .heading34 : Self.holdingsFigure(rung))
                                    .monospacedDigit().foregroundStyle(DS.textPrimary)
                                    .lineLimit(1)
                                    .layoutPriority(1)
                            }
                            Text(verbatim: Self.statementVisits(place.count))
                                .dsText(.fact15).foregroundStyle(DS.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(minHeight: Self.holdingsPitch(rung))
                } else {
                    DSFeedRow(name: place.name, line: Text(verbatim: Self.statementVisits(place.count))) {
                        statementPlaceFace(place)
                    } trailing: {
                        Text(verbatim: money)
                            .dsText(.price17).monospacedDigit().foregroundStyle(DS.textPrimary)
                    }
                }
                // Under Hide balances the lengths would tell the sizes.
                if mask == nil, largest > 0 {
                    // A floor: a place at 2% of the largest drew a speck
                    // that read as a stray dot, not a bar.
                    ShareBar(fraction: max(0.05, min(1, place.usd / largest)), index: index,
                             fill: DS.textTertiary, reduceMotion: reduceMotion,
                             height: 4, track: false)
                        .padding(.leading, DS.Face.row + DS.Space.s3)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .walletListRow()
    }

    /// A place's lead: its holder's face when it is only an address, else
    /// the merchant's mark or its letter (`SubscriptionFace`).
    @ViewBuilder
    func statementPlaceFace(_ place: Spending.Place) -> some View {
        if let address = place.address {
            WalletFace(address: address, size: DS.Face.row, circular: true)
        } else {
            SubscriptionFace(name: place.name)
        }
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
            if page.feesRunning.contains(where: { $0.running.count > 1 }), page.feesTotal > 0 {
                FeesLinesChart(bands: page.feesRunning)
                    .frame(height: FeesLinesChart.height)
                    .padding(.top, DS.Space.s3)
                    .chartArrival(index: 0, reduceMotion: reduceMotion)
                    .accessibilityHidden(true)
            }
            // A month with no sends has no week to pick either: the chips go
            // (Fable's pass, 2026-12-09). On Week they stay, the way back.
            if reading.month == nil,
               !(reading.read && page.fees.isEmpty && reading.window == .month) {
                // At the left edge, as every text switch (design pass D8).
                HStack {
                    DSRangeChips(ranges: Spending.Window.allCases, range: reading.window,
                                 label: WalletSpendingFigure.label, slim: true, reads: true) { picked in
                        withAnimation(DS.Motion.standard) { SpendingReading.shared.pick(picked) }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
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
        VStack(alignment: .leading, spacing: DS.Space.s3) {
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, DS.Space.s2)
    }
}

/// The months as bars, oldest first: past months in pour ink, this one a
/// step brighter, each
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
                            // **POUR INK, THIS MONTH A STEP BRIGHTER (design
                            // pass D12, owner 2026-12-10):** a white bar
                            // outshouted the statement's figure.
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                // On the page's ground since the bubble went
                                // (time is a ledger): greys that show on
                                // black, this month a step brighter, never
                                // white (D12).
                                .fill(last ? DS.textSecondary : DS.textTertiary.opacity(0.55))
                                .frame(height: Self.height(month.usd, of: top, in: geo.size.height))
                        }
                    }
                    // This month is the only bar with no row under the
                    // chart, and it is not over: it says so.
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

/// A statement's sheet torn off its roll: it lifts, turns and is gone.
struct StatementTear: ViewModifier {
    let away: Bool

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(away ? -9 : 0), anchor: .bottomLeading)
            .offset(x: away ? -40 : 0, y: away ? -260 : 0)
            .opacity(away ? 0 : 1)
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
        HStack(alignment: .center, spacing: DS.Space.s3) {
            Text(verbatim: mask ?? AppleWalletRoom.money(show.saved ?? waiting, "USD"))
                .dsText(.price40).monospacedDigit().foregroundStyle(DS.textPrimary)
                .contentTransition(reduceMotion ? .identity : .numericText(value: show.saved ?? waiting))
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
