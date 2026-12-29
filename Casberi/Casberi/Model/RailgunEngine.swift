import Foundation
import UIKit
import WebKit

/// THE RAILGUN ENGINE ON THE PHONE (built 2026-11-07).
///
/// Railgun's open wallet SDK (`@railgun-community/wallet` 11.3.0 over engine
/// 9.9.1, MIT) with ethers and snarkjs, bundled into one module script
/// (`Resources/railgun-engine.js`, built reproducibly by
/// `tools/railgun-engine`), running in a hidden `WKWebView` — the Privacy
/// Pools engine's pattern (`PrivacyEngine`), because WebKit has WebAssembly,
/// workers and a JIT and a bare `JSContext` has none of them usably.
///
/// **Three doors, all Swift's.**
/// - The page, its script and the SDK's two wasm files come from the app
///   over `casberi-railgun://`.
/// - Every network request the SDK makes is handed to Swift (`railgunNet`)
///   by the page's `fetch`; the page's Content-Security-Policy allows no other
///   host. Swift sends it only to a host the engine's `NetworkReach` entry
///   declares, through `IngestSupport`'s one funnel, so there is a receipt
///   for each. The indexer and the screening node are asked about the whole
///   pool, never about this wallet, so nothing here names you.
/// - Every line the page says arrives on `railgunLog`.
///
/// **What it does today:** open the 0zk wallet, build the pool's two trees
/// from the current-tree checkpoint and check every root (`sync`), read the
/// balances by token with what is spendable, prepare a shield or an
/// unshield for your account to send, and hand a private send to a Railgun
/// broadcaster (`broadcastSend`). Ethereum only.
/// The pool's trees are kept between launches in the engine's own IndexedDB
/// store; see `start()`.
@MainActor
final class RailgunEngine: NSObject {

    static let shared = RailgunEngine()

    /// The `NetworkReach` service name: the engine's reads.
    static let service = "Railgun engine"
    static let scheme = "casberi-railgun"

    typealias Wire = RailgunEngineWire

    private var webView: WKWebView?
    /// The broadcasters' relay sockets, Swift's own.
    private var sockets: RailgunEngineSocket?
    private var readyWaiters: [CheckedContinuation<Void, Error>] = []
    private var isReady = false
    private(set) var isOpen = false

    /// The page's Content-Security-Policy: its own scheme for the module
    /// script and the wasm; workers and WebAssembly for snarkjs; no host.
    static let contentSecurityPolicy = [
        "default-src 'none'",
        "script-src \(scheme): blob: 'unsafe-eval' 'wasm-unsafe-eval'",
        "worker-src blob:",
        "connect-src \(scheme):",
    ].joined(separator: "; ")

    /// One fixed identifier: the same store every launch, and only this
    /// engine's (`forget` removes it).
    static let storeID = UUID(uuidString: "6A5C0E1D-7A11-4C2E-9F3B-0A1100000001")!
    static var store: WKWebsiteDataStore { WKWebsiteDataStore(forIdentifier: storeID) }

