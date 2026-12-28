import SwiftUI

/// **SEND'S AND SWAP'S TOKENS ARE HOME'S CARDS, IN THE PAGE'S OWN LIST.**
/// Each private place is its brand's card, one behind another, under the word
/// Private; Safe is one green card with its networks under the word Public.
/// The words are there because the cards alone did not say it: Safe behind the
/// private ones read as one of them. No wallet stands round them. One
/// place stands open at a time, so the list is short until you choose one.
///
/// They stand on the same points as Home's and Move's, side to side (`out`);
/// their group's word takes the line over them.
struct MovePlaceCards: View {
    /// How far the cards run out past the page's own edges, to Home's.
    static var out: CGFloat { DSRoomChassis.leadInset - HomeSlipPaper.margin - HomePlaceBand.inset }

    let places: [MoveTokenPlace]
    /// Under a balance that says what they are, in Home's own column (Earn).
    var headed = false
    /// The first place stands open as the list arrives: where picking a token
    /// is all the page asks, your biggest is one tap away. The question over
    /// it names the group, so no word does (Make private).
    var opensFirst = false
    /// The place it was asked for from, open as the list arrives: a network
    /// open on Home, whose key said it starts there.
    var starts: String?
    /// The place standing open; none until a tap or a pick opens one.
    @State private var open: String?

    private var held: [MoveTokenPlace] { places.filter { !$0.choices.isEmpty || $0.act != nil } }

    var body: some View {
        let privately = held.filter { Self.hidden.contains($0.id) }
        // Out in the open: where it earns, each its own card, then Safe.
        let earning = held.filter { !Self.hidden.contains($0.id) && $0.id != "safe" && Self.band($0.id) != nil }
        let networks = held.filter { Self.band($0.id) == nil }
        // Send's To names Safe whole: one card, one tap.
        let whole = held.first { $0.id == "safe" }
        let publicly = !earning.isEmpty || !networks.isEmpty || whole != nil
        // Under a balance a lone group needs no name: the page says it.
        let named = !(headed || opensFirst) || (publicly && !privately.isEmpty)
        VStack(spacing: 0) {
            if headed {
                // One stack by worth, as Home's: under a head each, a card
                // alone and shut was one short row, a stripe. Its own line
                // says Private or Public.
                stack(held)
            } else if !privately.isEmpty {
                if named { MoveGroupWord(String(localized: "Private")) }
                stack(privately)
            }
            if !headed, publicly {
                if named { MoveGroupWord(String(localized: "Public")).padding(.top, privately.isEmpty ? 0 : DS.Space.s4) }
                if !earning.isEmpty { stack(earning) }
                if whole != nil || !networks.isEmpty {
                    HomePlaceCard(band: HomePlaceBand.safe, open: false, last: true, shades: false) {
                        if let whole { placeLine(whole) } else { safe(networks) }
                    } rows: { EmptyView() }
                    .padding(.top, earning.isEmpty ? 0 : DS.Space.s4)
                }
            }
        }
        .padding(.horizontal, headed ? 0 : -Self.out)
        // What is already picked is in view when the list comes back.
        .onAppear { open = held.first { $0.choices.contains(where: \.picked) }?.id ?? starts ?? (opensFirst ? held.first?.id : nil) }
        // The list stands before the page has read where it was asked from.
        .onChange(of: starts) { if open == nil { open = starts } }
    }

    /// One group's cards, one behind another.
    private func stack(_ places: [MoveTokenPlace]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(places.enumerated()), id: \.element.id) { n, place in
                if let band = Self.band(place.id) {
                    HomePlaceCard(band: band, open: open == place.id, last: n == places.count - 1, shades: n > 0) {
                        placeLine(place)
                        if headed, n == places.count - 1, open != place.id { under(place) }
                    } rows: {
                        tokens(place)
                    }
                    .zIndex(Double(n))
                }
            }
        }
    }

    /// The places that keep a move private.
    private static let hidden: Set<String> = ["aztec", "pools", "railgun", "tacit", "tacit-swap", "starfish"]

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

    /// The front card's second line, under its name: what gives it a card's
    /// height when it lies in front, or alone. The row above says it aloud.
    @ViewBuilder private func under(_ place: MoveTokenPlace) -> some View {
        if let rule = place.rule {
            Button { toggle(place) } label: {
                Text(verbatim: rule)
                    .dsText(.label15).monospacedDigit()
                    .cardInked(DS.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, DS.Mark.row + DS.Space.s4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
            .accessibilityHidden(true)
        }
    }

    private func toggle(_ place: MoveTokenPlace) {
        withAnimation(DS.Motion.standard) { open = open == place.id ? nil : place.id }
    }

    private func placeLine(_ place: MoveTokenPlace) -> some View {
        TravelRow { go in
            HomeHoldingLine(name: place.title ?? "", fact: place.fact, figure: place.total, spoken: headed ? place.rule : nil, state: place.act == nil ? open == place.id : nil,
                            act: { if let act = place.act { go(act) } else { toggle(place) } }) {
                if let mark = place.mark { DSPlaceMark(mark: mark) }
            }
        }
    }

    @ViewBuilder private func tokens(_ place: MoveTokenPlace) -> some View {
        ForEach(place.choices) { c in
            TravelRow { go in
                HomeHoldingLine(name: c.symbol, fact: c.line == c.sub ? nil : c.line, figure: c.sub ?? c.door, act: {
                    DSHaptic.selection()
                    go(c.act)
                }) { MoveChoiceMark(symbol: c.symbol) }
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
        case "safe": HomePlaceBand.safe
        case "tacit", "tacit-swap": HomePlaceBand.tint(FeedScreen.homeTacitPlace)
        case "starfish": HomePlaceBand.starfish
        default: nil
        }
    }
}

/// A public token already picked, on its own card as Home's All has it, its
/// network beside its name. Never Safe's green: no word on it says Safe, so
/// the green said nothing, and the token's colour says which token. A tap
/// brings the list back. The page over it says how much, so the card does not.
struct MovePickedCard: View {
    let choice: MoveTokenChoice

    var body: some View {
        HomePlaceCard(band: HomePlaceBand.token(choice.symbol), open: false, last: true, shades: false) {
            HomeHoldingLine(name: choice.symbol, fact: choice.network, act: choice.act) {
                MoveChoiceMark(symbol: choice.symbol)
            }
            // Alone, it stands in the middle of its card, which runs on past it.
            .offset(y: HomePlaceBand.run / 2)
        } rows: { EmptyView() }
        .padding(.horizontal, -MovePlaceCards.out)
    }
}

/// A token's mark on a card. A pool is two tokens, so its mark is two.
private struct MoveChoiceMark: View {
    let symbol: String

    var body: some View {
        let pair = symbol.split(separator: "/").map(String.init)
        if pair.count == 2 {
            AssetPairMark(first: pair[0], second: pair[1], size: DS.Mark.row * 0.78)
        } else {
            AssetMark(name: symbol, size: DS.Mark.row)
        }
    }
}

/// A group's word on the page, over its cards' names: Send's, Swap's and
/// Receive's Private and Public.
struct MoveGroupWord: View {
    private let word: String
    init(_ word: String) { self.word = word }

    var body: some View {
        Text(verbatim: word)
            .dsText(.label15)
            .foregroundStyle(DS.textSecondary)
            .padding(.leading, DS.Space.s4)
            .padding(.bottom, DS.Space.s2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}
