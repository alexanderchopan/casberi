import Foundation

/// How long a page waits before it asks again: as it says, but a rehearsal's
/// answers are ready at once (`MoneyRehearsal`).
func followWait(_ seconds: Double) -> Duration {
    .seconds(followRehearsed ? min(seconds, 2) : seconds)
}

/// Whether a rehearsal answers for the private places: never in a build anyone has.
nonisolated var followRehearsed: Bool {
    #if DEBUG && targetEnvironment(simulator)
    MoneyRehearsal.isOn
    #else
    false
    #endif
}

#if DEBUG && targetEnvironment(simulator)
/// **THE PRIVATE PLACES, REHEARSED.** `-moneyRehearse YES` beside `-moneyForks YES`:
/// this answers for Tacit's engine, its leader and its relay, so every
/// page of theirs can be filled, held and followed to its landing on a
/// simulator, where no co-signer can sign. The pages, the model, the rows and
/// the notices are the app's own. It proves nothing about Tacit: no proof is
/// made, nothing reaches its servers, and your account sends nothing.
/// `scripts/money-forks-check.sh` runs it.
@MainActor
final class MoneyRehearsal {
    static let shared = MoneyRehearsal()
    /// Only while the networks are this Mac's own copies.
    nonisolated static let isOn = YourAccountOp.pretending && UserDefaults.standard.bool(forKey: "moneyRehearse")
    /// The key of nobody: a real co-signer is never asked.
    nonisolated static let root = [UInt8](repeating: 0x5a, count: 32)
    private static let stuck = "local:rehearsal"
    static let other = "tacit2:" + String(repeating: "ab", count: 32)

    private var count = 0
    private var last = ""
    private var posted: [String: Date] = [:]
    private var units: Double = 0
    private var asset = 1
    private var own = false
    private var owner = ""
    private var escrow = ""
    private var out: (relayAt: Date?, on: Bool) = (nil, false)
    private var swapped: Date?
    private var paid: Set<String> = []
    private var slot = 4, handed = 0, owedAsks = 0
    private var wei = Decimal(0)
    private var lastValue = "0x0"
    private static let inbox = "0x" + String(repeating: "c1", count: 20)
    private static let farm = "0x" + String(repeating: "f4", count: 32)
    /// The app's own prices, so a fair quote reads as fair on its pages.
    private var price: [Int: Double] {
        let kept = [1: 2044.0, 2: 0.78, 3: 1, 4: 2500]
        return kept.merging(TacitStarfish.assets.compactMap { s, a in TacitStarfish.price(s).map { (a, $0) } }) { $1 }
    }

    /// An account that holds some of each, and two saved payees.
    func begin() async {
        TacitAccount.shared.sample("tac")
        AddressBook.shared.setName("Rehearsal", for: Self.other)
        AddressBook.shared.setName("Rehearsal name", for: "rehearsal.wei", networks: ["starfish"])
        AddressBook.shared.setName("Rehearsal Aztec", for: Self.aztecAddress)
        AddressBook.shared.setName("Rehearsal Railgun", for: Self.railgunAddress("p"))
        if let account = try? PrivateRootKey.ensure() {
            try? await PrivacyEngine.exclusive {
                PrivateMoneyStore.shared.reconcile(try await PrivacyEngine.shared.discover(), root: account, network: .ethereum)
            }
        }
        guard let me = YourAccountFacts.coSigners.first else { NSLog("moneyRehearsal| no co-signer"); return }
        AddressBook.shared.setName("Rehearsal Tacit", for: "tc1" + String(repeating: "5a", count: 64))
        UserDefaults.standard.set(true, forKey: "tacit.signsAlike.v1." + me.lowercased())
        await TacitStarfish.shared.read(coSigner: me)
        // One the leader never took, its proof kept: sent through Ethereum.
        if !TacitStarfish.shared.moves.contains(where: { $0.id == Self.stuck }),
           StarfishSpends.keep("0x" + String(repeating: "5a", count: 100), id: Self.stuck) {
            TacitStarfish.shared.add(.init(id: Self.stuck, kind: .takeOut, symbol: "wstETH", amount: 0.001, at: .now.addingTimeInterval(-600), fee: 0.0001, silent: true))
        }
        await TacitAccount.shared.readDefiAndFarms(coSigner: me)
        NSLog("moneyRehearsal| ready | %d tokens", TacitStarfish.shared.held.count)
    }

