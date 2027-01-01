import SwiftUI

/// A token you watch and don't hold, on the held token's page: the same mark
/// and name, the same chart, the swap that would get you some as its key,
/// and Stop watching at its foot. No figure, because none of it is yours
/// yet. One you hold opens its own sheet, which says the same and what you
/// have. One held only in private places shows what is there, and its keys
/// are those places' own pages.
struct WatchedTokenSheet: View {
    let token: WatchedToken
    /// Runs once this sheet has gone: one sheet at a time.
    let move: (MoveSentence.Draft) -> Void
    let stop: () -> Void
    let open: (Thing) -> Void
    /// What you hold of it in private places, where that is all you hold:
    /// the public read lists none of it, and a sheet with no figure said
    /// you held none.
    var held: [HoldingsAssets.Entry] = []
    /// A private place's own page, run once this sheet has gone.
    var act: (WalletHolding.Verb) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @State private var draft: MoveSentence.Draft?
    @State private var pending: MoveSentence.Draft?
    @State private var pendingPage: WalletHolding.Verb?

    /// A contract is charted by its own address, a coin by its name.
    private var contract: Bool { WatchlistRules.network(of: token.id) != nil }

    /// What counts of it, in dollars.
    private var heldUSD: Double { held.filter(\.counted).reduce(0) { $0 + $1.usd } }

    private var figure: String {
        guard !held.isEmpty else { return "" }
        return BalancePrivacy.shared.withheld ? BalancePrivacy.mask : WalletValue.exactMoney(heldUSD)
    }

    /// How much, then the place where there is one, as a held token's page says it.
    private var heldLine: String {
        let amount = held.compactMap(\.amount).reduce(0, +)
        return [BalancePrivacy.shared.withheld || amount <= 0 ? nil : WalletValue.token(amount, token.symbol),
                held.count == 1 ? held[0].place : nil].compactMap { $0 }.joined(separator: " · ")
    }

    private var verbs: [TokenPage<WatchedHeldPlaces>.Verb] {
        // Held privately: what its places' own pages do, one key a word.
        if !held.isEmpty {
            var seen = Set<String>()
            return HomePick.pages(held).filter { seen.insert($0.word).inserted }.map { page in
                .init(word: page.word, glyph: page.icon) { pendingPage = page; dismiss() }
            }
        }
        let swap = draft.map { draft in
            TokenPage<WatchedHeldPlaces>.Verb(word: String(localized: "Swap for \(token.symbol)"), glyph: MoveMenu.Verb.swap.glyph) {
                pending = MoveSentence.Draft(
                    verb: draft.verb, network: draft.network, networkPicked: true, amount: "", inDollars: true,
                    withID: nil, buy: draft.buy, buyOn: nil, to: "", at: Date(), opens: draft.opens)
                dismiss()
            }
        }
        return [swap].compactMap { $0 }
    }

    var body: some View {
        TokenPage(symbol: token.symbol,
                  title: token.symbol,
                  figure: figure,
                  line: held.isEmpty ? WatchlistRules.line(for: token) : heldLine,
                  route: contract ? token.id : nil,
                  coin: contract ? nil : token.id,
                  accounts: [],
                  verbs: verbs,
                  stopWatching: { stop(); dismiss() },
                  open: open) { WatchedHeldPlaces(held: held) }
            .task(id: token.id) {
                guard held.isEmpty else { return }
                draft = await MoveSentence.watchedDraft(id: token.id, symbol: token.symbol)
                #if DEBUG
                NSLog("watchedSwap| %@ | %@", token.symbol,
                      draft.map { "\($0.buy?.token.symbol ?? "-") on \($0.network.name)" } ?? "none")
                #endif
            }
            .onDisappear {
                if let page = pendingPage { pendingPage = nil; act(page) }
                guard let draft = pending else { return }
                pending = nil
                move(draft)
            }
    }
}

/// Where a watched token is held, when it is in more than one private
/// place: in one, the line under its figure says it.
struct WatchedHeldPlaces: View {
    let held: [HoldingsAssets.Entry]

    var body: some View {
        if held.count > 1 {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(held) { place in
                    TokenPlaceRow(name: place.place,
                                  figure: BalancePrivacy.shared.withheld ? BalancePrivacy.mask : WalletValue.exactMoney(place.usd))
                }
            }
            .padding(.top, DS.Space.s4)
        }
    }
}
