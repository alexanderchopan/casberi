import SwiftUI
import SwiftData

/// **THE MONTH.** What you spent this month and every transaction in it, on
/// one page named for the month. They were two rows on Home, Transactions and
/// Statement, and each added the month up its own way: one said $870 went out
/// where the other said $1,770. One page has one figure, `SpendingReading`'s,
/// and Home's row says the same.
///
/// What is older is the month before, on this same page: a second list of
/// everything drew each row another way and mixed in the wallets you follow.
/// An app's or one wallet's list goes back in place instead, since a month of
/// someone else's account is not your December.
struct WalletMonthRead {
    let start: Date
    /// Your own rows of the month, newest first; every reader takes `.live`.
    var things: [Thing] = []
    /// What reached you from outside, a paycheck into a bank as much as a
    /// payment to a wallet.
    var cameIn: Double = 0
    /// The month of your newest row older than this one; nil when none is.
    var before: Date?
}

extension FeedScreen {
    /// The page is your whole month, not one account's list.
    var walletMonthOn: Bool { walletOnAll }

    /// The month on the page: this one, or a bar you tapped.
    var walletMonthStart: Date { SpendingReading.shared.month ?? HomeChat.thisMonth() }

    var walletMonthIsNow: Bool { SpendingReading.shared.month == nil }

    // MARK: - The card

    /// The months as bars, then what this one was made of.
    @ViewBuilder
    var walletMonthFigure: some View {
        let reading = SpendingReading.shared
        let page = reading.monthly.page
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let spent = walletMonthSpent(page)
        let charted = walletMonthCharted
        let cameIn = walletMonthCameIn
        let open = MonthRows.shared.open
        // Tracked by hand and not yet charged: still yours to see and stop.
        let tracked = walletMonthTracked
        Group {
            if !reading.read {
                WalletScopeEmptyFigure(section: .activity, reading: true)
            } else if charted || spent || tracked || cameIn > 0 {
                DSOpening(wide: charted) {
                    // A bar wears its month's sum; with no bars the figure is said.
                    if !charted {
                        DSTypedHead(caption: String(localized: "Spent in \(reading.monthName)"),
                                    figure: mask ?? Self.statementMoney(Self.statementSpent(page)))
                    }
                    if charted {
                        StatementMonthBars(months: reading.months, mask: mask, picked: walletMonthStart) { walletPickMonth($0.start) }
                            .frame(height: StatementMonthBars.height)
                            .padding(.bottom, DS.Space.s2)
                    }
                    VStack(spacing: 0) {
                        if spent {
                            walletMonthLine(WalletDoor.places.label,
                                            mask ?? Self.statementMoney(page.rest), page.places.isEmpty ? nil : .places)
                            if open == .places, !page.places.isEmpty {
                                PlaceWords(places: page.places, total: page.rest, mask: mask) { feedSheet = .spendingPlace($0) }
                                    .padding(.bottom, DS.Space.s3)
                                    .transition(.opacity)
                            }
                        }
                        if spent || tracked {
                            walletMonthLine(WalletDoor.subscriptions.label, mask ?? Self.statementMoney(page.recurring), .subscriptions)
                            if open == .subscriptions {
                                walletMonthSubscriptions.padding(.bottom, DS.Space.s3).transition(.opacity)
                            }
                        }
                        if spent {
                            if page.feesTotal > 0 || !page.fees.isEmpty {
                                walletMonthLine(WalletDoor.fees.label, mask ?? Self.statementMoney(page.feesTotal),
                                                page.fees.isEmpty ? nil : .fees)
                                if open == .fees, !page.fees.isEmpty {
                                    walletMonthFees(page, mask: mask).padding(.bottom, DS.Space.s3).transition(.opacity)
                                }
                            }
                        }
                        // Not part of what you spent, so it is green and opens nothing.
                        if cameIn > 0 {
                            AccountLine(label: String(localized: "Came in"), value: mask ?? "+" + Self.statementMoney(cameIn),
                                        ink: DS.confirmInk, aligns: true)
                        }
                        // A sum cannot stand over a bar at these sizes.
                        if typeSize.isAccessibilitySize {
                            ForEach(reading.months.reversed().filter { $0.start != walletMonthStart }, id: \.start) { month in
                                AccountLine(label: month.start.formatted(.dateTime.month(.wide)),
                                            value: mask ?? Self.statementMoney(month.usd), ink: DS.textPrimary, end: .opens,
                                            action: { walletPickMonth(month.start) })
                            }
                        }
                    }
                }
            } else if !reading.fed, wallet.addresses.isEmpty {
                // Nothing could feed it yet: the ways in, a row each.
                StartWaysIn(ways: [.card, .subscription, .wallet], rowHeight: DS.Hit.min + DS.Space.s3, inset: 0) {
                    startWay($0)
                }
            }
        }
        .dsOpeningEdge()
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .task(id: walletMonthKey) { loadWalletMonth() }
        #if DEBUG
        // `-monthPick 1`: last month's bar, tapped.
        .task {
            let back = UserDefaults.standard.integer(forKey: "monthPick")
            guard back > 0, walletMonthIsNow else { return }
            try? await Task.sleep(for: .seconds(6))
            if let past = Calendar.current.date(byAdding: .month, value: -back, to: HomeChat.thisMonth()) { walletPickMonth(past) }
        }
        #endif
    }

