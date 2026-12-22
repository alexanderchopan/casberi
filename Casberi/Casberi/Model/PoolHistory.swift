import Foundation

/// **EVERY V2 DEPOSIT, KEPT ON THE PHONE (2026-12-17).** The three PPRouters'
/// `Deposited` logs on Ethereum, read from Routescan through Tor: a node's
/// `eth_getLogs` answers 10,000 blocks at a time for a log with no depositor
/// named (77 requests from the deploy block, measured), Routescan the whole
/// range in one, a thousand logs a page. **Blockscout until 2026-12-22:** it
/// put a Cloudflare challenge in front of its API (403 for any request
/// without a browser's User-Agent, which this one is), and Move stopped saying how hidden a send is. Routescan answers the same Etherscan
/// shape with no key, and matched a node log for log that day. Each router keeps its own block
/// cursor, so after the first read only what is new is asked. Read at most
/// every six hours; the counts are `PoolCover`'s. 0xBow is never asked.
///
/// Kept in Caches (a few hundred kilobytes, no `Thing`, no iCloud): lost,
/// it is read again.
@MainActor
enum PoolHistory {
    struct Router {
        let address: String
        let symbol: String
        let decimals: Int
    }

    /// The routers `PrivacyPoolsBridge.v2Routers` names, with what goes in.
    static var routers: [Router] {
        PrivacyPoolsBridge.v2Routers.map { Router(address: $0.key, symbol: $0.value.underlying.symbol, decimals: $0.value.underlying.decimals) }
            .sorted { $0.address < $1.address }
    }

    static let depositedTopic = "0x8bab6aed5a508937051a144e61d6e61336834a66aaee250a00613ae6f744c422"
    static let fromBlock = 25_884_277
    static let refreshInterval: TimeInterval = 6 * 60 * 60
    static let pageSize = 1000
    static let maxPages = 8

    private struct Saved: Codable {
        var cursors: [String: Int] = [:]
        var deposits: [PoolCover.Deposit] = []
        var read: Date?
    }

    private static var saved: Saved?

    private static var file: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("pool-history.v1.json")
    }

    private static func load() -> Saved {
        if let saved { return saved }
        let read = file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
        saved = read
        return read
    }

    /// Every deposit read, or the demo's.
    static func deposits(now: Date = .now) -> [PoolCover.Deposit] {
        if DemoMode.isActive { return PoolCover.demo(now: now) }
        // Never a file read from a body (prd §628): `refresh` loads it.
        return saved?.deposits ?? []
    }

    static func url(router: String, from: Int) -> String {
        // Without `offset` Routescan answers 100 logs, and says nothing of the rest.
        "https://api.routescan.io/v2/network/mainnet/evm/1/etherscan/api?module=logs&action=getLogs&fromBlock=\(from)&toBlock=latest&address=\(router)&topic0=\(depositedTopic)&page=1&offset=\(pageSize)"
    }

    /// A miss is asked again twice, spaced, before the router waits for the
    /// next refresh: one flake used to leave Move saying nothing about how
    /// hidden a send is.
    static let retryDelays: [Duration] = [.seconds(2), .seconds(5)]

    private static func readPage(_ url: String) async -> Any? {
        var json = await IngestSupport.getJSON(url, service: "Privacy Pools")
        for delay in retryDelays {
            if let root = json as? [String: Any], root["result"] is [Any] { break }
            try? await Task.sleep(for: delay)
            json = await IngestSupport.getJSON(url, service: "Privacy Pools")
        }
        return json
    }

    /// Reads what is new, at most every `refreshInterval`.
    static func refresh(now: Date = .now) async {
        guard !DemoMode.isActive else { return }
        var state = load()
        if let read = state.read, now.timeIntervalSince(read) < refreshInterval, !state.deposits.isEmpty { return }
        var seen = Set(state.deposits.map(\.id))
        var any = false
        for router in routers {
            var from = (state.cursors[router.address] ?? (fromBlock - 1)) + 1
            for _ in 0..<maxPages {
                let json = await readPage(url(router: router.address, from: from))
                guard let root = json as? [String: Any], root["result"] is [Any] else { break }
                let logs = (root["result"] as? [[String: Any]]) ?? []
                let page = PoolCover.parse(json, symbol: router.symbol, decimals: router.decimals)
                for d in page where seen.insert(d.id).inserted { state.deposits.append(d) }
                any = true
                let last = logs.compactMap { PoolCover.hexInt($0["blockNumber"]) }.max()
                if let last { state.cursors[router.address] = max(state.cursors[router.address] ?? 0, last) }
                // A full page may stop inside a block: the next starts at
                // that block again, and the ids drop what was already kept.
                guard logs.count >= pageSize, let last else { break }
                from = last
            }
        }
        guard any else { return }
        state.read = now
        saved = state
        if let file, let data = try? JSONEncoder().encode(state) { try? data.write(to: file, options: .atomic) }
        NSLog("[Casberi] poolHistory| %d deposits", state.deposits.count)
    }
}
