import SwiftUI

/// Where it sits, on Holdings › All (`Model/HoldingsWhere.swift`): your own
/// money's private and public sides by network, under the tokens and over
/// the doors (Linked, Positions, NFTs, the apps to add).
extension FeedScreen {

    /// Private by network: Privacy Pools and Railgun on Ethereum (Casberi
    /// reads both on Ethereum alone), Aztec on Aztec, and Tacit's ETH on
    /// each network its pool holds it, the rest of Tacit as "Tacit". Each
    /// place's sum is Home's, so the side adds up to Home's Private line.
    var holdingsWherePrivate: [HoldingsWhere.Block] {
        guard walletShowsPrivatePlaces else { return [] }
        var pieces: [(name: String, usd: Double)] = []
        let ethereum = String(localized: "Ethereum")
        for place in homePrivatePlaces {
            guard let usd = place.usd else { continue }
            switch place.id {
            case Self.homePoolsPlace, Self.homeRailgunPlace:
                pieces.append((ethereum, usd))
            case Self.homeAztecPlace:
                pieces.append((place.name, usd))
            case Self.homeTacitPlace:
                let tacit = TacitAccount.shared
                let nets = (tacit.reading?.held ?? []).map { (name: $0.network, usd: tacit.usd($0)) }
                pieces += HoldingsWhere.tacit(perNetwork: nets, counted: usd, chainName: place.name)
            default:
                pieces.append((place.name, usd))
            }
        }
        return HoldingsWhere.blocks(pieces)
    }

    /// Public by network: Home's networks, dollar for dollar.
    var holdingsWherePublic: [HoldingsWhere.Block] {
        HoldingsWhere.blocks(homePublicPlaces().compactMap { place in place.usd.map { (place.name, $0) } })
    }

    /// The picture as a row of All's list, or nothing when it would say
    /// nothing (one block in all).
    @ViewBuilder
    var holdingsWhereRow: some View {
        let priv = holdingsWherePrivate
        let pub = holdingsWherePublic
        if HoldingsWhere.shows(private: priv, public: pub) {
            HoldingsWhereMap(privateBlocks: priv, publicBlocks: pub) { isPrivate in
                HoldingsFold.shared.pick(isPrivate ? .privately : .publicly)
            }
            .padding(.top, DS.Space.s6)
            .padding(.bottom, DS.Space.s2)
            .walletListRow()
        }
    }
}
