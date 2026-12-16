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
        more = false
        openPlace = nil
        openToken = nil
        openSmall = []
        lens = picked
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
    func toggle(token id: String) { openToken = openToken == id ? nil : id }

    func openSmallRows(_ id: String) { openSmall.insert(id) }
}

/// **WHAT YOU HOLD IS ON HOME (owner, 2026-12-16: "i don't think we want to
/// put holdings on home and then also on a second page, that just means we
/// failed at it on home").** Three chips and one card under the balance. All
/// is what your apps hold (Linked), then your biggest tokens, so the rows add
/// up to the balance; Private and Public are their places. One rule (owner,
/// 2026-12-16): a chevron down opens here, a place or a token alike; a
/// chevron right goes to a page. The rows inside open a sheet.
extension FeedScreen {
    /// The lens is your own money's: never an app's pick nor a followed
    /// wallet's, which hold one kind of thing.
    var walletHoldingsLensOn: Bool { walletShowsPrivatePlaces }

    /// A token's move in a day worth saying on its row.
    static let homeMoveFloor = 0.05

    /// The chips and the card, two rows of Home's list.
    @ViewBuilder
    func homeHoldingRows() -> some View {
        let fold = HoldingsFold.shared
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let lensOn = walletHoldingsLensOn
        let lens: HoldingsLens = lensOn ? fold.lens : .all
        let lent = walletLentStanding
        let tokens = portfolioShown?.tokensOnly(appsApart: walletOnAll).positions ?? []
        let listed = walletAssetEntries(tokens: tokens, lent: lent, mask: mask)
        let assets = HoldingsAssets.fold(listed.entries)
        let apps = homeApps
        let privately = lensOn ? homePrivatePlaces : []
        let publicly = lensOn ? homePublicGroups(tokens: tokens, lent: lent) : []
        let extras = homeHoldingExtras(mask: mask)
        // A new account holds nothing yet: the two tokens most arrive as.
        let rows = HoldingsAssets.shut(max(assets.count, assets.isEmpty ? 2 : 0), linked: !apps.isEmpty, extras: !extras.isEmpty)
        // One height for every view, so a pick moves nothing under the card.
        let lines = max(rows.lines, privately.count, publicly.count)

        if lensOn {
            homeHoldingChips(lens, mask: mask)
                .listRowInsets(.init(top: 0, leading: HomeSlipPaper.margin,
                                     bottom: DSBubble.gap - DS.Space.s1, trailing: HomeSlipPaper.margin))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .homeHoldingReads(self, lent: lent)
        }
        HomeHoldingsCard(lines: lines, view: lens) {
            switch lens {
            case .all:
                homeAllRows(assets, opens: listed.opens, tokens: tokens, shown: rows.shown, apps: apps,
                            extras: extras, mask: mask)
                    // A short list takes the card's height in its own air.
                    .environment(\.homeHoldingTall, fold.more ? 1
                        : HoldingsAssets.placePitch(rows.lines, lines: lines, line: 1, tallest: HomeHoldingPitch.tallest))
            case .privately:
                homeRestoring
                ForEach(privately) { place in
                    homePlaceRow(place, count: privately.count, lines: lines, mask: mask,
                                 empty: walletPrivatePlaceEmpty(place, rows: PrivateMoneyStore.shared.rows)) {
                        walletPrivateGroupRows(place, rows: PrivateMoneyStore.shared.rows, mask: mask)
                    }
                }
            case .publicly:
                ForEach(publicly) { group in
                    homePlaceRow(group.place, count: publicly.count, lines: lines, mask: mask, empty: group.rows.isEmpty) {
                        homeNetworkRows(group, lent: lent, mask: mask)
                    }
                }
            }
        }
        .bubbleArrives(1, from: DSBubble.dealt)
        .listRowInsets(.init(top: 0, leading: HomeSlipPaper.margin,
                             bottom: HomeSlipPaper.gap, trailing: HomeSlipPaper.margin))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .task(id: lines) { HomeHeadShape.remember(lines) }
    }

