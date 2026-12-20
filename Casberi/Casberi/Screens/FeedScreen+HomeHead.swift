import SwiftUI

/// **THE PHONE'S HOME IS ONE SCROLL (prd §1843).** What you have, then what
/// is new: the Wallet stands at the head of the feed's page, on the page's
/// own black and its left edge (prd §1851: the balance large, the day with
/// Public · Private on one row, Holdings as a row), then its doors as one row
/// of words (Account, Risks, Apps, the address), and a row of circles that
/// jump to each section under them. Home's five
/// cards and the separate Activity place are the rail's (iPad, Mac).
///
/// The head is the feed page's (`source == "All"`): that page holds every
/// category's rows, the seen rule (§1831) and the jumps, and the Wallet's
/// reads run on it too (`walletReadsHere`).
extension FeedScreen {
    /// The phone's Home: the feed's page, wearing the Wallet at its head.
    var homeHeadShown: Bool { quietActivity && !inSheet && PhoneHome.isOn }

    /// Where the Wallet's own reads run: its room, and the phone's Home.
    var walletReadsHere: Bool { source == "Wallet" || homeHeadShown }

    /// The word a page goes back to, where it said "Activity": Home on the
    /// phone, whose Activity is Home (prd §1843).
    var feedBackLabel: String {
        roomSizeClass == .compact && PhoneHome.isOn ? PlaceTab.wallet.label : PlaceTab.feed.label
    }

    /// One of the Wallet's pages, from Home's head: it keeps whose money
    /// Home showed, and goes back to Home.
    func homeOpen(_ section: WalletSection) {
        DSHaptic.selection()
        ActivitySeen.shared.leavingForPage()
        // Linked is the one A–Z list of accounts (owner, 2026-12-19): yours
        // marked, the rest a tap from linking.
        if section == .apps { route.present(.apps); return }
        chrome.openWalletPage(section, fromActivity: nil, keepingScope: true)
    }

    /// The only wallet you follow, from Home: its page, which goes back to Home.
    func homeOpenFollowed(_ address: String) {
        DSHaptic.selection()
        ActivitySeen.shared.leavingForPage()
        chrome.walletScope = address
        chrome.openWalletPage(.followedWallet, fromActivity: nil, keepingScope: true)
    }

    /// The head's rows, first on the page.
    @ViewBuilder
    func homeHeadSection(_ visible: [Thing], panel: Bool) -> some View {
        Section {
            // **THE PLACES STAND WHERE A PAGE'S TITLE DOES (2026-12-07, user:
            // "i think home looks cleaner now").** Account, Risks and Apps
            // lead the page at the title's rung, over the balance; they stood
            // between the money and the feed, a fourth strip. The address and
            // its copy left Home: Receive has them.
            // **NOTHING STANDS OVER THE BALANCE (owner, 2026-12-17, canvas
            // "Casberi Home alternatives", A5: "ok on a5").** With money to
            // show, Apps and Settings are two marks beside Public in the money
            // card and Risks is a widget; the row of doors is the start's alone.
            let merged = homeMoneyMerged
            if !merged, !homeBare {
                homeAccountLine()
                    // The cards' edge, so their words stand in the rows' column.
                    .listRowInsets(.init(top: 0, leading: HomeSlipPaper.margin,
                                         bottom: DS.Space.s2, trailing: HomeSlipPaper.margin))
                    .feedRowBackground()
                    .listRowSeparator(.hidden)
            }
            Group {
                if merged {
                    homeMoneyWidget()
                        .listRowInsets(.init(top: DS.Space.s2, leading: HomeSlipPaper.margin,
                                             bottom: HomeSlipPaper.gap, trailing: HomeSlipPaper.margin))
                } else {
                    homeMoneyCard
                        // In the rows' column (§763), the page's own black behind it.
                        .listRowInsets(.init(top: homeBare ? DS.Space.s2 : 0, leading: DSRoomChassis.rowInset - DS.Space.s3,
                                             bottom: homeBare ? DS.Space.s2 : HomeSlipPaper.gap,
                                             trailing: DSRoomChassis.rowInset - DS.Space.s3))
                }
            }
                .feedRowBackground()
                .listRowSeparator(.hidden)
                // What the Wallet's own Home asked for as it stood (§1526,
                // §1561): the launch's scope, the recovery check, the ASP.
                .task {
                    // Your account is made on the first run's Home (prd
                    // §1741, §1839); here since the first run draws no
                    // Wallet section to make it (prd §1847).
                    YourAccountFirstOpen.makeIfFresh()
                    WalletWhoseSwitch.applyLaunchChoice(chrome)
                    RecoveryCheckState.shared.refresh()
                    // Money that arrived is taken before the balance draws,
                    // so the figure starts where it stood (`HomeArrivalBalance`).
                    MoneyArrivalSource.queueIfNeeded(modelContext)
                    #if DEBUG
                    // `-homeJumpWidgets YES`: land on the places, as a finished move does.
                    if UserDefaults.standard.bool(forKey: "homeJumpWidgets") {
                        Task { try? await Task.sleep(for: .seconds(4)); chrome.feedJump = Self.homeWalletName }
                    }
                    #endif
                    await PrivateMoneyStore.shared.refresh()
                }
                // Apps' field offers "Follow this account" for a typed
                // address and lands on the Wallet, which is Home on the phone
                // (prd §1843). The Wallet room's head raised the tray, and
                // Home never mounts it, so the tap landed on Home with no
                // tray (journey "wallet", 2026-12-06): Home raises it too.
                .onChange(of: chrome.walletFollowPending, initial: true) { _, pending in
                    guard pending else { return }
                    chrome.walletFollowPending = false
                    feedSheet = .walletFollow
                }
            // Three groups (user: "balance and card; account and watchlist;
            // feed and chips"): the two lines stand close as one row, and
            // the wide gap is above the chips, which belong to the feed.
            // **THE FIRST RUN SAYS IT ONCE (prd §1847).** Until your account
            // is set up the card is the Wallet's whole start: no watchlist
            // line and no chips under it.
            // **ACTIVITY IS THE HEAD'S THIRD GROUP (2026-12-06, user: "it
            // still needs its own section so it's clear its different than
            // private").** Its doors left the feed's panel: the panel is
            // what is new, the head is your money.
            if !homeBare, merged { homeUnderWay() }
        }
        .environment(\.rowPressGlows, true)
    }

    /// **THE PLACES STAND UNDER WHAT NEEDS YOU (owner, 2026-12-17, canvas
    /// "Home wallet, three redesigns", 2b and "Three days").** The money card,
    /// then any ask, then the places: an ask is the one thing on Home that
    /// waits on you, so nothing stands between it and your money.
    @ViewBuilder
    func homeWidgetsSection(_ visible: [Thing]) -> some View {
        if !homeBare {
            Section {
                // **THE FIVE PLACES LEFT THE SLIP (owner, 2026-12-14, canvas
                // "Home as a collage", 1: "lets ship 1 … but make the values
                // gray").** The slip holds what adds up; the places that do
                // not stand under it, a name and its figure.
                // **HOME ENDS AT THE PLACES (money only, 2026-12-19):** the
                // feed is these bubbles, no rows under them.
                homeAskPrivateRow
                homeActivityRows(visible)
            }
            .environment(\.rowPressGlows, true)
        }
    }