    private func walletMonthLine(_ name: String, _ figure: String, _ opens: WalletDoor?) -> some View {
        // What a line is made of comes out under it. A page for each said
        // the month's own list a second time, a tap away from the month.
        AccountLine(label: name, value: figure, ink: DS.textPrimary,
                    end: opens.map { .folds(open: MonthRows.shared.open == $0) } ?? .states,
                    aligns: opens == nil, action: opens.map { section in {
                        withAnimation(reduceMotion ? nil : DS.Motion.standard) { MonthRows.shared.toggle(section) }
                    } })
    }

    /// What you pay for, the next to charge first, then the ones the
    /// month's figure cannot count (no price, or no cadence) in grey.
    private var walletMonthSubscriptions: some View {
        let all = SubscriptionsReading.shared.items(in: walletSubscriptionSources)
        let counted = Self.subscriptionsByDate(all.filter { $0.monthly != nil || $0.amount == 0 })
        let left = Self.subscriptionsByDate(all.filter { $0.monthly == nil && $0.amount != 0 })
        return VStack(alignment: .leading, spacing: DS.Space.s3) {
            HomeChatMore(items: counted + left) { item in
                Button {
                    DSHaptic.selection()
                    feedSheet = .subscription(item.id)
                } label: {
                    WalletSubscriptionRow(item: item, renews: true)
                        .contentShape(Rectangle())
                        .arrivalWash(SubscriptionStore.shared.justTracked(item.id), hue: DS.brand)
                }
                .buttonStyle(RowPress())
                .contextMenu { stopTrackingMenu(item) }
            }
            DSVerbKeys(keys: [.init(id: "track", word: SubscriptionWords.track) {
                chrome.homeAdding = homeAdding(at: .subscription)
            }], across: 1)
        }
        .padding(.top, DS.Space.s1)
    }

