import Foundation
import Observation

/// Reads `ContractChanges` off chain and keeps what it found for Risks.
///
/// **ONLY WHERE YOUR MONEY IS.** The contracts kept are the ones holding
/// this person's money at the pass: Aave's Pool on a network you lend on,
/// Olla's vault while it stakes for you, the Privacy Pools Entrypoints while
/// Privacy Pools holds money, Railgun's proxy while Railgun does, Across's
/// SpokePool while a crossing of yours is under way, and the Morpho vaults
/// your wallets hold. Nothing held, nothing read. A row shows only while its
/// contract still holds your money (the held set kept at the last pass).
///
/// **THE SAME QUESTION FROM EVERYONE.** One log read naming just those was
/// the list of where this person's money is, private places beside public.
/// So a network's read always names every contract this app can hold money in
/// there (`fixed`), and what is held is sorted out on the phone. A Morpho
/// vault, which only its holder asks about, is asked apart, on the circuit
/// of the wallet that holds it.
///
/// **THE ACCOUNT'S OWN NODES, OVER TOR.** Every read rides
/// `YourAccountChain.rpc`, the account's public nodes through the one
/// transport (mevblocker and publicnode on Ethereum, Base's own node and
/// publicnode, Robinhood's), so no new host. A log read names only these
/// public contracts, never an address of yours.
///
/// **FORWARD FROM THE FIRST PASS.** A network's first pass marks where it
/// stands and lands nothing (the approvals' baseline idiom: no history
/// dump); later passes read the gap in chunks, and a chunk that fails stops
/// the pass at the last whole one, to retry next time.
@MainActor @Observable
final class ContractChangesWatch {
    static let shared = ContractChangesWatch()

    private static let rowsKey = "contractChanges.rows.v1"
    private static let heldKey = "contractChanges.held.v1"
    private static func cursorKey(_ chainId: Int) -> String { "contractChanges.cursor.\(chainId)" }

    private(set) var rows: [ContractChanges.Change]
    private(set) var held: Set<String>

    private init() {
        let d = UserDefaults.standard
        rows = d.data(forKey: Self.rowsKey).flatMap { try? JSONDecoder().decode([ContractChanges.Change].self, from: $0) } ?? []
        held = Set(d.data(forKey: Self.heldKey).flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? [])
    }

