import SwiftUI
import SwiftData

// The wallet room's sections, split out of FeedScreen.swift (prd §718).
//
// FeedScreen was one 12,700-line struct, which is why nearly every visual
// ruling about the feed landed with no eyes on it: a file that size is read in
// slices, and a slice cannot show what a room draws. The wallet room is the
// largest self-contained room in it, so it moves first. Nothing here changed
// but the file it lives in and the access level: a member that an extension
// in another file reads cannot be `private`, and every declaration below was
// `private` where it lived before.
extension FeedScreen {
    /// Statement's slip hugs what it holds, teeth and all (the canvas,
    /// 2026-12-07). Its pages — Places, Fees, Round-ups — stand in the
    /// Wallet's fixed box like every other page, so every chart box is one
    /// height (user, 2026-12-07: "we follow a template").
    static func statementHugs(_ section: WalletSection) -> Bool {
        // Transactions' head is a slip too.
        section == .spending || section == .activity
    }

    /// Holdings with nothing read yet and a read on its way.
    var walletHoldingsWaits: Bool {
        selectedSeat == nil && walletScopeIsEmpty(.holdings)
            && (holdingsReads > 0 || FigureFlight.shared.justLanded)
    }

    /// Whether this page's head hugs what it holds. Linked's is type alone,
    /// and so is an app's page opened from it (user, 2026-12-07: a map of
    /// one tile "makes no sense for the individual pages").
    func walletHeadHugs(_ section: WalletSection) -> Bool {
        // Places' and Fees' heads are type too (2026-12-07): the fixed box
        // left most of itself black under three lines.
        Self.statementHugs(section) || (section == .apps && linkedHeadIsType)
            || section == .places || section == .fees || section == .subscriptions
            // Round-ups' heap is as tall as its coins (2026-12-07).
            || section == .roundUps
            // Account's face and name, at the left (design pass D35).
            || section == .yourAccount
            // A page's opening bubble sets its own height (2026-12-15).
            // Empty or still reading, the box keeps its size: the drawing of
            // what would fill it takes the height it is offered.
            || section == .watchedToken
            || (section == .positions && walletPositionCount > 0)
            || (section == .watchlist && !walletScopeIsEmpty(.watchlist))
            || (section == .holdings && selectedSeat == nil
                && (walletHoldingsWaits || !walletScopeIsEmpty(.holdings)))
    }

    /// Linked has accounts to total: every app's, or the picked app's.
    var linkedHeadIsType: Bool {
        selectedSeat == nil ? !homeApps.isEmpty : !walletHolderGroups.apps.isEmpty
    }

    /// What changes the slip's height: whether the reading landed, which
    /// month, and which lines open. A cheap key, read once per row.
    static var statementShape: String {
        let reading = SpendingReading.shared
        let page = reading.page
        return ":\(reading.read)\(reading.fed)\(page.places.count)\(page.subscriptions.count)\(page.fees.count)"
            + ":\(page.feesRunning.first?.running.count ?? 0):\(RoundUpsLedger.shown.count)"
            + (reading.month.map { "\($0.timeIntervalSince1970)" } ?? "")
    }

    /// Every token the treemap maps, as rows (prd §483).
    ///
    /// **The half this scope never had.** The room has drawn a holdings BOARD
    /// since §158 and never a list, because the board was the only holdings
    /// object in a room of cards and had to answer everything. Under §483 each
    /// scope is one drawing and one list, and this is the list — the board
    /// keeps the shape of the thing, these say what is in it.
    ///
    /// It reads the SAME `portfolio.positions` the treemap does rather than
    /// re-deriving, so a cell and its row can never disagree about a number,
    /// and it costs no read: the portfolio is already in hand for the crown.
    ///
    /// **`UnitTreemap` caps at six cells**, so on a wallet holding more than
    /// that the board has always been a partial answer with nothing saying so.
    /// The list is where the rest live, which is the other reason it belongs
    /// here rather than behind a door.
    /// Each holding's day move (`HoldingMoves`, prd §1090): the last read's,
    /// while fresh; the demo's fixed table in the demo, which reaches nothing.
    var walletHoldingMoves: [String: Double] {
        DemoMode.isActive ? HoldingMoves.demo : HoldingMoves.current()
    }

    /// A held token's own sheet, where it is by network and place (prd §1670).
    func walletOpenToken(_ position: WalletPortfolio.Position) {
        feedSheet = .walletToken(position.symbol)
    }

    /// What Holdings' All counts of a token, place by place, for its page
    /// to sum the same (walk 2026-12-05): your own money only, from the
    /// same tokens and entries All reads. Nil on an app's pick or a
    /// followed wallet, whose page is the position as read.
    func walletTokenHoldings(_ symbol: String) -> [HoldingsAssets.Entry]? {
        guard walletHoldingsLensOn, walletOnAll else { return nil }
        let tokens = portfolioShown?.tokensOnly(appsApart: true).positions ?? []
        let entries = walletAssetEntries(tokens: tokens, lent: walletLentStanding, mask: nil).entries
            .filter { $0.symbol == symbol }
        return entries.isEmpty ? nil : entries
    }

