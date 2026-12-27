import SwiftUI

/// **PRIVATE, IN HOLDINGS.** Holdings only SHOWS what is
/// private: each place Home lists, in Home's order, its name and its total,
/// and every token it holds under it. No verb here: the acts are Move's, and
/// a row opens its holding's page.
extension FeedScreen {

    /// One line while a new phone rebuilds it: never a spinner
    /// page, gone when done.
    @ViewBuilder
    var walletRestoringRow: some View {
        if PrivateMoneyStore.shared.restoring {
            Text("Restoring Privacy Pools")
                .dsText(.subhead15)
                .foregroundStyle(DS.textSecondary)
                .padding(.leading, DSRoomChassis.headGlyph + DSRoomChassis.headGap)
                .frame(maxWidth: .infinity, alignment: .leading)
                .walletListRow()
                .transition(.opacity)
        }
    }

    /// What Private reads while it shows: the notes, their prices and yield,
    /// Railgun, and what a new phone has to find again. Holdings starts it,
    /// whichever view it shows.
    func walletPrivateRefresh() async {
        let store = PrivateMoneyStore.shared
        await store.refresh()
        await store.readPrices()
        await store.readYield()
        await RailgunHoldings.shared.refresh()
        // A new phone finds its private money again here (every
        // build now): each root's notes from the pool, its fresh
        // addresses walked back. Once per root; the line says so meanwhile.
        // Every root's notes again on a cadence, and what was sent and not
        // seen asked about (the review of 2026-10-26, finding 2).
        await PrivateWatch.findNotes(context: modelContext)
        await FreshReceive.shared.restore()
        // What a fresh address was paid moves in from here too:
        // its row appears as "moving in".
        await FreshReceive.shared.check(context: modelContext)
        // `-claimLinkSample eth|usdc` (DEBUG): a waiting link booked on this
        // phone's root, nothing sent, and its sheet raised (Copy, Share, Print).
        #if DEBUG
        if !Self.claimLinkProbed, let kind = UserDefaults.standard.string(forKey: "claimLinkSample"), !kind.isEmpty {
            Self.claimLinkProbed = true
            if let id = ClaimLinks.shared.sample(usdc: kind == "usdc"), let link = ClaimLinks.shared.links.first(where: { $0.id == id }) {
                feedSheet = .claimLink(link.id)
            }
        }
        #endif
        // Your claim links: waiting, claimed or taken back (claim-links spec).
        await ClaimLinks.shared.look()
        // A note waiting on the ASP is asked again while the section shows
        // (the store spaces the asks 20 s).
        while PrivateMoney.anyWaiting(store.notes), !Task.isCancelled {
            try? await Task.sleep(for: .seconds(20))
            await store.refresh()
        }
    }

    /// Nothing stands under this place's name.
    func walletPrivatePlaceEmpty(_ place: HomePlace, rows: [PrivateMoney.Row]) -> Bool {
        switch place.id {
        case Self.homePoolsPlace:
            return rows.isEmpty && walletFreshWaiting.isEmpty && ClaimLinks.shared.waiting.isEmpty
        case Self.homeRailgunPlace:
            return RailgunHoldings.shared.spendableShown.isEmpty && RailgunHoldings.shared.pendingShown.isEmpty
        case Self.homeAztecPlace:
            let store = AztecAccountStore.shared
            return !walletShowsAztec || (store.privateHeld.isEmpty && store.nftsHeld.isEmpty && store.arriving.isEmpty
                && store.publicHeld.isEmpty && !store.shown.used)
        default:
            return false
        }
    }

    /// The rows under one private place's header.
    @ViewBuilder
    func walletPrivateGroupRows(_ place: HomePlace, rows: [PrivateMoney.Row], mask: String?) -> some View {
        let store = PrivateMoneyStore.shared
        switch place.id {
        case Self.homePoolsPlace:
            ForEach(rows) { row in
                walletPrivateRow(row, mask: mask, prices: store.shownPrices)
            }
            // What arrived at a one-time address and has not moved in:
            // never invisible. Its addresses are Privacy Pools'.
            walletFreshWaitingRows(mask: mask, prices: store.shownPrices)
            // Your links nobody has claimed: still yours, sent out of here.
            walletClaimLinkRows(mask: mask, prices: store.shownPrices)
        case Self.homeRailgunPlace:
            // Railgun's tokens: spendable first, then what
            // Railgun's screening has yet to list.
            walletRailgunRows(mask: mask)
        case Self.homeAztecPlace:
            walletAztecRows
            // Its gas and anything it holds in the open stand with the place
            // they serve, each line saying which.
            walletAztecPublicRows
        case Self.homeTacitPlace:
            walletTacitRow(mask: mask)
        default:
            EmptyView()
        }
    }

    /// Private money is yours alone: Yours and All, never a followed wallet
    /// or an app's pick.
    var walletShowsPrivatePlaces: Bool {
        selectedSeat == nil && !walletOnFollowing && (selectedWallet.map(YourAccountDemo.isYours) ?? true)
    }

    /// **WAITING AT A ONE-TIME ADDRESS (a tester, 2026-11-13,
    /// who paid a private address 1,000 USDC and saw no balance anywhere:
    /// "panik").** Money that arrived at a fresh address and has not moved in
    /// showed only under Receive's address. It stands here too: the token,
    /// its state in amber, the amount grey because the total does not count
    /// it yet. A tap opens Receive, where the move is made.
    var walletFreshWaiting: [FreshAddress.Entry] {
        #if DEBUG
        // `-freshWaitingSample YES`: the two rows over the demo, which makes
        // no address and so could never draw them.
        if UserDefaults.standard.bool(forKey: "freshWaitingSample") {
            return [FreshAddress.Entry(index: 1, address: "0x0000000000000000000000000000000000000d58", made: .now,
                                       state: .needsGas(amount: "1000000000"), chainId: 1, symbol: "USDC"),
                    FreshAddress.Entry(index: 2, address: "0x0000000000000000000000000000000000000d59", made: .now,
                                       state: .failed(amount: "10000000000000000"), chainId: 1)]
        }
        #endif
        guard !DemoMode.isActive, let network = PrivacyNetwork.current(debugAsks: PrivateMove.debugNetwork) else { return [] }
        return FreshAddress.waiting(FreshReceive.shared.entries, on: network.chainId)
    }

    @ViewBuilder
    func walletFreshWaitingRows(mask: String?, prices: [String: Double]) -> some View {
        ForEach(walletFreshWaiting) { entry in
            walletFreshWaitingRow(entry, mask: mask, prices: prices)
        }
    }

    /// What waits at a one-time address: how much, why, and its dollars.
    func walletFreshWords(_ entry: FreshAddress.Entry, prices: [String: Double])
        -> (units: String, decimals: Int, state: String, usd: Double?) {
        let symbol = entry.token
        let decimals = FreshTx.railgunToken(symbol: symbol)?.decimals ?? (symbol == "USDC" ? 6 : 18)
        let (amount, state): (String, String) = switch entry.state {
        case .needsGas(let amount): (amount, String(localized: "Needs a little private ETH"))
        case .failed(let amount): (amount, String(localized: "Not moved yet"))
        default: ("0", "")
        }
        let usd = prices[symbol.lowercased()].map { Self.wholeUnits(amount, decimals: decimals) * $0 }
        return (amount, decimals, state, usd)
    }

