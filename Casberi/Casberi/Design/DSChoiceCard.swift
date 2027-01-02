import SwiftUI

/// **A CARD YOU CHOOSE BETWEEN.** A few of them answer one question: who pays
/// you (Receive), who you pay (Send's To). Each is a name, what it stands for
/// in a small group of marks, and one key saying what comes next. They are
/// Home's cards in material and place, standing apart rather than stacked,
/// because you pick one and do not read down them.
///
/// The card takes the tap everywhere its keys do not.
struct DSChoiceCard<Content: View>: View {
    let height: CGFloat
    let name: Text
    var says: String = ""
    var hint: Text? = nil
    let act: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var pressed = false

    /// Between one card and the next.
    static var gap: CGFloat { DS.Space.s2 + DS.Space.hair }

    /// How tall each of two stands in the room Home's own cards take, `lines`
    /// rows of `pitch`. Every page's cards are this tall, however many.
    static func half(pitch: CGFloat, lines: Int) -> CGFloat {
        (pitch * CGFloat(lines) + HomePlaceBand.run - gap) / 2
    }

    private var shape: UnevenRoundedRectangle { HomePlaceBand.shape(last: true) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Button(action: act) { Color.clear.contentShape(Rectangle()) }
                .buttonStyle(DSChoiceCardPress(pressed: $pressed))
                .accessibilityLabel(name)
                .accessibilityValue(Text(verbatim: says))
                .accessibilityHint(hint ?? Text(verbatim: ""))
            content()
                // A key that only shows what the card's own tap does goes
                // down with the card; one with its own tap answers for itself.
                .environment(\.keyDown, pressed)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: height, alignment: .top)
        .background { shape.fill(HomePlaceBand.face) }
        .clipShape(shape)
        .cardEdge(shape, brand: true)
        .scaleEffect(pressed ? 0.985 : 1)
        .animation(DS.Motion.press, value: pressed)
        .accessibilityElement(children: .contain)
    }
}

/// A card's press, reported so the card can dip as a whole: its face is drawn
/// outside the button's label.
private struct DSChoiceCardPress: ButtonStyle {
    @Binding var pressed: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, now in pressed = now }
    }
}

/// A small key on a card: a word, or a symbol. White is the one that waits on
/// you, and the tick of an address copied; `bare` is the symbol with no key
/// under it, down a list of several.
struct DSCardKey: View {
    var word: String? = nil
    var glyph: String? = nil
    var white = false
    var bare = false
    @Environment(\.keyDown) private var down

    static let size = CGSize(width: 42, height: 35)
    /// How far a key's touch runs past its sides.
    static let past = DS.Space.s1

    var body: some View {
        let face = Group {
            if let word {
                Text(verbatim: word)
                    .dsText(.body20).fontWeight(.semibold)
                    .lineLimit(1).fixedSize()
                    .padding(.horizontal, DS.Space.s3)
            } else if let glyph {
                Image(systemName: glyph)
                    .dsGlyph(.body, weight: .semibold)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: Self.size.width)
            }
        }
        .foregroundStyle(white ? DS.page : DS.textPrimary)
        .frame(minHeight: Self.size.height)
        // At the largest type the name keeps the room, and a symbol its key.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        Group {
            if bare {
                face.opacity(down ? 0.5 : 1).animation(DS.Motion.press, value: down)
            } else if white {
                face.keyInside(fill: DS.textPrimary)
            } else {
                face.keyInside()
            }
        }
        .padding(.horizontal, glyph == nil ? 0 : Self.past)
        .frame(minHeight: DS.Hit.min)
        .contentShape(Rectangle())
    }
}

/// **THE MARKS ARE WHAT IS INSIDE.** Up to four marks in the room of one: one
/// whole, two laid one over the other, three or four in a square.
struct DSMarkCluster<ID: Hashable, Mark: View>: View {
    let marks: [ID]
    @ViewBuilder let mark: (_ id: ID, _ side: CGFloat) -> Mark

    /// The room of one.
    static var side: CGFloat { 32 }
    static var most: Int { 4 }

    var body: some View {
        let shown = Array(marks.prefix(Self.most))
        ZStack(alignment: .topLeading) {
            ForEach(Array(shown.enumerated()), id: \.element) { i, id in
                let at = DSMarkCluster<Never, EmptyView>.seat(i, of: shown.count, side: Self.side)
                mark(id, at.side).offset(x: at.x, y: at.y)
            }
        }
        .frame(width: Self.side, height: Self.side, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}

extension DSMarkCluster where ID == Never, Mark == EmptyView {
    /// Where the mark at `i` of `count` stands in the room of one, and how big.
    static func seat(_ i: Int, of count: Int, side: CGFloat) -> (x: CGFloat, y: CGFloat, side: CGFloat) {
        switch count {
        case ...1: (0, 0, side)
        case 2: (12 * CGFloat(i), 12 * CGFloat(i), 20)
        default: (17 * CGFloat(i % 2), 17 * CGFloat(i / 2), 15)
        }
    }
}
