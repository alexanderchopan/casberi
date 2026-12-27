import SwiftUI

// MARK: - Following, and a wallet you follow

extension FeedScreen {
    /// **FOLLOWING (over the earlier list and switch).** One row
    /// per wallet you follow: its face and name, what it did since you last
    /// looked, and what that did to its money; the ones that moved first.
    /// A tap opens the wallet's own page. Follow a wallet leads them.
    @ViewBuilder
    var walletFollowingPage: some View {
        let news = FollowedNews.shared
        let slots = walletFollowingSlots
        let order = news.ordered(slots.map(\.id))
        let ordered = order.compactMap { id in slots.first { $0.id == id } }
        // **SPLIT BY NEWS (2026-12-07):** the wallets that moved since you
        // looked stand under their own name, the rest under Quiet, so Home's
        // "2 new" is a group here, not something read off the rows' ink.
        // One kind alone keeps the page's own name.
        let fresh = ordered.filter { !(news.moves[$0.id] ?? []).isEmpty }
        let quiet = ordered.filter { (news.moves[$0.id] ?? []).isEmpty }
        if slots.isEmpty {
            walletEmptySaid(.following)
            walletSkeletonRowsSection
        } else {
            // **THE HEAD IS TYPE (2026-12-07, the Activity canvas):** how many
            // moved since you looked, the count Home's line says, and the
            // limit under it, where the footnote under the verb was.
            Section {
                walletFollowingHead(fresh: fresh, all: ordered)
                    .walletOpeningRow()
            }
        }
        // **THE VERB LEADS THE LIST (owner, 2026-12-24, "All four"),** as
        // Track a subscription does: under a long list it was a scroll away.
        walletFollowAdd
        // Nobody followed draws no card: it stood as an empty bubble under
        // the grey rows (2026-12-22).
        if ordered.isEmpty {
            EmptyView()
        } else if fresh.isEmpty || quiet.isEmpty {
            walletCard(WalletSection.following.label, glyph: WalletSection.following.glyph) {
                ForEach(ordered) { slot in walletFollowedRow(slot) }
            }
        } else {
            // The head over it says "2 new", so this list takes no name.
            walletCard(WalletSection.following.label, glyph: WalletSection.following.glyph) {
                ForEach(fresh) { slot in walletFollowedRow(slot) }
            }
            walletCard(String(localized: "Quiet"), glyph: WalletSection.following.glyph) {
                ForEach(quiet) { slot in walletFollowedRow(slot) }
            }
        }
    }

    /// Follow a wallet: your reply under the head (`DSReplyActs`).
    @ViewBuilder
    var walletFollowAdd: some View {
        // The +'s own step (2026-12-24): this reply raised an older tray for
        // the act the + does in its thread. One act, one design.
        walletReplies([.init(String(localized: "Follow a wallet")) { chrome.homeAdding = homeAdding(at: .follow) }])
        // The read and the rename ride the verb, the one row always drawn.
        .task { FollowedNews.shared.refresh(modelContext) }
        .dsNameAlert("Name this account", isPresented: Binding(holding: $walletNaming), text: $walletNameDraft,
                     message: Text("Blank shows the address instead."),
                     save: { saveWalletName() }, cancel: { walletNaming = nil })
    }

    /// "Since Nov 30" / "2 new". The count of what you can follow went
    /// (Fable's pass, 2026-12-09): the list under it shows them. Since the oldest
    /// look among the wallets that moved (else among them all); with nothing
    /// moved the figure says so, never "0 new".
    func walletFollowingHead(fresh: [DSAccountSlot], all: [DSAccountSlot]) -> some View {
        let since = (fresh.isEmpty ? all : fresh).map { FollowedNews.seenAt($0.id) }.min() ?? .now
        return DSOpening { DSTypedHead(caption: FollowedSince.sinceHead(since, now: .now),
                           figure: fresh.isEmpty ? String(localized: "Nothing new")
                                                 : String(localized: "\(fresh.count) new")) }
    }

