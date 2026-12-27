import SwiftUI

/// **THE WATCHLIST ON THE WALLET.** Yours, apart from Following:
/// open on Home under the doors (five tokens, then "All N tokens"), every
/// token on its page, and one token's price, chart and what you hold on its
/// own. The store is `Watchlist`, the prices `WatchlistPrices`, the search
/// `WatchTokenSheet`.
extension FeedScreen {

    /// What your own account holds, by symbol, in dollars: the line a
    /// watched token you hold wears. Your Casberi account only (only
    /// it is yours), never a wallet you follow.
    /// The figure is Holdings' own for the token, private places and what is
    /// lent included: the same ETH read $417 here and $3,266 there.
    var walletHeldSymbols: [String: Double] {
        var out: [String: Double] = [:]
        if walletOnAll {
            let tokens = portfolioShown?.tokensOnly(appsApart: true).positions ?? []
            for asset in HoldingsAssets.fold(walletAssetEntries(tokens: tokens, lent: walletLentStanding,
                                                                mask: nil).entries) where asset.usd > 0 {
                out[asset.symbol.uppercased()] = asset.usd
            }
            return out
        }
        for position in portfolio?.positions ?? [] {
            let mine = position.holders.filter { YourAccountDemo.isYours($0.address) }.reduce(0) { $0 + $1.usd }
            if mine > 0 { out[position.symbol.uppercased(), default: 0] += mine }
        }
        return out
    }

    /// What the Watch a token tray offers before you type: each holding of
    /// your own account, largest first, with the ids it can be watched under
    /// (`WatchlistRules.holdingIDs`), so a tap watches what you hold rather
    /// than whatever a search finds wearing its ticker.
    var walletHeldTokens: [WatchTokenSheet.Held] {
        var usd: [String: Double] = [:]
        var contracts: [String: [(key: String, usd: Double)]] = [:]
        var route: [String: String] = [:]
        for position in portfolio?.positions ?? [] {
            let mine = position.holders.filter { YourAccountDemo.isYours($0.address) }.reduce(0) { $0 + $1.usd }
            guard mine > 0 else { continue }
            let symbol = position.symbol.uppercased()
            usd[symbol, default: 0] += mine
            contracts[symbol, default: []] += position.parts
                .filter { YourAccountDemo.isYours($0.holder) }
                .map { (key: $0.key, usd: $0.usd) }
            if route[symbol] == nil, let r = position.route { route[symbol] = r }
        }
        #if DEBUG
        // `-watchHeldSample "SYMBOL|<network>:<contract>|<usd>"`: a holding of
        // your own for the simulator, which has no account to hold one.
        if let raw = UserDefaults.standard.string(forKey: "watchHeldSample") {
            let p = raw.split(separator: "|").map(String.init)
            if p.count == 3, let dollars = Double(p[2]) {
                usd[p[0].uppercased(), default: 0] += dollars
                contracts[p[0].uppercased(), default: []].append((key: p[1].lowercased(), usd: dollars))
            }
        }
        #endif
        return usd.sorted { $0.value > $1.value }.map { symbol, dollars in
            let keys = Dictionary((contracts[symbol] ?? []).map { ($0.key, $0.usd) }, uniquingKeysWith: +)
                .sorted { $0.value > $1.value }
                .map(\.key)
            return WatchTokenSheet.Held(
                symbol: symbol, usd: dollars,
                ids: WatchlistRules.holdingIDs(symbol: symbol, contracts: keys, route: route[symbol],
                                               coingecko: MainnetPrices.ids,
                                               llamaChains: DefiLlamaPrices.chainKey))
        }
    }

    // MARK: - Home

    // MARK: - The Watchlist page

