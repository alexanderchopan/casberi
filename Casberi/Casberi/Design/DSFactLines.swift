import SwiftUI

/// **FACTS BREAK AT A SEAM (2026-12-23).** A run of facts joined by " · "
/// ("0.29 ETH · Ethereum · 1.5% on Aave · earned 0.0018 ETH · Privacy
/// Pools") wrapped wherever the words ran out, so a line ended on a loose
/// dot or split a fact in two. One line where it fits; else two, the first
/// as full as it can be, each a whole number of facts and no dot at either
/// end of a line. Past two lines it wraps as plain text does.
struct DSFactLines: View {
    let facts: [String]
    var style: DSTextStyle = .body20

    static let seam = " · "

    init(_ line: String, style: DSTextStyle = .body20) {
        self.facts = line.components(separatedBy: Self.seam).filter { !$0.isEmpty }
        self.style = style
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            whole(facts[...])
            ForEach(Self.splits(facts.count), id: \.self) { cut in
                VStack(alignment: .leading, spacing: 0) {
                    whole(facts[..<cut])
                    whole(facts[cut...])
                }
            }
            Text(verbatim: facts.joined(separator: Self.seam))
                .dsText(style)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: facts.joined(separator: ", ")))
    }

    /// Where a run of `count` facts may break, the fullest first line first.
    static func splits(_ count: Int) -> [Int] {
        count < 2 ? [] : Array((1..<count).reversed())
    }

    private func whole(_ run: ArraySlice<String>) -> some View {
        Text(verbatim: run.joined(separator: Self.seam))
            .dsText(style)
            .lineLimit(1)
            .fixedSize()
    }
}
