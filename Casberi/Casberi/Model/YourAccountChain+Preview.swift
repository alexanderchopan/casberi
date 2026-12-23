import Foundation

/// **DETAILS: THIS EXACT OPERATION, BEFORE THE TAP (prd §1509 item 1).**
/// Move asks for a preview whenever its sentence settles: the same route
/// `MoveSentence.spend` will take, the same calls `transact` signs
/// (`assemble`), the same unsigned operation (`build`), simulated. What comes back is the fee ceiling, the nonce, what the
/// simulation found, the calls in words, the hash and the calldata.
///
/// The operation is kept for a minute (`Prepared`): signing these same
/// items on the same route in that time signs it as it stands — its quotes,
/// its gas, its fee — so the hash Raw transaction showed is the hash Face
/// ID signs. Later than that, signing assembles and prices afresh, as it
/// always did.
///
/// The demo's preview comes off its table (`YourAccountDemo`), never a node.
extension YourAccountChain {
    struct Preview: Equatable, Sendable {
        let network: Network
        let route: Prepared.Signs
        /// The most the operation can cost, in wei; nil when it could not be priced.
        let feeWei: String?
        /// The sequence the operation uses, under its own nonce key.
        let nonce: UInt64?
        let checked: YourAccountPreview.Checked
        let words: [YourAccountPreview.Step]
        let approvals: [YourAccountPreview.Approval]
        /// Each swap's sold amount and its pools, from the quote it signs.
        var sold: [YourAccountPreview.Sold] = []
        let hash: [UInt8]?
        let hashKind: YourAccountPreview.HashKind
        let callData: [UInt8]
        /// Why signing would be refused, in words: a fee the account cannot
        /// pay, a node that would not price it, no Signer where both sign.
        var refusal: String? = nil
        /// Your Signer signs this too: an account that needs both keys on
        /// this network (prd §1456).
        var signerSigns = false
        /// The fee comes from the account's USDC (prd §1780): the most it
        /// could take, in USDC's base units. `feeWei` is then no ETH of yours.
        var gasUSDC: String? = nil
        /// The refusal is a fee the account cannot pay: the ETH short on
        /// this network, in wei, so Move can offer the way to get it
        /// (2026-12-08).
        var shortETHWei: String? = nil
    }

    /// An operation built for a preview, kept for signing (prd §1509).
    struct Prepared: @unchecked Sendable {
        enum Signs: Equatable, Sendable { case owner, bothKeys }
        let items: [Item]
        let roundUp: RoundUpBuy?
        let route: Signs
        let op: YourAccountOp.Op
        let assembled: AssembledParts?
        let made: Date
        /// The module's own answer for `op` exactly, asked with the preview
        /// (prd §1605): signing this operation unchanged checks its hash
        /// against it with no round trip of its own.
        var moduleAnswer: (entry: YourAccountOp.Entry, bytes: [UInt8])? = nil

        /// How long a kept operation may be signed as it stands: inside
        /// it a gas price, a quote and a nonce have rarely moved; the nonce
        /// and the bytes are checked again anyway, and the calls simulated
        /// again.
        static let lifetime: TimeInterval = 60

        private static let store = Store()

        static func keep(_ p: Prepared) async { await store.put(p) }

        /// The kept operation for exactly these items on this route, fresh
        /// enough; taken, so it is signed at most once.
        ///
        /// **A PREVIEW STILL BEING MADE IS WAITED FOR (prd §1610).** A tap
        /// while the preview of these same items is reading took the long
        /// way and asked every one of its questions a second time; now it
        /// waits for that preview, up to `joinWait`, and signs what it made.
        static func take(_ items: [Item], roundUp: RoundUpBuy?, route: Signs) async -> Prepared? {
            let until = Date().addingTimeInterval(joinWait)
            while true {
                let (p, making) = await store.take(making: { same($0, items) }) { p in
                    same(p.items, items) && p.roundUp == roundUp && p.route == route
                        && Date().timeIntervalSince(p.made) < lifetime
                }
                if let p { return p }
                guard making, Date() < until, !Task.isCancelled else { return nil }
                try? await Task.sleep(for: .milliseconds(150))
            }
        }

