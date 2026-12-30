import Foundation
import Observation

/// **YOUR RAILGUN POCKET.** The private balance for any token
/// on Ethereum other than ETH and USDC: a Railgun wallet that belongs to your
/// account (the Safe on this phone), opened in `RailgunEngine`.
///
/// **One root, as the rest of private money.** The wallet's
/// phrase is made from 32 bytes of your private root (`.railgunWallet`) and
/// the SDK's encryption key from another 32 (`.railgunDatabase`), so a new
/// phone with the root in iCloud Keychain gets the same wallet back. They are
/// read without Face ID, as the pool seed is, so the balance reads in the
/// background (user, 2026-11-07: "view freely"); what spends asks for you
/// first (`PrivateRootKey.unlock`), then your account's Face ID.
///
/// **Your account sends both doors.** In: the token's approval to Railgun's
/// proxy and the shield, ONE operation (`YourAccountChain.privateCalls`:
/// simulated against Ethereum's real state, then Face ID; a call that would
/// fail signs nothing). Out: the proxy call carrying the unshield proof, as a
/// plain call from your account, never the EIP-7702 form Railgun's SDK
/// writes for a plain wallet (`forSafe`). Your account pays both doors' gas,
/// as every move of yours does.
///
/// Nothing here draws: Move and Holdings read it (built next); a DEBUG build
/// drives it with `-railgunPocket`.
@MainActor
enum RailgunPocket {

    static var accountNetwork: YourAccountOp.Network { YourAccountOp.ethereum }

    /// Railgun's proxy on Ethereum: the shield's and the unshield's one door.
    static let proxy = "0xfa7093cdd9ee6932b4eb2c9e1cde7ce00b1fa4b9"

    /// The checkpoint's first block (tree 4): a wallet whose creation is not
    /// known scans from here, so nothing sent to it is ever missed.
    static let checkpointBlock = 25_849_756

    enum Failure: Error, Equatable {
        case noAccount, noRoot, curve
        /// Handed over and not in a block after four minutes.
        case notMined
        /// In a block, and reverted: nothing moved but its gas.
        case failedOnChain
        /// A sync the roots did not confirm: nothing is spent from it.
        case untrusted
        /// A prepared call that is not your account's plain call to Railgun.
        case notRailgun
        case nothingSpendable
        case notWritten
        /// No broadcaster answered on Waku.
        case noBroadcaster
        /// The wallet holds none of the tokens a broadcaster takes its fee in.
        case noFeeToken
        /// It holds one, still in Railgun's screening (fees added within the hour).
        case feeTokenPending
        /// The send and its fee are more than the wallet can spend.
        case feeNotCovered
        /// The broadcaster asked a fee past its ceiling (security review
        /// 2026-12-18): nothing was sent.
        case feeTooHigh
        /// A fresh sender's gas is more than your private ETH can pay.
        case noPrivateGas
        /// The fresh sender's gas was sent and has not landed yet: try again.
        case gasOnItsWay
        /// A private send to this wallet's own 0zk address.
        case ownAddress
        /// A send to one of your own one-time Receive addresses, which
        /// deposits into Privacy Pools; 0xBow refuses Railgun's money.
        case toPrivacyPools
        /// Take it back: the shield's tokens came from an account that is
        /// not this phone's, so it cannot prove they were yours.
        case notYourShield
        /// Take it back: Railgun has listed the shield since (or it is spent).
        case notReturnable
    }

    /// Ethereum's WETH: what a little ETH for broadcasters' fees becomes.
    static let weth = "0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2"

    /// Whether this build carries the engine: every build since Railgun came to Holdings and Move
    /// (user: "i don't want it hidden"). Kept as the one switch the rows and
    /// sentences ask.
    static var available: Bool { true }

    /// Railgun's fees as the proxy last answered them, in basis points
    /// (`shieldFee`/`unshieldFee`, read on every open); nil
    /// until an open has read them.
    static var shieldFeeBps: Int?
    static var unshieldFeeBps: Int?

    /// **NEVER INTO PRIVACY POOLS (2026-12-15, user: "it should just not be
    /// possible").** Your own one-time Receive addresses move what they are
    /// paid into Privacy Pools by themselves, and 0xBow does not take
    /// Railgun's money: the refused deposit could only come back to your
    /// public account, in the open. Send leaves Railgun out for them, and
    /// every way out of Railgun asks here again.
    static func feedsPrivacyPools(_ address: String) -> Bool {
        let a = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return FreshReceive.shared.entries.contains { $0.address.lowercased() == a }
    }

    // MARK: - Opening

    private static func walletKey(_ root: String) -> String { "railgun.wallet." + root }

    /// Whether your current root has a Railgun wallet to read: one opened on
    /// this phone, or a root this phone did not make. That root
    /// came from iCloud Keychain, so the phone before may have put money in
    /// Railgun, and only a read can say. No root is ever made just to look.
    static var hasWallet: Bool {
        if followRehearsed { return true }
        guard let id = PrivateRootKey.currentID else { return false }
        return UserDefaults.standard.string(forKey: walletKey(id)) != nil || !PrivateRootKey.madeHere(id)
    }

    /// **WHAT COMES BEFORE A SEND IS RUN ONCE MORE.** Opening, the sync and
    /// the proof send nothing, and what fails in them passes: a Tor circuit
    /// that stalls, a node that is silent, a page iOS ended for its memory
    /// (the wallet went with it, so the whole of `work` runs again, never
    /// the last step alone). Said as a failure only when it fails twice.
    /// `work` is told whether it is the first run: Face ID is asked once.
    /// A signature or a send never goes inside.
    private static func twice<T>(_ work: (_ first: Bool) async throws -> T) async throws -> T {
        do { return try await work(true) } catch let failure as RailgunEngineWire.Failure
            where RailgunTrouble.passes(name: failure.name) && !Task.isCancelled {
            privateLog("railgunPocket| once more | %@", failure.name)
            return try await work(false)
        }
    }

    /// Opens your wallet in the engine, made from root `id`. `reason` asks
    /// for the device owner first (what spends); nil only reads.
    @discardableResult
    static func open(reason: String?) async throws -> RailgunEngineWire.Opened {
        try await twice { first in try await openOnce(reason: first ? reason : nil) }
    }

    /// The wallet open and synced, every root checked, then `work` on it:
    /// what a quote reads and a send is proved from.
    private static func ready<T>(reason: String? = nil, unlocked: @MainActor () -> Void = {},
                                 _ work: (RailgunEngineWire.Opened, RailgunEngineWire.Synced) async throws -> T) async throws -> T {
        var said = false
        return try await twice { first in
            let opened = try await openOnce(reason: first ? reason : nil)
            if !said { said = true; unlocked() }
            return try await work(opened, try await sync())
        }
    }

