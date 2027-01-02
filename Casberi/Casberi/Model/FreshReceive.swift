import Foundation
import Observation
import SwiftData

/// **RECEIVE TO A FRESH ADDRESS.** The book of fresh
/// addresses and the watch on them.
///
/// Receive with the Private switch on shows the newest address of the
/// current private root (`current`); New address makes the next (`make`).
/// Each look (`check`, while Receive's private sentence shows, while
/// Holdings shows its Private section, and from the background watch,
/// at most every 15 s) asks Sepolia what each watched address holds; what
/// arrived and is worth moving goes into your private balance at once:
///
/// 1. the pool's terms for ETH (`Entrypoint.assets`) and the fees;
/// 2. the deposit planned out of what arrived (`FreshAddress.plan`: the
///    gas comes out of it, the address keeps nothing but dust);
/// 3. the current root's account opens (no prompt: money only goes IN),
///    the deposit is proved for it (an ordinary `prepareDeposit`: the note
///    is yours), checked against the plan and the gas estimate, signed by
///    the FRESH address's key and sent from it;
/// 4. the note is kept waiting for approval (Holdings' "ETH, moving in"),
///    and one Activity row lands, as a deposit's does.
///
/// **A new phone walks them back (`restore`):** every address of
/// a root this phone has no book for is asked its balance and nonce, in
/// order, until twenty in a row were never used (`PrivateRoot.nextBatch`);
/// what was paid and never moved is moved by the next look.
///
/// **On Ethereum** the same, in every build: what arrives goes
/// into ppETH (earning), its gas out of what arrived, the address's
/// key from the private root signing its own deposit (`FreshSigner`, only
/// a router's deposit or a token's approval of its router); USDC moves too,
/// its gas paid out of your private ETH. Sepolia stays DEBUG's. The demo
/// makes no address and reaches nothing.
@MainActor
@Observable
final class FreshReceive {
    static let shared = FreshReceive()

    private static let key = "freshAddresses.v1"
    /// The roots whose addresses this phone has walked, by
    /// "root" on Sepolia and "root:chain" elsewhere. v1 also marked a root
    /// whose addresses were never asked about (one in the book stood in for
    /// the walk), so it is not read: each such root walks once more.
    private static let walkedKey = "freshAddresses.walked.v2"

    private(set) var entries: [FreshAddress.Entry]
    /// Why the last look or move failed, in the line's words.
    private(set) var failure: String?
    /// The root new addresses come from, read in a task (never in a body).
    private(set) var rootID: String?
    /// The network an address's ETH is on its way home from, by entry id
    /// (`FreshReceive+Home`).
    var homeMoving: [String: String] = [:]
    /// "<symbol>|<network>" for an address whose dollar there waits for a
    /// little ETH to pay its move.
    var homeNeedsGas: [String: String] = [:]
    @ObservationIgnored private var looking = false
    @ObservationIgnored private var looked: Date = .distantPast
    /// Whose turn it is among the older addresses. A background pass is often
    /// a new launch, so it starts anywhere, never always at the same ones.
    @ObservationIgnored private var turn = Int.random(in: 0..<1024)
    @ObservationIgnored private var walked: Set<String> = []
    @ObservationIgnored private var walking = false

