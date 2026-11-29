import SwiftUI

/// **THE SHARE BAND UNDER HOLDINGS' TOTAL (prd §2015).** One bar cut by
/// worth: the sections on Places (Accounts, Public, Private), the assets on
/// Assets. A segment is a button: on Places it shows that section alone and
/// a second tap opens them all; on Assets it opens that asset. Ink only, by
/// lightness (prd §524): the lit one whole, the rest receding.
struct HoldingsBand: View {
    struct Segment: Identifiable {
        let id: String
        let name: String
        var figure: String?
        let usd: Double
        /// The one picked: drawn whole and a touch taller.
        var lit = false
        /// Folded away, or not the one picked.
        var dim = false
        let act: () -> Void
    }

    let segments: [Segment]

    static let gap: CGFloat = 4
    /// At rest, each segment a step quieter than the one before it.
    private static let rest: [Double] = [1, 0.7, 0.5, 0.36, 0.26, 0.2]

    var body: some View {
        GeometryReader { geo in
            let widths = HoldingsAssets.bandWidths(segments.map(\.usd), width: Double(geo.size.width), gap: Double(Self.gap))
            HStack(spacing: Self.gap) {
                ForEach(Array(segments.enumerated()), id: \.element.id) { i, segment in
                    Button {
                        DSHaptic.selection()
                        withAnimation(DS.Motion.standard) { segment.act() }
                    } label: {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(DS.textPrimary)
                            .opacity(segment.dim ? 0.22 : segment.lit ? 1 : Self.rest[min(i, Self.rest.count - 1)])
                            .frame(height: segment.lit ? 14 : 10)
                            .frame(maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressSpring())
                    .frame(width: widths.indices.contains(i) ? CGFloat(widths[i]) : nil)
                    .accessibilityLabel(Text(verbatim: [segment.name, segment.figure].compactMap { $0 }.joined(separator: ". ")))
                    .accessibilityAddTraits(segment.lit ? [.isButton, .isSelected] : .isButton)
                }
            }
        }
        .frame(height: DS.Hit.min)
    }
}
