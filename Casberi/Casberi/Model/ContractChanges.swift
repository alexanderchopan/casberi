import Foundation

/// **CHANGES TO CONTRACTS HOLDING YOUR MONEY (owner, 2026-12-18).** When a
/// contract that holds this person's money is paused, upgraded (at once, or
/// scheduled through a timelock) or handed to a new admin or owner, one row
/// lands in Risks at that moment, naming the change and the contract, with
/// no advice: "Olla", "Upgrade scheduled for Dec 22".
///
/// The rule it stands on was widened the same day: a risk can cost you money
/// or expose you, and a timelocked upgrade counts though it leaves a way
/// around it, because there is time to act on it (`docs/product.md`, Risks).
///
/// The events, each read off the contract itself (measured 2026-12-18 over
/// the account's public nodes, topics keccak'd from their signatures):
/// - EIP-1967 `Upgraded(address)` and `AdminChanged(address,address)`:
///   Aave's Pool, both Privacy Pools Entrypoints, Olla's vault and Across's
///   SpokePools are EIP-1967 proxies (implementation slot set).
/// - Railgun's own proxy says the same in its words: `ProxyUpgrade`,
///   `ProxyOwnershipTransfer`, `ProxyPause`.
/// - OpenZeppelin `Paused(address)` and `OwnershipTransferred`; Across's
///   `PausedDeposits(true)`; the Privacy Pools v1 Entrypoint's
///   `RoleGranted` of `OWNER_ROLE` (its own admin, read off
///   `getRoleAdmin`) or the default admin role.
/// - Aave pauses a market on its PoolConfigurator, not the Pool:
///   `ReservePaused(asset, true)` for an asset you lend there.
/// - A timelock's `CallScheduled` whose call upgrades a watched contract
///   (`upgradeTo`, `upgradeToAndCall` on it, or a ProxyAdmin's `upgrade`,
///   `upgradeAndCall` naming it). Olla's vault is owned by an OpenZeppelin
///   TimelockController with a three-day delay (`getMinDelay`, 259,200 s).
///   Its `CallExecuted` is not read: the upgrade then emits `Upgraded`,
///   which lands on the SAME row (one key per implementation), so a
///   scheduled upgrade that goes through stays one row.
///
/// One row per change: a pause is keyed by its transaction (Aave pausing two
/// markets in one transaction is one row), an upgrade by its new code, an
/// admin change by its new holder.
///
/// Pure (Foundation only): `contract-changes-selftest.sh` compiles it whole.
enum ContractChanges {

    /// A contract that holds your money, as the watch reads it.
    struct Contract: Equatable, Codable, Sendable {
        let chainId: Int
        /// Lowercased.
        let address: String
        /// What the row says: "Aave", "Railgun", a Morpho vault's own name.
        let name: String
        /// The timelock that owns it, whose scheduled calls are read.
        var timelock: String? = nil
        /// Where its markets are paused (Aave's PoolConfigurator).
        var configurator: String? = nil
        /// The assets of yours in it whose pause counts there.
        var pausedAssets: [String] = []

        /// "1:0xabc…", the held-set key.
        var key: String { "\(chainId):\(address)" }

        /// Every address a read names for it.
        var reads: [String] { [address] + [timelock, configurator].compactMap { $0 } }
    }

    struct Change: Equatable, Codable, Sendable {
        enum What: String, Codable, Sendable { case paused, upgraded, upgradeScheduled, adminChanged }
        /// One per change: "1:0xpool:upgrade:0ximpl".
        let key: String
        var what: What
        let chainId: Int
        let contract: String
        let name: String
        /// When it happened on chain (the block's time).
        var at: Date
        /// A scheduled upgrade: when it can take effect.
        var from: Date?
        var tx: String

        /// The held-set key of the contract it changed.
        var contractKey: String { "\(chainId):\(contract)" }
    }

    // MARK: - Topics

    static func topic(_ signature: String) -> String {
        "0x" + Keccak256.hexString(Keccak256.hash(Array(signature.utf8)))
    }

    static let upgraded = topic("Upgraded(address)")
    static let adminChanged = topic("AdminChanged(address,address)")
    static let paused = topic("Paused(address)")
    static let ownershipTransferred = topic("OwnershipTransferred(address,address)")
    static let proxyUpgrade = topic("ProxyUpgrade(address,address)")
    static let proxyOwnershipTransfer = topic("ProxyOwnershipTransfer(address,address)")
    static let proxyPause = topic("ProxyPause()")
    static let pausedDeposits = topic("PausedDeposits(bool)")
    static let roleGranted = topic("RoleGranted(bytes32,address,address)")
    static let reservePaused = topic("ReservePaused(address,bool)")
    static let callScheduled = topic("CallScheduled(bytes32,uint256,address,uint256,bytes,bytes32,uint256)")

    /// The roles whose grant is a change of admin.
    static let adminRoles: Set<String> = [
        "0x" + String(repeating: "0", count: 64),
        topic("OWNER_ROLE"),
    ]

