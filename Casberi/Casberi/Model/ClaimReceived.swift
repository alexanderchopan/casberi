import Foundation
import P256K
import SwiftData

/// **A CLAIM LINK SOMEONE GAVE YOU, OPENED IN CASBERI
/// (docs/specs/claim-links-spec.md, built 2026-12-18).** A link to
/// `casberi.app/claim` opens the app (a universal link, `applinks:casberi.app`)
/// and raises one sheet: what it holds and on which network, and two ways
/// to claim it.
///
/// - **Into your private account** (Ethereum only): a Privacy Pools deposit
///   into ppETH or ppUSDC, proved here for your account and SIGNED BY THE
///   LINK'S KEY (`FreshTx.Tx(linkClaim:)`), its gas out of the link. The
///   sender sees the link go into the pool and nothing after: the note's
///   owner is hidden in its commitment. Your account must be registered on
///   Ethereum (its first private deposit does that). A USDC link's ETH does
///   not cover a deposit's gas, so your private ETH pays the rest, relayed.
///   A deposit 0xBow refuses comes back by ragequit, which pays the note's
///   OWNER (your account, `PoolVault`'s `msg.sender == ownerAddress`), from
///   Needs you's Take it back, as every refused deposit does.
/// - **To your public account**: the link's way home (`ClaimLinks.sweep`),
///   on Ethereum or Base.
///
/// The key lives in memory while the sheet is up and is zeroed when it
/// closes. It is never logged, never stored, never put in a row.
@MainActor @Observable
final class ClaimReceived {
    static let shared = ClaimReceived()

    struct Opened: Identifiable, Equatable {
        let id = UUID()
        let chainId: Int
        let address: String
        /// One of your own links: its own sheet opens instead.
        let own: String?
    }

    enum Work: Equatable { case privately, publicly }

    var opened: Opened?
    /// The link's ETH and USDC (nil: none read), and its key's nonce.
    private(set) var eth: String?
    private(set) var usdc: String?
    private(set) var nonce: String?
    private(set) var registered: Bool?
    /// What the private deposit carries (wei for ETH, USDC's units).
    private(set) var budget: String?
    /// A USDC link: the ETH it lacks for its gas, which your private ETH pays.
    private(set) var gasShort: String?
    /// What that takes at most, as the page says it; nil while not priced.
    private(set) var gasPays: ClaimLink.GasPays?
    private(set) var readFailed = false
    private(set) var working: Work?
    /// What the line says while working, or why it stopped.
    private(set) var line: String?
    private(set) var done = false

    @ObservationIgnored private var key: [UInt8]?
    /// Links whose gas was sent since Casberi opened: each is paid once, so
    /// a payment still landing, or one the link's maker took, is not made again.
    @ObservationIgnored private var gasSent: Set<String> = []
    #if DEBUG
    @ObservationIgnored private var sample = false
    #endif

    // MARK: - Opening one

    /// Opens `link` if it is a claim link; false for anything else. Never logs it.
    @discardableResult
    func open(_ link: String) -> Bool {
        guard let (chainId, k) = ClaimLink.parse(link),
              let pk = try? P256K.Recovery.PrivateKey(dataRepresentation: Data(k), format: .uncompressed),
              let address = SignerKey.ethereumAddress(uncompressedPublicKey: [UInt8](pk.publicKey.dataRepresentation)) else { return false }
        // The same link handed in twice (the URL and the activity both) opens once.
        if opened?.address.lowercased() == address.lowercased() { return true }
        forget()
        let own = ClaimLinks.shared.links.first { $0.address.lowercased() == address.lowercased() }?.id
        if own == nil { key = k }
        opened = Opened(chainId: chainId, address: address, own: own)
        NSLog("claimReceived| opened | %@ | %@", ClaimLink.name(chainId) ?? "-", own == nil ? "someone's" : "yours")
        return true
    }

    /// The sheet closed: the key goes.
    func forget() {
        if var k = key { for i in k.indices { k[i] = 0 }; key = nil }
        eth = nil; usdc = nil; nonce = nil; registered = nil; budget = nil; gasShort = nil; gasPays = nil
        readFailed = false; working = nil; line = nil; done = false
        #if DEBUG
        sample = false
        #endif
    }

