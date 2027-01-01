import SwiftUI

/// **ONE TOKEN, WHERE IT IS.** Holdings sums a symbol across every
/// network and place; a tap on its row opens this sheet, which takes the sum
/// apart under one heading per kind of place, never mixed (user, 2026-11-02:
/// "you are mixing chains and places"): Networks (its contracts summed across
/// your wallets), then Accounts, each biggest first. Every token
/// opens here, so a tap never lands on the whole list ("a user may want to see
/// just that token"); the Tokens door and See all open the list. Its price
/// chart stands under the total.
struct WalletTokenSheet: View {
    let position: WalletPortfolio.Position
    /// Opens Move with this token picked: the sheet closes first,
    /// one sheet at a time.
    let move: (MoveSentence.Draft) -> Void
    /// One of its moves, opened as its own sheet.
    let open: (Thing) -> Void
    /// **WHAT HOLDINGS COUNTS OF IT (walk 2026-12-05).** Opened from your
    /// own money on All, the page sums what Holdings' row for the token
    /// sums: each network and each private place, never an exchange's
    /// (those are Holdings' Accounts line). ETH's page said $7,417, its row
    /// $3,266. Nil elsewhere: the position as read.
    var holdings: [HoldingsAssets.Entry]? = nil
    /// Stops watching it, where it is on your watchlist too.
    var stopWatching: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    /// Send or Swap was tapped: Move rises as this sheet leaves, never on a
    /// timer. Raised while the sheet was still closing, Move mounted twice,
    /// its second mount found the draft already taken and showed the menu
    /// (user, 2026-11-21: "it starts to go to the page but then brings up
    /// the move menu").
    @State private var pending: MoveSentence.Draft?

    private func ask(_ draft: MoveSentence.Draft) {
        pending = draft
        dismiss()
    }

    /// The read's route, else one off its biggest contract.
    private var chartRoute: String? {
        position.route ?? position.contracts.lazy.compactMap { WalletIngest.route(forPartKey: $0.key) }.first
    }

    /// What kind of place holds it, in the order the sheet lists them: on a
    /// network, or in an ACCOUNT someone else holds for you — a bank, an
    /// exchange, Wise, an app — one word for all (user: "is Wise a
    /// bank? Maybe we just create one generic word for all").
    enum Kind: Int, CaseIterable {
        case network, privately, wallet, account

        var title: String {
            switch self {
            case .network: String(localized: "Networks")
            case .privately: String(localized: "Private")
            case .wallet:  String(localized: "Wallets")
            case .account: WalletSection.apps.label
            }
        }

        /// A holder that is not a watched wallet, by its id: an account
        /// someone else holds for you.
        static func of(holder id: String) -> Kind { .account }
    }

    struct Place: Identifiable, Equatable {
        let id: String
        let name: String
        /// The network's or the place's mark, by name.
        let mark: String
        let usd: Double
        let kind: Kind
        /// A wallet's address, for its face instead of a mark.
        var face: String? = nil
        /// The place's bundled mark, the one its row on Home wears.
        var image: String? = nil
    }

    /// A network's bundled mark (`BrandMark` names): its own coin's, or
    /// L2BEAT's for a rollup whose coin is ETH; the rest take a monogram.
    static let networkMarks: [String: String] = [
        "eth-mainnet": "eth", "base-mainnet": "l2b-base", "arb-mainnet": "arb", "opt-mainnet": "op",
        "matic-mainnet": "matic", "solana-mainnet": "sol", "hyperliquid-mainnet": "hyperliquid",
        "robinhood-mainnet": "l2b-robinhood", "worldchain-mainnet": "l2b-worldchain",
    ]

    /// Networks from the contract parts, summed across wallets; each place
    /// that is not a wallet under its kind; a wallet whose stake was read
    /// with no contracts by its own name. Grouped by kind, biggest first.
    static func places(_ position: WalletPortfolio.Position,
                       networkName: (String) -> String) -> [(Kind, [Place])] {
        var byNetwork: [String: Double] = [:]
        for part in position.parts {
            let network = String(part.key.split(separator: ":", maxSplits: 1).first ?? Substring(part.key))
            byNetwork[network, default: 0] += part.usd
        }
        var places = byNetwork.map { network, usd in
            let name = networkName(network)
            return Place(id: "network:\(network)", name: name, mark: networkMarks[network] ?? name,
                         usd: usd, kind: .network, image: networkMarks[network].map { "brand-" + $0 })
        }
        let walletsWithParts = Set(position.parts.map { $0.holder.lowercased() })
        for holder in position.holders where holder.usd > 0 {
            if WalletPortfolio.isVenue(holder.address) {
                places.append(Place(id: "place:\(holder.address)", name: holder.label, mark: holder.label,
                                    usd: holder.usd, kind: Kind.of(holder: holder.address)))
            } else if !walletsWithParts.contains(holder.address.lowercased()) {
                places.append(Place(id: "wallet:\(holder.address)", name: holder.label, mark: position.symbol,
                                    usd: holder.usd, kind: .wallet, face: holder.address))
            }
        }
        return Kind.allCases.compactMap { kind in
            let rows = places.filter { $0.kind == kind }
                .sorted { $0.usd == $1.usd ? $0.name < $1.name : $0.usd > $1.usd }
            return rows.isEmpty ? nil : (kind, rows)
        }
    }

