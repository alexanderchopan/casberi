import SwiftUI

/// What Holdings shows and has open (prd §2046). One reading for the page,
/// its box and its rows; none of it is remembered across launches.
@MainActor @Observable
final class HoldingsFold {
    static let shared = HoldingsFold()

    /// All's own small fold.
    static let allSmall = "all"

    private(set) var lens: HoldingsLens = .all
    /// The one token open on All.
    private(set) var openAsset: String?
    /// The places (a network's id, or `allSmall`) whose small rows stand open.
    private(set) var openSmall: Set<String> = []

    private init() {
        #if DEBUG
        if let asked = Self.asked {
            lens = asked
            NSLog("holdingsLens: %@", asked.rawValue)
        }
        #endif
    }

    #if DEBUG
    /// `-holdingsLens all|private|public`: land on a lens with no tap.
    private static var asked: HoldingsLens? {
        UserDefaults.standard.string(forKey: "holdingsLens").flatMap(HoldingsLens.init(rawValue:))
    }
    #endif

    func pick(_ picked: HoldingsLens) {
        guard picked != lens else { return }
        lens = picked
        openAsset = nil
    }

    /// Opened from outside, Holdings is All: the balance just pressed is the
    /// one it shows. Back from a page under it, it stands as it was.
    func land() {
        #if DEBUG
        if Self.asked != nil { return }
        #endif
        pick(.all)
        openAsset = nil
    }

    func toggleAsset(_ id: String) { openAsset = openAsset == id ? nil : id }

    func openSmallRows(_ id: String) { openSmall.insert(id) }
}

extension FeedScreen {
    /// The lens is your own money's (prd §2015): never an app's pick nor a
    /// followed wallet's, which hold one kind of thing.
    var walletHoldingsLensOn: Bool { walletShowsPrivatePlaces }

