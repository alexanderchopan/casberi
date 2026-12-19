import SwiftUI

/// Risks' "What you rely on" (`KnownRisks`): one row per known risk that
/// touches you, each opening where it is said, and Mark as seen under them
/// while any is new. Seen, a row stays, grey, and leaves the count.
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

    /// **RISKS OPENS ON ITS ANSWER (owner, 2026-12-15):** Home said "Risks 7"
    /// and the page began with a blank band. How many you have not seen; the
    /// sections under it say where (owner, 2026-12-16). With none left it draws nothing: the page's own rows
    /// say All seen, and a zero here would claim nothing was found.
    @ViewBuilder
    var walletRisksOpening: some View {
        let fresh = risksUnseen
        if fresh > 0 {
            Section {
                DSOpening(spacing: DS.Space.s1) {
                    DSTypedHead(caption: String(localized: "To look at"), figure: fresh.formatted())
                }
                .walletOpeningRow()
            }
        }
    }

    @ViewBuilder
    var walletKnownRisksSection: some View {
        let risks = knownRisks
        if !risks.isEmpty {
            let fresh = risks.filter { !ThreatsSeen.shared.contains($0.seenID) }
            // **A THREAD, NEVER A WALL (owner, 2026-12-10: "a total eyesore
            // … a very important screen and I want it to be a joy").** A
            // long run of warning rows on the bare page read as a terms
            // page. Each risk is told to you as Home's rows are: the warning
            // as the speaker, its name and its reason in a bubble that hugs
            // them, under a small grey label (`ActivityWord`'s thread form).
            SectionPanelGroup(anchor: "What you rely on") {
                // Named as Privacy and Ratings above it are (owner, 2026-12-15).
                SectionPanelName(name: String(localized: "What you rely on"), glyph: "")
            } rows: {
                Section {
                    ForEach(risks, id: \.seenID) { risk in walletKnownRiskRow(risk) }
                    if !fresh.isEmpty {
                        DSDoorRow(icon: "eye", title: Text("Mark as seen")) {
                            withAnimation(DS.Motion.standard) { ThreatsSeen.shared.markAll(fresh.map(\.seenID)) }
                        }
                        // Under the bubbles' words, not at the speakers' edge.
                        .padding(.leading, DS.Mark.row + DS.Space.s2 + DSThreadBubble.padH)
                        .walletListRow()
                    }
                }
            }
            .environment(\.feedSectionPanelFilled, false)
            .environment(\.dsThread, true)
            .environment(\.dsThreadLine, true)
            // The panels' grey, never Home's lighter one: on Risks the
            // bubbles stand under Privacy and Ratings as one tone (owner).
            .environment(\.dsThreadFill, SectionPanel.said)
        }
    }

    @ViewBuilder
    func walletKnownRiskRow(_ risk: KnownRisks.Risk) -> some View {
        let seen = ThreatsSeen.shared.contains(risk.seenID)
        Button {
            DSHaptic.selection()
            feedSheet = .knownRisk(risk)
        } label: {
            DSFeedRow(name: risk.name,
                      line: Text(verbatim: risk.line).foregroundStyle(seen ? DS.textSecondary : DS.attentionInk)) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .dsGlyph(.title, weight: .semibold)
                    .foregroundStyle(seen ? DS.textSecondary : DS.attention)
                    .frame(width: DS.Face.row, height: DS.Face.row)
                    .accessibilityHidden(true)
            } trailing: { EmptyView() }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .walletListRow()
    }
}
