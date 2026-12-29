import SwiftUI

/// **THE MONTH IS A LEAF OF A CALENDAR.** What your money did this month stood
/// on a plain plate, the same plate as every list in every app. It is a month,
/// so it is drawn as one: a leaf hung on two rings, the month's name in the
/// middle of it as its title, what you spent, rounded up and earned as its
/// rows, and the leaves of the months before under its foot. Nothing is said
/// that the rows did not say; only the thing they stand on is the thing they
/// are.
///
/// It has thickness and nothing else: the plate's own grey, a lit top edge,
/// and the leaves under it a step darker. No day is on it, since the month is
/// what the row opens and a day read as a badge.
enum HomeLeafShape {
    /// How far the rings stand over the leaf's top edge.
    static let rise: CGFloat = 6
    static let ring = CGSize(width: 8, height: 22)
    static let hole: CGFloat = 12
    /// From the leaf's top edge to a hole.
    static let holeTop: CGFloat = 10
    /// The month's name stands clear of the holes.
    static let head: CGFloat = 20
    /// How far each leaf under it shows, and how much narrower it is a side.
    static let step: CGFloat = 5
    static let tuck: CGFloat = 8
    static let under = 2
    /// All the leaves under it, which the row keeps clear below.
    static var foot: CGFloat { step * CGFloat(under) }
    /// How far the leaf lifts off the ones under it while it is held.
    static let lift = 11.0
    static let depth: CGFloat = 0.35

    static let ringBody = Color.adaptive(dark: "#000000", light: DSPale.base)
    static let ringLight = Color.adaptive(dark: DSGrey.lifted, light: "#ffffff")
    /// The leaves under it, nearest first: a step darker each, as paper under
    /// paper is.
    static let leaves = [Color.adaptive(dark: DSGrey.base, light: DSPale.card),
                         Color.adaptive(dark: DSGrey.base + "99", light: DSPale.lifted)]

    /// Where one row's piece of the leaf stands (`PageRow`).
    static func piece(_ row: String) -> String { "leaf." + row }
}

/// Whether the leaf is under the hand, read by every row that is a piece of
/// it: the rows are cells of a list, and the leaf lifts as one sheet.
@MainActor @Observable
final class HomeLeaf {
    static let shared = HomeLeaf()
    var held = false
    /// Where it hangs from, on the window.
    var top: CGFloat = 0
    private init() {}
}

/// Which piece of the leaf a row is.
struct HomeLeafPiece: Equatable {
    /// The month's own row, under the rings.
    let head: Bool
    /// The last row, over the leaves under it.
    let last: Bool
    /// Still one sheet with the head: no row over it stands open, which
    /// parts the plate, so it lifts when the head does.
    let hangs: Bool
    let id: String
}

/// Two places across the leaf, a quarter in from each side.
private struct HomeLeafPair<One: View>: View {
    @ViewBuilder var one: One
    var body: some View {
        HStack(spacing: 0) {
            Spacer(); one; Spacer(); Spacer(); one; Spacer()
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// The holes the rings pass through: the page, seen through the leaf.
struct HomeLeafHoles: View {
    var body: some View {
        HomeLeafPair {
            Circle().fill(DS.page).frame(width: HomeLeafShape.hole, height: HomeLeafShape.hole)
        }
        .padding(.top, HomeLeafShape.holeTop)
    }
}

/// The rings: black, round, lit along one side as every edge is. They stand
/// still while the leaf lifts, since the leaf hangs on them.
struct HomeLeafRings: View {
    var body: some View {
        HomeLeafPair {
            Capsule()
                .fill(LinearGradient(stops: [.init(color: HomeLeafShape.ringBody, location: 0),
                                             .init(color: HomeLeafShape.ringLight, location: 0.45),
                                             .init(color: HomeLeafShape.ringBody, location: 0.8)],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: HomeLeafShape.ring.width, height: HomeLeafShape.ring.height)
        }
    }
}

/// The months before, under this one's foot.
struct HomeLeafUnder: View {
    var body: some View {
        ZStack {
            ForEach((1...HomeLeafShape.under).reversed(), id: \.self) { n in
                RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                    .fill(HomeLeafShape.leaves[n - 1])
                    .padding(.horizontal, HomeLeafShape.tuck * CGFloat(n))
                    .offset(y: HomeLeafShape.step * CGFloat(n))
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// One row's share of the leaf's lift. Every piece turns about the same line,
/// the leaf's top, so the rows rise as one sheet and its foot comes off the
/// leaves under it. Reduce Motion holds it flat.
struct HomeLeafTilt: ViewModifier {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        if on {
            let leaf = HomeLeaf.shared
            let lift = leaf.held && !still ? HomeLeafShape.lift : 0
            let top = leaf.top
            content
                .visualEffect { view, place in
                    let frame = place.frame(in: .global)
                    return view.rotation3DEffect(.degrees(lift), axis: (x: 1, y: 0, z: 0),
                                                 anchor: UnitPoint(x: 0.5, y: (top - frame.minY) / max(frame.height, 1)),
                                                 perspective: HomeLeafShape.depth)
                }
                .animation(DS.Motion.press, value: leaf.held)
        } else {
            content
        }
    }
}

/// The month's own press: the leaf lifts. Where nothing moves it lights, as a
/// row does.
struct HomeLeafPress: ButtonStyle {
    /// The piece of the leaf that hangs on the rings.
    let row: String

    func makeBody(configuration: Configuration) -> some View {
        Pressed(label: configuration.label, down: configuration.isPressed, row: row)
    }

    private struct Pressed<Label: View>: View {
        let label: Label
        let down: Bool
        let row: String
        @Environment(\.accessibilityReduceMotion) private var still

        var body: some View {
            label
                .background {
                    RoundedRectangle(cornerRadius: DS.Radius.inner, style: .continuous)
                        .fill(DSBubble.lifted)
                        .opacity(down && still ? 1 : 0)
                }
                .onChange(of: down) { _, now in
                    // Lifted only about a line it can find: with none, it stays flat.
                    guard !now || PageRow.frame(row) != nil else { return }
                    if now, let top = PageRow.frame(row)?.minY { HomeLeaf.shared.top = top }
                    HomeLeaf.shared.held = now
                }
                .onDisappear { HomeLeaf.shared.held = false }
        }
    }
}