    @ViewBuilder
    var walletWatchlistPage: some View {
        let tokens = Watchlist.shared.tokens
        // **THE VERB LEADS THE LIST (owner, 2026-12-24, one foundation;
        // amends 2026-12-07, when it ended it):** under a long list it was a
        // scroll away. The +'s own step: one act, one design.
        walletReplies([.init(String(localized: "Watch a token")) { chrome.homeAdding = homeAdding(at: .watch) }])
            .task(id: tokens.map(\.id)) { await WatchlistPrices.shared.refreshIfStale(tokens) }
        if !tokens.isEmpty {
            walletCard(String(localized: "Tokens"), glyph: ScopeTileGlyph.watch) {
                ForEach(tokens) { token in
                    watchlistRow(token)
                }
            }
        }
    }

    // MARK: - One token

    @ViewBuilder
    var walletWatchedTokenPage: some View {
        if let token = Watchlist.shared.token(chrome.watchedTokenID) {
            let held = walletHeldSymbols[token.symbol.uppercased()]
            // In the page's own bubble (2026-12-24): the two facts stood
            // loose under the opening, the one Wallet page whose rows did.
            walletCard(chrome.walletSection?.label ?? "", glyph: ScopeTileGlyph.watch) {
                DSFeedRow(name: String(localized: "You hold"), trailingBesideLine: true) {
                    EmptyView()
                } trailing: {
                    walletRowFigure(held.map(WalletValue.payment) ?? String(localized: "None"),
                                    tone: held == nil ? DS.textSecondary : DS.textPrimary)
                }
                .walletListRow()
                DSFeedRow(name: WatchlistRules.network(of: token.id) == nil
                                ? String(localized: "Token") : String(localized: "Network"),
                          trailingBesideLine: true) {
                    EmptyView()
                } trailing: {
                    walletRowFigure(WatchlistRules.line(for: token), tone: DS.textSecondary)
                }
                .walletListRow()
            }
            Section {
                WatchedTokenVerbs(token: token) { stopWatching(token) }
                    .walletRepliesRow()
            }
        } else {
            walletSkeletonRowsSection
        }
    }

    // MARK: - The boxes

    @ViewBuilder
    func walletWatchlistFigure(_ section: WalletSection) -> some View {
        if section == .watchedToken, let token = Watchlist.shared.token(chrome.watchedTokenID) {
            TokenChartView(memoryKey: "watch.range.\(token.id)",
                           fetch: { (range: TokenRange) in
                               // The demo reaches nothing: its own invented curve.
                               if DemoMode.isActive { return await WatchlistPrices.demoChart(id: token.id, range: range) }
                               return await WatchlistPrices.chart(id: token.id, range: range)
                           },
                           hero: true,
                           object: (name: token.name, symbol: token.symbol)) {
                // No range answered: say so, never an empty box.
                WalletScopeEmptyFigure(section: .watchedToken)
            }
            .environment(\.priceBoxed, true)
            .environment(\.priceOpens, true)
            .id(token.id)
        } else {
            let tokens = Watchlist.shared.tokens
            if tokens.isEmpty {
                DSOpening { DSFigureReading(number: "0", caption: watchlistCaption(0)).fixedSize() }
                    .dsOpeningEdge()
            } else {
                // **THE HEAD IS TYPE, THE CHART UNDER IT (2026-12-07, the
                // canvas):** the token that moved most today and by how
                // much over the window picked (the day, Home's own figure, as it
                // opens), then every line. The
                // chart stood alone, its one fact a 12pt label at a line's end.
                walletWatchlistChart(tokens) { token in
                    chrome.watchedTokenID = token.id
                    chrome.walletSection = .watchedToken
                }
            }
        }
    }

    /// `said`: Home's chat has said today's mover over it, so the head speaks
    /// only for another window or an old price.
    func walletWatchlistChart(_ tokens: [WatchedToken], said: Bool = false,
                              open: @escaping (WatchedToken) -> Void) -> some View {
        let prices = WatchlistPrices.shared
        let headless = said && prices.window == .day
            && prices.readAt.map({ WatchlistRules.isStale(readAt: $0, now: .now) }) != true
        return WatchlistCompareChart(
            tokens: WatchlistRules.charted(tokens),
            lead: WatchlistRules.biggestMover(tokens, quotes: prices.windowQuotes)
                .flatMap { mover in tokens.first { $0.symbol == mover.symbol }?.id },
            onOpen: open, headless: headless) {
                if !headless { watchlistHead(tokens) }
            }
    }

