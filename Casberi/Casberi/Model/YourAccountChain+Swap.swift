import Foundation

/// **SWAP QUOTES, ASKED OF THE POOLS THEMSELVES.** Every
/// pool `YourAccountSwap.Book` names on the network is asked at once through
/// Multicall3, by the account's own node (`rpc`: the public nodes through
/// Tor, or your own node): every pool straight across, and every pool
/// into WETH or the network's dollar; then, on each venue, the best pool on
/// from there. The best output wins, its pools' fees are read for the words,
/// and the calls are written here, on the phone, with the minimum and the
/// deadline in them. No quote service is asked, so none can refuse, reroute
/// or see a swap before it is signed.
extension YourAccountChain {

    /// Every question in one `aggregate3`, in slices a node's call gas cap
    /// takes (measured: 63 quotes answer in one call on Base, in ~0.15s).
    /// The slices are asked at once, never one after another: each is a
    /// round trip over Tor.
    static func aggregate(_ net: Network, _ calls: [(to: String, data: [UInt8])]) async throws -> [(ok: Bool, data: [UInt8])] {
        let slices = stride(from: 0, to: calls.count, by: 64).map { Array(calls[$0..<min($0 + 64, calls.count)]) }
        guard slices.count > 1 else { return slices.isEmpty ? [] : try await aggregateSlice(net, slices[0]) }
        return try await withThrowingTaskGroup(of: (Int, [(ok: Bool, data: [UInt8])]).self) { group in
            for (i, slice) in slices.enumerated() { group.addTask { (i, try await aggregateSlice(net, slice)) } }
            var parts = [[(ok: Bool, data: [UInt8])]](repeating: [], count: slices.count)
            for try await (i, answers) in group { parts[i] = answers }
            return parts.flatMap { $0 }
        }
    }

    private static func aggregateSlice(_ net: Network, _ slice: [(to: String, data: [UInt8])]) async throws -> [(ok: Bool, data: [UInt8])] {
        let hex = try await ethCall(net, to: YourAccountSwap.multicall3, data: YourAccountSwap.aggregate3(slice))
        guard let bytes = SafeABI.hexBytes(hex), let answers = YourAccountSwap.aggregate3Results(bytes),
              answers.count == slice.count else {
            throw Failure(message: String(localized: "\(net.name) did not answer"))
        }
        return answers
    }

    /// The best route for `amount` of `sell` into `buy` on `net`, priced;
    /// nil when no pool trades it. Tokens are contracts, ETH as WETH; `ends`
    /// says whether WETH at either end is really ETH, so a route that cannot
    /// be written for it (a v4 pool holds ETH, never WETH) is passed over.
    /// A price asks with none: any pool's answer is a price. `fees: false`
    /// leaves the route's fees and pools unread (a price needs neither, and
    /// they are one or two more round trips); `swapQuote` reads them itself,
    /// beside its price probe.
    static func bestRoute(_ net: Network, sell: String, buy: String, amount: String,
                          ends: (sellsETH: Bool, buysETH: Bool)? = nil, fees: Bool = true) async throws -> YourAccountSwap.Priced? {
        guard let found = try await bestRouteProbed(net, sell: sell, buy: buy, amount: amount, ends: ends, probe: nil) else { return nil }
        guard fees else { return found.best }
        return YourAccountSwap.Priced(route: await withFees(found.best.route, net), out: found.best.out)
    }