    /// The store's folder kept out of iCloud and computer backups (security
    /// review 2026-12-18): the SDK keeps the notes it found there in plain
    /// IndexedDB, and a backup is a copy that leaves the phone. What is lost
    /// on a restore is rebuilt by the next scan.
    static func keepOutOfBackups() {
        let fm = FileManager.default
        guard let library = fm.urls(for: .libraryDirectory, in: .userDomainMask).first else { return }
        let root = library.appendingPathComponent("WebKit/WebsiteDataStore", isDirectory: true)
        let id = storeID.uuidString.lowercased()
        for name in (try? fm.contentsOfDirectory(atPath: root.path)) ?? [] where name.lowercased() == id {
            var dir = root.appendingPathComponent(name, isDirectory: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? dir.setResourceValues(values)
        }
    }

    /// Deletes the kept trees and wallet records: the next open builds them
    /// again from the checkpoint.
    func forget() async throws {
        stop()
        // Clearing the store's data, not removing the store:
        // `WKWebsiteDataStore.remove(forIdentifier:)` never returned on the
        // simulator (measured 2026-11-07), even with no web view using it.
        await Self.store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
    }

    static var page: String {
        """
        <!doctype html><html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="\(contentSecurityPolicy)">
        </head><body><script type="module" src="railgun-engine.js"></script></body></html>
        """
    }

    // MARK: - Starting and stopping

    /// Loads the page and the bundle; returns when the script says `ready`.
    func start() async throws {
        if isReady { return }
        if webView == nil {
            let config = WKWebViewConfiguration()
            // The engine's OWN persistent store, apart from every other web
            // view: the pool's trees live there in IndexedDB, so a launch after
            // the first resumes from the last block it read instead of
            // rebuilding them. What is kept is the public
            // pool and the SDK's wallet record, which it encrypts with the
            // Keychain's key — but NOT the notes it found: the SDK keeps each
            // decrypted commitment (amount, memo, 0zk addresses) in plain
            // IndexedDB, so the folder stays out of backups
            // (`keepOutOfBackups`, security review 2026-12-18). No cookie
            // is ever set, the page reaches no host.
            config.websiteDataStore = Self.store
            Self.keepOutOfBackups()
            config.setURLSchemeHandler(RailgunEngineScheme.shared, forURLScheme: Self.scheme)
            let controller = config.userContentController
            controller.addScriptMessageHandler(RailgunEngineNet(), contentWorld: .page, name: "railgunNet")
            controller.add(RailgunEngineLog(engine: self), name: "railgunLog")
            let sockets = RailgunEngineSocket(engine: self)
            self.sockets = sockets
            controller.add(sockets, name: "railgunSocket")
            let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: config)
            #if DEBUG
            view.isInspectable = true
            #endif
            view.navigationDelegate = self
            // In the window, 1×1 and all but invisible, never in anyone's
            // way: to WebKit a web view outside the window is a background
            // page, whose timers it freezes (measured 2026-11-07: a sync
            // that never came back, `isFreezable=1` in the log), and the
            // SDK's sync runs on them.
            view.alpha = 0.01
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
            if let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first {
                window.addSubview(view)
            }
            webView = view
            view.load(URLRequest(url: URL(string: "\(Self.scheme)://engine/index.html")!))
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(Self.readyTimeout))
                guard let self, !self.isReady, self.webView === view else { return }
                self.pageFailed(Wire.Failure(name: "NotReady", message: "the engine did not load in \(Int(Self.readyTimeout)) s"))
                self.stop()
            }
        }
        try await withCheckedThrowingContinuation { readyWaiters.append($0) }
    }

    static let readyTimeout: Double = 60

    /// Drops the page, its wallet and every prepared transaction with it.
    func stop() {
        sockets?.closeAll()
        sockets = nil
        webView?.configuration.userContentController.removeAllScriptMessageHandlers()
        webView?.removeFromSuperview()
        webView = nil
        isReady = false
        isOpen = false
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
        // A proof starting, a send handed over: Move's rows. `mark` does nothing when no send of Move's is running.
        if line.hasPrefix("step "), let key = PrivateSendSteps.Key(rawValue: String(line.dropFirst(5))) {
            PrivateSendSteps.shared.mark(key, from: .railgun)
        }
        // The scan's progress, for the waiting row.
        if line.hasPrefix("progress ") { RailgunSync.shared.heard(line) }
        // The page's lines name notes, amounts and addresses: a
        // sysdiagnose would tie this phone to a broadcast (security review
        // 2026-12-18). Release keeps only failures.
        #if DEBUG
        NSLog("railgunEngine| page | %@", line)
        #else
        if line.localizedCaseInsensitiveContains("error") || line.localizedCaseInsensitiveContains("fail") {
            NSLog("railgunEngine| page | a failure")
        }
        #endif
    }

    fileprivate func pageFailed(_ error: Error) {
        for waiter in readyWaiters { waiter.resume(throwing: error) }
        readyWaiters = []
    }

    // MARK: - Calls

    func call<Params: Encodable, Value: Decodable>(_ method: Wire.Method, _ params: Params,
                                                  as type: Value.Type) async throws -> Value {
        #if DEBUG && targetEnvironment(simulator)
        if MoneyRehearsal.isOn { return try MoneyRehearsal.shared.railgun(method, params, as: type) }
        #endif
        try await start()
        guard let webView else { throw Wire.Failure(name: "Stopped", message: "engine stopped") }
        let sent = try Wire.encode(params)
        let reply: Any?
        do {
            reply = try await webView.callAsyncJavaScript(
                "return await casberiRailgun.call(method, params)",
                arguments: ["method": method.rawValue, "params": sent],
                in: nil, contentWorld: .page)
        } catch {
            // The script answers its own errors in the envelope, so one from
            // WebKit is the page ending under the call.
            throw Wire.Failure(name: RailgunTrouble.ended(under: method.rawValue), message: String(describing: error))
        }
        guard let json = reply as? String else {
            throw Wire.Failure(name: "BadReply", message: "not a string")
        }
        return try Wire.decode(type, from: json)
    }

    func info() async throws -> Wire.Info {
        try await call(.info, Wire.Empty(), as: Wire.Info.self)
    }

    /// Opens the 0zk wallet on Ethereum through the account's node. Without
    /// a mnemonic the page makes a random wallet and keeps nothing.
    func open(mnemonic: String? = nil, entropy: String? = nil, encryptionKey: String? = nil, walletID: String? = nil,
              creationBlock: Int? = nil, persist: Bool = true) async throws -> Wire.Opened {
        // Tor up before the page asks: the SDK's 60 s for the node's block
        // starts with the ask, and Tor's own connect ate most of it.
        if !isOpen, TorRoute.available, !followRehearsed {
            try await start()
            let node = URL(string: PrivacyNetwork.ethereum.rpcUrl)?.host ?? ""
            guard await TorClient.shared.session(isolation: node) != nil else {
                throw Wire.Failure(name: "NoTor", message: "Tor did not connect")
            }
        }
        let opened = try await call(.open, Wire.Open(mnemonic: mnemonic, entropy: entropy, encryptionKey: encryptionKey, walletID: walletID,
                                                      rpcUrl: PrivacyNetwork.ethereum.rpcUrl, creationBlock: creationBlock,
                                                      persist: persist),
                                    as: Wire.Opened.self)
        isOpen = true
        return opened
    }

    /// Builds the trees, scans the wallet and checks every root. Spend from
    /// it only when `Wire.trusted` says so.
    func sync(capMs: Int = 600_000) async throws -> Wire.Synced {
        try await call(.sync, Wire.Sync(capMs: capMs), as: Wire.Synced.self)
    }

    func balances() async throws -> [Wire.Balance] {
        try await call(.balances, Wire.Empty(), as: Wire.Balances.self).balances
    }

    /// Take it back on the shield `txid`: who must sign first, or, with
    /// their `proofs`, the proved return for your account to send.
    func prepareReturn(txid: String, proofs: [Wire.Return.Proof] = []) async throws -> Wire.PreparedReturn {
        try await call(.prepareReturn, Wire.Return(txid: txid, proofs: proofs), as: Wire.PreparedReturn.self)
    }

    /// A shield of `amount` (0x-hex base units) of `token` into the wallet,
    /// for your account to send: the proxy call and its approval.
    func prepareShield(token: String, amount: String) async throws -> Wire.PreparedShield {
        try await call(.prepareShield, Wire.Shield(token: token, amount: amount), as: Wire.PreparedShield.self)
    }

    /// An unshield to `to`, proved, for your account to send.
    func prepareUnshield(token: String, amount: String, to: String, forSafe: Bool = true,
                         maxFeePerGas: String? = nil, maxPriorityFeePerGas: String? = nil) async throws -> Wire.PreparedUnshield {
        try await call(.prepareUnshield, Wire.Unshield(token: token, amount: amount, to: to, forSafe: forSafe,
                                                        maxFeePerGas: maxFeePerGas, maxPriorityFeePerGas: maxPriorityFeePerGas),
                       as: Wire.PreparedUnshield.self)
    }

    // MARK: - Broadcasters

    /// Starts listening for Railgun's broadcasters over the relays and waits
    /// up to `waitMs` for a fee: the tokens they take, right now.
    func broadcasters(waitMs: Int = 45_000) async throws -> [Wire.FeeToken] {
        try await relaysReady()
        return try await call(.broadcasters, Wire.Listen(waitMs: waitMs), as: Wire.Listening.self).tokens
    }

    /// Tor up before Waku dials: libp2p gives a dial a few
    /// seconds, and a circuit takes ~18 s on first use (measured on the
    /// simulator), so dials made while it connects time out and are not
    /// retried. Throws when Tor does not connect: nothing is sent another way.
    private func relaysReady() async throws {
        if followRehearsed { return }
        try await start()
        guard let sockets, await sockets.ready() else {
            throw Wire.Failure(name: "NoTor", message: "Tor did not connect")
        }
    }

    /// What a send to someone else costs through the best broadcaster
    /// taking `feeToken`. Kept in the page for `broadcastSend`.
    func quoteBroadcast(token: String, amount: String, to: String, feeToken: String) async throws -> Wire.Quote {
        try await relaysReady()
        return try await call(.quoteBroadcast, Wire.Broadcast(token: token, amount: amount, to: to, feeToken: feeToken),
                       as: Wire.Quote.self)
    }

    /// Proves the quoted send and hands it to its broadcaster; the page
    /// refuses any send or fee but the quote's.
    func broadcastSend(token: String, amount: String, to: String, feeToken: String, fee: String) async throws -> Wire.Broadcasted {
        try await call(.broadcastSend, Wire.Broadcast(token: token, amount: amount, to: to, feeToken: feeToken, fee: fee),
                       as: Wire.Broadcasted.self)
    }

    // MARK: - A private swap

    /// What the swap costs through a broadcaster that carries relay-adapt
    /// sends and takes `feeToken`; kept in the page for `broadcastSwap`.
    func quoteSwap(_ swap: Wire.Swap) async throws -> Wire.SwapQuote {
        try await relaysReady()
        return try await call(.quoteSwap, swap, as: Wire.SwapQuote.self)
    }

    /// Proves the quoted swap and hands it to its broadcaster; the page
    /// refuses any swap or fee but the quote's.
    func broadcastSwap(_ swap: Wire.Swap) async throws -> Wire.Broadcasted {
        try await call(.broadcastSwap, swap, as: Wire.Broadcasted.self)
    }

    /// The swap proved for a public sender, its transaction to the relay
    /// adapter handed back to send.
    func prepareSwap(_ swap: Wire.Swap) async throws -> Wire.PreparedSwap {
        try await call(.prepareSwap, swap, as: Wire.PreparedSwap.self)
    }

    // MARK: - A private send

    func quoteTransfer(_ t: Wire.Transfer) async throws -> Wire.TransferQuote {
        try await relaysReady()
        return try await call(.quoteTransfer, t, as: Wire.TransferQuote.self)
    }

    func broadcastTransfer(_ t: Wire.Transfer) async throws -> Wire.Broadcasted {
        try await call(.broadcastTransfer, t, as: Wire.Broadcasted.self)
    }

    func prepareTransfer(_ t: Wire.Transfer) async throws -> Wire.PreparedTransfer {
        try await call(.prepareTransfer, t, as: Wire.PreparedTransfer.self)
    }

    /// The relays the broadcasters are reached through: their `NetworkReach`
    /// entry's.
    static let broadcasterService = "Railgun broadcasters"
    static var broadcasterHosts: [String] {
        NetworkReach.endpoint(forService: broadcasterService)?.hosts ?? []
    }

    /// Hands one socket event to the page (`globalThis.__railgunSocket`),
    /// synchronously from the main thread, so frames reach libp2p in the
    /// order they arrived: one task per frame could reorder them, and a
    /// swapped frame breaks the relay's encrypted stream.
    fileprivate func toPage(socket id: Int, _ kind: String, _ payload: String?, binary: Bool = false) {
        guard let webView else { return }
        let text = payload.flatMap { try? JSONSerialization.data(withJSONObject: $0, options: .fragmentsAllowed) }
            .map { String(decoding: $0, as: UTF8.self) } ?? "null"
        let kindJSON = kind == "open" || kind == "message" || kind == "close" || kind == "error" ? "\"\(kind)\"" : "\"error\""
        webView.evaluateJavaScript("globalThis.__railgunSocket?.(\(id), \(kindJSON), \(text), \(binary)); 0",
                                   in: nil, in: .page) { result in
            if case .failure(let error) = result { NSLog("railgunEngine| socket to page failed | %@", String(describing: error).prefix(300).description) }
        }
    }

    func close() async {
        _ = try? await call(.close, Wire.Empty(), as: Wire.Empty.self)
        isOpen = false
    }

    /// The screening node's own entry, routed through Tor (2026-12-08): it
    /// is asked about this wallet's notes, so it is not the engine's.
    static let screeningService = "Railgun screening"

    /// The service a request is sent as, which picks its route: the
    /// screening node's host goes as its own routed entry, through Tor.
    static func service(for request: URLRequest) -> String {
        let host = request.url?.host?.lowercased() ?? ""
        let screening = NetworkReach.endpoint(forService: screeningService)?.hosts ?? []
        if OwnNodeStore.hosts.contains(host) { return OwnNodeStore.service }
        return screening.contains(host) ? screeningService : service
    }

    /// The hosts the engine may reach: its `NetworkReach` entry's and the
    /// screening node's.
    /// With your own node, which stands in for the public one
    /// (`PrivacyNetwork.ethereumNode`).
    static var declaredHosts: [String] {
        (NetworkReach.endpoint(forService: service)?.hosts ?? [])
            + (NetworkReach.endpoint(forService: screeningService)?.hosts ?? [])
            + OwnNodeStore.hosts
    }
}

