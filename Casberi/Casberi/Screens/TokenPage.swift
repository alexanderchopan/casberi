import SwiftData
import SwiftUI

/// **ONE TOKEN PAGE (user, 2026-12-04, of WETH's sheet: "the send
/// and swap buttons are so small and close to each other i feel like these
/// token pages could be improved"; of three mocked, "Verbs at the foot").**
/// What it is worth leads, then how much of it and where, its price, the
/// places it is in, what it last did; its verbs are your replies at the
/// foot, where the thumb is. A public token (`WalletTokenSheet`), every
/// other holding (`WalletHoldingSheet`) and a token you don't hold
/// (`TokenQuickSheet`) compose this one page.
struct TokenPage<Places: View>: View {
    struct Verb: Identifiable {
        let word: String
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
    /// The accounts whose moves are listed, lowercased.
    let accounts: Set<String>
    /// A holding in one place: only moves naming a place in these words
    /// ("Ethereum · Railgun") are its own. Nil for a public token.
    var within: String?
    let verbs: [Verb]
    /// What stands where the chart would when nothing prices this contract:
    /// a token you don't hold has no figure either, so a bare name would be
    /// a dead end. A held token draws nothing there.
    var unpriced: AnyView? = nil
    let open: (Thing) -> Void
    @ViewBuilder let places: () -> Places

    @Environment(\.modelContext) private var modelContext
    @State private var moves: [KeyedThing] = []

    var body: some View {
        ZStack(alignment: .bottom) {
            page
            if !verbs.isEmpty { foot }
        }
        .dsInk()
        .dsReadSheet()
        .task { readMoves() }
    }

    @ViewBuilder private var page: some View {
        if verbs.isEmpty {
            scroll
        } else {
            scroll
                .safeAreaPadding(.bottom, MoveDeck.footHeight + DS.Space.s2)
                .deckUnderFoot()
        }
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
                        Text(verbatim: figure)
                            .dsText(.price64)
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
                    // One plain line, as every Wallet page draws its chart
                    // (2026-12-15); the pill says which way (2026-12-22).
                    chart.padding(.top, DS.Space.s6)
                        .environment(\.priceOpens, true)
                    places()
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
        let coin = MainnetPrices.ids[symbol.lowercased()].map { "coingecko:\($0)" }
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

    /// **ITS VERBS ARE YOUR REPLIES (owner, 2026-12-22, "do all the things
    /// you suggest"; over the bare words of 2026-12-04).** Still at the
    /// foot, where the thumb is, but said as a transaction's Share and an
    /// account's Send are: grey bubbles on your side (`DSReplyActs`). Two
    /// large words on the bare page were the one sheet whose acts were not.
    private var foot: some View {
        DSReplyActs(acts: verbs.map { verb in .init(verb.word) { verb.act() } }, line: true)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.horizontal, DSRoomChassis.inset)
            .frame(minHeight: MoveDeck.footHeight, alignment: .bottom)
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
