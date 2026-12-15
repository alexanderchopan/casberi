import SwiftUI

/// What Holdings shows and has open (prd §2046). One reading for the page,
/// its box and its rows; none of it is remembered across launches.
@MainActor @Observable
final class HoldingsFold {
    static let shared = HoldingsFold()

    /// All's own small fold.
    static let allSmall = "all"

    private(set) var lens: HoldingsLens = .all
    /// The one place the list is narrowed to, under Private or Public.
    private(set) var place: String?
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
        place = nil
        openAsset = nil
    }

    /// One side, narrowed to one of its places: a block on the map.
    func open(_ side: HoldingsLens, at id: String?) {
        pick(side)
        place = id
    }

    /// The place, or every place again when it is the one picked.
    func pickPlace(_ id: String) { place = place == id ? nil : id }

    /// Opened from outside, Holdings is All: the balance just pressed is the
    /// one it shows. Back from a page under it, it stands as it was.
    func land() {
        #if DEBUG
        if Self.asked != nil { return }
        #endif
        pick(.all)
        place = nil
        openAsset = nil
    }

    func toggleAsset(_ id: String) { openAsset = openAsset == id ? nil : id }

    func openSmallRows(_ id: String) { openSmall.insert(id) }
}

extension FeedScreen {
    /// The lens is your own money's (prd §2015): never an app's pick nor a
    /// followed wallet's, which hold one kind of thing.
    var walletHoldingsLensOn: Bool { walletShowsPrivatePlaces }

