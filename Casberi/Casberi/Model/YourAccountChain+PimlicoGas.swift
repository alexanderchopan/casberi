import Foundation

/// **GAS IN USDC ON ETHEREUM, THROUGH PIMLICO.** Circle's
/// paymaster on Ethereum is for EntryPoint v0.8, and the account's Safe
/// module is v0.7 (the EntryPoint decision), so Ethereum's fee comes
/// from USDC through Pimlico's ERC-20 paymaster instead: keyless on its
/// public endpoint, measured 2026-12-05.
///
/// It differs from Circle's in two places. No permit: the operation's first
/// call approves the paymaster for this fee's cap, and the paymaster takes
/// the fee after the send. And Pimlico signs its terms (token, rate,
/// post-step gas) for the operation's exact gas, so they are asked last,
/// once the gas is fixed, and the fee is checked against the signed bytes.
extension YourAccountChain {
    /// The most Pimlico's rate may sit above the dollar price of ETH it
    /// quotes beside it before the fee is refused rather than paid: its
    /// markup was a tenth when measured.
    static let pimlicoMarkupCeiling: Decimal = 1.25

    /// How far the rate Pimlico signs may sit above the one it quoted a moment
    /// before: the price of ETH moves between the two asks (a few thousandths
    /// of a percent either way when measured), and held to the quote exactly,
    /// an honest send was refused whenever it rose.
    static let pimlicoRateDrift: Decimal = 1.01

    /// The most gas Pimlico may charge for its own last step. It asked 19,111
    /// for USDC on Ethereum both times it was measured; its contract charges
    /// whatever figure it signs, so one far past that is refused.
    static let pimlicoPostOpCeiling: UInt64 = 100_000

    private static func chainHex(_ net: Network) -> String { "0x" + String(net.chainId, radix: 16) }

    private static func quantity(_ any: Any?) -> String? {
        (any as? String).flatMap { YourAccountOp.decimal(hexQuantity: $0) }
    }

    /// An operation's bare shape, for the stub alone: Pimlico's stub data
    /// does not depend on the operation's gas.
    private static func skeleton(_ account: String) -> [String: Any] {
        ["sender": account, "nonce": "0x0", "callData": "0x", "callGasLimit": "0x0", "verificationGasLimit": "0x0",
         "preVerificationGas": "0x0", "maxFeePerGas": "0x0", "maxPriorityFeePerGas": "0x0"]
    }

    /// The quote, the stub, the allowance and the account's USDC, asked at
    /// once. Nil when the network has no Pimlico paymaster, Pimlico names a
    /// contract other than the one written here, or anything did not answer.
    static func pimlicoFacts(_ net: Network, account: String) async -> GasFacts? {
        guard let paymaster = net.pimlicoGas else { return nil }
        let token = YourAccountOp.dollar(on: net)
        guard let contract = token.contract else { return nil }
        let context: [String: Any] = ["token": contract]
        async let quoteRead = try? pimlico(net, "pimlico_getTokenQuotes",
                                           [["tokens": [contract]], YourAccount.entryPoint, chainHex(net)])
        async let stubRead = try? pimlico(net, "pm_getPaymasterStubData",
                                          [skeleton(account), YourAccount.entryPoint, chainHex(net), context])
        async let allowance = try? ethCall(net, to: contract, data: YourAccountGas.allowanceCall(owner: account, spender: paymaster))
        async let held = balance(net, token, of: account)
        // A node's word never chooses the contract: Pimlico must name ours.
        func ours(_ any: Any?) -> Bool { (any as? String)?.lowercased() == paymaster.lowercased() }
        guard let quotes = (await quoteRead as? [String: Any])?["quotes"] as? [[String: Any]],
              let quote = quotes.first(where: { ($0["token"] as? String)?.lowercased() == contract.lowercased() }),
              ours(quote["paymaster"]),
              let rate = quantity(quote["exchangeRate"]), rate != "0",
              let fair = quantity(quote["exchangeRateNativeToUsd"]),
              let postOp = quantity(quote["postOpGas"]).flatMap({ UInt64($0) }), postOp <= pimlicoPostOpCeiling,
              let stub = await stubRead as? [String: Any], ours(stub["paymaster"]),
              let stubData = (stub["paymasterData"] as? String).flatMap(SafeABI.hexBytes),
              YourAccountGas.pimlicoTerms(stubData)?.token == contract.lowercased(),
              let a = await allowance.flatMap({ YourAccountOp.decimal(hexQuantity: $0) }),
              var h = await held else { return nil }
        // Rate over the dollar price of ETH: Pimlico's markup, bounded.
        guard let r = Decimal(string: rate), let f = Decimal(string: fair), f > 0, r <= f * pimlicoMarkupCeiling else {
            #if DEBUG
            NSLog("bundler| pimlico rate %@ over the price %@: refused", rate, fair)
            #endif
            return nil
        }
        // Pimlico's own dollar price of ETH, held to one Casberi reads itself
        // (Fable review 2026-12-19): otherwise a lying Pimlico raises both
        // numbers together and the markup check above passes. Its price
        // carries 6 decimals (measured 2026-12-19: 1563.22 against
        // DefiLlama's 1562.93). No price of our own, no USDC gas.
        guard let eth = await DefiLlamaPrices.prices(coingeckoIDs: ["ethereum"])["ethereum"], eth > 0,
              let theirs = Double(fair).map({ $0 / 1_000_000 }), abs(theirs / eth - 1) <= 0.25 else {
            #if DEBUG
            NSLog("bundler| pimlico price of ETH %@ far from ours: refused", fair)
            #endif
            return nil
        }
        #if DEBUG
        if pretendsUSDC { h = "1000000000" }
        #endif
        var facts = GasFacts(paymaster: paymaster, token: token, allowance: a, nonce: "0", price: rate, charge: postOp,
                             spreadBips: 0, held: h, domain: [])
        facts.stub = stubData
        facts.postOpLimit = quantity(stub["paymasterPostOpGasLimit"]).flatMap { UInt64($0) }
        facts.pimlico = true
        return facts
    }

