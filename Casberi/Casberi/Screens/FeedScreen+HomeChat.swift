import SwiftUI

/// **HOME IS A CHAT, AND A PAGE IS AN ANSWER IN IT.** Under the cards stand the
/// month, what your money did and what you are told, each on its own side, and
/// they hold still. A tap on one becomes your message; its answer is a sentence
/// and a module under it, holding what the page held, then what it lets you do.
extension FeedScreen {
    @ViewBuilder
    func homeChatRows(_ visible: [Thing]) -> some View {
        let places = homeWidgets
        // An empty new account says where money goes in (`HomeFirstSteps`):
        // the month, the quiet week and the risks wait for money. What you
        // follow, link and watch is yours already, and stays.
        // Before the account is set up too: "Add something" and Settings have
        // no other door, and what you add there has to show here.
        let adding = homeBare || homeAddStepStands(visible)
        let chat = HomeChat.shared
        VStack(spacing: HomeThread.gap) {
            // The month over the day's bubble and the round-ups under it are
            // that bubble's own lines, as a chat's date and "Delivered" are:
            // they hug it (owner, 2026-12-22).
            if !adding { VStack(spacing: HomeThread.close) {
                if places.contains(.spending) { homeStatementLine.frame(maxWidth: .infinity) }
                homeTransactionsLead(Self.homeDayNet(Self.walletMoves(activityMoneyRows(visible))))
                if places.contains(.roundUps) { homeRoundUpsLine.frame(maxWidth: .infinity, alignment: .trailing) }
            }
            .bubbleArrives(4, from: DSBubble.dealt, returns: true) }
            // **EACH IS ITS OWN SPEAKER (owner, 2026-12-23: "do 3"; 12-21:
            // the lower half is "too jammed to read as chat").** Following,
            // Linked, Watchlist and Risks each wear a face of their own, so
            // the speakers' gap stands between them, never one speaker's
            // `close`, which read them as one voice saying four things.
            VStack(spacing: HomeThread.gap) {
                // **A PULL TYPES (owner, 2026-12-22):** while the sweep is
                // still asking, the told side leads with the three dots, as
                // someone typing does (`SweepAsking`); they leave with it.
                if !SweepAsking.shared.sources.isEmpty {
                    HStack(alignment: .bottom, spacing: DS.Space.s2) {
                        CasberiSeal(size: DS.Mark.row).accessibilityHidden(true)
                        DSTypingBubble()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
                }
                // **EACH LANDS IN ITS TURN (owner, 2026-12-22, on build 1227:
                // "on home everything loads at once").** The thread arrived
                // as one view, so the deal was one fade.
                if places.contains(.earned) { homeEarnedLine.bubbleArrives(5, from: DSBubble.dealt, returns: true) }
                if places.contains(.following) { homeFollowingLine.bubbleArrives(5, from: DSBubble.dealt, returns: true) }
                if places.contains(.apps) { homeLinkedBubble(visible).bubbleArrives(6, from: DSBubble.dealt, returns: true) }
                if places.contains(.watchlist) { homeWatchLine.bubbleArrives(7, from: DSBubble.dealt, returns: true) }
                if places.contains(.threats), !adding { homeRisksLine.bubbleArrives(8, from: DSBubble.dealt, returns: true) }
                // The second screen: what you keep, then Settings, last.
                if places.contains(.subscriptions) { homeSubscriptionsLine.bubbleArrives(9, from: DSBubble.dealt, returns: true) }
                if !chat.people.isEmpty { homeContactsLine.bubbleArrives(9, from: DSBubble.dealt, returns: true) }
                if chat.note != nil { homeNotesLine.bubbleArrives(9, from: DSBubble.dealt, returns: true) }
                homeAddLine
                homeSettingsLine.bubbleArrives(9, from: DSBubble.dealt, returns: true)
            }
        }
        .padding(.top, homeBare ? HomeThread.gap : 0)
        .modifier(homeChatReads)
        // A finished move lands Home here (`chrome.feedJump`).
        .id(Self.scrollAnchor(Self.homeWalletName))
        .homeChatRow()

        ForEach(chat.turns) { turn in
            homeChatTurn(turn)
                // Twice the speakers' gap: the reply above belongs to the card
                // over it, never to the next thing you said.
                .padding(.top, HomeThread.gap * 2)
                .id(turn.id)
                .homeChatRow()
        }
    }

    /// What has not begun yet; it goes once everything has a bubble.
    @ViewBuilder
    private var homeAddLine: some View {
        if !homeAddable.isEmpty {
            homeDoorLine(String(localized: "Add something")) { chrome.homeAdding = homeAdding }
                .frame(maxWidth: .infinity)
        }
    }

    // MARK: - What an answer lets you do

    private func homeChatReplies(_ replies: [HomeReply]) -> some View {
        TrailingFlow(spacing: DS.Space.s2) {
            ForEach(replies) { reply in
                Button {
                    DSHaptic.selection()
                    reply.act()
                } label: {
                    Text(verbatim: reply.name).dsText(.body20).foregroundStyle(DS.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, DS.Space.s3)
                        // A finger's height over one line, and it grows with the words.
                        .padding(.vertical, DS.Space.s3 - DS.Space.hair)
                }
                .buttonStyle(PressKey())
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(Text(verbatim: reply.name))
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    /// What an answer lets you do: under its own card, never among the places.
    private func homeChatActs(_ ask: HomeChat.Ask) -> [HomeReply] {
        switch ask {
        case .subscriptions:
            [HomeReply(id: "track", name: SubscriptionWords.track) {
                chrome.homeAdding = homeAdding(at: .subscription)
            }]
        case .earned:
            [HomeReply(id: "earn", name: String(localized: "Earn more")) {
                // Earn's own first page, as Move's menu opens it.
                chrome.moveAsk = MoveMenu.Verb.earn.rawValue
                chrome.moveTray = true
            }]
        case .roundUps:
            [HomeReply(id: "goal", name: String(localized: "Change Round-ups")) { chrome.homeAdding = homeAdding(at: .savings) }]
        case .following:
            [HomeReply(id: "follow", name: String(localized: "Follow a wallet")) { chrome.homeAdding = homeAdding(at: .follow) }]
        case .watchlist:
            [HomeReply(id: "watch", name: String(localized: "Watch a token")) { chrome.homeAdding = homeAdding(at: .watch) }]
        case .risks: homeRiskActs
        default: []
        }
    }

    /// The page keeps the long part: the scans, the ratings, what you allowed
    /// and what you have seen.
    private var homeRiskActs: [HomeReply] {
        let (risks, fakes) = homeRisksFresh
        let total = risks.count + fakes.count
        let all = HomeReply(id: "allRisks", name: String(localized: "All risks")) {
            HomeChat.shared.leaving(.risks)
            homeOpen(.threats)
        }
        guard total > 0 else { return [all] }
        return [HomeReply(id: "seen", name: total == 1 ? String(localized: "Mark as seen") : String(localized: "Mark all as seen")) {
            walletMarkAllSeen(risks: risks, fakes: fakes)
        }, all]
    }

    private var homeRisksFresh: (risks: [KnownRisks.Risk], fakes: [Thing]) {
        (knownRisksToLookAt(knownRisks), walletLive.flagged.live.filter {
            !ThreatsSeen.shared.contains($0.id) || walletThreatsLeaving[$0.id] != nil
        })
    }

    func homeAsk(_ ask: HomeChat.Ask) {
        withAnimation(DS.Motion.standard) { HomeChat.shared.ask(ask) }
    }

    /// What the replies' figures are read from, off the body.
    private var homeChatReads: HomeChatReads {
        HomeChatReads(scope: walletSpendingScope, spendingKey: walletSpendingKey,
                      subscriptionsKey: walletSubscriptionsKey, risks: homeRisksUnseen,
                      seats: bridges.bridges.map(\.name), adding: chrome.homeAdding != nil,
                      watch: { await walletWatchlistRefresh($0) })
    }

    // MARK: - An answer

    @ViewBuilder
    private func homeChatTurn(_ turn: HomeChat.Turn) -> some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        VStack(alignment: .leading, spacing: HomeThread.close) {
            HomeChatAsked(words: Self.homeChatAsked(turn.ask)) {
                withAnimation(DS.Motion.standard) { HomeChat.shared.putAway(turn.id) }
            }
            .padding(.bottom, HomeThread.gap - HomeThread.close)
            if case .added(let one) = turn.ask {
                homeAddedLine(one)
            } else { HomeAddTold(words: homeChatAnswer(turn.ask, page: turn.month?.page, mask: mask))
                .bubbleArrives(0, from: DSBubble.dealt) }
            Group {
                switch turn.ask {
                case .statement(let month): homeStatementModule(turn, month: month, mask: mask)
                case .places(let month):
                    if let page = turn.month?.page, !page.places.isEmpty {
                        DSOpening {
                            PlacesHead(places: page.places, total: page.rest, caption: "", when: "", mask: mask,
                                       onPlace: { feedSheet = .spendingPlace($0, month: month) })
                        }
                    }
                case .fees(let month): HomeFeesModule(month: month, read: turn.month, mask: mask)
                case .earned(let month): homeEarnedModule(month, mask: mask)
                case .subscriptions: homeSubscriptionsModule(mask: mask)
                case .roundUps: homeRoundUpsModule(mask: mask)
                case .following: homeFollowingModule
                case .watchlist: homeWatchlistModule
                case .risks: homeRisksModule
                case .added: EmptyView()
                }
            }
            .environment(\.cardGrowOff, true)
            let acts = homeChatActs(turn.ask)
            if !acts.isEmpty { homeChatReplies(acts) }
        }
    }

    private static func homeChatMonth(_ month: Date) -> String { month.formatted(.dateTime.month(.wide)) }

    private static func homeChatAsked(_ ask: HomeChat.Ask) -> String {
        // A past month's page says which month it is.
        func name(_ label: String, _ month: Date) -> String {
            month == HomeChat.thisMonth() ? label : String(localized: "\(label) in \(homeChatMonth(month))")
        }
        return switch ask {
        case .statement(let m): homeChatMonth(m)
        case .places(let m): name(WalletSection.places.label, m)
        case .fees(let m): name(WalletSection.fees.label, m)
        case .earned(let m): name(WalletSection.earned.label, m)
        case .subscriptions: WalletSection.subscriptions.label
        case .roundUps: WalletSection.roundUps.label
        case .following: WalletSection.following.label
        case .watchlist: WalletSection.watchlist.label
        case .risks: WalletSection.threats.label
        case .added(let one): one.asked
        }
    }

    private func homeChatAnswer(_ ask: HomeChat.Ask, page: Spending.Reading?, mask: String?) -> Text {
        switch ask {
        case .statement(let m):
            let spent = page.map(Self.statementSpent) ?? 0
            guard spent >= 0.005 else { return Text("You spent nothing in \(Self.homeChatMonth(m))") }
            return Text("You spent \(HomeThread.figure(mask ?? Self.statementMoney(spent))) in \(Self.homeChatMonth(m))")
        case .places(let m):
            let count = page?.places.count ?? 0
            let money = HomeThread.figure(mask ?? Self.statementMoney(page?.rest ?? 0))
            return count == 1 ? Text("You spent \(money) at 1 place in \(Self.homeChatMonth(m))")
                : Text("You spent \(money) at \(count) places in \(Self.homeChatMonth(m))")
        case .fees(let m):
            return Text("You paid \(HomeThread.figure(mask ?? AppleWalletRoom.money(page?.feesTotal ?? 0, "USD"))) in fees in \(Self.homeChatMonth(m))")
        case .earned(let m):
            return Text("You earned \(HomeThread.figure(mask ?? AppleWalletRoom.money(Earned.shared.usd(month: m), "USD"))) \(Self.earnedWhen(m))")
        case .subscriptions:
            let reading = SubscriptionsReading.shared
            let items = reading.items(in: walletSubscriptionSources)
            guard !items.isEmpty else { return Text("No subscriptions yet") }
            return Text("Your subscriptions cost \(HomeThread.figure(mask ?? CardSpendRoom.money(reading.total(of: items).monthly, code: "USD"))) a month")
        case .roundUps:
            let sum = mask ?? AppleWalletRoom.money(SpendingReading.shared.roundUpsMonth, "USD")
            return Text("You rounded up \(HomeThread.figure(sum)) in \(Self.homeChatMonth(.now))")
        case .following:
            let followed = FollowedNews.followed
            let held = followed.compactMap { wallet.valueSamples(forAddress: $0).last?.usd }
            guard !followed.isEmpty else { return Text("You follow no wallets") }
            guard !held.isEmpty else { return followed.count == 1 ? Text("You follow 1 wallet") : Text("You follow \(followed.count) wallets") }
            let money = HomeThread.figure(mask ?? WalletValue.exactMoney(held.reduce(0, +)))
            return followed.count == 1 ? Text("1 you follow holds \(money)") : Text("\(followed.count) you follow hold \(money)")
        case .watchlist:
            return homeWatchWords
        case .risks:
            // One taking its stamp still counts, so the words and the list
            // change together.
            let fresh = homeRisksFresh
            let new = fresh.risks.count + fresh.fakes.count
            return new == 0 ? Text("No new risks") : new == 1 ? Text("\(HomeThread.figure("1")) new risk") : Text("\(HomeThread.figure("\(new)")) new risks")
        case .added(let one):
            return Text(verbatim: one.ended)
        }
    }

    /// The token that moved most today; one that has not moved says so, and
    /// one not read yet only that you watch it.
    private var homeWatchWords: Text {
        let tokens = Watchlist.shared.tokens
        let quotes = WatchlistPrices.shared.quotes
        guard let first = tokens.first else { return Text("You watch no tokens") }
        guard let mover = WatchlistRules.biggestMover(tokens, quotes: quotes) else {
            return quotes[first.id]?.change == nil ? Text("You watch \(first.symbol)") : Text("\(first.symbol) has not moved today")
        }
        // The sign is the words': "up", "down".
        let change = HomeThread.figure(String(mover.change.words.dropFirst()))
        return mover.change.tone == .up ? Text("\(mover.symbol) is up \(change) today") : Text("\(mover.symbol) is down \(change) today")
    }

    /// What the + thread opens under: the last thing said here.
    var homeChatBefore: (asked: String, told: Text)? {
        guard let turn = HomeChat.shared.turns.last else { return nil }
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        return (Self.homeChatAsked(turn.ask), homeChatAnswer(turn.ask, page: turn.month?.page, mask: mask))
    }

    // MARK: - The other places

    /// The heap, when it goes private, and each send's change.
    @ViewBuilder
    private func homeRoundUpsModule(mask: String?) -> some View {
        let reading = SpendingReading.shared
        let owed = RoundUpsPot.dollars(RoundUpsPot.shownOwed)
        let changes = RoundUpsLedger.month().prefix(CoinHeap.most).map(\.change)
        let entries = RoundUpsLedger.shown
        DSOpening {
            // It went private: said once, stamped, as its page does.
            let show = RoundUpsSavedShow.shared
            if reading.roundUpsSaved != nil || show.saved != nil || show.stamped {
                RoundUpsSavedFigure(month: reading.roundUpsMonth, mask: mask)
            }
            if !changes.isEmpty {
                RoundUpsHeap(changes: Array(changes), labelled: mask == nil, reduceMotion: reduceMotion)
                    .frame(height: RoundUpsHeap.height(changes.count))
                    .accessibilityHidden(true)
            }
            Text(verbatim: roundUpsWords(reading.page.roundUpsWaiting, owed: owed, mask: mask))
                .dsText(.label15).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HomeChatMore(items: entries) { entry in
                DSFeedRow(name: entry.name, line: Text(verbatim: Self.statementDay(entry.at))) {
                    SubscriptionFace(name: entry.name)
                } trailing: {
                    walletRowFigure(mask ?? "+" + AppleWalletRoom.money(entry.change, "USD"))
                }
                .accessibilityElement(children: .combine)
            }
            if let earlier = Self.roundUpsEarlier(waiting: reading.page.roundUpsWaiting + owed, entries: RoundUpsLedger.waiting) {
                DSFeedRow(name: String(localized: "Sends before this list began"), line: nil) {
                    EmptyView()
                } trailing: {
                    walletRowFigure(mask ?? "+" + AppleWalletRoom.money(earlier, "USD"))
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// The wallets that moved since you looked, then the quiet ones.
    @ViewBuilder
    private var homeFollowingModule: some View {
        let news = FollowedNews.shared
        let slots = walletFollowingSlots
        let ordered = news.ordered(slots.map(\.id)).compactMap { id in slots.first { $0.id == id } }
        let fresh = ordered.filter { !(news.moves[$0.id] ?? []).isEmpty }
        let quiet = ordered.filter { (news.moves[$0.id] ?? []).isEmpty }
        if !ordered.isEmpty {
            DSOpening {
                if !fresh.isEmpty {
                    let since = fresh.map { FollowedNews.seenAt($0.id) }.min() ?? .now
                    homeChatHeading(FollowedSince.sinceHead(since, now: .now))
                    HomeChatMore(items: fresh) { slot in walletFollowedRow(slot) {
                        HomeChat.shared.leaving(.following)
                        homeOpenFollowed(slot.id)
                    } }
                    if !quiet.isEmpty { homeChatHeading(String(localized: "Quiet")) }
                }
                HomeChatMore(items: quiet) { slot in walletFollowedRow(slot) {
                        HomeChat.shared.leaving(.following)
                        homeOpenFollowed(slot.id)
                    } }
            }
            .dsNameAlert("Name this account", isPresented: Binding(holding: $walletNaming), text: $walletNameDraft,
                         message: Text("Blank shows the address instead."),
                         save: { saveWalletName() }, cancel: { walletNaming = nil })
        }
    }

    private func homeChatHeading(_ words: String) -> some View {
        Text(verbatim: words).dsText(.label15).foregroundStyle(DS.textSecondary)
            .accessibilityAddTraits(.isHeader)
    }

    /// The page's own chart and windows, then the tokens.
    @ViewBuilder
    private var homeWatchlistModule: some View {
        let tokens = Watchlist.shared.tokens
        if !tokens.isEmpty {
            VStack(alignment: .leading, spacing: DSBubble.gap) {
                walletWatchlistChart(tokens, said: true, open: homeOpenWatched)
                    // The chart reaches a page's edge; here it is there already.
                    .padding(.horizontal, DSRoomChassis.rowInset - HomeSlipPaper.margin)
                DSOpening {
                    HomeChatMore(items: tokens) { token in watchlistRow(token) { homeOpenWatched(token) } }
                }
            }
        }
    }

    private func homeOpenWatched(_ token: WatchedToken) {
        HomeChat.shared.leaving(.watchlist)
        ActivitySeen.shared.leavingForPage()
        chrome.watchedTokenID = token.id
        chrome.openWalletPage(.watchedToken, fromActivity: nil, keepingScope: true)
    }

    /// What you have not seen, and nothing else.
    @ViewBuilder
    private var homeRisksModule: some View {
        let (risks, fakes) = homeRisksFresh
        if !risks.isEmpty || !fakes.isEmpty {
            DSOpening {
                HomeChatMore(items: risks.map(HomeFreshRisk.known) + walletFakesShown(fakes, open: true).keyed.map(HomeFreshRisk.fake)) { one in
                    switch one {
                    case .known(let risk): walletKnownRiskRow(risk)
                    case .fake(let row): if let thing = row.live { walletFakeRow(thing) }
                    }
                }
            }
        }
    }

    /// The months as bars, then what the month was made of. A bar and a line
    /// are both your next message.
    @ViewBuilder
    private func homeStatementModule(_ turn: HomeChat.Turn, month: Date, mask: String?) -> some View {
        if let read = turn.month {
            let page = read.page
            let now = month == HomeChat.thisMonth()
            let charted = now && read.months.count > 1
            let earned = homeChatEarned(month)
            let spent = !(page.places.isEmpty && page.subscriptions.isEmpty && page.fees.isEmpty)
            if charted || spent || earned != nil || read.cameIn > 0 {
                DSOpening {
                    if charted, !typeSize.isAccessibilitySize {
                        StatementMonthBars(months: read.months, mask: mask) { homeAsk(.statement($0.start)) }
                            .frame(height: StatementMonthBars.height)
                            .padding(.bottom, DS.Space.s2)
                    }
                    VStack(spacing: 0) {
                        if spent {
                            homeChatLine(WalletSection.placesLabel(alone: page.subscriptions.isEmpty),
                                         mask ?? Self.statementMoney(page.rest), page.places.isEmpty ? nil : .places(month))
                            homeChatLine(Self.statementSubscriptionsLabel, mask ?? Self.statementMoney(page.recurring), .subscriptions)
                            if page.feesTotal > 0 || !page.fees.isEmpty {
                                homeChatLine(WalletSection.fees.label, mask ?? Self.statementMoney(page.feesTotal),
                                             page.fees.isEmpty ? nil : .fees(month))
                            }
                        }
                        // Neither is part of Spent, so each is said in grey.
                        if read.cameIn > 0 {
                            homeChatLine(String(localized: "Came in"), mask ?? Self.statementMoney(read.cameIn), nil, quiet: true)
                        }
                        if let earned {
                            homeChatLine(WalletSection.earned.label, mask ?? AppleWalletRoom.money(earned, "USD"), .earned(month), quiet: true)
                        }
                        // A sum cannot stand over a bar at these sizes.
                        if charted, typeSize.isAccessibilitySize {
                            ForEach(read.months.dropLast().reversed(), id: \.start) { past in
                                homeChatLine(Self.homeChatMonth(past.start), mask ?? Self.statementMoney(past.usd), .statement(past.start))
                            }
                        }
                    }
                }
            }
        }
    }

    /// One line of the month, and the message it becomes.
    @ViewBuilder
    private func homeChatLine(_ name: String, _ figure: String, _ ask: HomeChat.Ask?, quiet: Bool = false) -> some View {
        let ink = quiet ? DS.textSecondary : DS.textPrimary
        if let ask {
            AccountLine(label: name, value: figure, ink: ink, end: .opens, labelInk: ink, action: { homeAsk(ask) })
        } else {
            AccountLine(label: name, value: figure, ink: ink, labelInk: ink, aligns: true)
        }
    }

    /// Statement's Earned, for any month: nil under a cent, or on an app's or
    /// another wallet's money, since it is yours.
    private func homeChatEarned(_ month: Date) -> Double? {
        guard selectedSeat == nil, selectedWallet == nil, walletFollowingOnly == nil else { return nil }
        let usd = Earned.shared.usd(month: month)
        return usd >= 0.005 ? usd : nil
    }

    @ViewBuilder
    private func homeEarnedModule(_ month: Date, mask: String?) -> some View {
        let places = Earned.shared.places(month: month)
        let months = Earned.shared.months()
        if !places.isEmpty {
            DSOpening {
                if month == HomeChat.thisMonth(), months.count > 1, !typeSize.isAccessibilitySize {
                    StatementMonthBars(months: months, mask: mask, onOpen: nil, said: Text("Earned each month"))
                        .frame(height: StatementMonthBars.height)
                }
                ForEach(places, id: \.name) { place in
                    DSFeedRow(name: place.name, line: Self.earnedRate(place.name, month: month).map { Text(verbatim: $0) }) {
                        BridgeIcon(name: place.name, size: DS.Face.row, circular: true)
                    } trailing: {
                        walletRowFigure(mask ?? AppleWalletRoom.money(place.usd, "USD"))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    @ViewBuilder
    private func homeSubscriptionsModule(mask: String?) -> some View {
        let all = SubscriptionsReading.shared.items(in: walletSubscriptionSources)
        let counted = Self.subscriptionsByDate(all.filter { $0.monthly != nil || $0.amount == 0 })
        let left = Self.subscriptionsByDate(all.filter { $0.monthly == nil && $0.amount != 0 })
        if !all.isEmpty {
            DSOpening {
                WalletCalendar(marks: all.compactMap { item in
                    item.next.map { .init(id: item.id, day: $0, face: item.name, attention: item.was != nil) }
                })
                HomeChatMore(items: counted) { homeSubscriptionRow($0) }
                if !left.isEmpty {
                    Text("Not in the monthly total").dsText(.label15).foregroundStyle(DS.textSecondary)
                        .accessibilityAddTraits(.isHeader)
                    HomeChatMore(items: left) { homeSubscriptionRow($0) }
                }
            }
        }
    }

    private func homeSubscriptionRow(_ item: Subscriptions.Item) -> some View {
        Button {
            DSHaptic.selection()
            feedSheet = .subscription(item.id)
        } label: {
            WalletSubscriptionRow(item: item).contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .contextMenu { stopTrackingMenu(item) }
    }
}

// MARK: - Parts

private enum HomeFreshRisk: Identifiable {
    case known(KnownRisks.Risk), fake(KeyedThing)
    var id: String {
        switch self {
        case .known(let risk): risk.seenID.uuidString
        case .fake(let row): "\(row.id)"
        }
    }
}

struct HomeReply: Identifiable {
    let id: String
    let name: String
    let act: () -> Void
}

/// What you asked, as your message. A tap puts its answer away.
private struct HomeChatAsked: View {
    let words: String
    let putAway: () -> Void

    var body: some View {
        Button {
            DSHaptic.selection()
            putAway()
        } label: {
            Text(verbatim: words).dsText(.body20).foregroundStyle(DS.textPrimary)
                .padding(.horizontal, DSThreadBubble.padH)
                .padding(.vertical, DSThreadBubble.padV)
                .background(DSBubble.lifted, in: DSBubble.says(yours: true))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressSpring())
        .accessibilityHint(Text("Puts the answer away"))
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// A module's list: the first few, and the rest where it stands.
private struct HomeChatMore<Item: Identifiable, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row
    @State private var open = false
    private static var few: Int { 4 }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            // One over is shown, never folded behind a line its own height.
            let folds = items.count > Self.few + 1
            ForEach(folds && !open ? Array(items.prefix(Self.few)) : items) { row($0) }
            if folds, !open {
                Button {
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) { open = true }
                } label: {
                    Text("\(items.count - Self.few) more").dsText(.label15).foregroundStyle(DS.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: DSFeed.headHeight + 2 * FeedScreen.rowAir, alignment: .leading)
                        .contentShape(Rectangle().inset(by: -DS.Space.hair))
                }
                .buttonStyle(RowPress())
                // Touched at a finger's size, spaced as the words it is.
                .padding(.vertical, -DS.Space.s3)
            }
        }
    }
}

/// Fees as they added up, then a row a network, over the month or the week.
private struct HomeFeesModule: View {
    let month: Date
    let read: SpendingReading.Statement?
    let mask: String?
    @State private var week: SpendingReading.Statement?

    var body: some View {
        let window: Spending.Window = week == nil ? .month : .week
        if let page = (week ?? read)?.page {
            DSOpening {
                Text(verbatim: FeedScreen.feesWords(page, window: window, mask: mask))
                    .dsText(.label15).foregroundStyle(DS.textSecondary)
                if mask == nil, let earlier = page.earlierFees, earlier > 0 {
                    Text(verbatim: FeedScreen.spendingAgainst(page.feesTotal, earlier: earlier, window: window,
                                                              now: SpendingReading.clock(month: month, now: .now), point: false))
                        .dsText(.label15).fontWeight(.semibold)
                        .foregroundStyle(page.feesTotal < earlier ? DS.confirmInk : DS.textSecondary)
                }
                if page.feesTotal > 0, page.feesRunning.contains(where: { $0.running.count > 1 }) {
                    FeesLinesChart(bands: page.feesRunning)
                        .frame(height: FeesLinesChart.height)
                        .accessibilityHidden(true)
                }
                ForEach(page.fees, id: \.name) { network in
                    DSFeedRow(name: network.name, line: Text(verbatim: FeedScreen.statementSends(network.count))) {
                        FeedScreen.feeNetworkMark(network.name)
                    } trailing: {
                        // Under a cent is "<1¢", never "$0.00".
                        Text(verbatim: mask ?? (network.usd < 0.01 ? FeedScreen.spendingFeeEach(network.usd)
                                                                   : AppleWalletRoom.money(network.usd, "USD")))
                            .dsText(.price20).monospacedDigit().foregroundStyle(DS.textPrimary)
                    }
                    .accessibilityElement(children: .combine)
                }
                // A past month has no week of its own.
                if month == HomeChat.thisMonth() {
                    DSRangeChips(ranges: Spending.Window.allCases, range: window,
                                 label: WalletSpendingFigure.label, bubbles: true) { picked in
                        withAnimation(DS.Motion.standard) {
                            week = picked == .week ? SpendingReading.shared.statement(month: month, window: .week) : nil
                        }
                    }
                }
            }
        }
    }
}

/// Replies, wrapped from your side: each line ends at the trailing edge.
struct TrailingFlow: Layout {
    var spacing: CGFloat

    private func lines(_ subviews: Subviews, width: CGFloat) -> [[(Int, CGSize)]] {
        var out: [[(Int, CGSize)]] = [[]]
        var x: CGFloat = 0
        for i in subviews.indices {
            var size = subviews[i].sizeThatFits(.unspecified)
            if size.width > width { size = subviews[i].sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0, x + size.width > width { out.append([]); x = 0 }
            out[out.count - 1].append((i, size))
            x += size.width + spacing
        }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let ls = lines(subviews, width: width)
        let widest = ls.map { $0.reduce(0) { $0 + $1.1.width } + spacing * CGFloat(max($0.count - 1, 0)) }.max() ?? 0
        let height = ls.reduce(0) { $0 + ($1.map(\.1.height).max() ?? 0) } + spacing * CGFloat(max(ls.count - 1, 0))
        return CGSize(width: width.isFinite ? width : widest, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(subviews, width: bounds.width) {
            let height = line.map(\.1.height).max() ?? 0
            let width = line.reduce(0) { $0 + $1.1.width } + spacing * CGFloat(max(line.count - 1, 0))
            var x = bounds.maxX - width
            for (i, size) in line {
                subviews[i].place(at: CGPoint(x: x, y: y + (height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += height + spacing
        }
    }
}

private extension View {
    func homeChatRow() -> some View {
        listRowInsets(.init(top: 0, leading: HomeSlipPaper.margin, bottom: 0, trailing: HomeSlipPaper.margin))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

/// Everything the replies and answers are read from.
private struct HomeChatReads: ViewModifier {
    let scope: Spending.Scope
    let spendingKey: String
    let subscriptionsKey: String
    let risks: Int
    let seats: [String]
    let adding: Bool
    let watch: ([WatchedToken]) async -> Void
    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        content
            .onChange(of: scope, initial: true) { _, scope in
                SpendingReading.shared.narrow(scope)
                HomeChat.shared.reread()
            }
            // A past month and what came in can change with the page's own
            // reading standing still.
            .onChange(of: SpendingReading.shared.page) { HomeChat.shared.reread() }
            .onChange(of: SpendingReading.shared.months) { HomeChat.shared.reread() }
            .onChange(of: SpendingReading.shared.cameIn) { HomeChat.shared.reread() }
            // The icon's Risks says the same number.
            .onChange(of: risks, initial: true) { _, risks in QuickActions.risksNew = risks }
            .task(id: spendingKey) {
                await GestureGate.idle()
                guard !Task.isCancelled else { return }
                await SubscriptionsReading.shared.refresh(context, key: subscriptionsKey)
                await ServiceLinks.shared.refresh(context, seats: seats)
                await SpendingReading.shared.refresh(context, key: spendingKey)
                HomeChat.shared.reread()
            }
            .task { FollowedNews.shared.refresh(context) }
            // Read again as the thread that adds one is put away.
            .task(id: adding) { if !adding { HomeChat.shared.readKept(context) } }
            .task(id: Watchlist.shared.tokens.map(\.id)) { await watch(Watchlist.shared.tokens) }
    }
}

/// A new answer comes up under your eye, and a page goes back to the one it
/// was opened from.
struct HomeChatFollows: ViewModifier {
    let on: Bool
    let proxy: ScrollViewProxy
    private static let top = UnitPoint(x: 0.5, y: 0.08)

    func body(content: Content) -> some View {
        if on {
            content
                .onAppear {
                    guard let back = HomeChat.shared.returning else { return }
                    Task { @MainActor in
                        // Once as it is laid out, and again when the rows over
                        // it have their heights.
                        for wait in [30, 350] {
                            try? await Task.sleep(for: .milliseconds(wait))
                            guard HomeChat.shared.returning == back else { return }
                            proxy.scrollTo(back, anchor: Self.top)
                        }
                        HomeChat.shared.returned()
                    }
                }
                .onChange(of: HomeChat.shared.latest) { _, new in
                    guard let new else { return }
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(80))
                        withAnimation(DS.Motion.standard) { proxy.scrollTo(new, anchor: Self.top) }
                    }
                }
                #if DEBUG
                // `-homeChat "month,places"`: asks each in turn, for a screenshot.
                .task {
                    guard let spec = UserDefaults.standard.string(forKey: "homeChat") else { return }
                    try? await Task.sleep(for: .seconds(8))
                    let now = HomeChat.thisMonth()
                    let last = Calendar.current.date(byAdding: .month, value: -1, to: now) ?? now
                    let asks: [String: HomeChat.Ask] = ["month": .statement(now), "last": .statement(last), "places": .places(now),
                                                        "fees": .fees(now), "earned": .earned(now), "subscriptions": .subscriptions,
                                                        "roundUps": .roundUps, "following": .following, "watchlist": .watchlist, "risks": .risks]
                    for word in spec.split(separator: ",") {
                        guard let ask = asks[String(word)] else { continue }
                        withAnimation(DS.Motion.standard) { HomeChat.shared.ask(ask) }
                        try? await Task.sleep(for: .seconds(1))
                    }
                }
                #endif
        } else {
            content
        }
    }
}