    var offer: ClaimLink.Offer? {
        guard let opened else { return nil }
        if opened.own != nil { return .own }
        guard let eth, let nonce else { return nil }
        return ClaimLink.offer(chainId: opened.chainId, own: false, spent: done || ClaimLink.spent(nonce: nonce, eth: eth, usdc: usdc),
                               registered: registered, budget: budget)
    }

    var symbol: String { (usdc ?? "0") != "0" ? "USDC" : "ETH" }

    var figure: String? {
        guard let eth else { return nil }
        if let usdc, usdc != "0" { return PrivateMoney.figure(usdc, decimals: 6, symbol: "USDC") }
        return PrivateMoney.figure(eth, decimals: 18, symbol: "ETH")
    }

    // MARK: - Reading it

    func read() async {
        guard let opened, opened.own == nil else { return }
        #if DEBUG
        if sample { return }
        #endif
        readFailed = false
        do {
            let chainId = opened.chainId
            async let state = ClaimLinks.read(opened.address, on: chainId)
            // Unread, the USDC is not none: a USDC link's gas alone would read as the gift.
            async let dollars = ClaimLinks.tokenBalance(opened.address, on: chainId)
            let (n, e) = try await state
            let u = try await dollars
            guard self.opened == opened else { return }
            nonce = n; eth = e; usdc = u
            NSLog("claimReceived| read | %@ | nonce %@ | %@", ClaimLink.name(chainId) ?? "-", n, u != "0" ? "USDC" : "ETH")
            guard ClaimLink.depositsOn(chainId), !ClaimLink.spent(nonce: n, eth: e, usdc: u) else { return }
            if let account = YourAccountKey.address { registered = await RoundUpsFirstMove.shared.isRegistered(account) }
            await plan()
        } catch {
            readFailed = true
            privateLog("claimReceived| read failed | %@", String(describing: error))
        }
    }

    /// What a private claim carries, at today's fee.
    private func plan() async {
        let network = PrivacyNetwork.ethereum
        guard let eth, let fees = try? await PrivateRPC.fees(network) else { return }
        if let usdc, usdc != "0" {
            guard let pool = network.yield.first(where: { $0.symbol == "USDC" }), let floor = await PrivateMove.minimumBudget(pool),
                  let have = Decimal(string: usdc), let least = Decimal(string: floor), have >= least,
                  let gas = ClaimLink.tokenDepositGas(eth: eth, maxFee: String(fees.maxFee)) else { budget = nil; return }
            budget = usdc
            gasShort = gas.short == "0" ? nil : gas.short
            // Priced before anything is offered; the quote names no address.
            if let short = gasShort, let ethPool = network.yieldPool(for: PrivateMove.eth),
               let quote = await PrivateMove.relayerFee(ethPool, network: network) {
                gasPays = ClaimLink.gasPays(short: short, quote: quote)
            } else {
                gasPays = nil
            }
        } else {
            guard let pool = network.yieldPool(for: PrivateMove.eth), let floor = await PrivateMove.minimumBudget(pool) else { budget = nil; return }
            budget = ClaimLink.depositBudget(balance: eth, maxFee: String(fees.maxFee), minimum: floor)
            gasShort = nil
            gasPays = nil
        }
    }

    // MARK: - To your public account

    func claimPublic() async -> String? {
        guard working == nil, let opened, opened.own == nil, let nonce else { return nil }
        #if DEBUG
        if sample { line = String(localized: "A sample: nothing to claim"); return nil }
        #endif
        guard let account = YourAccountKey.address else { line = ClaimLinks.words(ClaimLinks.Failure.noRoot); return nil }
        guard let k = key, let pk = try? P256K.Recovery.PrivateKey(dataRepresentation: Data(k), format: .uncompressed) else { return nil }
        working = .publicly
        line = nil
        defer { working = nil }
        do {
            let hash = try await ClaimLinks.sweep(key: pk, address: opened.address, chainId: opened.chainId, account: account,
                                                  nonce: Int(nonce) ?? 0) { _ in }
            done = true
            // Its arrival lands as your account's own transaction: no row here.
            privateLog("claimReceived| public | %@ | %@", ClaimLink.name(opened.chainId) ?? "-", hash)
            return String(localized: "Claimed to your public account")
        } catch {
            line = ClaimLinks.words(error)
            privateLog("claimReceived| public failed | %@", String(describing: error))
            return nil
        }
    }

    // MARK: - Into your private account

    private enum Stop: Error { case planned, gas(Int), notYet }

