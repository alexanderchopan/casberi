import SwiftUI

/// **RECEIVE'S TWO PICKERS,** Token and Network, in the bubbles Send asks
/// From and To with: a known control, in the place the balance stands, over
/// the cards that answer it. Unpicked they say "Choose"; the one whose list
/// is open is lit as Send's is. Neither has to be picked: every card has its
/// Copy before anything is asked.
struct ReceivePickers: View {
    let ask: ReceiveAsk
    let picking: HomeReceive.Pick?
    let pick: (HomeReceive.Pick) -> Void

    var body: some View {
        MovePadWell {
            MovePadSide(word: String(localized: "Token"), text: ask.token ?? String(localized: "Choose"),
                        mark: ask.token.map { MoveRowMark(token: $0) },
                        tone: tone(.token, picked: ask.token != nil), seat: .top) { pick(.token) }
            MovePadSide(word: String(localized: "Network"), text: ask.network ?? String(localized: "Choose"),
                        mark: ask.network.flatMap(Self.mark).map { MoveRowMark(network: $0) },
                        tone: tone(.network, picked: ask.network != nil), seat: .bottom) { pick(.network) }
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

/// **THE LIST A PICKER OPENS,** in the cards' place and on their material: a
/// row a token, or a row a network. Each row ends in the marks of the places
/// here that take it, so the list is the comparison too, logos only. A row
/// no card answers with the other pick steps back; a tap on it lets that
/// other pick go (`ReceiveAsk.picking`). The token list ends in a field for a
/// token it does not name, since Railgun and Safe take any.
struct ReceivePickList: View {
    let pick: HomeReceive.Pick
    let places: [(id: String, doors: [ReceiveAsk.Door])]
    let ask: ReceiveAsk
    let choose: (ReceiveAsk) -> Void
    @State private var typed = ""
    @ScaledMetric(relativeTo: .title3) private var pitch: CGFloat = HomeHoldingPitch.line

    var body: some View {
        let doors = places.map(\.doors)
        VStack(spacing: 0) {
            switch pick {
            case .token:
                ForEach(ReceiveAsk.offered(doors), id: \.self) { symbol in
                    row(symbol, on: ask.token == symbol, live: ask.live(token: symbol, doors),
                        takers: takers(ReceiveAsk(token: symbol, network: ask.network))) {
                        choose(ask.picking(token: symbol, doors))
                    } mark: {
                        AssetMark(name: symbol, size: DS.Mark.row)
                    }
                }
                another(doors)
            case .network:
                ForEach(ReceiveAsk.networks(doors), id: \.self) { name in
                    row(name, on: ask.network == name, live: ask.live(network: name, doors),
                        takers: takers(ReceiveAsk(token: ask.token, network: name))) {
                        choose(ask.picking(network: name, doors))
                    } mark: {
                        if let mark = ReceivePickers.mark(network: name) {
                            MoveRowMark(network: mark, size: DS.Mark.row)
                        } else {
                            AssetMark(name: name, size: DS.Mark.row)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, DS.Space.s4)
        .padding(.vertical, DS.Space.s2)
        .background { Rectangle().fill(HomePlaceBand.face) }
        .clipShape(HomePlaceBand.shape(last: true))
        .cardEdge(HomePlaceBand.shape(last: true), brand: true)
        .homePlaceCards()
    }

    /// The places on the page that answer, by the names their cards wear.
    private func takers(_ asked: ReceiveAsk) -> [String] {
        places.filter { asked.answers($0.doors) }.map { ReceivePlaces.name($0.id) }
    }

    private func row<Mark: View>(_ name: String, on: Bool, live: Bool, takers: [String],
                                 act: @escaping () -> Void, @ViewBuilder mark: () -> Mark) -> some View {
        Button {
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
                HStack(spacing: DS.Space.s1) {
                    ForEach(takers, id: \.self) { AssetMark(name: $0, size: DS.Mark.badge) }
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
