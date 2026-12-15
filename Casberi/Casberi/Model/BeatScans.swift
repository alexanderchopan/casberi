import Foundation
import Observation
import SwiftData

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

    private static func key(_ kind: BeatScan.Kind) -> String { "beatScan.\(kind.rawValue).v1" }

    private init() {
        for kind in BeatScan.Kind.allCases {
            if let data = UserDefaults.standard.data(forKey: Self.key(kind)),
               let reading = try? JSONDecoder().decode(BeatScan.Reading.self, from: data) {
                readings[kind] = reading
            }
            if let data = UserDefaults.standard.data(forKey: Self.seenKey(kind)),
               let seen = try? JSONDecoder().decode(Date.self, from: data) {
                postsSeen[kind] = seen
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

    // MARK: Posts about your places (2026-12-12)

    /// The feed's posts naming a place in each reading, since that scan:
    /// read by `findPosts` off the store (never in a body), drawn by the
    /// Risks row and under the place in the reading.
    private(set) var posts: [BeatScan.Kind: [BeatScan.Post]] = [:]

    private static func seenKey(_ kind: BeatScan.Kind) -> String { "beatScan.\(kind.rawValue).postsSeen.v1" }

    /// The newest post you have seen in each reading, kept on this phone.
    private var postsSeen: [BeatScan.Kind: Date] = [:]

    /// The row names a post until you open the reading it sits in.
    func unseenPost(_ kind: BeatScan.Kind) -> BeatScan.Post? {
        let seen = postsSeen[kind] ?? .distantPast
        return posts[kind]?.first { $0.date > seen }
    }

    func markPostsSeen(_ kind: BeatScan.Kind) {
        guard let newest = posts[kind]?.first?.date, newest > (postsSeen[kind] ?? .distantPast),
              let data = try? JSONEncoder().encode(newest) else { return }
        postsSeen[kind] = newest
        DefaultsWrite.set(data, forKey: Self.seenKey(kind))
    }

    /// Find each reading's posts in the store: ETHBEAT's and Walletbeat's
    /// own rows (watch rows excluded), newest 200 of each source.
    func findPosts(context: ModelContext) {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "beatScanSample") {
            // The sample's post: no ETHBEAT row on the demo names Railgun.
            posts[.ethbeat] = [BeatScan.Post(placeID: "railgun", placeName: "Railgun",
                                             title: "A sample ETHBEAT post about Railgun",
                                             date: .now, url: "https://ethbeat.org/privacy/projects/railgun")]
            return
        }
        #endif
        for kind in BeatScan.Kind.allCases {
            guard let reading = readings[kind] else { posts[kind] = nil; continue }
            let source = kind.source
            var descriptor = FetchDescriptor<Thing>(
                predicate: #Predicate { $0.source == source },
                sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
            descriptor.fetchLimit = 200
            let rows = ((try? context.fetch(descriptor)) ?? [])
                .filter { !$0.tags.contains("Watchlist") }
                .map { (handle: $0.authorHandle, title: $0.title, date: $0.capturedAt,
                        url: $0.externalLink ?? ($0.content.hasPrefix("https://") ? $0.content : nil)) }
            posts[kind] = BeatScan.posts(rows, in: reading, after: reading.scannedAt)
        }
    }

    private func keep(_ reading: BeatScan.Reading) {
        var reading = reading
        reading.changes = BeatScan.changes(from: readings[reading.kind], to: reading)
        reading.since = readings[reading.kind]?.scannedAt
        readings[reading.kind] = reading
        failed.remove(reading.kind)
        if let data = try? JSONEncoder().encode(reading) {
            DefaultsWrite.set(data, forKey: Self.key(reading.kind))
        }
    }

    // MARK: ETHBEAT

    /// Read ETHBEAT for the networks your public money is on and your
    /// private places. Two reads: the chains' summary (JSON) and the
    /// Privacy summary's page; a scan fails only if neither answers.
    func scanEthbeat(networks: [(id: String, name: String)], privatePlaces: [(id: String, name: String)]) {
        guard !running.contains(.ethbeat) else { return }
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
            // A chain read that failed stands on the last one the bridge kept,
            // else the bundle, and the reading says how old that is.
            var chains = L2beatState.projects()
            let asOf: Date? = chainList.isEmpty
                ? (chains.isEmpty ? nil : L2beatState.summaryReadAt) ?? Self.bundledOn : nil
            for chain in chainList { chains[chain.id] = chain }
            if chains.isEmpty {
                for chain in L2beatDirectory.projects { chains[chain.id] = chain }
            }
            keep(BeatScan.ethbeatReading(networks: networks, privatePlaces: privatePlaces,
                                         chains: chains, privacy: privacy, chainsAsOf: asOf, at: .now))
            DSHaptic.success()
        }
    }

    /// The day the bundled directory was generated.
    private static var bundledOn: Date? {
        try? Date(L2beatDirectory.generated, strategy: .iso8601.year().month().day())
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
            // Casberi's two failures as Walletbeat publishes them (2026-12-12),
            // in sample words; leads its reading whatever the sort says.
            BeatScan.Place(id: "casberi", name: "Casberi", role: String(localized: "This app"), tone: .flagged,
                           line: "Security audits", findings: [
                .init(title: "Security audits", detail: "A sample finding, not Walletbeat's words.", tone: .flagged),
                .init(title: "Duress resistance", detail: "A sample finding, not Walletbeat's words.", tone: .flagged),
            ], url: "https://walletbeat.eth.limo/casberi/"),
            BeatScan.Place(id: "metamask", name: "MetaMask", role: String(localized: "Connected"), tone: .caveat,
                           line: "Scam alerts", stage: "Stage 0", findings: [
                .init(title: "Scam alerts", detail: "A sample finding, not Walletbeat's words.", tone: .caveat),
            ], url: "https://walletbeat.eth.limo/metamask/"),
        ])))
    }
    #endif
}
