import Foundation

/// **A SWAP TO ANOTHER NETWORK, ASKED AND WATCHED.** The one
/// thing Across is asked is its fee (`suggested-fees`, through the same
/// funnel and Tor as every read of the account's, measured answering
/// through Tor); the calls are `YourAccountAcross`'s, written here on the
/// phone. A token that does not cross itself is first swapped on the
/// sending network into one that does, by the pools, in the same
/// transaction, and only the swap's minimum crosses: what the pools pay
/// over it stays on the sending network.
///
/// After it lands, the fill is READ, never guessed: the deposit's own log
/// in the sending transaction's receipt gives its relay hash, and the
/// receiving SpokePool's `fillStatuses` says whether a relayer has paid it.
extension YourAccountChain {
    typealias Across = YourAccountAcross

    /// Across's fee for `amount` of `asset` from one network to another,
    /// read; a refusal in Across's own words, drawn as theirs. A swap on
    /// arrival (`through`) is priced with its message's shape.
    static func acrossFees(_ asset: Across.Asset, from: Network, to: Network, amount: String,
                           account: String, through route: YourAccountSwap.Route? = nil,
                           payee: String? = nil) async throws -> Across.Fees {
        guard let url = Across.feesURL(asset, from: from.chainId, to: to.chainId, amount: amount, account: account,
                                       through: route, payee: payee, now: Int(Date().timeIntervalSince1970)) else {
            throw Failure(message: String(localized: "Across does not carry this from \(from.name) to \(to.name)"))
        }
        guard let (data, http) = await IngestSupport.sendRequest(URLRequest(url: url), service: "Your account") else {
            throw Failure(message: String(localized: "Across did not answer"))
        }
        let json = try? JSONSerialization.jsonObject(with: data)
        guard http.statusCode == 200, let fees = Across.fees(json, from: from.chainId) else {
            let said = (json as? [String: Any])?["message"] as? String
            throw said.map { Failure(message: $0, from: "Across") } ?? Failure(message: String(localized: "Across did not answer"))
        }
        return fees
    }

