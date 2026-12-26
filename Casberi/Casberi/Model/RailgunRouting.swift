import Foundation

/// **WHICH PRIVATE POCKET A TOKEN GOES TO, AND HOW MUCH MOVES (
/// items 1 and 2).** Foundation-only, so `railgun-selftest.sh`
/// compiles it whole and unmodified.
///
/// - **The person picks (2026-11-27, user: "now that we added privacy
///   providers user should be able to have the choice"; was "routing is by
///   token").** On Ethereum Railgun takes every token, ETH (wrapped
///   to WETH by its relay adapter) and USDC included; Privacy Pools still
///   takes ETH and USDC, so for those both are offered. Off Ethereum,
///   nothing goes to Railgun.
/// - **The same $10 floor** as Privacy Pools: any typed amount moves in
///   at $10 worth or more at the price Casberi reads. A token with
///   no price has no floor to measure, so it is not offered in. Taking back
///   has no floor.
enum RailgunRouting {
    /// Ethereum's USDC, the one dollar Privacy Pools holds there.
    static let ethereumUSDC = "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48"
    static let ethereumChainID = 1
    static let floorUSD: Double = 10

    /// Native ETH, as the Railgun engine names it.
    static let eth = "0xeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"

    static func goesToRailgun(symbol: String, contract: String?, chainId: Int) -> Bool {
        guard chainId == ethereumChainID else { return false }
        if contract == nil || contract?.isEmpty == true { return symbol.uppercased() == "ETH" }
        return true
    }

    /// Whether `units` of a token is worth `floorUSD` or more at `price`.
    /// A token with no price has no floor to measure: never.
    static func meetsFloor(units: String, decimals: Int, price: Double?, floorUSD: Double) -> Bool {
        guard let price, price > 0, let held = Decimal(string: units), held > 0 else { return false }
        let whole = NSDecimalNumber(decimal: held / pow(Decimal(10), decimals)).doubleValue
        return whole * price >= floorUSD * 0.999_999
    }

    /// The smallest 1, 2 or 5 times a power of ten at or above `x`.
    static func nice(_ x: Double) -> Double {
        guard x > 0 else { return 0 }
        let p = pow(10, floor(log10(x)))
        for m in [1.0, 2.0, 5.0, 10.0] where m * p >= x * 0.999_999 { return m * p }
        return 10 * p
    }

    // MARK: - Broadcasters

    /// A relay's socket: `wss` to a declared domain or a host under it (Waku's
    /// peer exchange names the operator's other relays, `seed-a`,
    /// `support-1`…), on its Waku port (8000) or 443, and nothing else — no
    /// user, no other scheme, no lookalike domain.
    static func allowsSocket(_ url: URL, declared: [String]) -> Bool {
        guard url.scheme == "wss", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443 || url.port == 8000,
              let host = url.host?.lowercased(), !host.isEmpty else { return false }
        return declared.contains { d in
            let d = d.lowercased()
            return host == d || host.hasSuffix("." + d)
        }
    }

    /// Which token pays the broadcaster: the token being sent if a
    /// broadcaster takes it, else the first taken token the wallet can spend
    /// any of, in the broadcasters' own order. Nil when the wallet holds none:
    /// the send cannot pay its way (Move offers a little ETH for fees).
    /// The tokens Railgun's broadcasters take their fee in: WETH and USDC.
    static let feeTokens = ["0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2", ethereumUSDC]

    /// **A BROADCASTER'S FEE HAS A CEILING (security review 2026-12-18).**
    /// The broadcaster names its fee, and the proof pays it from your private
    /// balance: one asking for far more than a send's gas could take it. No
    /// Ethereum send comes near these (about 1.5M gas: 0.05 ETH is over 30
    /// gwei); one past them is refused, not paid. In base units, as the
    /// quote's fee is: wei for WETH, millionths for USDC.
    static func feeCeiling(_ feeToken: String) -> Decimal? {
        switch feeToken.lowercased() {
        case feeTokens[0]: return Decimal(string: "50000000000000000") // 0.05 WETH
        case ethereumUSDC: return 150_000_000 // 150 USDC
        default: return nil
        }
    }

