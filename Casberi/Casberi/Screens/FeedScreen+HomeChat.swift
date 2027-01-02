import SwiftUI

/// **WHAT NEEDS YOU, THEN YOUR LIST.** Under the cards and their keys stands
/// what needs you, if anything does, and then a list: what your money did, what
/// you follow and watch, your risks, and what you keep. A row opens in place
/// onto a module holding what its page held; one is open at a time, and tapped
/// again it shuts.
///
/// It stood behind a + for a while. Everything on Home is one scroll now, so
/// Home floats no button.
extension FeedScreen {
    /// Reads what the list's figures say, and draws nothing. It stands whether or
    /// not anything needs you.
    func homeListReads() -> some View {
        Color.clear.frame(height: 1).accessibilityHidden(true)
            .modifier(homeChatReads)
            .homeChatRow()
    }

    static let homeFloorAnchor = "homeFloor"

    private func homeOpenMonth() {
        DSHaptic.selection()
        let chat = HomeChat.shared
        // The leaf as it stands: every row of it down to one that is open,
        // where the plate parts.
        var leaf: [String] = []
        for row in chat.rows where row.plate == .money && chat.rows.first == .month {
            leaf.append(HomeLeafShape.piece(row.id))
            if chat.openRow == row { break }
        }
        chat.leaving(row: .month)
        ActivitySeen.shared.leavingForPage()
        // Out of its leaf, which turns up off the page, and back onto it.
        PageGrow.shared.open(HomeChat.Row.month.id, leaf: leaf, chrome) {
            chrome.openWalletActivity(fromActivity: Self.homeWalletName)
        }
    }

    // MARK: - The list

