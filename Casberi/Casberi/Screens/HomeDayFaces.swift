import SwiftUI

/// **WHO THE DAY'S MONEY WAS WITH (owner, 2026-12-15: "yes, three logos").**
/// "−$143 today" never said what it was. The newest three places and people
/// in that figure stand under it on Home, as Transactions draws them.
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

    /// Pure: one per name, the newest three as given; among them, pictures
    /// before letters.
    static func pick(_ faces: [HomeDayFace]) -> [HomeDayFace] {
        var seen = Set<String>()
        let last = faces.filter { seen.insert($0.name.lowercased()).inserted }.prefix(most)
        return last.filter(\.pictured) + last.filter { !$0.pictured }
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

/// The day's faces in one mark's square, two by two as every group's is.
struct HomeDayFaces: View {
    let faces: [HomeDayFace]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Drawn at a row's size and shrunk to its quarter, so a letter keeps its
    /// proportions in its disc.
    private var share: CGFloat { faces.count < 2 ? 1 : (DS.Mark.row - HomeMarkCluster.gap) / 2 / DS.Mark.row }

    var body: some View {
        VStack(alignment: .leading, spacing: HomeMarkCluster.gap) {
            ForEach([0, 2], id: \.self) { row in
                if faces.count > row {
                    HStack(spacing: HomeMarkCluster.gap) {
                        ForEach(faces.dropFirst(row).prefix(2), id: \.name) {
                            // A new one lands as a reaction does: someone you
                            // just paid pops in a beat after the figure turns.
                            face($0).clipShape(Circle())
                                .scaleEffect(share)
                                .frame(width: DS.Mark.row * share, height: DS.Mark.row * share)
                                .transition(reduceMotion ? .opacity
                                    : .scale(scale: 0.2, anchor: .bottom).combined(with: .opacity))
                        }
                    }
                }
            }
        }
        .animation((reduceMotion ? DS.Motion.fade : DS.Motion.stamp).delay(0.45), value: faces.map(\.name))
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func face(_ face: HomeDayFace) -> some View {
        let size = DS.Face.row
        switch face.mark {
        case .shop(let name): SubscriptionFace(name: name, size: size)
        case .place(let name): AssetMark(name: name, size: size)
        case .person(let address, let initials):
            WalletFace(address: address, size: size, circular: true, monogram: initials)
        case .app(let name): BridgeIcon(name: name, size: size, circular: true)
        case .token(let symbol): AssetMark(name: symbol, size: size)
        }
    }
}