    /// **THE ASK TO MAKE IT PRIVATE STANDS UNDER THE CARD (owner, 2026-12-20:
    /// "below the card and above December"; "have it swipe").** Public money
    /// that arrived on Ethereum, asked once whether to make it private: a door
    /// into Send (2026-12-17). It stays until tapped or swiped away, and a
    /// swipe says no for that arrival only.
    @ViewBuilder
    var homeAskPrivateRow: some View {
        if let ask = HomeMoneyAsk.shared.ask {
            let words = String(localized: "\(ask.symbol) arrived, in public")
            let act = {
                guard let draft = MoveSentence.privateDraft(symbol: ask.symbol, parts: nil,
                                                           account: YourAccountDemo.shownAddress) else { return }
                withAnimation(DS.Motion.standard) { HomeMoneyAsk.shared.ask = nil }
                chrome.moveDraft = draft
                chrome.moveTray = true
            }
            HStack(spacing: DS.Space.s2) {
                AssetMark(name: ask.symbol, size: 20)
                Text(verbatim: words)
                    .dsText(.body20).foregroundStyle(DS.textSecondary)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: DS.Space.s2)
                // Its word whole: the line beside it wraps instead.
                DSReplyBubble(word: String(localized: "Make private"), action: act).fixedSize()
            }
            .padding(.horizontal, HomeWidgetShape.side)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: words))
            .accessibilityAction(named: Text("Make private"), act)
            .accessibilityAction(named: Text("Dismiss")) { HomeMoneyAsk.shared.ask = nil }
            .listRowInsets(.init(top: DS.Space.s4, leading: HomeSlipPaper.margin,
                                 bottom: 0, trailing: HomeSlipPaper.margin))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button {
                    withAnimation(DS.Motion.standard) { HomeMoneyAsk.shared.ask = nil }
                } label: {
                    Text("Dismiss")
                }
                .tint(DSBubble.step)
            }
            .transition(.opacity.combined(with: .offset(y: 8)))
        }
    }

    func homeSendText(_ sending: OwnSendPending.Note) -> some View {
        Group {
            if sending.feeOnly {
                Text("After a fee of \(Text(verbatim: WalletValue.payment(sending.usd))) · checking")
            } else {
                Text("After your send of \(Text(verbatim: WalletValue.payment(sending.usd))) · checking")
            }
        }
        .dsText(.subhead15).foregroundStyle(DS.textSecondary)
        .lineLimit(2)
    }

    // MARK: - The card

    /// Your money on one card: the balance (Holdings' door, §1838), the day
    /// and whose it is, Public · Private, and the band.
    ///
    /// **THE HEAD IS CENTRED (user, 2026-11-17: "i like the idea of the
    /// centered head!", prd §1845):** the balance, the day, Public · Private,
    /// the watchlist and Account stand on the screen's middle; the band
    /// spans the card, and the jump chips and the feed under them keep the
    /// rows' left edge.
    ///
    /// **THE HEAD STANDS ON THE PAGE (prd §1850).** With a balance to show it
    /// draws no card: the balance, the day, the map and the watchlist stand
    /// on the page's own black, centred, and the feed under them keeps the
    /// rows' left edge. Only the start (no balance yet) keeps its well.
    @ViewBuilder
    var homeMoneyCard: some View {
        if !homeBare || homePlated || homeReadingHead || homeEmptyZero {
            // **THE BALANCE IS THE PAGE'S FIRST LINE (prd §1857, over §1855's
            // plate and §1856's foot; user, of the mock: "this is probably
            // the smartest option").** No plate: the balance, the day with
            // Public and Private, then the doors, on the page's black in the
            // rows' column, so the feed starts high. Holdings is a section
            // under Activity (`homeHoldingsSection`).
            // Under the places' line with no air of its own (2026-12-07, user:
            // "accounts etc way too high above the balance"): the figure's
            // own line height is the gap.
            homeMoneyStack
                .padding(.horizontal, DS.Space.s3)
                .padding(.top, homeBare ? 0 : DS.Space.s1)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            homeMoneyStack
                .padding(DS.Space.s3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .dsWell(cornerRadius: DS.Radius.widget, quiet: true)
        }
    }

    /// There is a balance to show: the head is the balance's lines, and the
    /// doors and Holdings stand under it.
    var homePlated: Bool { (portfolioShown?.totalUSD ?? 0) > 0 || homeZero }

    /// **THE HEAD HOLDS ITS SHAPE WHILE IT READS (2026-12-08, user:
    /// "transactions and below jitter").** A launch drew a 200pt figure
    /// where the balance and its lines would stand, and every row under it
    /// jumped when the read landed. The read's placeholder is the head
    /// itself: the balance's line and as many side lines as stood last time
    /// (`HomeHeadShape`), as grey bars.
    var homeReadingHead: Bool {
        !homePlated && holdingsReads > 0 && !walletAccountSlots.allSatisfy(\.id.isEmpty)
            && !(walletOnlyYourEmptyAccount || homeNewHere)
    }

    /// The Wallet holds your account alone, made on this install.
    var homeNewHere: Bool {
        guard let yours = YourAccountDemo.shownAddress, YourAccountFirstOpen.madeHere(yours), !walletOnFollowing else { return false }
        return WalletStore.shared.addresses.allSatisfy { WalletWatch.sameAddress($0.address, yours) }
    }

    /// **A NEW ACCOUNT IS HOME AT $0 (prd §2027, user: "i want the top half
    /// to look like what it does for a user today").** Your account alone,
    /// set up and holding nothing in public: the balance, Public over its
    /// networks and Private over its places, every figure "$0", where
    /// "Your account is ready · Add money" stood on a card. One made here
    /// says so while its first read is out; any other waits for the read.
    var homeZero: Bool {
        guard homeHeadShown, !homeBare, (portfolioShown?.totalUSD ?? 0) <= 0 else { return false }
        return walletOnlyYourEmptyAccount || homeNewHere
    }

    /// The send Home is checking. Not while its own slip still stands over
    /// Home: Home takes the result when that one has torn off.
    var homeSendNote: OwnSendPending.Note? {
        guard walletOnAll, selectedWallet == nil, PrivateSendSteps.shared.away?.ok != true else { return nil }
        return OwnSendPendingStore.shared.note
    }

    /// The send's line at the slip's foot, while the read has not shown it.
    var homeSendLine: OwnSendPending.Note? {
        guard !BalancePrivacy.shared.withheld, let shown = portfolioShown, shown.totalUSD > 0,
              let note = homeSendNote,
              OwnSendPending.shown(read: homeBalanceUSD(shown), note: note, now: .now) != nil else { return nil }
        return note
    }

    /// Your money is one card: the balance, Private and Public, what you
    /// hold, and the two marks (A5, 2026-12-17). The start and a scope with
    /// nothing to read keep the figure on the page.
    var homeMoneyMerged: Bool { !homeBare && (homePlated || homeReadingHead) }

    @ViewBuilder
    var homeMoneyStack: some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            if let shown = portfolioShown, shown.totalUSD > 0 {
                // Your own send, taken off until the read shows it
                // (`OwnSendPending`): on your whole Wallet only.
                let sending = homeSendNote
                let checking = sending.flatMap { OwnSendPending.shown(read: homeBalanceUSD(shown), note: $0, now: .now) }
                // Whole dollars (prd §1930): "$3,151", never "$3K", so the
                // card under it adds up to it. Not a door (2026-12-16): what
                // it opened is that card; a tap hides it (2026-12-18). Money that arrived drops into it
                // (`HomeArrivalBalance`).
                let balance = checking ?? homeBalanceUSD(shown)
                let side = homeSideUSD
                let lens: HoldingsLens = side == nil ? .all : HoldingsFold.shared.lens
                HomeArrivalBalance(balanceUSD: balance, side: side, lens: lens, mask: mask, sendAt: sending?.at,
                                   line: HomeBalanceLine.points(walletBalanceSamples(lens), now: side ?? balance),
                                   stamp: homeStatus.map { homeStamp($0.asOf, readingNow: $0.reading) },
                                   change: homeChangeWords(shown, side: side, lens: lens, whole: balance, masked: mask != nil))
                .frame(maxWidth: .infinity, alignment: .leading)
                homeUncountedLine
                // **PROVEN, ON HOME (spec item 11).** Move and Holdings said
                // where Ethereum could not prove a balance; Home drew the
                // total as if all of it were. Amber where it disagreed, grey
                // where the check could not run; Holdings names the rows.
                // Each opens the card under it, where those rows are.
                let check = HoldingsCheckStore.shared
                if shown.positions.contains(where: { check.mismatched($0) }) {
                    homeBalanceNote(Text("Some of it doesn't match Ethereum"), ink: DS.attentionInk)
                } else if shown.positions.contains(where: { check.unchecked($0) }) {
                    homeBalanceNote(Text("Some of it not checked against Ethereum"), ink: DS.textSecondary)
                }
                // With your own node, say whose amounts these are: the token
                // list is still Zerion's and Alchemy's (`OwnNodeAmounts`).
                if let names = OwnNodeAmounts.namesFromNode {
                    Text("Amounts on \(names) from your node")
                        .dsText(.subhead15).foregroundStyle(DS.textSecondary).lineLimit(2)
                }
            } else if homeZero {
                homeZeroBalance(mask: mask)
                homeUncountedLine
            } else if walletAccountSlots.allSatisfy(\.id.isEmpty) {
                // No account at all: the first one starts here (§1364).
                WalletStartFigure(bare: homeBare).frame(height: homeBare ? nil : Self.homeStartHeight)
            } else if walletOnlyYourEmptyAccount || homeNewHere {
                // Made for you and not yet set up: still the start (§1847),
                // and never a grey card while its first read is out (§2027).
                WalletStartFigure(made: !homeSetupPending, walk: homeSetupPending, bare: homeBare)
                    .frame(height: homeBare ? nil : Self.homeStartHeight)
            } else if homeReadingHead {
                // The balance's own line, as a bar (`homeReadingHead`).
                // No spinner (spec 2026-12-10 item 36): the skeleton is the
                // wait, and the words say what it waits on, where the dated
                // balance's stamp stands, so nothing moves when it lands.
                let words = WalletScopeEmptyFigure.readingWords
                // Laid out as the balance will be, at the digits it last had.
                HStack(spacing: DS.Space.s2) {
                    Text(verbatim: HomeHeadShape.figure).dsText(.price104).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.35)
                    Spacer(minLength: 0)
                }
                .hidden()
                .overlay {
                    HStack(spacing: DS.Space.s2) {
                        HomeHeadShape.bar(width: 150, height: 30)
                        Spacer(minLength: DS.Space.s2)
                        Text(verbatim: words)
                            .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                            .lineLimit(2).multilineTextAlignment(.trailing)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: words))
            } else {
                // **NOTHING TO READ IS HOME AT $0 (owner, 2026-12-10).** No
                // read is out (that is `homeReadingHead`'s skeleton) and no
                // money stands: the head's own figure at zero, never a grey
                // card of placeholder bars that looked like loading. The top
                // row and Transactions already offer Create account; a third
                // under the figure was one too many.
                homeZeroBalance(mask: mask)
                // A scope with nothing read still offers the way back (§1526).
                HStack { Spacer(minLength: 0); homeWhoseMenu }
            }
        }
    }

    /// The balance at zero: private money counts (a new account can be paid
    /// privately first); no day beside it, since nothing has moved (§83).
    func homeZeroBalance(mask: String?) -> some View {
        let hidden = walletShowsPrivatePlaces ? homePrivatePlaces.reduce(0) { $0 + ($1.usd ?? 0) } : 0
        return Text(verbatim: mask ?? WalletValue.exactMoney(hidden))
            .dsText(.price104)
            .monospacedDigit()
            .foregroundStyle(DS.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.35)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { BalancePrivacy.shared.toggleByHand() }
            .accessibilityAddTraits(.isButton)
    }

    /// Nothing to read and no money: the head stands on the page at $0
    /// (`homeMoneyStack`'s last branch), never in the start's well.
    var homeEmptyZero: Bool {
        !homePlated && !homeReadingHead && !walletAccountSlots.allSatisfy(\.id.isEmpty)
            && !(walletOnlyYourEmptyAccount || homeNewHere)
    }

    /// **AND WHAT IS HAPPENING NOW (2026-12-08):** while a read is out the
    /// line says so, and names Tor while its circuit is still being built,
    /// as Move does; an old figure never just sat there.
    ///
    /// **IT ENDS THE CHANGE'S OWN LINE (owner, 2026-12-16; retires the centred
    /// line at the card's foot).** The change says what the day did; this
    /// says when the balance was read.
    func homeStamp(_ asOf: Date, readingNow: Bool) -> Text {
        let ago = AccountPageShape.ago(asOf)
        return !readingNow ? Text("as of \(AccountPageShape.ago(asOf))")
            : Self.homeTorStarting ? Text("as of \(ago) · connecting to Tor")
            : Text("as of \(ago) · reading now")
    }

    /// When the balance was read, while it is not live, and whether a read
    /// is out: the stamp's facts (§825, §1593), nil for a live balance.
    var homeStatus: (asOf: Date, reading: Bool)? {
        guard let shown = portfolioShown, shown.totalUSD > 0 else { return nil }
        #if DEBUG
        // `-homeStampSample <hours>[|reading]`: a balance read that long ago.
        if let spec = UserDefaults.standard.string(forKey: "homeStampSample"),
           let hours = Double(spec.prefix { $0 != "|" }) {
            return (.now.addingTimeInterval(-hours * 3_600), spec.hasSuffix("|reading"))
        }
        #endif
        let stale = homePrivateStale
        if let asOf = shown.asOf {
            let older = stale?.readAt.map { $0 < asOf } ?? false
            return Self.homeDated((older ? stale?.readAt ?? asOf : asOf,
                                   holdingsReads > 0 || (older && stale?.reading == true)))
        }
        if let stale, let asOf = stale.readAt { return Self.homeDated((asOf, stale.reading)) }
        return nil
    }

    /// **A FRESH BALANCE SAYS NOTHING (owner, 2026-12-17, canvas "One
    /// card").** "as of 2m ago" stood beside the day on most opens, since the
    /// holdings window serves a read up to ten minutes old; a reading inside
    /// that window is as live as the balance gets, so only an older one is
    /// dated (§825).
    static func homeDated(_ status: (asOf: Date, reading: Bool), now: Date = .now) -> (asOf: Date, reading: Bool)? {
        now.timeIntervalSince(status.asOf) < homeFreshFor ? nil : status
    }

    /// The holdings window (`HoldingsCache`): a read this young is not dated.
    static let homeFreshFor: TimeInterval = 600

    /// Tor's circuit is still being built.
    static var homeTorStarting: Bool { if case .connecting = TorStatus.shared.state { true } else { false } }

    /// The balance's stamp: the public reading's, or an older private
    /// place's past its interval; nil while both are live.
    static func homeStamp(public: Date?, private: Date?) -> Date? {
        [`public`, `private`].compactMap { $0 }.min()
    }

    /// The private places Home counts, while it shows them.
    var homeShownPrivatePlaces: [HomePlace] { walletShowsPrivatePlaces ? homePrivatePlaces : [] }

    /// The private place on the oldest reading past its interval, of those
    /// that date the whole balance.
    var homePrivateStale: HomePlace? { Self.datingBalance(homeShownPrivatePlaces) }

    static func datingBalance(_ places: [HomePlace], now: Date = .now) -> HomePlace? {
        places.filter(\.datesBalance).compactMap { place in place.stale(now: now).map { (place, $0) } }
            .min { $0.1 < $1.1 }?.0
    }

    /// **NEVER A SMALLER TOTAL WITH NO WORD (spec 2026-12-10 item 4).** A
    /// private place with no figure yet (a price not read, Tacit past its
    /// three days) adds nothing to the balance; this line names it.
    @ViewBuilder
    var homeUncountedLine: some View {
        let names = homeShownPrivatePlaces.filter { $0.usd == nil }.map(\.name)
        if !names.isEmpty {
            homeBalanceNote(Text("Not counted: \(names.formatted(.list(type: .and)))"), ink: DS.textSecondary, opens: .privately)
        }
    }

    /// A line under the balance about it: it opens the card under it where
    /// the rows it speaks of are, its words never cut.
    func homeBalanceNote(_ words: Text, ink: Color, opens lens: HoldingsLens = .all) -> some View {
        Button {
            DSHaptic.selection()
            withAnimation(DS.Motion.standard) {
                if lens == .all { HoldingsFold.shared.openAll() } else { HoldingsFold.shared.pick(lens) }
            }
        } label: {
            words.dsText(.subhead15).foregroundStyle(ink).lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityHint(Text("Shows them"))
    }

    /// **WHAT THE BALANCE DID TODAY (owner, 2026-12-16: "i don't really
    /// understand what the −$136 since dec 3 is for. it should just say plus
    /// or minus like for the day percent change").** The dollars counted from
    /// wherever the line's record began, and mixed what was sent with what
    /// prices did. A side with no day yet says its part of the whole.
    /// Nothing claims "today" beside a balance read over an hour ago.
    private func homeChangeWords(_ shown: WalletPortfolio, side: Double?, lens: HoldingsLens,
                                 whole: Double, masked: Bool) -> String? {
        let current = homeStatus.map { Date.now.timeIntervalSince($0.asOf) < 3_600 } ?? true
        if current, let day = Self.homeDay(homeDayChange(shown, lens: lens)) { return String(localized: "\(day) today") }
        guard let side, !masked else { return nil }
        return String(localized: "of \(WalletValue.exactMoney(max(whole, side)))")
    }

    /// The day's move of what Home shows, as a fraction, from the very tokens
    /// All, Private and Public list, so Tacit's count too; what apps hold
    /// counts as flat. One rule for Home and the Wallet tile (prd §1881).
    func homeDayChange(_ shown: WalletPortfolio, lens: HoldingsLens = .all) -> Double? {
        let tokens = shown.tokensOnly(appsApart: walletOnAll).positions
        let entries = walletAssetEntries(tokens: tokens, lent: walletLentStanding, mask: nil).entries
        var moves = walletHoldingMoves
        // TAC held only in Tacit is on no wallet's read.
        let tac = HoldingMoves.key("TAC")
        if moves[tac] == nil { moves[tac] = TacitAccount.shared.tacMove }
        return Self.homeDayChange(entries, apps: homeAppsUSD, lens: lens, moves: moves)
    }

    static func homeDayChange(_ entries: [HoldingsAssets.Entry], apps: Double, lens: HoldingsLens,
                              moves: [String: Double]) -> Double? {
        var held: [(usd: Double, move: Double?)] = entries
            .filter { $0.counted && (lens == .all || $0.privately == (lens == .privately)) }
            .map { (usd: $0.usd, move: moves[HoldingMoves.key($0.symbol)]) }
        if lens == .all { held.append((usd: apps, move: nil)) }
        return HoldingMoves.dayChange(held)
    }

    /// **THE BALANCE'S LINE IS HOME'S FIGURE (prd §2048).** Offered where the
    /// Wallet tile's are, so the scope is the same: your money, never a
    /// followed wallet's or an app's. A live reading only (a dated one would
    /// be an old figure under a new time), and only when every private place
    /// is priced: an unpriced one sums as nothing and would draw a dip. Hide
    /// balances does not stop it; the line is kept, never shown.
    func offerHomeBalance(_ figures: WidgetWalletHome?) {
        guard let figures, figures.asOf == .distantFuture, walletShowsPrivatePlaces,
              homePrivatePlaces.allSatisfy({ $0.usd != nil }) else { return }
        let (pub, priv) = homeSides
        wallet.offerBalance([.all: pub + priv + homeAppsUSD, .privately: priv, .publicly: pub])
    }

    /// The line under the balance: your money's own record, whole or the side
    /// picked under it; one wallet's or a followed one's where that is what
    /// Home shows.
    func walletBalanceSamples(_ lens: HoldingsLens) -> [WalletStore.ValueSample] {
        walletHoldingsLensOn && walletOnAll ? wallet.balanceSamples(lens) { walletBoxSamples } : walletBoxSamples
    }

    /// **THE BALANCE IS WHAT IS PICKED UNDER IT (owner, 2026-12-16: "should
    /// the balance line change if user taps private or public or all?").**
    /// Private or Public's own sum; nil on All, whose figure is the balance.
    var homeSideUSD: Double? {
        guard walletHoldingsLensOn else { return nil }
        let sides = homeSides
        switch HoldingsFold.shared.lens {
        case .all: return nil
        case .privately: return sides.privateUSD
        case .publicly: return sides.publicUSD
        }
    }

    /// Home's figures for the Wallet tile (prd §1881): the balance, the day,
    /// and Public and Private as Home heads them, from the very numbers Home
    /// draws, so the tile and Home never state two totals. Only on All, where
    /// Home's total is the whole Wallet; never a followed wallet or an app's
    /// pick. `asOf` is the reading's own stamp, or `distantFuture` for a live
    /// one, which the publish dates (a live `.now` here would differ on every
    /// pass and republish on each).
    var homeWidgetFigures: WidgetWalletHome? {
        guard walletReadsHere, walletOnAll, selectedWallet == nil, !walletOnFollowing,
              let shown = portfolioShown, shown.totalUSD > 0 else { return nil }
        // An old private reading dates the tile as it dates Home's stamp.
        let asOf = Self.homeStamp(public: shown.asOf, private: homePrivateStale?.readAt) ?? .distantFuture
        if BalancePrivacy.shared.hidden { return .withheld(asOf: asOf) }
        // The tile states what Home's heads print (user, 2026-11-21: "the
        // balances should add up").
        let (pub, priv) = homeSides
        return WidgetWalletHome(total: homeBalanceUSD(shown),
                                dayPct: homeDayChange(shown).map { $0 * 100 },
                                publicUSD: pub >= 0.01 ? pub : nil,
                                privateUSD: priv >= 0.01 ? priv : nil,
                                asOf: asOf)
    }

    /// Hands Home's figures to the Wallet tile, a live reading dated now.
    func publishHomeWidget(_ figures: WidgetWalletHome?) {
        guard let figures else { return }
        // The read's own figure ends a send being checked (`OwnSendPending`).
        if let total = figures.total { OwnSendPendingStore.shared.read(total: total) }
        guard figures.asOf == .distantFuture else { WidgetPublish.home(figures); return }
        WidgetPublish.home(WidgetWalletHome(total: figures.total, dayPct: figures.dayPct,
                                            publicUSD: figures.publicUSD, privateUSD: figures.privateUSD,
                                            hidden: figures.hidden, asOf: .now))
    }

    /// The day under the balance: the move alone ("+0.9%"), its sign saying
    /// which way; a day that rounds to zero has none (§83).
    static func homeDay(_ change: Double?) -> String? {
        change.map { WatchlistRules.change($0 * 100).words }
    }

    /// Your account was made for you and its walk has not been taken.
    var homeSetupPending: Bool {
        YourAccountDemo.shownAddress.map { chrome.walkClosed >= 0 && YourAccountFirstOpen.setupPending($0) } ?? false
    }

    /// **THE FIRST RUN (prd §1847).** No account of yours is set up and the
    /// Wallet holds nobody else's: the card says "Set up your wallet" once,
    /// and the watchlist line, the chips and the Wallet's section wait for
    /// the account. Someone who follows an account and made none keeps all
    /// of them.
    var homeBare: Bool {
        guard homeHeadShown else { return false }
        let yours = YourAccountDemo.shownAddress
        guard yours == nil || homeSetupPending else { return false }
        return WalletStore.shared.addresses.allSatisfy { held in
            yours.map { WalletWatch.sameAddress(held.address, $0) } ?? false
        }
    }

    /// A place's row on Home (prd §1930): tight, so the deck stands high.
    static let homePlacePitch: CGFloat = 26
    static let homeChipsGap: CGFloat = DS.Space.s8
    /// The air under the doors, over the panel's curved edge (prd §1868).
    /// As much as the balance stands over Public (2026-12-07, user: "more
    /// evenly spaced ... smaller gap at top and more of gap at bottom").
    static let homeDoorsFoot: CGFloat = DS.Space.s6

    /// The card's height while it has no balance to draw.
    static let homeStartHeight: CGFloat = 200

    /// The choice itself, on the card only while a scope has nothing to
    /// draw, so that card is never a dead end (§1526).
    @ViewBuilder
    var homeWhoseMenu: some View {
        let offered = WalletWhoseSwitch.offered
        if offered.count > 1 {
            let lit = WalletWhose.lit(scope: chrome.walletScope, yours: WalletWhoseSwitch.yours,
                                      same: WalletWatch.sameAddress)
            Menu {
                ForEach(offered, id: \.self) { whose in
                    Button {
                        WalletWhoseSwitch.pick(whose, chrome)
                    } label: {
                        if whose == lit {
                            Label(whose.label, systemImage: "checkmark")
                        } else {
                            Text(whose.label)
                        }
                    }
                }
            } label: {
                HStack(spacing: DS.Space.s1) {
                    Text(verbatim: lit.label).dsText(.body20)
                    Image(systemName: "chevron.down").dsGlyph(.tick, weight: .bold).accessibilityHidden(true)
                }
                .foregroundStyle(DS.textSecondary)
                // Drawn at the line's height, targeted at the floor (§717).
                .dsTapTarget()
            }
            .accessibilityLabel(Text("Whose money"))
            .accessibilityValue(Text(verbatim: lit.label))
        }
    }

    // MARK: - Holdings

    /// Nobody has built a feed: no category beyond Day and Notes is
    /// connected. The wallet then takes the room (prd §1858).
    var homeFeedless: Bool {
        !HomeScope.feedCategories(chips: chrome.chipOrder).contains {
            $0 != RoomAccounts.dayRoom && $0 != HomeScope.notesSection
        }
    }

    /// How many of the Wallet's latest moves Activity shows on Home while
    /// there is no feed (prd §1864, over §1858's three apps' newest): what
    /// reaches the foot of the screen under a three-token head.
    static let homeFeedlessMoves = 3


    // MARK: - Activity, the head's third group

    /// **THE FIVE DOORS ARE THE SIDES' LINES (2026-12-07, over 2026-12-06's
    /// "Activity" group; user: "should they each be the size of the title
    /// and don't have 'activity'").** No name over them; the 2026-12-14 note
    /// below replaced how each one draws. The order is what your
    /// money did, then what you watch: Transactions, Statement, Round-ups
    /// while they are on, Watchlist, Following while you follow a wallet.
    ///
    /// **EACH IS A WIDGET (owner, 2026-12-16; retires the one card with three
    /// columns in it: "it's jammed").** Transactions is the square, the day's
    /// logos at its foot; the places fill in round it (`HomeWidgetShape`).
    /// Following is there only while you follow a wallet, Round-ups only
    /// while they are on, so two, three or four stand. Large text gives each
    /// the whole row: nothing on Home is cut.
    /// **A PLACE WITH NEWS IS A BUBBLE, ONE AT REST IS A LINE (owner,
    /// 2026-12-17, canvas "Home wallet, three redesigns", 2b: "the chevrons
    /// make it clear it is tappable"; "i agree on size follow the news").**
    /// The month's statement stands centred over them, a line with its arrow;
    /// Round-ups is a line under Transactions; Risks is one while nothing in
    /// it is new. The bubbles stand in two columns, the narrow one a step
    /// lower when Transactions stands tall, so no two tops line up, and
    /// whose a bubble is about rides its corner as a tapback does.
    @ViewBuilder
    func homeActivityRows(_ visible: [Thing]) -> some View {
        let net = Self.homeDayNet(Self.walletMoves(activityMoneyRows(visible)))
        // Today's money is news and stands tall; an earlier day, slim.
        let tall = net.map { $0.words == String(localized: "\($0.money) today") } ?? false
        let columns = HomeWidgetShape.columns(homeWidgets)
        // The air under the statement line holds the corner marks' top half.
        VStack(spacing: DS.Space.s4 + DS.Space.s2) {
            if homeWidgetShown(.spending) {
                homeStatementLine.frame(maxWidth: .infinity)
            }
            if typeSize <= .xLarge {
                HomeColumns(gap: HomeWidgetShape.gap) {
                    VStack(alignment: .leading, spacing: HomeWidgetShape.gap) {
                        ForEach(columns.lead, id: \.self) { homeWidget($0, visible, net: net, tall: tall) }
                        if columns.side.count > columns.lead.count { homeAddBubble }
                    }
                    VStack(alignment: .leading, spacing: HomeWidgetShape.gap) {
                        ForEach(columns.side, id: \.self) { homeWidget($0, visible, net: net, tall: tall) }
                        if columns.side.count <= columns.lead.count { homeAddBubble }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: HomeWidgetShape.gap) {
                    ForEach(columns.lead + columns.side, id: \.self) { homeWidget($0, visible, net: net, tall: tall) }
                    homeAddBubble
                }
                .environment(\.homeWidgetWide, true)
            }
        }
        .padding(.top, DS.Space.s1)
        .bubbleArrives(1, from: DSBubble.dealt)
        // A finished move lands Home here (`chrome.feedJump`), where
        // Transactions names it.
        .id(Self.scrollAnchor(Self.homeWalletName))
        .listRowInsets(.init(top: 0, leading: HomeSlipPaper.margin,
                             // The panel's cap under it carries the cards' gap.
                             bottom: 0, trailing: HomeSlipPaper.margin))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    /// The places that stand now, Statement's line among them.
    private var homeWidgets: [WalletSection] {
        var out: [WalletSection] = RoundUps.setting.on ? [.roundUps] : []
        out.append(.spending)
        // **RISKS IS ALWAYS HERE (prd §1847)**, a widget since the doors
        // left the balance (2026-12-17).
        if !walletAccountSlots.allSatisfy(\.id.isEmpty) { out.append(.threats) }
        if !FollowedNews.followed.isEmpty { out.append(.following) }
        // Linked, only where the money card has no Linked row (nothing
        // linked holds money), so Home says it once (owner, 2026-12-19);
        // Watchlist only once a token is watched: a bubble never stands
        // empty to nudge.
        if !homeLinkedSources.isEmpty, homeApps.isEmpty { out.append(.apps) }
        if !Watchlist.shared.tokens.isEmpty { out.append(.watchlist) }
        #if DEBUG
        // `-homeWidgetsSample "roundUps,spending,watchlist"`: these alone.
        if let spec = UserDefaults.standard.string(forKey: "homeWidgetsSample") {
            let sample = Set(spec.split(separator: ",").compactMap { WalletSection(rawValue: String($0)) })
            return out.filter { sample.contains($0) }
        }
        #endif
        return out
    }

    private func homeWidgetShown(_ place: WalletSection) -> Bool { homeWidgets.contains(place) }

    @ViewBuilder
    private func homeWidget(_ place: WalletSection, _ visible: [Thing],
                            net: (words: String, money: String, faces: [HomeDayFace])?, tall: Bool) -> some View {
        switch place {
        case .activity: homeTransactionsLead(net, tall: tall)
        // What you did or chose points to your side.
        case .roundUps: homeRoundUpsLine
        case .watchlist: homeWatchLine
        case .following: homeFollowingLine.environment(\.homeWidgetYours, true)
        // Its corner marks stand clear of the bubble over it.
        case .threats: homeRisksLine.padding(.top, DS.Space.s4)
        case .apps: homeLinkedBubble(visible).padding(.top, DS.Space.s4)
        default: EmptyView()
        }
    }

    /// A place at rest: its name, its figure and the arrow that says it
    /// opens, on the page's ground, the words in the bubbles' column.
    func homeDoorLine(_ name: String, figure: String? = nil, flies: (figure: String, words: String)? = nil,
                      circled: String?? = nil, said: String? = nil,
                      action: @escaping () -> Void) -> some View {
        Button {
            DSHaptic.selection()
            ActivitySeen.shared.leavingForPage()
            if let flies { FigureFlight.shared.leave("home." + name, words: flies.words) }
            action()
        } label: {
            HStack(alignment: .center, spacing: DS.Space.s2) {
                Text(verbatim: name).foregroundStyle(DS.textSecondary)
                if let figure {
                    Text(verbatim: figure).fontWeight(.medium).monospacedDigit()
                        .foregroundStyle(DS.textPrimary)
                        .contentTransition(.numericText())
                        .figurePlace("home." + name, figure: flies?.figure, words: flies?.words, ink: DS.textPrimary)
                        .modifier(HomeSavedCircle(words: circled))
                }
                Image(systemName: "chevron.right")
                    .dsGlyph(.tick, weight: .bold)
                    .foregroundStyle(DS.textSecondary)
                    .accessibilityHidden(true)
            }
            .dsText(.body20)
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, HomeWidgetShape.side)
            .frame(minHeight: DS.Hit.min)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: said ?? [name, figure].compactMap { $0 }.joined(separator: ", ")))
    }

    /// One of the places: its name and its figure, no chevron (owner,
    /// 2026-12-16: "take all chevrons off").
    /// `figure` is what VoiceOver says; `short`, what the widget draws under
    /// its name; `of`, the grey words after it that say what it counts
    /// ("Dec", "of $10"), as Transactions says "today". `more` follows the
    /// figure where the widget has the whole row, as many as fit.
    private func homeActivityLine(_ name: String, flies: (figure: String, words: String)? = nil, figure: Text?,
                                  short: Text? = nil, of: String? = nil, more: [String] = [],
                                  circled: String?? = nil, mark: AnyView? = nil, marked: Text? = nil,
                                  inline: [(mark: String, words: String)?] = [],
                                  style: DSTextStyle = .price20,
                                  action: @escaping () -> Void) -> some View {
        Button {
            DSHaptic.selection()
            ActivitySeen.shared.leavingForPage()
            if let flies { FigureFlight.shared.leave("home." + name, words: flies.words) }
            action()
        } label: {
            HomeWidgetWords(extras: more.count, mark: mark) {
                Text(verbatim: name).dsText(.label15).foregroundStyle(DS.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
            } figure: { extras, withMark in
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s1) {
                    // The size of every amount on the card over it (owner,
                    // 2026-12-16: "need to be bigger somehow").
                    // Across a row the first wears its mark inline, as the
                    // rest do (`inline`); stacked, the mark stands apart.
                    let lead = withMark ? nil : inline.first ?? nil
                    if let lead { AssetMark(name: lead.mark, size: DS.Face.badge).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 4 } }
                    ((withMark ? marked : nil) ?? lead.map { Text(verbatim: $0.words) } ?? short ?? figure ?? Text(verbatim: " "))
                        .dsText(style).fontWeight(.medium).monospacedDigit().foregroundStyle(DS.textPrimary)
                        .contentTransition(.numericText())
                        .figurePlace("home." + name, figure: flies?.figure, words: flies?.words, ink: DS.textPrimary)
                        .modifier(HomeSavedCircle(words: circled))
                    if let of {
                        Text(verbatim: of).dsText(.label15).foregroundStyle(DS.textSecondary)
                    }
                    ForEach(Array(more.prefix(extras).enumerated()), id: \.offset) { i, words in
                        let marked = i + 1 < inline.count ? inline[i + 1] : nil
                        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s1) {
                            if let marked {
                                AssetMark(name: marked.mark, size: DS.Face.badge)
                                    .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 4 }
                            }
                            Text(verbatim: marked?.words ?? words).dsText(.price20).fontWeight(.medium).monospacedDigit()
                                .foregroundStyle(DS.textPrimary)
                        }
                        .padding(.leading, DS.Space.s4)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.7)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(figure.map { Text(verbatim: name + ", ") + $0 } ?? Text(verbatim: name))
        }
        .buttonStyle(PressSpring())
    }

    /// One place on Home: a network or a private place, with all it holds.
    static let homeTacitPlace = "tacit"
    static let homePoolsPlace = "pools"
    static let homeRailgunPlace = "railgun"
    static let homeAztecPlace = "aztec"

    struct HomePlace: Identifiable {
        let id: String
        let name: String
        /// Nil while something there has no price yet.
        let usd: Double?
        var ink: Color = DS.textPrimary
        /// When its figure was read, for a place that stands on a saved
        /// reading (Railgun, Aztec, Tacit); nil for one read live or kept
        /// as this phone's own record (Privacy Pools' notes).
        var readAt: Date? = nil
        /// How old its reading may be before Home dates it.
        var staleAfter: TimeInterval = .infinity
        /// **A DATE A PULL CANNOT CLEAR STAYS ON ITS OWN ROW (owner,
        /// 2026-12-16: "i just pulled to refresh … but then says 'as of 10h
        /// ago'").** Tacit's amount is read only when your co-signer opens
        /// it, so an hour later it dated the whole balance for the rest of
        /// the day, hid the day's change and stopped the line's record.
        /// Its row says when; past three days it leaves the total by name
        /// (`homeUncountedLine`).
        var datesBalance = true
        /// A read of it is under way now.
        var reading = false

        /// **A SAVED READING PAST ITS INTERVAL IS DATED (spec 2026-12-10
        /// item 5).** Railgun, Aztec and Tacit stood on old readings with no
        /// date while only the public reading stamped the balance.
        func stale(now: Date = .now) -> Date? {
            guard let readAt, now.timeIntervalSince(readAt) > staleAfter else { return nil }
            return readAt
        }
    }

    /// **THE BALANCE IS ITS SECTIONS' SUM (user, 2026-11-21: "the balances
    /// should add up", "it has only public and private").** Public and
    /// Private as Home draws them, whole dollars each, so the sum can be
    /// checked by eye. The portfolio's own total also holds what Home does
    /// not list (an app's money on All, a Privacy Pools deposit not yet
    /// approved counted apart), so it could not agree. With neither side
    /// drawn, the portfolio's total.
    ///
    /// **WHAT APPS HOLD FOR YOU IS IN IT (user, 2026-12-05: "the total on all
    /// doesn't match", then "add it to All").** Holdings' Accounts row stood
    /// at $32,892 under an All of $5,284: the balance now adds Home's third
    /// section, Accounts (`homeApps`), so every dollar you have is in it once.
    func homeBalanceUSD(_ shown: WalletPortfolio) -> Double {
        let sides = homeSides
        let sum = sides.publicUSD + sides.privateUSD + homeAppsUSD
        return sum >= 1 ? sum : shown.totalUSD
    }

    /// What apps hold for you, on All only (an app's pick or a followed
    /// wallet counts its own money as tokens): Holdings' Accounts row, the
    /// exchanges, cash and Privy's apps, by worth, whole dollars.
    var homeApps: [HomePlace] {
        guard walletOnAll, selectedSeat == nil, selectedWallet == nil else { return [] }
        return walletHolderGroups.apps
            .filter { $0.usd >= 0.5 }
            .sorted { $0.usd != $1.usd ? $0.usd > $1.usd : $0.label < $1.label }
            .map { HomePlace(id: $0.address, name: $0.label, usd: $0.usd.rounded()) }
    }

    var homeAppsUSD: Double { homeApps.reduce(0) { $0 + ($1.usd ?? 0) } }

    /// Public and Private as Home's two heads print them, whole dollars.
    var homeSides: (publicUSD: Double, privateUSD: Double) {
        let publicUSD = walletPublicUSD < 0.01 ? 0 : homePublicPlaces().reduce(0) { $0 + ($1.usd ?? 0) }
        let privateUSD = walletShowsPrivatePlaces ? homePrivatePlaces.reduce(0) { $0 + ($1.usd ?? 0) } : 0
        return (publicUSD.rounded(), privateUSD.rounded())
    }

    /// Each network your public tokens sit on, biggest first. No "Other"
    /// (prd §1930): Public's figure is these rows' sum.
    func homePublicPlaces() -> [HomePlace] {
        let positions = (portfolioShown?.tokensOnly(appsApart: walletOnAll).positions ?? []).filter { $0.usd > 0 }
        var usd: [String: Double] = [:]
        for position in positions {
            // **EVERY DOLLAR ON ITS NETWORK (user, 2026-11-20: "you added
            // 'other' when there were only supposed to be base robinhood and
            // ethereum").** A token's parts may not reach its worth (a part
            // priced apart, a holder read whole): the token's worth is shared
            // over its own networks by their parts, never left as "Other".
            let partsUSD = position.parts.reduce(0) { $0 + $1.usd }
            for part in position.parts {
                let network = String(part.key.split(separator: ":", maxSplits: 1).first ?? Substring(part.key))
                usd[network, default: 0] += partsUSD > 0 ? position.usd * part.usd / partsUSD
                                                         : position.usd / Double(position.parts.count)
            }
            // An app's position (Aave, Round-ups) is read by no contract: its
            // route names its network, so it counts there, not as "Other".
            if position.parts.isEmpty, let route = position.route,
               let network = route.split(separator: ":", maxSplits: 1).first {
                usd[String(network), default: 0] += position.usd
            }
        }
        // **LENT MONEY ON ITS NETWORK (prd §1929):** Public counts what Aave
        // holds for you (`walletPublicUSD`); each market's dollars go to its
        // network, and the rest of the standing (Round-ups' pot) to Base, so
        // no "Other" row stands for money that has a place.
        if let lent = walletLentStanding, let standing = lent.lend.standing(account: lent.account) {
            let networkID: [Int: String] = [8453: "base-mainnet", 1: "eth-mainnet"]   // `AaveLend.chainIds`
            var counted = 0.0
            for market in lent.rows {
                guard let id = networkID[market.chainId],
                      let dollars = lent.lend.dollars(lent.lend.lent[LendMove.key(market)] ?? "0", in: market) else { continue }
                usd[id, default: 0] += dollars
                counted += dollars
            }
            // On the network of the market it sat in, as Holdings lists it.
            let lead = AaveLend.markets.first { LendMove.key($0) == standing.market }
            let restID = lead.flatMap { networkID[$0.chainId] } ?? "base-mainnet"
            if standing.usd - counted >= 0.01 { usd[restID, default: 0] += standing.usd - counted }
        }
        var out: [HomePlace] = []
        for (id, value) in usd where value >= 0.01 {
            let name = HiddenTokens.place("\(id):native")
            out.append(HomePlace(id: id, name: name, usd: value))
        }
        out.sort { ($0.usd ?? 0) != ($1.usd ?? 0) ? ($0.usd ?? 0) > ($1.usd ?? 0) : $0.name < $1.name }
        // Send's From reads these same figures (2026-12-05 walk: Base said
        // $692 there and $848 here), so publish what All draws.
        if walletOnAll, selectedSeat == nil, selectedWallet == nil {
            Self.publicPlaceFigures = Dictionary(out.map { ($0.name, $0.usd ?? 0) }, uniquingKeysWith: +)
        }
        return out
    }

    /// Home's Public rows on All, network name to dollars, as last drawn:
    /// the one figure a network's money has, read by Send's From.
    @MainActor static var publicPlaceFigures: [String: Double] = [:]

    /// Privacy Pools, Railgun and Aztec, each where it exists for you, with
    /// everything private there; an empty one stays, at $0 (user: "ya 0 for
    /// none").
    var homePrivatePlaces: [HomePlace] { Self.privatePlaces }

    /// Home's private places and their sums: one reading, which Send's From
    /// list reads too (2026-11-27, user: "it shows your accounts but not
    /// what's in them"). Singletons only, so any screen may ask.
    @MainActor static var privatePlaces: [HomePlace] {
        // Holdings' sums (`walletPrivateUSD`), place by place.
        let pools = PrivateMoneyStore.shared
        let held = pools.rows.filter { $0.kind == .held }
        let poolsUSD = held.compactMap { PrivateMoney.rowUSD($0, prices: pools.shownPrices) }
        let railgun = RailgunHoldings.shared
        let railgunUSD = railgun.shown.map { railgun.usd($0, units: $0.amount) }
        let aztecStore = AztecAccountStore.shared
        let aztecUSD = aztecStore.privateHeld.map { aztecStore.usd($0, units: $0.privateUnits) }
        /// The sum, or nil while a holding there has no price yet.
        func sum(_ values: [Double?]) -> Double? {
            values.contains { $0 == nil } ? nil : values.compactMap { $0 }.reduce(0, +)
        }
        var out: [HomePlace] = []
        if PrivateMove.available {
            // The place alone (prd §1973 item 7, retiring §1971 item 25's
            // network beside it): Home is sums, and every private row on
            // Holdings names its network.
            out.append(HomePlace(id: Self.homePoolsPlace, name: "Privacy Pools",
                                 usd: poolsUSD.count == held.count ? poolsUSD.reduce(0, +) : nil))
        }
        if RailgunPocket.available {
            out.append(HomePlace(id: Self.homeRailgunPlace, name: "Railgun", usd: sum(railgunUSD)))
        }
        // Grey like every place: colour is a move or a warning, never a
        // place (prd §1973 item 3, retiring §1779's ink here).
        // Wherever its rows stand (`walletShowsAztec`), so money held there
        // is never left out for want of a prover on this device.
        if aztecStore.isShown {
            out.append(HomePlace(id: Self.homeAztecPlace, name: "Aztec", usd: sum(aztecUSD)))
        }
        // Your Tacit account, once your co-signer has opened it: its last
        // reading counts, open or closed, as a wallet that could not be
        // reached stands on its last (prd §825). Nothing before a reading.
        // Three days and no longer, and only while its co-signer is still
        // this account's (`TacitAccount.countedUSD`).
        // A read in progress or a failed one keeps the place too, unpriced,
        // so its row can say so (user, 2026-12-01).
        if TacitAccount.shared.shownInHoldings {
            out.append(HomePlace(id: Self.homeTacitPlace, name: TacitAccount.name, usd: TacitAccount.shared.countedUSD))
        }
        // Each saved reading's time and how long it stands undated (spec
        // 2026-12-10 item 5): Railgun its read interval, read while Home
        // stands (`homeHoldingRows`); Aztec a day, read after your own moves,
        // not on a clock; Tacit an hour, as its own status dates it.
        let readings: [String: (at: Date?, after: TimeInterval, reading: Bool)] = [
            Self.homeRailgunPlace: (railgun.shownReadAt, RailgunHoldings.interval, railgun.shownSyncing),
            Self.homeAztecPlace: (aztecStore.shownReadAt, 86_400, false),
            Self.homeTacitPlace: (TacitAccount.shared.shownReadAt, 3_600, false),
        ]
        for i in out.indices {
            guard let read = readings[out[i].id] else { continue }
            out[i].readAt = read.at
            out[i].staleAfter = read.after
            out[i].reading = read.reading
            out[i].datesBalance = out[i].id != Self.homeTacitPlace
        }
        // By dollars, most first (prd §1973 item 6); one still waiting on a
        // price keeps its place after the priced ones, never moves by a guess.
        return out.enumerated().sorted { a, b in
            switch (a.element.usd, b.element.usd) {
            case let (x?, y?) where x != y: x > y
            case (_?, nil): true
            case (nil, _?): false
            // Equal sums (a new account's, all $0) read A–Z (prd §2027,
            // user: "no balances that are sorting them").
            case let (x?, y?) where x == y: a.element.name < b.element.name
            default: a.offset < b.offset
            }
        }.map(\.element)
    }

    /// One private holding on Home: a token in one place.
    struct HomePrivateEntry: Identifiable {
        enum Place { case pools, railgun(contract: String), aztec }
        let id: String
        let symbol: String
        let usd: Double
        let line: String
        let place: Place
    }

    /// Your private money by token and place, every part of the "Private"
    /// figure (`walletPrivateUSD`): Privacy Pools' held notes, Railgun's
    /// tokens and your Aztec account's private ones, each with the line its
    /// row wears on Holdings.
    var homePrivateEntries: [HomePrivateEntry] {
        var out: [HomePrivateEntry] = []
        let pools = PrivateMoneyStore.shared
        for row in pools.rows where row.kind == .held {
            if let usd = PrivateMoney.rowUSD(row, prices: pools.shownPrices) {
                out.append(.init(id: "pools:" + row.id, symbol: row.symbol, usd: usd,
                                 line: pools.heldLine(row), place: .pools))
            }
        }
        let railgun = RailgunHoldings.shared
        for held in railgun.spendableShown {
            if let usd = railgun.usd(held, units: held.spendable) {
                out.append(.init(id: "railgun:" + held.id, symbol: held.symbol, usd: usd,
                                 line: String(localized: "Ethereum · Railgun"), place: .railgun(contract: held.contract)))
            }
        }
        let aztec = AztecAccountStore.shared
        if aztec.isShown {
            for held in aztec.privateHeld {
                if let usd = aztec.usd(held, units: held.privateUnits) {
                    out.append(.init(id: "aztec:" + held.id, symbol: held.name, usd: usd, line: "Aztec", place: .aztec))
                }
            }
        }
        return out
    }

    // MARK: - The lines

    /// **WATCHLIST (prd §1858):** the token that moved most today, its
    /// change in the day's ink; empty, the verb, which raises the tray.
    @ViewBuilder
    var homeWatchLine: some View {
        let tokens = Watchlist.shared.tokens
        let quotes = WatchlistPrices.shared.quotes
        let item = Self.homeWatchItems(tokens, quotes).first
        homeActivityLine(WalletSection.watchlist.label,
                         flies: item.flatMap { item in item.change.map { ($0, "\(item.name) \($0)") } },
                         figure: item.map { item in
                             item.change.map { Text(verbatim: "\(item.name) ") + Text(verbatim: $0).foregroundStyle(item.ink) }
                                 ?? Text(verbatim: item.name)
                         } ?? Text("Watch a token").foregroundStyle(DS.pickInk),
                         short: item.map { item in Text(verbatim: [item.name, item.change].compactMap { $0 }.joined(separator: " ")) }
                             ?? Text("Add").foregroundStyle(DS.pickInk),
                         // With the whole row it names the next movers too
                         // (owner, 2026-12-16: "it's kina weird to have that
                         // empty space").
                         // One token alone says its price.
                         more: tokens.count == 1
                             ? tokens.compactMap { (quotes[$0.id]?.price).map { PriceCommentary.money($0) } }
                             : WatchlistRules.byMove(tokens, quotes: quotes).filter { $0.symbol != item?.name }.prefix(3).map { token in
                                 [token.symbol, (quotes[token.id]?.change).map { WatchlistRules.change($0).words }]
                                     .compactMap { $0 }.joined(separator: " ")
                             },
                         // **THE TOKEN IT NAMES WEARS ITS MARK, AND THE MARK
                         // IS ITS NAME (owner, 2026-12-17: "do we want to
                         // remove the name of the token since we are showing
                         // the symbol").** "+2.1%" beside ETH's mark. A token
                         // with no logo of its own keeps its name and no mark:
                         // a letter in a disc would only say it again. Across
                         // a whole row it names several, and none wears one.
                         // Since 2b (2026-12-17) the mark stands inline, before
                         // its change, never at the bubble's far end.
                         // **ACROSS A WHOLE ROW, EACH MOVER BY ITS MARK (owner,
                         // 2026-12-17: "when the widget spans the width we want
                         // the watchlist to show more than one token").** The
                         // same rule: a logo in place of its name, a token
                         // with none says its name.
                         inline: tokens.count == 1 ? [Self.homeWatchInline(item?.name, item?.change)]
                             : [Self.homeWatchInline(item?.name, item?.change)]
                                 + WatchlistRules.byMove(tokens, quotes: quotes).filter { $0.symbol != item?.name }.prefix(3).map { token in
                                     Self.homeWatchInline(token.symbol, (quotes[token.id]?.change).map { WatchlistRules.change($0).words })
                                 }) {
            if tokens.isEmpty { feedSheet = .watchToken } else { homeOpen(.watchlist) }
        }
        .task(id: tokens.map(\.id)) { await walletWatchlistRefresh(tokens) }
    }

    /// **STATEMENT (was Spending, prd §1870):** the window's total, "$3,410
    /// in December"; unread or empty, its name alone.
    @ViewBuilder
    var homeStatementLine: some View {
        let reading = SpendingReading.shared
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let spent = !(reading.page.places.isEmpty && reading.page.subscriptions.isEmpty)
        // A past month left open names itself, never this one.
        let at = SpendingReading.clock(month: reading.month, now: .now)
        let money = mask ?? Self.homeSmallMoney(Self.statementSpent(reading.page))
        // The month names the line, "December"; a week, "This week".
        let span = Self.homeStatementWhen(reading.window, now: at)
        let name = reading.window == .month ? at.formatted(.dateTime.month(.wide))
            : span.prefix(1).uppercased() + span.dropFirst()
        homeDoorLine(reading.read || spent ? name : WalletSection.spending.label,
                     figure: reading.read || spent ? money : nil,
                     flies: spent && mask == nil
                         ? (Self.statementMoney(Self.statementSpent(reading.page)),
                            Self.statementSpentWords(reading.page, window: reading.window, now: at, mask: nil)) : nil,
                     said: spent ? "\(WalletSection.spending.label), "
                         + Self.statementSpentWords(reading.page, window: reading.window, now: at, mask: mask) : nil) {
            homeOpen(.spending)
        }
        // Whose money Home shows, as the page reads it (prd §1524), then
        // the reading, after the hand is still (wallet-perf-spec B4).
        .onChange(of: walletSpendingScope, initial: true) { _, scope in
            SpendingReading.shared.narrow(scope)
        }
        .task(id: walletSpendingKey) {
            await GestureGate.idle()
            guard !Task.isCancelled else { return }
            await SubscriptionsReading.shared.refresh(modelContext, key: walletSubscriptionsKey)
            await SpendingReading.shared.refresh(modelContext, key: walletSpendingKey)
        }
    }

    /// **TRANSACTIONS (2026-12-07):** every move, and beside it what today
    /// came to, "−$477 today", the figure its page's Today wears. The newest
    /// move's words stood here, and with no apps the feed under the head
    /// lists those same moves, so the line said one of them twice. A day
    /// with no money names the last day that had some.
    ///
    /// **IT LEADS THE WIDE COLUMN (2b, 2026-12-17; was the square, owner,
    /// 2026-12-16: "transactions i like as the square widget"),** tall with
    /// today's money, slim with an earlier day's, its logos on its corner. The one figure here that is news stands large, the
    /// day under it and its logos at the foot, on a row of their own so a
    /// long figure never drops one. A day with no marks stands at the foot
    /// instead of over a hole.
    @ViewBuilder
    func homeTransactionsLead(_ net: (words: String, money: String, faces: [HomeDayFace])?, tall: Bool) -> some View {
        Button {
            DSHaptic.selection()
            ActivitySeen.shared.leavingForPage()
            chrome.openWalletActivity(fromActivity: Self.homeWalletName)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: WalletSection.activity.label).dsText(.label15).lineLimit(1)
                    .minimumScaleFactor(0.8).foregroundStyle(DS.textSecondary)
                if let net {
                    if tall {
                        HomeLeadFigure(words: net.words, money: net.money)
                            .padding(.top, DS.Space.s1)
                    } else {
                        // An earlier day: the widgets' own figure, its day after it.
                        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s1) {
                            Text(verbatim: net.money).dsText(.price20).fontWeight(.medium).monospacedDigit()
                                .foregroundStyle(DS.textPrimary)
                            Text(verbatim: net.words.replacingOccurrences(of: net.money, with: "")
                                .trimmingCharacters(in: .whitespaces))
                                .dsText(.label15).foregroundStyle(DS.textSecondary)
                        }
                        .lineLimit(1).minimumScaleFactor(0.7)
                    }
                } else {
                    Text("No money moved this week").dsText(.label15).foregroundStyle(DS.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, tall ? HomeSlipPaper.pad : DS.Space.s3)
            .frame(minHeight: tall && typeSize <= .xLarge ? HomeWidgetShape.tall : nil)
            .homeWidget(HomeSlipPaper.corner)
            // **WHO IT WAS WITH RIDES THE CORNER (owner, 2026-12-17, canvas
            // "Tapbacks": "transactions is a candidate for it too b/c we use
            // logos on that widget").**
            // Always mounted, so a first face lands rather than appears.
            .homeTapback { HomeDayFaces(faces: net?.faces ?? [], tapback: true) }
        }
        .buttonStyle(PressSpring())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: ([WalletSection.activity.label, net?.words ?? String(localized: "No money moved this week")]
            + (net?.faces.map(\.name) ?? [])).joined(separator: ", ")))
    }

    /// "−$477 today", else the newest day in the last week that came to
    /// something, "+$1,200 Friday"; nil when none did. Whole dollars, as
    /// every figure on Home; masked under Hide balances.
    static func homeDayNet(_ moves: [Thing], now: Date = .now, calendar: Calendar = .current) -> (words: String, money: String, faces: [HomeDayFace])? {
        let today = calendar.startOfDay(for: now)
        guard let floor = calendar.date(byAdding: .day, value: -6, to: today) else { return nil }
        // Through the end of today, as Transactions' head cuts it: a bill
        // or a transfer dated ahead is not money that moved, and its day
        // sorted first ("−$554 Wednesday" for a Wednesday still to come).
        let cut = Spending.endOfDay(now, calendar)
        let week = moves.filter {
            $0.capturedAt >= floor && $0.capturedAt <= cut && !SubscriptionsSource.isBill($0)
        }
        let entries = walletActivityEntries(week)
        let days = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.at) }
        for day in days.keys.sorted(by: >) {
            guard let net = WalletActivityMoney.dayNet(days[day] ?? []), abs(net) >= 0.5 else { continue }
            let money = BalancePrivacy.shared.withheld ? BalancePrivacy.mask
                : (net > 0 ? "+" : "−") + WalletValue.exactMoney(abs(net))
            // Who it was with, only the moves the figure adds; none while
            // balances are hidden.
            let faces = BalancePrivacy.shared.withheld ? [] : HomeDayFace.pick(zip(week, entries)
                .filter { calendar.startOfDay(for: $0.1.at) == day && WalletActivityMoney.signed($0.1) != nil }
                .sorted { $0.1.at > $1.1.at }
                .compactMap { homeDayFace($0.0) })
            return (day == today ? String(localized: "\(money) today")
                : "\(money) \(day.formatted(.dateTime.weekday(.wide)))", money, faces)
        }
        return nil
    }

    /// **FOLLOWING (prd §1969; 2026-12-07, user: "their balance yes that is
    /// what it should say"):** the wallets you follow are mostly your own
    /// elsewhere, so the line says what they hold together, as each last
    /// read. Never in the balance over it. Only while you follow one.
    @ViewBuilder
    var homeFollowingLine: some View {
        let followed = FollowedNews.followed
        if !followed.isEmpty {
            let held = followed.compactMap { wallet.valueSamples(forAddress: $0).last?.usd }
            let words = held.isEmpty ? nil
                : BalancePrivacy.shared.withheld ? BalancePrivacy.mask : WalletValue.exactMoney(held.reduce(0, +))
            // **WHO YOU FOLLOW, BY FACE (owner, 2026-12-17, canvas "Home as
            // a chat"):** the first two wallets' faces, as the Following
            // page draws them; a third cut the name to "Follo…".
            // Since 2b they ride the bubble's corner, a tapback.
            homeActivityLine(WalletSection.following.label, figure: words.map { Text(verbatim: $0) }) {
                // One wallet has no list to choose from: straight to it.
                if followed.count == 1 { homeOpenFollowed(followed[0]) } else { homeOpen(.following) }
            }
            .homeTapback {
                HStack(spacing: HomeWidgetShape.tapbackOverlap) {
                    ForEach(Array(followed.prefix(2)), id: \.self) {
                        WalletFace(address: $0, size: HomeWidgetShape.tapback, circular: true)
                            .clipShape(Circle())
                            .homeTapbackRing()
                    }
                }
                .accessibilityHidden(true)
            }
            .task { FollowedNews.shared.refresh(modelContext) }
        }
    }

    /// **RISKS (2026-12-17, was the door over the balance):** how many are
    /// unseen, in the attention ink; none, grey. Always a bubble (money only,
    /// 2026-12-19): its scans' marks ride its corner, as tapbacks do.
    @ViewBuilder
    var homeRisksLine: some View {
        let risks = homeRisksUnseen
        // The icon's Risks says the same number (`QuickActions`); a plain
        // static, so this read invalidates nothing.
        let _ = { QuickActions.risksNew = risks }()
        homeActivityLine(WalletSection.threats.label,
                         figure: risks > 0 ? Text("\(risks) new") : Text("Nothing new"),
                         short: risks > 0 ? Text("\(risks) new").foregroundStyle(DS.attentionInk)
                             : Text("Nothing new").foregroundStyle(DS.textSecondary),
                         style: risks >= HomeWidgetShape.manyRisks ? .price28 : risks > 0 ? .price20 : .label15) {
            homeOpen(.threats)
        }
        .homeTapback {
            HStack(spacing: HomeWidgetShape.tapbackOverlap) {
                ForEach(["Walletbeat", "ETHBEAT", "Nymis"], id: \.self) {
                    BridgeIcon(name: $0, size: HomeWidgetShape.tapback)
                        .clipShape(Circle())
                        .homeTapbackRing()
                }
            }
            .accessibilityHidden(true)
        }
    }

    // MARK: - Linked and Add

    /// The connected apps Home calls Linked: money Casberi only reads. Not
    /// your own wallets, a name, a person, or a rating.
    static let homeNotLinked: Set<String> = ["Wallet", "ENS", "Tacit", "Safe", "Contacts",
                                             "Walletbeat", "ETHBEAT", "Notes"]

    /// Each linked app and the source its things land under.
    var homeLinkedSources: [(name: String, source: String)] {
        bridges.bridges
            .filter { $0.status != .paused && !Self.homeNotLinked.contains($0.name) }
            .map { ($0.name, SettingsHome.landing(forApp: $0)) }
            .sorted { $0.0.localizedStandardCompare($1.0) == .orderedAscending }
    }

    /// **LINKED (money only, 2026-12-19):** the newest thing any linked app
    /// said, under its app's mark, on to the Linked page.
    @ViewBuilder
    func homeLinkedBubble(_ visible: [Thing]) -> some View {
        let linked = homeLinkedSources
        let sources = Set(linked.map(\.source))
        let now = Date.now
        let newest = visible.lazy
            .filter { $0.isLive && $0.capturedAt <= now && sources.contains($0.source) }
            .max { $0.capturedAt < $1.capturedAt }
        let app = newest.flatMap { thing in linked.first { $0.source == thing.source }?.name } ?? linked.first?.name
        let words: String? = BalancePrivacy.shared.withheld ? app : newest?.title ?? app
        homeActivityLine(String(localized: "Linked"), figure: words.map { Text(verbatim: $0) },
                         style: .label15) {
            homeOpen(.apps)
        }
        .homeTapback {
            if let app {
                BridgeIcon(name: app, size: HomeWidgetShape.tapback)
                    .clipShape(Circle())
                    .homeTapbackRing()
                    .accessibilityHidden(true)
            }
        }
    }

    /// What is not set up yet, in the Add tray's order.
    var homeAddable: [HomeAddItem] {
        var out: [HomeAddItem] = []
        if !bridges.bridges.contains(where: { $0.name == TacitAccount.name && $0.status != .paused }) { out.append(.tacit) }
        if FollowedNews.followed.isEmpty { out.append(.follow) }
        if Watchlist.shared.tokens.isEmpty { out.append(.watch) }
        if homeLinkedSources.isEmpty { out.append(.link) }
        return out
    }

    /// **ONE GREY "ADD" BUBBLE, ON YOUR SIDE (money only, 2026-12-19):** the
    /// widgets' size, no figure; it lists only what is not set up and leaves
    /// once all is.
    @ViewBuilder
    var homeAddBubble: some View {
        if !homeAddable.isEmpty {
            Button {
                DSHaptic.selection()
                feedSheet = .homeAdd
            } label: {
                HStack(spacing: DS.Space.s2) {
                    Image(systemName: "plus").dsGlyph(.body).foregroundStyle(DS.brandInk)
                        .accessibilityHidden(true)
                    Text("Add").dsText(.label15).foregroundStyle(DS.textPrimary)
                }
                .padding(.vertical, DS.Space.s4)
                .homeWidget(yours: true)
            }
            .buttonStyle(PressSpring())
        }
    }

    /// **ROUND-UPS LEFT THE STATEMENT (2026-12-06, user: "it's not really a
    /// monthly statement"):** money you keep is not spending. What you
    /// rounded up this month, "$3.22 Dec", back to $0 on the 1st as Statement
    /// is (owner, 2026-12-16). It says what happened, never what you have:
    /// "$6.20 of $10" counted the app's steps, and a total of all time named
    /// money long spent. Only while they are on.
    var homeRoundUpsLine: some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let month = SpendingReading.shared.roundUpsMonth
        let figure = month < 0.005 ? "$0" : AppleWalletRoom.money(month, "USD")
        let when = Date.now.formatted(.dateTime.month(.wide))
        // **IT WENT PRIVATE, AND THE ROW SAYS SO (user, 2026-12-15: "i do
        // think it is confusing").** A move emptied the count, and "$0.00 of
        // $10" read as money gone. Until you open Round-ups, or the next
        // change lands, it says what moved; the marker circles it once.
        let saved = SpendingReading.shared.roundUpsSaved
            .map { mask == nil ? String(localized: "\(AppleWalletRoom.money($0, "USD")) now private") : String(localized: "Now private") }
        return homeDoorLine(saved == nil ? String(localized: "Rounded up") : WalletSection.roundUps.label,
                            figure: saved != nil ? String(localized: "Now private") : mask ?? figure,
                            circled: .some(mask == nil ? saved : nil),
                            said: saved ?? mask.map { "\(WalletSection.roundUps.label), \($0)" }
                                ?? String(localized: "\(figure) rounded up in \(when)")) {
            homeOpen(.roundUps)
        }
    }

    /// When Statement's figure was spent, after it: "Dec", "this week"
    /// (owner, 2026-12-16: "is it clear that 1252$ is in Dec").
    static func homeStatementWhen(_ window: Spending.Window, now: Date) -> String {
        switch window {
        case .month: now.formatted(.dateTime.month(.abbreviated))
        case .week: String(localized: "this week")
        }
    }

    /// A place's figure on Home: none is "$0", as a token's is.
    static func homeSmallMoney(_ usd: Double) -> String {
        abs(usd) < 0.005 ? "$0" : statementMoney(usd)
    }

    /// A mover drawn by its logo and its change; nil where it has no logo
    /// or no change, so it says its name.
    static func homeWatchInline(_ symbol: String?, _ change: String?) -> (mark: String, words: String)? {
        guard let symbol, let change, AssetMark.hasAsset(symbol) else { return nil }
        return (symbol, change)
    }

    /// The one token the row names: the day's biggest mover, else the first
    /// on the list (unread, it says its name alone).
    static func homeWatchItems(_ tokens: [WatchedToken], _ quotes: [String: WatchlistRules.Quote]) -> [DSHomeFactRow.Item] {
        if let mover = WatchlistRules.biggestMover(tokens, quotes: quotes) {
            return [DSHomeFactRow.Item(id: mover.symbol, name: mover.symbol, change: mover.change.words,
                                       // Grey on Home (2026-12-09, user): green there is
                                       // the balance's, and a green change beside it read
                                       // as tied to it. The sign says up or down; the
                                       // Watchlist page keeps its colours.
                                       ink: DS.textSecondary)]
        }
        guard let first = tokens.first else { return [] }
        let day = (quotes[first.id]?.change).map(WatchlistRules.change)
        return [DSHomeFactRow.Item(id: first.id, name: first.symbol, change: day?.words)]
    }

    /// **HOME'S DOORS, ONE ROW (prd §1850; in bubbles since 2026-12-16):**
    /// Account (or the verb that makes or finishes it) and Risks, each a word (`DSHomeDoor`) at the page title's
    /// rung, leading the page. Risks takes the attention ink and a count
    /// while a finding is unseen. No address (2026-12-07, over §1868).
    ///
    /// **NOTHING IN IT IS CUT (2026-11-28, #563; §1553).** One line while it
    /// fits; at the largest text sizes, a door a line.
    @ViewBuilder
    func homeAccountLine() -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DS.Space.s2) { homeDoors }
            VStack(alignment: .leading, spacing: DS.Space.s2) { homeDoors }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Account (or its verb) and Risks: the doors alone, laid out by the
    /// stack `homeAccountLine` puts them in. Apps left Home (money only).
    @ViewBuilder
    private var homeDoors: some View {
        let yours = YourAccountDemo.shownAddress
        let pending = homeSetupPending
        let risks = homeRisksUnseen
        if !homeBare {
            Button {
                DSHaptic.selection()
                if yours == nil {
                    chrome.moveTray = true
                } else if pending {
                    chrome.moveWalk = true
                    chrome.moveTray = true
                } else {
                    homeOpen(.yourAccount)
                }
            } label: {
                DSHomeDoor(name: yours == nil ? String(localized: "Create account")
                              : pending ? String(localized: "Finish setup") : WalletSection.yourAccount.label,
                           tone: pending ? .attention : .rest)
            }
            .buttonStyle(PressSpring())
            // **RISKS IS ALWAYS HERE (prd §1847, user: "if i dismiss all
            // the 'needs you' items then i can no longer see my privacy
            // score").** Its ask in Needs you leaves once seen; the door
            // stays, and says how many are unseen.
            if !walletAccountSlots.allSatisfy(\.id.isEmpty) {
                Button {
                    ActivitySeen.shared.leavingForPage()
                    homeOpen(.threats)
                } label: {
                    DSHomeDoor(name: WalletSection.threats.label,
                               tone: risks > 0 ? .attention : .rest, count: risks > 0 ? risks : nil)
                }
                .buttonStyle(PressSpring())
            }
        }
    }

    // MARK: - The jumps

    /// The Wallet's moves on Home, as their section says it: Activity
    /// (prd §1857, was "Wallet" under §1812). The rail's Activity page keeps
    /// "Wallet", where Activity is the page itself.
    /// Since 2026-12-06 the group's name is not a door: its Transactions
    /// line is, and that line and its page say one word (prd §2025), so the
    /// group keeps "Activity" and the page is "Transactions".
    static var homeWalletName: String {
        #if targetEnvironment(macCatalyst)
        WalletSection.activity.label
        #else
        String(localized: "Activity")
        #endif
    }

    /// The risks found and not yet seen: Home's ask (prd §1843), the count
    /// Home's Risks card wore.
    var homeRisksUnseen: Int {
        homeHeadShown ? risksUnseen : 0
    }

    /// The Risks page opens on the number Home's door wears.
    var risksUnseen: Int {
        walletLive.flagged.live.filter { !ThreatsSeen.shared.contains($0.id) }.count + knownRisksUnseen
    }
}

