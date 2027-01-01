import SwiftData
import SwiftUI

/// **ONE TOKEN PAGE.** What it is worth leads, then how much of it and
/// where, its price, the places it is in, what it last did. Its verbs are
/// keys under what it is worth, as Home's stand under the balance: at the
/// foot they hugged their words and wrapped into two ragged lines over the
/// places. A public token (`WalletTokenSheet`), every
/// other holding (`WalletHoldingSheet`) and a token you don't hold
/// (`TokenQuickSheet`) compose this one page.
struct TokenPage<Places: View>: View {
    struct Verb: Identifiable {
        let word: String
        /// Home's glyph for the same verb; nil for a key that is words alone.
        var glyph: String? = nil
        let act: () -> Void
        var id: String { word }
    }

    let symbol: String
    let title: String
    let figure: String
    /// How much and where: "0.0022 WETH · Ethereum · Railgun".
    let line: String
    /// Its contract's chart ("chain:address"); nil asks by the coin's name.
    var route: String?
    /// The coin to chart where there is no contract (`coingecko:<id>`): a
    /// watched coin's own id. Nil finds it by the symbol.
    var coin: String? = nil
    /// The accounts whose moves are listed, lowercased.
    let accounts: Set<String>
    /// A holding in one place: only moves naming a place in these words
    /// ("Ethereum · Railgun") are its own. Nil for a public token.
    var within: String?
    let verbs: [Verb]
    /// What the page offers under its keys, as Home does under its own:
    /// Make private.
    var asks: [Verb] = []
    /// What stands where the chart would when nothing prices this contract:
    /// a token you don't hold has no figure either, so a bare name would be
    /// a dead end. A held token draws nothing there.
    var unpriced: AnyView? = nil
    /// A token you watch: the way to stop, at the page's foot. It is no
    /// key, since the keys are what you can do with the money, and a key
    /// for it stood on one token's sheet and was missing from the next.
    var stopWatching: (() -> Void)? = nil
    let open: (Thing) -> Void
    @ViewBuilder let places: () -> Places

    @Environment(\.modelContext) private var modelContext
    @State private var moves: [KeyedThing] = []

    var body: some View {
        scroll
            .dsInk()
            .dsReadSheet()
            .task { readMoves() }
    }

    private var scroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: DS.Space.s3) {
                        AssetMark(name: symbol, size: DS.Face.shelf)
                            .accessibilityHidden(true)
                        Text(verbatim: title)
                            .dsText(.heading24)
                            .foregroundStyle(DS.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .accessibilityAddTraits(.isHeader)
                    }
                    // A token you don't hold has no worth to lead with.
                    if !figure.isEmpty {
                        // The sign small and raised, as it stands beside
                        // Home's balance.
                        DSMoneyText(words: figure, style: .price64)
                            .foregroundStyle(DS.textPrimary)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .padding(.top, DS.Space.s3)
                    }
                    if !line.isEmpty {
                        // Whole facts to a line, no loose dot (`DSFactLines`).
                        DSFactLines(line)
                            .foregroundStyle(DS.textSecondary) // never a place's colour
                    }
                    if !verbs.isEmpty { keys.padding(.top, DS.Space.s4) }
                    if !asks.isEmpty {
                        // Home's own words under its keys, in the same ink:
                        // in keys beside Send and Swap they read as two more
                        // verbs, and the same offer looked different a tap
                        // away from where it was first seen.
                        HStack(spacing: DS.Space.s6) {
                            ForEach(asks) { ask in
                                HomePrivateVerb(word: ask.word, act: ask.act)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.top, DS.Space.s2)
                    }
                    // One plain line, as every Wallet page draws its chart
                    // (2026-12-15); the pill says which way (2026-12-22).
                    chart.padding(.top, DS.Space.s6)
                        .environment(\.priceOpens, true)
                    places()
                    if let stopWatching {
                        Button(action: stopWatching) {
                            Text("Stop watching")
                                .dsText(.body20).fontWeight(.semibold)
                                .foregroundStyle(DS.textPrimary)
                                .frame(maxWidth: .infinity, minHeight: DS.Hit.min, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(RowPress())
                        .padding(.top, DS.Space.s4)
                    }
                }
                .padding(.horizontal, DSRoomChassis.leadInset)
                MoneyHistoryRows(title: String(localized: "Activity"), rows: moves, onOpen: open)
                    .padding(.top, DS.Space.s4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, DS.Space.s8)
            .padding(.bottom, DS.Space.s6)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
    }

    // MARK: - Its price

    /// A contract's own chart, else the coin's by name; a token nothing
    /// prices draws none, nor a dollar, whose line is noise. The demo reaches nothing: its own curve.
    @ViewBuilder private var chart: some View {
        let coin = self.coin ?? MainnetPrices.ids[symbol.lowercased()].map { "coingecko:\($0)" }
        if YourAccountOrder.isDollarSymbol(symbol) {
            EmptyView()
        } else if !DemoMode.isActive, let route, let r = TokenQuickRoute.from(sentinel: "@token:\(route)") {
            TokenChartView(chain: r.chain, address: r.address) { unpriced ?? AnyView(EmptyView()) }.withRangesBelow()
        } else if let coin {
            TokenChartView(memoryKey: "watch.range.\(coin)",
                           fetch: { (range: TokenRange) in
                               if DemoMode.isActive { return await WatchlistPrices.demoChart(id: coin, range: range) }
                               return await WatchlistPrices.chart(id: coin, range: range)
                           }) { EmptyView() }.withRangesBelow()
        }
    }

    // MARK: - The verbs

    /// Under what the token is worth (`DSVerbKeys`), in the order of their
    /// words, as Home's keys stand: Earn, Send, Swap. In the order each
    /// sheet happened to list them, the same three read differently a tap
    /// from Home.
    private var keys: some View {
        let verbs = verbs.sorted { $0.word.localizedStandardCompare($1.word) == .orderedAscending }
        return DSVerbKeys(keys: verbs.map { verb in .init(id: verb.id, word: verb.word, glyph: verb.glyph, act: verb.act) })
    }

    // MARK: - What it last did

    /// The last three moves of this token in these accounts, trades included.
    private func readMoves() {
        guard !accounts.isEmpty else { return }
        let sources = within == nil ? ["Wallet"] : ["Wallet", "Railgun", "Privacy Pools"]
        var d = FetchDescriptor<Thing>(predicate: #Predicate { sources.contains($0.source) },
                                       sortBy: [SortDescriptor(\Thing.capturedAt, order: .reverse)])
        d.fetchLimit = 400
        let mine = ((try? modelContext.fetch(d)) ?? []).lazy.filter { thing in
            guard thing.isLive, !thing.isFlagged, thing.kind == .transaction,
                  let wallet = thing.walletAddress?.lowercased(), accounts.contains(wallet) else { return false }
            if let within {
                let place = thing.source == "Wallet" ? thing.transferCounterparty ?? "" : thing.source
                guard !place.isEmpty, within.contains(place) else { return false }
            }
            if let trade = SwapStage(thing) {
                return [trade.outAmount, trade.inAmount].contains { MoneyReceipt.split($0).unit == symbol }
            }
            return thing.transferAmount.map { MoneyReceipt.split($0).unit == symbol } ?? false
        }
        moves = Array(mine.prefix(3)).keyed
    }
}
