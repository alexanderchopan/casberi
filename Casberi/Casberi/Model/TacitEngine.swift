import Foundation
import UIKit
import WebKit
import CryptoKit

/// THE TACIT ENGINE ON THE PHONE: YOUR TACIT ACCOUNT, READ-ONLY.
///
/// Tacit's own standalone private-ETH wallet (github.com/z0r0z/tacit, MIT),
/// pinned by hash and bundled into one script (`Resources/tacit-engine.js`,
/// built reproducibly by `tools/tacit-engine`), running in a hidden
/// `WKWebView`, on the Privacy Pools engine's pattern (`PrivacyEngine`).
///
/// **View-only.** The wallet is opened with no provider, so it has nothing to
/// send with: it derives your Tacit address and receive address from one
/// 32-byte key, finds your notes in the pool's own history and adds them up.
/// It proves nothing and sends nothing; making money private, sending and
/// taking out are not built.
///
/// **Two doors, both Swift's.**
/// - The page and its script come from the app over `casberi-tacit://`.
/// - Every network request the wallet makes is handed to Swift (`engineNet`)
///   by the page's `fetch` (src/net.js); the page's Content-Security-Policy
///   allows no other host. Swift sends it only to a host the engine's
///   `NetworkReach` entry declares, through `IngestSupport`'s one funnel: Tor
///   on iOS, and a receipt for each.
///
/// No key or note is persisted: they live in the page, and go when it does.
/// Kept in Caches are the pool's public logs and the Starfish blocks already
/// read, sealed (`TacitEngineLogs`).
@MainActor
final class TacitEngine: NSObject {

    static let shared = TacitEngine()

    /// The `NetworkReach` service the engine's reads are filed under.
    static let service = "Tacit engine"
    static let scheme = "casberi-tacit"

    typealias Wire = TacitEngineWire

    private var webView: WKWebView?
    private var readyWaiters: [CheckedContinuation<Void, Error>] = []
    private var isReady = false
    private(set) var isOpen: Bool = {
        #if DEBUG && targetEnvironment(simulator)
        MoneyRehearsal.isOn
        #else
        false
        #endif
    }()

    /// The page's Content-Security-Policy: its own scheme for script and
    /// data, and no host at all.
    static let contentSecurityPolicy = [
        "default-src 'none'",
        "script-src \(scheme): 'wasm-unsafe-eval'",
        "connect-src \(scheme):",
    ].joined(separator: "; ")

    static var page: String {
        """
        <!doctype html><html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="\(contentSecurityPolicy)">
        </head><body><script src="tacit-engine.js"></script></body></html>
        """
    }

    // MARK: - Starting and stopping