    /// `bestRoute`, with the price probe asked IN THE SAME
    /// ROUNDS (2026-12-10): each first-round pool is asked for `probe` too,
    /// and each second-round pool for what its first pool paid for `probe`,
    /// in the same `aggregate3` slices. The best route's probe answer is then
    /// exactly what `routeOut` asked hop by hop after the quote: one or two
    /// round trips over Tor fewer.
    static func bestRouteProbed(_ net: Network, sell: String, buy: String, amount: String,
                                ends: (sellsETH: Bool, buysETH: Bool)?, probe: String?)
        async throws -> (best: YourAccountSwap.Priced, probeOut: String?)? {
        typealias S = YourAccountSwap
        guard let book = S.book(net.chainId), S.isPositive(amount) else { return nil }
        /// The asks' answers, and the probe asks' (nil where none was asked),
        /// in one aggregate.
        func ask(_ asks: [S.Ask], probes: [S.Ask?]) async throws -> (answers: [String?], probed: [String?]) {
            let calls = asks.compactMap(\.call)
            guard calls.count == asks.count else { return (asks.map { _ in nil }, asks.map { _ in nil }) }
            let probeCalls = probes.map { $0?.call }
            let asked = probeCalls.compactMap { $0 }
            let answers = try await aggregate(net, calls + asked)
            let main = zip(asks, answers.prefix(asks.count)).map { S.amountOut($0.venue.kind, ok: $1.ok, data: $1.data) }
            var rest = answers.dropFirst(asks.count).makeIterator()
            let probed: [String?] = zip(probes, probeCalls).map { p, call in
                guard let p, call != nil, let a = rest.next() else { return nil }
                return S.amountOut(p.venue.kind, ok: a.ok, data: a.data)
            }
            return (main, probed)
        }
        let first = S.firstRound(book, sell: sell, buy: buy, amount: amount)
        let firstProbes: [S.Ask?] = first.map { a in probe.map { S.Ask(venue: a.venue, hops: a.hops, amount: $0) } }
        let (firstAnswers, firstProbed) = try await ask(first, probes: firstProbes)
        let second = S.secondRound(first, answers: firstAnswers, buy: buy)
        // A second pool is probed with what its first pool paid for the probe.
        let secondProbes: [S.Ask?] = second.map { a in
            let lead = Array(a.hops.dropLast())
            guard let i = first.firstIndex(where: { $0.venue == a.venue && $0.hops == lead }),
                  let into = firstProbed[i], S.isPositive(into) else { return nil }
            return S.Ask(venue: a.venue, hops: a.hops, amount: into)
        }
        let (secondAnswers, secondProbed) = second.isEmpty ? ([], []) : try await ask(second, probes: secondProbes)
        let routes = (S.priced(first, answers: firstAnswers, buy: buy) + S.priced(second, answers: secondAnswers, buy: buy))
            .filter { p in ends.map { S.writable(p.route, sellsETH: $0.sellsETH, buysETH: $0.buysETH) } ?? true }
        guard let best = S.best(routes, in: book) else { return nil }
        let probeOut: String? = {
            if let i = first.firstIndex(where: { $0.venue == best.route.venue && $0.hops == best.route.hops }) { return firstProbed[i] }
            if let i = second.firstIndex(where: { $0.venue == best.route.venue && $0.hops == best.route.hops }) { return secondProbed[i] }
            return nil
        }()
        return (best, probeOut)
    }