    /// The switch, one row under the figure (prd §752: a picker sits in the
    /// content). **NO BAND (user, 2026-11-28: "get rid of this bar on
    /// holdings"):** the heads fold their sections themselves.
    func walletHoldingsLensRow() -> some View {
        let fold = HoldingsFold.shared
        return VStack(alignment: .leading, spacing: 0) {
            DSRangeChips(ranges: HoldingsLens.allCases, range: fold.lens, label: \.label, slim: true, reads: true) { picked in
                withAnimation(DS.Motion.standard) { fold.pick(picked) }
            }
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("Holdings by"))
        }
        .walletListRow()
        // A tile that names private money lands on it (prd §1738, §2046).
        .task(id: chrome.walletScrollRequest) {
            guard chrome.walletScrollRequest == ShellChrome.privateAnchor else { return }
            fold.pick(.privately)
            chrome.walletScrollRequest = nil
        }
    }

    /// The box's figure (prd §2046): All is Home's balance, dollar for dollar;
    /// Private and Public are Home's two halves. Nil on an app's pick or a
    /// followed wallet, whose box is its own total.
    var walletHoldingsFigure: Double? {
        guard walletHoldingsLensOn, let shown = portfolioShown else { return nil }
        return switch HoldingsFold.shared.lens {
        case .all: homeBalanceUSD(shown)
        case .privately: homeSides.privateUSD
        case .publicly: homeSides.publicUSD
        }
    }

    /// A balance the last check proved does not match the chain (prd §1569a, §1825).
    static var mismatchWords: String { String(localized: "Doesn't match Ethereum") }

    /// Whole tokens from base units.
    static func wholeUnits(_ units: String, decimals: Int) -> Double {
        NSDecimalNumber(decimal: (Decimal(string: units) ?? 0) / pow(10, decimals)).doubleValue
    }

    /// **EVERYTHING YOU HOLD, BY TOKEN (prd §2015).** What Public and Private
    /// list, regrouped: each public token on each network, what is lent, Round-ups,
    /// and each private place's tokens. Money the total does not count
    /// (being checked, not approved, public on Aztec) is carried uncounted.
    func walletAssetEntries(tokens: [WalletPortfolio.Position],
                            lent: (lend: LendMove, account: String, rows: [AaveLend.Market], roundUps: String?)?) -> [HoldingsAssets.Entry] {
        typealias Entry = HoldingsAssets.Entry
        var out: [Entry] = []
        for group in walletPublicNetworks(tokens: tokens, lent: lent, cap: nil) {
            let network = group.place.name.isEmpty ? String(localized: "Other") : group.place.name
            for (row, usd) in zip(group.rows, group.usds) {
                switch row {
                case .held(let p, let on, _, let amount):
                    let differs = on == "eth-mainnet" && HoldingsCheckStore.shared.mismatched(p)
                    out.append(Entry(symbol: p.symbol, place: network, fact: differs ? Self.mismatchWords : nil,
                                     amount: amount, usd: usd, warns: differs, idle: true))
                case .lent(let m):
                    let units = lent?.lend.lent[LendMove.key(m)] ?? "0"
                    out.append(Entry(symbol: m.symbol, place: network, fact: lent.flatMap { Self.lentRate(m, lend: $0.lend) } ?? m.placeName,
                                     amount: Self.wholeUnits(units, decimals: m.decimals), usd: usd))
                case .roundUps(let units):
                    out.append(Entry(symbol: "USDC", place: String(localized: "Round-ups"), fact: "Aave",
                                     amount: Self.wholeUnits(units, decimals: RoundUpsPot.decimals), usd: usd))
                case .ollaBack(let units, let ready):
                    guard let m = AaveLend.olla else { continue }
                    out.append(Entry(symbol: m.symbol, place: network,
                                     fact: ready ? String(localized: "Ready to claim") : String(localized: "On its way"),
                                     amount: Self.wholeUnits(units, decimals: m.decimals), usd: usd, warns: ready))
                }
            }
        }
        guard walletShowsPrivatePlaces else { return out }
        let privately = String(localized: "Private")
        let pools = PrivateMoneyStore.shared
        for row in pools.rows {
            let state: String = switch row.kind {
            case .held: pools.mismatched ? Self.mismatchWords : privately
            case .waiting: String(localized: "Being checked")
            case .refused: String(localized: "Not approved")
            }
            out.append(Entry(symbol: row.symbol, place: "Privacy Pools", fact: state,
                             amount: Self.wholeUnits(row.amount, decimals: row.decimals),
                             usd: PrivateMoney.rowUSD(row, prices: pools.shownPrices) ?? 0, counted: row.kind == .held,
                             warns: row.kind == .refused || (row.kind == .held && pools.mismatched)))
        }
        for entry in walletFreshWaiting {
            let waiting = walletFreshWords(entry, prices: pools.shownPrices)
            out.append(Entry(symbol: entry.token, place: "Privacy Pools", fact: waiting.state,
                             amount: Self.wholeUnits(waiting.units, decimals: waiting.decimals),
                             usd: waiting.usd ?? 0, counted: false, warns: true))
        }
        for place in homePrivatePlaces {
            switch place.id {
            case Self.homeRailgunPlace:
                let railgun = RailgunHoldings.shared
                for h in railgun.spendableShown {
                    out.append(Entry(symbol: h.symbol, place: place.name, fact: privately,
                                     amount: Self.wholeUnits(h.spendable, decimals: h.decimals),
                                     usd: railgun.usd(h, units: h.spendable) ?? 0))
                }
                for h in railgun.pendingShown {
                    out.append(Entry(symbol: h.symbol, place: place.name, fact: RailgunHoldings.pendingWords(by: railgun.privateBy(h)),
                                     amount: Self.wholeUnits(h.pending, decimals: h.decimals),
                                     usd: railgun.usd(h, units: h.pending) ?? 0))
                }
            case Self.homeAztecPlace where walletShowsAztec:
                let aztec = AztecAccountStore.shared
                for h in aztec.privateHeld {
                    out.append(Entry(symbol: h.name, place: place.name, fact: privately,
                                     amount: h.decimals.map { Self.wholeUnits(h.privateUnits ?? "0", decimals: $0) },
                                     usd: aztec.usd(h, units: h.privateUnits) ?? 0))
                }
                // Gas is spent on fees and goes nowhere else: not an asset.
                for h in aztec.publicHeld where h.kind != .feeJuice {
                    out.append(Entry(symbol: h.name, place: place.name, fact: String(localized: "Public"),
                                     amount: h.decimals.map { Self.wholeUnits(h.publicUnits ?? "0", decimals: $0) },
                                     usd: aztec.usd(h, units: h.publicUnits) ?? 0, counted: false))
                }
                // On its way in; with no gas its claim waits on you (prd §2043).
                for deposit in aztec.arriving {
                    let dry = AztecGas.state == .none
                    out.append(Entry(symbol: deposit.symbol, place: place.name,
                                     fact: dry ? String(localized: "Add gas") : String(localized: "On its way"),
                                     amount: Self.wholeUnits(deposit.amountUnits, decimals: AztecAccountStore.decimals(deposit.symbol)),
                                     usd: aztec.usd(deposit) ?? 0, counted: false, warns: dry))
                }
            case Self.homeTacitPlace:
                let tacit = TacitAccount.shared
                guard let reading = tacit.reading, tacit.countedUSD != nil else { continue }
                if reading.ethAll > 0 {
                    out.append(Entry(symbol: "ETH", place: place.name, fact: privately, amount: reading.ethAll, usd: tacit.usd ?? 0))
                }
                if let tac = reading.privateTACAll, tac > 0 {
                    out.append(Entry(symbol: "TAC", place: place.name, fact: String(localized: "Tacit chain"),
                                     amount: tac, usd: tacit.privateTacUSD ?? 0))
                }
                for a in TacitShield.shared.arriving {
                    out.append(Entry(symbol: "TAC", place: place.name, fact: String(localized: "On its way"),
                                     amount: a.tac, usd: tacit.tacPrice.map { a.tac * $0 } ?? 0, counted: false))
                }
                if TacitOut.shared.isOnItsWay {
                    let tac = Double(TacitOut.shared.units) / 1e8
                    out.append(Entry(symbol: "TAC", place: place.name, fact: String(localized: "On its way"),
                                     amount: tac, usd: tacit.tacPrice.map { tac * $0 } ?? 0, counted: false))
                }
                for coin in reading.defiOthers {
                    let usd = tacit.usd(coin: coin.name, coin.amount)
                    out.append(Entry(symbol: coin.name, place: place.name, fact: privately, amount: coin.amount,
                                     usd: usd ?? 0, counted: usd != nil))
                }
                for position in reading.farmed ?? [] {
                    out.append(Entry(symbol: TacitFarms.name(position.pair), place: place.name, fact: String(localized: "Tacit farm"),
                                     usd: tacit.farmUSD(position) ?? 0))
                }
            default:
                break
            }
        }
        return out
    }

    /// **ALL (prd §2046):** one row per token, biggest first, its line where
    /// it is; a row opens in place to each place, one at a time, the rest
    /// receding; those under $10 fold into one row.
    @ViewBuilder
    func walletAssetRows(_ assets: [HoldingsAssets.Asset], tokens: [WalletPortfolio.Position], mask: String?) -> some View {
        let fold = HoldingsFold.shared
        let at = HoldingsAssets.foldIndex(assets.map(\.worth))
        let smallOpen = fold.openSmall.contains(HoldingsFold.allSmall)
        let shown = at.map { smallOpen ? assets : Array(assets.prefix($0)) } ?? assets
        // What keeps a place out of the figure above is said here too.
        if walletShowsPrivatePlaces {
            walletRestoringRow
            if let status = TacitAccount.shared.status, status.warns {
                walletTacitStatusRow(status, named: true)
            }
        }
        ForEach(shown) { asset in
            walletAssetRow(asset, first: asset.id == shown.first?.id, mask: mask)
            if fold.openAsset == asset.id {
                let position = tokens.first { $0.symbol.caseInsensitiveCompare(asset.symbol) == .orderedSame }
                ForEach(Array(asset.entries.enumerated()), id: \.offset) { _, entry in
                    walletAssetEntryRow(entry, position: position, mask: mask)
                }
            }
        }
        if let at, !smallOpen {
            walletSmallFoldRow(count: assets.count - at, usd: assets[at...].reduce(0) { $0 + $1.usd }, mask: mask) {
                fold.openSmallRows(HoldingsFold.allSmall)
            }
        }
    }

    private func walletAssetRow(_ asset: HoldingsAssets.Asset, first: Bool, mask: String?) -> some View {
        let fold = HoldingsFold.shared
        let open = fold.openAsset == asset.id
        // Dollars, grey while none of it counts yet; how many where nothing
        // is priced.
        let figure = asset.worth > 0 ? mask ?? WalletValue.exactMoney(asset.worth) : asset.amount.map(WalletValue.held)
        return Button {
            DSHaptic.selection()
            withAnimation(DS.Motion.standard) { fold.toggleAsset(asset.id) }
        } label: {
            HStack(alignment: .center, spacing: DSRoomChassis.headGap) {
                AssetMark(name: asset.symbol, size: DS.Mark.row)
                    .frame(width: DSRoomChassis.headGlyph)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: asset.symbol)
                        .dsText(.body17)
                        .fontWeight(.semibold)
                        .foregroundStyle(DS.textPrimary)
                    Text(verbatim: asset.alert ?? asset.places)
                        .dsText(.fact15)
                        .foregroundStyle(asset.alert == nil ? DS.textSecondary : DS.attentionInk)
                }
                .lineLimit(1)
                Spacer(minLength: DS.Space.s2)
                if let figure { walletRowFigure(figure, tone: asset.usd > 0 ? DS.textPrimary : DS.textSecondary) }
            }
            .frame(minHeight: DSFeed.headHeight)
            .padding(.vertical, DS.Space.s1)
            // The list starts as far under the switch as a place's name does.
            .padding(.top, first ? DS.Space.s2 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        // One open at a time; the rest recede (prd §2015).
        .opacity(fold.openAsset != nil && !open ? 0.5 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: [asset.symbol, asset.alert, asset.places, figure].compactMap { $0 }.joined(separator: ". ")))
        .accessibilityValue(open ? Text("Open") : Text("Closed"))
        .walletListRow()
    }

    /// One place an open token sits in: the place, one grey fact, the
    /// dollars. A public token's row opens the token; the rest state.
    @ViewBuilder
    private func walletAssetEntryRow(_ entry: HoldingsAssets.Entry, position: WalletPortfolio.Position?, mask: String?) -> some View {
        let figure = entry.usd > 0 ? mask ?? WalletValue.exactMoney(entry.usd) : entry.amount.map(WalletValue.held)
        let label = HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
            walletLedgerWords(entry.place, fact: entry.fact, factInk: entry.warns ? DS.attentionInk : DS.textSecondary)
            Spacer(minLength: DS.Space.s2)
            if let figure { walletRowFigure(figure, tone: entry.counted ? DS.textPrimary : DS.textSecondary) }
        }
        .padding(.leading, DSRoomChassis.headGlyph + DSRoomChassis.headGap)
        .frame(minHeight: WalletCardStyle.ledgerHead)
        .contentShape(Rectangle())
        let words = Text(verbatim: [entry.place, entry.fact, figure].compactMap { $0 }.joined(separator: ". "))
        if let position, entry.idle {
            Button { walletOpenToken(position) } label: { label }
                .buttonStyle(RowPress())
                .dsHover()
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(words)
                .walletListRow()
        } else {
            label
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(words)
                .walletListRow()
        }
    }

    /// "3 under $10": a place's small rows, or All's, folded into
    /// one line that opens them in place (prd §2015).
    func walletSmallFoldRow(count: Int, usd: Double, mask: String?, open: @escaping () -> Void) -> some View {
        let figure = mask ?? WalletValue.exactMoney(usd)
        return Button {
            DSHaptic.selection()
            withAnimation(DS.Motion.standard) { open() }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                Text("\(count) under $10")
                    .dsText(.body17)
                    .foregroundStyle(DS.textSecondary)
                    .lineLimit(1)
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
        }
    }

    /// **ONE NETWORK OF PUBLIC (prd §2015, amending §1973 item 4's cap):**
    /// its header, its rows over $10 up to the cap, then its small rows
    /// folded into one line that opens them in place.
    @ViewBuilder
    func walletPublicNetworkRows(_ group: PublicNetwork, first: Bool = false,
                                 lent: (lend: LendMove, account: String, rows: [AaveLend.Market], roundUps: String?)?,
                                 mask: String?) -> some View {
        let fold = HoldingsFold.shared
        let at = HoldingsAssets.foldIndex(group.usds)
        let smallOpen = fold.openSmall.contains(group.id)
        let big = Array(group.rows.prefix(min(at ?? group.rows.count, Self.publicNetworkCap)))
        if !group.place.id.isEmpty { walletPlaceHead(group.place, mask: mask, first: first) }
        ForEach(big) { row in walletPublicRow(row, lent: lent, mask: mask) }
        if let at {
            if smallOpen {
                ForEach(Array(group.rows[at...])) { row in walletPublicRow(row, lent: lent, mask: mask) }
            } else {
                walletSmallFoldRow(count: group.rows.count - at, usd: group.usds[at...].reduce(0, +), mask: mask) {
                    fold.openSmallRows(group.id)
                }
            }
        }
    }

    /// A network holds more rows over $10 than it lists: "See all" stands.
    static func publicNetworkCut(_ group: PublicNetwork) -> Bool {
        (HoldingsAssets.foldIndex(group.usds) ?? group.rows.count) > publicNetworkCap
    }
}
