import SwiftUI

extension FeedScreen {
    /// A balance the last check proved does not match the chain.
    static var mismatchWords: String { String(localized: "Doesn't match Ethereum") }
    /// The check could not run (2026-12-08): grey, as nothing is known wrong.
    static var uncheckedWords: String { String(localized: "Not checked against Ethereum") }

    /// Whole tokens from base units.
    static func wholeUnits(_ units: String, decimals: Int) -> Double {
        NSDecimalNumber(decimal: (Decimal(string: units) ?? 0) / pow(10, decimals)).doubleValue
    }

    /// **EVERYTHING YOU HOLD, BY TOKEN.** What Public and Private
    /// list, regrouped: each public token on each network, what is lent, Round-ups,
    /// and each private place's tokens. Money the total does not count
    /// (being checked, not approved, public on Aztec) is carried uncounted.
    ///
    /// **ONE HOLDING, ONE SET OF WORDS AND ONE DOOR.** Each entry
    /// says the fact its row says under its place, and `opens` holds what
    /// that row opens, by the entry's `key`: opened on All, a token's places
    /// read and act as Private and Public do. No entry says "Private": four
    /// of ETH's six lines did.
    func walletAssetEntries(tokens: [WalletPortfolio.Position],
                            lent: (lend: LendMove, account: String, rows: [AaveLend.Market], roundUps: String?)?,
                            mask: String?) -> (entries: [HoldingsAssets.Entry], opens: [String: () -> Void]) {
        typealias Entry = HoldingsAssets.Entry
        var out: [Entry] = []
        var opens: [String: () -> Void] = [:]
        var inPrivate = false
        var placeID = ""
        func add(_ entry: Entry, opens open: (() -> Void)? = nil) {
            var entry = entry
            entry.key = String(out.count)
            entry.privately = inPrivate
            entry.placeID = placeID
            out.append(entry)
            if let open { opens[entry.key] = open }
        }
        for group in walletPublicNetworks(tokens: tokens, lent: lent, cap: nil) {
            let network = group.place.name.isEmpty ? String(localized: "Other") : group.place.name
            placeID = group.place.id
            for (row, usd) in zip(group.rows, group.usds) {
                switch row {
                case .held(let p, let on, _, let amount):
                    let differs = on == "eth-mainnet" && HoldingsCheckStore.shared.mismatched(p)
                    let unchecked = on == "eth-mainnet" && !differs && HoldingsCheckStore.shared.unchecked(p)
                    add(Entry(symbol: p.symbol, place: network, fact: differs ? Self.mismatchWords : unchecked ? Self.uncheckedWords : nil,
                              amount: amount, usd: usd, warns: differs),
                        opens: { walletOpenToken(p) })
                case .lent(let m):
                    let units = lent?.lend.lent[LendMove.key(m)] ?? "0"
                    add(Entry(symbol: m.symbol, place: network, fact: lent.flatMap { Self.lentRate(m, lend: $0.lend) } ?? m.placeName,
                              amount: Self.wholeUnits(units, decimals: m.decimals), usd: usd),
                        opens: lent.map { lent in
                            { walletOpenHolding(walletLentHolding(m, lend: lent.lend, mask: mask, prices: lent.lend.prices)) }
                        })
                case .roundUps(let units):
                    add(Entry(symbol: "USDC", place: String(localized: "Round-ups"), fact: "Aave",
                              amount: Self.wholeUnits(units, decimals: RoundUpsPot.decimals), usd: usd),
                        opens: { walletOpenHolding(walletRoundUpsHolding(units, mask: mask)) })
                case .lentReading(let m, _, let rate):
                    // Aave's last reading: its market's token, as a lent row.
                    add(Entry(symbol: m.symbol, place: network, fact: Self.readingRate(m, rate: rate),
                              amount: nil, usd: usd),
                        opens: { walletOpenLend(.takeBack, m) })
                case .ollaBack(let units, let ready):
                    guard let m = AaveLend.olla else { continue }
                    add(Entry(symbol: m.symbol, place: network,
                              fact: ready ? String(localized: "Ready to claim") : String(localized: "On its way"),
                              amount: Self.wholeUnits(units, decimals: m.decimals), usd: usd, warns: ready),
                        opens: { walletOpenLend(.takeBack, m) })
                }
            }
        }
        guard walletShowsPrivatePlaces else { return (out, opens) }
        inPrivate = true
        placeID = Self.homePoolsPlace
        let pools = PrivateMoneyStore.shared
        for row in pools.rows {
            // Its row's own fact: what it earns, or the state it is in.
            let state: String? = switch row.kind {
            case .held: pools.mismatched ? Self.mismatchWords : pools.heldRate(row)
            case .waiting: String(localized: "Being checked")
            case .refused: String(localized: "Not approved")
            }
            add(Entry(symbol: row.symbol, place: "Privacy Pools", fact: state,
                      amount: Self.wholeUnits(row.amount, decimals: row.decimals),
                      usd: PrivateMoney.rowUSD(row, prices: pools.shownPrices) ?? 0, counted: row.kind == .held,
                      warns: row.kind == .refused || (row.kind == .held && pools.mismatched)),
                opens: walletPrivateDoor(row, mask: mask, prices: pools.shownPrices).open)
        }
        for entry in walletFreshWaiting {
            let waiting = walletFreshWords(entry, prices: pools.shownPrices)
            add(Entry(symbol: entry.token, place: "Privacy Pools", fact: waiting.state,
                      amount: Self.wholeUnits(waiting.units, decimals: waiting.decimals),
                      usd: waiting.usd ?? 0, counted: false, warns: true),
                // Receive, where the address it waits at has its Status line.
                opens: { DSHaptic.selection(); MoveMenu.pick(.receive, chrome) })
        }
        for place in homePrivatePlaces {
            placeID = place.id
            switch place.id {
            case Self.homeRailgunPlace:
                let railgun = RailgunHoldings.shared
                for h in railgun.spendableShown {
                    add(Entry(symbol: h.symbol, place: place.name,
                              amount: Self.wholeUnits(h.spendable, decimals: h.decimals),
                              usd: railgun.usd(h, units: h.spendable) ?? 0),
                        opens: walletRailgunDoor(h, units: h.spendable, line: nil, pending: false, mask: mask).open)
                }
                for h in railgun.pendingShown {
                    let waiting = railgun.waitingUnits(h)
                    if waiting != "0" {
                        let words = railgun.pendingWords(h)
                        add(Entry(symbol: h.symbol, place: place.name, fact: words,
                                  amount: Self.wholeUnits(waiting, decimals: h.decimals),
                                  usd: railgun.usd(h, units: waiting) ?? 0),
                            opens: walletRailgunDoor(h, units: waiting, line: words, pending: true, mask: mask).open)
                    }
                    let refused = railgun.blockedUnits(h)
                    if refused != "0" {
                        let words = String(localized: "Not approved")
                        add(Entry(symbol: h.symbol, place: place.name, fact: words,
                                  amount: Self.wholeUnits(refused, decimals: h.decimals),
                                  usd: railgun.usd(h, units: refused) ?? 0, warns: true),
                            opens: walletRailgunDoor(h, units: refused, line: words, pending: true, refused: true, mask: mask).open)
                    }
                }
            case Self.homeAztecPlace where walletShowsAztec:
                let aztec = AztecAccountStore.shared
                for h in aztec.privateHeld {
                    add(Entry(symbol: h.name, place: place.name,
                              amount: h.decimals.map { Self.wholeUnits(h.privateUnits ?? "0", decimals: $0) },
                              usd: aztec.usd(h, units: h.privateUnits) ?? 0),
                        opens: { walletOpenHolding(walletAztecHolding(h, mask: mask)) })
                }
                // Gas is spent on fees and goes nowhere else: not an asset.
                for h in aztec.publicHeld where h.kind != .feeJuice {
                    add(Entry(symbol: h.name, place: place.name, fact: String(localized: "Public"),
                              amount: h.decimals.map { Self.wholeUnits(h.publicUnits ?? "0", decimals: $0) },
                              usd: aztec.usd(h, units: h.publicUnits) ?? 0, counted: false))
                }
                // On its way in; with no gas its claim waits on you.
                for deposit in aztec.arriving {
                    let dry = AztecGas.state == .none
                    add(Entry(symbol: deposit.symbol, place: place.name,
                              fact: dry ? String(localized: "Add gas") : String(localized: "On its way"),
                              amount: Self.wholeUnits(deposit.amountUnits, decimals: AztecAccountStore.decimals(deposit.symbol)),
                              usd: aztec.usd(deposit) ?? 0, counted: false, warns: dry),
                        opens: dry ? { DSHaptic.selection(); feedSheet = .aztecGas } : nil)
                }
            case Self.homeTacitPlace:
                let tacit = TacitAccount.shared
                guard let reading = tacit.reading, tacit.countedUSD != nil else { continue }
                // Its ETH states what is held; its verbs are Move's.
                if reading.ethAll > 0 {
                    add(Entry(symbol: "ETH", place: place.name, amount: reading.ethAll, usd: tacit.usd ?? 0),
                        opens: { walletOpenHolding(walletTacitCoinHolding("ETH", amount: reading.ethAll, usd: tacit.usd, mask: mask)) })
                }
                if let tac = reading.privateTACAll, tac > 0 {
                    add(Entry(symbol: "TAC", place: place.name, fact: Self.tacitEarnedFact(reading),
                              amount: tac, usd: tacit.privateTacUSD ?? 0),
                        opens: { walletOpenHolding(walletTacitTACHolding(tac, mask: mask)) })
                }
                // TAC the same key holds on Bitcoin: read, not moved from here.
                if let tac = reading.bitcoinTAC, tac > 0 {
                    add(Entry(symbol: "TAC", place: place.name, fact: "Bitcoin", amount: tac, usd: tacit.bitcoinTacUSD ?? 0), opens: nil)
                }
                if let btc = reading.bitcoinBTC, btc > 0 {
                    add(Entry(symbol: "BTC", place: place.name, fact: "Bitcoin", amount: btc, usd: tacit.bitcoinBtcUSD ?? 0), opens: nil)
                }
                for a in TacitShield.shared.arriving {
                    let usd = tacit.tacPrice.map { a.tac * $0 }
                    let item = OnItsWay.tacitIn(id: a.id, title: "\(TacitAccountRows.amount(a.tac)) TAC", usd: usd)
                    add(Entry(symbol: "TAC", place: place.name, fact: String(localized: "On its way"),
                              amount: a.tac, usd: usd ?? 0, counted: false),
                        opens: { DSHaptic.selection(); feedSheet = .onItsWay(item) })
                }
                let leaving = TacitOut.shared
                if leaving.isOnItsWay {
                    let tac = Double(leaving.units) / 1e8
                    let usd = tacit.tacPrice.map { tac * $0 }
                    let item = OnItsWay.tacitOut(id: "now", title: "\(TacitAccountRows.amount(tac)) TAC", usd: usd,
                                                 collecting: leaving.step == .collecting, paid: leaving.payTo != nil)
                    add(Entry(symbol: "TAC", place: place.name, fact: String(localized: "On its way"),
                              amount: tac, usd: usd ?? 0, counted: false),
                        opens: { DSHaptic.selection(); feedSheet = .onItsWay(item) })
                }
                for coin in reading.defiOthers {
                    let usd = tacit.usd(coin: coin.name, coin.amount)
                    add(Entry(symbol: coin.name, place: place.name, amount: coin.amount,
                              usd: usd ?? 0, counted: usd != nil),
                        opens: { walletOpenHolding(walletTacitCoinHolding(coin.name, amount: coin.amount, usd: usd, mask: mask)) })
                }
                for position in reading.farmed ?? [] {
                    add(Entry(symbol: TacitFarms.name(position.pair), place: place.name, fact: Self.tacitFarmFact(position),
                              usd: tacit.farmUSD(position) ?? 0),
                        opens: { walletOpenHolding(walletTacitFarmHolding(position, mask: mask)) })
                }
                for coin in TacitStarfish.shared.held {
                    let usd = TacitStarfish.shared.usd(coin)
                    add(Entry(symbol: coin.symbol, place: place.name, fact: TacitStarfish.shared.fact(coin),
                              amount: coin.amount, usd: usd ?? 0, counted: usd != nil),
                        opens: { walletOpenHolding(walletStarfishHolding(coin, mask: mask)) })
                }
            default:
                break
            }
        }
        return (out, opens)
    }