    /// Holdings' entries for the token, by place under Networks or Private,
    /// each biggest first; what the total does not count is left out, as
    /// the row leaves it out.
    static func places(_ entries: [HoldingsAssets.Entry]) -> [(Kind, [Place])] {
        var sums: [String: (kind: Kind, usd: Double, placeID: String)] = [:]
        for e in entries where e.counted && e.usd > 0 {
            let kind: Kind = e.privately ? .privately : .network
            let key = "\(kind.rawValue):\(e.place)"
            sums[key] = (kind, (sums[key]?.usd ?? 0) + e.usd, e.placeID)
        }
        let places = sums.map { key, v in
            Place(id: key, name: String(key.split(separator: ":", maxSplits: 1).last ?? ""),
                  mark: "", usd: v.usd, kind: v.kind, image: FeedScreen.placeMark(v.placeID))
        }
        return Kind.allCases.compactMap { kind in
            let rows = places.filter { $0.kind == kind }
                .sorted { $0.usd == $1.usd ? $0.name < $1.name : $0.usd > $1.usd }
            return rows.isEmpty ? nil : (kind, rows)
        }
    }

    var body: some View {
        let mine = holdings.flatMap { $0.isEmpty ? nil : $0 }
        let groups = mine.map(Self.places) ?? Self.places(position) { HiddenTokens.place("\($0):native") }
        let usd = mine.map { $0.filter(\.counted).reduce(0) { $0 + $1.usd } } ?? position.usd
        // A count only when every place has one, never a short one.
        let amount = mine.map { m in m.contains { $0.counted && $0.amount == nil } ? nil
            : m.filter(\.counted).reduce(0) { $0 + ($1.amount ?? 0) } } ?? position.amount
        let lone = groups.count == 1 && groups[0].1.count == 1 ? groups[0].1[0].name : nil
        // **ACT WHERE YOU LOOK:** what your account holds of it
        // sends or swaps from here, Move's sentence filled in on the network
        // you hold most of it on; nothing for a token only a followed wallet,
        // an exchange or an app holds.
        let account = YourAccountDemo.shownAddress
        let send = MoveSentence.holdingDraft(.send, symbol: position.symbol, parts: position.parts, account: account)
        let swap = MoveSentence.holdingDraft(.swap, symbol: position.symbol, parts: position.parts, account: account)
        // Make private: Send's own page, To on the private places (2026-12-17).
        let hide = MoveSentence.privateDraft(symbol: position.symbol, parts: position.parts, account: account)
        // Earn, opened with this token picked, where a place pays on it.
        let earn = send.flatMap { MoveSentence.earnDraft(position.symbol, near: $0.network) }
        TokenPage(symbol: position.symbol,
                  title: position.symbol,
                  figure: WalletValue.exactMoney(usd),
                  line: [amount.map { WalletValue.token($0, position.symbol) }, lone]
                      .compactMap { $0 }.joined(separator: " · "),
                  route: chartRoute,
                  accounts: Set(position.holders.map { $0.address.lowercased() }),
                  verbs: [send.map { d in .init(word: String(localized: "Send"), glyph: MoveMenu.Verb.send.glyph) { ask(d) } },
                          swap.map { d in .init(word: String(localized: "Swap"), glyph: MoveMenu.Verb.swap.glyph) { ask(d) } },
                          earn.map { d in .init(word: MoveMenu.Verb.earn.label, glyph: MoveMenu.Verb.earn.glyph) { ask(d) } }]
                      .compactMap { $0 },
                  asks: [hide.map { d in .init(word: MakePrivateChat.title) { ask(d) } }].compactMap { $0 },
                  stopWatching: stopWatching.map { stop in { stop(); dismiss() } },
                  open: open) {
            // In one place, the line above says it.
            if lone == nil {
                ForEach(groups, id: \.0) { kind, rows in
                    VStack(alignment: .leading, spacing: 0) {
                        // Named only where two kinds would mix.
                        if groups.count > 1 {
                            Text(verbatim: kind.title).dsText(.heading20).foregroundStyle(DS.textPrimary)
                                .frame(minHeight: MoveReceipt.factHeight)
                                .accessibilityAddTraits(.isHeader)
                        }
                        ForEach(rows) { place in
                            TokenPlaceRow(name: place.name, figure: WalletValue.exactMoney(place.usd), mark: place.image)
                        }
                    }
                    .padding(.top, DS.Space.s4)
                }
            }
        }
        .onDisappear {
            guard let draft = pending else { return }
            pending = nil
            move(draft)
        }
    }
}
