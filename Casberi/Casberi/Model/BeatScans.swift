import Foundation
import Observation

/// **THE TWO SCANS' SHELF (2026-12-06).** `BeatScan` is the shape; this runs
/// a scan when you tap one and keeps its reading on this phone, as Nymis's
/// is kept (`NymisScans`). Device-only, never synced: which wallets and
/// private places you use is the person's to keep. Each scan reads public
/// pages only and sends nothing about you: ETHBEAT's two summaries carry
/// every project, and Walletbeat is asked for each wallet by its public id.
///
/// A scan runs ONLY on a tap (user, 2026-12-06: "i think scan is better"):
/// nothing rereads in the background, and a reading stands until you scan
/// again, saying what moved since the one before.
@MainActor @Observable
final class BeatScans {
    static let shared = BeatScans()

    enum State: Equatable {
        case none
        case scanning
        case done(BeatScan.Reading)
        /// The last scan failed; the reading before it, if any, still stands.
        case failed(BeatScan.Reading?)
    }

    private(set) var readings: [BeatScan.Kind: BeatScan.Reading] = [:]
    private(set) var running: Set<BeatScan.Kind> = []
    private(set) var failed: Set<BeatScan.Kind> = []
    /// What the last scan of each kind was asked about, so the sheet's Scan
    /// again reads the same places without the room that knows them.
    private var lastNetworks: [(id: String, name: String)] = []
    private var lastPrivate: [(id: String, name: String)] = []
    private var lastWallets: [(id: String, name: String, role: String)] = []

    private static func key(_ kind: BeatScan.Kind) -> String { "beatScan.\(kind.rawValue).v1" }

    private init() {
        for kind in BeatScan.Kind.allCases {
            if let data = UserDefaults.standard.data(forKey: Self.key(kind)),
               let reading = try? JSONDecoder().decode(BeatScan.Reading.self, from: data) {
                readings[kind] = reading
            }
        }
    }

    func state(_ kind: BeatScan.Kind) -> State {
        if running.contains(kind) { return .scanning }
        if failed.contains(kind) { return .failed(readings[kind]) }
        if let reading = readings[kind] { return .done(reading) }
        return .none
    }

    func reading(_ kind: BeatScan.Kind) -> BeatScan.Reading? { readings[kind] }

    private func keep(_ reading: BeatScan.Reading) {
        var reading = reading
        reading.changes = BeatScan.changes(from: readings[reading.kind], to: reading)
        readings[reading.kind] = reading
        failed.remove(reading.kind)
        if let data = try? JSONEncoder().encode(reading) {
            DefaultsWrite.set(data, forKey: Self.key(reading.kind))
        }
    }

    /// The sheet's Scan again: the same places as the scan before.
    func requestRescan(_ kind: BeatScan.Kind) {
        switch kind {
        case .ethbeat:
            let places = readings[.ethbeat]?.places ?? []
            if lastNetworks.isEmpty && lastPrivate.isEmpty {
                // A reading from a past launch: its places, as they were named.
                lastPrivate = places.filter { $0.role == String(localized: "Private") }.compactMap { place in
                    BeatScan.ethbeatPrivateIDs.first { $0.value.id == place.id }.map { (id: $0.key, name: place.name) }
                }
                lastNetworks = places.filter { $0.role == String(localized: "Public") }.map { place in
                    (id: BeatScan.ethbeatNetworkIDs.first { $0.value == place.id }?.key ?? place.id, name: place.name)
                }
            }
            scanEthbeat(networks: lastNetworks, privatePlaces: lastPrivate)
        case .walletbeat:
            if lastWallets.isEmpty {
                lastWallets = (readings[.walletbeat]?.places ?? []).map { (id: $0.id, name: $0.name, role: $0.role) }
            }
            scanWalletbeat(wallets: lastWallets)
        }
    }

    // MARK: ETHBEAT

    /// Read ETHBEAT for the networks your public money is on and your
    /// private places. Two reads: the chains' summary (JSON) and the
    /// Privacy summary's page; a scan fails only if neither answers.
    func scanEthbeat(networks: [(id: String, name: String)], privatePlaces: [(id: String, name: String)]) {
        guard !running.contains(.ethbeat) else { return }
        lastNetworks = networks
        lastPrivate = privatePlaces
        running.insert(.ethbeat)
        Task { @MainActor in
            defer { running.remove(.ethbeat) }
            async let chainRead = L2beatFetch.summary()
            async let pageRead = Self.privacyPage()
            let (chainList, privacy) = await (chainRead, pageRead)
            guard !chainList.isEmpty || !privacy.isEmpty else {
                failed.insert(.ethbeat)
                return
            }
            // A chain read that failed stands on the last one the bridge kept.
            var chains = L2beatState.projects()
            for chain in chainList { chains[chain.id] = chain }
            if chains.isEmpty {
                for chain in L2beatDirectory.projects { chains[chain.id] = chain }
            }
            keep(BeatScan.ethbeatReading(networks: networks, privatePlaces: privatePlaces,
                                         chains: chains, privacy: privacy, at: .now))
            DSHaptic.success()
        }
    }

