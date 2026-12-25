import SwiftUI
import SwiftData

/// A tapped holdings cell (2026-07-14). Cells whose token is already on the
/// watchlist open their thing sheet — this route covers the rest: the same
/// native chart, its identity resolved live, and one real verb (Watch) so a
/// holding you keep tapping is one tap from joining the watchlist. Ink like
/// the thing sheet — it IS a token read, just for a token that isn't a
/// thing yet.
struct TokenQuickRoute: Identifiable, Equatable {
    let chain: String
    let address: String
    /// The ticker the holdings cell already knew, carried through so the
    /// sheet names the token before (and without) a live resolve. Never
    /// part of `id` — identity is chain+address alone.
    var symbol: String? = nil
    /// Which watched wallets hold this token, biggest stake first (2026-07-21,
    /// as ruled) — carried in from the COMBINED treemap, whose merged cells
    /// would otherwise lose the "whose is it" the per-wallet maps got for free.
    /// Empty everywhere else; never part of `id` — identity is chain+address.
    var holders: [WalletPortfolio.Holder] = []
    var id: String { "\(chain):\(address.lowercased())" }

    func withHolders(_ holders: [WalletPortfolio.Holder]) -> TokenQuickRoute {
        var copy = self
        copy.holders = holders
        return copy
    }

    /// Parses a GenTagMap cell's "@token:chain:address[:symbol]" sentinel, or nil.
    static func from(sentinel name: String) -> TokenQuickRoute? {
        guard name.hasPrefix("@token:") else { return nil }
        let parts = name.dropFirst("@token:".count)
            .split(separator: ":", maxSplits: 2).map(String.init)
        guard parts.count >= 2 else { return nil }
        let symbol = parts.count >= 3 && !parts[2].isEmpty ? parts[2] : nil
        return TokenQuickRoute(chain: parts[0], address: parts[1], symbol: symbol)
    }

    /// The watched thing this route points at, when the token is on the
    /// watchlist — the shared half of every holdings-cell tap handler
    /// (Home, Feed, Wallet), so the watched-vs-held decision and the
    /// "tokens:" ref format live in exactly one place.
    @MainActor
    func watchedThing(in context: ModelContext) -> Thing? {
        // A household coin's wrapped token is followed as the coin.
        let ref = CoinFollow.wrappedCoin(chain: chain, address: address).map(CoinFollow.ref) ?? "tokens:\(id)"
        var d = FetchDescriptor<Thing>(predicate: #Predicate { $0.sourceRef == ref })
        d.fetchLimit = 1
        return ((try? context.fetch(d)) ?? []).first
    }
}

/// A token you don't hold, on the held token's page: the same mark and name
/// from the left, the same chart, the wallets that hold it where a holding's
/// places stand. No figure and no verbs, because none of it is yours to move.
struct TokenQuickSheet: View {
    let route: TokenQuickRoute
    var open: (Thing) -> Void = { _ in }
    /// Resolved identity, live from the same search that powers watching.
    @State private var resolved: TokenWatch.Resolved?

    var body: some View {
        TokenPage(symbol: symbol ?? "",
                  title: symbol ?? AddressTail.short(route.address),
                  figure: "",
                  line: "",
                  route: "\(route.chain):\(route.address)",
                  accounts: Set(route.holders.map { $0.address.lowercased() }),
                  verbs: [],
                  unpriced: AnyView(unpricedDoor),
                  open: open) {
            heldInSection
        }
        .task {
            // The address IS the query — but the SAME address can be a
            // different token on another chain (the OP-stack WETH predeploy,
            // bridged deployments), so only the hit on this cell's own chain
            // counts. No chain match → no identity; the chart still draws
            // (honest: we know the route, not the name).
            resolved = await TokenWatch.search(route.address)
                .first { $0.id == route.id }
        }
    }

    /// The ticker the holding carried in, else the live resolve's. A native
    /// coin charts through its wrapped token, so the ETH you tapped keeps
    /// its name and never reads WETH.
    private var symbol: String? { route.symbol ?? resolved?.symbol }

    /// No pool anywhere (dead or illiquid): say so, with the one door out.
    @ViewBuilder private var unpricedDoor: some View {
        if let url = URL(string: "https://dexscreener.com/\(route.chain)/\(route.address)") {
            Link(destination: url) {
                DSDoorRowLabel(icon: "arrow.up.right",
                               title: Text("No live price for this token — view on Dexscreener"))
            }
            .buttonStyle(RowPress())
            .dsHover()
        }
    }

    /// "Held in": which watched wallets hold this token, in their own face
    /// colors. Only with more than one holder: naming the single wallet a
    /// position sits in says nothing the screen you tapped from didn't.
    @ViewBuilder private var heldInSection: some View {
        if route.holders.count > 1 {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                WalletSectionLabel(title: String(localized: "Held in"))
                ForEach(route.holders) { holder in
                    WalletRow(mark: .face(holder.address), title: holder.label) {
                        WalletRowValue(value: WalletValue.money(holder.usd))
                    }
                }
            }
            .padding(.top, DS.Space.s6)
        }
    }
}
