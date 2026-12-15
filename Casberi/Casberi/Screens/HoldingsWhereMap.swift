import SwiftUI

/// **WHERE IT SITS, DRAWN (2026-12-11; compact since 2026-12-15, owner: "that
/// treemap is so large", "i don't think it goes before the tokens").** One
/// map a bubble tall, after the tokens: Private beside Public
/// (`Model/HoldingsWhere.swift`), each side as wide as its share, each block
/// its true share of the money. Two greys, Private the lighter: the size says
/// how much, so the shade only says which side. A block wears its place's
/// mark; its name and dollars stand where they fit, never cut. A press opens
/// that place; a block holding several small ones opens its side.
struct HoldingsWhereMap: View {
    let privateBlocks: [HoldingsWhere.Block]
    let publicBlocks: [HoldingsWhere.Block]
    /// The side, and the place in it, or nil for the whole side.
    let open: (_ isPrivate: Bool, _ place: String?) -> Void

    static let height: CGFloat = 150
    /// A side is never narrower than its name and largest place.
    static let sideFloor: CGFloat = 88
    static let gap: CGFloat = 3
    static let between: CGFloat = DS.Space.s2
    /// The least a block measures across: its mark, and a press.
    static let minSide: CGFloat = 32
    /// The corner where two blocks meet, and the one a told bubble keeps.
    private static let inner: CGFloat = 6
    private static let facing: CGFloat = 10

    /// The width the sides are laid out in, measured once drawn.
    @State private var width: CGFloat = 0

    private var privateUSD: Double { privateBlocks.reduce(0) { $0 + $1.usd } }
    private var publicUSD: Double { publicBlocks.reduce(0) { $0 + $1.usd } }

