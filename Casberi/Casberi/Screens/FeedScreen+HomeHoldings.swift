import SwiftUI

/// What Home's holdings card shows and has open. None of it is remembered:
/// the card is always shut when you come back to Home, so the feed under it
/// is never buried.
@MainActor @Observable
final class HoldingsFold {
    static let shared = HoldingsFold()

    private(set) var lens: HoldingsLens = .all
    /// All's whole list stands open.
    private(set) var more = false
    /// The one place open under Private or Public.
    private(set) var openPlace: String?
    /// Linked stands open into its accounts.
    private(set) var linkedOpen = false
    /// The one token open under All.
    private(set) var openToken: String?
    /// The lists whose rows under $10 stand open: All's (`allSmall`), or a
    /// network's id.
    private(set) var openSmall: Set<String> = []

    /// All's own small fold.
    static let allSmall = "all"
    /// Every ask in Needs you stands (`homeNeedsCard`).
    private(set) var asksOpen = false
    func toggleAsks() { asksOpen.toggle() }

    private init() {
        #if DEBUG
        // `-holdingsLens all|private|public`: Home's card starts on a view,
        // with no tap; `-holdingsOpen YES|<place id>` opens it.
        if let asked = UserDefaults.standard.string(forKey: "holdingsLens").flatMap(HoldingsLens.init(rawValue:)) {
            lens = asked
            NSLog("holdingsLens: %@", asked.rawValue)
        }
        if let asked = UserDefaults.standard.string(forKey: "holdingsOpen") {
            if asked == "YES" { more = true } else { openPlace = asked; openToken = asked.uppercased() }
        }
        #endif
    }

    /// A view picked; All pressed again while it is lit shuts its list.
    func pick(_ picked: HoldingsLens) {
        shut()
        lens = picked
    }

    /// Receive's turn changes the view and nothing else: what stood open
    /// stays open on the cards turning away, and is shut once they are gone.
    func turn(to picked: HoldingsLens) { lens = picked }

    /// What stood open, shut, in the view picked.
    func shut() {
        more = false
        linkedOpen = false
        openPlace = nil
        openToken = nil
        openSmall = []
    }

    /// A door's view, and the place it names open.
    func show(_ asked: HoldingsLens, place: String? = nil) {
        pick(asked)
        openPlace = place
    }

    /// Shut, on All.
    func land() { pick(.all); asksOpen = false }

    /// All's whole list: where a warning about the balance points.
    func openAll() { pick(.all); more = true }

    func toggleMore() { more.toggle(); if !more { openSmall = []; openToken = nil } }

    /// A place opens in place; opening another closes the first.
    func toggle(place id: String) {
        openPlace = openPlace == id ? nil : id
        openSmall = []
    }

    /// A token opens in place, on the places it sits in.
    func toggleLinked() { linkedOpen.toggle() }
    func toggle(token id: String) { openToken = openToken == id ? nil : id }

    func openSmallRows(_ id: String) { openSmall.insert(id) }
}

/// **WHAT YOU HOLD IS ON HOME (owner, 2026-12-16: "i don't think we want to
/// put holdings on home and then also on a second page, that just means we
/// failed at it on home").** Three keys over the balance, its cards under it. All
/// is what your apps hold (Linked), then your biggest tokens, so the rows add
/// up to the balance; Private and Public are their places. A place or a token
/// opens here, Linked goes to its page, and the rows inside open a sheet;
/// none wears a chevron at rest (owner, 2026-12-16: "take all chevrons off").
extension HoldingsLens: DSSectionScope {}

extension FeedScreen {
    /// The lens is your own money's: never an app's pick nor a followed
    /// wallet's, which hold one kind of thing.
    var walletHoldingsLensOn: Bool { walletShowsPrivatePlaces }

    /// A token's move in a day worth saying on its row.
    static let homeMoveFloor = 0.05

    /// **YOUR MONEY STANDS ON THE PAGE.** Three keys choose the view, the
    /// balance is bare under them, and what you hold is loose cards under that
    /// (`HomeLensKeys`): only what you can press has a surface. It was one
    /// grey card holding all of it, in front of two more, and the plates
    /// competed with the cards they held. An app's money or a followed
    /// wallet's has one view, so no keys, and its rows are a list on a card.
    @ViewBuilder
    func homeMoneyWidget() -> some View {
        let lensOn = walletHoldingsLensOn
        let lens: HoldingsLens = lensOn ? HoldingsFold.shared.lens : .all
        VStack(alignment: .leading, spacing: 0) {
        VStack(alignment: .leading, spacing: 0) {
            if lensOn {
                // **WHEN IT WAS READ STANDS OVER THE BALANCE (owner,
                // 2026-12-23: under the balance "it makes the placement
                // different on home than on move").** On a line of its own that
                // is there either way, so the balance and the places under it
                // stand where Move's do whether the reading is live or old.
                // The stamp is the balance's: while Receive's pickers stand
                // in the balance's place it showed through behind them.
                HomeLensKeys(lens: lens, stamp: HomeReceive.shared.asks ? nil : homeLipStamp) { one in
                    // Pressed while Receive's cards are still turning back:
                    // both sets show the view picked.
                    HomeReceive.shared.stays()
                    withAnimation(reduceMotion ? nil : DS.Motion.standard) { HoldingsFold.shared.pick(one) }
                }
                // The cards' edge: one bar, it was seen standing past them.
                .padding(.trailing, HomePlaceBand.inset - DS.Space.s4)
                .padding(.bottom, DS.Space.s1)
                // **ONE RECEIVE: THE VIEWS STEP AWAY WHILE IT IS ON.** Every
                // place you are paid at is on it, under its own word, so the
                // three keys had nothing left to do there but hide the card
                // someone came for. Their room stays, so the cards do not
                // move, and the pickers stand in it.
                .opacity(HomeReceive.shared.on ? 0 : 1)
                .allowsHitTesting(!HomeReceive.shared.on)
                .accessibilityHidden(HomeReceive.shared.on)
                // Gone before the pickers come, and back after they have left.
                .animation(reduceMotion ? nil : HomeReceive.shared.on ? DS.Motion.swap.speed(2) : DS.Motion.swap.delay(0.1),
                           value: HomeReceive.shared.on)
            }
            homeMoneyStack
                // Receive's Token and Network stand in its place.
                .modifier(HomeReceivePicks())
            // Under way's bubble says it, under the cards (`homeUnderWay`).
            if let sending = homeSendLine, !homeUnderWayShown {
                homeSendText(sending)
                    .transition(reduceMotion ? .opacity : .push(from: .bottom))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .clipped()
                    .animation(DS.Motion.slip, value: sending.at)
                    .padding(.top, DS.Space.s2)
            }
            Group {
                // A picker's list stands where the cards do.
                if HomeReceive.shared.on, let pick = HomeReceive.shared.picking {
                    HomeReceivePickList(pick: pick, held: (portfolioShown?.tokensOnly(appsApart: false).positions ?? [])
                        .filter { $0.usd > 0 }.map(\.symbol))
                } else if homePlated || HomeReceive.shared.backs { homeHoldingList() } else { homeHoldingsPlaceholder }
            }
            // The rows' own air makes up the rest; a card's edge is hard, so
            // the cards stand clear of the figure's comma.
            .padding(.top, DS.Space.s1 + (lensOn && homePlated ? DS.Space.s4 : lensOn ? 0 : DS.Space.s2))
        }
        // The cards fill one height in every view (`HomeStack`), so the keys
        // stand right under them and never move.
        .padding(.bottom, !(lensOn && homePlated) ? DS.Space.s2 : HomeStack.air)
        // The keys step away while a list is picked from.
        if !(HomeReceive.shared.on && HomeReceive.shared.picking != nil) {
        HomeMoveKeys().homePlaceCards()
            // One bar: Receive's own light had it follow the others late.
            .geometryGroup()
        HomePickPrivate()
        }
        }
        .padding(.horizontal, DS.Space.s4)
        .padding(.top, lensOn ? 0 : WalletCardFace.headAir)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(ReceiveTravelSpace())
        // Its own height whatever the row offers: offered less, the rows'
        // room gave way and the cards ran down into the foot.
        .fixedSize(horizontal: false, vertical: true)
        // Your money stands from the first frame, from the last reading: it
        // is not said, so it does not land. Dealt in with the thread, a
        // bubble under it stood alone on the page before the balance did.
    }