    private func walletFreshWaitingRow(_ entry: FreshAddress.Entry, mask: String?, prices: [String: Double]) -> some View {
        let symbol = entry.token
        let (amount, decimals, state, usd) = walletFreshWords(entry, prices: prices)
        let figure = mask ?? usd.map(WalletValue.exactMoney) ?? PrivateMoney.figure(amount, decimals: decimals, symbol: symbol)
        return Button {
            DSHaptic.selection()
            // Receive, where every address money reached has its Status line
            // (The pinned address is every live one now).
            MoveMenu.pick(.receive, chrome)
        } label: {
            HStack(alignment: .center, spacing: DSRoomChassis.headGap) {
                Image(systemName: "clock")
                    .dsGlyph(.body, weight: .regular)
                    .foregroundStyle(DS.attention)
                    .frame(width: DSRoomChassis.headGlyph)
                    .accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline, spacing: DSRoomChassis.headGap) {
                    walletLedgerWords(symbol, fact: state, factInk: DS.attentionInk)
                    Spacer(minLength: DS.Space.s2)
                    walletRowFigure(figure, tone: DS.textSecondary)
                }
            }
            .frame(minHeight: WalletCardStyle.ledgerHead)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: [symbol, state, figure].joined(separator: ". ")))
        .accessibilityHint(Text("Opens the address it is waiting at"))
        .walletListRow()
    }

    /// **RAILGUN'S TOKENS IN THE PRIVATE BLOCK (4 and 5,
    /// Railgun rows).** Network · fact · place, the place last and no inline mark:
    /// "DAI — Ethereum · Railgun", the dollars trailing (the amount
    /// where Casberi has no price). What Railgun's screening has not yet
    /// listed reads "Private in about an hour", grey, behind a clock: a
    /// state, nobody waiting on you, never amber (item 5). A tap opens Send
    /// from it, which takes it back to your account.
    @ViewBuilder
    func walletRailgunRows(mask: String?) -> some View {
        let store = RailgunHoldings.shared
        ForEach(store.spendableShown) { h in
            walletRailgunRow(h, units: h.spendable, line: nil, pending: false, mask: mask)
        }
        ForEach(store.pendingShown) { h in
            let waiting = store.waitingUnits(h)
            if waiting != "0" {
                walletRailgunRow(h, units: waiting, line: store.pendingWords(h), pending: true, mask: mask)
            }
            // Refused by Railgun's screening (2026-12-11): red, as Privacy
            // Pools' refusal, and its steps offer Take it back.
            let refused = store.blockedUnits(h)
            if refused != "0" {
                walletRailgunRow(h, units: refused, line: String(localized: "Not approved"), pending: true, refused: true, mask: mask)
            }
        }
    }

    /// Your Tacit account in Holdings › Private: a row for its private ETH
    /// and one for its private TAC on the Tacit chain, each the door to its
    /// page. An account holding only TAC had no row and so no door here
    /// (user, 2026-11-24: "we don't have a way for someone to get to their
    /// tacit page").
    @ViewBuilder
    func walletTacitRow(mask: String?) -> some View {
        let tacit = TacitAccount.shared
        // Reading, why it could not, what it missed, or how old it is: never
        // an empty place, never an old figure passed off as today's.
        // A tap on a warning or a date reads again.
        if let status = tacit.status {
            walletTacitStatusRow(status)
        }
        // Dollars only while the reading counts (three days, `countedUSD`):
        // past it the amounts stand, dated, and the totals leave them out.
        let priced: (Double?) -> Double? = { tacit.isCurrent ? $0 : nil }
        if let reading = tacit.reading, tacit.isMine {
            // Dollars where there is a price, else how many.
            if reading.ethAll > 0 {
                walletTacitToken("ETH", tacit: reading.ethAll, usd: priced(tacit.usd), fact: nil,
                                 holding: walletTacitCoinHolding("ETH", amount: reading.ethAll, usd: tacit.usd, mask: mask), mask: mask)
            }
            // **ON ITS WAY, AS RAILGUN'S AND AZTEC'S:** a deposit
            // handed and not yet taken, and TAC going back to public or to
            // another Tacit account, each a grey row behind a clock whose tap
            // opens its steps; a state, nobody waiting on you, never amber.
            ForEach(TacitShield.shared.arriving) { a in
                let usd = tacit.tacPrice.map { a.tac * $0 }
                walletTacitWaitingRow(OnItsWay.tacitIn(id: a.id, title: "\(TacitAccountRows.amount(a.tac)) TAC", usd: usd),
                                      line: String(localized: "On its way"),
                                      figure: usd.map { mask ?? WalletValue.exactMoney($0) })
            }
            let out = TacitOut.shared
            // Only once Tacit has it: this row stood from the
            // signature on, over a send that never left.
            if out.isOnItsWay {
                let tac = Double(out.units) / 1e8
                let usd = tacit.tacPrice.map { tac * $0 }
                walletTacitWaitingRow(OnItsWay.tacitOut(id: "now", title: "\(TacitAccountRows.amount(tac)) TAC", usd: usd,
                                                        collecting: out.step == .collecting, paid: out.payTo != nil),
                                      line: out.waitsOnBlock ? String(localized: "Waiting for Tacit's next block")
                                          : out.payTo == nil ? String(localized: "Going back to public")
                                          : String(localized: "Being sent privately"),
                                      figure: usd.map { mask ?? WalletValue.exactMoney($0) })
            }
            // **HANDED BEFORE, STILL ON ITS WAY (2026-12-17):** a take-out the
            // app was closed over, until it lands and is paid out; one Tacit
            // left owed says so, and its tap opens Send, whose foot is Claim.
            ForEach(out.leftBehind) { l in
                let usd = tacit.tacPrice.map { l.tac * $0 }
                let figure = usd.map { mask ?? WalletValue.exactMoney($0) }
                if out.claimable(l) {
                    walletTacitClaimRow(l, figure: figure)
                } else {
                    walletTacitWaitingRow(OnItsWay.tacitOut(id: l.id, title: "\(TacitAccountRows.amount(l.tac)) TAC", usd: usd,
                                                            collecting: l.landed, paid: !l.yours),
                                          line: l.landed ? String(localized: "Tacit is paying it out")
                                              : Date.now.timeIntervalSince(l.at) > TacitOut.slowBlock ? String(localized: "Waiting for Tacit's next block")
                                              : l.yours ? String(localized: "Going back to public") : String(localized: "Being sent privately"),
                                          figure: figure)
                }
            }
            if let tac = reading.privateTACAll, tac > 0 {
                // What the chain's fees added since the first reading that knew
                // the rate (user, 2026-11-24: "should we show rewards too a
                // user is earning?"), on the row since its page went.
                let fact = Self.tacitEarnedFact(reading)
                // **ITS PAGE, AS RAILGUN'S (user, 2026-11-26: "when i press the
                // tac token in my private tac balance in holdings nothing
                // happens").** Send on it opens Tacit's Send in Move: back to
                // public, or to another Tacit account.
                walletTacitToken("TAC", tacit: tac, usd: priced(tacit.privateTacUSD), fact: fact,
                                 holding: walletTacitTACHolding(tac, mask: mask), mask: mask)
            }
            // **WHAT A FARM PAID BACK:** every other coin the DeFi
            // pool holds for you, its amount, dollars only for Tacit's USD.
            ForEach(reading.defiOthers) { coin in
                walletTacitToken(coin.name, tacit: coin.amount, usd: priced(tacit.usd(coin: coin.name, coin.amount)), fact: nil,
                                 holding: walletTacitCoinHolding(coin.name, amount: coin.amount,
                                                                 usd: tacit.usd(coin: coin.name, coin.amount), mask: mask), mask: mask)
            }
            // **YOUR FARMS:** each position its pair, with the TAC
            // it has earned and not claimed; its worth counts in Private. Its
            // page has Withdraw, Earn's; joining is on Tacit's site.
            ForEach(reading.farmed ?? []) { position in
                let figure = priced(tacit.farmUSD(position)).map { mask ?? WalletValue.exactMoney($0) }
                walletTacitLine(TacitFarms.name(position.pair), held: nil, fact: Self.tacitFarmFact(position), figure: figure,
                                holding: walletTacitFarmHolding(position, mask: mask))
            }
            // **THE TIDE POOL:** each pair you have a share of; its page has
            // Withdraw and Deposit.
            ForEach(TacitTide.shared.held) { share in
                walletTacitLine(share.name, held: TacitStarfish.amountText(share.eth, "ETH"), fact: TacitTide.shared.fact,
                                figure: TacitTide.shared.usd(share).map { mask ?? WalletValue.exactMoney($0) },
                                holding: walletTideHolding(share, mask: mask))
            }
            ForEach(TacitTide.shared.shownMoves) { m in
                let tide = TacitTide.shared
                let figure = m.eth > 0 ? TacitStarfish.amountText(m.eth, "ETH") : nil
                walletTacitWaitingRow(m.kind == .join ? OnItsWay.tacitIn(id: "tide:" + m.id, title: figure ?? "ETH", usd: nil)
                                                      : OnItsWay.tacitOut(id: "tide:" + m.id, title: figure ?? "ETH", usd: nil, collecting: false, paid: false),
                                      line: tide.line(m), figure: figure, symbol: "ETH",
                                      action: tide.canReclaim(m) || tide.canFinish(m) ? { Task { await tide.act(m) } } : nil)
            }
            if let words = TacitTide.shared.workWords {
                Text(verbatim: words).dsText(.label15).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .walletListRow()
            }
            // Starfish, Tacit's second chain: read when you ask, its name the
            // fact, dated once it no longer counts (2026-12-16).
            let starfish = TacitStarfish.shared
            // A token Tacit's first chain also holds is one row above, with
            // both places on its page; the rest are Starfish's alone.
            let tacitHolds = Set((reading.ethAll > 0 ? ["ETH"] : []) + ((reading.privateTACAll ?? 0) > 0 ? ["TAC"] : [])
                                 + reading.defiOthers.map(\.name))
            ForEach(starfish.held.filter { !tacitHolds.contains($0.symbol) }) { coin in
                walletTacitLine(coin.symbol, held: WalletValue.held(coin.amount), fact: starfish.fact(coin),
                                figure: starfish.usd(coin).map { mask ?? WalletValue.exactMoney($0) },
                                holding: walletStarfishHolding(coin, mask: mask))
            }
            if !DemoMode.isActive || TacitStarfish.shared.shows {
                // **A MOVE LANDS ON ITS OWN (2026-12-17):** each add, take-out
                // and send stands until Starfish's leader says it landed, with
                // no read; one Starfish refused offers its way back, and TAC in
                // a box from Tacit offers Finish.
                ForEach(starfish.moves.filter(starfish.shown)) { m in
                    let figure = m.kind == .paidIn ? m.ready.map { TacitStarfish.amountText($0, StarfishReceive.unit(m.symbol)) }
                        : m.kind == .combine ? nil : m.amount > 0 ? "\(TacitAccountRows.amount(m.amount)) \(m.symbol)" : nil
                    let item = m.kind == .add || m.kind == .tacIn || m.kind == .paidIn
                        ? OnItsWay.tacitIn(id: "starfish:" + m.id, title: figure ?? m.symbol, usd: nil)
                        : OnItsWay.tacitOut(id: "starfish:" + m.id, title: figure ?? m.symbol, usd: nil, collecting: false, paid: m.kind == .send || m.kind == .swap)
                    walletTacitWaitingRow(item, line: starfish.reclaiming == m.id ? String(localized: "Getting it back…") : starfish.line(m),
                                          figure: figure, symbol: m.symbol,
                                          action: starfish.canReclaim(m) ? { Task { await starfish.reclaim(m) } }
                                              : starfish.canForce(m) ? { chrome.moveStarfishForce = m.id; chrome.moveTray = true }
                                              : m.kind == .tacIn && m.ready != nil ? { chrome.moveStarfishMove = true; chrome.moveTray = true }
                                              : m.kind == .paidIn ? { chrome.moveStarfishReceive = m.symbol; chrome.moveTray = true } : nil)
                }
                ForEach(starfish.myGifts) { g in
                    walletTacitWaitingRow(OnItsWay.tacitOut(id: "starfish:gift:\(g.n)", title: TacitStarfish.amountText(g.amount, g.symbol), usd: nil, collecting: false, paid: true),
                                          line: starfish.giftLine(g), figure: TacitStarfish.amountText(g.amount, g.symbol), symbol: g.symbol,
                                          action: { chrome.moveStarfishLink = g.n; chrome.moveTray = true })
                }
                if let words = starfish.reclaimWords {
                    Text(verbatim: words).dsText(.label15).foregroundStyle(DS.attentionInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .walletListRow()
                }
                // **ONLY WHEN THERE IS SOMETHING TO READ (user, 2026-12-17: "we
                // have 'add eth to starfish' but we don't have 'add tac' … are we
                // being consistent?").** No other place keeps a verb row in its
                // list: adding is on Starfish ETH's own page and in Move. Read
                // stays while Starfish is unread, old, stopped or a move waits.
                if starfish.needsReading { walletStarfishReadRow(coSigner: reading.coSigner) }
            }
        }
    }

    /// Starfish has a key of its own, so its signature is asked for here
    /// alone, by a tap at the end of Tacit's list (user, 2026-12-16: Tacit
    /// has no page). Grey, as Tacit's own status row; amber when it stopped.
    func walletStarfishReadRow(coSigner: String) -> some View {
        let starfish = TacitStarfish.shared
        let row = starfish.row
        let busy = starfish.isBusy || TacitAccount.shared.isBusy
        return Button {
            DSHaptic.tap()
            Task { await starfish.read(coSigner: coSigner) }
        } label: {
            HStack(alignment: .center, spacing: DSRoomChassis.headGap) {
                Image(systemName: starfish.isBusy ? "clock" : "arrow.clockwise")
                    .dsGlyph(.body, weight: .regular)
                    .foregroundStyle(row.warns ? DS.attentionInk : DS.textSecondary)
                    .frame(width: DSRoomChassis.headGlyph)
                    .accessibilityHidden(true)
                walletLedgerWords(row.name, fact: row.fact, nameInk: row.warns ? DS.attentionInk : DS.textSecondary)
                Spacer(minLength: DS.Space.s2)
            }
            .frame(minHeight: WalletCardStyle.ledgerHead)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .disabled(busy)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: [row.name, row.fact].compactMap { $0 }.joined(separator: ". ")))
        .walletListRow()
    }

    /// **ONE ROW FOR A TOKEN ON TACIT AND STARFISH.** A token held on
    /// Tacit's first chain and on Starfish is one row with one figure; its
    /// page is any token's page, with its two places listed.
    /// Held in one place only, the row is that place's, as before.
    @ViewBuilder
    func walletTacitToken(_ symbol: String, tacit: Double, usd: Double?, fact: String?, holding: WalletHolding, mask: String?) -> some View {
        let starfish = TacitStarfish.shared
        if let coin = starfish.held.first(where: { $0.symbol == symbol }), coin.amount > 0 {
            let both: Double? = { if let usd, let more = starfish.usd(coin) { usd + more } else { nil } }()
            walletTacitLine(symbol, held: WalletValue.held(tacit + coin.amount),
                            // A Starfish reading too old to count says its date.
                            fact: starfish.isCurrent ? "Tacit · Starfish" : starfish.fact(coin),
                            figure: both.map { mask ?? WalletValue.exactMoney($0) },
                            holding: walletTacitBothHolding(symbol, tacit: tacit, usd: both, first: holding, coin: coin, mask: mask))
        } else {
            walletTacitLine(symbol, held: WalletValue.held(tacit), fact: fact,
                            figure: usd.map { mask ?? WalletValue.exactMoney($0) }, holding: holding)
        }
    }

    /// The page of a token in both of Tacit's places: any token's page, its
    /// places listed with what is in each, as a public token's are. Its moves
    /// are Send, Add and Take out; moving between Tacit's own two places stays
    /// on Move, so the foot is one line as on every token page.
    func walletTacitBothHolding(_ symbol: String, tacit: Double, usd: Double?, first: WalletHolding, coin: TacitStarfish.Coin,
                                mask: String?) -> WalletHolding {
        let held = "\(TacitAccountRows.amount(tacit + coin.amount)) \(symbol)"
        let second = walletStarfishHolding(coin, mask: mask)
        let part: (WalletHolding, Double) -> String = { h, amount in
            h.usd.map(WalletValue.exactMoney) ?? mask ?? "\(TacitAccountRows.amount(amount)) \(symbol)"
        }
        return WalletHolding(id: "tacit:both:" + symbol, symbol: symbol,
                             figure: usd.map { mask ?? WalletValue.exactMoney($0) } ?? held,
                             usd: mask == nil ? usd : nil, amount: held, line: "",
                             verbs: (first.verbs + second.verbs.filter { !first.verbs.contains($0) }).filter { $0 != .starfishMove },
                             places: [.init(name: "Tacit", figure: part(first, tacit)), .init(name: "Starfish", figure: part(second, coin.amount))],
                             within: first.line + " · Starfish")
    }

    /// A Starfish coin's page: what is held; ETH's has Add.
    func walletStarfishHolding(_ coin: TacitStarfish.Coin, mask: String?) -> WalletHolding {
        let usd = TacitStarfish.shared.usd(coin)
        let held = "\(TacitAccountRows.amount(coin.amount)) \(coin.symbol)"
        return WalletHolding(id: "tacit:starfish:" + coin.symbol, symbol: coin.symbol,
                             figure: usd.map { mask ?? WalletValue.exactMoney($0) } ?? held,
                             usd: mask == nil ? usd : nil, amount: held, line: "Starfish · Tacit",
                             verbs: YourAccountKey.address != nil || TacitStarfish.shared.shows
                                 ? (TacitStarfish.assets[coin.symbol] != nil ? (StarfishSwap.offers(coin.symbol) ? [.starfishSwap(symbol: coin.symbol)] : []) + [.starfishAdd(symbol: coin.symbol), .starfishTakeOut(symbol: coin.symbol)] : [])
                                 : [])
    }

    /// "Earned 2.1 TAC": what the chain's fees added to your private TAC
    /// since the first reading that knew the rate; nil under 0.0001.
    /// **ONE PHRASING, WITH ITS UNIT (design pass D7, owner 2026-12-10).**
    /// "Earned 2.1" and "Farm, earned 3.42" named no token and said it two
    /// ways; both now say what was earned, in TAC.
    static func tacitEarnedFact(_ reading: TacitAccount.Reading) -> String? {
        reading.earnedTAC.flatMap { $0 >= 0.0001 ? $0 : nil }
            .map { String(localized: "Earned \(tacitEarnedAmount($0))") }
    }

    /// "Farm · earned 3.42 TAC", or "Farm" with nothing to claim.
    static func tacitFarmFact(_ position: TacitFarms.Position) -> String {
        position.pendingTAC >= 0.0001
            ? String(localized: "Farm · earned \(tacitEarnedAmount(position.pendingTAC))")
            : String(localized: "Farm")
    }

    /// "2.1 TAC": the amount and its token, as one argument.
    private static func tacitEarnedAmount(_ tac: Double) -> String {
        "\(TacitAccountRows.amount(tac)) TAC"
    }

    /// Your private TAC's page (user, 2026-11-26), as its row under Tacit and
    /// All's opened TAC open it. Dollars only while the reading counts.
    func walletTacitTACHolding(_ tac: Double, mask: String?) -> WalletHolding {
        let tacit = TacitAccount.shared
        let usd = tacit.isCurrent ? tacit.privateTacUSD : nil
        return WalletHolding(id: "tacit:TAC", symbol: "TAC",
                             figure: usd.map { mask ?? WalletValue.exactMoney($0) } ?? "\(TacitAccountRows.amount(tac)) TAC",
                             usd: mask == nil ? usd : nil,
                             amount: "\(TacitAccountRows.amount(tac)) TAC",
                             line: String(localized: "Tacit chain · Tacit"),
                             // Tacit's own move into Starfish (2026-12-17), offered
                             // to an account that can sign for it.
                             verbs: [.tacitSend] + (YourAccountKey.address != nil || TacitStarfish.shared.shows ? [.starfishMove] : []))
    }

    /// **EVERY TACIT ROW OPENS (2026-12-05 walk: its ETH row pressed and
    /// nothing happened, as TAC's did on 2026-11-26).** Private ETH, or a
    /// coin a farm paid back: its page, its price and moves; the verbs that
    /// move it are Move's, so the page lists none.
    func walletTacitCoinHolding(_ symbol: String, amount: Double, usd: Double?, mask: String?) -> WalletHolding {
        let tacit = TacitAccount.shared
        let usd = tacit.isCurrent ? usd : nil
        let held = "\(TacitAccountRows.amount(amount)) \(symbol)"
        return WalletHolding(id: "tacit:" + symbol, symbol: symbol,
                             figure: usd.map { mask ?? WalletValue.exactMoney($0) } ?? held,
                             usd: mask == nil ? usd : nil, amount: held,
                             line: String(localized: "Tacit chain · Tacit"), verbs: [])
    }

    /// A farm's page, Withdraw on it, from either list.
    func walletTacitFarmHolding(_ position: TacitFarms.Position, mask: String?) -> WalletHolding {
        let tacit = TacitAccount.shared
        let name = TacitFarms.name(position.pair)
        let usd = tacit.isCurrent ? tacit.farmUSD(position) : nil
        return WalletHolding(id: "tacit:farm:" + position.lpAsset, symbol: name,
                             figure: usd.map { mask ?? WalletValue.exactMoney($0) } ?? name,
                             usd: mask == nil ? usd : nil, line: String(localized: "Ethereum · Tacit farm"),
                             verbs: [.tacitFarmWithdraw(lpAsset: position.lpAsset)])
    }

    /// A Tide Pool share's page.
    func walletTideHolding(_ share: TacitTide.Share, mask: String?) -> WalletHolding {
        let usd = TacitTide.shared.usd(share)
        let worth = TacitStarfish.amountText(share.eth, "ETH")
        return WalletHolding(id: "tacit:tide:\(share.slot)", symbol: share.name,
                             figure: usd.map { mask ?? WalletValue.exactMoney($0) } ?? worth,
                             usd: mask == nil ? usd : nil, line: String(localized: "Ethereum · Tide Pool"),
                             verbs: [.tideWithdraw(slot: share.slot), .tideDeposit(slot: share.slot)])
    }

    /// Tacit's one status line: a warning in the attention ink,
    /// a date grey; a tap reads again when nothing is reading.
    @ViewBuilder
    func walletTacitStatusRow(_ status: TacitAccount.Status, named: Bool = false) -> some View {
        // Under its own name on Private; on All it says whose it is.
        let line = HStack(alignment: .center, spacing: DSRoomChassis.headGap) {
            Image(systemName: status.readsAgain ? "arrow.clockwise" : "clock")
                .dsGlyph(.body, weight: .regular)
                .foregroundStyle(status.warns ? DS.attentionInk : DS.textSecondary)
                .frame(width: DSRoomChassis.headGlyph)
                .accessibilityHidden(true)
            if named {
                walletLedgerWords("Tacit", fact: status.words, factInk: DS.attentionInk)
            } else {
                walletLedgerWords(status.words, fact: [status.detail, status.readsAgain ? String(localized: "Read again") : nil]
                                    .compactMap { $0 }.joined(separator: " · ").nilIfEmpty,
                                  nameInk: status.warns ? DS.attentionInk : DS.textSecondary)
            }
            Spacer(minLength: DS.Space.s2)
        }
        .frame(minHeight: WalletCardStyle.ledgerHead)
        if status.readsAgain {
            Button {
                DSHaptic.tap()
                TacitAccount.shared.readAgain()
            } label: { line.contentShape(Rectangle()) }
                .buttonStyle(RowPress())
                .dsHover()
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(Text(verbatim: [named ? "Tacit" : nil, status.words, status.detail, String(localized: "Read again")].compactMap { $0 }.joined(separator: ". ")))
                .walletListRow()
        } else {
            line
                .accessibilityElement(children: .combine)
                .walletListRow()
        }
    }

    /// A Tacit move still travelling: TAC's mark dimmed, grey
    /// words, its steps on tap.
    /// **YOUR LINKS, WAITING (docs/specs/claim-links-spec.md):** each a
    /// grey row behind its mark, "Link · waiting" or after a week, in amber,
    /// "Link · not claimed for a week"; a tap opens it (Copy, Share, Take
    /// it back). Not counted: whoever holds the link may claim it any time.
    @ViewBuilder
    func walletClaimLinkRows(mask: String?, prices: [String: Double]) -> some View {
        ForEach(ClaimLinks.shared.waiting) { link in
            let nudges = ClaimLink.nudges(link, now: .now)
            let line = nudges ? String(localized: "Link · not claimed for a week") : String(localized: "Link · waiting")
            let usd = prices[link.symbol.lowercased()].map { (Double(link.held ?? "0") ?? 0) / pow(10, Double(link.decimals)) * $0 }
            let figure = usd.map { mask ?? WalletValue.exactMoney($0) }
            Button {
                DSHaptic.selection()
                feedSheet = .claimLink(link.id)
            } label: {
                HStack(alignment: .center, spacing: DSRoomChassis.headGap) {
                    walletRowMark(link.symbol, waiting: true)
                        .frame(width: DSRoomChassis.headGlyph)
                        .accessibilityHidden(true)
                    HStack(alignment: .firstTextBaseline, spacing: DSRoomChassis.headGap) {
                        walletLedgerWords(link.symbol, fact: line, factInk: nudges ? DS.attentionInk : DS.textSecondary)
                        Spacer(minLength: DS.Space.s2)
                        if let figure { walletRowFigure(figure, tone: DS.textSecondary) }
                    }
                }
                .frame(minHeight: WalletCardStyle.ledgerHead)
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
            .dsHover()
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Text(verbatim: [ClaimLinkSheet.figure(link), line, figure].compactMap { $0 }.joined(separator: ". ")))
            .walletListRow()
        }
    }

    /// Landed and owed to your address, not paid out: Send's foot is Claim.
    private func walletTacitClaimRow(_ l: TacitOut.Leaving, figure: String?) -> some View {
        Button { walletDo(.tacitSend) } label: {
            HStack(alignment: .center, spacing: DSRoomChassis.headGap) {
                walletRowMark("TAC", waiting: true)
                    .frame(width: DSRoomChassis.headGlyph)
                    .accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline, spacing: DSRoomChassis.headGap) {
                    walletLedgerWords("TAC", fact: String(localized: "Ready to claim"))
                    Spacer(minLength: DS.Space.s2)
                    if let figure { walletRowFigure(figure, tone: DS.textSecondary) }
                }
            }
            .frame(minHeight: WalletCardStyle.ledgerHead)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .accessibilityElement(children: .combine)
        .walletListRow()
    }

    private func walletTacitWaitingRow(_ item: OnItsWay.Item, line: String, figure: String?, symbol: String = "TAC",
                                       action: (() -> Void)? = nil) -> some View {
        Button {
            DSHaptic.selection()
            if let action { action() } else { feedSheet = .onItsWay(item) }
        } label: {
            HStack(alignment: .center, spacing: DSRoomChassis.headGap) {
                walletRowMark(symbol, waiting: true)
                    .frame(width: DSRoomChassis.headGlyph)
                    .accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline, spacing: DSRoomChassis.headGap) {
                    walletLedgerWords(symbol, fact: line)
                    Spacer(minLength: DS.Space.s2)
                    if let figure { walletRowFigure(figure, tone: DS.textSecondary) }
                }
            }
            .frame(minHeight: WalletCardStyle.ledgerHead)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: [item.title, line, figure].compactMap { $0 }.joined(separator: ". ")))
        .walletListRow()
    }

    /// A Tacit row states what is held; its verbs are Move's (Make private,
    /// back to public), so it opens nothing.
    /// A row with a `holding` opens its page; the rest state what is held.
    @ViewBuilder
    private func walletTacitLine(_ symbol: String, held: String?, fact: String?, figure: String?,
                                 holding: WalletHolding? = nil) -> some View {
        let shown = figure ?? held
        let label = Text(verbatim: [symbol, fact, shown].compactMap { $0 }.joined(separator: ". "))
        let line = HStack(alignment: .center, spacing: DSRoomChassis.headGap) {
            AssetMark(name: symbol, size: DS.Mark.row)
                .frame(width: DSRoomChassis.headGlyph)
                .accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: DSRoomChassis.headGap) {
                walletLedgerWords(symbol, fact: fact)
                Spacer(minLength: DS.Space.s2)
                if let shown { walletRowFigure(shown, tone: figure == nil ? DS.textSecondary : DS.textPrimary) }
            }
        }
        .frame(minHeight: WalletCardStyle.ledgerHead)
        if let holding {
            Button { walletOpenHolding(holding) } label: { line.contentShape(Rectangle()) }
                .buttonStyle(RowPress())
                .dsHover()
                .modifier(WalletRowMenu(has: !holding.verbs.isEmpty, act: { walletOpenHolding(holding) }) { walletHoldingMenu(holding) })
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(label)
                .walletListRow()
        } else {
            line
                .accessibilityElement(children: .combine)
                .accessibilityLabel(label)
                .walletListRow()
        }
    }

    private func walletRailgunRow(_ h: RailgunHoldings.Held, units: String, line: String?, pending: Bool, refused: Bool = false,
                                  mask: String?) -> some View {
        let door = walletRailgunDoor(h, units: units, line: line, pending: pending, refused: refused, mask: mask)
        let (holding, figure) = (door.holding, door.holding.figure)
        return Button {
            door.open()
        } label: {
            HStack(alignment: .center, spacing: DSRoomChassis.headGap) {
                // Still in Railgun's hour, its mark recedes;
                // refused, Privacy Pools' refused glyph and ink.
                Group {
                    if refused {
                        Image(systemName: "xmark.circle").dsGlyph(.body, weight: .regular).foregroundStyle(DS.destructive)
                    } else {
                        walletRowMark(h.symbol, waiting: pending)
                    }
                }
                .frame(width: DSRoomChassis.headGlyph)
                .accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline, spacing: DSRoomChassis.headGap) {
                    walletLedgerWords(h.symbol, fact: line, factInk: refused ? DS.destructiveInk : DS.textSecondary)
                    Spacer(minLength: DS.Space.s2)
                    walletRowFigure(figure, tone: pending ? DS.textSecondary : DS.textPrimary)
                }
            }
            .frame(minHeight: WalletCardStyle.ledgerHead)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .modifier(WalletRowMenu(has: !holding.verbs.isEmpty, act: { door.open() }) { walletHoldingMenu(holding) })
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: [h.symbol, line, figure].compactMap { $0 }.joined(separator: ". ")))
        .walletListRow()
    }

    /// **WHAT A RAILGUN ROW OPENS:** its page, Send and Swap on
    /// it (user, 2026-11-21; Send opens with your account in To, send ruling, item
    /// 3); still in Railgun's hour, its steps, nothing to move
    /// yet. Its row under Railgun and All's opened token take the one door.
    func walletRailgunDoor(_ h: RailgunHoldings.Held, units: String, line: String?, pending: Bool, refused: Bool = false,
                           mask: String?) -> (holding: WalletHolding, open: () -> Void) {
        let store = RailgunHoldings.shared
        let usd = store.usd(h, units: units)
        let figure = mask ?? usd.map(WalletValue.exactMoney) ?? RailgunHoldings.figure(units, decimals: h.decimals)
        let holding = WalletHolding(id: "railgun:" + h.id, symbol: h.symbol, figure: figure,
                                    usd: mask == nil ? usd : nil,
                                    amount: RailgunHoldings.figure(units, decimals: h.decimals) + " " + h.symbol,
                                    line: line ?? String(localized: "Ethereum · Railgun"),
                                    verbs: pending ? [] : [.railgunSend(contract: h.contract), .railgunSwap(contract: h.contract)])
        return (holding, {
            DSHaptic.selection()
            if pending {
                // Its steps, and Take it back on the shields it sums: a
                // waiting one inside its hour, or one the screening refused.
                let item = OnItsWay.railgun(id: h.id, title: RailgunHoldings.figure(units, decimals: h.decimals) + " " + h.symbol,
                                            usd: store.usd(h, units: units), privateBy: store.privateBy(h),
                                            wait: refused ? nil : store.pendingWords(h), refused: refused,
                                            shields: store.shields(of: h, blocked: refused).map(\.txid))
                feedSheet = .onItsWay(item)
                return
            }
            walletOpenHolding(holding)
        })
    }

    /// **THE SAVINGS GOAL'S STATUS, IN HOLDINGS (user:
    /// "agree roundups and savings goal move there").** The percent the two
    /// private balances have reached, one of All's doors; nil with no goal.
    var walletSavingsGoalPercent: String? {
        guard walletShowsPrivatePlaces, let goal = SavingsGoalStore.shared.shown else { return nil }
        return SavingsGoal.percent(saved: SavingsGoal.savedNow(), goal: goal)
    }

    /// Your private balance by token, in dollars: Privacy Pools' held notes
    /// and Railgun's, the money the Wallet counts as one "Private" venue.
    var walletPrivateByToken: [String: Double] {
        let store = PrivateMoneyStore.shared
        var out: [String: Double] = [:]
        for row in store.rows where row.kind == .held {
            if let usd = PrivateMoney.rowUSD(row, prices: store.shownPrices) {
                out[row.symbol.uppercased(), default: 0] += usd
            }
        }
        let railgun = RailgunHoldings.shared
        for held in railgun.shown {
            if let usd = railgun.usd(held, units: held.amount) { out[held.symbol.uppercased(), default: 0] += usd }
        }
        return out
    }

    /// **THE MAP IS TOKENS, WHOLE (user: "if it says public and
    /// private below it whats the point it should be aggregated … of
    /// tokens").** The read counts private money as one venue; the map
    /// folds it back into the tokens it is, so ETH is one tile at all of
    /// your ETH and the line under the map says how it splits.
    func walletMapDoc(_ shown: WalletPortfolio) -> [String] {
        WalletIngest.holdingsDoc(shown.foldingPrivate(walletPrivateByToken), appsApart: walletOnAll)
    }

    /// Opens Send privately: to your private balance from the
    /// header, from it (the switch on) from a row.
    func walletOpenPrivate(_ mode: PrivateMove.Mode) {
        DSHaptic.selection()
        chrome.movePrivately = mode
        chrome.moveTray = true
    }

    /// One token in one state: what it earns, or the state it is in.
    private func walletPrivateRow(_ row: PrivateMoney.Row, mask: String?, prices: [String: Double]) -> some View {
        let door = walletPrivateDoor(row, mask: mask, prices: prices)
        let (holding, figure, waits) = (door.holding, door.holding.figure, door.waits)
        let (glyph, hue, state, stateInk): (String?, Color, String?, Color) = switch row.kind {
        // What earns says so: "1.5% on Aave"; the rate unread, "On Aave".
        // A balance the last check proved does not match the chain says so,
        // in amber, in place of its line.
        case .held where PrivateMoneyStore.shared.mismatched:
            (nil, DS.textSecondary, Self.mismatchWords, DS.attentionInk)
        case .held: (nil, DS.textSecondary, PrivateMoneyStore.shared.heldRate(row), DS.textSecondary)
        // Nobody waits on you: grey, behind its own mark dimmed.
        // Who it waits on, since when and how long it takes
        // are its steps' to say.
        case .waiting: (nil, DS.textSecondary, String(localized: "Being checked"), DS.textSecondary)
        case .refused: ("xmark.circle", DS.destructive, String(localized: "Not approved"), DS.destructiveInk)
        }
        return Button {
            door.open()
        } label: {
            HStack(alignment: .center, spacing: DSRoomChassis.headGap) {
                Group {
                    if let glyph {
                        Image(systemName: glyph)
                            .dsGlyph(.body, weight: .regular)
                            .foregroundStyle(hue)
                    } else {
                        walletRowMark(row.symbol, waiting: row.kind == .waiting)
                    }
                }
                .frame(width: DSRoomChassis.headGlyph)
                .accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline, spacing: DSRoomChassis.headGap) {
                    walletLedgerWords(row.title, fact: state, factInk: stateInk)
                    Spacer(minLength: DS.Space.s2)
                    walletRowFigure(figure, tone: row.kind == .held ? DS.textPrimary : DS.textSecondary)
                }
            }
            .frame(minHeight: WalletCardStyle.ledgerHead)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .modifier(WalletRowMenu(has: row.kind != .waiting && !holding.verbs.isEmpty, act: { door.open() }) { walletHoldingMenu(holding) })
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: [row.title, row.kind == .waiting ? waits : state, figure].compactMap { $0 }.joined(separator: ". ")))
        .walletListRow()
    }

    /// **WHAT A PRIVACY POOLS ROW OPENS:** its steps while it is
    /// being checked (nothing to send yet, and Take it back for
    /// the notes it sums), else its page, Send on it (user,
    /// 2026-11-21). Its row under Privacy Pools and All's opened token take
    /// the one door.
    func walletPrivateDoor(_ row: PrivateMoney.Row, mask: String?, prices: [String: Double])
        -> (holding: WalletHolding, waits: String, open: () -> Void) {
        let store = PrivateMoneyStore.shared
        let figure = mask ?? PrivateMoney.rowUSD(row, prices: prices).map(WalletValue.exactMoney)
            ?? PrivateMoney.figure(row.amount, decimals: row.decimals, symbol: row.symbol)
        // The notes a waiting row sums: Take it back is theirs.
        let notes = store.notes.filter { $0.status == .waiting && $0.symbol == row.symbol && $0.chainId == row.chainId }
        let waits = PrivateMoney.beingChecked(since: notes.map(\.at).min(), usually: store.typicalWait)
        let state: String? = switch row.kind {
        case .held: store.mismatched ? Self.mismatchWords : nil
        case .waiting: String(localized: "Being checked")
        case .refused: String(localized: "Not approved")
        }
        // Its page stands alone, so its line keeps the place.
        let holding = WalletHolding(id: "private:" + row.id, symbol: row.symbol, title: row.title, figure: figure,
                                    usd: mask == nil ? PrivateMoney.rowUSD(row, prices: prices) : nil,
                                    amount: PrivateMoney.figure(row.amount, decimals: row.decimals, symbol: row.symbol),
                                    line: row.kind == .held && !store.mismatched ? store.heldLine(row) : state ?? waits,
                                    // A test network has no swap of its own (2026-12-14).
                                    verbs: row.kind == .held && PoolsSwap.offers(row.symbol, chainId: row.chainId)
                                        ? [.privateSend, .poolsSwap(symbol: row.symbol)] : [.privateSend])
        return (holding, waits, {
            if row.kind == .waiting {
                let item = OnItsWay.waitingApproval(id: row.id, title: PrivateMoney.figure(row.amount, decimals: row.decimals, symbol: row.symbol),
                                                    usd: PrivateMoney.rowUSD(row, prices: prices),
                                                    words: waits, commitments: notes.map(\.commitment))
                DSHaptic.selection()
                feedSheet = .onItsWay(item)
            } else {
                walletOpenHolding(holding)
            }
        })
    }

    /// **A HOLDINGS ROW'S MARK:** the token's own. Money nobody
    /// is waiting on you for (being checked, on its way) keeps its mark,
    /// dimmed, where a clock stood in for it; a warning keeps its glyph and
    /// its hue (a refusal, money waiting on you).
    func walletRowMark(_ symbol: String, waiting: Bool = false) -> some View {
        AssetMark(name: symbol, size: DS.Mark.row)
            .opacity(waiting ? Self.waitingMarkOpacity : 1)
    }

    /// How far a waiting row's mark recedes.
    static let waitingMarkOpacity = 0.4
}