    // MARK: - The chips

    /// All, Private and Public with what each comes to, but the one picked:
    /// its figure is the balance over it. They give up their air, then wrap, before a
    /// figure is cut.
    private func homeHoldingChips(_ lens: HoldingsLens, mask: String?) -> some View {
        let fold = HoldingsFold.shared
        let sides = homeSides
        let all = portfolioShown.map { homeBalanceUSD($0) } ?? 0
        let figure: (HoldingsLens) -> String? = { one in
            if one == lens { return nil }
            return switch one {
            case .all: mask ?? WalletValue.exactMoney(all)
            case .privately: mask ?? WalletValue.exactMoney(sides.privateUSD)
            case .publicly: mask ?? WalletValue.exactMoney(sides.publicUSD)
            }
        }
        let chip: (HoldingsLens, Bool) -> DSBubbleChip = { one, tight in
            DSBubbleChip(words: one.label, figure: figure(one), on: lens == one, tight: tight) { fold.pick(one) }
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: DS.Space.s2) { ForEach(HoldingsLens.allCases) { chip($0, false) } }
            HStack(spacing: DS.Space.s1) { ForEach(HoldingsLens.allCases) { chip($0, true) } }
            FlowLayout(spacing: DS.Space.s2) { ForEach(HoldingsLens.allCases) { chip($0, false) } }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Holdings by"))
    }

    // MARK: - All

    @ViewBuilder
    private func homeAllRows(_ assets: [HoldingsAssets.Asset], opens: [String: () -> Void],
                             tokens: [WalletPortfolio.Position], shown: Int, apps: [HomePlace],
                             extras: [HomeHoldingExtra], mask: String?) -> some View {
        let fold = HoldingsFold.shared
        let moves = walletHoldingMoves
        homeRestoring
        // What keeps a place out of the figure over it is said here too.
        if walletShowsPrivatePlaces, let status = TacitAccount.shared.status, status.warns {
            walletTacitStatusRow(status, named: true)
        }
        if assets.isEmpty {
            // Nothing held yet: what will fill it, empty, and the way in.
            ForEach(["ETH", "USDC"], id: \.self) { symbol in
                HomeHoldingLine(name: symbol, figure: mask ?? "$0", figureInk: DS.textSecondary,
                                act: { MoveMenu.pick(.receive, chrome) }) {
                    AssetMark(name: symbol, size: DS.Mark.row)
                }
                .accessibilityHint(Text(MoveMenu.Verb.receive.label))
            }
        }
        // What your apps hold leads: the biggest part of most balances, and
        // the one line here that goes to a page.
        if !apps.isEmpty {
            HomeLinkedLine(apps: walletHolderGroups.apps.sorted { $0.usd > $1.usd }.map(Self.venueMark),
                           figure: mask ?? WalletValue.exactMoney(homeAppsUSD)) { homeOpen(.apps) }
        }
        let rest = Array(assets.dropFirst(shown))
        let small = fold.more ? HoldingsAssets.foldIndex(assets.map(\.worth)) : nil
        let smallOpen = fold.openSmall.contains(HoldingsFold.allSmall)
        let list = !fold.more ? Array(assets.prefix(shown))
            : Array(assets.prefix(smallOpen ? Self.homeTokenCap : min(small ?? assets.count, Self.homeTokenCap)))
        ForEach(list) { asset in
            homeTokenRow(asset, opens: opens, position: tokens.first { $0.symbol.uppercased() == asset.id },
                         move: moves[HoldingMoves.key(asset.symbol)], mask: mask)
                .transition(.opacity)
        }
        if fold.more {
            if let small, !smallOpen {
                let usd = assets[small...].reduce(0) { $0 + $1.usd }
                HomeHoldingLine(name: String(localized: "\(assets.count - small) under $10"), nameInk: DS.textSecondary,
                                figure: mask ?? WalletValue.exactMoney(usd), figureInk: DS.textSecondary, tail: .down,
                                act: { withAnimation(DS.Motion.standard) { fold.openSmallRows(HoldingsFold.allSmall) } })
            } else if assets.count > Self.homeTokenCap {
                // Past what a page should draw, the searchable list.
                HomeHoldingLine(name: String(localized: "See all \(assets.count) tokens"), nameInk: DS.textSecondary,
                                tail: .right, act: { feedSheet = .walletTokens })
            }
        } else if !rest.isEmpty || !extras.isEmpty {
            let usd = rest.reduce(0) { $0 + $1.usd }
            HomeHoldingLine(name: rest.isEmpty ? String(localized: "More") : String(localized: "\(rest.count) more"),
                            nameInk: DS.textSecondary,
                            figure: rest.isEmpty ? nil : mask ?? WalletValue.exactMoney(usd),
                            figureInk: DS.textSecondary, tail: .down,
                            act: { withAnimation(DS.Motion.standard) { fold.toggleMore() } })
        }
        if fold.more {
            VStack(spacing: 0) {
                ForEach(extras) { extra in
                    HomeHoldingLine(name: extra.name, figure: extra.figure, figureInk: extra.ink, tail: .right,
                                    act: extra.open)
                }
            }
            .padding(.top, extras.isEmpty ? 0 : DS.Space.s2)
            HomeHoldingLine(name: String(localized: "Less"), nameInk: DS.textSecondary, tail: .up,
                            act: { withAnimation(DS.Motion.standard) { fold.toggleMore() } })
        }
    }