/// **MONEY CHANGING PRINTS ON HOME'S SLIP (2026-12-12, over 2026-12-06's
/// falling mark).** Money that arrived, or your own send, comes up into the
/// figure in one pull, as Move's slip feeds a line. What came in stands
/// beside it in green for two seconds, and the first money an account gets
/// leaves a line saying who sent it. No other slip prints for it, and
/// opening the app moves nothing. Reduce Motion: a fade.
/// The head's shape, kept for the next launch's placeholder: how many rows
/// the holdings card stood at.
enum HomeHeadShape {
    static let key = "home.holdingRows.v1"
    private static let most = 8
    static var lines: Int {
        let kept = UserDefaults.standard.data(forKey: key)?.first.map(Int.init)
        return min(max(kept ?? HoldingsAssets.shutRows, 1), most)
    }
    static func remember(_ count: Int) {
        guard count != lines || UserDefaults.standard.data(forKey: key) == nil else { return }
        DefaultsWrite.set(Data([UInt8(min(max(count, 1), most))]), forKey: key)
    }
    private static let figureKey = "home.headFigure.v1"
    /// The balance's shape, every digit a 0: how tall its line will stand.
    static var figure: String {
        UserDefaults.standard.data(forKey: figureKey).flatMap { String(data: $0, encoding: .utf8) } ?? "$000"
    }
    static func remember(figure: String) {
        let shape = String(figure.map { $0.isNumber ? "0" : $0 })
        guard shape != self.figure else { return }
        DefaultsWrite.set(Data(shape.utf8), forKey: figureKey)
    }
    static func bar(width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: height / 2, style: .continuous)
            .fill(DSSkeleton.shape)
            .frame(width: width, height: height)
    }
}

