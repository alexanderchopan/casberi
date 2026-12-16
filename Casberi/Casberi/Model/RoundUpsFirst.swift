import Foundation

/// **ROUND-UPS' FIRST MOVE (2026-12-15, user: "is there a way to fix that
/// beyond just a statement").** Round-ups is on for every new account, and
/// its move is a deposit a bridge pays (prd §1574), which Privacy Pools takes
/// only from an account already registered on Ethereum. Registering is the
/// account's own transaction there, so a new account's Round-ups reached its
/// target and stayed, until a private deposit was made by hand.
///
/// Now the first move has two halves. The send that reaches the target takes
/// Round-ups out of Aave and Across pays it, as plain USDC, to the account's
/// own address on Ethereum. Once it is there, one Face ID registers the
/// account and makes the deposit in one transaction
/// (`PrivateOnEthereum.deposit`). Every later move is §1574's.
///
/// **It waits for enough to pay its own way.** The pool's smallest deposit
/// must be left after Across's fee and Ethereum's, which comes out of the
/// same USDC where the account has no ETH there. So the first target is a
/// little over $10, a whole dollar, read live; while Ethereum is dear
/// (`dearest`) it does not move at all and keeps earning.
///
/// Pure (Foundation only): `round-ups-pot-selftest.sh` compiles it whole.
enum RoundUpsFirst {
    /// Gas to hold back for: the account's contract, the registration, the
    /// approvals and the deposit (the calls alone measured 1.4M,
    /// `mainnet-sim.json`), at the limits an operation is priced by.
    static let gasUnits = 4_000_000
    /// Across's fee for a plain transfer, with room ($0.017 on $11 measured
    /// 2026-12-15).
    static let bridgeRoom = "100000"
    /// The most Ethereum's fee may be of what moves, in percent.
    static let dearest = 15

    /// What Ethereum's fee could take, in USDC units, a tenth over for the
    /// paymaster's own rate. nil for a price that does not read.
    static func reserve(maxFeePerGas: UInt64, ethPrice: Double) -> String? {
        guard maxFeePerGas > 0, ethPrice.isFinite, ethPrice > 0 else { return nil }
        let usd = Decimal(gasUnits) * Decimal(maxFeePerGas) / Decimal(sign: .plus, exponent: 18, significand: 1) * Decimal(ethPrice)
        var units = usd * 1_100_000, up = Decimal()
        NSDecimalRound(&up, &units, 0, .up)
        return RoundUpsPot.digits(up)
    }

    /// What Round-ups must hold for the first move: the pool's minimum, both
    /// fees, up to the next whole dollar. nil while anything is unread, or
    /// while the fee is more than `dearest` percent of it.
    static func target(poolMinimum: String?, reserve: String?) -> String? {
        guard let floor = poolMinimum.flatMap({ Decimal(string: $0) }), floor > 0,
              let fee = reserve.flatMap({ Decimal(string: $0) }), let room = Decimal(string: bridgeRoom) else { return nil }
        var dollars = (floor + fee + room) / 1_000_000, up = Decimal()
        NSDecimalRound(&up, &dollars, 0, .up)
        let total = up * 1_000_000
        guard fee * 100 <= total * Decimal(dearest) else { return nil }
        return RoundUpsPot.digits(total)
    }

    /// Round-ups between the two halves: what left Base, what Across pays on
    /// Ethereum, and whether it has been seen there.
    struct Crossing: Codable, Equatable, Sendable {
        let account: String
        /// What the SpokePool took on Base: what a refund gives back.
        let input: String
        /// What arrives on Ethereum, exactly.
        let output: String
        let at: Date
        var arrived = false
        /// The second half was sent and not yet seen to land.
        var sent: Date? = nil

        /// Not offered again while that one may still land.
        func inFlight(_ now: Date) -> Bool { sent.map { now.timeIntervalSince($0) < 900 } ?? false }
    }

    enum Stand: Equatable { case coming, ready, gaveBack, gone }

    /// Where a crossing stands by the USDC the account holds on Ethereum.
    /// Not there after Across's last fill deadline, it was refunded on Base;
    /// seen there and then gone, it was spent: by the second half when that
    /// was `sent`, else by you, and is nobody's to finish.
    static func stand(_ c: Crossing, held: String, now: Date) -> Stand {
        let there = (Decimal(string: held) ?? 0) >= (Decimal(string: c.output) ?? .greatestFiniteMagnitude)
        if there { return .ready }
        if c.arrived { return .gone }
        return RoundUpsPot.mayHeal(carriedAt: c.at, now: now) ? .gaveBack : .coming
    }

    /// What the second half deposits: what crossed, less the fee where the
    /// account's other USDC there does not cover it. nil under the pool's
    /// minimum: it waits for Ethereum to be cheaper.
    static func budget(_ c: Crossing, held: String, reserve: String, poolMinimum: String?) -> String? {
        guard let h = Decimal(string: held), let o = Decimal(string: c.output), let fee = Decimal(string: reserve),
              let floor = poolMinimum.flatMap({ Decimal(string: $0) }), floor > 0 else { return nil }
        let b = min(o, h - fee)
        return b >= floor ? RoundUpsPot.digits(b) : nil
    }
}
