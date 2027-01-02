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
    /// What you have in it, in dollars: "$0" where that was read and there is
    /// nothing, nil where it is not known.
    var have: String? = nil
    /// A deposit is in it that the table has not shown landing yet: what it
    /// said before, said until it gives (`EarnLanding`).
    var rises = false
    var was: String? = nil
    /// What it has earned you; nil where it is not known, or nothing is in it.
    var earned: String? = nil
    /// What it is worth, to order a place's rows and the places, and what it
    /// was worth before a deposit not shown landing yet.
    var worth: Double = 0
    var wasWorth: Double? = nil
    /// You have money in it, and no price to say how much.
    var unread = false
    /// You have money in it.
    var held = false
    /// Nothing to move here now: said, and it does not answer.
    var dim = false
    var act: (() -> Void)? = nil
}

/// Where money earns: in the open, or privately.
enum EarnSide: String, CaseIterable, Identifiable {
    case privately = "private", publicly = "public"

    var id: String { rawValue }
    var name: String { self == .privately ? String(localized: "Private") : String(localized: "Public") }
    func has(_ row: EarnTableRow) -> Bool { ["tacit", "pools"].contains(row.place) == (self == .privately) }

    /// Its card, before its table: whose places these are, and what you have
    /// in them. No rate: two places' rates add up to nothing, and a range
    /// ("12–202%") compares with nothing.
    func card(_ rows: [EarnTableRow], mask: String?, gives: String?, act: @escaping () -> Void) -> MoveChoiceCards.Choice {
        let here = rows.filter(has)
        var places: [String] = []
        for r in here.sorted(by: { $0.worth > $1.worth }) where !places.contains(r.place) { places.append(r.place) }
        let have = here.reduce(0) { $0 + ($1.wasWorth ?? $1.worth) }
        return .init(id: id, name: name, word: String(localized: "Choose"),
                     // Short by what has no price yet, a sum would be wrong: a dash.
                     figure: here.contains(where: \.unread) ? mask ?? "–" : have > 0 ? mask ?? MoveSentence.money(have, whole: true) : nil,
                     dim: here.allSatisfy(\.dim), gives: gives.map { id in here.contains { $0.id == id } } ?? false,
                     faces: places.map { .image(EarnTable.mark($0)) }, hint: String(localized: "Shows what earns"), act: act)
    }
}

/// A row as tall as its card's share of Home's height, as every card's is.
private struct EarnRowTall: ViewModifier {
    @Environment(\.homeHoldingTall) private var tall
    @ScaledMetric(relativeTo: .title3) private var pitch: CGFloat = HomeHoldingPitch.line

    func body(content: Content) -> some View { content.frame(minHeight: pitch * tall) }
}

/// **ONE SIDE OF EARN, AS A TABLE.** A row is one thing earning, and three
/// facts stand in the same columns on every row: what it earns, what
/// you have in it and what it has earned. A place is its mark and not its
/// name, because a name beside the token left no room for a column of rates,
/// and a place with several pools could then only say a range ("12–202%"),
/// which compares with nothing. Every row stands open for the same reason: a
/// rate is the one figure that cannot be summed for a row that is shut.
struct EarnTable: View {
    let side: EarnSide
    /// This side's rows.
    let rows: [EarnTableRow]
    /// Hide balances: the rates stand, the money does not.
    var mask: String? = nil

    /// A long place shows its biggest three; the rest are a tap away.
    @State private var whole: Set<String> = []
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var still
    /// As wide as their words and no wider: on a 375pt iPhone that is what
    /// leaves room for "ETH/cUSD" at its full size.
    @ScaledMetric(relativeTo: .subheadline) private var earnsWide: CGFloat = 42
    @ScaledMetric(relativeTo: .subheadline) private var haveWide: CGFloat = 70
    @ScaledMetric(relativeTo: .subheadline) private var earnedWide: CGFloat = 57

    /// Three columns leave a name no room from here up ("US…", and Points
    /// one letter): each row says its figures under its name instead.
    private var stacked: Bool { typeSize >= .xLarge }