    private static func openOnce(reason: String?) async throws -> RailgunEngineWire.Opened {
        guard YourAccountKey.address != nil else { throw Failure.noAccount }
        let id = try PrivateRootKey.ensure()
        if let reason { try await PrivateRootKey.unlock(reason: reason) }
        guard var root = PrivateRootKey.root(id) else { throw Failure.noRoot }
        defer { for i in root.indices { root[i] = 0 } }
        guard var entropy = PrivateRoot.derive(root, .railgunWallet),
              var key = PrivateRoot.derive(root, .railgunDatabase) else { throw Failure.curve }
        defer { for i in entropy.indices { entropy[i] = 0 }; for i in key.indices { key[i] = 0 } }
        let engine = RailgunEngine.shared
        let warm = engine.isOpen
        // The creation block rides every open: the root can change under a
        // warm engine, when an older one arrives from iCloud Keychain, and a
        // wallet made "now" would never see what it was sent before.
        let opened = try await engine.open(entropy: hex(entropy, prefix: true), encryptionKey: hex(key),
                                           walletID: UserDefaults.standard.string(forKey: walletKey(id)),
                                           creationBlock: checkpointBlock)
        if !followRehearsed { UserDefaults.standard.set(opened.walletID, forKey: walletKey(id)) }
        noteFees(opened)
        // Nothing kept on this phone: the sync that follows builds the trees.
        if !warm { RailgunSync.shared.firstTime = opened.keptLeaves == 0 }
        return opened
    }

    /// **YOUR WALLET'S 24 WORDS, FOR EXPORT KEYS.** The phrase the engine
    /// opens the wallet with (`open` hands it the same entropy), after the
    /// device owner says so. Never makes a root: with none there is no wallet
    /// to export. The caller shows the words once and keeps nothing.
    ///
    /// **Every wallet this phone opened, the current one first.** A phone
    /// that made its own root before iCloud Keychain brought an older one
    /// holds two, and what it shielded under its own sits in that root's
    /// wallet: its words are handed over too, or that money would leave with
    /// nobody.
    static func exportPhrases(reason: String) async throws -> [[String]] {
        guard let id = PrivateRootKey.currentID else { throw Failure.noRoot }
        try await PrivateRootKey.unlock(reason: reason)
        let others = PrivateRootKey.roots().map(\.id)
            .filter { $0 != id && UserDefaults.standard.string(forKey: walletKey($0)) != nil }
        return try ([id] + others).map { id in
            guard var root = PrivateRootKey.root(id) else { throw Failure.noRoot }
            defer { for i in root.indices { root[i] = 0 } }
            guard var entropy = PrivateRoot.derive(root, .railgunWallet) else { throw Failure.curve }
            defer { for i in entropy.indices { entropy[i] = 0 } }
            guard let words = RecoveryPhrase.words(entropy: entropy) else { throw Failure.curve }
            return words
        }
    }

    private static func noteFees(_ opened: RailgunEngineWire.Opened) {
        if let bps = opened.shieldFeeBps.flatMap(Int.init) { shieldFeeBps = bps }
        if let bps = opened.unshieldFeeBps.flatMap(Int.init) { unshieldFeeBps = bps }
    }

