import SwiftUI

/// **RECEIVE'S TWO PICKERS,** Token and Network, in the bubbles Send asks
/// From and To with: a known control, in the place the balance stands, over
/// the cards that answer it. Unpicked they say "Any token" and "Any network":
/// neither has to be picked, and every card has its Copy before anything is
/// asked. The one whose list is open is lit as Send's is; a pick is taken
/// back at the bubble's own end, as a side is on Send.
struct ReceivePickers: View {
    let ask: ReceiveAsk
    let picking: HomeReceive.Pick?
    let pick: (HomeReceive.Pick) -> Void
    let clear: (HomeReceive.Pick) -> Void
    @Environment(\.receiveTravel) private var travel
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        MovePadWell {
            side(.token, picked: ask.token != nil) {
                MovePadSide(word: String(localized: "Token"), text: ask.token ?? String(localized: "Any token"),
                            face: ask.token.map { symbol in
                                AnyView(AssetMark(name: symbol, size: MovePad.pillMark).receiveTravels("token:\(symbol)", in: travel))
                            },
                            tone: tone(.token, picked: ask.token != nil), seat: .top) { pick(.token) }
            }
            side(.network, picked: ask.network != nil) {
                MovePadSide(word: String(localized: "Network"), text: ask.network ?? String(localized: "Any network"),
                            face: ask.network.map { name in
                                AnyView(ReceiveNetworkMark(name: name, size: MovePad.pillMark).receiveTravels("network:\(name)", in: travel))
                            },
                            tone: tone(.network, picked: ask.network != nil), seat: .bottom) { pick(.network) }
            }
        }
    }

    /// A bubble, and the way to take its pick back right at its end: Send's
    /// own stands at the row's far edge, a screen away from a bubble this short.
    private func side<Bubble: View>(_ which: HomeReceive.Pick, picked: Bool, @ViewBuilder bubble: () -> Bubble) -> some View {
        HStack(spacing: 0) {
            // At the largest text the bubble keeps the row's width, so its
            // words shrink before they run off the screen.
            bubble().fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: false)
            if picked {
                Button {
                    clear(which)
                    DSHaptic.selection()
                } label: {
                    Image(systemName: "xmark").dsGlyph(.caption, weight: .semibold)
                        .foregroundStyle(DS.textSecondary)
                        .frame(width: DS.Hit.min, height: DS.Hit.min)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressSpring())
                .accessibilityLabel(Text("Remove"))
                .transition(.opacity)
            }
            Spacer(minLength: 0)
        }
    }

    private func tone(_ side: HomeReceive.Pick, picked: Bool) -> MoveChipTone {
        picking == side ? .open : picked ? .answered : .empty
    }

    /// A network's bundled mark: the account's networks by their own, Aztec
    /// and the Tacit chain by their place's.
    static func mark(network name: String) -> String? {
        if let known = YourAccountOp.networks.first(where: { $0.name == name }) { return MoveSentence.networkMark(known) }
        return name == ReceiveAsk.Door.aztecNetwork ? "brand-aztec" : name == ReceiveAsk.Door.tacitChain ? "brand-tacit" : nil
    }
}

/// A network's mark at a size, in a bubble or a row.
struct ReceiveNetworkMark: View {
    let name: String
    let size: CGFloat

    var body: some View {
        if let mark = ReceivePickers.mark(network: name) {
            MoveRowMark(network: mark, size: size)
        } else {
            AssetMark(name: name, size: size)
        }
    }
}

extension EnvironmentValues {
    /// The space a picked mark travels in, from its row to its bubble.
    @Entry var receiveTravel: Namespace.ID? = nil
}

extension View {
    /// A mark that is the same mark in a list's row and in its bubble: picked,
    /// it goes from one to the other, as a side's does on Send.
    @ViewBuilder func receiveTravels(_ id: String, in space: Namespace.ID?) -> some View {
        if let space { matchedGeometryEffect(id: id, in: space) } else { self }
    }
}

/// Gives the pickers and their lists one space for a mark to travel in.
struct ReceiveTravelSpace: ViewModifier {
    @Namespace private var space

    func body(content: Content) -> some View { content.environment(\.receiveTravel, space) }
}

