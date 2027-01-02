import SwiftUI

/// **HOME AND MOVE SHARE ONE CARD.** Home's Private lists the places Move
/// draws as cards, so it wears those cards, in balance order, the next one's
/// rounded top over its foot. Public is Safe's card with its networks on it;
/// All's biggest three are cards too, and what stands for several (Linked,
/// "8 more") is one card that opens into rows, so a dozen tokens are never a
/// dozen cards.
///
/// **EVERY CARD IS ONE DARK, AND ITS LOGO IS ITS COLOUR.** Each card was
/// filled with its brand's or its token's colour. Side by side they were a
/// lot of colour, All's hues had nothing to do with Private's, and the words
/// went from black on lime to white on purple from one card to the next. On
/// one dark every name and figure is white in the same place, the logo is
/// what you know a card by, and the lit edge and the shade keep each one a
/// card. On the light theme's page it is the same card in light grey. (One
/// black card for all of them read as a hole; a band of colour over a dark
/// body left the closed cards as loud as before.)
enum HomePlaceBand {
    struct Tint {
        let fill: Color
        /// The words on it: the theme's own, as its face is.
        let ink: Color
        /// The brand's or the token's own colour. No card is filled with it:
        /// it is what spreads over the receipt while money is made private.
        var hue: Color? = nil
        /// The words that read on `hue`.
        var hueInk: Color = .white
        /// The theme its words are read in, for a face that is the same in
        /// both; nil is the page's own.
        var scheme: ColorScheme? = nil

        /// A card: the face, the theme's words, and the colour it is known by.
        static func card(_ hue: Color? = nil, darkWords: Bool = false) -> Tint {
            Tint(fill: HomePlaceBand.face, ink: DS.textPrimary, hue: hue, hueInk: darkWords ? Color(hex: DSGrey.well) : .white)
        }
    }

    /// The one face every card has: dark on the dark page, and on the light
    /// one a breath off its white, told from the page by its shade. A card
    /// is the same on Home and Move, and the same grey as a list. In dark it
    /// is the grey a list stands on: a step lighter, the cards were the
    /// brightest ground on Home, and the darker one reads better and sits
    /// with the lists under it as one material.
    static let face = Color.adaptive(dark: DSGrey.well, light: DSPale.well)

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
    static let safe: Tint = .card(ReceiveCardTint.account)
    static let aave: Tint = .card(ReceiveCardTint.aave)
    static let olla: Tint = .card(ReceiveCardTint.olla)
    /// Tacit's second chain, which wears Tacit's logo.
    static let starfish: Tint = .card(ReceiveCardTint.starfish)
    /// Starfish where Tacit's row stands in the same list. Make private's
    /// rows carry no names, so in the cards' one dark the two were the same
    /// row twice: there, and only there, its card is Tacit's orange burnt
    /// nearly black, in both themes.
    static let starfishBesideTacit = Tint(fill: ReceiveCardTint.starfish, ink: .white, hue: ReceiveCardTint.starfish, scheme: .dark)

    /// What stands for several things: Linked.
    static let group: Tint = .card()
    /// What is left over, "8 more".
    static let rest: Tint = .card()
    /// A token's card, and the hue the token is known by.
    static func token(_ symbol: String) -> Tint {
        switch symbol.uppercased() {
        case "ETH": .card(Color(hex: "#5b4fd0"))
        case "WETH": .card(Color(hex: "#473bb0"))
        case "STETH", "WSTETH": .card(Color(hex: "#1f6283"))
        case "USDC": .card(Color(hex: "#2063b0"))
        case "EURC": .card(Color(hex: "#17508f"))
        case "USDT": .card(Color(hex: "#186a51"))
        case "USDG": .card(Color(hex: "#3f5c14"))
        case "DAI": .card(Color(hex: "#f5ac37"))
        case "WBTC", "CBBTC": .card(Color(hex: "#f0a95c"))
        case "TAC": .card(ReceiveCardTint.tacit)
        case "UNI": .card(Color(hex: "#b3126a"))
        case "LINK": .card(Color(hex: "#2a4fc4"))
        case "ARB": .card(Color(hex: "#1b4a7a"))
        default: .card()
        }
    }