    /// The rows and what the open one holds, and the plate.
    @ViewBuilder
    func homeList(adding: Bool) -> some View {
        let chat = HomeChat.shared
        let rows = homeListRows(adding: adding)
        Group {
            ForEach(Array(rows.enumerated()), id: \.element) { n, row in
                // What a row holds opens inside the row: a list whose rows
                // leave forgets how tall the rest are, and for a frame Home
                // had no page to stand on and was thrown to its top.
                let open = chat.openRow == row
                let leads = n == 0 || rows[n - 1].plate != row.plate
                // The month's rows are its leaf, while the month leads them.
                let leaf = rows.first == .month && row.plate == .money
                    ? HomeLeafPiece(head: row == .month, last: n == rows.count - 1 || rows[n + 1].plate != row.plate,
                                    hangs: !rows[..<n].contains { $0 == chat.openRow },
                                    id: HomeLeafShape.piece(row.id)) : nil
                // The board says what it is, as the month does over its rows.
                let titled = leads && row.plate == .watched
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        if titled { HomeWatchingTitle() }
                        homeListRow(row, open: open)
                    }
                        .padding(.horizontal, HomeThread.lead)
                        .bubbleArrives(n, from: DSBubble.dealt, returns: true)
                        .background { HomeTurnPlace(id: row.id) }
                        .background { PageRow(id: row.id) }
                        .modifier(HomeListPlate(top: leads || chat.openRow == rows[n - 1],
                                                foot: n == rows.count - 1 || rows[n + 1].plate != row.plate || open,
                                                leaf: leaf))
                    HomeAnswerSlot(open: open) {
                        ForEach(open ? chat.trail : []) { turn in
                            homeChatTurn(turn, leads: turn.id == chat.trail.first?.id)
                                // Clear of its row, as it is of the next one.
                                .padding(.top, turn.id == chat.trail.first?.id ? HomeThread.gap : 0)
                                // What it holds stands clear of the row after it.
                                .padding(.bottom, HomeThread.gap * 2)
                                .modifier(HomeAnswerShows(going: chat.shutting.contains(turn.id)))
                                .background { HomeTurnPlace(id: turn.id.uuidString) }
                        }
                    }
                }
                // Between two plates.
                .padding(.top, leads && n > 0 ? HomeThread.gap : 0)
                .id(row.id)
                .homeChatRow()
            }
            homeKeptPlate(homeKept)
                .padding(.top, HomeThread.gap)
                .bubbleArrives(rows.count, from: DSBubble.dealt, returns: true)
                .id(HomeChat.keptID)
                .onChange(of: rows, initial: true) { chat.rows = rows }
                .homeChatRow()
        }
        .environment(\.bubbleStep, 0.03)
    }

    /// **WHAT YOU ADDED, RIGHT UNDER THE KEYS.** It stood after the whole
    /// list, under everything Home holds, so the answer to what you had just
    /// done was the last thing on the page.
    @ViewBuilder
    func homeLandedThreads() -> some View {
        ForEach(homeLandings) { turn in
            homeChatTurn(turn, leads: false)
                // In the column of the cards' marks, as what needs you is.
                .padding(.leading, HomeThread.lead)
                .padding(.bottom, HomeThread.gap)
                .id(turn.id.uuidString)
                .homeChatRow()
        }
    }

    /// An app unlinked since is not said to be linked.
    private var homeLandings: [HomeChat.Turn] {
        HomeChat.shared.landings.filter { turn in
            guard case .added(let one) = turn.ask, case .app(let name)? = one.page else { return true }
            return bridges.bridges.contains { $0.name == name && $0.status != .paused }
        }
    }

    /// The rows that stand now: none is here empty, to nudge.
    private func homeListRows(adding: Bool) -> [HomeChat.Row] {
        let standing = homeRowsStanding
        return HomeChat.Row.allCases.filter { row in
            guard standing.contains(row) else { return false }
            // While something is being added the list keeps to what can be added to.
            return !adding || !(row == .month || row == .roundUps || row == .risks)
        }
    }

    /// A name and its figure, in the cards' own columns.
    @ViewBuilder
    private func homeListRow(_ row: HomeChat.Row, open: Bool) -> some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        switch row {
        case .month:
            HomeMonthLine(mask: mask) { homeOpenMonth() }
        case .roundUps:
            let reading = SpendingReading.shared
            let month = reading.roundUpsMonth
            // A move empties the count, so until you look it says where it went.
            let saved = reading.roundUpsSaved != nil
            HomeHoldingLine(name: String(localized: "Rounded up"),
                            figure: saved ? String(localized: "Now private") : !reading.isRead ? nil
                                : mask ?? (month < 0.005 ? "$0" : AppleWalletRoom.money(month, "USD")),
                            figureInk: saved ? DS.confirmInk : DS.textPrimary, figureAs: .heavy,
                            state: open, act: { homeOpenRow(.roundUps) }) { AssetMark(name: "USDC", size: DS.Mark.row) }
        case .earned:
            let places = Earned.shared.places()
            HomeHoldingLine(name: WalletDoor.earned.label, figure: mask ?? AppleWalletRoom.money(Earned.shared.usd(), "USD"),
                            figureAs: .heavy, state: nil, act: {
                                // What it earned and where it earns are one page: Earn's table.
                                MoveGrow.shared.open(.earn, chrome, start: nil)
                            }) {
                if places.count == 1 { BridgeIcon(name: places[0].name, size: DS.Face.row, circular: true) }
                else { HomeMarkCluster(marks: places.map(\.name)) }
            }
        case .linked:
            // What your banks, exchanges and apps hold, apart from the balance.
            let holders = homeLinkedHolders
            let quiet = homeLinkedQuiet
            let marks = holders.map(Self.venueMark) + quiet
            let count = holders.count + quiet.count
            // Its own word however many there are, as Following's is, over
            // what they hold, or how many where none says.
            HomeHoldingLine(name: String(localized: "Linked"),
                            figure: homeApps.isEmpty ? "\(count)" : mask ?? WalletValue.exactMoney(homeAppsUSD),
                            figureInk: homeApps.isEmpty ? DS.textSecondary : DS.textPrimary,
                            figureAs: .flaps, state: count == 1 ? nil : open, act: {
                                guard count == 1 else { homeOpenRow(.linked); return }
                                if let only = holders.first { homeOpenLinked(only, from: row) }
                                else if let only = quiet.first { homeOpenLinked(app: only, from: row) }
                            }) {
                HomeMarkCluster(marks: marks)
            }
        case .following:
            let followed = FollowedNews.followed
            let held = followed.compactMap { wallet.valueSamples(forAddress: $0).last?.usd }
            // One wallet has no list to choose from: straight to its page.
            HomeHoldingLine(name: WalletDoor.following.label,
                            figure: held.isEmpty ? nil : mask ?? WalletValue.exactMoney(held.reduce(0, +)),
                            figureAs: .flaps, state: followed.count == 1 ? nil : open, act: { if followed.count == 1 { HomeChat.shared.leaving(row: .following); homeOpenFollowed(followed[0], from: row.id) } else { homeOpenRow(.following) } }) {
                HomePairFace(addresses: followed)
            }
        case .watchlist:
            let tokens = Watchlist.shared.tokens
            // The token that moved most today; none has, no figure.
            let mover = WatchlistRules.biggestMover(tokens, quotes: WatchlistPrices.shared.quotes)
            // Quiet: Home stands on this figure every day, and red every day
            // would say something needs you.
            HomeHoldingLine(name: WalletDoor.watchlist.label,
                            // Which token, once there is more than one to mean.
                            figure: mover.map { tokens.count > 1 ? "\($0.symbol) \($0.change.words)" : $0.change.words },
                            figureInk: DS.textSecondary, figureAs: .flaps,
                            spoken: mover?.symbol, state: open, act: { homeOpenRow(.watchlist) }) {
                // The one that moved first, then the others you watch.
                HomeMarkCluster(marks: [mover?.symbol].compactMap { $0 } + tokens.map(\.symbol), tokens: true)
            }
        case .risks:
            // What waits and what is new to look at, on one page: nothing of
            // it is drawn in place.
            let count = homeNeedsYouCount
            HomeHoldingLine(name: WalletSection.needsYou.label,
                            figure: count > 0 ? String(localized: "\(count) new") : String(localized: "None new"),
                            figureInk: count > 0 ? DS.attentionInk : DS.textSecondary, figureAs: .flaps,
                            state: nil, act: { HomeChat.shared.leaving(row: .risks); homeOpen(.needsYou, from: HomeChat.Row.risks.id) }) {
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
                guard chat.trail.isEmpty else { return }
            }
            withAnimation(DS.Motion.standard) { chat.open(ask) }
        }
    }

    /// What you keep, and the way to more of it.
    enum HomeKept: Hashable { case contacts, notes, settings, add, link, follow, watch }

    private var homeKept: [HomeKept] {
        var out: [HomeKept] = []
        if HomeChat.shared.peopleCount > 0 { out.append(.contacts) }
        if HomeChat.shared.notes > 0 { out.append(.notes) }
        out.append(.settings)
        // Linking, following and watching never leave the choices: each adds
        // to a list Home keeps. Once they are all that is left, each is its
        // own row, since "something" would promise a list. Watching moves
        // to the foot of the Watchlist once there is one: three adds made
        // the plate, and the book beside it, a row too tall.
        if homeAddable.allSatisfy({ $0 == .link || $0 == .follow || $0 == .watch }) {
            out += Watchlist.shared.tokens.isEmpty ? [.link, .follow, .watch] : [.link, .follow]
        }
        else { out.append(.add) }
        return out
    }

    /// Your contacts as their book, beside the rows; where the rows' names do
    /// not fit whole beside it, Contacts is a row among them as it was.
    @ViewBuilder
    private func homeKeptPlate(_ kept: [HomeKept]) -> some View {
        let rest = kept.filter { $0 != .contacts }
        if kept.contains(.contacts), !rest.isEmpty, !typeSize.isAccessibilitySize {
            ViewThatFits(in: .horizontal) {
                homeBookBeside(rest, wide: HomeBook.wide)
                homeBookBeside(rest, wide: HomeBook.narrow)
                homeKeptRows(kept)
            }
        } else {
            homeKeptRows(kept)
        }
    }

    private func homeBookBeside(_ rest: [HomeKept], wide: CGFloat) -> some View {
        HStack(alignment: .top, spacing: DS.Space.s2) {
            homeBook.frame(width: wide)
            homeKeptRows(rest)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func homeKeptRows(_ kept: [HomeKept]) -> some View {
        VStack(spacing: 0) {
            ForEach(kept, id: \.self) { homeKeptRow($0) }
        }
        .padding(.horizontal, HomeThread.lead)
        .settingsPlate()
    }

    private var homeBook: some View {
        let name = HomeAddItem.contact.label
        return Button { homeOpenKept(.contact) } label: { Color.clear }
            .buttonStyle(HomeBook(name: name))
            .frame(maxHeight: .infinity)
            .background { PageRow(id: Self.homeKeptRow(name)) }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Text(verbatim: name))
    }

    @ViewBuilder
    private func homeKeptRow(_ one: HomeKept) -> some View {
        let chat = HomeChat.shared
        switch one {
        case .contacts:
            HomeHoldingLine(name: HomeAddItem.contact.label,
                            act: { homeOpenKept(.contact) }) {
                // Nobody named by address: the phone's own contacts, say.
                if chat.people.isEmpty { DSGlyphLead(glyph: HomeAddItem.contact.glyph) }
                else { HomePairFace(addresses: chat.people.map(\.address)) }
            }
                .background { PageRow(id: Self.homeKeptRow(HomeAddItem.contact.label)) }
        case .notes:
            // Only while you still have notes written in an earlier build:
            // the page lists them, and nothing here writes a new one.
            HomeHoldingLine(name: String(localized: "Notes"), figure: "\(chat.notes)", figureInk: DS.textSecondary,
                            act: {
                                DSHaptic.selection()
                                ActivitySeen.shared.leavingForPage()
                                route.push(.notes)
                            }) { HomeSlipFace() }
        case .settings:
            HomeHoldingLine(name: HomeAddItem.settings.label, act: { homeOpenKept(.settings) }) {
                DSGlyphLead(glyph: "gearshape.fill")
            }
            .background { PageRow(id: Self.homeKeptRow(HomeAddItem.settings.label)) }
        case .add:
            homeAddRow(String(localized: "Add something"), id: "add", homeAdding)
        case .link:
            homeAddRow(String(localized: "Link an account"), id: "link", homeAdding(at: .link))
        case .follow:
            homeAddRow(String(localized: "Follow a wallet"), id: "follow", homeAdding(at: .follow))
        case .watch:
            homeAddRow(String(localized: "Watch a token"), id: "watch", homeAdding(at: .watch))
        }
    }

    /// A row that brings something in: pink, under what you keep.
    private func homeAddRow(_ name: String, id: String, _ adding: HomeAdding) -> some View {
        HomeHoldingLine(name: name, nameInk: DS.moveInk, act: { homeRaise(id, adding) }) {
            DSGlyphLead(glyph: "plus", tint: DS.moveInk)
        }
        .background { PageRow(id: Self.homeKeptRow(id)) }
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
        case .roundUps:
            walletRoundUpsVerbs.map { verb in HomeReply(id: verb.word, name: verb.word) { walletDo(verb) } }
                + [HomeReply(id: "change", name: String(localized: "Change")) { chrome.homeAdding = homeAdding(at: .savings) }]
        // A list shows what you have; adding to one is a row below Settings.
        default: []
        }
    }

    /// What the replies' figures are read from, off the body.
    private var homeChatReads: HomeChatReads {
        HomeChatReads(scope: walletSpendingScope, spendingKey: walletSpendingKey,
                      risks: homeRisksUnseen, adding: chrome.homeAdding != nil,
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
                    HomeAddTold(words: homeChatAnswer(turn.ask, mask: mask))
                }
            }
            Group {
                switch turn.ask {
                // Earned opens Earn: nothing of it is drawn in place.
                case .earned: EmptyView()
                case .roundUps: homeRoundUpsModule(mask: mask)
                case .linked: homeLinkedModule(mask: mask)
                case .following: homeFollowingModule
                case .watchlist: homeWatchlistModule
                // Needs you opens its page.
                case .risks: EmptyView()
                case .added: EmptyView()
                }
            }
            .environment(\.cardGrowOff, true)
            // The card is there as its row opens: its bars do not wait for one.
            .environment(\.chartLead, 0.04)
            let acts = homeChatActs(turn.ask)
            if case .roundUps = turn.ask {
                // What you can do with the pot is a bar of keys, as under a
                // token: take it out, turn it private once there is enough,
                // change how it rounds.
                DSVerbKeys(keys: acts.map { act in .init(id: act.id, word: act.name) { act.act() } })
                    .padding(.top, HomeThread.gap - HomeThread.close)
            } else if !acts.isEmpty { homeChatReplies(acts).padding(.top, HomeThread.gap - HomeThread.close) }
        }
    }

    private static func homeChatMonth(_ month: Date) -> String { month.formatted(.dateTime.month(.wide)) }

    private static func homeChatAsked(_ ask: HomeChat.Ask) -> String {
        switch ask {
        case .earned: WalletDoor.earned.label
        case .roundUps: WalletDoor.roundUps.label
        case .linked: String(localized: "Linked")
        case .following: WalletDoor.following.label
        case .watchlist: WalletDoor.watchlist.label
        case .risks: WalletSection.needsYou.label
        case .added(let one): one.asked
        }
    }

    private func homeChatAnswer(_ ask: HomeChat.Ask, mask: String?) -> Text {
        switch ask {
        // Earned opens Earn and is never answered in place.
        case .earned:
            return Text(verbatim: WalletDoor.earned.label)
        case .roundUps:
            let sum = mask ?? AppleWalletRoom.money(SpendingReading.shared.roundUpsMonth, "USD")
            return Text("You rounded up \(HomeThread.figure(sum)) in \(Self.homeChatMonth(.now))")
        case .linked:
            guard !homeApps.isEmpty else { return Text("Linked") }
            return Text("Your linked accounts hold \(HomeThread.figure(mask ?? WalletValue.exactMoney(homeAppsUSD)))")
        case .following:
            let followed = FollowedNews.followed
            let held = followed.compactMap { wallet.valueSamples(forAddress: $0).last?.usd }
            guard !followed.isEmpty else { return Text("You follow no wallets") }
            guard !held.isEmpty else { return followed.count == 1 ? Text("You follow 1 wallet") : Text("You follow \(followed.count) wallets") }
            let money = HomeThread.figure(mask ?? WalletValue.exactMoney(held.reduce(0, +)))
            return followed.count == 1 ? Text("1 you follow holds \(money)") : Text("\(followed.count) you follow hold \(money)")
        case .watchlist:
            return homeWatchWords
        // Needs you opens its page and is never answered in place.
        case .risks:
            return Text(verbatim: WalletSection.needsYou.label)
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

    /// What the Add thread opens under: the last thing said here.
    var homeChatBefore: (asked: String, told: Text)? {
        guard let turn = HomeChat.shared.turns.last else { return nil }
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        return (Self.homeChatAsked(turn.ask), homeChatAnswer(turn.ask, mask: mask))
    }

    // MARK: - The other places

    /// `-roundUpsSavedSample <dollars>`: the stamp is asked for, so its figure draws.
    private static var roundUpsSavedSampled: Bool {
        #if DEBUG
        UserDefaults.standard.string(forKey: "roundUpsSavedSample") != nil
        #else
        false
        #endif
    }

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
            if reading.roundUpsSaved != nil || show.saved != nil || show.stamped || Self.roundUpsSavedSampled {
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
                    MerchantFace(name: entry.name)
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

    /// Each linked account and what it holds.
    private func homeLinkedModule(mask: String?) -> some View {
        let holders = homeLinkedHolders
        return DSOpening {
            VStack(spacing: 0) {
                ForEach(holders) { homeLinkedAccountRow($0, mask: mask) }
                // The ones that hold nothing they can tell, after the rest.
                ForEach(homeLinkedQuiet, id: \.self) { homeLinkedQuietRow($0) }
            }
            .environment(\.homeHoldingTall, 1)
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
                    homeWatchlistRows(tokens)
                }
            }
        }
    }

    /// The tokens you watch and, under them, the way to watch another: the
    /// one list that carries its own add.
    @ViewBuilder
    private func homeWatchlistRows(_ tokens: [WatchedToken]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HomeChatMore(items: tokens) { token in watchlistRow(token) { homeOpenWatched(token) }.background { PageRow(id: token.id) } }
            homeAddRow(String(localized: "Watch a token"), id: "watch", homeAdding(at: .watch))
        }
    }

    private func homeOpenWatched(_ token: WatchedToken) {
        feedSheet = .watchedToken(token.id)
    }
}