    /// The one drawing this scope leads with, in the box (prd §483, §1107).
    ///
    /// **The rule, in the user's own words: "above the toggles is always a
    /// visual of some kind and then a list below it".** Home's visual is the
    /// crown's line, drawn by the crown itself, so this returns nothing there.
    @ViewBuilder
    func walletScopeVisualSection(_ section: WalletSection, visible: [Thing] = [],
                                  upcoming: [Thing] = []) -> some View {
        switch section {
        case .home:
            EmptyView()
        // **ACTIVITY'S BOX IS THE MONEY OUT AND IN (prd §2039).**
        // It sums what its list holds: what waits on you or is still ahead,
        // and a repeating bill, left the stream (`promoted`), and a payment
        // nobody has signed is not money out.
        case .activity:
            let ahead = Set(upcoming.map(\.id))
            WalletActivityFigure(entries: Self.walletActivityEntries(Self.walletMoves(
                visible.live.filter { !ahead.contains($0.id) && !SubscriptionsSource.isBill($0) })))
        // Home's doors state their own count (prd §1480); Needs you's rows
        // say what waits, so it draws no box either (prd §1841).
        case .permissions, .threats, .needsYou:
            EmptyView()
        case .yourAccount, .following, .recoveryKey, .nodes:
            walletPageFigure(section, upcoming: upcoming)
        // The watchlist's count, and a token's price and chart (prd §1632).
        case .watchlist, .watchedToken:
            walletWatchlistFigure(section)
        // A wallet you follow draws its money in its first rows (prd §1969).
        case .followedWallet:
            EmptyView()
        // Statement's pages each lead with their own figure (the canvas,
        // 2026-12-07): Places its total and line, Fees its total and
        // words, Round-ups its ring.
        case .places, .fees, .roundUps:
            // The head's own foot goes: a named list follows, and its air is
            // the one section gap (Round-ups' month carries less of its own).
            walletSpendingFigure(page: section)
                .padding(.bottom, section == .roundUps ? DS.Space.s4 - DS.Space.s6 : -DS.Space.s6)
        // **SUBSCRIPTIONS, AND ONLY THEM (prd §1111).** The calendar shows
        // each renewal on its day and the statement what they cost a month;
        // what waits on you and the dated rows moved to Home. It starts the
        // reading here, its own fetch (§1105).
        case .subscriptions:
            walletSubscriptionsFigure
                .padding(.bottom, -(DS.Space.s2 + 1))
                .task(id: walletSubscriptionsKey) {
                    // The tile's reading, and the doors to each service's
                    // other pages (prd §1113).
                    await ServiceLinks.shared.refresh(modelContext, seats: bridges.bridges.map(\.name))
                    subscriptionsProbe()
                }
        // **SPENDING'S BOX IS A STATEMENT (prd §1468):** the window's total,
        // the line against the last one, the recurring half and the rest,
        // then the window's two words. Its own reading, started here, which
        // decides its empty state as Subscriptions' does.
        // **STATEMENT (2026-12-06): the slip in the box**, under the
        // Spending reading's own start and its empty states.
        case .spending:
            walletSpendingFigure(page: .spending)
        // **AN APP'S OWN MONEY IS ITS HOLDINGS (prd §1618 item 2).** An app
        // picked whose money the portfolio does not carry (Acorns' accounts,
        // Splits' team accounts, Privy's apps) maps what it read, never
        // "Nothing held" over it.
        case .holdings where selectedSeat != nil && walletScopeIsEmpty(.holdings)
                             && !(walletSeatHeld(visible) + walletSeatOwnHeld(visible)).isEmpty:
            if walletSeatHeld(visible).isEmpty {
                // What only the app itself reads (prd §1702): 0xBow's
                // private tokens, Plasma One's card.
                walletSeatHeldMap(walletSeatOwnHeld(visible), apps: false, noun: walletSeatOwnNoun)
            } else {
                walletSeatHeldMap(walletSeatHeld(visible), apps: !walletAppRows(visible).isEmpty)
            }
        // **NFTS DRAW NO MAP OF YOUR TOKENS (prd §2048, user, 2026-12-03:
        // "when i click nfts i am taken to a treemap of my tokens").** The
        // page kept Holdings' box from when it was a tile (§1480): with no
        // collection picked it read as $230 of TAC and ETH over "Choose
        // collections". Its list is the page; the switch stays where it shows.
        // It opens on its count and the pieces themselves (2026-12-15).
        case .nfts:
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                if let entry = nftShelfEntry, walletNFTCount != nil {
                    WalletNFTOpening(wallet: entry.address)
                        .padding(.bottom, -(DS.Space.s2 + 1))
                }
                if WalletWhoseSwitch.shows(chrome) { WalletWhoseSwitch() }
            }
        // **THE EMPTY STATE IS IN THE SLOT (prd §611).** A tile onto a page
        // with nothing draws what would fill it, empty.
        case .holdings where walletHoldingsWaits:
            // **WAITING IS THE PAGE IT BECOMES (owner, 2026-12-15).** The same
            // bubble at the same size, saying what Home said; a grey map stood
            // here at a margin of its own, then everything moved.
            DSOpeningWaiting(caption: walletHoldingsCaption, words: WalletScopeEmptyFigure.readingWords,
                             ink: walletOnFollowing ? DS.textPrimary : DS.balanceInk)
                .frame(height: DSRoomChassis.visualSlot + DS.Space.s4, alignment: .top)
                .dsOpeningEdge()
        case _ where walletScopeIsEmpty(section):
            WalletScopeEmptyFigure(section: section, reading: holdingsReads > 0)
        // **HOLDINGS' BOX IS THE BALANCE AND ITS LINE (prd §1807, user: "i
        // guess balance line goes on holdings").** The map leads Home now, so
        // Holdings takes the figure Home gave up: the number, its 7d · 30d ·
        // Followed line and the switch at its foot.
        case .holdings where selectedSeat == nil:
            // The figure, its move and its line in the page's one bubble
            // (`DSOpening`). With a line on any view every view keeps one
            // height (§2048), so a pick never moves the list; with none, the
            // bubble hugs its number.
            DSOpening(wide: !walletHoldingsLineless) {
                walletTilesSection(visible, figure: walletHoldingsFigure, drawsChart: true, hugs: walletHoldingsLineless)
                    .frame(height: walletHoldingsLineless ? nil : DSRoomChassis.visualSlot - DS.Space.s4)
            }
            .dsOpeningEdge()
        // **LINKED'S HEAD IS TYPE (2026-12-07, user: "fix the linked page so
        // it matches home", then "build both").** It kept Holdings' box, the
        // whole public map and its total ("$35K"), over a list Home totals
        // at $32,892. Now Home's Linked figure, dollar for dollar, how many
        // accounts it is in, and where the most of it sits. No map: the
        // list under it is the same accounts, biggest first.
        case .apps where linkedHeadIsType:
            // Its list takes no name, so the head's own foot goes too: the
            // one gap under every opening.
            walletLinkedFigure.padding(.bottom, -(DS.Space.s2 + 1))
        // **POSITIONS OPENS ON ITS OWN MONEY (owner, 2026-12-15).** It kept
        // Holdings' map: "$35K" of Chase and Coinbase over two loans.
        case .positions where walletPositionCount > 0:
            walletPositionsFigure.padding(.bottom, -(DS.Space.s2 + 1))
        case .holdings, .positions, .apps:
            // The map takes what the switch leaves (prd §1526): its
            // GeometryReader shrinks, the box keeps its size.
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                holdingsBlockSection
                if WalletWhoseSwitch.shows(chrome) { WalletWhoseSwitch() }
            }
        }
    }

    /// What the crown gives back when it stops drawing the line.
    ///
    /// **THE TOGGLE MUST NOT MOVE BETWEEN SCOPES** (user ruling, prd §483: *"when
    /// toggling between home activity etc, the bar SHOULD NOT MOVE"*). A control
    /// that jumps as you use it is one you stop aiming at — and it jumped by
    /// construction, because Home's crown carries a 96pt chart plus its range
    /// chips while every other scope's crown carries neither.
    ///
    /// So the non-Home crowns reserve exactly what Home's chart and chips
    /// occupy, and the scope's own drawing sits in that reserved space. The
    /// number is spelled here rather than measured, because measuring it would
    /// mean the bar settles a frame LATE — which is the same jump, arriving
    /// slower.
    static var walletVisualSlot: CGFloat { DSRoomChassis.visualSlot }

    /// THE ROOM'S CHROME: the box, the tiles, the account menu (prd §1039).
    ///
    /// `DSRoomScopeChrome` carries the whole ruling; what lives here is the
    /// wallet's own answers to it — its accounts, its crown, its figures.
    ///
    /// **The accounts.** Whole names, never shortened by this caller. "All"
    /// leads and says what it is made of rather than repeating the word.
    ///
    /// **WATCH IS THE ACCOUNTS LIST'S FIRST ROW, NOT A TILE (prd §1107).** It
    /// was the last tile (§1039, §1105); watching adds an account, so it
    /// stands at the head of the list the account will join, and raises the
    /// same Watch tray (§1090).
    /// What Home's box stands over the standard one (prd §1807): the map
    /// shares it with the Public · Private line and the switch. The whole
    /// Wallet with something held; an app picked, or an empty wallet, keeps
    /// the standard box.
    var walletHomeExtra: CGFloat { selectedSeat == nil && !walletScopeIsEmpty(.holdings) ? 56 : 0 }

    @ViewBuilder
    func walletScopeChromeSection(_ active: WalletSection,
                                  visible: [Thing],
                                  upcoming: [Thing],
                                  inert: Set<WalletSection> = [],
                                  streamTotal: Int) -> some View {
        // Read HERE, in this body, and captured by the crown below: read only
        // inside the crown's closure, the head's arrival never re-drew the box
        // (measured: computed, then the box stayed on "No balance yet").
        let seatHead = selectedSeat != nil ? heads?.seatHead : nil
        // READ HERE TOO (prd §1403): the crown below runs inside the chrome's
        // body, and a `@State` read only from a child's body does not
        // re-evaluate this one — the active page churns for other reasons,
        // but the pane's box is quiet, and its balance landed (logged) while
        // the crown kept drawing "No balance yet" (measured 2026-10-18).
        let _ = portfolioShown?.totalUSD
        // Holdings' figure is its switch's (prd §2046), and the row is keyed on
        // it below, so a pick redraws the box.
        let boxUSD = (active == .holdings ? walletHoldingsFigure : nil) ?? portfolioShown?.totalUSD ?? 0
        let boxLens = active == .holdings ? HoldingsFold.shared.lens.rawValue : ""
        // THE WINDOW IS NOT READ HERE (prd §1716). The 2026-11-06 fix read
        // `balanceRange` on this line so the 7d · 30d · Followed pick would
        // reach the box, and it did not: this body ran and the row, keyed on
        // the total alone, kept the crown it had. The pick is `@State` inside
        // `WalletWindowed` now, around the headline, and needs nothing here.
        Section {
            DSRoomScopeChrome(
                source: "Wallet",
                pinned: pinnedWalletSection != nil,
                sections: chrome.walletSections,
                active: active,
                home: .home,
                inert: inert,
                // THE PICK IN THE WORD, as Day's and Notes' rows say it (prd
                // §1267, §1331, user: "needs to mirror what we do on other
                // pages"): Home white while you stand on it, the rest grey.
                bare: false,
                // **FIVE TILES SCROLL AS THE FEED'S DO (prd §1468, §1328):**
                // Spending peeks past Security; a second row with one tile
                // on it was the wrap this rules out.
                scrollsColumns: true,
                // The map, the Public · Private line and the switch share
                // Home's box (prd §1807); at the standard height the map
                // kept two holdings and Other.
                homeExtra: walletHomeExtra,
                // **RISKS HAS NO BOX (prd §1809, user: "Risks shouldn't have
                // a box remember we got rid of it").** The disc never worked
                // and the trend said little; the page is its rows.
                // Following, a followed wallet, the recovery check, Needs you
                // and Nodes draw no box either (prd §1969, user: "what is this
                // empty space", "are there any other pages that have empty
                // boxes?"): their lists start at the top, a figure in their
                // first rows.
                boxless: active == .threats || active == .permissions
                    || active == .following || active == .followedWallet || active == .recoveryKey
                    || active == .needsYou || active == .nodes
                    // NFTs' list is the page (prd §2048): no box, and where
                    // the switch shows it alone, hugged below.
                    || (active == .nfts && !WalletWhoseSwitch.shows(chrome) && walletNFTCount == nil),
                // Holdings with no line yet is its number alone (prd §2028).
                hugsLead: (active == .holdings && walletHoldingsLineless) || active == .nfts
                    // Statement and its pages hug what they hold: the slip
                    // whole, teeth and all (the canvas, 2026-12-07).
                    || walletHeadHugs(active),
                // Instant, for the reason §495 states at length: animating a
                // swap between two slots of different natural height moves
                // everything below and settles it back.
                onPick: { picked in chrome.walletSection = picked },
                accounts: walletAccountSlots,
                // Following is no one account (prd §1536): the box stands in
                // All's slot and reads Following's money.
                scope: walletOnFollowing ? nil : chrome.walletScope,
                onPickAccount: { picked in
                    withAnimation(DS.Motion.standard) { chrome.walletScope = picked }
                },
                accountAction: .init(title: String(localized: "Follow an account"),
                                     symbol: "plus") { feedSheet = .walletFollow },
                crown: { slot in
                    // **THE BOX IS BACK ON HOME (prd §760, reversing §757's
                    // drop).** Every room's lead is held to this height now, and
                    // Home is where it was taken from, so Home keeps it.
                    // The demo's own account is Yours but is never watched
                    // (prd §1671), so no slot names it and the chrome hands
                    // the crown All's; it stands in that slot as Following
                    // does, or the box drew nothing on a fresh demo.
                    let crownScope = walletOnFollowing || YourAccountDemo.isDemo(chrome.walletScope ?? "")
                        ? nil : chrome.walletScope
                    DSRoomSlot(headline: nil, reservesHeadline: false, extra: walletHomeExtra) {
                        if slot.isShowing(crownScope) {
                            // An app the menu picked draws its own head here
                            // when it has one (prd §1048d); else the balance.
                            // Safe, Privacy Pools and Railgun are no pick
                            // (prd §1738): the Wallet already shows them.
                            if let seat = selectedSeat, seatKeepsLine(seat),
                               !walletScopeIsEmpty(.holdings) {
                                // An app that keeps its own line (Privy, prd
                                // §1194, user: "the landing needs to be balance
                                // sparkline. today it repeats the holdings")
                                // leads as an address does: the number and
                                // its line. Holdings stays Holdings' own.
                                walletTilesSection(visible, streamTotal: streamTotal,
                                                   drawsChart: true)
                            } else if selectedSeat != nil, !walletScopeIsEmpty(.holdings) {
                                // An app with money (an exchange, prd §1067;
                                // a Safe, §1069, user: "Safe should still show
                                // balance on home shouldn't it?") leads with
                                // what it holds, the figure its Holdings tile
                                // draws. A Safe's waiting signatures stand in
                                // Home's Needs you, where they already are.
                                holdingsBlockSection
                            } else if selectedSeat != nil, !walletSeatHeld(visible).isEmpty {
                                // **WHAT THE APP HOLDS FOR YOU (prd §1618 item
                                // 4):** Acorns' accounts, Splits' team, Privy's
                                // apps, as Holdings maps them, never its newest
                                // row, which is Activity's first.
                                walletSeatHeldMap(walletSeatHeld(visible), apps: !walletAppRows(visible).isEmpty)
                            } else if let head = seatHead {
                                sourceHeadCard(head, visible: visible)
                                    .environment(\.dsRoomHeadInWell, true)
                            } else if selectedSeat != nil, !inert.contains(.spending) {
                                // An app you spend through (Privacy.com,
                                // Bitrefill) leads with what it spent: Spending's
                                // statement for the pick (prd §1618 item 4).
                                walletSpendingFigure
                            } else if selectedSeat != nil,
                                      visible.live.contains(where: { MoneyReceipt.isBill(source: $0.source) }) {
                                // An app that tracks your bills (Rocket Money)
                                // leads with what they cost a month.
                                walletSubscriptionsFigure
                            } else if selectedSeat != nil, let newest = visible.first {
                                // An app with no money and no head (a Wise
                                // with nothing priced) leads
                                // with its newest thing (prd §1067), as every
                                // other room's app pick does, never the
                                // Wallet's empty balance line.
                                WalletSeatLatestLead(thing: newest)
                                    .contentShape(Rectangle())
                                    .onTapGesture { openThing(newest) }
                                    .dsTapCard()
                            } else if selectedSeat == nil, !walletScopeIsEmpty(.holdings) {
                                // **HOME LEADS WITH THE MAP (prd §1807, user:
                                // "i think we need the treemap no matter
                                // what!").** The balance and what it is made
                                // of, the figure Holdings draws; the switch
                                // takes its foot as it does there (§1526).
                                VStack(alignment: .leading, spacing: DS.Space.s2) {
                                    // Public and Private stand under the
                                    // balance they split, over the map (§1815).
                                    holdingsBlockSection
                                        .environment(\.holdingsUnderReading, walletPublicPrivateSlot)
                                        // The balance is Holdings' door (§1838).
                                        .environment(\.holdingsOpenTotal, { HoldingsFold.shared.land(); chrome.walletSection = .holdings })
                                    if WalletWhoseSwitch.shows(chrome) { WalletWhoseSwitch() }
                                }
                            } else {
                                walletTilesSection(visible, streamTotal: streamTotal,
                                                   drawsChart: true)
                            }
                        }
                    }
                },
                figure: { scope in
                    // `reservesHeadline: false` (prd §495): Wallet's figures
                    // name themselves inside their own drawing.
                    DSRoomSlot(headline: nil, reservesHeadline: false,
                               hugs: (scope == .holdings && walletHoldingsLineless) || scope == .nfts
                                   // The slip whole, teeth and all: the slot
                                   // clipped its last 10pt (2026-12-07).
                                   || walletHeadHugs(scope)) {
                        walletScopeVisualSection(scope, visible: visible, upcoming: upcoming)
                    }
                }
            )
            .listRowInsets(EdgeInsets(top: 0, leading: 0,
                                      bottom: DSRoomChassis.contentGap, trailing: 0))
            .feedRowBackground(splits: true)
            // THE PANE'S BOX IS KEYED ON ITS BALANCE (prd §1403, measured
            // 2026-10-18): this body re-evaluated with the total in hand
            // (logged) and the chrome's crown still drew the figure it had at
            // mount — the row's content was not rebuilt. The active page is
            // never caught by this because its landing and pull remount the
            // row for other reasons; the pane's instance keys the row on the
            // one value the box exists to show, so a landed total is a new row.
            // **THE PAGE TOO (prd §1535, measured 2026-10-25):** a scope switch
            // (Yours → Everything, a followed wallet → the Wallet tab) remounts
            // nothing, so the page's crown kept the account's $2K over
            // Everything's line while the read had landed $33K (logged).
            // Still keyed on the total, since nothing else rebuilds the row; a
            // remount rolls from the figure on screen rather than replaying
            // the entrance (`WalletBalanceHeadline.lastShown`, prd §1587).
            // A hugging page (Statement and its pages) is keyed on itself
            // too: the List kept the fixed box's height for the slip and
            // clipped it under Fees (2026-12-07, measured). And on the
            // reading's shape, because the slip measured while the reading
            // was still empty kept that height once it landed.
            .id((roomBoxPlace == .paneBox ? "paneBalance:" : "walletChrome:") + "\(boxUSD)" + boxLens
                + (walletHeadHugs(active) ? active.rawValue + Self.statementShape : ""))
            .listRowSeparator(.hidden)
            .task { walletFollowProbe() }
            .task { watchTokenProbe() }
            // Where a launch opens the Wallet: Yours, unless you last chose
            // Everything (prd §1526).
            .task { WalletWhoseSwitch.applyLaunchChoice(chrome) }
            // A door to Settings (prd §1809): the card is the page's last,
            // so its own rows may not exist yet to hear the request; the
            // page's head does, and scrolls the card in.
            .task(id: chrome.walletScrollRequest) {
                guard chrome.walletScrollRequest == ShellChrome.settingsAnchor else { return }
                try? await Task.sleep(for: .milliseconds(400))
                cardScrollTarget = ShellChrome.settingsAnchor
                chrome.walletScrollRequest = nil
            }
            // The last followed wallet gone takes the switch with it, so a
            // Yours or Following pick returns to All (prd §1590).
            .onChange(of: WalletWhoseSwitch.followed.isEmpty) { _, none in
                if none { WalletWhoseSwitch.settleUnfollowed(chrome) }
            }
            // The tray's Wallet folder leads with Follow a wallet (prd §1133)
            // and can be opened from any room, so it asks; the room raises.
            .onChange(of: chrome.walletFollowPending, initial: true) { _, pending in
                guard pending, isActive, pinnedWalletSection == nil else { return }
                chrome.walletFollowPending = false
                feedSheet = .walletFollow
            }
        }
    }

    /// `-walletFollow YES` — raise the Follow tray at mount (prd §1090;
    /// NSLogs `walletFollow:`). Once per launch; a no-op in Release.
    private func walletFollowProbe() {
        #if DEBUG
        guard !Self.walletFollowProbed,
              UserDefaults.standard.bool(forKey: "walletFollow") else { return }
        Self.walletFollowProbed = true
        NSLog("[Casberi] walletFollow: raised")
        feedSheet = .walletFollow
        #endif
    }

    /// `-watchToken YES` — raise Watch a token at mount (prd §1632; NSLogs
    /// `watchToken:`), with `-watchlistSearch "<words>"` typed into it, since
    /// a simulator booted by `simctl` draws no keyboard. Once per launch.
    private func watchTokenProbe() {
        #if DEBUG
        guard !Self.watchTokenProbed,
              UserDefaults.standard.bool(forKey: "watchToken") else { return }
        Self.watchTokenProbed = true
        NSLog("[Casberi] watchToken: raised")
        feedSheet = .watchToken
        #endif
    }

    /// The watched wallets as deck cards, "All" first.
    ///
    /// The captions keep the rule the deleted `WalletScopeRail.items` had — a
    /// given name, else the short address — but not its truncation: that
    /// adapter fed a rail, and a rail had 66pt to work in. What is new is the
    /// SUB line, which a card has room for and a slot never did: the short
    /// address under a named wallet, and under "All" the names it is made of.
    var walletAccountSlots: [DSAccountSlot] {
        let watched = wallet.addresses
        let named = watched.map { addr in
            addr.label.isEmpty ? WalletStore.shortAddress(addr.address) : addr.label
        }
        let all = DSAccountSlot(
            id: "",
            name: String(localized: "All accounts"),
            // The roster, not a count: "2 accounts" is a number you already
            // know from the deck, and the names are what tells you whether
            // the one you want is in here.
            sub: named.isEmpty ? nil : ListFormatter.localizedString(byJoining: named),
            faces: watched.prefix(2).map { .wallet(address: $0.address) })
        // **THE APPS THE WALLET FOLDED IN (prd §1048b)**, each under its
        // kind, after the addresses. The addresses take a section of their
        // own only once an app stands beside them; alone, the menu reads as
        // it always did.
        // In the demo, only an app with rows or money (prd §1064, §1065).
        // Only an app whose money is not already a section of the Wallet
        // (prd §1738): Safe, Privacy Pools and Railgun are never listed.
        let seats = RoomAccounts.connected(in: source, names: connectedSeatNames)
            .filter(chrome.seatShows)
            .filter(\.picks)
        let addresses = watched.map { addr in
            DSAccountSlot(
                id: addr.address,
                name: addr.label.isEmpty ? WalletStore.shortAddress(addr.address) : addr.label,
                sub: addr.label.isEmpty ? nil : WalletStore.shortAddress(addr.address),
                faces: [.wallet(address: addr.address)],
                group: seats.isEmpty ? nil : String(localized: "Addresses"))
        }
        let apps = seats.map { seat in
            DSAccountSlot(id: RoomAccounts.scopeID(seat), name: seat.name, sub: nil,
                          faces: [.mark(url: nil, source: seat.mark)], group: seat.group)
        }
        return [all] + addresses + apps
    }


    /// **SIGNATURES WAITING ON YOU, FIRST IN SECURITY (prd §947, §1107).** A
    /// Safe transaction someone proposed and you have not signed is a power
    /// over your wallet waiting on you — the first group, before Delegations
    /// and Approvals (user: "signatures, delegations, approvals"). The row
    /// opens the transaction it counts, signed in the app (prd §1684).
    var walletSignatureWarnings: [WalletWarning] {
        walletLive.warnings.filter { $0.kind == .safe }
    }

    /// **A SIGNATURE ROW OPENS THE SIGNATURE (prd §1684, user: "do both").**
    /// The Safe's next queued transaction waiting on you (lowest nonce), on its sheet with
    /// the sign block (§1249); else Safe's own queue; else the Wallet picked
    /// to Safe, whose box draws the queue (§1048d). Read on the tap, never in
    /// a body (§628).
    func walletOpenSignature(_ warning: WalletWarning, upcoming: [Thing]) {
        let safe = String(warning.id.dropFirst("safe:".count))
        // The queue's order is its nonce: the next to sign is the lowest.
        var nonces: [String: Int] = [:]
        for p in SafeBridge.pendingSnapshot() where WalletWatch.sameAddress(p.safeAddress, safe) {
            nonces[p.ref] = p.nonce ?? .max
        }
        let asks = upcoming.filter { $0.source == SafeBridge.sourceName && nonces[$0.sourceRef ?? ""] != nil }
        if let next = asks.min(by: {
            let a = nonces[$0.sourceRef ?? ""] ?? .max, b = nonces[$1.sourceRef ?? ""] ?? .max
            return a == b ? $0.capturedAt < $1.capturedAt : a < b
        }) {
            openThing(next)
        } else if let action = warning.action, let url = URL(string: action.url) {
            openExternal(url)
        } else {
            // Your account, where your Safes and who signs them stand (prd §1738).
            chrome.walletSection = .yourAccount
        }
    }

    @ViewBuilder
    func walletSignaturesSection(upcoming: [Thing]) -> some View {
        let waiting = walletSignatureWarnings
        if !waiting.isEmpty {
            // Five rows, then one door (prd §1408).
            let open = walletSecurityOpen(.signatures)
            let shown = open ? waiting : Array(waiting.prefix(Self.walletHomeCap))
            walletCard(String(localized: "Signatures"), glyph: WalletWarning.Kind.safe.glyph, anchor: SecurityAnchor.signatures.id) {
                // One list row each, at the Wallet's pitch (prd §1482).
                ForEach(shown) { warning in
                    needsYouRow(glyph: warning.kind.glyph, critical: false,
                                title: warning.rowName ?? warning.title,
                                line: warning.rowLine ?? warning.subtitle) {
                        walletOpenSignature(warning, upcoming: upcoming)
                    }
                    .walletListRow()
                }
                walletSecurityDoor(.signatures, total: waiting.count)
            }
        }
    }

    /// A Signatures or Threats row: the one push row (prd §1482), its title
    /// wrapping to two lines (prd §1377), a bare glyph lead (prd §1272) —
    /// red for a threat (prd §1463).
    func needsYouRow(glyph: String, critical: Bool, title: String, line: String?,
                     leadTint: Color? = nil,
                     action: @escaping () -> Void) -> some View {
        DSPushRow(title: Text(verbatim: title),
                  subtitle: line.map { Text(verbatim: $0) },
                  action: action) {
            walletDoorLead(glyph, tint: leadTint ?? (critical ? DS.destructive : DS.brandInk))
        }
    }

    /// "Tell me below …" — the health line a borrow notifies under, one
    /// setting for every lending position (`DeFiRisk.alertLine`).
    @ViewBuilder
    var walletAlertLineMenu: some View {
        let line = DeFiRisk.alertLine
        Section(String(localized: "Tell me when health falls below")) {
            ForEach(DeFiRisk.alertChoices, id: \.self) { choice in
                Button {
                    UserDefaults.standard.set(choice, forKey: DeFiRisk.alertLineKey)
                    DSHaptic.success()
                    chrome.flash(String(localized: "You'll hear when a borrow falls below \(choice.formatted(.number.precision(.fractionLength(1...2))))"),
                                 tone: .success)
                } label: {
                    if choice == line {
                        Label(choice.formatted(.number.precision(.fractionLength(1...2))), systemImage: "checkmark")
                    } else {
                        Text(choice.formatted(.number.precision(.fractionLength(1...2))))
                    }
                }
            }
        }
    }

    // **THE SCOPE TOGGLE'S OWN SECTION IS GONE** (prd §547) — it is the lower
    // deck of `walletScopeRailSection`'s slab now. Two notes from it survive
    // because both are still true of the fused control:
    //
    // It reads `chrome.walletSections` rather than deriving presence at the
    // draw site: the publication is one value computed once per pass, and
    // re-deriving it here is how the strip and the sections it scopes come to
    // disagree about which scopes exist.
    //
    // **PINNING WAS TRIED AND DOES NOT WORK AS A HEADER** (prd §495,
    // 2026-08-27), and fusing does not change that. The strip scrolls away
    // with the crown — measured, entirely off screen — so the control that
    // scopes the room cannot be reached from inside the room it scopes.
    // `.plain` pins section headers, so `Section { EmptyView() } header: {
    // switcher }` looked like the fix that costs no height at rest and
    // therefore does not re-open §483 (which ruled this control OUT of
    // `roomControls`, where pinning it makes a fourth row of chips and pushes
    // the crown to 45% down the screen). It does not pin: a header only stays
    // while its own section has ROWS on screen, and this section has none, so
    // the header leaves with them. Verified on the device, not reasoned about.
    //
    // Pinning properly means making the slab the header of the section that
    // carries the SCOPE'S CONTENT — which differs per scope across a dozen
    // section builders — so it is a real refactor and its own ruling. What
    // ships is §495's return-to-head on a scope change, which removes the JUMP
    // without pretending to fix the reachability. Fusing makes that refactor
    // CHEAPER, since there is now one view to hoist instead of two.

    /// What this room publishes to the shell for §483's toggle — the scopes
    /// that have something. Which of them wanted you (the amber word, §1107)
    /// is deleted with the word's colour (prd §1252, user: "they need to be
    /// white … we don't need it"): Needs you on Home says it in a row.
    var walletSectionPublication: WalletSectionPublication {
        guard shape == .wallet else { return .init(sections: []) }
        // **EVERY SCOPE, ALWAYS (prd §611).** The five flags this used to
        // pass are now `walletScopeIsEmpty`, which decides between a scope's
        // figure and its empty state — the same expressions, one question,
        // so a chip can never lead somewhere blank (§483's Risk report).
        return .init(sections: WalletSection.present())
    }

    /// **THE SCOPE'S RENDER GATE, SPELLED ONCE.** Before §611 these five
    /// expressions were the strip's presence flags, and `wallet-section-selftest`
    /// guarded that each matched its section's own `if` — reported from a
    /// device as a Risk chip selected over an empty page, because `risk` was
    /// flagged on `!= nil` while the section drew on non-empty. They are the
    /// empty-state gate now and the guard is unchanged in spirit: a section
    /// that draws on a different condition than this names a scope that shows
    /// its figure AND its empty state, or neither.
    ///
    /// `permissions` is NOT `exposure.isEmpty` (prd §490): the scope draws for
    /// a wallet with no token grant at all but a Safe module or a 7702 delegate
    /// acting on it, so it reads the section's own holders.
    func walletScopeIsEmpty(_ section: WalletSection) -> Bool {
        switch section {
        // Subscriptions and Spending are decided by their own reading, in
        // their figure; Activity and Home's doors state their own count
        // (prd §1480), an empty one included.
        case .home, .subscriptions, .spending, .places, .fees, .roundUps,
             .activity, .yourAccount, .following, .needsYou, .permissions, .threats, .recoveryKey, .nodes,
             .watchlist, .watchedToken, .followedWallet:
            return false
        case .holdings, .positions, .apps, .nfts:
            return blockStream.els.isEmpty
        }
    }


    /// **THE SCOPES AN APP PICK CANNOT FILL (prd §1078, §1107).** Security is
    /// an address's reading, and an app pick clears it (§1067), so it is inert
    /// for every app. Holdings and Subscriptions are inert only when this app
    /// has nothing there: an exchange holds money, a card pays a subscription.
    /// Home never is. On All, nothing is inert: an empty
    /// scope there explains itself (§611).
    func walletInertSections(visible: [Thing], upcoming: [Thing]) -> Set<WalletSection> {
        // Spending reads the picked app's own rows (prd §1524, amending
        // §1468): a card's charges stand there, so it stays lit for an app
        // that spends, and dims for one that does not. Fees and Round-ups
        // are a wallet's: a card pays no gas.
        // Permissions, Threats and Your account are an address's readings,
        // which an app pick clears (§1067), as Security was.
        // Markets is what YOU watch, no account's, so it stays lit (§1519).
        var out: Set<WalletSection> = [.fees, .roundUps,
                                       .permissions, .threats, .yourAccount, .recoveryKey, .nodes]
        if case .app(let sources) = walletSpendingScope, sources.isEmpty {
            out.formUnion([.spending, .places])
        }
        // Privy's apps are Holdings' too (§1124), with money or without, and
        // so is an account an app read (§1341): every state stands there.
        if walletScopeIsEmpty(.holdings), walletSeatOwnHeld(visible).isEmpty,
           !visible.live.contains(where: { MoneyReceipt.isState(source: $0.source, ref: $0.sourceRef) }) {
            out.insert(.holdings)
        }
        if SubscriptionsReading.shared.items(in: walletSubscriptionSources).isEmpty {
            out.insert(.subscriptions)
        }
        // **AN APP THAT READS ONLY BALANCES HAS NO ACTIVITY (prd §1618 item
        // 5):** Acorns lands its accounts, states not moves, so its Activity
        // dims rather than open on "0 transactions this month".
        if !visible.live.contains(where: { !MoneyReceipt.isState(source: $0.source, ref: $0.sourceRef) }) {
            out.insert(.activity)
        }
        return out
    }

    /// An empty scope's list: rows with nothing in them (prd §769), at the
    /// room's row insets. The lead above already says the state, so VoiceOver
    /// skips these.
    /// A list still on its first read: a told bubble typing (canvas
    /// "Bubbles: refine and delight", 5), where it will stand.
    var walletTypingSection: some View {
        Section {
            HStack { DSTypingBubble(); Spacer(minLength: 0) }
                .walletStackRow()
        }
    }

    var walletSkeletonRowsSection: some View {
        Section {
            // In the bubble its rows will stand in (2026-12-15), never grey
            // bars loose on the page.
            DSSkeletonRows()
                .padding(.horizontal, DS.Space.s4)
                .padding(.vertical, DS.Space.s3)
                .background(SectionPanel.fill, in: DSBubble.list())
                .walletOpeningRow()
        }
    }

    // **THE FOLLOW DOOR UNDER AN EMPTY LIST IS DELETED (prd §1039).** §771
    // put "Follow address" under an empty Activity or Holdings list, where it
    // was the remedy and the only door in reach. Follow is a tile on every page
    // now, directly above the list, and a second control for one consequence
    // two inches below it is §190's "two doors, one place". NFTs keep theirs:
    // Choose collections is no tile.

    /// NFTs fill by choosing collections for the wallet in scope.
    @ViewBuilder
    var walletNFTDoorSection: some View {
        if let entry = nftShelfWallet {
            walletCard(String(localized: "NFTs"), glyph: Self.nftGlyph) {
                DSPushRow(title: Text("Choose collections"), tint: DS.pickInk, opens: false,
                          action: {
                              feedSheet = .nftPicks(address: entry.address,
                                                    label: entry.label.isEmpty ? entry.short : entry.label)
                          }) {
                    walletDoorLead("square.grid.2x2")
                }
                .walletListRow()
            }
        }
    }

    /// **EVERY ACCOUNT CAN CHOOSE (prd §1503, user: "when i click NFTs now it
    /// is empty but we used to have a way for a user to show their NFTs").**
    /// With several wallets and none picked, the shelf has no one wallet to
    /// speak for (§387) and the page drew nothing, not even its door. It
    /// offers each instead: You first, then every wallet you follow.
    @ViewBuilder
    var walletNFTChooseEachSection: some View {
        let own = YourAccountDemo.shownAddress
        let followed = wallet.addresses.filter { !Self.isYourAccount($0.address) }
        walletCard(String(localized: "Choose collections"), glyph: Self.nftGlyph) {
            if let own {
                // Named as Home names it (user, 2026-10-25: "should both say
                // your account"; Home's door is the section's label, §1536).
                walletNFTChooseRow(address: own, name: String(localized: "Account"))
            }
            ForEach(followed, id: \.address) { entry in
                walletNFTChooseRow(address: entry.address, name: entry.label.isEmpty ? entry.short : entry.label)
            }
        }
    }

    func walletNFTChooseRow(address: String, name: String) -> some View {
        Button {
            DSHaptic.selection()
            feedSheet = .nftPicks(address: address, label: name)
        } label: {
            DSFeedRow(name: name, trailingBesideLine: true) {
                WalletFace(address: address, size: DS.Face.row, circular: true)
            } trailing: { EmptyView() }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .walletListRow()
    }

    /// The NFTs group's mark, the door's and the list's one header.
    static let nftGlyph = "photo.on.rectangle.angled"

    /// The 26pt disc every verb row in this room leads with.
    func walletDoorLead(_ glyph: String, tint: Color = DS.brandInk) -> some View {
        ZStack {
            // Bare and pink (prd §1272): no disc behind the glyph.
            Color.clear
                .frame(width: DS.Face.row, height: DS.Face.row)
            Image(systemName: glyph)
                .accessibilityHidden(true)
                .dsGlyph(.body, weight: .semibold)
                .foregroundStyle(tint)
        }
    }

    struct WalletSectionPublication: Equatable {
        var sections: [WalletSection]
    }

    // MARK: - The wallet room's section headers

    /// A named block of the wallet room (2026-08-20, user ruling: *"should
    /// there be section headers between things"*).
    ///
    /// The room stacks up to nine live-state cards before the stream, and its
    /// arc — what you hold, what it's doing, who can reach it, what's ahead —
    /// existed only in the `.wallet` case's own comments. On screen it read as
    /// nine slabs of equal weight with no landmarks: no orientation, no sense
    /// of how much was left, which is what "it seems like a long feed" is
    /// describing. These are the landmarks.
    ///
    /// **The card labels STAY.** A header names the block; a card's own
    /// `WalletSectionLabel` distinguishes it from its SIBLINGS inside that
    /// block — "Lending", "Liquidity" and "Perps" all sit under "What it's
    /// doing" and are indistinguishable without their names. The one label
    /// that goes is `walletComingUpSection`'s, which said exactly what its
    /// header now says (§208: never say one thing twice).
    ///
    /// **The grammar is the stream's own day header**, verbatim — `heading24`
    /// in primary ink at the same insets. That is deliberate on two counts:
    /// this room already had a group-header tier and it was the day names, so
    /// "What you hold" and "Today" are peers because they ARE peers (both are
    /// top-level blocks of one room); and a second, smaller tier would mean
    /// inventing a rung the ramp doesn't carry between `heading24` and
    /// `label12`, for one screen.
    ///
    /// **Never rendered over nothing.** Every card here self-gates, so a
    /// header emitted unconditionally would promise content on the wallets
    /// that have least of it — a "What it's doing" over a wallet with no
    /// positions is worse than no header at all, because a header is a claim
    /// that something follows. Hence the hoisted predicates below: each one
    /// asks the same question its cards ask, so the header and the block can
    /// never disagree.
    ///
    /// The hero (balance + flow) deliberately gets NO header — a title above
    /// the first thing on a screen is noise, and the room's own name is the
    /// chip you tapped to get here.
    func walletGroupHeader(_ title: String) -> some View {
        Section {
            Text(title)
                .dsText(.heading24)
                .foregroundStyle(DS.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                // Index 0 so the header LEADS its block's stagger rather than
                // popping in ahead of it — every other row in this room wears
                // this entrance, and a header that didn't would be the one
                // thing on screen that arrives without the wave.
                .modifier(rowEntrance(0))
                .padding(.leading, DS.Space.s4)
                // s8 above, s1 below (2026-08-22). At s6/s1 the header sat
                // 24 from the card it left and 14 from the card it names —
                // near enough to even that it read as floating between the
                // two rather than belonging to the one below. The gap above
                // has to beat the gap below by enough to be seen doing it;
                // 32 against 14 is that. (Below is s1 plus the next card's
                // own s3, which is why this is not simply doubled.)
                .padding(.top, DS.Space.s8)
                .padding(.bottom, DS.Space.s1)
                .listRowInsets(EdgeInsets())
                .feedRowBackground()
                .listRowSeparator(.hidden)
        }
    }

    /// The picked-NFT shelf's wallet, or nil when the shelf draws nothing.
    ///
    /// Hoisted out of the NFT drawing (2026-08-20; the drawing went with its tile, prd §1048) so the "What you hold"
    /// header can ask whether that block has a second card without restating
    /// the gate — two copies of this condition is how a header starts
    /// appearing over an absent shelf.
    var nftShelfEntry: WalletStore.WatchedAddress? {
        guard let entry = nftShelfWallet else { return nil }
        // Gated on state the ROOM owns (`nftHasCollections`, filled by
        // `loadWalletLive`), never on state the card would have to be alive to
        // fetch — see that function for the pruning trap this avoids.
        guard DemoMode.isActive || nftHasCollections
                || WalletNFTStore.shared.hasPicks(wallet: entry.address)
        else { return nil }
        return entry
    }

    /// Does the "What you hold" block have anything in it — the treemap, the
    /// NFT list under it (prd §1048), or both.
    var walletHoldsSomething: Bool {
        !blockStream.els.isEmpty || nftShelfEntry != nil
    }

    /// Where the money moved (2026-08-01, `WalletFlowBand`) — inflows, the
    /// wallet, outflows, sized by what each was worth when it moved.
    ///
    /// Sits directly under the balance card ON PURPOSE, ahead of the treemap:
    /// the crown number's own delta pill and sparkline raise the question
    /// ("it moved — where to?") and this is the answer, so putting the
    /// composition map between cause and effect would separate them for no
    /// gain. It follows the balance card's own window, so the two can never
    /// describe different periods on one screen.
    ///
    /// Whose NFT shelf this room draws (2026-08-15, prd §387) — the scoped
    /// wallet, or the sole watched one.
    ///
    /// nil when several wallets are merged, and the shelf then draws nothing:
    /// a pick is made PER WALLET, so a merged shelf would have to say whose
    /// each piece is, and this room already declines to speak for merged
    /// wallets rather than invent an attribution (the flow band's portrait
    /// used the same reasoning until §771 drew its empty state as a skeleton). The wallet switcher is pinned above
    /// the room, so narrowing to one is a tap away.
    var nftShelfWallet: WalletStore.WatchedAddress? {
        let watched = wallet.addresses
        if let selectedWallet {
            // The demo's own account is no watched wallet (prd §1671), and its
            // shelf is the demo's drawn pieces whoever holds them (§483).
            if DemoMode.isActive, YourAccountDemo.isDemo(selectedWallet) { return watched.first }
            return watched.first { WalletWatch.sameAddress($0.address, selectedWallet) }
        }
        // **UNSCOPED FALLS BACK TO THE FIRST WALLET WITH PICKS, not to nil**
        // (2026-08-26, prd §483). The old `count == 1` rule predates the NFTs
        // SCOPE existing: it was written when this card sat inside one long
        // room, where showing one wallet's art unscoped would have been a
        // silent claim about all of them. As a scope it is worse than
        // conservative, it is broken — anybody watching two wallets got a
        // chip that could never appear, however many collections they had
        // picked, with no way to find out why short of unwatching a wallet.
        //
        // The pick book is what makes the fallback honest: a wallet only
        // qualifies here because its owner named collections FOR it, so the
        // shelf is answering a question that was actually asked. Watch order,
        // never "the one with the most" — a shelf that reshuffles when an
        // airdrop lands reads as broken (§292's total-order rule).
        if watched.count == 1 { return watched.first }
        // The demo has no pick book by ruling (§387 — a picker there teaches a
        // decision that evaporates), so the pick test below would always fail
        // and the scope could never appear in the one place it MUST (the demo
        // is the north star, and a scope invisible there is a feature nobody
        // sees).
        if DemoMode.isActive { return watched.first }
        return watched.first { WalletNFTStore.shared.hasPicks(wallet: $0.address) }
    }

    /// The collections behind the quad, one row each (prd §483, 2026-08-26).
    ///
    /// A separate section rather than a `layout` branch inside one call so the
    /// room's own rule holds: ONE drawing in the slot, ONE list below, and the
    /// slot is height-clipped while the list is not. Both read the same
    /// cached pick fetch, so the pair costs one network read, not two.
    ///
    /// **No price on these rows**, which is the whole reason they can say what
    /// they say: §387 refused a floor and §481 refused it again, on the same
    /// ground — a floor is a bid on the thinnest book in this app, it moves
    /// without you, and printing one puts a number people believe (§83)
    /// beside art somebody keeps for reasons that are not the number. The
    /// shelf stores no value anywhere, so there is nothing here to round.
    @ViewBuilder
    var walletNFTListSection: some View {
        if let entry = nftShelfEntry {
            // **THE COLLECTIONS STAND UNDER THEIR NAME (prd §1338).** They drew
            // as bare rows below the Apps card, reading as Apps that had
            // fallen out of it.
            walletCard(String(localized: "NFTs"), glyph: Self.nftGlyph) {
                WalletNFTCollectionRows(
                    wallet: entry.address,
                    onEdit: { feedSheet = .nftPicks(address: entry.address,
                                                    label: entry.label.isEmpty ? entry.short : entry.label) },
                    onOpen: { collection, name in
                        route.pushBridge(.nftCollection(wallet: entry.address, collection: collection, name: name))
                    })
                    .walletStackRow()
            }
        }
    }

    /// Security's second group — everything that can act as one of your
    /// wallets (prd §514; Permissions' until §1107).
    ///
    /// Separate from `walletApprovalsSection` because the two come from
    /// different reads: a grant opens its own prepare card (live allowance,
    /// revoke calldata, a Revoke.cash door) and a delegate its own sheet
    /// (prd §1594), whose Revoke opens the wallet app that set it.
    @ViewBuilder
    var walletActingSection: some View {
        let holders = WalletPermissionsSource.holders(exposure: walletLive.exposure,
                                                      acting: walletLive.acting)
        if !WalletPermissions.actingHolders(holders).isEmpty {
            walletCard(String(localized: "Delegations"), glyph: WalletWarning.Kind.delegation.glyph, anchor: SecurityAnchor.delegations.id) {
                WalletActingPartiesRows(holders: holders,
                                        cap: Self.walletHomeCap, open: walletSecurityOpen(.delegations),
                                        more: { walletSecurityToggle(.delegations) },
                                        onOpen: { key in
                                            if let d = WalletDelegation.find(key, in: walletLive.acting) {
                                                feedSheet = .delegation(d)
                                            }
                                        })
                    .modifier(rowEntrance(2))
                    .walletStackRow()
                    .task(id: holders.count) { delegationSheetProbe() }
            }
        }
    }

    private func walletOpenGrant(_ grant: WalletApprovalExposure.Grant) {
        guard let thing = walletLive.activeApprovals.first(where: { $0.isLive && $0.id == grant.thingID })
        else {
            // A row whose thing a foreground heal tombstoned between the read
            // and the tap: said, never silence.
            chrome.flash(String(localized: "That grant is no longer here."), tone: .failure)
            return
        }
        feedSheet = .thing(thing, walk: .none)
    }

    /// Permissions opens on what apps can spend of yours: the priced grants'
    /// sum, and who has no limit in the amber the rows say it in. Nothing
    /// priced says how many apps instead, never $0.
    @ViewBuilder
    var walletPermissionsOpening: some View {
        let exposure = walletLive.exposure
        if !exposure.isEmpty {
            let open = exposure.all.filter { $0.unlimited || $0.forAll }
            let spenders = Set(exposure.all.map(\.spender)).count
            Section {
                DSOpening(spacing: DS.Space.s1) {
                    if exposure.total >= 1 {
                        DSTypedHead(caption: String(localized: "Apps can spend"),
                                    figure: WalletValue.exactMoney(exposure.total.rounded()))
                    } else {
                        DSTypedHead(caption: String(localized: "Apps with access"), figure: spenders.formatted())
                    }
                    if let first = open.first {
                        let names = Set(open.map(\.spender)).count
                        Text(verbatim: names == 1 ? String(localized: "\(first.spender) has no limit")
                                                  : String(localized: "\(names) have no limit"))
                            .dsText(.fact15).foregroundStyle(DS.attentionInk)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                .walletOpeningRow()
            }
        }
    }

    /// Taking access back, as your replies: the oldest grant to look at, then
    /// every one your own account can revoke, in one transaction a network.
    @ViewBuilder
    var walletApprovalReplies: some View {
        let revocable = Set(walletRevocable.keys)
        let oldest = walletLive.exposure.oldestWorthReviewing
        let acts: [DSReplyActs.Act] =
            (oldest.map { grant in
                [.init(String(localized: "Review the oldest grant"),
                       // Second to the other act; alone, it is the act.
                       quiet: revocable.count > 1) { walletOpenGrant(grant) }]
            } ?? [])
            + (revocable.count > 1
               ? [.init(walletRevoking?.word ?? String(localized: "Revoke all \(revocable.count)"),
                        id: "revoke-all", waits: walletRevoking != nil) { walletRevoke(Array(revocable)) }]
               : [])
        if !acts.isEmpty { walletReplies(acts, named: true) }
    }

    /// Approvals — what someone else can still move (2026-08-03, prd §292).
    ///
    /// Security's third group (prd §1107): it says who else can reach your
    /// money, beside what acts as you and the transfers made to fool you.
    /// Nothing renders without a live grant, which on most wallets is most of
    /// the time.
    ///
    /// The tap resolves the grant back to its `Thing` HERE rather than in the
    /// card, and re-checks `isLive` at the moment of the tap: a foreground
    /// heal can delete an approval row between the card being built and the
    /// finger landing (corollary 4's stale-array window, one layer up).
    @ViewBuilder
    var walletApprovalsSection: some View {
        // Every grant, the box's largest too: the pack names no one (prd §1654).
        let exposure = walletLive.exposure
        let revocable = Set(walletRevocable.keys)
        if !exposure.isEmpty {
            walletCard(String(localized: "Approvals"), glyph: WalletWarning.Kind.approval.glyph,
                       anchor: SecurityAnchor.approvals.id) {
                WalletApprovalExposureCard(exposure: exposure,
                                           cap: Self.walletHomeCap, open: walletSecurityOpen(.approvals),
                                           more: { walletSecurityToggle(.approvals) },
                                           revocable: revocable, revoking: walletRevoking,
                                           revoke: { walletRevoke([$0.thingID]) },
                                           onOpen: walletOpenGrant)
                .modifier(rowEntrance(2))
                .walletStackRow()
            }
        }
    }

    /// Lending — Aave and Morpho for the wallets in scope, in ONE card as two
    /// rows (prd §212, 2026-07-25). They were two full cards until this pass;
    /// they were never two subjects, just two providers of one. The treemap
    /// says what you HOLD, this says what you OWE — which is why it earns a
    /// seat here rather than staying two taps down. Nothing renders without a
    /// position on either.
    /// Whether `walletDeFiSection` will draw — the gate spelled once so the
    /// Worth-a-look sheet's walk door and the card it points at can't disagree
    /// (prd §449).
    var hasLendingCard: Bool {
        !walletLive.positions.isEmpty || !walletLive.morpho.isEmpty
    }

    /// **THE APPS THAT HOLD A WALLET FOR YOU, IN HOLDINGS (prd §1124, user:
    /// "the app list should be in holdings").** Privy's room led with its apps
    /// (§803e); the merge (§1048) put that head behind an app pick, and an app
    /// pick with money draws the balance in its place (§1069), so the list
    /// drew nowhere. It is Holdings' third group: the apps holding money by
    /// value, then the ones used lately, newest use first. Read off the rows,
    /// not `PrivyHomeStore`, so the hide and show-empty choices hold (`shows`)
    /// and the demo, whose store is never filled, draws it too.
    func walletAppRows(_ things: [Thing]) -> [FeedRow] {
        let store = PrivyHomeStore.shared
        let apps = things.filter { $0.sourceRef?.hasPrefix(PrivyHomeFeed.refPrefix) == true }
        // Typed steps: the one-chain form type-checked in Debug and timed out
        // in the Release archive (build 756).
        typealias Ranked = (row: FeedRow, usd: Double, used: Date)
        var ranked: [Ranked] = []
        for thing in apps {
            let ref: String = thing.sourceRef ?? ""
            let usd: Double = store.usd(ref) ?? 0
            let active: Date? = store.byRef[ref]?.lastActiveAt
            let used: Date = active ?? thing.capturedAt
            ranked.append((row: FeedRow.single(thing), usd: usd, used: used))
        }
        ranked.sort { (a: Ranked, b: Ranked) -> Bool in
            if a.usd != b.usd { return a.usd > b.usd }
            return a.used > b.used
        }
        return ranked.map { (r: Ranked) -> FeedRow in r.row }
    }

    /// What an app picked holds as it read it (prd §1618 item 2): its apps
    /// (Privy) then its accounts (Acorns, Splits), each by the figure the read
    /// gave, or none. One tile per row; the map never sums them (§1341: two
    /// reads may name the same money).
    func walletSeatHeld(_ things: [Thing]) -> [HoldingsTreemap.Holding] {
        let store = PrivyHomeStore.shared
        let rows = Self.things(walletAppRows(things)) + Self.things(walletAccountRows(things))
        // A tile's id is its name, and the map is keyed by id: one row per
        // ref (a row synced twice is one app), and a name two apps share
        // takes a number ("Mint 2"), so neither tile hides the other.
        var refs = Set<String>()
        var names: [String: Int] = [:]
        var out: [HoldingsTreemap.Holding] = []
        for thing in rows where thing.isLive {
            let ref = thing.sourceRef ?? ""
            guard refs.insert(ref.isEmpty ? thing.id.uuidString : ref).inserted else { continue }
            let name = TitleSeam.split(thing.title).name
            let seen = (names[name] ?? 0) + 1
            names[name] = seen
            let usd = thing.priceValue ?? store.usd(ref) ?? 0
            out.append(HoldingsTreemap.Holding(id: seen == 1 ? name : "\(name) \(seen)", usd: usd, route: nil,
                                               display: usd > 0 ? nil : thing.content.isEmpty ? nil : thing.content))
        }
        return out
    }

    /// **WHAT AN APP HOLDS THAT NO ROW CARRIES (prd §1702, §1703).** The
    /// picked app's own holdings (`walletSeatItems`). On that app's pick
    /// only, and never added to anything: it is either already in the
    /// Wallet's number (a card's wallet, a Cash safe) or in no total by rule
    /// (`wallet-total-audit.py`, §1702, §1703). Privacy Pools' private money
    /// is Holdings' Private section's, never a pick's (prd §1738).
    func walletSeatOwnHeld(_ things: [Thing]) -> [HoldingsTreemap.Holding] {
        walletSeatItems(things).map {
            .init(id: $0.name, usd: $0.usd, route: nil, display: $0.usd > 0 ? nil : $0.figure)
        }
    }

    /// The app picked's own holdings, as its read left them (prd §1702,
    /// §1703; `SeatHoldings`): Plasma One's card, ENS's names, CardPointers'
    /// cards, MetaMask Card's "Can spend", Privacy.com's limits, ether.fi's
    /// Cash accounts, Rocket Money's accounts (§1704). Empty
    /// for every other app.
    func walletSeatItems(_ things: [Thing]) -> [SeatHoldings.Item] {
        guard let source = selectedSeat?.source else { return [] }
        switch source {
        case PlasmaOneCard.source:
            guard let card = walletPlasmaOneCard else { return [] }
            return [.init(name: String(localized: "Card balance"), usd: card.amount, figure: nil)]
        case ENSWatch.source:
            return SeatHoldings.ens(things.filter { $0.source == source }
                .map { (ref: $0.sourceRef, title: $0.title, live: $0.isLive) })
        case CardPointersIngest.source:
            return SeatHoldings.cardPointers(things.filter { $0.source == source }.map {
                (card: $0.authorHandle ?? $0.title.components(separatedBy: " · ").first,
                 done: $0.mark == .done, live: $0.isLive)
            })
        case MetaMaskCardBridge.source:   return SeatHoldingsStore.items(.metaMask)
        case WalletCards.privacySource:   return SeatHoldingsStore.items(.privacy)
        case EtherFiCash.source:          return SeatHoldingsStore.items(.etherFi)
        case RocketMoneyLive.source:      return SeatHoldingsStore.items(.rocketMoney)
        default:                         return []
        }
    }

    /// The Plasma One card's balance as its last read left it (prd §1702).
    var walletPlasmaOneCard: (amount: Double, at: Date)? {
        PlasmaOneCard.balance(watched: Set(WalletStore.shared.addresses.map { $0.address.lowercased() }))
    }

    /// What `walletSeatOwnHeld`'s map counts, in the app's own unit.
    var walletSeatOwnNoun: (Int) -> String {
        switch selectedSeat?.source {
        case PlasmaOneCard.source?, CardPointersIngest.source?, WalletCards.privacySource?:
            return { $0 == 1 ? String(localized: "card") : String(localized: "cards") }
        case ENSWatch.source?:
            return { $0 == 1 ? String(localized: "name") : String(localized: "names") }
        case EtherFiCash.source?, RocketMoneyLive.source?:
            return { $0 == 1 ? String(localized: "account") : String(localized: "accounts") }
        case MetaMaskCardBridge.source?:
            return { $0 == 1 ? String(localized: "card") : String(localized: "cards") }
        default:
            return { $0 == 1 ? String(localized: "token") : String(localized: "tokens") }
        }
    }

    /// The map of `walletSeatHeld`: sized by what each read, one size each
    /// when none read a figure (a count, as a devnet's, prd §949).
    func walletSeatHeldMap(_ held: [HoldingsTreemap.Holding], apps: Bool,
                           noun: ((Int) -> String)? = nil) -> some View {
        let priced = held.contains { $0.usd > 0 }
        let sized = priced ? held.filter { $0.usd > 0 } : held.map { .init(id: $0.id, usd: 1, route: nil, display: $0.display) }
        let noun = noun?(held.count) ?? (apps ? (held.count == 1 ? String(localized: "app") : String(localized: "apps"))
            : (held.count == 1 ? String(localized: "account") : String(localized: "accounts")))
        return HoldingsTreemap(total: String(held.count), caption: noun,
                               holdings: sized, showsShares: priced)
    }

    /// **AN ACCOUNT'S BALANCE STANDS IN HOLDINGS (prd §1341, user, of an
    /// Acorns account under Transactions: "this is terrible").** What an app
    /// holds for you, as it last read it — an Acorns account, a Splits
    /// team's account — beside the apps that made you a wallet (§1124), never
    /// in the list of what happened. Not counted in the total: Acorns reads
    /// two endpoints that may each name the same money, unmeasured (§780b).
    func walletAccountRows(_ things: [Thing]) -> [FeedRow] {
        things.filter {
            MoneyReceipt.isState(source: $0.source, ref: $0.sourceRef)
                && $0.sourceRef?.hasPrefix(PrivyHomeFeed.refPrefix) != true
        }
        .sorted { ($0.source, $0.title) < ($1.source, $1.title) }
        .map(FeedRow.single)
    }

    @ViewBuilder
    func walletAccountsSection(_ rows: [FeedRow], nextEventID: UUID?, apart: Bool = false) -> some View {
        if !rows.isEmpty {
            // Under Linked's counted accounts these say they are not counted
            // (2026-12-07): they ran on from the list with no name.
            walletCard(apart ? String(localized: "Not in your total") : WalletSection.apps.label, glyph: "banknote") {
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
                    if case .single(let item) = row.kind, let thing = item.live {
                        shapedListRow(thing, index: i, nextEventID: nextEventID, air: Self.rowAir)
                    }
                }
            }
        }
    }

    /// **POSITIONS, UNDER THE TOKENS IN HOLDINGS (prd §1107).** Positions was
    /// its own tile; it is Holdings' second group now, under one header (the
    /// world's word, user: "call it positions"): lending first, closest to
    /// liquidation first, each borrow saying how far it can fall — the
    /// sentence the Risk tile carried — then perps, which state their own
    /// distance, then liquidity, then AZTEC staked on Aztec (§1277), then
    /// orders held on zFi's boards (§1281). Nothing renders without a position.
    @ViewBuilder
    var walletPositionsSections: some View {
        let lending = hasLendingCard
        let perps = !walletLive.hyperliquid.positions.isEmpty
        let liquidity = !walletLive.uniswap.isEmpty
        let staking = !walletLive.aztecStaking.isEmpty
        let orders = !walletLive.zfiOrders.isEmpty
        if lending || perps || liquidity || staking || orders {
            walletCard(String(localized: "Positions"), glyph: "building.columns") {
                // **ONE COLUMN, ONE RHYTHM (prd §1338, user: the gaps).** The
                // five kinds were five list rows, each padding its own foot,
                // so the air between two kinds was three times the air
                // between two rows. They stand in one stack now, every row
                // the same distance from the next.
                VStack(alignment: .leading, spacing: 0) {
                    if lending {
                        WalletLendingCard(aave: walletLive.positions, morpho: walletLive.morpho,
                                          falls: walletLendingFalls,
                                          lineMenu: { AnyView(walletAlertLineMenu) })
                    }
                    if perps { WalletPerpsCard(book: walletLive.hyperliquid) }
                    if liquidity { WalletLiquidityCard(book: walletLive.uniswap) }
                    if staking { WalletAztecStakingCard(book: walletLive.aztecStaking) }
                    if orders { WalletZFiOrdersCard(book: walletLive.zfiOrders) }
                }
                .modifier(rowEntrance(2))
                .walletStackRow()
            }
        }
    }

    /// Positions' opening: what you put in, then what you borrowed against
    /// it. **Never one net worth** (`WalletComposition`, prd §240): whether a
    /// debt subtracts is yours to say, so both stand. What no price covers
    /// (AZTEC staked) is its row's alone; with nothing priced, the count.
    var walletPositionsFigure: some View {
        let all = WalletComposition.from(aave: walletLive.positions, morpho: walletLive.morpho,
                                         uniswap: walletLive.uniswap,
                                         hyperliquid: HyperliquidDeFi.Book(
                                            perpAccountValue: walletLive.hyperliquid.perpAccountValue),
                                         aerodrome: AerodromeDeFi.Book())
        let count = walletPositionCount
        return DSOpening {
            if all.hasDeposited {
                DSTypedHead(caption: String(localized: "In positions"),
                            figure: WalletValue.exactMoney(all.deposited),
                            line: all.hasOwed
                                ? String(localized: "\(WalletValue.exactMoney(all.owed)) borrowed") : nil)
            } else if all.hasOwed {
                DSTypedHead(caption: String(localized: "Borrowed"), figure: WalletValue.exactMoney(all.owed))
            } else {
                DSTypedHead(caption: String(localized: "Positions"), figure: count.formatted())
            }
        }
        .dsOpeningEdge()
    }

    /// Each borrowing protocol's closest position, in words a row can carry
    /// ("can fall 24%", `WalletRiskScale.shortFall`), read off the same
    /// entries the Risk tile drew, so the sentence and the old bars agree.
    var walletLendingFalls: [String: String] { walletLendingWorst.compactMapValues(WalletRiskScale.shortFall) }

    /// The borrow nearest its line, as Holdings says it: "Morpho can fall 24%".
    var walletNearestFall: String? {
        walletLendingWorst.min { $0.value.headroom < $1.value.headroom }
            .flatMap { name, entry in WalletRiskScale.shortFall(entry).map { "\(name) \($0)" } }
    }

    /// Whether a borrow is near enough its line to warn, by the margin its
    /// own row goes amber at: one warning, one colour on both pages.
    var walletBorrowAtRisk: Bool {
        (walletLive.positions.compactMap(\.healthFactor) + walletLive.morpho.positions.compactMap(\.healthFactor))
            .contains { $0 < WalletLendingCard.riskMargin }
    }

    private var walletLendingWorst: [String: WalletRiskScale.Entry] {
        let entries = WalletRiskScaleSource.entries(aave: walletLive.positions,
                                                    morpho: walletLive.morpho,
                                                    hyperliquid: walletLive.hyperliquid)
        var worst: [String: WalletRiskScale.Entry] = [:]
        for entry in entries {
            let parts = entry.id.split(separator: ":", omittingEmptySubsequences: false)
            let name: String
            switch parts.first {
            case "aave" where parts.count > 1: name = String(parts[1])
            case "morpho": name = "Morpho"
            default: continue
            }
            if let held = worst[name], held.headroom <= entry.headroom { continue }
            worst[name] = entry
        }
        return worst
    }


    /// What's still ahead in this room — the in-scope things carrying a future
    /// `dueAt`, soonest first (2026-07-31).
    ///
    /// These rows were effectively invisible, and it took two separate
    /// mechanisms to hide them. `dayGroups` DROPS future-dated things by
    /// design ("what's still ahead lives on Home's Coming up lane, not here",
    /// 2026-07-19) — but that lane retired with the Home board in §131, so
    /// what it pointed at no longer exists. And these particular rows dodge
    /// that drop only to land in a worse place: `AerodromeDeFi`,
    /// `HyperliquidDeFi` and `ENSExpiry` all stamp `capturedAt: .now` and
    /// carry the deadline on `dueAt`, reconciling the row IN PLACE as the date
    /// moves — so a vote window that first landed three weeks ago sorts three
    /// weeks down a stream ordered by arrival, far past the five-row preview,
    /// no matter how soon it closes.
    ///
    /// Which is the whole problem: a weekly vote deadline and a lock expiry
    /// are the two rows in this room where being late is the only failure
    /// mode, and they were the two least likely to be seen.
    ///
    /// **THEY ARE THE "COMING UP" SCOPE NOW, AND HOME IS ONLY WHAT HAPPENED
    /// (prd §1041, user: "its own tile").** Every one, uncapped — the
    /// three-row cap was for the head of a history feed, and this is a scope
    /// of its own — soonest first, which is the point of the scope. They
    /// leave Home's stream whole, so a deadline is never read as a move.
    ///
    /// **WHAT IS STILL PENDING LEADS IT (prd §1048, step 4).** The folded apps
    /// carry things that are waiting with no date to wait for: a Safe
    /// transaction still in the queue (`SafeBridge.pendingSnapshot`, the
    /// loop-closer's own state, because a queued row keeps its old tags after
    /// it executes) and a Privacy Pools deposit not yet cleared. They are
    /// "now", so they come before anything dated, newest first. Peer's open
    /// trades and Rocket Money's bills are not here: neither stores a pending
    /// item or a due date the room could read.
    ///
    /// **THE PENDING RULE IS `WalletNeedsYou.waiting`** (prd §1327 item 9):
    /// Day gathers the Wallet's Needs you through the same function, so the
    /// two lists can never disagree.
    func walletUpcoming(_ visible: [Thing]) -> [Thing] {
        let now = Date.now
        // A row you marked as seen leaves, until its date moves (`NeedsYouSeen`).
        let seen = NeedsYouSeen.shared
        let live = visible.live.filter { !seen.contains($0.id, due: $0.dueAt) }
        let safe = walletSafePending
        let zfi = walletLive.zfiOrders
        let pending = live.filter { thing in
            WalletNeedsYou.waiting(source: thing.source, ref: thing.sourceRef, tags: thing.tags,
                                   capturedAt: thing.capturedAt, safePending: safe, zfi: zfi, now: now)
        }
        .sorted { $0.capturedAt > $1.capturedAt }
        // A bill that repeats is Subscriptions' (prd §1105), never two tiles'.
        // A date months out is not waiting on you (`WalletNeedsYou.dueHorizon`).
        let dated = live
            .filter { WalletNeedsYou.dueSoon($0.dueAt, now: now) && !SubscriptionsSource.isBill($0, now: now) }
            .sorted { ($0.dueAt ?? .distantFuture) < ($1.dueAt ?? .distantFuture) }
        return pending + dated
    }

    /// **SUBSCRIPTIONS' BOX (prd §1105, §1111): what they cost a month, one
    /// line, and the five weeks as a calendar** (`WalletSubscriptionsFigure`), a face on
    /// each renewal's day. No subscription draws the scope's empty state
    /// (§769) once the reading has landed, and nothing before it.
    @ViewBuilder
    var walletSubscriptionsFigure: some View {
        let reading = SubscriptionsReading.shared
        let subscriptions = reading.items(in: walletSubscriptionSources)
        if subscriptions.isEmpty {
            if reading.read {
                WalletScopeEmptyFigure(section: .subscriptions)
            } else {
                Color.clear
            }
        } else {
            // Statement's own line, when its reading is in hand (live month).
            let spent = SpendingReading.shared
            WalletSubscriptionsFigure(subscriptions: subscriptions,
                                      monthly: reading.total(of: subscriptions),
                                      charged: spent.read && spent.month == nil && spent.window == .month
                                          ? spent.page.subscriptions.reduce(0) { $0 + $1.usd } : nil)
        }
    }

    // `walletComingUpSection` — the deadlines' own card, drawn nowhere since
    // §483 parked it — is deleted: Coming up is a scope now (prd §1041),
    // its rows under the feed's day headers and its figure in the box.

    /// "Closes Thursday" / "In 3 weeks" — when the deadline lands, in the
    /// grain that's actually useful at that distance. Guarded internally
    /// because it takes a raw `Thing` from a call site that may re-evaluate
    /// (corollary 4's rule for shared helpers).
    ///
    /// Forwards to `FeedLedeFace.dueLine` (prd §389 amendment) so the cover's
    /// countdown and this one are the same formatting — they sit on the same
    /// screen, often about the same thing, and two copies is where a countdown
    /// quietly starts disagreeing with itself depending on where you read it.
    static func dueLine(_ thing: Thing) -> String? {
        guard thing.isLive, let due = thing.dueAt else { return nil }
        return FeedLedeFace.dueLine(due)
    }


    /// The newest few transactions, drawn INSIDE the balance card
    /// (2026-08-18, user ruling: "the real answer is the user will want to see
    /// them above the fold").
    ///
    /// **Not a second row anatomy.** These are `BandRow`s with the money
    /// column, byte-identical to what the stream below draws, because §212's
    /// law for this room is one row shape and a compact variant here would be
    /// the second. So a row reads the same whether you meet it up top or two
    /// screens down, and the fold's rows and this card's can never disagree
    /// about how a transfer looks.
    ///
    /// **The door is the section label's count-link, not a centred see-all
    /// row.** `WalletRowChevron`'s own note records that this room once
    /// carried six grammars for "there's more" and that exactly two survived
    /// the §212 pass — a chevron on a row, and a count-link on a section
    /// label. This is the second one, at its documented shape.
    ///
    /// **Every row it takes, the stream gives up** (see the `.wallet` case's
    /// `led` set), so nothing is said twice and nothing is hidden: the rest of
    /// the stream still reads below, and the full history is one tap away.
    @ViewBuilder
    func walletTodayCard(_ rows: [Thing], streamTotal: Int) -> some View {
        // Only when there IS more behind it — a wallet whose whole history is
        // these three rows would otherwise get a door onto what it can already
        // see (the honesty rule's dead-control clause).
        let hasMore = streamTotal > rows.count
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            WalletSectionLabel(
                title: walletLatestLabel(rows),
                // NO COUNTER (user ruling, prd §483: *"we can just say see all
                // activity or see activity. we dont need a counter"*). The
                // number was a second fact competing with the verb, and it is
                // the one that changes every sync.
                trailingTitle: hasMore ? String(localized: "See activity") : nil,
                onTapTrailing: hasMore
                    ? { route.pushBridge(.walletHistory(scope: walletHistoryScope)) }
                    : nil)
            ForEach(Array(rows.keyed.enumerated()), id: \.element.id) { i, item in
                // `live` INSIDE the closure, before any read (corollary 3):
                // this re-evaluates against the array it already holds when a
                // heal's delete lands.
                if let thing = item.live {
                    Button {
                        openThing(thing)
                    } label: {
                        BandRow(thing: thing, moneyColumn: true, rippleIndex: i)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                    .dsHover()
                    .macHoverLift()
                }
            }
        }
        // **NO SURFACE (user ruling, prd §483: *"we need to put the
        // transactions that are showing outside of a card, remember we are
        // going to the restrained design?"*).** The rows sit bare on the page
        // and separate by air and heading weight, which is the direction's own
        // rule: text sections lose their box, DRAWINGS keep one. The sparkline
        // directly above still has its ground because `TokenChartPlot`'s fill
        // is calibrated against it; three rows of type need nothing.
        //
        // Only the horizontal inset survives, so the rows land on the same
        // 18pt margin the crown's figure and the toggle already sit on — a
        // card's own padding was what put them 36pt in.
        .padding(.vertical, DS.Space.s2)
    }

    /// What to call the card above — and the reason it is a function rather
    /// than the literal "Today" the mock carried.
    ///
    /// A day word is only honest while every row it covers falls on that day.
    /// A wallet that last moved in March would wear "Today" over three
    /// five-month-old transfers — §83's fake status, in the largest claim on
    /// the card. So the day label is used when the rows agree on a day (the
    /// ordinary case on an active wallet, where it reads exactly as asked),
    /// and the room's own neutral word otherwise. Each row carries its own
    /// timestamp either way, so nothing is lost by the fallback.
    func walletLatestLabel(_ rows: [Thing]) -> String {
        let days = Set(rows.live.map { Self.groupingCalendar.startOfDay(for: $0.capturedAt) })
        if days.count == 1, let day = days.first { return dayLabel(day) }
        // **"Recent", not "Activity" (prd §483).** This fallback read "Activity"
        // until the scope strip took that word for a chip — and this card only
        // draws in the scopes where that chip is NOT selected, so the room said
        // "Activity" in a card 300pt below an "Activity" chip that was greyed
        // out. Two different things wearing one word, with the deselected one
        // implying the card belonged to a scope you were not in.
        return String(localized: "Recent")
    }

    /// One row per move, newest first (prd §942). The runs of routine
    /// transfers this folded into "9 transfers" are unfolded: a fold hid the
    /// counterparty and the amount — the two things Activity is read for.
    func walletStreamRows(_ things: [Thing]) -> [FeedRow] {
        walletStream(things).rows
    }

    /// Home's rows with each move between your own accounts drawn once (prd
    /// §1078, `WalletOwnMoves`): the received leg leaves the list, and the
    /// sent leg's row carries it in `ownMoves`, keyed by the sent leg's id.
    /// `cap` is Home's preview count by default; Activity's page passes nil,
    /// the whole stream (prd §1480 item 3).
    func walletStream(_ things: [Thing], cap: Int? = FeedScreen.walletPreviewRows) -> (rows: [FeedRow], ownMoves: [UUID: KeyedThing]) {
        let cap = cap ?? Int.max
        let pairs = Self.walletOwnPairs(things)
        guard !pairs.isEmpty else {
            return (things.prefix(cap).map(FeedRow.single), [:])
        }
        let byID = Dictionary(things.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let folded = Set(pairs.map(\.received))
        var ownMoves: [UUID: KeyedThing] = [:]
        for pair in pairs {
            if let received = byID[pair.received] { ownMoves[pair.sent] = KeyedThing(received) }
        }
        let rows = things.filter { !folded.contains($0.id) }
            .prefix(cap).map(FeedRow.single)
        return (rows, ownMoves)
    }

    /// The moves between your own accounts among `things` (prd §1078): two
    /// wallet legs on one transaction or address, or two of your bank
    /// accounts trading one sum (prd §2039).
    static func walletOwnPairs(_ things: [Thing]) -> [WalletOwnMoves.Pair] {
        let legs = things.compactMap { thing -> WalletOwnMoves.Leg? in
            guard let direction = thing.transferDirection,
                  direction == "sent" || direction == "received" else { return nil }
            let bank = thing.source == SimpleFINShape.source
            // A payment reaching an Apple Card, or a deposit to an account
            // there, is the other end of a transfer off your bank.
            let moved = AppleWalletBridge.isMoved(thing)
            return .init(id: thing.id, sent: direction == "sent",
                         address: thing.walletAddress, counterparty: thing.counterpartyAddress,
                         amount: thing.transferAmount, link: thing.externalLink, at: thing.capturedAt,
                         account: bank || moved ? thing.authorHandle.flatMap { $0.isEmpty ? nil : $0 } : nil,
                         shop: bank && SimpleFINShape.isShopCharge(tags: thing.tags))
        }
        return WalletOwnMoves.pairs(legs)
    }

    /// The stream preview's day sections.
    ///
    /// A near-twin of `groupedSections`/`daySection`, and separate on purpose:
    /// those speak `[Thing]`, and a fold is not a thing. Same guards
    /// throughout — `live` re-checked inside the content closure, identity off
    /// `FeedRow`'s stored id, never the model.
    @ViewBuilder
    func walletStreamSections(_ rows: [FeedRow], ownMoves: [UUID: KeyedThing] = [:],
                              panelled: Bool = false, headless: Bool = false,
                              nextEventID: UUID?, yours: Bool = true,
                              scaled: Bool = false) -> some View {
        // Steady rows on Transactions only (owner, 2026-12-10): Home's pane
        // and a followed wallet keep their rows as they are.
        let layout = walletStreamLayout(rows, ownMoves: ownMoves, steady: scaled)
        // A move running behind its sheet leads Under way, a group of its
        // own when nothing stored is moving (`MoveUnderWayRow`).
        let moving = yours && MoveUnderWayRow.shown
        let groups = moving && layout.groups.first?.0 != Self.underWayGroup
            ? [(Self.underWayGroup, [FeedRow]())] + layout.groups : layout.groups
        walletDaySections(groups, boundary: nil, ownMoves: ownMoves,
                          named: [Self.underWayGroup], headless: headless, panelled: panelled,
                          nets: layout.nets, unpriced: layout.unpriced, dust: layout.dust,
                          fresh: layout.fresh, nextEventID: nextEventID,
                          movingLeads: moving,
                          rungs: scaled ? layout.shares.mapValues { HoldingsAssets.rung(worth: $0, of: 1) } : [:],
                          quiet: scaled, ledger: scaled, steady: layout.steady)
    }

    /// The stream's groups, each day's net and the new rows' count.
    func walletStreamLayout(_ rows: [FeedRow], ownMoves: [UUID: KeyedThing], steady: Bool = false)
        -> (groups: [(String, [FeedRow])], nets: [String: Double], fresh: (id: String, count: Int)?,
            shares: [UUID: Double], unpriced: [String: Int], dust: [String: (count: Int, usd: Double)],
            steady: WalletSteadyBook) {
        // **WHAT IS STILL MOVING LEADS (prd §2039).** A send waiting on a
        // buyer, a transfer still sending: lifted out of its day into one
        // group at the head, so nothing unfinished is a scroll away.
        let waiting = Set(rows.compactMap { row -> String? in
            guard case .single(let item) = row.kind, let thing = item.live,
                  Self.walletIsUnderWay(thing) else { return nil }
            return row.id
        })
        let allDays = walletStreamDays(rows.filter { !waiting.contains($0.id) })
        // Each day's net, over every row the stream holds and the legs it
        // folded, so a move between your own accounts pairs across days.
        let things = rows.compactMap { row -> Thing? in
            if case .single(let item) = row.kind { return item.live }
            return nil
        }
        let partners = ownMoves.values.compactMap(\.live)
        let entries = Dictionary(zip((things + partners).map(\.id), Self.walletActivityEntries(things + partners)),
                                 uniquingKeysWith: { a, _ in a })
        // **A STRANGER'S CENTS FOLD (`WalletDust`, user 2026-12-09).** The
        // addresses you paid in what the stream holds, and the ones you named.
        let paidOrNamed = Set(things.filter { $0.transferDirection == "sent" }
            .compactMap { $0.counterpartyAddress?.lowercased() })
            .union(WalletSafety.namedBookAddresses())
        var dust: [String: (count: Int, usd: Double)] = [:]
        let dustedDays = allDays.map { label, dayRows -> (String, [FeedRow]) in
            var kept: [FeedRow] = []
            for row in dayRows {
                guard case .single(let item) = row.kind, let thing = item.live, let entry = entries[thing.id],
                      ownMoves[thing.id] == nil,
                      WalletDust.isDust(.init(received: entry.received, usd: entry.usd, stayed: entry.stayed,
                                              flagged: thing.isFlagged, counterparty: thing.counterpartyAddress,
                                              // "0.0000 ETH" from a stranger is small whatever its price
                                              // (steady rows); Transactions only.
                                              zero: steady && WalletRowFold.isZero(
                                                  Self.walletSteadySplit(thing.transferAmount).amount)),
                                        paidOrNamed: paidOrNamed)
                else { kept.append(row); continue }
                dust[label, default: (0, 0)].count += 1
                dust[label, default: (0, 0)].usd += entry.usd ?? 0
                if walletDustOpen.contains(label) { kept.append(row) }
            }
            return (label, kept)
        }
        // **STEADY ROWS (owner, 2026-12-10):** a swap absorbs its legs and
        // its approval, a day's repeats fold. After the nets' rows are read
        // (below, over `allDays`), so folding never moves a figure.
        var book = WalletSteadyBook()
        var days = dustedDays
        if steady { (days, book) = walletSteadyLayout(days, ownMoves: ownMoves) }
        let groups = (waiting.isEmpty ? [] : [(Self.underWayGroup, rows.filter { waiting.contains($0.id) })]) + days
        var nets: [String: Double] = [:]
        var unpricedDays: [String: Int] = [:]
        // Over every row of the day, folded dust included.
        for (label, dayRows) in allDays {
            let dayEntries = dayRows.compactMap { row -> WalletActivityMoney.Entry? in
                guard case .single(let item) = row.kind, let id = item.live?.id else { return nil }
                return entries[id]
            }
            if let net = WalletActivityMoney.dayNet(dayEntries) { nets[label] = net }
            let unpriced = WalletActivityMoney.dayUnpriced(dayEntries)
            if unpriced > 0 { unpricedDays[label] = unpriced }
        }
        // **NEW SINCE YOU LOOKED, ABOVE WHAT IS NEW (prd §2039).** "10 out
        // since 9:39 AM", centred under the new rows, read as money out; the
        // count of rows you have not seen stands over the first of them.
        let fresh: (id: String, count: Int)? = {
            guard let newSince else { return nil }
            let all = days.flatMap(\.1)
            let new = all.filter { $0.date > newSince }
            // Only beside something already seen, as the old boundary was:
            // a first look is all new and says nothing.
            guard let first = new.first, new.count < all.count else { return nil }
            return (first.id, new.count)
        }()
        return (groups, nets, fresh, WalletActivityMoney.monthShares(entries), unpricedDays, dust, book)
    }

    /// "4 new since you last looked", over the first of them, in the rows'
    /// column: words only, no rule (the no-hairlines law).
    func walletFreshLine(_ count: Int) -> some View {
        Text(count == 1 ? String(localized: "1 new since you last looked")
                        : String(localized: "\(count) new since you last looked"))
            .dsText(.subhead12).foregroundStyle(DS.textSecondary)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, DSRoomChassis.rowInset)
            .padding(.bottom, DS.Space.s1)
            .settleIn()
            .listRowInsets(EdgeInsets())
            .feedRowBackground()
            .listRowSeparator(.hidden)
    }

    /// **TRANSACTIONS IS A QUIET LEDGER (owner's pick, 2026-12-10, canvas
    /// "Quiet ledger").** A day of bold figures read as a column of shouts;
    /// on Transactions an amount is regular, and money in, green, takes
    /// semibold so it still stands out. Nil elsewhere: the rung's own weight
    /// (Home's Needs you and Coming up, the Mac pane, a followed wallet).
    static func walletLedgerWeight(_ figure: String, ledger: Bool, inGreen: Bool = false) -> Font.Weight? {
        guard ledger else { return nil }
        return inGreen && figure.hasPrefix("+") ? .semibold : .regular
    }

    /// The group a still-moving row stands in at the head of the stream.
    static var underWayGroup: String { String(localized: "Under way") }

    /// A row's line with its state word alone in the attention ink (§1004):
    /// Wise leads with the stage ("Sending · €141 arrives"), a Peer send ends
    /// with it ("… · Waiting for a buyer"); the rest of the line stays grey.
    static func walletStateLine(_ line: String, waiting: Bool) -> Text {
        guard waiting else { return Text(verbatim: line).foregroundStyle(DS.textSecondary) }
        let seam = " · "
        let parts = line.components(separatedBy: seam)
        let state = parts.firstIndex(of: WalletPeerSends.stageWords(.waiting)) ?? 0
        var out = Text(verbatim: "")
        for (i, part) in parts.enumerated() {
            if i > 0 { out = out + Text(verbatim: seam).foregroundStyle(DS.textSecondary) }
            out = out + Text(verbatim: part).foregroundStyle(i == state ? DS.attentionInk : DS.textSecondary)
        }
        return out
    }

    /// A row whose money is still moving: a send to a payment app waiting on
    /// a buyer (§2036), or a transfer whose words say it is still sending
    /// (`WalletRowWords.waits`, §2025).
    static func walletIsUnderWay(_ thing: Thing) -> Bool {
        if thing.sourceRef?.hasPrefix(WalletPeerSends.refPrefix) == true {
            let line: String? = TitleSeam.split(thing.title).line
            return line?.hasSuffix(WalletPeerSends.stageWords(.waiting)) == true
        }
        return WalletRowWords.read(thing.title)?.waits == true
    }

    /// **"NEEDS YOU" LEADS HOME (prd §1090, Work's §1080 carried over; Home's
    /// since §1111, when Coming up became Subscriptions).**
    /// The undated rows — a Safe transaction in the queue, a deposit waiting
    /// on proof — are the ones the box counts as "need you now", so their
    /// group says so, named by what it is rather than a time word, in the
    /// primary ramp (§740: only a day wears the brand hue).
    static var needsYouGroup: String { String(localized: "Needs you") }

    /// The day sections Home draws twice — what's ahead, then the stream.
    @ViewBuilder
    func walletDaySections(_ groups: [(String, [FeedRow])], boundary: String?,
                           ownMoves: [UUID: KeyedThing] = [:],
                           named: Set<String> = [],
                           headless: Bool = false,
                           panelled: Bool = false,
                           nets: [String: Double] = [:],
                           unpriced: [String: Int] = [:],
                           dust: [String: (count: Int, usd: Double)] = [:],
                           fresh: (id: String, count: Int)? = nil,
                           nextEventID: UUID?,
                           movingLeads: Bool = false,
                           rungs: [UUID: HoldingsAssets.Rung] = [:],
                           quiet: Bool = false,
                           ledger: Bool = false,
                           steady: WalletSteadyBook = .init()) -> some View {
        ForEach(Array(groups.enumerated()), id: \.element.0) { groupIndex, group in
            let (label, dayRows) = group
            // The days stand on the ground (2026-12-07, over the same day's
            // `DaySlip`): the head is the page's one paper.
            // Rows in a day share ONE card silhouette (2026-07-21); a single
            // that stands alone breaks the run, and a fold — like the All
            // room's bundles — merges into it like any row-shaped thing.
            let positions = cardRunPositions(
                count: dayRows.count,
                isBreaker: { i in
                    if case .single(let item) = dayRows[i].kind,
                       let thing = item.live { return standsAlone(thing) }
                    return false
                },
                isBoundary: { dayRows[$0].id == boundary })
            // **EACH DAY IS ONE BUBBLE (4.0.1, owner 2026-12-10)**, as Move's
            // lists and Home's sections: the gap stands between bubbles, the
            // name caps the top, the rows stand bare inside.
            // **A DAY IS NOT A MESSAGE (owner, 2026-12-10: "a bubble for a
            // whole day makes a long day look weird", "transactions page
            // feels like a regression").** A busy day was one very tall box
            // and the ledger stopped running. Only what is told to you is a
            // bubble: Under way and Needs you. The days run on the ground.
            // **UNDER WAY IS A THREAD (Transactions pass, 2026-12-10).** Its
            // full-width panel stood under the slip's torn edge, wider and the
            // same grey: two boxes stacked out of line. What is still moving
            // is told to you as Home's Needs you is: a small label, then each
            // row its own bubble that hugs its words (`DSThreadBubble`).
            let told = !headless && label == Self.underWayGroup
            let bubbled = !headless && !told && SectionPanel.bubbled
                && (named.contains(label) || label == Self.needsYouGroup)
            Section {
                if bubbled {
                    Color.clear
                        .frame(height: groupIndex == 0 ? DS.Space.s1 : DS.Space.s4)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .accessibilityHidden(true)
                }
                // UNPINNED (2026-08-29) — a ROW, not a `header:`, for the reason
                // the twin in `bundledSections` gives at length: `.plain` pins a
                // header, this one clears the backdrop that would make a pinned one
                // legible, and a header with neither draws on top of the rows
                // scrolling under it. Nothing moves — the insets were already zeroed
                // and every pad is spelled out, so the row lands where the header
                // did.
                // A list whose panel already says its name draws no second
                // header (prd §1219).
                if told {
                    // At the days' rung and edge (2026-12-14), as Home's Needs
                    // you stands over its bubbles.
                    Text(label)
                        .dsText(.heading20)
                        .foregroundStyle(DS.textPrimary)
                        .lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, DSRoomChassis.rowInset)
                        .padding(.top, groupIndex == 0 ? DS.Space.s1 : DS.Space.s6)
                        .padding(.bottom, DS.Space.s1)
                        .listRowInsets(EdgeInsets())
                        .feedRowBackground()
                        .listRowSeparator(.hidden)
                } else if !headless {
                    HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                        // The day wears the brand hue, as every day header in
                        // the feed does (prd §740); this was the one in primary.
                        Text(label).dsText(.heading20)
                            .foregroundStyle(named.contains(label) ? DS.textPrimary : DS.headInk)
                        // **THE DAY CARRIES ITS NET (prd §2039):** what came in
                        // less what went out, grey, at the money column's edge;
                        // what stayed yours adds nothing.
                        // **AND WHAT IT LEAVES OUT (2026-12-08):** a token with
                        // no price adds no dollars, so the day says how many.
                        let left: String? = unpriced[label].map {
                            $0 == 1 ? String(localized: "1 with no price") : String(localized: "\($0) with no price")
                        }
                        let figure = nets[label].map { ($0 > 0 ? "+" : "−") + WalletValue.payment($0) }
                        if let words = [figure, left].compactMap({ $0 }).joined(separator: " · ").nilIfEmpty {
                            Spacer(minLength: DS.Space.s2)
                            // **A DAY THAT CAME OUT AHEAD SAYS SO IN GREEN
                            // (owner, 2026-12-10, canvas "Bubbles: refine and
                            // delight", 10):** each day's bubble carries the
                            // page's own fact; out stays grey.
                            Text(verbatim: words)
                                .dsText(.fact15)
                                .foregroundStyle((nets[label] ?? 0) >= 0.005 ? DS.confirmInk : DS.textSecondary)
                                .monospacedDigit()
                                .lineLimit(1)
                        }
                    }
                    .textCase(nil)
                    .padding(.trailing, nets[label] == nil && unpriced[label] == nil ? 0 : DSRoomChassis.rowInset)
                    // The day stands in the rows' column, on a panel or off
                    // one (prd §1219, §1731): Activity's days stood at the
                    // tiles' edge, 14pt left of every row under them.
                    .padding(.leading, DSRoomChassis.rowInset)
                    // The FIRST day heading sits directly under the scope
                    // switcher, which already carries its own bottom inset — the
                    // macro pad belongs BETWEEN days, not above the first one, and
                    // spending it there opened a ~45pt dead band on Activity that
                    // Home (whose lead section is a small header) never had.
                    .padding(.top, bubbled ? DS.Space.s4 : (groupIndex == 0 ? DS.Space.s1 : DS.Space.s6))
                    .padding(.bottom, DS.Space.s1)
                    .listRowInsets(EdgeInsets())
                    .modifier(DayBubbleCap(part: .top, on: bubbled))
                    .listRowSeparator(.hidden)
                }
                if movingLeads, label == Self.underWayGroup {
                    MoveUnderWayRow()
                        .padding(.leading, HomeSlipPaper.margin - DSRoomChassis.rowInset)
                        .walletListRow()
                }
                ForEach(Array(dayRows.enumerated()), id: \.element.id) { i, row in
                    if row.id == boundary { newSinceDivider }
                    if let fresh, row.id == fresh.id { walletFreshLine(fresh.count) }
                    Group {
                    switch row.kind {
                    case .single(let item):
                        // `live` INSIDE the closure, before any read
                        // (corollary 3): this re-evaluates against the array
                        // it already holds when a heal's delete lands.
                        if let thing = item.live {
                            if steady.heads[row.id] != nil, let head = steady.rows[row.id] {
                                // A fold's head (steady rows): a tap opens it in place.
                                walletSteadyRow(head, thing: thing, index: i, fold: row.id)
                            } else if steady.children.contains(row.id), let member = steady.rows[row.id] {
                                walletFoldChildRow(member, thing: thing, index: i)
                            } else if let entry = steady.rows[row.id], !entry.transfer {
                                walletSteadyRow(entry, thing: thing, index: i)
                            } else if let partner = ownMoves[thing.id]?.live {
                                walletOwnMoveRow(sent: thing, received: partner, index: i,
                                                 quiet: quiet && label != Self.underWayGroup
                                                     && label != Self.needsYouGroup,
                                                 ledger: ledger && !told)
                            } else if thing.transferDirection == "received" || thing.transferDirection == "sent" {
                                walletMoveRow(thing, index: i,
                                              underNeedsYou: label == Self.needsYouGroup,
                                              rung: rungs[thing.id] ?? .plain,
                                              quiet: quiet && label != Self.underWayGroup,
                                              told: told, ledger: ledger && !told)
                            } else if quiet, label != Self.underWayGroup, label != Self.needsYouGroup,
                                      !thing.isFlagged,
                                      let words = WalletRowWords.read(thing.title),
                                      words.stayed, !words.spent, !words.waits {
                                // A swap, a deposit: yours before and after.
                                walletQuietRow(thing, glyph: words.act?.symbol ?? "arrow.left.arrow.right",
                                               name: words.name, figure: words.figure, index: i,
                                               spoken: words.spoken ?? [words.clause, words.name].compactMap { $0 }.joined(separator: ", "))
                            } else {
                                shapedListRow(thing, index: i, nextEventID: nextEventID,
                                              position: positions[i],
                                              air: walletPageLarger ? Self.rowAirLarger : Self.rowAir)
                                    // The heading says it waits on you (prd §1378).
                                    .environment(\.dsUnderNeedsYou, label == Self.needsYouGroup)
                                    // Holdings' 15pt line, as every move row here (prd §2024).
                                    .environment(\.dsFeedLine, .fact15)
                            }
                        }
                    default:
                        // The stream holds singles only since prd §942.
                        EmptyView()
                    }
                    }
                    .modifier(UnderWaySettles(id: row.id, moving: label == Self.underWayGroup))
                }
                if let folded = dust[label] {
                    walletDustRow(label: label, count: folded.count, usd: folded.usd)
                }
                if bubbled {
                    Color.clear
                        .frame(height: DS.Space.s3)
                        .listRowInsets(EdgeInsets())
                        .modifier(DayBubbleCap(part: .bottom, on: true))
                        .listRowSeparator(.hidden)
                        .accessibilityHidden(true)
                }
            }
            .environment(\.feedSectionPanel, bubbled)
            .environment(\.feedSectionPanelFilled, bubbled)
            .modifier(UnderWayThread(on: told))
            .environment(\.walletLedgerAmounts, ledger && !told)
        }
    }

    /// The day's tiny arrivals in one grey row (`WalletDust`): a tap opens
    /// them in place and closes them again. The day's net already counts
    /// them, so nothing is hidden from the figure, only from the list.
    func walletDustRow(label: String, count: Int, usd: Double) -> some View {
        let open = walletDustOpen.contains(label)
        let figure = WalletValue.payment(usd)
        return Button {
            DSHaptic.selection()
            withAnimation(DS.Motion.standard) {
                if open { walletDustOpen.remove(label) } else { walletDustOpen.insert(label) }
            }
        } label: {
            HStack(spacing: DS.Space.s2) {
                Text(verbatim: WalletDust.words(count: count))
                    .dsText(.body17).lineLimit(1)
                Spacer(minLength: DS.Space.s2)
                Text(verbatim: figure).dsText(.fact15).monospacedDigit().lineLimit(1)
                Image(systemName: "chevron.right")
                    .dsGlyph(.caption, weight: .semibold)
                    .rotationEffect(.degrees(open ? 90 : 0))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(DS.textSecondary)
            .frame(minHeight: DSFeed.headHeight)
            .padding(.leading, DSRoomChassis.rowInset + DSFeed.headHeight + DS.Space.s3)
            .padding(.trailing, DSRoomChassis.rowInset)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityLabel(Text(verbatim: "\(WalletDust.words(count: count)), \(figure)"))
        .accessibilityHint(open ? Text("Hides them") : Text("Shows them"))
        .listRowInsets(EdgeInsets())
        .feedRowBackground()
        .listRowSeparator(.hidden)
    }

    // MARK: - Steady rows (owner, 2026-12-10)

    /// **STEADY ROWS.** Transactions' money rows, read once per layout pass:
    /// each row's words in the one shape, then `WalletRowFold`'s plan (a swap
    /// absorbs its money-less legs and its approval, a day's repeats fold),
    /// then the days rewritten as drawn: a fold's head stands where its first
    /// member stood, its members under it only while it is open. The day's
    /// net was read before any of this, over every row (`walletStreamLayout`).
    func walletSteadyLayout(_ days: [(String, [FeedRow])], ownMoves: [UUID: KeyedThing])
        -> (days: [(String, [FeedRow])], book: WalletSteadyBook) {
        var book = WalletSteadyBook()
        var facts: [WalletRowFold.Facts] = []
        var rowsByID: [String: FeedRow] = [:]
        for (label, rows) in days {
            for row in rows {
                rowsByID[row.id] = row
                guard case .single(let item) = row.kind, let thing = item.live,
                      let entry = walletSteadyEntry(thing, day: label, rowID: row.id,
                                                    partner: ownMoves[thing.id]?.live) else { continue }
                book.rows[row.id] = entry
                facts.append(entry.facts)
            }
        }
        let plan = WalletRowFold.plan(facts)
        // A swap's venue said by the approval it absorbed.
        for (id, venue) in plan.venues { book.rows[id]?.said = String(localized: "Swapped on \(venue)") }
        let drawn = days.map { label, rows -> (String, [FeedRow]) in
            var kept: [FeedRow] = []
            for item in WalletRowFold.drawn(rows.map(\.id), plan: plan, open: walletDustOpen) {
                switch item {
                case .row(let id):
                    if let row = rowsByID[id] { kept.append(row) }
                case .head(let fold):
                    guard let first = fold.ids.first, let row = rowsByID[first],
                          let lead = book.rows[first] else { continue }
                    // The head is its own row, keyed by the fold, so an open
                    // fold's first member can stand under it as itself.
                    kept.append(FeedRow(id: fold.key, date: row.date, kind: row.kind,
                                        ambient: row.ambient, source: row.source))
                    book.heads[fold.key] = fold
                    book.rows[fold.key] = Self.walletFoldHead(fold, lead: lead)
                case .child(let id, _):
                    if let row = rowsByID[id] { kept.append(row); book.children.insert(id) }
                }
            }
            return (label, kept)
        }
        return (drawn, book)
    }

    /// A fold's head: its first member's name and mark, what they did and
    /// how many times, the sums on the right.
    static func walletFoldHead(_ fold: WalletRowFold.Fold, lead: WalletSteady) -> WalletSteady {
        var head = lead
        let count = fold.ids.count
        if fold.act == .minted, lead.facts.key == WalletSteady.nftKey {
            // "3 NFTs / Minted": the name already counts them.
            head.name = String(localized: "\(count) NFTs")
        } else {
            head.said = String(localized: "\(lead.said) · \(count) times")
        }
        head.extra = nil
        head.dollars = fold.usd.flatMap { usd in
            Self.walletSteadyDollars(usd).map { lead.sign + $0 }
        }
        head.quantity = fold.amount.map { amount in
            let text = [amount, fold.symbol].compactMap { $0 }.joined(separator: " ")
            return BalancePrivacy.shared.amount(text, unit: fold.symbol)
        }
        head.noPrice = fold.usd == nil && lead.noPrice
        head.spoken = [head.name, head.said, head.money ?? "", head.under ?? ""]
            .filter { !$0.isEmpty }.joined(separator: ", ")
        head.transfer = false
        return head
    }

    /// Dollars as a row says them, nil when they read as nothing ("$0.00").
    static func walletSteadyDollars(_ usd: Double) -> String? {
        guard usd.isFinite else { return nil }
        let text = WalletValue.payment(usd)
        return text.contains(where: { ("1"..."9").contains($0) }) ? text : nil
    }

    /// The transaction a row belongs to, lowercased, read off its ref (a
    /// light column; `content` is not prefetched, so reading it here would
    /// fault every row): "wallet:swap:<network>:<hash>", an approval's
    /// "wallet:approval:<network>:<hash>:<log>", a Zerion leg's
    /// "wallet:zerion:<hash>:…" and an Alchemy leg's "wallet:<hash>:log:N".
    static func walletTxHash(_ thing: Thing) -> String? {
        guard let ref = thing.sourceRef, ref.hasPrefix("wallet:") else { return nil }
        for prefix in ["wallet:swap:", "wallet:approval:", "wallet:permit2:"] where ref.hasPrefix(prefix) {
            let parts = ref.dropFirst(prefix.count).split(separator: ":")
            return parts.count >= 2 ? parts[1].lowercased() : nil
        }
        var rest = ref.dropFirst("wallet:".count)
        if rest.hasPrefix("zerion:") { rest = rest.dropFirst("zerion:".count) }
        guard let hash = rest.split(separator: ":").first, hash.hasPrefix("0x"), hash.count == 66 else { return nil }
        return hash.lowercased()
    }

    /// "+0.000498 WETH" → ("0.000498", "WETH"); "All USDC" → (nil, "All USDC").
    static func walletSteadySplit(_ figure: String?) -> (amount: String?, symbol: String?) {
        guard var text = figure?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return (nil, nil) }
        if let first = text.first, first == "+" || first == "−" || first == "-" { text.removeFirst() }
        guard let first = text.first, first.isNumber, let space = text.firstIndex(of: " ") else { return (nil, text) }
        return (String(text[..<space]), String(text[text.index(after: space)...]).trimmingCharacters(in: .whitespaces))
    }

    /// The mark a token row leads with: its own, else (an Aave deposit
    /// receipt, "aBasUSDC") its underlying's, as a wrapper wears what it
    /// wraps (`BrandMark`); a symbol with neither keeps its monogram.
    static func walletSteadyTokenMark(_ symbol: String) -> String {
        guard !AssetMark.hasAsset(symbol) else { return symbol }
        for prefix in ["aBas", "aEth", "aArb", "aOpt", "aPol", "aAva", "aGno", "aLin", "aScr", "a"]
        where symbol.hasPrefix(prefix) && symbol.count > prefix.count {
            let under = String(symbol.dropFirst(prefix.count))
            if under.first?.isUppercase == true, AssetMark.hasAsset(under) { return under }
        }
        return symbol
    }

    /// A place's mark for a row that names it ("Aztec", "Public → Railgun"):
    /// the protocol's, else a brand the app bundles; nil for anyone else.
    static func walletSteadyPlaceMark(_ name: String) -> String? {
        for part in name.components(separatedBy: " → ").reversed() {
            if let mark = ProtocolMark.mark(forVenue: part) { return mark }
        }
        return nil
    }

    /// One row's steady words and its facts for the plan; nil keeps the row's
    /// own drawing (a Safe row, a card's sentence, a Wise stage, a marked
    /// row the words cannot read).
    func walletSteadyEntry(_ thing: Thing, day: String, rowID: String, partner: Thing?) -> WalletSteady? {
        let base = WalletRowFold.Facts(id: rowID, day: day, act: .other, key: nil,
                                       tx: Self.walletTxHash(thing), wallet: thing.walletAddress?.lowercased(),
                                       party: thing.counterpartyAddress?.lowercased(), at: thing.capturedAt,
                                       stands: thing.isFlagged || Self.walletIsUnderWay(thing))
        func facts(_ act: WalletRowFold.Act, key: String?, usd: Double? = nil, amount: String? = nil,
                   symbol: String? = nil, stands: Bool = false) -> WalletRowFold.Facts {
            Self.walletSteadyFacts(base, act, key: key, usd: usd, amount: amount, symbol: symbol, stands: stands)
        }
        func masked(_ amount: String?, _ symbol: String?) -> String? {
            guard let amount else { return nil }
            return BalancePrivacy.shared.amount([amount, symbol].compactMap { $0 }.joined(separator: " "), unit: symbol)
        }
        // A move between your own accounts: the pair, "Moved", unsigned.
        if let partner {
            guard !thing.isFlagged, !partner.isFlagged else { return nil }
            let (route, bank) = Self.walletOwnRoute(walletPlaceName(thing), walletPlaceName(partner))
            let raw = thing.transferAmount ?? ""
            let split = Self.walletSteadySplit(raw)
            let usd = Self.walletRowUSD(thing)
            let bankMove = thing.source == SimpleFINShape.source
            return WalletSteady(name: route, said: String(localized: "Moved"),
                                extra: bankMove ? bank : nil,
                                dollars: usd.flatMap(Self.walletSteadyDollars),
                                quantity: bankMove ? nil : masked(split.amount, split.symbol),
                                noPrice: usd == nil,
                                lead: .glyph("arrow.left.arrow.right"),
                                spoken: String(localized: "\(route), moved \(raw)"),
                                facts: facts(.moved, key: nil, stands: true))
        }
        let direction = thing.transferDirection
        if direction == "sent" || direction == "received" {
            let received = direction == "received"
            let acted = Self.walletMoveWords(thing)
            // Into or out of a private place: your money moved between your
            // own places, told by its words (unsigned, the place's mark).
            if let acted, acted.stayed, !acted.spent, !acted.waits, !thing.isFlagged {
                return walletSteadyWords(thing, words: acted, base: base)
            }
            let raw = thing.transferAmount ?? ""
            let symbol = WalletFlow.tokenSymbol(raw)
            let split = Self.walletSteadySplit(raw)
            let tokenMove = !symbol.isEmpty && !WalletCards.isSpend(thing)
            let usd = Self.walletRowUSD(thing)
            let sign = received ? "+" : "−"
            // A card paid off is your own money moved: unsigned, grey.
            let paidOff = AppleWalletBridge.isCardPayment(thing)
            let dollars = usd.flatMap(Self.walletSteadyDollars).map { paidOff ? $0 : sign + $0 }
            let privately = thing.title.contains(" privately")
            let act: WalletRowFold.Act = privately ? (received ? .receivedPrivately : .sentPrivately)
                : (received ? .received : .sent)
            let name = Self.walletMoveName(thing, acted: acted)
            let said = paidOff ? String(localized: "Card payment") : acted?.clause ?? (received ? String(localized: "Received") : String(localized: "Sent"))
            let key = thing.counterpartyAddress?.lowercased()
                ?? thing.transferCounterparty.flatMap { $0.isEmpty ? nil : $0.lowercased() }
            let peer = thing.sourceRef?.hasPrefix(WalletPeerSends.refPrefix) == true
            return WalletSteady(name: name, said: said,
                                dollars: dollars,
                                quantity: tokenMove ? masked(split.amount, symbol) : nil,
                                sign: paidOff ? "" : sign,
                                ink: paidOff ? .even : received && !thing.hasSecurityFlag("symbol") ? .into : .out,
                                noPrice: usd == nil,
                                lead: .move,
                                spoken: [name, said, dollars ?? "", raw].filter { !$0.isEmpty }.joined(separator: ", "),
                                facts: facts(act, key: key, usd: dollars == nil ? nil : usd,
                                             amount: tokenMove ? split.amount : nil,
                                             symbol: symbol.isEmpty ? nil : symbol,
                                             stands: paidOff || !tokenMove || peer || acted?.waits == true),
                                transfer: true)
        }
        // Told only in its title: a swap, an approval, a mint, a private receive.
        guard !thing.isFlagged, let words = WalletRowWords.read(thing.title),
              !words.spent, !words.waits else { return nil }
        return walletSteadyWords(thing, words: words, base: base)
    }

    /// The plan's facts for a row, over the ones every row carries.
    static func walletSteadyFacts(_ base: WalletRowFold.Facts, _ act: WalletRowFold.Act, key: String?,
                                  usd: Double? = nil, amount: String? = nil, symbol: String? = nil,
                                  venue: String? = nil, stands: Bool = false) -> WalletRowFold.Facts {
        var f = base
        f.act = act
        f.key = key
        f.usd = usd
        f.amount = amount
        f.symbol = symbol
        f.venue = venue
        f.stands = base.stands || stands
        return f
    }

    /// A row read from its words, in the steady shape.
    func walletSteadyWords(_ thing: Thing, words: WalletRowWords.Words,
                           base: WalletRowFold.Facts) -> WalletSteady? {
        func facts(_ act: WalletRowFold.Act, _ key: String?, _ usd: Double?, _ amount: String?, _ symbol: String?,
                   _ venue: String?, _ stands: Bool) -> WalletRowFold.Facts {
            Self.walletSteadyFacts(base, act, key: key, usd: usd, amount: amount, symbol: symbol,
                                   venue: venue, stands: stands)
        }
        let split = Self.walletSteadySplit(words.figure)
        func masked(_ amount: String?, _ symbol: String?) -> String? {
            guard let amount else { return nil }
            return BalancePrivacy.shared.amount([amount, symbol].compactMap { $0 }.joined(separator: " "), unit: symbol)
        }
        /// Dollars a dollar token's quantity already is.
        func stable(_ amount: String?, _ symbol: String?) -> Double? {
            guard let amount, let symbol, WalletStables.isDollar(symbol) else { return nil }
            return Double(amount.replacingOccurrences(of: ",", with: ""))
        }
        let spoken = words.spoken ?? [words.name, words.clause].compactMap { $0 }.joined(separator: ", ")
        // A swap: the pair, "Swapped [on venue]", what came in, the dollars
        // of a dollar side, unsigned (the money stayed yours).
        if let legs = WalletRowWords.swapLegs(thing.title) {
            let venue = legs.venue ?? thing.transferCounterparty.flatMap { $0.isEmpty ? nil : $0 }
            let usd = stable(legs.inn.amount, legs.inn.symbol) ?? stable(legs.out.amount, legs.out.symbol)
            return WalletSteady(name: words.name,
                                said: venue.map { String(localized: "Swapped on \($0)") } ?? String(localized: "Swapped"),
                                dollars: usd.flatMap(Self.walletSteadyDollars),
                                quantity: masked(legs.inn.amount, legs.inn.symbol),
                                noPrice: usd == nil,
                                lead: .asset(Self.walletSteadyTokenMark(legs.inn.symbol)),
                                spoken: spoken,
                                facts: facts(.swapped, words.name.lowercased(), usd, legs.inn.amount,
                                             legs.inn.symbol, venue, false))
        }
        let place = Self.walletSteadyPlaceMark(words.name)
        switch words.act {
        case .granted?:
            // An approval: who holds the key, "Approved", what it opens. Not
            // money, so no "No price" under it.
            return WalletSteady(name: words.name, said: String(localized: "Approved"), extra: words.clause,
                                quantity: words.figure.map { BalancePrivacy.shared.amount($0, unit: split.symbol) },
                                noPrice: false,
                                lead: place.map(WalletSteady.Lead.asset) ?? .act(.granted),
                                spoken: spoken,
                                facts: facts(.approved, words.name.lowercased(), nil, split.amount, split.symbol,
                                             words.name, false))
        case .received?, .sent?:
            let received = words.act == .received
            let privately = thing.title.contains(" privately")
            let usd = stable(split.amount, split.symbol)
            let sign = received ? "+" : "−"
            let stays = words.stayed
            return WalletSteady(name: words.name, said: words.clause ?? "",
                                dollars: usd.flatMap(Self.walletSteadyDollars).map { stays ? $0 : sign + $0 },
                                quantity: masked(split.amount, split.symbol),
                                sign: stays ? "" : sign,
                                ink: stays ? .even : received && !thing.hasSecurityFlag("symbol") ? .into : .out,
                                noPrice: usd == nil,
                                lead: place.map(WalletSteady.Lead.asset) ?? .act(received ? .received : .sent),
                                spoken: spoken,
                                facts: facts(privately ? (received ? .receivedPrivately : .sentPrivately)
                                                       : (received ? .received : .sent),
                                             words.name.lowercased(), usd, split.amount, split.symbol, nil, stays))
        case .minted?, .burned?:
            let minted = words.act == .minted
            return WalletSteady(name: words.name, said: words.clause ?? "",
                                quantity: masked(split.amount, split.symbol),
                                sign: minted ? "+" : "−",
                                ink: minted && !thing.hasSecurityFlag("symbol") ? .into : .out,
                                noPrice: true,
                                lead: .act(minted ? .minted : .burned),
                                spoken: spoken,
                                facts: facts(minted ? .minted : .other,
                                             split.amount == nil ? WalletSteady.nftKey : split.symbol?.lowercased(),
                                             nil, split.amount, split.symbol, nil, false))
        case .some(let act):
            // Deposited, withdrew, revoked, bought: named, said, unsigned.
            let usd = stable(split.amount, split.symbol)
            return WalletSteady(name: words.name, said: words.clause ?? "",
                                dollars: usd.flatMap(Self.walletSteadyDollars),
                                quantity: masked(split.amount, split.symbol),
                                noPrice: usd == nil,
                                lead: place.map(WalletSteady.Lead.asset)
                                    ?? (act == .exchanged ? split.symbol.map(WalletSteady.Lead.asset) : nil)
                                    ?? .act(act),
                                spoken: spoken,
                                facts: facts(.other, nil, usd, split.amount, split.symbol, nil, true))
        case nil:
            // A move between your own accounts the ingest named ("Moved").
            guard words.stayed, thing.title.hasPrefix("Moved ") else { return nil }
            let usd = stable(split.amount, split.symbol)
            return WalletSteady(name: words.name, said: words.clause ?? String(localized: "Moved"),
                                dollars: usd.flatMap(Self.walletSteadyDollars),
                                quantity: masked(split.amount, split.symbol),
                                noPrice: usd == nil,
                                lead: .glyph("arrow.left.arrow.right"),
                                spoken: spoken,
                                facts: facts(.moved, nil, usd, split.amount, split.symbol, nil, true))
        }
    }

    /// The steady row's lead: the transfer row's own mark, a token's or a
    /// place's, what it did where nothing better is known.
    @ViewBuilder
    func walletSteadyLead(_ lead: WalletSteady.Lead, thing: Thing) -> some View {
        switch lead {
        case .move:
            walletMoveMark(thing, acted: Self.walletMoveWords(thing),
                           peerLine: thing.sourceRef?.hasPrefix(WalletPeerSends.refPrefix) == true
                               ? TitleSeam.split(thing.title).line : nil,
                           steady: true)
        case .asset(let name):
            AssetMark(name: name, size: DS.Face.list)
                .accessibilityHidden(true)
        case .act(let act):
            WalletMarkView(mark: .kind(thing.kind, flagged: thing.isFlagged, symbol: act.symbol,
                                       tint: Color(hex: act.hex), badge: nil),
                           size: DS.Face.list)
        case .glyph(let symbol):
            WalletMarkView(mark: .symbol(symbol, tint: DS.textSecondary), size: DS.Face.list)
        }
    }

    /// **ONE ROW SHAPE (steady rows).** The mark, the name over what
    /// happened, and on the right the dollars over the token's quantity (or
    /// the quantity over "No price"). Money in is green and semibold; the
    /// rest regular, in the primary ink (the quiet ledger). A fold's head
    /// opens its members in place instead of a sheet.
    func walletSteadyRow(_ s: WalletSteady, thing: Thing, index: Int, fold: String? = nil) -> some View {
        let open = fold.map { walletDustOpen.contains($0) } ?? false
        let money = s.money
        let inGreen = s.ink == .into
        return Button {
            DSHaptic.selection()
            if let fold {
                withAnimation(DS.Motion.standard) {
                    if open { walletDustOpen.remove(fold) } else { walletDustOpen.insert(fold) }
                }
            } else {
                openThing(thing)
            }
        } label: {
            HStack(spacing: DS.Space.s3) {
                walletSteadyLead(s.lead, thing: thing)
                // Each line shares its width with its own figure: the name
                // with the money, what happened with the grey quantity, so
                // "Received privately" is never cut for "+0.000498 WETH".
                VStack(alignment: .leading, spacing: 2) {
                    // The Spacer carries the gap; a stack spacing too would
                    // charge it three times and cut "· 2 times".
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text(s.name)
                            .dsText(.body17).foregroundStyle(DS.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: DS.Space.s2)
                        if let money {
                            Text(money)
                                .dsText(.price17)
                                .foregroundStyle(inGreen ? DS.confirmInk : DS.textPrimary)
                                .fontWeight(inGreen ? .semibold : .regular)
                                .monospacedDigit()
                                .lineLimit(1)
                                .layoutPriority(1)
                        }
                    }
                    if !s.line.isEmpty || s.under != nil {
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            Text(s.line)
                                .dsText(.fact15).foregroundStyle(DS.textSecondary)
                                .lineLimit(1)
                            Spacer(minLength: DS.Space.s2)
                            if let under = s.under {
                                Text(under)
                                    .dsText(.fact15).foregroundStyle(DS.textSecondary)
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .layoutPriority(1)
                            }
                        }
                    }
                }
            }
            .frame(minHeight: DSFeed.headHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .modifier(rowEntrance(index))
        .accessibilityLabel(Text(verbatim: s.spoken))
        .accessibilityHint(fold == nil ? Text(verbatim: "") : open ? Text("Hides them") : Text("Shows them"))
        .walletListRow()
    }

    /// One member of an open fold, under its head: its quantity (or its
    /// name), and its dollars, one grey line in the text column. A tap
    /// opens its sheet.
    func walletFoldChildRow(_ s: WalletSteady, thing: Thing, index: Int) -> some View {
        let left = s.quantity ?? s.name
        let right = s.dollars ?? ""
        return Button {
            DSHaptic.selection()
            openThing(thing)
        } label: {
            HStack(spacing: DS.Space.s2) {
                Text(verbatim: left)
                    .dsText(.fact15).monospacedDigit().lineLimit(1)
                Spacer(minLength: DS.Space.s2)
                if !right.isEmpty {
                    Text(verbatim: right).dsText(.fact15).monospacedDigit().lineLimit(1)
                }
            }
            .foregroundStyle(DS.textSecondary)
            .padding(.vertical, DS.Space.s1)
            .padding(.leading, DSRoomChassis.rowInset + DS.Face.list + DS.Space.s3)
            .padding(.trailing, DSRoomChassis.rowInset)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .modifier(rowEntrance(index))
        .accessibilityLabel(Text(verbatim: [s.name, left, right].filter { !$0.isEmpty }.joined(separator: ", ")))
        .listRowInsets(EdgeInsets())
        .feedRowBackground()
        .listRowSeparator(.hidden)
    }

    /// **A MOVE BETWEEN YOUR OWN ACCOUNTS (prd §1078).** One row for both
    /// legs: "Moved 0.5 ETH", where it went from and to, and the amount with
    /// no sign and no colour, because the money stayed yours (§83). It opens
    /// the leg that left.
    @ViewBuilder
    func walletOwnMoveRow(sent: Thing, received: Thing, index: Int, quiet: Bool = false,
                          ledger: Bool = false) -> some View {
        let amount = sent.transferAmount ?? ""
        let money = Self.walletRowUSD(sent).flatMap { usd -> String? in
            guard usd.isFinite else { return nil }
            // The moves' own formatter (prd §1731): cents under $1,000, as
            // every other row in the column says its dollars.
            let text = WalletValue.payment(usd)
            return text.contains(where: { ("1"..."9").contains($0) }) ? text : nil
        }
        // Two accounts at one bank drop the bank from the pair and say it on
        // the line: "Checking → Savings", "Moved · Chase" (prd §2039).
        let (route, bank) = Self.walletOwnRoute(walletPlaceName(sent), walletPlaceName(received))
        let bankMove = sent.source == SimpleFINShape.source
        // A flagged row keeps its mark and its warning.
        if quiet, !sent.isFlagged, !received.isFlagged {
            walletQuietRow(sent, glyph: "arrow.left.arrow.right", name: route,
                           figure: money ?? (amount.isEmpty ? nil : amount), index: index,
                           spoken: String(localized: "\(route), moved \(amount)"))
        } else {
        Button {
            DSHaptic.selection()
            openThing(sent)
        } label: {
            HStack(spacing: DS.Space.s3) {
                WalletMarkView(mark: .symbol("arrow.left.arrow.right", tint: DS.textSecondary),
                               size: DS.Face.list)
                VStack(alignment: .leading, spacing: 2) {
                    // The pair is the name, the verb and the quantity the
                    // line (prd §2025), as the ingest's own "Moved" row reads.
                    Text(route)
                        .dsText(.body17).foregroundStyle(DS.textPrimary)
                        .lineLimit(1)
                    // A bank's amount is the dollars on the right already.
                    Text(bankMove ? (bank.map { String(localized: "Moved · \($0)") } ?? String(localized: "Moved"))
                         : amount.isEmpty ? String(localized: "Moved") : String(localized: "Moved · \(amount)"))
                        .dsText(.fact15).foregroundStyle(DS.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: DS.Space.s2)
                if let money {
                    Text(money)
                        .dsText(.price17).foregroundStyle(DS.textSecondary)
                        .fontWeight(Self.walletLedgerWeight(money, ledger: ledger))
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
            .frame(minHeight: DSFeed.headHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .modifier(rowEntrance(index))
        .accessibilityLabel(Text("\(route), moved \(amount)"))
        .walletListRow()
        }
    }

    /// **YOUR OWN MOVES GO QUIET (user, 2026-12-07).** On Transactions,
    /// money that stayed yours (a swap, a move between your accounts, into a
    /// private place) is one grey line: what it did as a glyph, the pair, the
    /// amount. Money that crossed your border keeps its mark, its two lines
    /// and its size, so the page reads as what came in and what went out.
    /// The venue and the quantities are on its sheet.
    /// **WHERE IT WENT STAYS (user, 2026-12-07: "it is relevant where it
    /// went eg railgun aztec privacy pools tacit").** The place's mark rides
    /// the glyph's corner, as on every protocol's row (prd §1685), and the
    /// name says it.
    func walletQuietRow(_ thing: Thing, glyph: String, name: String, figure: String?, index: Int,
                        spoken: String) -> some View {
        let place = ProtocolMark.mark(forVenue: name)
            ?? ProtocolMark.mark(counterparty: thing.transferCounterparty, venue: thing.transferVenue,
                                 source: thing.source)
        let figure = figure.map { text -> String in
            guard let first = text.first, first == "−" || first == "+" || first == "-" else { return text }
            return String(text.dropFirst())
        }
        return Button {
            DSHaptic.selection()
            openThing(thing)
        } label: {
            HStack(spacing: DS.Space.s3) {
                Image(systemName: glyph)
                    .dsGlyph(.body, weight: .medium)
                    .foregroundStyle(DS.textTertiary)
                    .frame(width: DS.Face.list, height: DS.Face.list)
                    .protocolBadge(place)
                    .accessibilityHidden(true)
                Text(name)
                    .dsText(.fact15).foregroundStyle(DS.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: DS.Space.s2)
                if let figure, !figure.isEmpty {
                    Text(figure)
                        .dsText(.fact15).foregroundStyle(DS.textSecondary)
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .modifier(rowEntrance(index))
        // The glyph is the verb to the eye; the label says it (VoiceOver).
        .accessibilityLabel(Text(verbatim: [spoken, figure ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")))
        .walletListRow()
    }

    /// A row's dollars, unsigned: the read's price, else a dollar coin's
    /// quantity, else a bank's or a card's own USD amount (prd §2039).
    static func walletRowUSD(_ thing: Thing) -> Double? {
        if let usd = thing.transferUSD, usd.isFinite { return abs(usd) }
        let parsed = WalletFlow.parseAmount(thing.transferAmount ?? "")
        if WalletStables.isDollar(parsed.symbol), let amount = parsed.amount { return abs(amount) }
        if thing.priceCurrency == "USD", let price = thing.priceValue, price.isFinite,
           thing.source == SimpleFINShape.source || thing.source == AppleWalletBridge.sourceName {
            return abs(price)
        }
        return nil
    }

    /// A card's name on its row's line: "Apple Card, ending 4821" is
    /// "Apple Card" (the receipt keeps the ending, prd §369).
    static func walletCardName(_ account: String) -> String {
        guard let cut = account.range(of: ", ending") else { return account }
        return String(account[..<cut.lowerBound])
    }

    /// The pair a move between your own accounts is named by, and the
    /// institution both sides share when the two names lead with it
    /// ("Chase · Checking", "Chase · Savings" → "Checking → Savings", "Chase").
    static func walletOwnRoute(_ from: String, _ to: String) -> (route: String, shared: String?) {
        let seam = " · "
        if let a = from.range(of: seam), let b = to.range(of: seam),
           from[..<a.lowerBound] == to[..<b.lowerBound] {
            let shared = String(from[..<a.lowerBound])
            return ("\(from[a.upperBound...]) → \(to[b.upperBound...])", shared)
        }
        return ("\(from) → \(to)", nil)
    }

    /// An account's name on a move: the watched address's label, else its
    /// short form; a folded app's leg names the app.
    func walletPlaceName(_ thing: Thing) -> String {
        // A bank leg names its account (prd §2039), "Chase · Savings".
        if thing.source == SimpleFINShape.source, let account = thing.authorHandle, !account.isEmpty {
            return account
        }
        guard thing.source == "Wallet" else { return BridgeCatalog.seatName(forSource: thing.source) }
        guard let address = thing.walletAddress else { return thing.source }
        if let entry = wallet.addresses.first(where: { WalletWatch.sameAddress($0.address, address) }),
           !entry.label.isEmpty {
            return entry.label
        }
        return WalletStore.shortAddress(address)
    }

    /// **ONE MOVE, IN THE WALLET LIST'S ANATOMY (prd §942).** Who it was
    /// with — their face and name, a short address when they have none —
    /// which of your accounts when the room shows all of them, and the amount
    /// signed by direction in plain ink, dollars where the move was priced.
    /// The All feed's transfer row led with a verb ("Received") and, for a
    /// nameless counterparty, said nothing else; Holdings and Accounts one
    /// tile over are mark, name, amount.
    @ViewBuilder
    func walletMoveRow(_ thing: Thing, index: Int, underNeedsYou: Bool = false,
                       rung: HoldingsAssets.Rung = .plain, quiet: Bool = false,
                       told: Bool = false, ledger: Bool = false) -> some View {
        let received = thing.transferDirection == "received"
        let sign = received ? "+" : "−"
        // **WHO, THEN DOLLARS, THEN THE QUANTITY ON THE LINE (prd §1090).**
        // A card spend names no merchant on chain, so its title was "Spent
        // $12.40 with MetaMask Card" beside "−12.40 USDC": the amount twice and
        // the card cut off. Its who is the card; the dollars stand on the
        // right; the token's quantity moves to the line under the name.
        // A move named only in its title ("Received 12.40 USDC", "Received
        // $12,000 (12,000 USDC) from Acme Labs") drops its verb as every
        // own act does (prd §1987): the sign on the right says which way.
        // **ONE RULE (prd §2025):** the name is the other side, the line the
        // verb and one fact, the right the money. A title the words can read
        // (a Wise stage, a private place, a receive) gives its name and verb.
        let acted = Self.walletMoveWords(thing)
        let seat = BridgeCatalog.seatName(forSource: thing.source)
        let named = Self.walletMoveName(thing, acted: acted)
        // Under "Needs you" a stuck Wise transfer leads with its amounts, not
        // the heading's own words (prd §1378).
        let who = underNeedsYou ? NeedsYouWords.name(named) : named
        // A bank account's row names its bank and account (prd §1663):
        // the mark is the bank's, the line says which account.
        // A card's row says which card, "Apple Card" (prd §2039): every
        // row is two lines, the card's no longer one.
        let account = thing.source == SimpleFINShape.source || thing.source == AppleWalletBridge.sourceName
            ? thing.authorHandle.flatMap { $0.isEmpty ? nil : Self.walletCardName($0) }
            : selectedWallet == nil && wallet.addresses.count > 1
                ? WalletStore.shared.label(forAddress: thing.walletAddress) : nil
        let parsed = WalletFlow.parseAmount(thing.transferAmount ?? "")
        // A dollar coin's quantity IS dollars; anything else needs the read's price.
        // A bank's and a card's own USD amount too (prd §2039).
        let usd = Self.walletRowUSD(thing)
        // **AN AMOUNT THAT READS AS NOTHING WEARS NO SIGN (§83).** Dollars
        // where they round to something; else the token's own quantity; and a
        // stamp that says no quantity ("ETH") or only zeros ("0.0000 ETH") is
        // drawn quiet and unsigned, never "+$0".
        let amount: (text: String, known: Bool, dollars: Bool) = {
            if let usd {
                let money = WalletValue.payment(usd)
                if money.contains(where: { ("1"..."9").contains($0) }) { return (sign + money, true, true) }
            }
            let raw = thing.transferAmount ?? ""
            if raw.contains(where: { ("1"..."9").contains($0) }) { return (sign + raw, true, false) }
            // A bare unit ("ETH") with no number read as a broken row (prd
            // §953): draw nothing on the right; a real zero keeps its "0".
            return raw.contains(where: \.isNumber) ? (raw, false, false) : ("", false, false)
        }()
        // The quantity rides the line only when the right side is dollars —
        // otherwise it IS the right side, and saying it twice is the defect.
        // A bank's or a card's amount IS its dollars ("$10.00"): no token to
        // say twice (prd §2039).
        let quantity = amount.dollars && (thing.transferAmount ?? "").contains(where: { ("1"..."9").contains($0) })
            && !WalletFlow.tokenSymbol(thing.transferAmount ?? "").isEmpty
            ? WalletValue.transferAmount(thing) : nil
        // The verb leads the line (prd §2025): the words' own ("Made
        // private", "Sent · £820 → €961"), else a token's direction; a card's
        // or a bank's row needs none, its name is the shop.
        let tokenMove = !WalletFlow.tokenSymbol(thing.transferAmount ?? "").isEmpty
            && !WalletCards.isSpend(thing)
        // A tag payment zk.money has collected says so (prd §2054), without its
        // quantity: the two ran past the row, and the dollars stand at its right.
        let arrived = ZkMoneyArrivals.shared.word(for: thing)
        let verb = arrived ?? acted?.clause
            ?? (tokenMove ? (received ? String(localized: "Received") : String(localized: "Sent")) : nil)
        // A send to a payment-app handle (prd §2036): the line is its app and
        // where it stands, "Venmo · Waiting for a buyer".
        let peerLine = thing.sourceRef?.hasPrefix(WalletPeerSends.refPrefix) == true ? TitleSeam.split(thing.title).line : nil
        // A card spend with no account named says its card (prd §2039):
        // "Privacy.com", so no row on Activity is one line.
        let cardLine = account == nil && verb == nil && WalletCards.isSpend(thing) ? seat : nil
        // A card charge still pending says so (walk 2026-12-05): the day's
        // net leaves it out, as Spending does, and the row was the only
        // place that could say why the figure above it is smaller.
        let held = WalletCards.isSpend(thing) || thing.source == AppleWalletBridge.sourceName
            ? (thing.tags.contains("Pending") ? String(localized: "Pending") : nil) : nil
        // **ONE LINE UNLESS THE LINE SAYS SOMETHING (owner, 2026-12-10:
        // the day ledger read "like the back of an aspirin bottle").** Every
        // row was two lines of one weight. The line stays for a state
        // (Pending, Sending, collected), the words' own clause and a
        // token's quantity; a bare "Received"/"Sent" (the sign says it), a
        // dollar token's quantity (the dollars say it) and an account or
        // card name alone go, and the row is its name and its money.
        let plainVerb = arrived == nil && acted?.clause == nil
        let tellsQuantity = arrived == nil && quantity != nil
            && !WalletStables.isDollar(WalletFlow.tokenSymbol(thing.transferAmount ?? ""))
        let says = [plainVerb ? nil : verb, held, tellsQuantity ? quantity : nil].compactMap { $0 }
        // **STEADY ROWS (owner, 2026-12-10).** On Transactions every money
        // row is one shape: the line always says what happened ("Sent",
        // "Received"), and the token's quantity stands under the dollars on
        // the right, never on the line.
        let steady = ledger && !told
        let line = peerLine ?? (steady
            ? [verb ?? (received ? String(localized: "Received") : nil), account ?? cardLine, held]
                .compactMap { $0 }.joined(separator: " · ")
            : says.isEmpty ? ""
            : [plainVerb ? nil : verb, account ?? cardLine, held, tellsQuantity ? quantity : nil]
                .compactMap { $0 }.joined(separator: " · "))
        // Money that stayed yours (into a private place, a move) is unsigned
        // and grey (prd §2025): it did not leave you.
        let stays = (acted?.stayed == true && acted?.spent != true) || AppleWalletBridge.isCardPayment(thing)
        // A title that carries the figure keeps it (prd §1386): "Put 0.3000
        // ETH into Privacy Pools" beside "−0.3000 ETH" said it twice and
        // truncated the title to do so. The column stays for dollars.
        let trailing: String = {
            var text = !steady && !amount.dollars && amount.known && who.contains(thing.transferAmount ?? "\u{0}")
                ? "" : amount.text
            // A move with no stamped amount still says the one its title held.
            if text.isEmpty, let figure = acted?.figure { text = figure }
            if stays, let first = text.first, first == "−" || first == "+" { text.removeFirst() }
            return text
        }()
        // A folded app's row (a Wise transfer, prd §1067): no address, no
        // card, no token, so its title is the fact and names no counterparty.
        let folded = (thing.counterpartyAddress ?? "").isEmpty && !WalletCards.isSpend(thing)
            && WalletFlow.tokenSymbol(thing.transferAmount ?? "").isEmpty && thing.source != "Wallet"
        // Size is the amount (2026-12-07): a row that is a twentieth of its
        // month or more stands on Holdings' rungs, its money on the name's line.
        let sized = rung > .plain && !stays && amount.dollars
        // The right column's second line (steady rows): the token's quantity
        // under its dollars, or "No price" under a quantity nothing priced.
        let under: String? = !steady ? nil
            : amount.dollars ? quantity
            : amount.known && !stays && usd == nil ? String(localized: "No price") : nil
        if quiet, stays, !thing.isFlagged, acted?.waits != true, !Self.walletIsUnderWay(thing) {
            walletQuietRow(thing, glyph: acted?.act?.symbol
                               ?? WalletActionMark.action(direction: thing.transferDirection,
                                                          sourceRef: thing.sourceRef).symbol,
                           name: who, figure: trailing, index: index,
                           spoken: acted?.spoken ?? [verb, who].compactMap { $0 }.joined(separator: ", "))
        } else {
        Button {
            // Every row ticks as it opens, as every door does (prd §1587).
            DSHaptic.selection()
            openThing(thing)
        } label: {
            let mark = walletMoveMark(thing, acted: acted, peerLine: peerLine, steady: steady)
            if told {
                // A thread's row (Under way): the mark is the speaker, the
                // name over its state line in one bubble that hugs them
                // (`DSThreadBubble`), only the state word amber, its money
                // inside with it: one thing under way, not two (2026-12-15).
                HStack(alignment: .center, spacing: DS.Space.s2) {
                    // Its mark inside, the bubble at Home's edge (2026-12-14).
                    HStack(alignment: .center, spacing: DS.Space.s3) {
                        mark
                        VStack(alignment: .leading, spacing: 2) {
                            Text(who)
                                .dsText(.body17).foregroundStyle(DS.textPrimary)
                                .lineLimit(DSThreadBubble.lines)
                                .fixedSize(horizontal: false, vertical: true)
                            if !line.isEmpty {
                                Self.walletStateLine(line, waiting: true)
                                    .dsText(.fact15)
                                    .lineLimit(DSThreadBubble.lines)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    if !trailing.isEmpty {
                        Text(trailing)
                            .dsText(.price17)
                            .foregroundStyle(stays ? DS.textSecondary
                                             : trailing.hasPrefix("+") && !thing.hasSecurityFlag("symbol") ? DS.confirmInk
                                             : DS.textPrimary)
                            .monospacedDigit()
                            .lineLimit(1)
                            .layoutPriority(2)
                            .padding(.leading, DS.Space.s2)
                    }
                    }
                    .modifier(DSThreadBubble())
                    .padding(.leading, HomeSlipPaper.margin - DSRoomChassis.rowInset)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: DSFeed.headHeight)
                .contentShape(Rectangle())
            } else {
            // A steady row pairs each line with its own figure, as a sized
            // row does: the name with the money, the line with the quantity.
            let paired = sized || steady
            HStack(spacing: DS.Space.s3) {
                mark
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: steady ? 0 : DS.Space.s2) {
                        // Only the number grows (user, 2026-12-07: "accountless.eth
                        // wrapped on second row. we should make only the numbers large").
                        Text(who)
                            .dsText(.body17).foregroundStyle(DS.textPrimary)
                            .lineLimit(1)
                        if !sized, steady, !trailing.isEmpty {
                            Spacer(minLength: DS.Space.s2)
                            Text(trailing)
                                .dsText(.price17)
                                .foregroundStyle(stays ? DS.textSecondary
                                                 : trailing.hasPrefix("+") && !thing.hasSecurityFlag("symbol") ? DS.confirmInk
                                                 : amount.known || acted?.figure != nil ? DS.textPrimary : DS.textTertiary)
                                .fontWeight(Self.walletLedgerWeight(trailing, ledger: ledger,
                                                                    inGreen: !stays && !thing.hasSecurityFlag("symbol")))
                                .monospacedDigit()
                                .lineLimit(1)
                                .layoutPriority(1)
                        }
                        if sized {
                            Spacer(minLength: DS.Space.s2)
                            Text(trailing)
                                .dsText(rung == .hero ? .heading34 : Self.holdingsFigure(rung))
                                .foregroundStyle(trailing.hasPrefix("+") && !thing.hasSecurityFlag("symbol")
                                                 ? DS.confirmInk : DS.textPrimary)
                                .fontWeight(Self.walletLedgerWeight(trailing, ledger: ledger,
                                                                    inGreen: !thing.hasSecurityFlag("symbol")))
                                .monospacedDigit()
                                .lineLimit(1)
                                .layoutPriority(1)
                        }
                    }
                    if !line.isEmpty || (paired && under != nil) {
                        HStack(alignment: .firstTextBaseline, spacing: steady ? 0 : DS.Space.s2) {
                            // 15 in secondary ink, Holdings' line (prd §2024); a
                            // state still waiting takes the attention ink (§2025).
                            // Only the state WORD takes it (§1004, design pass
                            // D10): "Sending" amber, "· €141 arrives" grey.
                            Self.walletStateLine(line, waiting: acted?.waits == true || Self.walletIsUnderWay(thing))
                                .dsText(.fact15)
                                .lineLimit(1)
                            if paired, let under {
                                Spacer(minLength: DS.Space.s2)
                                Text(under)
                                    .dsText(.fact15).foregroundStyle(DS.textSecondary)
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .layoutPriority(1)
                            }
                        }
                    }
                }
                if !paired {
                Spacer(minLength: DS.Space.s2)
                // − out in the primary ink, + in green, what stayed yours grey
                // (prd §2025); a look-alike token never wears the green.
                Text(trailing)
                    .dsText(.price17)
                    .foregroundStyle(stays ? DS.textSecondary
                                     : trailing.hasPrefix("+") && !thing.hasSecurityFlag("symbol") ? DS.confirmInk
                                     : amount.known || acted?.figure != nil ? DS.textPrimary : DS.textTertiary)
                    .fontWeight(Self.walletLedgerWeight(trailing, ledger: ledger,
                                                        inGreen: !stays && !thing.hasSecurityFlag("symbol")))
                    .monospacedDigit()
                    .lineLimit(1)
                }
            }
            .frame(minHeight: sized ? Self.holdingsPitch(rung) : DSFeed.headHeight)
            .contentShape(Rectangle())
            }
        }
        .buttonStyle(RowPress())
        .dsHover()
        .modifier(rowEntrance(index))
        // Read as drawn for a folded app's row, never "Sent to £200".
        .accessibilityLabel(Text(verbatim: (folded || acted != nil
            ? [acted?.spoken ?? who, line, trailing, under ?? ""]
            : ["\(received ? String(localized: "Received from") : String(localized: "Sent to")) \(who)", arrived ?? "", trailing, under ?? ""])
            .filter { !$0.isEmpty }.joined(separator: ", ")))
        .walletListRow()
        }
    }

    /// Who the move was with and how it moved, as its row's lead: the
    /// transfer row's mark, and a fold's head of such rows (steady rows,
    /// 2026-12-10) wears its first member's.
    @ViewBuilder
    func walletMoveMark(_ thing: Thing, acted: WalletRowWords.Words?, peerLine: String?,
                        steady: Bool = false) -> some View {
        let seat = BridgeCatalog.seatName(forSource: thing.source)
        let symbol = WalletFlow.tokenSymbol(thing.transferAmount ?? "")
        // **A PROTOCOL'S ROW LEADS WITH WHAT IT DID (prd §1685).** A
        // swap's counterparty is a router, whose face is a stranger's
        // tint, and a deposit's lead was its token; the action glyph
        // leads and the protocol rides its corner, so its mark is
        // never read as the token that moved.
        let carrier = ProtocolMark.mark(counterparty: thing.transferCounterparty,
                                        venue: thing.transferVenue, source: thing.source)
        if peerLine != nil, let app = thing.transferVenue {
            // The payment app it went to (prd §2036), an app's squircle.
            BridgeIcon(name: app, size: DS.Face.list)
        } else if steady, let carrier, !thing.isFlagged, !WalletCards.isSpend(thing),
                  thing.source != SimpleFINShape.source {
            // **A KNOWN PLACE IS ITS OWN MARK (steady rows, 2026-12-10).** On
            // Transactions the line says what it did, so the protocol leads
            // whole, never as a corner on a generic tile.
            AssetMark(name: carrier, size: DS.Face.list)
        } else if let carrier, !WalletCards.isSpend(thing), thing.source != SimpleFINShape.source,
           !(thing.counterpartyAddress ?? "").isEmpty || !symbol.isEmpty {
            let act = WalletActionMark.action(direction: thing.transferDirection,
                                              sourceRef: thing.sourceRef)
            WalletMarkView(mark: .kind(thing.kind, flagged: thing.isFlagged,
                                       symbol: act.symbol, tint: Color(hex: act.hex),
                                       badge: carrier),
                           size: DS.Face.list)
        } else if let address = thing.counterpartyAddress, !address.isEmpty {
            WalletFace(address: address, size: DS.Face.list, circular: true)
        } else if WalletCards.isSpend(thing) {
            // A card spend's subject is the CARD, not the coin it
            // settled in (prd §1311, user: "why is this showing
            // Tether"): the row is named for the card two lines down,
            // and a Tether mark beside "Plasma One" reads as Tether's
            // row. The token stays on the subline.
            BridgeIcon(name: BridgeCatalog.seatName(forSource: thing.source),
                       size: DS.Face.list)
        } else if thing.source == SimpleFINShape.source {
            // A bank account's row wears its bank (prd §1663).
            // **APPS ARE SQUIRCLES, TOKENS AND PEOPLE CIRCLES (prd §2020):**
            // a bank, a card and a folded app wear the app's shape.
            BankMark(connID: SimpleFINShape.connID(fromRef: thing.sourceRef),
                     size: DS.Face.list)
        } else if symbol.isEmpty, thing.source != "Wallet" {
            // A folded app's row with no token (a Wise transfer, prd
            // §1067) wears its app's mark, not a "?" monogram.
            BridgeIcon(name: BridgeCatalog.seatName(forSource: thing.source),
                       size: DS.Face.list)
        } else if symbol.isEmpty {
            // No address and no token (a transfer named only in its
            // title, "from sam.eth"): the way it moved, never
            // AssetMark's "?" for an empty name (prd §1076).
            WalletMarkView(mark: .symbol(thing.transferDirection == "sent"
                                            ? "arrow.up.right" : "arrow.down.left",
                                         tint: DS.textSecondary),
                           size: DS.Face.list)
        } else if acted?.nameIsAsset == true, thing.source != "Wallet" {
            // The app names the other side, so its mark leads, an
            // app's squircle (prd §2025), never the token's coin.
            BridgeIcon(name: seat, size: DS.Face.list)
        } else {
            AssetMark(name: symbol, size: DS.Face.list)
        }
    }

    /// The row's own words when nothing names the other side ("Received 12.40
    /// USDC"); nil for a named counterparty or a card spend.
    static func walletMoveWords(_ thing: Thing) -> WalletRowWords.Words? {
        thing.transferCounterparty?.isEmpty == false || thing.counterpartyAddress != nil
            || WalletCards.isSpend(thing) ? nil : WalletRowWords.read(thing.title)
    }

    /// A move's name: the other side, its short address, the card, else what
    /// the words name. An asset is not who sent it: the app names the other
    /// side, unless the app is the Wallet itself, where the asset is all we know.
    static func walletMoveName(_ thing: Thing, acted: WalletRowWords.Words?) -> String {
        let seat = BridgeCatalog.seatName(forSource: thing.source)
        let actedName = acted.map { $0.nameIsAsset && thing.source != "Wallet" ? seat : $0.name }
        return thing.transferCounterparty.flatMap { $0.isEmpty ? nil : $0 }
            ?? thing.counterpartyAddress.map(WalletStore.shortAddress)
            ?? (WalletCards.isSpend(thing) ? seat : actedName ?? thing.title)
    }

    /// The due rows grouped under the day each falls due, soonest first.
    func walletComingUpDays(_ upcoming: [Thing]) -> [(String, [FeedRow])] {
        var order: [String] = []
        var groups: [String: [FeedRow]] = [:]
        // What is pending with no date (a Safe transaction in the queue, a
        // deposit under review, prd §1048 step 4) is waiting NOW, so it leads
        // under a time word rather than dropping off the list it heads.
        let now = Self.needsYouGroup
        // A card's offer is not an ask (Fable's pass, 2026-12-09): it stays
        // in its card's room and Statement's reading, never in Needs you.
        let upcoming = upcoming.filter { !MoneyReceipt.isOffer(ref: $0.sourceRef) }
        for thing in upcoming.live where thing.dueAt == nil || (thing.dueAt ?? .distantFuture) <= .now {
            if groups[now] == nil { order.append(now) }
            groups[now, default: []].append(.single(thing))
        }
        for thing in upcoming.live {
            guard let due = thing.dueAt, due > .now else { continue }
            let label = dayLabel(due)
            if groups[label] == nil { order.append(label) }
            groups[label, default: []].append(.single(thing))
        }
        return order.map { ($0, groups[$0] ?? []) }
    }

    /// Day groups over the stream's rows, newest first — `dayGroups`' rule
    /// (including its "drop what's still ahead" clause, which is now genuinely
    /// true here: anything future-dated leads Home under its own day, §1111).
    func walletStreamDays(_ rows: [FeedRow]) -> [(String, [FeedRow])] {
        let today = Self.groupingCalendar.startOfDay(for: .now)
        var order: [String] = []
        var groups: [String: [FeedRow]] = [:]
        for row in rows where Self.groupingCalendar.startOfDay(for: row.date) <= today {
            let label = dayLabel(row.date)
            if groups[label] == nil { order.append(label) }
            groups[label, default: []].append(row)
        }
        return order.map { ($0, groups[$0] ?? []) }
    }

    /// The stream's door — only when there's more behind it than the preview
    /// showed (no dead control when five rows is the whole history).
    /// The history screen's scope: an app the menu picked (`seat:<name>`), an
    /// address's book key, or nil for every row (prd §1048, step 4).
    var walletHistoryScope: String? {
        selectedSeat.map(RoomAccounts.scopeID) ?? selectedWallet.map(AddressBook.key(for:))
    }

    @ViewBuilder
    func walletSeeAllSection(older: Bool) -> some View {
        // **ONLY WHEN THERE IS MORE (prd §1587).** Activity already lists
        // every row the room fetched; the door stands only when the fetch
        // filled, so what it opens is older than what is here.
        if older {
            Section {
                // The one More row (prd §1386), at the rows' pitch (prd §1482).
                DSMoreRow(title: Text("Older transactions")) {
                    route.pushBridge(.walletHistory(scope: walletHistoryScope))
                }
                .walletListRow()
            }
        }
    }


    /// The wallet leads with holdings — real, from Alchemy (WalletIngest),
    /// one treemap per watched address, same doc Home and the Wallet screen
    /// render (ruling 2026-07-09: the old mock demo-only block never showed a
    /// real user anything real).
    @ViewBuilder
    var holdingsBlockSection: some View {
        if !blockStream.els.isEmpty {
                            VStack(alignment: .leading, spacing: DS.Space.s2) {
                    // THE DRAWING LEADS (2026-08-22, prd §447) — nothing above
                    // the map at all. §417 put the concentration sentence here
                    // at `heading24` on Lending's and Approvals' anatomy, and
                    // the same pass put a 22pt "What you hold" header directly
                    // above this card: two display lines stacked, then the
                    // map's own eyebrow saying the header's words again. The
                    // header is the card's title and always was.
                    GenRender(id: "root", els: blockStream.els)
                        // Private money read after the map was drawn folds
                        // into its tokens when it lands (prd §1809).
                        .onChange(of: walletPrivateByToken) { _, _ in
                            if let shown = portfolioShown { blockStream.paint(walletMapDoc(shown)) }
                        }
                        // The day's heat map (prd §1090): each tile's move.
                        .environment(\.holdingsDayMoves, walletHoldingMoves)
                        // SimpleFIN picked: its cash wears the bank's mark (prd §1702).
                        .environment(\.holdingsPickIsBank, selectedSeat?.source == SimpleFINShape.source)
                        // A tapped holdings cell opens its token's chart
                        // (2026-07-14): the thing sheet when watched, the quick
                        // sheet when it's just held; a routeless native-coin
                        // cell keeps its old door — the Wallet screen (no dead
                        // controls). The Feed sets its own handler —
                        // HomeScreen's doesn't reach this surface.
                        .environment(\.genProjectTap) { name in
                            // **A TILE OPENS ITS TOKEN (prd §1672, user: "if you
                            // tap the eth treemap eth opens but if you tap the
                            // others they don't")**: every held token's tile
                            // opens its sheet, as its row does.
                            let symbol = TokenQuickRoute.from(sentinel: name)?.symbol
                                ?? (name.hasPrefix("@wallet:") ? String(name.dropFirst("@wallet:".count)) : nil)
                            // **A SECTION'S TILE OPENS WHAT ITS HEAD OPENS (prd
                            // §1698):** an app's, Apps; Lent's, Lend; Private's,
                            // Move to private. Never a token sheet for a section.
                            if let symbol, WalletPortfolio.appCell(symbol) != nil {
                                DSHaptic.selection()
                                chrome.walletSection = .apps
                            } else if symbol == WalletPortfolio.lentSymbol {
                                walletOpenLend(.lend)
                            } else if symbol == PrivateMoney.walletSymbol {
                                walletOpenPrivate(.deposit)
                            } else if symbol == AztecAccountStore.walletSymbol {
                                // Aztec's tile opens Holdings, where its rows are.
                                DSHaptic.selection()
                                chrome.walletSection = .holdings
                            } else if let symbol,
                               let position = portfolioUnhidden?.positions.first(where: { $0.symbol == symbol }) {
                                walletOpenToken(position)
                            } else if let route = TokenQuickRoute.from(sentinel: name) {
                                if let thing = route.watchedThing(in: modelContext) {
                                    openThing(thing)
                                } else {
                                    // The combined map merges wallets, so a
                                    // cell tapped there carries the "held in"
                                    // breakdown with it (prd §155) — the fact
                                    // the per-wallet maps used to carry by
                                    // never merging in the first place.
                                    feedSheet = .token(route.withHolders(
                                        portfolio?.holders(forSymbol: route.symbol ?? "") ?? []))
                                }
                            } else if name.hasPrefix("@wallet") {
                                route.pushBridge(.wallet)
                            }
                        }
                    // The map says WHAT you hold; this one row says the two
                    // things it is structurally unable to say, and opens the
                    // rest. Three separate text objects until 2026-08-22 — see
                    // **THE TAIL LINE IS GONE** (user ruling, prd §483:
                    // *"get rid of the words"*). It carried a concentration
                    // sentence ("ETH 62% · 28% stables") and an "All 3 ›" door.
                    //
                    // Both were answers to a question the board alone could not
                    // settle — WHICH tokens, in what share — and the token list
                    // directly below the toggle now answers it properly, with
                    // every holding, its amount and its own percentage. The
                    // door in particular pointed at a tray showing less than
                    // the list it would have covered.
                }
                // **THE MAP FILLS THE BOX, IT DOES NOT SPELL A HEIGHT**
                // (2026-09-01, user: *"treemap is clipped in wallet"*).
                //
                // `GenTagMap` drew 160pt of cells under its own eyebrow,
                // subline and 18pt top padding — ~250pt into a 210pt
                // `DSRoomSlot`, which clips — so the bottom row of the
                // treemap was sliced along its lower edge. The same class the
                // chassis already records for the NFT quad, by a different
                // route: there the box lost a reserved headline, here the
                // drawing was taller than the box all along.
                //
                // The flag makes the cells absorb whatever the header leaves,
                // so it fits at any Dynamic Type size and survives any later
                // change to `visualSlot`.
                .environment(\.genFillsRoomSlot, true)
                // NO BOTTOM PADDING. The old `s3` closed the holdings CARD
                // (prd §160), and §483 deleted that card; inside a fixed box
                // it is no longer air below the map but 14pt taken OFF it,
                // which is 14pt the cells are then clipped by. Every other
                // scope's figure fills the slot — the NFT quad derives its
                // cell size from the whole of `visualSlot` — and this one
                // does now too.
                // **NO CARD** (user ruling, prd §483: *"your treemap is in a
                // card, we don't do cards"*). The room's drawings sit bare on
                // the page — the sparkline does, the flow diagram does, and a
                // surface under this one made it the only boxed figure left.
                //
                // **It IMPROVES the magnitude ramp rather than costing it**,
                // which is the opposite of what I assumed: `DS.ink`'s dark floor
                // is #131316 and the card was #111113 — two points apart, so the
                // quietest cell was very nearly invisible ON the card. Against
                // the #000 page it is nineteen points clear. The ramp is
                // untouched, and the user's "Darker" pick from 2026-08-10
                // stands.
                // The SECTION's own arrival, not the cells' — GenTagMap
                // already stages its cells once mounted; this is what
                // stops the whole treemap from hard-popping in the moment
                // the holdings read lands (2026-07-20, wallet streaming fix).
                .modifier(rowEntrance(1))
                // The card needs the page gutter the bare map didn't (it used
                // to bleed to the screen edge and self-pad its cells).
        }
    }
}


/// An app's newest thing, drawn inside the Wallet's box (prd §1067): its
/// mark, where and when, the title on the box's headline rung and a line of
/// its words. The box supplies the well, so this draws none.
struct WalletSeatLatestLead: View {
    let thing: Thing

    /// Liveness guard (build 188, `ThingRowKeying.swift`): a heal can delete
    /// the thing while this is on screen.
    var body: some View {
        if thing.isLive { liveBody }
    }

    private var liveBody: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            HStack(spacing: DS.Space.s2) {
                BridgeIcon(name: BridgeCatalog.seatName(forSource: thing.source),
                           size: DS.Face.badge, circular: true)
                Text(thing.source)
                Text(verbatim: "·")
                LiveTimeText(date: thing.capturedAt)
            }
            .dsText(.subhead12)
            .foregroundStyle(DS.textTertiary)
            Text(thing.title)
                .dsText(.heading28)
                .foregroundStyle(DS.textPrimary)
                .lineLimit(3)
            // A link is no line to read (prd §1070's rule, kept here too).
            if !thing.content.isEmpty, !FeedLedeCard.isBareLink(thing.content) {
                Text(thing.content)
                    .dsText(.body17)
                    .foregroundStyle(DS.textSecondary)
                    .lineLimit(3)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

extension FeedScreen {
    /// **EVERY TOP-LEVEL SECTION OF A WALLET PAGE STANDS ON THE FEED'S CARD
    /// (prd §1225, user: "pk do it")**, its name in pink with its glyph, as
    /// Home's lists do; white is left for a group inside a card. `anchor` is
    /// where a checkup count lands.
    ///
    /// **A CARD NAMED LIKE ITS PAGE DRAWS NO NAME (prd §1480):** on a page a
    /// door opened, the title already says "Wallet · Positions", so the one
    /// list under it says nothing twice (§208). A page holding several groups
    /// (Needs you, Permissions, Threats) keeps each group's name.
    @ViewBuilder
    func walletCard<Rows: View>(_ name: String, glyph: String, anchor: String? = nil,
                                mark: String? = nil, bubbled: Bool = true,
                                @ViewBuilder rows: () -> Rows) -> some View {
        if walletPageNames(name) {
            // Nameless, never bubbleless (owner, 2026-12-15): Linked's list
            // stood bare over "Not in your total" in its bubble.
            SectionPanelGroup(anchor: anchor ?? name) {
                EmptyView()
            } rows: {
                Section { rows() }
            }
            .environment(\.feedSectionPanelFilled, bubbled && SectionPanel.bubbled)
            .environment(\.feedSectionTold, true)
            // The opening over it already says what it is: one small gap.
            .environment(\.feedSectionClose, true)
        } else {
            SectionPanelGroup(anchor: anchor) {
                SectionPanelName(name: name, glyph: glyph, mark: mark)
            } rows: {
                Section { rows() }
            }
            // One bubble per section, as the Feed's (4.0.1). Time runs on the
            // page (`bubbled: false`): a chart of months is a ledger.
            .environment(\.feedSectionPanelFilled, bubbled && SectionPanel.bubbled)
            // **EVERY WALLET BUBBLE IS SAID TO YOU (owner, 2026-12-10: "the
            // bubbles on the wallet pages should have that tear drop kind of
            // pointy edge … so they look like a chat thing and not just a
            // card").** The small corner at the foot, on the leading side:
            // the trailing one is your own reply's (Move).
            .environment(\.feedSectionTold, true)
        }
    }

    /// What you can do on this page, as your replies (`DSReplyActs`).
    /// `named`: a named list follows, whose own air is the section gap.
    func walletReplies(_ acts: [DSReplyActs.Act], named: Bool = false) -> some View {
        Section {
            DSReplyActs(acts: acts)
                .padding(.bottom, named ? -(DSBubble.gap + Self.rowAir) : 0)
                .walletRepliesRow()
        }
    }

    /// Whether `name` is the title of the Wallet page on screen — a page a
    /// door opened, not a tile, which names its own list in its box.
    func walletPageNames(_ name: String) -> Bool {
        guard source == CategoryFold.walletRoom, pinnedWalletSection == nil,
              let page = chrome.walletSection, !page.isTile else { return false }
        return page.label == name
    }
}

extension EnvironmentValues {
    /// Whether a row stands under the Wallet's "Needs you" heading
    /// (`NeedsYouWords`, prd §1378).
    var dsUnderNeedsYou: Bool {
        get { self[DSUnderNeedsYouKey.self] }
        set { self[DSUnderNeedsYouKey.self] = newValue }
    }

    /// Whether a row stands on Needs you's page, where its long press
    /// offers Mark as seen (`NeedsYouSeen`).
    var dsNeedsYouSeeable: Bool {
        get { self[DSNeedsYouSeeableKey.self] }
        set { self[DSNeedsYouSeeableKey.self] = newValue }
    }
}

private struct DSUnderNeedsYouKey: EnvironmentKey {
    static let defaultValue = false
}

private struct DSNeedsYouSeeableKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Transactions' day rows draw their amounts as a quiet ledger
    /// (`FeedScreen.walletLedgerWeight`): regular, money in semibold.
    @Entry var walletLedgerAmounts = false
}

/// Under way's rows as a thread (`DSThreadBubble`), in the panels' grey as
/// Risks' are: a `DSFeedRow` in it (a move running behind its sheet) draws
/// its line inside its bubble. Off, the environment is left as it was.
private struct UnderWayThread: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on {
            content
                .environment(\.dsThread, true)
                .environment(\.dsThreadLine, true)
                .environment(\.dsThreadInside, true)
                .environment(\.dsThreadFill, SectionPanel.said)
        } else {
            content
        }
    }
}

/// **WHAT LANDED SETTLES INTO ITS DAY (2026-12-15).** A move that stood in
/// Under way's bubble keeps it for a beat where its day's row now is, then
/// the bubble lets go and the row is the ledger's. Reduce Motion: the row.
private struct UnderWaySettles: ViewModifier {
    let id: String
    let moving: Bool
    @MainActor static var seen: Set<String> = []
    @State private var held = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .background {
                if held {
                    DSBubble.list().fill(SectionPanel.said)
                        .padding(.horizontal, HomeSlipPaper.margin - DSRoomChassis.rowInset)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }
            }
            .onAppear {
                if moving { Self.seen.insert(id) }
                else if Self.seen.remove(id) != nil, !reduceMotion { held = true }
            }
            .task(id: held) {
                guard held else { return }
                try? await Task.sleep(for: .seconds(0.9))
                withAnimation(.easeInOut(duration: 0.6)) { held = false }
            }
    }
}

/// A day bubble's cap: the panel's rounded top or foot, or the row's own
/// bare background when the day stands unbubbled.
private struct DayBubbleCap: ViewModifier {
    let part: SectionPanel.Part
    let on: Bool
    @Environment(\.feedSectionPanelInset) private var inset
    func body(content: Content) -> some View {
        if on {
            content.listRowBackground(SectionPanel(part: part, inset: inset, filled: true, told: true))
        } else {
            content.feedRowBackground()
        }
    }
}

/// **ONE MONEY ROW ON TRANSACTIONS, STEADY (owner, 2026-12-10).** Read once
/// per layout pass (`walletSteadyLayout`), drawn by `walletSteadyRow`: the
/// name over what happened, the dollars over the token's quantity.
struct WalletSteady {
    enum Lead {
        /// The transfer row's own mark (`walletMoveMark`).
        case move
        /// A token's or a place's mark (`AssetMark`).
        case asset(String)
        /// What it did, where nothing better is known.
        case act(WalletActionMark.Action)
        case glyph(String)
    }
    enum Ink { case into, out, even }
    /// The fold key every NFT mint shares.
    static let nftKey = "nft"

    var name: String
    /// What happened: "Sent", "Received privately", "Swapped on Aerodrome".
    var said: String
    /// A fact after it: the account, Pending, "Through Permit2".
    var extra: String? = nil
    /// Signed dollars ("−$2.00"), unsigned when the money stayed yours.
    var dollars: String? = nil
    /// The token's quantity, unsigned ("0.0013 ETH").
    var quantity: String? = nil
    /// The quantity's sign when it stands in the dollars' place.
    var sign = ""
    var ink: Ink = .even
    /// Nothing priced it: the quantity leads and "No price" stands under it.
    var noPrice = false
    var lead: Lead
    var spoken: String
    var facts: WalletRowFold.Facts
    /// Drawn by the transfer row unless it heads or sits in a fold.
    var transfer = false

    var line: String { [said, extra ?? ""].filter { !$0.isEmpty }.joined(separator: " · ") }
    var money: String? { dollars ?? quantity.map { sign + $0 } }
    var under: String? {
        if dollars != nil { return quantity }
        return noPrice && quantity != nil ? String(localized: "No price") : nil
    }
}

/// Transactions' steady rows for one layout pass: each row's words, the
/// folds' heads by their row id, and the members drawn under an open head.
struct WalletSteadyBook {
    var rows: [String: WalletSteady] = [:]
    var heads: [String: WalletRowFold.Fold] = [:]
    var children: Set<String> = []
}