    /// Each network's fees, largest first.
    private func walletMonthFees(_ page: Spending.Reading, mask: String?) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            ForEach(page.fees, id: \.name) { network in
                statementFeeRow(network, of: page.feesTotal, mask: mask)
            }
            if let from = page.feesFrom {
                Text("Counted from \(WalletSubscriptionRow.day(from))")
                    .dsText(.label15).foregroundStyle(DS.textSecondary)
            }
        }
        .padding(.top, DS.Space.s1)
    }

    private func walletMonthSpent(_ page: Spending.Reading) -> Bool {
        !(page.places.isEmpty && page.subscriptions.isEmpty && page.fees.isEmpty)
    }

    private var walletMonthTracked: Bool { !SubscriptionsReading.shared.items(in: walletSubscriptionSources).isEmpty }

    private var walletMonthCharted: Bool { SpendingReading.shared.months.count > 1 && !typeSize.isAccessibilitySize }

    private var walletMonthCameIn: Double {
        walletMonthRead.flatMap { $0.start == walletMonthStart ? $0.cameIn : nil } ?? 0
    }

    /// Which lines the card has, and so how tall it is. Never the month: its
    /// bars stay up as you go from one to the next.
    var walletMonthShape: String {
        let reading = SpendingReading.shared
        let page = reading.monthly.page
        return ":\(reading.read)\(reading.fed)\(walletMonthSpent(page))\(page.feesTotal > 0 || !page.fees.isEmpty)"
            + "\(walletMonthCharted)\(walletMonthCameIn > 0)\(MonthRows.shared.open?.rawValue ?? "")\(walletMonthTracked)"
    }

    private func walletPickMonth(_ start: Date) {
        withAnimation(DS.Motion.standard) {
            SpendingReading.shared.show(month: start == HomeChat.thisMonth() ? nil : start)
            // Another month opens on its own first rows.
            windowSteps = 0
            loadWalletMonth()
        }
    }

    // MARK: - The list

    /// The month's transactions by day, then the way to what is older.
    @ViewBuilder
    func walletMonthSections(_ all: [Thing], nextEventID: UUID?) -> some View {
        let stream = walletStream(Self.walletMoves(walletMonthThings(all)), cap: nil)
        let landed = walletMonthRead?.start == walletMonthStart
        let moving = walletMonthIsNow && MoveUnderWayRow.shown
        let before = landed ? walletMonthRead?.before : nil
        if stream.rows.isEmpty, !moving {
            if landed { walletEmptySaid(.activity) } else { walletSkeletonRowsSection }
            walletMonthBefore(before)
        } else {
            walletStreamSections(stream.rows, ownMoves: stream.ownMoves, nextEventID: nextEventID,
                                 yours: walletMonthIsNow, scaled: true,
                                 budget: RowWindow.budget(steps: windowSteps), before: before)
        }
    }

    /// The month before, by name, at the foot of this one. It turns the page,
    /// as its bar does, and goes on past the last bar.
    @ViewBuilder
    func walletMonthBefore(_ month: Date?) -> some View {
        if let month {
            Section {
                DSMoreRow(title: Text(verbatim: SpendingReading.monthName(month))) { walletPickMonth(month) }
                    .walletListRow()
            }
        }
    }

    /// The month of your newest row before `from`. Read a page at a time: a
    /// followed wallet's rows are not yours, and can fill a page alone.
    private func walletMonthOfNewest(before from: Date, sources: [String]) -> Date? {
        var before = FetchDescriptor<Thing>(
            predicate: #Predicate { sources.contains($0.source) && $0.capturedAt < from },
            sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        before.fetchLimit = 200
        while let page = try? modelContext.fetch(before), !page.isEmpty {
            // A bill is not listed, so a month of only bills would open empty.
            if let newest = Self.walletMoves(Self.yourMoney(page)).first(where: { !SubscriptionsSource.isBill($0) }) {
                return Calendar.current.dateInterval(of: .month, for: newest.capturedAt)?.start
            }
            before.fetchOffset = (before.fetchOffset ?? 0) + page.count
        }
        return nil
    }

    /// The room's rows of the month, and past where the room's own bounded read
    /// ends, the month's own. What is still under way stands whatever day it began.
    private func walletMonthThings(_ all: [Thing]) -> [Thing] {
        guard let span = Calendar.current.dateInterval(of: .month, for: walletMonthStart) else { return all }
        let now = walletMonthIsNow
        let listed = all.filter { $0.capturedAt >= span.start && $0.capturedAt < span.end || now && Self.walletIsUnderWay($0) }
        guard let read = walletMonthRead, read.start == span.start else { return listed }
        let reach = all.map(\.capturedAt).min() ?? .distantFuture
        guard reach > span.start else { return listed }
        let shown = Set(listed.map(\.id))
        return listed + read.things.live.filter { $0.capturedAt < reach && !shown.contains($0.id) }
    }

    private var walletMonthKey: String {
        "\(walletMonthStart.timeIntervalSince1970)|\(DemoMode.isActive)|\(Corpus.revision(in: modelContext))"
    }

    /// The month's own rows, every one: what came in is a sum, and a sum over
    /// the newest few hundred would be short in a busy month.
    @MainActor
    func loadWalletMonth() {
        guard let span = Calendar.current.dateInterval(of: .month, for: walletMonthStart) else { return }
        let sources = RoomAccounts.roomSources(CategoryFold.walletRoom)
        let (from, to) = (span.start, span.end)
        // Your own transfer can leave one bank in November and reach the other
        // in December: its two halves are only known as one together.
        let (first, last) = (from.addingTimeInterval(-WalletOwnMoves.bankWindow), to.addingTimeInterval(WalletOwnMoves.bankWindow))
        let month = FetchDescriptor<Thing>(
            predicate: #Predicate { sources.contains($0.source) && $0.capturedAt >= first && $0.capturedAt < last },
            sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        let near = Self.yourMoney((try? modelContext.fetch(month)) ?? []).filter { !SubscriptionsSource.isBill($0) }
        let mine = near.filter { $0.capturedAt >= from && $0.capturedAt < to }
        walletMonthRead = WalletMonthRead(
            start: from, things: mine, cameIn: Self.walletMonthCameIn(Self.walletMoves(near), from: from, to: to),
            before: walletMonthOfNewest(before: from, sources: sources))
    }

    /// What reached you from outside. A bank's and an app's rows count as the
    /// list draws them; a wallet's only where nothing went out in the same
    /// transaction, or the ETH a swap brought back would read as pay.
    private static func walletMonthCameIn(_ moves: [Thing], from: Date, to: Date, now: Date = .now) -> Double {
        // Dated ahead, it has not come in; a warned row may be a copy of real money.
        let cut = Spending.endOfDay(now, .current)
        // A refund already comes off what you spent, and a transfer that came
        // back was never spent: neither is money that reached you.
        let returned = String(localized: "Returned")
        let came = moves.filter {
            $0.capturedAt <= cut && !$0.isFlagged && !$0.tags.contains("Refund") && !$0.tags.contains(returned)
        }
        let onchain = came.map { thing in
            SpendingSource.walletMoves([thing]).first.map { move in
                var priced = move
                priced.usd = move.usd ?? walletRowUSD(thing)
                return priced
            }
        }
        let arrived = Set(Spending.walletArrivals(onchain.compactMap { $0 }, own: SpendingSource.followedWallets()).map(\.tx))
        return zip(zip(came, onchain), walletActivityEntries(came)).reduce(0) { sum, row in
            let ((thing, move), entry) = row
            guard thing.capturedAt >= from, thing.capturedAt < to,
                  let usd = WalletActivityMoney.signed(entry), usd > 0 else { return sum }
            guard thing.source == SpendingReading.walletSource else { return sum + usd }
            return move.map { arrived.contains($0.tx) } == true ? sum + usd : sum
        }
    }
}
