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

    /// The shade a sheet of paper or a card of another cut casts, and the
    /// light on its edge, for a shape that cannot be inset (the torn receipt).
    func cardEdge<S: Shape>(outline shape: S) -> some View {
        overlay {
            shape.stroke(DS.overArtInk.opacity(CardThickness.greyEdge), lineWidth: 1)
                .mask(alignment: .top) {
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: CardThickness.fall)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// The pocket's lip over the last card's foot, on a card whose foot is
    /// `HomePlaceBand.foot` tall (Home's and Move's).
    func cardPocketLip(on: Bool = true) -> some View {
        overlay(alignment: .bottom) {
            if on {
                CardPocketLip(fill: HomeLensStack.front).frame(height: HomePlaceBand.foot)
            }
        }
    }
}

/// The pocket's lip: the card's own grey over the last card's foot, shading
/// the cards that stand in it. It fills the foot it is given and is cut to
/// the card, so its shade falls on the cards and never on the page.
struct CardPocketLip: View {
    let fill: Color
    /// Room over the foot for the shade to fall in.
    private static let room: CGFloat = 24

    var body: some View {
        Rectangle().fill(fill)
            .overlay(alignment: .top) {
                Rectangle().fill(DS.overArtInk.opacity(CardThickness.greyEdge)).frame(height: 1)
            }
            .shadow(color: DS.cardShadow, radius: CardThickness.lipShade, x: 0, y: CardThickness.lipRise)
            .padding(.top, Self.room)
            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: HomeSlipPaper.corner,
                                              bottomTrailingRadius: HomeSlipPaper.corner, style: .continuous))
            .padding(.top, -Self.room)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// **A TILE IS A KEY (owner, of the canvas's Controls artboard: "you can
/// definitely tell on the tiles").** Move's Buy, Earn, Send and Swap are the
/// things you push, so each has a lit edge, stands on a base, and travels
/// down onto it under the hand. It takes the place of the 96% dip there:
/// a key goes down, it does not shrink. The switch and the bar stay flat;
/// at their size the depth could not be told.
struct PressKey: ButtonStyle {
    var corner: CGFloat = DS.Radius.widget
    /// How far a key stands off its base, and so how far it travels.
    static let travel: CGFloat = 2
    /// The base: a step under the page in dark, a step under a tile in light.
    static let base = Color.adaptive(dark: "#0b0b0c", light: "#c4c4cb")

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        let down = configuration.isPressed
        configuration.label
            .cardEdge(shape, on: !down)
            .offset(y: down ? Self.travel : 0)
            // Only the strip under the key: a tile's fill is see-through,
            // and a base behind all of it would change its grey.
            .background {
                shape.fill(Self.base).offset(y: Self.travel)
                    .mask {
                        Rectangle().padding(-Self.travel * 2)
                            .overlay { shape.blendMode(.destinationOut) }
                            .compositingGroup()
                    }
                    .opacity(down ? 0 : 1)
            }
            .animation(DS.Motion.press, value: down)
    }
}
