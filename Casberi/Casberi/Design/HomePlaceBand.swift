import SwiftUI

/// **HOME AND MOVE SHARE ONE CARD (owner, 2026-12-23: the same four places
/// drawn two ways "made the app feel like two apps").** Home's Private lists
/// the places Move draws as cards, so it wears those cards: each a whole card
/// in its brand's colour, in balance order, the next one's rounded top over
/// its foot. Public is Safe's card, its networks on its own green;
/// All's biggest three are cards too, each in its token's colour, and what
/// stands for several (Linked, "8 more") is one grey card that opens into
/// rows: a colour is one token and grey is a group, so a dozen tokens are
/// never a dozen cards. (One black card for all of them read as a hole.)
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
    /// How far the cards stand in from the thread's edge.
    static let inset: CGFloat = 8
    /// The last card runs on past its row, so rounded at both ends it is
    /// still a card and not a capsule.
    static let run: CGFloat = 16
    /// How tall a notes pocket's last card is at least (`NotePocket`).
    static let foot: CGFloat = 46
    /// A Copy chip on a place, on Home's card and under it.
    static let chip: CGFloat = 30
    private static let dark = Color(hex: DSGrey.well)

    static let safe = Tint(fill: ReceiveCardTint.account, ink: dark)
    static let aave = Tint(fill: ReceiveCardTint.aave, ink: dark)
    static let olla = Tint(fill: ReceiveCardTint.olla, ink: dark)
    /// The dark one of Tacit's two, since they wear one logo.
    static let starfish = Tint(fill: ReceiveCardTint.starfish, ink: .white)

    /// What stands for several things: Linked. Dark, since it opens onto
    /// a dozen accounts and fills the screen, but never so dark that it is lost on
    /// the black: the eye then starts the stack at the card under it, and the
    /// cards seem to move from view to view. Its edge is lit for the same reason
    /// (`CardThickness.groupEdge`). Its words
    /// are the app's own, since it is light on a light page.
    static let group = Tint(fill: Color.adaptive(dark: DSGrey.lifted, light: "#dadadf"), ink: DS.textPrimary)
    /// What is left over, "8 more": a step nearer the page than Linked, which
    /// can be most of your money. In one grey the two read as one kind of thing.
    static let rest = Tint(fill: Color.adaptive(dark: DSGrey.card, light: "#e6e6ea"), ink: DS.textPrimary)
    /// A token's card. Its own hue, as deep as white words need (6:1) unless
    /// the hue is a bright one, which takes dark words. Two tokens of one
    /// family stand a step apart, so they never read as one card. A token
    /// with no hue here is a plain dark card, not the group's grey.
    static func token(_ symbol: String) -> Tint {
        switch symbol.uppercased() {
        case "ETH": Tint(fill: Color(hex: "#5b4fd0"), ink: .white)
        case "WETH": Tint(fill: Color(hex: "#473bb0"), ink: .white)
        case "STETH", "WSTETH": Tint(fill: Color(hex: "#1f6283"), ink: .white)
        case "USDC": Tint(fill: Color(hex: "#2063b0"), ink: .white)
        case "EURC": Tint(fill: Color(hex: "#17508f"), ink: .white)
        case "USDT": Tint(fill: Color(hex: "#186a51"), ink: .white)
        case "USDG": Tint(fill: Color(hex: "#3f5c14"), ink: .white)
        case "DAI": Tint(fill: Color(hex: "#f5ac37"), ink: dark)
        case "WBTC", "CBBTC": Tint(fill: Color(hex: "#f0a95c"), ink: dark)
        case "TAC": Tint(fill: ReceiveCardTint.tacit, ink: dark)
        case "UNI": Tint(fill: Color(hex: "#b3126a"), ink: .white)
        case "LINK": Tint(fill: Color(hex: "#2a4fc4"), ink: .white)
        case "ARB": Tint(fill: Color(hex: "#1b4a7a"), ink: .white)
        default: Tint(fill: Color.adaptive(dark: DSGrey.lifted, light: "#ffffff"), ink: DS.textPrimary)
        }
    }

    /// A gift card category: the colour and the mark of a brand it is known by.
    static func goods(_ group: BitrefillBuy.Group) -> (tint: Tint, mark: String) {
        switch group {
        case .shopping: (Tint(fill: Color(hex: "#ecb97f"), ink: dark), "brand-amazon")
        case .food: (Tint(fill: Color(hex: "#016143"), ink: .white), "brand-starbucks")
        case .travel: (Tint(fill: Color(hex: "#c9294b"), ink: .white), "brand-airbnb")
        case .games: (Tint(fill: Color(hex: "#0a5fc4"), ink: .white), "brand-playstation")
        case .entertainment: (Tint(fill: Color(hex: "#1db954"), ink: dark), "brand-spotify")
        case .phone: (Tint(fill: Color(hex: "#17aee0"), ink: dark), "brand-att")
        case .money: (Tint(fill: Color(hex: "#2a319b"), ink: .white), "brand-visa")
        }
    }

    /// A token's colour for a glyph on a grey key: its card's own is made for
    /// white words on it, and as a thin line on dark grey it was lost. A token
    /// with no colour of its own is a cool grey: white is a key at rest.
    static func glyph(_ symbol: String) -> Color {
        // A pair ("TAC/ETH") goes by its first token.
        switch symbol.uppercased().prefix(while: { $0 != "/" }) {
        case "ETH": Color.adaptive(dark: "#9d94ff", light: "#5b4fd0")
        case "WETH": Color.adaptive(dark: "#8f84f0", light: "#473bb0")
        case "STETH", "WSTETH": Color.adaptive(dark: "#5fb0d8", light: "#1f6283")
        case "USDC": Color.adaptive(dark: "#55a6f5", light: "#2063b0")
        case "EURC": Color.adaptive(dark: "#5b9be6", light: "#17508f")
        case "USDT": Color.adaptive(dark: "#3fbf95", light: "#186a51")
        case "USDG": Color.adaptive(dark: "#9ac44a", light: "#3f5c14")
        case "DAI": Color.adaptive(dark: "#f5ac37", light: "#855700")
        case "WBTC", "CBBTC": Color.adaptive(dark: "#f0a95c", light: "#8a5010")
        case "TAC": Color.adaptive(dark: "#f7931a", light: "#96500a")
        case "UNI": Color.adaptive(dark: "#ee7fce", light: "#b3126a")
        case "LINK": Color.adaptive(dark: "#7f9cff", light: "#2a4fc4")
        case "ARB": Color.adaptive(dark: "#5fa8e8", light: "#1b4a7a")
        default: Color.adaptive(dark: "#9fb0cc", light: "#4f5d78")
        }
    }

    /// A place's colour for a glyph. Privacy Pools' card is a cream too near
    /// the white of a key at rest, so its glyph is that cream's sand; Railgun's
    /// grey is lifted to a cool one. A network is Safe's, on Safe's green.
    static func glyph(place id: String) -> Color {
        switch id {
        case FeedScreen.homeAztecPlace: Color.adaptive(dark: "#c8fa00", light: "#5a7000")
        case FeedScreen.homePoolsPlace: Color.adaptive(dark: "#e0c48c", light: "#7a6128")
        case FeedScreen.homeRailgunPlace: Color.adaptive(dark: "#9c9cb4", light: "#55555f")
        case FeedScreen.homeTacitPlace: glyph("TAC")
        default: Color.adaptive(dark: "#12ff80", light: "#00783c")
        }
    }

    /// A co-signer's wallet, in its own colour, each deep enough for white
    /// words. OKX's is its green in shade, since the bright one takes none.
    static func wallet(_ name: String) -> Tint? {
        switch name {
        case "Base": Tint(fill: Color(hex: "#0a3a9e"), ink: .white)
        case "Ambire": Tint(fill: Color(hex: "#3d188c"), ink: .white)
        case "MetaMask": Tint(fill: Color(hex: "#6b2c06"), ink: .white)
        case "Rabby": Tint(fill: Color(hex: "#333c86"), ink: .white)
        case "Zerion": Tint(fill: Color(hex: "#123c98"), ink: .white)
        case "Rainbow": Tint(fill: Color(hex: "#143a8c"), ink: .white)
        case "OKX": Tint(fill: Color(hex: "#33480a"), ink: .white)
        default: nil
        }
    }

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

    /// A card's cut: its top round, the one over it showing in the corners,
    /// and its foot square under the next card. The last lies loose on the
    /// page, so its foot is round too.
    static func shape(last: Bool) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: corner, bottomLeadingRadius: last ? corner : 0,
                               bottomTrailingRadius: last ? corner : 0, topTrailingRadius: corner, style: .continuous)
    }
}

extension View {
    /// The cards' place under the balance: `HomePlaceBand.inset` in from the
    /// thread's edge, so a mark stands where the balance's first digit does.
    func homePlaceCards() -> some View {
        padding(.horizontal, HomePlaceBand.inset - DS.Space.s4)
            .padding(.top, DS.Space.s2)
    }

    /// A warning in a group's rows keeps its amber: grey is the app's own
    /// surface, and only a brand's colour turns every word to one ink.
    func groupKeepsAmber(_ warns: Bool) -> some View {
        transformEnvironment(\.cardInk) { ink in
            if warns { ink = nil }
        }
    }
}
