import SwiftUI

/// **WHAT WALLETBEAT OR ETHBEAT READ (2026-12-06, `BeatScan`).** Nymis's
/// sheet anatomy: the source's art over the scan's name and when it read,
/// then what moved since the scan before, then one card per place, worst
/// first: its name, why it is yours, your dollars there and its grade, its
/// worst finding over the source's own words (the rest one tap down), a post
/// about it since the scan, and its page. Casberi leads its own Walletbeat
/// reading with its code and its entry under review. Scan again at the foot.
/// No score (2026-12-12).
struct BeatReadingSheet: View {
    let kind: BeatScan.Kind
    /// Your dollars per place (`FeedScreen.walletBeatAmounts`); ETHBEAT's only.
    var amounts: [String: Double] = [:]
    /// Scans what you use now (the room's own `walletBeatScan`).
    let rescan: () -> Void
    /// Places whose further findings are open.
    @State private var opened: Set<String> = []
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private var reading: BeatScan.Reading? { BeatScans.shared.reading(kind) }

    var body: some View {
        ScrollView {
            if let reading { content(reading) }
        }
        .subscriptionSheet()
        .onAppear { BeatScans.shared.markPostsSeen(kind) }
    }

    private func content(_ reading: BeatScan.Reading) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            // The held token's sheet, for a rating: the source's mark and the
            // question on one line from the left, then when it was read.
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                HStack(spacing: DS.Space.s3) {
                    BridgeIcon(name: kind.source, size: DS.Face.shelf, circular: true)
                        .accessibilityHidden(true)
                    Text(verbatim: kind.title)
                        .dsText(.heading24).foregroundStyle(DS.textPrimary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                }
                Text(verbatim: String(localized: "Read from \(kind.source) \(reading.scannedAt.formatted(.dateTime.month(.abbreviated).day().hour().minute()))"))
                    .dsText(.label15).foregroundStyle(DS.textSecondary)
                if let asOf = reading.networksAsOf {
                    Text("Networks as of \(asOf.formatted(.dateTime.month(.abbreviated).day()))")
                        .dsText(.label15).foregroundStyle(DS.textSecondary)
                }
            }
            .padding(.horizontal, DSRoomChassis.leadInset - DS.Space.s4)
            .padding(.top, DS.Space.s8 - DS.Space.s4)

            if !reading.changes.isEmpty {
                SheetCard(name: reading.since.map { String(localized: "Since \($0.formatted(.dateTime.month(.abbreviated).day()))") }
                          ?? String(localized: "Since your last scan")) {
                    ForEach(reading.changes, id: \.self) { change in
                        Text(verbatim: change).dsText(.body20).foregroundStyle(DS.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, DS.Space.s2)
                    }
                }
            }

            ForEach(reading.places) { place in
                SheetCard(name: place.name) {
                    head(place)
                    let shown = opened.contains(place.id) ? place.findings : Array(place.findings.prefix(1))
                    ForEach(shown, id: \.self) { finding in findingView(finding) }
                    if place.findings.count > shown.count {
                        Button {
                            withAnimation(DS.Motion.standard) { _ = opened.insert(place.id) }
                        } label: {
                            Text("\(place.findings.count - shown.count) more from \(kind.source)")
                                .dsText(.body20).foregroundStyle(DS.pickInk)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, DS.Space.s2)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(RowPress())
                    }
                    if let post = posts[place.id] {
                        DSDoorRow(icon: "newspaper", title: Text(verbatim: post.title)) {
                            if let link = post.url, let url = URL(string: link) { openURL(url) }
                        }
                        .disabled(post.url == nil)
                    }
                    if let link = place.url, let url = URL(string: link) {
                        DSDoorRow(icon: "safari", title: Text("See it on \(kind.source)")) { openURL(url) }
                    }
                    if kind == .walletbeat, place.id == BeatScan.casberiID {
                        // This app's gaps, shown in public: the code they
                        // judge, and what Casberi has sent Walletbeat that
                        // waits on their review.
                        DSDoorRow(icon: "chevron.left.forwardslash.chevron.right", title: Text("Read Casberi's code")) {
                            openURL(BeatReadingSheet.casberiCode)
                        }
                        DSDoorRow(icon: "clock", title: Text("Casberi's answers waiting on Walletbeat")) {
                            openURL(BeatReadingSheet.casberiInReview)
                        }
                    }
                }
            }

            DSReplyActs(acts: [.init(String(localized: "Scan again")) {
                rescan()
                dismiss()
            }], largest: 1)
                .padding(.top, DS.Space.s2)
        }
        .padding(DS.Space.s4)
    }

    static let casberiCode = URL(string: "https://github.com/alexanderchopan/casberi")!
    static let casberiInReview = URL(string: "https://github.com/walletbeat/walletbeat/pulls?q=is%3Apr+is%3Aopen+Casberi")!

    /// This reading's posts, by place id.
    private var posts: [String: BeatScan.Post] {
        Dictionary((BeatScans.shared.posts[kind] ?? []).map { ($0.placeID, $0) }, uniquingKeysWith: { a, _ in a })
    }

    private func findingView(_ finding: BeatScan.Finding) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Text(verbatim: finding.title).dsText(.body20)
                .foregroundStyle(finding.tone == .flagged ? DS.attentionInk : DS.textPrimary)
            if !finding.detail.isEmpty {
                Text(verbatim: finding.detail).dsText(.body20).foregroundStyle(DS.textSecondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, DS.Space.s2)
        .accessibilityElement(children: .combine)
    }

    /// Why it is yours and its grade; its line when there is no finding.
    @ViewBuilder
    private func head(_ place: BeatScan.Place) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s3) {
            Text(verbatim: [place.role, place.stage, amounts[place.id].map(WalletValue.money)]
                .compactMap { $0 }.joined(separator: " · "))
                .dsText(.body20).foregroundStyle(DS.textSecondary)
            Spacer(minLength: DS.Space.s2)
            Text(verbatim: place.tone.word).dsText(.body20)
                .foregroundStyle(place.tone == .flagged ? DS.attentionInk : DS.textSecondary)
        }
        .padding(.vertical, DS.Space.s2)
        .accessibilityElement(children: .combine)
        if place.findings.isEmpty {
            Text(verbatim: place.line).dsText(.body20).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, DS.Space.s2)
        }
    }
}