    /// Loads the page and the bundle; returns when the script says `ready`.
    func start() async throws {
        if isReady { return }
        if webView == nil {
            let config = WKWebViewConfiguration()
            // The page itself keeps nothing on disk: no cookies, no storage.
            config.websiteDataStore = .nonPersistent()
            config.setURLSchemeHandler(TacitEngineScheme.shared, forURLScheme: Self.scheme)
            let controller = config.userContentController
            controller.addScriptMessageHandler(TacitEngineNet(), contentWorld: .page, name: "engineNet")
            controller.addScriptMessageHandler(TacitEngineLogs(), contentWorld: .page, name: "engineLogs")
            controller.add(TacitEngineLog(engine: self), name: "engineLog")
            let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: config)
            #if DEBUG
            view.isInspectable = true
            #endif
            view.navigationDelegate = self
            // **IN THE WINDOW (2026-11-27, on the phone: "it is reading the
            // fee … and is taking a while").** Outside the window WebKit
            // treats the page as a background one and freezes its timers, as
            // Railgun's sync and Privacy Pools' proof measured; likely why a
            // send's proof stood past two minutes. 1×1, all but
            // invisible, in no one's way.
            view.alpha = 0.01
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
            if let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first {
                window.addSubview(view)
            }
            webView = view
            view.load(URLRequest(url: URL(string: "\(Self.scheme)://engine/index.html")!))
            // A page that never says `ready` fails its waiters instead of
            // holding them forever.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(Self.readyTimeout))
                guard let self, !self.isReady, self.webView === view else { return }
                self.pageFailed(Wire.Failure(name: "NotReady", message: "the engine did not load in \(Int(Self.readyTimeout)) s"))
                self.stop()
            }
        }
        try await withCheckedThrowingContinuation { readyWaiters.append($0) }
    }

    static let readyTimeout: Double = 30

    /// Drops the page, and the key and notes with it.
    func stop() {
        #if DEBUG && targetEnvironment(simulator)
        if MoneyRehearsal.isOn { return }
        #endif
        webView?.configuration.userContentController.removeAllScriptMessageHandlers()
        webView?.removeFromSuperview()
        webView = nil
        isReady = false
        let wasOpen = isOpen
        isOpen = false
        if wasOpen { TacitAccount.shared.engineStopped() }
        for waiter in readyWaiters { waiter.resume(throwing: Wire.Failure(name: "Stopped", message: "engine stopped")) }
        readyWaiters = []
    }

    fileprivate func pageSaid(_ line: String) {
        if line == "ready" {
            isReady = true
            for waiter in readyWaiters { waiter.resume() }
            readyWaiters = []
            return
        }
        // Unredacted: the page's lines are stage names and
        // times, never a key, note or address, and a TestFlight build's
        // log must say which stage a slow Make private waited on.
        TacitTiming.log.log("tacitEngine| page | \(line, privacy: .public)")
        TacitSpendStage.shared.heard(line)
    }

    fileprivate func pageFailed(_ error: Error) {
        for waiter in readyWaiters { waiter.resume(throwing: error) }
        readyWaiters = []
    }

    // MARK: - Calls

    private func call<Params: Encodable, Value: Decodable>(_ method: Wire.Method, _ params: Params,
                                                          as type: Value.Type) async throws -> Value {
        #if DEBUG && targetEnvironment(simulator)
        if MoneyRehearsal.isOn { return try MoneyRehearsal.shared.answer(method, params, as: type) }
        #endif
        try await start()
        guard let webView else { throw Wire.Failure(name: "Stopped", message: "engine stopped") }
        let reply = try await webView.callAsyncJavaScript(
            "return await casberiEngine.call(method, params)",
            arguments: ["method": method.rawValue, "params": try PrivacyEngineWire.encode(params)],
            in: nil, contentWorld: .page)
        guard let json = reply as? String else {
            throw Wire.Failure(name: "BadReply", message: "not a string")
        }
        return try PrivacyEngineWire.decode(type, from: json)
    }

    func info() async throws -> Wire.Info {
        try await call(.info, Wire.Empty(), as: Wire.Info.self)
    }

    /// Opens the account `key` makes on `networks`: the keys are derived
    /// inside the page. The key is not kept by this object.
    func open(key: [UInt8], networks: [TacitNetwork] = TacitNetwork.all) async throws -> Wire.Opened {
        guard key.count == 32 else { throw Wire.Failure(name: "BadKey", message: "the key must be 32 bytes") }
        let request = Wire.Open(key: "0x" + key.map { String(format: "%02x", $0) }.joined(),
                                networks: networks.map(\.yours))
        let opened = try await call(.open, request, as: Wire.Opened.self)
        isOpen = true
        return opened
    }

    /// Your notes on one network, found in the pool's own history.
    func read(chainId: Int) async throws -> Wire.Reading {
        try await call(.read, Wire.Read(chainId: chainId), as: Wire.Reading.self)
    }

    /// Your private TAC on the Tacit chain: the chain's notes tried with the
    /// open account's key. About ten seconds on a Mac for 3,200 notes.
    func chain(from: Int = 0, known: [Wire.KeptNote] = [], upTo: Int = 0) async throws -> Wire.ChainReading {
        try await call(.chain, Wire.Chain(rpcUrl: TacitNetwork.ethereum.yours.rpcUrl, blocks: TacitChain.blocks,
                                          leader: TacitChain.leader, from: from, known: known, upTo: upTo),
                       as: Wire.ChainReading.self)
    }

    /// The open account's own Bitcoin address, where its TAC on Bitcoin is.
    func bitcoinAddress() async throws -> String {
        try await call(.bitcoinAddress, Wire.Empty(), as: Wire.BitcoinAddress.self).address
    }

    /// TAC held on Bitcoin, from what a public explorer listed. Read only.
    func bitcoinTac(utxos: String, txs: String) async throws -> Wire.BitcoinTac {
        try await call(.bitcoinTac, Wire.BitcoinTacAsk(rpcUrl: TacitNetwork.ethereum.yours.rpcUrl, utxos: utxos, txs: txs),
                       as: Wire.BitcoinTac.self)
    }

    /// The names of the other tokens held on Bitcoin, read from the
    /// transactions that made them.
    func bitcoinTokenNames(_ tokens: [Wire.BitcoinToken], txs: String) async throws -> [Wire.BitcoinNames.Name] {
        try await call(.bitcoinTokenNames, Wire.BitcoinNamesAsk(tokens: tokens, txs: txs), as: Wire.BitcoinNames.self).names
    }

    /// Your private TAC in Tacit's DeFi pool. About 20 to 40 seconds.
    func defi() async throws -> Wire.DefiReading {
        try await call(.defi, Wire.Empty(), as: Wire.DefiReading.self)
    }

    /// The pool's public TAC Wrap logs, fetched into the app's log store so
    /// Make private's return slot reads only what came after.
    /// No key: the account need not be open.
    func warm() async throws -> Wire.Warmed {
        try await call(.warm, Wire.Empty(), as: Wire.Warmed.self)
    }

    /// Tacit's farms: rates' inputs, read for anyone, no key.
    func farms() async throws -> Wire.Farms {
        try await call(.farms, Wire.Empty(), as: Wire.Farms.self)
    }

    /// The open account's farm positions, found with its key.
    func farmed() async throws -> Wire.Farmed {
        try await call(.farmed, Wire.Empty(), as: Wire.Farmed.self)
    }

    /// Leaving a farm, Tacit's own three steps: claim what the
    /// position earned, release its shares, take them out as the pair's two
    /// coins. Each is signed in the page and proved and sent by Tacit's relay.
    func farmQuote(lpAsset: String) async throws -> Wire.FarmQuote {
        try await call(.farmQuote, Wire.FarmAsk(lpAsset: lpAsset), as: Wire.FarmQuote.self)
    }

    func farmClaim(lpAsset: String) async throws -> Wire.FarmClaimed {
        try await call(.farmClaim, Wire.FarmAsk(lpAsset: lpAsset), as: Wire.FarmClaimed.self)
    }

    func farmRelease(lpAsset: String) async throws -> Wire.FarmReleased {
        try await call(.farmRelease, Wire.FarmAsk(lpAsset: lpAsset), as: Wire.FarmReleased.self)
    }

    /// `shares`: what the release just let go, waited for. `fee`: the relay's
    /// fee you were shown, the most it takes.
    func farmTakeOut(lpAsset: String, shares: String?, fee: String?) async throws -> Wire.FarmTakenOut {
        try await call(.farmTakeOut, Wire.FarmAsk(lpAsset: lpAsset, shares: shares, fee: fee), as: Wire.FarmTakenOut.self)
    }

    /// ETH into a farm (2026-12-08), Tacit's own zap: quote, then start
    /// (the relay proves the share; answers with the one transaction), the
    /// account sends it and says so, then the zap waits for it to land and
    /// the relay bonds the share. Status says the step at any time.
    func farmJoinQuote(lpAsset: String, wei: String, from: String,
                       tacEth: Double = 0, ethUsd: Double = 0, btcUsd: Double = 0) async throws -> Wire.FarmJoinQuote {
        try await call(.farmJoinQuote, Wire.FarmJoinAsk(rpcUrl: TacitNetwork.ethereum.yours.rpcUrl, lpAsset: lpAsset, wei: wei, from: from,
                                                        tacEth: tacEth, ethUsd: ethUsd, btcUsd: btcUsd),
                       as: Wire.FarmJoinQuote.self)
    }

    func farmJoinStart() async throws -> Wire.FarmJoinTx {
        try await call(.farmJoinStart, Wire.Empty(), as: Wire.FarmJoinTx.self)
    }

    func farmJoinSent(hash: String) async throws {
        _ = try await call(.farmJoinSent, Wire.FarmJoinSent(hash: hash), as: Wire.Empty.self)
    }

    func farmJoinStopped() async throws {
        _ = try await call(.farmJoinStopped, Wire.Empty(), as: Wire.Empty.self)
    }

    func farmJoinStatus() async throws -> Wire.FarmJoinStatus {
        try await call(.farmJoinStatus, Wire.Empty(), as: Wire.FarmJoinStatus.self)
    }

    /// ETH into private TAC, USD or BTC (2026-12-08), Tacit's one-hop swap:
    /// quote, then start (the relay proves; answers with the one
    /// transaction), the account sends it and says so, or stops.
    func swapQuote(to: String, wei: String, from: String,
                   tacEth: Double = 0, ethUsd: Double = 0, btcUsd: Double = 0) async throws -> Wire.SwapQuote {
        try await call(.swapQuote, Wire.SwapAsk(rpcUrl: TacitNetwork.ethereum.yours.rpcUrl, to: to, wei: wei, from: from,
                                                tacEth: tacEth, ethUsd: ethUsd, btcUsd: btcUsd),
                       as: Wire.SwapQuote.self)
    }

    func swapStart() async throws -> Wire.SwapTx {
        try await call(.swapStart, Wire.Empty(), as: Wire.SwapTx.self)
    }

    func swapSent(hash: String) async throws {
        _ = try await call(.swapSent, Wire.FarmJoinSent(hash: hash), as: Wire.Empty.self)
    }

    func swapStopped() async throws {
        _ = try await call(.swapStopped, Wire.Empty(), as: Wire.Empty.self)
    }

    // MARK: - Making TAC private

    private func shieldAsk(_ units: UInt64, fee: String? = nil) -> Wire.ShieldAsk {
        Wire.ShieldAsk(rpcUrl: TacitNetwork.ethereum.yours.rpcUrl, blocks: TacitChain.blocks, leader: TacitChain.leader,
                       units: "0x" + String(units, radix: 16), fee: fee)
    }

    func shieldQuote(units: UInt64) async throws -> Wire.ShieldQuote {
        try await call(.shieldQuote, shieldAsk(units), as: Wire.ShieldQuote.self)
    }

    /// `fee`: the leader's fee you were shown. The proof is refused ("FeeRose")
    /// once the leader asks more than it and a fifth; as `outProve`'s, `payProve`'s.
    func shieldProve(units: UInt64, fee: String) async throws -> Wire.ShieldProved {
        try await call(.shieldProve, shieldAsk(units, fee: fee), as: Wire.ShieldProved.self)
    }

    func shieldHand(_ permit: Wire.ShieldHand) async throws -> Wire.ShieldHanded {
        try await call(.shieldHand, permit, as: Wire.ShieldHanded.self)
    }

    func shieldOffer() async throws -> Wire.ShieldHanded {
        try await call(.shieldOffer, Wire.Empty(), as: Wire.ShieldHanded.self)
    }

    // MARK: Back to public

    private func outAsk(to: String, units: UInt64, fee: String? = nil) -> Wire.OutAsk {
        Wire.OutAsk(rpcUrl: TacitNetwork.ethereum.yours.rpcUrl, blocks: TacitChain.blocks, leader: TacitChain.leader,
                    to: to, units: "0x" + String(units, radix: 16), fee: fee)
    }

    func outQuote(units: UInt64) async throws -> Wire.OutQuote {
        try await call(.outQuote, outAsk(to: "", units: units), as: Wire.OutQuote.self)
    }

    func outProve(to: String, units: UInt64, fee: String) async throws -> Wire.OutProved {
        try await call(.outProve, outAsk(to: to, units: units, fee: fee), as: Wire.OutProved.self)
    }

    /// Answers once the leader has queued it: its id, as a shield's.
    func outHand() async throws -> Wire.ShieldHanded {
        try await call(.outHand, Wire.Empty(), as: Wire.ShieldHanded.self)
    }

    // MARK: Send privately

    func payQuote(units: UInt64) async throws -> Wire.OutQuote {
        try await call(.payQuote, outAsk(to: "", units: units), as: Wire.OutQuote.self)
    }

    func payProve(to: String, units: UInt64, fee: String) async throws -> Wire.OutProved {
        try await call(.payProve, outAsk(to: to, units: units, fee: fee), as: Wire.OutProved.self)
    }

    /// Throws when `to` names no Tacit account the chain can pay.
    func payCheck(to: String) async throws {
        _ = try await call(.payCheck, outAsk(to: to, units: 0), as: Wire.Empty.self)
    }

    func owed(_ address: String) async throws -> Wire.Owed {
        try await call(.owed, Wire.OwedAsk(rpcUrl: TacitNetwork.ethereum.yours.rpcUrl, blocks: TacitChain.blocks,
                                           leader: TacitChain.leader, address: address), as: Wire.Owed.self)
    }

    /// Hands a kept deposit over again, when the leader no longer has it.
    /// True when its note has already landed, so nothing was sent.
    func shieldAgain(kept: String) async throws -> Bool {
        try await call(.shieldAgain, Wire.ShieldAgainAsk(leader: TacitChain.leader, kept: kept), as: Wire.ShieldAgain.self).landed
    }

    func shieldStatus(id: String) async throws -> Wire.ShieldStatus {
        try await call(.shieldStatus, Wire.ShieldStatusAsk(leader: TacitChain.leader, id: id), as: Wire.ShieldStatus.self)
    }

    // MARK: Starfish, read only

    /// **FOUR, WHERE TWO MUST AGREE (owner, 2026-12-19: take-out "goes in
    /// circles").** Starfish's wallet refuses unless two nodes give the same
    /// word. With exactly two, one refusing a Tor exit stopped every try.
    private static let starfishNodes = [TacitNetwork.ethereum.rpcUrl, "https://ethereum-rpc.publicnode.com",
                                        "https://eth.drpc.org", "https://gateway.tenderly.co/public/mainnet"]

    private func starfishAsk(_ root: [UInt8]) throws -> Wire.Starfish {
        guard root.count == 32 else { throw Wire.Failure(name: "BadKey", message: "the root must be 32 bytes") }
        let own = OwnNodeStore.settings.address(for: 1)
        return Wire.Starfish(root: "0x" + root.map { String(format: "%02x", $0) }.joined(),
                             nodes: own.map { [$0] } ?? Self.starfishNodes)
    }

    func starfishRead(root: [UInt8]) async throws -> Wire.StarfishReading {
        try await call(.starfishRead, starfishAsk(root), as: Wire.StarfishReading.self)
    }

    func starfishHeldDeposits(root: [UInt8], owner: String) async throws -> [Wire.StarfishHeld.Deposit] {
        let ask = try starfishAsk(root)
        return try await call(.starfishHeldDeposits, Wire.StarfishHeldAsk(root: ask.root, nodes: ask.nodes, owner: owner), as: Wire.StarfishHeld.self).held
    }

    func starfishAddress(root: [UInt8]) async throws -> Wire.StarfishAddress {
        try await call(.starfishAddress, starfishAsk(root), as: Wire.StarfishAddress.self)
    }

    /// A deposit, stopped at its fee: nothing is proved or handed yet.
    func starfishDepositStart(root: [UInt8], owner: String, units: UInt64, asset: Int = 1, own: Bool = false) async throws -> Wire.StarfishQuote {
        let ask = try starfishAsk(root)
        return try await call(.starfishDepositStart, Wire.StarfishDeposit(root: ask.root, nodes: ask.nodes, owner: owner,
                                                                           units: "0x" + String(units, radix: 16), asset: asset, own: own),
                              as: Wire.StarfishQuote.self)
    }

    /// Go: proved and handed to Starfish's leader; the transaction to send.
    func starfishDepositGo() async throws -> Wire.StarfishTx {
        try await call(.starfishDepositGo, Wire.Empty(), as: Wire.StarfishTx.self)
    }

    func starfishDepositSent(hash: String?, error: String?) async {
        _ = try? await call(.starfishDepositSent, Wire.StarfishSent(hash: hash, error: error), as: Wire.Empty.self)
    }

    /// Take out to your account: Tacit's wallet reads the account and states
    /// its fee and what arrives. Nothing is proved or sent.
    func starfishExitStart(root: [UInt8], asset: Int, units: UInt64, to: String, gift: Bool = false,
                           out: Wire.StarfishOutToken? = nil, maxBounty: String? = nil, maxFee: UInt64? = nil) async throws -> Wire.StarfishExitQuote {
        let ask = try starfishAsk(root)
        return try await call(.starfishExitStart, Wire.StarfishExit(root: ask.root, nodes: ask.nodes, asset: asset,
                                                                    units: "0x" + String(units, radix: 16), to: to, gift: gift, out: out, maxBounty: maxBounty,
                                                                    maxFee: maxFee.map { "0x" + String($0, radix: 16) }),
                              as: Wire.StarfishExitQuote.self)
    }

    /// A take-out as another token, its terms kept: to Tacit's relay, then
    /// Starfish's leader.
    func starfishExitPost() async throws -> Wire.StarfishPosted {
        try await call(.starfishExitPost, Wire.Empty(), as: Wire.StarfishPosted.self)
    }

    /// Where a take-out as another token stands, with no key.
    func starfishOutState(record: String) async throws -> Wire.StarfishOutState {
        try await call(.starfishOutState, Wire.StarfishSwapStateAsk(nodes: tideNodes, record: record), as: Wire.StarfishOutState.self)
    }

    /// The call that sends one whose time ran out on to its address.
    func starfishOutBack(record: String) async throws -> Wire.StarfishCall {
        try await call(.starfishOutBack, Wire.StarfishSwapBackAsk(record: record), as: Wire.StarfishCall.self)
    }

    /// Claim link `index` of these keys, made again.
    func starfishGiftLink(root: [UInt8], index: Int) async throws -> String {
        let ask = try starfishAsk(root)
        return try await call(.starfishGiftLink, Wire.StarfishGiftAsk(root: ask.root, nodes: ask.nodes, index: index, asset: 1), as: Wire.StarfishGiftLink.self).url
    }

    func starfishGiftState(root: [UInt8], index: Int, asset: Int) async throws -> Wire.StarfishGiftHeld {
        let ask = try starfishAsk(root)
        return try await call(.starfishGiftState, Wire.StarfishGiftAsk(root: ask.root, nodes: ask.nodes, index: index, asset: asset), as: Wire.StarfishGiftHeld.self)
    }

    /// All a link holds, back to these keys' own Starfish address.
    func starfishGiftBack(root: [UInt8], index: Int, asset: Int) async throws -> Wire.StarfishPosted {
        let ask = try starfishAsk(root)
        return try await call(.starfishGiftBack, Wire.StarfishGiftAsk(root: ask.root, nodes: ask.nodes, index: index, asset: asset), as: Wire.StarfishPosted.self)
    }

    /// Go: proved and handed to Starfish's leader, which pays your account
    /// when its block lands. No transaction leaves this phone.
    func starfishExitGo() async throws -> Wire.StarfishPosted {
        try await call(.starfishExitGo, Wire.Empty(), as: Wire.StarfishPosted.self)
    }

    /// The wait for the block that takes it, a few minutes: the number the
    /// leader has it under at the end. Nil when the page stopped first.
    func starfishExitSeen() async -> String? {
        (try? await call(.starfishExitSeen, Wire.Empty(), as: Wire.StarfishPosted.self))?.id.nilIfEmpty
    }

    /// A proven spend the leader has not landed, as the one call that queues
    /// it on Ethereum: its value is the contract's escrow, with no key.
    func starfishForceCall(payload: String) async throws -> Wire.StarfishTx {
        let nodes = OwnNodeStore.settings.address(for: 1).map { [$0] } ?? Self.starfishNodes
        return try await call(.starfishForceCall, Wire.StarfishForceAsk(nodes: nodes, payload: payload), as: Wire.StarfishTx.self)
    }

    /// A swap being proved is no page's to stop but its own (`swap`).
    func starfishDepositCancel(swap: Bool = false) async {
        guard await swap || !StarfishSwap.shared.busy else { return }
        _ = try? await call(.starfishDepositCancel, Wire.Empty(), as: Wire.Empty.self)
    }

    /// Starfish's room and fees, read from its leader with no key.
    func starfishTerms() async throws -> Wire.StarfishTerms {
        try await call(.starfishTerms, Wire.Empty(), as: Wire.StarfishTerms.self)
    }

    // MARK: The Tide Pool

    private var tideNodes: [String] { OwnNodeStore.settings.address(for: 1).map { [$0] } ?? Self.starfishNodes }

    func tideRead(root: [UInt8], owner: String?) async throws -> Wire.TideReading {
        let ask = try starfishAsk(root)
        return try await call(.tideRead, Wire.TideReadAsk(root: ask.root, nodes: ask.nodes, owner: owner), as: Wire.TideReading.self)
    }

    /// ETH into a pool, stopped at Tacit's fee: nothing is proved or handed.
    func tideJoinStart(root: [UInt8], owner: String, slot: Int, wei: String) async throws -> Wire.TideJoinQuote {
        let ask = try starfishAsk(root)
        return try await call(.tideJoinStart, Wire.TideJoinAsk(root: ask.root, nodes: ask.nodes, owner: owner, slot: slot, wei: wei), as: Wire.TideJoinQuote.self)
    }

    /// Go: proved and handed to the pool's leader; the transaction to send.
    func tideJoinGo() async throws -> Wire.StarfishTx { try await call(.tideJoinGo, Wire.Empty(), as: Wire.StarfishTx.self) }

    func tideJoinSent(hash: String?, error: String?) async {
        _ = try? await call(.tideJoinSent, Wire.StarfishSent(hash: hash, error: error), as: Wire.Empty.self)
    }

    /// `percent` of a share back to `owner` as ETH, stopped at its fee.
    func tideLeaveStart(root: [UInt8], owner: String, slot: Int, percent: Int, k: Int) async throws -> Wire.TideLeaveQuote {
        let ask = try starfishAsk(root)
        return try await call(.tideLeaveStart, Wire.TideLeaveAsk(root: ask.root, nodes: ask.nodes, owner: owner, slot: slot, percent: percent, k: k), as: Wire.TideLeaveQuote.self)
    }

    func tideLeaveGo() async throws -> Wire.StarfishPosted { try await call(.tideLeaveGo, Wire.Empty(), as: Wire.StarfishPosted.self) }

    func tideCancel() async { _ = try? await call(.tideCancel, Wire.Empty(), as: Wire.Empty.self) }

    func tideExitHand(slot: Int, terms: Wire.TideTerms) async throws -> Wire.TideHanded {
        try await call(.tideExitHand, Wire.TideHandAsk(slot: slot, terms: terms), as: Wire.TideHanded.self)
    }

    func tideExitState(slot: Int, box: String, terms: Wire.TideTerms, from: String) async throws -> Wire.TideExitState {
        try await call(.tideExitState, Wire.TideStateAsk(nodes: tideNodes, slot: slot, box: box, terms: terms, from: from), as: Wire.TideExitState.self)
    }

    func tideReclaimCall(_ reclaim: Wire.StarfishReclaim) async throws -> Wire.TideReclaimCall {
        try await call(.tideReclaimCall, Wire.TideReclaimAsk(nodes: tideNodes, reclaim: reclaim), as: Wire.TideReclaimCall.self)
    }

    /// The addresses `slot`'s pool takes a plain payment at.
    func tideInboxState(root: [UInt8], slot: Int) async throws -> Wire.TideInbox {
        let ask = try starfishAsk(root)
        return try await call(.tideInboxState, Wire.TideInboxAsk(root: ask.root, nodes: ask.nodes, slot: slot), as: Wire.TideInbox.self)
    }

    /// What one of them holds, with no key.
    func tideInboxBox(slot: Int, address: String) async throws -> Wire.StarfishBox {
        try await call(.tideInboxBox, Wire.TideInboxBoxAsk(nodes: tideNodes, slot: slot, address: address), as: Wire.StarfishBox.self)
    }

    /// Address `n`'s money into the pool: `Start` stops at the figures, `Go`
    /// proves it and gives its record, `Send` hands it to the relay.
    func tideInboxStart(root: [UInt8], slot: Int, n: Int, maxTip: String) async throws -> Wire.TideInboxQuote {
        let ask = try starfishAsk(root)
        return try await call(.tideInboxStart, Wire.TideInboxStartAsk(root: ask.root, nodes: ask.nodes, slot: slot, n: n, maxTip: maxTip), as: Wire.TideInboxQuote.self)
    }
    func tideInboxGo() async throws -> Wire.StarfishReceived { try await call(.tideInboxGo, Wire.Empty(), as: Wire.StarfishReceived.self) }
    func tideInboxSend() async throws -> Bool { try await call(.tideInboxSend, Wire.Empty(), as: Wire.StarfishReceiveSent.self).sent }
    func tideInboxCancel() async { _ = try? await call(.tideInboxCancel, Wire.Empty(), as: Wire.Empty.self) }

    func tideStatus(id: String) async throws -> Wire.ShieldStatus {
        try await call(.shieldStatus, Wire.ShieldStatusAsk(leader: TacitTide.leader, id: id), as: Wire.ShieldStatus.self)
    }

    /// A spend's standing at Starfish's leader: landed, refused, or waiting.
    func starfishStatus(id: String) async throws -> Wire.ShieldStatus {
        try await call(.shieldStatus, Wire.ShieldStatusAsk(leader: TacitStarfish.leader, id: id), as: Wire.ShieldStatus.self)
    }

    /// The landing contract's `reclaim` for a deposit no block took in.
    func starfishReclaimCall(_ reclaim: Wire.StarfishReclaim) async throws -> Wire.StarfishCall {
        try await call(.starfishReclaimCall, Wire.StarfishReclaimAsk(reclaim: reclaim), as: Wire.StarfishCall.self)
    }

    /// TAC from Tacit's first chain: the boxes these Starfish keys use.
    func starfishMoveState(root: [UInt8]) async throws -> Wire.StarfishMoveState {
        try await call(.starfishMoveState, starfishAsk(root), as: Wire.StarfishMoveState.self)
    }

    /// Box `n` completed into Starfish by Tacit's relay, at most `maxTip`.
    func starfishMoveComplete(root: [UInt8], n: Int, maxTip: String, maxFee: String?) async throws -> Wire.StarfishMoved {
        let ask = try starfishAsk(root)
        return try await call(.starfishMoveComplete, Wire.StarfishMoveAsk(root: ask.root, nodes: ask.nodes, n: n, maxTip: maxTip, maxFee: maxFee),
                              as: Wire.StarfishMoved.self)
    }

    #if DEBUG
    /// The move walked for the probe: boxes, relay and room read, a
    /// completion proved and stopped at its proof. Nothing is sent.
    func starfishMoveDry(root: [UInt8]) async throws -> Wire.StarfishMoveDry {
        let ask = try starfishAsk(root)
        return try await call(.starfishMoveDry, Wire.StarfishMoveDryAsk(root: ask.root, nodes: ask.nodes, units: nil),
                              as: Wire.StarfishMoveDry.self)
    }
    #endif

    /// What one TAC box holds, read through the engine with no key.
    func starfishBox(address: String) async throws -> Wire.StarfishBox {
        let nodes = OwnNodeStore.settings.address(for: 1).map { [$0] } ?? Self.starfishNodes
        return try await call(.starfishBox, Wire.StarfishBoxAsk(nodes: nodes, address: address), as: Wire.StarfishBox.self)
    }

    /// The two largest pieces of a token, to be made one: quoted, then proved
    /// and handed over by `starfishExitGo`.
    func starfishCombineStart(root: [UInt8], asset: Int) async throws -> Wire.StarfishCombineQuote {
        let ask = try starfishAsk(root)
        return try await call(.starfishCombineStart, Wire.StarfishCombineAsk(root: ask.root, nodes: ask.nodes, asset: asset),
                              as: Wire.StarfishCombineQuote.self)
    }

    /// The address any wallet can pay for `asset`, and those already paid.
    func starfishReceiveState(root: [UInt8], asset: Int, rewards: Bool, also: [Int] = []) async throws -> Wire.StarfishMoveState {
        let ask = try starfishAsk(root)
        return try await call(.starfishReceiveState, Wire.StarfishReceiveAsk(root: ask.root, nodes: ask.nodes, asset: asset, rewards: rewards, also: also),
                              as: Wire.StarfishMoveState.self)
    }

    /// What one of those addresses holds, with no key.
    func starfishReceiveBox(asset: Int, address: String) async throws -> Wire.StarfishBox {
        let nodes = OwnNodeStore.settings.address(for: 1).map { [$0] } ?? Self.starfishNodes
        return try await call(.starfishReceiveBox, Wire.StarfishReceiveBoxAsk(nodes: nodes, asset: asset, address: address), as: Wire.StarfishBox.self)
    }

    /// Address `n`'s money proved into Starfish, at most `maxTip` to the
    /// relay and `maxFee` to Starfish. Nothing leaves until
    /// `starfishReceiveSend`, so its record is kept first.
    func starfishReceiveFinish(root: [UInt8], asset: Int, n: Int, maxTip: String, maxFee: String) async throws -> Wire.StarfishReceived {
        let ask = try starfishAsk(root)
        return try await call(.starfishReceiveFinish, Wire.StarfishReceiveFinishAsk(root: ask.root, nodes: ask.nodes, asset: asset, n: n, maxTip: maxTip, maxFee: maxFee),
                              as: Wire.StarfishReceived.self)
    }

    /// The one just proved, to Tacit's relay.
    func starfishReceiveSend() async throws -> Bool {
        try await call(.starfishReceiveSend, Wire.Empty(), as: Wire.StarfishReceiveSent.self).sent
    }

    // MARK: A swap inside Starfish

    /// Priced with no key: Uniswap's quote and the relay's fees.
    func starfishSwapQuote(from: Int, to: Int, units: UInt64) async throws -> Wire.StarfishSwapQuote {
        try await call(.starfishSwapQuote, Wire.StarfishSwapAsk(nodes: tideNodes, from: from, to: to, units: String(units)), as: Wire.StarfishSwapQuote.self)
    }

    /// Proved, and stopped before anyone hears of it: its terms, to keep.
    func starfishSwapStart(root: [UInt8], from: Int, to: Int, units: UInt64, least: String, maxFee: UInt64, maxBounty: String, next: Int?) async throws -> Wire.StarfishSwapTerms {
        let ask = try starfishAsk(root)
        return try await call(.starfishSwapStart, Wire.StarfishSwapStart(root: ask.root, nodes: ask.nodes, from: from, to: to, units: String(units), least: least,
                                                                        maxFee: String(maxFee), maxBounty: maxBounty, next: next),
                              as: Wire.StarfishSwapTerms.self)
    }

    /// To Tacit's relay, then Starfish's leader. An error: nothing left.
    func starfishSwapGo() async throws -> Wire.StarfishSwapPosted {
        try await call(.starfishSwapGo, Wire.Empty(), as: Wire.StarfishSwapPosted.self)
    }

    /// Deposits of a swap's own address proved ahead and handed to Tacit's
    /// relay, so it brings what was bought in with no second hold.
    func starfishSwapAhead(root: [UInt8], record: String, maxTip: String, maxTipBack: String) async throws -> Wire.StarfishSwapAhead {
        let ask = try starfishAsk(root)
        return try await call(.starfishSwapAhead, Wire.StarfishSwapAheadAsk(root: ask.root, nodes: ask.nodes, record: record, maxTip: maxTip, maxTipBack: maxTipBack),
                              as: Wire.StarfishSwapAhead.self)
    }

    /// Where a swap stands, with no key. A relay that lost it is handed it again.
    func starfishSwapState(record: String) async throws -> Wire.StarfishSwapState {
        try await call(.starfishSwapState, Wire.StarfishSwapStateAsk(nodes: tideNodes, record: record), as: Wire.StarfishSwapState.self)
    }

    /// The call that sends back a swap whose time ran out, to its own address.
    func starfishSwapBack(record: String) async throws -> Wire.StarfishCall {
        try await call(.starfishSwapBack, Wire.StarfishSwapBackAsk(record: record), as: Wire.StarfishCall.self)
    }

    /// For a phone with no record of them.
    func starfishSwapRecover(root: [UInt8]) async throws -> Wire.StarfishSwapsFound {
        try await call(.starfishSwapRecover, starfishAsk(root), as: Wire.StarfishSwapsFound.self)
    }

    /// How long this phone takes to prove a Starfish spend; nothing is sent.
    func starfishTime(root: [UInt8]) async throws -> Wire.StarfishTime {
        try await call(.starfishTime, starfishAsk(root), as: Wire.StarfishTime.self)
    }

    func close() async {
        _ = try? await call(.close, Wire.Empty(), as: Wire.Empty.self)
        isOpen = false
    }

    /// The hosts the engine may reach: its `NetworkReach` entry's.
    static var declaredHosts: [String] {
        (NetworkReach.endpoint(forService: service)?.hosts ?? []) + TacitNetwork.yourNodeHosts
    }

    /// The service a request goes as: your own node's, directly,
    /// or the engine's, through Tor.
    static func service(for url: URL) -> String {
        TacitNetwork.yourNodeHosts.contains(url.host?.lowercased() ?? "") ? OwnNodeStore.service : service
    }
}

