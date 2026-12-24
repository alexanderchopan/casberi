import SwiftUI

/// Risks' count, the one list it counts, and "What you rely on"
/// (`KnownRisks`): one row per known risk that touches you, each opening
/// where it is said. New, it stands under the count; seen, it stays at the
/// foot, grey.
extension FeedScreen {

    /// Yours only: an app picked or Following shows none, as Ratings does.
    var knownRisks: [KnownRisks.Risk] {
        guard selectedSeat == nil, !walletOnFollowing else { return [] }
        // Changes to the contracts holding your money lead, newest first:
        // they happened, the rest is standing (`ContractChangesWatch`).
        return ContractChangesWatch.shared.risks
            + KnownRisks.risks(Self.privatePlaces.map { KnownRisks.Place(id: $0.id, name: $0.name, usd: $0.usd) },
                               hasAccount: YourAccountDemo.shownAddress != nil)
    }

    var knownRisksUnseen: Int {
        KnownRisks.unseen(knownRisks) { ThreatsSeen.shared.contains($0) }
    }

    /// Known risks not yet put away, a row taking its stamp included.
    func knownRisksToLookAt(_ risks: [KnownRisks.Risk]) -> [KnownRisks.Risk] {
        risks.filter { !ThreatsSeen.shared.contains($0.seenID) || walletThreatsLeaving[$0.seenID] != nil }
    }

    /// **RISKS OPENS ON ITS ANSWER (owner, 2026-12-15):** Home said "Risks 7"
    /// and the page began with a blank band. How many you have not seen, then
    /// those very ones under it (`walletRisksToLookAt`). With none left it
    /// draws nothing: a zero here would claim nothing was found. A row taking
    /// its stamp still counts, so the page moves once, when they leave.
    @ViewBuilder
    func walletRisksOpening(_ count: Int) -> some View {
        if count > 0 {
            Section {
                DSOpening(spacing: DS.Space.s1) {
                    DSTypedHead(caption: String(localized: "To look at"), figure: count.formatted())
                }
                .walletOpeningRow()
            }
        }
    }

    /// **THE NUMBER'S OWN LIST (owner, 2026-12-23, "Build it"; canvas "Risks:
    /// Watchlist or Settings").** The page said 7 and kept them in two places,
    /// four as bubbles mid-page and three under headings of one row each at
    /// the foot, with a Mark as seen in both. They are one plate under the
    /// count now, what you rely on first, then the fakes, and one reply puts
    /// them away. This goes over the order Privacy, permissions, threats
    /// (prd §1809) for what is new only; the rest of the page keeps it.
    ///
    /// Three of a kind of fake, then one door for all of them (prd §1919).
    @ViewBuilder
    func walletRisksToLookAt(risks: [KnownRisks.Risk], fakes: [Thing]) -> some View {
        let total = risks.count + fakes.count
        if total > 0 {
            let shown = walletFakesShown(fakes)
            // The act leads the list, right under the head (owner,
            // 2026-12-24, one foundation): under the rows it was a scroll away.
            walletReplies([.init(total == 1 ? String(localized: "Mark as seen") : String(localized: "Mark all as seen")) {
                walletMarkAllSeen(risks: risks, fakes: fakes)
            }])
            // The page's own name: the count over it names the list.
            walletCard(String(localized: "Risks"), glyph: "", anchor: SecurityAnchor.toLookAt.id) {
                ForEach(risks, id: \.seenID) { risk in walletKnownRiskRow(risk) }
                ForEach(shown.keyed) { row in
                    if let thing = row.live { walletFakeRow(thing) }
                }
                if walletFakesShown(fakes, open: false).count < fakes.count {
                    walletSecurityDoor(.toLookAt, total: total, cap: 0)
                }
            }
        }
    }

    /// What you have seen of it, standing at the foot: it stays true, so it
    /// stays on the page, in grey.
    ///
    /// **A PLATE, NOT A THREAD (owner, 2026-12-23).** The rows were bubbles
    /// because bare warnings on the page read as a terms page (owner,
    /// 2026-12-10, "a total eyesore"). A plate with each service's own mark is
    /// what every other list here is, and four same triangles said nothing.
    @ViewBuilder
    func walletKnownRisksSection(_ seen: [KnownRisks.Risk]) -> some View {
        if !seen.isEmpty {
            walletCard(String(localized: "What you rely on"), glyph: "") {
                ForEach(seen, id: \.seenID) { risk in walletKnownRiskRow(risk) }
            }
        }
    }

    @ViewBuilder
    func walletKnownRiskRow(_ risk: KnownRisks.Risk) -> some View {
        let seen = ThreatsSeen.shared.contains(risk.seenID)
        let stamp = walletThreatsLeaving[risk.seenID]
        Button {
            DSHaptic.selection()
            feedSheet = .knownRisk(risk)
        } label: {
            DSFeedRow(name: risk.name,
                      line: Text(verbatim: risk.line).foregroundStyle(seen ? DS.textSecondary : DS.attentionInk)) {
                KnownRiskMark(names: risk.marks)
            } trailing: { EmptyView() }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .overlay(alignment: .trailing) {
            if let stamp { DSSeenStamp(order: stamp) }
        }
        .contextMenu {
            if !seen {
                Button {
                    walletThreatsLeaving[risk.seenID] = 0
                    ThreatsSeen.shared.mark(risk.seenID)
                    walletReleaseStampedThreats(after: 0.6)
                } label: { Label("Mark as seen", systemImage: "eye") }
            }
        }
        .walletListRow()
    }
}

/// The services a risk names, in a row's mark: one whole, or up to three
/// small ones in the same circle's room.
private struct KnownRiskMark: View {
    let names: [String]

    var body: some View {
        let small = DS.Face.row * 0.53
        Group {
            if names.count < 2 {
                mark(names.first ?? "", DS.Face.row)
            } else {
                VStack(spacing: -DS.Face.row * 0.06) {
                    if names.count > 2 { mark(names[0], small) }
                    HStack(spacing: -DS.Face.row * 0.06) {
                        ForEach(Array(names.dropFirst(names.count > 2 ? 1 : 0).prefix(2)), id: \.self) { mark($0, small) }
                    }
                }
            }
        }
        .frame(width: DS.Face.row, height: DS.Face.row)
        .accessibilityHidden(true)
    }

    /// A name with no logo is a letter on its disc (`AssetMark`).
    @ViewBuilder
    private func mark(_ name: String, _ size: CGFloat) -> some View {
        if BridgeIcon.hasMark(name) { BridgeIcon(name: name, size: size, circular: true) }
        else { AssetMark(name: name, size: size) }
    }
}