    /// **A SWAP WHOSE TOKEN IS ON ANOTHER NETWORK.** ETH or the receiving
    /// network's dollar arrives as itself; any other token there is bought
    /// on arrival by that network's pools, from ETH when ETH is
    /// sold or nothing that crosses is, else from the dollar. What is sold,
    /// if it is not the asset that crosses, is swapped into it here first.
    /// The quote's calls are the swap's (if any), then the crossing's; what
    /// it buys is what Across's relayers pay, or for a swap on arrival what
    /// the receiving network's pools pay for exactly that, quoted now.
    static func crossQuote(_ net: Network, to dest: Network, sell: YourAccountOp.Token, buy: YourAccountOp.Token,
                           amount: String, account: String, payee: String? = nil,
                           holding page: YourAccountSwap.Quote? = nil) async throws -> YourAccountSwap.Quote {
        // What Face ID named, which this quote may not go under.
        let said = page.flatMap { q in q.across.map { Across.least(q.minimumBuy, $0) } }
        let arrivesAsItself = Across.asset(of: buy, on: dest)
        let asset = arrivesAsItself ?? Across.asset(of: sell, on: net) ?? .eth
        // Someone else is paid the receiving network's dollar as itself, or
        // not at all: no handler stands between Across and them.
        if payee != nil, arrivesAsItself != .dollar {
            throw Failure(message: String(localized: "This payment could not be written"))
        }
        guard Across.carries(asset, from: net.chainId, to: dest.chainId),
              arrivesAsItself != nil || (YourAccountSwap.supported(dest) && buy.contract != nil) else {
            throw Failure(message: String(localized: "Across does not carry \(buy.symbol) to \(dest.name)"))
        }
        let crossing = Across.token(asset, on: net)
        let landing = Across.token(asset, on: dest)
        let destBook = YourAccountSwap.book(dest.chainId)
        // The demo's estimate comes off its own prices, never Across.
        if YourAccountDemo.isDemo(account) {
            let bridged = sell == crossing ? amount : (YourAccountDemo.quote(sell: sell, buy: crossing, amount: amount)?.minimumBuy ?? "0")
            let out = YourAccountSwap.minimum(bridged, bps: 6) ?? "0"
            var leg = Across.Leg(asset: asset, from: net.chainId, to: dest.chainId, toName: dest.name, inputAmount: bridged,
                                 outputAmount: out, seconds: 10, fillDeadline: Int(Date().timeIntervalSince1970) + 7_200)
            leg.payee = payee
            if arrivesAsItself == nil, let destBook, let there = YourAccountDemo.quote(sell: landing, buy: buy, amount: out),
               let into = Across.bridged(asset, on: dest.chainId), let target = buy.contract?.lowercased(),
               let least = YourAccountSwap.minimum(there.buyAmount, bps: destBook.slippageBps) {
                let route = YourAccountSwap.Route(venue: destBook.venues[0], hops: [.init(from: into, to: target, step: 500)])
                leg.swap = Across.Arrival(route: route, buy: buy, quoted: there.buyAmount, minimum: least)
            }
            let got = leg.swap?.quoted ?? out, least = leg.swap?.minimum ?? out
            return YourAccountSwap.Quote(sellAmount: amount, buyAmount: got, minimumBuy: least, route: nil, calls: [], across: leg)
        }
        var swap: YourAccountSwap.Quote?
        if sell != crossing {
            // The page's own minimum crosses while the pools still pay it.
            swap = try await swapQuote(net, sell: sell, buy: crossing, amount: amount, account: account, atLeast: page?.across?.inputAmount)
        }
        let bridged = swap?.minimumBuy ?? amount
        // A swap on arrival: its pools found for what is sent, so the fee
        // question carries the message's shape.
        var arrivalRoute: YourAccountSwap.Route?
        // The worse of the two swaps is what is said of the price, here and
        // there.
        var impact = swap?.impact, offMarket = swap?.offMarket
        if arrivesAsItself == nil {
            let probe = YourAccountSwap.probe(bridged)
            guard let into = Across.bridged(asset, on: dest.chainId), let target = buy.contract?.lowercased() else {
                throw Failure(message: String(localized: "No pool on \(dest.name) swaps \(landing.symbol) for \(buy.symbol)"))
            }
            async let market = marketPrices(dest, into, target)
            guard let found = try await bestRouteProbed(dest, sell: into, buy: target, amount: bridged, ends: (false, false),
                                                        probe: probe) else {
                throw Failure(message: String(localized: "No pool on \(dest.name) swaps \(landing.symbol) for \(buy.symbol)"))
            }
            let route = await withFees(found.best.route, dest)
            arrivalRoute = route
            if let probe, let sliver = found.probeOut,
               let there = YourAccountSwap.impact(amount: bridged, out: found.best.out, probe: probe, probeOut: sliver) {
                impact = max(impact ?? 0, there)
            }
            let prices = await market
            let (sold, bought) = probe.flatMap { p in found.probeOut.map { (p, $0) } } ?? (bridged, found.best.out)
            switch SwapPriceCheck.verdict(
                shortfall: SwapPriceCheck.shortfall(sold: sold, bought: bought, sellDecimals: landing.decimals, buyDecimals: buy.decimals,
                                                    sellUSD: prices.sell, buyUSD: prices.buy),
                fees: SwapPriceCheck.feeFraction(route.fees, hops: route.hops.count)) {
            case .warn(let off), .refuse(let off): offMarket = max(offMarket ?? 0, off)
            case .fine, .unchecked: break
            }
        }
        let fees = try await acrossFees(asset, from: net, to: dest, amount: bridged, account: account, through: arrivalRoute,
                                        payee: payee)
        if fees.tooLow || fees.minDeposit.map({ !YourAccountOp.atMost($0, bridged) }) == true {
            let least = fees.minDeposit.map { YourAccountOp.spoken($0, decimals: crossing.decimals) } ?? "more"
            throw Failure(message: String(localized: "Too little for Across: at least \(least) \(crossing.symbol)"))
        }
        if let most = fees.maxDeposit, !YourAccountOp.atMost(bridged, most) {
            throw Failure(message: String(localized: "More than Across carries at once"))
        }
        var leg = Across.Leg(asset: asset, from: net.chainId, to: dest.chainId, toName: dest.name, inputAmount: bridged,
                             outputAmount: fees.outputAmount, seconds: fees.seconds, fillDeadline: fees.fillDeadline)
        leg.payee = payee
        guard Across.acceptable(leg, now: Int(Date().timeIntervalSince1970)) else {
            throw Failure(message: String(localized: "Across's fee is too high for this amount"))
        }
        if let said, arrivesAsItself != nil, !YourAccountOp.atMost(said, leg.outputAmount) { throw Failure(message: priceMoved) }
        // The swap there, quoted now for exactly what a relayer will pay,
        // through the route Across's fee was priced with: one quoter call a
        // hop, never every pool asked again, and the message signed is the
        // shape Across priced.
        if arrivesAsItself == nil {
            guard let destBook, let route = arrivalRoute,
                  let out = await routeOut(dest, route, amount: fees.outputAmount),
                  var least = YourAccountSwap.minimum(out, bps: destBook.slippageBps), YourAccountSwap.isPositive(least) else {
                throw Failure(message: String(localized: "No pool on \(dest.name) swaps \(landing.symbol) for \(buy.symbol)"))
            }
            switch said.map({ YourAccountSwap.said($0, minimum: least, quoted: out) }) {
            case .holds?: least = said ?? least
            case .moved?: throw Failure(message: priceMoved)
            case .stands?, nil: break
            }
            leg.swap = Across.Arrival(route: route, buy: buy, quoted: out, minimum: least)
        }
        guard let crossCalls = Across.calls(leg, fees: fees, account: account) else {
            throw Failure(message: String(localized: "This swap could not be written"))
        }
        var quote = YourAccountSwap.Quote(sellAmount: amount, buyAmount: leg.swap?.quoted ?? fees.outputAmount,
                                          minimumBuy: leg.swap?.minimum ?? fees.outputAmount,
                                          route: swap?.route, calls: (swap?.calls ?? []) + crossCalls, across: leg)
        quote.impact = impact
        quote.offMarket = offMarket
        return quote
    }