    /// "3 under $10": a place's small rows, or All's, folded into
    /// one line that opens them in place.
    func walletSmallFoldRow(count: Int, usd: Double, mask: String?, open: @escaping () -> Void) -> some View {
        let figure = mask ?? WalletValue.exactMoney(usd)
        return Button {
            DSHaptic.selection()
            withAnimation(DS.Motion.standard) { open() }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                HStack(spacing: DS.Space.s1) {
                    Text("\(count) under $10")
                        .dsText(.body20)
                        .foregroundStyle(DS.textSecondary)
                        .lineLimit(1)
                    // It opens where it stands, as Home's "7 more" does.
                    Image(systemName: "chevron.down").dsGlyph(.tick, weight: .bold)
                        .foregroundStyle(DS.textSecondary).accessibilityHidden(true)
                }
                Spacer(minLength: DS.Space.s2)
                walletRowFigure(figure, tone: DS.textSecondary)
            }
            .padding(.leading, DSRoomChassis.headGlyph + DSRoomChassis.headGap)
            .frame(minHeight: WalletCardStyle.ledgerHead)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .accessibilityHint(Text("Shows them"))
        .walletListRow()
    }

    /// One row of Public, as its kind draws it.
    @ViewBuilder
    func walletPublicRow(_ row: PublicRow,
                         lent: (lend: LendMove, account: String, rows: [AaveLend.Market], roundUps: String?)?,
                         mask: String?) -> some View {
        switch row {
        case .held(let token, let network, let usd, _):
            walletHeldRow(token, network: network, usd: usd, mask: mask)
        case .lent(let m):
            if let lent { walletLentRow(m, lend: lent.lend, mask: mask, prices: lent.lend.prices) }
        case .roundUps(let units):
            walletRoundUpsRow(units, mask: mask)
        case .ollaBack(let units, let ready):
            if let lent { walletOllaBackRow(units, ready: ready, lend: lent.lend, mask: mask) }
        case .lentReading(let m, let usd, let rate):
            walletLentReadingRow(m, usd: usd, rate: rate, mask: mask)
        }
    }


}