// MARK: - The page's process

extension RailgunEngine: WKNavigationDelegate {
    /// The engine's page never leaves its own origin (security review
    /// 2026-12-18): a top-level navigation elsewhere would keep the network
    /// bridges and the keys in memory under another page.
    nonisolated func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                             decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        MainActor.assumeIsolated {
            let url = navigationAction.request.url
            let main = navigationAction.targetFrame?.isMainFrame ?? true
            decisionHandler(!main || url?.scheme == "casberi-railgun" ? .allow : .cancel)
        }
    }

    /// iOS ends a web-content process that grows too large or that it
    /// reclaims in the background. The wallet and the trees went with it:
    /// drop the page, so the next call loads a fresh one and the caller opens
    /// the wallet again.
    nonisolated func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        MainActor.assumeIsolated {
            NSLog("railgunEngine| page | the web-content process ended; the engine will reload")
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

private final class RailgunEngineLog: NSObject, WKScriptMessageHandler {
    weak var engine: RailgunEngine?
    init(engine: RailgunEngine) { self.engine = engine }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let line = message.body as? String else { return }
        MainActor.assumeIsolated { engine?.pageSaid(line) }
    }
}

// MARK: - The relays' sockets

/// Railgun's broadcasters are reached over Waku, which speaks only
/// WebSocket. The page's `WebSocket` is a stand-in (`socket.js`) that posts
/// here: Swift opens the socket only to a relay the broadcasters'
/// `NetworkReach` entry declares, records the host, and hands every frame
/// back. The page itself can open no socket (its CSP names no host).
///
/// **Through Tor.** On the phone every relay socket rides Tor,
/// on one circuit kept for the broadcasters, so the relays never learn this
/// phone's address; where Tor does not connect the socket fails and nothing
/// is sent, never a direct socket instead. The Mac has no Tor and
/// connects directly, as its wallet reads do.
@MainActor
private final class RailgunEngineSocket: NSObject, WKScriptMessageHandler, URLSessionWebSocketDelegate {
    weak var engine: RailgunEngine?
    private var tasks: [Int: URLSessionWebSocketTask] = [:]
    private var ids: [Int: Int] = [:]   // task identifier → page id
    /// Sockets the page closed: their end is a close, never an error.
    private var closing: Set<Int> = []
    private var session: URLSession?
    private var connecting: Task<URLSession?, Never>?
    /// The broadcasters' one circuit.
    static let circuit = "railgun-broadcasters"

