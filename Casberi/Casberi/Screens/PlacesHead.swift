import SwiftUI

/// **WHERE A MONTH'S MONEY WENT, AS WORDS.** Every place's name set on the
/// type ramp at the size of its share, largest first, its dollars small
/// beside it: the biggest is read first because it is the biggest. A tap
/// on a name opens that place's charges.
///
/// Under Hide balances every name is one size and wears no figure: a name's
/// size is its money.
struct PlaceWords: View {
    let places: [Spending.Place]
    let total: Double
    let mask: String?
    let open: (String) -> Void

    @State private var entered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
        default: return .heading20
        }
    }

    var body: some View {
        let ranked = places.sorted { $0.usd > $1.usd }
        let largest = ranked.first?.usd ?? 0
        BaselineFlow(spacing: DS.Space.s3, lineSpacing: DS.Space.s1) {
            ForEach(Array(ranked.enumerated()), id: \.element.name) { i, place in
                let quiet = total > 0 && place.usd / total < 0.05
                Button {
                    DSHaptic.selection()
                    open(place.name)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: DS.Space.s1) {
                        Text(verbatim: place.name)
                            .dsText(mask == nil ? Self.rung(place.usd, largest: largest) : .heading20)
                            .foregroundStyle(quiet && mask == nil ? DS.textSecondary : DS.textPrimary)
                            .lineLimit(1)
                        if mask == nil {
                            Text(verbatim: MoveSentence.money(place.usd, whole: true))
                                .dsText(.label15).monospacedDigit()
                                .foregroundStyle(DS.textSecondary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .opacity(entered ? 1 : 0)
                .offset(y: entered ? 0 : 10)
                .animation(reduceMotion ? nil : ChartEntrance.arrive(index: i), value: entered)
                .accessibilityLabel(Text(verbatim: mask == nil ? "\(place.name), \(AppleWalletRoom.money(place.usd, "USD"))" : place.name))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            guard !entered else { return }
            if reduceMotion { entered = true } else { withAnimation { entered = true } }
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
