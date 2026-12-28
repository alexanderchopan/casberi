import Foundation
import SwiftData

/// **WHAT MOVE LOOKS UP BEFORE YOU SIGN.** The
/// reads behind `MoveWarnings`: your own history (on the phone), OFAC's
/// sanctioned addresses (downloaded whole, matched on the phone), GoPlus's
/// report on the address (one request per address, through Tor), and when a
/// contract was made (Blockscout, and on Base its nodes, through Tor).
///
/// **Why GoPlus and not a list (user, 2026-10-24: "per address and ofac"):**
/// the spec's candidate, ScamSniffer's public `address.json`, has not
/// changed since 2024-02-28 (only its domain list is refreshed daily), and
/// every other open address list measured is older. GoPlus reads
/// ScamSniffer's and SlowMist's live data, keyless; the cost is that the
/// address you are about to pay leaves the phone, through Tor, on a circuit
/// of its own. Its own `sanctioned` flag missed two of three OFAC addresses
/// tried, so sanctions come from OFAC's list instead.
///
/// The demo reads none of this: its findings come off `YourAccountDemo`.
enum MoveChecks {
    static let service = "Move's checks"

    // MARK: - History (on the phone)

    /// The addresses this account has sent to, lowercased, each with the
    /// newest day it was paid; received-from never counts (`MoveWarnings.isKnown`).
    @MainActor
    static func sentTo(_ account: String, context: ModelContext) -> [String: Date] {
        let me = account.lowercased(), asKept = account
        // The account's own rows only, in either spelling it is kept under;
        // the case-blind check below is the rule, this is the narrowing.
        var descriptor = FetchDescriptor<Thing>(predicate: #Predicate {
            ($0.walletAddress == asKept || $0.walletAddress == me)
                && $0.transferDirection == "sent" && $0.counterpartyAddress != nil
        })
        descriptor.propertiesToFetch = [\.walletAddress, \.counterpartyAddress, \.createdAt, \.transferAmount, \.securityFlag]
        var out: [String: Date] = [:]
        for t in (try? context.fetch(descriptor)) ?? [] where t.walletAddress?.lowercased() == me && t.paidSomething {
            guard let cp = t.counterpartyAddress?.lowercased() else { continue }
            if out[cp].map({ $0 < t.createdAt }) ?? true { out[cp] = t.createdAt }
        }
        // Paid from a private balance too: that row keeps no whole address.
        return out.merging(PrivatePaid.all()) { max($0, $1) }
    }

    /// What this phone alone knows against `to`, for a private send: OFAC's
    /// list, who you have paid and your book. **NEVER GOPLUS OR AN EXPLORER,**
    /// which public Send asks: naming the address to either, moments before
    /// money nobody can trace reaches it, is the link the send exists to hide.
    @MainActor
    static func onPhone(_ to: String, context: ModelContext) -> [MoveWarnings.Finding] {
        var found: [MoveWarnings.Finding] = []
        if let list = sanctions(), list.addresses.contains(to.lowercased()) {
            found.append(.sanctioned(address: to, listed: list.date))
        }
        if DemoMode.isActive {
            // The demo's table, less what only a service would have said.
            return found + YourAccountDemo.findings(to: [to], token: nil).findings.filter { if case .scam = $0 { false } else { true } }
        }
        let sent = YourAccountKey.address.map { sentTo($0, context: context) } ?? PrivatePaid.all()
        let named = named()
        let own = Set([YourAccountKey.address?.lowercased()].compactMap { $0 })
        if !MoveWarnings.isKnown(to, sentTo: sent, named: Set(named.keys), own: own) {
            found.append(MoveWarnings.imitated(to, sentTo: sent, named: named, own: own,
                                               looksLike: AddressSafety.isLookalike) ?? .firstSend)
        }
        return found
    }

    /// Whether this account's history ever moved `symbol` (in or out).
    @MainActor
    static func used(_ symbol: String, by account: String, context: ModelContext) -> Bool {
        let me = account.lowercased(), asKept = account
        let suffix = " " + symbol
        var descriptor = FetchDescriptor<Thing>(predicate: #Predicate {
            ($0.walletAddress == asKept || $0.walletAddress == me) && $0.transferAmount != nil
        })
        descriptor.propertiesToFetch = [\.walletAddress, \.transferAmount]
        return ((try? context.fetch(descriptor)) ?? []).contains {
            $0.walletAddress?.lowercased() == me && ($0.transferAmount?.hasSuffix(suffix) ?? false)
        }
    }

    /// Names you typed in the book, by address (`WalletSafety`'s second
    /// anchor: an auto-name is how a poisoner's own dust lands there).
    @MainActor
    static func named() -> [String: String] {
        var out: [String: String] = [:]
        for e in AddressBook.shared.all
        where !WalletStore.isAutoName(e.name, for: e.address) && ENS.isHexAddress(e.address) {
            out[e.address.lowercased()] = e.name
        }
        return out
    }

    // MARK: - OFAC's list

    static let sanctionsURL = "https://raw.githubusercontent.com/0xB10C/ofac-sanctioned-digital-currency-addresses/lists/sanctioned_addresses_ETH.json"
    /// The bundled starting copy's date: the list's own commit, 2026-10-01.
    static let bundledDate = Date(timeIntervalSince1970: 1_790_838_911)

    private static var keptURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("ofac-sanctioned-eth.json")
    }

    /// When the kept copy was written: the day it was read.
    private static var keptDate: Date? {
        keptURL.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.path)[.modificationDate] as? Date }
    }

    /// The kept copy, else the bundled one: the addresses and the copy's date.
    static func sanctions() -> (addresses: Set<String>, date: Date)? {
        if let url = keptURL, let data = try? Data(contentsOf: url), let list = MoveWarnings.ofacList(data) {
            return (Set(list), keptDate ?? bundledDate)
        }
        guard let url = Bundle.main.url(forResource: "OFACSanctionedETH", withExtension: "json"),
              let data = try? Data(contentsOf: url), let list = MoveWarnings.ofacList(data) else { return nil }
        return (Set(list), bundledDate)
    }

    /// Once a day on the foreground sweep, with an account on this phone:
    /// the whole list, kept only if it parses and is not sharply smaller
    /// than the copy it replaces. It names no wallet.
    static func refreshSanctionsIfDue() {
        guard YourAccountKey.address != nil, !DemoMode.isActive else { return }
        if let last = keptDate, Date.now.timeIntervalSince(last) < 86_400 { return }
        Task.detached(priority: .utility) {
            guard let url = URL(string: sanctionsURL),
                  let (data, http) = await IngestSupport.sendRequest(URLRequest(url: url), service: service),
                  http.statusCode == 200 else { return }
            let fresh = MoveWarnings.ofacList(data)
            guard MoveWarnings.accepts(fresh, over: sanctions()?.addresses.count ?? 0), let keptURL else {
                #if DEBUG
                NSLog("moveChecks| sanctions refused: %d addresses", fresh?.count ?? -1)
                #endif
                return
            }
            try? FileManager.default.createDirectory(at: keptURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: keptURL, options: .atomic)
        }
    }

    // MARK: - GoPlus, Blockscout and Base's nodes (through Tor)

    private static let cache = Cache()

    /// GoPlus's report on `address` on `chainId`; nil when it did not answer.
    static func report(_ address: String, chainId: Int) async -> MoveWarnings.Report? {
        let key = "\(chainId)|\(address.lowercased())"
        if let hit = await cache.report(key) { return hit }
        guard let url = URL(string: "https://api.gopluslabs.io/api/v1/address_security/\(address.lowercased())?chain_id=\(chainId)"),
              let (data, http) = await IngestSupport.sendRequest(URLRequest(url: url), service: service),
              http.statusCode == 200, let r = MoveWarnings.report(data) else { return nil }
        await cache.put(report: r, key)
        return r
    }

    /// The explorer Ethereum's and Robinhood's creation dates are read from:
    /// 31 of 31 dated (2026-12-22). **NEVER BASE'S:** it says "no contract"
    /// for a token made that day (10 of 10), so Base is asked its nodes
    /// (`MoveWarnings.creation(now:ask:)`). And never Alchemy: the shared key
    /// is rate limited, and a check that gets no answer warns of nothing.
    static func explorer(_ chainId: Int) -> String? {
        switch chainId {
        case 1: "eth.blockscout.com"
        case 4663: "robinhoodchain.blockscout.com"
        default: nil
        }
    }

    /// The nodes Base's code thirty days ago is read from, in order: your
    /// own where you gave one, and nothing else.
    private static func nodes(_ chainId: Int) -> [(url: String, service: String)] {
        guard chainId == YourAccountOp.base.chainId else { return [] }
        if let own = OwnNodeStore.settings.address(for: chainId) { return [(own, OwnNodeStore.service)] }
        return YourAccountOp.base.rpcs.map { ($0, service) }
    }

    /// When `address` was made as a contract, or that it is none; nil when
    /// nobody answered.
    static func creation(_ address: String, chainId: Int) async -> MoveWarnings.Creation? {
        let subject = address.lowercased(), key = "\(chainId)|\(subject)"
        if let hit = await cache.creation(key) { return hit }
        if let host = explorer(chainId) {
            guard let url = URL(string: "https://\(host)/api?module=contract&action=getcontractcreation&contractaddresses=\(subject)")
            else { return nil }
            // Its Cloudflare wall turns away a request without a browser's
            // User-Agent (measured).
            var request = URLRequest(url: url)
            request.setValue(IngestSupport.safariUserAgent, forHTTPHeaderField: "User-Agent")
            guard let (data, http) = await IngestSupport.sendRequest(request, service: service),
                  http.statusCode == 200, let made = MoveWarnings.creation(data) else { return nil }
            if made != .notContract { await cache.put(creation: made, key) }
            return made
        }
        let nodes = nodes(chainId)
        guard !nodes.isEmpty else { return nil }
        func hex(_ block: Int?) -> String { block.map { "0x" + String($0, radix: 16) } ?? "latest" }
        // Every round on the address's own circuit: one that names only a
        // block would otherwise leave by the host's.
        let made = await IngestSupport.$torIsolation.withValue(subject) {
            await MoveWarnings.creation(now: .now) { asks in
                let calls: [[String: Any]] = asks.enumerated().map { i, ask in
                    switch ask {
                    case .code(let block):
                        ["jsonrpc": "2.0", "id": i, "method": "eth_getCode", "params": [subject, hex(block)]]
                    case .block(let number):
                        ["jsonrpc": "2.0", "id": i, "method": "eth_getBlockByNumber", "params": [hex(number), false] as [Any]]
                    }
                }
                // A busy node (429) or a missed round goes to the next one.
                for node in nodes where !Task.isCancelled {
                    let answers = await IngestSupport.postJSONArray(node.url, body: calls, service: node.service) ?? []
                    // A batch may answer out of order.
                    var byId: [Int: Any] = [:]
                    for a in answers { if let id = a["id"] as? Int, let r = a["result"] { byId[id] = r } }
                    let inOrder = asks.indices.compactMap { byId[$0] }
                    if inOrder.count == asks.count { return inOrder }
                }
                return nil
            }
        }
        // "No contract" is not kept: one can be made there later.
        if let made, made != .notContract { await cache.put(creation: made, key) }
        return made
    }

    /// An hour for a report (a fresh one can land), for good for a creation.
    private actor Cache {
        private var reports: [String: (MoveWarnings.Report, Date)] = [:]
        private var creations: [String: MoveWarnings.Creation] = [:]
        func report(_ key: String) -> MoveWarnings.Report? {
            guard let (r, at) = reports[key], Date.now.timeIntervalSince(at) < 3_600 else { return nil }
            return r
        }
        func put(report: MoveWarnings.Report, _ key: String) { reports[key] = (report, .now) }
        func creation(_ key: String) -> MoveWarnings.Creation? { creations[key] }
        func put(creation: MoveWarnings.Creation, _ key: String) { creations[key] = creation }
    }
}

extension Thing {
    /// A "sent" row that moved something and is not flagged (security review
    /// 2026-12-18). Anyone may call `transferFrom(you, lookalike, 0)`, so a
    /// zero or flagged "sent" row is no proof you ever paid that address: it
    /// must never make a look-alike known.
    var paidSomething: Bool {
        !isFlagged && (WalletFlow.parseAmount(transferAmount ?? "").amount ?? 0) > 0
    }
}
