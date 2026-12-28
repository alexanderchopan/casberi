import SwiftUI

/// **ON BUY YOUR WALLET STEPS ASIDE.** What Buy lists is not your money, so
/// Home's cards do not turn into it as they do into Send's: they slide down
/// off it and wait at the foot, their tops showing, and Back slides them up
/// again (`CardTravel`). They are Home's own cards, as it drew them, whichever
/// view you left; a page some other door raised has none.
@MainActor @Observable final class WalletAside {
    static let shared = WalletAside()

    struct Card {
        /// The token it is, which Buy may list too; nil for a group or a place.
        let name: String?
        let fill: UIColor
    }

    /// Top first, as they stood.
    private(set) var cards: [Card] = []

    func put(_ cards: [Card]) { self.cards = cards }
    func clear() { cards = [] }

    /// How much of each shows over the one in front of it.
    static let peek: CGFloat = 14
    /// The front card's top, over the foot it carries.
    static let air: CGFloat = 11
    /// How far the wallet stands over the foot, which a list must clear.
    var rise: CGFloat { cards.isEmpty ? 0 : Self.air + Self.peek * CGFloat(cards.count - 1) }
}

/// The wallet at Buy's foot: blank tops, one behind another, the front one
/// running off the screen with Back and the step's word on it.
struct WalletAsideCards: View {
    /// The tokens the page lists, out of the wallet while it does.
    let out: Set<String>

    var body: some View {
        let cards = WalletAside.shared.cards
        ZStack(alignment: .top) {
            ForEach(Array(cards.enumerated()), id: \.offset) { n, card in
                if card.name.map(out.contains) != true {
                    HomePlaceBand.shape(last: false).fill(Color(uiColor: card.fill))
                        .background { TravelMark(kind: .aside, name: card.name, place: n) }
                        .cardEdge(HomePlaceBand.shape(last: false))
                        .cardShade(on: n > 0)
                        .padding(.top, WalletAside.peek * CGFloat(n))
                }
            }
        }
        .frame(height: MoveDeck.footHeight + WalletAside.shared.rise + Self.under)
        // Past the screen's edge, under the home indicator.
        .padding(.bottom, -Self.under)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static let under: CGFloat = 60
}

extension AnyTransition {
    /// Off the foot of the screen, and back up from it.
    static let walletAside = AnyTransition.offset(y: 260)
}

extension EnvironmentValues {
    /// The foot stands on a card: its disc and its word are a step lighter
    /// than the card and solid, since glass takes a card's colour.
    @Entry var footOnCard = false
}