/// **TACIT READS YOUR OWN NODE (2026-12-09, ETHBEAT's Tacit review).** A
/// network you gave an address reads from it and nothing else, directly, as
/// every other read of your account does (`YourAccountChain.rpc`).
extension TacitNetwork {
    var yours: TacitNetwork {
        guard let own = OwnNodeStore.settings.address(for: chainId) else { return self }
        return TacitNetwork(chainId: chainId, name: name, rpcUrl: own, relayUrl: relayUrl)
    }

    static var yourNodeHosts: [String] {
        all.compactMap { OwnNodeStore.settings.address(for: $0.chainId).flatMap { URL(string: $0)?.host?.lowercased() } }
    }
}

// MARK: - The page's process

extension TacitEngine: WKNavigationDelegate {
    /// iOS may end a web-content process it reclaims in the background. The
    /// key and notes went with it: drop the page, so the next call loads a
    /// fresh one and the caller opens the account again.
    nonisolated func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        MainActor.assumeIsolated {
            NSLog("tacitEngine| page | the web-content process ended; the engine will reload")
            stop()
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        MainActor.assumeIsolated { pageFailed(error); stop() }
    }

    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        MainActor.assumeIsolated { pageFailed(error); stop() }
    }
}

// MARK: - The page's log

/// **WHERE A SPEND STANDS (user, 2026-12-16: 430 seconds of "Proving" while
/// Tacit's chain made no block).** A take-back or a pay reads your notes,
/// merges them (each merge waits for a Tacit block) and only then proves,
/// which takes seconds. The engine says each stage (`say`); the foot draws it,
/// so a stuck chain reads as the wait it is.
@MainActor @Observable
final class TacitSpendStage {
    static let shared = TacitSpendStage()
    private(set) var words: String?