/// The arrival that asked whether to make its money private: set by the head
/// when public Ethereum money lands, read by the row under the card.
@MainActor @Observable
final class HomeMoneyAsk {
    static let shared = HomeMoneyAsk()
    var ask: MoneyArrival?
}

struct HomeArrivalBalance: View {
    let balanceUSD: Double
    /// Private's or Public's sum while that is picked, in the balance's place.
    var side: Double? = nil
    var lens: HoldingsLens = .all
    let mask: String?
    /// The send being checked, when one stands: a new one prints.
    var sendAt: Date? = nil
    /// The balance over its window, oldest first; none draws no line.
    var line: [WalletStore.ValueSample] = []
    /// When it was read, while it is not live.
    var stamp: Text? = nil
    /// What it did today; nil says nothing.
    var change: String? = nil
    /// The point under a finger on the line.
    @State private var scrub: Int?

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrival: MoneyArrival?
    /// The figure before the arrival, until it prints.
    @State private var held: Double?
    @State private var plus: String?
    /// The first money's line, which stays while Home does.
    @State private var firstLine: MoneyArrival?
    /// One more for each arrival printed: the figure's identity.
    @State private var prints = 0
    @Environment(ShellChrome.self) private var chrome

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            HStack(spacing: DS.Space.s2) {
                ZStack(alignment: .leading) {
                    // The whole balance sets the size, so a side or a day
                    // under the finger is drawn at it and nothing under the
                    // figure moves. Hidden too (2026-12-18): the dots stand in
                    // the digits' slot, or a tap that hides them lifts the
                    // card. The slot is the figure's shape, every digit a 0
                    // (monospaced, so the same box), and it is never drawn.
                    Self.sized(Self.shape(figure))
                        .hidden()
                        .overlay(alignment: .leading) {
                            Self.sized(mask ?? WalletValue.exactMoney(scrubbed?.usd ?? side ?? figure))
                                .monospacedDigit()
                                .foregroundStyle(DS.balanceInk)
                                .contentTransition(.numericText())
                        }
                        // A new print: the old figure leaves upward as this
                        // one comes, only when money changed.
                        .id("\(prints)|\(sendAt?.timeIntervalSince1970 ?? 0)")
                        .transition(reduceMotion ? .opacity : .push(from: .bottom))
                }
                // Padded round the clip, or the dollar sign loses its ends.
                .padding(.vertical, DS.Space.s1)
                .clipped()
                // The figure's line height is taller than its digits: the air
                // it leaves is taken back, so the line under it belongs to it.
                .padding(.vertical, -DS.Space.s3)
                .animation(DS.Motion.slip, value: sendAt)
                // **A TAP HIDES IT (owner, 2026-12-18): "if you tap the
                // balance the app enters private mode"**, and a tap while
                // hidden shows it again; Settings' Hide account balances is
                // the same switch (`BalancePrivacy`).
                .contentShape(Rectangle())
                .onTapGesture { BalancePrivacy.shared.toggleByHand() }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(mask == nil ? Text("Hides your balances") : Text("Shows your balances"))
                Spacer(minLength: 0)
            }
            if let plus {
                Text(verbatim: plus)
                    .dsText(.body20)
                    .fontWeight(.medium)
                    .monospacedDigit()
                    .foregroundStyle(DS.confirmInk)
                    .transition(.opacity.combined(with: .offset(y: 6)))
            } else if let scrubbed {
                // The day under the finger, in the change's own place.
                Text(verbatim: scrubbed.at.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .dsText(.label15).foregroundStyle(DS.textSecondary).lineLimit(1)
            } else if let change {
                stamped {
                    Text(verbatim: change)
                        .dsText(.label15).monospacedDigit().foregroundStyle(DS.textSecondary).lineLimit(2)
                        .contentTransition(.numericText())
                }
            } else {
                stampWords
            }
            if line.count > 1 {
                // Each side's own line: one fades as the next comes, never a
                // morph between two records.
                // Air over the line as under it (2026-12-17): it was pressed
                // against the day.
                HomeBalanceLine(points: line, scrub: $scrub, touchable: mask == nil)
                    .padding(.top, DS.Space.s3)
                    .id(lens)
                    .transition(.homeHoldingRows)
            } else if side != nil {
                // Its room, so a pick moves nothing under the balance.
                HomeBalanceLine.room.padding(.top, DS.Space.s3)
            }
            if let first = firstLine {
                HStack(spacing: DS.Space.s2) {
                    AssetMark(name: first.symbol, size: 20)
                    Text(verbatim: Self.firstWords(first))
                        .dsText(.body20)
                        .foregroundStyle(DS.textSecondary)
                        .lineLimit(1)
                }
                .transition(.opacity.combined(with: .offset(y: 8)))
                .accessibilityElement(children: .combine)
            }
        }
        // A new balance asks whether money arrived. What was taken waits in
        // `MoneyArrivalSource.queued` until a show finishes, so a balance
        // view replaced mid-launch (the loading card giving way) never
        // swallows it: the one on screen plays it.
        // Money landing while Home is in front: the figure that was on
        // screen holds until the show rolls it.
        .onChange(of: lens) { _, _ in scrub = nil }
        .onChange(of: balanceUSD) { was, _ in
            guard arrival == nil, mask == nil, MoneyArrivalSource.queued == nil else { return }
            MoneyArrivalSource.queueIfNeeded(context)
            if MoneyArrivalSource.queued != nil { held = was }
        }
        .task(id: Int(balanceUSD)) {
            if mask == nil { HomeHeadShape.remember(figure: WalletValue.exactMoney(balanceUSD)) }
            guard arrival == nil, mask == nil, balanceUSD > 0 else { return }
            MoneyArrivalSource.queueIfNeeded(context)
            guard let a = MoneyArrivalSource.queued else { return }
            await play(a)
            if !Task.isCancelled { MoneyArrivalSource.queued = nil }
        }
    }

    /// What it moved, and across from it when it was read; under it where the
    /// two do not fit, so neither is ever cut.
    @ViewBuilder
    private func stamped<Words: View>(@ViewBuilder _ words: () -> Words) -> some View {
        if stamp == nil {
            words()
        } else {
            let words = words()
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                    words.fixedSize()
                    Spacer(minLength: 0)
                    stampWords.fixedSize()
                }
                VStack(alignment: .leading, spacing: 0) {
                    words
                    stampWords
                }
            }
        }
    }

    @ViewBuilder
    private var stampWords: some View {
        if let stamp {
            stamp.dsText(.label15).foregroundStyle(DS.textSecondary).lineLimit(2).transition(.opacity)
        }
    }

    /// The figure with every digit a 0: its box, without the number. The
    /// mask cannot stand in, because it is shorter than the digits.
    private static func shape(_ usd: Double) -> String {
        String(WalletApprovalExposure.money(usd).map { $0.isNumber ? "0" : $0 })
    }

    private static func sized(_ words: String) -> some View {
        Text(verbatim: words).dsText(.price104).monospacedDigit().lineLimit(1).minimumScaleFactor(0.35)
    }

    private var scrubbed: WalletStore.ValueSample? { scrub.flatMap { line.indices.contains($0) ? line[$0] : nil } }

    /// What the balance draws: before a queued arrival prints, the figure as
    /// it stood, so it never jumps first.
    private var figure: Double {
        if let held { return held }
        if arrival == nil, plus == nil, let q = MoneyArrivalSource.queued {
            return max(0, balanceUSD - q.usd)
        }
        return balanceUSD
    }

    /// "Your first money · 120 USDC from ana.eth" in its parts.
    static func firstWords(_ a: MoneyArrival) -> String {
        let figure = MoneyArrival.plus(a.usd).dropFirst()
        if let from = a.from, !from.isEmpty {
            return String(localized: "Your first money, \(String(figure)) from \(from)")
        }
        return String(localized: "Your first money, \(String(figure))")
    }

    private func play(_ a: MoneyArrival) async {
        NSLog("[Casberi] arrival: play %@ %.2f first=%d", a.symbol, a.usd, a.first ? 1 : 0)
        // Home settles first: the print is seen, never mid-scroll.
        if held == nil { held = max(0, balanceUSD - a.usd) }
        arrival = a
        try? await Task.sleep(for: .milliseconds(600))
        guard !Task.isCancelled else { return }
        AccessibilityNotification.Announcement(String(localized: "\(MoneyArrival.plus(a.usd)) arrived")).post()
        DSHaptic.selection()
        withAnimation(DS.Motion.slip) {
            held = nil
            prints += 1
            plus = MoneyArrival.plus(a.usd)
            if a.first { firstLine = a }
            // Ethereum alone: no private place takes a token on another network.
            if a.network == "Ethereum", MoveSentence.takesPrivately(a.symbol.uppercased()),
               YourAccountDemo.shownAddress != nil { HomeMoneyAsk.shared.ask = a }
        }
        try? await Task.sleep(for: .seconds(2))
        withAnimation(DS.Motion.fade) { plus = nil }
        arrival = nil
    }
}