    /// What you hold, by the view picked over it.
    @ViewBuilder
    private func homeHoldingList() -> some View {
        let fold = HoldingsFold.shared
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let lensOn = walletHoldingsLensOn
        let lens: HoldingsLens = lensOn ? fold.lens : .all
        let lent = walletLentStanding
        let tokens = portfolioShown?.tokensOnly(appsApart: walletOnAll).positions ?? []
        let (assets, opens) = homeListedAssets(mask: mask)
        let apps = homeApps
        let privately = lensOn ? homePrivatePlaces : []
        let publicly = lensOn ? homePublicGroups(tokens: tokens, lent: lent) : []
        let extras = homeHoldingExtras(mask: mask)
        // A new account holds nothing yet: the two tokens most arrive as.
        let leads = !apps.isEmpty && HoldingsAssets.linkedLeads(homeAppsUSD, over: assets.map(\.worth))
        let rows = HoldingsAssets.shut(max(assets.count, assets.isEmpty ? 2 : 0), linked: leads,
                                       extras: !extras.isEmpty || (!apps.isEmpty && !leads))
        // **AS TALL AS ALL (owner, 2026-12-21: Home is one screen at rest).**
        // A shorter view takes that height; one with more places grows the
        // card when you pick it, never Home as it opens.
        let lines = rows.lines

        // **BOTH SIDES STAND THROUGH RECEIVE'S TURN.** The cards you hold and
        // the cards you are paid at are each other's backs (`HomeCardTurn`).
        // Swapped for one another at the cards' edge, the stack stood empty
        // between them. Each side keeps the view it was drawn in until the
        // turn is over, so All's cards are All's while they turn away.
        let turn = HomeReceive.shared
        let shown: HoldingsLens = lensOn ? turn.frontView ?? lens : .all
        let paid: HoldingsLens = turn.backView ?? lens
        let receives = turn.backs ? YourAccountDemo.shownAddress : nil
        // The cards a payment can land on, as they stand (`HomeLanding`).
        let stands: [String] = !lensOn || turn.on || turn.backs ? []
            : shown == .all ? assets.prefix(rows.shown).map(\.id)
            : shown == .publicly ? [HomeLanding.safe] : []
        let list = HomeHoldingsCard(lines: lines, view: shown, plain: lensOn, fronts: turn.fronts || receives == nil,
                                    backView: receives == nil ? nil : paid) {
            switch shown {
            case .all:
                if lensOn {
                    // "8 more" stands under the cards, so they share its height
                    // among them, open or shut: nothing over a list moves as
                    // it opens.
                    let doored = rows.lines > rows.shown + (leads ? 1 : 0)
                    VStack(spacing: 0) {
                        homeAllCards(assets, opens: opens, tokens: tokens, shown: rows.shown, apps: apps, leads: leads,
                                     extras: extras, mask: mask, more: doored,
                                     stack: HomeStack(cards: rows.lines, lines: lines))
                    }
                } else {
                    VStack(spacing: 0) {
                        homeAllRows(assets, opens: opens, tokens: tokens, shown: rows.shown, apps: apps, leads: leads,
                                    extras: extras, mask: mask)
                        homeAllDoor(assets, shown: rows.shown, apps: apps, leads: leads, extras: extras, mask: mask)
                    }
                }
            case .privately:
                homeRestoring.modifier(HomeCardWords()).modifier(HomeCardTurn(place: 0))
                // Each place is its Move card, one stack (`HomePlaceBand`).
                let adds = homeAddable.contains(.tacit) && !privately.contains(where: { $0.id == Self.homeTacitPlace })
                VStack(spacing: 0) {
                    ForEach(privately) { place in
                        let last = place.id == privately.last?.id
                        homePlaceRow(place, mask: mask,
                                     empty: walletPrivatePlaceEmpty(place, rows: PrivateMoneyStore.shared.rows),
                                     band: HomePlaceBand.tint(place.id), first: place.id == privately.first?.id, last: last) {
                            walletPrivateGroupRows(place, rows: PrivateMoneyStore.shared.rows, mask: mask)
                        }
                        .modifier(HomeCardTurn(place: privately.firstIndex { $0.id == place.id } ?? 0))
                        .modifier(CardDepth(ahead: privately.count - 1 - (privately.firstIndex { $0.id == place.id } ?? 0)))
                        .zIndex(Double(privately.firstIndex { $0.id == place.id } ?? 0))
                    }
                }
                .environment(\.homeStack, HomeStack(cards: privately.count, lines: lines - (adds ? 1 : 0)))
                .homePlaceCards()
                // Private ends in Tacit until you have added yours.
                if adds {
                    HomeHoldingLine(name: String(localized: "Add your Tacit account"), nameInk: DS.textSecondary,
                                    quiet: true, act: { route.pushBridge(.tacit) })
                        .modifier(HomeCardWords())
                        // Loose on the page, it turns with the cards it stands under.
                        .modifier(HomeCardTurn(place: privately.count))
                }
            case .publicly:
                // One address, one card: Safe's, its networks on it as a
                // private place's tokens are on theirs. They start shut and
                // one opens at a time, so it stays a card.
                let safe = HomeStack(rows: publicly.count + 1, lines: lines)
                VStack(spacing: 0) {
                    HomeHoldingLine(name: "Safe", act: nil) {
                        DSPlaceMark(mark: "brand-safe")
                    }
                    ForEach(publicly) { group in
                        homePlaceRow(group.place, mask: mask, empty: group.rows.isEmpty) {
                            homeNetworkRows(group, lent: lent, mask: mask)
                        }
                    }
                    HomeStackRun(rows: safe.run)
                }
                .environment(\.homeHoldingTall, safe.tall)
                .padding(.horizontal, DS.Space.s4)
                .modifier(HomeCardWords())
                .background { Rectangle().fill(HomePlaceBand.safe.fill) }
                .clipShape(HomePlaceBand.shape(last: true))
                .cardEdge(HomePlaceBand.shape(last: true), brand: true)
                .environment(\.cardInk, HomePlaceBand.safe.ink)
                .environment(\.cardKeepsStatus, true)
                .modifier(HomeCardGives(name: HomeLanding.safe))
                .modifier(HomeCardTurn(place: 0))
                .homePlaceCards()
            }
        } backs: {
            if let receives {
                HomeReceiveCards(account: receives, lines: lines, lens: lensOn ? paid : nil,
                                 safeRows: publicly.count + 1, front: turn.front)
            }
        }
        .onChange(of: stands, initial: true) { _, now in HomeLanding.shared.stands = now }
        .task(id: lines) { HomeHeadShape.remember(lines) }
        if lensOn { list.homeHoldingReads(self, lent: lent) } else { list }
    }

    // MARK: - Linked

    /// One linked account: whose it is, what it holds, on to its app.
    private func homeLinkedAccountRow(_ holder: WalletPortfolio.Holder, mask: String?) -> some View {
        let size = DS.Mark.row * 0.7
        return HomeHoldingLine(name: Self.linkedName(holder),
                               figure: mask ?? WalletValue.exactMoney(holder.usd.rounded()),
                               figureInk: DS.textSecondary,
                               act: { homeOpenLinked(holder) }) {
            homeLinkedMark(holder, size: size)
                .frame(width: DS.Mark.row, height: DS.Mark.row)
        }
        .background { PageRow(id: holder.address) }
    }

    /// Whose a linked account is: its app's mark, or its bank's.
    func homeLinkedMark(_ holder: WalletPortfolio.Holder, size: CGFloat) -> some View {
        Group {
            if let app = Self.privyApp(holder.address), app.logoURL != nil {
                PrivyAppMark(logoURL: app.logoURL)
            } else if let bank = SimpleFINShape.connID(fromHolder: holder.address) {
                BankMark(connID: bank, size: size)
            } else {
                BridgeIcon(name: Self.venueMark(holder), size: size)
            }
        }
        .frame(width: size, height: size)
    }

    /// What you hold by token, biggest first, as All lists it.
    func homeListedAssets(mask: String?)
        -> (assets: [HoldingsAssets.Asset], opens: [String: () -> Void]) {
        let tokens = portfolioShown?.tokensOnly(appsApart: walletOnAll).positions ?? []
        let listed = walletAssetEntries(tokens: tokens, lent: walletLentStanding, mask: mask)
        return (HoldingsAssets.fold(listed.entries), listed.opens)
    }