    /// The switch, under the figure (prd §752: a picker sits in the
    /// content), in Send's bubbles (owner, 2026-12-14: "making those chips so
    /// its more cohesive"). One of All, Private and Public is always lit.
    /// Under Private and Public the side's places stand as a second row: one
    /// narrows the list to it, again brings the rest back; none where the
    /// side has one place. The figure stays the side's.
    func walletHoldingsLensRow(places: [HomePlace]) -> some View {
        let fold = HoldingsFold.shared
        return VStack(alignment: .leading, spacing: DS.Space.s3) {
            FlowLayout(spacing: DS.Space.s2) {
                ForEach(HoldingsLens.allCases) { lens in
                    DSBubbleChip(words: lens.label, on: fold.lens == lens) { fold.pick(lens) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("Holdings by"))
            if places.count > 1 {
                FlowLayout(spacing: DS.Space.s2) {
                    ForEach(places) { place in
                        DSBubbleChip(words: place.name, mark: Self.placeMark(place.id), on: fold.place == place.id) {
                            fold.pickPlace(place.id)
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text("Places"))
            }
        }
        .padding(.bottom, DS.Space.s3)
        // One gap under every opening (owner, 2026-12-15): the head's own
        // foot and this row's air made it twice the other pages'.
        .padding(.top, DSBubble.gap - DS.Space.s6 - Self.rowAir + 1)
        // The chips share the bubbles' edge, as Home's do.
        .padding(.horizontal, HomeSlipPaper.margin - DSRoomChassis.rowInset)
        .walletListRow()
        // A tile that names private money lands on it (prd §1738, §2046).
        .task(id: chrome.walletScrollRequest) {
            guard chrome.walletScrollRequest == ShellChrome.privateAnchor else { return }
            fold.pick(.privately)
            chrome.walletScrollRequest = nil
        }
    }

    /// The places the list shows: all of them, or the one picked. A pick
    /// that has since emptied narrows nothing.
    static func holdingsShown<P>(_ places: [P], id: (P) -> String) -> [P] {
        guard let picked = HoldingsFold.shared.place, places.contains(where: { id($0) == picked }) else { return places }
        return places.filter { id($0) == picked }
    }

    /// A place's mark, as Send's From draws it: a private place's own, a
    /// network's bundled one, nil where none is bundled.
    static func placeMark(_ id: String) -> String? {
        switch id {
        case homePoolsPlace: "brand-privacy-pools"
        case homeRailgunPlace: "brand-railgun"
        case homeAztecPlace: "brand-aztec"
        case homeTacitPlace: "brand-tacit"
        default: WalletTokenSheet.networkMarks[id].map { "brand-" + $0 }
        }
    }

    /// The network a private place is on, said beside its name as From says
    /// it; a place that is its own network says nothing twice.
    static func placeWord(_ id: String) -> String? {
        id == homePoolsPlace || id == homeRailgunPlace ? YourAccountOp.ethereum.name : nil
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
    /// The check could not run (2026-12-08): grey, as nothing is known wrong.
    static var uncheckedWords: String { String(localized: "Not checked against Ethereum") }

    /// Whole tokens from base units.
    static func wholeUnits(_ units: String, decimals: Int) -> Double {
        NSDecimalNumber(decimal: (Decimal(string: units) ?? 0) / pow(10, decimals)).doubleValue
    }

    /// **EVERYTHING YOU HOLD, BY TOKEN (prd §2015).** What Public and Private
    /// list, regrouped: each public token on each network, what is lent, Round-ups,
    /// and each private place's tokens. Money the total does not count
    /// (being checked, not approved, public on Aztec) is carried uncounted.
    ///
    /// **ONE HOLDING, ONE SET OF WORDS AND ONE DOOR (prd §2048).** Each entry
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
        func add(_ entry: Entry, opens open: (() -> Void)? = nil) {
            var entry = entry
            entry.key = String(out.count)
            entry.privately = inPrivate
            out.append(entry)
            if let open { opens[entry.key] = open }
        }
        for group in walletPublicNetworks(tokens: tokens, lent: lent, cap: nil) {
            let network = group.place.name.isEmpty ? String(localized: "Other") : group.place.name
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
                // On its way in; with no gas its claim waits on you (prd §2043).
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
                // Its ETH states what is held; its verbs are Move's (§1981).
                if reading.ethAll > 0 {
                    add(Entry(symbol: "ETH", place: place.name, amount: reading.ethAll, usd: tacit.usd ?? 0),
                        opens: { walletOpenHolding(walletTacitCoinHolding("ETH", amount: reading.ethAll, usd: tacit.usd, mask: mask)) })
                }
                if let tac = reading.privateTACAll, tac > 0 {
                    add(Entry(symbol: "TAC", place: place.name, fact: Self.tacitEarnedFact(reading),
                              amount: tac, usd: tacit.privateTacUSD ?? 0),
                        opens: { walletOpenHolding(walletTacitTACHolding(tac, mask: mask)) })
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
            default:
                break
            }
        }
        return (out, opens)
    }

    /// **ALL (prd §2046):** one row per token, biggest first, its line where
    /// it is; a row opens in place to each place, by worth, one at a time,
    /// the rest receding; those under $10 fold into one row.
    @ViewBuilder
    func walletAssetRows(tokens: [WalletPortfolio.Position],
                         lent: (lend: LendMove, account: String, rows: [AaveLend.Market], roundUps: String?)?,
                         mask: String?) -> some View {
        let fold = HoldingsFold.shared
        let listed = walletAssetEntries(tokens: tokens, lent: lent, mask: mask)
        let assets = HoldingsAssets.fold(listed.entries)
        let at = HoldingsAssets.foldIndex(assets.map(\.worth))
        let smallOpen = fold.openSmall.contains(HoldingsFold.allSmall)
        let shown = at.map { smallOpen ? assets : Array(assets.prefix($0)) } ?? assets
        // Size is worth (prd §2055); under Hide balances every row is the
        // list's size, since a big row would say what the dots withhold.
        let total = mask == nil ? assets.reduce(0) { $0 + $1.usd } : 0
        // What keeps a place out of the figure above is said here too.
        if walletShowsPrivatePlaces {
            walletRestoringRow
            if let status = TacitAccount.shared.status, status.warns {
                walletTacitStatusRow(status, named: true)
            }
        }
        ForEach(shown) { asset in
            // **IN ONE PLACE, A TOKEN OPENS ITS PAGE (prd §2048):** unfolding
            // drew one line that said the row again.
            let lone = asset.entries.count == 1 ? asset.entries.first.flatMap { listed.opens[$0.key] } : nil
            // One token, one bubble: the rows share it.
            walletAssetRow(asset, mask: mask, rung: HoldingsAssets.rung(worth: asset.usd, of: total), page: lone)
                .walletBubble(asset.id == shown.first?.id ? .head : .line)
            if fold.openAsset == asset.id, lone == nil {
                ForEach(Array(asset.entries.enumerated()), id: \.offset) { _, entry in
                    walletAssetEntryRow(entry, open: listed.opens[entry.key], mask: mask)
                }
                .walletBubble(.line)
            }
        }
        #if DEBUG
        // `-holdingPage "<SYMBOL>@<Place>"` opens that holding's page, no tap.
        .task(id: listed.entries.count) {
            guard !Self.holdingPageProbed, let raw = UserDefaults.standard.string(forKey: "holdingPage") else { return }
            guard let entry = listed.entries.first(where: { "\($0.symbol)@\($0.place)" == raw }), let open = listed.opens[entry.key] else {
                NSLog("[Casberi] holdingPage: none of %@", listed.entries.map { "\($0.symbol)@\($0.place)" }.joined(separator: ", "))
                return
            }
            Self.holdingPageProbed = true
            NSLog("[Casberi] holdingPage: %@", raw)
            open()
        }
        #endif
        if let at, !smallOpen {
            walletSmallFoldRow(count: assets.count - at, usd: assets[at...].reduce(0) { $0 + $1.usd }, mask: mask) {
                fold.openSmallRows(HoldingsFold.allSmall)
            }
            .walletBubble(shown.isEmpty ? .head : .line)
        }
        if !assets.isEmpty { WalletBubbleEnd() }
    }

    /// One token of All. `page`: held in one place, the row opens what that
    /// place's row opens and never unfolds.
    private func walletAssetRow(_ asset: HoldingsAssets.Asset, mask: String?,
                                rung: HoldingsAssets.Rung = .plain,
                                page: (() -> Void)? = nil) -> some View {
        let fold = HoldingsFold.shared
        let open = fold.openAsset == asset.id
        // Dollars, grey while none of it counts yet; how many where nothing
        // is priced.
        let figure = asset.worth > 0 ? mask ?? WalletValue.exactMoney(asset.worth) : asset.amount.map(WalletValue.held)
        return Button {
            if let page {
                page()
            } else {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { fold.toggleAsset(asset.id) }
            }
        } label: {
            HStack(alignment: .center, spacing: DSRoomChassis.headGap) {
                AssetMark(name: asset.symbol, size: DS.Mark.row)
                    .frame(width: DSRoomChassis.headGlyph)
                    .accessibilityHidden(true)
                // **THE NAME AND ITS DOLLARS, AS BIG AS ITS SHARE (prd §2055).**
                // Where it sits is under it, a tap away: beside 40pt type the
                // places had no room. A warning a place would give keeps its
                // amber line (§2046 item 2).
                // Whole, or the dollars under the name: at the largest
                // text the name went to nothing beside its dollars.
                DSLineOrStack {
                    walletLedgerWords(asset.symbol, fact: asset.alert, factInk: DS.attentionInk,
                                      style: Self.holdingsName(rung))
                } figure: {
                    if let figure {
                        walletRowFigure(figure, tone: asset.usd > 0 ? DS.textPrimary : DS.textSecondary,
                                        style: Self.holdingsFigure(rung))
                    }
                }
            }
            .frame(minHeight: Self.holdingsPitch(rung))
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        // One open at a time; the rest recede (prd §2015).
        .opacity(fold.openAsset != nil && !open ? 0.5 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: [asset.symbol, asset.alert, asset.places, figure].compactMap { $0 }.joined(separator: ". ")))
        .accessibilityValue(page != nil ? Text(verbatim: "") : open ? Text("Open") : Text("Closed"))
        .walletListRow()
    }

    /// A rung's type (prd §2055): the name, and the dollars beside it.
    static func holdingsName(_ rung: HoldingsAssets.Rung) -> DSTextStyle {
        switch rung {
        case .hero: .heading40
        case .large: .heading28
        case .medium: .heading20
        case .plain: .body17
        }
    }

    /// The dollars beside it, on the money rungs at the name's size: the
    /// figure keeps its weight as the row grows.
    static func holdingsFigure(_ rung: HoldingsAssets.Rung) -> DSTextStyle {
        switch rung {
        case .hero: .price40
        case .large: .price28
        case .medium: .price20
        case .plain: .price17
        }
    }

    /// A rung's row height: the ledger's, and the room its type needs.
    static func holdingsPitch(_ rung: HoldingsAssets.Rung) -> CGFloat {
        switch rung {
        case .hero: WalletCardStyle.ledgerHead + DS.Space.s6
        case .large: WalletCardStyle.ledgerHead + DS.Space.s3
        case .medium: WalletCardStyle.ledgerHead + DS.Space.s1
        case .plain: WalletCardStyle.ledgerHead
        }
    }

    /// One place an open token sits in: the place, one grey fact, the
    /// dollars. It opens what its row opens under Private or Public (prd
    /// §2048); a row that states and opens nothing there states here.
    @ViewBuilder
    private func walletAssetEntryRow(_ entry: HoldingsAssets.Entry, open: (() -> Void)?, mask: String?) -> some View {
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
        if let open {
            Button { open() } label: { label }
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
        case .lentReading(let m, let usd, let rate):
            walletLentReadingRow(m, usd: usd, rate: rate, mask: mask)
        }
    }

    /// **ONE NETWORK OF PUBLIC (prd §2015, amending §1973 item 4's cap):**
    /// its header, its rows over $10 up to the cap, then its small rows
    /// folded into one line that opens them in place. The network is its own
    /// bubble, as Send's From draws it.
    @ViewBuilder
    func walletPublicNetworkRows(_ group: PublicNetwork,
                                 lent: (lend: LendMove, account: String, rows: [AaveLend.Market], roundUps: String?)?,
                                 mask: String?) -> some View {
        let fold = HoldingsFold.shared
        let at = HoldingsAssets.foldIndex(group.usds)
        let smallOpen = fold.openSmall.contains(group.id)
        let big = Array(group.rows.prefix(min(at ?? group.rows.count, Self.publicNetworkCap)))
        // What no network names stands under no head: its first row opens it.
        let headed = !group.place.id.isEmpty
        if headed { walletPlaceHead(group.place, mask: mask) }
        ForEach(big) { row in
            walletPublicRow(row, lent: lent, mask: mask)
                .walletBubble(headed ? .nested : row.id == big.first?.id ? .head : .line)
        }
        if let at {
            if smallOpen {
                ForEach(Array(group.rows[at...])) { row in
                    walletPublicRow(row, lent: lent, mask: mask).walletBubble(headed ? .nested : .line)
                }
            } else {
                walletSmallFoldRow(count: group.rows.count - at, usd: group.usds[at...].reduce(0, +), mask: mask) {
                    fold.openSmallRows(group.id)
                }
                .walletBubble(headed ? .nested : big.isEmpty ? .head : .line)
            }
        }
        WalletBubbleEnd()
    }

    /// A network holds more rows over $10 than it lists: "See all" stands.
    static func publicNetworkCut(_ group: PublicNetwork) -> Bool {
        (HoldingsAssets.foldIndex(group.usds) ?? group.rows.count) > publicNetworkCap
    }
}
