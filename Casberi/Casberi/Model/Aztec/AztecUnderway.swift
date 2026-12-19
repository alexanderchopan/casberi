import Foundation

/// **A MOVE INTO AZTEC IS WRITTEN DOWN BEFORE IT IS SENT (2026-12-15).** Money
/// put into Aztec (a Shield deposit, or gas) is claimed with a secret made from
/// your root and a number drawn at random for that move. The number was kept
/// only once the move's receipt had been read, so a move that landed while
/// Casberi was closed, after the ten minutes it waits, or past a receipt no
/// node would give, could never be claimed: nothing else names the number.
///
/// Now the number is kept first. What it belongs to is found again on
/// Ethereum: by its transaction where that is known, else by the hash of its
/// secret, which both portals publish in their deposit event (read from real
/// deposits 2026-12-15). Once found it is a deposit like any other, "On its
/// way" and claimed by `AztecArrivals`.
struct AztecUnderway: Codable, Equatable, Identifiable {
    let nonce: UInt64
    /// The claim secret's hash, as the portal's event carries it: one word.
    let secretHash: String
    /// Shield's token, or nil for gas.
    let symbol: String?
    let units: String
    /// A gas deposit's place (`AztecGas.Plan.kind`).
    var gasKind: String?
    var transaction: String?
    let at: Date
    /// The last block whose events were read without finding it.
    var readTo: UInt64?
    var id: UInt64 { nonce }

    /// A move nothing was found of, with every block since read, was never
    /// sent: cancelled, or refused. It is let go after this long.
    static let letGo: TimeInterval = 7 * 24 * 3600
    /// A day: past it, finding a move is not worth waking a closed app for.
    static let fresh: TimeInterval = 24 * 3600
    /// Blocks asked for at once: the public nodes answer some 10,000.
    static let span: UInt64 = 7_000

    var portal: String? {
        guard let symbol else { return AztecGas.portal }
        return ShieldBridge.assets.first { $0.symbol == symbol }?.portal
    }
    var topic: String { symbol == nil ? AztecGas.depositTopic : ShieldBridge.depositTopic }

    /// The first block this move could be in, counted back from the head. A
    /// block comes every twelve seconds or later, never sooner, so this can
    /// start too early and never too late.
    func firstBlock(head: UInt64, now: Date = .now) -> UInt64 {
        let back = UInt64(max(0, now.timeIntervalSince(at)) / 12) + 50
        let first = head > back ? head - back : 0
        return max(first, readTo.map { $0 + 1 } ?? 0)
    }

    /// The event that carries this move's secret hash, among a portal's.
    func mine(in logs: [[String: Any]]) -> [String: Any]? {
        let hash = secretHash.lowercased().replacingOccurrences(of: "0x", with: "")
        guard hash.count == 64, let portal else { return nil }
        return logs.first { log in
            (log["address"] as? String)?.lowercased() == portal.lowercased()
                && (log["topics"] as? [String])?.first?.lowercased() == topic
                && (log["data"] as? String).map { Self.words($0).contains(hash) } == true
        }
    }

    static func words(_ data: String) -> [String] {
        let body = Array(data.lowercased().dropFirst(2))
        return stride(from: 0, to: body.count - body.count % 64, by: 64).map { String(body[$0..<$0 + 64]) }
    }
}

extension AztecUnderway {
    @MainActor private static var asked: [UInt64: Date] = [:]

    /// Looks for every move still written down and not found, and keeps what
    /// it finds as a deposit. Asked only through `AztecArrivals.settle()`.
    @MainActor
    static func find() async {
        let store = AztecAccountStore.shared
        for move in store.snapshot.underway ?? [] {
            // Its own sender is still reading it: a moment's grace, then at
            // most every quarter minute.
            guard Date().timeIntervalSince(move.at) > 20,
                  Date().timeIntervalSince(asked[move.nonce] ?? .distantPast) > 15 else { continue }
            asked[move.nonce] = .now
            if let tx = move.transaction,
               let receipt = try? await YourAccountChain.rpc(YourAccountOp.ethereum, "eth_getTransactionReceipt", [tx]) as? [String: Any] {
                if (receipt["status"] as? String) == "0x0" { store.dropUnderway(move.nonce); continue }
                if keep(move, log: move.mine(in: receipt["logs"] as? [[String: Any]] ?? []), transaction: tx) { continue }
            }
            await read(move)
        }
    }

    @MainActor
    private static func read(_ move: AztecUnderway) async {
        let net = YourAccountOp.ethereum, store = AztecAccountStore.shared
        guard let portal = move.portal,
              let hex = try? await YourAccountChain.rpc(net, "eth_blockNumber", [], verify: false) as? String,
              let head = UInt64(hex.dropFirst(2), radix: 16) else { return }
        var from = move.firstBlock(head: head)
        while from <= head {
            let to = min(from + span - 1, head)
            let ask: [String: Any] = ["address": portal, "topics": [move.topic],
                                      "fromBlock": "0x" + String(from, radix: 16), "toBlock": "0x" + String(to, radix: 16)]
            // Unread is not "not there": it stays written down.
            guard let logs = try? await YourAccountChain.rpc(net, "eth_getLogs", [ask], verify: false) as? [[String: Any]] else { return }
            if let log = move.mine(in: logs), let tx = log["transactionHash"] as? String, keep(move, log: log, transaction: tx) { return }
            // The newest blocks can still change: they are read again.
            if to + 64 < head { store.underwayRead(move.nonce, to: to) }
            from = to + 1
        }
        if Date().timeIntervalSince(move.at) > letGo {
            NSLog("aztecEngine| underway | never sent, let go | %@", move.symbol ?? "gas")
            store.dropUnderway(move.nonce)
        }
    }

    /// The deposit an event names, kept as the move would have kept it.
    @MainActor
    private static func keep(_ move: AztecUnderway, log: [String: Any]?, transaction: String) -> Bool {
        guard let log, let portal = move.portal else { return false }
        let receipt: [String: Any] = ["logs": [log]]
        if let symbol = move.symbol {
            guard let m = ShieldBridge.message(in: receipt, portal: portal) else { return false }
            AztecAccountStore.shared.addShield(.init(nonce: move.nonce, symbol: symbol, amountUnits: m.amount, transaction: transaction,
                                                     messageHash: m.key, leafIndex: m.index, claimed: false, at: move.at))
        } else {
            guard let m = AztecGas.message(in: receipt) else { return false }
            AztecAccountStore.shared.addGas(.init(nonce: move.nonce, amountUnits: move.units, transaction: transaction,
                                                  messageHash: m.key, leafIndex: m.index, claimed: false, at: move.at, kind: move.gasKind))
        }
        privateLog("aztecEngine| underway | found | %@ | %@", move.symbol ?? "gas", transaction)
        return true
    }
}