    func begin() { words = String(localized: "Reading your notes") }
    func end() { words = nil }

    fileprivate func heard(_ line: String) {
        guard words != nil, line.hasPrefix("spend ") else { return }
        if line.contains(" waits for the DeFi read") || line.contains(" begins: notes and tree") {
            words = String(localized: "Reading your notes")
        } else if let r = line.range(of: #"merge (\d+) of (\d+)"#, options: .regularExpression) {
            let n = line[r].split(separator: " ")
            words = String(localized: "Combining your money, \(String(n[1])) of \(String(n[3])) · waits for a Tacit block")
        } else if line.contains(" at ") && !line.contains(" merged ") {
            words = String(localized: "Preparing…")
        }
    }
}

private final class TacitEngineLog: NSObject, WKScriptMessageHandler {
    weak var engine: TacitEngine?
    init(engine: TacitEngine) { self.engine = engine }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let line = message.body as? String else { return }
        MainActor.assumeIsolated { engine?.pageSaid(line) }
    }
}

// MARK: - The network door

/// Every request the wallet makes arrives here as `{url, method, headers,
/// body}`. A host the engine does not declare is refused; the rest go through
/// `IngestSupport`'s funnel and come back as `{status, headers, body64}`.
/// Tacit's pool logs, kept between launches (user, 2026-11-25: Make private
/// took two minutes, most of it the DeFi read fetching every pool log again
/// because the engine's page keeps nothing). Public chain logs only, one file
/// per query in Caches, never backed up; Tacit's library checks them against
/// the chain's trees before it trusts them, and deletes a set that fails.
///
/// And the Starfish and Tide Pool blocks already read (`src/scan-store.js`): a
/// fee took minutes to show because each fresh page read every block again.
/// They arrive sealed by Tacit's wallet, with a key made from your Starfish
/// root that never comes here, and are held to Ethereum's record again before
/// use. A folder of their own, so forgetting Starfish deletes them.
final class TacitEngineLogs: NSObject, WKScriptMessageHandlerWithReply {

