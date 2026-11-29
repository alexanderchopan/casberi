import SwiftUI

/// What Holdings has folded and which lens it shows (prd §2015). One reading
/// for the page, the band and the rows; only the lens is remembered across
/// launches: a fold is for now.
@MainActor @Observable
final class HoldingsFold {
    static let shared = HoldingsFold()

    static let accounts = "accounts"
    static let publicSection = "public"
    static let privateSection = "private"
    /// The Assets lens's own small fold.
    static let assetsSmall = "assets"

    private(set) var lens: HoldingsLens
    /// The sections folded away on Places.
    private(set) var shut: Set<String> = []
    /// The one asset open on Assets.
    private(set) var openAsset: String?
    /// The places (a network's id, or `assetsSmall`) whose small rows stand open.
    private(set) var openSmall: Set<String> = []

    private init() {
        var lens = UserDefaults.standard.data(forKey: HoldingsLens.defaultsKey)
            .flatMap { String(data: $0, encoding: .utf8) }
            .flatMap(HoldingsLens.init(rawValue:)) ?? .places
        #if DEBUG
        // `-holdingsLens places|assets`: land on a lens with no tap.
        if let asked = UserDefaults.standard.string(forKey: "holdingsLens").flatMap(HoldingsLens.init(rawValue:)) {
            lens = asked
            NSLog("holdingsLens: %@", asked.rawValue)
        }
        #endif
        self.lens = lens
    }

    func pick(_ picked: HoldingsLens) {
        guard picked != lens else { return }
        lens = picked
        DefaultsWrite.set(Data(picked.rawValue.utf8), forKey: HoldingsLens.defaultsKey)
    }

    func toggle(_ section: String) {
        if shut.contains(section) { shut.remove(section) } else { shut.insert(section) }
    }

    /// A band tap: that section alone, or all of them again.
    func solo(_ section: String, of sections: [String]) {
        shut = HoldingsAssets.solo(section, of: sections, shut: shut)
    }

    func toggleAsset(_ id: String) { openAsset = openAsset == id ? nil : id }

    func openSmallRows(_ id: String) { openSmall.insert(id) }
}

extension FeedScreen {
    /// The lens and the band are your own money's (prd §2015): never an
    /// app's pick nor a followed wallet's, which hold one kind of thing.
    var walletHoldingsLensOn: Bool { walletShowsPrivatePlaces }