    /// **ONE WAIT, NOT TWO (2026-12-11, owner).** Whether moving `token` in
    /// should bring about $10 of ETH for fees in the same operation: the
    /// token is not one a broadcaster takes (nor ETH, which arrives as WETH),
    /// and Railgun holds none of either, pending included. Otherwise the
    /// first send from it waits an hour for the shield, then says "add ETH",
    /// then waits another hour.
    static func addsFees(movingIn token: String, held: [String]) -> Bool {
        let t = token.lowercased()
        guard t != eth, !feeTokens.contains(t) else { return false }
        return !held.contains { feeTokens.contains($0.lowercased()) }
    }

    static func feeToken(sending token: String, taken: [String], spendable: [String: Decimal]) -> String? {
        let has = { (t: String) in (spendable[t.lowercased()] ?? 0) > 0 }
        if let same = taken.first(where: { $0.lowercased() == token.lowercased() }), has(same) { return same }
        return taken.first(where: has)
    }

    /// Whether the wallet covers the send and its fee: in one token, both;
    /// in two, each its own.
    static func covers(amount: Decimal, of token: String, fee: Decimal, in feeToken: String,
                       spendable: [String: Decimal]) -> Bool {
        let a = spendable[token.lowercased()] ?? 0
        if token.lowercased() == feeToken.lowercased() { return amount + fee <= a }
        return amount <= a && fee <= (spendable[feeToken.lowercased()] ?? 0)
    }
}

/// What a failure of Railgun's engine means for the move that met it. Pure,
/// so `scripts/railgun-selftest.sh` holds it.
enum RailgunTrouble: Equatable {
    /// Tor never connected.
    case noTor
    /// Its page was ended, or never loaded: iOS reclaims the memory.
    case stopped
    /// The node, the indexer or the screening node gave no answer in time.
    case noAnswer
    /// The engine answered, with an error of its own.
    case refused

    /// Errors asking again cannot change, and a broadcast's, which may
    /// already be out: never run twice.
    static let settled: Set<String> = ["NotForSafe", "NotPrivateAddress", "NotReturnable", "NotRailgun", "NoMethod",
                                       "BroadcastRefused", "BroadcastUnconfirmed"]

    /// Whether everything before the send may be run once more.
    static func passes(name: String) -> Bool { !settled.contains(name) }

    /// The error's name when the page ended under `method`. A broadcast in
    /// flight may have reached its broadcaster, so that one is unconfirmed,
    /// never "nothing was sent".
    static func ended(under method: String) -> String {
        method.hasPrefix("broadcast") && method != "broadcasters" ? "BroadcastUnconfirmed" : "PageEnded"
    }

    static func of(name: String, message: String) -> RailgunTrouble {
        switch name {
        case "NoTor": return .noTor
        case "PageEnded", "Stopped", "NotReady", "BadReply": return .stopped
        default: break
        }
        let said = message.lowercased()
        let silent = ["failed to fetch", "timed out", "timeout", "block number from", "no answer from", "network error",
                      "could not download", "no indexer record"]
        return silent.contains(where: said.contains) ? .noAnswer : .refused
    }

    /// A gateway's error is a server between answers: asked again, never
    /// handed to the SDK, which drops the whole sync over one.
    static func passes(status: Int) -> Bool { [502, 503, 504].contains(status) }

    /// **A SMALL READ GIVES UP ON A DEAD CIRCUIT SOONER THAN THE SDK GIVES UP
    /// ON US.** Opening the wallet asks the node its block, and Railgun's
    /// SDK waits 60 s for it. A request here held one circuit 120 s before it
    /// tried another, so a single stalled circuit failed the open, and the
    /// send with it. These answers take 1 to 9 s through Tor: 20 s a circuit
    /// leaves time for a second. Logs, estimates and files keep the long wait.
    static let smallReadWait: TimeInterval = 20
    /// The indexer's pages, 14 MB, start within seconds: a circuit silent
    /// for 45 s is dead (one held a sync 120 s, met on the simulator).
    static let indexerWait: TimeInterval = 45
    static func wait(methods: [String], path: String = "") -> TimeInterval? {
        if path.hasSuffix("/graphql") { return indexerWait }
        let small: Set<String> = ["eth_blockNumber", "eth_chainId", "net_version", "eth_call", "eth_gasPrice",
                                  "eth_feeHistory", "eth_maxPriorityFeePerGas", "eth_getBlockByNumber"]
        return !methods.isEmpty && methods.allSatisfy(small.contains) ? smallReadWait : nil
    }
}