    /// **THE OPERATION WITH ITS GAS IN USDC THROUGH PIMLICO, OR NIL.** Priced
    /// first as if the allowance stood; where it does not, the operation
    /// leads with `approve(paymaster, cap)` and is priced again. Then
    /// Pimlico signs its terms for that gas, and the fee those signed terms
    /// allow must fit the allowance and the account's USDC, or nothing is sent.
    static func payWithPimlico(_ net: Network, account: String, deployed: Bool, entry: YourAccountOp.Entry,
                               calls: [YourAccountOp.Call], rotateTo next: (x: [UInt8], y: [UInt8])?,
                               signerOwner: String, coSignerOwner: String?, knownNonce: UInt64?, usdcOut: String,
                               facts: GasFacts, report: @escaping @Sendable (String) -> Void) async throws -> (op: YourAccountOp.Op, cost: String)? {
        guard let contract = facts.token.contract else { return nil }
        func built(_ calls: [YourAccountOp.Call], assumeAllowance: Bool) async throws -> YourAccountOp.Op {
            try await build(net, account: account, deployed: deployed, entry: entry, calls: calls, rotateTo: next,
                            signerOwner: signerOwner, coSignerOwner: coSignerOwner, knownNonce: knownNonce,
                            gas: facts.gas(contract, assumeAllowance: assumeAllowance), report: report)
        }
        func afford(_ cost: String) throws {
            guard YourAccountOp.atMost(YourAccountOp.sum(usdcOut, cost), facts.held) else {
                throw Failure(message: feeTooNear(cost, on: net))
            }
        }
        var op = try await built(calls, assumeAllowance: true)
        guard let firstCost = gasCost(op, facts) else { return nil }
        report("gas in USDC through Pimlico: up to \(firstCost) units, allowance \(facts.allowance)")
        try afford(firstCost)
        var allowed = facts.allowance
        if YourAccountGas.needsPermit(allowance: facts.allowance, cost: firstCost) {
            let value = YourAccountGas.permitValue(cost: YourAccountOp.sum(firstCost, firstCost))
            guard let approve = YourAccountGas.approveCall(token: contract, spender: facts.paymaster, value: value) else { return nil }
            op = try await built([approve] + calls, assumeAllowance: false)
            allowed = value
        }
        // Signed for this gas exactly: nothing about it may change after.
        guard let signed = try await pimlico(net, "pm_getPaymasterData",
                                             [op.json, YourAccount.entryPoint, chainHex(net), ["token": contract]]) as? [String: Any],
              (signed["paymaster"] as? String)?.lowercased() == facts.paymaster.lowercased(),
              let data = (signed["paymasterData"] as? String).flatMap(SafeABI.hexBytes),
              let terms = YourAccountGas.pimlicoTerms(data), terms.token == contract.lowercased() else {
            report("gas in USDC through Pimlico: its signed terms did not read")
            return nil
        }
        op.paymasterData = data
        if let v = quantity(signed["paymasterVerificationGasLimit"]).flatMap({ UInt64($0) }) { op.paymasterVerificationGasLimit = v }
        if let p = quantity(signed["paymasterPostOpGasLimit"]).flatMap({ UInt64($0) }) { op.paymasterPostOpGasLimit = p }
        // The rate it signed, not the one it quoted, is what it charges, and
        // it may not sign above its quote but for the price moving meanwhile.
        guard let signedRate = Decimal(string: terms.rate), let quoted = Decimal(string: facts.price),
              signedRate <= quoted * pimlicoRateDrift else {
            report("gas in USDC through Pimlico: it signed a rate above its quote")
            return nil
        }
        // Nor may it sign more gas for its last step than it quoted.
        guard terms.postOpGas <= facts.charge else {
            report("gas in USDC through Pimlico: it signed \(terms.postOpGas) gas for its last step, above its quote of \(facts.charge)")
            return nil
        }
        guard let maxCost = op.maxCost,
              let cost = YourAccountGas.tokenCost(maxCost: maxCost, maxFeePerGas: op.maxFeePerGas, charge: terms.postOpGas,
                                                  price: terms.rate, spreadBips: 0) else { return nil }
        report("gas in USDC through Pimlico: signed, up to \(cost) units of \(allowed)")
        guard YourAccountOp.atMost(cost, allowed) else {
            throw Failure(message: String(localized: "\(net.name) could not price this send"))
        }
        try afford(cost)
        return (op, cost)
    }
}
