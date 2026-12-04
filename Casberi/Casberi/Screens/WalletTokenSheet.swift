import SwiftUI

/// **ONE TOKEN, WHERE IT IS (prd §1670).** Holdings sums a symbol across every
/// network and place; a tap on its row opens this sheet, which takes the sum
/// apart under one heading per kind of place, never mixed (user, 2026-11-02:
/// "you are mixing chains and places"): Networks (its contracts summed across
/// your wallets), then Accounts, each biggest first. Every token
/// opens here, so a tap never lands on the whole list ("a user may want to see
/// just that token"); the Tokens door and See all open the list. Its price
/// chart stands under the total (prd §1672).
struct WalletTokenSheet: View {
    let position: WalletPortfolio.Position
    /// Opens Move with this token picked (prd §1684): the sheet closes first,
    /// one sheet at a time (§872).
    let move: (MoveSentence.Draft) -> Void
    /// One of its moves, opened as its own sheet.
    let open: (Thing) -> Void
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
    /// exchange, Wise, an app — one word for all (prd §1670, user: "is Wise a
    /// bank? Maybe we just create one generic word for all").
    enum Kind: Int, CaseIterable {
        case network, wallet, account

        var title: String {
            switch self {
            case .network: String(localized: "Networks")
            case .wallet:  String(localized: "Wallets")
            case .account: String(localized: "Accounts")
            }
        }

        /// A holder that is not a watched wallet, by its id. Validators are
        /// ETH staked on Ethereum itself.
        static func of(holder id: String) -> Kind {
            id == WalletPortfolio.validatorHolderID ? .network : .account
        }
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
                         usd: usd, kind: .network)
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

    var body: some View {
        let groups = Self.places(position) { HiddenTokens.place("\($0):native") }
        let lone = groups.count == 1 && groups[0].1.count == 1 ? groups[0].1[0].name : nil
        // **ACT WHERE YOU LOOK (prd §1684):** what your account holds of it
        // sends or swaps from here, Move's sentence filled in on the network
        // you hold most of it on; nothing for a token only a followed wallet,
        // an exchange or an app holds.
        let account = YourAccountDemo.shownAddress
        let send = MoveSentence.holdingDraft(.send, symbol: position.symbol, parts: position.parts, account: account)
        let swap = MoveSentence.holdingDraft(.swap, symbol: position.symbol, parts: position.parts, account: account)
        TokenPage(symbol: position.symbol,
                  title: position.symbol,
                  figure: WalletValue.exactMoney(position.usd),
                  line: [position.amount.map { WalletValue.token($0, position.symbol) }, lone]
                      .compactMap { $0 }.joined(separator: " · "),
                  route: chartRoute,
                  accounts: Set(position.holders.map { $0.address.lowercased() }),
                  verbs: [send.map { d in .init(word: String(localized: "Send")) { ask(d) } },
                          swap.map { d in .init(word: String(localized: "Swap")) { ask(d) } }].compactMap { $0 },
                  open: open) {
            // In one place, the line above says it.
            if lone == nil {
                ForEach(groups, id: \.0) { kind, rows in
                    VStack(alignment: .leading, spacing: 0) {
                        // Named only where two kinds would mix (prd §1670).
                        if groups.count > 1 {
                            Text(verbatim: kind.title).dsText(.heading17).foregroundStyle(DS.textPrimary)
                                .frame(minHeight: MoveReceipt.factHeight)
                                .accessibilityAddTraits(.isHeader)
                        }
                        ForEach(rows) { place in
                            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                                Text(verbatim: place.name).dsText(.body17).foregroundStyle(DS.textPrimary).lineLimit(1)
                                Spacer(minLength: DS.Space.s2)
                                Text(verbatim: WalletValue.exactMoney(place.usd)).dsText(.price17)
                                    .foregroundStyle(DS.textPrimary).monospacedDigit()
                            }
                            .frame(minHeight: MoveReceipt.factHeight)
                            .accessibilityElement(children: .combine)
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
