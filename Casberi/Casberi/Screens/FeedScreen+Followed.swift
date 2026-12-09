import SwiftUI

// MARK: - Following, and a wallet you follow (prd §1969)

extension FeedScreen {
    /// **FOLLOWING (prd §1969, over §1504's list and §1536's switch).** One row
    /// per wallet you follow: its face and name, what it did since you last
    /// looked, and what that did to its money; the ones that moved first.
    /// A tap opens the wallet's own page. Then Follow an account.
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
            walletSkeletonRowsSection
        } else {
            // **THE HEAD IS TYPE (2026-12-07, the Activity canvas):** how many
            // moved since you looked, the count Home's line says, and the
            // limit (§170) under it, where the footnote under the verb was.
            Section {
                walletFollowingHead(fresh: fresh, all: ordered)
                    .walletListRow()
            }
        }
        if fresh.isEmpty || quiet.isEmpty {
            walletCard(WalletSection.following.label, glyph: WalletSection.following.glyph) {
                ForEach(ordered) { slot in walletFollowedRow(slot) }
                walletFollowAdd
            }
        } else {
            walletCard(String(localized: "New"), glyph: WalletSection.following.glyph) {
                ForEach(fresh) { slot in walletFollowedRow(slot) }
            }
            walletCard(String(localized: "Quiet"), glyph: WalletSection.following.glyph) {
                ForEach(quiet) { slot in walletFollowedRow(slot) }
                // The verb ends the list, as every add row on the Wallet's
                // pages (the Watchlist's, Linked's).
                walletFollowAdd
            }
        }
    }

    /// Follow an account: the page's verb, last in its list.
    @ViewBuilder
    var walletFollowAdd: some View {
        DSPushRow(title: Text("Follow an account"), tint: DS.pickInk, opens: false) {
            DSHaptic.selection()
            feedSheet = .walletFollow
        } leading: {
            // The verb's +, as every add row on the Wallet's pages.
            walletDoorLead(ScopeTileGlyph.new)
        }
        .walletListRow()
        // The read and the rename ride the verb, the one row always drawn.
        .task { FollowedNews.shared.refresh(modelContext) }
        .alert(String(localized: "Name this account"),
               isPresented: Binding(get: { walletNaming != nil }, set: { if !$0 { walletNaming = nil } })) {
            TextField(String(localized: "Name"), text: $walletNameDraft)
            Button(String(localized: "Save")) { saveWalletName() }
            Button(String(localized: "Cancel"), role: .cancel) { walletNaming = nil }
        } message: {
            Text(String(localized: "Blank shows the address instead."))
        }
    }

    /// "Since Nov 30" / "2 new". The count of what you can follow went
    /// (Fable's pass, 2026-12-09): the list under it shows them. Since the oldest
    /// look among the wallets that moved (else among them all); with nothing
    /// moved the figure says so, never "0 new".
    func walletFollowingHead(fresh: [DSAccountSlot], all: [DSAccountSlot]) -> some View {
        let since = (fresh.isEmpty ? all : fresh).map { FollowedNews.seenAt($0.id) }.min() ?? .now
        return DSTypedHead(caption: FollowedSince.sinceHead(since, now: .now),
                           figure: fresh.isEmpty ? String(localized: "Nothing new")
                                                 : String(localized: "\(fresh.count) new"))
    }

    /// One wallet you follow: the news since you looked on its line, and
    /// what its money did since then (else what it holds, grey).
    @ViewBuilder
    func walletFollowedRow(_ slot: DSAccountSlot) -> some View {
        let address = slot.id
        let moves = FollowedNews.shared.moves[address] ?? []
        let seen = FollowedNews.seenAt(address)
        let news = FollowedSince.line(moves, naming: 1)
        let line = news ?? FollowedSince.nothingNew(seen, now: .now)
        let figure = walletFollowedFigureWords(address, since: seen, moved: !moves.isEmpty)
        Button {
            DSHaptic.selection()
            chrome.openFollowedWallet(address)
        } label: {
            // **WEIGHT CARRIES THE FACT (§764; polish sweep 2026-12-07):**
            // Home says "2 new", so the rows with news say it in the primary
            // ink. A quiet row is its name alone: its section says "Quiet"
            // and the head says since when (Fable's pass, 2026-12-09).
            DSFeedRow(name: slot.name,
                      line: news.map { Text(verbatim: $0).foregroundStyle(DS.textPrimary) },
                      trailingBesideLine: true) {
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
            if let entry = AddressBook.shared.entry(for: address) {
                Button(role: .destructive) {
                    WalletUnwatch.perform(entry, context: modelContext, chrome: chrome, bridges: bridges)
                } label: {
                    Label(String(localized: "Stop following"), systemImage: "trash")
                }
            }
        }
    }

    /// A followed row's figure: what its money did since you looked when it
    /// moved (green or red), else what it holds, grey. Masked under Hide
    /// balances; nil with no reading.
    func walletFollowedFigureWords(_ address: String, since: Date, moved: Bool) -> (words: String, ink: Color)? {
        let samples = wallet.valueSamples(forAddress: address)
        if BalancePrivacy.shared.withheld { return samples.isEmpty ? nil : (BalancePrivacy.mask, DS.textSecondary) }
        if moved, let delta = FollowedSince.change(samples.map { (at: $0.at, usd: $0.usd) }, since: since),
           abs(delta) >= 1 {
            let words = (delta > 0 ? "+" : "−") + WalletValue.exactMoney(abs(delta))
            return (words, delta > 0 ? DS.confirmInk : DS.destructiveInk)
        }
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

    /// **A WALLET YOU FOLLOW, ON ITS OWN PAGE (prd §1969).** What it holds
    /// and what that did since you looked, the moves since then as rows,
    /// its three biggest holdings, then Send to it, its address, and the
    /// Bluesky account it is linked to. Read through the pick
    /// (`selectedWallet`), never your money's. Going back off it marks it
    /// looked at (`ShellChrome.walletGoBack`), so the news stands while you
    /// read it.
    @ViewBuilder
    func walletFollowedPage(all: [Thing], nextEventID: UUID?) -> some View {
        if let address = selectedWallet {
            let seen = FollowedNews.seenAt(address)
            // The list's own count, so the head's "26 moves" and the door's
            // "21 more" under five rows are one number.
            let moved = Self.walletMoves(all).filter { $0.capturedAt > seen }.count
            // Its head leads the page as its first row: no box (prd §1969).
            Section {
                walletFollowedFigure(address, seen: seen, moved: moved)
                    .walletListRow()
            }
            walletFollowedActivity(all, since: seen, nextEventID: nextEventID)
            walletFollowedHoldings
            walletFollowedActs(address)
        }
    }

    /// The three biggest holdings, then the door to the rest.
    @ViewBuilder
    private var walletFollowedHoldings: some View {
        let positions = (portfolioShown?.tokensOnly(appsApart: false).positions ?? [])
            .filter { $0.usd > 0 }.sorted { $0.usd > $1.usd }
        let total = positions.reduce(0) { $0 + $1.usd }
        if !positions.isEmpty {
            walletCard(WalletSection.holdings.label, glyph: WalletSection.holdings.glyph) {
                ForEach(positions.prefix(3)) { position in
                    WalletTokenRowLabel(position: position, total: total, move: nil)
                        .walletListRow()
                }
                if positions.count > 3 {
                    let rest = positions.count - 3
                    DSMoreRow(title: Text(verbatim: rest == 1 ? String(localized: "1 more token")
                                                              : String(localized: "\(rest) more tokens"))) {
                        withAnimation(DS.Motion.standard) { chrome.walletSection = .holdings }
                    }
                    .walletListRow()
                }
            }
        }
    }

    /// What it did since you looked, as rows under "New", then the door to
    /// the rest of them; with nothing new, its newest moves under Activity.
    @ViewBuilder
    private func walletFollowedActivity(_ all: [Thing], since seen: Date, nextEventID: UUID?) -> some View {
        let moves = Self.walletMoves(all)
        let fresh = moves.filter { $0.capturedAt > seen }
        let listed = fresh.isEmpty ? moves : fresh
        let stream = walletStream(listed, cap: 5)
        if !stream.rows.isEmpty {
            walletCard(fresh.isEmpty ? String(localized: "Activity") : String(localized: "New"),
                       glyph: WalletSection.activity.glyph) {
                // No day header under the section's name (user, 2026-12-07:
                // "Drop it"): "New" then "Today" was two heads on five rows.
                walletStreamSections(stream.rows, ownMoves: stream.ownMoves, headless: true,
                                     nextEventID: nextEventID, yours: false)
                if listed.count > 5 {
                    let rest = fresh.count - 5
                    let day = FollowedSince.since(seen, now: .now)
                    DSMoreRow(title: Text(verbatim: fresh.isEmpty ? String(localized: "All activity")
                                          : rest == 1 ? String(localized: "1 more since \(day)")
                                                      : String(localized: "\(rest) more since \(day)"))) {
                        withAnimation(DS.Motion.standard) { chrome.walletSection = .activity }
                    }
                    .walletListRow()
                } else if !fresh.isEmpty, moves.count > fresh.count {
                    DSMoreRow(title: Text("All activity")) {
                        withAnimation(DS.Motion.standard) { chrome.walletSection = .activity }
                    }
                    .walletListRow()
                }
            }
        }
    }

    /// Send to it (with an account of yours to send from), its address, and
    /// the Bluesky account a confirmed link joins it to.
    @ViewBuilder
    private func walletFollowedActs(_ address: String) -> some View {
        let name = walletFollowingSlots.first { WalletWatch.sameAddress($0.id, address) }?.name
            ?? WalletStore.shortAddress(address)
        let hex = wallet.resolvedForm(of: address) ?? address
        let bluesky = ContactIndexSources.contact(forKey: Identity.key(.wallet, hex))?
            .identities.first { $0.kind == .bluesky }
            .map { String($0.key.dropFirst(Identity.Kind.bluesky.prefix.count)) }
        Section {
            if YourAccountDemo.shownAddress != nil {
                DSDoorRow(icon: "arrow.up.right", title: Text(verbatim: String(localized: "Send to \(name)"))) {
                    DSHaptic.selection()
                    chrome.moveDraft = MoveSentence.sendDraft(to: hex)
                    chrome.moveTray = true
                }
                .walletListRow()
            }
            DSCopyRow(value: hex, label: "Copy address", sensitive: false)
                .walletListRow()
            if let bluesky {
                DSDoorRow(icon: "person.crop.circle", title: Text(verbatim: String(localized: "Also on Bluesky · @\(bluesky)"))) {
                    DSHaptic.selection()
                    feedSheet = .person(source: "Bluesky", handle: bluesky)
                }
                .walletListRow()
            }
        }
    }
}
