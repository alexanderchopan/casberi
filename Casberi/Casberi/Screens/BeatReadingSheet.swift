import SwiftUI

/// **WHAT WALLETBEAT OR ETHBEAT READ (2026-12-06, `BeatScan`).** Nymis's
/// sheet anatomy: the source's art over the scan's name and when it read,
/// then what moved since the scan before, then one card per place, worst
/// first: its name, why it is yours and its grade, each finding's title over
/// the source's own words, and its page. Scan again at the foot. No score.
struct BeatReadingSheet: View {
    let kind: BeatScan.Kind
    /// Scans what you use now (the room's own `walletBeatScan`).
    let rescan: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private var reading: BeatScan.Reading? { BeatScans.shared.reading(kind) }

    var body: some View {
        ScrollView {
            if let reading { content(reading) }
        }
        .subscriptionSheet()
    }

    private func content(_ reading: BeatScan.Reading) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            VStack(spacing: DS.Space.s3) {
                BridgeIcon(name: kind.source, size: DS.Face.art, circular: false)
                    .shadow(color: .black.opacity(0.4), radius: 20, y: 12)
                Text(verbatim: kind.title)
                    .dsText(.heading24).foregroundStyle(DS.textPrimary)
                    .multilineTextAlignment(.center)
                Text(verbatim: String(localized: "Read from \(kind.source) \(reading.scannedAt.formatted(.dateTime.month(.abbreviated).day().hour().minute()))"))
                    .dsText(.body17).foregroundStyle(DS.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, DS.Space.s4)

            if !reading.changes.isEmpty {
                SheetCard(name: String(localized: "Since your last scan")) {
                    ForEach(reading.changes, id: \.self) { change in
                        Text(verbatim: change).dsText(.body17).foregroundStyle(DS.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, DS.Space.s2)
                    }
                }
            }

            ForEach(reading.places) { place in
                SheetCard(name: place.name) {
                    head(place)
                    ForEach(place.findings, id: \.self) { finding in
                        VStack(alignment: .leading, spacing: DS.Space.s1) {
                            Text(verbatim: finding.title).dsText(.body17)
                                .foregroundStyle(finding.tone == .flagged ? DS.attentionInk : DS.textPrimary)
                            if !finding.detail.isEmpty {
                                Text(verbatim: finding.detail).dsText(.body17).foregroundStyle(DS.textSecondary)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, DS.Space.s2)
                        .accessibilityElement(children: .combine)
                    }
                    if let link = place.url, let url = URL(string: link) {
                        DSDoorRow(icon: "safari", title: Text("See it on \(kind.source)")) { openURL(url) }
                    }
                }
            }

            SheetCard(name: String(localized: "More")) {
                DSDoorRow(icon: "arrow.clockwise", title: Text("Scan again")) {
                    rescan()
                    dismiss()
                }
            }
        }
        .padding(DS.Space.s4)
    }

    /// Why it is yours and its grade; its line when there is no finding.
    @ViewBuilder
    private func head(_ place: BeatScan.Place) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s3) {
            Text(verbatim: [place.role, place.stage].compactMap { $0 }.joined(separator: " · "))
                .dsText(.body17).foregroundStyle(DS.textSecondary)
            Spacer(minLength: DS.Space.s2)
            Text(verbatim: place.tone.word).dsText(.body17)
                .foregroundStyle(place.tone == .flagged ? DS.attentionInk : DS.textSecondary)
        }
        .padding(.vertical, DS.Space.s2)
        .accessibilityElement(children: .combine)
        if place.findings.isEmpty {
            Text(verbatim: place.line).dsText(.body17).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, DS.Space.s2)
        }
    }
}