    /// Its app's transactions, which go back to Home; never its setup.
    func homeOpenLinked(_ holder: WalletPortfolio.Holder) {
        DSHaptic.selection()
        ActivitySeen.shared.leavingForPage()
        if let seat = RoomAccounts.seats(for: CategoryFold.walletRoom).first(where: { $0.holds(holder.address) }) {
            PageGrow.shared.open(holder.address, chrome) {
                chrome.walletScope = RoomAccounts.scopeID(seat)
                chrome.openWalletPage(.activity, fromActivity: nil, keepingScope: true)
            }
        } else {
            chrome.openApp(holder.label)
        }
    }

    // MARK: - All

    /// **EACH OF YOUR BIGGEST IS A CARD, THE REST ARE ONE.** All was the one
    /// view that was a plain list, while Private's and Public's are cards. Past the biggest, a card each would be a wall of colour, so
    /// "8 more" is one grey card that opens into rows, as Linked does.
    @ViewBuilder
    private func homeAllCards(_ assets: [HoldingsAssets.Asset], opens: [String: () -> Void],
                              tokens: [WalletPortfolio.Position], shown: Int, apps: [HomePlace], leads: Bool,
                              extras: [HomeHoldingExtra], mask: String?, more: Bool, stack: HomeStack) -> some View {
        let fold = HoldingsFold.shared
        let moves = walletHoldingMoves
        let big = Array(assets.prefix(shown))
        let empties = assets.isEmpty ? Self.homeFirstTokens : []
        let cards = (leads ? 1 : 0) + big.count + empties.count
        // How many cards lie over each one's foot: the last lies over them all.
        let stood = cards + (more ? 1 : 0)
        homeAllNotes.modifier(HomeCardWords()).modifier(HomeCardTurn(place: 0))
        VStack(spacing: 0) {
            if leads {
                let holders = homeLinkedHolders
                HomePlaceCard(band: HomePlaceBand.group, open: fold.linkedOpen && holders.count > 1, last: cards == 1 && !more, shades: false, group: true) {
                    homeLinkedLine(holders, mask: mask)
                } rows: {
                    ForEach(holders) { homeLinkedAccountRow($0, mask: mask) }
                }
                .modifier(HomeCardTurn(place: 0))
                .modifier(CardDepth(ahead: stood - 1))
            }
            // Nothing held yet: what will fill it, empty, and the way in.
            ForEach(Array(empties.enumerated()), id: \.element) { n, symbol in
                HomePlaceCard(band: HomePlaceBand.token(symbol), open: false, last: n == empties.count - 1 && !more,
                              shades: n > 0 || leads, named: symbol) {
                    homeEmptyLine(symbol, mask: mask)
                } rows: { EmptyView() }
                    .modifier(HomeCardTurn(place: n + (leads ? 1 : 0)))
                    .modifier(CardDepth(ahead: stood - 1 - n - (leads ? 1 : 0)))
                    .zIndex(Double(n + 1))
            }
            ForEach(Array(big.enumerated()), id: \.element.id) { n, asset in
                HomePlaceCard(band: HomePlaceBand.token(asset.symbol), open: fold.openToken == asset.id,
                              last: n == big.count - 1 && !more, shades: n > 0 || leads, named: asset.symbol.uppercased()) {
                    homeTokenLine(asset, position: tokens.first { $0.symbol.uppercased() == asset.id },
                                  move: moves[HoldingMoves.key(asset.symbol)], mask: mask)
                } rows: {
                    ForEach(asset.entries, id: \.key) { homeTokenPlaceRow($0, opens: opens, mask: mask) }
                }
                // A payment lands on its token's card, and the next one follows.
                .modifier(HomeCardGives(name: asset.id, after: n > 0 ? big[n - 1].id : nil))
                .modifier(HomeCardTurn(place: n + (leads ? 1 : 0)))
                .modifier(CardDepth(ahead: stood - 1 - n - (leads ? 1 : 0)))
                .zIndex(Double(n + 1))
            }
            if more {
                HomePlaceCard(band: HomePlaceBand.rest, open: fold.more, last: true, group: true) {
                    homeMoreLine(assets, shown: shown, apps: apps, leads: leads, open: fold.more, mask: mask)
                } rows: {
                    if !apps.isEmpty, !leads { homeLinkedRows(mask: mask) }
                    homeRestRows(assets, opens: opens, tokens: tokens, moves: moves, shown: shown, extras: extras, mask: mask)
                }
                .modifier(HomeCardGives(name: nil, after: big.last?.id))
                .modifier(HomeCardTurn(place: cards))
                .zIndex(Double(cards + 1))
            }
        }
        .environment(\.homeStack, stack)
        .homePlaceCards()
    }

    /// The tokens a new account sees first, at $0.
    private static let homeFirstTokens = ["ETH", "USDC"]

    /// What is said over All's list: a phone still finding its money, and what
    /// keeps a place out of the figure.
    @ViewBuilder
    private var homeAllNotes: some View {
        homeRestoring
        if walletShowsPrivatePlaces, let status = TacitAccount.shared.status, status.warns {
            walletTacitStatusRow(status, named: true)
        }
    }

    private func homeEmptyLine(_ symbol: String, mask: String?) -> some View {
        HomeHoldingLine(name: symbol, figure: mask ?? "$0", figureInk: DS.textSecondary,
                        act: { MoveMenu.receive(chrome, reduceMotion: reduceMotion) }) {
            AssetMark(name: symbol, size: DS.Mark.row)
        }
        .accessibilityHint(Text(MoveMenu.Verb.receive.label))
    }

    var homeLinkedHolders: [WalletPortfolio.Holder] {
        walletHolderGroups.apps.sorted { $0.usd > $1.usd }
    }

    /// **ONE APP SAYS ITS NAME (2026-12-17):** "Linked" over Wise's whole mark
    /// read as Wise called Linked. Two or more keep the word and the marks two
    /// by two. It opens in place, onto the accounts and what each holds; one
    /// account has nothing to open.
    private func homeLinkedLine(_ holders: [WalletPortfolio.Holder], mask: String?) -> some View {
        let fold = HoldingsFold.shared
        let marks = holders.map(Self.venueMark)
        return HomeLinkedLine(apps: marks, name: Set(marks).count == 1 ? holders.first?.label : nil,
                              figure: mask ?? WalletValue.exactMoney(homeAppsUSD),
                              open: holders.count > 1 ? fold.linkedOpen : nil) {
            if holders.count > 1 {
                withAnimation(DS.Motion.standard) { fold.toggleLinked() }
            } else if let only = holders.first {
                homeOpenLinked(only)
            }
        }
        .background { if holders.count == 1, let only = holders.first { PageRow(id: only.address) } }
    }

    /// Linked as a row, its accounts under it.
    @ViewBuilder
    private func homeLinkedRows(mask: String?) -> some View {
        let holders = homeLinkedHolders
        homeLinkedLine(holders, mask: mask)
        if HoldingsFold.shared.linkedOpen, holders.count > 1 {
            VStack(spacing: 0) {
                ForEach(holders) { holder in homeLinkedAccountRow(holder, mask: mask) }
            }
            .environment(\.homeHoldingTall, 1)
            .transition(.homeHoldingOpens)
        }
    }

    /// All's list on the page's own paper, where no cards stand behind it.
    @ViewBuilder
    private func homeAllRows(_ assets: [HoldingsAssets.Asset], opens: [String: () -> Void],
                             tokens: [WalletPortfolio.Position], shown: Int, apps: [HomePlace], leads: Bool,
                             extras: [HomeHoldingExtra], mask: String?) -> some View {
        let fold = HoldingsFold.shared
        let moves = walletHoldingMoves
        homeAllNotes
        if assets.isEmpty {
            // Nothing held yet: what will fill it, empty, and the way in.
            ForEach(Self.homeFirstTokens, id: \.self) { homeEmptyLine($0, mask: mask) }
        }
        // What your apps hold leads where it is one of your biggest.
        if !apps.isEmpty, leads || fold.more { homeLinkedRows(mask: mask) }
        homeTokenRows(assets.prefix(shown), opens: opens, tokens: tokens, moves: moves, mask: mask)
        if fold.more {
            // The rest open as one, uncovered by what stands under them.
            VStack(spacing: 0) {
                homeRestRows(assets, opens: opens, tokens: tokens, moves: moves, shown: shown, extras: extras, mask: mask)
            }
            .geometryGroup()
            .transition(.homeHoldingOpens)
        }
    }

