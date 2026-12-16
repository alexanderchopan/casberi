import SwiftUI
import SwiftData

/// The Wallet's Spending tile (prd §1468): the figure in the box and every
/// place under the tiles, over `SpendingReading`'s page reading. Home's
/// five-row list and its words stay in `FeedScreen+WalletHome.swift`.
extension FeedScreen {

    /// **SPENDING'S BOX (prd §1468).** The reading is the tile's own: the
    /// Subscriptions tile's items and the billers first, so the recurring
    /// half is what those already believe, then the charges. Nothing spent
    /// draws the scope's empty state once the reading has landed, and
    /// nothing before it, as Subscriptions does.
    var walletSpendingFigure: some View { walletSpendingFigure(page: nil) }

    /// `page`: Statement draws the slip, Places its figure and line, Fees its
    /// figure and words, Round-ups its ring (the canvas, 2026-12-07); nil, an
    /// app's pick, draws the total and its line.
    @ViewBuilder
    func walletSpendingFigure(page: WalletSection?) -> some View {
        let reading = SpendingReading.shared
        Group {
            // Round-ups is money kept, not spent: a month with nothing spent
            // still draws it (2026-12-15: $3.40 set aside read "Nothing spent").
            if page == .roundUps {
                walletRoundUpsFigure
            } else if reading.page.places.isEmpty && reading.page.subscriptions.isEmpty {
                if !reading.read {
                    // Reading draws as Holdings' does (prd §1587).
                    WalletScopeEmptyFigure(section: .spending, reading: true)
                } else if !reading.fed, wallet.addresses.isEmpty {
                    // **NOTHING COULD FEED IT YET (prd §1469, user: "a 'start
                    // here' kinda thing"):** Library's box (§1365), its three
                    // ways into this page, one row each — what a card
                    // charges, what you pay, what a wallet sends. No bank
                    // (user: "nobody will feel comfy adding their bank").
                    // The first one done gives the box back to the figure.
                    StartWaysIn(ways: [.card, .subscription, .wallet], rowHeight: DS.Hit.min + DS.Space.s3, inset: 0) {
                        startWay($0)
                    }
                } else {
                    // Fed, and nothing spent this window: the state, said.
                    WalletScopeEmptyFigure(section: .spending)
                }
            } else if page == .spending {
                walletStatementFigure
            } else if page == .places {
                walletPlacesFigure
            } else if page == .fees {
                walletFeesFigure
            } else {
                WalletSpendingFigure(reading: reading.page, window: reading.window) { picked in
                    withAnimation(DS.Motion.standard) { SpendingReading.shared.pick(picked) }
                }
            }
        }
        // The account the search tray picked, or All (prd §1524); set before
        // the read so its first page is already that account's.
        .onChange(of: walletSpendingScope, initial: true) { _, scope in
            SpendingReading.shared.narrow(scope)
        }
        .task(id: walletSpendingKey) {
            await GestureGate.idle()
            guard !Task.isCancelled else { return }
            await SubscriptionsReading.shared.refresh(modelContext, key: walletSubscriptionsKey)
            // Each plan's name and mark, as the Subscriptions page reads them (prd §1113).
            await ServiceLinks.shared.refresh(modelContext, seats: bridges.bridges.map(\.name))
            await SpendingReading.shared.refresh(modelContext, key: walletSpendingKey)
        }
    }

    /// **STATEMENT'S PAGE (2026-12-06, replacing "Spending and
    /// Subscriptions, one page"):** the slip is the box, so under it stands
    /// Earlier alone. Places, Subscriptions and Fees are the slip's doors.
    @ViewBuilder
    var walletSpendingPage: some View {
        let reading = SpendingReading.shared
        if reading.read, SpendingReading.shared.months.count < 2,
           reading.page.places.isEmpty, reading.page.subscriptions.isEmpty {
            walletSkeletonRowsSection
        }
        walletStatementEarlier
    }

    /// **WHOSE SPENDING (prd §1524):** the app or the wallet the search tray
    /// picked, else All. An app is the sources its rows land under, empty
    /// for one that spends nothing (Spending dims there); a wallet is every
    /// spelling it is followed by.
    var walletSpendingScope: Spending.Scope {
        if let seat = selectedSeat {
            return .app(Set(SpendingReading.sources.filter(seat.owns)))
        }
        // One wallet, or every wallet you follow (prd §1536): each by every
        // spelling it is followed by.
        if let addresses = selectedWallet.map({ [$0] }) ?? walletFollowingOnly {
            var forms: Set<String> = []
            for address in addresses {
                forms.insert(address.lowercased())
                if let hex = wallet.resolvedForm(of: address) { forms.insert(hex.lowercased()) }
            }
            return .wallet(forms)
        }
        // All is your money (prd §1969): never a wallet you follow.
        if let followed = walletExcluded {
            var forms: Set<String> = []
            for address in followed {
                forms.insert(address.lowercased())
                if let hex = wallet.resolvedForm(of: address) { forms.insert(hex.lowercased()) }
            }
            return .allBut(forms)
        }
        return .all
    }