    var body: some View {
        let widths = HoldingsWhere.widths(private: privateUSD, public: publicUSD,
                                          total: width, gap: Self.between, floor: Self.sideFloor)
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                Text("Where it sits")
                    .dsText(.heading24)
                    .foregroundStyle(DS.headInk)
                    .accessibilityAddTraits(.isHeader)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DS.Space.s3) { sides(apart: true) }
                    VStack(alignment: .leading, spacing: DS.Space.s1) { sides(apart: false) }
                }
            }
            // The words stand in the page's column, the map at the bubbles'.
            .padding(.horizontal, DSRoomChassis.rowInset - HomeSlipPaper.margin)
            HStack(spacing: Self.between) {
                if widths.private > 0 { side(privateBlocks, width: widths.private, isPrivate: true, alone: publicBlocks.isEmpty) }
                if widths.public > 0 { side(publicBlocks, width: widths.public, isPrivate: false, alone: privateBlocks.isEmpty) }
            }
            .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        }
        .dsOpeningEdge()
    }

    @ViewBuilder
    private func sides(apart: Bool) -> some View {
        if !privateBlocks.isEmpty { label(String(localized: "Private"), privateUSD) }
        if apart, !privateBlocks.isEmpty, !publicBlocks.isEmpty { Spacer(minLength: 0) }
        if !publicBlocks.isEmpty { label(String(localized: "Public"), publicUSD) }
    }

    private func label(_ name: String, _ usd: Double) -> some View {
        HStack(spacing: DS.Space.s1 + 2) {
            Text(verbatim: name).fontWeight(.medium).foregroundStyle(DS.textPrimary)
            Text(verbatim: WalletValue.exactMoney(usd)).monospacedDigit().foregroundStyle(DS.textSecondary)
        }
        .dsText(.body17)
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    private func side(_ blocks: [HoldingsWhere.Block], width: CGFloat, isPrivate: Bool, alone: Bool) -> some View {
        let tiles = HoldingsWhere.layout(blocks, width: width, height: Self.height, gap: Self.gap, minSide: Self.minSide)
        return ZStack(alignment: .topLeading) {
            ForEach(tiles, id: \.blocks.first?.id) { tile in
                cell(tile, isPrivate: isPrivate, shape: shape(tile.rect, width: width, isPrivate: isPrivate, alone: alone))
                    .frame(width: max(tile.rect.width, 1), height: max(tile.rect.height, 1))
                    .offset(x: tile.rect.minX, y: tile.rect.minY)
            }
        }
        .frame(width: width, height: Self.height, alignment: .topLeading)
    }

    /// The two sides together keep a told bubble's outline: round at the
    /// outer corners, small at the foot's leading one.
    private func shape(_ r: CGRect, width: CGFloat, isPrivate: Bool, alone: Bool) -> UnevenRoundedRectangle {
        let left = r.minX < 0.5, top = r.minY < 0.5, right = r.maxX > width - 0.5, foot = r.maxY > Self.height - 0.5
        let leads = isPrivate || alone, ends = !isPrivate || alone
        return UnevenRoundedRectangle(
            topLeadingRadius: left && top ? (leads ? DSBubble.radius : Self.facing) : Self.inner,
            bottomLeadingRadius: left && foot && !leads ? Self.facing : Self.inner,
            bottomTrailingRadius: right && foot ? (ends ? DSBubble.radius : Self.facing) : Self.inner,
            topTrailingRadius: right && top ? (ends ? DSBubble.radius : Self.facing) : Self.inner,
            style: .continuous)
    }

    /// **THE PAGE'S OWN TWO GREYS IN DARK (owner, 2026-12-15: "its too
    /// bright"; canvas "Casberi: darker grays", A).** Private is the balance
    /// card's (`DSBubble.quiet`), Public the list's (`SectionPanel.fill`): at
    /// `#3a3a3e` the map was the one block in the app that light.
    private static let privateGrey = Color.adaptive(dark: "#1c1c1e", light: "#d2d2d8")
    private static let publicGrey = Color.adaptive(dark: "#121214", light: "#e6e6eb")

    private func cell(_ tile: HoldingsWhere.Tile, isPrivate: Bool, shape: UnevenRoundedRectangle) -> some View {
        let one = tile.blocks.count == 1 ? tile.blocks.first : nil
        let name = one?.name ?? String(localized: "\(tile.blocks.count) more")
        let money = WalletValue.exactMoney(tile.usd)
        return Button {
            DSHaptic.selection()
            open(isPrivate, one?.id)
        } label: {
            shape.fill(isPrivate ? Self.privateGrey : Self.publicGrey)
                .overlay {
                    // Most said first; the mark alone always fits.
                    ViewThatFits(in: [.horizontal, .vertical]) {
                        if let one {
                            tall(one, name: name, money: money, large: true, mark: 24)
                            tall(one, name: name, money: money, large: false, mark: 20)
                            wide(one, name: name, money: money)
                            mark(one, 20).frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            words(name, money).padding(DS.Space.s2)
                            Text(verbatim: "+\(tile.blocks.count)")
                                .dsText(.label12).monospacedDigit().foregroundStyle(DS.textPrimary)
                                .fixedSize()
                        }
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(PressSpring())
        .accessibilityLabel(Text(verbatim: tile.blocks.map { "\($0.name), \(WalletValue.exactMoney($0.usd))" }.joined(separator: ". ")))
        .accessibilityHint(Text("Shows \(one?.name ?? (isPrivate ? String(localized: "Private") : String(localized: "Public")))'s list"))
    }

    private func tall(_ block: HoldingsWhere.Block, name: String, money: String, large: Bool, mark size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            mark(block, size)
            Spacer(minLength: DS.Space.s2)
            words(name, money, large: large)
        }
        .padding(DS.Space.s3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func wide(_ block: HoldingsWhere.Block, name: String, money: String) -> some View {
        HStack(spacing: 6) {
            mark(block, 20)
            words(name, money)
        }
        .padding(.horizontal, DS.Space.s2)
        .padding(.vertical, DS.Space.s1)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func words(_ name: String, _ money: String, large: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: name).dsText(large ? .heading17 : .label12).foregroundStyle(DS.textPrimary)
            Text(verbatim: money).dsText(large ? .fact15 : .label12).monospacedDigit().foregroundStyle(DS.textSecondary)
        }
        .lineLimit(1)
        .fixedSize()
    }

    @ViewBuilder
    private func mark(_ block: HoldingsWhere.Block, _ size: CGFloat) -> some View {
        if let asset = FeedScreen.placeMark(block.id), let image = UIImage(named: asset) {
            Image(uiImage: image).resizable().scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
                .accessibilityHidden(true)
        } else {
            // No mark bundled: its letter, so a small block is never blank.
            Text(verbatim: String(block.name.prefix(1)))
                .dsText(.label12).foregroundStyle(DS.textPrimary)
                .frame(width: size, height: size)
                .background(DS.fillStrong, in: Circle())
                .accessibilityHidden(true)
        }
    }
}