    /// "0.25%": a fee in basis points as Railgun's foot says it.
    static func percent(bps: Int) -> String {
        let pct = Double(bps) / 100
        return (pct.rounded() == pct ? String(format: "%.0f", pct) : String(format: "%.2f", pct)
            .replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression)) + "%"
    }

    private static func hex(_ bytes: [UInt8], prefix: Bool = false) -> String {
        (prefix ? "0x" : "") + bytes.map { String(format: "%02x", $0) }.joined()
    }

    /// Reads the pool and your wallet, every root checked. Throws `untrusted`
    /// when a root does not match: the balance it read is not shown as yours.
    ///
    /// **One sync at a time, joined.** The Wallet opening
    /// starts one (`RailgunHoldings.warm`); a quote asked while it runs
    /// waits for that one instead of starting a second, and `RailgunSync`
    /// says how long it has run, for Move's line.
    static func sync() async throws -> RailgunEngineWire.Synced {
        if let running { return try await running.value }
        let task = Task { @MainActor () throws -> RailgunEngineWire.Synced in
            let synced = try await RailgunEngine.shared.sync()
            guard RailgunEngineWire.trusted(synced) else { throw Failure.untrusted }
            if RailgunSync.shared.firstTime { RailgunSync.shared.firstReady += 1 }
            return synced
        }
        running = task
        RailgunSync.shared.since = .now
        RailgunSync.shared.reset()
        defer {
            running = nil
            RailgunSync.shared.since = nil
            RailgunSync.shared.firstTime = false
            RailgunSync.shared.reset()
        }
        return try await task.value
    }

    private static var running: Task<RailgunEngineWire.Synced, Error>?

    // MARK: - What a move costs

    /// Gas your account pays to move a token in (approve and shield, one
    /// Safe transaction): 793,342 measured on mainnet, rounded up.
    static let shieldGas = 800_000
    /// Gas a plain unshield takes: 516,069 measured, rounded
    /// up. A fresh sender's send is the same call.
    static let unshieldGas = 520_000

    /// Ethereum's gas price now, in wei; nil when the node does not answer.
    static func gasPriceWei() async -> Decimal? {
        guard let hex = try? await YourAccountChain.rpc(accountNetwork, "eth_gasPrice", []) as? String else { return nil }
        return Decimal(string: PrivateMoney.decimal(hex: hex))
    }

    /// What Privacy Pools' relayer took to bring a fresh sender its gas, as
    /// `privateGasCovers` last asked it, in wei.
    static var lastRelayerFeeWei: Decimal?

    // MARK: - In

    /// Moves `amount` (base units, decimal) of `token` from your account into
    /// your Railgun wallet: approve and shield, one Face ID operation.
    /// Returns the transaction's hash, or nil while it is not yet seen.
    /// `feesWei`, when given, is ETH for broadcasters' fees moved in beside
    /// it as WETH, in the same operation (`RailgunRouting.addsFees`).
    static func shield(token: String, amount: String, feesWei: String? = nil, clock: @escaping Clock = { nil },
                       stage: @escaping @Sendable (YourAccountChain.Stage) async -> Void) async throws -> String? {
        guard let hexAmount = PrivateMoney.hex(amount) else { throw Failure.notWritten }
        let opened = try await open(reason: nil)
        let prepared = try await RailgunEngine.shared.prepareShield(token: token, amount: hexAmount)
        var calls: [(to: String, data: String, value: String)]
        if token.lowercased() == RailgunRouting.eth {
            // **ETH IN (2026-11-27):** the relay adapter wraps it to WETH and
            // shields it; no approval, and the value is exactly the amount.
            guard let adapter = opened.relayAdapt?.lowercased(), prepared.tx.to.lowercased() == adapter,
                  prepared.approve == nil, PrivateMoney.decimal(hex: prepared.tx.value) == amount else { throw Failure.notRailgun }
            calls = [(to: prepared.tx.to, data: prepared.tx.data, value: amount)]
        } else {
            guard prepared.tx.to.lowercased() == proxy, let approve = prepared.approve,
                  approve.to.lowercased() == token.lowercased(),
                  approve.data.lowercased() == approveCall(amount: hexAmount) else { throw Failure.notRailgun }
            calls = [(to: approve.to, data: approve.data, value: "0"),
                     (to: prepared.tx.to, data: prepared.tx.data, value: PrivateMoney.decimal(hex: prepared.tx.value))]
        }
        if let feesWei {
            calls += try await feeCalls(wei: feesWei)
        }
        let hash = try await carried(calls, reason: String(localized: "Move to private"), clock: clock, stage: stage)
        #if DEBUG
        NSLog("railgunPocket| shielded | %@ | %@ of %@%@", hash ?? "not yet seen", amount, token,
              feesWei.map { " | with \($0) wei for fees" } ?? "")
        #endif
        if feesWei != nil { RailgunHoldings.shared.movedIn(token: weth) }
        RailgunHoldings.shared.movedIn(token: token)
        return hash
    }

    /// `approve(proxy, amount)`, exactly: the only approval a shield may ask.
    static func approveCall(amount hexAmount: String) -> String {
        let digits = hexAmount.lowercased().hasPrefix("0x") ? String(hexAmount.dropFirst(2)) : hexAmount
        let padded = String(repeating: "0", count: max(0, 64 - digits.count)) + digits.lowercased()
        return "0x095ea7b3" + String(repeating: "0", count: 24) + String(proxy.dropFirst(2)) + padded
    }

    // MARK: - Out

    /// Sends `amount` (base units, decimal) of `token` from your Railgun
    /// wallet to `to`: the proof made on this phone, the proxy call sent by
    /// your account. Asks for the device owner first, then Face ID.
    /// `unlocked` runs once you have said yes, so Move's rows start their
    /// clock after Face ID.
    static func send(token: String, amount: String, to: String, unlocked: @MainActor () -> Void = {},
                     clock: @escaping Clock = { nil },
                     stage: @escaping @Sendable (YourAccountChain.Stage) async -> Void) async throws -> String? {
        guard !feedsPrivacyPools(to) else { throw Failure.toPrivacyPools }
        guard PrivateMoney.isAddress(to), let hexAmount = PrivateMoney.hex(amount) else { throw Failure.notWritten }
        let u = try await ready(reason: String(localized: "Send from Railgun"), unlocked: unlocked) { _, synced in
            guard let held = synced.balances.first(where: { $0.token.lowercased() == token.lowercased() }),
                  let spendable = Decimal(string: PrivateMoney.decimal(hex: held.spendable)),
                  let wanted = Decimal(string: amount), wanted <= spendable, wanted > 0 else { throw Failure.nothingSpendable }
            return try await RailgunEngine.shared.prepareUnshield(token: token, amount: hexAmount, to: to, forSafe: true)
        }
        guard u.tx.to.lowercased() == proxy, u.type != 4, u.delegate == nil, u.to.lowercased() == to.lowercased() else {
            throw Failure.notRailgun
        }
        let hash = try await carried([(to: u.tx.to, data: u.tx.data, value: PrivateMoney.decimal(hex: u.tx.value))],
                                     reason: String(localized: "Send from Railgun"), clock: clock, stage: stage)
        #if DEBUG
        NSLog("railgunPocket| unshielded | %@ | %@ of %@ to %@ | proof %d ms", hash ?? "not yet seen", amount, token, YourAccount.short(to), u.proofMs)
        #endif
        return hash
    }

    // MARK: - Take it back (2026-12-11)

    /// **TAKE IT BACK, FROM RAILGUN (unshield-to-origin, wallet 11.3.0).** A
    /// shield still in Railgun's screening, or refused by it, returned whole
    /// to your account, which sent it in. Railgun pays only the account the
    /// shield's own transaction names, once that account proves it is yours:
    /// your account signs Railgun's EIP-712 ownership message (ERC-1271,
    /// `YourAccountMessage`, checked against the chain before it leaves),
    /// after this phone's digest of it equals the engine's. Then the return
    /// is proved here and your account sends it, a plain call to Railgun
    /// paying your account and no one else. Two Face IDs: the signature,
    /// then the send. UNMEASURED with real money (2026-12-11): the first one
    /// is the user's.
    static func takeBack(txid: String, stage: @escaping @Sendable (YourAccountChain.Stage) async -> Void) async throws -> String? {
        guard let account = YourAccountKey.address?.lowercased() else { throw Failure.noAccount }
        var prepared: RailgunEngineWire.PreparedReturn
        do {
            prepared = try await ready(reason: String(localized: "Take it back")) { _, _ in
                try await RailgunEngine.shared.prepareReturn(txid: txid)
            }
        } catch let f as RailgunEngineWire.Failure where f.name == "NotReturnable" {
            throw Failure.notReturnable
        }
        if let needs = prepared.needs {
            var proofs: [RailgunEngineWire.Return.Proof] = []
            for need in needs {
                guard need.address.lowercased() == account else { throw Failure.notYourShield }
                // Railgun's ownership proof and nothing else (Fable review
                // 2026-12-19): the page writes this, and a Permit or an order
                // in its place would be signed by your account.
                guard let typed = EIP712.parse(need.typedData), let digest = EIP712.digest(typed),
                      typed.primaryType == "UnshieldToOriginOwnership",
                      typed.domainName == "RAILGUN Unshield To Origin", typed.chainId == 1,
                      typed.verifyingContract?.lowercased() == Self.proxy,
                      hex(digest, prefix: true) == need.digest.lowercased() else { throw Failure.notRailgun }
                let signature = try await YourAccountMessage.signTypedData(need.typedData, on: accountNetwork, account: need.address,
                                                                           reason: String(localized: "Take it back"))
                proofs.append(.init(address: need.address, signature: hex(signature, prefix: true)))
            }
            prepared = try await RailgunEngine.shared.prepareReturn(txid: txid, proofs: proofs)
        }
        guard let tx = prepared.tx, tx.to.lowercased() == proxy, let recipients = prepared.recipients, !recipients.isEmpty,
              recipients.allSatisfy({ $0.to.lowercased() == account }) else { throw Failure.notRailgun }
        let hash = try await carried([(to: tx.to, data: tx.data, value: PrivateMoney.decimal(hex: tx.value))],
                                     reason: String(localized: "Take it back"), stage: stage)
        #if DEBUG
        NSLog("railgunPocket| taken back | %@ | shield %@ | proof %d ms", hash ?? "not yet seen", txid, prepared.proofMs ?? 0)
        #endif
        return hash
    }

    // MARK: - Out, to someone else

    /// What sending `amount` (base units, decimal) of `token` from your
    /// Railgun wallet to `to` costs through a broadcaster: the wallet synced
    /// and every root checked, the broadcasters heard on Waku, the fee token
    /// picked (`RailgunRouting.feeToken`) and the fee quoted. Reads only:
    /// nothing is proved or sent, and no Face ID is asked.
    static func quote(token: String, amount: String, to: String) async throws -> RailgunEngineWire.Quote {
        guard !feedsPrivacyPools(to) else { throw Failure.toPrivacyPools }
        guard PrivateMoney.isAddress(to), let hexAmount = PrivateMoney.hex(amount),
              let wanted = Decimal(string: amount), wanted > 0 else { throw Failure.notWritten }
        let synced = try await ready { _, synced in synced }
        var spendable: [String: Decimal] = [:]
        for b in synced.balances {
            spendable[b.token.lowercased()] = Decimal(string: PrivateMoney.decimal(hex: b.spendable)) ?? 0
        }
        guard wanted <= spendable[token.lowercased()] ?? 0 else { throw Failure.nothingSpendable }
        // No broadcaster heard, for whatever reason, is one answer: a fresh
        // sender may carry it instead.
        let taken = (try? await RailgunEngine.shared.broadcasters()) ?? []
        guard !taken.isEmpty else { throw Failure.noBroadcaster }
        guard let feeToken = RailgunRouting.feeToken(sending: token, taken: taken.map(\.token), spendable: spendable) else {
            var whole: [String: Decimal] = [:]
            for b in synced.balances { whole[b.token.lowercased()] = Decimal(string: PrivateMoney.decimal(hex: b.amount)) ?? 0 }
            throw RailgunRouting.feeToken(sending: token, taken: taken.map(\.token), spendable: whole) == nil
                ? Failure.noFeeToken : Failure.feeTokenPending
        }
        let q = try await RailgunEngine.shared.quoteBroadcast(token: token, amount: hexAmount, to: to, feeToken: feeToken)
        // **THE QUOTE IS WHAT WAS ASKED (security review 2026-12-18).** The
        // page builds the proof; what it hands back is what the slip shows
        // and what `send` proves. Railgun encrypts the recipient on chain,
        // so nothing later can check it: a quote naming another recipient,
        // token or amount is refused here.
        guard q.to.caseInsensitiveCompare(to) == .orderedSame,
              q.token.caseInsensitiveCompare(token) == .orderedSame,
              q.feeToken.caseInsensitiveCompare(feeToken) == .orderedSame,
              PrivateMoney.decimal(hex: q.amount) == PrivateMoney.decimal(hex: hexAmount) else {
            throw Failure.untrusted
        }
        let fee = Decimal(string: PrivateMoney.decimal(hex: q.fee)) ?? 0
        guard let ceiling = RailgunRouting.feeCeiling(feeToken), fee <= ceiling else {
            throw Failure.feeTooHigh
        }
        guard RailgunRouting.covers(amount: wanted, of: token, fee: fee, in: feeToken, spendable: spendable) else {
            throw Failure.feeNotCovered
        }
        #if DEBUG
        NSLog("railgunPocket| quoted | %@ of %@ to %@ | fee %@ of %@ | %d ms", amount, token, YourAccount.short(to),
              PrivateMoney.decimal(hex: q.fee), feeToken, q.ms)
        #endif
        return q
    }

    /// Sends the quoted send: asks for the device owner, then the proof made
    /// on this phone pays the broadcaster its fee inside Railgun and the
    /// broadcaster submits it. Your account signs nothing and pays no gas, so
    /// it appears nowhere on the transaction. Returns its hash.
    static func send(_ q: RailgunEngineWire.Quote, unlocked: @MainActor () -> Void = {}) async throws -> String {
        guard YourAccountKey.address != nil else { throw Failure.noAccount }
        try await PrivateRootKey.unlock(reason: String(localized: "Send from Railgun"))
        unlocked()
        let sent = try await RailgunEngine.shared.broadcastSend(token: q.token, amount: q.amount, to: q.to,
                                                                feeToken: q.feeToken, fee: q.fee)
        #if DEBUG
        NSLog("railgunPocket| broadcast | %@ | %@ of %@ to %@ | proof %d ms", sent.txHash, PrivateMoney.decimal(hex: q.amount),
              q.token, YourAccount.short(q.to), sent.proofMs)
        #endif
        return sent.txHash
    }

    // MARK: - Out, to someone else, from a fresh sender

    /// The fresh sender's gas at today's price: `railgunSendGas` at the cap,
    /// in wei, and what Privacy Pools' relayer takes to bring it.
    static func senderGasCost(gas: Int = FreshTx.railgunSendGas) async -> (need: Decimal, network: PrivacyNetwork)? {
        guard let network = PrivacyNetwork.forChain(FreshTx.railgunChain),
              let fees = try? await PrivateRPC.fees(network) else { return nil }
        return (Decimal(gas) * Decimal(fees.maxFee), network)
    }

    /// Whether your private ETH can pay a fresh sender's gas and the relayer.
    static func privateGasCovers(gas: Int = FreshTx.railgunSendGas) async -> Bool {
        let store = PrivateMoneyStore.shared
        // The pool's rates are read beside today's gas price: the relayer's
        // fee needs the rates, and neither needs the price.
        async let yieldRead: Void = store.readYield()
        guard let (need, network) = await senderGasCost(gas: gas), let ethPool = network.yieldPool(for: PrivateMove.eth),
              let sender = try? await senderAddress() else { return false }
        await yieldRead
        let fee = Decimal(string: await PrivateMove.relayerFee(ethPool, network: network) ?? "") ?? 0
        lastRelayerFeeWei = fee > 0 ? fee : nil
        let spendable = Decimal(string: store.spendable(chainId: network.chainId, symbol: "ETH")) ?? 0
        return fee > 0 && spendable >= need + fee
    }

    private static func senderKey(_ root: String) -> String { "railgun.sender." + root }

    /// The next send takes a new sender, whatever this one does.
    static func senderUsed(_ sender: (index: UInt32, address: String, root: String)) {
        // Never back: finishing an older send must not hand its address out again.
        let next = Int(sender.index - FreshAddress.senderBase) + 1
        guard next > UserDefaults.standard.integer(forKey: senderKey(sender.root)) else { return }
        UserDefaults.standard.set(next, forKey: senderKey(sender.root))
    }

    /// **LEFTOVER GAS GOES BACK.** A one-time sender is
    /// funded at a fee ceiling it never all spends, and a send that never
    /// lands spends none (2026-11-18: about $2 left on `...5eea`). What is
    /// left on each sender used so far moves into Railgun as WETH, from that
    /// address, when it is worth more than three times that move's own gas.
    /// Run after a move of yours lands, never on its own.
    static let leftoverShieldGas = 450_000
    static func sweepLeftovers() async {
        guard let network = PrivacyNetwork.forChain(FreshTx.railgunChain), let root = PrivateRootKey.currentID,
              !DemoMode.isActive else { return }
        let used = UserDefaults.standard.integer(forKey: senderKey(root))
        guard used > 0, let fees = try? await PrivateRPC.fees(network) else { return }
        let cost = Decimal(leftoverShieldGas) * Decimal(fees.maxFee)
        for i in 0..<used {
            let index = FreshAddress.senderBase + UInt32(i)
            // Never the ETH of a send still to finish, or a refund's gas.
            guard let address = try? FreshSigner.address(index, root: root), !PrivateSendAway.holds(address),
                  let read = try? await PrivateRPC.decimal(network, "eth_getBalance", [address, "latest"]),
                  let held = Decimal(string: read), held > cost * 3 else { continue }
            let amount = NSDecimalNumber(decimal: held - cost).stringValue
            do {
                guard let hexAmount = PrivateMoney.hex(amount) else { continue }
                _ = try await open(reason: nil)
                let prepared = try await RailgunEngine.shared.prepareShield(token: RailgunRouting.eth, amount: hexAmount)
                guard prepared.tx.to.lowercased() == FreshTx.railgunRelayAdapt, prepared.approve == nil,
                      PrivateMoney.decimal(hex: prepared.tx.value) == amount else { continue }
                let hash = try await FreshSigner.send(to: prepared.tx.to, data: prepared.tx.data, value: prepared.tx.value,
                                                      index: index, root: root, from: address, network: network,
                                                      gas: leftoverShieldGas, tip: fees.tip, maxFee: fees.maxFee,
                                                      nonceAt: "latest") { _, _ in }
                RailgunHoldings.shared.movedIn(token: RailgunRouting.eth)
                #if DEBUG
                NSLog("railgunPocket| leftover gas back | %@ | %@ wei from %@", hash, amount, YourAccount.short(address))
                #endif
            } catch {
                #if DEBUG
                NSLog("railgunPocket| leftover gas stays | %@ | %@", YourAccount.short(address), String(describing: error))
                #endif
            }
        }
    }

    /// This send's fresh sender: the next unused index under your root
    /// (a private send to Base or Robinhood takes one too).
    static func senderAddress() async throws -> (index: UInt32, address: String, root: String) {
        let root = try PrivateRootKey.ensure()
        try await findSenders(root)
        let used = UInt32(UserDefaults.standard.integer(forKey: senderKey(root)))
        let index = FreshAddress.senderBase + used
        return (index, try FreshSigner.address(index, root: root), root)
    }

    /// **A NEW PHONE GOES ON FROM THE LAST ONE'S SENDERS.** The
    /// count is this phone's, so a root from iCloud Keychain would start at
    /// its first sender again, and two sends from one address are two sends
    /// anyone can join. Ethereum says which were used; a node that does not
    /// answer stops the send, since guessing is what links them.
    private static func findSenders(_ root: String) async throws {
        guard !PrivateRootKey.madeHere(root), UserDefaults.standard.object(forKey: senderKey(root)) == nil,
              let network = PrivacyNetwork.forChain(FreshTx.railgunChain) else { return }
        var seen: [PrivateRoot.Seen] = []
        while let batch = PrivateRoot.nextBatch(seen) {
            for i in batch {
                let address = try FreshSigner.address(FreshAddress.senderBase + i, root: root)
                async let balance = PrivateRPC.decimal(network, "eth_getBalance", [address, "latest"])
                async let nonce = PrivateRPC.decimal(network, "eth_getTransactionCount", [address, "latest"])
                seen.append(.init(index: i, balance: try await balance, nonce: Int(try await nonce) ?? 0))
            }
        }
        let next = seen.filter(\.used).map { Int($0.index) + 1 }.max() ?? 0
        UserDefaults.standard.set(next, forKey: senderKey(root))
        #if DEBUG
        NSLog("railgunPocket| senders found | %d used", next)
        #endif
    }

    /// Sends `amount` of `token` from your Railgun wallet to `to` with no
    /// broadcaster: a fresh sender, its gas a relayed withdrawal of your
    /// private ETH (the pool to the sender: nothing names your account),
    /// submits the proved unshield. Face ID for the proof and the gas. The
    /// gas sent and not yet landed throws `gasOnItsWay`: the next try finds
    /// it there and goes on. A new sender after each send.
    static func sendFromFresh(token: String, amount: String, to: String, unlocked: @MainActor () -> Void = {},
                              stage: @escaping @MainActor (String) -> Void) async throws -> String {
        guard !feedsPrivacyPools(to) else { throw Failure.toPrivacyPools }
        guard YourAccountKey.address != nil else { throw Failure.noAccount }
        guard PrivateMoney.isAddress(to), let hexAmount = PrivateMoney.hex(amount) else { throw Failure.notWritten }
        guard let (need, network) = await senderGasCost(), let ethPool = network.yieldPool(for: PrivateMove.eth) else {
            throw Failure.noPrivateGas
        }
        let sender = try await senderAddress()
        try await PrivateRootKey.unlock(reason: String(localized: "Send from Railgun"))
        unlocked()
        // The gas first, so the proof is made against the pool as it is when
        // it goes.
        let held = Decimal(string: try await PrivateRPC.decimal(network, "eth_getBalance", [sender.address, "latest"])) ?? 0
        if held < need {
            let short = need - held
            let fee = Decimal(string: await PrivateMove.relayerFee(ethPool, network: network) ?? "") ?? 0
            let spendable = Decimal(string: PrivateMoneyStore.shared.spendable(chainId: network.chainId, symbol: "ETH")) ?? 0
            guard fee > 0, spendable >= short + fee else { throw Failure.noPrivateGas }
            stage(String(localized: "Paying its gas from your private ETH…"))
            let tx = try await PrivateOnEthereum.send(token: PrivateMove.eth, amount: PrivateMoney.plain(short), to: sender.address,
                                                      reason: String(localized: "Send from Railgun"), gasQuote: PrivateMoney.plain(fee))
            #if DEBUG
            NSLog("railgunPocket| sender gas | %@ | %@ wei | %@", YourAccount.short(sender.address), PrivateMoney.plain(short), tx)
            #endif
            guard try await FreshSigner.landed(tx, on: network) else { throw Failure.gasOnItsWay }
        }
        stage(String(localized: "Preparing on this iPhone…"))
        let u = try await ready { _, synced in
            guard let have = synced.balances.first(where: { $0.token.lowercased() == token.lowercased() }),
                  let spendable = Decimal(string: PrivateMoney.decimal(hex: have.spendable)),
                  let wanted = Decimal(string: amount), wanted > 0, wanted <= spendable else { throw Failure.nothingSpendable }
            return try await RailgunEngine.shared.prepareUnshield(token: token, amount: hexAmount, to: to, forSafe: true)
        }
        guard u.tx.to.lowercased() == proxy, u.type != 4, u.delegate == nil, u.to.lowercased() == to.lowercased(),
              u.tx.data.lowercased().hasPrefix(FreshTx.railgunTransact), PrivateMoney.decimal(hex: u.tx.value) == "0" else {
            throw Failure.notRailgun
        }
        let fees = try await PrivateRPC.fees(network)
        let estimate = Int(try await PrivateRPC.decimal(network, "eth_estimateGas",
                                                        [["from": sender.address, "to": u.tx.to, "data": u.tx.data, "value": "0x0"]])) ?? 0
        guard estimate > 0, estimate <= FreshTx.railgunSendGas else { throw Failure.notRailgun }
        stage(String(localized: "Sending…"))
        PrivateSendSteps.shared.mark(.sent, from: .railgun)
        let hash = try await FreshSigner.send(to: u.tx.to, data: u.tx.data, value: "0x0", index: sender.index, root: sender.root,
                                              from: sender.address, network: network, gas: FreshTx.railgunSendGas,
                                              tip: fees.tip, maxFee: fees.maxFee) { _, _ in
            // Sent: the next send takes a new sender, whatever this one does.
            UserDefaults.standard.set(Int(sender.index - FreshAddress.senderBase) + 1, forKey: senderKey(sender.root))
        }
        #if DEBUG
        NSLog("railgunPocket| sent from a fresh sender | %@ | %@ of %@ to %@ | proof %d ms", hash, amount, token, YourAccount.short(to), u.proofMs)
        #endif
        return hash
    }

    /// A little ETH into your Railgun wallet as WETH, for broadcasters' fees:
    /// wrap, approve and shield, one Face ID operation from your account.
    static func addFees(wei: String, clock: @escaping Clock = { nil },
                        stage: @escaping @Sendable (YourAccountChain.Stage) async -> Void) async throws -> String? {
        try await open(reason: nil)
        let calls = try await feeCalls(wei: wei)
        let hash = try await carried(calls, reason: String(localized: "Move to private"), clock: clock, stage: stage)
        #if DEBUG
        NSLog("railgunPocket| fees added | %@ | %@ wei", hash ?? "not yet seen", wei)
        #endif
        return hash
    }

    /// Wrap `wei` of ETH, approve and shield it as WETH: the three calls,
    /// checked, for `addFees` or beside a move-in (`shield(feesWei:)`).
    private static func feeCalls(wei: String) async throws -> [(to: String, data: String, value: String)] {
        guard let hexAmount = PrivateMoney.hex(wei) else { throw Failure.notWritten }
        let prepared = try await RailgunEngine.shared.prepareShield(token: weth, amount: hexAmount)
        guard prepared.tx.to.lowercased() == proxy, let approve = prepared.approve,
              approve.to.lowercased() == weth,
              approve.data.lowercased() == approveCall(amount: hexAmount) else { throw Failure.notRailgun }
        // WETH's `deposit()`: the ETH becomes WETH in your account first.
        return [(to: weth, data: "0xd0e30db0", value: wei),
                (to: approve.to, data: approve.data, value: "0"),
                (to: prepared.tx.to, data: prepared.tx.data, value: PrivateMoney.decimal(hex: prepared.tx.value))]
    }

    // MARK: - Swap inside your private balance

    /// A private swap ready to go: the engine's swap, the route it takes, and
    /// how it is carried.
    struct SwapPlan: Equatable, Sendable {
        let wire: RailgunEngineWire.Swap
        let quote: YourAccountSwap.Quote
        /// The broadcaster's quote, or nil: a fresh sender carries it.
        let broadcast: RailgunEngineWire.SwapQuote?
        /// What comes back into the wallet after Railgun's shield fee.
        let buyBack: String
    }

    /// Prices a swap of `amount` (base units, decimal) of `sell` for `buy`
    /// inside your Railgun wallet: the wallet synced and every root checked,
    /// the route asked of Ethereum's pools for what reaches the adapter after
    /// Railgun's unshield fee, its calls checked (`RailgunSwap.checked`), and
    /// the broadcaster's fee quoted, or the fresh sender's gas found. Reads
    /// only: nothing is proved or sent, no Face ID.
    static func quoteSwap(sell: YourAccountOp.Token, buy: YourAccountOp.Token, amount: String) async throws -> SwapPlan {
        guard let sellToken = sell.contract?.lowercased(), let buyToken = buy.contract?.lowercased(), sellToken != buyToken,
              let wanted = Decimal(string: amount), wanted > 0, let hexAmount = PrivateMoney.hex(amount) else { throw Failure.notWritten }
        let (opened, synced) = try await ready { opened, synced in (opened, synced) }
        guard let adapter = opened.relayAdapt?.lowercased(), PrivateMoney.isAddress(adapter) else { throw Failure.notRailgun }
        var spendable: [String: Decimal] = [:]
        for b in synced.balances { spendable[b.token.lowercased()] = Decimal(string: PrivateMoney.decimal(hex: b.spendable)) ?? 0 }
        guard wanted <= spendable[sellToken] ?? 0 else { throw Failure.nothingSpendable }
        guard let outBps = unshieldFeeBps, let inBps = shieldFeeBps,
              let net = RailgunSwap.afterFee(amount, bps: outBps) else { throw Failure.notWritten }
        let quote = try await YourAccountChain.swapQuote(accountNetwork, sell: sell, buy: buy, amount: net, account: adapter)
        guard RailgunSwap.checked(quote.calls, sell: sellToken, amount: net, adapter: adapter),
              let back = RailgunSwap.afterFee(quote.buyAmount, bps: inBps) else { throw Failure.notRailgun }
        var wire = RailgunEngineWire.Swap(token: sellToken, amount: hexAmount, buyToken: buyToken, calls: RailgunSwap.wire(quote.calls))
        #if DEBUG
        // The calls as written (public: tokens, router, amounts), to replay a
        // refused estimate (2026-11-18: "RelayAdapt multicall failed at index 1").
        for (i, c) in wire.calls.enumerated() { NSLog("railgunPocket| swap call %d | %@ | %@", i, c.to, c.data) }
        #if DEBUG
        NSLog("railgunPocket| swap amounts | gross %@ | net %@ | out %@ | least %@ | venue %@", amount, net, quote.buyAmount, quote.minimumBuy,
              quote.route.map { "\($0.venue.kind)" } ?? "none")
        #endif
        #endif
        // A broadcaster that carries relay-adapt sends, paid in a token it
        // takes that you hold; else a fresh sender, its gas your private ETH.
        var broadcast: RailgunEngineWire.SwapQuote?
        if let taken = try? await RailgunEngine.shared.broadcasters(), !taken.isEmpty,
           let feeToken = RailgunRouting.feeToken(sending: sellToken, taken: taken.map(\.token), spendable: spendable) {
            var asked = wire
            asked.feeToken = feeToken
            // The same ceiling and echo as a private send (Fable review
            // 2026-12-19): an inflated broadcaster fee falls back to a
            // fresh sender instead of being paid.
            if let q = try? await RailgunEngine.shared.quoteSwap(asked),
               q.feeToken.caseInsensitiveCompare(feeToken) == .orderedSame,
               let ceiling = RailgunRouting.feeCeiling(feeToken),
               (Decimal(string: PrivateMoney.decimal(hex: q.fee)) ?? 0) <= ceiling,
               RailgunRouting.covers(amount: wanted, of: sellToken, fee: Decimal(string: PrivateMoney.decimal(hex: q.fee)) ?? 0,
                                     in: feeToken, spendable: spendable) {
                asked.fee = q.fee
                wire = asked
                broadcast = q
            }
        }
        if broadcast == nil, !(await privateGasCovers(gas: FreshTx.railgunSwapGas)) { throw Failure.noPrivateGas }
        #if DEBUG
        NSLog("railgunPocket| swap quoted | %@ of %@ for %@ of %@ | %@", amount, sellToken, back, buyToken,
              broadcast.map { "fee \(PrivateMoney.decimal(hex: $0.fee)) of \($0.feeToken)" } ?? "fresh sender")
        #endif
        return SwapPlan(wire: wire, quote: quote, broadcast: broadcast, buyBack: back)
    }

    /// Sends the quoted swap through its broadcaster: Face ID, then the proof
    /// made on this phone pays the broadcaster inside Railgun. Your account
    /// signs nothing and appears nowhere. Returns the transaction's hash.
    static func swap(_ plan: SwapPlan, unlocked: @MainActor () -> Void = {}) async throws -> String {
        guard YourAccountKey.address != nil else { throw Failure.noAccount }
        guard plan.broadcast != nil, plan.wire.fee != nil else { throw Failure.noBroadcaster }
        try await PrivateRootKey.unlock(reason: String(localized: "Swap in Railgun"))
        unlocked()
        let sent = try await RailgunEngine.shared.broadcastSwap(plan.wire)
        #if DEBUG
        NSLog("railgunPocket| swapped | %@ | %@ for %@ | proof %d ms", sent.txHash, plan.wire.token, plan.wire.buyToken, sent.proofMs)
        #endif
        return sent.txHash
    }

    /// The same swap with no broadcaster: a fresh sender, its gas a relayed
    /// withdrawal of your private ETH, sends the proved call to the relay
    /// adapter. Face ID for the proof and the gas; a new sender after each.
    static func swapFromFresh(_ plan: SwapPlan, unlocked: @MainActor () -> Void = {},
                              stage: @escaping @MainActor (String) -> Void) async throws -> String {
        guard YourAccountKey.address != nil else { throw Failure.noAccount }
        guard let (need, network) = await senderGasCost(gas: FreshTx.railgunSwapGas),
              let ethPool = network.yieldPool(for: PrivateMove.eth) else { throw Failure.noPrivateGas }
        let sender = try await senderAddress()
        try await PrivateRootKey.unlock(reason: String(localized: "Swap in Railgun"))
        unlocked()
        let held = Decimal(string: try await PrivateRPC.decimal(network, "eth_getBalance", [sender.address, "latest"])) ?? 0
        if held < need {
            let short = need - held
            let fee = Decimal(string: await PrivateMove.relayerFee(ethPool, network: network) ?? "") ?? 0
            let spendable = Decimal(string: PrivateMoneyStore.shared.spendable(chainId: network.chainId, symbol: "ETH")) ?? 0
            guard fee > 0, spendable >= short + fee else { throw Failure.noPrivateGas }
            stage(String(localized: "Paying its gas from your private ETH…"))
            let tx = try await PrivateOnEthereum.send(token: PrivateMove.eth, amount: PrivateMoney.plain(short), to: sender.address,
                                                      reason: String(localized: "Swap in Railgun"), gasQuote: PrivateMoney.plain(fee))
            guard try await FreshSigner.landed(tx, on: network) else { throw Failure.gasOnItsWay }
        }
        stage(String(localized: "Preparing on this iPhone…"))
        let opened = try await open(reason: nil)
        guard let adapter = opened.relayAdapt?.lowercased() else { throw Failure.notRailgun }
        var wire = plan.wire
        wire.feeToken = nil
        wire.fee = nil
        let p = try await RailgunEngine.shared.prepareSwap(wire)
        guard p.tx.to.lowercased() == adapter, adapter == FreshTx.railgunRelayAdapt,
              p.tx.data.lowercased().hasPrefix(FreshTx.railgunRelay),
              PrivateMoney.decimal(hex: p.tx.value) == "0" else { throw Failure.notRailgun }
        let fees = try await PrivateRPC.fees(network)
        let estimate = Int(try await PrivateRPC.decimal(network, "eth_estimateGas",
                                                        [["from": sender.address, "to": p.tx.to, "data": p.tx.data, "value": "0x0"]])) ?? 0
        guard estimate > 0, estimate <= FreshTx.railgunSwapGas else { throw Failure.notRailgun }
        stage(String(localized: "Sending…"))
        PrivateSendSteps.shared.mark(.sent, from: .railgun)
        let hash = try await FreshSigner.send(to: p.tx.to, data: p.tx.data, value: "0x0", index: sender.index, root: sender.root,
                                              from: sender.address, network: network, gas: FreshTx.railgunSwapGas,
                                              tip: fees.tip, maxFee: fees.maxFee) { _, _ in
            UserDefaults.standard.set(Int(sender.index - FreshAddress.senderBase) + 1, forKey: senderKey(sender.root))
        }
        #if DEBUG
        NSLog("railgunPocket| swapped from a fresh sender | %@ | %@ for %@ | proof %d ms", hash, wire.token, wire.buyToken, p.proofMs)
        #endif
        return hash
    }

    // MARK: - Send to a private address

    /// People paid in one private send besides the first: a Railgun circuit
    /// carries five outputs, your change and a broadcaster's fee among them.
    static let maxAlso = 2

    /// A private send ready to go: what moves, and how it is carried.
    struct TransferPlan: Equatable, Sendable {
        let wire: RailgunEngineWire.Transfer
        /// The broadcaster's quote, or nil: a fresh sender carries it.
        let broadcast: RailgunEngineWire.TransferQuote?
    }

    /// Prices sending `amount` (base units, decimal) of `token` from your
    /// Railgun wallet to the private address `to`, inside Railgun: the
    /// broadcaster's fee, or the fresh sender's gas found. Reads only.
    /// `also` pays more private addresses the same token in the same proof:
    /// (address, base units decimal), two at most (`maxAlso`).
    static func quoteTransfer(token: String, amount: String, to: String, memo: String?,
                              also: [(to: String, amount: String)] = []) async throws -> TransferPlan {
        guard RailgunSwap.isPrivateAddress(to), let hexAmount = PrivateMoney.hex(amount),
              let first = Decimal(string: amount), first > 0, also.count <= maxAlso else { throw Failure.notWritten }
        var more: [RailgunEngineWire.Transfer.Pay] = []
        var wanted = first
        for a in also {
            guard RailgunSwap.isPrivateAddress(a.to), let hex = PrivateMoney.hex(a.amount),
                  let each = Decimal(string: a.amount), each > 0 else { throw Failure.notWritten }
            wanted += each
            more.append(.init(amount: hex, to: a.to.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        let opened = try await open(reason: nil)
        // Your own 0zk address says so, never "could not be written".
        let everyone = [to] + also.map(\.to)
        guard !everyone.contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == opened.address.lowercased() })
        else { throw Failure.ownAddress }
        let synced = try await sync()
        var spendable: [String: Decimal] = [:]
        for b in synced.balances { spendable[b.token.lowercased()] = Decimal(string: PrivateMoney.decimal(hex: b.spendable)) ?? 0 }
        guard wanted <= spendable[token.lowercased()] ?? 0 else { throw Failure.nothingSpendable }
        let note = memo?.trimmingCharacters(in: .whitespacesAndNewlines)
        var wire = RailgunEngineWire.Transfer(token: token.lowercased(), amount: hexAmount,
                                              to: to.trimmingCharacters(in: .whitespacesAndNewlines),
                                              memo: note?.isEmpty == false ? String(note!.prefix(140)) : nil)
        if !more.isEmpty { wire.also = more }
        var broadcast: RailgunEngineWire.TransferQuote?
        if let taken = try? await RailgunEngine.shared.broadcasters(), !taken.isEmpty,
           let feeToken = RailgunRouting.feeToken(sending: token.lowercased(), taken: taken.map(\.token), spendable: spendable) {
            var asked = wire
            asked.feeToken = feeToken
            // The same ceiling and echo as a private send (Fable review
            // 2026-12-19): an inflated broadcaster fee falls back to a
            // fresh sender instead of being paid.
            if let q = try? await RailgunEngine.shared.quoteTransfer(asked),
               q.feeToken.caseInsensitiveCompare(feeToken) == .orderedSame,
               let ceiling = RailgunRouting.feeCeiling(feeToken),
               (Decimal(string: PrivateMoney.decimal(hex: q.fee)) ?? 0) <= ceiling,
               RailgunRouting.covers(amount: wanted, of: token.lowercased(), fee: Decimal(string: PrivateMoney.decimal(hex: q.fee)) ?? 0,
                                     in: feeToken, spendable: spendable) {
                asked.fee = q.fee
                wire = asked
                broadcast = q
            }
        }
        if broadcast == nil, !(await privateGasCovers()) { throw Failure.noPrivateGas }
        #if DEBUG
        NSLog("railgunPocket| transfer quoted | %@ of %@ | %@", amount, token,
              broadcast.map { "fee \(PrivateMoney.decimal(hex: $0.fee)) of \($0.feeToken)" } ?? "fresh sender")
        #endif
        return TransferPlan(wire: wire, broadcast: broadcast)
    }

    /// Sends the quoted private send through its broadcaster: Face ID, the
    /// proof on this phone, your account nowhere. Returns the hash.
    static func transfer(_ plan: TransferPlan, unlocked: @MainActor () -> Void = {}) async throws -> String {
        guard YourAccountKey.address != nil else { throw Failure.noAccount }
        guard plan.broadcast != nil, plan.wire.fee != nil else { throw Failure.noBroadcaster }
        try await PrivateRootKey.unlock(reason: String(localized: "Send from Railgun"))
        unlocked()
        let sent = try await RailgunEngine.shared.broadcastTransfer(plan.wire)
        #if DEBUG
        NSLog("railgunPocket| sent privately | %@ | %@ of %@ | proof %d ms", sent.txHash, plan.wire.amount, plan.wire.token, sent.proofMs)
        #endif
        return sent.txHash
    }

    /// The same send with no broadcaster: a fresh sender, its gas a relayed
    /// withdrawal of your private ETH, sends the proved transfer to Railgun.
    static func transferFromFresh(_ plan: TransferPlan, unlocked: @MainActor () -> Void = {},
                                  stage: @escaping @MainActor (String) -> Void) async throws -> String {
        guard YourAccountKey.address != nil else { throw Failure.noAccount }
        guard let (need, network) = await senderGasCost(), let ethPool = network.yieldPool(for: PrivateMove.eth) else {
            throw Failure.noPrivateGas
        }
        let sender = try await senderAddress()
        try await PrivateRootKey.unlock(reason: String(localized: "Send from Railgun"))
        unlocked()
        let held = Decimal(string: try await PrivateRPC.decimal(network, "eth_getBalance", [sender.address, "latest"])) ?? 0
        if held < need {
            let short = need - held
            let fee = Decimal(string: await PrivateMove.relayerFee(ethPool, network: network) ?? "") ?? 0
            let spendable = Decimal(string: PrivateMoneyStore.shared.spendable(chainId: network.chainId, symbol: "ETH")) ?? 0
            guard fee > 0, spendable >= short + fee else { throw Failure.noPrivateGas }
            stage(String(localized: "Paying its gas from your private ETH…"))
            let tx = try await PrivateOnEthereum.send(token: PrivateMove.eth, amount: PrivateMoney.plain(short), to: sender.address,
                                                      reason: String(localized: "Send from Railgun"), gasQuote: PrivateMoney.plain(fee))
            guard try await FreshSigner.landed(tx, on: network) else { throw Failure.gasOnItsWay }
        }
        stage(String(localized: "Preparing on this iPhone…"))
        try await open(reason: nil)
        var wire = plan.wire
        wire.feeToken = nil
        wire.fee = nil
        let p = try await RailgunEngine.shared.prepareTransfer(wire)
        guard p.tx.to.lowercased() == proxy, p.tx.data.lowercased().hasPrefix(FreshTx.railgunTransact),
              PrivateMoney.decimal(hex: p.tx.value) == "0" else { throw Failure.notRailgun }
        let fees = try await PrivateRPC.fees(network)
        let estimate = Int(try await PrivateRPC.decimal(network, "eth_estimateGas",
                                                        [["from": sender.address, "to": p.tx.to, "data": p.tx.data, "value": "0x0"]])) ?? 0
        guard estimate > 0, estimate <= FreshTx.railgunSendGas else { throw Failure.notRailgun }
        stage(String(localized: "Sending…"))
        PrivateSendSteps.shared.mark(.sent, from: .railgun)
        let hash = try await FreshSigner.send(to: p.tx.to, data: p.tx.data, value: "0x0", index: sender.index, root: sender.root,
                                              from: sender.address, network: network, gas: FreshTx.railgunSendGas,
                                              tip: fees.tip, maxFee: fees.maxFee) { _, _ in
            UserDefaults.standard.set(Int(sender.index - FreshAddress.senderBase) + 1, forKey: senderKey(sender.root))
        }
        #if DEBUG
        NSLog("railgunPocket| sent privately from a fresh sender | %@ | %@ of %@ | proof %d ms", hash, wire.amount, wire.token, p.proofMs)
        #endif
        return hash
    }

    /// Your private address on Railgun: what Receive shows for a
    /// payer with a private balance of their own. Opens the wallet; reads only.
    static func privateAddress() async throws -> String {
        try await open(reason: nil).address
    }

    /// When the caller's own steps began (`PrivateSendSteps.begin`), read once
    /// it is followed: another move may be out behind its sheet.
    typealias Clock = @MainActor () -> Date?

    /// Your account's own move to or from Railgun: its transaction, or nil
    /// while it was taken and not seen in time. **THAT ONE IS FOLLOWED
    /// (2026-12-15), as a public send is:** `PublicPending` asks until the
    /// chain answers and says which. Move said "Back in your account" of one
    /// nobody had seen, and nothing looked again. The fee alone is yours to
    /// lose, so Home drops by nothing.
    private static func carried(_ calls: [(to: String, data: String, value: String)], reason: String,
                                clock: @escaping Clock = { nil },
                                stage: @escaping @Sendable (YourAccountChain.Stage) async -> Void) async throws -> String? {
        let followed = YourAccountChain.Followed()
        let sent = try await YourAccountChain.$following.withValue(followed) {
            try await YourAccountChain.privateCalls(calls, on: accountNetwork, reason: reason, stage: stage)
        }
        switch sent.outcome {
        case .landed(let tx, _): return tx ?? "landed"
        case .dryRun: return nil
        case .pending:
            if let id = followed.id, let account = YourAccountKey.address {
                PublicPending.shared.add(.init(id: id, chainId: accountNetwork.chainId, account: account,
                                               nonceKey: SafeABI.hex(followed.nonceKey), nonce: followed.nonce, at: Date(),
                                               swap: false, usd: 0, feeOnly: true, before: nil,
                                               started: clock()))
            }
            return nil
        }
    }
}