    /// **WHAT ARRIVES, PROVEN BEFORE FACE ID.** The
    /// handler's message run on the receiving network as a fill would run
    /// it — the handler holding what a relayer pays it (WETH it wraps from
    /// ETH given by a state override, or the dollar handed it by the
    /// SpokePool, which holds plenty), then the SpokePool's call into it —
    /// and the account's balance of what it should gain read around it: ETH
    /// for an unwrap, the token bought for a swap on arrival. True only if
    /// the account gains at least what is filled, or the swap's minimum (a
    /// swap that fell back pays the bridged token, never the one bought, so
    /// it reads false); nil when the node would not simulate.
    static func arrivalCheck(_ dest: Network, leg: Across.Leg, account: String) async -> Bool? {
        guard Across.viaHandler(leg), let into = Across.bridged(leg.asset, on: dest.chainId), let pool = Across.spoke(dest.chainId),
              let message = Across.message(for: leg, account: account),
              let amountWord = SafeABI.word(uint256: leg.outputAmount) else { return nil }
        let quantity: String = {
            let digits = SafeABI.hex(amountWord).dropFirst(2).drop { $0 == "0" }
            return "0x" + (digits.isEmpty ? "0" : String(digits))
        }()
        let read: [String: Any]
        let least: String
        if let s = leg.swap, let bought = s.buy.contract {
            read = ["to": bought, "data": SafeABI.hex(YourAccount.sel("balanceOf(address)") + YourAccount.w(account))]
            least = s.minimum
        } else {
            read = ["to": YourAccountSwap.multicall3,
                    "data": SafeABI.hex(YourAccount.sel("getEthBalance(address)") + YourAccount.w(account))]
            least = leg.outputAmount
        }
        let fund: [String: Any] = leg.asset == .eth
            ? ["from": Across.handler, "to": into, "value": quantity, "data": SafeABI.hex(YourAccount.sel("deposit()"))]
            : ["from": pool, "to": into,
               "data": SafeABI.hex(YourAccount.sel("transfer(address,uint256)") + YourAccount.w(Across.handler) + amountWord)]
        let handle = YourAccountSwap.call("handleV3AcrossMessage(address,uint256,address,bytes)",
                                          [.address(into), .word(amountWord), .address(pool), .bytes(message)])
        let calls: [[String: Any]] = [read, fund, ["from": pool, "to": Across.handler, "data": SafeABI.hex(handle)], read]
        let block: [String: Any] = ["calls": calls, "stateOverrides": [Across.handler: ["balance": quantity]]]
        // A node that would not simulate is unknown; a refused call is a no.
        guard let answer = try? await rpc(dest, "eth_simulateV1", [["blockStateCalls": [block], "validation": false], "latest"]),
              let results = (answer as? [[String: Any]])?.first?["calls"] as? [[String: Any]], results.count == 4
        else { return nil }
        guard results.allSatisfy({ ($0["status"] as? String) == "0x1" }),
              let before = (results[0]["returnData"] as? String).flatMap({ YourAccountOp.decimal(hexQuantity: String($0.prefix(66))) }),
              let after = (results[3]["returnData"] as? String).flatMap({ YourAccountOp.decimal(hexQuantity: String($0.prefix(66))) })
        else { return false }
        return YourAccountOp.atMost(least, YourAccountOp.difference(after, before))
    }

    /// **WHETHER IT HAS ARRIVED, READ.** The relay hash first (once, off the
    /// sending transaction's receipt, kept on the note), then the receiving
    /// SpokePool's `fillStatuses`. Nil when either network did not answer.
    static func acrossFill(_ c: Across.Crossing) async -> Across.Fill? {
        guard let tx = c.tx, let origin = YourAccountOp.networks.first(where: { $0.chainId == c.from }),
              let dest = YourAccountOp.networks.first(where: { $0.chainId == c.to }),
              let pool = Across.spoke(c.to) else { return nil }
        var hash = c.relayHash.flatMap(SafeABI.hexBytes)
        if hash == nil {
            guard let receipt = try? await rpc(origin, "eth_getTransactionReceipt", [tx]) as? [String: Any],
                  let logs = receipt["logs"] as? [[String: Any]],
                  let deposited = Across.deposited(logs, origin: c.from, account: c.account) else { return nil }
            let h = Across.relayHash(deposited)
            hash = h
            // Its id too, so the Wallet can meet its fill off chain.
            Across.update(c.id) { $0.relayHash = SafeABI.hex(h); $0.depositId = $0.depositId ?? Across.depositId(deposited) }
        }
        guard let hash, let hex = try? await ethCall(dest, to: pool, data: Across.fillStatusCall(hash)),
              let bytes = SafeABI.hexBytes(hex) else { return nil }
        return Across.fill(bytes)
    }
}