/// Transactions' figure in its square: the money large, the day under it
/// ("today", "Tuesday"), whichever side of it the language says the day.
private struct HomeLeadFigure: View {
    let words: String
    let money: String

    var body: some View {
        let day = words.replacingOccurrences(of: money, with: "").trimmingCharacters(in: .whitespaces)
        VStack(alignment: .leading, spacing: 0) {
            // Semibold, the weight of the places' figures: the balance is the
            // one heavy number on Home (owner, 2026-12-15).
            Text(verbatim: money).dsText(.price40).fontWeight(.semibold).monospacedDigit()
                .foregroundStyle(DS.textPrimary).lineLimit(1).minimumScaleFactor(0.45)
                // The sign's ink starts 4pt inside its own advance, so "−$477"
                // stood right of the name over it (2026-12-15).
                .padding(.leading, "−+".contains(money.prefix(1)) ? -DS.Space.s1 : 0)
                .homeFigureCircle(words, air: 0)
            if !day.isEmpty {
                Text(verbatim: day).dsText(.label15).foregroundStyle(DS.textSecondary).lineLimit(1)
            }
        }
    }
}

extension EnvironmentValues {
    /// A widget that takes the whole row: its name and figure stand across.
    @Entry var homeWidgetWide = false
    /// **THE POINT SAYS WHOSE IT IS (owner, 2026-12-17: "the point could be
    /// on the right side on one or two of them").** Round-ups, Statement and
    /// Following are what you did or chose, so they point right, as your
    /// words do; Transactions, Risks and Watchlist are told to you. By what
    /// it is, never by its column: a widget keeps its point as others come
    /// and go.
    @Entry var homeWidgetYours = false
}