    /// The tokens past your biggest, those under $10 behind one line, then
    /// what else you have.
    @ViewBuilder
    private func homeRestRows(_ assets: [HoldingsAssets.Asset], opens: [String: () -> Void],
                              tokens: [WalletPortfolio.Position], moves: [String: Double], shown: Int,
                              extras: [HomeHoldingExtra], mask: String?) -> some View {
        let fold = HoldingsFold.shared
        // What folds is past what already stands: a row is never counted twice.
        let small = HoldingsAssets.foldIndex(assets.map(\.worth)).map { max($0, shown) }.flatMap { $0 < assets.count ? $0 : nil }
        let smallOpen = fold.openSmall.contains(HoldingsFold.allSmall)
        let drawn = Array(assets.prefix(Self.homeTokenCap))
        homeTokenRows(drawn.prefix(small ?? drawn.count).dropFirst(shown),
                      opens: opens, tokens: tokens, moves: moves, mask: mask)
        if let small, !smallOpen {
            let usd = assets[small...].reduce(0) { $0 + $1.usd }
            HomeHoldingLine(name: String(localized: "\(assets.count - small) under $10"), nameInk: DS.textSecondary,
                            figure: mask ?? WalletValue.exactMoney(usd), figureInk: DS.textSecondary, quiet: true,
                            act: { withAnimation(DS.Motion.standard) { fold.openSmallRows(HoldingsFold.allSmall) } })
                .transition(.homeHoldingGone)
        } else {
            if let small {
                VStack(spacing: 0) {
                    homeTokenRows(drawn.dropFirst(small), opens: opens, tokens: tokens, moves: moves, mask: mask)
                }
                .transition(.homeHoldingOpens)
            }
            if assets.count > Self.homeTokenCap {
                // Past what a page should draw, the searchable list.
                HomeHoldingLine(name: String(localized: "See all \(assets.count) tokens"), nameInk: DS.textSecondary,
                                quiet: true, act: { feedSheet = .walletTokens })
            }
        }
        VStack(spacing: 0) {
            ForEach(extras) { extra in
                HomeHoldingLine(name: extra.name, fact: extra.fact, factInk: extra.ink,
                                figure: extra.figure, figureInk: DS.textSecondary, quiet: true,
                                act: extra.open)
                    .groupKeepsAmber(extra.warns)
            }
        }
        .padding(.top, extras.isEmpty ? 0 : DS.Space.s2)
    }

    /// The way to the rest of a list drawn as rows, where there is one view.
    /// With cards it is a card of its own (`homeAllCards`).
    @ViewBuilder
    private func homeAllDoor(_ assets: [HoldingsAssets.Asset], shown: Int, apps: [HomePlace], leads: Bool,
                             extras: [HomeHoldingExtra], mask: String?) -> some View {
        let fold = HoldingsFold.shared
        if fold.more {
            HomeHoldingLine(name: String(localized: "Less"), nameInk: DS.textSecondary, quiet: true,
                            act: { withAnimation(DS.Motion.standard) { fold.toggleMore() } })
                .transition(.homeHoldingRows)
        } else if assets.count > shown || !extras.isEmpty || (!apps.isEmpty && !leads) {
            // Its words change where it stands; the foot under it travels.
            homeMoreLine(assets, shown: shown, apps: apps, leads: leads, open: false, mask: mask)
                .transition(.homeHoldingRows)
        }
    }

    /// "8 more" and what they come to.
    private func homeMoreLine(_ assets: [HoldingsAssets.Asset], shown: Int, apps: [HomePlace], leads: Bool,
                              open: Bool, mask: String?) -> some View {
        let rest = Array(assets.dropFirst(shown))
        // Linked money the cards do not show is in its figure, so the rows
        // still come to the balance.
        let linked = apps.isEmpty || leads ? 0 : homeAppsUSD
        let count = rest.count + (linked > 0 ? 1 : 0)
        let usd = rest.reduce(0) { $0 + $1.usd } + linked
        return HomeHoldingLine(name: count == 0 ? String(localized: "More") : String(localized: "\(count) more"),
                               nameInk: DS.textSecondary,
                               figure: count == 0 ? nil : mask ?? WalletValue.exactMoney(usd),
                               figureInk: DS.textSecondary, quiet: true, state: open,
                               act: { withAnimation(DS.Motion.standard) { HoldingsFold.shared.toggleMore() } }) {
            HomeMarkCluster(marks: rest.map(\.symbol), tokens: true)
        }
    }

    private func homeTokenRows(_ list: ArraySlice<HoldingsAssets.Asset>, opens: [String: () -> Void],
                               tokens: [WalletPortfolio.Position], moves: [String: Double], mask: String?) -> some View {
        ForEach(Array(list)) { asset in
            homeTokenRow(asset, opens: opens, position: tokens.first { $0.symbol.uppercased() == asset.id },
                         move: moves[HoldingMoves.key(asset.symbol)], mask: mask)
        }
    }

    /// What one page draws of a long list before the searchable one.
    static let homeTokenCap = 60

    /// A token: a tap opens it in place, a line for each place it sits in,
    /// and a line opens that place's own sheet; Send, Swap and Hide on a
    /// long press.
    private func homeTokenRow(_ asset: HoldingsAssets.Asset, opens: [String: () -> Void],
                              position: WalletPortfolio.Position?, move: Double?, mask: String?) -> some View {
        VStack(spacing: 0) {
            homeTokenLine(asset, position: position, move: move, mask: mask)
                .groupKeepsAmber(asset.alert != nil)
            if HoldingsFold.shared.openToken == asset.id {
                VStack(spacing: Self.rowAir * 2) {
                    ForEach(asset.entries, id: \.key) { homeTokenPlaceRow($0, opens: opens, mask: mask) }
                }
                .homeHoldingNest()
            }
        }
        .geometryGroup()
    }

    /// A token's own line, on its card or in a list. Open, it is what the keys
    /// start from (`HomePick`); held, its menu, as every row's is.
    @ViewBuilder
    private func homeTokenLine(_ asset: HoldingsAssets.Asset, position: WalletPortfolio.Position?,
                               move: Double?, mask: String?) -> some View {
        let fold = HoldingsFold.shared
        let act: () -> Void = {
            withAnimation(DS.Motion.standard) { fold.toggle(token: asset.id) }
        }
        let big = move.flatMap { abs($0) >= Self.homeMoveFloor ? $0 : nil }
        // A payment on its way down has not landed: the figure it had (`HomeLanding`).
        let worth = HomeLanding.shared.before(asset.worth, token: asset.id)
        let figure = asset.worth > 0 ? mask ?? WalletValue.exactMoney(worth) : asset.amount.map(WalletValue.held)
        let row = HomeHoldingLine(name: asset.symbol,
                                  fact: asset.alert, factInk: DS.attentionInk,
                                  figure: figure, figureInk: asset.usd > 0 ? DS.textPrimary : DS.textSecondary,
                                  spoken: asset.places, state: fold.openToken == asset.id,
                                  trails: big.map { WatchlistRules.glance($0 * 100) },
                                  act: act) {
            AssetMark(name: asset.symbol, size: DS.Mark.row)
        }
        // Told by the row as it stands, never by the tap: a menu keeps the act
        // it was first given, and the keys stayed white under an open card.
        // Money that moves while it is open is told again.
        .onChange(of: fold.openToken == asset.id ? asset : nil, initial: true) {
            guard fold.openToken == asset.id else { return }
            HomePick.shared.opens(HomePick.token(asset, position))
        }
        if let position {
            row.modifier(WalletRowMenu(has: true, onCard: true, act: { DSHaptic.selection(); act() }) {
                TokenHideMenu(position: position, onHide: { target, hide in walletSetHidden(target, hidden: hide) })
            })
        } else {
            // Held in private places alone: the verbs its rows there have.
            let pages = HomePick.pages(asset.entries)
            row.modifier(WalletRowMenu(has: !pages.isEmpty, onCard: true, act: { DSHaptic.selection(); act() }) {
                walletVerbMenu(pages, asset.symbol)
            })
        }
    }

