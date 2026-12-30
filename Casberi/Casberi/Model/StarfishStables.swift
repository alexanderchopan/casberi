import Foundation

/// **A STABLECOIN INTO STARFISH, AS DAI (owner, 2026-12-21: "Build it").**
/// Starfish holds DAI and no other dollar, so USDC, USDT, USDe, USDS and BOLD
/// are swapped to DAI on the way in, as Tacit's own page does. Tacit's zap
/// takes a token signature; your account is a Safe, so the same steps are
/// calls in its one operation instead: approve exactly what you typed, swap
/// it with a floor, approve exactly the deposit, deposit. Any call that fails
/// undoes them all, and the whole is run against Ethereum before Face ID.
///
/// The deposit is proved for a fixed amount, so it is the swap's floor. What
/// the swap pays above it stays in your account.
///
/// TAC you hold goes in by the same last two calls, as itself: Tacit's own page
/// asks a token signature for it, which a Safe can't give.
///
/// Foundation only: `scripts/starfish-stables-selftest.sh` runs these calls.
enum StarfishStables {
    struct Pay: Equatable, Hashable, Sendable, Identifiable {
        let symbol: String
        let contract: String
        let decimals: Int
        fileprivate let hops: [Hop]
        /// What Starfish holds it as: its asset there, DAI but for TAC.
        fileprivate(set) var asset = 3
        var enters: String { asset == 2 ? "TAC" : "DAI" }
        fileprivate var entersAs: String { asset == 2 ? StarfishStables.tac : StarfishStables.dai }
        var id: String { symbol }
        /// Your own DAI or TAC goes in as it is.
        var swaps: Bool { !hops.isEmpty }
    }

    /// One swap: a Curve pool's coins `i` to `j`, or Sky's converter, which
    /// turns USDS into DAI one for one.
    fileprivate enum Hop: Equatable, Hashable, Sendable {
        case curve(pool: String, i: Int, j: Int, from: String)
        case sky
    }

    struct Call: Equatable, Sendable { let to: String; let data: String }

    static let dai = "0x6b175474e89094c44da98b954eedeac495271d0f"
    static let tac = "0xa1313eb9f3a445606d9583bcac3ebeb56a858279"
    static let usdc = "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48"
    static let usdt = "0xdac17f958d2ee523a2206206994597c13d831ec7"
    static let usds = "0xdc035d45d973e3ec169d2276ddab16f1e407384f"
    static let usde = "0x4c9edd5852cd905f086c759e8383e09bff1e68b3"
    static let bold = "0x6440f144b7e50d6a8439336510312d2f54beb01d"
    /// The pools Tacit's zaps use (`starfish-v2-wallet.js`, STABLE_OUT).
    static let threePool = "0xbebc44782c7db0a1a60cb6fe97d0b483032ff1c7"
    static let usdePool = "0xf36a4ba50c603204c3fc6d2da8b78a7b69cbc67d"
    static let boldPool = "0xefc6516323fbd28e80b85a497b65a86243a54b3e"
    /// Sky's own USDS and DAI converter.
    static let skyConverter = "0x3225737a9bbb6473cb4a45b7244aca2befdb276a"

    static let all: [Pay] = [
        Pay(symbol: "USDC", contract: usdc, decimals: 6, hops: [.curve(pool: threePool, i: 1, j: 0, from: usdc)]),
        Pay(symbol: "USDT", contract: usdt, decimals: 6, hops: [.curve(pool: threePool, i: 2, j: 0, from: usdt)]),
        Pay(symbol: "DAI", contract: dai, decimals: 18, hops: []),
        Pay(symbol: "USDS", contract: usds, decimals: 18, hops: [.sky]),
        Pay(symbol: "USDe", contract: usde, decimals: 18, hops: [.curve(pool: usdePool, i: 0, j: 1, from: usde)]),
        Pay(symbol: "BOLD", contract: bold, decimals: 18, hops: [.curve(pool: boldPool, i: 0, j: 1, from: bold),
                                                                 .curve(pool: threePool, i: 1, j: 0, from: usdc)]),
    ]
    /// TAC of yours, apart from the stablecoins: `pay` never answers for it.
    static let ownTAC: Pay = Pay(symbol: "TAC", contract: tac, decimals: 18, hops: [], asset: 2)
    /// Everything an account can pay with, but ETH.
    static let own: [Pay] = all + [ownTAC]
    static func pay(_ symbol: String) -> Pay? { all.first { $0.symbol.uppercased() == symbol.uppercased() } }

    /// How far a pool may move between the quote and the block, a hop.
    static let slipBps: UInt128 = 15
    /// A pool paying under 98 cents a dollar is too thin, or its price is
    /// not true: nothing is offered.
    static let leastBps: UInt128 = 9_800

