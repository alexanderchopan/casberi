import SwiftUI

/// **LENT, IN HOLDINGS (prd §1674, §1695).** Over Private: a head, "Lent", with
/// what is lent in dollars, then one row per market with something in it —
/// "USDC" over "Base · 5.1% on Aave", its worth in dollars trailing (the
/// head already says lent). The head opens
/// Lend; a row opens Take back on its market. Your account only, as Private
/// is: a followed wallet's Aave stays under Positions.
///
/// What is lent is read off each aToken (`LendMove.read`), interest
/// included, so the figure grows between reads; the rate is Aave's today.
extension FeedScreen {

    /// **LENT MONEY STANDS IN PUBLIC (prd §1718, option B; retires §1695's
    /// Lent head).** Lent is a fact on a row, not a section: private money
    /// is lent too (on Aave inside Privacy Pools), so a "Lent" section could
    /// never hold all of it. What Aave holds for you on the open chain is
    /// listed among the public rows by worth, each line saying so ("Base ·
    /// 5.1% on Aave"); the Public head's figure counts it (`standing`, a last
    /// reading included, §1697). nil when nothing here is yours to lend.
    var walletLentStanding: (lend: LendMove, account: String, rows: [AaveLend.Market], roundUps: String?)? {
        guard AaveLend.on, selectedSeat == nil, !walletOnFollowing,
              selectedWallet.map(YourAccountDemo.isYours) ?? true, let account = YourAccountDemo.shownAddress else { return nil }
        let lend = LendMove.holdings
        let rows = AaveLend.markets.filter { (Decimal(string: lend.lent[LendMove.key($0)] ?? "0") ?? 0) > 0 }
        return (lend, account, rows, lend.roundUps != "0" ? lend.roundUps : nil)
    }

    /// One row of Public (prd §1718, §1973): a token held idle on one
    /// network, a token lent there, or Round-ups; sorted together by worth
    /// under their network.
    enum PublicRow: Identifiable {
        /// What you hold of one token on one network (prd §1973 item 4): its
        /// dollars and count there; the tap still opens the whole token.
        case held(WalletPortfolio.Position, network: String, usd: Double, amount: Double?)
        case lent(AaveLend.Market)
        case roundUps(String)
        /// AZTEC asked back from Olla (prd §1970): waiting, or ready to claim.
        case ollaBack(units: String, ready: Bool)
        /// What Aave holds that no market row says yet: the last reading,
        /// while this launch's read has not answered, drawn as the token of
        /// the market it sat in.
        case lentReading(AaveLend.Market, usd: Double, rate: Double?)
        var id: String {
            switch self {
            case .lentReading: "lent:reading"
            case .held(let p, let network, _, _): "held:" + network + ":" + p.id
            case .lent(let m): "lent:" + m.aToken
            case .roundUps: "roundups"
            case .ollaBack(_, let ready): ready ? "olla:ready" : "olla:waiting"
            }
        }
    }

    /// One network of Public: Home's line for it, and its rows by worth.
    struct PublicNetwork: Identifiable {
        let place: HomePlace
        let rows: [PublicRow]
        /// Each row's dollars, beside `rows`: what folds is the small ones
        /// (`HoldingsAssets.foldIndex`, prd §2015).
        let usds: [Double]
        /// Tokens left to "See all" (the cap, `publicNetworkCap`).
        let cut: Bool
        var id: String { place.id }
    }

    /// How many idle tokens one network lists before "See all".
    static let publicNetworkCap = 5

    /// The network ids Aave's markets sit on, as a part's key names them.
    static let lentNetworkIDs: [Int: String] = [8453: "base-mainnet", 1: "eth-mainnet"]

