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
        chrome.openWalletPage(section, fromActivity: nil, keepingScope: true)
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
            if !homeBare || !panel {
                homeAccountLine(apps: homePlated || !panel, bare: homeBare)
                    .listRowInsets(.init(top: Self.homeLinesGap, leading: DSRoomChassis.rowInset,
                                         bottom: 0, trailing: DSRoomChassis.rowInset))
                    .feedRowBackground()
                    .listRowSeparator(.hidden)
            }
            homeMoneyCard
                // The card's words stand in the rows' column (§763): its
                // edge is the column less its own padding. The lines under
                // it stand a group's gap below the balance.
                .listRowInsets(.init(top: homeBare ? DS.Space.s2 : DS.Space.s4, leading: DSRoomChassis.rowInset - DS.Space.s3,
                                     bottom: Self.homeGroupGap,
                                     trailing: (homeBare ? DSRoomChassis.rowInset : HomeSlipPaper.lineTrailing) - DS.Space.s3))
                // The head of the slip; a first run has no lines to print.
                .modifier(HomeCardGround(bare: homeBare))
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
            // Apps is a chip here once its panel has left the page's foot
            // (prd §1848), so it stands even before the account does.
            // **PUBLIC, THEN PRIVATE, AS HOLDINGS HAS THEM (prd §1858).**
            if homePlated && !homeBare { homeHoldingRows() }
            // While the first read is out the lines hold their places, so
            // nothing under them moves when the figures land.
            else if homeReadingHead && !homeBare {
                homeSidePlaceholder
            }
            // **ACTIVITY IS THE HEAD'S THIRD GROUP (2026-12-06, user: "it
            // still needs its own section so it's clear its different than
            // private").** Its doors left the feed's panel: the panel is
            // what is new, the head is your money.
            if !homeBare {
                // The lines stand clear of the feed's panel (prd §1868), and
                // that air carries the head's status line.
                // The slip's foot: a reading that is behind says so here
                // (user, 2026-12-12: "i don't know about positives"), then
                // the card's rounded foot.
                // A stack, so a live balance's empty line still has its row:
                // without one the card has no foot.
                VStack(spacing: DS.Space.s1) {
                    if let sending = homeSendLine {
                        homeSendText(sending)
                            .transition(reduceMotion ? .opacity : .push(from: .bottom))
                    }
                    homeStatusLine
                }
                    .clipped()
                    .animation(DS.Motion.slip, value: homeSendLine?.at)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, DS.Space.s2)
                    // At least the corner's own height, or the line above
                    // ends in a step where the curve was cut.
                    .frame(minHeight: HomeSlipPaper.corner, alignment: .top)
                    .padding(.bottom, HomeSlipPaper.gap)
                    .padding(.leading, DSRoomChassis.rowInset)
                    .padding(.trailing, HomeSlipPaper.lineTrailing)
                    .listRowInsets(EdgeInsets())
                    .homeSlipRow(.foot)
                    .listRowSeparator(.hidden)
                    .accessibilityHidden(homeSendLine == nil)
                // **THE FIVE PLACES LEFT THE SLIP (owner, 2026-12-14, canvas
                // "Home as a collage", 1: "lets ship 1 … but make the values
                // gray").** The slip holds what adds up; the places that do
                // not stand under it in their own bubble, on the other side:
                // a name, the grey figure, the chevron.
                homeActivityRows(visible)
            }
            // What is new stands on its panel from here down (prd §1858).
            if !homeBare {
                HomePanelCap()
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        }
    }

    private func homeSendText(_ sending: OwnSendPending.Note) -> some View {
        Group {
            if sending.feeOnly {
                Text("After a fee of \(Text(verbatim: WalletValue.payment(sending.usd))) · checking")
            } else {
                Text("After your send of \(Text(verbatim: WalletValue.payment(sending.usd))) · checking")
            }
        }
        .dsText(.subhead12).foregroundStyle(DS.textSecondary)
        .lineLimit(2).multilineTextAlignment(.center)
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

    /// The sides' places while the read is out, as many as stood last time.
    private var homeSidePlaceholder: some View {
        HStack(alignment: .top, spacing: DS.Space.s3) {
            ForEach(0..<max(1, HomeHeadShape.lines), id: \.self) { _ in
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    HomeHeadShape.bar(width: 44, height: 10)
                    HomeHeadShape.bar(width: 64, height: 16)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        // As tall as a side's two lines, so the money landing moves nothing.
        .dsTapTarget()
        .modifier(HomeSideLinePitch())
        .listRowInsets(.init(top: 0, leading: DSRoomChassis.rowInset, bottom: 0, trailing: HomeSlipPaper.lineTrailing))
        .homeSlipRow()
        .listRowSeparator(.hidden)
        .accessibilityHidden(true)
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

    @ViewBuilder
    private var homeMoneyStack: some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            if let shown = portfolioShown, shown.totalUSD > 0 {
                let day = Self.homeDay(homeDayChange(shown))
                // Your own send, taken off until the read shows it
                // (`OwnSendPending`): on your whole Wallet only.
                let sending = homeSendNote
                let checking = sending.flatMap { OwnSendPending.shown(read: homeBalanceUSD(shown), note: $0, now: .now) }
                Button {
                    FigureFlight.shared.leave("home.balance", words: WalletValue.exactMoney(checking ?? homeBalanceUSD(shown)))
                    homeOpen(.holdings)
                } label: {
                    // Whole dollars, as the rows under it (prd §1930):
                    // "$3,151", never "$3K", so the sides add up to it.
                    // Money that arrived drops into it (`HomeArrivalBalance`).
                    HomeArrivalBalance(balanceUSD: checking ?? homeBalanceUSD(shown), mask: mask,
                                       sendAt: sending?.at) {
                        // The day beside the balance; a last reading says
                        // when it was read (§825, §1593).
                        // The Wallet tile's own phrase (`WalletFeedTiles`).
                        // It was read off `WalletIngest.subline` and tested
                        // for a prefix that line never has ("$3.2K · as of
                        // 5m ago"), so from 2026-11-16 to 2026-12-08 an old
                        // balance stood here as a live one.
                        // A private place on an old reading dates it too,
                        // the oldest of them (spec 2026-12-10 item 5).
                        // **THE STAMP IS THE HEAD'S STATUS LINE NOW** (canvas
                        // "Bubbles: refine and delight", 1): a dated balance
                        // says when under the money (`homeStatusLine`), and
                        // nothing claims "today" beside it.
                        if homeStatus != nil {
                            EmptyView()
                        } else if let day {
                            // The pill says what it measures (prd §1862); the
                            // whose word beside it is Holdings' alone.
                            // Grey (owner, 2026-12-14, canvas "Home as a
                            // chat", E): the balance is the one green thing
                            // on Home (`DS.balanceInk`); the sign says which way.
                            Text("\(day) today")
                                .dsText(.body17).fontWeight(.medium).monospacedDigit()
                                .foregroundStyle(DS.textSecondary).lineLimit(1)
                                .contentTransition(.numericText())
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .accessibilityHint(Text("Opens \(WalletSection.holdings.label)"))
                homeUncountedLine
                // **PROVEN, ON HOME (spec item 11).** Move and Holdings said
                // where Ethereum could not prove a balance; Home drew the
                // total as if all of it were. Amber where it disagreed, grey
                // where the check could not run; Holdings names the rows.
                // Each a door to Holdings, as the balance is (spec 2026-12-10
                // item 39): the rows it speaks of are there.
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
                        .dsText(.subhead12).foregroundStyle(DS.textSecondary).lineLimit(2)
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
                    Image(systemName: "chevron.right").dsGlyph(.tick, weight: .bold)
                    Spacer(minLength: 0)
                }
                .hidden()
                .overlay {
                    HStack(spacing: DS.Space.s2) {
                        HomeHeadShape.bar(width: 150, height: 30)
                        Spacer(minLength: DS.Space.s2)
                        Text(verbatim: words)
                            .dsText(.subhead12).foregroundStyle(DS.textSecondary)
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

    /// The balance at zero, a door to Holdings: private money counts (a new
    /// account can be paid privately first); no day beside it, since
    /// nothing has moved (§83).
    func homeZeroBalance(mask: String?) -> some View {
        let hidden = walletShowsPrivatePlaces ? homePrivatePlaces.reduce(0) { $0 + ($1.usd ?? 0) } : 0
        return Button { homeOpen(.holdings) } label: {
            HStack(spacing: DS.Space.s2) {
                Text(verbatim: mask ?? WalletValue.exactMoney(hidden))
                    .dsText(.price104)
                    .monospacedDigit()
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.35)
                Image(systemName: "chevron.right")
                    .dsGlyph(.tick, weight: .bold)
                    .foregroundStyle(DS.textSecondary)
                    .accessibilityHidden(true)
                Spacer(minLength: DS.Space.s2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityHint(Text("Opens \(WalletSection.holdings.label)"))
    }

    /// Nothing to read and no money: the head stands on the page at $0
    /// (`homeMoneyStack`'s last branch), never in the start's well.
    var homeEmptyZero: Bool {
        !homePlated && !homeReadingHead && !walletAccountSlots.allSatisfy(\.id.isEmpty)
            && !(walletOnlyYourEmptyAccount || homeNewHere)
    }

    /// **AND WHAT IS HAPPENING NOW (2026-12-08):** while a read is out the
    /// line says so, and names Tor while its circuit is still being built,
    /// as Move does; an old figure never just sat there. Two lines at large
    /// text, so the reason is never cut (spec 2026-12-10 item 40).
    func homeStampLine(_ asOf: Date, readingNow: Bool) -> some View {
        let ago = AccountPageShape.ago(asOf)
        return (!readingNow ? Text("as of \(AccountPageShape.ago(asOf))")
                : Self.homeTorStarting ? Text("as of \(ago) · connecting to Tor")
                : Text("as of \(ago) · reading now"))
            .dsText(.subhead12).foregroundStyle(DS.textSecondary)
            .lineLimit(2).multilineTextAlignment(.center)
    }

    /// When the balance was read, while it is not live, and whether a read
    /// is out: the stamp's facts (§825, §1593), nil for a live balance.
    var homeStatus: (asOf: Date, reading: Bool)? {
        guard let shown = portfolioShown, shown.totalUSD > 0 else { return nil }
        let stale = homePrivateStale
        if let asOf = shown.asOf {
            let older = stale?.readAt.map { $0 < asOf } ?? false
            return (older ? stale?.readAt ?? asOf : asOf,
                    holdingsReads > 0 || (older && stale?.reading == true))
        }
        if let stale, let asOf = stale.readAt { return (asOf, stale.reading) }
        return nil
    }

    /// **A STATUS LINE BETWEEN THE MONEY AND THE BUBBLES (owner, 2026-12-10,
    /// canvas "Bubbles: refine and delight", 1).** A thread prints its time
    /// between messages, centred and grey; Home prints when its balance was
    /// read there, in the air that already stood above the feed, so nothing
    /// moves when it comes or goes. It replaces the stamp that stood beside
    /// the balance ("as of 1d ago" in Private's row). A live balance prints
    /// nothing.
    @ViewBuilder
    var homeStatusLine: some View {
        if let status = homeStatus {
            homeStampLine(status.asOf, readingNow: status.reading)
                .transition(.opacity)
        }
    }

    /// Tor's circuit is still being built.
    static var homeTorStarting: Bool { if case .connecting = TorStatus.shared.state { true } else { false } }

    /// The balance's stamp: the public reading's, or an older private
    /// place's past its interval; nil while both are live.
    static func homeStamp(public: Date?, private: Date?) -> Date? {
        [`public`, `private`].compactMap { $0 }.min()
    }

    /// The private places Home counts, while it shows them.
    var homeShownPrivatePlaces: [HomePlace] { walletShowsPrivatePlaces ? homePrivatePlaces : [] }

    /// The private place on the oldest reading past its interval.
    var homePrivateStale: HomePlace? {
        homeShownPrivatePlaces.compactMap { place in place.stale().map { (place, $0) } }
            .min { $0.1 < $1.1 }?.0
    }

    /// **NEVER A SMALLER TOTAL WITH NO WORD (spec 2026-12-10 item 4).** A
    /// private place with no figure yet (a price not read, Tacit past its
    /// three days) adds nothing to the balance; this line names it.
    @ViewBuilder
    var homeUncountedLine: some View {
        let names = homeShownPrivatePlaces.filter { $0.usd == nil }.map(\.name)
        if !names.isEmpty {
            homeBalanceNote(Text("Not counted: \(names.formatted(.list(type: .and)))"), ink: DS.textSecondary)
        }
    }

    /// A line under the balance about it: a door to Holdings, as the
    /// balance is, its words never cut (spec 2026-12-10 items 39, 40).
    func homeBalanceNote(_ words: Text, ink: Color) -> some View {
        Button { homeOpen(.holdings) } label: {
            words.dsText(.subhead12).foregroundStyle(ink).lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityHint(Text("Opens \(WalletSection.holdings.label)"))
    }

    /// The day's move of what Home shows, as a fraction: its five biggest
    /// and the rest as Other, as the pill reads it. One rule for the pill
    /// and the Wallet tile (prd §1881).
    func homeDayChange(_ shown: WalletPortfolio) -> Double? {
        let worth = shown.foldingPrivate(walletPrivateByToken).sectionWorth(appsApart: walletOnAll)
        let moves = walletHoldingMoves
        return HoldingMoves.dayChange(Self.homeDayCells(worth).map {
            (usd: $0.value, move: $0.key == HoldingsTreemapLayout.otherID ? nil : moves[HoldingMoves.key($0.key)])
        })
    }

    /// **ALL'S AND PRIVATE'S LINES ARE HOME'S FIGURES (prd §2048).** Offered
    /// where the Wallet tile's are, so the scope is the same: your money,
    /// never a followed wallet's or an app's. A live reading only (a dated
    /// one would be an old figure under a new time), only while private
    /// places are shown (without them All is Public, whose line the wallets
    /// already keep), and only when every private place is priced: an
    /// unpriced one sums as nothing and would draw a dip. Hide balances does
    /// not stop it; the line is kept, never shown.
    func offerHomeSides(_ figures: WidgetWalletHome?) {
        guard let figures, figures.asOf == .distantFuture, walletShowsPrivatePlaces,
              homePrivatePlaces.allSatisfy({ $0.usd != nil }) else { return }
        let (pub, priv) = homeSides
        // All's line is the balance's: apps' money rides the public side.
        wallet.offerSides(publicUSD: pub + homeAppsUSD, privateUSD: priv)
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

    /// The day pill reads the map's five biggest and the rest as Other, as
    /// it did under the band (§1843).
    static func homeDayCells(_ worth: [String: Double]) -> [(key: String, value: Double)] {
        let sorted = worth.filter { $0.value > 0 }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
        let rest = sorted.dropFirst(5).reduce(0) { $0 + $1.value }
        return Array(sorted.prefix(5)) + (rest > 0 ? [(key: HoldingsTreemapLayout.otherID, value: rest)] : [])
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

    /// **TWO GROUPS, NOT THREE STRIPS (prd §1850, over §1846).** The doors
    /// stand right under the watchlist, the foot of the money over them;
    /// the break is above the circles, which are the feed's. Needs you under
    /// the circles takes `s6` (`ActivityWord`'s tight top).
    static let homeLinesGap: CGFloat = DS.Space.s2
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
                    Text(verbatim: lit.label).dsText(.body17)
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

    /// **PUBLIC BY NETWORK, PRIVATE BY PLACE (prd §1929, amending §1858's
    /// two tokens a side; user, 2026-11-20: "maybe we don't show largest
    /// holding and we just show per network", "for them don't have
    /// subtext").** Under the balance: each side's name and total, then one
    /// row per place with everything there, so the rows add up to the side
    /// and the sides to the balance. Public: each network holding something
    /// (what no network names is "Other"). Private: Privacy Pools, Railgun
    /// and Aztec wherever you can have them, $0 in grey when empty. No line
    /// under a row: the tokens are Holdings', behind the balance.
    @ViewBuilder
    func homeHoldingRows() -> some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        // Holdings' Public, never the balance less Private (prd §1862).
        let open = walletPublicUSD
        // A new account's networks stand at $0, A–Z (prd §2027).
        let networks = open < 0.01
            ? (homeZero ? YourAccountOp.networks.filter { !$0.isTest }.map(\.name).sorted().map { HomePlace(id: $0, name: $0, usd: 0) } : [])
            : homePublicPlaces()
        // Public is its networks' sum, as Private is its places' (prd §1930).
        let publicUSD = networks.reduce(0) { $0 + ($1.usd ?? 0) }
        let places = walletShowsPrivatePlaces ? homePrivatePlaces : []
        // **THE ROWS ADD UP (prd §1929):** every figure here is whole dollars
        // ("$1,250", never "$1K"), so the sums can be checked by eye. Private
        // is its places' sum, the
        // money Holdings counts (what is still being checked included), never
        // capped at the balance.
        let hidden = places.reduce(0) { $0 + ($1.usd ?? 0) }
        // **ONE LINE A SIDE (2026-12-06, user: "we could get away with one
        // line for public and one for private"):** the networks and places
        // are Holdings', one tap away on that side's own view, so the feed
        // reaches the first screen. Each line is a door, at the size of the
        // Activity group's name under it.
        // **PRIVATE FIRST, IN EVERY LIST (user, 2026-12-08).**
        // The place on the oldest reading past its interval says when (spec
        // 2026-12-10 item 5); the balance's stamp folds it in.
        let stale = places.compactMap { place in place.stale().map { (place.name, $0) } }.min { $0.1 < $1.1 }
        // The balance's third part (user, 2026-12-05): what apps hold for
        // you, each app its sum, so the sections still add up to it.
        let apps = homeApps
        let sides = (places.isEmpty ? [] : [HomeSide(name: String(localized: "Private"), figure: mask ?? WalletValue.exactMoney(hidden), lens: .privately)])
            + (networks.isEmpty ? [] : [HomeSide(name: String(localized: "Public"), figure: mask ?? WalletValue.exactMoney(publicUSD), lens: .publicly)])
            + (apps.isEmpty ? [] : [HomeSide(name: WalletSection.apps.label, figure: mask ?? WalletValue.exactMoney(homeAppsUSD), lens: nil)])
        if !sides.isEmpty {
            homeSidesRow(sides, note: stale.map { String(localized: "\($0.0) · as of \(AccountPageShape.ago($0.1))") })
                // Home reads the private places' prices itself, as Holdings
                // does: a place whose price never came drew $0 (prd §1929).
                .task(id: places.isEmpty) {
                    guard !places.isEmpty else { return }
                    await PrivateMoneyStore.shared.readPrices()
                    await RailgunHoldings.shared.refresh()
                    _ = await AztecAccountStore.shared.walletHolding()
                }
                // What Aave holds for you is Public's too (prd §1929): read
                // here, as Holdings does, so Home's figure counts it.
                .task(id: networks.isEmpty) {
                    guard !networks.isEmpty, AaveLend.on, let account = YourAccountDemo.shownAddress else { return }
                    await LendMove.holdings.read(account: account)
                }
        }
        // How many lines stood, for the next launch's placeholder.
        let lines = sides.count
        Color.clear.frame(height: 0)
            .listRowInsets(EdgeInsets())
            .homeSlipRow()
            .listRowSeparator(.hidden)
            .accessibilityHidden(true)
            .task(id: lines) { HomeHeadShape.remember(lines) }
    }

    /// One part of the balance: what you have in private, in public, linked.
    struct HomeSide: Identifiable {
        let name: String
        let figure: String
        /// Holdings on this view; nil is Linked, which opens its own list.
        let lens: HoldingsLens?
        var id: String { name }
    }

    /// **THE SIDES STAND BESIDE EACH OTHER (owner, 2026-12-14, canvas "Home"),
    /// over three lines since 2026-12-06.** Most people have two, so three
    /// stacked lines spent the card's height on a list of two. Each is a
    /// small grey name over its figure, and a door to Holdings on that
    /// view; Linked opens its own list. At the accessibility sizes they
    /// stack, a line each.
    private func homeSidesRow(_ sides: [HomeSide], note: String?) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            if typeSize.isAccessibilitySize {
                ForEach(sides) { side in homeSide(side, note: note) }
            } else {
                HStack(alignment: .top, spacing: DS.Space.s3) {
                    ForEach(sides) { side in homeSide(side, note: note) }
                }
            }
            if let note {
                Text(verbatim: note).dsText(.subhead12).foregroundStyle(DS.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .listRowInsets(.init(top: 0, leading: DSRoomChassis.rowInset, bottom: 0, trailing: HomeSlipPaper.lineTrailing))
        .homeSlipRow()
        .listRowSeparator(.hidden)
    }

    private func homeSide(_ side: HomeSide, note: String?) -> some View {
        Button {
            DSHaptic.selection()
            FigureFlight.shared.leave("home." + side.name, words: side.figure)
            if let lens = side.lens {
                homeOpen(.holdings)
                if walletHoldingsLensOn { HoldingsFold.shared.pick(lens) }
            } else {
                homeOpen(.apps)
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: DS.Space.s1) {
                    Text(verbatim: side.name).dsText(.fact15).lineLimit(1)
                    homePlaceChevron
                }
                .foregroundStyle(DS.textSecondary)
                // Money is never cut: a long figure steps down whole.
                Text(verbatim: side.figure).dsText(.heading20).monospacedDigit()
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .figurePlace("home." + side.name, figure: side.figure)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .dsTapTarget()
        }
        .buttonStyle(RowPress())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: ([side.name, side.figure] + (side.lens == .privately ? [note].compactMap { $0 } : [])).joined(separator: ", ")))
    }

    /// The gap between the balance and the lines under it.
    static let homeGroupGap: CGFloat = DS.Space.s3
    /// **EIGHT LINES, ONE PITCH (2026-12-07, user: "single space", "i don't
    /// want extra space between accounts and activity either").** Public,
    /// Private, Linked and the five doors under them stand flush at this
    /// pitch, one block; a gap between two of them "looks like an error".
    static let homeSideLinePitch: CGFloat = 34

    // MARK: - Activity, the head's third group

    /// **THE FIVE DOORS ARE THE SIDES' LINES (2026-12-07, over 2026-12-06's
    /// "Activity" group; user: "should they each be the size of the title
    /// and don't have 'activity'").** No name over them; the 2026-12-14 note
    /// below replaced how each one draws. The order is what your
    /// money did, then what you watch: Transactions, Statement, Round-ups
    /// while they are on, Watchlist, Following while you follow a wallet.
    ///
    /// **OFF THE SLIP (owner, 2026-12-14).** A `body17` name, the figure
    /// grey: the slip keeps what adds up, and the places read apart from it
    /// at a glance, in a bubble of their own.
    @ViewBuilder
    func homeActivityRows(_ visible: [Thing]) -> some View {
        // One row, the five in one column, each its own button.
        VStack(spacing: 0) {
            homeTransactionsLead(visible)
            homeStatementLine
            if RoundUps.setting.on { homeRoundUpsLine }
            homeWatchLine
            homeFollowingLine
        }
        .padding(.horizontal, DS.Space.s4)
        .padding(.vertical, DS.Space.s2)
        // **THE PLACES ANSWER THE BALANCE (owner, 2026-12-14, canvas "Home as
        // a chat", I: "we could put the five places into a 'reply' chat
        // bubble").** Turned down earlier that day, when nothing else on the
        // page had two sides; now the feed's sections take turns too.
        // The feed's own grey (2026-12-15): the light grey is a chip's and
        // Move's, what you press; this is read.
        .background(DSBubble.news, in: DSBubble.reply(HomeSlipPaper.corner))
        .environment(\.dsThreadTrailing, false)
        .bubbleArrives(1, from: DSBubble.dealt)
        .environment(\.dsThreadTrailing, true)
        .padding(.bottom, DS.Space.s4)
        // A finished move lands Home here (`chrome.feedJump`), where
        // Transactions names it.
        .id(Self.scrollAnchor(Self.homeWalletName))
        .listRowInsets(.init(top: 0, leading: HomeSlipPaper.margin + HomeSlipPaper.short,
                             bottom: 0, trailing: HomeSlipPaper.margin))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    /// One of the places: a white name, dots, a grey figure, the chevron.
    private func homeActivityLine(_ name: String, flies: (figure: String, words: String)? = nil, figure: Text?,
                                  circled: String?? = nil, action: @escaping () -> Void) -> some View {
        Button {
            DSHaptic.selection()
            ActivitySeen.shared.leavingForPage()
            if let flies { FigureFlight.shared.leave("home." + name, words: flies.words) }
            action()
        } label: {
            // One line while it fits, as the balance's lines; at
            // the largest sizes the figure goes under its name (§1553:
            // nothing on Home is cut).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Space.s2) {
                    Text(verbatim: name).dsText(.body17).fontWeight(.medium).foregroundStyle(DS.textPrimary)
                        .lineLimit(1).fixedSize()
                    Spacer(minLength: DS.Space.s2)
                    if let figure {
                        figure.dsText(.body17).monospacedDigit().foregroundStyle(DS.textSecondary)
                            .lineLimit(1).fixedSize()
                            .figurePlace("home." + name, figure: flies?.figure, words: flies?.words, ink: DS.textSecondary)
                            .modifier(HomeSavedCircle(words: circled))
                    }
                    homePlaceChevron
                }
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text(verbatim: name).dsText(.body17).fontWeight(.medium).foregroundStyle(DS.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: DS.Space.s2) {
                        if let figure {
                            figure.dsText(.body17).monospacedDigit().foregroundStyle(DS.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        homePlaceChevron
                    }
                }
                .padding(.vertical, DS.Space.s1)
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            }
            .modifier(HomeSideLinePitch())
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
    }

    private var homePlaceChevron: some View {
        Image(systemName: "chevron.right")
            .dsGlyph(.tick, weight: .bold)
            .foregroundStyle(DS.textSecondary)
            .accessibilityHidden(true)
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
                         } ?? Text("Watch a token").foregroundStyle(DS.pickInk)) {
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
        homeActivityLine(WalletSection.spending.label,
                         flies: spent && mask == nil
                             ? (Self.statementMoney(Self.statementSpent(reading.page)),
                                Self.statementSpentWords(reading.page, window: reading.window, mask: nil)) : nil,
                         figure: spent ? Text(verbatim: Self.statementSpentWords(reading.page, window: reading.window, mask: mask)) : nil) {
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
    /// **IT LEADS ITS BUBBLE (owner, 2026-12-15, canvas "Home balance", 5d:
    /// "lets do it").** Its figure is the one thing in the bubble that is
    /// news, so it stands large under the name; the other places keep their
    /// lines. A week with no money has no figure, and it is a line too.
    @ViewBuilder
    func homeTransactionsLead(_ visible: [Thing]) -> some View {
        let open = { chrome.openWalletActivity(fromActivity: Self.homeWalletName) }
        if let net = Self.homeDayNet(Self.walletMoves(activityMoneyRows(visible))) {
            Button {
                DSHaptic.selection()
                ActivitySeen.shared.leavingForPage()
                open()
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: DS.Space.s1) {
                        Text(verbatim: WalletSection.activity.label).dsText(.fact15).lineLimit(1)
                        homePlaceChevron
                    }
                    .foregroundStyle(DS.textSecondary)
                    HomeDayFaces(faces: net.faces) {
                        HomeLeadFigure(words: net.words, money: net.money)
                            .homeFigureCircle(net.words, air: 0)
                    }
                }
                .padding(.vertical, DS.Space.s2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Text(verbatim: ([WalletSection.activity.label, net.words] + net.faces.map(\.name)).joined(separator: ", ")))
        } else {
            homeActivityLine(WalletSection.activity.label, figure: nil, action: open)
        }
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
            homeActivityLine(WalletSection.following.label, figure: words.map { Text(verbatim: $0) }) {
                homeOpen(.following)
            }
            .task { FollowedNews.shared.refresh(modelContext) }
        }
    }

    /// **ROUND-UPS LEFT THE STATEMENT (2026-12-06, user: "it's not really a
    /// monthly statement"):** money you keep is not spending. What the pot
    /// holds toward its next buy, "$6.20 of $10". Only while they are on.
    var homeRoundUpsLine: some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let waiting = SpendingReading.shared.page.roundUpsWaiting
        // **IT WENT PRIVATE, AND THE ROW SAYS SO (user, 2026-12-15: "i do
        // think it is confusing").** A move emptied the count, and "$0.00 of
        // $10" read as money gone. Until you open Round-ups, or the next
        // change lands, it says what moved; the marker circles it once.
        let saved = SpendingReading.shared.roundUpsSaved
            .map { mask == nil ? String(localized: "\(AppleWalletRoom.money($0, "USD")) now private") : String(localized: "Now private") }
        return homeActivityLine(WalletSection.roundUps.label,
                                figure: Text(verbatim: saved ?? Self.spendingRoundUpWaiting(waiting, mask: mask)),
                                circled: .some(mask == nil ? saved : nil)) {
            homeOpen(.roundUps)
        }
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

    /// **HOME'S DOORS, ONE ROW OF WORDS (prd §1850, over §1849's round
    /// buttons):** Account (or the verb that makes or finishes it), Risks and
    /// Apps, each a word and a chevron (`DSHomeDoor`) at the page title's
    /// rung, leading the page. Risks takes the attention ink and a count
    /// while a finding is unseen. No address (2026-12-07, over §1868).
    ///
    /// **NOTHING IN IT IS CUT (2026-11-28, #563; §1553).** One line while it
    /// fits; at the largest text sizes, a door a line.
    @ViewBuilder
    func homeAccountLine(apps: Bool, bare: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: DS.Space.s4) { homeDoors(apps: apps, bare: bare) }
            HStack(alignment: .center, spacing: DS.Space.s2) { homeDoors(apps: apps, bare: bare) }
            VStack(alignment: .leading, spacing: 0) { homeDoors(apps: apps, bare: bare) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Account (or its verb), Risks and Apps: the doors alone, laid out by
    /// the stack `homeAccountLine` puts them in.
    @ViewBuilder
    private func homeDoors(apps: Bool, bare: Bool) -> some View {
        let yours = YourAccountDemo.shownAddress
        let pending = homeSetupPending
        let risks = homeRisksUnseen
        if !bare {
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
                           tone: pending ? .attention : .rest, title: true)
            }
            .buttonStyle(RowPress())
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
                               tone: risks > 0 ? .attention : .rest, count: risks > 0 ? risks : nil, title: true)
                }
                .buttonStyle(RowPress())
            }
        }
        // **APPS IS A DOOR AT THE HEAD (prd §1848).** Its panel stood at
        // the foot of the feed, a slab you scrolled into.
        if apps {
            Button {
                DSHaptic.selection()
                ActivitySeen.shared.leavingForPage()
                route.present(.apps)
            } label: {
                DSHomeDoor(name: PlaceTab.library.label, title: true)
            }
            .buttonStyle(RowPress())
        }
    }

    // MARK: - The jumps

    /// The sections standing on the page this visit, in their order: Needs
    /// you when anything waits, the Wallet, each category with something
    /// new, then Apps. One read of what the sections themselves draw.
    func homeJumpNames(_ visible: [Thing], panel: Bool) -> [String] {
        var names: [String] = []
        let money = activityMoneyRows(visible)
        let needs = activityNeedThings(visible)
        let yours = YourAccountDemo.shownAddress
        let pending = yours.map { chrome.walkClosed >= 0 && YourAccountFirstOpen.setupPending($0) } ?? false
        let wants = YourAccountArrived.shown ? "" : money.isEmpty ? nil : pending ? "" : (yours != nil ? yourAccountNeeds : nil)
        // Risks are never Home's ask (prd §1857, user: "risk is subjective
        // user can go there if they want to look"): its door says the count.
        if walletNeedsCount(upcoming: walletUpcoming(money)) > 0 || wants != nil || !needs.isEmpty {
            names.append(WalletSection.needsYou.label)
        }
        // The first run draws no Wallet section to jump to (prd §1847).
        // (a bank's rows still draw one, and keep the jump).
        if !(homeBare && Self.walletMoves(money).isEmpty) { names.append(Self.homeWalletName) }
        let byCategory = feedSectionRows(visible, hiding: [])
        let asked = activityAskSourcesDrawn(visible)
        for category in activityCategories {
            let life = category == RoomAccounts.lifeRoom ? lifeActivityRows(byCategory, asked: asked) : nil
            let drawn = life.map { !$0.coming.isEmpty || !$0.newest.isEmpty }
                ?? !Self.homePerApp((byCategory[category] ?? []).live.filter { !asked.contains($0.source) }).isEmpty
            if drawn { names.append(category) }
        }
        // Apps is a jump only while its panel is on the page (prd §1848).
        if panel { names.append(PlaceTab.library.label) }
        return names
    }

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

    /// **THE CATEGORIES ARE FILTER CHIPS (owner, 2026-12-14, canvas "Home":
    /// "one thing i LOVE about the send and swap menu are those filter
    /// chips"; over §1850's circles, "i never tapped the circles to be
    /// honest").** Send's own bubbles (`DSBubbleChip`), between the money and
    /// the feed, nothing lit at rest: the whole feed stands. A tap shows that
    /// category alone with the chips at the top; the white one again brings
    /// everything back.
    @ViewBuilder
    func homeChips(_ jumps: [String]) -> some View {
        let names = Self.homeChipNames(jumps)
        if Self.homeChipsDrawn(names) {
            HomeChipRow(names: names, picked: homePicked(names), pick: homePick)
                .padding(.top, DS.Space.s6)
                .bubbleArrives(5)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { y in
                    HomeChipsPlace.shared.foot = y
                }
                .onDisappear { HomeChipsPlace.shared.foot = -1 }
                .id(Self.homeChipsAnchor)
                .listRowInsets(.init(top: 0, leading: HomeSlipPaper.margin, bottom: 0, trailing: HomeSlipPaper.margin))
                .feedRowBackground()
                .listRowSeparator(.hidden)
        }
    }

    static let homeChipsAnchor = "home.chips"

    /// The category Home is narrowed to, nil for the whole feed. A pick whose
    /// category has left the page narrows nothing.
    func homePicked(_ names: [String]) -> String? {
        guard Self.homeChipsDrawn(names), let homeCategory, names.contains(homeCategory) else { return nil }
        return homeCategory
    }

    private func homePick(_ name: String) {
        homeCategory = homeCategory == name ? nil : name
        homePickedAt = homeCategory == nil ? nil : .now
    }

    /// The chips again, held at the top once their row has scrolled past it
    /// while a category is picked, so the way back is always in reach.
    @ViewBuilder
    func homePinnedChips(_ rows: [Thing]) -> some View {
        if homeHeadShown, homeCategory != nil {
            let names = Self.homeChipNames(homeJumpNames(rows, panel: false))
            if let picked = homePicked(names) {
                HomePinnedChips(names: names, picked: picked, top: Self.pinLine, pick: homePick)
            }
        }
    }

    /// The feed's categories among the page's sections: Needs you and the
    /// Wallet stand over the chips and are never filtered.
    static func homeChipNames(_ jumps: [String]) -> [String] {
        jumps.filter {
            $0 != PlaceTab.library.label && $0 != WalletSection.needsYou.label && $0 != homeWalletName
        }
    }

    /// One category is the whole feed: nothing to narrow, so no chips.
    static func homeChipsDrawn(_ names: [String]) -> Bool { names.count > 1 }
}

/// Home's chips on one line where they fit, else wrapped.
struct HomeChipRow: View {
    let names: [String]
    let picked: String?
    let pick: (String) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DS.Space.s1) { chips }
            FlowLayout(spacing: DS.Space.s2) { chips }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Show one category"))
    }

    private var chips: some View {
        ForEach(names, id: \.self) { name in
            DSBubbleChip(words: name, on: picked == name, tight: true) { pick(name) }
                .fixedSize()
        }
    }
}

/// Where the chip row's foot stands on screen, read by the pinned copy alone
/// so a scroll never redraws the page.
@MainActor @Observable
final class HomeChipsPlace {
    static let shared = HomeChipsPlace()
    var foot: CGFloat = .infinity
}

private struct HomePinnedChips: View {
    let names: [String]
    let picked: String
    let top: CGFloat
    let pick: (String) -> Void

    var body: some View {
        // Shown once the row itself is under the status bar.
        if HomeChipsPlace.shared.foot < top + DS.Space.s8 {
            HomeChipRow(names: names, picked: picked, pick: pick)
                .padding(.horizontal, HomeSlipPaper.margin)
                .padding(.top, top + DS.Space.s2)
                .padding(.bottom, DS.Space.s2)
                .background(DS.page)
                .ignoresSafeArea(edges: .top)
        }
    }
}

/// **MONEY CHANGING PRINTS ON HOME'S SLIP (2026-12-12, over 2026-12-06's
/// falling mark).** Money that arrived, or your own send, comes up into the
/// figure in one pull, as Move's slip feeds a line. What came in stands
/// beside it in green for two seconds, and the first money an account gets
/// leaves a line saying who sent it. No other slip prints for it, and
/// opening the app moves nothing. Reduce Motion: a fade.
/// The head's shape, kept for the next launch's placeholder: how many side
/// lines (Private, Public, Linked) stood under the balance.
enum HomeHeadShape {
    static let key = "home.headLines.v1"
    /// Two until a head has been drawn here: Private and Public.
    static var lines: Int {
        let kept = UserDefaults.standard.data(forKey: key)?.first.map(Int.init)
        return min(max(kept ?? 2, 0), 3)
    }
    static func remember(_ count: Int) {
        guard count != lines || UserDefaults.standard.data(forKey: key) == nil else { return }
        DefaultsWrite.set(Data([UInt8(min(max(count, 0), 3))]), forKey: key)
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

struct HomeArrivalBalance<Trailing: View>: View {
    let balanceUSD: Double
    let mask: String?
    /// The send being checked, when one stands: a new one prints.
    var sendAt: Date? = nil
    @ViewBuilder let trailing: () -> Trailing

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

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            HStack(spacing: DS.Space.s2) {
                ZStack(alignment: .leading) {
                    Text(verbatim: mask ?? WalletValue.exactMoney(figure))
                        .dsText(.price104)
                        .monospacedDigit()
                        .foregroundStyle(DS.balanceInk)
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.35)
                        .figurePlace("home.balance", figure: mask == nil ? WalletValue.exactMoney(figure) : nil, ink: DS.balanceInk)
                        // A new print: the old figure leaves upward as this
                        // one comes, only when money changed.
                        .id("\(prints)|\(sendAt?.timeIntervalSince1970 ?? 0)")
                        .transition(reduceMotion ? .opacity : .push(from: .bottom))
                }
                // Padded round the clip, or the dollar sign loses its ends.
                .padding(.vertical, DS.Space.s1)
                .clipped()
                .padding(.vertical, -DS.Space.s1)
                .animation(DS.Motion.slip, value: sendAt)
                // The one door to Holdings wears its chevron again
                // (prd §1858, §1815): no "Holdings" word stands on
                // Home to say so for it.
                Image(systemName: "chevron.right")
                    .dsGlyph(.tick, weight: .bold)
                    .foregroundStyle(DS.textSecondary)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
            }
            // Under the figure, where a message's second line stands: the
            // bubble stops short of the page's edge (`HomeSlipPaper.short`).
            if let plus {
                Text(verbatim: plus)
                    .dsText(.body17)
                    .fontWeight(.medium)
                    .monospacedDigit()
                    .foregroundStyle(DS.confirmInk)
                    .transition(.opacity.combined(with: .offset(y: 6)))
            } else {
                trailing()
            }
            if let first = firstLine {
                HStack(spacing: DS.Space.s2) {
                    AssetMark(name: first.symbol, size: 20)
                    Text(verbatim: Self.firstWords(first))
                        .dsText(.body17)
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
        }
        try? await Task.sleep(for: .seconds(2))
        withAnimation(DS.Motion.fade) { plus = nil }
        arrival = nil
    }
}

/// Money large with the rest of its sentence beside it, in the order the
/// language says them ("−$143 today", "今日 −$143"). At the largest sizes the
/// words stand under the money, never cut.
private struct HomeLeadFigure: View {
    let words: String
    let money: String

    var body: some View {
        let at = words.range(of: money)
        let before = at.map { words[..<$0.lowerBound].trimmingCharacters(in: .whitespaces) } ?? ""
        let after = at.map { words[$0.upperBound...].trimmingCharacters(in: .whitespaces) } ?? ""
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                small(before)
                large.fixedSize()
                small(after)
            }
            VStack(alignment: .leading, spacing: 0) {
                small(before)
                large.minimumScaleFactor(0.45)
                small(after)
            }
        }
    }

    /// Semibold, the weight of the places' figures: the balance is the one
    /// heavy number on Home (owner, 2026-12-15).
    private var large: some View {
        Text(verbatim: money).dsText(.price40).fontWeight(.semibold).monospacedDigit()
            .foregroundStyle(DS.textPrimary).lineLimit(1)
            // The sign's ink starts 4pt inside its own advance, so "−$477"
            // stood right of the name over it (2026-12-15).
            .padding(.leading, words.hasPrefix(money) && "−+".contains(money.prefix(1)) ? -DS.Space.s1 : 0)
    }

    @ViewBuilder
    private func small(_ part: String) -> some View {
        if !part.isEmpty {
            Text(verbatim: part).dsText(.body17).fontWeight(.medium)
                .foregroundStyle(DS.textSecondary).lineLimit(1)
        }
    }
}

/// The card's ground: the slip's head, or the page on a first run.
private struct HomeCardGround: ViewModifier {
    let bare: Bool
    @ViewBuilder
    func body(content: Content) -> some View {
        if bare { content.feedRowBackground() } else { content.homeSlipRow(.head) }
    }
}

/// The sides' one pitch, scaled with the lines' own rung (`heading20` is
/// `.title3`), so at accessibility sizes Private, Public, Linked and the
/// doors keep the same air instead of touching (design pass D3). Still one
/// pitch for every line, as 2026-12-07 ruled.
private struct HomeSideLinePitch: ViewModifier {
    @ScaledMetric(relativeTo: .title3) private var pitch: CGFloat = FeedScreen.homeSideLinePitch
    func body(content: Content) -> some View { content.frame(minHeight: pitch) }
}
