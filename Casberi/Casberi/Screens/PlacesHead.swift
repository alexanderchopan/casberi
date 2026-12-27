import SwiftUI

/// **PLACES' HEAD (owner, 2026-12-10, the canvas's option C: "more refined
/// and minimal", "most visits most money as charts", "some surprise and
/// delight").** The typed head, then two sections that are charts:
///
/// - **Most money:** every place's name set on the type ramp at the size of
///   what it cost there, largest first, wrapping like a sentence; its whole
///   dollars beside it in grey. A place under a twentieth of the window is
///   grey. Type IS the chart, as the money is the Wallet's voice everywhere.
/// - **Most transactions (owner: "it's not most visits, its most
///   transactions"):** the four places paid most often, each with
///   its count, in one bubble.
///
/// A tap on a name or a transactions row turns the head into that place ("At
/// Whole Foods this month", its dollars, its transactions and share); the others
/// dim, and a second tap gives the month back. The names rise in, largest
/// first (`ChartEntrance`), once.
///
/// Under Hide balances the head is masked and Most money is not drawn: a
/// name's size would tell its dollars. A count is not money, so it stays.
struct PlacesHead: View {
    let places: [Spending.Place]
    let total: Double
    let caption: String
    /// "this month", "this week", "in November": the focused caption's tail.
    let when: String
    let mask: String?
    /// In Home's chat the sentence over it is the head, and a tap opens the
    /// place's charges.
    var onPlace: ((String) -> Void)? = nil

    @State private var focus: String?
    @State private var entered = false
    @State private var showsAll = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Charts need a few places to compare; under three the list says it.
    static let minimumPlaces = 3
    /// The transactions chart's rows.
    static let transactionRows = 4

