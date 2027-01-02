import Foundation
import SwiftData

/// **PRIVATE MONEY ON ETHEREUM.** The same three acts as on
/// Sepolia — into your private balance, from it to an address, and Take it
/// back — with mainnet's one difference: the sender is YOUR ACCOUNT, the 7579
/// Safe on this phone, signing with Face ID. Shipping code, in every build
/// (`PrivateMainnet.on` is the kill switch); the DEBUG test sender is never
/// used here.
///
/// **The owner is your account's address.** A private account's keystore
/// entry names an owner, and the pool lets only that owner take a note back
/// (`PoolVault.ragequit` checks `msg.sender == ownerAddress`, else
/// `PoolVault_InvalidOwnerAddress()`, 0x7db3fe30) and pays it to that owner.
/// So the owner must be an address the person controls and can receive at,
/// on Ethereum — the account itself. It registers by an ordinary Face ID
/// operation (`Keystore.setAuthPolicy` and `setViewingKey` key on
/// `msg.sender`), riding the first deposit; the relayed EIP-712 variant
/// (`setAuthPolicyWithSig`) is not used: it would need the Safe's EIP-1271
/// signature from a passkey, the relayer's standalone registration is not
/// served ("INTL-05"), and the first deposit pays gas from the account
/// anyway. Proven in simulation against mainnet (`mainnet-sim.mjs`): the
/// registration and a deposit as the account, then the ragequit as the
/// account, the ETH back in it.
///
/// **Always earning.** Every deposit goes to the token's yield pool:
/// ETH into ppETH (the router takes native ETH and refunds
/// what it did not use), USDC into ppUSDC (an approval, then the router).
/// Plain USDC is disabled on 0xBow's Entrypoint; plain ETH is not used.
@MainActor
enum PrivateOnEthereum {

    static var network: PrivacyNetwork { .ethereum }
    static var accountNetwork: YourAccountOp.Network { YourAccountOp.ethereum }

    enum Failure: Error, Equatable {
        case noAccount, noRoot, notOwner, noPool, curve
        /// Max sent `sent` of its `of` notes and stopped: the rest stays private.
        case partly(sent: Int, of: Int, why: String)
    }

    /// Your account's address: the owner of every private account on Ethereum.
    static var owner: String? { YourAccountKey.address }

    /// Opens root `id`'s private account on Ethereum, owned by your account.
    /// `reason` asks for the device owner first (what spends without your
    /// account's own signature: a relayed send); nil reads, or moves money
    /// with an operation that asks Face ID itself.
    @discardableResult
    static func open(_ id: String, reason: String?) async throws -> String {
        guard PrivateMainnet.on else { throw PrivacyNetwork.Refusal.notServed(network.chainId) }
        // Any open replaces the engine's account: a warm one is gone.
        warm = nil
        openedKey = nil
        guard let owner else { throw Failure.noAccount }
        if let reason { try await PrivateRootKey.unlock(reason: reason) }
        guard var root = PrivateRootKey.root(id) else { throw Failure.noRoot }
        defer { for i in root.indices { root[i] = 0 } }
        guard let derived = PrivateRoot.derive(root, .poolSeed) else { throw Failure.curve }
        var seed = Data(derived)
        defer { seed.resetBytes(in: 0..<seed.count) }
        openedKey = try await PrivacyEngine.shared.open(seed: seed, owner: owner, network: network).viewingPublicKey
        return owner
    }

    /// The viewing key of the account the engine has open, and those the
    /// keystore was seen to hold for their owner.
    private static var openedKey: String?
    private static var keysThere: Set<String> = []

    // MARK: - Which root is the account

    /// "owner|root": the root whose keys the keystore was seen to hold.
    private static let registeredKey = "privateEthereum.registeredRoot.v1"

    private static var registered: String? {
        let kept = (UserDefaults.standard.string(forKey: registeredKey) ?? "").split(separator: "|")
        guard kept.count == 2, let owner, kept[0] == owner.lowercased() else { return nil }
        return String(kept[1])
    }

    private static func remember(_ root: String) {
        guard let owner, registered != root else { return }
        UserDefaults.standard.set(owner.lowercased() + "|" + root, forKey: registeredKey)
    }

    /// The root whose account the pool knows as yours on Ethereum. Your
    /// account registers one set of keys, so with several roots on this phone
    /// only one can hold notes: the registered one, whichever is oldest.
    static var account: String? {
        PrivacyEngineWire.account(roots: PrivateRootKey.roots().map(\.id), registered: registered)
    }

    /// The same, made the first time something private is.
    static func ensureAccount() throws -> String { try account ?? PrivateRootKey.ensure() }

    /// Whether the keystore holds the open account's keys; nil for none
    /// registered, or an answer nobody could read.
    private static func holdsOpenKeys() async -> Bool? {
        guard let key = openedKey, let owner, let data = PrivateMoney.viewingKeyCall(owner: owner) else { return nil }
        if keysThere.contains(owner + key) { return true }
        let answer = try? await PrivateRPC.call(network, "eth_call", [["to": network.keystore, "data": data], "latest"]) as? String
        let same = PrivacyEngineWire.registered(answer, is: key)
        if same == true { keysThere.insert(owner + key) }
        return same
    }

    /// **NO DEPOSIT UNDER KEYS THE KEYSTORE DOES NOT HOLD.** It says an
    /// account is registered, never by which root, and a new phone can make a
    /// root before iCloud Keychain brings the one that registered. A note made
    /// under the wrong one could be neither sent nor taken back. Called in
    /// `exclusive` after `open(root)`; an answer nobody could read stops
    /// nothing. Another root on this phone that did register is opened
    /// instead, so the root returned is the one to deposit into.
    static func checkKeys(_ root: String) async throws -> String {
        guard let same = await holdsOpenKeys() else { return root }
        if same { remember(root); return root }
        for other in PrivateRootKey.roots().map(\.id) where other != root {
            try await open(other, reason: nil)
            guard await holdsOpenKeys() == true else { continue }
            privateLog("privateEthereum| another root on this phone is registered | using it")
            remember(other)
            return other
        }
        privateLog("privateEthereum| registered with another root's keys | nothing deposited")
        throw YourAccountChain.Failure(message: String(localized: "Key not here yet. It comes with iCloud Keychain"))
    }