    /// The band over the switch, one row under the figure (prd §752: a
    /// picker sits in the content).
    func walletHoldingsLensRow(_ segments: [HoldingsBand.Segment]) -> some View {
        let fold = HoldingsFold.shared
        return VStack(alignment: .leading, spacing: 0) {
            if segments.count > 1 { HoldingsBand(segments: segments) }
            DSRangeChips(ranges: HoldingsLens.allCases, range: fold.lens, label: \.label, slim: true, reads: true) { picked in
                withAnimation(DS.Motion.standard) { fold.pick(picked) }
            }
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("Holdings by"))
        }
        .walletListRow()
    }

    /// The band on Places: the sections that stand, each by its dollars.
    func walletPlaceSegments(_ sections: [(id: String, name: String, usd: Double)], mask: String?) -> [HoldingsBand.Segment] {
        let fold = HoldingsFold.shared
        let ids = sections.map(\.id)
        let open = ids.filter { !fold.shut.contains($0) }
        return sections.map { s in
            HoldingsBand.Segment(id: s.id, name: s.name, figure: mask ?? WalletValue.exactMoney(s.usd), usd: s.usd,
                                 lit: open == [s.id] && ids.count > 1, dim: fold.shut.contains(s.id)) {
                fold.solo(s.id, of: ids)
            }
        }
    }

    /// The band on Assets: the biggest six, a tap opening that asset.
    func walletAssetSegments(_ assets: [HoldingsAssets.Asset], mask: String?) -> [HoldingsBand.Segment] {
        let fold = HoldingsFold.shared
        return assets.filter { $0.usd > 0 }.prefix(6).map { a in
            HoldingsBand.Segment(id: a.id, name: a.symbol, figure: mask ?? WalletValue.exactMoney(a.usd), usd: a.usd,
                                 lit: fold.openAsset == a.id, dim: fold.openAsset != nil && fold.openAsset != a.id) {
                fold.toggleAsset(a.id)
            }
        }
    }

    /// Whole tokens from base units.
    static func wholeUnits(_ units: String, decimals: Int) -> Double {
        NSDecimalNumber(decimal: (Decimal(string: units) ?? 0) / pow(10, decimals)).doubleValue
    }

    /// How many of a token beside its name, or nothing where the dollars
    /// already say it ("USDC 248" beside "$248", prd §2015).
    static func heldWords(_ units: String, decimals: Int, unlessDollars usd: Double?) -> String? {
        let whole = wholeUnits(units, decimals: decimals)
        if let usd, HoldingsAssets.repeatsDollars(amount: whole, usd: usd) { return nil }
        return WalletValue.held(whole)
    }

    /// **EVERYTHING YOU HOLD, BY TOKEN (prd §2015).** What Places lists,
    /// regrouped: each public token on each network, what is lent, Round-ups,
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
                case .held(let p, _, _, let amount):
                    out.append(Entry(symbol: p.symbol, place: network, amount: amount, usd: usd))
                case .lent(let m):
                    let units = lent?.lend.lent[LendMove.key(m)] ?? "0"
                    out.append(Entry(symbol: m.symbol, place: m.placeName, fact: m.network,
                                     amount: Self.wholeUnits(units, decimals: m.decimals), usd: usd))
                case .roundUps(let units):
                    out.append(Entry(symbol: "USDC", place: String(localized: "Round-ups"), fact: "Aave",
                                     amount: Self.wholeUnits(units, decimals: RoundUpsPot.decimals), usd: usd))
                case .ollaBack(let units, let ready):
                    guard let m = AaveLend.olla else { continue }
                    out.append(Entry(symbol: m.symbol, place: m.placeName,
                                     fact: ready ? String(localized: "Ready to claim") : String(localized: "On its way"),
                                     amount: Self.wholeUnits(units, decimals: m.decimals), usd: usd))
                }
            }
        }
        guard walletShowsPrivatePlaces else { return out }
        let privately = String(localized: "Private")
        let pools = PrivateMoneyStore.shared
        for row in pools.rows {
            let state: String = switch row.kind {
            case .held: privately
            case .waiting: String(localized: "Being checked")
            case .refused: String(localized: "Not approved")
            }
            out.append(Entry(symbol: row.symbol, place: "Privacy Pools", fact: state,
                             amount: Self.wholeUnits(row.amount, decimals: row.decimals),
                             usd: PrivateMoney.rowUSD(row, prices: pools.shownPrices) ?? 0, counted: row.kind == .held))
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

    /// The assets, with what apps hold for you as one Accounts row among
    /// them by worth.
    func walletAssets(tokens: [WalletPortfolio.Position],
                      lent: (lend: LendMove, account: String, rows: [AaveLend.Market], roundUps: String?)?,
                      apps: [WalletPortfolio.Holder]) -> [HoldingsAssets.Asset] {
        var assets = HoldingsAssets.fold(walletAssetEntries(tokens: tokens, lent: lent))
        if !apps.isEmpty {
            let name = WalletSection.apps.label
            let entries = apps.sorted { $0.usd > $1.usd }.map { HoldingsAssets.Entry(symbol: name, place: $0.label, usd: $0.usd) }
            assets.append(HoldingsAssets.Asset(symbol: name, usd: entries.reduce(0) { $0 + $1.usd }, amount: nil, entries: entries))
            assets.sort { $0.usd > $1.usd }
        }
        return assets
    }

    /// Whether an asset is the Accounts row: only it is named as the section.
    private func isAccounts(_ asset: HoldingsAssets.Asset, hasApps: Bool) -> Bool {
        hasApps && asset.symbol == WalletSection.apps.label && asset.amount == nil
            && asset.entries.allSatisfy { $0.symbol == WalletSection.apps.label }
    }

    /// **ASSETS (prd §2015):** one row per token, biggest first; a row opens
    /// in place to where it sits, one at a time, the rest receding; those
    /// under $10 fold into one row.
    @ViewBuilder
    func walletAssetRows(_ assets: [HoldingsAssets.Asset], tokens: [WalletPortfolio.Position], hasApps: Bool, mask: String?) -> some View {
        let fold = HoldingsFold.shared
        let at = HoldingsAssets.foldIndex(assets.map(\.usd))
        let smallOpen = fold.openSmall.contains(HoldingsFold.assetsSmall)
        let shown = at.map { smallOpen ? assets : Array(assets.prefix($0)) } ?? assets
        ForEach(shown) { asset in
            let accounts = isAccounts(asset, hasApps: hasApps)
            walletAssetRow(asset, accounts: accounts, mask: mask)
            if fold.openAsset == asset.id {
                let position = accounts ? nil : tokens.first { $0.symbol.caseInsensitiveCompare(asset.symbol) == .orderedSame }
                ForEach(Array(asset.entries.enumerated()), id: \.offset) { _, entry in
                    walletAssetEntryRow(entry, accounts: accounts, position: position, mask: mask)
                }
            }
        }
        if let at, !smallOpen {
            walletSmallFoldRow(count: assets.count - at, usd: assets[at...].reduce(0) { $0 + $1.usd }, mask: mask) {
                fold.openSmallRows(HoldingsFold.assetsSmall)
            }
        }
    }

    private func walletAssetRow(_ asset: HoldingsAssets.Asset, accounts: Bool, mask: String?) -> some View {
        let fold = HoldingsFold.shared
        let open = fold.openAsset == asset.id
        let figure = mask ?? WalletValue.exactMoney(asset.usd)
        let held: String? = accounts ? nil : asset.amount.flatMap {
            HoldingsAssets.repeatsDollars(amount: $0, usd: asset.usd) ? nil : WalletValue.held($0)
        }
        let count = asset.entries.count
        let line = count == 1 ? asset.entries[0].place
            : accounts ? String(localized: "\(count) accounts") : String(localized: "\(count) places")
        return Button {
            DSHaptic.selection()
            withAnimation(DS.Motion.standard) { fold.toggleAsset(asset.id) }
        } label: {
            HStack(alignment: .center, spacing: DSRoomChassis.headGap) {
                Group {
                    if accounts {
                        Image(systemName: WalletSection.apps.glyph)
                            .dsGlyph(.body, weight: .regular)
                            .foregroundStyle(DS.brandInk)
                    } else {
                        AssetMark(name: asset.symbol, size: DS.Mark.row)
                    }
                }
                .frame(width: DSRoomChassis.headGlyph)
                .accessibilityHidden(true)
                walletLedgerWords(asset.symbol, held: held, fact: line)
                Spacer(minLength: DS.Space.s2)
                walletFigureOverDay(figure, move: accounts ? nil : walletHoldingMoves[HoldingMoves.key(asset.symbol)])
            }
            .walletTwoLineHead()
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        // One open at a time; the rest recede (prd §2015).
        .opacity(fold.openAsset != nil && !open ? 0.5 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: [asset.symbol, held, line, figure].compactMap { $0 }.joined(separator: ". ")))
        .accessibilityValue(open ? Text("Open") : Text("Closed"))
        .walletListRow()
    }

    /// One place an open asset sits in: the place, one grey fact, how many,
    /// the dollars. A public token's row opens the token; the rest state.
    @ViewBuilder
    private func walletAssetEntryRow(_ entry: HoldingsAssets.Entry, accounts: Bool,
                                     position: WalletPortfolio.Position?, mask: String?) -> some View {
        let figure: String? = !entry.counted && entry.usd <= 0 ? nil : mask ?? WalletValue.exactMoney(entry.usd)
        let held: String? = entry.amount.flatMap {
            HoldingsAssets.repeatsDollars(amount: $0, usd: entry.usd) ? nil : WalletValue.held($0)
        }
        let label = HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
            Text(verbatim: entry.place)
                .dsText(.body17)
                .foregroundStyle(DS.textPrimary)
                .lineLimit(1)
                .layoutPriority(1)
            if let fact = entry.fact {
                Text(verbatim: fact)
                    .dsText(.fact15)
                    .foregroundStyle(DS.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: DS.Space.s2)
            if let held {
                Text(verbatim: held)
                    .dsText(.fact15)
                    .monospacedDigit()
                    .foregroundStyle(DS.textSecondary)
                    .lineLimit(1)
            }
            if let figure {
                walletRowFigure(figure, tone: entry.counted ? DS.textPrimary : DS.textSecondary)
            }
        }
        .padding(.leading, DSRoomChassis.headGlyph + DSRoomChassis.headGap)
        .frame(minHeight: WalletCardStyle.ledgerHead)
        .contentShape(Rectangle())
        let words = Text(verbatim: [entry.place, entry.fact, held, figure].compactMap { $0 }.joined(separator: ". "))
        if accounts {
            Button {
                DSHaptic.selection()
                chrome.walletSection = .apps
            } label: { label }
            .buttonStyle(RowPress())
            .dsHover()
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(words)
            .walletListRow()
        } else if let position, entry.counted, entry.fact == nil {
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

    /// "3 under $10": a place's small rows, or the small assets, folded into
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
        case .held(let token, let network, let usd, let amount):
            walletHeldRow(token, network: network, usd: usd, amount: amount, mask: mask)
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
    func walletPublicNetworkRows(_ group: PublicNetwork,
                                 lent: (lend: LendMove, account: String, rows: [AaveLend.Market], roundUps: String?)?,
                                 mask: String?) -> some View {
        let fold = HoldingsFold.shared
        let at = HoldingsAssets.foldIndex(group.usds)
        let smallOpen = fold.openSmall.contains(group.id)
        let big = Array(group.rows.prefix(min(at ?? group.rows.count, Self.publicNetworkCap)))
        if !group.place.id.isEmpty { walletPlaceHead(group.place, mask: mask) }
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
