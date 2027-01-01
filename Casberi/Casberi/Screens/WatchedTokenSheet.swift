import SwiftUI

/// A token you watch and don't hold, on the held token's page: the same mark
/// and name, the same chart, the swap that would get you some as its key,
/// and Stop watching at its foot. No figure, because none of it is yours
/// yet. One you hold opens its own sheet, which says the same and what you
/// have.
struct WatchedTokenSheet: View {
    let token: WatchedToken
    /// Runs once this sheet has gone: one sheet at a time.
    let move: (MoveSentence.Draft) -> Void
    let stop: () -> Void
    let open: (Thing) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: MoveSentence.Draft?
    @State private var pending: MoveSentence.Draft?

    /// A contract is charted by its own address, a coin by its name.
    private var contract: Bool { WatchlistRules.network(of: token.id) != nil }

    private var verbs: [TokenPage<EmptyView>.Verb] {
        let swap = draft.map { draft in
            TokenPage<EmptyView>.Verb(word: String(localized: "Swap for \(token.symbol)"), glyph: MoveMenu.Verb.swap.glyph) {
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
                  figure: "",
                  line: WatchlistRules.line(for: token),
                  route: contract ? token.id : nil,
                  coin: contract ? nil : token.id,
                  accounts: [],
                  verbs: verbs,
                  stopWatching: { stop(); dismiss() },
                  open: open) { EmptyView() }
            .task(id: token.id) {
                draft = await MoveSentence.watchedDraft(id: token.id, symbol: token.symbol)
                #if DEBUG
                NSLog("watchedSwap| %@ | %@", token.symbol,
                      draft.map { "\($0.buy?.token.symbol ?? "-") on \($0.network.name)" } ?? "none")
                #endif
            }
            .onDisappear {
                guard let draft = pending else { return }
                pending = nil
                move(draft)
            }
    }
}
