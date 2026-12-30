import CoreMotion
import SwiftUI

/// **A CARD HAS THICKNESS (owner, of the canvas "Skeuomorphism in Casberi":
/// "i love the thickness").** Home's and Move's cards were flat fills, so the
/// brand cards read as stripes. A card's top edge catches the light and it
/// shades the card behind it; in the Notes pocket the foot is the pocket's lip.
///
/// What it is not: texture, a gradient across a face, or a glow. The edge is
/// one point and the faces stay flat, because a soft wide edge turns a card
/// to clay. Bubbles stay flat: cards are yours and the thread is the feed,
/// and a bubble alone on black has nothing behind it to shade.
/// **A CHART IS A THING, NOT A DIAGRAM.** Each takes the one form that says
/// what it is: months you press are keys, a spend is a receipt, one line over
/// time is the lit edge of a slab, and lines compared lie on the card as
/// wires. Thickness only: light from above, shade under, black alone.
enum ChartForm {
    /// A slab's face: above the card's grey from its lit edge to its foot,
    /// since a face that fell below it read as a fade and not a body. It
    /// stands on a base, as a key does.
    static let slabTop = Color.adaptive(dark: DSGrey.key, light: DSPale.key)
    static let slabFoot = KeyFace.onCard
    static let slabBase: CGFloat = 4
    static var slab: LinearGradient { LinearGradient(colors: [slabTop, slabFoot], startPoint: .top, endPoint: .bottom) }
    /// The shade a wire casts on what it lies on.
    static let wireShade: CGFloat = 2
    static let wireDrop: CGFloat = 3
}

extension View {
    /// The shade under a line drawn as a wire.
    func wireShade() -> some View {
        shadow(color: DS.cardShadow, radius: ChartForm.wireShade, x: 0, y: ChartForm.wireDrop)
    }
}

enum CardThickness {
    /// The light on a grey surface's edge.
    static let greyEdge = 0.10
    /// The light on a card's: at `greyEdge` a dark card's top was lost on the
    /// black, and in a stack each one ran into the card behind it.
    static let groupEdge = 0.32
    /// How far down its corners the lit edge runs before it is gone.
    static let fall: CGFloat = 12
    /// The shade a card casts up onto the one behind it.
    static let shade: CGFloat = 6
    static let shadeRise: CGFloat = -3
    /// The pocket's lip stands closer to the eye, so it shades further.
    static let lipShade: CGFloat = 8
    static let lipRise: CGFloat = -5
}

/// **ONE LIGHT.** Every lit edge is lit from the same place, and that place
/// follows the phone: lean it left and the light runs to the left of each
/// edge, on every card at once, as one lamp over a real wallet would. It
/// only moves where the light falls along an edge that is already drawn; no
/// face changes and nothing glows.
///
/// The phone's lean is read ten times a second, and only while a lit edge is
/// on screen: a page with no card asks the sensor nothing. It is kept in steps
/// of a twentieth, so a phone lying still publishes nothing and no view redraws.
/// Reduce Motion, a device with no motion sensor and the simulator leave
/// `lean` nil, and the edge is lit evenly, as it was before.
@MainActor @Observable final class CardLight {
    static let shared = CardLight()
    /// -1 leaning left, 1 leaning right; nil where there is no lean to follow.
    private(set) var lean: CGFloat?
    @ObservationIgnored private let motion = CMMotionManager()
    /// The lean that puts the light at the end of an edge: half of flat.
    private static let reach = 0.5
    private static let steps = 20.0
    private static let readsPerSecond = 10.0
    @ObservationIgnored private var edges = 0
    @ObservationIgnored private var active = false

    private init() {}

    /// The app is in front, or is not.
    func start() { active = true; follow() }
    func stop() {
        active = false
        motion.stopDeviceMotionUpdates()
        lean = nil
    }

    /// A lit edge came on screen, or left it.
    func edgeShown() { edges += 1; follow() }
    func edgeHidden() {
        edges = max(0, edges - 1)
        if edges == 0 { motion.stopDeviceMotionUpdates() }
    }

    private func follow() {
        guard active, edges > 0 else { return }
        #if DEBUG
        // `-cardLean 0.6`: a fixed lean, to see the light on the simulator.
        if let fixed = UserDefaults.standard.object(forKey: "cardLean") as? NSString {
            lean = CGFloat(max(-1, min(1, fixed.doubleValue)))
            return
        }
        #endif
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive,
              !UIAccessibility.isReduceMotionEnabled else { return }
        motion.deviceMotionUpdateInterval = 1 / Self.readsPerSecond
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let x = data?.gravity.x else { return }
            MainActor.assumeIsolated { self?.take(x) }
        }
    }

    private func take(_ x: Double) {
        let next = CGFloat((max(-1, min(1, x / Self.reach)) * Self.steps).rounded() / Self.steps)
        if next != lean { lean = next }
    }
}