/// **HOME'S PLACES ARE WIDGETS (owner, 2026-12-16, canvas "Casberi, pushed
/// further", 8: "the thing i love about these widgets is that now its more
/// apparent they are tappable").** Each its own card, pressed whole. Since
/// 2b (2026-12-17) they stand in two columns, Transactions leading the wide
/// one, and Statement is a line over both.
enum HomeWidgetShape {
    static let gap: CGFloat = HomeSlipPaper.near
    static let side: CGFloat = DS.Space.s4
    static let corner: CGFloat = 24
    /// Transactions with today's money: its figure, its day and the air for
    /// the marks on its corner.
    static let tall: CGFloat = 118
    static let wide: CGFloat = 56
    /// How much lower the narrow column starts beside a tall Transactions.
    static let stagger: CGFloat = 30
    /// The wide column's share of the row.
    static let lead: CGFloat = 0.58
    /// A corner mark: a row's face and a third (owner, 2026-12-17: "we
    /// should also build the tap backs bigger … we have room for it").
    static let tapback: CGFloat = DS.Face.ledger
    /// Corner marks overlap as a tapback's do.
    static let tapbackOverlap: CGFloat = -13
    /// How much of a corner mark stands above its bubble.
    static let tapbackRise: CGFloat = 0.68
    /// From this many unseen, Risks' count stands a rung larger.
    static let manyRisks = 5

