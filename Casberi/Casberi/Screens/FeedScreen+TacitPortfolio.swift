import SwiftUI

/// **THE TACIT PORTFOLIO.** What you have with Tacit, in the three places it
/// can be, then what it earned this month. Tacit is one app with several
/// places in it, each with rates and rewards of its own, and nothing else in
/// the wallet is: that is why it has a page and no other place does.
///
/// **IT TELLS, AND THE REST OF THE APP MOVES.** No row of keys stands here:
/// with one, the page read as a second wallet inside the wallet. What can be
/// pressed belongs to the thing it stands on and is found nowhere better:
/// Choose on a place with nothing in it, Claim on what a farm owes you, Make
/// private on public TAC, and money that arrived and waits on you. A token
/// opens its own page, as it does everywhere.
///
/// Its door is a bubble on Home (`homeTacitBubble`), which says what is new.
extension FeedScreen {
    private static var tacitBubble: String { "tacit.portfolio" }

    // MARK: - The door

    /// One bubble with an arrow and no reply: an ask has a button, so a
    /// bubble without one needs nothing from you.
    @ViewBuilder
    var homeTacitBubble: some View {
        if TacitPortfolioSeen.stands {
            let seen = TacitPortfolioSeen.shared
            let words = seen.words
            HomeTold(words: Text(verbatim: words).foregroundStyle(DS.textPrimary), said: words,
                     open: { homeOpen(.tacit, from: Self.tacitBubble) }) {
                BridgeIcon(name: TacitAccount.name, size: DS.Face.row, circular: true)
            }
            .padding(.leading, HomeThread.lead)
            .background { PageRow(id: Self.tacitBubble) }
            .bubbleArrives(0, from: DSBubble.dealt, returns: true)
            .onChange(of: TacitPortfolioSeen.now, initial: true) { seen.settle() }
            .padding(.bottom, HomeThread.gap)
            .homeChatRow()
        }
    }

    // MARK: - The page

    @ViewBuilder
    var tacitPortfolioPage: some View {
        let tacit = TacitAccount.shared
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let asks = homeTacitAsks()
        let places = tacitPlaces(mask: mask, asked: Set(asks.map(\.id)))
        let loose = tacitLoose(mask: mask)
        Section {
            if let total = tacit.countedUSD, total >= 0.01 {
                DSMoneyText(words: mask ?? WalletValue.exactMoney(total), style: .price104)
                    .lineLimit(1).minimumScaleFactor(0.35)
                    .frame(maxHeight: HomeArrivalBalance.tallest)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                    // On the title's own edge, as Home's balance stands.
                    .padding(.horizontal, HomeThread.lead - HomePlaceBand.inset)
                    .homeChatRow()
            }
            // Reading, why it stopped, or how old it is, as its list says it.
            if let status = tacit.status { walletTacitStatusRow(status) }
            ForEach(asks) { ask in
                homeAskRow(ask, later: nil)
                    .padding(.top, HomeThread.gap)
                    .homeChatRow()
            }
            TacitPlaceCards(places: places)
                .padding(.top, HomeThread.gap)
                .homeChatRow()
            ForEach(loose) { place in
                TacitPlaceCards(places: [place])
                    .padding(.top, HomeThread.gap)
                    .homeChatRow()
            }
            if let reading = tacit.reading, TacitStarfish.shared.reading != nil, TacitStarfish.shared.needsReading {
                walletStarfishReadRow(coSigner: reading.coSigner)
            }
            tacitLeaf(mask: mask)
        }
        // Open, it is looked at, and what lands while it stands is too.
        .onChange(of: TacitPortfolioSeen.now, initial: true) { TacitPortfolioSeen.shared.look() }
    }

