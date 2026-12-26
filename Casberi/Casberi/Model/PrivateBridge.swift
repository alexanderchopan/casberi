import Foundation

/// **ROUND-UPS SAVED FROM BASE OR ROBINHOOD (user: "yes do phase
/// b").** A save with nothing on Ethereum: one operation on the network the
/// money is on approves its dollar to Across's SpokePool and deposits it with
/// a message; on Ethereum Across's MulticallHandler approves the ppUSDC
/// router, runs the deposit this phone proved, and pays what is left back to
/// the account.
///
/// - **The note is yours whoever pays.** The proof binds the note data, never
///   the sender (PoolVault), and ragequit pays the proof's owner — your
///   account — so Take it back works on a deposit the handler made.
/// - **A deposit that cannot run on Ethereum is refunded where it left.** The
///   message names no fallback recipient, so a failed call reverts the fill;
///   the deposit expires and Across refunds the account on its own network,
///   never strands USDC on Ethereum where there may be no ETH for gas.
/// - **Across is paid half again its quoted fee**: a fill that runs a deposit
///   is gas-heavy, and 0xBow measured fills priced at the quote going unfilled
///   (`ACROSS_RELAYER_GAS_HEADROOM_BPS`, 5000).
/// - **Registration stays on Ethereum**: the keystore takes the viewing key
///   only from the account itself, so an account not registered there is
///   told so and nothing is bridged.
///
/// **ETH TOO (2026-12-23, "one tap from base").** Make private takes ETH as
/// it takes the dollar: a SpokePool pays the handler WETH, the message
/// unwraps exactly what was filled and pays it as the deposit's value, and
/// what the router gives back goes to the account. Simulated whole on
/// Ethereum's own state (`mainnet-sim.mjs bridged`).
enum PrivateBridge {
    typealias Op = YourAccountOp
    typealias Across = YourAccountAcross
    typealias A = YourAccountSwap.Arg

    static var ethereum: Int { RoundUps.ethereumPool }

    /// Half again the quoted fee, for the deposit's gas.
    static let gasHeadroomBps = 5_000

    /// What to have arrive so that no more than `total` leaves: `total` less
    /// the fee and a tenth of it. nil under the pool's `least`.
    static func arriving(_ total: Decimal, fee: Decimal, least: Decimal) -> Decimal? {
        var raw = total - fee * 11 / 10
        var whole = Decimal()
        NSDecimalRound(&whole, &raw, 0, .down)
        return whole >= least && whole > 0 ? whole : nil
    }

    /// The pool's smallest deposit as a bridge must pay it: the shares are
    /// sized 500 ppm under the budget, for a price that drifts while it
    /// fills (`prepareBridgedYieldDeposit`), so a budget of the plain minimum
    /// falls half a cent short and is refused. 600 ppm over it, rounded up.
    static func least(_ minimum: String) -> String? {
        guard let m = Decimal(string: minimum), m > 0 else { return nil }
        var raw = m * 1_000_600 / 1_000_000, up = Decimal()
        NSDecimalRound(&up, &raw, 0, .up)
        return NSDecimalNumber(decimal: up).stringValue
    }

    /// Whether a save can leave from `chainId`: a network Across carries the
    /// dollar (or ETH) from to Ethereum.
    static func carries(_ asset: Across.Asset = .dollar, from chainId: Int) -> Bool {
        chainId != ethereum && Across.carries(asset, from: chainId, to: ethereum)
    }

    /// `abi.encode(Instructions)` for the handler on Ethereum: approve the
    /// router for `budget`, run the deposit, drain what is left to the
    /// account; the zero fallback recipient reverts the fill if any call fails.
    /// ETH: unwrap `budget` of WETH and pay it as the deposit's value.
    static func message(_ asset: Across.Asset = .dollar, router: String, deposit: [UInt8], budget: String, account: String) -> [UInt8]? {
        if asset == .eth {
            guard let weth = Across.bridged(.eth, on: ethereum), let amount = A.amount(budget),
                  SafeABI.word(address: account) != nil, SafeABI.word(address: router) != nil, !deposit.isEmpty else { return nil }
            let unwrap = YourAccountSwap.call("withdraw(uint256)", [amount])
            let drain = YourAccountSwap.call("drainLeftoverTokens(address,address)", [.address(YourAccountSwap.native), .address(account)])
            let calls: A = .array([.tuple([.address(weth), .bytes(unwrap), .uint(0)]),
                                   .tuple([.address(router), .bytes(deposit), amount]),
                                   .tuple([.address(Across.handler), .bytes(drain), .uint(0)])])
            return YourAccountSwap.encode([.tuple([calls, .address(YourAccountSwap.native)])])
        }
        guard let usdc = Across.bridged(.dollar, on: ethereum), let amount = A.amount(budget),
              SafeABI.word(address: account) != nil, SafeABI.word(address: router) != nil, !deposit.isEmpty else { return nil }
        let approve = YourAccountSwap.call("approve(address,uint256)", [.address(router), amount])
        let drain = YourAccountSwap.call("drainLeftoverTokens(address,address)", [.address(usdc), .address(account)])
        let calls: A = .array([.tuple([.address(usdc), .bytes(approve), .uint(0)]),
                               .tuple([.address(router), .bytes(deposit), .uint(0)]),
                               .tuple([.address(Across.handler), .bytes(drain), .uint(0)])])
        return YourAccountSwap.encode([.tuple([calls, .address(YourAccountSwap.native)])])
    }