    /// Whether the sockets can open: Tor connected (on the phone).
    func ready() async -> Bool { await ensureSession() != nil }

    /// The sockets' session: Tor's proxy on the phone, its own delegate for
    /// the open and close; nil while Tor does not connect.
    private func ensureSession() async -> URLSession? {
        if let session { return session }
        if let connecting { return await connecting.value }
        let task = Task { @MainActor () -> URLSession? in
            let config: URLSessionConfiguration
            if TorRoute.available {
                guard let tor = await TorClient.shared.session(isolation: Self.circuit) else { return nil }
                config = tor.configuration
                config.protocolClasses = nil
            } else {
                config = .ephemeral
            }
            return URLSession(configuration: config, delegate: self, delegateQueue: .main)
        }
        connecting = task
        let made = await task.value
        connecting = nil
        session = made
        return made
    }

    init(engine: RailgunEngine) { self.engine = engine }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let op = body["op"] as? String,
              let id = (body["id"] as? NSNumber)?.intValue else { return }
        switch op {
        case "open":
            guard let raw = body["url"] as? String, let url = URL(string: raw),
                  RailgunRouting.allowsSocket(url, declared: RailgunEngine.broadcasterHosts) else {
                NSLog("railgunEngine| socket refused | %@", (body["url"] as? String) ?? "?")
                engine?.toPage(socket: id, "error", "host not declared")
                return
            }
            let protocols = (body["protocols"] as? [String]) ?? []
            Task { @MainActor in
                guard let session = await ensureSession() else {
                    NSLog("railgunEngine| socket | Tor did not connect | %@", url.host ?? "?")
                    engine?.toPage(socket: id, "error", "Tor did not connect")
                    return
                }
                NetworkLedger.shared.record(host: url.host ?? "", throughTor: TorRoute.available)
                let task = protocols.isEmpty ? session.webSocketTask(with: url) : session.webSocketTask(with: url, protocols: protocols)
                task.maximumMessageSize = 4 << 20
                tasks[id] = task
                ids[task.taskIdentifier] = id
                task.resume()
                receive(task, id: id)
            }
        case "send":
            guard let task = tasks[id] else { return }
            let frame: URLSessionWebSocketTask.Message
            if let text = body["text"] as? String { frame = .string(text) }
            else if let b64 = body["data64"] as? String, let data = Data(base64Encoded: b64) { frame = .data(data) }
            else { return }
            task.send(frame) { [weak self] error in
                guard let error else { return }
                Task { @MainActor in self?.failed(id, error) }
            }
        case "close":
            let code = URLSessionWebSocketTask.CloseCode(rawValue: (body["code"] as? NSNumber)?.intValue ?? 1000) ?? .normalClosure
            closing.insert(id)
            tasks[id]?.cancel(with: code, reason: nil)
        default:
            break
        }
    }

    private func receive(_ task: URLSessionWebSocketTask, id: Int) {
        task.receive { [weak self] result in
            Task { @MainActor in
                guard let self, self.tasks[id] === task else { return }
                switch result {
                case .success(.data(let data)):
                    self.engine?.toPage(socket: id, "message", data.base64EncodedString(), binary: true)
                case .success(.string(let text)):
                    self.engine?.toPage(socket: id, "message", text)
                case .success:
                    break
                case .failure(let error):
                    self.failed(id, error)
                    return
                }
                self.receive(task, id: id)
            }
        }
    }

    private func failed(_ id: Int, _ error: Error) {
        guard let task = tasks.removeValue(forKey: id) else { return }
        ids[task.taskIdentifier] = nil
        task.cancel()
        if closing.remove(id) != nil { engine?.toPage(socket: id, "close", "1000"); return }
        engine?.toPage(socket: id, "error", String(describing: error).prefix(200).description)
    }

    func closeAll() {
        for task in tasks.values { task.cancel(with: .goingAway, reason: nil) }
        tasks = [:]
        ids = [:]
        closing = []
        connecting?.cancel()
        session?.invalidateAndCancel()
        session = nil
    }

    nonisolated func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        let tid = webSocketTask.taskIdentifier
        MainActor.assumeIsolated {
            guard let id = ids[tid] else { return }
            engine?.toPage(socket: id, "open", `protocol` ?? "")
        }
    }

    nonisolated func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask,
                                didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        let tid = webSocketTask.taskIdentifier
        MainActor.assumeIsolated {
            guard let id = ids.removeValue(forKey: tid) else { return }
            tasks[id] = nil
            closing.remove(id)
            engine?.toPage(socket: id, "close", String(closeCode.rawValue))
        }
    }
}