    func claimPrivate(context: ModelContext?) async -> String? {
        guard working == nil, let opened, opened.own == nil, ClaimLink.depositsOn(opened.chainId),
              case .rows(privately: .claim, _)? = offer, let budget, eth != nil else { return nil }
        #if DEBUG
        if sample { line = String(localized: "A sample: nothing to claim"); return nil }
        #endif
        guard let k = key, let pk = try? P256K.Recovery.PrivateKey(dataRepresentation: Data(k), format: .uncompressed) else { return nil }
        let network = PrivacyNetwork.ethereum
        let dollars = symbol == "USDC"
        guard let pool = network.yield.first(where: { $0.symbol == (dollars ? "USDC" : "ETH") }), let hexBudget = PrivateMoney.hex(budget) else { return nil }
        working = .privately
        line = String(localized: "Preparing…")
        defer { working = nil }
        do {
            let fees = try await PrivateRPC.fees(network)
            // Read again: gas an earlier try paid may have landed since.
            if dollars { self.eth = try await ClaimLinks.read(opened.address, on: 1).balance }
            // A USDC link's gas: what its own ETH lacks comes from your
            // private ETH, relayed (nothing names you), before anything else,
            // and never more than the page said.
            if dollars, let eth = self.eth, let gas = ClaimLink.tokenDepositGas(eth: eth, maxFee: String(fees.maxFee)), gas.short != "0" {
                let link = opened.address.lowercased()
                guard !gasSent.contains(link) else {
                    throw YourAccountChain.Failure(message: String(localized: "Its gas was already sent. Try again in a minute"))
                }
                guard let shown = gasPays, let pay = ClaimLink.gasToSend(short: gas.short, shown: shown) else {
                    let before = gasPays
                    await plan()
                    throw YourAccountChain.Failure(message: gasPays == nil ? String(localized: "0xBow's relayer did not answer")
                        : before == nil ? String(localized: "Its gas is priced now. Claim again")
                        : String(localized: "Gas rose. Nothing was sent. Claim again"))
                }
                line = String(localized: "Paying its gas…")
                let quote = shown.quote
                let handed = PrivateOnEthereum.Handed()
                let tx: String
                do {
                    tx = try await PrivateOnEthereum.send(token: PrivateMove.eth, amount: pay, to: opened.address,
                                                          reason: String(localized: "Claim into your private account"), gasQuote: quote,
                                                          reverted: { [weak self] _, _ in self?.gasSent.remove(link) }) { s in
                        if case .sending = s { await handed.mark() }
                    }
                } catch {
                    if !PrivateOnEthereum.nothingWent(error, handed: await handed.value) { gasSent.insert(link) }
                    throw error
                }
                gasSent.insert(link)
                privateLog("claimReceived| gas from private ETH | %@ wei | %@", pay, tx)
                guard try await FreshSigner.landed(tx, on: network) else { throw Stop.notYet }
                self.eth = try await ClaimLinks.read(opened.address, on: 1).balance
            }
            // Proved for your account, alone through the engine (finding 8).
            line = String(localized: "Proving…")
            let wanted = try PrivateOnEthereum.ensureAccount()
            let (account, d) = try await PrivacyEngine.exclusive {
                try await PrivateOnEthereum.open(wanted, reason: nil)
                guard try await PrivacyEngine.shared.isRegistered().registered else {
                    throw YourAccountChain.Failure(message: String(localized: "Make one private deposit on Ethereum first"))
                }
                let account = try await PrivateOnEthereum.checkKeys(wanted)
                return (account, try await PrivacyEngine.shared.prepareYieldDeposit(tokenId: pool.underlying, budget: hexBudget))
            }
            let most = PrivateMoney.decimal(hex: d.maxUnderlyingIn)
            guard FreshAddress.matchesYield(to: d.tx.to, value: d.tx.value, approvals: d.approvals.count, budget: budget, pool: pool) else {
                throw Stop.planned
            }
            line = String(localized: "Sending…")
            if dollars {
                guard (Decimal(string: most) ?? .greatestFiniteMagnitude) <= (Decimal(string: budget) ?? 0),
                      let approve = FreshTx.approval(pool: pool, amount: most) else { throw Stop.planned }
                let approval = try await send(to: approve.to, data: approve.data, value: "0x0", gas: ClaimLink.approveGas, fees: fees, key: pk, from: opened.address)
                guard try await FreshSigner.landed(approval, on: network, seconds: 120) else { throw Stop.notYet }
            }
            let estimate = Int(try await PrivateRPC.decimal(network, "eth_estimateGas",
                                                            [["from": opened.address, "to": d.tx.to, "data": d.tx.data, "value": d.tx.value]])) ?? 0
            guard estimate > 0, estimate <= ClaimLink.depositGas else { throw Stop.gas(estimate) }
            let hash = try await send(to: d.tx.to, data: d.tx.data, value: d.tx.value, gas: ClaimLink.depositGas, fees: fees, key: pk, from: opened.address)
            // Kept as it goes: the note is yours, waiting on 0xBow's review.
            PrivateMoneyStore.shared.add(.init(commitment: d.commitment, label: d.label, labelHash: d.labelHash, symbol: pool.symbol,
                                               amount: PrivateMoney.decimal(hex: d.shares), decimals: pool.shareDecimals, chainId: network.chainId,
                                               tx: hash, at: Date(), status: .waiting, root: account, share: pool.share))
            let figure = PrivateMoney.figure(PrivateMoney.decimal(hex: d.underlyingNeeded), decimals: pool.underlyingDecimals, symbol: pool.symbol)
            privateLog("claimReceived| deposited | %@ | label hash %@", hash, d.labelHash)
            done = true
            guard try await FreshSigner.landed(hash, on: network, seconds: 120) else {
                return String(localized: "Sent; Ethereum has not confirmed it yet")
            }
            if let context { PrivateActivity.land(hash: hash, title: PrivateMoney.activityTitle(figure: figure, to: nil), chainId: network.chainId, context: context) }
            Task { await PrivateMoneyStore.shared.refresh(force: true) }
            return String(localized: "Claimed into your private account")
        } catch Stop.notYet, ClaimLinks.Failure.unseen {
            line = String(localized: "Sent; Ethereum has not confirmed it yet")
            return nil
        } catch {
            line = (error as? Stop).map { _ in String(localized: "The move did not match what arrived") } ?? PrivateMove.words(error, network: network)
            privateLog("claimReceived| private failed | %@", String(describing: error))
            return nil
        }
    }

