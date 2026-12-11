import SwiftUI

/// **WHERE IT SITS, DRAWN (2026-12-11, `Model/HoldingsWhere.swift`).** Two
/// treemaps, Private over Public, each side as tall as its share of the
/// money and each block as big as what that network holds. Private's blocks
/// are the pick's hue, deepest for the biggest; Public's are the words' ink.
/// A block's words are its network and its dollars, only where they fit.
/// No axis, no range: the line at the top of the page is the one about time.
/// A press on a side opens Holdings on that side's view, the list by place.
struct HoldingsWhereMap: View {
    let privateBlocks: [HoldingsWhere.Block]
    let publicBlocks: [HoldingsWhere.Block]
    let open: (_ isPrivate: Bool) -> Void

    /// The two sides share this much height, by their money.
    static let budget: CGFloat = 300
    /// A side never shorter than this, whatever its share.
    static let sideFloor: CGFloat = 88
    /// One side alone.
    static let single: CGFloat = 180
    static let gap: CGFloat = 3
    /// A block on the right is never shorter than its name over its dollars.
    static let row: CGFloat = 44
    static let radius: CGFloat = 8

    /// The width the blocks are laid out in, measured once drawn.
    @State private var width: CGFloat = 0

    private var privateUSD: Double { privateBlocks.reduce(0) { $0 + $1.usd } }
    private var publicUSD: Double { publicBlocks.reduce(0) { $0 + $1.usd } }

    var body: some View {
        let floor = max(Double(Self.sideFloor), HoldingsWhere.minHeight(
            count: max(privateBlocks.count, publicBlocks.count), row: Self.row, gap: Self.gap))
        let heights = HoldingsWhere.heights(private: privateUSD, public: publicUSD,
                                            total: max(Double(Self.budget), 2 * floor), floor: floor, single: max(Double(Self.single), floor))
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            Text("Where it sits")
                .dsText(.heading24)
                .foregroundStyle(DS.headInk)
                .accessibilityAddTraits(.isHeader)
            if !privateBlocks.isEmpty {
                side(String(localized: "Private"), blocks: privateBlocks, usd: privateUSD,
                     height: heights.private, isPrivate: true)
            }
            if !publicBlocks.isEmpty {
                side(String(localized: "Public"), blocks: publicBlocks, usd: publicUSD,
                     height: heights.public, isPrivate: false)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// Words fit in a block this size: name and dollars stacked, or on one line.
    private static func roomy(_ r: CGRect) -> Bool { r.width >= 96 && r.height >= 64 }
    private static func fits(_ r: CGRect) -> Bool { r.width >= 60 && r.height >= 22 }

    private func side(_ name: String, blocks: [HoldingsWhere.Block], usd: Double,
                      height: CGFloat, isPrivate: Bool) -> some View {
        let total = privateUSD + publicUSD
        let figure = WalletValue.exactMoney(usd)
        let percent = HoldingsWhere.percent(usd, of: total)
        let rects = width > 0
            ? HoldingsWhere.layout(blocks.map(\.usd), width: width, height: height, gap: Self.gap, row: Self.row)
            : []
        let tiles = zip(blocks, rects).map { (id: $0.name, rect: $1) }
        return VStack(alignment: .leading, spacing: DS.Space.s2) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                Text(verbatim: name)
                    .dsText(.heading20)
                    .foregroundStyle(DS.headInk)
                Spacer(minLength: DS.Space.s2)
                Text(verbatim: figure)
                    .dsText(.price17)
                    .monospacedDigit()
                    .foregroundStyle(DS.textPrimary)
                Text(verbatim: "\(percent)%")
                    .dsText(.price17)
                    .monospacedDigit()
                    .foregroundStyle(DS.textSecondary)
            }
            Button {
                DSHaptic.selection()
                open(isPrivate)
            } label: {
                ZStack(alignment: .topLeading) {
                    ForEach(Array(tiles.enumerated()), id: \.element.id) { rank, tile in
                        let block = blocks.first { $0.name == tile.id }
                        cell(name: tile.id, usd: block?.usd ?? 0, rect: tile.rect,
                             rank: rank, isPrivate: isPrivate)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressSpring())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: ([name, figure] + blocks.map {
                "\($0.name) \(WalletValue.exactMoney($0.usd))"
            }).joined(separator: ". ")))
            .accessibilityHint(Text("Shows \(name)'s list"))
        }
    }

    /// The biggest block is solid; the rest step down, so a side reads as
    /// one hue in a few strengths and never as a legend to decode.
    private static let strengths: [Double] = [1, 0.7, 0.52, 0.38, 0.28]

    private static func fill(rank: Int, isPrivate: Bool) -> Color {
        (isPrivate ? DS.brandInk : DS.textPrimary).opacity(strengths[min(rank, strengths.count - 1)])
    }

    private func cell(name: String, usd: Double, rect: CGRect, rank: Int, isPrivate: Bool) -> some View {
        let fill = Self.fill(rank: rank, isPrivate: isPrivate)
        // On a strong fill the page's own colour reads; on a faint one, the
        // words' ink does (both pass 4.5:1 in either theme).
        let solid = isPrivate ? rank == 0 : rank <= 1
        let ink = solid ? DS.surfaceSheet : DS.textPrimary
        let roomy = Self.roomy(rect)
        let fits = Self.fits(rect)
        return RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
            .fill(fill)
            .overlay(alignment: roomy || rect.height >= 40 ? .bottomLeading : .leading) {
                if roomy {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: name).dsText(rect.width >= 150 && rect.height >= 110 ? .heading24 : .heading17)
                        Text(verbatim: WalletValue.exactMoney(usd)).dsText(.price17).monospacedDigit().opacity(0.8)
                    }
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(DS.Space.s3)
                } else if rect.height >= 40 {
                    // Name over dollars: the whole name, never cut (user,
                    // 2026-12-11: "we cannot have truncation").
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: name).dsText(.label12).fontWeight(.bold)
                        Text(verbatim: WalletValue.exactMoney(usd)).dsText(.label12).monospacedDigit().opacity(0.8)
                    }
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, DS.Space.s2)
                    .padding(.vertical, 6)
                } else if fits {
                    // The name never cuts: with no room for both, the
                    // dollars give way (the side's label says them all).
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: DS.Space.s2) {
                            Text(verbatim: name).dsText(.label12).fontWeight(.bold)
                            Spacer(minLength: 0)
                            Text(verbatim: WalletValue.exactMoney(usd)).dsText(.label12).monospacedDigit().opacity(0.8)
                        }
                        Text(verbatim: name).dsText(.label12).fontWeight(.bold)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, DS.Space.s2)
                }
            }
            .frame(width: max(rect.width, 1), height: max(rect.height, 1))
            .offset(x: rect.minX, y: rect.minY)
    }
}