    /// **PUBLIC BY NETWORK (prd §1973 item 4; user, 2026-11-25: "i think we
    /// should do it by network bc it gets hard to process mentally", "look
    /// how organized private looks").** Each network Home lists, in Home's
    /// order, under Home's line (`homePublicPlaces`); under it what you hold
    /// there, by worth: a token's share on that network, and money lent
    /// there. A token on three networks is a row under each; its tap opens
    /// the token, whole. A token read by no contract and no route stands
    /// last under no header, never left out.
    func walletPublicNetworks(tokens: [WalletPortfolio.Position],
                              lent: (lend: LendMove, account: String, rows: [AaveLend.Market], roundUps: String?)?,
                              cap: Int? = FeedScreen.publicNetworkCap) -> [PublicNetwork] {
        var by: [String: [(usd: Double, row: PublicRow)]] = [:]
        for p in tokens where p.usd > 0 {
            let partsUSD = p.parts.reduce(0) { $0 + $1.usd }
            var nets: [String: (usd: Double, amount: Double?, count: Int)] = [:]
            for part in p.parts {
                let network = String(part.key.split(separator: ":", maxSplits: 1).first ?? Substring(part.key))
                let was = nets[network]
                // A count only when every part there has one, never a short one.
                let amount: Double? = was == nil ? part.amount : (was?.amount).flatMap { a in part.amount.map { a + $0 } }
                nets[network] = ((was?.usd ?? 0) + part.usd, amount, (was?.count ?? 0) + 1)
            }
            for (network, n) in nets {
                // The token's worth shared over its networks by their parts,
                // as Home shares it (`homePublicPlaces`).
                let usd = partsUSD > 0 ? p.usd * n.usd / partsUSD : p.usd * Double(n.count) / Double(p.parts.count)
                by[network, default: []].append((usd, .held(p, network: network, usd: usd, amount: n.amount)))
            }
            if p.parts.isEmpty {
                let network = p.route.flatMap { $0.split(separator: ":", maxSplits: 1).first.map(String.init) } ?? ""
                by[network, default: []].append((p.usd, .held(p, network: network, usd: p.usd, amount: p.amount)))
            }
        }
        var cut: Set<String> = []
        for (network, rows) in by {
            let sorted = rows.sorted { $0.usd > $1.usd }
            // Uncapped (prd §2015): Holdings caps the rows over $10 itself
            // and folds the rest; All counts every one.
            guard let cap else { by[network] = sorted; continue }
            if sorted.count > cap { cut.insert(network) }
            by[network] = Array(sorted.prefix(cap))
        }
        if let lent {
            for m in lent.rows {
                by[Self.lentNetworkIDs[m.chainId] ?? "base-mainnet", default: []]
                    .append((walletLentUSD(m, lend: lent.lend, prices: lent.lend.prices) ?? 0, .lent(m)))
            }
            if let units = lent.roundUps {
                by["base-mainnet", default: []].append((RoundUpsPot.dollars(units), .roundUps(units)))
            }
            // **A NETWORK'S ROWS ADD UP TO ITS LINE (user, 2026-12-07: "balances
            // on base don't add up").** Home's line counts Aave's whole
            // standing, the last reading while this launch's read has not
            // answered, and puts what no market names on Base; that money is
            // a row here too, dated, never left out of the column.
            if let standing = lent.lend.standing(account: lent.account) {
                let named = lent.rows.reduce(0.0) { $0 + (lent.lend.dollars(lent.lend.lent[LendMove.key($1)] ?? "0", in: $1) ?? 0) }
                    + (lent.roundUps.map(RoundUpsPot.dollars) ?? 0)
                let rest = standing.usd - named
                // **THE TOKEN, NOT AAVE (user, 2026-12-08: "it should be usdc
                // and then say aave in the subtext and what its earning").**
                // The market the reading sat in; a reading kept before that
                // was stored is Base's USDC, the market Lend and Round-ups use.
                let market = AaveLend.markets.first { LendMove.key($0) == standing.market } ?? AaveLend.markets[0]
                if rest >= 0.01 {
                    by[Self.lentNetworkIDs[market.chainId] ?? "base-mainnet", default: []]
                        .append((rest, .lentReading(market, usd: rest, rate: standing.rate)))
                }
            }
            if let m = AaveLend.olla {
                for ready in [true, false] {
                    let units = lent.lend.ollaBack(ready: ready)
                    guard (Decimal(string: units) ?? 0) > 0 else { continue }
                    by[Self.lentNetworkIDs[m.chainId] ?? "eth-mainnet", default: []]
                        .append((lent.lend.dollars(units, in: m) ?? 0, .ollaBack(units: units, ready: ready)))
                }
            }
        }
        var places = homePublicPlaces().filter { by[$0.id] != nil }
        for network in by.keys.sorted() where !network.isEmpty && !places.contains(where: { $0.id == network }) {
            places.append(HomePlace(id: network, name: HiddenTokens.place("\(network):native"),
                                    usd: by[network]?.reduce(0) { $0 + $1.usd }))
        }
        if by[""] != nil { places.append(HomePlace(id: "", name: "", usd: nil)) }
        return places.map { place in
            let sorted = (by[place.id] ?? []).sorted { $0.usd > $1.usd }
            return PublicNetwork(place: place, rows: sorted.map(\.row), usds: sorted.map(\.usd),
                                 cut: cut.contains(place.id))
        }
    }