    /// One place a token sits in: its mark, its name, the fact its row under
    /// Private or Public says, its money. What the total leaves out is grey.
    private func homeTokenPlaceRow(_ entry: HoldingsAssets.Entry, opens: [String: () -> Void], mask: String?) -> some View {
        walletPreviewRow(entry.place, line: entry.fact, lineInk: entry.warns ? DS.attentionInk : DS.textSecondary,
                         figure: entry.usd > 0 ? mask ?? WalletValue.exactMoney(entry.usd) : entry.amount.map(WalletValue.held),
                         figureTone: entry.counted ? DS.textPrimary : DS.textSecondary,
                         act: { if let open = opens[entry.key] { open() } else { feedSheet = .walletToken(entry.symbol) } }) {
            if let mark = Self.placeMark(entry.placeID) {
                DSPlaceMark(mark: mark)
            } else {
                // A venue with no mark of its own wears where it keeps it.
                AssetMark(name: AssetMark.hasAsset(entry.place) ? entry.place : entry.fact ?? entry.place, size: DS.Mark.row)
            }
        }
    }

    /// One more line of All's open list.
    struct HomeHoldingExtra: Identifiable {
        let name: String
        /// What it has to say, in `ink`.
        var fact: String? = nil
        let figure: String?
        var ink: Color = DS.textSecondary
        /// Its fact is a warning: said, not read off `ink`, since two adaptive
        /// colours never compare equal.
        var warns = false
        let open: () -> Void
        var id: String { name }
    }

    /// Everything else you have, one line each: what it comes to, its page.
    /// A warning keeps its amber. Each only where there is one.
    private func homeHoldingExtras(mask: String?) -> [HomeHoldingExtra] {
        var out: [HomeHoldingExtra] = []
        let positions = walletPositionCount
        if positions > 0 {
            let nearest = walletNearestFall
            // The warning stands by the name, or under it: in the figure's
            // place it never gave way and cut the name to "Positi…".
            out.append(.init(name: WalletSection.positions.label, fact: nearest, figure: positions.formatted(),
                             ink: walletBorrowAtRisk ? DS.attentionInk : DS.textSecondary,
                             warns: walletBorrowAtRisk) { homeOpen(.positions) })
        }
        if selectedSeat == nil, nftShelfEntry != nil {
            out.append(.init(name: WalletSection.nfts.label, figure: walletNFTCount) { homeOpen(.nfts) })
        }
        if let percent = walletSavingsGoalPercent {
            out.append(.init(name: String(localized: "Savings goal"), figure: percent) {
                DSHaptic.selection()
                chrome.homeAdding = homeAdding(at: .savings)
            })
        }
        // The tokens you hid keep a door: the list that brings each back.
        let hidden = portfolioUnhidden?.hiddenItems(walletHidden).count ?? 0
        if hidden > 0 {
            out.append(.init(name: String(localized: "Hidden"), figure: hidden.formatted()) {
                DSHaptic.selection()
                feedSheet = .walletTokens
            })
        }
        return out
    }

    // MARK: - Private and Public

    /// Public's networks and what stands in each, biggest first; a new
    /// account's at $0, A to Z.
    private func homePublicGroups(tokens: [WalletPortfolio.Position],
                                  lent: (lend: LendMove, account: String, rows: [AaveLend.Market], roundUps: String?)?) -> [PublicNetwork] {
        let groups = walletPublicNetworks(tokens: tokens, lent: lent, cap: nil)
        guard groups.isEmpty else {
            return groups.map { group in
                // What no network names is said so, never left out.
                group.place.id.isEmpty
                    ? PublicNetwork(place: HomePlace(id: "other", name: String(localized: "Other"), usd: group.usds.reduce(0, +)),
                                    rows: group.rows, usds: group.usds, cut: false)
                    : group
            }
        }
        return YourAccountOp.networks.filter { !$0.isTest }.map(\.name).sorted()
            .map { PublicNetwork(place: HomePlace(id: $0, name: $0, usd: 0), rows: [], usds: [], cut: false) }
    }

    /// A place: its name and what it comes to; a tap opens it in place, its
    /// tokens stepped in under it. One with nothing in it states $0.
    @ViewBuilder
    private func homePlaceRow<Rows: View>(_ place: HomePlace, mask: String?, empty: Bool,
                                          band: HomePlaceBand.Tint? = nil, first: Bool = true, last: Bool = true,
                                          @ViewBuilder rows: @escaping () -> Rows) -> some View {
        let fold = HoldingsFold.shared
        let open = fold.openPlace == place.id && !empty
        // A network's figure waits for the payment landing on Safe's card.
        let usd = band == nil ? place.usd.map { HomeLanding.shared.before($0, network: place.name) } : place.usd
        let line = HomeHoldingLine(name: place.name,
                            fact: place.stale().map { String(localized: "as of \(AccountPageShape.ago($0))") },
                            figure: usd.map { $0 < 0.01 ? "$0" : mask ?? WalletValue.exactMoney($0) },
                            figureInk: (usd ?? 0) < 0.01 ? DS.textSecondary : DS.textPrimary,
                            // **ONE SPACING IN EVERY VIEW (owner, 2026-12-21:
                            // Public's three "don't have same line spacing
                            // as all and private do. they should").** A short
                            // list was spread over the card's height; its
                            // air stands under it now.
                            state: empty ? nil : open,
                            act: empty ? nil : { withAnimation(DS.Motion.standard) { fold.toggle(place: place.id) } }) {
                if let mark = Self.placeMark(place.id) {
                    DSPlaceMark(mark: mark)
                } else {
                    AssetMark(name: place.name, size: DS.Mark.row)
                }
            }
        if let band {
            // Named, so the one card a page leaves for this place lands on it.
            HomePlaceCard(band: band, open: open, last: last, shades: !first, named: place.id) { line } rows: { rows() }
        } else {
            VStack(spacing: 0) {
                line
                if open {
                    VStack(spacing: Self.rowAir * 2) { rows() }.homeHoldingNest()
                }
            }
            .geometryGroup()
        }
    }

    /// One network's tokens, biggest first, those under $10 behind one line.
    @ViewBuilder
    private func homeNetworkRows(_ group: PublicNetwork,
                                 lent: (lend: LendMove, account: String, rows: [AaveLend.Market], roundUps: String?)?,
                                 mask: String?) -> some View {
        let fold = HoldingsFold.shared
        let at = HoldingsAssets.foldIndex(group.usds)
        let drawn = group.rows.prefix(Self.homeTokenCap)
        ForEach(Array(drawn.prefix(at ?? drawn.count))) { row in
            walletPublicRow(row, lent: lent, mask: mask)
        }
        if let at, fold.openSmall.contains(group.id) {
            VStack(spacing: Self.rowAir * 2) {
                ForEach(Array(drawn.dropFirst(at))) { walletPublicRow($0, lent: lent, mask: mask) }
            }
            .transition(.homeHoldingOpens)
        } else if let at {
            walletSmallFoldRow(count: group.rows.count - at, usd: group.usds[at...].reduce(0, +), mask: mask) {
                fold.openSmallRows(group.id)
            }
            .transition(.homeHoldingGone)
        }
    }

    /// A place's mark, as Send's From draws it: a private place's own, a
    /// network's bundled one, nil where none is bundled.
    static func placeMark(_ id: String) -> String? {
        switch id {
        case homePoolsPlace: "brand-privacy-pools"
        case homeRailgunPlace: "brand-railgun"
        case homeAztecPlace: "brand-aztec"
        case homeTacitPlace: "brand-tacit"
        default: WalletTokenSheet.networkMarks[id].map { "brand-" + $0 }
        }
    }

    /// One line while a new phone finds its private money again.
    @ViewBuilder
    private var homeRestoring: some View {
        if walletShowsPrivatePlaces { walletRestoringRow }
    }

    /// The card while the first read is out: as many grey rows as stood last
    /// time, so nothing under it moves when the money lands.
    var homeHoldingsPlaceholder: some View {
        HomeHoldingsCard(lines: HomeHeadShape.lines, plain: walletHoldingsLensOn) {
            ForEach(0..<HomeHeadShape.lines, id: \.self) { _ in
                HomeHoldingLine(name: "", act: nil) { Circle().fill(DSSkeleton.shape) }
                    .overlay(alignment: .leading) {
                        HomeHeadShape.bar(width: 64, height: 12)
                            .padding(.leading, DS.Mark.row + HomeHoldingLine<EmptyView>.gap)
                    }
                    .overlay(alignment: .trailing) { HomeHeadShape.bar(width: 48, height: 12) }
            }
        }
        .accessibilityHidden(true)
    }
}

/// **A ROW'S OWN LONG PRESS (owner, 2026-12-19: "i pressed eth so why would
/// it say tac").** Home's card is one list row, so a `contextMenu` on a line
/// inside it answered for the whole card. There the line is a `Menu` with the
/// tap as its primary action, which belongs to that line alone; a line that is
/// its own list row keeps the context menu.
struct WalletRowMenu<Items: View>: ViewModifier {
    let has: Bool
    var onCard = false
    let act: () -> Void
    @ViewBuilder let items: () -> Items
    @Environment(\.walletNested) private var nested

