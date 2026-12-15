import Foundation

/// **WALLETBEAT AND ETHBEAT AS SCANS (2026-12-06, user: "a scorecard is
/// interesting, kinda like how we do nymis, walletbeat and ethbeat could be
/// scans"; "i think scan is better").** Wallet › Risks carries two rows
/// beside Nymis's Privacy: Your wallets (Walletbeat reads Casberi and the
/// wallets you connect or follow) and Where your money sits (ETHBEAT reads
/// the networks your public money is on and the private places you hold
/// money in). A scan runs ONLY on a tap, its reading is kept on this phone,
/// and it says what moved since the last one. Nothing rescans on its own and
/// no rating sits on Home (user: "it never changes and so would always be
/// there"); Walletbeat and ETHBEAT stay feeds in Media.
///
/// This file is the pure half: ETHBEAT's privacy page parse, the turn from
/// each source's ratings into one shape, and the diff. Findings in their
/// words, no score. Foundation-only: `beat-scan-selftest.sh` compiles it
/// with `L2beatRating.swift` and `WalletbeatRating.swift`.
enum BeatScan {

    enum Kind: String, Codable, CaseIterable, Sendable {
        case walletbeat, ethbeat

        var source: String {
            switch self {
            case .walletbeat: "Walletbeat"
            case .ethbeat: "ETHBEAT"
            }
        }

        /// The row's name on Risks.
        var title: String {
            switch self {
            case .walletbeat: String(localized: "Your wallets")
            case .ethbeat: String(localized: "Where your money sits")
            }
        }
    }

    /// How bad a place or a finding is, in the source's own grades: ETHBEAT's
    /// bad and warning, Walletbeat's FAIL and PARTIAL. An order, never a sum.
    enum Tone: Int, Codable, Comparable, Sendable {
        /// The source does not rate it, or could not be read.
        case unrated = 0
        case fine = 1
        case caveat = 2
        case flagged = 3

        static func < (a: Tone, b: Tone) -> Bool { a.rawValue < b.rawValue }

        var word: String {
            switch self {
            case .unrated: String(localized: "Not rated")
            case .fine: String(localized: "Nothing flagged")
            case .caveat: String(localized: "Caveat")
            case .flagged: String(localized: "Flagged")
            }
        }
    }

    /// One thing the source says about a place, in its words.
    struct Finding: Codable, Equatable, Hashable, Sendable {
        let title: String
        let detail: String
        let tone: Tone
    }

    /// One wallet, network or private place, as the scan read it.
    struct Place: Codable, Equatable, Identifiable, Sendable {
        /// The source's own id ("tacit-pay", "base", "rabby"), or the
        /// network's where the source has none.
        let id: String
        let name: String
        /// Why it is in the scan: "This app", "Connected", "Private", "Public".
        let role: String
        let tone: Tone
        /// The one line under the name: the worst finding, or why there is none.
        let line: String
        /// ETHBEAT's stage, or Walletbeat's.
        var stage: String? = nil
        let findings: [Finding]
        /// The place's page on the source.
        var url: String? = nil
    }

    struct Reading: Codable, Equatable, Sendable {
        let kind: Kind
        let scannedAt: Date
        /// Worst first, then by name.
        let places: [Place]
        /// What moved since the scan before, in words. Empty on a first scan.
        var changes: [String] = []
        /// When the scan before was read, so the sheet says "Since Dec 3";
        /// nil on a first scan and on readings kept before 2026-12-12.
        var since: Date? = nil
        /// When ETHBEAT's network ratings were read, where this scan could not
        /// read them and stands on the last ones kept; nil when it read them.
        var networksAsOf: Date? = nil

        /// The oldest thing in the reading, which is the day its row says.
        var oldest: Date { min(scannedAt, networksAsOf ?? scannedAt) }

        var flagged: Int { places.filter { $0.tone == .flagged }.count }
        var caveats: Int { places.filter { $0.tone == .caveat }.count }

        /// The row's line on Risks.
        var rowLine: String {
            if places.isEmpty { return String(localized: "Nothing to read") }
            if flagged > 0 {
                return String(localized: "\(flagged) of \(places.count) flagged")
            }
            if caveats > 0 {
                return String(localized: "\(caveats) of \(places.count) with a caveat")
            }
            return String(localized: "Nothing flagged in \(places.count)")
        }
    }