/// Where the one light falls along a lit edge. Its own view, so a lean
/// redraws the edges and never the cards under them.
struct CardLit: ViewModifier {
    /// How much of the edge's light is left at its far end.
    private static let far = 0.35
    /// How far from the middle the light travels, of half the edge.
    private static let travel: CGFloat = 0.8

    func body(content: Content) -> some View {
        // Counted on a view of its own: the two arms below are different
        // views, and counting on them would stop the light as it starts.
        lit(content).background {
            Color.clear
                .onAppear { CardLight.shared.edgeShown() }
                .onDisappear { CardLight.shared.edgeHidden() }
        }
    }

    @ViewBuilder private func lit(_ content: Content) -> some View {
        if let lean = CardLight.shared.lean {
            content.mask {
                LinearGradient(stops: [.init(color: .black.opacity(Self.far), location: 0),
                                       .init(color: .black, location: 0.5 + lean * Self.travel / 2),
                                       .init(color: .black.opacity(Self.far), location: 1)],
                               startPoint: .leading, endPoint: .trailing)
            }
        } else {
            content
        }
    }
}

/// **THE CARDS BEHIND MOVE WITH THE LIGHT.** A stack has depth: lean the
/// phone and each card behind the front one shifts a little, the farthest the
/// most, as cards standing in a real wallet do against the one nearest you.
/// The front card never moves, so what you read and press holds still.
///
/// It follows the same reading as the lit edge and is its own view, so a lean
/// moves the cards and redraws none of them. A phone lying still publishes
/// nothing; Reduce Motion and a device with no motion sensor leave the lean
/// nil, and the cards stand where they are drawn.
struct CardDepth: ViewModifier {
    /// How many cards of the stack stand in front of this one.
    let ahead: Int
    /// What a whole lean moves a card, for each card in front of it.
    static let step: CGFloat = 1.4
    /// The most any card moves: further, and a stack reads as coming apart.
    static let most: CGFloat = 4

    func body(content: Content) -> some View {
        // The front card asks nothing, so a lean never reaches it.
        let lean = ahead > 0 ? CardLight.shared.lean ?? 0 : 0
        let shift = max(-Self.most, min(Self.most, lean * Self.step * CGFloat(ahead)))
        // The reading comes ten times a second: eased, the steps are not seen.
        content.animation(DS.Motion.swap) { $0.offset(y: shift) }
    }
}

extension View {
    /// The lit top edge of a card cut to `shape`.
    func cardEdge<S: InsettableShape>(_ shape: S, brand: Bool = false, light: Double? = nil, on: Bool = true) -> some View {
        overlay {
            if on {
                shape.strokeBorder(DS.overArtInk.opacity(light ?? (brand ? CardThickness.groupEdge : CardThickness.greyEdge)),
                                   lineWidth: 1)
                    .mask(alignment: .top) {
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: CardThickness.fall)
                    }
                    .modifier(CardLit())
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
                .modifier(CardLit())
                .allowsHitTesting(false)
                .accessibilityHidden(true)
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
                    .modifier(CardLit())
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

/// **WHAT YOU PRESS TO DO SOMETHING IS A KEY.** Move's Buy, Earn, Send and
/// Swap, a page's replies, Copy, an ask's answer: one lit edge, one base, one
/// corner, and each travels down onto its base under the hand. Among bubbles a
/// flat one is the same grey as a thing said, and nobody takes it for a
/// button. A key goes down, it does not shrink. A bar of them
/// is thicker and keeps the picked one pushed in (`BarFace`). Any other pick (a chip, a
/// switch, the bar), a row and a word stay flat, and glass is the foot's
/// round doors.
struct KeyFace: ViewModifier {
    /// The face of a key nobody has coloured: in dark, one step up from the
    /// card it stands by. Lighter, the keys were the brightest things on the
    /// page and led the eye before the balance did. It is a bubble's grey,
    /// and its lit edge and its base are what say it is pressed, not read.
    static let face = Color.adaptive(dark: DSGrey.card, light: DSPale.card)
    /// A key down, and the picked one of a bar: a step up from a key's face.
    static let pushed = Color.adaptive(dark: DSGrey.lifted, light: DSPale.key)
    /// A key on a card (`keyInside`), which shows through it: Copy. In dark
    /// it comes out at a key's own grey on the card's.
    static let grey = Color.adaptive(dark: "#ffffff0b", light: "#0000000a")
    /// A bar's key standing on a card, where a key's own grey is the card's:
    /// the grey Copy comes out at on its card, said outright so the base
    /// behind the face cannot show through it.
    static let onCard = Color.adaptive(dark: DSGrey.keyOnCard, light: DSPale.card)
    /// The picked one of those.
    static let pushedOnCard = Color.adaptive(dark: DSGrey.pickedOnCard, light: DSPale.key)
    /// The base, a shade under the face.
    static let base = Color.adaptive(dark: DSGrey.base, light: DSPale.base)
    /// The grey that fills a hold as it is held. It is watched, so it stays
    /// well above the door it fills.
    static let holdFill = Color.adaptive(dark: DSGrey.key, light: "#dadadf")
    /// How far a key stands off its base, and so how far it travels.
    static let depth: CGFloat = 4
    /// The same, for a small key drawn on a card.
    static let inside: CGFloat = 2
    /// The light on a key's top edge.
    static let light = 0.26

    var corner: CGFloat = DS.Radius.card
    /// Nil where the label paints its own.
    var fill: Color? = KeyFace.face
    var under: Color = KeyFace.base
    var travel: CGFloat = KeyFace.depth
    var light = KeyFace.light
    let down: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        content
            .background { if let fill { shape.fill(fill) } }
            .cardEdge(shape, light: light, on: !down)
            .offset(y: down ? travel : 0)
            // Only the strip under the key: a key's fill is see-through,
            // and a base behind all of it would change its grey.
            .background {
                shape.fill(under).offset(y: travel)
                    .mask {
                        Rectangle().padding(-travel * 2)
                            .overlay { shape.blendMode(.destinationOut) }
                            .compositingGroup()
                    }
                    .opacity(down ? 0 : 1)
            }
            // The base is part of the key's height, so what follows clears it.
            .padding(.bottom, travel)
            .contentShape(Rectangle())
            .animation(DS.Motion.press, value: down)
    }
}

/// A button that is a key, edge to edge.
struct PressKey: ButtonStyle {
    var corner: CGFloat = DS.Radius.card
    var fill: Color? = KeyFace.face
    var under: Color = KeyFace.base

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(KeyFace(corner: corner, fill: fill, under: under, down: configuration.isPressed))
    }
}

/// One key of a bar of them (`MoveBarKey`, `HomeLensKeys`, `DSSectionSwitcher`).
struct PressBar: ButtonStyle {
    let corners: RectangleCornerRadii
    let on: Bool
    /// The bar stands on a card and not on the page.
    var onCard = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(BarFace(corners: corners, on: on, down: configuration.isPressed,
                                             face: onCard ? KeyFace.onCard : KeyFace.face,
                                             pushed: onCard ? KeyFace.pushedOnCard : KeyFace.pushed))
    }
}