    var body: some View {
        VStack(alignment: .leading, spacing: onPlace == nil ? DS.Space.s8 : DS.Space.s6) {
            if onPlace == nil {
                DSOpening { head }
                    .dsOpeningEdge()
            }
            if mask == nil, places.count >= Self.minimumPlaces {
                section(String(localized: "Most money")) { moneyWords }
            }
            if onPlace != nil {
                if places.count < Self.minimumPlaces { transactionRows }
                else { section(String(localized: "Most transactions")) { transactionRows } }
            } else if places.count >= Self.minimumPlaces {
                section(String(localized: "Most transactions")) { transactionList }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            guard !entered else { return }
            if reduceMotion { entered = true } else { withAnimation { entered = true } }
        }
        // A new window or account: the focused place may be gone.
        .onChange(of: places.map(\.name)) { _, names in
            if let focus, !names.contains(focus) { self.focus = nil }
        }
    }

    // MARK: The head

    private var focused: Spending.Place? {
        focus.flatMap { name in places.first { $0.name == name } }
    }

    @ViewBuilder
    private var head: some View {
        if let place = focused, mask == nil {
            DSTypedHead(caption: String(localized: "At \(place.name) \(when)"),
                        figure: AppleWalletRoom.money(place.usd, "USD"),
                        line: Self.focusLine(place, total: total))
        } else {
            let top = places.max { $0.usd < $1.usd }
            DSTypedHead(caption: caption,
                        figure: mask ?? AppleWalletRoom.money(total, "USD"),
                        line: mask == nil && places.count > 1
                            ? top.map { String(localized: "\(AppleWalletRoom.money($0.usd, "USD")) of it at \($0.name)") }
                            : nil)
        }
    }

    static func focusLine(_ place: Spending.Place, total: Double) -> String {
        let count = FeedScreen.statementTransactions(place.count)
        guard total > 0 else { return count }
        let share = Int((place.usd / total * 100).rounded())
        return share < 1 ? count : String(localized: "\(count) · \(share)% of places")
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            Text(verbatim: title)
                .dsText(onPlace == nil ? .heading24 : .label15)
                .foregroundStyle(onPlace == nil ? DS.textPrimary : DS.textSecondary)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func toggle(_ name: String) {
        DSHaptic.selection()
        if let onPlace { onPlace(name); return }
        withAnimation(DS.Motion.standard) { focus = focus == name ? nil : name }
    }

    private func dimmed(_ name: String) -> Bool { focus != nil && focus != name }

    // MARK: Most money

    private var byMoney: [Spending.Place] { places.sorted { $0.usd > $1.usd } }

    /// The rung a place's name takes: the ramp's own steps, by the square
    /// root of its dollars against the largest, so area reads as money.
    static func rung(_ usd: Double, largest: Double) -> DSTextStyle {
        guard largest > 0 else { return .heading20 }
        let t = (usd / largest).squareRoot()
        switch t {
        case 0.9...: return .heading40
        case 0.7..<0.9: return .heading34
        case 0.55..<0.7: return .heading28
        case 0.42..<0.55: return .heading24
        case 0.3..<0.42: return .heading20
        default: return .heading20
        }
    }

    private var moneyWords: some View {
        let ranked = byMoney
        let largest = ranked.first?.usd ?? 0
        return BaselineFlow(spacing: DS.Space.s3, lineSpacing: DS.Space.s1) {
            ForEach(Array(ranked.enumerated()), id: \.element.name) { i, place in
                let quiet = total > 0 && place.usd / total < 0.05
                Button { toggle(place.name) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: DS.Space.s1) {
                        Text(verbatim: place.name)
                            .dsText(Self.rung(place.usd, largest: largest))
                            .foregroundStyle(quiet ? DS.textSecondary : DS.textPrimary)
                            .lineLimit(1)
                        Text(verbatim: MoveSentence.money(place.usd, whole: true))
                            .dsText(.label15).monospacedDigit()
                            .foregroundStyle(DS.textSecondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .opacity(dimmed(place.name) ? 0.28 : 1)
                .opacity(entered ? 1 : 0)
                .offset(y: entered ? 0 : 10)
                .animation(reduceMotion ? nil : ChartEntrance.arrive(index: i), value: entered)
                .accessibilityLabel(Text(verbatim: "\(place.name), \(AppleWalletRoom.money(place.usd, "USD"))"))
                .accessibilityAddTraits(focus == place.name ? .isSelected : [])
            }
        }
    }

    // MARK: Most transactions

    private var frequent: [Spending.Place] {
        Array(places
            .sorted { ($0.count, $0.usd) > ($1.count, $1.usd) }
            .prefix(showsAll ? places.count : Self.transactionRows))
    }

    /// **NO DOTS (owner, 2026-12-15: "it shows dots for how many … b/c it
    /// says to the right how many they have").** Three dots over "3
    /// transactions" was one fact twice. A list, so it stands in a bubble;
    /// Most money is words set as a picture and stays on the page.
    private var transactionList: some View {
        transactionRows.dsListCard(vertical: DS.Space.s3)
    }

    private var transactionRows: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(frequent, id: \.name) { place in
                Button { toggle(place.name) } label: {
                    HStack(spacing: DS.Space.s3) {
                        PlaceFace(place: place)
                        Text(verbatim: place.name)
                            .dsText(.body20).foregroundStyle(DS.textPrimary).lineLimit(1)
                        Spacer(minLength: DS.Space.s2)
                        Text(verbatim: FeedScreen.statementTransactions(place.count))
                            .dsText(.label15).foregroundStyle(DS.textSecondary).lineLimit(1)
                    }
                    // Linked's one-line rows' height: one list, one rhythm.
                    .frame(minHeight: DSFeed.headHeight + 2 * FeedScreen.rowAir)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .opacity(dimmed(place.name) ? 0.28 : 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(place.name), \(FeedScreen.statementTransactions(place.count))"))
                .accessibilityAddTraits(focus == place.name ? [.isButton, .isSelected] : .isButton)
            }
            // Under Hide balances Most money is not drawn, so the rest are
            // reached here.
            if onPlace != nil, mask != nil, !showsAll, places.count > Self.transactionRows {
                Button {
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) { showsAll = true }
                } label: {
                    Text("\(places.count - Self.transactionRows) more").dsText(.label15).foregroundStyle(DS.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: DSFeed.headHeight + 2 * FeedScreen.rowAir, alignment: .leading)
                        .contentShape(Rectangle().inset(by: -DS.Space.hair))
                }
                .buttonStyle(RowPress())
            }
        }
    }
}

/// A place's lead: its holder's face when it is only an address, else the
/// merchant's mark or its letter. Places' rows and its transactions chart share it.
struct PlaceFace: View {
    let place: Spending.Place

    var body: some View {
        if let address = place.address {
            WalletFace(address: address, size: DS.Face.row, circular: true)
        } else {
            SubscriptionFace(name: place.name)
        }
    }
}

/// Words flowing like a sentence, each line sharing its first baseline, so
/// a large name and a small one beside it sit on one line of type (Places'
/// Most money). `FlowLayout` aligns tops, which Move's sentence wants.
private struct BaselineFlow: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat

    private struct Line { var items: [(Int, CGSize, CGFloat)] = []; var ascent: CGFloat = 0; var descent: CGFloat = 0 }

    private func lines(_ subviews: Subviews, width: CGFloat) -> [Line] {
        var out: [Line] = [Line()]
        var x: CGFloat = 0
        for (i, view) in subviews.enumerated() {
            let d = view.dimensions(in: .unspecified)
            let size = CGSize(width: min(d.width, width), height: d.height)
            if x + size.width > width, x > 0 { out.append(Line()); x = 0 }
            let base = d[.firstTextBaseline]
            out[out.count - 1].items.append((i, size, base))
            out[out.count - 1].ascent = max(out[out.count - 1].ascent, base)
            out[out.count - 1].descent = max(out[out.count - 1].descent, size.height - base)
            x += size.width + spacing
        }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let ls = lines(subviews, width: width)
        let h = ls.reduce(0) { $0 + $1.ascent + $1.descent } + lineSpacing * CGFloat(max(ls.count - 1, 0))
        return CGSize(width: width.isFinite ? width : ls.map { $0.items.reduce(0) { $0 + $1.1.width + spacing } }.max() ?? 0, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(subviews, width: proposal.width ?? bounds.width) {
            var x = bounds.minX
            for (i, size, base) in line.items {
                subviews[i].place(at: CGPoint(x: x, y: y + line.ascent - base), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += line.ascent + line.descent + lineSpacing
        }
    }
}