        /// The longest a tap waits on a preview of its own items.
        static let joinWait: TimeInterval = 20

        /// A preview of `items` is being made; `end` when it is done, kept or not.
        static func begin(_ items: [Item]) async -> UUID { await store.begin(items) }
        static func end(_ id: UUID) async { await store.end(id) }

        /// The same transaction, whatever ids its lines carry: the sentence's
        /// line being filled is a new value every time it is read. A swap's
        /// quote is not compared — signing a kept preview signs the preview's
        /// own quote, asked of the pools with it.
        static func same(_ a: [Item], _ b: [Item]) -> Bool {
            guard a.count == b.count else { return false }
            return zip(a, b).allSatisfy { x, y in
                switch (x, y) {
                case (.send(let p), .send(let q)):
                    p.network == q.network && p.token == q.token && p.amount == q.amount
                        && p.to.lowercased() == q.to.lowercased() && p.toName == q.toName
                case (.swap(let s), .swap(let t)):
                    s.network == t.network && s.sell == t.sell && s.buy == t.buy && s.amount == t.amount && s.to == t.to
                default:
                    false
                }
            }
        }

        private actor Store {
            private var kept: Prepared?
            private var making: [UUID: [Item]] = [:]
            func put(_ p: Prepared) { kept = p }
            func begin(_ items: [Item]) -> UUID {
                let id = UUID()
                making[id] = items
                return id
            }
            func end(_ id: UUID) { making[id] = nil }
            /// The kept operation if it matches, and whether a preview of
            /// these items is still being made.
            func take(making same: ([Item]) -> Bool, where matches: (Prepared) -> Bool) -> (Prepared?, Bool) {
                if let p = kept, matches(p) {
                    kept = nil
                    return (p, false)
                }
                return (nil, making.values.contains(where: same))
            }
        }
    }

    /// What signing `items` would do now, without signing. Never throws: a
    /// refusal is the preview's `refusal`, said in Details and the line.
    static func preview(_ items: [Item], account: String, roundUp: RoundUpBuy?) async -> Preview? {
        guard let net = items.first?.network, items.allSatisfy({ $0.network == net }) else { return nil }
        if YourAccountDemo.isDemo(account) { return demoPreview(items, on: net) }
        // **A PREVIEW ENDS (owner, 2026-12-18, ETH on Base to Ethereum sat
        // on "Checking" past 90 seconds).** Every read had its own timeout,
        // but a dozen of them in a row over Tor, the pricing a minute twice
        // per bundler, added up to minutes with nothing said. One deadline
        // over the whole; past it, the step that did not answer is named.
        let step = PreviewStep()
        let began = Date()
        let p = await deadline(previewDeadline) {
            await $previewStep.withValue(step) {
                await previewBody(items, account: account, roundUp: roundUp, net: net)
            }
        } late: {
            Preview(network: net, route: .owner, feeWei: nil, nonce: nil, checked: .notChecked, words: [],
                    approvals: [], hash: nil, hashKind: .eip712, callData: [], refusal: step.late(on: net))
        }
        NSLog("movePreview| %@ %@ %.1fs%@", net.name, step.now.rawValue, Date().timeIntervalSince(began),
              p?.refusal == nil ? "" : " refused")
        return p
    }

    /// The step the preview running in this task is on.
    @TaskLocal static var previewStep: PreviewStep?

    /// How long a preview may take before it is called off (2026-12-18).
    static let previewDeadline: TimeInterval = 30