    /// A network's fees (prd §1476): how many transactions, then how it
    /// compares with the last window; under Hide balances the count alone.
    func spendingFeeRow(_ network: Spending.Place, window: Spending.Window, mask: String?) -> some View {
        SubscriptionRow(name: network.name,
                        line: Text(verbatim: Self.spendingFeeLine(network, window: window, mask: mask))) {
            Text(verbatim: mask ?? AppleWalletRoom.money(network.usd, "USD"))
                .dsText(.price17).monospacedDigit().foregroundStyle(DS.textPrimary)
        }
        .walletListRow()
    }

    static func spendingFeeLine(_ network: Spending.Place, window: Spending.Window,
                                now: Date = .now, mask: String?) -> String {
        let count = network.count == 1 ? String(localized: "One send")
                                       : String(localized: "\(network.count) sends")
        guard mask == nil else { return count }
        // What one send cost there (Statement's Fees, 2026-12-06).
        let each = network.count > 1
            ? " · " + String(localized: "\(spendingFeeEach(network.usd / Double(network.count))) a send") : ""
        guard let earlier = network.earlier, earlier > 0 else {
            return "\(count)\(each) · \(spendingNoneBefore(window, now: now))"
        }
        return "\(count)\(each) · \(spendingAgainst(network.usd, earlier: earlier, window: window, now: now, point: false))"
    }

    /// A send's fee: cents under a dollar ("4¢", "<1¢"), else dollars.
    static func spendingFeeEach(_ usd: Double) -> String {
        guard usd < 1 else { return AppleWalletRoom.money(usd, "USD") }
        let cents = (usd * 100).rounded()
        return cents < 1 ? "<1¢" : "\(Int(cents))¢"
    }

    /// **A ROUND-UP'S BUY (prd §1523):** the token it bought, its day and
    /// network, and the dollars it took. The buy the count starts from says
    /// so: buys before the mark was kept are not counted (§83).
    func spendingRoundUpRow(_ buy: Spending.RoundUp, mask: String?) -> some View {
        SubscriptionRow(name: buy.bought.symbol,
                        line: Text(verbatim: Self.spendingRoundUpLine(buy, from: SpendingReading.shared.page.roundUpsFrom))) {
            Text(verbatim: mask ?? AppleWalletRoom.money(buy.usd, "USD"))
                .dsText(.price17).monospacedDigit().foregroundStyle(DS.textPrimary)
        }
        .walletListRow()
    }

    static func spendingRoundUpLine(_ buy: Spending.RoundUp, from: Date?) -> String {
        var parts = [buy.at.formatted(.dateTime.month(.abbreviated).day()),
                     String(localized: "on \(buy.bought.network)")]
        if let from, from == buy.at { parts.append(String(localized: "first counted")) }
        return parts.joined(separator: " · ")
    }

    /// What Round-ups holds now (prd §1690): set aside on Aave, earning,
    /// and when it moves into your private balance.
    func spendingRoundUpWaitingRow(_ usd: Double, mask: String?) -> some View {
        let at = RoundUpsPot.targetWords
        return SubscriptionRow(name: String(localized: "Round-ups"),
                               line: Text(verbatim: String(localized: "Set aside · private at \(at)"))) {
            Text(verbatim: mask ?? AppleWalletRoom.money(usd, "USD"))
                .dsText(.price17).monospacedDigit().foregroundStyle(DS.textPrimary)
        }
        .walletListRow()
    }

    /// The Round-ups door's word while nothing moved this window: "$6.20 of
    /// $10"; under Hide balances "Set aside".
    static func spendingRoundUpWaiting(_ usd: Double, mask: String?) -> String {
        guard mask == nil else { return String(localized: "Set aside") }
        return String(localized: "\(AppleWalletRoom.money(usd, "USD")) of \(RoundUpsPot.targetWords)")
    }

    /// A subscription's row (prd §1469): its newest charge's day and what
    /// paid it — "Oct 14 · Apple Card", "Oct 2 · tracked by you" — and what
    /// it cost this window. Never compared: one price compares to itself.
    func spendingSubscriptionRow(_ plan: Spending.Place, mask: String?) -> some View {
        SubscriptionRow(name: plan.name, line: Text(verbatim: Self.spendingSubscriptionLine(plan))) {
            Text(verbatim: mask ?? AppleWalletRoom.money(plan.usd, "USD"))
                .dsText(.price17).monospacedDigit().foregroundStyle(DS.textPrimary)
        }
        .walletListRow()
    }

    static func spendingSubscriptionLine(_ plan: Spending.Place) -> String {
        var parts: [String] = []
        if let at = plan.lastAt { parts.append(at.formatted(.dateTime.month(.abbreviated).day())) }
        if let via = plan.via, !via.isEmpty {
            parts.append(via == Subscriptions.byYou ? String(localized: "tracked by you") : via)
        }
        if parts.isEmpty { parts.append(spendingTimes(plan.count)) }
        return parts.joined(separator: " · ")
    }
}