    /// Pure: which places stand in the wide column and which in the narrow
    /// one. Transactions leads the wide one, then Round-ups and Risks, where
    /// Move never covers it; Following leads the narrow one with the
    /// Watchlist under it, so both stand on the first screen (owner,
    /// 2026-12-19). **Nothing takes the whole row (owner, 2026-12-17):** a
    /// full-width bar is the least bubble-like shape.
    static func columns(_ shown: [WalletSection]) -> (lead: [WalletSection], side: [WalletSection]) {
        let has = Set(shown)
        var lead: [WalletSection] = [.activity]
        var side: [WalletSection] = []
        if has.contains(.roundUps) { lead.append(.roundUps) }
        if has.contains(.threats) { lead.append(.threats) }
        if has.contains(.following) { side.append(.following) }
        if has.contains(.watchlist) { side.append(.watchlist) }
        if has.contains(.apps) { side.append(.apps) }
        return (lead, side)
    }
}

/// Home's two columns: the first view takes `HomeWidgetShape.lead` of the
/// width, the second the rest, each as tall as it needs.
struct HomeColumns: Layout {
    var gap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 360
        let (a, b) = widths(width)
        let heights = zip(subviews, [a, b]).map { $0.sizeThatFits(.init(width: $1, height: nil)).height }
        return CGSize(width: width, height: heights.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (a, b) = widths(bounds.width)
        for (i, view) in subviews.prefix(2).enumerated() {
            let w = i == 0 ? a : b
            let h = view.sizeThatFits(.init(width: w, height: nil)).height
            view.place(at: CGPoint(x: bounds.minX + (i == 0 ? 0 : a + gap), y: bounds.minY),
                       proposal: .init(width: w, height: h))
        }
    }

