import SwiftUI

/// What the month was made of: Places, Fees and Round-ups, each a page leading
/// with its own figure, and the bars and rows they share. The month itself is
/// `FeedScreen+Month.swift`.
extension FeedScreen {

    /// **SPENT IS THE MONTH'S LINES ADDED UP:** places, subscriptions and the
    /// network fees your sends paid. Round-ups are kept, never spent.
    static func statementSpent(_ reading: Spending.Reading) -> Double {
        reading.total + reading.feesTotal
    }

    static func statementMoney(_ usd: Double) -> String {
        // Whole dollars, as Home says them (2026-12-15); cents only where
        // they are most of the figure.
        usd.formatted(.currency(code: "USD").precision(.fractionLength(abs(usd) < 10 ? 2 : 0)))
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
    /// A Feed row is its own door and draws no chevron.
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
                    .dsText(.price20).monospacedDigit().foregroundStyle(DS.textPrimary)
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
        // line, green when fees came down; the window trails.
        let charted = page.feesRunning.contains(where: { $0.running.count > 1 }) && page.feesTotal > 0
        let noSends = reading.read && page.fees.isEmpty
        VStack(alignment: .leading, spacing: DSBubble.gap) {
        DSOpening(wide: charted, spacing: DS.Space.s1) {
            DSTypedHead(caption: Self.feesWindowName(reading.window, month: reading.month, now: now),
                        // Nothing sent is the answer, never "$0.00".
                        figure: noSends ? String(localized: "No sends yet")
                            : mask ?? AppleWalletRoom.money(page.feesTotal, "USD"),
                        line: noSends ? nil : Self.feesWords(page, window: reading.window, now: now, mask: mask))
            if mask == nil, let earlier = page.earlierFees, earlier > 0 {
                Text(verbatim: Self.spendingAgainst(page.feesTotal, earlier: earlier, window: reading.window,
                                                    now: now, point: false))
                    .dsText(.label15).fontWeight(.semibold)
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
                             label: WalletSpendingFigure.label) { picked in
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
                .dsText(.badgeInitial12).foregroundStyle(DS.textPrimary)
                .minimumScaleFactor(0.6)
                .frame(width: size, height: size)
                .background(Circle().fill(DS.fillStrong))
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
        // `DSFeedRow` since 2026-12-15: its money is the size every list's is.
        return DSFeedRow(name: network.name,
                         line: Text(verbatim: Self.statementSends(network.count) + each + percent)) {
            Self.feeNetworkMark(network.name)
        } trailing: {
            // Under a cent is "<1¢", never "$0.00".
            Text(verbatim: mask ?? (network.usd < 0.01 ? Self.spendingFeeEach(network.usd)
                                                       : AppleWalletRoom.money(network.usd, "USD")))
                .dsText(.price20).monospacedDigit().foregroundStyle(DS.textPrimary)
        }
        .accessibilityElement(children: .combine)
        .walletListRow()
    }

    /// **WHERE IT CAME FROM:** each send's change,
    /// newest first (`RoundUpsLedger`): its words, its day, the change; what
    /// has gone private stays listed.
    @ViewBuilder
    var walletRoundUpsFrom: some View {
        let entries = RoundUpsLedger.shown
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let earlier = Self.roundUpsEarlier(waiting: SpendingReading.shared.page.roundUpsWaiting + RoundUpsPot.dollars(RoundUpsPot.shownOwed), entries: RoundUpsLedger.waiting)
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
                                    .dsText(.label15).foregroundStyle(DS.textSecondary)
                                    .monospacedDigit().lineLimit(1)
                            }
                        }
                        .padding(.top, DS.Space.s4)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                        ForEach(group.entries) { entry in
                            DSFeedRow(name: entry.name, line: Text(verbatim: Self.statementDay(entry.at))) {
                                // Who you paid, as Places and Transactions
                                // mark them (2026-12-22): the rows had none.
                                SubscriptionFace(name: entry.name)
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

    // MARK: - Round-ups: this month, its coins, one sentence

    @ViewBuilder
    var walletRoundUpsFigure: some View {
        let page = SpendingReading.shared.page
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let waiting = page.roundUpsWaiting
        // Counted and not set aside yet (a Buy's change, or too little to
        // cross networks): it is yours all the same, so the line counts it.
        let owed = RoundUpsPot.dollars(RoundUpsPot.shownOwed)
        let month = RoundUpsLedger.month()
        let sum = SpendingReading.shared.roundUpsMonth
        DSOpening(wide: true) {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                RoundUpsSavedFigure(month: sum, mask: mask)
                // **THE HEAP (user, 2026-12-07: "it's more fun"):** every
                // send's change this month, a coin as big as its cents,
                // dropped in a pile. No bar under it (owner, 2026-12-16):
                // $10 is when it goes private, not a goal.
                let changes = month.prefix(CoinHeap.most).map(\.change)
                if !changes.isEmpty {
                    RoundUpsHeap(changes: Array(changes), labelled: mask == nil, reduceMotion: reduceMotion)
                        .frame(height: RoundUpsHeap.height(changes.count))
                }
            }
            .chartArrival(index: 0, reduceMotion: reduceMotion)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: RoundUpsSavedFigure.caption + ", " + (mask ?? AppleWalletRoom.money(sum, "USD"))))
            Text(verbatim: roundUpsWords(waiting, owed: owed, mask: mask))
                .dsText(.label15).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .dsOpeningEdge()
    }

    /// The page's one line (`RoundUpsPot.pageWords`), or where a first move
    /// between its halves stands.
    func roundUpsWords(_ waiting: Double, owed: Double, mask: String?) -> String {
        if let first = RoundUpsFirstMove.shared.words { return first }
        return RoundUpsPot.pageWords(have: waiting + owed, target: RoundUpsPot.dollars(RoundUpsPot.shownTarget),
                                     targetWords: RoundUpsPot.targetWords, stayed: RoundUpsPot.stayed, masked: mask != nil) {
            AppleWalletRoom.money($0, "USD")
        }
    }
}

/// The months, oldest first, on one scale. Where a month opens its page they
/// are keys, since what you press is a key: one bar of them in a ground cut
/// into the card, each as tall as its month, its sum at the top of its face
/// and its name at the foot, the month on the page pushed in. Flat bars
/// looked like something to read, and nothing said a month could be pressed.
/// Where a month opens nothing they stay bars, past months in pour ink and
/// this one a step brighter: a key that did nothing would be a dead control.
struct StatementMonthBars: View {
    let months: [Spending.Month]
    /// Hide balances: the bars stand, their sums do not.
    var mask: String? = nil
    /// The month the page shows, pushed in; the last one where none is picked.
    var picked: Date? = nil
    /// Any other month opens it. Nil where a month opens nothing, and the months are bars.
    var onOpen: ((Spending.Month) -> Void)? = { _ in }
    var said: Text = Text("Spent each month")
    @Environment(\.dynamicTypeSize) private var typeSize
    static let height: CGFloat = DSRoomChassis.figureHeight + 84
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if onOpen == nil { bars } else { keys }
    }

    /// The gap between the ground's edge and its keys.
    private static let inset: CGFloat = 6
    /// The line a key's month stands on, at its foot.
    private static let name: CGFloat = 30
    /// The ground the keys stand in: the grey behind a card, so a key in a
    /// card's own grey is seen on the card.
    private static let ground = Color.adaptive(dark: DSGrey.well, light: DSPale.lifted)

    /// Round where the bar ends, nearly square at a seam; a top is a bar's own.
    private static func corners(first: Bool, last: Bool) -> RectangleCornerRadii {
        let foot = DS.Radius.card - inset, joint = MoveBarKey.joint
        return .init(topLeading: first ? DS.Radius.inner : joint, bottomLeading: first ? foot : joint,
                     bottomTrailing: last ? foot : joint, topTrailing: last ? DS.Radius.inner : joint)
    }

    private var keys: some View {
        let top = max(months.map(\.usd).max() ?? 0, 1)
        let sums = mask == nil && !typeSize.isAccessibilitySize
        let words = Self.name + (sums ? Self.sum : 0)
        return GeometryReader { geo in
            let room = max(0, geo.size.height - Self.inset * 2 - BarFace.depth - words)
            HStack(alignment: .bottom, spacing: MoveBarKey.seam) {
                ForEach(Array(months.enumerated()), id: \.element.start) { i, month in
                    let on = picked.map { $0 == month.start } ?? (i == months.count - 1)
                    Button {
                        DSHaptic.selection()
                        onOpen?(month)
                    } label: {
                        VStack(spacing: 0) {
                            if sums {
                                Text(verbatim: FeedScreen.statementMoney(month.usd))
                                    .dsText(.label15).monospacedDigit()
                                    .foregroundStyle(on ? DS.textPrimary : DS.textSecondary)
                                    .lineLimit(1).minimumScaleFactor(0.6)
                                    .frame(height: Self.sum)
                                    .padding(.top, DS.Space.s1)
                            }
                            Spacer(minLength: 0)
                            Text(verbatim: month.start.formatted(.dateTime.month(.abbreviated)))
                                .dsText(.subhead15)
                                .foregroundStyle(on ? DS.textPrimary : DS.textSecondary)
                                .lineLimit(1).minimumScaleFactor(0.8)
                                .frame(height: Self.name)
                        }
                        .padding(.horizontal, 2)
                        .frame(maxWidth: .infinity)
                        .frame(height: words + DS.Space.s1 + Self.height(month.usd, of: top, in: room - DS.Space.s1))
                    }
                    .buttonStyle(PressBar(corners: Self.corners(first: i == 0, last: i == months.count - 1), on: on))
                    // The month on the page is down already.
                    .allowsHitTesting(!on)
                    .accessibilityLabel(Text(verbatim: month.start.formatted(.dateTime.month(.wide))))
                    .accessibilityValue(Text(verbatim: mask ?? FeedScreen.statementMoney(month.usd)))
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .chartArrival(index: i, reduceMotion: reduceMotion)
                }
            }
            .padding(Self.inset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .background {
            RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                .fill(Self.ground.shadow(.inner(color: .black.opacity(0.45), radius: 3, x: 0, y: 2)))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(said)
    }

    private var bars: some View {
        let top = max(months.map(\.usd).max() ?? 0, 1)
        return HStack(alignment: .bottom, spacing: DS.Space.s3) {
            ForEach(Array(months.enumerated()), id: \.element.start) { i, month in
                let last = picked.map { $0 == month.start } ?? (i == months.count - 1)
                let column = VStack(spacing: DS.Space.s1) {
                    GeometryReader { geo in
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            if mask == nil, !typeSize.isAccessibilitySize {
                                Text(verbatim: FeedScreen.statementMoney(month.usd))
                                    .dsText(.label15).monospacedDigit()
                                    .foregroundStyle(last ? DS.textPrimary : DS.textSecondary)
                                    .lineLimit(1).minimumScaleFactor(0.6)
                                    .frame(height: Self.sum)
                            }
                            // **POUR INK, THIS MONTH A STEP BRIGHTER (design
                            // pass D12, owner 2026-12-10):** a white bar
                            // outshouted the statement's figure.
                            RoundedRectangle(cornerRadius: DS.Radius.inner, style: .continuous)
                                // Greys that show on the bubble's, this month
                                // a step brighter, never white (D12).
                                .fill(last ? DS.textSecondary : DS.textTertiary.opacity(0.55))
                                // A bar stands: the light falls on its top.
                                .cardEdge(RoundedRectangle(cornerRadius: DS.Radius.inner, style: .continuous), light: KeyFace.light)
                                .frame(height: Self.height(month.usd, of: top, in: geo.size.height - Self.sum))
                        }
                    }
                    // Its month, in white: the slip over the chart says
                    // "so far", and "So far" under "Earlier" read as a
                    // contradiction (the 2026-12-08 walk).
                    Text(verbatim: month.start.formatted(.dateTime.month(.abbreviated)))
                        .dsText(.subhead15)
                        .foregroundStyle(last ? DS.textPrimary : DS.textSecondary)
                }
                .frame(maxWidth: .infinity)
                column
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: month.start.formatted(.dateTime.month(.wide))))
                    .accessibilityValue(Text(verbatim: mask ?? FeedScreen.statementMoney(month.usd)))
                    .chartArrival(index: i, reduceMotion: reduceMotion)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(said)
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
    var month: Date? = nil

    var body: some View {
        let charges = SpendingReading.shared.charges(at: name, month: month)
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        DSTray(title: name, height: 460, detents: [.height(460), .large]) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(charges.enumerated()), id: \.offset) { _, charge in
                        DSPushRowLabel(title: Text(verbatim: FeedScreen.statementDay(charge.at)),
                                       subtitle: charge.via.map { Text(verbatim: $0) },
                                       fact: Text(verbatim: mask ?? AppleWalletRoom.money(charge.usd, "USD")),
                                       factTone: DS.textPrimary, opens: false, factFits: true)
                            .accessibilityElement(children: .combine)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// **REACHING THE GOAL IS STAMPED (delight pass, 2026-12-07).** The first
/// time the page is opened after Round-ups moved into your private balance,
/// the figure is what moved, "Saved" lands beside it in green, and after a
/// beat it rolls to what you rounded up this month. Once per move.
struct RoundUpsSavedFigure: View {
    /// This month's round-ups, in dollars.
    let month: Double
    let mask: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// "Rounded up in December", as Statement says "Spent in December".
    static var caption: String { String(localized: "Rounded up in \(Date.now.formatted(.dateTime.month(.wide)))") }

    var body: some View {
        let show = RoundUpsSavedShow.shared
        HStack(alignment: .bottom, spacing: DS.Space.s3) {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
            Text(verbatim: show.saved == nil ? Self.caption : String(localized: "Now private")).dsText(.label15).foregroundStyle(DS.textSecondary).lineLimit(1)
            Text(verbatim: mask ?? AppleWalletRoom.money(show.saved ?? month, "USD"))
                .dsText(.price40).monospacedDigit().foregroundStyle(DS.textPrimary)
                .contentTransition(reduceMotion ? .identity : .numericText(value: show.saved ?? month))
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
        RoundUpsPot.savedOnHome = nil
        SpendingReading.shared.rereadRoundUps()
        playing = true
        NSLog("[Casberi] roundUpsSaved: %.2f", moved)
        saved = moved
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation(reduceMotion ? DS.Motion.swap : DS.Motion.stamp) { stamped = true }
            DSHaptic.lift()
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation(reduceMotion ? nil : ChartEntrance.roll) { saved = nil }
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation(DS.Motion.fade) { stamped = false }
            playing = false
        }
    }
}
