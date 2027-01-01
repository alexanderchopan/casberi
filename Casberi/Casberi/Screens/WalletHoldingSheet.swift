import SwiftUI

/// **EVERY HOLDING OPENS ITS PAGE (user, 2026-11-21: "shouldn't the token
/// page open for all of them which itself has send and swap on it? … or do
/// we have rules? i don't understand").** Holdings had grown a rule per
/// kind: a public token opened its page, a lent or private row went straight
/// into Move, Round-ups and Aztec did nothing. One rule now: a tap on any
/// holding opens its page, which says what it is and where, and lists only
/// the verbs that work for that place; the long press offers the same verbs.
/// A public token keeps its own page (`WalletTokenSheet`), which
/// itemizes networks; this is every other holding's, one place each.
struct WalletHolding: Identifiable, Equatable {
    /// "lent:<aToken>", "private:<row>", "railgun:<id>", "aztec:<id>", "roundups".
    let id: String
    /// The mark's name and the page's title.
    let symbol: String
    var title: String? = nil
    /// The row's figure, drawn when there are no dollars to say exactly: a
    /// mask while balances are hidden, or an amount with no price.
    let figure: String
    /// Its dollars, nil while hidden or unpriced: the page says them whole,
    /// "$1,116", as the token page does, where the row said "$1K".
    var usd: Double? = nil
    /// How many, with its unit, beside the dollars.
    var amount: String? = nil
    /// The row's own line: network · fact · place.
    let line: String
    /// Aztec's own ink on its line.
    var aztec = false
    let verbs: [Verb]
    /// The places it is in and what is in each, when there is more than one:
    /// listed on its page as any token's places are.
    var places: [Place] = []
    /// The places whose moves are its own, when its line does not name them.
    var within: String? = nil
    /// One sentence under its figure: what happens to it next, and why it
    /// has not yet.
    var note: String? = nil

    struct Place: Equatable, Identifiable {
        let name: String
        let figure: String
        var id: String { name }
    }

    /// What a holding can do, by place. Values only, so the sheet's route
    /// holds no closure; the screen runs it once the page has gone.
    enum Verb: Equatable, Hashable, Identifiable {
        case lendWithdraw(chainId: Int, symbol: String)
        case lendDeposit(chainId: Int, symbol: String)
        case privateSend
        case railgunSend(contract: String?)
        case railgunSwap(contract: String?)
        /// One private balance for another, in Privacy Pools (2026-12-14).
        case poolsSwap(symbol: String)
        case aztecSend
        case tacitSend
        /// Withdraw from a Tacit farm, by its pool's LP-share id.
        case tacitFarmWithdraw(lpAsset: String)
        /// A Tide Pool share back as ETH, or more into its pair.
        case tideWithdraw(slot: Int)
        case tideDeposit(slot: Int)
        /// Add to Starfish from your account (2026-12-16): ETH, or a token
        /// bought with ETH (2026-12-17).
        case starfishAdd(symbol: String)
        /// Tacit's TAC into Starfish, Tacit's own move (2026-12-17).
        case starfishMove
        /// Take a Starfish token out to your account (2026-12-16).
        case starfishTakeOut(symbol: String)
        /// One Starfish token for another, both private.
        case starfishSwap(symbol: String)
        /// What Round-ups set aside, back to your public account.
        case roundUpsWithdraw
        /// Round-ups into Privacy Pools now, not with the next send on Base.
        case roundUpsPrivate

        var id: Self { self }

        /// The page's foot: the verb alone, under the token's own name.
        var word: String {
            switch self {
            case .lendWithdraw, .tacitFarmWithdraw, .tideWithdraw, .roundUpsWithdraw: String(localized: "Withdraw")
            case .roundUpsPrivate: String(localized: "Make private")
            case .lendDeposit, .tideDeposit: String(localized: "Deposit")
            case .starfishAdd: String(localized: "Deposit")
            case .starfishTakeOut: String(localized: "Withdraw")
            case .starfishMove: String(localized: "Move to Starfish")
            case .privateSend, .railgunSend, .aztecSend, .tacitSend: String(localized: "Send")
            case .railgunSwap, .poolsSwap, .starfishSwap: String(localized: "Swap")
            }
        }

        func title(_ symbol: String) -> String {
            switch self {
            case .lendWithdraw, .tacitFarmWithdraw, .tideWithdraw, .roundUpsWithdraw: String(localized: "Withdraw \(symbol)")
            case .roundUpsPrivate: String(localized: "Make \(symbol) private")
            case .lendDeposit, .tideDeposit: String(localized: "Deposit \(symbol)")
            case .starfishAdd: String(localized: "Deposit \(symbol)")
            case .starfishTakeOut: String(localized: "Withdraw \(symbol)")
            case .starfishMove: String(localized: "Move \(symbol) to Starfish")
            case .privateSend, .railgunSend, .aztecSend, .tacitSend: String(localized: "Send \(symbol)")
            case .railgunSwap, .poolsSwap, .starfishSwap: String(localized: "Swap \(symbol)")
            }
        }

