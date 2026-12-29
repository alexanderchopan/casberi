import SwiftUI

/// **ALL, PRIVATE AND PUBLIC ARE THREE KEYS OVER A BARE BALANCE.** The views
/// were three cards stacked with your cards inside the front one, so the head
/// of Home was three plates and then three more cards, and what you press sat
/// in a box. The keys choose, the balance is read, the cards are touched: only
/// what answers the hand has a surface.
///
/// One bar, as the verbs are, the picked one pushed in (`BarFace`). They keep
/// their order and their places, so a pick moves nothing. On Move the picked
/// one stands alone in its own seat: the other views can't be picked there.
///
/// It is as tall as the two strips and the name it replaced, which is what
/// keeps the balance and the cards on one point across Home and Move.
struct HomeLensKeys: View {
    let lens: HoldingsLens
    /// When the balance was read, or what it leaves out.
    var stamp: Text? = nil
    /// Nil where the view is said and not picked (Move).
    var pick: ((HoldingsLens) -> Void)? = nil

    /// Private before Public, as every list of places has it.
    static let order: [HoldingsLens] = [.all, .privately, .publicly]
    /// The air over the keys, and between them and the stamp's line.
    private static let over: CGFloat = 21
    private static let under: CGFloat = 25 - BarFace.depth
    /// Wide enough that three short words make three even keys.
    private static let wide: CGFloat = 90

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: MoveBarKey.seam) {
                ForEach(pick == nil ? [lens] : Self.order) { one in key(one) }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            // Three words on one line: past this size the last was cut short.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("Holdings by"))
            .padding(.top, Self.over)
            .padding(.bottom, Self.under)
            // The line is there with nothing to say, so a balance that turns
            // old moves nothing.
            Text(verbatim: " ")
                .dsText(.widgetChrome15)
                .accessibilityHidden(true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) {
                    if let stamp {
                        stamp
                            .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                            // Clear of the figure's tops, which it was touching.
                            .offset(y: -DS.Space.s1)
                            .transition(.opacity)
                    }
                }
        }
    }

    @ViewBuilder private func key(_ one: HoldingsLens) -> some View {
        let on = one == lens
        let word = Text(one.label)
            .dsText(.body20).fontWeight(.semibold)
            .foregroundStyle(DS.textPrimary)
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, DS.Space.s3)
            .frame(minWidth: Self.wide, minHeight: DS.Hit.min)
        if let pick {
            Button {
                DSHaptic.key()
                pick(one)
            } label: { word }
                .buttonStyle(PressBar(corners: MoveBarKey.corners(first: one == Self.order.first, last: one == Self.order.last), on: on))
                // Pressed already, it has nowhere to go.
                .allowsHitTesting(!on)
                .accessibilityAddTraits(on ? .isSelected : [])
        } else {
            word.modifier(BarFace(corners: MoveBarKey.corners(first: true, last: true), on: true, down: false))
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// The face of a card in the wallet: a page's opening, the Notes pocket, the
/// bubble growing into either.
enum WalletCardFace {
    /// How much of a card behind another shows: its name's line.
    static let peek: CGFloat = 38
    /// The card in front, a step lighter than those behind it.
    static let front = Color.adaptive(dark: DSGrey.card, light: DSPale.well)
    /// Behind it, farthest first.
    static let behind = [Color.adaptive(dark: DSGrey.well, light: DSPale.lifted),
                         Color.adaptive(dark: DSGrey.behind, light: DSPale.card)]
    static var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(cornerRadii: .init(topLeading: HomeSlipPaper.corner, bottomLeading: HomeSlipPaper.corner,
                                                  bottomTrailing: HomeSlipPaper.corner, topTrailing: HomeSlipPaper.corner),
                               style: .continuous)
    }
    /// The front card's own air over its name.
    static let headAir: CGFloat = DS.Space.s3
}