    /// One wallet you follow: the news since you looked on its line, and
    /// what its money did since then (else what it holds, grey).
    @ViewBuilder
    func walletFollowedRow(_ slot: DSAccountSlot, open: (() -> Void)? = nil) -> some View {
        let address = slot.id
        let moves = FollowedNews.shared.moves[address] ?? []
        let seen = FollowedNews.seenAt(address)
        let news = FollowedSince.line(moves)
        let line = news ?? FollowedSince.nothingNew(seen, now: .now)
        let figure = walletFollowedFigureWords(address, since: seen, moved: !moves.isEmpty)
        Button {
            DSHaptic.selection()
            if let open { open() } else { chrome.openFollowedWallet(address) }
        } label: {
            // **WEIGHT CARRIES THE FACT (polish sweep 2026-12-07):**
            // Home says "2 new", so the rows with news say it in the primary
            // ink. A quiet row is its name alone: its section says "Quiet"
            // and the head says since when (Fable's pass, 2026-12-09).
            DSFeedRow(name: slot.name,
                      line: news.map { Text(verbatim: $0.tailBound).foregroundStyle(DS.textPrimary) },
                      // One phrase alone may still be long; never cut mid-word.
                      lineLines: 2) {
                WalletFace(address: address, size: DS.Face.row, circular: true)
            } trailing: {
                if let figure {
                    // Every Wallet row's figure (Activity sweep, 2026-12-07).
                    walletRowFigure(figure.words, tone: figure.ink)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .accessibilityLabel(Text(verbatim: "\(slot.name), \(line)"))
        .walletListRow()
        .contextMenu {
            Button {
                walletNameDraft = slot.name == WalletStore.shortAddress(address) ? "" : slot.name
                walletNaming = address
            } label: {
                Label(String(localized: "Rename"), systemImage: "pencil")
            }
            if let entry = WalletUnwatch.entry(for: address) {
                Button(role: .destructive) {
                    WalletUnwatch.perform(entry, context: modelContext, chrome: chrome, bridges: bridges)
                } label: {
                    Label(String(localized: "Stop following"), systemImage: "minus.circle")
                }
            }
        }
    }

    /// A followed row's figure: what its money did since you looked when it
    /// moved (green or red), else what it holds, grey. Masked under Hide
    /// balances; nil with no reading.
    func walletFollowedFigureWords(_ address: String, since: Date, moved: Bool) -> (words: String, ink: Color)? {
        let samples = wallet.valueSamples(forAddress: address)
        let onBitcoin = TacitBitcoin.isIt(address)
        if BalancePrivacy.shared.withheld { return samples.isEmpty && !onBitcoin ? nil : (BalancePrivacy.mask, DS.textSecondary) }
        if moved, let delta = FollowedSince.change(samples.map { (at: $0.at, usd: $0.usd) }, since: since),
           abs(delta) >= 1 {
            let words = (delta > 0 ? "+" : "−") + WalletValue.exactMoney(abs(delta))
            return (words, delta > 0 ? DS.confirmInk : DS.destructiveInk)
        }
        // Its samples are its bitcoin alone; the figure is all it holds.
        if onBitcoin { return TacitBitcoin.shared.usd(address).map { (WalletValue.exactMoney($0), DS.textSecondary) } }
        guard let latest = samples.last else { return nil }
        return (WalletValue.exactMoney(latest.usd), DS.textSecondary)
    }

    // MARK: - One wallet

    /// **A FOLLOWED WALLET'S HEAD IS TYPE (2026-12-07, the canvas "A wallet
    /// you follow").** "Holds" / "$4,160" / "$246 less since Nov 30": what it
    /// has, and what that did since you looked, the question this page
    /// answers. The day's move is Holdings'. It was the total over "today"
    /// (`DSFigureReading`) and a hand-drawn "Since Nov 30" block under it.
    @ViewBuilder
    func walletFollowedFigure(_ address: String, seen: Date, moved: Int) -> some View {
        if let shown = portfolioShown, shown.totalUSD > 0 {
            let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
            DSTypedHead(caption: String(localized: "Holds"),
                        figure: mask ?? WalletValue.exactMoney(shown.totalUSD.rounded()),
                        line: walletFollowedSinceLine(address, seen: seen, moved: moved, masked: mask != nil))
        } else {
            WalletScopeEmptyFigure(section: .followedWallet, padded: false, reading: holdingsReads > 0)
        }
    }

    /// "$246 less since Nov 30", off its recorded balance; with no reading
    /// either side of your look, or under Hide balances, how many moves it made.
    func walletFollowedSinceLine(_ address: String, seen: Date, moved: Int, masked: Bool) -> String {
        let day = FollowedSince.since(seen, now: .now)
        let samples = wallet.valueSamples(forAddress: address).map { (at: $0.at, usd: $0.usd) }
        if !masked, let delta = FollowedSince.change(samples, since: seen), abs(delta) >= 1 {
            let size = WalletValue.exactMoney(abs(delta).rounded())
            return delta > 0 ? String(localized: "\(size) more since \(day)")
                             : String(localized: "\(size) less since \(day)")
        }
        if moved == 0 { return FollowedSince.nothingNew(seen, now: .now) }
        return moved == 1 ? String(localized: "1 move since \(day)") : String(localized: "\(moved) moves since \(day)")
    }

    /// **A WALLET YOU FOLLOW IS A SECOND HOME (owner, 2026-12-19, "Following"
    /// direction A).** Home's order: what it holds with its holdings in the
    /// same card, what you can do as your replies, then its three newest
    /// transactions in Home's row shape, read from its own side. Read through
    /// the pick (`selectedWallet`), never your money's. Going back off it
    /// marks it looked at, so the news stands while you read it.
    @ViewBuilder
    func walletFollowedPage(all: [Thing]) -> some View {
        if let address = selectedWallet {
            let seen = FollowedNews.seenAt(address)
            // The head's own count, so "26 moves" is every move since.
            let moves = Self.walletMoves(all)
            let moved = moves.filter { $0.capturedAt > seen }.count
            Section {
                if TacitBitcoin.isIt(address) {
                    walletTacitOnBitcoinMoney(address, seen: seen, moved: moved).walletFollowedCard()
                } else {
                    walletFollowedMoney(address, seen: seen, moved: moved).walletFollowedCard()
                }
            }
            walletFollowedActs(address)
            walletFollowedTransactions(moves)
            // The only one you follow has no list under it, so the next one
            // is added here (Following is added at the end of its own page).
            if FollowedNews.followed.count == 1 {
                walletReplies([.init(String(localized: "Follow a wallet")) { chrome.homeAdding = homeAdding(at: .follow) }])
            }
        }
    }

    /// Tacit's own address on Bitcoin: the same head and rows, its tokens
    /// beside its bitcoin. All of them stand here, since no list behind the
    /// card knows a Tacit token; one with no price says its amount.
    private func walletTacitOnBitcoinMoney(_ address: String, seen: Date, moved: Int) -> some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let lines = TacitBitcoin.shared.lines(address)
        let usd = TacitBitcoin.shared.usd(address)
        // One day for them all: every token is read by the one opening.
        let read = lines.compactMap(\.read).first.map { String(localized: "Tokens updated \($0.formatted(.dateTime.month(.abbreviated).day()))") }
        return VStack(alignment: .leading, spacing: 0) {
            if lines.isEmpty {
                WalletScopeEmptyFigure(section: .followedWallet, padded: false, reading: holdingsReads > 0)
            } else {
                DSTypedHead(caption: String(localized: "Holds"),
                            figure: mask ?? usd.map { WalletValue.exactMoney($0.rounded()) } ?? String(localized: "No price yet"),
                            line: [moved > 0 || read == nil ? walletFollowedSinceLine(address, seen: seen, moved: moved, masked: mask != nil) : nil,
                                   read].compactMap { $0 }.joined(separator: " · "))
                VStack(spacing: 0) {
                    ForEach(lines) { line in
                        HomeHoldingLine(name: line.symbol,
                                        figure: mask ?? line.usd.map(WalletValue.exactMoney) ?? "\(TacitAccountRows.amount(line.amount)) \(line.symbol)",
                                        act: nil) {
                            AssetMark(name: line.symbol, size: DS.Mark.row)
                        }
                    }
                }
                .padding(.top, DS.Space.s3)
            }
        }
    }

    private func walletFollowedMoney(_ address: String, seen: Date, moved: Int) -> some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        // One row a token: the same ETH on two networks is one amount.
        let held = (portfolioShown?.tokensOnly(appsApart: false).positions ?? []).filter { $0.usd > 0 }
        let positions = Dictionary(grouping: held) { $0.symbol.uppercased() }
            .map { (symbol: $0.value[0].symbol, usd: $0.value.reduce(0) { $0 + $1.usd }) }
            .sorted { $0.usd > $1.usd }
        let rest = Array(positions.dropFirst(3))
        return VStack(alignment: .leading, spacing: 0) {
            walletFollowedFigure(address, seen: seen, moved: moved)
            if mask == nil, let total = portfolioShown?.totalUSD, total > 0 {
                let line = HomeBalanceLine.points(wallet.valueSamples(forAddress: address), now: total)
                if line.count > 1 {
                    FollowedBalanceLine(points: line).padding(.top, DS.Space.s3)
                }
            }
            if !positions.isEmpty {
                VStack(spacing: 0) {
                    ForEach(positions.prefix(3), id: \.symbol) { position in
                        HomeHoldingLine(name: position.symbol,
                                        figure: mask ?? WalletValue.exactMoney(position.usd),
                                        act: { feedSheet = .walletTokens }) {
                            AssetMark(name: position.symbol, size: DS.Mark.row)
                        }
                    }
                    if !rest.isEmpty {
                        HomeHoldingLine(name: String(localized: "\(rest.count) more"), nameInk: DS.textSecondary,
                                        figure: mask ?? WalletValue.exactMoney(rest.reduce(0) { $0 + $1.usd }),
                                        figureInk: DS.textSecondary, quiet: true,
                                        act: { feedSheet = .walletTokens })
                    }
                }
                .padding(.top, DS.Space.s3)
            }
        }
    }

    /// Stop following it, send to it (with an account of yours to send
    /// from), and its address.
    private func walletFollowedActs(_ address: String) -> some View {
        let name = walletFollowingSlots.first { WalletWatch.sameAddress($0.id, address) }?.name
            ?? WalletStore.shortAddress(address)
        let hex = wallet.resolvedForm(of: address) ?? address
        var acts: [DSReplyActs.Act] = []
        // Nothing here can be sent to a Bitcoin address.
        if YourAccountDemo.shownAddress != nil, !BitcoinAddress.isWatchable(hex) {
            acts.append(.init(String(localized: "Send"), id: "send") {
                DSHaptic.selection()
                chrome.moveDraft = MoveSentence.sendDraft(to: hex)
                chrome.moveTray = true
            })
        }
        acts.append(.init(String(localized: "Copy address"), id: "copy") {
            DSPasteboard.copy(hex)
            DSHaptic.tap()
            chrome.flash(String(localized: "Copied"), detail: String(localized: "\(name)'s address"))
        })
        // The way out stands on its page (owner, 2026-12-23): Settings'
        // Following, where it was, is gone.
        if let entry = WalletUnwatch.entry(for: address) {
            acts.insert(.init(String(localized: "Stop following"), id: "stop", quiet: true) {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) {
                    chrome.walletScope = nil
                    chrome.walletSection = .home
                }
                WalletUnwatch.perform(entry, context: modelContext, chrome: chrome, bridges: bridges)
            }, at: 0)
        }
        return Section { DSReplyActs(acts: acts, line: true).walletRepliesRow() }
    }

