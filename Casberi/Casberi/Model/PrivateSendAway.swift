import Foundation

/// **SEND FROM YOUR PRIVATE BALANCE TO BASE OR ROBINHOOD.** The
/// mirror of receiving there. Your private ETH is withdrawn by 0xBow's
/// relayer to a fresh sender on Ethereum (nothing names your account); once
/// it lands, the sender makes one Across deposit of what it holds, less that
/// deposit's own gas, to Across's handler on the other network, which
/// unwraps it and pays the recipient ETH (an account too). What the sentence
/// says is what leaves your private balance; what arrives is that less
/// Across's fee and the sender's gas, said before it goes.
///
/// - **A new sender each send** (`RailgunPocket.senderAddress`, one counter
///   with Railgun's), so two sends never share an address.
/// - **Across's fee is at most 5%**, the deadline at most six hours; a
///   deposit not filled is refunded to the sender on Ethereum as WETH.
/// - ETH only: a token at the sender would need ETH for its approval.
@MainActor
enum PrivateSendAway {

    enum Failure: Error, Equatable {
        case notServed, onItsWay(String), across(String), gas, earlierSend
    }

    /// A send whose withdrawal went out, or may have, and whose deposit has
    /// not: the next send to the same recipient on the same network finishes
    /// it from the same sender, never withdrawing again. One per recipient, so
    /// a send that is stuck holds up no other.
    typealias Pending = PrivateAwayPending

    /// **FINISHING SENDS WHAT ALREADY LEFT.** The earlier send to
    /// `payee` on `chainId`, if one waits: finishing it never reads the new
    /// amount, so the sentence takes this one's and Activity records it.
    static func earlier(to chainId: Int, payee: String) -> Pending? {
        pendings.first { $0.pays(payee, on: chainId) }
    }

    /// What a send did: the Across deposit, and the base units of `symbol`
    /// that left your private balance for it (an earlier send's, finishing).
    struct Sent: Equatable {
        let hash: String
        let symbol: String
        let amount: String
    }

    private static let oldPendingKey = "privateAway.pending.v1"
    private static let pendingKey = "privateAway.pending.v2"

    static var pendings: [Pending] {
        let d = UserDefaults.standard
        if let data = d.data(forKey: pendingKey) { return (try? JSONDecoder().decode([Pending].self, from: data)) ?? [] }
        guard let old = d.data(forKey: oldPendingKey).flatMap({ try? JSONDecoder().decode(Pending.self, from: $0) }) else { return [] }
        return [PrivateAwayPending.migrated(old)]
    }

    private static func write(_ list: [Pending]) {
        guard let data = try? JSONEncoder().encode(list) else { return }
        // Straight away, not through `DefaultsWrite`: the record must stand
        // before the relayer is asked and is read back at once, and this is
        // the main actor holding no lock.
        UserDefaults.standard.set(data, forKey: pendingKey)
        UserDefaults.standard.removeObject(forKey: oldPendingKey)
    }
    private static func keep(_ p: Pending) { write(pendings.filter { $0.address != p.address } + [p]) }
    private static func finished(_ p: Pending) { write(pendings.filter { $0.address != p.address }) }

    /// Whether a one-time sender's ETH is spoken for: a send to finish, or
    /// the gas a refund would need. The leftover sweep leaves it alone.
    static func holds(_ address: String) -> Bool {
        pendings.contains { $0.address.lowercased() == address.lowercased() }
            || watched.contains { $0.address.lowercased() == address.lowercased() }
    }

    /// The earlier send to finish, or a new one from a new sender.
    private static func begin(symbol: String, to chainId: Int, payee: String) async throws -> Pending {
        if let p = earlier(to: chainId, payee: payee) {
            guard p.token == symbol else { throw Failure.earlierSend }
            #if DEBUG
            NSLog("privateAway| finishing an earlier send | %@ | %@ %@", YourAccount.short(p.address), p.amount ?? "-", symbol)
            #endif
            return p
        }
        let s = try await RailgunPocket.senderAddress()
        return Pending(index: s.index, address: s.address, root: s.root, chainId: chainId, payee: payee,
                       withdrawal: "", symbol: symbol == "ETH" ? nil : symbol)
    }

