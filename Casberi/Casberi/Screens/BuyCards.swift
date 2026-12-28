import SwiftUI

/// **WHAT A CARD BUYS IS CARDS, WHERE YOUR OWN STOOD.** Buy's two first lists
/// were bare rows, so Home's cards had nothing to go to and the page cut in
/// and out. A category is a card in the colour of a brand it is known by,
/// wearing its mark: a grey glyph a row said less than the logo does.
struct BuyGroupCards: View {
    let picked: BitrefillBuy.Group?
    let act: (BitrefillBuy.Group) -> Void

    var body: some View {
        let groups = BitrefillBuy.Group.allCases
        VStack(spacing: 0) {
            ForEach(Array(groups.enumerated()), id: \.element) { n, group in
                let brand = HomePlaceBand.goods(group)
                HomePlaceCard(band: brand.tint, open: false, last: n == groups.count - 1, shades: n > 0) {
                    TravelRow { go in
                        HomeHoldingLine(name: group.title, act: { go { act(group) } }) { DSPlaceMark(mark: brand.mark) }
                    }
                    .accessibilityAddTraits(picked == group ? .isSelected : [])
                } rows: { EmptyView() }
                .zIndex(Double(n))
            }
        }
        .padding(.horizontal, -MovePlaceCards.out)
    }
}

/// The tokens a card buys, each on the card Home gives it, so one you hold is
/// the same card come up from the wallet. Sold on one network a tap picks it;
/// on more, its card opens onto them, as Home's does onto its places.
struct BuyTokenCards: View {
    struct Offer: Identifiable {
        let symbol: String
        let network: String
        let seller: String
        let picked: Bool
        let act: () -> Void
        var id: String { symbol + "|" + network }
    }

    let offers: [Offer]
    @State private var open: String?

    var body: some View {
        let symbols = Self.order(offers)
        VStack(spacing: 0) {
            ForEach(Array(symbols.enumerated()), id: \.element) { n, symbol in
                let sold = offers.filter { $0.symbol == symbol }
                HomePlaceCard(band: HomePlaceBand.token(symbol), open: open == symbol, last: n == symbols.count - 1,
                              shades: n > 0, named: symbol) {
                    if sold.count == 1, let one = sold.first {
                        line(one, name: symbol, figure: one.network + " · " + one.seller) { AssetMark(name: symbol, size: DS.Mark.row) }
                    } else {
                        HomeHoldingLine(name: symbol, fact: sold.map(\.network).joined(separator: ", "), state: open == symbol,
                                        act: { withAnimation(DS.Motion.standard) { open = open == symbol ? nil : symbol } }) {
                            AssetMark(name: symbol, size: DS.Mark.row)
                        }
                    }
                } rows: {
                    ForEach(sold) { offer in
                        line(offer, name: offer.network, figure: offer.seller) { EmptyView() }
                    }
                }
                .zIndex(Double(n))
            }
        }
        // As tall as Home's, but the last ends at its own foot: no keys stand
        // under these for it to reach.
        .environment(\.homeStack, stack(symbols.count))
        .padding(.horizontal, -MovePlaceCards.out)
        // What is already picked is in view when the list comes back.
        .onAppear {
            let picked = offers.first(where: \.picked)?.symbol
            if offers.filter({ $0.symbol == picked }).count > 1 { open = picked }
        }
    }

    private func stack(_ count: Int) -> HomeStack {
        var stack = HomeStack(cards: count, lines: HomeHeadShape.lines)
        stack.run = 0
        return stack
    }

    private func line<Mark: View>(_ offer: Offer, name: String, figure: String, @ViewBuilder mark: @escaping () -> Mark) -> some View {
        TravelRow { go in
            HomeHoldingLine(name: name, figure: figure, act: {
                DSHaptic.selection()
                go(offer.act)
            }, mark: mark)
        }
        .accessibilityAddTraits(offer.picked ? .isSelected : [])
    }

    /// In the wallet's own order, so none crosses another on its way.
    private static func order(_ offers: [Offer]) -> [String] {
        var symbols: [String] = []
        for offer in offers where !symbols.contains(offer.symbol) { symbols.append(offer.symbol) }
        let held = WalletAside.shared.cards.compactMap(\.name)
        return held.filter(symbols.contains) + symbols.filter { !held.contains($0) }
    }
}