    /// The rows Risks draws, newest first, as known risks.
    var risks: [KnownRisks.Risk] {
        ContractChanges.shown(rows, held: held).map { c in
            KnownRisks.Risk(change: c.name, line: ContractChanges.line(c), detail: ContractChanges.detail(c),
                            seenID: ContractChanges.seenID(c.key), page: ContractChanges.page(c))
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(rows) { DefaultsWrite.set(data, forKey: Self.rowsKey) }
        if let data = try? JSONEncoder().encode(held.sorted()) { DefaultsWrite.set(data, forKey: Self.heldKey) }
    }

    // MARK: - What holds your money

    /// Olla's vault owner: an OpenZeppelin TimelockController, three days
    /// (`getMinDelay` = 259,200 s, read 2026-12-18).
    static let ollaTimelock = "0x1bd1e21553f8897681550d7fab1c1e9e6b7ae602"
    /// Aave v3's PoolConfigurator, read off each Pool's addresses provider
    /// (`getPoolConfigurator`, 2026-12-18).
    static let aaveConfigurator: [Int: String] = [
        1: "0x64b761d848206f447fe2dd461b0c635ec39ebb27",
        8453: "0x5731a04b1e775f0fdd454bf70f3335886e9a96be",
    ]

    /// Every contract of `chainId` this app can hold money in, held or not:
    /// what a log read there names, the same on every phone.
    static func fixed(_ chainId: Int) -> [String] {
        var out = AaveLend.markets.filter { $0.chainId == chainId }.map { $0.pool.lowercased() }
        out += [aaveConfigurator[chainId], YourAccountAcross.spoke(chainId)].compactMap { $0?.lowercased() }
        if chainId == 1 {
            out += [ollaTimelock, PrivacyPoolsBridge.entrypoint.lowercased(), PrivacyPoolsBridge.v2Entrypoint.lowercased(),
                    FreshTx.railgunProxy.lowercased()]
        }
        return Array(Set(out)).sorted()
    }

    /// The contracts holding your money now. `morphoVaults` are the vaults
    /// your wallets hold (network id, vault address, its name).
    static func holding(morphoVaults: [(network: String, address: String, name: String)] = []) -> [ContractChanges.Contract] {
        var out: [ContractChanges.Contract] = []
        func add(_ c: ContractChanges.Contract) {
            if let i = out.firstIndex(where: { $0.key == c.key }) {
                out[i].pausedAssets = Array(Set(out[i].pausedAssets + c.pausedAssets)).sorted()
            } else {
                out.append(c)
            }
        }
        let lend = LendMove.holdings
        let reading = YourAccountKey.address.flatMap { LendMove.lastReading(for: $0) }
        for m in AaveLend.markets {
            let units = Decimal(string: lend.lent[LendMove.key(m)] ?? "0") ?? 0
            switch m.place {
            case .aave:
                guard units > 0 || reading?.market == LendMove.key(m) else { continue }
                add(.init(chainId: m.chainId, address: m.pool.lowercased(), name: "Aave",
                          configurator: aaveConfigurator[m.chainId], pausedAssets: [m.asset.lowercased()]))
            case .olla:
                let back = (Decimal(string: lend.ollaBack(ready: true)) ?? 0) + (Decimal(string: lend.ollaBack(ready: false)) ?? 0)
                guard units + back > 0 else { continue }
                add(.init(chainId: m.chainId, address: m.pool.lowercased(), name: "Olla", timelock: ollaTimelock))
            }
        }
        // A private place still reading (nil) counts: what it holds is not
        // known to be nothing (`KnownRisks.curvePlaces`).
        let places = FeedScreen.privatePlaces
        func holds(_ id: String) -> Bool { places.first { $0.id == id }.map { $0.usd.map { $0 > 0 } ?? true } ?? false }
        if holds(FeedScreen.homePoolsPlace) {
            add(.init(chainId: 1, address: PrivacyPoolsBridge.entrypoint.lowercased(), name: "Privacy Pools"))
            add(.init(chainId: 1, address: PrivacyPoolsBridge.v2Entrypoint.lowercased(), name: "Privacy Pools"))
        }
        if holds(FeedScreen.homeRailgunPlace) {
            add(.init(chainId: 1, address: FreshTx.railgunProxy.lowercased(), name: "Railgun"))
        }
        for c in YourAccountAcross.crossings where c.state == .waiting {
            if let spoke = YourAccountAcross.spoke(c.from) {
                add(.init(chainId: c.from, address: spoke, name: "Across"))
            }
        }
        for v in morphoVaults {
            let chainId = v.network == "eth-mainnet" ? 1 : v.network == "base-mainnet" ? 8453 : nil
            guard let chainId, ENS.isHexAddress(v.address) else { continue }
            add(.init(chainId: chainId, address: v.address.lowercased(), name: v.name))
        }
        return out
    }

    // MARK: - The pass

    /// Blocks one log read asks for: publicnode took 50,000 on Base with
    /// named contracts (`WalletApprovals`, 2026-12-09); Robinhood's nodes are
    /// unmeasured, so a smaller step.
    static func range(_ chainId: Int) -> Int { chainId == 4663 ? 10_000 : 50_000 }
    static let maxChunks = 20

    private var running = false

    /// One pass: what holds your money, then each network's new logs.
    /// `holders`: each Morpho vault's wallet, by the vault's address.
    func sync(morphoVaults: [(network: String, address: String, name: String)] = [], holders: [String: String] = [:]) async {
        guard !running, !DemoMode.isActive else { return }
        #if DEBUG
        // The sample's rows stand until relaunched without it.
        if UserDefaults.standard.bool(forKey: "contractChangeSample") { return }
        #endif
        running = true
        defer { running = false }
        let contracts = Self.holding(morphoVaults: morphoVaults)
        held = Set(contracts.map(\.key))
        save()
        for chainId in Set(contracts.map(\.chainId)).sorted() {
            guard let net = YourAccountOp.networks.first(where: { $0.chainId == chainId }) else { continue }
            let here = contracts.filter { $0.chainId == chainId }
            let found = await Self.read(net, here, holders: holders)
            if !found.isEmpty {
                rows = ContractChanges.merge(rows, found)
                save()
                NSLog("[Casberi] contractChanges| %d new on %@", found.count, net.name)
            }
        }
    }

    private static func read(_ net: YourAccountOp.Network, _ contracts: [ContractChanges.Contract],
                             holders: [String: String]) async -> [ContractChanges.Change] {
        guard let latestHex = try? await YourAccountChain.rpc(net, "eth_blockNumber", [], verify: false) as? String,
              let latest = ContractChanges.int(latestHex) else { return [] }
        let key = cursorKey(net.chainId)
        let cursor = UserDefaults.standard.object(forKey: key) as? Int
        guard let cursor else {
            UserDefaults.standard.set(latest, forKey: key)
            return []
        }
        let step = range(net.chainId)
        var from = cursor + 1
        if latest - from >= step * maxChunks { from = latest - step * maxChunks + 1 }   // hole accepted
        let everyone = fixed(net.chainId), mine = Set(contracts.flatMap(\.reads))
        var asks: [(addresses: [String], circuit: String?)] = stride(from: 0, to: everyone.count, by: 10).map {
            (addresses: Array(everyone[$0..<min($0 + 10, everyone.count)]), circuit: nil)
        }
        for vault in mine.subtracting(everyone).sorted() { asks.append((addresses: [vault], circuit: holders[vault])) }
        var logs: [[String: Any]] = []
        var scanned = from - 1
        while scanned < latest {
            let to = min(scanned + step, latest)
            var chunk: [[String: Any]] = []
            var ok = true
            for ask in asks {
                let params: [String: Any] = [
                    "address": ask.addresses,
                    "fromBlock": "0x" + String(scanned + 1, radix: 16), "toBlock": "0x" + String(to, radix: 16),
                    "topics": [ContractChanges.topics],
                ]
                guard let got = try? await IngestSupport.$torIsolation.withValue(ask.circuit, operation: {
                    try await YourAccountChain.rpc(net, "eth_getLogs", [params], verify: false)
                }) as? [[String: Any]] else { ok = false; break }
                chunk += got
            }
            guard ok else { break }
            logs += chunk
            scanned = to
        }
        if scanned >= from { UserDefaults.standard.set(scanned, forKey: key) }
        guard !logs.isEmpty else { return [] }
        // Date the blocks whose logs carry no time of their own: every one,
        // so the blocks asked for do not say which contract is yours, and
        // yours first, so the others cannot crowd them out.
        var times: [Int: Date] = [:]
        func undated(_ held: Bool) -> [Int] {
            Set(logs.filter { $0["blockTimestamp"] == nil && mine.contains(($0["address"] as? String)?.lowercased() ?? "") == held }
                .compactMap { ($0["blockNumber"] as? String).flatMap(ContractChanges.int) }).sorted()
        }
        let ours = undated(true)
        for block in (ours + undated(false).filter { !ours.contains($0) }).prefix(20).sorted() {
            if let b = try? await YourAccountChain.rpc(net, "eth_getBlockByNumber", ["0x" + String(block, radix: 16), false],
                                                      verify: false) as? [String: Any],
               let t = (b["timestamp"] as? String).flatMap(ContractChanges.int) {
                times[block] = Date(timeIntervalSince1970: TimeInterval(t))
            }
        }
        return ContractChanges.changes(logs, contracts: contracts, chainId: net.chainId, times: times)
    }

    // MARK: - Sample (DEBUG)

    #if DEBUG
    /// `-contractChangeSample YES`: four made-up changes on the contracts a
    /// sample account could hold, so Risks draws the rows and their sheets
    /// with no chain read. Never a real change.
    func seedSample() {
        let now = Date()
        let pool = "0x87870bca3f3fd6335c3f4ce8392d69350b4fa4e2"
        let olla = OllaStake.vault
        let rail = FreshTx.railgunProxy
        let spoke = YourAccountAcross.spokes[8453] ?? ""
        let tx = "0x" + String(repeating: "ab", count: 32)
        let sample: [ContractChanges.Change] = [
            .init(key: "1:\(olla):upgrade:0x0000000000000000000000000000000000000001", what: .upgradeScheduled, chainId: 1,
                  contract: olla, name: "Olla", at: now, from: now.addingTimeInterval(4 * 86_400), tx: tx),
            .init(key: "1:\(pool):pause:\(tx)", what: .paused, chainId: 1, contract: pool, name: "Aave",
                  at: now.addingTimeInterval(-3_600), from: nil, tx: tx),
            .init(key: "1:\(rail):upgrade:0x0000000000000000000000000000000000000002", what: .upgraded, chainId: 1,
                  contract: rail, name: "Railgun", at: now.addingTimeInterval(-86_400), from: nil, tx: tx),
            .init(key: "8453:\(spoke):admin:0x0000000000000000000000000000000000000003", what: .adminChanged, chainId: 8453,
                  contract: spoke, name: "Across", at: now.addingTimeInterval(-2 * 86_400), from: nil, tx: tx),
        ]
        rows = ContractChanges.merge(rows, sample)
        held.formUnion(sample.map(\.contractKey))
        save()
    }
    #endif
}