extension FeedScreen {
    /// **TAKE IT BACK, FROM RAILGUN (2026-12-11):** each shield named, one
    /// after another, back to your account; a failure says its words and
    /// stops. The Wallet reads Railgun again as blocks land.
    func walletRailgunTakeBack(_ txids: [String]) {
        guard !txids.isEmpty else { return }
        Task {
            for txid in txids {
                do {
                    let hash = try await RailgunPocket.takeBack(txid: txid, stage: { _ in })
                    if hash == nil {
                        chrome.flash(String(localized: "Sent, not yet seen"))
                    } else {
                        DSHaptic.success()
                        chrome.flash(String(localized: "Back in your account"), tone: .success)
                    }
                    #if DEBUG
                    NSLog("railgunTakeBack| %@ | %@", txid, hash ?? "not yet seen")
                    #endif
                } catch {
                    chrome.flash(RailgunMove.words(error))
                    break
                }
            }
            RailgunHoldings.shared.afterMove()
            chrome.refreshRooms()
        }
    }

    /// Take it back on a deposit Privacy Pools is still checking (offered
    /// from its steps sheet now): each note, one after another, as
    /// Needs you's row does it; a failure says its words.
    func walletTakeBack(_ commitments: [String]) {
        let wanted = Set(commitments.map { $0.lowercased() })
        let notes = PrivateMoneyStore.shared.notes.filter { wanted.contains($0.commitment.lowercased()) }
        guard !notes.isEmpty else { return }
        Task {
            for note in notes {
                let figure = PrivateMoney.Ask(note: note).figure
                if let hash = await PrivateTakeBack.shared.run(note, context: modelContext) {
                    DSHaptic.success()
                    chrome.flash(PrivateMoney.takenBackTitle(figure: figure, to: WalletPrivateAsks.owner), tone: .success)
                    #if DEBUG
                    NSLog("privateTakeBack| steps | %@", hash)
                    #endif
                } else {
                    if case .failed(let why) = PrivateTakeBack.shared.stage(note) { chrome.flash(why) }
                    break
                }
            }
            chrome.refreshRooms()
        }
    }
}