/// **THE LIST A PICKER OPENS,** in the cards' place and on their material: a
/// row a token, or a row a network. Each row ends in the marks of the places
/// here that take it, every place in a column of its own, so the list reads
/// across and down as a table, logos only. A row no card answers with the
/// other pick steps back. The tokens you hold lead the token list, which ends
/// in a field for a token it does not name, since Railgun and Safe take any.
struct ReceivePickList: View {
    let pick: HomeReceive.Pick
    let places: [(id: String, doors: [ReceiveAsk.Door])]
    /// A place in another view: a pick it answers is kept, though no card
    /// here does, and the view points to it.
    var reach: [ReceiveAsk.Door] = []
    var held: [String] = []
    let ask: ReceiveAsk
    let choose: (ReceiveAsk) -> Void
    @State private var typed = ""
    @ScaledMetric(relativeTo: .title3) private var pitch: CGFloat = HomeHoldingPitch.line
    @Environment(\.receiveTravel) private var travel

    var body: some View {
        let doors = places.map(\.doors)
        let kept = reach.isEmpty ? doors : doors + [reach]
        VStack(spacing: 0) {
            switch pick {
            case .token:
                ForEach(ReceiveAsk.offered(doors, first: held), id: \.self) { symbol in
                    row(symbol, on: ask.token == symbol, live: ask.live(token: symbol, doors),
                        asked: ReceiveAsk(token: symbol, network: ask.network)) {
                        choose(ask.picking(token: symbol, kept))
                    } mark: {
                        AssetMark(name: symbol, size: DS.Mark.row)
                            // The picked one is already in its bubble.
                            .receiveTravels("token:\(symbol)", in: ask.token == symbol ? nil : travel)
                    }
                }
                another(kept)
            case .network:
                ForEach(ReceiveAsk.networks(doors), id: \.self) { name in
                    row(name, on: ask.network == name, live: ask.live(network: name, doors),
                        asked: ReceiveAsk(token: ask.token, network: name)) {
                        choose(ask.picking(network: name, kept))
                    } mark: {
                        ReceiveNetworkMark(name: name, size: DS.Mark.row)
                            .receiveTravels("network:\(name)", in: ask.network == name ? nil : travel)
                    }
                }
            }
        }
        .padding(.horizontal, DS.Space.s4)
        .padding(.vertical, DS.Space.s2)
        .background { Rectangle().fill(HomePlaceBand.face) }
        .clipShape(HomePlaceBand.shape(last: true))
        .cardEdge(HomePlaceBand.shape(last: true), brand: true)
    }

    private func row<Mark: View>(_ name: String, on: Bool, live: Bool, asked: ReceiveAsk,
                                 act: @escaping () -> Void, @ViewBuilder mark: () -> Mark) -> some View {
        // The places on the page that answer, by the names their cards wear.
        let takers = places.filter { asked.answers($0.doors) }.map { ReceivePlaces.name($0.id) }
        return Button {
            DSHaptic.selection()
            act()
        } label: {
            HStack(spacing: DS.Space.s4) {
                mark().frame(width: DS.Mark.row, height: DS.Mark.row)
                Text(verbatim: name)
                    .dsText(.heading20)
                    .fontWeight(on ? .semibold : .medium)
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: DS.Space.s2)
                // A column a place: its mark where it takes this, its room
                // kept where it does not, so each place is read down the list.
                HStack(spacing: DS.Space.s1) {
                    ForEach(places, id: \.id) { place in
                        let name = ReceivePlaces.name(place.id)
                        AssetMark(name: name, size: DS.Mark.badge)
                            .opacity(takers.contains(name) ? 1 : 0)
                    }
                }
            }
            .frame(minHeight: pitch)
            // No card here takes it with the other pick.
            .opacity(live ? 1 : 0.4)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(Text(verbatim: takers.formatted(.list(type: .and))))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// A token the list does not name, typed: Railgun and Safe take any.
    private func another(_ doors: [[ReceiveAsk.Door]]) -> some View {
        HStack(spacing: DS.Space.s4) {
            Image(systemName: "magnifyingglass")
                .dsGlyph(.body, weight: .semibold)
                .foregroundStyle(DS.textSecondary)
                .frame(width: DS.Mark.row, height: DS.Mark.row)
                .accessibilityHidden(true)
            TextField(String(localized: "Another token"), text: $typed)
                .dsText(.heading20)
                .foregroundStyle(DS.textPrimary)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit {
                    guard let symbol = ReceiveAsk.symbol(typed: typed) else { return }
                    // Typed again, the token asked stays asked.
                    choose(ask.token == symbol ? ask : ask.picking(token: symbol, doors))
                }
        }
        .frame(minHeight: pitch)
    }
}