    /// Across's fee question for this exact message, to the handler.
    static func feesURL(_ asset: Across.Asset = .dollar, from: Int, amount: String, account: String, message: [UInt8]) -> URL? {
        guard carries(asset, from: from), let input = Across.bridged(asset, on: from),
              let output = Across.bridged(asset, on: ethereum), YourAccountSwap.isPositive(amount) else { return nil }
        var parts = URLComponents(string: Across.feesEndpoint)
        parts?.queryItems = [URLQueryItem(name: "inputToken", value: input), URLQueryItem(name: "outputToken", value: output),
                             URLQueryItem(name: "originChainId", value: String(from)),
                             URLQueryItem(name: "destinationChainId", value: String(ethereum)),
                             URLQueryItem(name: "amount", value: amount), URLQueryItem(name: "depositor", value: account.lowercased()),
                             URLQueryItem(name: "recipient", value: Across.handler),
                             URLQueryItem(name: "message", value: SafeABI.hex(message))]
        return parts?.url
    }

    /// What is sent so that `budget` arrives: the budget, the fee Across
    /// asked for it, and half that fee again; nil when the fee is more than
    /// `maxFeeBps` (Across's ceiling, or Round-ups' own) or the answer is malformed.
    static func input(budget: String, quotedOutput: String, maxFeeBps: Int = Across.maxFeeBps) -> String? {
        guard YourAccountSwap.isPositive(budget), Op.atMost(quotedOutput, budget),
              let b = Decimal(string: budget), let o = Decimal(string: quotedOutput) else { return nil }
        let fee = b - o
        var extra = fee * Decimal(gasHeadroomBps) / 10_000, up = Decimal()
        NSDecimalRound(&up, &extra, 0, .up)
        let total = b + fee + up
        guard (total - b) * 10_000 <= b * Decimal(maxFeeBps) else { return nil }
        return NSDecimalNumber(decimal: total).stringValue
    }

    /// The two calls on the network the money is on: approve the dollar to
    /// the SpokePool, then its deposit carrying the message; `budget` is what
    /// arrives on Ethereum, exactly.
    /// ETH needs no approval: it goes as the deposit's value, wrapped by the
    /// SpokePool.
    static func calls(_ asset: Across.Asset = .dollar, from: Int, input: String, budget: String, fees: Across.Fees, message: [UInt8],
                      account: String) -> [Across.Call]? {
        guard let pool = Across.spoke(from), fees.spokePool == pool,
              let token = Across.bridged(asset, on: from), let output = Across.bridged(asset, on: ethereum),
              let inAmount = A.amount(input), let outAmount = A.amount(budget), let approveAmount = SafeABI.word(uint256: input),
              Op.atMost(budget, input), SafeABI.word(address: account) != nil, fees.exclusivity >= 0,
              // An exclusive relayer only with a window, and a window only
              // with one (security review 2026-12-18): `checked`'s own rule.
              (fees.exclusivity == 0) == (fees.exclusiveRelayer.lowercased() == YourAccountSwap.native.lowercased()) else { return nil }
        let deposit = YourAccountSwap.call(Across.depositSignature, [
            .address(account), .address(Across.handler), .address(token), .address(output),
            inAmount, outAmount, .uint(ethereum), .address(fees.exclusiveRelayer),
            .uint(fees.quoteTimestamp), .uint(fees.fillDeadline), .uint(fees.exclusivity), .bytes(message),
        ])
        if asset == .eth { return [Across.Call(to: pool, value: input, data: deposit)] }
        return [Across.Call(to: token, value: "0", data: Across.approveSelector + YourAccount.w(pool) + approveAmount),
                Across.Call(to: pool, value: "0", data: deposit)]
    }
}
