import SwiftUI

/// **HOME SAYS TWO THINGS, AND THE + OPENS THE REST.** Under the cards: what
/// your money did, then what needs you. Everything else to look up is a list
/// the + opens in the same chat, under those two. A row opens in place onto a
/// module holding what its page held; one is open at a time.
///
/// The cards mean money and never move; a list always on Home competed with
/// them, and a page of its own lost the chat.
extension FeedScreen {
    /// What Home says first, and what the rest of it is read from.
    @ViewBuilder
    func homeMessages(_ day: HomeDay?) -> some View {
        VStack(spacing: HomeThread.gap) {
            // **A DAY NO MONEY MOVED SAYS NOTHING:** Transactions is a row of the
            // list then, and an empty Home means nothing needs you.
            if let day {
                HomeDayBubble(day: day) { homeOpenTransactions() }
                .padding(.leading, HomeThread.lead)
                .bubbleArrives(1, from: DSBubble.dealt, returns: true)
            } else {
                Color.clear.frame(height: 1).accessibilityHidden(true)
            }
            // **A PULL TYPES:** while the sweep is still asking, three dots
            // stand here, as someone typing does; they leave with it.
            if !SweepAsking.shared.sources.isEmpty {
                HStack(alignment: .bottom, spacing: HomeThread.faceGap) {
                    CasberiSeal(size: DS.Mark.row).accessibilityHidden(true)
                    DSTypingBubble()
                }
                .padding(.leading, HomeThread.lead)
                .frame(maxWidth: .infinity, alignment: .leading)
                .transition(.opacity)
            }
        }
        .padding(.bottom, day == nil && SweepAsking.shared.sources.isEmpty ? 0 : HomeThread.gap)
        .modifier(homeChatReads)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { HomeChat.shared.messagesTall = $0 }
        // A finished move lands Home here (`chrome.feedJump`), and the + brings
        // it to the top.
        .id(Self.scrollAnchor(Self.homeWalletName))
        .homeChatRow()
    }

    /// Room for the floating bar at the page's foot. The list takes it as it
    /// opens: read a moment later, Home had already run out of page to slide.
    /// Receive takes it as the cards turn, never as one opens: a row put in at
    /// that instant kept the cards' row at its old height, and they opened over
    /// what stands under them.
    var homeFloored: Bool { !homeHeadShown || homeOverflows || HomeChat.shared.listStands
        || HomeReceive.shared.on }
    static let homeFloorAnchor = "homeFloor"

    private func homeOpenTransactions() {
        ActivitySeen.shared.leavingForPage()
        chrome.openWalletActivity(fromActivity: Self.homeWalletName)
    }

    // MARK: - The list