    private static func privacyPage() async -> [EthbeatPrivacyProject] {
        guard let url = EthbeatPrivacyParse.summaryURL,
              let html = await IngestSupport.getText(url, service: L2beatIdentity.source) else { return [] }
        return EthbeatPrivacyParse.projects(fromHTML: html)
    }

    // MARK: Walletbeat

    /// Read Walletbeat for each wallet, one request each, three at a time.
    /// A 404 is a wallet Walletbeat has not published (Casberi until its
    /// entry ships); anything else unanswered could not be read.
    func scanWalletbeat(wallets: [(id: String, name: String, role: String)]) {
        guard !running.contains(.walletbeat) else { return }
        lastWallets = wallets
        running.insert(.walletbeat)
        Task { @MainActor in
            defer { running.remove(.walletbeat) }
            var cards: [String: WalletbeatCard] = [:]
            var unpublished = Set<String>()
            await withTaskGroup(of: (String, WalletbeatCard?, Int).self) { group in
                var queue = wallets.map(\.id)[...]
                func next() {
                    guard let id = queue.popFirst() else { return }
                    group.addTask { await Self.card(id) }
                }
                for _ in 0..<3 { next() }
                for await (id, card, status) in group {
                    if let card { cards[id] = card } else if status == 404 { unpublished.insert(id) }
                    next()
                }
            }
            guard !cards.isEmpty || !unpublished.isEmpty else {
                failed.insert(.walletbeat)
                return
            }
            keep(BeatScan.walletbeatReading(wallets: wallets, cards: cards,
                                            unpublished: unpublished, at: .now))
            DSHaptic.success()
        }
    }

    private nonisolated static func card(_ id: String) async -> (String, WalletbeatCard?, Int) {
        guard let url = WalletbeatHost.ratingsURL(walletID: id) else { return (id, nil, 0) }
        let (json, status) = await IngestSupport.getJSONStatus(url.absoluteString, service: WalletbeatWatch.source)
        guard let json, let data = try? JSONSerialization.data(withJSONObject: json) else { return (id, nil, status) }
        return (id, WalletbeatRatingParse.card(from: data, fetchedAt: .now), status)
    }

    #if DEBUG
    /// A made-up reading of each kind (`-beatScanSample`), so the rows and
    /// the sheet draw with no scan. ETHBEAT's lines are its words as read
    /// 2026-12-06; the wallet findings are invented. Never a real reading.
    func seedSample() {
        let day: TimeInterval = 86_400
        let old = BeatScan.Reading(kind: .ethbeat, scannedAt: .now - 9 * day, places: [
            BeatScan.Place(id: "tacit-pay", name: "Tacit Pay", role: String(localized: "Private"), tone: .caveat,
                           line: "Chain analyst: Link at risk", findings: []),
        ])
        readings[.ethbeat] = old
        keep(BeatScan.Reading(kind: .ethbeat, scannedAt: .now, places: BeatScan.sorted([
            BeatScan.Place(id: "tacit-pay", name: "Tacit Pay", role: String(localized: "Private"), tone: .flagged,
                           line: "Trusted setup", findings: [
                .init(title: "Trusted setup", detail: "Phase 2 counts 176 contributions from 120 keys, with no public identifiers and no public ceremony announcement.", tone: .flagged),
                .init(title: "Chain analyst: Link at risk", detail: "Its withdrawals hide only among its own deposits, from fewer than 1,000 wallets.", tone: .caveat),
            ], url: "https://ethbeat.org/privacy/projects/tacit-pay"),
            BeatScan.Place(id: "railgun", name: "Railgun", role: String(localized: "Private"), tone: .flagged,
                           line: "Future adversary: Link exposed", findings: [
                .init(title: "Future adversary: Link exposed", detail: "A future adversary could link deposits to withdrawals.", tone: .flagged),
                .init(title: "Exit window: 7d", detail: "Upgrades can come in with seven days to leave.", tone: .caveat),
            ], url: "https://ethbeat.org/privacy/projects/railgun"),
            BeatScan.Place(id: "base", name: "Base", role: String(localized: "Public"), tone: .caveat,
                           line: "Stage 1", stage: "Stage 1", findings: [], url: "https://ethbeat.org/scaling/projects/base"),
            BeatScan.unratedNetwork(id: "eth-mainnet", name: "Ethereum", base: true),
        ])))
        keep(BeatScan.Reading(kind: .walletbeat, scannedAt: .now, places: BeatScan.sorted([
            BeatScan.Place(id: "casberi", name: "Casberi", role: String(localized: "This app"), tone: .unrated,
                           line: String(localized: "Not on Walletbeat yet"), findings: []),
            BeatScan.Place(id: "metamask", name: "MetaMask", role: String(localized: "Connected"), tone: .caveat,
                           line: "Scam alerts", stage: "Stage 0", findings: [
                .init(title: "Scam alerts", detail: "A sample finding, not Walletbeat's words.", tone: .caveat),
            ], url: "https://beta.walletbeat.eth.limo/metamask/"),
        ])))
    }
    #endif
}