    func body(content: Content) -> some View {
        if !has {
            content
        } else if nested || onCard {
            Menu {
                items()
            } label: {
                content.allowsHitTesting(false)
            } primaryAction: {
                act()
            }
            .buttonStyle(RowPress())
        } else {
            content.contextMenu { items() }
        }
    }
}

extension View {
    /// What opened under a row: stepped in to its names' column.
    func homeHoldingNest() -> some View {
        environment(\.walletNested, true)
            // What a row opens into keeps the even row, however tall it stands.
            .environment(\.homeHoldingTall, 1)
            .padding(.leading, DS.Mark.row + HomeHoldingLine<EmptyView>.gap)
            .padding(.bottom, DS.Space.s2)
            .transition(.homeHoldingOpens)
    }

    /// **HOME READS WHAT ITS CARD LISTS.** The private places, their prices,
    /// what Aave holds and your claim links were read by the Holdings page;
    /// with no page they are read here, after the hand is still.
    func homeHoldingReads(_ screen: FeedScreen,
                          lent: (lend: LendMove, account: String, rows: [AaveLend.Market], roundUps: String?)?) -> some View {
        self
            .task(id: screen.homePrivatePlaces.isEmpty) {
                guard !screen.homePrivatePlaces.isEmpty else { return }
                await PrivateMoneyStore.shared.readPrices()
                await RailgunHoldings.shared.refresh()
                _ = await AztecAccountStore.shared.walletHolding()
                await GestureGate.idle()
                guard !Task.isCancelled, screen.isActive else { return }
                await screen.walletPrivateRefresh()
                Earned.shared.note()
            }
            // What Aave holds for you is Public's too.
            .task(id: lent?.account ?? YourAccountDemo.shownAddress) {
                guard AaveLend.on, let account = lent?.account ?? YourAccountDemo.shownAddress else { return }
                await LendMove.holdings.read(account: account)
            }
            .background { screen.walletAztecReads }
            // A door that names a token raises its sheet here.
            .onChange(of: screen.chrome.tokenPending, initial: true) { _, symbol in
                guard let symbol else { return }
                screen.chrome.tokenPending = nil
                screen.feedSheet = .walletToken(symbol)
            }
            // And one that names a token you watch, its own.
            .onChange(of: screen.chrome.watchedTokenID, initial: true) { _, id in
                guard let id else { return }
                screen.chrome.watchedTokenID = nil
                screen.feedSheet = .watchedToken(id)
            }
    }
}

/// The card: a told bubble, as tall as `lines` rows whatever view stands in
/// it, taller only for what you opened.
extension EnvironmentValues {
    /// How tall the card's rows stand, in rows.
    @Entry var homeHoldingTall = 1.0
    /// How a group's cards share the one height, on Home and Move alike.
    @Entry var homeStack = HomeStack()
    /// How much of a card's words show while one view's cards give way to
    /// another's (`HomeCardsPick`); 1 at rest and everywhere else.
    @Entry var homeCardWords = 1.0
}

extension AnyTransition {
    /// Out at once, then in.
    static let homeHoldingRows = AnyTransition.asymmetric(
        insertion: .opacity.animation(DS.Motion.swap.delay(0.07)),
        removal: .opacity.animation(DS.Motion.swap.speed(2.5)))
    /// One view's cards for another's, on the same spot. Quick: any longer
    /// and two lists are read through each other.
    static let homeCardsTurn = AnyTransition.asymmetric(
        insertion: .opacity.animation(DS.Motion.swap.speed(2)),
        removal: .opacity.animation(DS.Motion.gone.delay(0.1)))
    /// One view's cards for another's on a pick: the colours cross where the
    /// cards stand, and no two cards' words are read at once (`HomeCardsPick`).
    static let homeCardsPick = AnyTransition.asymmetric(
        insertion: .modifier(active: HomeCardsPick(phase: 0), identity: HomeCardsPick(phase: 1))
            .animation(DS.Motion.wordsSwap),
        removal: .modifier(active: HomeCardsPick(phase: 2), identity: HomeCardsPick(phase: 1))
            .animation(DS.Motion.wordsSwap))
    /// Gone in one frame: a line replaced where it stood. (`.identity` kept
    /// it, whole, under what replaced it until the animation ended.)
    static let homeHoldingGone = AnyTransition.opacity.animation(DS.Motion.gone)
    /// What opens under a row is there from the first frame, uncovered as the
    /// rows below travel off it and covered as they come back. Faded in, it
    /// blinked, and showed through the rows still crossing it.
    static let homeHoldingOpens = AnyTransition.modifier(
        active: HomeHoldingUncover(shown: 0), identity: HomeHoldingUncover(shown: 1))
}

/// **A PICK CHANGES THE WORDS BETWEEN THE COLOURS.** One view's cards faded
/// in over the last one's, and for a few frames both sets of names and
/// figures were read through each other. The cards leaving lose their words
/// in the first half, while the next cards' colours come over them; the next
/// cards' words come in the second half, on colours already theirs. Nothing
/// slides and nothing turns: each card changes where it stands.
struct HomeCardsPick: ViewModifier, Animatable {
    /// 0 before the cards come, 1 as they stand, 2 once they have gone.
    var phase: Double
    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    func body(content: Content) -> some View {
        // Coming, the colour is whole by the middle; going, it holds under
        // the next one's until it is taken away.
        let colour = min(1, max(0, phase * 2))
        let words = phase <= 1 ? max(0, phase * 2 - 1) : max(0, 1 - (phase - 1) * 2)
        content
            .environment(\.homeCardWords, words)
            .opacity(colour)
    }
}

/// A card's words (its mark, name and figure) apart from its colour, so a
/// pick can change one before the other (`HomeCardsPick`). Its own view: the
/// change redraws no card.
struct HomeCardWords: ViewModifier {
    @Environment(\.homeCardWords) private var shown
    func body(content: Content) -> some View { content.opacity(shown) }
}

/// **A PAYMENT LANDS ON ITS CARD.** The card it is paid to gives under it and
/// comes back, and the card lying over its foot follows a little, as a card
/// in a wallet does when something is dropped on it. It reads the landing
/// itself, so a payment redraws no card (`HomeLanding`).
struct HomeCardGives: ViewModifier {
    /// What a payment knows this card by; nil for one no payment lands on.
    var name: String?
    /// The card over this one: when that one gives, this one follows.
    var after: String? = nil

    /// How far the card gives.
    static let dip: CGFloat = 7
    /// How far the next one follows.
    static let follows: CGFloat = 3

    func body(content: Content) -> some View {
        let gives = HomeLanding.shared.gives
        content.offset(y: gives == nil ? 0 : gives == name ? Self.dip : gives == after ? Self.follows : 0)
    }
}

/// Clips to `shown` of the height, from the top, in the same animation the
/// rows below move in, so its edge is theirs.
struct HomeHoldingUncover: ViewModifier, Animatable {
    var shown: Double
    var animatableData: Double {
        get { shown }
        set { shown = newValue }
    }

    func body(content: Content) -> some View {
        content.clipShape(Top(shown: shown))
    }

    private struct Top: Shape {
        let shown: Double
        func path(in rect: CGRect) -> Path {
            // Whole once open, with room for what a row draws past its edge.
            shown >= 1 ? Path(rect.insetBy(dx: -40, dy: -40))
                : Path(CGRect(x: rect.minX - 40, y: rect.minY, width: rect.width + 80, height: rect.height * max(0, shown)))
        }
    }
}

/// One private place's card, on Home and in Send's and Swap's lists: its line,
/// and what it holds on the same colour under its name.
struct HomePlaceCard<Line: View, Rows: View>: View {
    let band: HomePlaceBand.Tint
    let open: Bool
    let last: Bool
    /// The first card on a page has none behind it: its shade fell on the
    /// page and was cut square at the list's edge, seen on a light page.
    var shades = true
    /// It stands for several things: its rows are a list in their marks' own
    /// column, on the app's grey, never stepped in on a brand's colour.
    var group = false
    /// The token it is, so its card on another page is known for the same one.
    var named: String? = nil
    @ViewBuilder let line: () -> Line
    @ViewBuilder let rows: () -> Rows