        /// The glyphs the token page wears for the same verbs.
        var icon: String {
            switch self {
            case .lendWithdraw, .tacitFarmWithdraw, .tideWithdraw, .starfishTakeOut, .roundUpsWithdraw: "arrow.down"
            case .roundUpsPrivate: "lock.fill"
            case .lendDeposit, .tideDeposit, .starfishAdd: "plus"
            case .starfishMove: "arrow.right"
            case .privateSend, .railgunSend, .aztecSend, .tacitSend: "arrow.up.right"
            case .railgunSwap, .poolsSwap, .starfishSwap: "arrow.left.arrow.right"
            }
        }
    }
}

struct WalletHoldingSheet: View {
    let holding: WalletHolding
    /// One of its moves, opened as its own sheet.
    let open: (Thing) -> Void
    /// Runs the verb once this sheet has gone (one sheet at a time).
    let act: (WalletHolding.Verb) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var pending: WalletHolding.Verb?

    var body: some View {
        TokenPage(symbol: holding.symbol,
                  title: holding.title ?? holding.symbol,
                  figure: holding.usd.map(WalletValue.exactMoney) ?? holding.figure,
                  line: [holding.usd == nil ? nil : holding.amount, holding.line].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                  accounts: Set([YourAccountDemo.shownAddress?.lowercased()].compactMap { $0 }),
                  within: holding.within ?? holding.line,
                  verbs: holding.verbs.map { verb in
                      TokenPage.Verb(word: verb.word, glyph: verb.icon) {
                          pending = verb
                          dismiss()
                      }
                  },
                  open: open) {
            if let note = holding.note {
                DSFootnote(prose: note)
                    .padding(.top, DS.Space.s4)
            }
            if !holding.places.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(holding.places) { TokenPlaceRow(name: $0.name, figure: $0.figure) }
                }
                .padding(.top, DS.Space.s4)
            }
        }
            .onDisappear {
                guard let verb = pending else { return }
                pending = nil
                act(verb)
            }
    }
}

extension WalletHolding.Verb {
    /// Tells Move which page to rise on. Raising it is the caller's.
    @MainActor func name(_ chrome: ShellChrome) {
        switch self {
        case .lendWithdraw(let chainId, let symbol):
            LendMove.opening = (chainId, symbol)
            chrome.moveLend = .takeBack
        case .lendDeposit(let chainId, let symbol):
            LendMove.opening = (chainId, symbol)
            chrome.moveLend = .lend
        case .privateSend:
            chrome.movePrivately = .send
        case .railgunSend(let contract):
            chrome.moveRailgun = .init(contract: contract, takeBack: true)
        case .railgunSwap(let contract):
            chrome.moveRailgun = .init(contract: contract, takeBack: false, swap: true)
        case .starfishSwap(let symbol):
            chrome.moveStarfishSwap = symbol
        case .poolsSwap(let symbol):
            chrome.movePoolsSwap = symbol
        case .aztecSend:
            chrome.moveAztec = .send
        case .tacitSend:
            chrome.moveTacitOut = true
        case .tacitFarmWithdraw(let lpAsset):
            chrome.moveTacitFarm = lpAsset
        case .tideWithdraw(let slot):
            chrome.moveTideOut = slot
        case .tideDeposit(let slot):
            chrome.moveTideIn = slot
        case .starfishAdd(let symbol):
            chrome.moveStarfish = symbol
        case .starfishMove:
            chrome.moveStarfishMove = true
        case .starfishTakeOut(let symbol):
            chrome.moveStarfishOut = symbol
        case .roundUpsWithdraw:
            guard let market = RoundUpsPot.market else { return }
            LendMove.opening = (market.chainId, market.symbol)
            LendMove.openingPot = true
            chrome.moveLend = .takeBack
        case .roundUpsPrivate:
            // One Face ID and no page of Move's (`RoundUpsMoveNow`).
            break
        }
    }
}

extension FeedScreen {
    /// A holding's verb, run where Move is raised: after its page has gone,
    /// or straight from its long press.
    func walletDo(_ verb: WalletHolding.Verb) {
        DSHaptic.selection()
        if verb == .roundUpsPrivate { return RoundUpsMoveNow.run(chrome, context: modelContext) }
        verb.name(chrome)
        chrome.moveTray = true
    }

    /// A holding's long press: the same verbs its page lists.
    @ViewBuilder
    func walletHoldingMenu(_ holding: WalletHolding) -> some View {
        walletVerbMenu(holding.verbs, holding.symbol)
    }

    func walletVerbMenu(_ verbs: [WalletHolding.Verb], _ symbol: String) -> some View {
        ForEach(verbs) { verb in
            Button { walletDo(verb) } label: {
                Label(verb.title(symbol), systemImage: verb.icon)
            }
        }
    }

    /// Opens a holding's page.
    func walletOpenHolding(_ holding: WalletHolding) {
        DSHaptic.selection()
        feedSheet = .walletHolding(holding)
    }
}