    private init() {
        entries = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([FreshAddress.Entry].self, from: $0) } ?? []
        walked = Set(UserDefaults.standard.data(forKey: Self.walkedKey)
            .flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? [])
        // A move cannot outlive the app: one under way when it ended is
        // looked at again, as a failed one is.
        entries = entries.map { entry in
            guard case .moving(let amount) = entry.state else { return entry }
            var next = entry
            next.state = .failed(amount: amount)
            return next
        }
    }

    /// Where Receive shows a fresh address now: Ethereum, or in a DEBUG
    /// build Sepolia unless `-privateNetwork ethereum`. Nil with
    /// the kill switch off.
    var network: PrivacyNetwork? { PrivacyNetwork.current(debugAsks: PrivateMove.debugNetwork) }

    /// The address Receive shows: the newest of the current root's on this
    /// network (before the root is read, the newest on this network).
    var current: FreshAddress.Entry? {
        let chain = network?.chainId ?? PrivacyNetwork.sepolia.chainId
        let here = entries.filter { $0.network == chain }
        let mine = rootID.map { id in here.filter { $0.root == id } } ?? here
        return mine.max { ($0.made, $0.index) < ($1.made, $1.index) }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        DefaultsWrite.set(data, forKey: Self.key)
    }

    private func set(_ id: String, _ state: FreshAddress.State, symbol: String? = nil) {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[i].state = state
        entries[i].symbol = symbol
        save()
        // A move under way or made answers an earlier failure: Receive drew
        // "The move in could not be prepared" over the address's own
        // "being checked" once a retry had worked (2026-11-23).
        switch state {
        case .moving, .sent, .moved: failure = nil
        default: break
        }
    }

    /// The first address of the current root on this network, when there is none yet.
    func ensureCurrent() {
        guard !DemoMode.isActive, network != nil else { return }
        rootID = try? PrivateRootKey.ensure()
        if current == nil || current?.root != rootID { _ = make() }
    }

    /// New address: the next index of the current root, derived on the
    /// phone, never used before on any network (one index per address). None
    /// for a root from another phone until its addresses are walked back:
    /// counted from an empty book, it would be one already paid.
    @discardableResult
    func make() -> FreshAddress.Entry? {
        guard !DemoMode.isActive, let network else { return nil }
        do {
            let root = try PrivateRootKey.ensure()
            rootID = root
            guard PrivateRootKey.madeHere(root) || walked.contains(walkKey(root, network)) else {
                failure = Self.restoring
                Task { await restore() }
                return nil
            }
            let index = FreshAddress.nextIndex(entries, root: root)
            let entry = FreshAddress.Entry(index: index, address: try FreshSigner.address(index, root: root),
                                           made: Date(), state: .waiting, root: root,
                                           chainId: network.isTest ? nil : network.chainId)
            entries.append(entry)
            save()
            failure = nil
            privateLog("freshAddress| made | %@ | %@ | %u | %@", network.name, root, index, entry.address)
            return entry
        } catch {
            failure = String(localized: "No new address could be made")
            privateLog("freshAddress| make failed | %@", String(describing: error))
            return nil
        }
    }

    /// The index of an address for one private send's refund. A payer may hold
    /// the address Receive gives, copied and not yet paid: a refund sent there
    /// would show them that private send. So the refund's is new, and the next
    /// is made right after it, which makes it never the newest, the only one
    /// Receive copies. It is watched, moved in and walked back as any other.
    private func makeForRefund(_ root: String) -> UInt32? {
        guard let refund = make(), refund.root == root, make() != nil else { return nil }
        return refund.index
    }

    /// One look at every watched address; a move for each that was paid
    /// enough. At most every 15 s unless `force`. `force` is a person
    /// looking (Receive or Holdings open): only then may a USDC move spend a
    /// little private ETH on its gas, which asks for you.
    func check(context: ModelContext, force: Bool = false) async {
        guard !DemoMode.isActive, !looking, force || Date().timeIntervalSince(looked) > 15 else { return }
        let watched = FreshAddress.watched(entries, turn: turn)
        // A private send's refund is looked for whether or not Receive was
        // ever opened: with no address given out yet, it waited unseen.
        let refunds = network?.chainId == FreshTx.homeChain && !PrivateSendAway.watched.isEmpty
        guard !watched.isEmpty || refunds else { return }
        turn += 1
        looking = true
        looked = Date()
        defer { looking = false }
        // What Across gave back to a private send's sender goes on to an
        // address of its own, and from it into your private balance.
        if refunds { await PrivateSendAway.lookRefunds(root: current?.root ?? PrivateRootKey.currentID, receive: makeForRefund) }
        for entry in watched {
            // A failed move is tried again when Receive opens, never by
            // itself every 15 s.
            if case .failed = entry.state, !force { continue }
            guard !Task.isCancelled else { return }
            guard let network = PrivacyNetwork.forChain(entry.network) else { continue }
            // What it was paid on Base or Robinhood goes home first.
            await lookHome(entry, network: network)
            // A transaction out for it is asked about first, and nothing new
            // is sent for it while it may still land (findings 2 and 6).
            if case .sent(let amount, let tx, let step, let nonce, let at) = entry.state {
                await resolveSent(entry, amount: amount, tx: tx, step: step, nonce: nonce, at: at, network: network, context: context)
                continue
            }
            guard let balance = try? await PrivateRPC.decimal(network, "eth_getBalance", [entry.address, "latest"]) else { continue }
            if network.isTest {
                #if DEBUG
                privateLog("privateWatch| fresh | %@ | %@ wei", YourAccount.short(entry.address), balance)
                guard balance != "0" else { continue }
                await look(entry, balance: balance, context: context)
                #endif
                continue
            }
            // On Ethereum a fresh address may be paid USDC too.
            let usdcPool = network.yield.first { !$0.native }
            let usdc = usdcPool == nil ? "0" : ((try? await PrivateRPC.tokenBalance(network, token: usdcPool!.underlying, of: entry.address)) ?? "0")
            privateLog("privateWatch| fresh | %@ | %@ | %@ wei | %@ USDC units", network.name, YourAccount.short(entry.address), balance, usdc)
            // **ETH AND USDC ARE LOOKED AT APART (the review of 2026-10-26,
            // finding 4):** USDC under the pool's smallest deposit (dust) no
            // longer hides the ETH beside it. ETH moves first when it is
            // enough on its own; USDC's own look then reads what ETH is left
            // for its gas.
            switch FreshAddress.lookOrder(eth: balance, usdc: usdc, usdcPool: usdcPool != nil) {
            case .nothing:
                // Any other token moves into Railgun.
                await lookRailgunTokens(entry, eth: balance, network: network, interactive: force, context: context)
            case .eth:
                await lookEthereum(entry, balance: balance, network: network, context: context)
            case .usdc:
                await lookToken(entry, pool: usdcPool!, held: usdc, eth: balance, network: network, interactive: force, context: context)
            case .both:
                // **THE TOKEN FIRST WHILE THE ADDRESS'S OWN ETH PAYS ITS GAS.**
                // ETH moved first took the gas with it and
                // left the USDC waiting on private ETH. The ETH that is left
                // moves on the next look, from what the chain says then.
                let cap = (try? await PrivateRPC.fees(network))?.maxFee
                let least = await minimumBudget(usdcPool!, on: network)
                if let cap, FreshAddress.tokenGoesFirst(eth: balance, token: usdc, tokenMinimum: least, maxFee: String(cap)) {
                    NSLog("freshAddress| token first | %@ | %u | its own ETH pays", network.name, entry.index)
                    await lookToken(entry, pool: usdcPool!, held: usdc, eth: balance, network: network, interactive: force, context: context)
                    continue
                }
                let moved = await lookEthereum(entry, balance: balance, network: network, context: context)
                // ETH that moved took the address's nonce and its balance: the
                // USDC is looked at next time, from what the chain says then.
                if !moved, let fresh = entries.first(where: { $0.id == entry.id }), !fresh.isSent {
                    await lookToken(fresh, pool: usdcPool!, held: usdc, eth: balance, network: network, interactive: force, context: context)
                }
            }
        }
    }

    /// What Pay the gas sends this address: read now, from the
    /// chain's own fees and what the address holds. Nil when it cannot be
    /// read, or nothing is short.
    func gasToPay(_ entry: FreshAddress.Entry) async -> String? {
        guard let network = PrivacyNetwork.forChain(entry.network), !network.isTest,
              let fees = try? await PrivateRPC.fees(network),
              let held = try? await PrivateRPC.decimal(network, "eth_getBalance", [entry.address, "latest"]) else { return nil }
        return FreshAddress.gasToPay(ethHeld: held, maxFee: String(fees.maxFee))
    }

    // MARK: - A new phone

    private func walkKey(_ root: String, _ network: PrivacyNetwork) -> String {
        network.isTest ? root : "\(root):\(network.chainId)"
    }

    private func markWalked(_ key: String?) {
        if let key { walked.insert(key) } else { walked = [] }
        if let data = try? JSONEncoder().encode(walked.sorted()) { DefaultsWrite.set(data, forKey: Self.walkedKey) }
    }

    /// What Copy says while the walk goes on.
    private static var restoring: String { String(localized: "Restoring Privacy Pools") }

    /// Walks back the addresses of every root this phone holds and has not
    /// walked on this network: asks each address its balance and nonce
    /// through Tor (and on Ethereum its USDC), in batches to the gap limit,
    /// and keeps what the walk found beside what the book has. A walk that
    /// could not finish (Tor, the node) is walked again next time.
    func restore() async {
        guard !DemoMode.isActive, !walking, let network else { return }
        let pending = PrivateRootKey.roots().filter { !walked.contains(walkKey($0.id, network)) && !PrivateRootKey.madeHere($0.id) }
        guard !pending.isEmpty else { return }
        let store = PrivateMoneyStore.shared
        walking = true
        store.beginRestore()
        defer {
            walking = false
            store.endRestore()
            if failure == Self.restoring { failure = nil }
        }
        let usdcPool = network.isTest ? nil : network.yield.first { !$0.native }
        for (root, _) in pending {
            let started = Date()
            var seen: [PrivateRoot.Seen] = []
            var addresses: [UInt32: String] = [:]
            while let batch = PrivateRoot.nextBatch(seen) {
                guard !Task.isCancelled else { return }
                let looked = await withTaskGroup(of: (UInt32, String, PrivateRoot.Seen?).self) { group in
                    for i in batch {
                        group.addTask { @MainActor in
                            guard let address = try? FreshSigner.address(i, root: root) else { return (i, "", nil) }
                            async let balance = PrivateRPC.decimal(network, "eth_getBalance", [address, "latest"])
                            async let nonce = PrivateRPC.decimal(network, "eth_getTransactionCount", [address, "latest"])
                            async let token = usdcPool == nil ? "0" : PrivateRPC.tokenBalance(network, token: usdcPool!.underlying, of: address)
                            guard let b = try? await balance, let n = try? await nonce, let t = try? await token else { return (i, address, nil) }
                            // A token paid counts as paid: the walk keeps the address.
                            return (i, address, .init(index: i, balance: b == "0" && t != "0" ? "1" : b, nonce: Int(n) ?? 0))
                        }
                    }
                    var out: [(UInt32, String, PrivateRoot.Seen?)] = []
                    for await r in group { out.append(r) }
                    return out
                }
                guard looked.allSatisfy({ $0.2 != nil }) else {
                    NSLog("privateWatch| restore | %@ | %@ | the node did not answer for every address; walked again next time", network.name, root)
                    return
                }
                for (i, address, s) in looked { addresses[i] = address; seen.append(s!) }
                seen.sort { $0.index < $1.index }
            }
            let book = PrivateRoot.restored(seen)
            entries = FreshAddress.joined(entries, walk: book, root: root, chainId: network.isTest ? nil : network.chainId, at: started) {
                addresses[$0] ?? (try? FreshSigner.address($0, root: root))
            }
            save()
            markWalked(walkKey(root, network))
            NSLog("privateWatch| restore | %@ | %@ | %d asked | %d used | %d in the book | %d s", network.name, root, seen.count,
                  seen.filter(\.used).count, book.count, Int(Date().timeIntervalSince(started)))
        }
        rootID = PrivateRootKey.currentID
    }

    // MARK: - A move on Ethereum

    /// The pool's smallest budget in the token, today: its minimum in shares
    /// (`Entrypoint.assets`) at the share's live rate.
    func minimumBudget(_ pool: PrivacyNetwork.YieldPool, on network: PrivacyNetwork) async -> String? {
        guard let config = await PrivateOnEthereum.terms(pool), config.enabled,
              let answer = await PrivateOnEthereum.ethCall(to: pool.share, data: PrivateYield.exchangeRateCall),
              let rate = PrivateYield.word(answer, 0), rate != "0" else { return nil }
        return FreshAddress.minimumBudget(minimumShares: config.minimum, exchangeRate: rate, shareDecimals: pool.shareDecimals)
    }

    /// ETH at a fresh address on Ethereum: into ppETH, its gas out of what
    /// arrived, or "too little to move" under the pool's smallest deposit
    /// plus the gas (computed now, never a constant). True when a transaction
    /// went out for it (the USDC beside it is then looked at next time).
    @discardableResult
    private func lookEthereum(_ entry: FreshAddress.Entry, balance: String, network: PrivacyNetwork, context: ModelContext) async -> Bool {
        guard let pool = network.yieldPool(for: PrivateMove.eth), entry.root != nil else { return false }
        do {
            let fees = try await PrivateRPC.fees(network)
            guard let floor = await minimumBudget(pool, on: network) else { throw FreshFailure.terms }
            let plan = FreshAddress.yieldPlan(balance: balance, maxFee: String(fees.maxFee), minimumBudget: floor)
            privateLog("freshAddress| look | %@ | %u | balance %@ | too little below %@ | plan %@", network.name, entry.index, balance,
                  FreshAddress.tooLittleBelow(minimumBudget: floor, maxFee: String(fees.maxFee)) ?? "-",
                  plan.map { "\($0.budget) (+gas \($0.reserve))" } ?? "none")
            guard let plan else {
                if case .waiting = entry.state { set(entry.id, .tooLittle(amount: balance)) }
                return false
            }
            return await moveEthereum(entry, plan: plan, pool: pool, network: network, fees: fees, context: context)
        } catch {
            failure = PrivateMove.words(error, network: network)
            privateLog("freshAddress| look failed | %@", String(describing: error))
            return false
        }
    }

    /// The fresh address's deposit into ppETH. **Kept before it goes, never
    /// failed by a wait (the review of 2026-10-26, finding 2):** the note and
    /// `.sent` are written before the node is asked; a wait that ends leaves
    /// it `.sent`, and the next look asks the chain (`resolveSent`).
    private func moveEthereum(_ entry: FreshAddress.Entry, plan: FreshAddress.YieldPlan, pool: PrivacyNetwork.YieldPool,
                              network: PrivacyNetwork, fees: (tip: UInt64, maxFee: UInt64), context: ModelContext) async -> Bool {
        guard let root = entry.root else { return false }
        let started = Date()
        set(entry.id, .moving(amount: plan.budget))
        failure = nil
        var out: String?
        do {
            // Into the current root's account, owned by your account; no
            // prompt: money only goes in. One flow at a time through the
            // engine (finding 8): opened and proved together.
            let wanted = try PrivateOnEthereum.ensureAccount()
            guard let budget = PrivateMoney.hex(plan.budget) else { throw FreshFailure.planned }
            let (account, d) = try await PrivacyEngine.exclusive {
                try await PrivateOnEthereum.open(wanted, reason: nil)
                let account = try await PrivateOnEthereum.checkKeys(wanted)
                return (account, try await PrivacyEngine.shared.prepareYieldDeposit(tokenId: PrivateMove.eth, budget: budget))
            }
            guard FreshAddress.matchesYield(to: d.tx.to, value: d.tx.value, approvals: d.approvals.count, budget: plan.budget, pool: pool) else {
                throw FreshFailure.planned
            }
            let estimate = Int(try await PrivateRPC.decimal(network, "eth_estimateGas",
                                                            [["from": entry.address, "to": d.tx.to, "data": d.tx.data, "value": d.tx.value]])) ?? 0
            NSLog("freshAddress| proved | %@ | %u | %d ms | estimate %d of %d", network.name, entry.index, d.ms, estimate, FreshAddress.gasBudget)
            guard estimate > 0, estimate <= FreshAddress.gasBudget else { throw FreshFailure.gas(estimate) }
            let worth = PrivateMoney.decimal(hex: d.underlyingNeeded)
            let hash = try await FreshSigner.send(to: d.tx.to, data: d.tx.data, value: d.tx.value, index: entry.index, root: root,
                                                  from: entry.address, network: network, gas: FreshAddress.gasBudget,
                                                  tip: fees.tip, maxFee: fees.maxFee) { hash, nonce in
                out = hash
                keep(d, pool: pool, hash: hash, account: account, network: network)
                set(entry.id, .sent(amount: worth, tx: hash, step: .deposit, nonce: nonce, at: Date()))
            }
            if try await FreshSigner.landed(hash, on: network) {
                finish(entry, amount: worth, tx: hash, symbol: nil, network: network, context: context)
                privateLog("freshAddress| moved | %@ | %u | %@ | %@ wei | %d s", network.name, entry.index, hash, worth, Int(Date().timeIntervalSince(started)))
            } else {
                privateLog("freshAddress| sent, not yet seen | %@ | %u | %@ | asked again next look", network.name, entry.index, hash)
            }
            return true
        } catch {
            return failed(entry, amount: plan.budget, symbol: nil, out: out, error: error, network: network)
        }
    }

    /// A move that threw. Before its transaction was kept, or refused by the
    /// node, or reverted, it failed (the note kept for it goes); after, with
    /// no answer, it may still be out: it stays `.sent` for the chain to say.
    /// True when a transaction may be out.
    private func failed(_ entry: FreshAddress.Entry, amount: String, symbol: String?, out: String?, error: Error, network: PrivacyNetwork,
                        step: FreshAddress.SentStep? = nil) -> Bool {
        let notOut: Bool = switch error as? FreshSigner.Failure {
        case .refused, .reverted: true
        default: out == nil
        }
        guard notOut else {
            privateLog("freshAddress| sent, no answer | %@ | %u | %@ | asked again next look", network.name, entry.index, String(describing: error))
            return true
        }
        if let out, let note = PrivateMoneyStore.shared.notes.first(where: { $0.tx == out }) {
            PrivateMoneyStore.shared.remove(commitment: note.commitment)
        }
        set(entry.id, .failed(amount: amount), symbol: symbol)
        failure = (error as? FreshFailure).map { _ in String(localized: "The move did not match what arrived") }
            ?? Self.words(error, step: step, network: network)
        privateLog("freshAddress| move failed | %@ | %u | %@", network.name, entry.index, String(describing: error))
        return false
    }

    /// **USDC AT A FRESH ADDRESS, NO GATEKEEPER.** The address
    /// holds no ETH to move it, so your private ETH pays its gas: a relayed
    /// private withdrawal of just enough ETH to the fresh address (the pool
    /// to the address: nothing names your account), then the address
    /// approves its router and deposits the USDC into ppUSDC. Only while you
    /// look (the withdrawal spends private money: it asks for you), and only
    /// when the approved private ETH covers it and the relayer's fee; else
    /// the line says it arrived and needs a little private ETH to move.
    ///
    /// **THE GAS IS PAID ONCE (the review of 2026-10-26, finding 6):** the
    /// withdrawal is kept as `.sent(step: .gas)` before the relayer is
    /// asked, and while it may still land nothing is relayed again; the
    /// approval and the deposit are kept the same way (finding 2), and an
    /// approval already standing is not sent again.
    private func lookToken(_ entry: FreshAddress.Entry, pool: PrivacyNetwork.YieldPool, held: String, eth: String,
                           network: PrivacyNetwork, interactive: Bool, context: ModelContext) async {
        guard let root = entry.root, let ethPool = network.yieldPool(for: PrivateMove.eth) else { return }
        let symbol = pool.symbol
        var out: String?
        var step = FreshAddress.SentStep.gas
        let handed = PrivateOnEthereum.Handed()
        do {
            let fees = try await PrivateRPC.fees(network)
            guard let floor = await minimumBudget(pool, on: network) else { throw FreshFailure.terms }
            guard let have = Decimal(string: held), let least = Decimal(string: floor), have >= least else {
                // Under the pool's least is too little, whatever the address
                // said before: a failed or gas-waiting line whose money has
                // since moved leaves dust, and drew "Not moved yet · $0"
                // on Holdings (2026-11-23).
                switch entry.state {
                case .waiting, .failed, .needsGas: set(entry.id, .tooLittle(amount: held), symbol: symbol)
                default: break
                }
                return
            }
            guard let gas = FreshAddress.tokenGas(ethHeld: eth, maxFee: String(fees.maxFee)) else { return }
            if gas.shortfall != "0" {
                let store = PrivateMoneyStore.shared
                await store.readYield()
                let quote = await PrivateMove.relayerFee(ethPool, network: network)
                let spendable = Decimal(string: store.spendable(chainId: network.chainId, symbol: "ETH")) ?? 0
                let cost = (Decimal(string: gas.shortfall) ?? 0) + (Decimal(string: quote ?? "0") ?? 0)
                guard interactive, spendable >= cost else {
                    set(entry.id, .needsGas(amount: held), symbol: symbol)
                    privateLog("freshAddress| needs gas | %u | %@ %@ | short %@ wei | private ETH %@ | asked %@", entry.index, held, symbol,
                          gas.shortfall, PrivateMoney.plain(spendable), interactive ? "yes" : "no (background)")
                    return
                }
                let tx = try await payGas(entry, held: held, symbol: symbol, wei: gas.shortfall, quote: quote, handed: handed)
                out = tx
                set(entry.id, .sent(amount: held, tx: tx, step: .gas, nonce: nil, at: Date()), symbol: symbol)
                privateLog("freshAddress| gas from private ETH | %u | %@ wei | %@", entry.index, gas.shortfall, tx)
                guard try await FreshSigner.landed(tx, on: network) else {
                    privateLog("freshAddress| gas not yet seen | %u | %@ | asked again next look", entry.index, tx)
                    return
                }
            }
            out = nil
            step = .approve
            set(entry.id, .moving(amount: held), symbol: symbol)
            let wanted = try PrivateOnEthereum.ensureAccount()
            guard let budget = PrivateMoney.hex(held) else { throw FreshFailure.planned }
            let (account, d) = try await PrivacyEngine.exclusive {
                try await PrivateOnEthereum.open(wanted, reason: nil)
                let account = try await PrivateOnEthereum.checkKeys(wanted)
                return (account, try await PrivacyEngine.shared.prepareYieldDeposit(tokenId: pool.underlying, budget: budget))
            }
            let most = PrivateMoney.decimal(hex: d.maxUnderlyingIn)
            guard FreshAddress.matchesYield(to: d.tx.to, value: d.tx.value, approvals: d.approvals.count, budget: held, pool: pool),
                  (Decimal(string: most) ?? .greatestFiniteMagnitude) <= have,
                  let approve = FreshTx.approval(pool: pool, amount: most) else { throw FreshFailure.planned }
            // The approval first (its own transaction) unless one already
            // stands, then the deposit, estimated against the state it left.
            if !(await allowanceCovers(pool, owner: entry.address, amount: most, network: network)) {
                let approval = try await FreshSigner.send(to: approve.to, data: approve.data, value: "0x0", index: entry.index, root: root,
                                                          from: entry.address, network: network, gas: FreshTx.approveGas,
                                                          tip: fees.tip, maxFee: fees.maxFee) { hash, nonce in
                    out = hash
                    set(entry.id, .sent(amount: held, tx: hash, step: .approve, nonce: nonce, at: Date()), symbol: symbol)
                }
                guard try await FreshSigner.landed(approval, on: network, seconds: 120) else {
                    privateLog("freshAddress| approval not yet seen | %u | %@ | asked again next look", entry.index, approval)
                    return
                }
                out = nil
                set(entry.id, .moving(amount: held), symbol: symbol)
            }
            step = .deposit
            let estimate = Int(try await PrivateRPC.decimal(network, "eth_estimateGas",
                                                            [["from": entry.address, "to": d.tx.to, "data": d.tx.data, "value": d.tx.value]])) ?? 0
            guard estimate > 0, estimate <= FreshAddress.gasBudget else { throw FreshFailure.gas(estimate) }
            let worth = PrivateMoney.decimal(hex: d.underlyingNeeded)
            let hash = try await FreshSigner.send(to: d.tx.to, data: d.tx.data, value: d.tx.value, index: entry.index, root: root,
                                                  from: entry.address, network: network, gas: FreshAddress.gasBudget,
                                                  tip: fees.tip, maxFee: fees.maxFee) { hash, nonce in
                out = hash
                keep(d, pool: pool, hash: hash, account: account, network: network)
                set(entry.id, .sent(amount: worth, tx: hash, step: .deposit, nonce: nonce, at: Date()), symbol: symbol)
            }
            if try await FreshSigner.landed(hash, on: network) {
                finish(entry, amount: worth, tx: hash, symbol: symbol, network: network, context: context)
                privateLog("freshAddress| moved | %@ | %u | %@ | %@ %@ units", network.name, entry.index, hash, held, symbol)
            } else {
                privateLog("freshAddress| sent, not yet seen | %@ | %u | %@ | asked again next look", network.name, entry.index, hash)
            }
        } catch {
            // The relayer's own refusal means nothing was posted; any other
            // error once it was asked may mean it was (finding 6).
            if step == .gas, await handed.value, out != nil || !PrivateOnEthereum.nothingWent(error, handed: true) {
                privateLog("freshAddress| gas asked, no answer | %u | %@ | asked again next look", entry.index, String(describing: error))
                return
            }
            _ = failed(entry, amount: held, symbol: symbol, out: out, error: error, network: network, step: step)
        }
    }

    /// A token's gas out of your private ETH. Kept as `.sent` the moment the
    /// relayer is asked, so a withdrawal that may be out is never asked for
    /// twice; not sooner, or one that stopped on this phone (the fee, a Face
    /// ID cancelled) would read as on its way for an hour.
    private func payGas(_ entry: FreshAddress.Entry, held: String, symbol: String, wei: String, quote: String?,
                        handed: PrivateOnEthereum.Handed) async throws -> String {
        guard let quote else { throw YourAccountChain.Failure(message: String(localized: "Privacy Pools did not answer")) }
        let id = entry.id
        set(id, .moving(amount: held), symbol: symbol)
        return try await PrivateOnEthereum.send(token: PrivateMove.eth, amount: wei, to: entry.address,
                                                reason: String(localized: "Move \(symbol) to private"), gasQuote: quote, step: { s in
            guard case .sending = s else { return }
            await handed.mark()
            await self.set(id, .sent(amount: held, tx: "", step: .gas, nonce: nil, at: Date()), symbol: symbol)
        })
    }

    /// **A TOKEN'S MOVE NAMES ITS STEP (a tester's 1,000 USDC,
    /// 2026-11-16, read "The private account could not be opened" on every
    /// look, which says neither what failed nor what would help).** An
    /// engine failure `PrivateMove.words` has no words of its own for says
    /// which step stopped: the private ETH paying the gas, or the deposit.
    static func words(_ error: Error, step: FreshAddress.SentStep?, network: PrivacyNetwork) -> String {
        let said = PrivateMove.words(error, network: network)
        guard let step, error is PrivacyEngineWire.Failure, said.hasPrefix(PrivateMove.engineFallback) else { return said }
        return step == .gas ? String(localized: "Your private ETH could not pay its gas")
            : String(localized: "The move in could not be prepared")
    }

    /// **ANY OTHER TOKEN AT A FRESH ADDRESS MOVES INTO RAILGUN (Railgun ruling,
    /// item 7).** The listed tokens (`FreshTx.railgunTokens`: DAI, USDT,
    /// WBTC, WETH) are each
    /// asked by `balanceOf`; the first paid $10 worth or more moves. Your
    /// private ETH pays its gas, relayed, as USDC's does (no link to your
    /// account); then the address approves Railgun's proxy for exactly what
    /// arrived and shields it into your Railgun wallet, the shield prepared
    /// by your own engine. Ethereum only, where the engine ships.
    private func lookRailgunTokens(_ entry: FreshAddress.Entry, eth: String, network: PrivacyNetwork,
                                   interactive: Bool, context: ModelContext) async {
        guard RailgunPocket.available, network.chainId == FreshTx.railgunChain else { return }
        // A token no longer watched is still asked after at the address
        // that was seen holding it, and nowhere else.
        for token in FreshTx.railgunTokens + FreshTx.railgunRetired.filter({ $0.symbol == entry.symbol }) {
            guard let held = try? await PrivateRPC.tokenBalance(network, token: token.contract, of: entry.address),
                  (Decimal(string: held) ?? 0) > 0 else { continue }
            privateLog("privateWatch| fresh | %@ | %@ | %@ %@ units", network.name, YourAccount.short(entry.address), held, token.symbol)
            await lookRailgun(entry, token: token, held: held, eth: eth, network: network, interactive: interactive, context: context)
            return
        }
    }

    private func lookRailgun(_ entry: FreshAddress.Entry, token: FreshTx.RailgunToken, held: String, eth: String,
                             network: PrivacyNetwork, interactive: Bool, context: ModelContext) async {
        guard let root = entry.root, let ethPool = network.yieldPool(for: PrivateMove.eth) else { return }
        let symbol = token.symbol
        var out: String?
        var step = FreshAddress.SentStep.gas
        let handed = PrivateOnEthereum.Handed()
        do {
            let fees = try await PrivateRPC.fees(network)
            // The same $10 floor as moving in: less is not
            // worth its gas. No price, no floor to measure: not moved.
            let price = await MainnetPrices.prices(for: [symbol.lowercased()])[symbol.lowercased()]
            let units = (Decimal(string: held) ?? 0) / pow(10, token.decimals)
            guard let price, NSDecimalNumber(decimal: units).doubleValue * price >= RailgunRouting.floorUSD else {
                if case .waiting = entry.state { set(entry.id, .tooLittle(amount: held), symbol: symbol) }
                return
            }
            guard let gas = FreshAddress.railgunGas(ethHeld: eth, maxFee: String(fees.maxFee)) else { return }
            if gas.shortfall != "0" {
                let store = PrivateMoneyStore.shared
                await store.readYield()
                let quote = await PrivateMove.relayerFee(ethPool, network: network)
                let spendable = Decimal(string: store.spendable(chainId: network.chainId, symbol: "ETH")) ?? 0
                let cost = (Decimal(string: gas.shortfall) ?? 0) + (Decimal(string: quote ?? "0") ?? 0)
                guard interactive, spendable >= cost else {
                    set(entry.id, .needsGas(amount: held), symbol: symbol)
                    privateLog("freshAddress| needs gas | %u | %@ %@ | short %@ wei | private ETH %@ | asked %@", entry.index, held, symbol,
                          gas.shortfall, PrivateMoney.plain(spendable), interactive ? "yes" : "no (background)")
                    return
                }
                let tx = try await payGas(entry, held: held, symbol: symbol, wei: gas.shortfall, quote: quote, handed: handed)
                out = tx
                set(entry.id, .sent(amount: held, tx: tx, step: .gas, nonce: nil, at: Date()), symbol: symbol)
                privateLog("freshAddress| gas from private ETH | %u | %@ wei | %@", entry.index, gas.shortfall, tx)
                guard try await FreshSigner.landed(tx, on: network) else { return }
            }
            out = nil
            step = .approve
            set(entry.id, .moving(amount: held), symbol: symbol)
            guard let hexAmount = PrivateMoney.hex(held),
                  let approve = FreshTx.railgunApproval(token, amount: held) else { throw FreshFailure.planned }
            if !(await allowanceCovers(token.contract, spender: FreshTx.railgunProxy, owner: entry.address, amount: held, network: network)) {
                let approval = try await FreshSigner.send(to: approve.to, data: approve.data, value: "0x0", index: entry.index, root: root,
                                                          from: entry.address, network: network, gas: FreshTx.approveGas,
                                                          tip: fees.tip, maxFee: fees.maxFee) { hash, nonce in
                    out = hash
                    set(entry.id, .sent(amount: held, tx: hash, step: .approve, nonce: nonce, at: Date()), symbol: symbol)
                }
                guard try await FreshSigner.landed(approval, on: network, seconds: 120) else { return }
                out = nil
                set(entry.id, .moving(amount: held), symbol: symbol)
            }
            step = .deposit
            // The shield, made by your own engine: to your Railgun wallet, of
            // exactly this token and amount, to Railgun's proxy.
            try await RailgunPocket.open(reason: nil)
            let prepared = try await RailgunEngine.shared.prepareShield(token: token.contract, amount: hexAmount)
            guard prepared.tx.to.lowercased() == FreshTx.railgunProxy,
                  prepared.tx.data.lowercased().hasPrefix(FreshTx.railgunShield),
                  prepared.token.lowercased() == token.contract,
                  PrivateMoney.decimal(hex: prepared.amount) == held,
                  PrivateMoney.decimal(hex: prepared.tx.value) == "0" else { throw FreshFailure.planned }
            let estimate = Int(try await PrivateRPC.decimal(network, "eth_estimateGas",
                                                            [["from": entry.address, "to": prepared.tx.to, "data": prepared.tx.data, "value": "0x0"]])) ?? 0
            guard estimate > 0, estimate <= FreshTx.railgunShieldGas else { throw FreshFailure.gas(estimate) }
            let hash = try await FreshSigner.send(to: prepared.tx.to, data: prepared.tx.data, value: "0x0", index: entry.index, root: root,
                                                  from: entry.address, network: network, gas: FreshTx.railgunShieldGas,
                                                  tip: fees.tip, maxFee: fees.maxFee) { hash, nonce in
                out = hash
                set(entry.id, .sent(amount: held, tx: hash, step: .deposit, nonce: nonce, at: Date()), symbol: symbol)
            }
            if try await FreshSigner.landed(hash, on: network) {
                finish(entry, amount: held, tx: hash, symbol: symbol, network: network, context: context)
                privateLog("freshAddress| shielded | %@ | %u | %@ | %@ %@ units", network.name, entry.index, hash, held, symbol)
            }
        } catch {
            if step == .gas, await handed.value, out != nil || !PrivateOnEthereum.nothingWent(error, handed: true) { return }
            _ = failed(entry, amount: held, symbol: symbol, out: out, error: error, network: network, step: step)
        }
    }

    /// Whether `owner` already allows `spender` `amount` of `token`.
    private func allowanceCovers(_ token: String, spender: String, owner: String, amount: String, network: PrivacyNetwork) async -> Bool {
        let data = "0xdd62ed3e" + String(repeating: "0", count: 24) + owner.dropFirst(2).lowercased()
            + String(repeating: "0", count: 24) + spender.dropFirst(2).lowercased()
        guard let answer = try? await PrivateRPC.call(network, "eth_call", [["to": token, "data": data], "latest"]) as? String,
              let have = PrivateYield.word(answer, 0).flatMap({ Decimal(string: $0) }), let need = Decimal(string: amount) else { return false }
        return have >= need
    }

    /// Whether `owner` already allows the token's router `amount` (an
    /// approval that landed after its look ended is not sent again).
    private func allowanceCovers(_ pool: PrivacyNetwork.YieldPool, owner: String, amount: String, network: PrivacyNetwork) async -> Bool {
        let data = "0xdd62ed3e" + String(repeating: "0", count: 24) + owner.dropFirst(2).lowercased()
            + String(repeating: "0", count: 24) + pool.router.dropFirst(2).lowercased()
        guard let answer = try? await PrivateRPC.call(network, "eth_call", [["to": pool.underlying, "data": data], "latest"]) as? String,
              let have = PrivateYield.word(answer, 0).flatMap({ Decimal(string: $0) }), let need = Decimal(string: amount) else { return false }
        return have >= need
    }

    /// **A TRANSACTION OUT, ASKED ABOUT (findings 2 and 6).** Its receipt;
    /// else whether the node knows it, and for the address's own whether its
    /// nonce was taken. Landed: a deposit finishes (its row, `.moved`), a gas
    /// payment or an approval hands the address back to the next look, which
    /// reads the chain afresh. Reverted, or dropped with its nonce free:
    /// failed, the note kept for it gone. Otherwise it is still out and
    /// nothing is sent for the address.
    private func resolveSent(_ entry: FreshAddress.Entry, amount: String, tx: String, step: FreshAddress.SentStep, nonce: String?,
                             at: Date, network: PrivacyNetwork, context: ModelContext) async {
        var receipt: String?, known: Bool?, nonceTaken: Bool?
        if tx.isEmpty {
            known = false
        } else if let r = try? await PrivateRPC.call(network, "eth_getTransactionReceipt", [tx]) as? [String: Any] {
            receipt = (r["status"] as? String) ?? "0x0"
        } else if let t = try? await PrivateRPC.call(network, "eth_getTransactionByHash", [tx]) {
            known = !(t is NSNull)
        }
        if receipt == nil, let nonce, let sent = UInt64(nonce),
           let now = (try? await PrivateRPC.decimal(network, "eth_getTransactionCount", [entry.address, "latest"])).flatMap(UInt64.init) {
            nonceTaken = now > sent
        }
        let after = step == .gas && !tx.isEmpty ? FreshAddress.relayDroppedAfter : FreshAddress.droppedAfter
        let verdict = FreshAddress.sentVerdict(receipt: receipt, known: known, nonceTaken: nonceTaken,
                                               age: Date().timeIntervalSince(at), after: after)
        privateLog("freshAddress| sent | %@ | %u | %@ | %@ | %@", network.name, entry.index, step.rawValue, tx.isEmpty ? "no hash" : tx,
              String(describing: verdict))
        switch (verdict, step) {
        case (.waiting, _):
            return
        case (.landed, .deposit):
            finish(entry, amount: amount, tx: tx, symbol: entry.symbol, network: network, context: context)
        case (.landed, _), (.dropped, .gas), (.dropped, .approve):
            // The next look reads the chain: the gas there, the approval standing.
            set(entry.id, .waiting, symbol: entry.symbol)
        case (.reverted, _), (.dropped, .deposit):
            if step == .deposit, let note = PrivateMoneyStore.shared.notes.first(where: { $0.tx == tx }) {
                PrivateMoneyStore.shared.remove(commitment: note.commitment)
            }
            set(entry.id, .failed(amount: amount), symbol: entry.symbol)
        }
    }

    /// The prepared deposit's note, kept the moment its transaction is
    /// signed (before it goes): waiting for approval, named by its hash.
    private func keep(_ d: PrivacyEngineWire.PreparedYieldDeposit, pool: PrivacyNetwork.YieldPool, hash: String, account: String,
                      network: PrivacyNetwork) {
        PrivateMoneyStore.shared.add(.init(commitment: d.commitment, label: d.label, labelHash: d.labelHash,
                                           symbol: pool.symbol, amount: PrivateMoney.decimal(hex: d.shares), decimals: pool.shareDecimals,
                                           chainId: network.chainId, tx: hash, at: Date(), status: .waiting, root: account, share: pool.share))
    }

    /// A fresh address's deposit landed: the address marked, one Activity
    /// row (the note was kept when it was signed).
    private func finish(_ entry: FreshAddress.Entry, amount: String, tx: String, symbol: String?, network: PrivacyNetwork, context: ModelContext) {
        let pool = network.yield.first { $0.symbol == (symbol ?? "ETH") }
        set(entry.id, .moved(amount: amount, tx: tx), symbol: symbol)
        // Railgun's token: its row, and Railgun's reading again.
        if pool == nil, let token = FreshTx.railgunToken(symbol: symbol) {
            let figure = PrivateMoney.figure(amount, decimals: token.decimals, symbol: token.symbol)
            PrivateActivity.land(hash: tx, title: PrivateMoney.activityTitle(figure: figure, to: nil), chainId: network.chainId, context: context)
            // Its hour starts now, before a reading has seen it.
            RailgunHoldings.shared.movedIn(token: token.contract)
            Task { await RailgunHoldings.shared.refresh(force: true) }
            return
        }
        if let pool {
            let figure = PrivateMoney.figure(amount, decimals: pool.underlyingDecimals, symbol: pool.symbol)
            PrivateActivity.land(hash: tx, title: PrivateMoney.activityTitle(figure: figure, to: nil), chainId: network.chainId, context: context)
        }
        Task { await PrivateMoneyStore.shared.refresh(force: true) }
    }

    private enum FreshFailure: Error { case planned, gas(Int), terms }

    #if DEBUG
    // MARK: - A move on Sepolia

    private func look(_ entry: FreshAddress.Entry, balance: String, context: ModelContext) async {
        do {
            let config = try await assetConfig()
            guard config.enabled else { return }
            let price = UInt64(PrivacyTestnetSender.hexToDecimal(try await PrivacyTestnetSender.rpc("eth_gasPrice", []) as? String ?? "0x0")) ?? 0
            let tipRaw = (try? await PrivacyTestnetSender.rpc("eth_maxPriorityFeePerGas", [])) as? String
            let fees = TestnetTx.fees(gasPrice: price, tip: UInt64(PrivacyTestnetSender.hexToDecimal(tipRaw ?? "0x0")) ?? 0)
            let plan = FreshAddress.plan(balance: balance, maxFee: String(fees.maxFee),
                                         vettingBPS: config.vettingBPS, minimum: config.minimum)
            privateLog("freshAddress| look | %u | balance %@ | plan %@", entry.index, balance, plan.map { "\($0.value) (+gas \($0.reserve))" } ?? "none")
            switch FreshAddress.decide(entry, balance: balance, plan: plan) {
            case .nothing: return
            case .tooLittle: set(entry.id, .tooLittle(amount: balance))
            case .move(let plan): await move(entry, plan: plan, fees: fees, context: context)
            }
        } catch {
            failure = PrivateMove.words(error)
            privateLog("freshAddress| look failed | %@", String(describing: error))
        }
    }

    private func move(_ entry: FreshAddress.Entry, plan: FreshAddress.Plan,
                      fees: (tip: UInt64, maxFee: UInt64), context: ModelContext) async {
        let network = PrivacyNetwork.sepolia
        let started = Date()
        set(entry.id, .moving(amount: plan.value))
        failure = nil
        do {
            // Into the current root's account, whichever root the address
            // came from: new money is kept where a new phone finds it.
            let account = try PrivateRootKey.ensure()
            guard let value = PrivateMoney.hex(plan.value) else { throw FreshFailure.planned }
            // One flow at a time through the engine (finding 8).
            let deposit = try await PrivacyEngine.exclusive {
                try await PrivateAccount.open(account, reason: nil)
                try await PrivateAccount.registerIfNeeded(account)
                return try await PrivacyEngine.shared.prepareDeposit(tokenId: PrivateMove.eth, value: value)
            }
            guard deposit.approvals.isEmpty,
                  FreshAddress.matches(to: deposit.tx.to, value: deposit.tx.value, plan: plan, entrypoint: network.entrypoint) else {
                throw FreshFailure.planned
            }
            let call: [String: Any] = ["from": entry.address, "to": deposit.tx.to, "data": deposit.tx.data, "value": deposit.tx.value]
            let estimate = Int(PrivacyTestnetSender.hexToDecimal(try await PrivacyTestnetSender.rpc("eth_estimateGas", [call]) as? String ?? "0x0")) ?? 0
            NSLog("freshAddress| proved | %u | %d ms | estimate %d of %d", entry.index, deposit.ms, estimate, FreshAddress.gasBudget)
            guard estimate > 0, estimate <= FreshAddress.gasBudget else { throw FreshFailure.gas(estimate) }
            let hash = try await PrivacyTestnetSender.send(deposit.tx, key: try FreshAddressKey.key(entry.index, root: entry.root), from: entry.address,
                                                           gas: FreshAddress.gasBudget, tip: fees.tip, maxFee: fees.maxFee)
            PrivateMoneyStore.shared.add(.init(commitment: deposit.commitment, label: deposit.label, labelHash: deposit.labelHash,
                                               symbol: "ETH", amount: plan.value, decimals: 18, chainId: network.chainId,
                                               tx: hash, at: Date(), status: .waiting, root: account))
            set(entry.id, .moved(amount: plan.value, tx: hash))
            let figure = PrivateMoney.figure(plan.value, decimals: 18, symbol: "ETH")
            PrivateActivity.land(hash: hash, title: PrivateMoney.activityTitle(figure: figure, to: nil), context: context)
            privateLog("freshAddress| moved | %u | %@ | %@ ETH wei | label hash %@ | %d s",
                  entry.index, hash, plan.value, deposit.labelHash, Int(Date().timeIntervalSince(started)))
            await PrivateMoneyStore.shared.refresh(force: true)
        } catch {
            set(entry.id, .failed(amount: plan.value))
            failure = (error as? FreshFailure).map { _ in String(localized: "The move did not match what arrived") } ?? PrivateMove.words(error)
            privateLog("freshAddress| move failed | %u | %@", entry.index, String(describing: error))
        }
    }

    /// The pool's terms for ETH, read off the Entrypoint.
    private func assetConfig() async throws -> FreshAddress.AssetConfig {
        let network = PrivacyNetwork.sepolia
        guard let data = FreshAddress.assetsCall(token: PrivateMove.eth),
              let raw = try await PrivacyTestnetSender.rpc("eth_call", [["to": network.entrypoint, "data": data], "latest"]) as? String,
              let config = FreshAddress.assetConfig(raw) else {
            throw PrivacyTestnetSender.Failure.node("the pool's terms")
        }
        return config
    }
    #endif

    /// The newest address of the current root that was never used: where a
    /// move from another account is withdrawn to, so the watch
    /// moves it in as it would any payment. Release reaches it too (Receive).
    func unusedCurrent() -> FreshAddress.Entry? {
        ensureCurrent()
        if let entry = current, case .waiting = entry.state { return entry }
        return make()
    }

    #if DEBUG
    /// `-freshAddressForget YES`: the book and the device-only root go.
    func forget() {
        entries = []
        failure = nil
        save()
        FreshAddressKey.forget()
    }

    /// `-privateForgetLocal YES` (the iCloud-root proof): what this phone keeps
    /// about the roots' addresses goes; the device-only root's stay, and
    /// nothing in the Keychain is touched.
    func forgetRootBook() {
        entries = entries.filter { $0.root == nil }
        failure = nil
        save()
        markWalked(nil)
    }
    #endif
}