    /// Every topic0 the read asks for, in one OR.
    static let topics: [String] = [upgraded, adminChanged, paused, ownershipTransferred, proxyUpgrade,
                                   proxyOwnershipTransfer, proxyPause, pausedDeposits, roleGranted,
                                   reservePaused, callScheduled]

    /// Calls a timelock may schedule that upgrade: on the proxy itself
    /// (`upgradeTo`, `upgradeToAndCall`), or on a ProxyAdmin naming it
    /// (`upgrade`, `upgradeAndCall`).
    private static let selfUpgrades: Set<String> = ["3659cfe6", "4f1ef286"]
    private static let adminUpgrades: Set<String> = ["99a88ec4", "9623609d"]

    // MARK: - Reading logs

    /// The changes in `logs` (`eth_getLogs` objects) to `contracts` on
    /// `chainId`. A log from any other address, or of any other kind, is
    /// nothing. `times` dates a block whose log carries no `blockTimestamp`;
    /// with neither, `now`.
    static func changes(_ logs: [[String: Any]], contracts: [Contract], chainId: Int,
                        times: [Int: Date] = [:], now: Date = .now) -> [Change] {
        let mine = contracts.filter { $0.chainId == chainId }
        var out: [Change] = []
        var keys = Set<String>()
        for log in logs {
            guard let address = (log["address"] as? String)?.lowercased(),
                  let topics = (log["topics"] as? [String])?.map({ $0.lowercased() }), let t0 = topics.first
            else { continue }
            let data = words(log["data"] as? String)
            let tx = (log["transactionHash"] as? String)?.lowercased() ?? ""
            let block = (log["blockNumber"] as? String).flatMap(int)
            let at = (log["blockTimestamp"] as? String).flatMap(int).map { Date(timeIntervalSince1970: TimeInterval($0)) }
                ?? block.flatMap { times[$0] } ?? now
            func add(_ c: Contract, _ what: Change.What, _ tail: String, from: Date? = nil) {
                let key = "\(c.key):\(tail)"
                guard keys.insert(key).inserted else { return }
                out.append(Change(key: key, what: what, chainId: chainId, contract: c.address, name: c.name,
                                  at: at, from: from, tx: tx))
            }
            for c in mine {
                if address == c.address {
                    switch t0 {
                    case upgraded:
                        if topics.count > 1, let impl = addressOf(topics[1]) { add(c, .upgraded, "upgrade:\(impl)") }
                    case proxyUpgrade:
                        if data.count >= 2, let impl = addressOf(data[1]) { add(c, .upgraded, "upgrade:\(impl)") }
                    case adminChanged, proxyOwnershipTransfer:
                        if data.count >= 2, let who = addressOf(data[1]) { add(c, .adminChanged, "admin:\(who)") }
                    case ownershipTransferred:
                        if topics.count > 2, let who = addressOf(topics[2]) { add(c, .adminChanged, "admin:\(who)") }
                    case roleGranted:
                        if topics.count > 2, adminRoles.contains(topics[1]), let who = addressOf(topics[2]) {
                            add(c, .adminChanged, "admin:\(who)")
                        }
                    case paused, proxyPause:
                        add(c, .paused, "pause:\(tx)")
                    case pausedDeposits:
                        if let on = data.first, !isZero(on) { add(c, .paused, "pause:\(tx)") }
                    default: break
                    }
                }
                if address == c.configurator, t0 == reservePaused, topics.count > 1,
                   let asset = addressOf(topics[1]), c.pausedAssets.contains(asset),
                   let on = data.first, !isZero(on) {
                    add(c, .paused, "pause:\(tx)")
                }
                if address == c.timelock, t0 == callScheduled, let impl = scheduledUpgrade(data, of: c.address) {
                    let delay = data.count > 4 ? int("0x" + data[4]) : nil
                    add(c, .upgradeScheduled, "upgrade:\(impl)",
                        from: delay.map { at.addingTimeInterval(TimeInterval($0)) })
                }
            }
        }
        return out
    }

    /// The new code a `CallScheduled`'s call installs on `proxy`, or nil
    /// when the call is not an upgrade of it. Its data: target, value, the
    /// call's offset, predecessor, delay, then the call's length and bytes.
    static func scheduledUpgrade(_ data: [String], of proxy: String) -> String? {
        guard data.count >= 7, let target = addressOf(data[0]),
              let offset = int("0x" + data[2]), offset % 32 == 0 else { return nil }
        let at = offset / 32
        guard data.count > at + 1, let length = int("0x" + data[at]), length >= 4 else { return nil }
        let call = data[(at + 1)...].joined()
        guard call.count >= 8 + 64 else { return nil }
        let selector = String(call.prefix(8))
        let args = stride(from: 8, to: call.count - 63, by: 64).map {
            String(call[call.index(call.startIndex, offsetBy: $0)..<call.index(call.startIndex, offsetBy: $0 + 64)])
        }
        if selfUpgrades.contains(selector), target == proxy { return args.first.flatMap(addressOf) }
        if adminUpgrades.contains(selector), args.count >= 2, addressOf(args[0]) == proxy { return addressOf(args[1]) }
        return nil
    }

