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

        var id: Self { self }

        /// The page's foot: the verb alone, under the token's own name.
        var word: String {
            switch self {
            case .lendWithdraw, .tacitFarmWithdraw, .tideWithdraw: String(localized: "Withdraw")
            case .lendDeposit, .tideDeposit: String(localized: "Deposit")
            case .starfishAdd: String(localized: "Add")
            case .starfishTakeOut: String(localized: "Take out")
            case .starfishMove: String(localized: "Move to Starfish")
            case .privateSend, .railgunSend, .aztecSend, .tacitSend: String(localized: "Send")
            case .railgunSwap, .poolsSwap, .starfishSwap: String(localized: "Swap")
            }
        }

        func title(_ symbol: String) -> String {
            switch self {
            case .lendWithdraw, .tacitFarmWithdraw, .tideWithdraw: String(localized: "Withdraw \(symbol)")
            case .lendDeposit, .tideDeposit: String(localized: "Deposit \(symbol)")
            case .starfishAdd: String(localized: "Add \(symbol)")
            case .starfishTakeOut: String(localized: "Take out \(symbol)")
            case .starfishMove: String(localized: "Move \(symbol) to Starfish")
            case .privateSend, .railgunSend, .aztecSend, .tacitSend: String(localized: "Send \(symbol)")
            case .railgunSwap, .poolsSwap, .starfishSwap: String(localized: "Swap \(symbol)")
            }
        }

        /// The glyphs the token page wears for the same verbs.
        var icon: String {
            switch self {
            case .lendWithdraw, .tacitFarmWithdraw, .tideWithdraw, .starfishTakeOut: "arrow.down"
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
                      TokenPage.Verb(word: verb.word) {
                          pending = verb
                          dismiss()
                      }
                  },
                  open: open) {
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

extension FeedScreen {
    /// A holding's verb, run where Move is raised: after its page has gone,
    /// or straight from its long press.
    func walletDo(_ verb: WalletHolding.Verb) {
        switch verb {
        case .lendWithdraw(let chainId, let symbol):
            DSHaptic.selection()
            LendMove.opening = (chainId, symbol)
            chrome.moveLend = .takeBack
            chrome.moveTray = true
        case .lendDeposit(let chainId, let symbol):
            DSHaptic.selection()
            LendMove.opening = (chainId, symbol)
            chrome.moveLend = .lend
            chrome.moveTray = true
        case .privateSend:
            walletOpenPrivate(.send)
        case .railgunSend(let contract):
            DSHaptic.selection()
            chrome.moveRailgun = .init(contract: contract, takeBack: true)
            chrome.moveTray = true
        case .railgunSwap(let contract):
            DSHaptic.selection()
            chrome.moveRailgun = .init(contract: contract, takeBack: false, swap: true)
            chrome.moveTray = true
        case .starfishSwap(let symbol):
            DSHaptic.selection()
            chrome.moveStarfishSwap = symbol
            chrome.moveTray = true
        case .poolsSwap(let symbol):
            DSHaptic.selection()
            chrome.movePoolsSwap = symbol
            chrome.moveTray = true
        case .aztecSend:
            DSHaptic.selection()
            chrome.moveAztec = .send
            chrome.moveTray = true
        case .tacitSend:
            DSHaptic.selection()
            chrome.moveTacitOut = true
            chrome.moveTray = true
        case .tacitFarmWithdraw(let lpAsset):
            DSHaptic.selection()
            chrome.moveTacitFarm = lpAsset
            chrome.moveTray = true
        case .tideWithdraw(let slot):
            DSHaptic.selection()
            chrome.moveTideOut = slot
            chrome.moveTray = true
        case .tideDeposit(let slot):
            DSHaptic.selection()
            chrome.moveTideIn = slot
            chrome.moveTray = true
        case .starfishAdd(let symbol):
            DSHaptic.selection()
            chrome.moveStarfish = symbol
            chrome.moveTray = true
        case .starfishMove:
            DSHaptic.selection()
            chrome.moveStarfishMove = true
            chrome.moveTray = true
        case .starfishTakeOut(let symbol):
            DSHaptic.selection()
            chrome.moveStarfishOut = symbol
            chrome.moveTray = true
        }
    }

    /// A holding's long press: the same verbs its page lists.
    @ViewBuilder
    func walletHoldingMenu(_ holding: WalletHolding) -> some View {
        ForEach(holding.verbs) { verb in
            Button { walletDo(verb) } label: {
                Label(verb.title(holding.symbol), systemImage: verb.icon)
            }
        }
    }

    /// Opens a holding's page.
    func walletOpenHolding(_ holding: WalletHolding) {
        DSHaptic.selection()
        feedSheet = .walletHolding(holding)
    }
}