    func answer<P: Encodable, V: Decodable>(_ method: TacitEngineWire.Method, _ params: P, as type: V.Type) throws -> V {
        let p = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(params))) as? [String: Any] ?? [:]
        let reply = try reply(method, p)
        NSLog("moneyRehearsal| asked | %@", method.rawValue)
        return try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: reply))
    }

    private func next() -> String { count += 1; last = "0x" + String(format: "%064x", 0x5a00 + count); posted[last] = .now; return last }
    private func hex(_ v: Double, _ decimals: Int) -> String {
        hex(Decimal(v) * pow(Decimal(10), decimals))
    }
    /// Exact: a figure the page checks to the wei can't pass through a Double.
    private func hex(_ units: Decimal) -> String {
        var raw = units, whole = Decimal(), digits = ""
        NSDecimalRound(&whole, &raw, 0, .down)
        while whole > 0 {
            var part = whole / 16, q = Decimal()
            NSDecimalRound(&q, &part, 0, .down)
            digits = String(NSDecimalNumber(decimal: whole - q * 16).intValue, radix: 16) + digits
            whole = q
        }
        return "0x" + (digits.isEmpty ? "0" : digits)
    }
    private func u(_ v: Double) -> String { hex(v, 8) }
    private func w(_ v: Double) -> String { hex(v, 18) }
    /// A quarter of a dollar of each, near what a move costs.
    private func fee(_ a: Int) -> Double { 0.25 / (price[a] ?? 1) }
    private func number(_ any: Any?) -> Double {
        guard let s = any as? String else { return 0 }
        return Double(s.hasPrefix("0x") ? UInt64(s.dropFirst(2), radix: 16) ?? 0 : UInt64(s) ?? 0) / 1e8
    }
    private func box(_ a: Int) -> String { "0x" + String(repeating: "b0", count: 19) + String(format: "%02x", a) }
    private func word(_ v: UInt64) -> String { String(format: "%064llx", v) }
    private func word32(_ n: UInt64) -> String { "0x" + word(n) }
    private func weiHex(_ any: Any?) -> String {
        lastValue = w(NSDecimalNumber(decimal: (Decimal(string: any as? String ?? "0") ?? 0) / pow(Decimal(10), 18)).doubleValue)
        return lastValue
    }

    /// What Tacit's contracts would answer for a co-signer that holds TAC:
    /// its nonce, its balance, the deposit's inbox, and what it is owed.
    func ethCall(_ data: String) -> String {
        if data.hasPrefix("0x7ecebe00") { return word32(0) }
        if data.hasPrefix("0x70a08231") { return "0x" + String(repeating: "0", count: 64 - (w(100).count - 2)) + w(100).dropFirst(2) }
        // Owed once the send lands, then paid out by the leader.
        if data.hasPrefix("0x" + Keccak256.hexString(Array(Keccak256.hash(Array("inbox(uint256,uint256,bytes32,bytes32,bytes32,bytes32)".utf8)).prefix(4)))) {
            return "0x" + String(repeating: "0", count: 24) + Self.inbox.dropFirst(2)
        }
        owedAsks += 1
        return word32(owedAsks == 2 ? 1 : 0)
    }

    private var reclaim: [String: Any] { ["asset": String(asset), "shares": "1", "amount": "1", "body": "0x01", "refund": owner] }

    private func reply(_ method: TacitEngineWire.Method, _ p: [String: Any]) throws -> [String: Any] {
        switch method {
        case .starfishRead:
            return ["held": [["symbol": "ETH", "units": u(0.5)], ["symbol": "TAC", "units": u(100)],
                             ["symbol": "DAI", "units": u(50)], ["symbol": "wstETH", "units": u(0.1)]], "ms": 5]
        case .starfishAddress: return ["address": Self.other, "short": "tacit2:abab"]
        case .starfishHeldDeposits: return ["held": [Any]()]
        case .starfishTerms:
            return ["seconds": 300, "assets": (1...4).map { a in
                ["asset": a, "room": u(100_000), "fee": u(fee(a)), "spendFee": u(fee(a))] as [String: Any] }]
        case .shieldStatus:
            let id = p["id"] as? String ?? ""
            let in5 = posted[id].map { Date.now.timeIntervalSince($0) > 5 } ?? false
            return ["ok": true, "http": 200, "status": in5 ? "landed" : "queued"]

        case .starfishDepositStart:
            asset = p["asset"] as? Int ?? 1; own = p["own"] as? Bool ?? false; owner = p["owner"] as? String ?? ""
            units = number(p["units"])
            var q: [String: Any] = ["amount": p["units"] as? String ?? "0x0", "fee": u(asset == 1 ? units * 0.3 : fee(asset))]
            if asset != 1, !own { q["payMax"] = w(units * (price[asset] ?? 1) / (price[1] ?? 2044) * 1.02 + 0.0002) }
            return q
        case .starfishDepositGo:
            let id = next(), raw = UInt64((units * 1e8).rounded())
            let data = "0xc86a63b1" + word(UInt64(asset)) + word(1) + word(raw) + word(1) + String(repeating: "0", count: 24) + owner.lowercased().dropFirst(2)
            let to = asset == 1 || own ? TacitStarfish.landing : asset == 2 ? TacitStarfish.swapZapTAC : TacitStarfish.swapZap
            let value = own ? "0x0" : asset == 1 ? w(units) : w(units * (price[asset] ?? 1) / (price[1] ?? 2044))
            return ["to": to, "data": data, "value": value, "id": id, "reclaim": reclaim]
        case .starfishDepositSent, .starfishDepositCancel, .close: return [:]

        case .starfishExitStart:
            asset = p["asset"] as? Int ?? 1; units = number(p["units"])
            var q: [String: Any] = ["amount": u(units), "fee": u(fee(asset)), "arrives": u(units)]
            if p["gift"] as? Bool == true { q["gift"] = 900 + count }
            out.on = false
            if let o = p["out"] as? [String: Any] {
                let runs = 0.17 / (price[asset] ?? 1), gets = (units - runs) * (price[asset] ?? 1) * 0.998
                guard units > runs * 1.2 else { throw TacitEngineWire.Failure(name: "Small", message: "too little to swap") }
                escrow = "0x" + String(format: "%040x", 0xe500 + count)
                out = (nil, true)
                let d = o["decimals"] as? Int ?? 18
                q["gets"] = hex(gets, d); q["floor"] = hex(gets * 0.97, d); q["bounty"] = w(runs)
                q["escrow"] = escrow; q["deadline"] = Date.now.addingTimeInterval(7200).timeIntervalSince1970
            }
            return q
        case .starfishExitGo:
            if out.on { return ["id": "", "record": "{\"escrow\":\"\(escrow)\"}"] }
            return ["id": next(), "link": "https://tacit.finance/#rehearsal"]
        case .starfishExitPost: out.relayAt = .now; return ["id": next()]
        case .starfishExitSeen: return ["id": last]
        case .starfishOutState:
            let ran = out.relayAt.map { Date.now.timeIntervalSince($0) > 5 } ?? false
            return ran ? ["have": "0x0", "late": false, "relay": "ran"] : ["have": "0x0", "late": false]

        case .starfishGiftLink: return ["url": "https://tacit.finance/#rehearsal"]
        case .starfishGiftState: return ["have": u(0.9), "coming": "0x0"]
        case .starfishGiftBack: return ["id": next()]

        // An address already paid once, so its page opens on what to finish.
        case .starfishReceiveState, .starfishMoveState:
            let a = method == .starfishMoveState ? 2 : p["asset"] as? Int ?? 3, key = method.rawValue + String(a)
            let next: [String: Any] = ["n": 1, "address": box(a + 0x10)]
            let waiting: [[String: Any]] = paid.contains(key) ? [] : [["n": 0, "address": box(a), "held": w(4 / (price[a] ?? 1))]]
            return ["next": next, "waiting": waiting, "room": u(100_000), "tip": w(fee(a) * 0.4)]
        case .starfishMoveComplete: paid.insert(TacitEngineWire.Method.starfishMoveState.rawValue + "2"); return ["hash": next()]
        case .starfishReceiveFinish:
            asset = p["asset"] as? Int ?? 3
            paid.insert(TacitEngineWire.Method.starfishReceiveState.rawValue + String(asset))
            return ["id": next(), "reclaim": reclaim]
        case .starfishReceiveSend: return ["sent": true]
        case .starfishBox, .starfishReceiveBox: return ["held": "0x0", "ready": false]

        case .starfishForceCall:
            let spend = (p["payload"] as? String ?? "").replacingOccurrences(of: "0x", with: "")
            return ["to": TacitStarfish.landing, "data": "0x4965c9d5" + spend, "value": w(0.002), "network": w(0.0001)]

        case .starfishSwapQuote:
            let from = p["from"] as? Int ?? 3, to = p["to"] as? Int ?? 1, sold = number(p["units"])
            let gets = (sold * (price[from] ?? 1) - 0.1) / (price[to] ?? 1)
            return ["gets": w(gets), "floor": w(gets * 0.97), "thin": false, "small": gets <= 0, "bounty": w(0.1 / (price[from] ?? 1)),
                    "tip": w(fee(to) * 0.2), "tipBack": w(fee(from) * 0.2), "brings": true]
        case .starfishSwapStart:
            let n = max(p["next"] as? Int ?? 0, 0x5357_0000)
            escrow = "0x" + String(format: "%040x", 0x5a00 + n); swapped = nil
            return ["escrow": escrow, "n": n, "from": p["from"] ?? 3, "to": p["to"] ?? 1, "toBox": box(0x21), "fromBox": box(0x22),
                    "deadline": Date.now.addingTimeInterval(7200).timeIntervalSince1970, "amount": p["units"] ?? "0", "gets": "0x1", "record": escrow]
        case .starfishSwapGo: swapped = .now; return ["id": next(), "silent": false]
        case .starfishSwapAhead: return ["to": 3, "back": 2]
        case .starfishSwapState:
            let past = swapped.map { Date.now.timeIntervalSince($0) } ?? 0
            let stage = past > 25 ? "done" : past > 8 ? "arrived" : "waiting"
            var s: [String: Any] = ["stage": stage, "got": w(0.0022), "back": "0x0"]
            if stage == "done" { s["came"] = "to" }
            return s
        case .starfishSwapRecover: return ["swaps": [Any](), "boxes": [Any]()]
        // MARK: The Tide Pool
        case .tideRead:
            return ["held": [["slot": 4, "units": "0x1", "worth": w(0.01)]], "waiting": [Any](), "ms": 5]
        case .tideJoinStart:
            asset = 1; owner = p["owner"] as? String ?? ""; slot = p["slot"] as? Int ?? 4
            wei = Decimal(string: p["wei"] as? String ?? "0") ?? 0
            let eth = NSDecimalNumber(decimal: wei / pow(Decimal(10), 18)).doubleValue
            return ["units": "0x1", "worth": w(eth * 0.96), "wei": hex(wei)]
        case .tideJoinGo:
            return ["to": TacitTide.pool(slot)?.zap ?? "", "data": "0x" + String(repeating: "ab", count: 40), "value": hex(wei), "id": next(), "reclaim": reclaim]
        case .tideJoinSent, .tideCancel, .tideInboxCancel: return [:]
        case .tideLeaveStart:
            slot = p["slot"] as? Int ?? 4; handed = 0
            let until = Date.now.addingTimeInterval(7200).timeIntervalSince1970.rounded()
            let least = 0.0095
            return ["slot": slot, "box": box(0x31), "least": w(least), "about": w(0.0098), "units": "0x1", "deadline": until, "partial": false,
                    "terms": ["kind": 1, "recipient": p["owner"] ?? "", "minOut": "9500000000000000", "deadline": String(Int(until)), "salt": "1", "tip": "1", "settler": box(0x32)]]
        case .tideLeaveGo: return ["id": next()]
        case .tideExitHand: handed += 1; return ["state": handed > 1 ? "mined" : "taken"]
        case .tideExitState: return ["held": "0x0", "can": false, "to": box(0x31), "data": "0x"]

        // MARK: Tacit's first chain
        case .open: return ["address": "bp1qrehearsal", "networks": [Any]()]
        case .shieldQuote:
            units = number(p["units"])
            return ["fee": u(0.02), "arrives": u(units - 0.02), "cap": u(1000), "sweepFee": w(0.03)]
        case .shieldProve:
            units = number(p["units"])
            return ["inbox": Self.inbox, "back": word32(1), "index": 0, "deadline": Int(Date.now.addingTimeInterval(1800).timeIntervalSince1970),
                    "value": w(units + 0.03), "sweepFee": w(0.03), "fee": u(0.02), "shares": "0x1", "units": u(units), "proveMs": 5,
                    "deposit": ["shares": "0x1", "amount": u(units), "cx": word32(2), "cy": word32(3), "body": word32(4)]]
        case .shieldHand, .shieldOffer: return ["id": next(), "kept": "{}"]
        case .shieldAgain: return ["landed": true]
        case .outQuote, .payQuote: return ["fee": u(0.02), "holders": "0x0", "most": u(50)]
        case .outProve, .payProve: return ["proveMs": 5]
        case .outHand: owedAsks = 0; return ["id": next(), "kept": "{}"]
        case .swapQuote:
            return ["out": u(0.18), "tip": "0x1", "fee": "0x1", "value": p["wei"] as? String ?? "0", "over": false, "checked": true, "cost": 0.01]
                .merging(["value": weiHex(p["wei"])]) { $1 }
        case .swapStart, .farmJoinStart: return ["to": TacitFarmCheck.router, "data": "0x" + String(repeating: "ab", count: 40), "value": lastValue]
        case .swapSent, .swapStopped, .farmJoinSent, .farmJoinStopped: return [:]
        case .farmJoinQuote:
            return ["plan": true, "value": weiHex(p["wei"]), "shares": "0x64", "fee": "0x1", "over": false, "cost": 0.01, "off": 0.0, "checked": true]
        case .farmJoinStatus: return ["step": "bonded", "done": ["hash": "0x1", "bond": "0x2"]]
        case .farmed:
            return ["positions": [["pair": "TAC/ETH", "lpAsset": Self.farm, "shares": "0x5f5e100", "pending": u(3.42)]], "ms": 5]
        case .farmQuote: return ["fee": u(0.0004), "ticker": "ETH", "decimals": 8]
        case .farmClaim: return ["claimed": u(3.42), "position": true, "tx": next()]
        case .farmRelease: return ["shares": "0x5f5e100", "position": true, "tx": next()]
        case .farmTakeOut:
            return ["out": [["ticker": "TAC", "value": u(12), "decimals": 8], ["ticker": "ETH", "value": u(0.005), "decimals": 8]], "found": true]
        default:
            // Nothing else is rehearsed, and nothing goes to Tacit instead.
            throw TacitEngineWire.Failure(name: "Stopped", message: "not rehearsed: \(method.rawValue)")
        }
    }

    // MARK: - Privacy Pools

    private func said<V: Decodable>(_ method: String, _ reply: [String: Any], as type: V.Type) throws -> V {
        NSLog("moneyRehearsal| asked | %@", method)
        return try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: reply))
    }
    private func dictionary<P: Encodable>(_ params: P) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(params))) as? [String: Any] ?? [:]
    }
    private func pool(_ token: Any?) -> PrivacyNetwork.YieldPool? {
        PrivacyNetwork.ethereum.yieldPool(for: token as? String ?? "")
    }
    private func whole(_ hex: Any?) -> Double { RelayFeeRule.units(hex as? String ?? "0") }

    /// Half an ETH and 50 USDC, approved.
    private var poolNotes: [[String: Any]] {
        PrivacyNetwork.ethereum.yield.filter { ["ETH", "USDC"].contains($0.symbol) }.enumerated().map { i, p in
            ["commitment": word32(UInt64(0xc0 + i)), "tokenId": p.share, "value": hex(p.native ? 0.5 : 50, p.shareDecimals),
             "status": "ACTIVE", "label": word32(UInt64(0xd0 + i))]
        }
    }

    func pools<P: Encodable, V: Decodable>(_ method: PrivacyEngineWire.Method, _ params: P, as type: V.Type) throws -> V {
        let p = dictionary(params)
        let reply: [String: Any]
        switch method {
        case .open: reply = ["viewingPublicKey": word32(7), "keysMs": 1, "sessionMs": 1]
        case .close: reply = [:]
        case .isRegistered: reply = ["registered": true, "ms": 1]
        case .discover:
            reply = ["notes": poolNotes, "balances": poolNotes.map { ["tokenId": $0["tokenId"]!, "value": $0["value"]!] }, "ms": 1]
        case .yieldEarned: reply = ["pools": [Any](), "ms": 1]
        case .labelHash: reply = ["labelHash": word32(8)]
        case .release: reply = ["released": 0]
        case .prepareWithdraw, .prepareTransfer:
            let to = pool(p["tokenId"]), amount = whole(p["amount"]) / pow(10, Double(to?.underlyingDecimals ?? 18))
            reply = ["handle": "rehearsal", "ms": 5, "proofs": [Any](),
                     "fee": ["feeAmount": hex(amount * 0.02, to?.shareDecimals ?? 18), "quotedUnderlyingOut": p["amount"] ?? "0x0"]]
        case .relay: reply = ["tx": next(), "ms": 5]
        case .quoteSwap, .prepareSwap:
            guard let from = pool(p["from"]), let to = pool(p["to"]) else { throw PrivacyEngineWire.Failure(name: "Stopped", message: "no such pool") }
            func usd(_ s: PrivacyNetwork.YieldPool) -> Double { s.native ? price[1] ?? 2044 : 1 }
            let asked = whole(p["amount"]) / pow(10, Double(from.underlyingDecimals)), sold = asked * 0.98
            let gets = sold * usd(from) / usd(to) * 0.997
            reply = ["shares": hex(asked, from.shareDecimals), "feeShares": hex(asked - sold, from.shareDecimals),
                     "sold": hex(sold, from.underlyingDecimals), "gets": hex(gets, to.underlyingDecimals), "marketGets": hex(gets, to.underlyingDecimals),
                     "handle": "rehearsal", "commitment": word32(0xc9), "label": word32(0xd9), "labelHash": word32(0xe9),
                     "share": to.share, "noteShares": hex(gets, to.shareDecimals), "ms": 5]
        default: throw PrivacyEngineWire.Failure(name: "Stopped", message: "not rehearsed: \(method.rawValue)")
        }
        return try said("pools " + method.rawValue, reply, as: type)
    }

    // MARK: - Railgun

    private static let railgunUSDC = "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48"
    static func railgunAddress(_ letter: String) -> String { "0zk1" + String(repeating: letter, count: 123) }

    func railgun<P: Encodable, V: Decodable>(_ method: RailgunEngineWire.Method, _ params: P, as type: V.Type) throws -> V {
        var p = dictionary(params)
        let held = [["token": RailgunPocket.weth, "amount": hex(0.5, 18), "spendable": hex(0.5, 18)],
                    ["token": Self.railgunUSDC, "amount": hex(50, 6), "spendable": hex(50, 6)]]
        let reply: [String: Any]
        switch method {
        case .open:
            reply = ["address": Self.railgunAddress("q"), "walletID": "rehearsal", "loaded": true, "generated": false, "keptLeaves": 1,
                     "headBlock": 1, "shieldFeeBps": "25", "unshieldFeeBps": "25", "relayAdapt": FreshTx.railgunRelayAdapt, "ms": 1]
        case .sync:
            reply = ["done": true, "trees": [Any](), "utxoRootsValid": true, "txidIndex": 1, "screeningIndex": 1, "txidRootValid": true,
                     "balances": held, "syncMs": 1, "ms": 1]
        case .balances: reply = ["balances": held]
        case .broadcasters:
            reply = ["tokens": [["token": RailgunPocket.weth, "feePerUnitGas": "0x1", "broadcasters": 3]], "ms": 1]
        case .quoteBroadcast, .quoteTransfer, .quoteSwap:
            p.merge(["fee": hex(0.0002, 18), "gasEstimate": "0x100000", "gasPrice": "0x5f5e100", "broadcaster": Self.railgunAddress("p"),
                     "expiration": Date.now.addingTimeInterval(600).timeIntervalSince1970 * 1000, "ms": 5]) { $1 }
            reply = p
        case .broadcastSend, .broadcastTransfer, .broadcastSwap: reply = ["txHash": next(), "proofMs": 5, "ms": 5]
        case .prepareUnshield:
            reply = ["tx": ["to": RailgunPocket.proxy, "data": FreshTx.railgunTransact + String(repeating: "ab", count: 40), "value": "0x0"],
                     "type": 2, "gasEstimate": "0x100000", "token": p["token"] ?? "", "amount": p["amount"] ?? "", "to": p["to"] ?? "",
                     "proofMs": 5, "ms": 5]
        default: throw RailgunEngineWire.Failure(name: "Stopped", message: "not rehearsed: \(method.rawValue)")
        }
        return try said("railgun " + method.rawValue, reply, as: type)
    }

    // MARK: - Aztec

    static let aztecAddress = "0x" + String(repeating: "2b", count: 32)

    func aztec(_ method: String) throws -> Any? {
        NSLog("moneyRehearsal| asked | aztec %@", method)
        switch method {
        case "account": return ["address": "0x" + String(repeating: "1a", count: 32)]
        case "holdings":
            return [["kind": "feeJuice", "address": "0x" + String(repeating: "05", count: 32), "name": "Fee Juice", "decimals": 18,
                     "private": "0", "public": "1000000000000000000000"] as [String: Any],
                    ["kind": "token", "address": "0x" + String(repeating: "3c", count: 32), "symbol": "USDC", "decimals": 6,
                     "private": "50000000", "public": "0"] as [String: Any]]
        case "warmSend": return [String: Any]()
        case "sendPrivately": return ["tx": next()]
        case "shieldExit": return ["tx": next(), "message": word32(9)]
        case "minFees": return ["l2": "1"]
        case "txGone": return ["gone": false]
        default: throw AztecGas.Failure(message: "not rehearsed: \(method)")
        }
    }
}
#endif