    /// Starfish, the Tide Pool and the farms, the same three in the same
    /// order whatever is in them, so nothing moves as they fill.
    private func tacitPlaces(mask: String?, asked: Set<String>) -> [TacitPlace] {
        let tacit = TacitAccount.shared, starfish = TacitStarfish.shared, tide = TacitTide.shared
        let sum: ([Double?]) -> String? = { all in
            let known = all.compactMap { $0 }
            return known.isEmpty ? nil : mask ?? WalletValue.exactMoney(known.reduce(0, +))
        }
        let choose = String(localized: "Choose")
        let toEarn: (String) -> Void = { [chrome] rows in
            chrome.earnOnly = rows
            MoveGrow.shared.open(.earn, chrome, start: nil)
        }
        let read: () -> Void = {
            guard let me = tacit.reading?.coSigner else { return }
            Task { await starfish.read(coSigner: me) }
        }
        var out: [TacitPlace] = []

        // Starfish. Something on its way is said on its card, or an empty
        // card would read as money lost.
        let coming = !DemoMode.isActive || starfish.shows
            ? starfish.moves.first { starfish.shown($0) && !asked.contains("starfish:" + $0.id) }.map(starfish.line) : nil
        if starfish.held.isEmpty {
            let unread = starfish.reading == nil && !DemoMode.isActive
            let busy = starfish.isBusy || tacit.isBusy
            out.append(.init(id: "starfish", name: "Starfish",
                             fact: coming ?? (unread ? starfish.row.warns ? starfish.row.name : starfish.row.fact : String(localized: "Hold, send and swap")),
                             marks: TacitStarfish.order,
                             key: unread ? busy ? nil : .init(word: String(localized: "Read"), act: read)
                                 // Its own page and not Earn's: Earn lists only
                                 // what pays interest, and it takes more.
                                 : YourAccountKey.address == nil && !starfish.shows ? nil : .init(word: choose, act: { [chrome] in
                                 chrome.moveStarfish = "ETH"
                                 chrome.moveTray = true
                             })))
        } else {
            let items = starfish.held.sorted { (starfish.usd($0) ?? 0) > (starfish.usd($1) ?? 0) }.map { coin in
                let holding = walletStarfishHolding(coin, mask: mask)
                let earned = coin.earned.flatMap { $0 >= 0.0001 ? String(localized: "Earned \(TacitStarfish.amountText($0, coin.symbol))") : nil }
                return TacitPlace.Item(id: coin.symbol, name: coin.symbol,
                                       fact: [starfish.rateWords(coin.symbol), mask == nil ? earned : nil].compactMap { $0 }.joined(separator: " · ").nilIfEmpty,
                                       figure: mask ?? starfish.usd(coin).map { WalletValue.exactMoney($0) } ?? holding.amount,
                                       open: { walletOpenHolding(holding) })
            }
            out.append(.init(id: "starfish", name: "Starfish", fact: coming, figure: sum(starfish.held.map(starfish.usd)),
                             marks: items.map(\.name), items: items))
        }

        // The Tide Pool.
        let filling = tide.shownMoves.first { !asked.contains("tide:" + $0.id) }.map(tide.line)
        if tide.held.isEmpty {
            // Starfish's read reads it too, so that card's key is the one
            // while neither has been read: never "nothing here" for what
            // nobody has looked at.
            let unread = tide.reading == nil && !DemoMode.isActive
            let key: TacitPlace.Key? = unread
                ? starfish.reading == nil || starfish.isBusy || tacit.isBusy ? nil : .init(word: String(localized: "Read"), act: read)
                : YourAccountKey.address == nil && !tide.shows ? nil : .init(word: choose, act: { toEarn("earn|tide|") })
            out.append(.init(id: "tide", name: "Tide Pool", fact: filling ?? (unread ? String(localized: "Not read yet") : String(localized: "Earn swap fees")),
                             marks: ["TAC", "ETH"], key: key))
        } else {
            let items = tide.held.map { share in
                let holding = walletTideHolding(share, mask: mask)
                return TacitPlace.Item(id: "\(share.slot)", name: share.name,
                                       figure: mask ?? tide.usd(share).map { WalletValue.exactMoney($0) } ?? TacitStarfish.amountText(share.eth, "ETH"),
                                       open: { walletOpenHolding(holding) })
            }
            out.append(.init(id: "tide", name: "Tide Pool", fact: filling, figure: sum(tide.held.map(tide.usd)),
                             marks: tide.held.count == 1 ? Self.tacitPair(tide.held[0].name) : Self.tacitMarks(tide.held.map(\.name)),
                             items: items))
        }

        // The farms. With none of yours and none paying, there is no farm.
        let positions = tacit.reading?.farmed ?? []
        if positions.isEmpty {
            let paying = tacit.farms.map { TacitFarms.offered($0, depositing: true, mine: []) } ?? []
            if let ends = paying.compactMap(\.endsAt).max() {
                out.append(.init(id: "farm", name: String(localized: "Farm"),
                                 fact: String(localized: "Earn TAC to \(ends.formatted(.dateTime.month(.abbreviated).day()))"),
                                 marks: ["TAC"], key: .init(word: choose, act: { toEarn(TacitFarmJoin.row("")) })))
            }
        } else {
            let items = positions.map { position in
                let holding = walletTacitFarmHolding(position, mask: mask)
                return TacitPlace.Item(id: position.lpAsset, name: TacitFarms.name(position.pair),
                                       fact: tacit.farmAsks.first { $0.lpAsset == position.lpAsset }.map(TacitFarms.askLine),
                                       figure: (tacit.isCurrent ? tacit.farmUSD(position) : nil).map { mask ?? WalletValue.exactMoney($0) },
                                       open: { walletOpenHolding(holding) })
            }
            out.append(.init(id: "farm", name: positions.count == 1 ? String(localized: "Farm") : String(localized: "Farms"),
                             fact: positions.count == 1 ? items[0].fact : nil,
                             figure: tacit.isCurrent ? sum(positions.map(tacit.farmUSD)) : nil, marks: ["TAC"], items: items))
        }
        return out
    }