    private static func previewBody(_ items: [Item], account: String, roundUp: RoundUpBuy?, net: Network) async -> Preview? {
        previewStep?.now = .quoting
        let making = await Prepared.begin(items)
        defer { Task { await Prepared.end(making) } }
        let route: Prepared.Signs = .owner
        // What assembling wrote, kept for a refusal after it: the bundler
        // refusing to price the operation still leaves Details the calls in
        // words, the pools and the simulation's verdict (prd §1545).
        var written: Assembled?
        do {
            let parts = try await assemble(items, account: account, roundUp: roundUp)
            written = parts.assembled
            let a = parts.assembled
            previewStep?.now = .reading
            let entry: YourAccountOp.Entry = a.deployed ? try await knownEntry(net, account) : .module4337
            // Who signs beside this phone: the one `operate` asks itself when
            // the account needs both keys.
            var coSigner: String?
            if a.deployed, entry == .adapter, try await knownThreshold(net, account) >= 2 {
                // `operate` refuses this at signing; say so now.
                guard let first = try await knownSigners(net, account).first else {
                    return empty(a, route: route, refusal: String(localized: "Your co-signer signs this too, and none is on \(net.name)"))
                }
                coSigner = first
            }
            // What can pay the fee is read while the operation is priced:
            // neither waits on the other.
            async let canPay = held(net, account: account, deployed: a.deployed)
            previewStep?.now = .pricing
            let built = try await build(net, account: account, deployed: a.deployed, entry: entry, calls: a.calls,
                                        rotateTo: a.nextKey, signerOwner: a.signer.owner, coSignerOwner: coSigner)
            // Short at the bundler's fast price, its slow one (prd §2072):
            // fitted before the hash is asked, since the fee is in it.
            let paying = await canPay
            let sentETH = a.payments.filter { $0.token.contract == nil }.reduce("0") { YourAccountOp.sum($0, $1.amount) }
            let op = await fitted(built, on: net, ethOut: sentETH, held: paying)
            let fee = op.maxCost.map(String.init)
            // The module asked for this operation's hash now, beside the
            // balances (prd §1605), so the tap need not ask it.
            async let answer = try? moduleAnswer(net, entry: entry, op: op)
            var refusal = short(a.payments, fee: fee, held: paying, net: net, deployed: a.deployed)
            let shortWei: String? = {
                guard refusal != nil, let fee else { return nil }
                let out = a.payments.filter { $0.token.contract == nil }.reduce("0") { YourAccountOp.sum($0, $1.amount) }
                return YourAccountOp.difference(YourAccountOp.sum(out, fee), paying ?? "0")
            }()
            // Short of ETH for the fee, on a network where it can come from
            // USDC (prd §1780, §2075): no refusal, and the fee line says so.
            var gasUSDC: String?
            if refusal != nil, net.usdcGas != nil || net.pimlicoGas != nil {
                let dollar = YourAccountOp.dollar(on: net).contract?.lowercased()
                let ethOut = a.payments.filter { $0.token.contract == nil }.reduce("0") { YourAccountOp.sum($0, $1.amount) }
                let usdcOut = a.payments.filter { $0.token.contract?.lowercased() == dollar }.reduce("0") { YourAccountOp.sum($0, $1.amount) }
                switch await gasPreview(net, account: account, deployed: a.deployed, entry: entry, calls: a.calls,
                                        rotateTo: a.nextKey, signerOwner: a.signer.owner, coSignerOwner: coSigner,
                                        ethOut: ethOut, usdcOut: usdcOut, usdcIn: a.dollarIn) {
                case .pays(let cost): refusal = nil; gasUSDC = cost
                case .short(let why): refusal = why
                case nil: break
                }
            }
            // A preview the sentence has moved past is never kept: it would
            // take the place of the one now on screen.
            if !Task.isCancelled {
                await Prepared.keep(Prepared(items: items, roundUp: roundUp, route: route, op: op, assembled: parts, made: Date(),
                                             moduleAnswer: (await answer).map { (entry: entry, bytes: $0) }))
            }
            return Preview(network: net, route: route, feeWei: fee, nonce: op.nonce, checked: a.simulated.checked,
                           words: a.words, approvals: a.approvals, sold: a.sold, hash: YourAccountOp.safeOpHash(op, chainId: net.chainId),
                           hashKind: .eip712, callData: op.callData, refusal: refusal, signerSigns: coSigner != nil,
                           gasUSDC: gasUSDC, shortETHWei: refusal != nil ? shortWei : nil)
        } catch let failure as Failure {
            if let written { return empty(written, route: route, refusal: failure.message) }
            return Preview(network: net, route: route, feeWei: nil, nonce: nil, checked: .notChecked, words: [],
                           approvals: [], hash: nil, hashKind: .eip712, callData: [], refusal: failure.message)
        } catch {
            return Preview(network: net, route: route, feeWei: nil, nonce: nil, checked: .notChecked, words: [],
                           approvals: [], hash: nil, hashKind: .eip712, callData: [], refusal: String(localized: "\(net.name) did not answer"))
        }
    }

