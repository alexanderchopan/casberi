import SwiftUI
import SwiftData

/// Every wallet transaction, day by day — the page behind the Wallet feed's
/// "See all" (2026-07-20, the surface split).
///
/// The feed previews five and stops; an unbounded stream at the head of a
/// screen that also carries the balance, warnings, holdings and DeFi reads
/// buried all four. So the stream got a door instead of a scroll: the feed
/// answers "anything new?", this page answers "show me everything".
///
/// Scoped by the same wallet the feed was scoped to — arriving here from a
/// wallet-scoped feed keeps that scope rather than silently widening it.
struct WalletHistoryScreen: View {
    /// Inside a sheet's stack the next step pushes.
    @Environment(\.dsInSheetStack) private var inSheetStack
    /// nil = every watched wallet (the feed's "All" chip).
    let scope: String?

    @Environment(\.modelContext) private var modelContext
    @Bindable private var wallet = WalletStore.shared
    @State private var sheetThing: Thing?

    @Query(WalletHistoryScreen.descriptor) private var all: [Thing]

    /// Unlimited on purpose. This IS the "everything" page, and the door that
    /// opens it wears a count taken from the feed's own unlimited query — a
    /// fetchLimit here would let "See all · 700" open a page showing 500 with
    /// nothing saying so. The feed already holds every Thing in memory, so the
    /// cap bought no memory back either; the five-row preview is what keeps
    /// the common case cheap.
    /// Every source the Wallet room reads (step 4) — its own rows
    /// and every app it folded in — so the door's count and this list agree.
    private static var descriptor: FetchDescriptor<Thing> {
        let members = RoomAccounts.roomSources(CategoryFold.walletRoom)
        return FetchDescriptor<Thing>(
            predicate: #Predicate { members.contains($0.source) },
            sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
    }

    private var visible: [Thing] {
        // What happened, never a state: Home's Transactions
        // filter, so the door's count opens the list it counts.
        let moves = FeedScreen.walletMoves(all.live)
        guard let scope else { return Self.ownMovesOnce(moves) }
        // An app the Wallet's menu picked: its own rows.
        if let seat = RoomAccounts.seat(scope, in: CategoryFold.walletRoom) {
            return moves.filter { $0.source == seat.source }
        }
        // Through the resolution cache, not a raw compare — things carry the
        // resolved hex, the scope is the watched spelling (2026-07-20).
        return moves.filter { wallet.scopeMatches($0.walletAddress, scope: scope) }
    }

    /// A move between two wallets you watch lands once from each side, under
    /// one name: on the list of everything it is one row, as on the month's.
    private static func ownMovesOnce(_ moves: [Thing]) -> [Thing] {
        var said = Set<String>()
        return moves.filter { thing in
            guard thing.transferDirection == nil, thing.title.hasPrefix("Moved "),
                  let hash = MoneyReceipt.txHash(inLink: thing.content) else { return true }
            return said.insert(hash + thing.title).inserted
        }
    }

    /// Day groups, newest first — the same grammar the feed's stream uses, so
    /// the page reads as a continuation of it rather than a different list.
    private var groups: [(String, [Thing])] {
        var order: [String] = []
        var byDay: [String: [Thing]] = [:]
        for thing in visible {
            let label = Self.dayLabel(thing.capturedAt)
            if byDay[label] == nil { order.append(label) }
            byDay[label, default: []].append(thing)
        }
        return order.map { ($0, byDay[$0] ?? []) }
    }

    private static let calendar = Calendar.current

    private static func dayLabel(_ date: Date) -> String {
        if calendar.isDateInToday(date) { return String(localized: "Today") }
        if calendar.isDateInYesterday(date) { return String(localized: "Yesterday") }
        return FeedScreen.dayWord(date)
    }

    private var title: String {
        if let seat = RoomAccounts.seat(scope, in: CategoryFold.walletRoom) { return seat.name }
        guard let scope, let label = wallet.label(forAddress: scope) else {
            return String(localized: "Transactions")
        }
        return label
    }

    var body: some View {
        List {
            // **THE PAGE OPENS AS EVERY PAGE DOES (owner, 2026-12-24).** It
            // was the last Wallet page under a system large title, with a
            // two-sentence empty block: its name is a row, and an empty page
            // says so in the opening card.
            Section {
                if !inSheetStack {
                    DSRoomTitleRow(title: title).dsRoomTitleListRow()
                }
                // No count over the list: how many there are tells you
                // nothing about your money.
                if visible.isEmpty {
                    DSOpening(spacing: DS.Space.s1) {
                        Text("Nothing here yet")
                            .dsText(.heading24).foregroundStyle(DS.textPrimary)
                    }
                    .dsOpeningEdge()
                    .listRowInsets(EdgeInsets(top: DS.Space.s1, leading: DSRoomChassis.rowInset,
                                              bottom: DS.Space.s1, trailing: DSRoomChassis.rowInset))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }
            if !visible.isEmpty {
                ForEach(groups, id: \.0) { label, rows in
                    Section {
                        // The day is a row, not a header: a plain
                        // list pins headers over the rows scrolling under them.
                        Text(verbatim: label).dsText(.heading20).foregroundStyle(DS.headInk)
                            .accessibilityAddTraits(.isHeader)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: DS.Space.s6, leading: DSRoomChassis.rowInset,
                                                      bottom: DS.Space.s1, trailing: DSRoomChassis.rowInset))
                        ForEach(rows.keyed) { row in
                            // Corollary 3 (build 176) — see `ThingRowKeying`.
                            if let thing = row.live {
                                Button { sheetThing = thing } label: {
                                    WalletHistoryRow(thing: thing,
                                                     walletLabel: walletLabel(thing))
                                }
                                .buttonStyle(RowPress())
                                // Nothing draws a line (design law, zero
                                // exceptions) — a List hands out separators by
                                // default, so every row here opts out explicitly.
                                .listRowSeparator(.hidden)
                                // No card per row (2026-07-25). This page
                                // is the room's longest list, and the list card row
                                // gave all 128 transactions an opaque surface and a
                                // shadow each — a stack of parcels where the day
                                // header is already doing the grouping. The rows sit
                                // on the page now; the header separates them.
                                .listRowBackground(Color.clear)
                                // The insets go WITH the cards. A List sizes its
                                // default row insets for a card's own body, so
                                // keeping them over a bare row left ~95pt of air
                                // per transaction and the page read as a list of
                                // ghosts. The row's own `walletRowPitch` is the
                                // rhythm now.
                                // The rows' column, as Transactions' (2026-12-24: 16).
                                .listRowInsets(EdgeInsets(top: 0, leading: DSRoomChassis.rowInset,
                                                          bottom: 0, trailing: DSRoomChassis.rowInset))
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .dsAdaptiveContentWidth()
        // A Wallet page stands at the airier pitch (B1, 2026-12-10).
        .environment(\.dsAiryRows, true)
        .dsPageBackground()
        .dsSoftScrollEdges()
        .navigationTitle(Text(verbatim: title))
        .toolbar(inSheetStack ? .automatic : .hidden, for: .navigationBar)
        .dsOneSheet(item: $sheetThing, pushes: { _ in inSheetStack }) { ThingSheetView(thing: $0) }
    }

    /// Which watched wallet a transaction came from — only when more than one
    /// is watched AND the page isn't already scoped to one (in both other
    /// cases the answer is on the title, and repeating it per row is noise).
    private func walletLabel(_ thing: Thing) -> String? {
        guard scope == nil, wallet.addresses.count > 1 else { return nil }
        // A move between two of them names both already.
        if thing.transferDirection == nil, thing.title.hasPrefix("Moved ") { return nil }
        return wallet.label(forAddress: thing.walletAddress)
    }
}

/// One transaction line — the room's shared row anatomy, with the
/// thing's own `KindGlyph` as its mark. Flat by construction: this page is a
/// long list, so the row stays a single shallow body rather than routing
/// through the generic widget path (the §gotchas render-depth lesson, applied
/// by default) — `DSFeedRow` is itself a plain HStack, so it costs no depth.
///
/// The title WRAPS here (unlike the room's label-ish rows): a transaction
/// title is a sentence — "Received 0.42 ETH from coinbase.eth" — and the tail
/// of it is the part worth reading.
private struct WalletHistoryRow: View {
    let thing: Thing
    let walletLabel: String?

    /// Liveness guard (build 188 — see `ThingRowKeying.swift`). SwiftUI
    /// re-evaluates a LEAF view's body on the model's own observation,
    /// independent of the parent that made it, so a guard in the parent's
    /// `ForEach` closure cannot protect a row already in the tree. The
    /// original body moved to `liveBody`; everything it reads now sits behind
    /// this check.
    var body: some View {
        if thing.isLive { liveBody }
    }

    @ViewBuilder private var liveBody: some View {
        // What this row DID, not what kind it is. Every row on this
        // page is `.transaction`, so the kind's own `⇄` in the kind's own
        // amber was a column of one repeated mark — see `WalletActionMark` for
        // what it may read and what it refuses to guess.
        let act = WalletActionMark.action(direction: thing.transferDirection,
                                          sourceRef: thing.sourceRef)
        // The feed row's anatomy (`DSFeedRow`) at the Wallet's pitch
        // (`walletRowPitch`), the transaction's own mark in the lead. Who
        // carried it rides the glyph's corner, never leads.
        let moved = MovedStage(thing), trade = SwapStage(thing)
        DSFeedRow(name: moved != nil ? String(localized: "Moved") : trade.map(Self.tradeName) ?? titleText,
                  line: (moved?.pair ?? walletLabel).map { Text(verbatim: $0) },
                  lineLines: 1,
                  trailingBesideLine: true) {
            WalletMarkView(mark: .kind(thing.kind, flagged: thing.isFlagged,
                                       symbol: act.symbol, tint: Color(hex: act.hex),
                                       badge: ProtocolMark.mark(counterparty: thing.transferCounterparty,
                                                                venue: thing.transferVenue,
                                                                source: thing.source)),
                           size: DS.Mark.row)
        } trailing: {
            VStack(alignment: .trailing, spacing: 1) {
                // THE AMOUNT IS A FIGURE, NOT PART OF THE SENTENCE.
                // It sat inside the title here — "Received 0.42 ETH from
                // coinbase.eth" at the title rung — while the SAME transaction
                // in the Wallet room draws it as a signed figure in this slot.
                // One room, one pushed screen, two grammars for one fact.
                if let plain = moved?.shown ?? trade.map(Self.tradeFigure) {
                    // It stayed yours, or came in for what went out: no sign
                    // and no colour.
                    Text(verbatim: plain)
                        .dsText(.price20).fontWeight(.medium).foregroundStyle(DS.textPrimary)
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                } else if let money = moneyAmount {
                    // `BandRow`'s rung: one size at a row's right.
                    Text(money.text)
                        // Transactions' figure rung (2026-12-24: it was 15).
                        .dsText(.price20).fontWeight(money.received ? .semibold : .medium)
                        .foregroundStyle(money.received ? DS.confirmInk : DS.textPrimary)
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                }
                Text(shortTime(thing.capturedAt))
                    .dsText(.subhead15).foregroundStyle(DS.textTertiary)
                    .monospacedDigit()
            }
        }
        .walletRowPitch()
        .contentShape(Rectangle())
    }

    /// A trade in the receipts' words, "RNBW for ETH", with what came in at the
    /// edge: both amounts in the name took it to a second line.
    private static func tradeName(_ trade: SwapStage) -> String {
        let out = MoneyReceipt.split(trade.outAmount).unit ?? trade.outAmount
        let into = MoneyReceipt.split(trade.inAmount).unit ?? trade.inAmount
        return String(localized: "\(out) for \(into)")
    }

    private static func tradeFigure(_ trade: SwapStage) -> String {
        BalancePrivacy.shared.amount(trade.inAmount, unit: MoneyReceipt.split(trade.inAmount).unit)
    }

    /// The signed amount, when this row really moved a token — `BandRow`'s own
    /// rule and its own guard conditions. Nil for everything else,
    /// which is why the trailing slot degrades to just the time.
    private var moneyAmount: (text: String, received: Bool)? {
        guard let direction = thing.transferDirection,
              let amount = thing.transferAmount, !amount.isEmpty,
              direction == "received" || direction == "sent" else { return nil }
        let received = direction == "received"
        return ("\(received ? "+" : "−")\(amount)", received)
    }

    /// The title with the amount taken OUT once the column is saying it —
    /// `BandRow.titleText`'s rule, verbatim, including why it is display-only:
    /// `thing.title` is untouched, so search, Spotlight and the sheet all still
    /// read the full sentence. Printing the figure twice was the first thing
    /// that looked wrong on screen when the money column was added there.
    ///
    /// It reads `WalletValue.title` first, so the hidden-balance mask still governs: a
    /// hidden balance is masked before this ever looks for a number to remove.
    private var titleText: String {
        let base = WalletValue.title(thing)
        guard moneyAmount != nil, let amount = thing.transferAmount,
              let range = base.range(of: " \(amount)") else { return base }
        // "Blue Bottle · $6.50" leaves its dot behind.
        let rest = base.replacingCharacters(in: range, with: "")
        return rest.hasSuffix(" ·") ? String(rest.dropLast(2)) : rest
    }

    private func shortTime(_ date: Date) -> String {
        let s = Date.now.timeIntervalSince(date)
        if s < 3600 { return "\(max(1, Int(s / 60)))m" }
        if s < 86_400 { return "\(Int(s / 3600))h" }
        return "\(Int(s / 86_400))d"
    }
}