    // MARK: - Your money in it (2026-12-12)

    /// Dollars per place, keyed by the reading's place ids, from Home's sums:
    /// a network by its ETHBEAT id (or its own where ETHBEAT has none), a
    /// private place by `ethbeatPrivateIDs`. A place with no price yet is left
    /// out, never counted as zero.
    static func amounts(networks: [(id: String, usd: Double?)],
                        privatePlaces: [(id: String, usd: Double?)]) -> [String: Double] {
        var out: [String: Double] = [:]
        for network in networks {
            guard let usd = network.usd, usd > 0 else { continue }
            out[ethbeatPlaceID(network: network.id), default: 0] += usd
        }
        for place in privatePlaces {
            guard let usd = place.usd, usd > 0, let id = ethbeatPrivateIDs[place.id]?.id else { continue }
            out[id, default: 0] += usd
        }
        return out
    }

    /// The Risks row's line counted in money: what sits where ETHBEAT flags,
    /// else where it has a caveat. Nil when nothing priced sits in either, so
    /// the row falls back to its count. No score and no advice: the source's
    /// grade and your dollars, side by side.
    static func moneyLine(_ reading: Reading, amounts: [String: Double], money: (Double) -> String) -> String? {
        guard reading.kind == .ethbeat else { return nil }
        func sum(_ tone: Tone) -> Double {
            reading.places.filter { $0.tone == tone }.reduce(0) { $0 + (amounts[$1.id] ?? 0) }
        }
        let flagged = sum(.flagged)
        if flagged >= 1 { return String(localized: "\(money(flagged)) sits where ETHBEAT flags") }
        let caveat = sum(.caveat)
        if caveat >= 1 { return String(localized: "\(money(caveat)) sits where ETHBEAT has a caveat") }
        return nil
    }

    // MARK: - Their posts about your places (2026-12-12)

    /// One ETHBEAT or Walletbeat post that names a place in your reading.
    struct Post: Equatable, Sendable {
        let placeID: String
        let placeName: String
        let title: String
        let date: Date
        let url: String?
    }