/// **NOT APPROVED, IN NEEDS YOU (narrowed later).** One row
/// per deposit 0xBow's ASP refused (or wants a proof of): the red mark,
/// "0.0001 ETH not approved", and its line is the act, "Take it back": the
/// ragequit, a public exit to the address the deposit came from
/// (`PrivateTakeBack`), proved, run against the chain, then signed. A deposit
/// still being checked is not here: it asks nothing of you. The verb is a
/// word, never a pill; nothing explains it but the dialog that names where
/// the money goes.
struct WalletPrivateAsks: View {
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.modelContext) private var context
    @State private var confirming: PrivateMoney.Ask?

    private var store: PrivateMoneyStore { .shared }
    private var taking: PrivateTakeBack { .shared }

    var body: some View {
        let asks = store.asks()
        if !asks.isEmpty {
            Section {
                ForEach(asks) { ask in row(ask) }
            }
            .task(id: asks.map(\.id)) {
                // The ASP is asked again while a row stands (spaced 20 s);
                // every root's notes on their cadence, and what was sent and
                // not seen asked about (the review of 2026-10-26, finding 2).
                while PrivateMoney.anyWaiting(store.notes), !Task.isCancelled {
                    await PrivateWatch.findNotes(context: context)
                    await store.refresh()
                    try? await Task.sleep(for: .seconds(20))
                }
            }
            .confirmationDialog(confirming.map { Text("Take back \($0.figure)?") } ?? Text(verbatim: ""),
                                isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
                                titleVisibility: .visible, presenting: confirming) { ask in
                Button(String(localized: "Take it back")) { takeBack(ask) }
                Button(String(localized: "Cancel"), role: .cancel) {}
            } message: { ask in
                // Where it goes, on the network it is on, and what it gives up.
                Text(ask.note.chainId == PrivacyNetwork.ethereum.chainId
                     ? String(localized: "Returns to your public account on Ethereum, not private.")
                     : String(localized: "It goes back to \(Self.owner) on Sepolia, in public."))
            }
        }
    }

    /// Where a ragequit pays: the account's owner, by its tail.
    static var owner: String {
        #if DEBUG
        PrivacyTestnetSender.address.map(YourAccount.short) ?? String(localized: "the address it came from")
        #else
        String(localized: "the address it came from")
        #endif
    }

    private func row(_ ask: PrivateMoney.Ask) -> some View {
        let stage = taking.stage(ask.note)
        let working = stage.map { if case .failed = $0 { false } else { true } } ?? false
        return DSPushRow(title: Text(verbatim: ask.title), subtitle: line(ask, stage: stage),
                         subtitleTone: DS.textSecondary, busy: working, opens: false) {
            guard !working else { return }
            confirming = ask
        } leading: {
            ZStack {
                Color.clear.frame(width: DS.Face.row, height: DS.Face.row)
                Image(systemName: "xmark.circle")
                    .dsGlyph(.body, weight: .semibold)
                    .foregroundStyle(DS.destructive)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityHint(Text("Returns it to the address it came from"))
        .walletListRow()
    }

    /// The line: where the take-back stands, else the act.
    private func line(_ ask: PrivateMoney.Ask, stage: PrivateTakeBack.Stage?) -> Text {
        if let stage {
            if case .failed = stage {
                return Text(verbatim: PrivateTakeBack.words(stage)).foregroundStyle(DS.attentionInk)
            }
            return Text(verbatim: PrivateTakeBack.words(stage))
        }
        return Text("Take it back").foregroundStyle(DS.destructiveInk)
    }

    private func takeBack(_ ask: PrivateMoney.Ask) {
        Task {
            guard let hash = await taking.run(ask.note, context: context) else { return }
            DSHaptic.success()
            chrome.flash(PrivateMoney.takenBackTitle(figure: ask.figure, to: Self.owner), tone: .success)
            chrome.refreshRooms()
            #if DEBUG
            NSLog("privateTakeBack| row | %@", hash)
            #endif
        }
    }
}

extension WalletPortfolio {
    /// The portfolio with its one "Private" venue folded into the tokens it
    /// holds, for the map. The venue's dollars are what moves:
    /// `byToken` gives the shares, so a price read a moment apart never
    /// changes the total. Unchanged with no such venue or nothing priced.
    func foldingPrivate(_ byToken: [String: Double]) -> WalletPortfolio {
        guard let i = positions.firstIndex(where: { $0.symbol == PrivateMoney.walletSymbol }) else { return self }
        let known = byToken.values.reduce(0, +)
        guard known > 0 else { return self }
        let venue = positions[i]
        let label = venue.holders.first?.label ?? String(localized: "Private")
        var out = self
        out.positions.remove(at: i)
        for (symbol, usd) in byToken.sorted(by: { $0.key < $1.key }) where usd > 0 {
            let add = venue.usd * usd / known
            let holder = Holder(address: PrivateMoney.holderID, label: label, usd: add)
            if let j = out.positions.firstIndex(where: { $0.symbol.uppercased() == symbol }) {
                let held = out.positions[j]
                out.positions[j] = Position(symbol: held.symbol, usd: held.usd + add, route: held.route,
                                            holders: held.holders + [holder], parts: held.parts)
            } else {
                out.positions.append(Position(symbol: symbol, usd: add, route: nil, holders: [holder]))
            }
        }
        out.positions.sort { $0.usd == $1.usd ? $0.symbol < $1.symbol : $0.usd > $1.usd }
        return out
    }
}

extension FeedScreen {
    /// A Holdings row's words (`WalletLedgerWords`).
    func walletLedgerWords(_ name: String, fact: String?, factInk: Color = DS.textSecondary,
                           nameInk: Color = DS.textPrimary, style: DSTextStyle = .body20) -> some View {
        WalletLedgerWords(name: name, fact: fact, factInk: factInk, nameInk: nameInk, style: style)
    }

    /// How many of a token, from its base units: a row's figure where it has
    /// no price, masked under Hide balances.
    static func heldWords(_ units: String, decimals: Int) -> String {
        WalletValue.held(wholeUnits(units, decimals: decimals))
    }
}

/// **A HOLDINGS ROW'S WORDS (over the two lines):** the name,
/// then one short fact after it in grey, on one line. The name never gives
/// way; a fact that does not fit beside it stands under it. Stepped in under
/// its place the fact always stands under the name (2026-12-14): beside it,
/// "1.5% on Aave" ran into the dollars. A row sets its money on the name's
/// baseline (2026-12-15), never centred between the two lines.
struct WalletLedgerWords: View {
    let name: String
    let fact: String?
    var factInk: Color = DS.textSecondary
    var nameInk: Color = DS.textPrimary
    var style: DSTextStyle = .body20
    @Environment(\.walletNested) private var nested
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let fact, !fact.isEmpty {
            if nested {
                stacked(fact, whole: fact.count <= 28 && !typeSize.isAccessibilitySize)
            } else {
                // One line where both fit; at a large text size the fact goes
                // under the name whole, never cut mid-word (#608).
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                        nameText.layoutPriority(1)
                        factText(fact).lineLimit(1)
                    }
                    stacked(fact)
                }
            }
        } else {
            nameText
        }
    }

    /// A short fact keeps to one line where it fits ("Farm · earned 3.42
    /// TAC"), and wraps where it doesn't: never cut.
    private func stacked(_ fact: String, whole: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            nameText
            if whole {
                ViewThatFits(in: .horizontal) {
                    factText(fact).lineLimit(1)
                    factText(fact).lineLimit(2)
                }
            } else {
                factText(fact).lineLimit(2)
            }
        }
    }

    private var nameText: some View {
        Text(verbatim: name).dsText(style).cardInked(nameInk).lineLimit(1).minimumScaleFactor(0.7)
    }

    private func factText(_ fact: String) -> some View {
        Text(verbatim: fact).dsText(.label15).cardInked(factInk)
    }
}
