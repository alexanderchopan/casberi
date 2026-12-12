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
                // No explaining line (user, 2026-12-09): each row names
                // whose rating it is.
                ForEach(BeatScan.Kind.allCases, id: \.self) { kind in walletBeatRow(kind) }
            }
            // Their posts about your places are a store read: here, never in
            // the row's body, again when a scan lands.
            .task(id: BeatScans.shared.reading(.ethbeat)?.scannedAt) { BeatScans.shared.findPosts(context: modelContext) }
            .task(id: BeatScans.shared.reading(.walletbeat)?.scannedAt) { BeatScans.shared.findPosts(context: modelContext) }
        }
    }

    /// Your dollars per place in the ETHBEAT reading, from Home's own sums.
    var walletBeatAmounts: [String: Double] {
        BeatScan.amounts(networks: homePublicPlaces().map { (id: $0.id, usd: $0.usd) },
                         privatePlaces: Self.privatePlaces.map { (id: $0.id, usd: $0.usd) })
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
            DSFeedRow(name: kind.title, line: Self.beatLine(state, kind: kind, lead: walletBeatLead(kind, state: state)),
                      trailingBesideLine: true) {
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

    /// What leads a read row's line: a post about one of your places you
    /// have not opened, else ETHBEAT's grades counted in your dollars.
    func walletBeatLead(_ kind: BeatScan.Kind, state: BeatScans.State) -> (words: String, attention: Bool)? {
        guard case .done(let reading) = state else { return nil }
        if let post = BeatScans.shared.unseenPost(kind) {
            return (String(localized: "New from \(kind.source) about \(post.placeName)"), false)
        }
        if let line = BeatScan.moneyLine(reading, amounts: walletBeatAmounts, money: WalletValue.money) {
            return (line, reading.flagged > 0)
        }
        return nil
    }

    /// Under the name: what the reading found, or who reads it.
    static func beatLine(_ state: BeatScans.State, kind: BeatScan.Kind,
                         lead: (words: String, attention: Bool)? = nil) -> Text? {
        switch state {
        case .done(let reading):
            if let lead {
                let line = Text(verbatim: lead.words)
                return lead.attention ? line.foregroundStyle(DS.attentionInk) : line
            }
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
