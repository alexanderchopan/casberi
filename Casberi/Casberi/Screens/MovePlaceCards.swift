import SwiftUI

/// **SEND'S AND SWAP'S TOKENS ARE HOME'S CARDS, IN THE PAGE'S OWN LIST.**
/// Each private place is its brand's card, then Safe in one green card with
/// its networks. They are cards and nothing more: no wallet round them and no
/// Private or Public to pick first, because the cards already say it. One
/// place stands open at a time, so the list is short until you choose one.
///
/// They stand on the same points as Home's and Move's, side to side and top
/// to bottom, so coming here from either moves nothing (`out`, `lift`).
struct MovePlaceCards: View {
    /// How far the cards run out past the page's own edges, to Home's.
    static var out: CGFloat { DSRoomChassis.leadInset - HomeSlipPaper.margin - HomePlaceBand.inset }
    /// What the list gives up over the cards, on top of its own air, for the
    /// first to stand where Home's first does, to the pixel: a third of a
    /// point showed as a twitch as one screen gave way to the other.
    static let lift: CGFloat = 6

    let places: [MoveTokenPlace]
    /// In a money card's pocket, as on Home: it ends square, on its grey.
    var pocket = false
    /// The place standing open; none until a tap or a pick opens one.
    @State private var open: String?

    private var held: [MoveTokenPlace] { places.filter { !$0.choices.isEmpty || $0.act != nil } }

    var body: some View {
        let privately = held.filter { Self.band($0.id) != nil }
        let publicly = held.filter { Self.band($0.id) == nil }
        VStack(spacing: 0) {
            ForEach(Array(privately.enumerated()), id: \.element.id) { n, place in
                if let band = Self.band(place.id) {
                    let last = publicly.isEmpty && n == privately.count - 1
                    HomePlaceCard(band: band, open: open == place.id, last: last, ends: last && !pocket, shades: pocket || n > 0) {
                        placeLine(place)
                    } rows: {
                        tokens(place)
                    }
                    .zIndex(Double(n))
                }
            }
            if !publicly.isEmpty {
                HomePlaceCard(band: HomePlaceBand.safe, open: false, last: true, ends: true, shades: !privately.isEmpty) {
                    safe(publicly)
                } rows: { EmptyView() }
                .zIndex(Double(privately.count))
            }
        }
        .padding(.horizontal, pocket ? 0 : -Self.out)
        // What is already picked is in view when the list comes back.
        .onAppear { open = held.first { $0.choices.contains(where: \.picked) }?.id }
    }

    private func safe(_ networks: [MoveTokenPlace]) -> some View {
        VStack(spacing: 0) {
            HomeHoldingLine(name: "Safe", act: nil) { DSPlaceMark(mark: "brand-safe") }
            ForEach(networks) { place in
                VStack(spacing: 0) {
                    placeLine(place)
                    if open == place.id {
                        VStack(spacing: 0) { tokens(place) }.homeHoldingNest()
                    }
                }
                .geometryGroup()
            }
        }
        // The green is the same in both themes, so its words are too.
        .environment(\.colorScheme, .light)
    }

    private func placeLine(_ place: MoveTokenPlace) -> some View {
        HomeHoldingLine(name: place.title ?? "", fact: place.fact, figure: place.total, state: place.act == nil ? open == place.id : nil,
                        act: place.act ?? { withAnimation(DS.Motion.standard) { open = open == place.id ? nil : place.id } }) {
            if let mark = place.mark { DSPlaceMark(mark: mark) }
        }
    }

    @ViewBuilder private func tokens(_ place: MoveTokenPlace) -> some View {
        ForEach(place.choices) { c in
            HomeHoldingLine(name: c.symbol, fact: c.line == c.sub ? nil : c.line, figure: c.sub ?? c.door, act: {
                DSHaptic.selection()
                c.act()
            }) {
                // A pool is two tokens, so its mark is two.
                let pair = c.symbol.split(separator: "/").map(String.init)
                if pair.count == 2 {
                    AssetPairMark(first: pair[0], second: pair[1], size: DS.Mark.row * 0.78)
                } else {
                    AssetMark(name: c.symbol, size: DS.Mark.row)
                }
            }
            .disabled(c.dim)
            .opacity(c.dim ? 0.4 : 1)
            .accessibilityAddTraits(c.picked ? .isSelected : [])
        }
        if let more = place.more {
            HomeHoldingLine(name: more.words, nameInk: DS.textSecondary, quiet: true,
                            act: { withAnimation(DS.Motion.standard) { more.act() } })
        }
    }

    /// The place's own card colour; a network has none, it is Safe's.
    private static func band(_ id: String) -> HomePlaceBand.Tint? {
        switch id {
        case "aztec": HomePlaceBand.tint(FeedScreen.homeAztecPlace)
        case "pools": HomePlaceBand.tint(FeedScreen.homePoolsPlace)
        case "railgun": HomePlaceBand.tint(FeedScreen.homeRailgunPlace)
        case "aave": HomePlaceBand.aave
        case "olla": HomePlaceBand.olla
        case "tacit", "tacit-swap", "starfish": HomePlaceBand.tint(FeedScreen.homeTacitPlace)
        default: nil
        }
    }
}