// MARK: - Parts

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
            Text(verbatim: words)
                .lineSpacing(DSThreadBubble.leading)
                .dsText(.body20).foregroundStyle(DS.textPrimary)
                .dsSaid(yours: true)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressSpring())
        .accessibilityHint(Text("Puts the answer away"))
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// A module's list: the first few, and the rest where it stands.
struct HomeChatMore<Item: Identifiable, Row: View>: View {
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

/// The head of the month's leaf (`HomeLeafShape`), in a body of its own: its
/// figure waits for a move's bar to go into it (`HomeMonthHold`), and Home is
/// not drawn again for that. The month's name is the leaf's title, in the
/// middle as on a calendar's page, and what you spent is the first of its
/// rows. Large under the name, the figure read as a headline and nobody could
/// tell it opened. The name and the row are one button, so the title is never
/// a dead place to press.
struct HomeMonthLine: View {
    let mask: String?
    let open: () -> Void

    var body: some View {
        // The page's own figure, whatever the page last stood on.
        let spent = HomeMonthHold.shared.shown(HomeChat.shared.monthSpent)
        let figure = SpendingReading.shared.read ? mask ?? FeedScreen.homeSmallMoney(spent) : nil
        let month = HomeChat.thisMonth().formatted(.dateTime.month(.wide))
        // A month just begun has nothing to tell yet, or to circle.
        let said = spent < 0.5 ? nil : figure.map { String(localized: "You spent \($0) in \(month)") }
        Button(action: open) {
            VStack(spacing: DS.Space.s1) {
                Text(verbatim: month).dsText(.heading20).fontWeight(.medium).foregroundStyle(DS.textPrimary)
                    .frame(maxWidth: .infinity)
                // Named for what it opens, everything that happened; its
                // figure is what you spent, bare as every row's is.
                HomeHoldingLine(name: WalletSection.activity.label, figure: figure, figureAs: .heavy,
                                figureSaid: said, act: nil) {
                    DSGlyphLead(glyph: "list.bullet")
                }
            }
            .padding(.top, HomeLeafShape.head)
            .contentShape(Rectangle())
        }
        .buttonStyle(HomeLeafPress(row: HomeLeafShape.piece(HomeChat.Row.month.id)))
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: [month, WalletSection.activity.label, said ?? figure.map { String(localized: "\($0) spent") }].compactMap { $0 }.joined(separator: ". ")))
    }
}

