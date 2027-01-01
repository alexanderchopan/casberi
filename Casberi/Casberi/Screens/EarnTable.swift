import SwiftUI

/// One thing earning, or that could: a token or a pool in one place.
struct EarnTableRow: Identifiable {
    let id: String
    /// The place it earns in, by its card's id: "tacit", "pools", "aave", "olla".
    let place: String
    /// The place's name, said aloud: its mark alone says it on the page.
    let placeName: String
    /// The token or the pool ("ETH", "TAC/ETH", "Points").
    let name: String
    /// A grey word beside the name where the name alone is not enough: the
    /// network of a token one place takes on two, the day a farm's rate ends.
    var note: String? = nil
    /// Its rate ("3.8%"), or how fast points come ("1,366 a day").
    var earns: String? = nil
    /// What you have in it, in dollars.
    var have: String? = nil
    /// A deposit is in it that the table has not shown landing yet: what it
    /// said before, said until it gives (`EarnLanding`).
    var rises = false
    var was: String? = nil
    /// What it has earned you.
    var earned: String? = nil
    /// What it is worth, to order a place's rows and the places.
    var worth: Double = 0
    /// You have money in it.
    var held = false
    /// Nothing to move here now: said, and it does not answer.
    var dim = false
    var act: (() -> Void)? = nil
}

/// **EARN IS ONE TABLE.** A row is one thing earning, under Private or Public,
/// and three facts stand in the same columns on every row: what it earns, what
/// you have in it and what it has earned. A place is its mark and not its
/// name, because a name beside the token left no room for a column of rates,
/// and a place with several pools could then only say a range ("12–202%"),
/// which compares with nothing. Every row stands open for the same reason: a
/// rate is the one figure that cannot be summed for a row that is shut.
struct EarnTable: View {
    let rows: [EarnTableRow]
    /// Hide balances: the rates stand, the money does not.
    var mask: String? = nil

    /// A long place shows its biggest three; the rest are a tap away.
    @State private var whole: Set<String> = []
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var still
    @ScaledMetric(relativeTo: .subheadline) private var earnsWide: CGFloat = 48
    @ScaledMetric(relativeTo: .subheadline) private var haveWide: CGFloat = 74
    @ScaledMetric(relativeTo: .subheadline) private var earnedWide: CGFloat = 62

    /// Three columns leave a name no room from here up ("US…", and Points
    /// one letter): each row says its figures under its name instead.
    private var stacked: Bool { typeSize >= .xLarge }