/// **WHEN THE RAILGUN WALLET IS SYNCING.** Set while
/// `RailgunPocket.sync` runs, so Move can say "Getting your private balance
/// ready · 12 s" in real seconds instead of a word that never changes.
@MainActor
@Observable
final class RailgunSync {
    static let shared = RailgunSync()
    var since: Date?
    /// No trees are kept on this phone yet (the engine's `keptLeaves` is 0):
    /// this sync builds them, the slow one, once.
    var firstTime = false
    /// Railgun's own scan, 0–100: the slower of its two trees.
    var percent: Int?
    /// Bumped when a first sync finishes, trusted: the shell's toast says so.
    var firstReady = 0
    private var trees: [String: Int] = [:]

    /// A scan line from the page: "progress utxo <status> <n>%".
    func heard(_ line: String) {
        let parts = line.split(separator: " ")
        guard parts.count >= 4, parts[0] == "progress", let n = Int(parts.last!.dropLast()) else { return }
        // A finished tree reports "Complete 0%" (measured on the phone,
        // 2026-11-18): complete is all of it.
        trees[String(parts[1])] = parts[2] == "Complete" ? 100 : max(0, min(100, n))
        percent = trees.values.min()
    }

    func reset() {
        trees = [:]
        percent = nil
    }
}