    /// An Aerodrome route's pool fees, read off its pools (Slipstream's are
    /// each pool's own, v2's the factory's); a route whose fees cannot be
    /// read keeps none, and its words name the exchange alone. A Sushi
    /// route's pools are read here too, since its calls name them; one
    /// without them cannot be written ("This swap could not be written").
    ///
    /// **KEPT ON DISK (2026-12-10).** A pool's address is its factory's
    /// answer for its tokens and step, the same forever, so it is kept and
    /// never asked again; a fee is the pool's or the factory's setting and
    /// can be changed, so it is kept a day (`PoolBook.feeLife`). A route
    /// whose pools and fees are both kept asks nothing here.
    static func withFees(_ route: YourAccountSwap.Route, _ net: Network) async -> YourAccountSwap.Route {
        typealias S = YourAccountSwap
        let finds = route.hops.compactMap { S.poolCall(route.venue, $0) }
        guard finds.count == route.hops.count else { return route }
        var addresses: [String?] = route.hops.map { PoolBook.pool(net.chainId, route.venue, $0) }
        if addresses.contains(where: { $0 == nil }) {
            guard let pools = try? await aggregate(net, finds) else { return route }
            addresses = pools.map { $0.ok ? S.pool(fromAnswer: $0.data) : nil }
            for (hop, pool) in zip(route.hops, addresses) { if let pool { PoolBook.keepPool(pool, net.chainId, route.venue, hop) } }
        }
        if route.venue.kind == .sushi {
            let found = addresses.compactMap { $0 }
            guard found.count == route.hops.count else { return route }
            var r = route
            r.pools = found
            return r
        }
        let kept = zip(route.hops, addresses).compactMap { hop, pool in pool.flatMap { PoolBook.fee(net.chainId, route.venue, hop, pool: $0) } }
        if kept.count == route.hops.count {
            var r = route
            r.fees = kept
            return r
        }
        let reads = zip(route.hops, addresses).compactMap { hop, pool in pool.flatMap { S.feeCall(route.venue, hop, pool: $0) } }
        guard reads.count == route.hops.count, let answers = try? await aggregate(net, reads) else { return route }
        let fees = answers.compactMap { $0.ok ? S.fee(route.venue, answer: $0.data) : nil }
        guard fees.count == route.hops.count else { return route }
        for ((hop, pool), fee) in zip(zip(route.hops, addresses), fees) {
            if let pool { PoolBook.keepFee(fee, net.chainId, route.venue, hop, pool: pool) }
        }
        var r = route
        r.fees = fees
        return r
    }

    /// Pool addresses and pool fees, by network, venue and hop, on disk.
    enum PoolBook {
        static let feeLife: TimeInterval = 86_400
        private struct Saved: Codable {
            var pools: [String: String] = [:]
            var fees: [String: Fee] = [:]
            struct Fee: Codable { let fee: Int; let at: Date }
        }
        private static let lock = NSLock()
        nonisolated(unsafe) private static var memo: Saved?

        private static var file: URL? {
            FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
                .appendingPathComponent("swap-pools.v1.json")
        }

        private static func key(_ chainId: Int, _ venue: YourAccountSwap.Venue, _ hop: YourAccountSwap.Hop) -> String {
            "\(chainId)|\(venue.kind.rawValue)|\(venue.factory.lowercased())|\(hop.from.lowercased())|\(hop.to.lowercased())|\(hop.step)"
        }

        private static func loaded() -> Saved {
            if let memo { return memo }
            let saved = file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
            memo = saved
            return saved
        }

        private static func change(_ edit: (inout Saved) -> Void) {
            lock.lock()
            var saved = loaded()
            edit(&saved)
            memo = saved
            let data = try? JSONEncoder().encode(saved)
            lock.unlock()
            if let data, let file { try? data.write(to: file, options: .atomic) }
        }

        static func pool(_ chainId: Int, _ venue: YourAccountSwap.Venue, _ hop: YourAccountSwap.Hop) -> String? {
            lock.lock(); defer { lock.unlock() }
            return loaded().pools[key(chainId, venue, hop)]
        }

        static func keepPool(_ pool: String, _ chainId: Int, _ venue: YourAccountSwap.Venue, _ hop: YourAccountSwap.Hop) {
            guard Self.pool(chainId, venue, hop) != pool else { return }
            change { $0.pools[key(chainId, venue, hop)] = pool }
        }

        static func fee(_ chainId: Int, _ venue: YourAccountSwap.Venue, _ hop: YourAccountSwap.Hop, pool: String) -> Int? {
            lock.lock(); defer { lock.unlock() }
            guard let f = loaded().fees[key(chainId, venue, hop) + "|" + pool.lowercased()],
                  -f.at.timeIntervalSinceNow < feeLife else { return nil }
            return f.fee
        }

        static func keepFee(_ fee: Int, _ chainId: Int, _ venue: YourAccountSwap.Venue, _ hop: YourAccountSwap.Hop, pool: String) {
            change { $0.fees[key(chainId, venue, hop) + "|" + pool.lowercased()] = .init(fee: fee, at: .now) }
        }
    }

