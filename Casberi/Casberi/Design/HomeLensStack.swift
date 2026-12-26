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
    static let front = Color.adaptive(dark: DSGrey.card, light: "#ffffff")
    /// Behind it, farthest first.
    static let behind = [Color.adaptive(dark: DSGrey.well, light: "#e6e6ea"),
                         Color.adaptive(dark: DSGrey.behind, light: "#f0f0f3")]
    static var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(cornerRadii: .init(topLeading: HomeSlipPaper.corner, bottomLeading: HomeSlipPaper.corner,
                                                  bottomTrailing: HomeSlipPaper.corner, topTrailing: HomeSlipPaper.corner),
                               style: .continuous)
    }

    /// Where a view's card stands: 0 farthest, 1 behind the front, 2 in
    /// front. One order behind, so a name keeps its place unless picked.
    static func slot(_ one: HoldingsLens, front: HoldingsLens) -> Int {
        guard one != front else { return 2 }
        return [.publicly, .privately, .all].filter { $0 != front }.firstIndex(of: one) ?? 0
    }

    /// A view's name, at the head of its card. All three are white (owner,
    /// 2026-12-23: "i think they all need to be brighter"): the card in front
    /// says which is picked, so the names need not.
    static func name(_ lens: HoldingsLens) -> some View {
        Text(lens.label)
            .dsText(.widgetChrome15)
            .foregroundStyle(DS.textPrimary)
    }

    /// The front card's own air over its name (`homeMoneyWidget`'s).
    static let headAir: CGFloat = DS.Space.s3

    private static func tone(_ slot: Int) -> Color { slot == 2 ? front : behind[slot] }

    /// **THE CARDS SHUFFLE (owner, 2026-12-23: "do 2").** Each view keeps one
    /// card for good and only its place changes, so a pick slides that card
    /// down over the one in front while the old front slips back behind it,
    /// each carrying its name. They were two strips redrawn and a crossfade.
    func body(content: Content) -> some View {
        if let lens {
            content
                .padding(.top, Self.peek * 2)
                .background(alignment: .top) {
                    GeometryReader { geo in
                        ZStack(alignment: .top) {
                            ForEach(HoldingsLens.allCases) { one in
                                card(one, slot: Self.slot(one, front: lens), whole: geo.size.height)
                            }
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text("Holdings by"))
        } else {
            content
        }
    }

    private func card(_ one: HoldingsLens, slot: Int, whole: CGFloat) -> some View {
        let top = CGFloat(slot) * Self.peek
        let inFront = slot == 2
        return Button { pick(one) } label: {
            Self.name(one)
                .padding(.top, inFront ? Self.headAir : (Self.peek - 20) / 2)
                .padding(.horizontal, DS.Space.s4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                // Each card shades the one behind it; the farthest has none.
                .background { Self.shape.fill(Self.tone(slot)).cardShade(on: slot > 0) }
                .cardEdge(Self.shape)
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        // Behind, tall enough to stand under the next card's corners.
        .frame(height: inFront ? max(0, whole - top) : Self.peek * 3)
        .offset(y: top)
        .zIndex(Double(slot))
        // The card in front is not a button: what is on it answers.
        .allowsHitTesting(!inFront)
        .accessibilityAddTraits(inFront ? [.isSelected, .isHeader] : [])
    }
}

/// **WHAT IS ON A CARD RIDES IT (owner, 2026-12-23: "the motion is janky").**
/// A pick slid the picked card's grey down behind the old view's balance and
/// rows while those faded where they stood, so for a moment two views were
/// read through each other and nothing moved with its card. Each view's
/// contents are its card's now: the picked one comes down from where its
/// strip stood, whole and opaque, over the one in front, which holds still
/// until it is covered.
struct HomeLensRide: ViewModifier {
    let lens: HoldingsLens?

    /// How far up the picked card stood, and how many picks there have been:
    /// the newest card lies over the rest.
    @MainActor private static var rise: CGFloat = 0
    @MainActor private static var picks = 0.0

    /// A pick is under way: nothing on the card moves by itself.
    @MainActor private(set) static var riding = false

    @MainActor static func leave(from front: HoldingsLens, to one: HoldingsLens) {
        rise = CGFloat(2 - HomeLensStack.slot(one, front: front)) * HomeLensStack.peek
        picks += 1
        riding = true
        let pick = picks
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            if picks == pick { riding = false }
        }
    }

    func body(content: Content) -> some View {
        if let lens {
            ZStack(alignment: .top) {
                content
                    // Rows and figures hold their places on the way down.
                    .transaction { if Self.riding { $0.animation = nil } }
                    .id(lens)
                    .zIndex(Self.picks)
                    .transition(.asymmetric(insertion: .offset(y: -Self.rise),
                                            // Still and whole until it is covered.
                                            removal: .opacity.animation(.linear(duration: 0.01).delay(0.4))))
            }
        } else {
            content
        }
    }
}
