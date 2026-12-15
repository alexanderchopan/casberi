import SwiftUI

/// Where it sits, on Holdings › All (`Model/HoldingsWhere.swift`): your own
/// money's private and public sides by place, under the tokens and over the
/// doors.
extension FeedScreen {

    /// Home's private places, dollar for dollar: the ones Private's chips name.
    var holdingsWherePrivate: [HoldingsWhere.Block] {
        guard walletShowsPrivatePlaces else { return [] }
        return HoldingsWhere.blocks(homePrivatePlaces.compactMap { place in place.usd.map { (place.id, place.name, $0) } })
    }

    /// Public by network: Home's networks, dollar for dollar.
    var holdingsWherePublic: [HoldingsWhere.Block] {
        HoldingsWhere.blocks(homePublicPlaces().compactMap { place in place.usd.map { (place.id, place.name, $0) } })
    }

    /// The picture as a row of All's list, or nothing when it would say
    /// nothing (one block in all).
    @ViewBuilder
    var holdingsWhereRow: some View {
        let priv = holdingsWherePrivate
        let pub = holdingsWherePublic
        if HoldingsWhere.shows(private: priv, public: pub) {
            HoldingsWhereMap(privateBlocks: priv, publicBlocks: pub) { isPrivate, place in
                withAnimation(DS.Motion.standard) {
                    HoldingsFold.shared.open(isPrivate ? .privately : .publicly, at: place)
                }
            }
            .padding(.top, DS.Space.s6)
            .walletListRow()
        }
    }
}