    /// The deposit an earlier try signed, if it did land.
    private static func alreadyDeposited(_ p: Pending, amount: String, network: PrivacyNetwork) async -> Sent? {
        guard let hash = p.deposit, (try? await FreshSigner.landed(hash, on: network, seconds: 15)) == true else { return nil }
        finished(p)
        return Sent(hash: hash, symbol: p.token, amount: p.amount ?? amount)
    }

    /// What a leg's sender holds: asked only where something may have gone to
    /// it. A new address is never named to a node before its money moves.
    private static func holding(_ handedAt: Date?, _ read: () async throws -> String) async throws -> String {
        handedAt == nil ? "0" : try await read()
    }

    /// Waits for a withdrawal. One Ethereum reverted spent nothing, so its leg
    /// is forgotten and the next try takes it out again.
    private static func arrived(_ hash: String, _ network: PrivacyNetwork, reverted: () -> Void) async throws -> Bool {
        do {
            return try await FreshSigner.landed(hash, on: network, seconds: 600)
        } catch let failure as FreshSigner.Failure {
            if case .reverted = failure { reverted() }
            throw failure
        }
    }

    /// One withdrawal to the sender. **KEPT BEFORE THE RELAYER HAS IT:**
    /// `mark` writes what is about to leave as the proof is handed over, so an
    /// answer that is lost, or an app that is closed, leaves a record of where
    /// the money went. Taken back only when nothing surely went. `gasQuote`
    /// only where what leaves is a move's gas (`PrivateOnEthereum.send`).
    private static func withdraw(_ token: String, _ amount: String, _ p: Pending, network: PrivacyNetwork, gasQuote: String? = nil, feeShown: String? = nil,
                                 mark: @escaping @MainActor (inout Pending) -> Void) async throws -> String {
        let handed = PrivateOnEthereum.Handed()
        let before = p, began = Date()
        do {
            return try await PrivateOnEthereum.send(token: token, amount: amount, to: p.address, gasQuote: gasQuote, feeShown: feeShown, step: { s in
                guard case .sending = s else { return }
                await handed.mark()
                await MainActor.run {
                    var now = before
                    mark(&now)
                    keep(now)
                    RailgunPocket.senderUsed((before.index, before.address, before.root))
                }
            })
        } catch {
            guard await handed.value else { throw error }
            // The record is the only trace of a sender that may hold money: the
            // next try finishes from it, so that is what is said.
            guard !PrivateMove.mayHaveGone(error, since: began) else { throw Failure.onItsWay(p.address) }
            // Refused in words. The dollars' leg goes back to its gas alone.
            if before.gasWithdrawal != nil || before.handedAt != nil { keep(before) } else { finished(before) }
            throw error
        }
    }

    /// What arrives from `amount` (wei) leaving your private balance, read
    /// now: Across's quote for what the sender can deposit after its gas.
    static func arrives(amount: String, to chainId: Int, payee: String) async -> String? {
        guard let network = PrivacyNetwork.forChain(FreshTx.homeChain), let fees = try? await PrivateRPC.fees(network),
              let input = FreshTx.homeInput(balance: amount, maxFee: String(fees.maxFee), gas: FreshTx.awayGas),
              let quote = await quote(input: input, to: chainId, sender: payee, payee: payee) else { return nil }
        return quote.outputAmount
    }

    /// Across's terms for `input` leaving the sender, priced with the message
    /// it will carry, through Tor.
    private static func quote(input: String, to chainId: Int, sender: String, payee: String) async -> YourAccountAcross.Fees? {
        guard let origin = FreshTx.homeOrigins.first(where: { $0.chainId == chainId }),
              let message = FreshTx.awayMessage(to: chainId, amount: input, payee: payee) else { return nil }
        var parts = URLComponents(string: YourAccountAcross.feesEndpoint)
        parts?.queryItems = [URLQueryItem(name: "inputToken", value: FreshTx.homeWETH), URLQueryItem(name: "outputToken", value: origin.weth),
                             URLQueryItem(name: "originChainId", value: String(FreshTx.homeChain)),
                             URLQueryItem(name: "destinationChainId", value: String(chainId)),
                             URLQueryItem(name: "amount", value: input),
                             URLQueryItem(name: "depositor", value: sender.lowercased()),
                             URLQueryItem(name: "recipient", value: FreshTx.awayHandler),
                             URLQueryItem(name: "message", value: "0x" + message)]
        guard let url = parts?.url,
              let (data, http) = await IngestSupport.sendRequest(URLRequest(url: url), service: "Your account"), http.statusCode == 200,
              let fees = YourAccountAcross.fees(try? JSONSerialization.jsonObject(with: data), from: FreshTx.homeChain), !fees.tooLow
        else { return nil }
        return fees
    }