    /// What one page draws of a long list before the searchable one.
    static let homeTokenCap = 60

    /// A token: a tap opens it in place, a line for each place it sits in,
    /// and a line opens that place's own sheet; Send, Swap and Hide on a
    /// long press.
    @ViewBuilder
    private func homeTokenRow(_ asset: HoldingsAssets.Asset, opens: [String: () -> Void],
                              position: WalletPortfolio.Position?, move: Double?, mask: String?) -> some View {
        let fold = HoldingsFold.shared
        let open = fold.openToken == asset.id
        let big = move.flatMap { abs($0) >= Self.homeMoveFloor ? $0 : nil }
        let figure = asset.worth > 0 ? mask ?? WalletValue.exactMoney(asset.worth) : asset.amount.map(WalletValue.held)
        let row = HomeHoldingLine(name: asset.symbol,
                                  fact: asset.alert ?? big.map { WatchlistRules.change($0 * 100).words },
                                  factInk: asset.alert != nil ? DS.attentionInk : DS.textSecondary,
                                  figure: figure, figureInk: asset.usd > 0 ? DS.textPrimary : DS.textSecondary,
                                  spoken: asset.places, state: open,
                                  act: { withAnimation(DS.Motion.standard) { fold.toggle(token: asset.id) } }) {
            AssetMark(name: asset.symbol, size: DS.Mark.row)
        }
        VStack(spacing: 0) {
            if let position {
                row.contextMenu {
                    TokenHideMenu(position: position, onHide: { target, hide in walletSetHidden(target, hidden: hide) })
                }
            } else {
                row
            }
            if open {
                VStack(spacing: Self.rowAir * 2) {
                    ForEach(asset.entries, id: \.key) { homeTokenPlaceRow($0, opens: opens, mask: mask) }
                }
                .homeHoldingNest()
            }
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
        let figure: String?
        var ink: Color = DS.textSecondary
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
            out.append(.init(name: WalletSection.positions.label, figure: nearest ?? positions.formatted(),
                             ink: nearest != nil && walletBorrowAtRisk ? DS.attentionInk : DS.textSecondary) { homeOpen(.positions) })
        }
        if selectedSeat == nil, nftShelfEntry != nil {
            out.append(.init(name: WalletSection.nfts.label, figure: walletNFTCount) { homeOpen(.nfts) })
        }
        if let percent = walletSavingsGoalPercent {
            out.append(.init(name: String(localized: "Savings goal"), figure: percent) {
                DSHaptic.selection()
                feedSheet = .savingsGoal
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
    private func homePlaceRow<Rows: View>(_ place: HomePlace, count: Int, lines: Int, mask: String?, empty: Bool,
                                          @ViewBuilder rows: () -> Rows) -> some View {
        let fold = HoldingsFold.shared
        let open = fold.openPlace == place.id && !empty
        let usd = place.usd
        VStack(spacing: 0) {
            HomeHoldingLine(name: place.name,
                            fact: place.stale().map { String(localized: "as of \(AccountPageShape.ago($0))") },
                            figure: usd.map { $0 < 0.01 ? "$0" : mask ?? WalletValue.exactMoney($0) },
                            figureInk: (usd ?? 0) < 0.01 ? DS.textSecondary : DS.textPrimary,
                            // A short list takes the card's height in its own air.
                            pitch: HoldingsAssets.placePitch(count, lines: lines, line: 1, tallest: HomeHoldingPitch.tallest),
                            state: empty ? nil : open,
                            act: empty ? nil : { withAnimation(DS.Motion.standard) { fold.toggle(place: place.id) } }) {
                if let mark = Self.placeMark(place.id) {
                    DSPlaceMark(mark: mark)
                } else {
                    AssetMark(name: place.name, size: DS.Mark.row)
                }
            }
            if open {
                VStack(spacing: Self.rowAir * 2) { rows() }.homeHoldingNest()
            }
        }
    }

    /// One network's tokens, biggest first, those under $10 behind one line.
    @ViewBuilder
    private func homeNetworkRows(_ group: PublicNetwork,
                                 lent: (lend: LendMove, account: String, rows: [AaveLend.Market], roundUps: String?)?,
                                 mask: String?) -> some View {
        let fold = HoldingsFold.shared
        let at = fold.openSmall.contains(group.id) ? nil : HoldingsAssets.foldIndex(group.usds)
        ForEach(Array(group.rows.prefix(min(at ?? group.rows.count, Self.homeTokenCap)))) { row in
            walletPublicRow(row, lent: lent, mask: mask)
        }
        if let at {
            walletSmallFoldRow(count: group.rows.count - at, usd: group.usds[at...].reduce(0, +), mask: mask) {
                fold.openSmallRows(group.id)
            }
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
        HomeHoldingsCard(lines: HomeHeadShape.lines) {
            ForEach(0..<HomeHeadShape.lines, id: \.self) { _ in
                HomeHoldingLine(name: "", act: nil) { Circle().fill(DSSkeleton.shape) }
                    .overlay(alignment: .leading) {
                        HomeHeadShape.bar(width: 64, height: 12)
                            .padding(.leading, DS.Mark.row + HomeHoldingLine<EmptyView>.gap)
                    }
                    .overlay(alignment: .trailing) { HomeHeadShape.bar(width: 48, height: 12) }
            }
        }
        // The chips' own height over it.
        .padding(.top, walletHoldingsLensOn ? 46 + DSBubble.gap - DS.Space.s1 : 0)
        .listRowInsets(.init(top: 0, leading: HomeSlipPaper.margin,
                             bottom: HomeSlipPaper.gap, trailing: HomeSlipPaper.margin))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityHidden(true)
    }
}

private extension View {
    /// What opened under a row: stepped in to its names' column.
    func homeHoldingNest() -> some View {
        environment(\.walletNested, true)
            .padding(.leading, DS.Mark.row + HomeHoldingLine<EmptyView>.gap)
            .padding(.bottom, DS.Space.s2)
            // Once the rows under it have made room.
            .transition(.homeHoldingRows)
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
    }
}

/// The card: a told bubble, as tall as `lines` rows whatever view stands in
/// it, taller only for what you opened.
extension EnvironmentValues {
    /// How tall the card's rows stand, in rows.
    @Entry var homeHoldingTall = 1.0
}

extension AnyTransition {
    /// Out at once, then in.
    static let homeHoldingRows = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeOut(duration: 0.2).delay(0.07)),
        removal: .opacity.animation(.easeOut(duration: 0.08)))
}

struct HomeHoldingsCard<Rows: View>: View {
    let lines: Int
    var view: HoldingsLens = .all
    @ViewBuilder let rows: () -> Rows
    @ScaledMetric(relativeTo: .title3) private var pitch: CGFloat = HomeHoldingPitch.line

    var body: some View {
        ZStack(alignment: .top) {
            // The card stays and its rows change: one view goes before the
            // next comes, so two lists are never read through each other.
            VStack(spacing: 0) { rows() }
                .id(view)
                .transition(.homeHoldingRows)
        }
            // From the top: a place opening grows the card under its rows,
            // and nothing above it moves.
            .frame(maxWidth: .infinity, minHeight: pitch * CGFloat(lines), maxHeight: .infinity, alignment: .top)
            .padding(.horizontal, DS.Space.s4)
            .padding(.vertical, DS.Space.s2)
            .background(HomeSlipPaper.fill, in: DSBubble.told(HomeSlipPaper.corner))
            // Rows on their way out stay inside the card as it shortens.
            .clipShape(DSBubble.told(HomeSlipPaper.corner))
    }
}

enum HomeHoldingPitch {
    /// One even row, whatever it is worth.
    static let line: CGFloat = 40
    /// How much taller a place's row may stand, in a view with fewer rows
    /// than the card is tall.
    /// Three fill five rows' height.
    static let tallest = 5.0 / 3
}

/// **ONE ROW, ONE SIZE (owner, 2026-12-16, over the size-is-worth rows:
/// "it kind of makes things busy").** A mark, a name, at most one short fact,
/// a figure. A chevron after the name says what the tap does: down opens
/// here, right goes. After the name, as Transactions and the doors wear
/// theirs, so every amount on the card ends on one edge (2026-12-16).
struct HomeHoldingLine<Mark: View>: View {
    enum Tail: String { case down = "chevron.down", up = "chevron.up", right = "chevron.right" }

    let name: String
    var nameInk: Color = DS.textPrimary
    var fact: String? = nil
    var factInk: Color = DS.textSecondary
    var figure: String? = nil
    var figureInk: Color = DS.textPrimary
    var tail: Tail? = nil
    /// Its height, in rows.
    var tall = 1.0
    /// What is said aloud and not drawn (the places a token sits in).
    var spoken: String? = nil
    /// Open or shut, for a row that opens in place.
    var state: Bool? = nil
    /// It goes to a page, at a row's own size (Linked).
    var goes = false
    let act: (() -> Void)?
    let mark: Mark

    static var gap: CGFloat { DS.Space.s4 }

    init(name: String, nameInk: Color = DS.textPrimary, fact: String? = nil, factInk: Color = DS.textSecondary,
         figure: String? = nil, figureInk: Color = DS.textPrimary, tail: Tail? = nil,
         pitch tall: Double = 1, spoken: String? = nil, state: Bool? = nil, goes: Bool = false, act: (() -> Void)?,
         @ViewBuilder mark: () -> Mark) {
        self.name = name; self.nameInk = nameInk; self.fact = fact; self.factInk = factInk
        self.figure = figure; self.figureInk = figureInk; self.tail = tail
        self.tall = tall; self.spoken = spoken; self.state = state; self.goes = goes; self.act = act; self.mark = mark()
    }

    @ScaledMetric(relativeTo: .title3) private var pitch: CGFloat = HomeHoldingPitch.line
    @ScaledMetric(relativeTo: .title3) private var middle: CGFloat = 6
    @Environment(\.homeHoldingTall) private var roomy
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let act {
            Button {
                if tail != nil || state != nil { DSHaptic.selection() }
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
        Text(verbatim: [name, fact, spoken, figure].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". "))
    }

    private var line: some View {
        HStack(spacing: Self.gap) {
            // A grey line keeps the names' column and draws no mark.
            mark.frame(width: DS.Mark.row, height: DS.Mark.row)
            if typeSize.isAccessibilitySize {
                // One line where it fits whole, else the money under the name.
                ViewThatFits(in: .horizontal) {
                if fact == nil {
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

    /// The name and its chevron, what stands beside them, and the money.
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
            money.lineLimit(1).fixedSize().layoutPriority(2)
        }
    }

    private var title: some View {
        // A grey line is a step quieter than what it stands under.
        Text(verbatim: name).dsText(tail == nil ? .heading20 : .body17).fontWeight(.medium).foregroundStyle(nameInk)
    }

    @ViewBuilder private var said: some View {
        if let fact { Text(verbatim: fact).dsText(.fact15).foregroundStyle(factInk) }
    }

    @ViewBuilder private var money: some View {
        if let figure {
            Text(verbatim: figure).dsText(tail == nil ? .price20 : .body17)
                .fontWeight(tail == nil ? .semibold : .medium)
                .monospacedDigit().foregroundStyle(figureInk)
                .contentTransition(.numericText())
        }
    }

    @ViewBuilder private var chevron: some View {
        if let tail {
            Image(systemName: tail.rawValue).dsGlyph(.tick, weight: .bold)
                .foregroundStyle(DS.textSecondary).accessibilityHidden(true)
        } else if goes {
            Image(systemName: Tail.right.rawValue).dsGlyph(.tick, weight: .bold)
                .foregroundStyle(DS.textSecondary).accessibilityHidden(true)
        } else if let state {
            // It opens where it stands: its chevron turns with it.
            Image(systemName: Tail.down.rawValue).dsGlyph(.tick, weight: .bold)
                .foregroundStyle(DS.textSecondary).accessibilityHidden(true)
                .rotationEffect(.degrees(state ? 180 : 0))
        }
    }
}

extension HomeHoldingLine where Mark == Color {
    init(name: String, nameInk: Color = DS.textPrimary, fact: String? = nil, factInk: Color = DS.textSecondary,
         figure: String? = nil, figureInk: Color = DS.textPrimary, tail: Tail? = nil,
         act: (() -> Void)?) {
        self.init(name: name, nameInk: nameInk, fact: fact, factInk: factInk, figure: figure, figureInk: figureInk,
                  tail: tail, act: act) { Color.clear }
    }
}

/// What your apps hold, in one line: up to four of their marks where every
/// row wears its own, their sum, and the page that lists them.
struct HomeLinkedLine: View {
    /// Each app's mark, most money first.
    let apps: [String]
    let figure: String
    let act: () -> Void

    var body: some View {
        HomeHoldingLine(name: WalletSection.apps.label, figure: figure, goes: true, act: act) {
            HomeMarkCluster(marks: apps)
        }
    }
}

/// Two by two in one mark's square; one app wears its whole mark.
struct HomeMarkCluster: View {
    let marks: [String]
    static let gap: CGFloat = DS.Space.s1 / 2
    private var small: CGFloat { (DS.Mark.row - Self.gap) / 2 }

    var body: some View {
        var seen: Set<String> = []
        let shown = Array(marks.filter { seen.insert($0).inserted }.prefix(4))
        if shown.count < 2 {
            ForEach(shown, id: \.self) { BridgeIcon(name: $0, size: DS.Mark.row) }
        } else {
            VStack(alignment: .leading, spacing: Self.gap) {
                ForEach([0, 2], id: \.self) { row in
                    HStack(spacing: Self.gap) {
                        ForEach(shown.dropFirst(row).prefix(2), id: \.self) { BridgeIcon(name: $0, size: small) }
                    }
                }
            }
            .accessibilityHidden(true)
        }
    }
}