    /// "ETH today", "ETH in the past hour": the window the whole page says.
    private func watchlistMover(_ symbol: String, _ window: TokenRange) -> String {
        switch window {
        case .hour:  String(localized: "\(symbol) in the past hour")
        case .day:   String(localized: "\(symbol) today")
        case .week:  String(localized: "\(symbol) in the past week")
        case .month: String(localized: "\(symbol) in the past month")
        }
    }

    /// The mover and its change, or the count until a price answers. One token
    /// says nothing under its figure: there is nothing to compare it with.
    @ViewBuilder
    private func watchlistHead(_ tokens: [WatchedToken]) -> some View {
        let prices = WatchlistPrices.shared
        let stale: String? = prices.readAt.flatMap { at in
            WatchlistRules.isStale(readAt: at, now: .now)
                ? String(localized: "prices from \(at.formatted(date: .omitted, time: .shortened))") : nil
        }
        if let mover = WatchlistRules.biggestMover(tokens, quotes: prices.windowQuotes) {
            let most = tokens.count > 1 ? String(localized: "Moved most of the \(tokens.count) tokens you watch") : nil
            DSTypedHead(caption: watchlistMover(mover.symbol, prices.window), figure: mover.change.words,
                        ink: mover.change.tone == .up ? DS.confirmInk : DS.destructiveInk,
                        line: [most, stale].compactMap { $0 }.joined(separator: " · ").nilIfEmpty)
        } else {
            DSTypedHead(figure: "\(tokens.count)", line: watchlistCaption(tokens.count))
        }
    }

    /// "tokens you watch", and when the prices are older than the window,
    /// when they were read.
    private func watchlistCaption(_ count: Int) -> String {
        let words = count == 1 ? String(localized: "token you watch") : String(localized: "tokens you watch")
        let prices = WatchlistPrices.shared
        guard count > 0, let at = prices.readAt,
              WatchlistRules.isStale(readAt: at, now: .now) else { return words }
        return words + " · " + String(localized: "prices from \(at.formatted(date: .omitted, time: .shortened))")
    }

    // MARK: - The row