    /// Under the messages: the rows and what the open one holds, the plate, and
    /// what the + made this visit. `quiet`: your moves, on a day none moved.
    @ViewBuilder
    func homeList(adding: Bool, asks: Bool, quiet: [Thing]?) -> some View {
        let chat = HomeChat.shared
        if chat.listStands {
            let rows = homeListRows(adding: adding)
            let kept = homeKept
            Group {
                if let quiet {
                    HomeHoldingLine(name: WalletSection.activity.label, act: { DSHaptic.selection(); homeOpenTransactions() }) {
                        let faces = Self.homeLastFaces(quiet)
                        if faces.isEmpty { DSGlyphLead(glyph: WalletSection.activity.glyph) } else { HomeDayFaces(faces: faces) }
                    }
                    .padding(.horizontal, HomeThread.lead)
                    .padding(.top, HomeThread.gap)
                    .bubbleArrives(0, from: DSBubble.dealt)
                    .leavesWithSlip()
                    .homeChatRow()
                }
                ForEach(Array(rows.enumerated()), id: \.element) { n, row in
                    // What a row holds opens inside the row: a list whose rows
                    // leave forgets how tall the rest are, and for a frame Home
                    // had no page to stand on and was thrown to its top.
                    VStack(spacing: 0) {
                        homeListRow(row, open: chat.openRow == row)
                            .padding(.horizontal, HomeThread.lead)
                            .padding(.top, n == 0 && quiet == nil ? HomeThread.gap : 0)
                            .bubbleArrives(n, from: DSBubble.dealt)
                            // On its receipt now.
                            .opacity(HomeListSlip.shared.on ? 0 : 1)
                            .animation(nil, value: HomeListSlip.shared.on)
                            .background { HomeTurnPlace(id: row.id) }
                        HomeAnswerSlot(open: chat.openRow == row) {
                            ForEach(chat.openRow == row ? chat.trail : []) { turn in
                                homeChatTurn(turn, leads: turn.id == chat.trail.first?.id)
                                    // Clear of its row, as it is of the next one.
                                    .padding(.top, turn.id == chat.trail.first?.id ? HomeThread.gap : 0)
                                    // What it holds stands clear of the row after it.
                                    .padding(.bottom, HomeThread.gap * 2)
                                    .modifier(HomeAnswerShows(going: chat.shutting.contains(turn.id)))
                                    .leavesWithSlip()
                                    .background { HomeTurnPlace(id: turn.id.uuidString) }
                            }
                        }
                    }
                    .id(row.id)
                    .homeChatRow()
                }
                homeKeptPlate(kept)
                    .padding(.top, HomeThread.gap)
                    .bubbleArrives(rows.count, from: DSBubble.dealt)
                    .leavesWithSlip()
                    // Dealt afresh each visit: kept from the last one, it stood
                    // there before the rows over it had come.
                    .id(chat.openedAt)
                    .id(HomeChat.keptID)
                    .onChange(of: rows, initial: true) { chat.rows = rows }
                    .homeChatRow()
            }
            .environment(\.bubblesOpened, chat.openedAt)
            .environment(\.bubbleStep, 0.03)
        }
        // Also what Settings or an ask made with the list shut.
        ForEach(chat.landings) { turn in
            homeChatTurn(turn, leads: false)
                .padding(.top, HomeThread.gap * 2)
                .id(turn.id.uuidString)
                .homeChatRow()
        }
        if chat.listStands {
            HomeListFoot(rows: homeListRows(adding: adding).count + (quiet == nil ? 0 : 1), kept: homeKept.count, asks: asks)
                .homeChatRow()
        }
    }

    /// The rows that stand now: none is here empty, to nudge.
    private func homeListRows(adding: Bool) -> [HomeChat.Row] {
        let places = homeWidgets
        return HomeChat.Row.allCases.filter { row in
            switch row {
            case .month: places.contains(.spending) && !adding
            case .roundUps: places.contains(.roundUps) && !adding
            case .earned: places.contains(.earned)
            case .following: places.contains(.following)
            case .watchlist: places.contains(.watchlist)
            case .risks: places.contains(.threats) && !adding
            }
        }
    }