    static var folder: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TacitPoolLogs", isDirectory: true)
    }

    static var scans: URL { folder.appendingPathComponent("Scans", isDirectory: true) }

    static func forgetScans() { try? FileManager.default.removeItem(at: scans) }

    static func file(_ key: String) -> URL {
        let name = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        return (key.hasPrefix("scan:") ? scans : folder).appendingPathComponent(name + ".json")
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        guard let text = message.body as? String, let data = text.data(using: .utf8),
              let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let op = body["op"] as? String, let key = body["key"] as? String else {
            replyHandler(nil, "malformed")
            return
        }
        let value = body["value"].flatMap { try? JSONSerialization.data(withJSONObject: $0) }
        Task.detached(priority: .utility) {
            let url = Self.file(key)
            var reply: String?
            switch op {
            case "get":
                reply = (try? Data(contentsOf: url)).flatMap { String(data: $0, encoding: .utf8) }
            case "put":
                if let value {
                    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? value.write(to: url, options: .atomic)
                    var keep = url
                    var values = URLResourceValues()
                    values.isExcludedFromBackup = true
                    try? keep.setResourceValues(values)
                }
            case "del":
                try? FileManager.default.removeItem(at: url)
            default: break
            }
            await replyHandler(reply, nil)
        }
    }
}