    /// The feed's posts about places in the reading, newer than `after`,
    /// newest first, one per place. A post names its place by the source's
    /// own id (`Thing.authorHandle`, the join both bridges key on).
    static func posts(_ things: [(handle: String?, title: String, date: Date, url: String?)],
                      in reading: Reading, after: Date) -> [Post] {
        let names = Dictionary(reading.places.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        var seen = Set<String>()
        var out: [Post] = []
        for thing in things.sorted(by: { $0.date > $1.date }) where thing.date > after {
            guard let id = thing.handle, let name = names[id], seen.insert(id).inserted else { continue }
            out.append(Post(placeID: id, placeName: name, title: thing.title, date: thing.date, url: thing.url))
        }
        return out
    }

    /// Worst first, A–Z within a tone, so a reading reads the same each open.
    static func sorted(_ places: [Place]) -> [Place] {
        places.sorted { a, b in
            a.tone != b.tone ? a.tone > b.tone
                : a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    // MARK: - What moved

    /// What moved between two readings of one kind: a place that came or
    /// went, a place whose grade moved, and a finding that is new. Grade
    /// changes lead, then the rest in the new reading's order.
    static func changes(from old: Reading?, to new: Reading) -> [String] {
        guard let old, old.kind == new.kind else { return [] }
        let before = Dictionary(old.places.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let now = Set(new.places.map(\.id))
        var moved: [String] = []
        var rest: [String] = []
        for place in new.places {
            guard let was = before[place.id] else {
                rest.append(String(localized: "\(place.name) added"))
                continue
            }
            if was.tone != place.tone {
                moved.append("\(place.name): \(was.tone.word) → \(place.tone.word)")
                continue
            }
            let seen = Set(was.findings.map(\.title))
            for finding in place.findings where !seen.contains(finding.title) {
                rest.append(String(localized: "\(place.name): \(finding.title)"))
            }
        }
        for place in old.places where !now.contains(place.id) {
            rest.append(String(localized: "\(place.name) no longer yours"))
        }
        return moved + rest
    }
}

// MARK: - ETHBEAT's privacy projects

/// One privacy project as ETHBEAT's Privacy summary lists it: who can link
/// you, how long you have to leave, and the trusted setup.
struct EthbeatPrivacyProject: Codable, Equatable, Sendable {
    struct Cell: Codable, Equatable, Sendable {
        /// "Future adversary"
        let label: String
        /// "Link exposed"
        let value: String
        let sentiment: L2beatSentiment
        let reason: String
    }

    let id: String
    let name: String
    let href: String?
    let cells: [Cell]
    /// "7d", "Infinite"; nil when ETHBEAT gives no figure.
    let exitValue: String?
    let exitSentiment: L2beatSentiment
    let exitDescription: String
    /// ETHBEAT's colour for the setup: red, yellow, green.
    let setupRisk: String?
    let setupName: String?
    let setupDescription: String?
    let underReview: Bool
}

enum EthbeatPrivacyParse {
    /// The page every privacy project is listed on. It has no JSON door
    /// (measured 2026-12-06: `/api/privacy/*` answers 404); the page carries
    /// the list as its server-rendered data, one ~590KB read.
    static var summaryURL: URL? { URL(string: "https://\(L2beatHost.site)/privacy/summary") }

    /// Every privacy project on the page. A page that is not this shape reads
    /// as none, and the scan says it could not read ETHBEAT.
    static func projects(fromHTML html: String) -> [EthbeatPrivacyProject] {
        let open = #"<script type="application/json" id="ssr-data">"#
        guard let start = html.range(of: open),
              let end = html.range(of: "</script>", range: start.upperBound..<html.endIndex),
              let data = String(html[start.upperBound..<end.lowerBound]).data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let props = root["props"] as? [String: Any],
              let groups = props["groups"] as? [[String: Any]]
        else { return [] }
        var out: [EthbeatPrivacyProject] = []
        var seen = Set<String>()
        for group in groups {
            for entry in group["entries"] as? [[String: Any]] ?? [] {
                guard let id = entry["id"] as? String, seen.insert(id).inserted else { continue }
                let adversaries = entry["adversaries"] as? [String: Any]
                let cells = (adversaries?["cells"] as? [[String: Any]] ?? []).compactMap { c -> EthbeatPrivacyProject.Cell? in
                    guard let label = c["label"] as? String, let value = c["value"] as? String else { return nil }
                    return .init(label: label, value: value,
                                 sentiment: L2beatSentiment.read(c["sentiment"] as? String),
                                 reason: (c["reason"] as? String) ?? "")
                }
                let exit = entry["exitWindow"] as? [String: Any]
                let setup = entry["trustedSetup"] as? [String: Any]
                out.append(EthbeatPrivacyProject(
                    id: id,
                    name: (entry["name"] as? String) ?? id,
                    href: entry["href"] as? String,
                    cells: cells,
                    exitValue: exit?["value"] as? String,
                    exitSentiment: L2beatSentiment.read(exit?["sentiment"] as? String),
                    exitDescription: (exit?["description"] as? String) ?? "",
                    setupRisk: setup?["risk"] as? String,
                    setupName: setup?["name"] as? String,
                    setupDescription: setup?["shortDescription"] as? String,
                    underReview: (entry["isUnderReview"] as? Bool) ?? false))
            }
        }
        return out
    }
}

// MARK: - Turning ratings into a reading

extension BeatScan {

    static func tone(_ s: L2beatSentiment) -> Tone {
        switch s {
        case .bad: .flagged
        case .warning: .caveat
        case .good, .neutral: .fine
        case .unknown: .unrated
        }
    }

    /// What ETHBEAT says about a private place: each adversary who can link
    /// you, the exit window if it is short, the setup if it is not green.
    static func place(_ p: EthbeatPrivacyProject, role: String) -> Place {
        var findings: [Finding] = []
        for cell in p.cells where tone(cell.sentiment) >= .caveat {
            findings.append(Finding(title: "\(cell.label): \(cell.value)", detail: cell.reason, tone: tone(cell.sentiment)))
        }
        if tone(p.exitSentiment) >= .caveat {
            let title = p.exitValue.map { String(localized: "Exit window: \($0)") } ?? String(localized: "No exit window")
            findings.append(Finding(title: title, detail: p.exitDescription, tone: tone(p.exitSentiment)))
        }
        if let risk = p.setupRisk?.lowercased(), risk == "red" || risk == "yellow" {
            findings.append(Finding(title: String(localized: "Trusted setup"),
                                    detail: p.setupDescription ?? p.setupName ?? "",
                                    tone: risk == "red" ? .flagged : .caveat))
        }
        findings.sort { $0.tone > $1.tone }
        let worst = findings.first?.tone ?? .fine
        let line = p.underReview ? String(localized: "Under review by ETHBEAT")
            : findings.first?.title ?? String(localized: "Nothing flagged")
        return Place(id: p.id, name: p.name, role: role, tone: worst, line: line, findings: findings,
                     url: p.href.map { "https://\(L2beatHost.site)\($0)" })
    }

    /// What ETHBEAT says about a network: its stage and each risk it flags.
    static func place(_ p: L2beatProject, name: String, role: String) -> Place {
        var findings: [Finding] = []
        for risk in p.orderedRisks where tone(risk.worstSentiment) >= .caveat {
            findings.append(Finding(title: "\(risk.axis.label): \(risk.value)",
                                    detail: risk.worstExplanation, tone: tone(risk.worstSentiment)))
        }
        findings.sort { $0.tone > $1.tone }
        // A staged rollup is graded by its stage, ETHBEAT's own headline:
        // every Stage 1 chain carries a red risk (an exit window of none), so
        // grading by the worst risk would flag every rollup alike. A chain
        // with no stage is graded by its worst risk.
        let worst: Tone = switch p.stage {
        case .stage2?: .fine
        case .stage1?: .caveat
        case .stage0?: .flagged
        case .notApplicable?, nil: findings.first?.tone ?? .fine
        }
        let stage = p.stage.flatMap { $0 == .notApplicable ? nil : $0.label }
        let line = p.underReview ? String(localized: "Under review by ETHBEAT")
            : [stage, findings.first?.title].compactMap { $0 }.joined(separator: " · ")
        return Place(id: p.id, name: name, role: role, tone: worst,
                     line: line.isEmpty ? String(localized: "Nothing flagged") : line,
                     stage: stage, findings: findings, url: p.pageURL?.absoluteString)
    }

    /// A network ETHBEAT does not rate, said so rather than left out.
    static func unratedNetwork(id: String, name: String, base: Bool) -> Place {
        Place(id: id, name: name, role: String(localized: "Public"), tone: .unrated,
              line: base ? String(localized: "The chain the rest settle on, not rated")
                         : String(localized: "Not rated by ETHBEAT"),
              findings: [])
    }

    /// A network's id in a reading: ETHBEAT's where it rates it, else its own.
    static func ethbeatPlaceID(network id: String) -> String { ethbeatNetworkIDs[id] ?? id }

    /// Casberi's networks as ETHBEAT names them; nil is not on ETHBEAT
    /// (measured 2026-12-06 against ETHBEAT's summary; every id
    /// still answers on `/v1/projects`, 2026-12-15).
    static let ethbeatNetworkIDs: [String: String] = [
        "base-mainnet": "base",
        "arb-mainnet": "arbitrum",
        "opt-mainnet": "optimism",
        "matic-mainnet": "polygon-pos",
        "hyperliquid-mainnet": "hyperliquid",
        "robinhood-mainnet": "robinhood",
        "worldchain-mainnet": "worldchain",
    ]

    /// Home's private places as ETHBEAT names them. Aztec is a network on
    /// ETHBEAT (Layer 2s), the rest are Privacy projects; Casberi's pools are
    /// 0xBow's v2 on Ethereum (`PrivacyNetwork`).
    static let ethbeatPrivateIDs: [String: (id: String, network: Bool)] = [
        "pools": ("privacy-pools-v2", false),
        "railgun": ("railgun", false),
        "tacit": ("tacit-pay", false),
        "aztec": ("aztecnetworkv6", true),
    ]

    /// The ETHBEAT reading for the places you use.
    static func ethbeatReading(
        networks: [(id: String, name: String)],
        privatePlaces: [(id: String, name: String)],
        chains: [String: L2beatProject],
        privacy: [EthbeatPrivacyProject],
        chainsAsOf: Date? = nil,
        at now: Date
    ) -> Reading {
        let byID = Dictionary(privacy.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var places: [Place] = []
        for place in privatePlaces {
            let role = String(localized: "Private")
            guard let map = ethbeatPrivateIDs[place.id] else { continue }
            if map.network, let chain = chains[map.id] {
                places.append(self.place(chain, name: place.name, role: role))
            } else if !map.network, let project = byID[map.id] {
                places.append(self.place(project, role: role))
            } else {
                places.append(Place(id: map.id, name: place.name, role: role, tone: .unrated,
                                    line: String(localized: "Not rated by ETHBEAT"), findings: []))
            }
        }
        for network in networks {
            if let chain = chains[ethbeatPlaceID(network: network.id)] {
                places.append(place(chain, name: network.name, role: String(localized: "Public")))
            } else {
                places.append(unratedNetwork(id: network.id, name: network.name, base: network.id == "eth-mainnet"))
            }
        }
        // An older date is said only where one of those ratings is in the reading.
        let usesChains = places.contains { chains[$0.id] != nil }
        return Reading(kind: .ethbeat, scannedAt: now, places: sorted(places),
                       networksAsOf: usesChains ? chainsAsOf : nil)
    }

    // MARK: Walletbeat

    /// This app's Walletbeat id.
    static let casberiID = "casberi"

    /// What Walletbeat says about one wallet: each FAIL, then each PARTIAL,
    /// and the row's line as the bridge's own lead says it (thin coverage
    /// first, so a lone FAIL never stands for a wallet barely examined).
    static func place(_ card: WalletbeatCard, role: String) -> Place {
        var findings: [Finding] = []
        for verdict in [WalletbeatVerdict.fail, .partial] {
            for a in card.attributes where a.verdict == verdict {
                findings.append(Finding(title: a.name, detail: a.explanation,
                                        tone: verdict == .fail ? .flagged : .caveat))
            }
        }
        var line: String
        var tone: Tone
        switch card.lead {
        case .unexamined:
            line = String(localized: "Not rated yet")
            tone = .unrated
        case .barelyExamined(let judged, let applicable):
            line = String(localized: "\(judged) of \(applicable) checked so far")
            tone = .unrated
        case .finding(let a):
            line = a.name
            tone = a.verdict == .fail ? .flagged : .caveat
        case .noFailures(let judged, _):
            line = String(localized: "No failures in \(judged) checked")
            tone = .fine
        }
        // A failure Walletbeat stated grades the wallet, however little it has
        // checked: Casberi's 3 of 28 carried a failed audit under "Nothing flagged".
        if let worst = findings.first, worst.tone > tone {
            tone = worst.tone
            line = worst.title
        }
        return Place(id: card.walletID, name: card.name, role: role, tone: tone, line: line,
                     stage: card.stage, findings: findings,
                     url: "https://\(WalletbeatHost.site)/\(card.walletID)/")
    }

    /// The Walletbeat reading for your wallets. A wallet with no card says
    /// why: Walletbeat has not published it, or it could not be read.
    static func walletbeatReading(
        wallets: [(id: String, name: String, role: String)],
        cards: [String: WalletbeatCard],
        unpublished: Set<String>,
        at now: Date
    ) -> Reading {
        var places: [Place] = []
        var seen = Set<String>()
        for wallet in wallets where seen.insert(wallet.id).inserted {
            if let card = cards[wallet.id] {
                places.append(place(card, role: wallet.role))
            } else {
                places.append(Place(id: wallet.id, name: wallet.name, role: wallet.role, tone: .unrated,
                                    line: unpublished.contains(wallet.id)
                                        ? String(localized: "Not on Walletbeat yet")
                                        : String(localized: "Couldn't read Walletbeat"),
                                    findings: []))
            }
        }
        // Casberi leads its own reading, whatever its grade: this app's gaps
        // stand first, in Walletbeat's words, not sorted among the rest.
        var ordered = sorted(places)
        if let mine = ordered.firstIndex(where: { $0.id == casberiID }) {
            ordered.insert(ordered.remove(at: mine), at: 0)
        }
        return Reading(kind: .walletbeat, scannedAt: now, places: ordered)
    }
}