    /// Keeps one row per key, newest first: a scheduled upgrade that goes
    /// through turns into the upgrade on its own row (its seen-id kept).
    static func merge(_ old: [Change], _ new: [Change], cap: Int = 60) -> [Change] {
        var out = old
        for c in new {
            if let i = out.firstIndex(where: { $0.key == c.key }) {
                if out[i].what == .upgradeScheduled, c.what == .upgraded {
                    out[i].what = .upgraded
                    out[i].at = c.at
                    out[i].tx = c.tx
                }
            } else {
                out.append(c)
            }
        }
        return Array(out.sorted { $0.at > $1.at }.prefix(cap))
    }

    /// The rows for the contracts that hold your money now.
    static func shown(_ all: [Change], held: Set<String>) -> [Change] {
        all.filter { held.contains($0.contractKey) }
    }

    // MARK: - Words

    static func networkName(_ chainId: Int) -> String {
        switch chainId {
        case 1: "Ethereum"
        case 8453: "Base"
        case 4663: "Robinhood Chain"
        default: "chain \(chainId)"
        }
    }

    private static func day(_ d: Date) -> String { d.formatted(.dateTime.month(.abbreviated).day()) }

    /// The few words on the row, a status word in its ink.
    static func line(_ c: Change) -> String {
        switch c.what {
        case .paused: String(localized: "Paused")
        case .upgraded: String(localized: "Upgraded \(day(c.at))")
        case .upgradeScheduled:
            c.from.map { String(localized: "Upgrade scheduled for \(day($0))") } ?? String(localized: "Upgrade scheduled")
        case .adminChanged: String(localized: "Admin changed")
        }
    }

    /// The whole fact, behind a tap. No advice.
    static func detail(_ c: Change) -> String {
        let network = networkName(c.chainId)
        switch c.what {
        case .paused:
            return String(localized: "Its contract on \(network) was paused on \(day(c.at)).")
        case .upgraded:
            return String(localized: "Its contract on \(network) was upgraded to new code on \(day(c.at)).")
        case .upgradeScheduled:
            guard let from = c.from else {
                return String(localized: "An upgrade to its contract on \(network) was scheduled on \(day(c.at)).")
            }
            return String(localized: "An upgrade to its contract on \(network) was scheduled on \(day(c.at)). It can take effect from \(day(from)).")
        case .adminChanged:
            return String(localized: "Who controls its contract on \(network) changed on \(day(c.at)).")
        }
    }

    /// The transaction that made the change, on the network's explorer.
    static func page(_ c: Change) -> URL? {
        let base: String
        switch c.chainId {
        case 1: base = "https://etherscan.io/tx/"
        case 8453: base = "https://basescan.org/tx/"
        case 4663: base = "https://robinhoodchain.blockscout.com/tx/"
        default: return nil
        }
        return c.tx.isEmpty ? nil : URL(string: base + c.tx)
    }

    /// A seen-id that is the same for a key on every launch (`ThreatsSeen`).
    static func seenID(_ key: String) -> UUID {
        func fnv(_ seed: UInt64) -> UInt64 {
            var h = seed
            for b in key.utf8 { h ^= UInt64(b); h &*= 0x100000001b3 }
            return h
        }
        let a = fnv(0xcbf29ce484222325), b = fnv(0x84222325cbf29ce4)
        var bytes = [UInt8](repeating: 0, count: 16)
        for i in 0..<8 { bytes[i] = UInt8(truncatingIfNeeded: a >> (8 * i)); bytes[8 + i] = UInt8(truncatingIfNeeded: b >> (8 * i)) }
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    // MARK: - Hex

    /// 32-byte words of a log's data, without 0x.
    static func words(_ hex: String?) -> [String] {
        guard var s = hex?.lowercased() else { return [] }
        if s.hasPrefix("0x") { s.removeFirst(2) }
        guard s.count % 64 == 0 else { return [] }
        return stride(from: 0, to: s.count, by: 64).map {
            String(s[s.index(s.startIndex, offsetBy: $0)..<s.index(s.startIndex, offsetBy: $0 + 64)])
        }
    }

    /// The address in a 32-byte word (with or without 0x), lowercased.
    static func addressOf(_ word: String) -> String? {
        var s = word.lowercased()
        if s.hasPrefix("0x") { s.removeFirst(2) }
        guard s.count == 64, s.allSatisfy(\.isHexDigit) else { return nil }
        return "0x" + s.suffix(40)
    }

    static func int(_ hex: String) -> Int? {
        var s = hex.lowercased()
        if s.hasPrefix("0x") { s.removeFirst(2) }
        let trimmed = s.drop { $0 == "0" }
        guard trimmed.count <= 15 else { return nil }
        return trimmed.isEmpty ? 0 : Int(trimmed, radix: 16)
    }

    private static func isZero(_ word: String) -> Bool { word.allSatisfy { $0 == "0" } }
}