private final class TacitEngineNet: NSObject, WKScriptMessageHandlerWithReply {

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        guard let body = message.body as? [String: Any],
              let raw = body["url"] as? String, let url = URL(string: raw) else {
            replyHandler(nil, "malformed request")
            return
        }
        let declared = MainActor.assumeIsolated { TacitEngine.declaredHosts }
        guard PrivacyEngineWire.allows(url, declared: declared) else {
            NSLog("tacitEngine| refused | %@", url.host ?? raw)
            replyHandler(nil, "host not declared: \(url.host ?? "?")")
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = (body["method"] as? String) ?? "GET"
        for (field, value) in (body["headers"] as? [String: String]) ?? [:] {
            request.setValue(value, forHTTPHeaderField: field)
        }
        if let text = body["body"] as? String { request.httpBody = Data(text.utf8) }
        request.timeoutInterval = 60
        Task { @MainActor in
            // Each read's host, time and status, readable in a TestFlight
            // build's log: where a slow Make private spends its wait.
            let began = Date()
            let host = url.host ?? "?"
            let route = Self.route(request)
            // Written down before it leaves: an answer lost holds the next one.
            let spend = StarfishPosts.payload(url, method: request.httpMethod ?? "GET", body: request.httpBody, leader: TacitStarfish.leader)
            let again = spend.map { StarfishPosts.leaving($0) } ?? false
            guard let (data, http) = await IngestSupport.$torIsolation.withValue(route ?? IngestSupport.torIsolation, operation: { await Self.send(request) }) else {
                TacitTiming.log.log("tacitEngine| net | \(host, privacy: .public) | no answer after \(Self.seconds(since: began), privacy: .public) s")
                replyHandler(nil, "no answer from \(host)")
                return
            }
            TacitTiming.log.log("tacitEngine| net | \(host, privacy: .public) | \(http.statusCode, privacy: .public) | \(data.count, privacy: .public) bytes | \(Self.seconds(since: began), privacy: .public) s")
            if let route { Self.keep(route, for: request, answered: data) }
            if let spend { StarfishPosts.answered(spend, status: http.statusCode, numbered: Self.number(data) != nil, again: again) }
            var headers: [String: String] = [:]
            for (key, value) in http.allHeaderFields {
                if let key = key as? String, let value = value as? String { headers[key] = value }
            }
            replyHandler(["status": http.statusCode, "headers": headers,
                          "body64": data.base64EncodedString()], nil)
        }
    }

