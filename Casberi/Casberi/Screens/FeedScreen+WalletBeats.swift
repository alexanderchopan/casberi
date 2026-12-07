import SwiftUI

/// **RATINGS, ON RISKS (2026-12-06, `BeatScan`).** Two rows under Nymis's
/// Privacy: Your wallets, by Walletbeat, and Where your money sits, by
/// ETHBEAT. As Privacy's rows do, the whole row is the control: Scan scans,
/// a reading opens its sheet. Yours only: an app picked or Following shows
/// none, since the scans read what you use.
extension FeedScreen {

    var walletShowsBeatScans: Bool { selectedSeat == nil && !walletOnFollowing }

    @ViewBuilder
    var walletBeatSection: some View {
        if walletShowsBeatScans {
            walletCard(String(localized: "Ratings"), glyph: "") {
                ForEach(BeatScan.Kind.allCases, id: \.self) { kind in walletBeatRow(kind) }
                DSFootnote("Walletbeat and ETHBEAT's public ratings of what you use, read when you tap Scan and kept on this phone.")
                    .padding(.leading, DSRoomChassis.headGlyph + DSRoomChassis.headGap)
                    .walletListRow()
            }
        }
    }

    @ViewBuilder
    func walletBeatRow(_ kind: BeatScan.Kind) -> some View {
        let state = BeatScans.shared.state(kind)
        Button {
            switch state {
            case .done, .failed(.some):
                DSHaptic.selection()
                feedSheet = .beatReading(kind)
            case .none, .failed(nil):
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { walletBeatScan(kind) }
            case .scanning:
                break
            }
        } label: {
            DSFeedRow(name: kind.title, line: Self.beatLine(state, kind: kind), trailingBesideLine: true) {
                BridgeIcon(name: kind.source, size: DS.Face.row, circular: true)
            } trailing: {
                switch state {
                case .done(let reading), .failed(.some(let reading)):
                    Text(verbatim: FeedScreen.dayWord(reading.scannedAt))
                        .dsText(.label12).foregroundStyle(DS.textSecondary)
                case .scanning:
                    DSSpinner()
                case .none, .failed(nil):
                    Text("Scan").dsText(.body17).foregroundStyle(DS.pickInk)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .disabled(state == .scanning)
        .contextMenu {
            if state != .scanning, BeatScans.shared.reading(kind) != nil {
                Button { walletBeatScan(kind) } label: {
                    Label("Scan again", systemImage: "arrow.clockwise")
                }
            }
        }
        .walletListRow()
    }

    /// Under the name: what the reading found, or who reads it.
    static func beatLine(_ state: BeatScans.State, kind: BeatScan.Kind) -> Text? {
        switch state {
        case .done(let reading):
            let line = Text(verbatim: "\(kind.source) · \(reading.rowLine)")
            return reading.flagged > 0 ? line.foregroundStyle(DS.attentionInk) : line
        case .scanning:
            return Text("Reading \(kind.source)")
        case .failed(let reading):
            return Text(reading == nil ? "Couldn't read \(kind.source)" : "Couldn't read \(kind.source) again")
                .foregroundStyle(DS.attentionInk)
        case .none:
            return Text(verbatim: kind.source)
        }
    }

    /// Start a scan of what you use now.
    func walletBeatScan(_ kind: BeatScan.Kind) {
        switch kind {
        case .ethbeat:
            BeatScans.shared.scanEthbeat(
                networks: homePublicPlaces().map { (id: $0.id, name: $0.name) },
                privatePlaces: Self.privatePlaces.map { (id: $0.id, name: $0.name) })
        case .walletbeat:
            BeatScans.shared.scanWalletbeat(wallets: walletBeatWallets)
        }
    }

    /// Casberi first, then the app your co-signer key lives in, the wallets
    /// you connected (WalletConnect's sightings, matched by name) and those
    /// you follow in Walletbeat.
    var walletBeatWallets: [(id: String, name: String, role: String)] {
        let entries = WalletbeatDirectory.wallets.map { (id: $0.id, name: $0.name) }
        let names = Dictionary(entries.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        var out: [(id: String, name: String, role: String)] = [("casberi", "Casberi", String(localized: "This app"))]
        if let app = YourAccountSignerLink.coSignerAppName(),
           let id = WalletbeatMatch.walletID(forAppNamed: app, in: entries), id != "casberi" {
            out.append((id, names[id] ?? app, String(localized: "Your co-signer")))
        }
        for id in WalletbeatWatch.connectedIDs().sorted() where !out.contains(where: { $0.id == id }) {
            out.append((id, names[id] ?? id, String(localized: "Connected")))
        }
        let connected = Set(out.map(\.id))
        for id in WalletbeatWatch.watchedIDs(context: modelContext) where !connected.contains(id) {
            out.append((id, names[id] ?? id, String(localized: "You follow")))
        }
        return out
    }
}