    /// The best pool's price and calls for selling `amount` of `sell` for
    /// `buy`, the account as sender and receiver, on one network.
    static func swapQuote(_ net: Network, sell: YourAccountOp.Token, buy: YourAccountOp.Token,
                          amount: String, account: String) async throws -> YourAccountSwap.Quote {
        guard YourAccountSwap.supported(net), let book = YourAccountSwap.book(net.chainId) else {
            throw Failure(message: String(localized: "Swaps are not on \(net.name)"))
        }
        // WETH and ETH are one for one through the network's WETH, no pool:
        // exact, so the demo's estimate is the same.
        if let w = YourAccountSwap.wrap(sell: sell, buy: buy, chainId: net.chainId) {
            guard let q = YourAccountSwap.wrapQuote(w, amount: amount, account: account, chainId: net.chainId) else {
                throw Failure(message: String(localized: "This swap could not be written"))
            }
            return q
        }
        // The demo's estimate comes off its own prices, never a node.
        if YourAccountDemo.isDemo(account) {
            guard let q = YourAccountDemo.quote(sell: sell, buy: buy, amount: amount) else {
                throw Failure(message: String(localized: "No price for this in the demo"))
            }
            return q
        }
        let from = sell.contract?.lowercased() ?? book.weth
        let to = buy.contract?.lowercased() ?? book.weth
        let key = [String(net.chainId), sell.contract?.lowercased() ?? "eth", buy.contract?.lowercased() ?? "eth", amount, account.lowercased()]
            .joined(separator: "|")
        if let kept = await quotes.fresh(key) { return kept }
        // The market's price for both ends, beside every round (improve spec
        // item 17): it reads no pool.
        async let market = marketPrices(net, from, to)
        // How far it moves the price (the same route asked for a
        // sliver of the amount) is asked in the quote's own rounds
        // (`bestRouteProbed`, 2026-12-10), never after them.
        let probe = YourAccountSwap.probe(amount)
        let t0 = Date()
        guard let probed = try await bestRouteProbed(net, sell: from, buy: to, amount: amount,
                                                     ends: (sell.contract == nil, buy.contract == nil), probe: probe) else {
            throw Failure(message: String(localized: "No pool on \(net.name) swaps \(sell.symbol) for \(buy.symbol)"))
        }
        let found = probed.best
        let t1 = Date()
        // The route's fees (and Sushi's pools, which its calls name): kept on
        // disk, so mostly no round at all.
        let route = await withFees(found.route, net)
        if WalletPerf.logs {
            NSLog("[Casberi] walletPerf| swapQuote %@ rounds=%.0f fees=%.0f", net.name,
                  t1.timeIntervalSince(t0) * 1000, Date().timeIntervalSince(t1) * 1000)
        }
        let deadline = Int(Date().timeIntervalSince1970) + YourAccountSwap.deadlineSeconds
        guard let least = YourAccountSwap.minimum(found.out, bps: book.slippageBps),
              let calls = YourAccountSwap.calls(route, in: book, sellsETH: sell.contract == nil, buysETH: buy.contract == nil,
                                                amount: amount, minimum: least, account: account, deadline: deadline) else {
            throw Failure(message: String(localized: "This swap could not be written"))
        }
        var quote = YourAccountSwap.Quote(sellAmount: amount, buyAmount: found.out, minimumBuy: least, route: route, calls: calls)
        let sliverOut = probed.probeOut
        if let probe, let sliverOut {
            quote.impact = YourAccountSwap.impact(amount: amount, out: found.out, probe: probe, probeOut: sliverOut)
        }
        // **THE POOLS' PRICE AGAINST ONE NO NODE GAVE (improve spec item
        // 17, `SwapPriceCheck`).** The sliver's rate where there is one, so
        // the swap's own size is not counted twice; no market price, no check.
        let prices = await market
        let (sold, bought) = probe.flatMap { p in sliverOut.map { (p, $0) } } ?? (amount, found.out)
        let verdict = SwapPriceCheck.verdict(
            shortfall: SwapPriceCheck.shortfall(sold: sold, bought: bought, sellDecimals: sell.decimals, buyDecimals: buy.decimals,
                                                sellUSD: prices.sell, buyUSD: prices.buy),
            fees: SwapPriceCheck.feeFraction(route.fees, hops: route.hops.count))
        switch verdict {
        case .refuse(let off): throw Failure(message: SwapPriceCheck.refusal(off, network: net.name))
        case .warn(let off): quote.offMarket = off
        case .fine, .unchecked: break
        }
        await quotes.keep(quote, key)
        return quote
    }