    /// Its three newest moves, then the door to all of them.
    @ViewBuilder
    private func walletFollowedTransactions(_ moves: [Thing]) -> some View {
        let stream = walletStream(moves, cap: 30)
        // Through the stream's own layout, so a stranger's cents stay out.
        let newest = Array(walletStreamLayout(stream.rows, ownMoves: [:]).groups.flatMap(\.1).prefix(3))
        if !newest.isEmpty {
            Section {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Transactions")
                        .dsText(.label15).foregroundStyle(DS.textSecondary)
                        .padding(.bottom, DS.Space.s1)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(Array(newest.enumerated()), id: \.element.id) { i, row in
                        if case .single(let item) = row.kind, let thing = item.live {
                            walletFollowedMove(thing, index: i)
                        }
                    }
                    DSMoreRow(title: Text("All transactions")) {
                        withAnimation(DS.Motion.standard) { chrome.walletSection = .activity }
                    }
                }
                .walletFollowedCard(top: DSRoomChassis.leadGap)
            }
        }
    }

    /// One move in Home's row shape, its day and token amount on the line.
    private func walletFollowedMove(_ thing: Thing, index: Int) -> AnyView {
        if var entry = walletSteadyEntry(thing, day: "", rowID: thing.id.uuidString, partner: nil) {
            entry.face = entry.name
            if case .move = entry.lead, thing.transferDirection == "sent" {
                entry.name = String(localized: "To \(entry.name)")
            } else if case .move = entry.lead, thing.transferDirection == "received" {
                entry.name = String(localized: "From \(entry.name)")
            }
            let day = Calendar.current.isDateInToday(thing.capturedAt) ? String(localized: "Today")
                : thing.capturedAt.formatted(.dateTime.month(.abbreviated).day())
            // The quantity is the figure where there are no dollars.
            entry.line = [day, entry.dollars == nil ? nil : entry.quantity, entry.line]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            return AnyView(walletSteadyRow(entry, thing: thing, index: index))
        }
        return AnyView(walletMoveRow(thing, index: index, underNeedsYou: false, told: false))
    }
}

private extension View {
    /// Home's money card: the same paper, shape and margins.
    func walletFollowedCard(top: CGFloat = DS.Space.s2) -> some View {
        padding(.horizontal, DS.Space.s4)
            .padding(.vertical, HomeSlipPaper.pad)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HomeSlipPaper.fill, in: WalletCardFace.shape)
            .listRowInsets(.init(top: top, leading: HomeSlipPaper.margin,
                                 bottom: 0, trailing: HomeSlipPaper.margin))
            .feedRowBackground()
            .listRowSeparator(.hidden)
    }
}

/// The followed card's line, with its own point under the finger.
private struct FollowedBalanceLine: View {
    let points: [WalletStore.ValueSample]
    @State private var scrub: Int?
    var body: some View { HomeBalanceLine(points: points, scrub: $scrub, touchable: false) }
}
