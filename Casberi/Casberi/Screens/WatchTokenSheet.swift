import SwiftUI

/// WATCH A TOKEN: the Wallet's Follow tray (`WalletFollowSheet`)
/// for tokens. Before you type, what your account holds and you don't watch
/// yet; as you type, a name or a ticker asks CoinGecko and a pasted contract
/// asks every chain, and only a priced token is offered. A tap watches it and
/// ticks the row; the tray stays open.
///
/// **A row says its own outcome (2026-11-01, user: "inactive plus signs").**
/// The tray opens with the keyboard up, and the toast stands 140pt above the
/// bottom edge, under the keyboard, so a flash from here is never seen. A
/// holding's plus turns to a spinner while it looks, to a tick when it lands,
/// and its line says "No price" when nothing prices it; a tap then tries again.
///
/// Optional environment only: on Mac Catalyst a sheet's content is evaluated
/// where the presenter's `.environment` has not reached.
struct WatchTokenSheet: View {
    /// One holding of your own account: its dollars, and the ids it can be
    /// watched under, best first (`WatchlistRules.holdingIDs`).
    struct Held: Equatable {
        /// In capitals, to match by.
        let symbol: String
        /// As the token writes itself: cbBTC, not CBBTC.
        var name: String? = nil
        let usd: Double
        let ids: [String]
    }

    /// What your account holds, largest first (`walletHeldTokens`).
    let held: [Held]

    @Environment(ShellChrome.self) private var chrome: ShellChrome?

    @State private var query = ""
    @State private var found: [(token: WatchedToken, quote: WatchlistRules.Quote)] = []
    @State private var foundFor = ""
    @State private var searching = false
    @State private var justWatched: String? = nil
    /// Holdings being looked up, and the ones nothing priced, by symbol.
    @State private var looking: Set<String> = []
    @State private var unpriced: Set<String> = []
    /// Holdings watched while the tray is open: they stay, ticked.
    @State private var watchedHere: Set<String> = []
    @FocusState private var fieldFocused: Bool