    /// The pools had a price, and it is no longer the one approved.
    static var priceMoved: String { String(localized: "The price moved. Try again") }

    /// `swapQuote`, returning at least `said`: what Face ID named. Nil holds
    /// it to nothing, as for a preview, which names its own.
    static func swapQuote(_ net: Network, sell: YourAccountOp.Token, buy: YourAccountOp.Token, amount: String, account: String,
                          atLeast said: String?) async throws -> YourAccountSwap.Quote {
        let quote = try await swapQuote(net, sell: sell, buy: buy, amount: amount, account: account)
        guard let said else { return quote }
        switch YourAccountSwap.said(said, minimum: quote.minimumBuy, quoted: quote.buyAmount) {
        case .stands: return quote
        case .moved: throw Failure(message: priceMoved)
        case .holds:
            guard let route = quote.route, let book = YourAccountSwap.book(net.chainId),
                  let calls = YourAccountSwap.calls(route, in: book, sellsETH: sell.contract == nil, buysETH: buy.contract == nil,
                                                    amount: amount, minimum: said, account: account,
                                                    deadline: Int(Date().timeIntervalSince1970) + YourAccountSwap.deadlineSeconds) else {
                throw Failure(message: priceMoved)
            }
            var held = YourAccountSwap.Quote(sellAmount: amount, buyAmount: quote.buyAmount, minimumBuy: said, route: route, calls: calls)
            held.impact = quote.impact
            held.offMarket = quote.offMarket
            return held
        }
    }

    /// The least a swap's Face ID names: its quote's minimum, or for a
    /// crossing what Across's fee may still leave of it.
    static func saidLeast(_ swap: Swap) -> String {
        swap.quote.across.map { YourAccountAcross.least(swap.quote.minimumBuy, $0) } ?? swap.quote.minimumBuy
    }

    /// Whether `a` pays what Face ID named for the one swap it is.
    static func paysWhatWasSaid(_ a: Assembled, _ items: [Item]) -> Bool {
        guard items.count == 1, case .swap(let s)? = items.first else { return true }
        guard let least = s.crosses ? a.crossing?.outputUnits : a.steps.lazy.compactMap(\.swap).first?.minimum else { return false }
        return YourAccountOp.atMost(saidLeast(s), least)
    }

    /// DeFiLlama's price for both tokens (WETH for ETH), each only at its
    /// confidence floor or above; nil for a side it does not price.
    static func marketPrices(_ net: Network, _ sell: String, _ buy: String) async -> (sell: Double?, buy: Double?) {
        guard let chain = YourAccountOp.appName(net), !net.isTest else { return (nil, nil) }
        let found = await DefiLlamaPrices.prices(for: [(chain, sell), (chain, buy)])
        func price(_ contract: String) -> Double? {
            found["\(chain)|\(contract)"].flatMap { $0.confidence >= DefiLlamaPrices.confidenceFloor ? $0.price : nil }
        }
        return (price(sell), price(buy))
    }