    /// "TAC/ETH" as its two tokens.
    private static func tacitPair(_ name: String) -> [String] { name.split(separator: "/").map(String.init) }
    private static func tacitMarks(_ names: [String]) -> [String] {
        var seen: Set<String> = []
        return names.flatMap(tacitPair).filter { seen.insert($0).inserted }
    }

    /// What is Tacit's and in none of the three: private tokens that moved to
    /// Starfish would earn and swap there, counted in the figure over them,
    /// and TAC anyone can see, which is not, since it is not in Tacit.
    private func tacitLoose(mask: String?) -> [TacitPlace] {
        let tacit = TacitAccount.shared
        guard let r = tacit.reading else { return [] }
        let signs = YourAccountKey.address != nil || TacitStarfish.shared.shows
        let worth: (String, Double?) -> String = { amount, usd in
            [amount, tacit.isCurrent ? usd.map { mask ?? WalletValue.exactMoney($0) } : nil].compactMap { $0 }.joined(separator: " · ")
        }
        var out: [TacitPlace] = []
        if let tac = r.privateTACAll, tac >= 0.0001 {
            let holding = walletTacitTACHolding(tac, mask: mask)
            out.append(.init(id: "tac", name: String(localized: "Private TAC"),
                             fact: worth(mask == nil ? "\(TacitAccountRows.amount(tac)) TAC" : "TAC", tacit.privateTacUSD), marks: ["TAC"],
                             open: { walletOpenHolding(holding) },
                             key: signs ? .init(word: String(localized: "Move"), said: String(localized: "Move to Starfish"), act: { walletDo(.starfishMove) }) : nil))
        }
        let coins = (r.ethAll > 0 ? [("ETH", r.ethAll, tacit.usd)] : [])
            + r.defiOthers.map { ($0.name, $0.amount, tacit.usd(coin: $0.name, $0.amount)) }
        for (symbol, amount, usd) in coins {
            let holding = walletTacitCoinHolding(symbol, amount: amount, usd: usd, mask: mask)
            out.append(.init(id: "coin." + symbol, name: String(localized: "Private \(symbol)"),
                             figure: mask ?? holding.figure, marks: [symbol], open: { walletOpenHolding(holding) }))
        }
        // Only your Casberi account's: what your co-signer's own wallet holds
        // is that wallet's to move.
        if let tac = r.accountTAC, tac >= 0.0001 {
            out.append(.init(id: "public", name: String(localized: "Public TAC"),
                             fact: worth(mask == nil ? "\(TacitAccountRows.amount(tac)) TAC" : "TAC", tacit.tacPrice.map { tac * $0 }), marks: ["TAC"],
                             key: signs ? .init(word: String(localized: "Make private"), act: { [chrome] in
                                 chrome.moveStarfish = "TAC"
                                 chrome.moveTray = true
                             }) : nil))
        }
        return out
    }