    /// A name and its figure, in the cards' own columns.
    @ViewBuilder
    private func homeListRow(_ row: HomeChat.Row, open: Bool) -> some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        switch row {
        case .month:
            let month = HomeChat.thisMonth()
            HomeHoldingLine(name: Self.homeChatMonth(month),
                            figure: SpendingReading.shared.read ? mask ?? Self.homeSmallMoney(HomeChat.shared.monthSpent) : nil,
                            state: open, slip: row, act: { homeOpenRow(.statement(month)) }) { HomeMonthFace() }
        case .roundUps:
            let reading = SpendingReading.shared
            let month = reading.roundUpsMonth
            // A move empties the count, so until you look it says where it went.
            let saved = reading.roundUpsSaved != nil
            HomeHoldingLine(name: String(localized: "Rounded up"),
                            figure: saved ? String(localized: "Now private") : !reading.isRead ? nil
                                : mask ?? (month < 0.005 ? "$0" : AppleWalletRoom.money(month, "USD")),
                            figureInk: saved ? DS.confirmInk : DS.textPrimary,
                            state: open, slip: row, act: { homeOpenRow(.roundUps) }) { AssetMark(name: "USDC", size: DS.Mark.row) }
        case .earned:
            let places = Earned.shared.places()
            HomeHoldingLine(name: WalletSection.earned.label, figure: mask ?? AppleWalletRoom.money(Earned.shared.usd(), "USD"),
                            state: open, slip: row, act: { homeOpenRow(.earned(HomeChat.thisMonth())) }) {
                if places.count == 1 { BridgeIcon(name: places[0].name, size: DS.Face.row, circular: true) }
                else { HomeMarkCluster(marks: places.map(\.name)) }
            }
        case .following:
            let followed = FollowedNews.followed
            let held = followed.compactMap { wallet.valueSamples(forAddress: $0).last?.usd }
            // One wallet has no list to choose from: straight to its page.
            HomeHoldingLine(name: WalletSection.following.label,
                            figure: held.isEmpty ? nil : mask ?? WalletValue.exactMoney(held.reduce(0, +)),
                            state: followed.count == 1 ? nil : open,
                            slip: row, act: { if followed.count == 1 { homeOpenFollowed(followed[0]) } else { homeOpenRow(.following) } }) {
                HomePairFace(addresses: followed)
            }
        case .watchlist:
            let tokens = Watchlist.shared.tokens
            // The token that moved most today; none has, no figure.
            let mover = WatchlistRules.biggestMover(tokens, quotes: WatchlistPrices.shared.quotes)
            HomeHoldingLine(name: WalletSection.watchlist.label, figure: mover?.change.words,
                            figureInk: mover?.change.tone == .up ? DS.confirmInk : DS.destructiveInk,
                            spoken: mover?.symbol, state: open, slip: row, act: { homeOpenRow(.watchlist) }) {
                // The one that moved first, then the others you watch.
                HomeMarkCluster(marks: [mover?.symbol].compactMap { $0 } + tokens.map(\.symbol), tokens: true)
            }
        case .risks:
            let risks = homeRisksUnseen
            HomeHoldingLine(name: WalletSection.threats.label,
                            figure: risks > 0 ? String(localized: "\(risks) new") : String(localized: "None new"),
                            figureInk: risks > 0 ? DS.attentionInk : DS.textSecondary,
                            state: open, slip: row, act: { homeOpenRow(.risks) }) {
                // Who looks: your wallet's rating, its links, what others can see.
                HomeMarkCluster(marks: ["Walletbeat", "ETHBEAT", "Nymis"])
            }
        }
    }

    private func homeOpenRow(_ ask: HomeChat.Ask) {
        DSHaptic.selection()
        let chat = HomeChat.shared
        guard chat.openRow != nil else { withAnimation(DS.Motion.standard) { chat.open(ask) }; return }
        // What stood open is gone before the rows close over it.
        let held = chat.trail.map(\.id)
        guard chat.shutting != held else { return }
        chat.shutting = held
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            // Closed another way meanwhile: nothing left to shut.
            guard chat.trail.map(\.id) == held else { return }
            // Read past the open row's own name, shutting it as it is seen to
            // shut would throw Home to its foot and then its top. It goes at
            // once instead: the list stands as it first did, and opens there.
            if let was = chat.openRow, let row = ask.row, row != was, HomeTurnPlace.above(was.id) {
                await PageGrow.shared.over {
                    chat.roomAtOnce = true
                    withTransaction(Transaction(animation: nil)) { chat.shut() }
                    await HomeTurnPlace.settled(row.id)
                    chat.roomAtOnce = false
                }
                guard chat.listOpen, chat.trail.isEmpty else { return }
            }
            withAnimation(DS.Motion.standard) { chat.open(ask) }
        }
    }

    /// What you keep, and the way to more of it.
    enum HomeKept: Hashable { case linked, contacts, notes, settings, add }

    private var homeKept: [HomeKept] {
        var out: [HomeKept] = []
        // Money you linked is a card; an app with none has no other door.
        if homeApps.isEmpty, !homeLinkedSources.isEmpty { out.append(.linked) }
        if HomeChat.shared.peopleCount > 0 { out.append(.contacts) }
        if HomeChat.shared.notes > 0 { out.append(.notes) }
        out.append(.settings)
        if !homeAddable.isEmpty { out.append(.add) }
        return out
    }

    private func homeKeptPlate(_ kept: [HomeKept]) -> some View {
        VStack(spacing: 0) {
            ForEach(kept, id: \.self) { homeKeptRow($0) }
        }
        .padding(.horizontal, HomeThread.lead)
        .settingsPlate()
    }

    @ViewBuilder
    private func homeKeptRow(_ one: HomeKept) -> some View {
        let chat = HomeChat.shared
        switch one {
        case .linked:
            let linked = homeLinkedSources
            HomeHoldingLine(name: WalletSection.apps.label, figure: "\(linked.count)", figureInk: DS.textSecondary,
                            act: { homeOpen(.apps) }) { HomeMarkCluster(marks: linked.map(\.name)) }
        case .contacts:
            HomeHoldingLine(name: HomeAddItem.contact.label, figure: "\(chat.peopleCount)", figureInk: DS.textSecondary,
                            act: { homeOpenKept(.contact) }) { HomePairFace(addresses: chat.people.map(\.address)) }
                .background { PageRow(id: Self.homeKeptRow(HomeAddItem.contact.label)) }
        case .notes:
            HomeHoldingLine(name: HomeAddItem.note.label, figure: "\(chat.notes)", figureInk: DS.textSecondary,
                            act: { homeOpenKept(.note) }) { HomeSlipFace() }
                .background { PageRow(id: Self.homeKeptRow(HomeAddItem.note.label)) }
        case .settings:
            HomeHoldingLine(name: HomeAddItem.settings.label, act: { homeOpenKept(.settings) }) {
                DSGlyphLead(glyph: "gearshape.fill")
            }
            .background { PageRow(id: Self.homeKeptRow(HomeAddItem.settings.label)) }
        case .add:
            // Linking never leaves the choices. Once it is the only one left, the
            // row says it and opens it: "something" would promise a list.
            let links = homeAddable == [.link]
            HomeHoldingLine(name: links ? String(localized: "Link an account") : String(localized: "Add something"),
                            nameInk: DS.moveInk,
                            act: { homeRaise("add", links ? homeAdding(at: .link) : homeAdding) }) {
                DSGlyphLead(glyph: "plus", tint: DS.moveInk)
            }
            .background { PageRow(id: Self.homeKeptRow("add")) }
        }
    }

    /// Its own step of the thread, reading on from the chat.
    private func homeOpenKept(_ item: HomeAddItem) {
        homeRaise(item.label, homeAdding(at: item, fromBubble: true))
    }

    private static func homeKeptRow(_ name: String) -> String { "homeKept." + name }

    /// Out of its own row, and back onto it.
    private func homeRaise(_ row: String, _ adding: HomeAdding) {
        DSHaptic.selection()
        if !PageGrow.shared.raise(Self.homeKeptRow(row), adding, chrome) { chrome.homeAdding = adding }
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

    /// What an answer lets you do: under its own card, never among the rows.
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
            // Out of the card that held the first few, and back onto it.
            PageGrow.shared.open(Self.homeRisksCard, chrome) { homeOpen(.threats) }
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

    /// `leads`: the open row's own, which the row has already asked and
    /// answered in figures, so the module stands right under it.
    @ViewBuilder
    private func homeChatTurn(_ turn: HomeChat.Turn, leads: Bool) -> some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        VStack(alignment: .leading, spacing: HomeThread.close) {
            if !leads {
                HomeChatAsked(words: Self.homeChatAsked(turn.ask)) {
                    withAnimation(DS.Motion.standard) { HomeChat.shared.putAway(turn.id) }
                }
                .padding(.bottom, HomeThread.gap - HomeThread.close)
                if case .added(let one) = turn.ask {
                    homeAddedLine(one)
                } else {
                    HomeAddTold(words: homeChatAnswer(turn.ask, page: turn.month?.page, mask: mask))
                }
            }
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
            // The card is there as its row opens: its bars do not wait for one.
            .environment(\.chartLead, 0.04)
            let acts = homeChatActs(turn.ask)
            if !acts.isEmpty { homeChatReplies(acts).padding(.top, HomeThread.gap - HomeThread.close) }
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
                    }.background { PageRow(id: slot.id) } }
                    if !quiet.isEmpty { homeChatHeading(String(localized: "Quiet")) }
                }
                HomeChatMore(items: quiet) { slot in walletFollowedRow(slot) {
                        HomeChat.shared.leaving(.following)
                        homeOpenFollowed(slot.id)
                    }.background { PageRow(id: slot.id) } }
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
                walletWatchlistChart(tokens, open: homeOpenWatched)
                    // It reaches past its row, to a page's edge; here, to the cards'.
                    .padding(.horizontal, DSRoomChassis.rowInset - HomeSlipPaper.margin)
                DSOpening {
                    HomeChatMore(items: tokens) { token in watchlistRow(token) { homeOpenWatched(token) }.background { PageRow(id: token.id) } }
                }
            }
        }
    }

    private func homeOpenWatched(_ token: WatchedToken) {
        HomeChat.shared.leaving(.watchlist)
        ActivitySeen.shared.leavingForPage()
        chrome.watchedTokenID = token.id
        PageGrow.shared.open(token.id, chrome) {
            chrome.openWalletPage(.watchedToken, fromActivity: nil, keepingScope: true)
        }
    }

    private static let homeRisksCard = "homeRisksCard"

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
            .background { PageRow(id: Self.homeRisksCard) }
        }
    }

    /// The months as bars, then what the month was made of. A bar and a line
    /// are both your next message, answered under it.
    @ViewBuilder
    private func homeStatementModule(_ turn: HomeChat.Turn, month: Date, mask: String?) -> some View {
        if let read = turn.month {
            let page = read.page
            let now = month == HomeChat.thisMonth()
            let charted = now && read.months.count > 1
            let spent = !(page.places.isEmpty && page.subscriptions.isEmpty && page.fees.isEmpty)
            if charted || spent || read.cameIn > 0 {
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
                        // Not part of Spent, so it is said in grey. What your money
                        // earned is a row of its own, and never said twice.
                        if read.cameIn > 0 {
                            homeChatLine(String(localized: "Came in"), mask ?? Self.statementMoney(read.cameIn), nil, quiet: true)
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
                                 label: WalletSpendingFigure.label) { picked in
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

/// This month as its calendar's page, with today on it.
struct HomeMonthFace: View {
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(DS.destructive).frame(height: DS.Space.s2)
            Text(verbatim: Date.now.formatted(.dateTime.day()))
                .dsMarkGlyph(DS.Mark.row, rounded: true)
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: DS.Mark.row, height: DS.Mark.row)
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: DS.Space.s2, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// The screen under a short list, so Home can slide up until its messages lead
/// and the cards have gone off the top.
private struct HomeListFoot: View {
    let rows: Int
    let kept: Int
    let asks: Bool
    @ScaledMetric(relativeTo: .title3) private var pitch: CGFloat = HomeHoldingPitch.line

    var body: some View {
        let chat = HomeChat.shared
        let list = pitch * CGFloat(rows + kept) + HomeThread.gap * 2 + DS.Space.s2 * 2
        let over = chat.messagesTall + (asks ? chat.needsTall : 0)
        Color.clear
            .frame(height: max(1, chat.screenTall - ShellMetrics.floor - list - over))
            .accessibilityHidden(true)
    }
}

/// Where a row's answer stands: nothing tall while the row is shut, and it grows
/// a frame at a time as the answer comes. A list asks a row only for the height
/// it ends at, so a row left to grow by itself threw the rows after it down.
private struct HomeAnswerSlot<Answer: View>: View {
    @ViewBuilder var answer: Answer
    @State private var tall: CGFloat
    private let open: Bool

    init(open: Bool, @ViewBuilder answer: () -> Answer) {
        self.open = open
        self.answer = answer()
        // Back from a page, the answer stands as tall as it was left.
        _tall = State(initialValue: open && HomeChat.shared.left != nil ? HomeChat.shared.answerTall : 0)
    }
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Color.clear
            .modifier(HomeRowTall(tall: tall))
            .overlay(alignment: .top) {
                VStack(spacing: 0) { answer }
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { now in
                        if open { HomeChat.shared.answerTall = now }
                        guard now != tall else { return }
                        withAnimation(still || HomeChat.shared.roomAtOnce ? nil : DS.Motion.standard) { tall = now }
                    }
            }
            .clipped()
    }
}

/// Where an answer inside a row stands. A list slides only to whole rows, so
/// Home asks the answer itself.
struct HomeTurnPlace: UIViewRepresentable {
    let id: String
    @MainActor private static let stood = NSMapTable<NSString, UIView>.strongToWeakObjects()

    /// False: no answer inside a row goes by that name.
    @MainActor static func bring(_ id: String, moving: Bool) -> Bool {
        guard let (mark, list) = found(id) else { return false }
        let inset = list.adjustedContentInset
        let y = within(list, mark.convert(mark.bounds, to: list).minY - inset.top)
        list.setContentOffset(CGPoint(x: list.contentOffset.x, y: y), animated: moving && !UIAccessibility.isReduceMotionEnabled)
        return true
    }

    @MainActor static func offset(_ id: String) -> CGFloat? { found(id)?.1.contentOffset.y }

    /// Part of the way from where the list stood to that answer at its top.
    @MainActor static func stand(_ id: String, from: CGFloat, by part: CGFloat) -> Bool {
        guard let (mark, list) = found(id), !list.isTracking else { return false }
        let to = mark.convert(mark.bounds, to: list).minY - list.adjustedContentInset.top
        list.contentOffset.y = within(list, from + (to - from) * part)
        return true
    }

    /// How far down the screen it stands.
    @MainActor static func stands(_ id: String) -> CGFloat? {
        found(id).map { mark, list in mark.convert(mark.bounds, to: list).minY - list.contentOffset.y }
    }

    /// Where the list stood before it was slid, and where that left it.
    @MainActor private static var slid: (from: CGFloat, to: CGFloat)?

    /// Slides the list up until it clears `edge`, a height on the screen. No
    /// more than `most`: past that, what was opened would leave the top.
    @MainActor static func clear(_ id: String, above edge: CGFloat, most: CGFloat) {
        guard let (mark, list) = found(id), !list.isTracking else { return }
        let under = mark.convert(mark.bounds, to: nil).maxY - edge
        guard under > 0.5, under <= most else { return }
        let from = left(list)?.from ?? list.contentOffset.y
        let to = within(list, list.contentOffset.y + under)
        slid = (from, to)
        list.setContentOffset(CGPoint(x: list.contentOffset.x, y: to), animated: !UIAccessibility.isReduceMotionEnabled)
    }

    /// The slide, while the list stands no further than it went. A card that
    /// shuts makes the page shorter, and the list comes part of the way down alone.
    @MainActor private static func left(_ list: UIScrollView) -> (from: CGFloat, to: CGFloat)? {
        slid.flatMap { list.contentOffset.y >= $0.from && list.contentOffset.y <= $0.to + 1 ? $0 : nil }
    }

    /// Back where it stood, unless you have read on past it.
    @MainActor static func unslide(_ id: String) {
        defer { slid = nil }
        guard let (_, list) = found(id), !list.isTracking, let slid = left(list) else { return }
        list.setContentOffset(CGPoint(x: list.contentOffset.x, y: within(list, slid.from)), animated: !UIAccessibility.isReduceMotionEnabled)
    }

    /// Puts it back that far down. True once it already stood there; nil: it
    /// is not drawn yet.
    @MainActor static func putBack(_ id: String, at down: CGFloat) -> Bool? {
        guard let (mark, list) = found(id) else { return nil }
        let y = within(list, mark.convert(mark.bounds, to: list).minY - down)
        guard abs(y - list.contentOffset.y) > 0.5 else { return true }
        list.contentOffset.y = y
        return false
    }

    /// The row it stands in has stopped growing, and so has all above it: one
    /// moved to while another still shut over it threw Home to its top.
    @MainActor static func grown(_ id: String) async {
        var last: CGRect?, stayed = 0
        for _ in 0..<60 where stayed < 4 {
            let now = found(id).flatMap { cell($0.0)?.frame }
            stayed = now != nil && now == last ? stayed + 1 : 0
            last = now
            try? await Task.sleep(for: .milliseconds(16))
        }
    }

    /// The whole row it stands in is on the screen, its name and all it holds.
    @MainActor static func fits(_ id: String) -> Bool {
        guard let (mark, list) = found(id), let cell = cell(mark) else { return false }
        let inset = list.safeAreaInsets
        let top = mark.convert(mark.bounds, to: list).minY - list.contentOffset.y
        return top >= inset.top && cell.frame.maxY - list.contentOffset.y <= list.bounds.height
    }

    @MainActor private static func cell(_ mark: UIView) -> UIView? {
        var over = mark.superview
        while let one = over, !(one is UICollectionViewCell) { over = one.superview }
        return over
    }

    /// Its row is gone from the screen, or stands under the clock.
    @MainActor static func above(_ id: String) -> Bool {
        guard let (mark, list) = found(id) else { return true }
        return mark.convert(mark.bounds, to: list).minY - list.contentOffset.y < list.adjustedContentInset.top
    }

    /// The rows have their heights, and it stands still.
    @MainActor static func settled(_ id: String) async {
        var last: CGFloat?, stayed = 0
        for _ in 0..<10 where stayed < 2 {
            try? await Task.sleep(for: .milliseconds(16))
            let now = stands(id)
            stayed = now != nil && now == last ? stayed + 1 : 0
            last = now
        }
    }

    @MainActor private static func found(_ id: String) -> (UIView, UIScrollView)? {
        guard let mark = stood.object(forKey: id as NSString), mark.window != nil else { return nil }
        var over = mark.superview
        while let one = over, !(one is UIScrollView) { over = one.superview }
        return (over as? UIScrollView).map { (mark, $0) }
    }

    @MainActor private static func within(_ list: UIScrollView, _ y: CGFloat) -> CGFloat {
        let inset = list.adjustedContentInset
        return max(-inset.top, min(list.contentSize.height + inset.bottom - list.bounds.height, y))
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }
    func updateUIView(_ view: UIView, context: Context) { Self.stood.setObject(view, forKey: id as NSString) }
}

/// Home sliding to an answer while the row that holds it is still growing. A
/// list's own slide is worked out from the heights it starts with, so it is
/// told where to stand at every frame instead.
@MainActor private final class HomeSlide: NSObject {
    static let shared = HomeSlide()
    private static let time: CFTimeInterval = 0.42
    private var link: CADisplayLink?
    private var id = "", from: CGFloat = 0, began: CFTimeInterval = 0

    /// False: no answer inside a row goes by that name.
    func up(to id: String) async -> Bool {
        stop()
        guard !UIAccessibility.isReduceMotionEnabled else { return false }
        for _ in 0..<8 where HomeTurnPlace.offset(id) == nil { try? await Task.sleep(for: .milliseconds(16)) }
        guard let now = HomeTurnPlace.offset(id) else { return false }
        self.id = id
        from = now
        began = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(step))
        link.add(to: .main, forMode: .common)
        self.link = link
        return true
    }

    @objc private func step() {
        let t = min(1, (CACurrentMediaTime() - began) / Self.time)
        let eased = t * t * (3 - 2 * t)
        // A finger on the list has it.
        guard HomeTurnPlace.stand(id, from: from, by: eased) else { stop(); return }
        if t >= 1 { stop() }
    }

    private func stop() { link?.invalidate(); link = nil }
}

private struct HomeRowTall: ViewModifier, Animatable {
    var tall: CGFloat
    var animatableData: CGFloat {
        get { tall }
        set { tall = newValue }
    }
    func body(content: Content) -> some View { content.frame(height: max(0, tall)) }
}

/// What a row holds is read only while it stands still: the rows under it pass
/// through its place as it opens and shuts, and two lists over each other read
/// as neither. So it comes in once they have cleared, and is gone before they
/// come back.
private struct HomeAnswerShows: ViewModifier {
    let going: Bool
    @State private var here = HomeChat.shared.left != nil
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        content
            .opacity(going ? 0 : here || still ? 1 : 0)
            .animation(DS.Motion.handOver, value: going)
            .onAppear { withAnimation(DS.Motion.handOver.delay(0.06)) { here = true } }
    }
}

extension View {
    func homeChatRow() -> some View {
        listRowInsets(.init(top: 0, leading: HomeThread.edge, bottom: 0, trailing: HomeThread.edge))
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

/// The + slides Home up to its messages and back; a new answer comes up under
/// your eye; and a page goes back to the one it was opened from.
struct HomeChatFollows: ViewModifier {
    let on: Bool
    let proxy: ScrollViewProxy
    private static var messages: String { FeedScreen.scrollAnchor(FeedScreen.homeWalletName) }
    /// Back from a page, nothing is seen until it stands where you left it: a
    /// few frames, in which it was Home's top, then the list shut, then open.
    @State private var placing = HomeChat.shared.listOpen && HomeChat.shared.left != nil

    func body(content: Content) -> some View {
        if on {
            content
                .opacity(placing ? 0 : 1)
                .onChange(of: placing, initial: true) { _, now in HomeChat.shared.isPlacing = now }
                .overlay { HomeListSlipLayer() }
                .onAppear {
                    guard HomeChat.shared.listOpen else { placing = false; return }
                    let back = HomeChat.shared.returning
                    Task { @MainActor in
                        defer { placing = false }
                        if let back, let left = HomeChat.shared.left?.uuidString, let down = HomeChat.shared.leftAt {
                            // A list measures its rows as they come into view:
                            // seen once it stands there, and held there while
                            // the rows over it settle.
                            var stayed = 0
                            for _ in 0..<30 where stayed < 6 {
                                switch HomeTurnPlace.putBack(left, at: down) {
                                case true?: stayed += 1; placing = false
                                case false?: stayed = 0
                                case nil: proxy.scrollTo(back, anchor: .top)
                                }
                                try? await Task.sleep(for: .milliseconds(16))
                                guard HomeChat.shared.listOpen, HomeChat.shared.returning == back else { return }
                            }
                            if stayed > 0 { HomeChat.shared.returned(); return }
                        }
                        // Once as it is laid out, and again when the rows over
                        // it have their heights.
                        for wait in [30, 350] {
                            try? await Task.sleep(for: .milliseconds(wait))
                            guard HomeChat.shared.listOpen, HomeChat.shared.returning == back else { return }
                            if let back { if !HomeTurnPlace.bring(back, moving: false) { proxy.scrollTo(back, anchor: .top) } }
                            else { proxy.scrollTo(Self.messages, anchor: .top) }
                        }
                        HomeChat.shared.returned()
                    }
                }
                .onChange(of: HomeChat.shared.listOpen) { _, open in
                    Task { @MainActor in
                        if open {
                            // The rows are laid out first: they are what it
                            // slides over.
                            try? await Task.sleep(for: .milliseconds(60))
                            guard HomeChat.shared.listOpen else { return }
                            withAnimation(DS.Motion.standard) { proxy.scrollTo(Self.messages, anchor: .top) }
                        } else {
                            guard HomeChat.shared.listStands else { return }
                            withAnimation(DS.Motion.standard) { proxy.scrollTo(FeedScreen.roomTitleAnchor, anchor: .top) }
                            try? await Task.sleep(for: .milliseconds(420))
                            HomeChat.shared.cleared()
                        }
                    }
                }
                .onChange(of: HomeChat.shared.latest) { _, new in
                    guard let new else { return }
                    Task { @MainActor in
                        // Asked inside a row, its answer slides up as its row
                        // grows: one move.
                        if new.after == nil, await HomeSlide.shared.up(to: new.target) { return }
                        guard HomeChat.shared.latest == new else { return }
                        // The rows have their heights first: a list that slides as
                        // they change loses its place, and how long they take is
                        // the phone's to say.
                        try? await Task.sleep(for: .milliseconds(120))
                        await HomeTurnPlace.grown(new.target)
                        guard HomeChat.shared.latest == new else { return }
                        // A row stays where you tapped it. Home moves only as far
                        // as shows all it holds, up to what stands after it, and
                        // never past the row's own name.
                        guard let after = new.after else {
                            if HomeTurnPlace.bring(new.target, moving: true) { return }
                            withAnimation(DS.Motion.standard) { proxy.scrollTo(new.target, anchor: .top) }
                            return
                        }
                        // All of it is in sight: nothing moves.
                        if HomeTurnPlace.fits(new.target) { return }
                        withAnimation(DS.Motion.standard) { proxy.scrollTo(after) }
                        try? await Task.sleep(for: .milliseconds(450))
                        guard HomeChat.shared.latest == new else { return }
                        withAnimation(DS.Motion.standard) { proxy.scrollTo(new.target) }
                    }
                }
                #if DEBUG
                // `-homeListOpen YES`: the + is tapped, for a screenshot.
                .task {
                    guard UserDefaults.standard.bool(forKey: "homeListOpen") else { return }
                    try? await Task.sleep(for: .seconds(6))
                    withAnimation(DS.Motion.standard) { HomeChat.shared.openList() }
                    // `-homeListClose YES`: and tapped again, onto its receipt.
                    guard UserDefaults.standard.bool(forKey: "homeListClose") else { return }
                    try? await Task.sleep(for: .seconds(3))
                    HomeListSlip.shared.tear()
                    withAnimation(DS.Motion.standard) { HomeChat.shared.closeList() }
                }
                // `-homeChat "month,places"`: opens the list and asks each in turn.
                .task {
                    guard let spec = UserDefaults.standard.string(forKey: "homeChat") else { return }
                    try? await Task.sleep(for: .seconds(8))
                    withAnimation(DS.Motion.standard) { HomeChat.shared.openList() }
                    try? await Task.sleep(for: .seconds(1))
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
