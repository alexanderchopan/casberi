import SwiftUI

/// **WHO THE DAY'S MONEY WAS WITH (owner, 2026-12-15: "yes, three logos").**
/// "−$143 today" never said what it was. The newest three places and people
/// in that figure stand across from it on Home, as Transactions draws them.
/// The figure is the day's, so the marks are only ever that day's, and only
/// moves that count in it: a swap or a move of your own adds no face.
///
/// **ALWAYS THERE (owner, 2026-12-16: "what i have now but with the three
/// logos").** A day of small shops or of people with no picture drew nothing,
/// and left a hole beside the figure. A mark with no logo is now the letter
/// or initials Transactions draws for it.
struct HomeDayFace: Equatable {
    enum Mark: Equatable {
        /// A shop's own mark, or its letter.
        case shop(String)
        /// A known place's mark (an exchange, a protocol).
        case place(String)
        /// Someone: their picture, else their initials.
        case person(String, initials: String?)
        /// The app that carried it.
        case app(String)
        /// A token, where it is all that is known.
        case token(String)
    }

    let name: String
    let mark: Mark
    /// A mark or a picture, not a letter.
    let pictured: Bool

    static let most = 3

    /// Pure: one per name, newest first as given, pictures before letters.
    static func pick(_ faces: [HomeDayFace]) -> [HomeDayFace] {
        var seen = Set<String>()
        let each = faces.filter { seen.insert($0.name.lowercased()).inserted }
        return Array((each.filter(\.pictured) + each.filter { !$0.pictured }).prefix(most))
    }
}

extension FeedScreen {
    /// A move's face for Home, by Transactions' own order
    /// (`walletLedgerFace`); nil for a warned row, whose mark may be a copy.
    static func homeDayFace(_ thing: Thing) -> HomeDayFace? {
        guard !thing.isFlagged else { return nil }
        let acted = walletMoveWords(thing)
        let name = walletMoveName(thing, acted: acted)
        if thing.sourceRef?.hasPrefix(WalletPeerSends.refPrefix) == true, let app = thing.transferVenue {
            return HomeDayFace(name: name, mark: .app(app), pictured: true)
        }
        let shop = WalletCards.isSpend(thing) || thing.source == SimpleFINShape.source
            || thing.source == AppleWalletBridge.sourceName
        if !shop {
            if let place = ProtocolMark.mark(counterparty: thing.transferCounterparty,
                                             venue: thing.transferVenue, source: thing.source) {
                return HomeDayFace(name: name, mark: .place(place), pictured: true)
            }
            if let address = thing.counterpartyAddress, !address.isEmpty {
                let pictured = WalletFace.hasPicture(address)
                let named = name != WalletStore.shortAddress(address)
                return HomeDayFace(name: name, mark: .person(address, initials: pictured ? nil
                                       : WalletFace.monogram(label: named ? name : "", address: address)),
                                   pictured: pictured)
            }
            let symbol = WalletFlow.tokenSymbol(thing.transferAmount ?? "")
            if thing.source != "Wallet", symbol.isEmpty || acted?.nameIsAsset == true {
                return HomeDayFace(name: name, mark: .app(BridgeCatalog.seatName(forSource: thing.source)), pictured: true)
            }
            if acted?.nameIsAsset == true {
                return HomeDayFace(name: name, mark: .token(symbol.isEmpty ? name : symbol), pictured: true)
            }
        }
        guard !name.isEmpty else { return nil }
        let marked = SubscriptionFace.mark(for: name) != nil
        return HomeDayFace(name: name, mark: .shop(name), pictured: marked)
    }
}

/// The day's figure with its faces across from it. A long figure keeps two,
/// then none: one of several would read as the whole sum's.
struct HomeDayFaces<Figure: View>: View {
    let faces: [HomeDayFace]
    @ViewBuilder let figure: Figure
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if faces.isEmpty {
            figure
        } else {
            ViewThatFits(in: .horizontal) {
                line(faces.count)
                if faces.count > 2 { line(2) }
                figure
            }
        }
    }

    private func line(_ count: Int) -> some View {
        HStack(spacing: 0) {
            figure
            Spacer(minLength: DS.Space.s2)
            HStack(spacing: DS.Space.s1) {
                ForEach(faces.prefix(count), id: \.name) {
                    face($0)
                        // A white logo's disc is lost on a white card.
                        .background(Circle().fill(scheme == .light ? DSBubble.quiet : .clear).padding(-1))
                }
            }
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func face(_ face: HomeDayFace) -> some View {
        switch face.mark {
        case .shop(let name): SubscriptionFace(name: name)
        case .place(let name): AssetMark(name: name, size: DS.Face.row)
        case .person(let address, let initials):
            WalletFace(address: address, size: DS.Face.row, circular: true, monogram: initials)
        case .app(let name): BridgeIcon(name: name, size: DS.Face.row, circular: true)
        case .token(let symbol): AssetMark(name: symbol, size: DS.Face.row)
        }
    }
}