    /// A gift card category: the mark of a brand it is known by, and that brand's colour.
    static func goods(_ group: BitrefillBuy.Group) -> (tint: Tint, mark: String) {
        switch group {
        case .shopping: (.card(Color(hex: "#ecb97f")), "brand-amazon")
        case .food: (.card(Color(hex: "#016143")), "brand-starbucks")
        case .travel: (.card(Color(hex: "#c9294b")), "brand-airbnb")
        case .games: (.card(Color(hex: "#0a5fc4")), "brand-playstation")
        case .entertainment: (.card(Color(hex: "#1db954")), "brand-spotify")
        case .phone: (.card(Color(hex: "#17aee0")), "brand-att")
        case .money: (.card(Color(hex: "#2a319b")), "brand-visa")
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

    /// A place's colour for a glyph. Privacy Pools' cream is too near the
    /// white of a key at rest, so its glyph is that cream's sand; Railgun's
    /// grey is lifted to a cool one. A network is Safe's, in Safe's green.
    static func glyph(place id: String) -> Color {
        switch id {
        case FeedScreen.homeAztecPlace: Color.adaptive(dark: "#c8fa00", light: "#5a7000")
        case FeedScreen.homePoolsPlace: Color.adaptive(dark: "#e0c48c", light: "#7a6128")
        case FeedScreen.homeRailgunPlace: Color.adaptive(dark: "#9c9cb4", light: "#55555f")
        case FeedScreen.homeTacitPlace: glyph("TAC")
        default: Color.adaptive(dark: "#12ff80", light: "#00783c")
        }
    }

    /// A private place's card.
    static func tint(_ id: String) -> Tint? {
        switch id {
        case FeedScreen.homeAztecPlace: .card(ReceiveCardTint.aztec, darkWords: true)
        case FeedScreen.homePoolsPlace: .card(ReceiveCardTint.pools, darkWords: true)
        case FeedScreen.homeRailgunPlace: .card(ReceiveCardTint.railgun)
        case FeedScreen.homeTacitPlace: .card(ReceiveCardTint.tacit, darkWords: true)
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

    /// A card's words in the theme its face needs (`HomePlaceBand.Tint.scheme`).
    func cardScheme(_ scheme: ColorScheme?) -> some View {
        transformEnvironment(\.colorScheme) { now in
            if let scheme { now = scheme }
        }
    }

    /// A warning in a group's rows keeps its amber: grey is the app's own
    /// surface, and only a brand's colour turns every word to one ink.
    func groupKeepsAmber(_ warns: Bool) -> some View {
        transformEnvironment(\.cardInk) { ink in
            if warns { ink = nil }
        }
    }
}

/// The colour a place is known by, from its own mark. No card is filled with
/// it (`HomePlaceBand`): it is what the place's logo and its key's glyph wear.
enum ReceiveCardTint {
    /// Aztec's lime is its brand page's (aztec.network/brand). Tacit's orange
    /// and Safe's green are their marks' own.
    static let aztec = Color(hex: "#c8fa00")
    static let pools = Color(hex: "#f2f1ec")
    /// One grey on Home and in Move (owner, 2026-12-23), light enough to be
    /// a card on Home's grey; its words are white.
    static let railgun = Color(hex: "#62626c")
    static let tacit = Color(hex: "#f7931a")
    /// Tacit's second chain (Starfish) wears Tacit's logo and has no colour of
    /// its own, so the card's is what tells the two apart: Tacit's orange
    /// burnt nearly black, with white words. One step deeper read as the same
    /// card twice; black itself is lost on the page.
    static let starfish = Color(hex: "#5e3206")
    static let account = Color(hex: "#12ff80")
    /// Where money earns in the open: Aave's and Olla's marks' own.
    static let aave = Color(hex: "#9c9afc")
    static let olla = Color(hex: "#ffa8ef")
}