    /// **THE TICKER, ITS CHANGE, ITS PRICE (owner, 2026-12-16: "there is too
    /// much going on").** What you hold stood beside the price's change and
    /// read as your balance falling; it is on the token's page and on Home.
    /// The small line went too: the box over the list draws it. A tap opens
    /// the token, the long press holds Move to top and Stop watching.
    func watchlistRow(_ token: WatchedToken, open: (() -> Void)? = nil) -> some View {
        let quote = WatchlistPrices.shared.windowQuotes[token.id]
        // A lone token's change is the box's figure already: the row says
        // it once there are others to tell apart (user, 2026-12-09).
        let change = Watchlist.shared.tokens.count > 1 ? quote?.change : nil
        return Button {
            DSHaptic.selection()
            if let open { open(); return }
            chrome.watchedTokenID = token.id
            chrome.walletSection = .watchedToken
        } label: {
            DSFeedRow(name: token.symbol,
                      line: change.map { Text(verbatim: WatchlistRules.change($0).words).foregroundStyle(watchlistInk($0)) }
                        ?? Text(verbatim: WatchlistRules.line(for: token))) {
                AssetMark(name: token.symbol, size: DS.Face.row)
            } trailing: {
                WatchlistPriceFigure(price: quote?.price)
                    .fixedSize()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .contextMenu {
            if Watchlist.shared.tokens.first?.id != token.id {
                Button { Watchlist.shared.moveToTop(token.id) } label: {
                    Label(String(localized: "Move to top"), systemImage: "arrow.up.to.line")
                }
            }
            Button(role: .destructive) { stopWatching(token) } label: {
                Label(String(localized: "Stop watching"), systemImage: "minus.circle")
            }
        }
        .walletListRow()
    }

    /// A change as an ink: green, red, or grey when it rounds to zero.
    private func watchlistInk(_ change: Double?) -> Color {
        guard let change else { return DS.textSecondary }
        let tone = WatchlistRules.change(change).tone
        return tone == .up ? DS.confirmInk : tone == .down ? DS.destructiveInk : DS.textSecondary
    }

    func stopWatching(_ token: WatchedToken) {
        Watchlist.shared.stopWatching(token.id)
        chrome.flash(String(localized: "Stopped watching \(token.symbol)"))
        if chrome.walletSection == .watchedToken, chrome.watchedTokenID == token.id {
            chrome.walletSection = .watchlist
            chrome.watchedTokenID = nil
        }
    }
}

extension FeedScreen {
    /// The watchlist's prices for Home's Watchlist card: the one
    /// read outside the watchlist's own page, on screen like the others, and
    /// kept in this file so every caller of the read stands in one place
    /// (`watchlist-selftest.sh`).
    func walletWatchlistRefresh(_ tokens: [WatchedToken]) async {
        await WatchlistPrices.shared.refreshIfStale(tokens)
    }
}

/// **SWAP FOR A WATCHED TOKEN.** The token's page buys it:
/// Swap opens with it as what you get, on its network, the token you pay
/// with open to pick. Drawn only once Move can name the token there and
/// you have an account (no dead control); a coin Move swaps nowhere,
/// or a contract on a network Move does not reach, has no row. The read
/// rides Stop watching, the row that is always drawn: a `.task` on an
/// empty view inside a `List` never runs.
private struct WatchedTokenVerbs: View {
    let token: WatchedToken
    let stop: () -> Void
    @Environment(ShellChrome.self) private var chrome
    @State private var draft: MoveSentence.Draft?

    var body: some View {
        DSReplyActs(acts: [.init(String(localized: "Stop watching"), quiet: true, act: stop)]
            + (draft.map { draft in
                [.init(String(localized: "Swap for \(token.symbol)")) {
                    chrome.moveDraft = MoveSentence.Draft(
                        verb: draft.verb, network: draft.network, networkPicked: true, amount: "", inDollars: true,
                        withID: nil, buy: draft.buy, buyOn: nil, to: "", at: Date(), opens: draft.opens)
                    chrome.moveTray = true
                }]
            } ?? []))
                .task(id: token.id) {
                    draft = await MoveSentence.watchedDraft(id: token.id, symbol: token.symbol)
                    #if DEBUG
                    NSLog("watchedSwap| %@ | %@", token.symbol,
                          draft.map { "\($0.buy?.token.symbol ?? "-") on \($0.network.name)" } ?? "none")
                    #endif
                }
    }
}

/// **A PRICE THAT MOVES WHILE YOU LOOK TURNS ONLY ITS CHANGED DIGITS (delight
/// pass, 2026-12-07):** up or down, in that direction's ink for a second,
/// then the row's own ink. A first read draws at rest.
private struct WatchlistPriceFigure: View {
    let price: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flash: Color?

    var body: some View {
        Text(verbatim: price.map { PriceCommentary.money($0) } ?? "—")
            .dsText(.price20)
            .monospacedDigit()
            .foregroundStyle(flash ?? (price == nil ? DS.textTertiary : DS.textPrimary))
            .lineLimit(1)
            .contentTransition(reduceMotion ? .identity : .numericText(value: price ?? 0))
            .animation(reduceMotion ? nil : ChartEntrance.roll, value: price)
            .onChange(of: price) { was, now in
                guard !reduceMotion, let was, let now, was != now,
                      PriceCommentary.money(was) != PriceCommentary.money(now) else { return }
                flash = now > was ? DS.confirmInk : DS.destructiveInk
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1))
                    withAnimation(DS.Motion.fade) { flash = nil }
                }
            }
    }
}