    /// Sends `amount` (wei) of your private ETH to `payee` on `chainId`.
    /// Face ID for the withdrawal (`PrivateOnEthereum.send`). Returns the
    /// sender's Across deposit and what left for it. `gasQuote` only for the
    /// ETH a USDC link carries as its gas, never for an amount you typed:
    /// that one carries `feeShown`, the fee on the page.
    static func send(amount: String, symbol: String = "ETH", to chainId: Int, payee: String, gasQuote: String? = nil, feeShown: String? = nil,
                     stage: @escaping @MainActor (String) -> Void) async throws -> Sent {
        guard let network = PrivacyNetwork.forChain(FreshTx.homeChain),
              FreshTx.homeOrigins.contains(where: { $0.chainId == chainId }), PrivateMoney.isAddress(payee) else { throw Failure.notServed }
        if symbol == "USDC" { return try await sendDollar(amount: amount, to: chainId, payee: payee, network: network, feeShown: feeShown, stage: stage) }
        guard symbol == "ETH" else { throw Failure.notServed }
        var p = try await begin(symbol: symbol, to: chainId, payee: payee)
        if let done = await alreadyDeposited(p, amount: amount, network: network) { return done }
        let sender = (index: p.index, address: p.address, root: p.root)
        // What left your private balance: the earlier send's, never `amount`.
        let leaving = p.amount ?? amount
        switch PrivateAwayPending.step(hash: p.withdrawal, handedAt: p.handedAt,
                                       held: try await holding(p.handedAt) { try await PrivateRPC.decimal(network, "eth_getBalance", [sender.address, "latest"]) },
                                       now: Date()) {
        case .follow, .ready: break
        case .wait: throw Failure.onItsWay(p.address)
        case .withdraw:
            // Ask first that Across will carry it, so nothing leaves for a route that is shut.
            let ethFees = try await PrivateRPC.fees(network)
            guard let planned = FreshTx.homeInput(balance: leaving, maxFee: String(ethFees.maxFee), gas: FreshTx.awayGas),
                  let first = await quote(input: planned, to: chainId, sender: sender.address, payee: payee),
                  FreshTx.homeWorthIt(input: planned, output: first.outputAmount, floor: "1") else {
                throw Failure.across(String(localized: "Across won't carry this amount"))
            }
            await stage(String(localized: "Sending from Privacy Pools…"))
            let at = Date()
            p.withdrawal = try await withdraw(PrivateMove.eth, leaving, p, network: network, gasQuote: gasQuote, feeShown: feeShown) { $0.amount = leaving; $0.handedAt = at }
            p.amount = leaving
            p.handedAt = at
            keep(p)
            #if DEBUG
            NSLog("privateAway| withdrawn to sender | %@ | %@ wei | %@", YourAccount.short(sender.address), leaving, p.withdrawal)
            #endif
        }
        await stage(String(localized: "Waiting for Ethereum…"))
        if !p.withdrawal.isEmpty {
            guard try await arrived(p.withdrawal, network, reverted: { finished(p) }) else { throw Failure.onItsWay(p.withdrawal) }
        }
        // What this send took out, less its deposit's gas, leaves.
        let held = PrivateAwayPending.capped(try await PrivateRPC.decimal(network, "eth_getBalance", [sender.address, "latest"]), at: p.amount)
        let fees = try await PrivateRPC.fees(network)
        guard let input = FreshTx.homeInput(balance: held, maxFee: String(fees.maxFee), gas: FreshTx.awayGas),
              let quote = await quote(input: input, to: chainId, sender: sender.address, payee: payee),
              FreshTx.homeWorthIt(input: input, output: quote.outputAmount, floor: "1") else {
            throw Failure.across(String(localized: "Across didn't answer. Your ETH waits at a one-time address."))
        }
        let now = Int(Date().timeIntervalSince1970)
        guard quote.fillDeadline > now, quote.fillDeadline <= now + YourAccountAcross.maxDeadlineSeconds,
              let data = FreshTx.awayDeposit(to: chainId, sender: sender.address, payee: payee, input: input,
                                             output: quote.outputAmount, relayer: quote.exclusiveRelayer,
                                             quoteTimestamp: quote.quoteTimestamp, fillDeadline: quote.fillDeadline,
                                             exclusivity: quote.exclusivity),
              let value = PrivateMoney.hex(input) else { throw Failure.across(String(localized: "Across's terms changed")) }
        let estimate = Int(try await PrivateRPC.decimal(network, "eth_estimateGas",
                                                        [["from": sender.address, "to": FreshTx.awaySpoke, "data": data, "value": value]])) ?? 0
        #if DEBUG
        NSLog("privateAway| deposit | %@ wei leaves, %@ arrives on %d | estimate %d of %d", input, quote.outputAmount, chainId,
              estimate, FreshTx.awayGas)
        #endif
        guard estimate > 0, estimate <= FreshTx.awayGas else { throw Failure.gas }
        await stage(String(localized: "Moving it with Across…"))
        let hash = try await FreshSigner.sendAway(to: FreshTx.awaySpoke, data: data, value: value, index: sender.index,
                                                  root: sender.root, from: sender.address, network: network,
                                                  gas: FreshTx.awayGas, tip: fees.tip, maxFee: fees.maxFee) { signed, _ in
            p.deposit = signed
            keep(p)
            watch(sender, until: quote.fillDeadline)
        }
        // Only once a node took it: one that failed to go is finished by the next try.
        finished(p)
        #if DEBUG
        NSLog("privateAway| sent | %@ | to %@ on %d", hash, YourAccount.short(payee), chainId)
        #endif
        // A send kept before its amount was: what the sender held is what left.
        return Sent(hash: hash, symbol: "ETH", amount: p.amount ?? held)
    }