    @Environment(\.homeStack) private var stack
    private var shape: UnevenRoundedRectangle { HomePlaceBand.shape(last: last) }

    var body: some View {
        // The next card's rounded top lies over this one's foot.
        VStack(spacing: 0) {
            line().padding(.horizontal, DS.Space.s4)
                .environment(\.homeHoldingTall, last ? 1 : stack.tall)
            if open, group {
                VStack(spacing: 0) { rows() }
                    .environment(\.homeHoldingTall, 1)
                    .padding(.horizontal, DS.Space.s4)
                    .transition(.homeHoldingOpens)
            } else if open {
                VStack(spacing: FeedScreen.rowAir * 2) { rows() }.homeHoldingNest()
                    .padding(.horizontal, DS.Space.s4).padding(.top, DS.Space.s1)
            }
            // Under the next card's top, or on past its row to its foot.
            if last { HomeStackRun(rows: stack.run) } else { Color.clear.frame(height: HomePlaceBand.corner) }
        }
        // The words over the card, never the card (`HomeCardsPick`).
        .modifier(HomeCardWords())
        .cardScheme(band.scheme)
        .background { Rectangle().fill(band.fill) }
        .clipShape(shape)
        .background { TravelMark(kind: .card, name: named) }
        .cardEdge(shape, brand: true)
        .cardShade(on: shades)
        .environment(\.cardInk, band.ink)
        .environment(\.cardKeepsStatus, band.scheme == nil)
        // What opens in it travels with it: when one opens as another
        // shuts, its rows waited at the end while its name came to them.
        .geometryGroup()
        .padding(.bottom, last ? 0 : -HomePlaceBand.corner)
    }
}

struct HomeHoldingsCard<Rows: View, Backs: View>: View {
    let lines: Int
    var view: HoldingsLens
    /// The rows alone: cards of their own, or lines waiting to be cards.
    var plain: Bool
    /// The rows stand. False once Receive has turned them over, when the
    /// cards you are paid at stand alone.
    var fronts: Bool
    /// The view the cards you are paid at are drawn in; nil while there are none.
    var backView: HoldingsLens?
    let rows: () -> Rows
    let backs: () -> Backs
    @ScaledMetric(relativeTo: .title3) private var pitch: CGFloat = HomeHoldingPitch.line
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(lines: Int, view: HoldingsLens = .all, plain: Bool = false, fronts: Bool = true,
         backView: HoldingsLens? = nil, @ViewBuilder rows: @escaping () -> Rows,
         @ViewBuilder backs: @escaping () -> Backs) {
        self.lines = lines
        self.view = view
        self.plain = plain
        self.fronts = fronts
        self.backView = backView
        self.rows = rows
        self.backs = backs
    }

    var body: some View {
        // Both sides in one place: Receive turns each card of one into the
        // card of the other that stands there (`HomeCardTurn`).
        ZStack(alignment: .top) {
            let seated = HomeReceive.shared.seated && backView != nil
            if fronts {
                Group {
                    if plain {
                        stood(view, swap: pick) { rows() }
                    } else {
                        // A list on one card turns over as the one card it is.
                        card.modifier(HomeCardTurn(place: 0))
                    }
                }
                .modifier(HomeTurnSeat(seated: !seated))
            }
            if let backView {
                stood(backView, swap: .homeCardsTurn) { backs() }
                    .modifier(HomeTurnSeat(seated: seated))
            }
        }
    }

    /// A pick's change, the words between the colours; under Reduce Motion
    /// the quick fade it has always been.
    private var pick: AnyTransition { reduceMotion ? .homeCardsTurn : .homeCardsPick }

    private var card: some View {
        stood(view, swap: .homeHoldingRows) { rows() }
            .padding(.horizontal, DS.Space.s4)
            // A row's own air is part of it: the marks end as far from the
            // card's edge as they start from its side.
            .padding(.vertical, HomeSlipPaper.pad - (HomeHoldingPitch.line - DS.Mark.row) / 2)
            .background(HomeSlipPaper.fill, in: WalletCardFace.shape)
            // Rows on their way out stay inside the card as it shortens.
            .clipShape(WalletCardFace.shape)
            // The card's edge; its rows' words stand under the balance's.
            .padding(.horizontal, -DS.Space.s4)
    }

    private func stood<Content: View>(_ view: HoldingsLens, swap: AnyTransition,
                                      @ViewBuilder _ content: () -> Content) -> some View {
        ZStack(alignment: .top) {
            // The next view's cards come in over the last one's, which hold
            // until they are covered: the page never shows between them.
            VStack(spacing: 0) { content() }
                .id(view)
                .transition(swap)
        }
            // From the top: a place opening grows the card under its rows,
            // and nothing above it moves.
            .frame(maxWidth: .infinity, minHeight: pitch * CGFloat(lines), maxHeight: .infinity, alignment: .top)
    }
}

extension HomeHoldingsCard where Backs == EmptyView {
    /// A card with one side: nothing turns it over.
    init(lines: Int, view: HoldingsLens = .all, plain: Bool = false, @ViewBuilder rows: @escaping () -> Rows) {
        self.init(lines: lines, view: view, plain: plain, fronts: true, backView: nil, rows: rows, backs: { EmptyView() })
    }
}

/// **EVERY VIEW'S CARDS FILL ONE HEIGHT,** so the keys stand right under the
/// last of them and at one point, and a private place stands where it stood
/// when Receive, Send or Swap takes the page. The cards above the last share
/// the height, as All's do with "8 more", and what they may not take
/// (`HomeHoldingPitch.tallest`) the last one runs on into. Private and Public
/// kept one even row and stood over an empty 46pt.
struct HomeStack: Equatable {
    /// The height of a card above the last, in rows; the last is always one.
    var tall = 1.0
    /// How far the last runs on past its usual foot, in rows.
    var run = 0.0
    /// A card alone and open is as tall as the height, or its own lines, in rows.
    var least = 0.0

    /// Between the last card's foot and the keys' own air.
    static let air: CGFloat = 2

    init(run: Double = 0) { self.run = run }

    /// Cards behind one another. `lines` is how many rows All comes to shut.
    init(cards: Int, lines: Int) {
        let above = cards - 1
        tall = HoldingsAssets.placePitch(above, lines: lines, line: 1, tallest: HomeHoldingPitch.tallest)
        run = max(0, Double(lines) - tall * Double(max(0, above)))
    }

    /// One card whose own lines are the page (Safe's address on Receive).
    /// Its name stands where it does over the `rows` it has on Public.
    init(aloneIn lines: Int, rows: Int) {
        self.init(rows: rows, lines: lines)
        run = 0
        least = Double(lines + 1)
    }

    /// One card's own rows (Safe's networks under its name).
    init(rows: Int, lines: Int) {
        tall = HoldingsAssets.placePitch(rows, lines: lines + 1, line: 1, tallest: HomeHoldingPitch.tallest)
        run = max(0, Double(lines + 1) - tall * Double(rows))
    }
}

/// The last card's foot, and the room fewer cards leave it.
struct HomeStackRun: View {
    let rows: Double
    @ScaledMetric(relativeTo: .title3) private var pitch: CGFloat = HomeHoldingPitch.line
    var body: some View { Color.clear.frame(height: HomePlaceBand.run + pitch * rows).accessibilityHidden(true) }
}

/// How a row's figure is drawn: as every row's is; heavy, on the month's leaf;
/// or a digit to a flap, on the board of what you watch (`HomeFlaps`).
enum HomeFigureAs { case plain, heavy, flaps }

enum HomeHoldingPitch {
    /// One even row, whatever it is worth.
    static let line: CGFloat = 44
    /// How much taller a place's row may stand, in a view with fewer rows
    /// than the card is tall.
    /// Three fill five rows' height.
    static let tallest = 5.0 / 3
}