    struct Plan: Equatable, Sendable {
        let pay: Pay
        /// What leaves your account, in the token's base units.
        let raw: UInt128
        /// Each hop's floor, the last in DAI.
        let floors: [UInt128]
        /// What the pools quoted, in DAI's base units.
        let quoted: UInt128
        /// The deposit in Starfish's units, 1e-8 of a DAI or a TAC.
        let units: UInt64
        /// What the swap should pay above the deposit, back to your account.
        var change: Double { Double(quoted - UInt128(units) * StarfishStables.unit) / 1e18 }
    }
    fileprivate static let unit: UInt128 = 10_000_000_000

    enum Stop: Error, Equatable { case thin, small, unread }

    /// What you typed, in base units, never above it: Starfish counts eight
    /// places, and a six-place dollar its own six.
    static func raw(_ typed: Double, _ pay: Pay) -> UInt128? {
        let places = min(pay.decimals, 8)
        guard typed > 0, typed.isFinite, let v = UInt64(exactly: (typed * pow(10, Double(places)) + 1e-3).rounded(.down)), v > 0 else { return nil }
        return UInt128(v) * ten(pay.decimals - places)
    }

    /// Prices each hop by `read` (an `eth_call`: contract, data, answer) and
    /// sets the floors. Each hop is sized to the floor before it.
    static func plan(_ pay: Pay, raw: UInt128, read: (String, String) async throws -> String) async throws -> Plan {
        var amount = raw, floors: [UInt128] = [], quoted = raw
        for hop in pay.hops {
            switch hop {
            case .sky:
                quoted = amount
                floors.append(amount)
            case .curve(let pool, let i, let j, _):
                guard let out = word(try await read(pool, "0x5e0d443f" + hex(UInt128(i)) + hex(UInt128(j)) + hex(amount))), out > 0 else { throw Stop.unread }
                quoted = out
                amount = out * (10_000 - slipBps) / 10_000
                floors.append(amount)
            }
        }
        let paid = raw * ten(18 - pay.decimals)
        guard quoted * 10_000 >= paid * leastBps else { throw Stop.thin }
        guard let units = UInt64(exactly: amount / unit), units > 0 else { throw Stop.small }
        return Plan(pay: pay, raw: raw, floors: floors, quoted: quoted, units: units)
    }

    /// The operation, whole: the swap, the approval for exactly the deposit,
    /// and the deposit Tacit's wallet proved. `account` is who USDS pays.
    static func calls(_ plan: Plan, account: String, deposit: Call) -> [Call] {
        var out: [Call] = [], amount = plan.raw
        for (hop, floor) in zip(plan.pay.hops, plan.floors) {
            switch hop {
            case .sky:
                out += approve(usds, skyConverter, amount)
                out.append(Call(to: skyConverter, data: "0x68f30150" + address(account) + hex(amount)))
            case .curve(let pool, let i, let j, let from):
                out += approve(from, pool, amount)
                out.append(Call(to: pool, data: "0x3df02124" + hex(UInt128(i)) + hex(UInt128(j)) + hex(amount) + hex(floor)))
            }
            amount = floor
        }
        out += approve(plan.pay.entersAs, deposit.to, UInt128(plan.units) * unit)
        out.append(deposit)
        return out
    }

    /// The question that asks Starfish which token its TAC is
    /// (`tokenOf(2)`): Tacit can move the chain to a new one, and yours would
    /// then be refused.
    static let askTAC = "0xbae667bc" + String(repeating: "0", count: 63) + "2"
    static func isTAC(_ answer: String) -> Bool { answer.lowercased() == "0x" + address(tac) }

    /// Whether a deposit Tacit's wallet wrote is the one planned: its token, this
    /// amount, refunded to this account. (asset, shares, amount, body, refund;
    /// the amount in Starfish's own units.)
    static func matches(_ data: String, plan: Plan, account: String) -> Bool {
        let d = data.lowercased()
        guard d.count == 10 + 64 * 5, d.hasPrefix("0xc86a63b1") else { return false }
        func at(_ n: Int) -> Substring { d.dropFirst(10 + 64 * n).prefix(64) }
        return at(0) == hex(UInt128(plan.pay.asset)) && at(2) == hex(UInt128(plan.units)) && at(4) == address(account)
    }

    /// USDT refuses to change an approval that is not zero: zero first.
    private static func approve(_ token: String, _ spender: String, _ amount: UInt128) -> [Call] {
        let set = { (v: UInt128) in Call(to: token, data: "0x095ea7b3" + address(spender) + hex(v)) }
        return token == usdt ? [set(0), set(amount)] : [set(amount)]
    }

    private static func ten(_ n: Int) -> UInt128 { (0..<n).reduce(1) { v, _ in v * 10 } }
    private static func hex(_ v: UInt128) -> String {
        let s = String(v, radix: 16)
        return String(repeating: "0", count: 64 - s.count) + s
    }
    private static func address(_ a: String) -> String {
        String(repeating: "0", count: 24) + a.lowercased().dropFirst(2)
    }
    private static func word(_ answer: String) -> UInt128? {
        let s = answer.dropFirst(2)
        guard answer.hasPrefix("0x"), s.count >= 64 else { return nil }
        return UInt128(s.prefix(64), radix: 16)
    }
}