    // MARK: - Refunds

    /// A sender whose Across deposit may yet be refunded to it: watched until
    /// a day past the deposit's fill deadline.
    struct Watched: Codable, Equatable {
        let index: UInt32
        let address: String
        let root: String
        let until: Date
        /// The receive address its refund goes to, by index: made when the
        /// first refund is about to go, and the same for every try after.
        var to: UInt32? = nil
    }

    private static let watchedKey = "privateAway.watched.v1"

    static var watched: [Watched] {
        UserDefaults.standard.data(forKey: watchedKey).flatMap { try? JSONDecoder().decode([Watched].self, from: $0) } ?? []
    }

    private static func saveWatched(_ list: [Watched]) {
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: watchedKey) }
    }

    private static func watch(_ sender: (index: UInt32, address: String, root: String), until deadline: Int) {
        let until = Date(timeIntervalSince1970: TimeInterval(deadline)).addingTimeInterval(86_400)
        saveWatched(watched.filter { $0.address != sender.address } + [Watched(index: sender.index, address: sender.address, root: sender.root, until: until)])
    }

    /// The gas a refund's transfer may use.
    static let refundGas = 80_000

    /// Where `s`'s refund goes: the address kept for it, or a new one from
    /// `receive`, kept before anything is sent there. Without the record, each
    /// look would make another and leave a run of unused ones, and a new
    /// phone's walk stops at twenty.
    private static func refundIndex(_ s: Watched, receive: @MainActor (_ root: String) -> UInt32?) -> UInt32? {
        if let kept = watched.first(where: { $0.address == s.address })?.to { return kept }
        guard let made = receive(s.root) else { return nil }
        saveWatched(watched.map { w in
            var w = w
            if w.address == s.address { w.to = made }
            return w
        })
        return made
    }

    /// **WHAT ACROSS GAVE BACK.** Each watched sender holding WETH
    /// or USDC sends it to a receive address of its own on Ethereum
    /// (`receive`, never one you were shown), whose look moves it into your
    /// private balance (WETH through Railgun, USDC into the pool); its gas
    /// from the ETH the sender kept. A sender past its watch is dropped once
    /// both its balances were read as empty: a refund that comes late, or that
    /// no read reached in time, is still brought home.
    static func lookRefunds(root: String?, receive: @MainActor (_ root: String) -> UInt32?) async {
        let now = Date()
        let list = watched
        guard !list.isEmpty, let network = PrivacyNetwork.forChain(FreshTx.homeChain) else { return }
        for s in list where s.root == root {
            let weth = try? await PrivateRPC.tokenBalance(network, token: FreshTx.homeWETH, of: s.address)
            let usdc = try? await PrivateRPC.tokenBalance(network, token: FreshTx.homeUSDC, of: s.address)
            if PrivateAwayPending.forgets(until: s.until, now: now, weth: weth, usdc: usdc) {
                saveWatched(watched.filter { $0.address != s.address })
                continue
            }
            for (token, read) in [(FreshTx.homeWETH, weth), (FreshTx.homeUSDC, usdc)] {
                guard let held = read, held != "0" else { continue }
                do {
                    let fees = try await PrivateRPC.fees(network)
                    let eth = Decimal(string: try await PrivateRPC.decimal(network, "eth_getBalance", [s.address, "latest"])) ?? 0
                    // What the sender kept pays: up to the usual cap, at least
                    // today's price and tip (`TestnetTx.fees`: cap = 2×price + tip).
                    let floorFee = (fees.maxFee - fees.tip) / 2 + fees.tip
                    let affordable = NSDecimalNumber(decimal: eth / Decimal(refundGas)).uint64Value
                    guard affordable >= floorFee else {
                        #if DEBUG
                        NSLog("privateAway| refund waits for gas | %@ | %@ of %@", YourAccount.short(s.address), held, token)
                        #endif
                        continue
                    }
                    guard let receiveIndex = refundIndex(s, receive: receive) else { continue }
                    let hash = try await FreshSigner.sendRefund(token: token, amount: held, receiveIndex: receiveIndex, index: s.index,
                                                                root: s.root, from: s.address, network: network, gas: refundGas,
                                                                tip: fees.tip, maxFee: min(fees.maxFee, affordable))
                    #if DEBUG
                    NSLog("privateAway| refund sent on | %@ | %@ of %@ | %@", YourAccount.short(s.address), held, token, hash)
                    #endif
                } catch {
                    #if DEBUG
                    NSLog("privateAway| refund failed | %@ | %@", YourAccount.short(s.address), String(describing: error))
                    #endif
                }
            }
        }
    }

    // MARK: - Dollars

    /// The gas a fresh sender's dollar approval and deposit may use on Ethereum.
    static let dollarApproveGas = 80_000
    static let dollarDepositGas = 150_000

    /// A dollar send's gas in ETH, base units: the approval and the deposit
    /// at today's cap, half again (the Railgun sender's way). Its own
    /// relayed withdrawal pays a second relayer fee beside it.
    static func dollarGas(maxFee: UInt64) -> Decimal {
        var gas = Decimal(dollarApproveGas + dollarDepositGas) * Decimal(maxFee) * Decimal(3) / Decimal(2), up = Decimal()
        NSDecimalRound(&up, &gas, 0, .up)
        return up
    }

    /// Across's terms for `amount` of Ethereum's USDC to `payee` as the
    /// network's dollar, no message, through Tor.
    private static func quoteDollar(amount: String, to chainId: Int, sender: String, payee: String) async -> YourAccountAcross.Fees? {
        guard let origin = FreshTx.homeOrigins.first(where: { $0.chainId == chainId }) else { return nil }
        var parts = URLComponents(string: YourAccountAcross.feesEndpoint)
        parts?.queryItems = [URLQueryItem(name: "inputToken", value: FreshTx.homeUSDC), URLQueryItem(name: "outputToken", value: origin.dollar),
                             URLQueryItem(name: "originChainId", value: String(FreshTx.homeChain)),
                             URLQueryItem(name: "destinationChainId", value: String(chainId)),
                             URLQueryItem(name: "amount", value: amount),
                             URLQueryItem(name: "depositor", value: sender.lowercased()),
                             URLQueryItem(name: "recipient", value: payee.lowercased())]
        guard let url = parts?.url,
              let (data, http) = await IngestSupport.sendRequest(URLRequest(url: url), service: "Your account"), http.statusCode == 200,
              let fees = YourAccountAcross.fees(try? JSONSerialization.jsonObject(with: data), from: FreshTx.homeChain), !fees.tooLow
        else { return nil }
        return fees
    }

    /// **A PRIVATE DOLLAR TO BASE OR ROBINHOOD.** `amount` of
    /// your private USDC and its gas in your private ETH, both withdrawn to a
    /// fresh sender; then the sender's approval of Ethereum's SpokePool and
    /// its deposit straight to `payee` as the network's dollar. What arrives
    /// is the amount less Across's fee.
    private static func sendDollar(amount: String, to chainId: Int, payee: String, network: PrivacyNetwork, feeShown: String?,
                                   stage: @escaping @MainActor (String) -> Void) async throws -> Sent {
        var p = try await begin(symbol: "USDC", to: chainId, payee: payee)
        if let done = await alreadyDeposited(p, amount: amount, network: network) { return done }
        let sender = (index: p.index, address: p.address, root: p.root)
        // What left your private balance: the earlier send's, never `amount`.
        let leaving = p.amount ?? amount
        // Each leg by itself: gas that went and dollars that did not are told
        // apart, so a retry takes out only what is missing.
        let dollars = PrivateAwayPending.step(hash: p.withdrawal, handedAt: p.handedAt,
                                              held: try await holding(p.handedAt) { try await PrivateRPC.tokenBalance(network, token: FreshTx.homeUSDC, of: sender.address) }, now: Date())
        let gas = PrivateAwayPending.step(hash: p.gasWithdrawal, handedAt: p.gasHandedAt,
                                          held: try await holding(p.gasHandedAt) { try await PrivateRPC.decimal(network, "eth_getBalance", [sender.address, "latest"]) }, now: Date())
        if dollars == .wait || gas == .wait { throw Failure.onItsWay(p.address) }
        if dollars == .withdraw {
            guard let first = await quoteDollar(amount: leaving, to: chainId, sender: sender.address, payee: payee),
                  FreshTx.homeWorthIt(input: leaving, output: first.outputAmount, floor: "1") else {
                throw Failure.across(String(localized: "Across won't carry this amount"))
            }
        }
        if gas == .withdraw {
            // Its gas, half again, in your private ETH (the Railgun sender's way).
            // **WHAT GAS DOESN'T USE STAYS AT THE SENDER** while a refund could
            // need it (`holds`); the leftover sweep brings it back after.
            let fees = try await PrivateRPC.fees(network)
            let up = dollarGas(maxFee: fees.maxFee)
            guard let ethPool = network.yieldPool(for: PrivateMove.eth),
                  let fee = Decimal(string: await PrivateMove.relayerFee(ethPool, network: network) ?? ""), fee > 0,
                  (Decimal(string: PrivateMoneyStore.shared.spendable(chainId: network.chainId, symbol: "ETH")) ?? 0) >= up + fee else {
                throw Failure.across(String(localized: "Its gas needs a little private ETH"))
            }
            await stage(String(localized: "Sending from Privacy Pools…"))
            let at = Date()
            p.gasWithdrawal = try await withdraw(PrivateMove.eth, PrivateMoney.plain(up), p, network: network,
                                                 gasQuote: PrivateMoney.plain(fee)) { $0.gasHandedAt = at }
            p.gasHandedAt = at
            keep(p)
        }
        if dollars == .withdraw {
            await stage(String(localized: "Sending from Privacy Pools…"))
            let at = Date()
            p.withdrawal = try await withdraw(FreshTx.homeUSDC, leaving, p, network: network, feeShown: feeShown) { $0.amount = leaving; $0.handedAt = at }
            p.amount = leaving
            p.handedAt = at
            keep(p)
            #if DEBUG
            NSLog("privateAway| dollar withdrawn to sender | %@ | %@ USDC units", YourAccount.short(sender.address), leaving)
            #endif
        }
        await stage(String(localized: "Waiting for Ethereum…"))
        if let out = p.gasWithdrawal, !out.isEmpty {
            guard try await arrived(out, network, reverted: { p.gasWithdrawal = nil; p.gasHandedAt = nil; keep(p) }) else { throw Failure.onItsWay(out) }
        }
        if !p.withdrawal.isEmpty {
            guard try await arrived(p.withdrawal, network, reverted: { p.withdrawal = ""; p.handedAt = nil; p.amount = nil; keep(p) }) else {
                throw Failure.onItsWay(p.withdrawal)
            }
        }
        let node = network.rpcUrl, name = network.name
        let held = PrivateAwayPending.capped(try await PrivateRPC.tokenBalance(network, token: FreshTx.homeUSDC, of: sender.address), at: p.amount)
        guard held != "0" else { throw Failure.across(String(localized: "Across didn't answer. Your USDC waits at a one-time address.")) }
        let fees = try await PrivateRPC.fees(network)
        // The approval, unless the SpokePool may already take it.
        let allowanceData = "0xdd62ed3e" + String(repeating: "0", count: 24) + sender.address.dropFirst(2).lowercased()
            + String(repeating: "0", count: 24) + FreshTx.awaySpoke.dropFirst(2)
        let allowed = ((try? await PrivateRPC.call(network, "eth_call", [["to": FreshTx.homeUSDC, "data": allowanceData], "latest"])) as? String)
            .flatMap { PrivateYield.word($0, 0) } ?? "0"
        if (Decimal(string: allowed) ?? 0) < (Decimal(string: held) ?? 0) {
            guard let approval = FreshTx.approveData(spender: FreshTx.awaySpoke, amount: held) else { throw Failure.gas }
            await stage(String(localized: "Moving it with Across…"))
            let hash = try await FreshSigner.sendDollar(chainId: FreshTx.homeChain, node: node, name: name, to: FreshTx.homeUSDC,
                                                        data: "0x" + approval, index: sender.index, root: sender.root,
                                                        from: sender.address, gas: dollarApproveGas, tip: fees.tip, maxFee: fees.maxFee) { _, _ in }
            try await PrivateRPC.waitFor(hash, on: network)
        }
        guard let quote = await quoteDollar(amount: held, to: chainId, sender: sender.address, payee: payee),
              FreshTx.homeWorthIt(input: held, output: quote.outputAmount, floor: "1") else {
            throw Failure.across(String(localized: "Across didn't answer. Your USDC waits at a one-time address."))
        }
        let now = Int(Date().timeIntervalSince1970)
        guard quote.fillDeadline > now, quote.fillDeadline <= now + YourAccountAcross.maxDeadlineSeconds,
              let data = FreshTx.awayDollarDeposit(to: chainId, sender: sender.address, payee: payee, input: held,
                                                   output: quote.outputAmount, relayer: quote.exclusiveRelayer,
                                                   quoteTimestamp: quote.quoteTimestamp, fillDeadline: quote.fillDeadline,
                                                   exclusivity: quote.exclusivity) else { throw Failure.across(String(localized: "Across's terms changed")) }
        let estimate = Int(try await PrivateRPC.decimal(network, "eth_estimateGas",
                                                        [["from": sender.address, "to": FreshTx.awaySpoke, "data": data, "value": "0x0"]])) ?? 0
        #if DEBUG
        NSLog("privateAway| dollar deposit | %@ leaves, %@ arrives on %d | estimate %d of %d", held, quote.outputAmount, chainId,
              estimate, dollarDepositGas)
        #endif
        guard estimate > 0, estimate <= dollarDepositGas else { throw Failure.gas }
        await stage(String(localized: "Moving it with Across…"))
        let hash = try await FreshSigner.sendDollar(chainId: FreshTx.homeChain, node: node, name: name, to: FreshTx.awaySpoke, data: data,
                                                    index: sender.index, root: sender.root, from: sender.address,
                                                    gas: dollarDepositGas, tip: fees.tip, maxFee: fees.maxFee) { signed, _ in
            p.deposit = signed
            keep(p)
            watch(sender, until: quote.fillDeadline)
        }
        finished(p)
        #if DEBUG
        NSLog("privateAway| dollar sent | %@ | to %@ on %d", hash, YourAccount.short(payee), chainId)
        #endif
        return Sent(hash: hash, symbol: "USDC", amount: p.amount ?? held)
    }
}