    private var list: Watchlist { Watchlist.shared }
    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Standing in the Add thread rather than a tray of its own (owner,
    /// 2026-12-20: "it could be in the page instead of leaving to a new page").
    var embedded = false
    /// What was said before it, scrolling with the list.
    private var head: AnyView?
    /// The token watched, with its price where one was read: the thread ends on it.
    private var added: ((String, String?) -> Void)?
    /// One you watch already, tapped in the thread: its page.
    private var opensWatched: ((String) -> Void)?
    func opening(_ act: @escaping (String) -> Void) -> Self {
        var copy = self
        copy.opensWatched = act
        return copy
    }
    init(held: [Held]) { self.held = held }
    func inThread(_ head: AnyView, added: @escaping (String, String?) -> Void) -> Self {
        var copy = self
        copy.embedded = true
        copy.head = head
        copy.added = added
        return copy
    }

    var body: some View {
        Group {
            if embedded { content } else {
                DSTray(title: String(localized: "Watch a token"), height: 640, detents: [.large], scrollsItself: true) {
                    // The rows and the field bring their own margin.
                    content.padding(.horizontal, -DS.Space.s4)
                }
            }
        }
        .task(id: trimmed) { await search() }
        .onAppear {
            #if DEBUG
            // The sim draws no keyboard: `-watchlistSearch` types for it.
            if let words = UserDefaults.standard.string(forKey: "watchlistSearch"), !words.isEmpty {
                query = words
                NSLog("watchlistSearch: %@", words)
            }
            #endif
            // In the thread the question is read first; the field waits for a tap.
            fieldFocused = !embedded
        }
    }

    private var content: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let head { head }
                if trimmed.isEmpty { before } else { typed.padding(.horizontal, DSTrayFew.inset) }
            }
            .trayFindColumn(!embedded)
            .padding(.bottom, DS.Space.trayFoot)
        }
        .scrollDismissesKeyboard(.interactively)
        .dsFindField { field }
    }

    private var field: some View {
        DSTraySearchField(placeholder: String(localized: "Name or address"),
                          text: $query, focus: $fieldFocused, searching: searching,
                          submitLabel: .done) {
            if UIPasteboard.general.hasStrings {
                PasteButton(payloadType: String.self) { strings in
                    if let s = strings.first { query = s }
                }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.circle)
                .tint(DS.pickInk)
                .frame(minWidth: 44, minHeight: 44)
            }
        }
    }

    // MARK: - Before you type

    /// What your account holds that you don't watch, largest first; one
    /// watched here stays, ticked.
    @ViewBuilder private var before: some View {
        let watchedSymbols = Set(list.tokens.map { $0.symbol.uppercased() })
        let offered = held.filter { !watchedSymbols.contains($0.symbol) || watchedHere.contains($0.symbol) }
            .prefix(WatchlistRules.searchCap)
        let known = Set(offered.map(\.symbol))
        let popular = Self.popular.filter { !known.contains($0.symbol) && (!list.contains($0.id) || watchedHere.contains($0.symbol)) }
        // **YOURS STAND UNDER THE QUESTION (owner, 2026-12-22),** as contacts
        // and linked accounts do: what you watch, ticked, a tap from its page.
        let watching = opensWatched == nil ? [] : list.tokens.filter { !watchedHere.contains($0.symbol) }.prefix(DSTrayFew.yours)
        // Under eight rows it is one list: each line says which it is.
        let few = watching.count + offered.count + popular.count < DSTrayFew.rows
        if !watching.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(watching)) { token in
                    row(symbol: token.symbol, line: token.name, on: true, key: token.id,
                        opens: { opensWatched?(token.id) }) {}
                }
            }
            .threadPlate()
            .padding(.horizontal, DSTrayFew.inset)
        }
        if !offered.isEmpty {
            // Under its own name, on one edge with Popular's.
            DSTrayGroup(String(localized: "Yours"), glyph: "wallet.bifold") {
                ForEach(Array(offered), id: \.symbol) { h in
                    row(symbol: h.name ?? h.symbol,
                        line: unpriced.contains(h.symbol) ? String(localized: "No price")
                                                          : String(localized: "You hold \(WalletValue.payment(h.usd))"),
                        on: watchedSymbols.contains(h.symbol), busy: looking.contains(h.symbol), key: h.symbol) { await watchHeld(h) }
                }
            }
            .bare(few)
        }
        // **NEVER AN EMPTY PAGE (owner, 2026-12-22).** Holding nothing you
        // don't already watch, the page was black over a search field. The
        // tokens most people follow stand under what you hold.
        if !popular.isEmpty {
            DSTrayGroup(String(localized: "Popular"), glyph: "star") {
                ForEach(popular) { token in
                    row(symbol: token.symbol,
                        line: unpriced.contains(token.symbol) ? String(localized: "No price") : token.name,
                        on: list.contains(token.id), busy: looking.contains(token.symbol)) {
                        await watchHeld(Held(symbol: token.symbol, usd: 0, ids: [token.id]))
                    }
                }
            }
            .bare(few)
        }
    }

    /// Offered before you type, under what you hold.
    static let popular = [
        WatchedToken(id: "coingecko:bitcoin", symbol: "BTC", name: "Bitcoin"),
        WatchedToken(id: "coingecko:ethereum", symbol: "ETH", name: "Ethereum"),
        WatchedToken(id: "coingecko:solana", symbol: "SOL", name: "Solana"),
        WatchedToken(id: "coingecko:aave", symbol: "AAVE", name: "Aave"),
        WatchedToken(id: "coingecko:uniswap", symbol: "UNI", name: "Uniswap"),
    ]

    // MARK: - As you type

    @ViewBuilder private var typed: some View {
        if foundFor == trimmed, !searching {
            if found.isEmpty {
                DSFootnote(Text(DemoMode.isActive
                                ? String(localized: "Searching works once you leave the demo.")
                                : String(localized: "No priced token by that name.")))
                    .padding(.horizontal, DS.Space.s4)
                    .padding(.top, DS.Space.s4)
            }
            if !found.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(found, id: \.token.id) { hit in
                        row(symbol: hit.token.symbol,
                            line: "\(WatchlistRules.line(for: hit.token)) · \(PriceCommentary.money(hit.quote.price))",
                            on: list.contains(hit.token.id), key: hit.token.id) { watch(hit.token, price: hit.quote.price) }
                    }
                }
                .threadPlate()
            }
        }
    }

    private func row(symbol: String, line: String, on: Bool, busy: Bool = false, key: String? = nil,
                     opens: (() -> Void)? = nil, act: @escaping () async -> Void) -> some View {
        // The whole row watches, as Follow's follows (owner, 2026-12-21).
        Button {
            if let opens { DSHaptic.selection(); opens() } else { Task { await act() } }
        } label: {
            HStack(spacing: DS.Space.s3) {
                AssetMark(name: symbol, size: DS.Face.list)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: symbol).dsText(.body20)
                        .foregroundStyle(DS.textPrimary).lineLimit(1)
                    // The tick says it is watched; the line stays a fact.
                    Text(verbatim: line)
                        .dsText(.subhead15).foregroundStyle(DS.textTertiary).lineLimit(1)
                }
                Spacer(minLength: DS.Space.s2)
                if busy {
                    DSSpinner()
                } else {
                    // The list's own + and tick, as Link's and Subscriptions'
                    // rows end (2026-12-22): one glyph, one right edge.
                    Image(systemName: on ? "checkmark" : "plus")
                        .dsGlyph(.body)
                        .foregroundStyle(on ? DS.textTertiary : DS.newInk)
                        .dsSymbolSwap(on)
                }
            }
            .frame(minHeight: DSFeed.headHeight)
            .padding(.vertical, FeedScreen.rowAir)
            .padding(.horizontal, DS.Space.s4)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .disabled((on && opens == nil) || busy)
        .accessibilityLabel(Text(on ? String(localized: "Watching \(symbol)")
                                    : String(localized: "Watch \(symbol)")))
    }

    // MARK: - Watching

    private func watch(_ token: WatchedToken, price: Double? = nil) {
        guard !list.contains(token.id) else { return }
        list.watch(token)
        justWatched = token.id
        if let added { added(token.symbol, price.map { PriceCommentary.money($0) }); return }
        chrome?.flash(String(localized: "Watching \(token.symbol)"), tone: .success)
    }

    /// A holding is watched as what you hold: its coin, else the contract
    /// your account holds it at, whichever DeFiLlama prices first; only a
    /// holding with neither asks the search for the coin wearing its ticker.
    private func watchHeld(_ h: Held) async {
        guard !looking.contains(h.symbol) else { return }
        guard !DemoMode.isActive else {
            chrome?.flash(String(localized: "Watching works once you leave the demo."))
            return
        }
        looking.insert(h.symbol)
        unpriced.remove(h.symbol)
        defer { looking.remove(h.symbol) }
        var picked: WatchedToken?
        var price: Double?
        var via = "contract"
        if !h.ids.isEmpty {
            let quotes = await WatchlistPrices.read(h.ids)
            if let id = h.ids.first(where: { quotes[$0] != nil }) {
                picked = WatchedToken(id: id, symbol: h.symbol, name: h.symbol)
                price = quotes[id]?.price
            }
        }
        // A contract DeFiLlama cannot price (all of Robinhood's) is asked
        // which coin it is, and that coin is watched if it is priced.
        if picked == nil {
            for id in h.ids where !id.hasPrefix("coingecko:") {
                guard let coin = await WatchlistPrices.coin(forContract: id),
                      await WatchlistPrices.read([coin])[coin] != nil else { continue }
                picked = WatchedToken(id: coin, symbol: h.symbol, name: h.symbol)
                via = "coin by contract"
                break
            }
        }
        if picked == nil {
            via = "ticker"
            let hits = await WatchlistPrices.search(h.symbol)
            let key = WatchlistRules.tickerKey(h.symbol)
            let hit = hits.first(where: { WatchlistRules.tickerKey($0.token.symbol) == key })
            picked = hit?.token
            price = hit?.quote.price
        }
        guard let token = picked else {
            withAnimation(DS.Motion.standard) { _ = unpriced.insert(h.symbol) }
            chrome?.flash(String(localized: "No priced token named \(h.symbol)."))
            #if DEBUG
            NSLog("watchHeld| %@ | none | %@", h.symbol, h.ids.joined(separator: ","))
            #endif
            return
        }
        watchedHere.insert(h.symbol)
        watch(token, price: price)
        // The row's bounce is keyed by symbol; `watch` keys it by id.
        justWatched = h.symbol
        #if DEBUG
        NSLog("watchHeld| %@ | %@ | %@", h.symbol, token.id, via)
        #endif
    }

    // MARK: - Reading

    private func search() async {
        let q = trimmed
        guard !q.isEmpty else { found = []; foundFor = ""; searching = false; return }
        // The demo reaches nothing.
        guard !DemoMode.isActive else { found = []; foundFor = q; searching = false; return }
        // After a pause: never a request per keystroke.
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        searching = true
        let hits = await WatchlistPrices.search(q)
        guard !Task.isCancelled else { return }
        withAnimation(DS.Motion.standard) {
            found = hits
            foundFor = q
        }
        searching = false
        #if DEBUG
        NSLog("watchlistSearch| %@ | %@", q, hits.map { "\($0.token.symbol)=\($0.token.id)" }.joined(separator: ","))
        #endif
    }
}