    private func widths(_ width: CGFloat) -> (CGFloat, CGFloat) {
        let a = ((width - gap) * HomeWidgetShape.lead).rounded()
        return (a, width - gap - a)
    }
}

extension View {
    /// **WHOSE IT IS RIDES THE CORNER (owner, 2026-12-17, canvas
    /// "Tapbacks").** Marks centred on the bubble's top edge, in from its
    /// trailing end, as a reaction sits on a message.
    func homeTapback<Marks: View>(@ViewBuilder _ marks: () -> Marks) -> some View {
        overlay(alignment: .topTrailing) {
            marks()
                .padding(.trailing, HomeWidgetShape.side)
                // Two thirds above the edge, so the name under it stays clear.
                .alignmentGuide(.top) { $0.height * HomeWidgetShape.tapbackRise }
        }
    }

    /// A ring of the page's ground round a corner mark, so overlapping
    /// marks and the bubble's edge read apart.
    func homeTapbackRing() -> some View {
        background(Circle().fill(DS.page).padding(-2.5))
    }

    /// A place's card, filling the room it is given.
    func homeWidget(_ corner: CGFloat = HomeWidgetShape.corner, yours: Bool = false) -> some View {
        let shape = yours ? DSBubble.reply(corner) : DSBubble.told(corner)
        return padding(.horizontal, HomeWidgetShape.side)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(yours ? DSBubble.step : HomeSlipPaper.fill, in: shape)
            .contentShape(shape)
    }
}

/// A widget's two words: the name over its figure, or across from it where
/// it has the whole row and they fit.
private struct HomeWidgetWords<Name: View, Figure: View>: View {
    @Environment(\.homeWidgetWide) private var wide
    @Environment(\.homeWidgetYours) private var yours
    /// What else the figure can say across a whole row.
    var extras = 0
    /// What it is about, by its mark, at the trailing edge: where it names
    /// one thing. Across a whole row naming several, none.
    var mark: AnyView? = nil
    @ViewBuilder let name: Name
    /// What it can say across a whole row, and whether its mark stands.
    @ViewBuilder let figure: (Int, Bool) -> Figure

    var body: some View {
        Group {
            if wide && (mark == nil || extras > 0) {
                ViewThatFits(in: .horizontal) {
                    // Spelled out: a `ForEach` here is one candidate.
                    if extras > 2 { across(3) }
                    if extras > 1 { across(2) }
                    if extras > 0 { across(1) }
                    across(0)
                    stacked(false)
                }
                .padding(.vertical, DS.Space.s2)
                .frame(minHeight: HomeWidgetShape.wide)
            } else if let mark {
                HStack(spacing: DS.Space.s2) {
                    stacked(true).frame(maxWidth: .infinity, alignment: .leading)
                    mark.fixedSize()
                }
                .padding(.vertical, DS.Space.s3)
            } else {
                stacked(false).padding(.vertical, DS.Space.s3)
            }
        }
        .homeWidget(yours: yours)
    }

    private func across(_ extras: Int) -> some View {
        HStack(spacing: 0) {
            name.fixedSize()
            Spacer(minLength: DS.Space.s3)
            figure(extras, false).fixedSize()
        }
    }

    private func stacked(_ marked: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) { name; figure(0, marked) }
    }
}

