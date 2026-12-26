import SwiftUI

/// **HOME AND MOVE SHARE ONE CARD (owner, 2026-12-23: the same four places
/// drawn two ways "made the app feel like two apps").** Home's Private lists
/// the places Move draws as cards, so it wears those cards: each a whole card
/// in its brand's colour, in balance order, the next one's rounded top over
/// its foot. Public is Safe's card, its networks on its own green;
/// All's tokens lie loose in the same pocket (`homeAllWell`), on its floor (a
/// lighter card behind them "looks weird", owner, 2026-12-23).
/// (A band of colour on a neutral card was drawn the same day and passed
/// over for whole cards once both were seen.)
enum HomePlaceBand {
    struct Tint {
        let fill: Color
        /// The words on it: fixed, because the card is in both themes.
        let ink: Color
        /// Its fill on the light theme's page, where a pale card loses its edge.
        var onLight: Color? = nil
    }

    static let corner: CGFloat = 18
    /// How far the cards stand in from the money card's edge.
    static let inset: CGFloat = 8
    /// The last card runs on past its row and ends square, as Move's does
    /// in its shell: rounded at both ends it read as a capsule.
    static let run: CGFloat = 16
    /// The money card's own grey under the last card, empty: the same foot
    /// as Move's shell, where Move says "Drop it here".
    static let foot: CGFloat = 46
    /// A Copy chip on a place, on Home's card and under it.
    static let chip: CGFloat = 30
    /// The pocket's floor, where nothing stands in it: the page's black in
    /// dark, since the dark greys barely part from the card. Black took over
    /// a light screen, so there it is the farthest card's grey.
    static let well = Color.adaptive(dark: "#000000", light: "#e6e6ea")
    private static let dark = Color(hex: DSGrey.well)

    static let safe = Tint(fill: ReceiveCardTint.account, ink: dark)
    static let aave = Tint(fill: ReceiveCardTint.aave, ink: dark)
    static let olla = Tint(fill: ReceiveCardTint.olla, ink: dark)

    /// A private place's card, as Move's card for it is coloured.
    static func tint(_ id: String) -> Tint? {
        switch id {
        case FeedScreen.homeAztecPlace: Tint(fill: ReceiveCardTint.aztec, ink: dark)
        case FeedScreen.homePoolsPlace: Tint(fill: ReceiveCardTint.pools, ink: dark, onLight: ReceiveCardTint.poolsOnLight)
        case FeedScreen.homeRailgunPlace: Tint(fill: ReceiveCardTint.railgun, ink: .white)
        case FeedScreen.homeTacitPlace: Tint(fill: ReceiveCardTint.tacit, ink: dark)
        default: nil
        }
    }

    /// A card's top: the one over it shows in its corners, and its foot is
    /// square, under the next card or on the money card's grey.
    static var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: corner, topTrailingRadius: corner, style: .continuous)
    }

    /// A card that ends on the page itself (Send's and Swap's lists).
    static var whole: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: corner, bottomLeadingRadius: corner, bottomTrailingRadius: corner,
                               topTrailingRadius: corner, style: .continuous)
    }
}

extension View {
    /// The cards' place in the money card: `HomePlaceBand.inset` from its
    /// sides, so a mark stands where the balance's first digit does.
    func homePlaceCards() -> some View {
        padding(.horizontal, HomePlaceBand.inset - DS.Space.s4)
            .padding(.top, DS.Space.s2)
    }
}