/// What the board of Needs you, Watchlist, Following and Linked is called. The
/// month over it had a name and the board had none, so its rows read as what
/// was left over. One word, set as the month's is, and no part of any row.
struct HomeWatchingTitle: View {
    var body: some View {
        Text("Watching").dsText(.heading20).fontWeight(.medium).foregroundStyle(DS.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.top, DS.Space.s2)
            .padding(.bottom, DS.Space.s1)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One row's piece of the plate it stands on (`HomeChat.Plate`). The plate parts under an
/// open row, so its answer stands on the page and never as a card in a card:
/// the open row rounds the plate off, and the row after it starts one again.
private struct HomeListPlate: ViewModifier {
    let top: Bool
    let foot: Bool
    /// The month's leaf, where this row is a piece of it.
    var leaf: HomeLeafPiece? = nil
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        let r = DSBubble.radius
        let shape = UnevenRoundedRectangle(topLeadingRadius: top ? r : 0, bottomLeadingRadius: foot ? r : 0,
                                           bottomTrailingRadius: foot ? r : 0, topTrailingRadius: top ? r : 0,
                                           style: .continuous)
        VStack(spacing: 0) {
            // A list asks a row only for the height it ends at, so the plate's
            // own air is walked there with the answer's room.
            Color.clear.modifier(HomeRowTall(tall: top ? DS.Space.s2 : 0))
            content
            Color.clear.modifier(HomeRowTall(tall: foot ? DS.Space.s2 : 0))
        }
        .background {
            shape.fill(HomeSlipPaper.fill)
                .overlay(alignment: .top) { if leaf?.head == true { HomeLeafHoles() } }
                .cardEdge(shape, on: top)
                // Over the next piece's edge: at a text size whose rows end
                // between two pixels, the page showed as a line between them.
                .padding(.bottom, foot ? 0 : -1)
                .bubbleArrives(0, from: 1, returns: true)
                .background { if let leaf { PageRow(id: leaf.id) } }
        }
        // The leaf lifts as one sheet; its rings and the leaves under it stay.
        .modifier(HomeLeafTilt(on: leaf?.hangs == true))
        .background { if leaf?.last == true { HomeLeafUnder().bubbleArrives(0, from: 1, returns: true) } }
        .overlay(alignment: .top) {
            if leaf?.head == true {
                HomeLeafRings().offset(y: -HomeLeafShape.rise).bubbleArrives(0, from: 1, returns: true)
            }
        }
        .padding(.top, leaf?.head == true ? HomeLeafShape.rise : 0)
        .padding(.bottom, leaf?.last == true ? HomeLeafShape.foot : 0)
        .animation(still || HomeChat.shared.roomAtOnce ? nil : DS.Motion.standard, value: top)
        .animation(still || HomeChat.shared.roomAtOnce ? nil : DS.Motion.standard, value: foot)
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
    /// `least`: under that far in, it is left where it stands.
    @MainActor static func clear(_ id: String, above edge: CGFloat, most: CGFloat, least: CGFloat = 0.5) {
        guard let (mark, list) = found(id), !list.isTracking else { return }
        let under = mark.convert(mark.bounds, to: nil).maxY - edge
        guard under > least, under <= most else { return }
        let from = left(list)?.from ?? list.contentOffset.y
        let to = within(list, list.contentOffset.y + under)
        slid = (from, to)
        list.setContentOffset(CGPoint(x: list.contentOffset.x, y: to), animated: !UIAccessibility.isReduceMotionEnabled)
    }

    /// The same while what stands over it is still growing: the list goes up
    /// with it a frame at a time, so a card opening and the page making room
    /// are one move. It waited for the card to finish, then slid: two moves
    /// with a pause between. Stops at `most`, so what opened keeps its top.
    @MainActor static func follow(_ id: String, above edge: CGFloat, most: CGFloat, frames: Int = 30) async {
        var gone: CGFloat = 0
        for _ in 0..<frames {
            guard let (mark, list) = found(id), !list.isTracking else { return }
            let under = min(mark.convert(mark.bounds, to: nil).maxY - edge, most - gone)
            if under > 0.5 {
                let from = left(list)?.from ?? list.contentOffset.y
                let to = within(list, list.contentOffset.y + under)
                gone += to - list.contentOffset.y
                slid = (from, to)
                list.contentOffset.y = to
            }
            try? await Task.sleep(for: .milliseconds(16))
        }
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

    /// Slides the list up until all its row holds is on the screen, and stops
    /// where the row's name would leave the top. Nothing moves for one that fits.
    @MainActor static func show(_ id: String) -> Bool {
        guard let (mark, list) = found(id), let cell = cell(mark) else { return false }
        guard !list.isTracking else { return true }
        let inset = list.adjustedContentInset, down = list.contentOffset.y
        let over = mark.convert(mark.bounds, to: list).minY - DS.Space.s3 - down - inset.top
        let under = cell.frame.maxY - down - (list.bounds.height - inset.bottom)
        // Its name already under the clock: back down to it.
        let by = over < 0 ? over : min(over, max(0, under))
        guard abs(by) > 0.5 else { return true }
        list.setContentOffset(CGPoint(x: list.contentOffset.x, y: within(list, down + by)),
                              animated: !UIAccessibility.isReduceMotionEnabled)
        return true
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
    let risks: Int
    let adding: Bool
    let watch: ([WatchedToken]) async -> Void
    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        content
            .onChange(of: scope, initial: true) { _, scope in
                SpendingReading.shared.narrow(scope)
                HomeChat.shared.reread()
            }
            // A past month can change with the page's own reading standing still.
            .onChange(of: SpendingReading.shared.page) { HomeChat.shared.reread() }
            .onChange(of: SpendingReading.shared.months) { HomeChat.shared.reread() }
            // The icon's Risks says the same number.
            .onChange(of: risks + NeedsYouBoard.shared.asks, initial: true) { _, new in QuickActions.risksNew = new }
            .task(id: spendingKey) {
                await GestureGate.idle()
                guard !Task.isCancelled else { return }
                PriceRisesSource.tell(context, key: spendingKey)
                await SpendingReading.shared.refresh(context, key: spendingKey)
                HomeChat.shared.reread()
            }
            .task { FollowedNews.shared.refresh(context) }
            // Read again as the thread that adds one is put away.
            .task(id: adding) {
                guard !adding else { return }
                HomeChat.shared.readKept(context)
                // Contacts' number is the list's own, built behind a still hand.
                await GestureGate.idle()
                guard !Task.isCancelled else { return }
                ContactIndexSources.rebuild(context: context)
            }
            .task(id: Watchlist.shared.tokens.map(\.id)) { await watch(Watchlist.shared.tokens) }
    }
}

/// A new answer comes up under your eye, and a page goes back to the row or the
/// answer it was opened from.
struct HomeChatFollows: ViewModifier {
    let on: Bool
    let proxy: ScrollViewProxy
    /// Back from a page, nothing is seen until it stands where you left it: a
    /// few frames, in which it was Home's top, then the list shut, then open.
    @State private var placing = HomeChat.shared.left != nil

    func body(content: Content) -> some View {
        if on {
            content
                .opacity(placing ? 0 : 1)
                .onChange(of: placing, initial: true) { _, now in HomeChat.shared.isPlacing = now }
                .onAppear {
                    guard let back = HomeChat.shared.returning else { HomeChat.shared.returned(); placing = false; return }
                    Task { @MainActor in
                        defer { placing = false }
                        if let left = HomeChat.shared.left, let down = HomeChat.shared.leftAt {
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
                                guard HomeChat.shared.returning == back else { return }
                            }
                            if stayed > 0 { HomeChat.shared.returned(); return }
                        }
                        // Once as it is laid out, and again when the rows over
                        // it have their heights.
                        for wait in [30, 350] {
                            try? await Task.sleep(for: .milliseconds(wait))
                            guard HomeChat.shared.returning == back else { return }
                            if !HomeTurnPlace.bring(back, moving: false) { proxy.scrollTo(back, anchor: .top) }
                        }
                        HomeChat.shared.returned()
                    }
                }
                .onChange(of: HomeChat.shared.tops) {
                    Task { @MainActor in
                        // The rows are shut first.
                        try? await Task.sleep(for: .milliseconds(60))
                        withAnimation(DS.Motion.standard) { proxy.scrollTo(FeedScreen.roomTitleAnchor, anchor: .top) }
                    }
                }
                .onChange(of: HomeChat.shared.latest) { _, new in
                    guard let new else { return }
                    Task { @MainActor in
                        // Asked inside a row, its answer slides up as its row
                        // grows: one move.
                        if !new.inPlace, await HomeSlide.shared.up(to: new.target) { return }
                        guard HomeChat.shared.latest == new else { return }
                        // The rows have their heights first: a list that slides as
                        // they change loses its place, and how long they take is
                        // the phone's to say.
                        try? await Task.sleep(for: .milliseconds(120))
                        await HomeTurnPlace.grown(new.target)
                        guard HomeChat.shared.latest == new else { return }
                        // A row stays where you tapped it. Home moves only as far
                        // as shows all it holds, and never past the row's own name.
                        if new.inPlace ? HomeTurnPlace.show(new.target) : HomeTurnPlace.bring(new.target, moving: true) { return }
                        withAnimation(DS.Motion.standard) { proxy.scrollTo(new.target, anchor: .top) }
                    }
                }
                #if DEBUG
                // `-homeFoot YES`: Home at its foot, for a screenshot.
                .task {
                    guard UserDefaults.standard.bool(forKey: "homeFoot") else { return }
                    try? await Task.sleep(for: .seconds(6))
                    withAnimation(DS.Motion.standard) { proxy.scrollTo(FeedScreen.homeFloorAnchor, anchor: .bottom) }
                }
                // `-homeChat "watchlist,risks"`: opens each row in turn.
                .task {
                    guard let spec = UserDefaults.standard.string(forKey: "homeChat") else { return }
                    try? await Task.sleep(for: .seconds(8))
                    let asks: [String: HomeChat.Ask] = ["roundUps": .roundUps, "linked": .linked, "following": .following, "watchlist": .watchlist, "risks": .risks]
                    for word in spec.split(separator: ",") {
                        guard let ask = asks[String(word)] else { continue }
                        withAnimation(DS.Motion.standard) { HomeChat.shared.open(ask) }
                        try? await Task.sleep(for: .seconds(1))
                    }
                }
                #endif
        } else {
            content
        }
    }
}