/// **ONE ROW, ONE SIZE (owner, 2026-12-16, over the size-is-worth rows:
/// "it kind of makes things busy").** A mark, a name, at most one short fact,
/// a figure. Every row opens, so none says so at rest (owner, 2026-12-16:
/// "take all chevrons off"); an open one wears a chevron up after its name,
/// the way to shut it, and every amount ends on one edge.
struct HomeHoldingLine<Mark: View>: View {
    let name: String
    var nameInk: Color = DS.textPrimary
    var fact: String? = nil
    var factInk: Color = DS.textSecondary
    var figure: String? = nil
    var figureInk: Color = DS.textPrimary
    /// A grey line of the card's own (more, less), a step under its rows.
    var quiet = false
    /// Its height, in rows.
    var tall = 1.0
    /// What is said aloud and not drawn (the places a token sits in).
    var spoken: String? = nil
    /// Open or shut, for a row that opens in place.
    var state: Bool? = nil
    /// The figure as a sentence, for VoiceOver ("You spent $143 today"). A row
    /// with one has its figure circled as it changes (`HomeFigureCircle`).
    var figureSaid: String? = nil
    /// How the figure is drawn (`HomeFigureAs`).
    var figureAs = HomeFigureAs.plain
    /// A grey figure before the money, at the trailing edge (a token's day
    /// move): after the name it started wherever the name ended, so a run
    /// of them could not be read down.
    var trails: String? = nil
    let act: (() -> Void)?
    let mark: Mark

    static var gap: CGFloat { DS.Space.s4 }

    init(name: String, nameInk: Color = DS.textPrimary, fact: String? = nil, factInk: Color = DS.textSecondary,
         figure: String? = nil, figureInk: Color = DS.textPrimary, figureAs: HomeFigureAs = .plain, quiet: Bool = false,
         pitch tall: Double = 1, spoken: String? = nil, state: Bool? = nil, figureSaid: String? = nil,
         trails: String? = nil,
         act: (() -> Void)?,
         @ViewBuilder mark: () -> Mark) {
        self.name = name; self.nameInk = nameInk; self.fact = fact; self.factInk = factInk
        self.figure = figure; self.figureInk = figureInk; self.figureAs = figureAs; self.quiet = quiet
        self.tall = tall; self.spoken = spoken; self.state = state; self.figureSaid = figureSaid; self.trails = trails; self.act = act; self.mark = mark()
    }

    @ScaledMetric(relativeTo: .title3) private var pitch: CGFloat = HomeHoldingPitch.line
    @ScaledMetric(relativeTo: .title3) private var middle: CGFloat = 6
    @Environment(\.homeHoldingTall) private var roomy
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let act {
            Button {
                if quiet || state != nil { DSHaptic.selection() }
                act()
            } label: { line }
                .buttonStyle(RowPress())
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(words)
                .accessibilityValue(state.map { $0 ? Text("Open") : Text("Closed") } ?? Text(verbatim: ""))
        } else {
            line.accessibilityElement(children: .ignore).accessibilityLabel(words)
        }
    }

    private var words: Text {
        Text(verbatim: [name, fact, trails, spoken, figureSaid ?? figure].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". "))
    }

    private var line: some View {
        HStack(spacing: Self.gap) {
            // A grey line keeps the names' column and draws no mark.
            mark.frame(width: DS.Mark.row, height: DS.Mark.row)
            if typeSize.isAccessibilitySize {
                // One line where it fits whole, else the money under the name.
                ViewThatFits(in: .horizontal) {
                if fact == nil, trails == nil {
                    HStack(spacing: DS.Space.s2) {
                        title.lineLimit(1).fixedSize()
                        chevron
                        Spacer(minLength: DS.Space.s2)
                        money.lineLimit(1).fixedSize()
                    }
                }
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    HStack(spacing: DS.Space.s2) { title.fixedSize(horizontal: false, vertical: true); chevron }
                    if fact != nil { said }
                    if let trails { Text(verbatim: trails).dsText(.label15).cardInked(DS.textSecondary) }
                    money
                }
                .padding(.vertical, DS.Space.s1)
                .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                // The fact beside the name while it fits whole, else under it:
                // a warning never loses its number.
                ViewThatFits(in: .horizontal) {
                    headline { said.lineLimit(1).fixedSize() }
                    VStack(alignment: .leading, spacing: 0) {
                        headline { EmptyView() }
                        said.lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            }
        }
        .frame(minHeight: pitch * max(tall, roomy))
        .contentShape(Rectangle())
    }

    /// The name (and an open row's chevron), what stands beside it, and the money.
    private func headline<Beside: View>(@ViewBuilder _ beside: () -> Beside) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
            // The name's own baseline, its chevron at the letters' middle.
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s1) {
                title.lineLimit(1)
                chevron.alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + middle }
            }
            .layoutPriority(1)
            beside()
            Spacer(minLength: 0)
            if let trails {
                Text(verbatim: trails).dsText(.label15).monospacedDigit().cardInked(DS.textSecondary)
                    .lineLimit(1).fixedSize().layoutPriority(2)
            }
            money.lineLimit(1).fixedSize().layoutPriority(2)
        }
    }

    private var title: some View {
        // A grey line is a step quieter than what it stands under.
        Text(verbatim: name).dsText(quiet ? .body20 : .heading20).fontWeight(.medium).cardInked(nameInk)
    }

    @ViewBuilder private var said: some View {
        if let fact { Text(verbatim: fact).dsText(.label15).cardInked(factInk) }
    }

    @ViewBuilder private var money: some View {
        if let figureSaid { sum.homeFigureCircle(figureSaid, air: 0) } else { sum }
    }

    @ViewBuilder private var sum: some View {
        if let figure, figureAs == .flaps, HomeFlaps.posts(figure), !typeSize.isAccessibilitySize {
            HomeFlaps(words: figure, ink: figureInk)
        } else if let figure, figureAs == .heavy, figure.first?.isCurrencySymbol == true {
            // The month's own lines: money in the balance's weight.
            DSMoneyText(words: figure, style: .price20, weight: .heavy).cardInked(figureInk)
                .monospacedDigit()
                .contentTransition(reduceMotion ? .opacity : .numericText())
                .animation(DS.Motion.standard, value: figure)
        } else if let figure {
            Text(verbatim: figure).dsText(quiet ? .body20 : .price20)
                .fontWeight(quiet ? .regular : .medium)
                .monospacedDigit().cardInked(figureInk)
                // Under Reduce Motion the digits change with a fade.
                .contentTransition(reduceMotion ? .opacity : .numericText())
                // It rolls whoever changed it (2026-12-22): a figure never jumps.
                .animation(DS.Motion.standard, value: figure)
        }
    }

    @ViewBuilder private var chevron: some View {
        if state == true {
            Image(systemName: "chevron.up").dsGlyph(.tick, weight: .bold)
                .cardInked(DS.textSecondary).accessibilityHidden(true)
                .transition(.opacity)
        }
    }
}

extension HomeHoldingLine where Mark == Color {
    init(name: String, nameInk: Color = DS.textPrimary, fact: String? = nil, factInk: Color = DS.textSecondary,
         figure: String? = nil, figureInk: Color = DS.textPrimary, quiet: Bool = false,
         act: (() -> Void)?) {
        self.init(name: name, nameInk: nameInk, fact: fact, factInk: factInk, figure: figure, figureInk: figureInk,
                  quiet: quiet, act: act) { Color.clear }
    }
}

/// What your apps hold, in one line: up to four of their marks where every
/// row wears its own, their sum, and the page that lists them.
struct HomeLinkedLine: View {
    /// Each app's mark, most money first.
    let apps: [String]
    /// The one app's own name, where one app holds it all.
    var name: String? = nil
    let figure: String
    /// Whether its accounts stand under it; nil where it does not open.
    var open: Bool? = nil
    let act: () -> Void

    var body: some View {
        HomeHoldingLine(name: name ?? WalletSection.apps.label, figure: figure, state: open, act: act) {
            HomeMarkCluster(marks: apps)
        }
    }
}

/// Two by two in one mark's square; one app wears its whole mark.
struct HomeMarkCluster: View {
    let marks: [String]
    /// Tokens' marks, not apps'.
    var tokens = false
    static let gap: CGFloat = DS.Space.s1 / 2
    private var small: CGFloat { (DS.Mark.row - Self.gap) / 2 }

    var body: some View {
        var seen: Set<String> = []
        let shown = Array(marks.filter { seen.insert($0).inserted }.prefix(4))
        if shown.count < 2 {
            ForEach(shown, id: \.self) { mark($0, DS.Mark.row) }
        } else {
            VStack(alignment: .leading, spacing: Self.gap) {
                ForEach([0, 2], id: \.self) { row in
                    HStack(spacing: Self.gap) {
                        ForEach(shown.dropFirst(row).prefix(2), id: \.self) { mark($0, small) }
                    }
                }
            }
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder private func mark(_ name: String, _ size: CGFloat) -> some View {
        if tokens { AssetMark(name: name, size: size) } else { BridgeIcon(name: name, size: size) }
    }
}
