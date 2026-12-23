import SwiftUI

/// **THE THREE VIEWS ARE THREE CARDS IN A WALLET (owner, 2026-12-23, canvas
/// "Home card, final three", 3: "wow 3 is great! do it"; retires the bar of
/// All, Private and Public inside the card, which "didn't really fit well").**
/// The picked view is the card in front, its name at its head; the other two
/// stand behind it, each a strip with its name, and a tap brings one forward.
/// Straight, not fanned, and no paper: the fan read as "fun and cute", which
/// is not what someone choosing a private wallet came for.
struct HomeLensStack: ViewModifier {
    /// The view in front; nil where there is one view (an app, a followed wallet).
    let lens: HoldingsLens?
    let pick: (HoldingsLens) -> Void

    /// How much of a card behind shows: its name's line.
    static let peek: CGFloat = 38
    /// The card in front, a step lighter than the two behind it.
    static let front = Color.adaptive(dark: "#1e1e21", light: "#ffffff")
    /// Behind it, farthest first.
    static let behind = [Color.adaptive(dark: "#131315", light: "#e6e6ea"),
                         Color.adaptive(dark: "#18181b", light: "#f0f0f3")]
    static var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(cornerRadii: .init(topLeading: HomeSlipPaper.corner, bottomLeading: HomeSlipPaper.corner,
                                                  bottomTrailing: HomeSlipPaper.corner, topTrailing: HomeSlipPaper.corner),
                               style: .continuous)
    }

    /// The two not in front, farthest first: one order, so a name keeps its
    /// place unless it is the one you picked.
    static func others(_ lens: HoldingsLens) -> [HoldingsLens] {
        [.publicly, .privately, .all].filter { $0 != lens }
    }

    /// A view's name, at the head of its card. All three are white (owner,
    /// 2026-12-23: "i think they all need to be brighter"): the card in front
    /// says which is picked, so the names need not.
    static func name(_ lens: HoldingsLens, front: Bool) -> some View {
        Text(lens.label)
            .dsText(.widgetChrome15)
            .foregroundStyle(DS.textPrimary)
    }

    func body(content: Content) -> some View {
        if let lens {
            let others = Self.others(lens)
            ZStack(alignment: .top) {
                ForEach(Array(others.enumerated()), id: \.element) { at, one in
                    Button { pick(one) } label: {
                        Self.name(one, front: false)
                            .frame(maxWidth: .infinity, minHeight: Self.peek, alignment: .leading)
                            .padding(.horizontal, DS.Space.s4)
                            // Tall enough to stand behind the next card's corners.
                            .frame(height: Self.peek * 3, alignment: .top)
                            .background(Self.behind[at], in: Self.shape)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                    .padding(.top, CGFloat(at) * Self.peek)
                }
                content
                    .padding(.top, CGFloat(others.count) * Self.peek)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("Holdings by"))
        } else {
            content
        }
    }
}