    // MARK: - What it earned

    /// This month's leaf, as Home's is: what Tacit earned you, then which
    /// place did, and what a farm owes you with its key. It is not drawn while
    /// there is nothing to say.
    @ViewBuilder
    private func tacitLeaf(mask: String?) -> some View {
        let tacit = TacitAccount.shared, out = TacitFarmOut.shared
        let usd = Earned.shared.usd(at: TacitAccount.name)
        let parts = Earned.shared.tacitParts()
        let owed = (tacit.reading?.farmed ?? []).filter { $0.pendingTAC >= 0.0001 }
        if usd > 0 || !owed.isEmpty {
            let month = Date.now.formatted(.dateTime.month(.wide))
            TacitEarnedLeaf(title: usd > 0 ? String(localized: "Earned in \(month)") : String(localized: "To claim"),
                            figure: usd > 0 ? mask ?? LendMove.usd(usd) : nil) {
                ForEach(owed) { position in
                    let claiming = out.inFlight && out.lpAsset == position.lpAsset
                    let amount = "\(TacitAccountRows.amount(position.pendingTAC)) TAC"
                    TacitPlaceLine(place: .init(id: position.lpAsset,
                                                name: owed.count == 1 ? String(localized: "Farm") : TacitFarms.name(position.pair),
                                                fact: claiming ? String(localized: "Claiming…")
                                                    : mask == nil ? String(localized: "\(amount) to claim") : String(localized: "TAC to claim"),
                                                marks: ["TAC"],
                                                key: out.inFlight ? nil : .init(word: String(localized: "Claim"), act: { [chrome] in
                                                    chrome.moveTacitClaim = true
                                                    chrome.moveTacitFarm = position.lpAsset
                                                    chrome.moveTray = true
                                                })))
                }
                // Claimed already, the farm still earned what it did.
                if owed.isEmpty, let farm = parts["farm"], farm >= 0.005 {
                    tacitEarnedLine(String(localized: "Farm"), farm, marks: ["TAC"], mask: mask)
                }
                if let starfish = parts["starfish"], starfish >= 0.005 {
                    tacitEarnedLine("Starfish", starfish, marks: TacitStarfish.shared.held.map(\.symbol), mask: mask)
                }
                if let tac = parts["tac"], tac >= 0.005 {
                    tacitEarnedLine(String(localized: "Private TAC"), tac, marks: ["TAC"], mask: mask)
                }
            }
            .padding(.top, HomeThread.gap * 2)
            .homeChatRow()
        }
    }

    private func tacitEarnedLine(_ name: String, _ usd: Double, marks: [String], mask: String?) -> some View {
        HomeHoldingLine(name: name, figure: mask ?? LendMove.usd(usd), figureAs: .heavy, act: nil) { TacitMarks(marks: marks) }
    }
}

/// One place on the page: its line, what opens under it, and its key.
struct TacitPlace: Identifiable {
    struct Item: Identifiable {
        let id: String
        let name: String
        var fact: String? = nil
        var figure: String? = nil
        let open: () -> Void
    }
    struct Key {
        let word: String
        /// Said aloud, where the key has room for less.
        var said: String? = nil
        let act: () -> Void
    }
    let id: String
    let name: String
    var fact: String? = nil
    var figure: String? = nil
    var marks: [String] = []
    /// What it holds. Several open in place under its name; one alone, whose
    /// name the card does not say, does too.
    var items: [Item] = []
    /// What a tap on the line opens, where it is a token itself.
    var open: (() -> Void)? = nil
    var key: Key? = nil
}