    /// **ROUND-UPS, IN HOLDINGS (prd §1690).** Its own row in Public, never
    /// one of its markets: "Round-ups" over "Base · $6.20 of $10 · Aave", the
    /// dollars trailing. What it holds is set aside, earning, and moves into
    /// your private balance at the figure the line names.
    func walletRoundUpsRow(_ units: String, mask: String?) -> some View {
        let figure = mask ?? WalletValue.exactMoney(RoundUpsPot.dollars(units))
        // Under Base the row is one fact (prd §2046); its own page says the rest.
        let state = String(localized: "Round-ups")
        let holding = walletRoundUpsHolding(units, mask: mask)
        return Button { walletOpenHolding(holding) } label: {
            walletRoundUpsLabel(figure: figure, state: state)
        }
        .buttonStyle(RowPress())
        .dsHover()
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: ["USDC", state, figure].joined(separator: ". ")))
        .walletListRow()
    }

    /// Round-ups' page, as its row under Base and All's opened USDC open it.
    func walletRoundUpsHolding(_ units: String, mask: String?) -> WalletHolding {
        let usd = RoundUpsPot.dollars(units)
        let figure = mask ?? WalletValue.exactMoney(usd)
        let at = RoundUpsPot.targetWords
        // Worded as a lent row is ("Base · 5.1% on Aave", prd §1718: network
        // · fact · place): both are Aave on Base.
        // **A USDC ROW (prd §1973 item 8):** the token on top, Round-ups the
        // fact: "USDC 3.78" over "Base · Round-ups, $3.78 of $10 · Aave".
        let pot = mask == nil ? String(localized: "Round-ups, \(RoundUpsPot.figure(units)) of \(at)") : String(localized: "Round-ups")
        let full = ["Base", pot, "Aave"].joined(separator: " · ")
        // Its page like every holding's (user, 2026-11-21). No verb: the pot
        // moves itself into your private balance at its figure.
        return WalletHolding(id: "roundups", symbol: "USDC", title: String(localized: "Round-ups"),
                             figure: figure, usd: mask == nil ? usd : nil, line: full, verbs: [])
    }

    private func walletRoundUpsLabel(figure: String, state: String) -> some View {
        HStack(alignment: .center, spacing: DSRoomChassis.headGap) {
            AssetMark(name: "USDC", size: DS.Mark.row)
                .frame(width: DSRoomChassis.headGlyph)
                .accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: DSRoomChassis.headGap) {
                walletLedgerWords("USDC", fact: state)
                Spacer(minLength: DS.Space.s2)
                walletRowFigure(figure, tone: DS.textPrimary)
            }
        }
        .frame(minHeight: WalletCardStyle.ledgerHead)
        .contentShape(Rectangle())
    }

    /// **AZTEC ON ITS WAY BACK FROM OLLA (prd §1970):** "AZTEC On its
    /// way" while the queue holds it, "Ready to claim" in the
    /// attention ink once it can be claimed; a tap opens Withdraw on Olla,
    /// which claims what is ready.
    func walletOllaBackRow(_ units: String, ready: Bool, lend: LendMove, mask: String?) -> some View {
        let m = AaveLend.olla
        let usd = m.flatMap { lend.dollars(units, in: $0) }
        let figure = usd.map { mask ?? WalletValue.exactMoney($0) }
        let word = ready ? String(localized: "Ready to claim") : String(localized: "On its way")
        return Button { walletOpenLend(.takeBack, m) } label: {
            HStack(alignment: .center, spacing: DSRoomChassis.headGap) {
                AssetMark(name: "AZTEC", size: DS.Mark.row)
                    .frame(width: DSRoomChassis.headGlyph)
                    .accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline, spacing: DSRoomChassis.headGap) {
                    walletLedgerWords("AZTEC", fact: word, factInk: ready ? DS.attentionInk : DS.textSecondary)
                    Spacer(minLength: DS.Space.s2)
                    walletRowFigure(figure ?? FeedScreen.heldWords(units, decimals: 18), tone: usd == nil ? DS.textSecondary : DS.textPrimary)
                }
            }
            .frame(minHeight: WalletCardStyle.ledgerHead)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: ["AZTEC", word, "Olla", figure].compactMap { $0 }.joined(separator: ". ")))
        .walletListRow()
    }

    func walletLentUSD(_ m: AaveLend.Market, lend: LendMove, prices: [String: Double]) -> Double? {
        // A dollar coin is a dollar while its price is unread: a row of USDC
        // drew "0.00065 USDC" (user, 2026-12-04: "it shouldn't show all those
        // decimals … and it shouldn't say usdc after it").
        let dollar = YourAccountTokens.stablecoins.contains(m.symbol.uppercased()) && !m.symbol.uppercased().hasPrefix("EUR")
        guard let price = prices[m.symbol.lowercased()] ?? (dollar ? 1 : nil),
              let units = Decimal(string: lend.lent[LendMove.key(m)] ?? "") else { return nil }
        return NSDecimalNumber(decimal: units / pow(10, m.decimals)).doubleValue * price
    }

    func walletOpenLend(_ mode: LendMove.Mode, _ m: AaveLend.Market? = nil) {
        DSHaptic.selection()
        if let m {
            LendMove.opening = (m.chainId, m.symbol)
        }
        chrome.moveLend = mode
        chrome.moveTray = true
    }

    /// A last reading's line: "5.1% on Aave" at today's rate or the one
    /// kept with it, "Aave" with neither.
    static func readingRate(_ m: AaveLend.Market, rate: Double?) -> String {
        AaveLend.rateOnly(rate).map { String(localized: "\($0) on \(m.placeName)") } ?? m.placeName
    }

    /// "5.1% on Aave"; nil while the rate is unread.
    static func lentRate(_ m: AaveLend.Market, lend: LendMove) -> String? {
        AaveLend.rateOnly(lend.rates[LendMove.key(m)]).map { String(localized: "\($0) on \(m.placeName)") }
    }

    /// Aave's last reading as a row of its market's network
    /// (`PublicRow.lentReading`): the token over "5.1% on Aave", as a lent
    /// row says it (user, 2026-12-08; never "Lent", 2026-12-07), its dollars;
    /// a tap opens Earn on that market, which reads it.
    func walletLentReadingRow(_ m: AaveLend.Market, usd: Double, rate: Double?, mask: String?) -> some View {
        let figure = mask ?? WalletValue.exactMoney(usd)
        let title = m.symbol
        let line = Self.readingRate(m, rate: rate)
        return Button {
            walletOpenLend(.takeBack, m)
        } label: {
            HStack(alignment: .center, spacing: DSRoomChassis.headGap) {
                AssetMark(name: m.symbol, size: DS.Mark.row)
                    .frame(width: DSRoomChassis.headGlyph)
                    .accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline, spacing: DSRoomChassis.headGap) {
                    walletLedgerWords(title, fact: line)
                    Spacer(minLength: DS.Space.s2)
                    walletRowFigure(figure)
                }
            }
            .frame(minHeight: WalletCardStyle.ledgerHead)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: [title, line, figure].joined(separator: ". ")))
        .walletListRow()
    }

    func walletLentRow(_ m: AaveLend.Market, lend: LendMove, mask: String?, prices: [String: Double]) -> some View {
        let holding = walletLentHolding(m, lend: lend, mask: mask, prices: prices)
        let figure = holding.figure
        let title = m.symbol
        // Under its network's header the row drops the network (prd §1973
        // item 2): "5.1% on Aave"; its own page keeps it.
        let line = Self.lentRate(m, lend: lend) ?? m.placeName
        return Button { walletOpenHolding(holding) } label: {
            HStack(alignment: .center, spacing: DSRoomChassis.headGap) {
                AssetMark(name: m.symbol, size: DS.Mark.row)
                    .frame(width: DSRoomChassis.headGlyph)
                    .accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline, spacing: DSRoomChassis.headGap) {
                    walletLedgerWords(title, fact: line)
                    Spacer(minLength: DS.Space.s2)
                    walletRowFigure(figure)
                }
            }
            .frame(minHeight: WalletCardStyle.ledgerHead)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .modifier(WalletRowMenu(has: !holding.verbs.isEmpty, act: { walletOpenHolding(holding) }) { walletHoldingMenu(holding) })
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: [title, line, figure].joined(separator: ". ")))
        .walletListRow()
    }

    /// What Aave holds for you in one market, as its page: Withdraw and
    /// Deposit on it. Its row under its network and All's opened token open
    /// this one page.
    func walletLentHolding(_ m: AaveLend.Market, lend: LendMove, mask: String?, prices: [String: Double]) -> WalletHolding {
        let units = lend.lent[LendMove.key(m)] ?? "0"
        let usd = walletLentUSD(m, lend: lend, prices: prices)
        // Unpriced, the amount alone: the row's title names the token.
        let figure = mask ?? usd.map(WalletValue.exactMoney)
            ?? WalletValue.held(NSDecimalNumber(decimal: (Decimal(string: units) ?? 0) / pow(10, m.decimals)).doubleValue)
        // A rate is said one way on Holdings, as the private rows say it
        // (prd §2029): "Base · 5.1% on Aave"; the rate unread, "Base · Aave".
        let state = [m.network, Self.lentRate(m, lend: lend) ?? m.placeName].joined(separator: " · ")
        // Its page, Withdraw and Deposit on it (user, 2026-11-21): a tap
        // never jumps straight into Move.
        return WalletHolding(id: "lent:" + m.aToken, symbol: m.symbol, figure: figure,
                             usd: mask == nil ? usd : nil,
                             amount: PrivateMoney.figure(units, decimals: m.decimals, symbol: m.symbol), line: state,
                             verbs: [.lendWithdraw(chainId: m.chainId, symbol: m.symbol),
                                     .lendDeposit(chainId: m.chainId, symbol: m.symbol)])
    }
}