    private static func seconds(since began: Date) -> String {
        String(format: "%.1f", Date().timeIntervalSince(began))
    }

    /// The route each private send went over, by the number its receipts are
    /// asked with (`TacitRoute`).
    @MainActor private static var sendRoutes: [String: String] = [:]

    /// The Tor route a request keeps to itself; nil for its host's own. A send
    /// is named by what it carries, so the same one handed again keeps its
    /// route, and a receipt asked after a restart keeps one of its own.
    @MainActor
    private static func route(_ request: URLRequest) -> String? {
        guard let url = request.url else { return nil }
        switch TacitRoute.of(url, method: request.httpMethod ?? "GET") {
        case .address(let which): return "tacit-address:" + which
        case .spend: return "tacit-send:" + Keccak256.hexString(Array(Keccak256.hash(Array(request.httpBody ?? Data()))))
        case .receipt(let id): return sendRoutes[id] ?? "tacit-receipt:" + id
        case nil: return nil
        }
    }

    @MainActor
    private static func keep(_ route: String, for request: URLRequest, answered data: Data) {
        guard let url = request.url, TacitRoute.of(url, method: request.httpMethod ?? "GET") == .spend,
              let id = number(data) else { return }
        sendRoutes[TacitRoute.id(id)] = route
    }

    /// The number a leader gave a send.
    private static func number(_ data: Data) -> String? {
        ((try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["id"] as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// One request through the funnel; a free node's 429 is waited out, a few
    /// times, before it is an answer.
    @MainActor
    private static func send(_ request: URLRequest) async -> (Data, HTTPURLResponse)? {
        // A node that drops a request is left in seconds, as Privacy Pools'
        // reads leave it, and a log window asked again: one lost failed the
        // whole read, and each was waited on for a minute or two.
        let sent = request.httpBody.map { String(decoding: $0, as: UTF8.self) }
        let logs = PrivacyEngineWire.readsLogs(sent)
        let small = RailgunTrouble.wait(methods: PrivacyEngineWire.rpcMethods(sent))
        var unanswered = 0
        for attempt in 0..<6 {
            let wait = logs ? PrivacyEngineWire.logWait(unanswered: unanswered) : small ?? IngestSupport.torWait
            let service = request.url.map(TacitEngine.service(for:)) ?? TacitEngine.service
            guard let (data, http) = await IngestSupport.$torWait.withValue(wait, operation: { await IngestSupport.sendRequest(request, service: service) }) else {
                unanswered += 1
                NSLog("tacitEngine| no answer | %@ | try %d", request.url?.host ?? "?", unanswered)
                if PrivacyEngineWire.asksAgain(unanswered: unanswered, relayer: false, body: sent) { continue }
                return nil
            }
            let text = String(decoding: data.prefix(2048), as: UTF8.self)
            if PrivacyEngineWire.throttled(status: http.statusCode, body: text), attempt < 4 {
                try? await Task.sleep(for: .milliseconds(500 << attempt))
                continue
            }
            return (data, http)
        }
        return nil
    }
}

// MARK: - The app's scheme: the page and the bundle

final class TacitEngineScheme: NSObject, WKURLSchemeHandler {
    static let shared = TacitEngineScheme()

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        let path = task.request.url?.path(percentEncoded: false).trimmingCharacters(in: CharacterSet(charactersIn: "/")) ?? ""
        switch path {
        case "index.html":
            answer(task, 200, Data(TacitEngine.page.utf8), type: "text/html")
        // Tacit's prover's own files (`tools/tacit-engine/build.mjs`): read by
        // the page, never by the network.
        case "btc-pool/btc_pool_halo2_bg.wasm", "btc-pool/params-k13.bin", "btc-pool/vk.bin":
            let name = ["btc-pool/btc_pool_halo2_bg.wasm": ("tacit-halo2", "wasm"),
                        "btc-pool/params-k13.bin": ("tacit-halo2-params", "bin"),
                        "btc-pool/vk.bin": ("tacit-halo2-vk", "bin")][path]!
            guard let url = Bundle.main.url(forResource: name.0, withExtension: name.1),
                  let data = try? Data(contentsOf: url) else {
                answer(task, 404, Data("no prover".utf8), type: "text/plain")
                return
            }
            answer(task, 200, data, type: name.1 == "wasm" ? "application/wasm" : "application/octet-stream")
        // Starfish's wallet, in its own file beside the script.
        case "tacit_wallet_v2_bg.wasm":
            guard let url = Bundle.main.url(forResource: "tacit-starfish", withExtension: "wasm"),
                  let data = try? Data(contentsOf: url) else {
                answer(task, 404, Data("no starfish".utf8), type: "text/plain")
                return
            }
            answer(task, 200, data, type: "application/wasm")
        case "tacit-engine.js":
            guard let url = Bundle.main.url(forResource: "tacit-engine", withExtension: "js"),
                  let data = try? Data(contentsOf: url) else {
                answer(task, 404, Data("no bundle".utf8), type: "text/plain")
                return
            }
            answer(task, 200, data, type: "text/javascript")
        default:
            answer(task, 404, Data("not served".utf8), type: "text/plain")
        }
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}

    private func answer(_ task: any WKURLSchemeTask, _ status: Int, _ data: Data, type: String) {
        guard let url = task.request.url,
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: [
                  "Content-Type": type,
                  "Content-Length": String(data.count),
                  "Content-Security-Policy": TacitEngine.contentSecurityPolicy,
                  "Cache-Control": "no-store",
              ]) else { return }
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }
}