    /// The step a preview is on, so a preview called off says which one did
    /// not answer, and the log says where a slow one spent its time.
    final class PreviewStep: @unchecked Sendable {
        enum Step: String { case quoting, reading, pricing }
        private let lock = NSLock()
        private var step: Step = .quoting
        var now: Step {
            get { lock.lock(); defer { lock.unlock() }; return step }
            set { lock.lock(); step = newValue; lock.unlock() }
        }
        func late(on net: Network) -> String {
            switch now {
            case .quoting: String(localized: "The quote did not come back in time. Try again.")
            case .reading: String(localized: "\(net.name) did not answer in time. Try again.")
            case .pricing: String(localized: "The fee on \(net.name) did not come back in time. Try again.")
            }
        }
    }

    /// `op`'s answer, or `late()`'s once `seconds` pass, whichever is first;
    /// the work is cancelled when it is late or its caller moves on.
    static func deadline<T>(_ seconds: TimeInterval, _ op: @escaping () async -> T,
                            late: @escaping () -> T) async -> T {
        let once = DeadlineOnce(), box = DeadlineTasks()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (c: CheckedContinuation<T, Never>) in
                box.work = Task {
                    let v = await op()
                    if once.take() { box.timer?.cancel(); c.resume(returning: v) }
                }
                box.timer = Task {
                    try? await Task.sleep(for: .seconds(seconds))
                    guard !Task.isCancelled, once.take() else { return }
                    box.work?.cancel()
                    c.resume(returning: late())
                }
            }
        } onCancel: {
            box.work?.cancel()
        }
    }

    private static func empty(_ a: Assembled, route: Prepared.Signs, refusal: String) -> Preview {
        Preview(network: a.net, route: route, feeWei: nil, nonce: nil, checked: a.simulated.checked, words: a.words,
                approvals: a.approvals, sold: a.sold, hash: nil, hashKind: .eip712, callData: [], refusal: refusal)
    }

    /// `operate`'s own balance rule, said before the tap: ETH for what is
    /// sent and the most the fee can be.
    private static func short(_ payments: [YourAccountOp.Payment], fee: String?, held: String?, net: Network,
                              deployed: Bool = true) -> String? {
        guard let fee, var held else { return nil }
        #if DEBUG
        // `-moveSimulateETH` (prd §1542): the same pretended balance the
        // simulation runs with, so Details can be seen; `transact` still refuses.
        if let pretended = simulatedETH { held = pretended }
        #endif
        let out = payments.filter { $0.token.contract == nil }.reduce("0") { YourAccountOp.sum($0, $1.amount) }
        let need = YourAccountOp.sum(out, fee)
        guard !YourAccountOp.atMost(need, held) else { return nil }
        return shortOfETH(need: need, held: held, on: net, deployed: deployed)
    }

    /// What can pay a fee: the account's ETH and, once it is on the network,
    /// the fee already paid in, read at once; nil when no node answered.
    private static func held(_ net: Network, account: String, deployed: Bool) async -> String? {
        async let eth = balance(net, YourAccountOp.eth, of: account)
        async let deposit = deployed ? feeDeposit(net, of: account) : "0"
        guard let eth = await eth else { return nil }
        return YourAccountOp.sum(eth, await deposit)
    }

    // MARK: - The demo (§1475)

    /// The demo's preview off its table: its fee, its nonce, the calls in
    /// words, and a real SafeOp over its sends, so Raw transaction shows the
    /// encoders' own bytes. Nothing is asked of any node.
    private static func demoPreview(_ items: [Item], on net: Network) -> Preview {
        typealias Words = YourAccountPreview
        func figure(_ units: String, _ token: YourAccountOp.Token) -> String { YourAccountOp.spoken(units, decimals: token.decimals) }
        var calls: [YourAccountOp.Call] = []
        var words: [Words.Step] = []
        var approvals: [Words.Approval] = []
        var least: (String, YourAccountOp.Token)?
        var sold: [Words.Sold] = []
        for item in items {
            switch item {
            case .send(let p):
                if let c = YourAccountOp.call(for: p) { calls.append(c) }
                words.append(Words.send(figure(p.amount, p.token), p.token.symbol, to: p.toName ?? Words.short(p.to)))
            case .swap(let s) where s.quote.wrap != nil:
                // WETH and ETH one for one (prd §1559): the one call, its words.
                if let w = s.quote.wrap {
                    calls += s.quote.calls.compactMap(YourAccountSwap.accountCall)
                    words.append(Words.wrap(w, figure(s.amount, s.sell)))
                    least = (least.map { YourAccountOp.sum($0.0, s.amount) } ?? s.amount, s.buy)
                    sold.append(Words.Sold(token: s.sell, amount: s.amount, route: nil, wrap: w))
                }
            case .swap(let s):
                let venue = s.quote.route?.venue
                if let contract = s.sell.contract, let router = venue?.router,
                   let approve = YourAccountSwap.approvalCalls([(contract, router, s.amount)])?.first {
                    calls.insert(approve, at: approvals.count)
                    approvals.append(Words.Approval(figure: figure(s.amount, s.sell), symbol: s.sell.symbol,
                                                    spender: venue?.exchange ?? "Uniswap"))
                }
                words.append(Words.swap(figure(s.amount, s.sell), s.sell.symbol, atLeast: figure(s.quote.minimumBuy, s.buy), s.buy.symbol,
                                        on: venue?.exchange ?? "Uniswap"))
                least = (least.map { YourAccountOp.sum($0.0, s.quote.minimumBuy) } ?? s.quote.minimumBuy, s.buy)
                sold.append(Words.Sold(token: s.sell, amount: s.amount, route: s.quote.route, across: s.quote.across))
            }
        }
        words = approvals.map { Words.approve($0.figure, $0.symbol, to: $0.spender) } + words
        words.append(Words.rotate(to: YourAccountDemo.previewKey))
        let key = YourAccountDemo.previewKeyXY
        let callData = YourAccountOp.callData(calls: calls, rotateTo: key) ?? []
        var op = YourAccountOp.Op(sender: YourAccountDemo.address, nonce: YourAccountDemo.previewNonce,
                                  factory: nil, factoryData: [], callData: callData)
        op.verificationGasLimit = 420_000
        op.callGasLimit = 140_000
        op.preVerificationGas = 60_000
        op.maxFeePerGas = YourAccountDemo.previewMaxFee(on: net)
        op.maxPriorityFeePerGas = op.maxFeePerGas / 10
        // The demo's refusing address: its token refuses the transfer, as a
        // blacklisted recipient's USDC does (canvas figure 9).
        let refused = items.enumerated().first { _, item in
            if case .send(let p) = item { return p.to.lowercased() == YourAccountDemo.refusing }
            return false
        }
        var checked: YourAccountPreview.Checked = least.map { .returnsAtLeast($0.0, $0.1) } ?? .lands
        if let (n, item) = refused, case .send(let p) = item {
            checked = .fails(call: n, token: p.token.symbol, reason: "Blacklistable: account is blacklisted")
        }
        return Preview(network: net, route: .owner, feeWei: op.maxCost.map(String.init), nonce: op.nonce,
                       checked: checked, words: words, approvals: approvals,
                       sold: sold, hash: YourAccountOp.safeOpHash(op, chainId: net.chainId), hashKind: .eip712, callData: callData)
    }
}

/// `deadline`'s one resume: whichever of the work and the clock is first.
private final class DeadlineOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false
    func take() -> Bool { lock.lock(); defer { lock.unlock() }; if done { return false }; done = true; return true }
}

/// `deadline`'s two tasks, so each can cancel the other.
private final class DeadlineTasks: @unchecked Sendable {
    var work: Task<Void, Never>?
    var timer: Task<Void, Never>?
}
