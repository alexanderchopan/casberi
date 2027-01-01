import SwiftUI

extension WalletLiveState {
    private func isOwn(_ address: String) -> Bool { ownHex?.contains(address.lowercased()) ?? true }

    /// Your own account's Aave and Spark loans. Money only lent there is a
    /// row of Earn's own table, so it is not said a second time.
    var borrows: [WalletDeFi.Position] { positions.filter { $0.totalDebtUSD > 0 && isOwn($0.address) } }

    /// Your own account's Morpho markets and vaults.
    var ownMorpho: MorphoDeFi.Book {
        MorphoDeFi.Book(positions: morpho.positions.filter { isOwn($0.address) },
                        vaults: morpho.vaults.filter { isOwn($0.address) })
    }

    /// Whether your own account has a loan to list.
    var hasLoans: Bool { !borrows.isEmpty || !ownMorpho.isEmpty }

    /// The address holding the loan nearest its line, lowercased.
    var nearestLoanHex: String? {
        let all = positions.compactMap { p in p.healthFactor.map { ($0, p.address) } }
            + morpho.positions.compactMap { p in p.healthFactor.map { ($0, p.address) } }
        return all.min { $0.0 < $1.0 }?.1.lowercased()
    }

    /// How many positions your own account holds that Earn's table does not
    /// list: loans, perps, pools, AZTEC staked and orders on zFi's boards.
    var elsewhereCount: Int {
        (hasLoans ? 1 : 0) + hyperliquid.positions.count + uniswap.positions.count
            + aztecStaking.stakes.count + zfiOrders.orders.count
    }

    /// Each borrowing protocol's closest position.
    var lendingWorst: [String: WalletRiskScale.Entry] {
        let entries = WalletRiskScaleSource.entries(aave: positions, morpho: morpho, hyperliquid: hyperliquid)
        var worst: [String: WalletRiskScale.Entry] = [:]
        for entry in entries {
            let parts = entry.id.split(separator: ":", omittingEmptySubsequences: false)
            let name: String
            switch parts.first {
            case "aave" where parts.count > 1: name = String(parts[1])
            case "morpho": name = "Morpho"
            default: continue
            }
            if let held = worst[name], held.headroom <= entry.headroom { continue }
            worst[name] = entry
        }
        return worst
    }

    /// The same, in words a row can carry ("can fall 24%").
    var lendingFalls: [String: String] { lendingWorst.compactMapValues(WalletRiskScale.shortFall) }
}

/// The health line a borrow notifies under, one setting for every loan.
struct LoanAlertMenu: View {
    @Environment(ShellChrome.self) private var chrome

    var body: some View {
        let line = DeFiRisk.alertLine
        Section(String(localized: "Tell me when health falls below")) {
            ForEach(DeFiRisk.alertChoices, id: \.self) { choice in
                Button {
                    UserDefaults.standard.set(choice, forKey: DeFiRisk.alertLineKey)
                    DSHaptic.success()
                    chrome.flash(String(localized: "Alert set"),
                                 detail: String(localized: "When a borrow falls below \(choice.formatted(.number.precision(.fractionLength(1...2))))"),
                                 tone: .success)
                } label: {
                    if choice == line {
                        Label(choice.formatted(.number.precision(.fractionLength(1...2))), systemImage: "checkmark")
                    } else {
                        Text(choice.formatted(.number.precision(.fractionLength(1...2))))
                    }
                }
            }
        }
    }
}

/// Your own account's positions made outside Earn, at the foot of Earn's
/// page: a loan, a perp, a pool, AZTEC staked, an order. Nothing draws
/// without one.
struct EarnPositions: View {
    let live: WalletLiveState

    var body: some View {
        if live.elsewhereCount > 0 {
            VStack(alignment: .leading, spacing: 0) {
                MoveGroupWord(String(localized: "Positions")).accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 0) {
                    if live.hasLoans {
                        WalletLendingCard(aave: live.borrows, morpho: live.ownMorpho, falls: live.lendingFalls,
                                          lineMenu: { AnyView(LoanAlertMenu()) })
                    }
                    if !live.hyperliquid.positions.isEmpty { WalletPerpsCard(book: live.hyperliquid) }
                    if !live.uniswap.isEmpty { WalletLiquidityCard(book: live.uniswap) }
                    if !live.aztecStaking.isEmpty { WalletAztecStakingCard(book: live.aztecStaking) }
                    if !live.zfiOrders.isEmpty { WalletZFiOrdersCard(book: live.zfiOrders) }
                }
                .padding(.horizontal, DS.Space.s4)
                .padding(.vertical, HomeSlipPaper.pad)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(HomeSlipPaper.fill, in: WalletCardFace.shape)
            }
        }
    }
}