// MARK: - The network door

/// Every request the SDK makes arrives here as `{url, method, headers,
/// body}`. A host the engine does not declare is refused; the rest go
/// through `IngestSupport`'s funnel and come back as `{status, type,
/// body64}` — base64, because the proving files are binary.
private final class RailgunEngineNet: NSObject, WKScriptMessageHandlerWithReply {

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        guard let body = message.body as? [String: Any],
              let raw = body["url"] as? String, let url = URL(string: raw) else {
            replyHandler(nil, "malformed request")
            return
        }
        let declared = MainActor.assumeIsolated { RailgunEngine.declaredHosts }
        // This Mac's private copy of Ethereum, on pretend money only: never
        // in a build for a phone (`YourAccountOp.pretending`).
        let copy = YourAccountOp.pretending && raw.hasPrefix(PrivacyNetwork.ethereum.rpcUrl)
        guard copy || RailgunEngineWire.allows(url, declared: declared) else {
            NSLog("railgunEngine| refused | %@", url.host ?? raw)
            replyHandler(nil, "host not declared: \(url.host ?? "?")")
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = (body["method"] as? String) ?? "GET"
        for (field, value) in (body["headers"] as? [String: String]) ?? [:]
        where field.lowercased() != "host" && field.lowercased() != "content-length" {
            request.setValue(value, forHTTPHeaderField: field)
        }
        if let text = body["body"] as? String, request.httpMethod != "GET" { request.httpBody = Data(text.utf8) }
        // A proving file is tens of megabytes from an IPFS gateway.
        request.timeoutInterval = 120
        let rpcMethods = PrivacyEngineWire.rpcMethods(body["body"] as? String)
        let wait = RailgunTrouble.wait(methods: rpcMethods, path: url.path)
        #if DEBUG
        let what = rpcMethods.isEmpty ? url.path : rpcMethods.joined(separator: ",")
        let tor: Bool = if case .tor = TorRoute.way(for: request, service: RailgunEngine.service(for: request)) { true } else { false }
        let began = Date()
        NSLog("railgunEngine| net > | %@ | %@%@", url.host ?? "?", String(what.prefix(80)), tor ? " | tor" : "")
        #endif
        Task { @MainActor in
            let answer = await IngestSupport.$torWait.withValue(wait) { await Self.send(request) }
            #if DEBUG
            NSLog("railgunEngine| net < | %@ | %@ | %d ms | %@", url.host ?? "?", String(what.prefix(80)),
                  Int(Date().timeIntervalSince(began) * 1000),
                  answer.map { "\($0.1.statusCode) \($0.0.count) B" } ?? "no answer")
            #endif
            guard let (data, http) = answer else {
                replyHandler(nil, "no answer from \(url.host ?? "?")")
                return
            }
            replyHandler(["status": http.statusCode,
                          "type": http.value(forHTTPHeaderField: "Content-Type") ?? "application/octet-stream",
                          "body64": data.base64EncodedString()], nil)
        }
    }