/// **A BAR'S KEY IS THICK, AND THE PICKED ONE IS PUSHED IN.** A step lighter
/// than a bubble, since in the same grey the bar read as something said, and
/// on a base you can see: a base near black was lost on the black page. Under
/// the hand it travels the whole of it.
///
/// Picked, it is pushed in and not lower down: its face fills the key from the
/// line of its neighbours' tops to the line of their feet, the word stays on
/// theirs, and the shade inside its top says it is in. Drawn lower, it looked
/// like a key out of line.
struct BarFace: ViewModifier {
    static let depth = KeyFace.depth

    let corners: RectangleCornerRadii
    let on: Bool
    let down: Bool
    var face = KeyFace.face
    var pushed = KeyFace.pushed

    func body(content: Content) -> some View {
        let shape = UnevenRoundedRectangle(cornerRadii: corners, style: .continuous)
        let low = down && !on
        content
            .background {
                if on {
                    shape.fill(pushed.shadow(.inner(color: .black.opacity(0.55), radius: 3, x: 0, y: 3)))
                        .padding(.bottom, -Self.depth)
                } else {
                    shape.fill(low ? pushed : face)
                }
            }
            .cardEdge(shape, light: KeyFace.light, on: !on && !low)
            .offset(y: low ? Self.depth : 0)
            .background { if !on { shape.fill(KeyFace.base).offset(y: Self.depth) } }
            // The base is part of the key's height, so what follows clears it.
            .padding(.bottom, Self.depth)
            .contentShape(Rectangle())
            .animation(DS.Motion.press, value: down)
            .animation(DS.Motion.press, value: on)
    }
}

extension EnvironmentValues {
    /// The button round this is pressed (`PressKeyInside`).
    @Entry var keyDown = false
}

/// A button larger than its key: the target takes the finger, and the key
/// drawn inside it (`keyInside`) goes down.
struct PressKeyInside: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.environment(\.keyDown, configuration.isPressed)
    }
}

private struct KeyInside: ViewModifier {
    let corner: CGFloat
    let fill: Color
    @Environment(\.keyDown) private var down
    func body(content: Content) -> some View {
        // It stands on a card's colour, so its base is that colour in shade.
        content.modifier(KeyFace(corner: corner, fill: fill, under: .black.opacity(0.3), travel: KeyFace.inside,
                                 light: CardThickness.greyEdge, down: down))
    }
}

extension View {
    /// The key drawn inside a larger button (`PressKeyInside`).
    func keyInside(corner: CGFloat = DS.Radius.inner, fill: Color = KeyFace.grey) -> some View {
        modifier(KeyInside(corner: corner, fill: fill))
    }
}