    /// With several roots on this phone and none known to be the registered
    /// one, says whether `root`, open now, is. Asked once a launch for each.
    static func learn(_ root: String) async {
        guard registered == nil, !learned.contains(root), PrivateRootKey.roots().count > 1 else { return }
        guard let same = await holdsOpenKeys() else { return }
        learned.insert(root)
        if same { remember(root) }
    }

    private static var learned: Set<String> = []

    /// The pool's terms for a token (`Entrypoint.assets` on the share):
    /// the smallest deposit and 0xBow's vetting fee. Read 2026-10-26: ppETH
    /// 0.004, ppUSDC 10, no vetting fee on either.
    static func terms(_ pool: PrivacyNetwork.YieldPool) async -> FreshAddress.AssetConfig? {
        guard let data = FreshAddress.assetsCall(token: pool.share),
              let answer = await ethCall(to: network.entrypoint, data: data) else { return nil }
        return FreshAddress.assetConfig(answer)
    }

    static func ethCall(to: String, data: String) async -> String? {
        guard let url = URL(string: network.rpcUrl) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["jsonrpc": "2.0", "id": 1, "method": "eth_call", "params": [["to": to, "data": data], "latest"]]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (answer, http) = await IngestSupport.sendRequest(request, service: PrivacyEngine.service), http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: answer) as? [String: Any] else { return nil }
        return json["result"] as? String
    }

    // MARK: - Into your private balance

    /// What a deposit left: its transaction when one was named, and the
    /// note's commitment, kept either way.
    struct Deposited: Equatable {
        let tx: String?
        let commitment: String
        /// Sent and not seen within two minutes: `PrivatePending` follows it.
        let pending: Bool
    }

    /// The pool's rate rises every second, so one that rose between sizing a
    /// deposit and pricing it is over its budget by a hair and refused. Sized
    /// again, up to three times in all: nothing is signed yet.
    private static func sized<T>(_ prepare: () async throws -> T) async throws -> T {
        for _ in 0..<2 {
            do { return try await prepare() } catch let f as PrivacyEngineWire.Failure where f.name == "InvalidYieldAmount" {
                privateLog("privateEthereum| the rate moved while sizing, sized again")
            }
        }
        return try await prepare()
    }

    /// Moves at most `budget` (base units, fees included) of `token` (ETH or
    /// USDC) from your account into the root's private account, earning:
    /// the registration the first time, the token's approval, the router's
    /// deposit, all in one Face ID operation, simulated first. Keeps the note
    /// waiting for approval.
    ///
    /// **KEPT WHETHER OR NOT IT WAS SEEN (the review of 2026-10-26, finding
    /// 2).** Landed with no transaction named (only the nonce moved), the
    /// note is kept with no hash; not seen in two minutes (`.pending`), the
    /// note is kept and the operation followed by its id (`PrivatePending`)
    /// until the bundler, the nonce or the pool says what became of it — and
    /// the discovery cadence (`PrivateWatch.findNotes`) finds any note that
    /// landed and was never kept.
    /// `roundUps`: Round-ups' first move (`RoundUpsFirstMove`), which says
    /// so and leaves the fee its share of the same USDC.
    static func deposit(token: String, budget: String, context: ModelContext?, roundUps: Bool = false,
                        stage: @escaping @Sendable (YourAccountChain.Stage) async -> Void,
                        proving: @escaping () -> Void = {}) async throws -> Deposited {
        guard let pool = network.yieldPool(for: token), let hex = PrivateMoney.hex(budget) else { throw Failure.noPool }
        let wanted = try ensureAccount()
        // One flow at a time through the engine (finding 8): opened, the
        // registration read and the deposit proved together.
        let (account, owner, calls, d) = try await PrivacyEngine.exclusive {
            let owner = try await open(wanted, reason: nil)
            let account = try await checkKeys(wanted)
            let engine = PrivacyEngine.shared
            var calls: [(to: String, data: String, value: String)] = []
            if try await !engine.isRegistered().registered {
                let registration = try await engine.prepareRegister()
                for tx in registration.txs {
                    guard tx.to.lowercased() == network.keystore.lowercased() else { throw Failure.notOwner }
                    calls.append((tx.to, tx.data, PrivateMoney.decimal(hex: tx.value)))
                }
            }
            proving()
            let d = try await sized { try await engine.prepareYieldDeposit(tokenId: token, budget: hex) }
            return (account, owner, calls, d)
        }
        var all = calls
        // The router of the token's own pool, carrying at most the budget.
        guard d.tx.to.lowercased() == pool.router.lowercased(), d.share.lowercased() == pool.share.lowercased(),
              let carried = Decimal(string: PrivateMoney.decimal(hex: d.tx.value)), let most = Decimal(string: budget),
              carried <= most else { throw Failure.noPool }
        for a in try approvalsChecked(d.approvals, pool: pool, most: most) { all.append(a) }
        all.append((d.tx.to, d.tx.data, PrivateMoney.decimal(hex: d.tx.value)))
        let followed = YourAccountChain.Followed()
        let sent = try await YourAccountChain.$following.withValue(followed) {
            try await YourAccountChain.privateCalls(all, on: accountNetwork,
                                                      reason: roundUps ? String(localized: "Move Round-ups to Privacy Pools") : String(localized: "Move to private"),
                                                      spending: roundUps ? [.init(network: accountNetwork, token: YourAccountOp.dollar(on: accountNetwork),
                                                                                  amount: budget, to: pool.router, toName: nil)] : [],
                                                      stage: stage)
        }
        let figure = PrivateMoney.figure(PrivateMoney.decimal(hex: d.underlyingNeeded), decimals: pool.underlyingDecimals, symbol: pool.symbol)
        let title = roundUps ? PrivateMoney.roundUpsTitle(figure: figure) : PrivateMoney.activityTitle(figure: figure, to: nil)
        let hash: String?
        switch sent.outcome {
        case .landed(let tx, _): hash = tx
        case .pending: hash = nil
        case .dryRun: throw YourAccountChain.Failure(message: String(localized: "This send could not be written"))
        }
        PrivateMoneyStore.shared.add(.init(commitment: d.commitment, label: d.label, labelHash: d.labelHash,
                                           symbol: pool.symbol, amount: PrivateMoney.decimal(hex: d.shares),
                                           decimals: pool.shareDecimals, chainId: network.chainId, tx: hash ?? "", at: Date(),
                                           status: .waiting, root: account, share: pool.share))
        if let hash, let context { PrivateActivity.land(hash: hash, title: title, chainId: network.chainId, context: context) }
        if case .pending = sent.outcome, let id = followed.id {
            PrivatePending.shared.add(.init(id: id, chainId: network.chainId, account: owner, nonceKey: SafeABI.hex(followed.nonceKey),
                                            nonce: followed.nonce, at: Date(), commitment: d.commitment, title: title,
                                            reserved: nil, toPrivate: true))
        }
        privateLog("privateEthereum| deposited | %@ | %@ | owner %@ | label hash %@", hash ?? "not yet seen", figure, YourAccount.short(owner), d.labelHash)
        if case .pending = sent.outcome { return Deposited(tx: nil, commitment: d.commitment, pending: true) }
        return Deposited(tx: hash, commitment: d.commitment, pending: false)
    }

    // MARK: - From your private balance

    /// Sends `amount` (base units of the token) from the root's approved
    /// private balance to `to`, through 0xBow's relayer, which posts it and
    /// pays the gas for a fee taken in shares. To a plain address the router
    /// pays the token out (native ETH for ETH); to an address whose owner has
    /// a private account of their own (`balanceToBalance`) it is
    /// a transfer inside the pool, balance to balance, nothing paid out.
    /// Asks for the device owner first. Returns the relayer's transaction
    /// hash. The whole of it runs alone through the engine (finding 8): no
    /// other flow can open another account between the proof and the relay.
    /// `gasQuote`: this send is another move's gas, and this is the relayer's
    /// fee (in wei) that move was priced on (`RelayFeeRule.holdsGas`).
    /// `feeShown`: the fee on the page, in the token's base units.
    static func send(token: String, amount: String, to: String, balanceToBalance: Bool = false,
                     reason: String = String(localized: "Send from Privacy Pools"),
                     gasQuote: String? = nil, feeShown: String? = nil,
                     announce: Bool = false,
                     upTo: Bool = false,
                     parts: Int = 1,
                     recount: (@MainActor () -> Int)? = nil,
                     reverted: (@MainActor (_ tx: String, _ words: String) -> Void)? = nil,
                     step: (@Sendable (SendStep) async -> Void)? = nil) async throws -> String {
        guard network.yieldPool(for: token) != nil, PrivateMoney.isAddress(to), let hex = PrivateMoney.hex(amount) else { throw Failure.noPool }
        guard let account else { throw Failure.noRoot }
        // Told when you are away from Casberi: the relayer took
        // it, or nothing left (every throw here comes before the relay
        // answers). Only a send you asked for (`announce`): the gas a Railgun
        // send or a private address tops up through here is its own move's
        // part, never news of its own.
        let started = Int(Date().timeIntervalSince1970)
        guard announce else {
            let tx = try await relayedSend(account: account, token: token, hex: hex, to: to,
                                           balanceToBalance: balanceToBalance, reason: reason, gasQuote: gasQuote, feeShown: feeShown, amount: amount, upTo: upTo, parts: parts, recount: recount, step: step)
            settle(account: account, to: to, tx: tx, reverted: reverted)
            return tx
        }
        let handed = Handed()
        do {
            let tx = try await relayedSend(account: account, token: token, hex: hex, to: to,
                                           balanceToBalance: balanceToBalance, reason: reason, gasQuote: gasQuote, feeShown: feeShown, amount: amount, upTo: upTo, parts: parts, recount: recount) { s in
                if case .sending = s { await handed.mark() }
                await step?(s)
            }
            settle(account: account, to: to, tx: tx, reverted: reverted, announce: true)
            Task { await Notifications.outcome(.moveSent, id: "pools:" + tx, place: "Privacy Pools",
                                               body: String(localized: "Sent on Ethereum"), mark: "Privacy Pools") }
            return tx
        } catch {
            // A lost answer is not a refusal: the relayer may have taken it.
            let body: String
            if nothingWent(error, handed: await handed.value) { body = String(localized: "Nothing was sent") }
            else if case Failure.partly = error { body = PrivateMove.words(error, network: network) }
            else { body = MoveFailure.words(PrivateMove.words(error, network: network), moved: .maybe) }
            Task { await Notifications.outcome(.moveFailed, id: "pools:\(started)", place: "Privacy Pools",
                                               body: body, mark: "Privacy Pools") }
            throw error
        }
    }

    /// **READ AGAIN ONCE IT LANDED (2026-11-26, user: "there is not a
    /// deduction in my balance or increase in public").** The relayer answers
    /// with a hash before Ethereum has the transaction, so the read right
    /// after it still finds the spent notes unspent, and the public account's
    /// holdings stand on their window. Twice, at a block or so and at three:
    /// your notes as the pool holds them (no prompt: nothing spends), and the
    /// recipient's holdings dropped.
    ///
    /// **AND ASK WHETHER IT WENT (0xBow, privacy-pools-website-v2 #125, a
    /// mainnet send of 2026-11-21).** The relayer's hash is not a landing:
    /// mined after the approved set moved, the send reverts and nothing is
    /// spent, while this said Sent. Each read asks Ethereum for its receipt,
    /// through the same Tor door as every private read (`PrivateRPC`; the
    /// relayer, not you, sent it). Reverted: the notes go back to the engine,
    /// the Activity row goes, and the send says so in its sheet, the capsule
    /// and, while you are away, a notification.
    private static func settle(account: String, to: String?, tx: String,
                               reverted: (@MainActor (_ tx: String, _ words: String) -> Void)?, announce: Bool = false, swap: Bool = false) {
        Task { @MainActor in
            var mined = false
            for wait in [30, 150] {
                try? await Task.sleep(for: .seconds(wait))
                // Asked until it is seen mined; the reads go on twice either way.
                let outcome = mined ? true : PrivacyEngineWire.relayOutcome(receipt: try? await PrivateRPC.call(network, "eth_getTransactionReceipt", [tx]))
                mined = outcome == true
                privateLog("privateEthereum| settle | after %d s | %@", wait, outcome.map { $0 ? "mined" : "REVERTED" } ?? "not mined yet")
                if outcome == false {
                    await unsend(tx: tx, reverted: reverted, announce: announce, swap: swap)
                    return
                }
                await PrivateWatch.findNotes(of: account, on: network)
                // Not at a fixed time after the withdrawal (privacy pass
                // 2026-12-18): a read of the recipient exactly 30 s after a
                // relay lands pairs the two for whoever answers it.
                if let to {
                    try? await Task.sleep(for: .seconds(Int.random(in: 20...240)))
                    await WalletIngest.invalidateHoldings(addresses: [to])
                }
            }
        }
    }

    static var revertedWords: String {
        String(localized: "Ethereum send failed. Nothing spent. Retry.")
    }

    /// A relayed send Ethereum reverted: undo what saying Sent did.
    private static func unsend(tx: String, reverted: (@MainActor (_ tx: String, _ words: String) -> Void)?, announce: Bool, swap: Bool = false) async {
        let words = swap ? String(localized: "Ethereum swap failed. Nothing spent. Retry.") : revertedWords
        let back = try? await PrivacyEngine.shared.release(tx: tx)
        privateLog("privateEthereum| reverted | %@ | %d notes back", tx, back?.released ?? -1)
        if let context = SharedStore.live?.mainContext {
            // A failed delete waits for the next pass, never a silent `try?` (item 7).
            PrivateActivity.drop(ref: PrivateMoney.activityPrefix + tx.lowercased(), in: context)
        }
        PrivateSendSteps.shared.reverted(words, from: swap ? .poolsSwap : .privacyPools)
        reverted?(tx, words)
        if announce {
            await Notifications.outcome(.moveFailed, id: "pools:" + tx, place: "Privacy Pools", body: words, mark: "Privacy Pools")
        }
        if let root = account { await PrivateWatch.findNotes(of: root, on: network) }
    }

    // MARK: - Warm before the hold (2026-11-27)

    /// **THE ACCOUNT OPENS WHILE YOU TYPE.** "Preparing" was opening your
    /// private account in the engine and reading the pool, 30 to 60 s after
    /// Face ID. Send's sheet opens it ahead (no Face ID: it reads, it never
    /// spends); a hold within `warmFor` of it asks Face ID and proves at once.
    /// Any other open replaces the account and forgets it (`open`).
    private(set) static var warm: (id: String, at: Date)?
    static let warmFor: TimeInterval = 120

    /// A background read opened and read `root`: a send waiting behind it, or
    /// opened soon after, proves on that read instead of making it again.
    /// Called inside `exclusive`, right after `discover`.
    static func readNow(_ root: String) { warm = (root, .now) }

    static func prewarm() async {
        guard let account, PrivateMainnet.on else { return }
        if let w = warm, w.id == account, Date().timeIntervalSince(w.at) < warmFor / 2 { return }
        let t = Date()
        do {
            try await PrivacyEngine.exclusive {
                // Read while this waited its turn (`readNow`): not read twice.
                if let w = warm, w.id == account, Date().timeIntervalSince(w.at) < warmFor / 2 { return }
                _ = try await open(account, reason: nil)
                PrivateMoneyStore.shared.reconcile(try await PrivacyEngine.shared.discover(), root: account, network: network)
                warm = (account, .now)
            }
            privateLog("privateEthereum| warmed in %.1f s", Date().timeIntervalSince(t))
        } catch {
            privateLog("privateEthereum| warm failed | %@", String(describing: error))
        }
    }

    /// Where a send stands, so the foot says it (2026-11-26, user: "nothing
    /// happens" — it said Confirm with Face ID through the read, the proof
    /// and the relay).
    enum SendStep: Sendable {
        case opening, preparing, proving, sending
        /// Max's send `k` of `n`, one note each.
        case part(Int, Int)
        /// The relayer took it: its transaction.
        case relayed(String)
    }

    /// Whether a proof was handed to the relayer.
    actor Handed {
        private(set) var value = false
        func mark() { value = true }
    }

    /// Whether a send that threw surely left nothing: never handed over, or
    /// refused in words. A send already in flight, or one Ethereum would now
    /// revert, may be a second copy of this very one: a relay whose answer
    /// was lost is asked again on another circuit.
    static func nothingWent(_ error: Error, handed: Bool) -> Bool {
        if case Failure.partly = error { return false }
        guard handed else { return true }
        // The fee's own refusal (`relayedSend`): it comes before a relay, and
        // only after the relays before it were refused.
        if error is YourAccountChain.Failure { return true }
        guard let f = error as? PrivacyEngineWire.Failure, let kind = RelayerRefusal.kind(f.message) else { return false }
        return !kind.answersACopy
    }

    /// An amount of base units, as a Double: for bounds, never for sums.
    static func units(_ amount: String) -> Double { RelayFeeRule.units(amount) }

    /// The fee grew past half of the amount while it proved; before the hold
    /// the page says so itself (`PrivateMove.feeLeast`).
    private static var feeOverHalf: YourAccountChain.Failure {
        .init(message: String(localized: "The sending fee is over half of the amount. Nothing sent."))
    }

    /// A fee the send is not made at: too high, or not the one that was signed.
    private static var feeRefused: YourAccountChain.Failure {
        .init(message: String(localized: "Sending fee far above the one quoted. Nothing sent. Try later."))
    }

    private static func relayedSend(account: String, token: String, hex: String, to: String,
                                    balanceToBalance: Bool, reason: String, gasQuote: String? = nil, feeShown: String? = nil, amount: String, upTo: Bool, parts: Int = 1, recount: (@MainActor () -> Int)? = nil,
                                    step: (@Sendable (SendStep) async -> Void)?) async throws -> String {
        // Read before anything is asked for: no price from the node, no send.
        let maxFee = try await gasQuote == nil ? 0 : Double(PrivateRPC.fees(network).maxFee)
        let gasLeg = gasQuote.map { (quoted: Double($0) ?? 0, maxFee: maxFee) }
        return try await PrivacyEngine.exclusive {
            await step?(.opening)
            let engine = PrivacyEngine.shared
            if let w = warm, w.id == account, Date().timeIntervalSince(w.at) < warmFor, engine.running {
                // Opened and read while you typed (`prewarm`): Face ID alone.
                try await PrivateRootKey.unlock(reason: reason)
                await step?(.preparing)
                privateLog("privateEthereum| warm | opened %d s ago", Int(Date().timeIntervalSince(w.at)))
            } else {
                try await open(account, reason: reason)
                await step?(.preparing)
                PrivateMoneyStore.shared.reconcile(try await engine.discover(), root: account, network: network)
            }
            // Max's sends counted again from what the pool holds now.
            var parts = parts
            if parts > 1, let recount { parts = max(await recount(), 1) }
            // The relayer's fee holds a short while, and proving on the phone
            // can outlast it (measured 2026-11-18: "FeeCommitmentExpired", 11 s
            // late): prove and quote once more, then relay; nothing went out.
            // **MAX IS EVERY NOTE IN ONE SEND (2026-11-28):** 0xBow's relayer
            // prices a send by the notes it spends since 2026-11-20, so Max
            // spends them all in one proof (`upTo`). If it still refuses a
            // multi-note send, Max falls back to one note per send, `parts`
            // in a row, each the largest not handed over yet (2026-11-27).
            var relayed: PrivacyEngineWire.Relayed? = nil
            var oneNote = false
            outer: while true {
            for k in 1...max(parts, 1) {
            if parts > 1 { await step?(.part(k, parts)) }
            // Max's sends a breath apart: the relayer limits how fast one
            // asker may come back (it throttled the third of three).
            if k > 1 { try await Task.sleep(for: .seconds(10)) }
            var tries = 0
            var firstFee: Double?
            do {
            while true {
                tries += 1
                await step?(.proving)
                let spend: PrivacyEngineWire.PreparedSpend
                do {
                    spend = balanceToBalance ? try await engine.prepareTransfer(tokenId: token, amount: hex, to: to)
                        : try await engine.prepareWithdraw(tokenId: token, amount: hex, to: to, upTo: upTo, oneNote: oneNote)
                } catch let f as PrivacyEngineWire.Failure where f.name == "FeeNotAsQuoted" {
                    // The relayer signed another fee than it named (`heldQuote`).
                    privateLog("privateEthereum| fee not as quoted | %@", f.message)
                    throw feeRefused
                }
                // The relayer's fee, held (security review 2026-12-18): never
                // half of what is sent, and a quote asked again after a
                // "stale" answer never above half again the first one. A
                // relayer that baits with a stale fee gets nothing.
                // A quote with no fee is refused, not waved through (Fable
                // review 2026-12-19): the relayer would set its own.
                guard let fee = spend.fee?.feeAmount.map(Self.units) else { throw feeRefused }
                let first = firstFee ?? fee
                firstFee = first
                guard let pool = network.yieldPool(for: token),
                      gasLeg.map({ RelayFeeRule.holdsGas(fee: fee, first: first, quoted: $0.quoted, maxFee: $0.maxFee) })
                        ?? RelayFeeRule.holds(fee: fee, first: first, amount: Self.units(hex), shown: feeShown.map(Self.units),
                                              tokenDecimals: pool.underlyingDecimals, shareDecimals: pool.shareDecimals) else {
                    if gasLeg == nil, let pool = network.yieldPool(for: token),
                       RelayFeeRule.overHalf(fee: fee, amount: Self.units(hex), tokenDecimals: pool.underlyingDecimals, shareDecimals: pool.shareDecimals) {
                        throw feeOverHalf
                    }
                    throw feeRefused
                }
                // And what is paid out is what was asked for: the fee comes on
                // top. Max sends what its notes leave after it, and a transfer
                // inside the pool pays nothing out.
                guard balanceToBalance || upTo
                        || spend.fee?.quotedUnderlyingOut.map({ RelayFeeRule.pays(out: Self.units($0), amount: Self.units(hex)) }) == true else {
                    throw feeRefused
                }
                do {
                    await step?(.sending)
                    relayed = try await engine.relay(handle: spend.handle)
                    break
                } catch let f as PrivacyEngineWire.Failure where PrivateMove.staleFee(f) && tries < 3 {
                    // Gas rose past the quote while it proved (2026-11-27, on
                    // the phone: "the quoted relay fee no longer covers the
                    // transaction cost"): nothing went out, so quote and
                    // prove again at today's gas.
                    privateLog("privateEthereum| fee quote stale before the relay (%@) | proving again", f.name)
                } catch let f as PrivacyEngineWire.Failure where PrivateMove.staleRoot(f) && tries < 2 {
                    // **THE APPROVED SET MOVED (0xBow, website-v2 #125, seen on
                    // mainnet 2026-11-21):** the proof named a root the pool no
                    // longer takes. Nothing went out: once, after the set has
                    // had a moment to settle, prove again on today's.
                    privateLog("privateEthereum| approved set moved before the relay | proving again")
                    try await Task.sleep(for: .seconds(20))
                } catch let f as PrivacyEngineWire.Failure where PrivateMove.throttled(f) && tries < 4 {
                    // **TOO MANY REQUESTS IS "WAIT" (2026-11-27, on the phone:
                    // Max's third send, 36 s after its second, "ThrottlerException:
                    // Too Many Requests").** Nothing went: wait, then again.
                    privateLog("privateEthereum| relayer throttled | waiting %d s", 15 * tries)
                    try await Task.sleep(for: .seconds(15 * tries))
                }
            }
            } catch let f as PrivacyEngineWire.Failure where upTo && !oneNote && relayed == nil && PrivateMove.multiNoteRefused(f) {
                // The relayer would not take several notes at once: one per send.
                oneNote = true
                parts = max(await recount?() ?? 1, 1)
                privateLog("privateEthereum| max | multi-note send refused | one note per send, %d sends", parts)
                continue outer
            } catch let f as PrivacyEngineWire.Failure where f.name == "NoteTooSmall" && relayed != nil {
                // What is left is worth less than a fee: Max is done.
                privateLog("privateEthereum| max | stopped at %d of %d: the rest is under a fee", k - 1, parts)
                break
            } catch where relayed != nil {
                // Some went: say how many, never "nothing was sent".
                throw Failure.partly(sent: k - 1, of: parts, why: PrivateMove.words(error, network: network))
            }
            if parts > 1, let relayed { privateLog("privateEthereum| max | %d of %d relayed | %@", k, parts, relayed.tx) }
            }
            break outer
            }
            guard let relayed else { throw Failure.noPool }
            privateLog("privateEthereum| relayed | %@ | %@ | %@ to %@", balanceToBalance ? "balance to balance" : "paid out", relayed.tx, amount, YourAccount.short(to))
            // Sent is said when the relayer took it (2026-11-27: the toast
            // said "Sending" through the minute this read takes).
            await step?(.relayed(relayed.tx))
            if let after = try? await engine.discover() { PrivateMoneyStore.shared.reconcile(after, root: account, network: network) }
            // Spent: the next send reads afresh.
            warm = nil
            return relayed.tx
        }
    }

    // MARK: - A swap inside the pool (2026-12-14)

    /// What a swap would leave you with now: your approved notes priced by
    /// 0xBow's relayer and LI.FI, nothing proved. Opens the account to read
    /// (no Face ID) where nothing has since `prewarm`.
    static func quoteSwap(_ swap: PrivacyEngineWire.Swap) async throws -> PrivacyEngineWire.SwapQuote {
        guard let account else { throw Failure.noRoot }
        return try await PrivacyEngine.exclusive {
            try Task.checkCancellation()
            let engine = PrivacyEngine.shared
            if warm?.id != account || !engine.running {
                _ = try await open(account, reason: nil)
                PrivateMoneyStore.shared.reconcile(try await engine.discover(), root: account, network: network)
                warm = (account, .now)
            }
            return try await engine.quoteSwap(swap)
        }
    }

    /// Swaps `swap.amount` of one approved private balance for another, in
    /// one transaction of 0xBow's relayer: the notes out, LI.FI, and a new
    /// note in. Face ID first; nothing leaves under `swap.atLeast`. The new
    /// note is a new deposit, so it waits for 0xBow's approval: kept as
    /// waiting here, followed as every deposit's is (`PrivateWatch`).
    static func swap(_ swap: PrivacyEngineWire.Swap, to pool: PrivacyNetwork.YieldPool,
                     reverted: (@MainActor (_ tx: String, _ words: String) -> Void)? = nil,
                     step: (@Sendable (SendStep) async -> Void)? = nil) async throws -> (tx: String, made: PrivacyEngineWire.PreparedSwap) {
        guard network.relaySwaps != nil, swap.atLeast != nil else { throw Failure.noPool }
        guard let account else { throw Failure.noRoot }
        let (tx, made) = try await PrivacyEngine.exclusive {
            await step?(.opening)
            let engine = PrivacyEngine.shared
            let reason = String(localized: "Swap in Privacy Pools")
            if let w = warm, w.id == account, Date().timeIntervalSince(w.at) < warmFor, engine.running {
                try await PrivateRootKey.unlock(reason: reason)
                await step?(.preparing)
            } else {
                try await open(account, reason: reason)
                await step?(.preparing)
                PrivateMoneyStore.shared.reconcile(try await engine.discover(), root: account, network: network)
            }
            var tries = 0
            while true {
                tries += 1
                await step?(.proving)
                let made = try await engine.prepareSwap(swap)
                guard made.share.lowercased() == pool.share.lowercased() else { throw Failure.noPool }
                do {
                    await step?(.sending)
                    let relayed = try await engine.relay(handle: made.handle)
                    privateLog("privateEthereum| swap relayed | %@", relayed.tx)
                    PrivateMoneyStore.shared.add(PrivateMoney.Note(
                        commitment: made.commitment, label: made.label, labelHash: made.labelHash, symbol: pool.symbol,
                        amount: PrivateMoney.decimal(hex: made.noteShares), decimals: pool.shareDecimals, chainId: network.chainId,
                        tx: relayed.tx, at: Date(), status: .waiting, root: account, share: pool.share))
                    await step?(.relayed(relayed.tx))
                    if let after = try? await engine.discover() { PrivateMoneyStore.shared.reconcile(after, root: account, network: network) }
                    warm = nil
                    return (relayed.tx, made)
                } catch let f as PrivacyEngineWire.Failure where PrivateMove.staleFee(f) && tries < 3 {
                    privateLog("privateEthereum| swap fee stale (%@) | again", f.name)
                } catch let f as PrivacyEngineWire.Failure where PrivateMove.staleRoot(f) && tries < 2 {
                    privateLog("privateEthereum| swap root moved | again")
                    try await Task.sleep(for: .seconds(20))
                } catch let f as PrivacyEngineWire.Failure where PrivateMove.throttled(f) && tries < 4 {
                    try await Task.sleep(for: .seconds(15 * tries))
                }
            }
        }
        settle(account: account, to: nil, tx: tx, reverted: { tx, words in
            // Nothing was made: the note it would have left goes too.
            PrivateMoneyStore.shared.remove(commitment: made.commitment)
            reverted?(tx, words)
        }, announce: true, swap: true)
        return (tx, made)
    }

    // MARK: - Balance to balance

    /// Whether `owner` has a private account of its own on `net`: a viewing
    /// key registered in the keystore. Read with no account open (one
    /// `eth_call` through the engine's door). Nil when the node did not
    /// answer (Tor not up yet): unknown is never read as "no".
    static func hasPrivateAccount(_ owner: String, on net: PrivacyNetwork) async -> Bool? {
        guard let data = PrivateMoney.viewingKeyCall(owner: owner) else { return false }
        guard let answer = try? await PrivateRPC.call(net, "eth_call", [["to": net.keystore, "data": data], "latest"]) as? String else {
            return nil
        }
        return PrivateMoney.hasViewingKey(answer)
    }

    // MARK: - Round-ups into your private balance

    /// The deposit a Face ID operation on Ethereum carries for round-ups:
    /// `units` of USDC into ppUSDC for the root's account, the registration
    /// with it the first time, the approval and the router's deposit — as
    /// calls for your account's operation, the send's own beside them. The
    /// deposit is proved now; kept (`keep`) once the operation is sent —
    /// landed, or on its way and followed (`PrivatePending`, finding 2).
    struct Ride {
        let calls: [(to: String, data: String, value: String)]
        let keep: PrivateMoney.Note
        let figure: String
        /// What the network it leaves from spends, a bridged ride's input:
        /// the budget and Across's fee; nil on Ethereum.
        var spends: String? = nil
        /// What a bridged ride's deposit takes on Ethereum: `spends` less Across's fee.
        var arrives: String? = nil
    }

    /// **A DEPOSIT A BRIDGE PAYS:** the ppUSDC router's call for
    /// `budget` of USDC arriving on Ethereum, proved now with the bridge's
    /// headroom, no approvals. An account not registered on Ethereum is told
    /// so: the keystore takes its viewing key only from the account itself.
    /// ETH into ppETH, the budget its value (2026-12-23).
    static func bridgedDeposit(_ asset: YourAccountAcross.Asset = .dollar, budget: String) async throws
        -> (router: String, data: [UInt8], note: PrivateMoney.Note, figure: String) {
        guard let pool = asset == .eth ? network.yieldPool(for: PrivateMove.eth) : network.yield.first(where: { !$0.native }), let hex = PrivateMoney.hex(budget) else { throw Failure.noPool }
        let wanted = try ensureAccount()
        let (account, d) = try await PrivacyEngine.exclusive {
            let engine = PrivacyEngine.shared
            // Opened ahead (`prewarm`), it is not opened again.
            let ready = warm.map { $0.id == wanted && Date().timeIntervalSince($0.at) < warmFor } ?? false
            if !ready || !engine.running { _ = try await open(wanted, reason: nil) }
            guard try await engine.isRegistered().registered else {
                throw YourAccountChain.Failure(message: String(localized: "Make one private deposit on Ethereum first"))
            }
            let account = try await checkKeys(wanted)
            return (account, try await sized { try await engine.prepareBridgedYieldDeposit(tokenId: asset == .eth ? PrivateMove.eth : pool.underlying, budget: hex) })
        }
        guard d.tx.to.lowercased() == pool.router.lowercased(), d.share.lowercased() == pool.share.lowercased(),
              PrivateMoney.decimal(hex: d.tx.value) == (asset == .eth ? budget : "0"), let data = SafeABI.hexBytes(d.tx.data) else { throw Failure.noPool }
        let note = PrivateMoney.Note(commitment: d.commitment, label: d.label, labelHash: d.labelHash, symbol: pool.symbol,
                                     amount: PrivateMoney.decimal(hex: d.shares), decimals: pool.shareDecimals, chainId: network.chainId,
                                     tx: "", at: Date(), status: .waiting, root: account, share: pool.share)
        return (pool.router, data, note, PrivateMoney.figure(budget, decimals: pool.underlyingDecimals, symbol: pool.symbol))
    }

    /// **ETH PAYS WHEN THE DOLLAR IS SHORT (user: "i want the
    /// simplest for the user").** Your private balance takes round-ups in
    /// USDC only. Where the account holds less of the network's dollar than
    /// the ride spends (`spends`, else `units`) beside what the operation's
    /// own sends and swaps take (`leaving`), the ride opens with a swap of
    /// ETH for what is short, written by Swap's own code (`swapQuote`,
    /// `YourAccountSwap.checked`) and its minimum covering the shortfall. No
    /// price, no pool, no answer, or ETH that could not also pay the fee
    /// (`RoundUps.ethCovers`, beside the ETH the operation sends,
    /// `ethLeaving`): the ride as it was, and the operation's
    /// simulation drops it if the dollar is not there — the change keeps
    /// counting, and nothing is said.
    static func fundedByETH(_ ride: Ride, units: String, on net: YourAccountOp.Network, account: String,
                            leaving: String, ethLeaving: String) async -> Ride {
        typealias Chain = YourAccountChain
        let dollar = YourAccountOp.dollar(on: net)
        guard let held = await Chain.balance(net, dollar, of: account),
              let short = RoundUps.dollarShort(spends: ride.spends ?? units, leaving: leaving, held: held) else { return ride }
        guard let price = await Chain.exchangePrice(net, YourAccountOp.eth),
              let wei = RoundUps.ethFor(short: short, ethPrice: price),
              let eth = await Chain.balance(net, YourAccountOp.eth, of: account),
              RoundUps.ethCovers(swap: wei, leaving: ethLeaving, held: eth),
              let quote = try? await Chain.swapQuote(net, sell: YourAccountOp.eth, buy: dollar, amount: wei, account: account),
              YourAccountOp.atMost(short, quote.minimumBuy),
              let checked = YourAccountSwap.checked(quote, sell: YourAccountOp.eth, amount: wei, chainId: net.chainId),
              checked.approvals.isEmpty else {
            privateLog("roundUpsPrivate| no swap from ETH | short %@", short)
            return ride
        }
        let swap = checked.calls.map { (to: $0.to, data: SafeABI.hex($0.data), value: $0.value) }
        privateLog("roundUpsPrivate| swaps %@ wei of ETH for %@ of %@", wei, short, dollar.symbol)
        return Ride(calls: swap + ride.calls, keep: ride.keep, figure: ride.figure, spends: ride.spends)
    }

    static func roundUpsRide(units: String) async throws -> Ride {
        guard let pool = network.yield.first(where: { !$0.native }), let hex = PrivateMoney.hex(units) else { throw Failure.noPool }
        let wanted = try ensureAccount()
        // Alone through the engine (finding 8): the fresh watch or a send
        // from another root cannot open between this open and this proof.
        let (account, calls, d) = try await PrivacyEngine.exclusive {
            _ = try await open(wanted, reason: nil)
            let account = try await checkKeys(wanted)
            let engine = PrivacyEngine.shared
            var calls: [(to: String, data: String, value: String)] = []
            if try await !engine.isRegistered().registered {
                for tx in try await engine.prepareRegister().txs {
                    guard tx.to.lowercased() == network.keystore.lowercased() else { throw Failure.notOwner }
                    calls.append((tx.to, tx.data, PrivateMoney.decimal(hex: tx.value)))
                }
            }
            return (account, calls, try await engine.prepareYieldDeposit(tokenId: pool.underlying, budget: hex))
        }
        var all = calls
        guard d.tx.to.lowercased() == pool.router.lowercased(), d.share.lowercased() == pool.share.lowercased(),
              PrivateMoney.decimal(hex: d.tx.value) == "0",
              let most = Decimal(string: PrivateMoney.decimal(hex: d.maxUnderlyingIn)), let budget = Decimal(string: units),
              most <= budget else { throw Failure.noPool }
        for a in try approvalsChecked(d.approvals, pool: pool, most: budget) { all.append(a) }
        all.append((d.tx.to, d.tx.data, "0"))
        let note = PrivateMoney.Note(commitment: d.commitment, label: d.label, labelHash: d.labelHash, symbol: pool.symbol,
                                     amount: PrivateMoney.decimal(hex: d.shares), decimals: pool.shareDecimals, chainId: network.chainId,
                                     tx: "", at: Date(), status: .waiting, root: account, share: pool.share)
        return Ride(calls: all, keep: note,
                    figure: PrivateMoney.figure(PrivateMoney.decimal(hex: d.underlyingNeeded), decimals: pool.underlyingDecimals, symbol: pool.symbol))
    }

    /// The approvals the page hands back, read in Swift before they join the
    /// batch (Fable review 2026-12-19): the page is a bundle of npm code, and
    /// anything it returns rides the person's Face ID. At most one, and only
    /// `approve(spender, amount)` on the pool's own token, to 0xBow's router,
    /// entrypoint or pool, for no more than the budget, carrying no ETH.
    static func approvalsChecked(_ approvals: [PrivacyEngineWire.Tx], pool: PrivacyNetwork.YieldPool,
                                 most: Decimal) throws -> [(to: String, data: String, value: String)] {
        guard approvals.count <= 1 else { throw Failure.noPool }
        let spenders = [pool.router, network.entrypoint, network.pool].map { $0.lowercased() }
        return try approvals.map { a in
            let data = a.data.lowercased()
            guard a.to.lowercased() == pool.underlying.lowercased(),
                  PrivateMoney.decimal(hex: a.value) == "0",
                  data.count == 2 + 8 + 128, data.hasPrefix("0x095ea7b3") else { throw Failure.noPool }
            let words = data.dropFirst(10)
            let spender = "0x" + words.prefix(64).suffix(40)
            guard words.prefix(24).allSatisfy({ $0 == "0" }), spenders.contains(String(spender)),
                  let amount = Decimal(string: PrivateMoney.decimal(hex: "0x" + words.suffix(64))),
                  amount <= most else { throw Failure.noPool }
            return (a.to, a.data, "0")
        }
    }

    // MARK: - Take it back

    /// The ragequit of one note, then the zap turning its shares back into
    /// the token (and WETH into ETH through the pinned SwapRouter02, finding
    /// 1), in ONE Face ID operation from your account — the owner, the only
    /// address the pool lets send it, and the one it pays. Simulated first.
    /// Returns the hash (nil when only the nonce moved, or not yet seen) and
    /// what came back; one not yet seen is followed (`PrivatePending`) and
    /// its note leaves when it lands (finding 2).
    static func takeBack(_ note: PrivateMoney.Note) async throws -> (hash: String?, figure: String, pending: Bool) {
        guard let share = note.share, let pool = network.yieldPool(for: share), let root = note.root else { throw Failure.noPool }
        let (owner, quit) = try await PrivacyEngine.exclusive {
            let owner = try await open(root, reason: nil)
            let engine = PrivacyEngine.shared
            PrivateMoneyStore.shared.reconcile(try await engine.discover(), root: root, network: network)
            return (owner, try await engine.prepareRagequit(commitment: note.commitment))
        }
        guard quit.recipient.lowercased() == owner.lowercased() else { throw Failure.notOwner }
        let shares = PrivateMoney.decimal(hex: quit.value)
        // What the shares are worth now; the share only rises, so unwrapping
        // this much of WETH never asks for more than the zap paid.
        guard let preview = PrivateYield.uint(shares).map({ "0x4cdad506" + $0 }),
              let answer = await ethCall(to: pool.share, data: preview), let worth = PrivateYield.word(answer, 0),
              let after = PrivateYield.takeBackCalls(pool: pool, shares: shares, owner: owner, worth: worth) else { throw Failure.noPool }
        // The ragequit goes to 0xBow's pool and nowhere else (Fable review
        // 2026-12-19): the page writes this call, and it rides your Face ID.
        guard quit.tx.to.lowercased() == network.pool.lowercased(),
              PrivateMoney.decimal(hex: quit.tx.value) == "0" else { throw Failure.notOwner }
        let calls = [(to: quit.tx.to, data: quit.tx.data, value: PrivateMoney.decimal(hex: quit.tx.value))]
            + after.map { (to: $0.to, data: $0.data, value: "0") }
        let followed = YourAccountChain.Followed()
        let sent = try await YourAccountChain.$following.withValue(followed) {
            try await YourAccountChain.privateCalls(calls, on: accountNetwork, reason: String(localized: "Take it back"), stage: { _ in })
        }
        let figure = PrivateMoney.figure(worth, decimals: pool.underlyingDecimals, symbol: pool.symbol)
        switch sent.outcome {
        case .landed(let tx, _):
            PrivateMoneyStore.shared.remove(commitment: note.commitment)
            return (tx, figure, false)
        case .pending:
            if let id = followed.id {
                PrivatePending.shared.add(.init(id: id, chainId: network.chainId, account: owner, nonceKey: SafeABI.hex(followed.nonceKey),
                                                nonce: followed.nonce, at: Date(), commitment: note.commitment,
                                                title: PrivateMoney.takenBackTitle(figure: figure, to: YourAccount.short(owner)),
                                                reserved: nil, toPrivate: true, exits: true))
            }
            return (nil, figure, true)
        case .dryRun:
            throw YourAccountChain.Failure(message: String(localized: "This send could not be written"))
        }
    }
}