/// Home's cards, one behind another, each opening in place.
private struct TacitPlaceCards: View {
    let places: [TacitPlace]
    @State private var open: String?
    /// As far apart as Home's own cards at rest, whose last runs on a little.
    private static var stack: HomeStack {
        var stack = HomeStack(run: 0.25)
        stack.tall = HomeHoldingPitch.tallest
        return stack
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(places.enumerated()), id: \.element.id) { n, place in
                let opens = !place.items.isEmpty
                HomePlaceCard(band: HomePlaceBand.rest, open: opens && open == place.id, last: n == places.count - 1, shades: n > 0) {
                    TacitPlaceLine(place: place, state: opens ? open == place.id : nil,
                                   act: opens ? { withAnimation(DS.Motion.standard) { open = open == place.id ? nil : place.id } } : place.open)
                        // The last card runs on past its line, which stands in its middle.
                        .offset(y: n == places.count - 1 && open != place.id ? HomePlaceBand.run / 2 : 0)
                } rows: {
                    ForEach(place.items) { item in
                        HomeHoldingLine(name: item.name, fact: item.fact, figure: item.figure, act: item.open) { TacitMarks(marks: [item.name]) }
                    }
                }
                .zIndex(Double(n))
            }
        }
        .environment(\.homeStack, places.count > 1 ? Self.stack : HomeStack())
    }
}

/// A place's line, with its key after it. The line and the key are two
/// buttons: the line opens what it names, the key does the one thing.
private struct TacitPlaceLine: View {
    let place: TacitPlace
    var state: Bool? = nil
    var act: (() -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let key = place.key {
            let line = HomeHoldingLine(name: place.name, fact: place.fact, figure: place.figure, state: state, act: act) { TacitMarks(marks: place.marks) }
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    line
                    button(key).padding(.leading, DS.Mark.row + DS.Space.s4)
                }
            } else {
                HStack(spacing: DS.Space.s2) { line; button(key) }
            }
        } else {
            HomeHoldingLine(name: place.name, fact: place.fact, figure: place.figure, state: state, act: act) { TacitMarks(marks: place.marks) }
        }
    }

    private func button(_ key: TacitPlace.Key) -> some View {
        Button {
            DSHaptic.selection()
            key.act()
        } label: {
            DSCardKey(word: key.word)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressKeyInside())
        .fixedSize()
        .accessibilityLabel(Text(verbatim: "\(key.said ?? key.word), \(place.name)"))
    }
}

/// The tokens in a place, in the room of one mark; a pair's name is its two.
private struct TacitMarks: View {
    let marks: [String]
    private var tokens: [String] {
        var seen: Set<String> = []
        return marks.flatMap { $0.split(separator: "/").map(String.init) }.filter { seen.insert($0).inserted }
    }

    var body: some View {
        DSMarkCluster(marks: tokens) { name, side in AssetMark(name: name, size: side) }
    }
}

/// A month of a calendar, its name and what it came to over its rows.
private struct TacitEarnedLeaf<Rows: View>: View {
    let title: String
    let figure: String?
    @ViewBuilder let rows: Rows

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DSBubble.radius, style: .continuous)
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                Text(verbatim: title).dsText(.heading20).fontWeight(.medium).foregroundStyle(DS.textPrimary)
                if let figure {
                    DSMoneyText(words: figure, style: .price40).foregroundStyle(DS.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, HomeLeafShape.head)
            .padding(.bottom, DS.Space.s1)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            rows
        }
        .padding(.horizontal, DS.Space.s4)
        .padding(.vertical, DS.Space.s2)
        .background {
            shape.fill(HomeSlipPaper.fill)
                .overlay(alignment: .top) { HomeLeafHoles() }
                .cardEdge(shape)
        }
        .background { HomeLeafUnder() }
        .overlay(alignment: .top) { HomeLeafRings().offset(y: -HomeLeafShape.rise) }
        .padding(.top, HomeLeafShape.rise)
        .padding(.bottom, HomeLeafShape.foot)
    }
}
