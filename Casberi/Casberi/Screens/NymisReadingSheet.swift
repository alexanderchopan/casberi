import SwiftUI

/// **WHAT NYMIS READ.** The subscription sheet's
/// anatomy: the app's art centred over the account's name, then one card,
/// "Nymis's reading": Nymis's two summaries in their words (what gives the
/// address away, then its money trail), or, until Nymis has written them,
/// each finding's title over Nymis's explanation; Nymis's facts as
/// label/value rows with the selected related addresses under theirs;
/// then the incomplete line, Scan again, and See more
/// on Nymis at the foot. A reading stored before the Partner API read keeps the page's
/// summary and label/value facts. No score, no grade, no points
/// (user, 2026-11-04).
struct NymisReadingSheet: View {
    let address: String
    let name: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private var reading: NymisScan.Reading? { NymisScans.shared.reading(address) }

    var body: some View {
        ScrollView {
            if let reading { content(reading) }
        }
        .subscriptionSheet()
    }

    private func content(_ reading: NymisScan.Reading) -> some View {
        // The held token's sheet, for a reading: the mark and the name on
        // one line from the left, when it was read, what Nymis said, then
        // what you can do as your replies.
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                HStack(spacing: DS.Space.s3) {
                    BridgeIcon(name: "Nymis", size: DS.Face.shelf, circular: true)
                        .accessibilityHidden(true)
                    Text(verbatim: name)
                        .dsText(.heading24).foregroundStyle(DS.textPrimary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                }
                Text(verbatim: String(localized: "Read by Nymis \(reading.scannedAt.formatted(.dateTime.month(.abbreviated).day().hour().minute()))"))
                    .dsText(.label15).foregroundStyle(DS.textSecondary)
            }
            .padding(.horizontal, DSRoomChassis.leadInset - DS.Space.s4)
            .padding(.top, DS.Space.s8 - DS.Space.s4)

            SheetCard(name: String(localized: "Nymis's reading")) {
                // Nymis's summaries in their words, or a stored page
                // reading's.
                let paragraphs = reading.overview == nil && reading.financial == nil
                    ? [reading.summary].compactMap { $0 }
                    : [reading.overview, reading.financial].compactMap { $0 }
                ForEach(paragraphs, id: \.self) { text in
                    Text(verbatim: text)
                        .dsText(.body20).foregroundStyle(DS.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, DS.Space.s3)
                }
                // Nymis's facts, the selected related addresses under
                // their row.
                ForEach(reading.facts ?? [], id: \.self) { fact in
                    factRow(fact.label, fact.value)
                    if fact.kind == "related" {
                        ForEach(reading.related ?? [], id: \.self) { peer in
                            factRow(peer.name ?? AddressTail.short(peer.address), Self.relatedLine(peer), inset: true)
                        }
                    }
                }
                // The summaries say what the findings say: the findings
                // stand only while there is no summary (user, 2026-11-06).
                if paragraphs.isEmpty {
                    findings(reading)
                }
                if reading.partial {
                    // Only when Nymis said incomplete, in its words
                    // when it gave a sentence.
                    Group {
                        if let reason = reading.reason {
                            Text(verbatim: reason)
                        } else {
                            Text("Nymis missed some activity; links may be missing.")
                        }
                    }
                    .dsText(.subhead15).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, DS.Space.s2)
                }
            }

            DSReplyActs(acts: replies(reading), largest: 1)
                .padding(.top, DS.Space.s2)
        }
        .padding(DS.Space.s4)
    }

    /// Scan again, then Nymis's own page: the likeliest last.
    private func replies(_ reading: NymisScan.Reading) -> [DSReplyActs.Act] {
        var out: [DSReplyActs.Act] = [.init(String(localized: "Scan again")) {
            NymisScans.shared.scan(address)
            dismiss()
        }]
        if let id = reading.scanID, let url = NymisScan.reportURL(scanID: id) {
            out.append(.init(String(localized: "See more on Nymis")) { openURL(url) })
        }
        return out
    }

    /// One label/value row; a related address stands in from the label.
    private func factRow(_ label: String, _ value: String?, inset: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s3) {
            Text(verbatim: label).dsText(.body20).foregroundStyle(DS.textPrimary)
                .padding(.leading, inset ? DS.Space.s4 : 0)
            Spacer(minLength: DS.Space.s2)
            if let value {
                Text(verbatim: value).dsText(.body20).foregroundStyle(DS.textSecondary)
                    .multilineTextAlignment(.trailing)
            }
        }
        .padding(.vertical, DS.Space.s2)
        .accessibilityElement(children: .combine)
    }

    /// "Polymarket · 21 transfers": where the address has a profile, and the
    /// transfers Nymis saw between the two. Nil when Nymis gave neither.
    static func relatedLine(_ peer: NymisScan.Related) -> String? {
        let transfers = peer.transfers.map {
            $0 == 1 ? String(localized: "1 transfer") : String(localized: "\($0) transfers")
        }
        let parts = [peer.platform, transfers].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Nymis's findings, each title over its explanation, while there is no
    /// summary. With no finding and no fact, the sheet says so.
    @ViewBuilder
    private func findings(_ reading: NymisScan.Reading) -> some View {
        if reading.findings.isEmpty, (reading.facts ?? []).isEmpty {
            // Nymis: an empty list does not prove no exposure.
            Text("Nymis found nothing; that doesn't prove nothing does.")
                .dsText(.body20).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, DS.Space.s2)
        }
        ForEach(reading.findings, id: \.self) { finding in
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(verbatim: finding.title).dsText(.body20).foregroundStyle(DS.textPrimary)
                if !finding.explanation.isEmpty {
                    Text(verbatim: finding.explanation).dsText(.body20).foregroundStyle(DS.textSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, DS.Space.s2)
            .accessibilityElement(children: .combine)
        }
    }
}