    /// One request through the funnel. A connection the phone dropped
    /// mid-download (the indexer's big answers, measured on an iPhone over
    /// Wi-Fi) is asked again, a few times, before it is an outage.
    @MainActor
    private static func send(_ request: URLRequest) async -> (Data, HTTPURLResponse)? {
        for attempt in 0..<4 {
            if let answer = await IngestSupport.sendRequest(request, service: RailgunEngine.service(for: request)) {
                let text = String(decoding: answer.0.prefix(512), as: UTF8.self)
                if PrivacyEngineWire.throttled(status: answer.1.statusCode, body: text) || RailgunTrouble.passes(status: answer.1.statusCode), attempt < 3 {
                    try? await Task.sleep(for: .milliseconds(500 << attempt))
                    continue
                }
                return answer
            }
            NSLog("railgunEngine| no answer | %@ | try %d", request.url?.host ?? "?", attempt + 1)
            try? await Task.sleep(for: .seconds(Double(attempt + 1)))
        }
        return nil
    }
}

// MARK: - The app's scheme: the page, the bundle, the wasm

final class RailgunEngineScheme: NSObject, WKURLSchemeHandler {
    static let shared = RailgunEngineScheme()

    /// The SDK's two wasm modules, loaded by name beside the script.
    static let wasm: Set<String> = ["poseidon_hash_wasm_bg", "curve25519_scalarmult_wasm_bg"]

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        let name = task.request.url?.lastPathComponent ?? ""
        switch name {
        case "index.html":
            answer(task, Data(RailgunEngine.page.utf8), type: "text/html")
        case "railgun-engine.js":
            guard let data = resource("railgun-engine", "js") else { fail(task, 404, "no bundle"); return }
            answer(task, data, type: "text/javascript")
        case let file where file.hasSuffix(".wasm") && Self.wasm.contains(String(file.dropLast(5))):
            guard let data = resource(String(file.dropLast(5)), "wasm") else { fail(task, 404, "no wasm"); return }
            answer(task, data, type: "application/wasm")
        default:
            fail(task, 404, "not the engine's")
        }
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}

    private func resource(_ name: String, _ ext: String) -> Data? {
        Bundle.main.url(forResource: name, withExtension: ext).flatMap { try? Data(contentsOf: $0) }
    }

    private func answer(_ task: any WKURLSchemeTask, _ data: Data, type: String) {
        guard let url = task.request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
                  "Content-Type": type,
                  "Content-Length": String(data.count),
                  "Content-Security-Policy": RailgunEngine.contentSecurityPolicy,
                  "Cache-Control": "no-store",
              ]) else { return }
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }

    private func fail(_ task: any WKURLSchemeTask, _ status: Int, _ why: String) {
        guard let url = task.request.url,
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                             headerFields: ["Content-Type": "text/plain"]) else { return }
        task.didReceive(response)
        task.didReceive(Data(why.utf8))
        task.didFinish()
    }
}