    var body: some View {
        let lines = shown(rows), noted = !stacked && rows.contains { $0.note != nil }
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                MoveGroupWord(side.name)
                if !stacked { heads }
            }
            VStack(spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.element.id) { n, line in
                    card(line, n: n, of: lines.count, noted: noted)
                        .offset(y: gives(line.id, after: n > 0 ? lines[n - 1].id : nil))
                }
            }
            // They share Home's height, as Send's do.
            .environment(\.homeStack, HomeStack(cards: lines.count, lines: HomeHeadShape.lines))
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

    /// Its rows: its places by what is in them, each place's rows
    /// together, and a long place folded behind one row (`EarnRows.fold`).
    private func shown(_ rows: [EarnTableRow]) -> [Line] {
        var order: [String] = []
        for r in rows where !order.contains(r.place) { order.append(r.place) }
        let sum = { (place: String) in rows.filter { $0.place == place }.reduce(0) { $0 + $1.worth } }
        return order.sorted { sum($0) > sum($1) }.flatMap { place -> [Line] in
            let here = rows.filter { $0.place == place }
            let fold = EarnRows.fold(held: here.map(\.held), whole: whole.contains(place) || rows.count <= EarnRows.fits)
            return here.prefix(fold.shown).map(Line.row) + (fold.more > 0 ? [.more(place: place, count: fold.more)] : [])
        }
    }

    @ViewBuilder private func card(_ line: Line, n: Int, of count: Int, noted: Bool) -> some View {
        if let band = Self.band(line.place) {
            HomePlaceCard(band: band, open: false, last: n == count - 1, shades: n > 0) {
                switch line {
                case .row(let row): self.row(row, noted: noted)
                case .more(let place, let count):
                    self.row(EarnTableRow(id: line.id, place: place, placeName: "", name: String(localized: "\(count) more"),
                                          act: { withAnimation(DS.Motion.standard) { _ = whole.insert(place) } }), noted: noted, folds: true)
                }
            } rows: { EmptyView() }
            // There from the first frame: Home's cards turn into them
            // (`CardTravel`), and ones still fading in were turned into blanks.
            .zIndex(Double(n))
        }
    }

    /// `folds`: the grey row the rest of a place stands behind, which has no figures.
    @ViewBuilder private func row(_ r: EarnTableRow, noted: Bool, folds: Bool = false) -> some View {
        let said = [r.placeName.isEmpty ? nil : r.placeName, r.name, r.note, r.earns.map { String(localized: "Earns \($0)") },
                    have(r).map { mask ?? $0 }.map { String(localized: "You have \($0)") },
                    (r.earned.map { mask ?? $0 }).map { String(localized: "Earned \($0)") }].compactMap { $0 }.joined(separator: ". ")
        let line = HStack(spacing: HomeHoldingLine<Color>.gap) {
            DSPlaceMark(mark: Self.mark(r.place)).opacity(folds ? 0.5 : 1).frame(width: DS.Mark.row, height: DS.Mark.row)
            if folds {
                name(r, ink: DS.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
            } else if stacked {
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    name(r)
                    // No room for columns at this size: each figure says its own word.
                    cell(r.earns.map { String(localized: "Earns \($0)") })
                    cell(r.held ? have(r).map { mask ?? $0 }.map { String(localized: "You have \($0)") } : nil)
                    cell(r.earned.map { String(localized: "Earned \(mask ?? $0)") })
                }
                .padding(.vertical, DS.Space.s1)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: DS.Space.s1) {
                    // Where one row says its network or its day, every row is as
                    // tall, so a table never steps from one height to another.
                    ZStack(alignment: .leading) {
                        if noted { name("A", note: " ").hidden().accessibilityHidden(true) }
                        name(r)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // A rate in words (points a day) takes what the name leaves.
                    // What is not known is a dash, as in Make private's table: a
                    // blank read as a table that had not loaded. Six figures
                    // are wider than their column: they push, never cover.
                    HStack(spacing: 0) {
                        cell(r.earns ?? "–").frame(minWidth: earnsWide, alignment: .trailing)
                        cell(have(r).map { mask ?? $0 } ?? (r.held && !r.unread ? nil : "–"), quiet: !r.held)
                            .padding(.leading, DS.Space.s1).frame(minWidth: haveWide, alignment: .trailing)
                        cell(r.earned.map { mask ?? $0 } ?? (r.held ? "–" : nil))
                            .padding(.leading, DS.Space.s1).frame(minWidth: earnedWide, alignment: .trailing)
                    }
                    .layoutPriority(1)
                }
            }
        }
        .modifier(EarnRowTall())
        .contentShape(Rectangle())
        .opacity(r.dim ? 0.4 : 1)
        if let act = r.act, !r.dim {
            Button { DSHaptic.selection(); act() } label: { line }
                .buttonStyle(RowPress())
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(Text(verbatim: said))
        } else {
            line.accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: said))
        }
    }

    private func name(_ r: EarnTableRow, ink: Color = DS.textPrimary) -> some View { name(r.name, note: r.note, ink: ink) }

    /// The name, and its grey word under it. Never beside it where it fits:
    /// "Base" did and "Ethereum" did not, and one place's rows stood two ways.
    /// Beside the columns it is the figures' size: a step larger, a pair
    /// shrank to fit and the token above it did not.
    private func name(_ words: String, note: String?, ink: Color = DS.textPrimary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: words).dsText(stacked ? .heading20 : .label15).fontWeight(.medium).cardInked(ink)
                .lineLimit(1).minimumScaleFactor(0.7).layoutPriority(1)
            if let note { Text(verbatim: note).dsText(.label15).cardInked(DS.textSecondary).lineLimit(1).minimumScaleFactor(0.7) }
        }
        .padding(.vertical, note == nil ? 0 : DS.Space.s1)
    }

    /// A figure in its column: it keeps its right edge, and one too wide for
    /// the column (points a day) runs on to the left, never cut short.
    @ViewBuilder private func cell(_ words: String?, quiet: Bool = false) -> some View {
        if let words {
            Text(verbatim: words).dsText(.label15).monospacedDigit().cardInked(quiet ? DS.textSecondary : DS.textPrimary)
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