    static let privately: Set<String> = ["tacit", "pools"]
    var body: some View {
        let groups = [(String(localized: "Private"), shown(rows.filter { Self.privately.contains($0.place) })),
                      (String(localized: "Public"), shown(rows.filter { !Self.privately.contains($0.place) }))]
            .filter { !$0.1.isEmpty }
        VStack(spacing: 0) {
            ForEach(Array(groups.enumerated()), id: \.offset) { g, group in
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    MoveGroupWord(group.0)
                    // The columns are named once, over the first group.
                    if g == 0, !stacked { heads }
                }
                .padding(.top, g == 0 ? 0 : DS.Space.s4)
                VStack(spacing: 0) {
                    ForEach(Array(group.1.enumerated()), id: \.element.id) { n, line in
                        card(line, n: n, of: group.1.count)
                            .offset(y: gives(line.id, after: n > 0 ? group.1[n - 1].id : nil))
                    }
                }
                // The first group shares Home's height, as Send's does.
                .environment(\.homeStack, g == 0 ? HomeStack(cards: group.1.count, lines: HomeHeadShape.lines) : HomeStack())
            }
        }
        .task(id: rows.filter(\.rises).map(\.id)) {
            let risen = rows.filter(\.rises).map(\.id)
            guard !risen.isEmpty else { return }
            // The page is in and still first.
            try? await Task.sleep(for: .seconds(DS.Motion.duration + 0.25))
            guard !Task.isCancelled else { return }
            // On its own: each row shown changes what this waits on, which
            // would cut the next one's landing short.
            Task { await EarnLanding.shared.land(risen, still: still) }
        }
    }

    /// How far a card gives as a deposit lands on it, and the one under it follows.
    private func gives(_ id: String, after: String?) -> CGFloat {
        guard let gives = EarnLanding.shared.gives else { return 0 }
        return gives == id ? HomeCardGives.dip : gives == after ? HomeCardGives.follows : 0
    }

    /// What a row holds, as it says it now.
    private func have(_ r: EarnTableRow) -> String? { r.rises ? r.was : r.have }

    // MARK: - Rows

    private enum Line: Identifiable {
        case row(EarnTableRow)
        case more(place: String, count: Int)
        var id: String {
            switch self {
            case .row(let r): r.id
            case .more(let place, _): "more|\(place)"
            }
        }
        var place: String {
            switch self {
            case .row(let r): r.place
            case .more(let place, _): place
            }
        }
    }

    /// A group's rows: its places by what is in them, each place's rows
    /// together, and a long place folded behind one row (`EarnRows.fold`).
    private func shown(_ rows: [EarnTableRow]) -> [Line] {
        var order: [String] = []
        for r in rows where !order.contains(r.place) { order.append(r.place) }
        let sum = { (place: String) in rows.filter { $0.place == place }.reduce(0) { $0 + $1.worth } }
        return order.sorted { sum($0) > sum($1) }.flatMap { place -> [Line] in
            let here = rows.filter { $0.place == place }
            let fold = EarnRows.fold(held: here.map(\.held), whole: whole.contains(place))
            return here.prefix(fold.shown).map(Line.row) + (fold.more > 0 ? [.more(place: place, count: fold.more)] : [])
        }
    }

    @ViewBuilder private func card(_ line: Line, n: Int, of count: Int) -> some View {
        if let band = Self.band(line.place) {
            HomePlaceCard(band: band, open: false, last: n == count - 1, shades: n > 0) {
                switch line {
                case .row(let row): self.row(row)
                case .more(let place, let count):
                    HomeHoldingLine(name: String(localized: "\(count) more"), nameInk: DS.textSecondary, quiet: true,
                                    act: { withAnimation(DS.Motion.standard) { _ = whole.insert(place) } }) {
                        DSPlaceMark(mark: Self.mark(place)).opacity(0.5)
                    }
                }
            } rows: { EmptyView() }
            // There from the first frame: Home's cards turn into them
            // (`CardTravel`), and ones still fading in were turned into blanks.
            .zIndex(Double(n))
        }
    }

    @ViewBuilder private func row(_ r: EarnTableRow) -> some View {
        let said = [r.placeName, r.name, r.note, r.earns.map { String(localized: "Earns \($0)") },
                    (mask ?? have(r)).map { String(localized: "You have \($0)") },
                    (r.earned.map { mask ?? $0 }).map { String(localized: "Earned \($0)") }].compactMap { $0 }.joined(separator: ". ")
        let line = HStack(spacing: HomeHoldingLine<Color>.gap) {
            DSPlaceMark(mark: Self.mark(r.place)).frame(width: DS.Mark.row, height: DS.Mark.row)
            if stacked {
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    name(r)
                    // No room for columns at this size: each figure says its own word.
                    cell(r.earns.map { String(localized: "Earns \($0)") })
                    cell((mask ?? have(r)).map { String(localized: "You have \($0)") })
                    cell(r.earned.map { String(localized: "Earned \(mask ?? $0)") })
                }
                .padding(.vertical, DS.Space.s1)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                name(r).frame(maxWidth: .infinity, alignment: .leading)
                // A rate in words (points a day) takes what the name leaves.
                HStack(spacing: 0) {
                    cell(r.earns).frame(minWidth: earnsWide, alignment: .trailing)
                    cell(mask ?? have(r)).frame(width: haveWide, alignment: .trailing)
                    cell(r.earned.map { mask ?? $0 }).frame(width: earnedWide, alignment: .trailing)
                }
                .layoutPriority(1)
            }
        }
        .frame(minHeight: HomeHoldingPitch.line)
        .contentShape(Rectangle())
        .opacity(r.dim ? 0.4 : 1)
        if let act = r.act, !r.dim {
            Button { DSHaptic.selection(); act() } label: { line }
                .buttonStyle(RowPress())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: said))
        } else {
            line.accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: said))
        }
    }

    /// The name, its grey word beside it while both fit, else under it.
    @ViewBuilder private func name(_ r: EarnTableRow) -> some View {
        let name = Text(verbatim: r.name).dsText(.heading20).fontWeight(.medium).cardInked(DS.textPrimary).lineLimit(1)
        if let note = r.note {
            let word = Text(verbatim: note).dsText(.label15).cardInked(DS.textSecondary).lineLimit(1)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) { name.fixedSize(); word.fixedSize() }
                VStack(alignment: .leading, spacing: 0) { name.minimumScaleFactor(0.7); word.minimumScaleFactor(0.7) }
                    .padding(.vertical, DS.Space.s1)
            }
        } else {
            name.minimumScaleFactor(0.7)
        }
    }

    /// A figure in its column: it keeps its right edge, and one too wide for
    /// the column (points a day) runs on to the left, never cut short.
    @ViewBuilder private func cell(_ words: String?) -> some View {
        if let words {
            Text(verbatim: words).dsText(.label15).monospacedDigit().cardInked(DS.textPrimary)
                .lineLimit(1).fixedSize()
                .contentTransition(still ? .opacity : .numericText())
        } else {
            Color.clear.frame(width: 0, height: 0)
        }
    }

    private var heads: some View {
        HStack(spacing: 0) {
            head(String(localized: "Earns")).frame(width: earnsWide, alignment: .trailing)
            head(String(localized: "You have")).frame(width: haveWide, alignment: .trailing)
            head(String(localized: "Earned")).frame(width: earnedWide, alignment: .trailing)
        }
        // The cells' own right edge, inside the card.
        .padding(.trailing, DS.Space.s4)
        .accessibilityHidden(true)
    }

    private func head(_ word: String) -> some View {
        Text(verbatim: word).dsText(.label15).foregroundStyle(DS.textSecondary).lineLimit(1).fixedSize()
    }

    // MARK: - A place's card and mark

    static func mark(_ place: String) -> String { place == "pools" ? "brand-privacy-pools" : "brand-\(place)" }

    private static func band(_ place: String) -> HomePlaceBand.Tint? {
        switch place {
        case "pools": HomePlaceBand.tint(FeedScreen.homePoolsPlace)
        case "tacit": HomePlaceBand.tint(FeedScreen.homeTacitPlace)
        case "aave": HomePlaceBand.aave
        case "olla": HomePlaceBand.olla
        default: nil
        }
    }
}