    /// What `route` pays for `amount`, its pools asked one after another;
    /// nil when one does not answer.
    static func routeOut(_ net: Network, _ route: YourAccountSwap.Route, amount: String) async -> String? {
        var units = amount
        for i in route.hops.indices {
            let ask = YourAccountSwap.Ask(venue: route.venue, hops: Array(route.hops[...i]), amount: units)
            guard let call = ask.call, let answer = try? await aggregate(net, [call]).first,
                  let out = YourAccountSwap.amountOut(route.venue.kind, ok: answer.ok, data: answer.data) else { return nil }
            units = out
        }
        return units
    }

    /// **ONE QUOTE, ASKED ONCE.** The sentence's quote, its
    /// preview's and signing's assembly asked the pools for the same swap one
    /// after another, two to four round trips over Tor each; a quote younger
    /// than `quoteLife` is taken again. Never older: the preview, asked again
    /// every 40 seconds, asks the pools afresh, and every quote signed is
    /// still simulated against the chain first.
    static let quoteLife: TimeInterval = 20
    private static let quotes = Quotes()

    private actor Quotes {
        private var kept: [String: (quote: YourAccountSwap.Quote, at: Date)] = [:]
        func fresh(_ key: String) -> YourAccountSwap.Quote? {
            kept = kept.filter { -$0.value.at.timeIntervalSinceNow < YourAccountChain.quoteLife }
            return kept[key]?.quote
        }
        func keep(_ quote: YourAccountSwap.Quote, _ key: String) { kept[key] = (quote, Date()) }
    }

    @MainActor private static var ethPrices: [Int: (price: Double, at: Date)] = [:]
    /// A token's pool price, kept a minute as ETH's is: Move
    /// reads the holdings again on every return, and each price was two to
    /// four rounds over Tor.
    @MainActor private static var tokenPrices: [String: (price: Double, at: Date)] = [:]

    /// **A DOLLAR PRICE OFF THE POOLS (was Relay's price API).**
    /// ETH: what 0.01 ETH buys of the network's dollar, times a hundred, kept
    /// a minute. Any other token: what one whole token buys of ETH, at that.
    /// The pools' own fee and depth are in it, so it is what the token would
    /// fetch, never more. nil where nothing trades it.
    @MainActor
    static func exchangePrice(_ net: Network, _ token: YourAccountOp.Token) async -> Double? {
        guard let book = YourAccountSwap.book(net.chainId), !net.isTest else { return nil }
        if YourAccountDemo.isOn { return YourAccountDemo.price(token) }
        let contract = token.contract?.lowercased()
        let key = contract.map { "\(net.chainId)|\($0)" }
        if let key, let kept = tokenPrices[key], kept.at.timeIntervalSinceNow > -60 { return kept.price }
        // The token's rate in ETH and ETH's in dollars are asked at once, and
        // neither reads its pools' fees: a price needs only the answer.
        let one = "1" + String(repeating: "0", count: max(token.decimals, 0))
        async let inETH: YourAccountSwap.Priced? = contract == nil ? nil
            : try? await bestRoute(net, sell: contract ?? "", buy: book.weth, amount: one, fees: false)
        let ethPrice: Double
        if let kept = ethPrices[net.chainId], kept.at.timeIntervalSinceNow > -60 {
            ethPrice = kept.price
        } else {
            let dollar = YourAccountOp.dollar(on: net)
            guard let r = try? await bestRoute(net, sell: book.weth, buy: dollar.contract?.lowercased() ?? "",
                                               amount: "10000000000000000", fees: false),
                  let units = Double(r.out) else { return nil }
            ethPrice = units / pow(10, Double(dollar.decimals)) * 100
            guard ethPrice.isFinite, ethPrice > 0 else { return nil }
            ethPrices[net.chainId] = (ethPrice, .now)
        }
        guard let key else { return ethPrice }
        guard let r = await inETH, let wei = Double(r.out) else { return nil }
        let price = wei / 1e18 * ethPrice
        guard price.isFinite, price > 0 else { return nil }
        tokenPrices[key] = (price, .now)
        return price
    }
}
