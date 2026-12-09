import SwiftUI

/// Risks' row for the curve under private money (`CurveWarning`): the
/// places you hold money in, the fact in one line, the Foundation's post
/// behind a tap, and Mark as seen under it while it is new. Seen, the row
/// stays, grey, and leaves the count.
extension FeedScreen {

    /// The covered places that hold your money. Yours only: an app picked or
    /// Following shows none, as Ratings does.
    var curveWarningPlaces: [String] {
        guard selectedSeat == nil, !walletOnFollowing else { return [] }
        return CurveWarning.places(Self.privatePlaces.map { ($0.id, $0.name, $0.usd) })
    }

    var curveWarningUnseen: Int {
        CurveWarning.unseen(places: curveWarningPlaces, seen: ThreatsSeen.shared.contains(CurveWarning.id))
    }

    @ViewBuilder
    var walletCurveWarningSection: some View {
        let places = curveWarningPlaces
        if !places.isEmpty {
            let seen = ThreatsSeen.shared.contains(CurveWarning.id)
            walletCard(String(localized: "Private money"), glyph: "") {
                Button {
                    DSHaptic.selection()
                    feedSheet = .web(CurveWarning.post)
                } label: {
                    DSFeedRow(name: CurveWarning.name(places),
                              line: Text("Their proofs' curve is now called unsafe")
                                  .foregroundStyle(seen ? DS.textSecondary : DS.attentionInk)) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .dsGlyph(.title, weight: .semibold)
                            .foregroundStyle(seen ? DS.textSecondary : DS.attention)
                            .frame(width: DS.Face.row, height: DS.Face.row)
                            .accessibilityHidden(true)
                    } trailing: { EmptyView() }
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .accessibilityHint(Text("Opens the Ethereum Foundation's warning"))
                .walletListRow()
                if !seen {
                    DSDoorRow(icon: "eye", title: Text("Mark as seen")) {
                        withAnimation(DS.Motion.standard) { ThreatsSeen.shared.markAll([CurveWarning.id]) }
                    }
                    .walletListRow()
                }
            }
        }
    }
}
