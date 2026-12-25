import SwiftUI

/// **A CARD HAS THICKNESS (owner, of the canvas "Skeuomorphism in Casberi":
/// "i love the thickness").** Home's and Move's cards were flat fills, so the
/// three views read as bands of grey and the brand cards as stripes. A card's
/// top edge catches the light, it shades the card behind it, and the money
/// card's foot is the pocket's lip, so the brand cards stand in it.
///
/// What it is not: texture, a gradient across a face, or a glow. The edge is
/// one point and the faces stay flat, because a soft wide edge turns a card
/// to clay. Bubbles stay flat: cards are yours and the thread is the feed,
/// and a bubble alone on black has nothing behind it to shade.
enum CardThickness {
    /// The light on a grey card's edge, and on a brand colour, which is
    /// brighter and needs more to show.
    static let greyEdge = 0.10
    static let brandEdge = 0.45
    /// How far down its corners the lit edge runs before it is gone.
    static let fall: CGFloat = 12
    /// The shade a card casts up onto the one behind it.
    static let shade: CGFloat = 6
    static let shadeRise: CGFloat = -3
    /// The pocket's lip stands closer to the eye, so it shades further.
    static let lipShade: CGFloat = 8
    static let lipRise: CGFloat = -5
}

extension View {
    /// The lit top edge of a card cut to `shape`.
    func cardEdge<S: InsettableShape>(_ shape: S, brand: Bool = false, on: Bool = true) -> some View {
        overlay {
            if on {
                shape.strokeBorder(DS.overArtInk.opacity(brand ? CardThickness.brandEdge : CardThickness.greyEdge),
                                   lineWidth: 1)
                    .mask(alignment: .top) {
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: CardThickness.fall)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    /// The shade a card casts on the card behind it. Black only: a coloured
    /// shadow is an aura.
    func cardShade(on: Bool = true) -> some View {
        shadow(color: on ? DS.cardShadow : .clear, radius: CardThickness.shade, x: 0, y: CardThickness.shadeRise)
    }

    /// The pocket's lip: the money card's own grey over the last card's
    /// foot, shading the cards that stand in it. Cut to the card, so its
    /// shade falls on the cards and never on the page.
    func cardPocketLip(on: Bool = true) -> some View {
        overlay(alignment: .bottom) {
            if on {
                let lip = UnevenRoundedRectangle(bottomLeadingRadius: HomeSlipPaper.corner,
                                                 bottomTrailingRadius: HomeSlipPaper.corner, style: .continuous)
                Rectangle().fill(HomeLensStack.front)
                    .overlay(alignment: .top) {
                        Rectangle().fill(DS.overArtInk.opacity(CardThickness.greyEdge)).frame(height: 1)
                    }
                    .shadow(color: DS.cardShadow, radius: CardThickness.lipShade, x: 0, y: CardThickness.lipRise)
                    .frame(height: HomePlaceBand.foot)
                    .frame(height: HomePlaceBand.foot * 2, alignment: .bottom)
                    .clipShape(lip)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}