    /// One of the claim's own transactions, signed by the link's key.
    private func send(to: String, data: String, value: String, gas: Int, fees: (tip: UInt64, maxFee: UInt64),
                      key: P256K.Recovery.PrivateKey, from: String) async throws -> String {
        let nonce = try await ClaimLinks.call(1, "eth_getTransactionCount", [from, "pending"]) as? String ?? "0x0"
        guard let tx = FreshTx.Tx(linkClaim: 1, nonce: nonce, maxPriorityFeePerGas: "0x" + String(fees.tip, radix: 16),
                                  maxFeePerGas: "0x" + String(fees.maxFee, radix: 16), gas: "0x" + String(gas, radix: 16),
                                  to: to, value: value, data: data) else { throw Stop.planned }
        return try await ClaimLinks.send(tx, key: key, address: from, chainId: 1)
    }

    #if DEBUG
    /// `-claimLinkOpen eth|usdc|empty|base|setup|own`: the sheet as a link
    /// opening it would raise it, over a made-up key and made-up balances.
    /// Nothing is read and nothing can be sent.
    func sample(_ kind: String) {
        if kind == "own" {
            guard let id = ClaimLinks.shared.sample(usdc: false), let link = ClaimLinks.shared.links.first(where: { $0.id == id }),
                  let url = ClaimLinks.shared.url(link) else { return }
            open(url)
            return
        }
        let k = (0..<32).map { UInt8((Int($0) * 37 + 11) & 0xff) }
        guard let url = ClaimLink.url(chainId: kind == "base" ? 8453 : 1, key: k), open(url) else { return }
        sample = true
        nonce = kind == "empty" ? "1" : "0"
        eth = kind == "usdc" ? "300000000000000" : kind == "empty" ? "0" : "10000000000000000"
        usdc = kind == "usdc" ? "25000000" : "0"
        registered = kind != "setup"
        budget = kind == "usdc" ? usdc : "8750000000000000"
        gasShort = kind == "usdc" ? "1030000000000000" : nil
        gasPays = gasShort.flatMap { ClaimLink.gasPays(short: $0, quote: "270000000000000") }
    }
    #endif
}