/// **A PRIVATE MOVE'S ACTIVITY ROW.** One Wallet row by
/// its transaction (`private:<hash>`), the words with no verb, Etherscan its
/// door; once per transaction.
enum PrivateActivity {
    @MainActor
    static func land(hash: String, title: String, chainId: Int = PrivacyNetwork.sepolia.chainId, at date: Date = .now, context: ModelContext) {
        let ref = PrivateMoney.activityPrefix + hash.lowercased()
        let existing = (try? context.fetchCount(FetchDescriptor<Thing>(predicate: #Predicate { $0.sourceRef == ref }))) ?? 0
        guard existing == 0 else { return }
        let thing = Thing(kind: .link, title: title, content: PrivateMoney.explorerTx(hash, chainId: chainId),
                          source: "Wallet", capturedAt: date, sourceRef: ref)
        context.insert(thing)
        keep(Unsaved.Row(ref: ref, title: title, content: thing.content, at: date), in: context)
        privateLog("privateMove| landed | %@", title)
    }

    /// **A SEND FROM AZTEC IS WRITTEN WHEN IT IS SENT (user: "it
    /// doesn't show in my activity or on home").** Aztec is private, so
    /// nothing reads it back later: the row is landed at the send, its door
    /// Aztecscan's page for the transaction (`/tx-effects/<hash>`, the route
    /// read from Aztecscan's own page code, 2026-11-23).
    static func landAztec(hash: String, title: String, context: ModelContext) {
        let ref = PrivateMoney.activityPrefix + hash.lowercased()
        let existing = (try? context.fetchCount(FetchDescriptor<Thing>(predicate: #Predicate { $0.sourceRef == ref }))) ?? 0
        guard existing == 0 else { return }
        let thing = Thing(kind: .link, title: title, content: aztecscanTx(hash),
                          source: "Wallet", capturedAt: .now, sourceRef: ref)
        context.insert(thing)
        keep(Unsaved.Row(ref: ref, title: title, content: thing.content, at: thing.capturedAt), in: context)
        privateLog("privateMove| landed aztec | %@", title)
    }

    /// A deposit Across never made (2026-12-23): it gives the money back on
    /// the network it left. No transaction is known: the row opens the account.
    @MainActor static func landCameBack(_ note: PrivateMoney.Note, rates: [String: String], context: ModelContext) {
        let ref = PrivateMoney.activityPrefix + "came-back-" + note.commitment.lowercased()
        let existing = (try? context.fetchCount(FetchDescriptor<Thing>(predicate: #Predicate { $0.sourceRef == ref }))) ?? 0
        guard existing == 0 else { return }
        let worth = PrivateMoney.worth(note, rates: rates)
        let figure = PrivateMoney.figure(worth.amount, decimals: worth.decimals, symbol: note.symbol)
        let title = String(localized: "\(figure) didn't go private. Across returns it on \(PrivateMoney.network(note.from ?? 1))")
        // The account it comes back to, on that network's explorer.
        let door = PrivateMoney.explorerTx("", chainId: note.from ?? 1).replacingOccurrences(of: "/tx/", with: "/address/")
            + (PrivateOnEthereum.owner ?? "")
        let thing = Thing(kind: .link, title: title, content: door, source: "Wallet", capturedAt: .now, sourceRef: ref)
        context.insert(thing)
        keep(Unsaved.Row(ref: ref, title: title, content: door, at: thing.capturedAt), in: context)
        privateLog("privateMove| came back | %@", title)
    }

    /// A payment in on Aztec: known only as the balance rising,
    /// so it has no transaction to open; keyed by the moment it was seen.
    static func landAztecReceived(title: String, context: ModelContext) {
        let ref = PrivateMoney.activityPrefix + "aztec-in-" + String(Int(Date().timeIntervalSince1970 * 1000))
        let thing = Thing(kind: .link, title: title, content: "", source: "Wallet", capturedAt: .now, sourceRef: ref)
        context.insert(thing)
        keep(Unsaved.Row(ref: ref, title: title, content: "", at: thing.capturedAt), in: context)
        privateLog("privateMove| landed aztec in | %@", title)
    }

    /// A payment another Tacit account sent you, as Aztec's.
    static func landTacitReceived(title: String, context: ModelContext) {
        let ref = PrivateMoney.activityPrefix + "tacit-in-" + String(Int(Date().timeIntervalSince1970 * 1000))
        let thing = Thing(kind: .link, title: title, content: "", source: "Wallet", capturedAt: .now, sourceRef: ref)
        context.insert(thing)
        keep(Unsaved.Row(ref: ref, title: title, content: "", at: thing.capturedAt), in: context)
        privateLog("privateMove| landed tacit in | %@", title)
    }

    // MARK: - The only record, kept until it is saved (improve spec 2026-12-10, item 7)

    /// **A ROW NOTHING READS BACK IS NEVER SAVED WITH `try?`.** An Aztec
    /// send and a payment into Aztec or Tacit are known only at the moment
    /// they happen: no chain read lands them later. A save that failed lost
    /// the only record. Now a failed save is logged, a copy waits in
    /// defaults, and the next wallet pass (`retryUnsaved`) writes it again;
    /// a relayed send's row that Ethereum reverted waits the same way to go.
    struct Unsaved: Codable, Equatable {
        struct Row: Codable, Equatable {
            let ref: String
            let title: String
            let content: String
            let at: Date
        }
        var rows: [Row] = []
        /// Rows to delete (a send that reverted), by `sourceRef`.
        var gone: [String] = []
        var isEmpty: Bool { rows.isEmpty && gone.isEmpty }
    }

    private static let unsavedKey = "privateActivity.unsaved.v1"

    static var unsaved: Unsaved {
        get { UserDefaults.standard.data(forKey: unsavedKey).flatMap { try? JSONDecoder().decode(Unsaved.self, from: $0) } ?? Unsaved() }
        set {
            if newValue.isEmpty { DefaultsWrite.remove(unsavedKey); return }
            guard let data = try? JSONEncoder().encode(newValue) else {
                NSLog("privateMove| could not encode %d unsaved rows", newValue.rows.count)
                return
            }
            DefaultsWrite.set(data, forKey: unsavedKey)
        }
    }

    /// Saves the context; failed, the row waits in defaults for the next pass.
    static func keep(_ row: Unsaved.Row, in context: ModelContext) {
        do {
            try context.save()
        } catch {
            privateLog("privateMove| SAVE FAILED | %@ | %@ | kept to retry", row.ref, String(describing: error))
            var u = unsaved
            u.rows.removeAll { $0.ref == row.ref }
            u.rows.append(row)
            unsaved = u
        }
    }

    /// Deletes the rows a reverted send landed; failed, they wait too.
    static func drop(ref: String, in context: ModelContext) {
        for row in (try? context.fetch(FetchDescriptor<Thing>(predicate: #Predicate { $0.sourceRef == ref }))) ?? [] {
            context.delete(row)
        }
        var u = unsaved
        u.rows.removeAll { $0.ref == ref }
        do {
            try context.save()
            u.gone.removeAll { $0 == ref }
        } catch {
            privateLog("privateMove| DELETE FAILED | %@ | %@ | kept to retry", ref, String(describing: error))
            u.gone.removeAll { $0 == ref }
            u.gone.append(ref)
        }
        unsaved = u
    }

    /// The wallet pass: every row a save lost, written again (once per
    /// `sourceRef`), and every reverted row that would not go, deleted.
    @MainActor
    static func retryUnsaved(context: ModelContext) {
        let u = unsaved
        guard !u.isEmpty else { return }
        for row in u.rows {
            let ref = row.ref
            let existing = (try? context.fetchCount(FetchDescriptor<Thing>(predicate: #Predicate { $0.sourceRef == ref }))) ?? 0
            guard existing == 0 else { continue }
            context.insert(Thing(kind: .link, title: row.title, content: row.content, source: "Wallet",
                                 capturedAt: row.at, sourceRef: ref))
        }
        for ref in u.gone {
            for row in (try? context.fetch(FetchDescriptor<Thing>(predicate: #Predicate { $0.sourceRef == ref }))) ?? [] {
                context.delete(row)
            }
        }
        do {
            try context.save()
            unsaved = Unsaved()
            NSLog("privateMove| retried | %d rows kept | %d gone", u.rows.count, u.gone.count)
        } catch {
            NSLog("privateMove| retry FAILED | %d rows | %d gone | %@", u.rows.count, u.gone.count, String(describing: error))
        }
    }

    static func aztecscanTx(_ hash: String) -> String { "https://aztecscan.xyz/tx-effects/\(hash.lowercased())" }
}
