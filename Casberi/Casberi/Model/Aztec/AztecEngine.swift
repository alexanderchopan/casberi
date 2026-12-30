import Foundation
import UIKit
import WebKit

/// YOUR AZTEC ACCOUNT'S ENGINE.
///
/// Aztec's own wallet (`EmbeddedWallet`, a PXE on this device) on Aztec
/// mainnet, bundled from `tools/aztec-engine` into a hidden `WKWebView` that no
/// app page can load: the page comes from `AztecEngineServer` on loopback, its
/// proofs from Aztec's native prover (`AztecProver`), its network only through
/// the app (`AztecEngineServer`'s `/net`, the hosts declared below). The
/// account's keys derive from `AztecRoot` inside the page. Proved first in
/// `tools/aztec-dapp-spike` (simulator and iPhone, 2026-11-04; the spike
/// is in the repository's history, removed 2026-11-11).
///
/// Casberi's own reads and sends go through `call`. Aztec apps no longer
/// reach this wallet (2026-12-06): no page is given the relay, so the
/// bundle's app door (its wallet-sdk handler, `connect-gate.js`) is never
/// reached, and the shell listens for none of its messages.
@MainActor
final class AztecEngine: NSObject {

    static let shared = AztecEngine()

    /// `NetworkReach` service names: the account's node, and the proving
    /// parameters Aztec's prover downloads once.
    static let service = "Your Aztec account"
    static let parametersService = "Aztec proving parameters"
    /// The node asked without the page (main.js's `NODE_URL`).
    nonisolated static let node = "https://aztec-mainnet.drpc.org"

    /// The `NetworkReach` service a page request belongs to, or nil when the
    /// engine is not declared to reach its host (it is then refused).
    nonisolated static func service(for url: URL) -> String? {
        // Your own Aztec node: its address is yours (http on a home network
        // too), asked directly, never through Tor.
        if let own = OwnNodeStore.aztecNode.flatMap(URL.init(string:)),
           url.host?.lowercased() == own.host?.lowercased(), url.port == own.port, url.scheme == own.scheme {
            return OwnNodeStore.service
        }
        guard url.scheme == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443, let host = url.host?.lowercased() else { return nil }
        for name in [service, parametersService] {
            let hosts = NetworkReach.endpoint(forService: name)?.hosts ?? []
            if hosts.contains(where: { host == $0.lowercased() || host.hasSuffix("." + $0.lowercased()) }) { return name }
        }
        return nil
    }

    private var server: AztecEngineServer?
    private var webView: WKWebView?
    private var isReady = false
    private var starting = false
    private var readyWaiters: [CheckedContinuation<Void, Error>] = []
    private var calls: [Int: CheckedContinuation<Any?, Error>] = [:]
    private var nextCall = 0

    /// An error in words a person can read: the Safe's failures carry
    /// theirs in `message` (they are not `LocalizedError`), every other in
    /// its description. Without it a Safe's refusal read "The operation
    /// couldn't be completed (YourAccountChain.Failure error 1)" (seen on
    /// the phone, 2026-11-04).
    nonisolated static func words(_ error: Error) -> String {
        if let failure = error as? YourAccountChain.Failure { return failure.message }
        // The engine's own plumbing is its words, not a person's ("the
        // engine stopped", a SQLite code): one sentence for those. A
        // refusal the page relays keeps its words.
        if stopped(error) { return String(localized: "Your Aztec account stopped") }
        return error.localizedDescription
    }

    /// The engine itself stopped, as against refusing a move.
    nonisolated static func stopped(_ error: Error) -> Bool {
        guard let failure = error as? Failure else { return false }
        let m = failure.message
        return m == "the engine stopped" || m == "the engine's port is taken" || m == "no account" || m.hasPrefix("SQLITE_")
    }

    /// The one step to take after a failure that sent nothing (best-wallet
    /// spec 5): nil where the failure already names it ("Try again once it
    /// lands") or where no step helps (Shield's own refusals).
    nonisolated static func next(_ error: Error) -> String? {
        let said = words(error)
        // Already said ("Your Aztec account restarted. Try again.").
        if said.localizedCaseInsensitiveContains(String(localized: "Try again")) { return nil }
        if stopped(error) { return String(localized: "Close Move and try again") }
        if error is Failure { return String(localized: "Try again") }
        let wait = [String(localized: "Aztec did not take this move"),
                    String(localized: "Shield did not answer"),
                    String(localized: "Your Aztec account is not ready")]
        if wait.contains(said) { return String(localized: "Try again in a minute") }
        if said == String(localized: "Aztec is still carrying it to Ethereum") {
            return String(localized: "Try again in a few minutes")
        }
        let again = [String(localized: "Ethereum did not answer"),
                     String(localized: "This iPhone could not sign in to Shield"),
                     String(localized: "This move could not be written"),
                     String(localized: "This could not be written")]
        return again.contains(said) ? String(localized: "Try again") : nil
    }

    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    // MARK: - Starting

    /// Serves the page and loads it; returns once the page says it is ready.
    func start() async throws {
        AztecStoreLog.watch()
        if isReady { return }
        // One start makes the page; any other asked meanwhile waits for it.
        if webView == nil, !starting {
            starting = true
            defer { starting = false }
            // A recycled page keeps the server it had (`recycle`): a second
            // one would find the port taken.
            if server == nil {
                let made = try AztecEngineServer()
                let listening: Bool = await withCheckedContinuation { done in
                    made.start { ok in done.resume(returning: ok) }
                }
                guard listening else {
                    let failure = Failure(message: "the engine's port is taken")
                    for waiter in readyWaiters { waiter.resume(throwing: failure) }
                    readyWaiters = []
                    throw failure
                }
                server = made
            }
            let config = WKWebViewConfiguration()
            let controller = config.userContentController
            let relay = AztecEngineMessages(engine: self)
            for name in Self.messages { controller.add(relay, name: name) }
            let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: config)
            #if DEBUG
            view.isInspectable = true
            #endif
            view.navigationDelegate = self
            view.isHidden = true
            webView = view
            attachToWindow(view)
            // Your own Aztec node, when you set one.
            var page = URLComponents(string: AztecEngineServer.origin + "/")!
            if let own = OwnNodeStore.aztecNode { page.queryItems = [URLQueryItem(name: "node", value: own)] }
            server?.arm()
            view.load(URLRequest(url: page.url!))
        }
        try await withCheckedThrowingContinuation { readyWaiters.append($0) }
    }

    /// WebKit throttles a web view that is in no window, and the wallet's
    /// storage worker then never answers (measured 2026-11-04: the PXE stalled
    /// at "Creating … SQLite-OPFS data store" until the view joined a window).
    /// So the engine's view rides the app's window, hidden; it is re-attached
    /// whenever the engine is asked for something and has lost its window.
    private func attachToWindow(_ view: WKWebView) {
        guard view.window == nil else { return }
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow } ?? UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first
        window?.addSubview(view)
        if window == nil { NSLog("aztecEngine| page | no window to ride yet") }
    }

    /// The page's messages the shell listens for. The pinned bundle also
    /// posts its app door's (`engineConnect`, `engineApprove`, …) only when
    /// an app reaches it, which none can now; it posts through optional
    /// chaining, so a name nobody listens for is dropped, never thrown.
    static let messages = ["engineReady", "engineLog", "engineNeedsRoot", "engineReply", "engineStep", "engineSent", "engineExitSent"]

    // MARK: - A store that stopped answering

    /// **THE WALLET'S STORE CAN GO DEAD UNDER A RUNNING PAGE (seen on a
    /// phone, 2026-11-12).** RavenHouse drew `SQLITE_IOERR … disk I/O error`
    /// on the first call after Connect. The wallet keeps its notes in SQLite
    /// over WebKit's private files, and a page whose files stopped answering
    /// fails every later call the same way until the app is quit. So the
    /// page is thrown away and a new one made: the keys are in the Keychain
    /// and the notes are on disk, so nothing is lost but the app's session,
    /// which connects again. WHY the files die is unmeasured (the likeliest
    /// is the app sitting suspended); this heals whichever cause a fresh
    /// page survives, and no other.
    nonisolated static func storeFailed(_ message: String) -> Bool {
        message.range(of: #"SQLITE_(IOERR|CANTOPEN|CORRUPT|NOTADB)|disk I/O error"#,
                      options: [.regularExpression, .caseInsensitive]) != nil
    }

    private var lastRecycle: Date?

    /// Throws the page away for a new one, once a minute at most: storage
    /// that is really gone (a full disk) fails again and is said, never
    /// looped on. True when it did.
    @discardableResult
    private func recycle(_ why: String) -> Bool {
        guard lastRecycle.map({ Date().timeIntervalSince($0) > 60 }) ?? true else { return false }
        lastRecycle = Date()
        NSLog("aztecEngine| store | recycling the page | %@", String(why.prefix(200)))
        isReady = false
        let message = String(localized: "Your Aztec account restarted. Try again.")
        for waiter in readyWaiters { waiter.resume(throwing: Failure(message: message)) }
        readyWaiters = []
        for (_, done) in calls { done.resume(throwing: Failure(message: message)) }
        calls = [:]
        // Off the window and released, so its process and its workers end
        // and let go of the files.
        webView?.stopLoading()
        webView?.removeFromSuperview()
        webView = nil
        return true
    }

    // MARK: - Casberi's own calls

    /// One of the engine's own calls (`account`, `chain`); the wallet starts on
    /// the first (a PXE, a few seconds). A call the store failed is asked
    /// once more of a new page.
    func call(_ method: String, _ args: [Any] = []) async throws -> Any? {
        #if DEBUG && targetEnvironment(simulator)
        if MoneyRehearsal.isOn { return try MoneyRehearsal.shared.aztec(method) }
        #endif
        do {
            return try await ask(method, args)
        } catch let failure as Failure where Self.storeFailed(failure.message) {
            AztecStoreLog.failed(call: method, failure.message)
            recycle(failure.message)
            return try await ask(method, args)
        }
    }

    #if DEBUG
    /// `-aztecEngineProbe recycle`: the next call fails as a dead store does,
    /// before the page is asked, so the restart and the second ask can be
    /// watched on a simulator, whose store does not die by itself.
    var failNextAsk = false
    #endif

    private func ask(_ method: String, _ args: [Any]) async throws -> Any? {
        #if DEBUG
        if failNextAsk {
            failNextAsk = false
            throw Failure(message: "SQLITE_IOERR: sqlite3 result code 10: disk I/O error")
        }
        #endif
        try await start()
        guard let webView else { throw Failure(message: "the engine stopped") }
        attachToWindow(webView)
        nextCall += 1
        let id = nextCall
        let argsJSON = String(decoding: (try? JSONSerialization.data(withJSONObject: args)) ?? Data("[]".utf8), as: UTF8.self)
        return try await withCheckedThrowingContinuation { done in
            calls[id] = done
            webView.callAsyncJavaScript("casberiEngine.call(id, method, argsJSON)",
                                        arguments: ["id": id, "method": method, "argsJSON": argsJSON],
                                        in: nil, in: .page) { _ in }
        }
    }

    /// The account's address.
    func accountAddress() async throws -> String {
        guard let answer = try await call("account") as? [String: Any], let address = answer["address"] as? String else {
            throw Failure(message: "no account")
        }
        return address
    }

    // MARK: - The page's messages

    /// The root, to the page that proved it is this app's. An account used
    /// on this phone finds its own root or nothing: a new root would be a
    /// different, empty Aztec account.
    private func handRoot(to view: WKWebView) {
        guard view === webView else { return }
        guard let root = AztecRoot.ensure(create: !AztecAccountStore.shared.snapshot.used) else {
            NSLog("aztecEngine| root | unavailable")
            return
        }
        NSLog("aztecEngine| root | %@", root.made ? "made" : "found")
        let hex = root.bytes.map { String(format: "%02x", $0) }.joined()
        view.callAsyncJavaScript("casberiEngine.setRoot(hex)", arguments: ["hex": hex], in: nil, in: .page) { _ in }
    }

    fileprivate func received(_ name: String, _ body: [String: Any]) {
        switch name {
        case "engineReady":
            isReady = true
            for waiter in readyWaiters { waiter.resume() }
            readyWaiters = []
        case "engineNeedsRoot":
            // The root goes only to the page this app's server served: its
            // nonce, read from the document in the app's own world, must be
            // the one served (security review 2026-12-18).
            guard let view = webView, let expected = server?.servedNonce else {
                NSLog("aztecEngine| root | refused: no page of ours")
                return
            }
            view.callAsyncJavaScript(
                "return document.querySelector('meta[name=\"casberi-engine\"]')?.getAttribute('content') ?? ''",
                arguments: [:], in: nil, in: .defaultClient
            ) { [weak self] result in
                guard case .success(let value) = result, (value as? String) == expected else {
                    NSLog("aztecEngine| root | refused: the page is not the one served")
                    return
                }
                self?.handRoot(to: view)
            }
        case "engineReply":
            guard let id = body["id"] as? Int, let done = calls.removeValue(forKey: id) else { return }
            if let error = body["error"] as? String { done.resume(throwing: Failure(message: error)) } else { done.resume(returning: body["result"]) }
        case "engineLog":
            let event = body["event"] as? String ?? "?"
            // A library's console line carries `text`; the engine's own events `detail`.
            let detail = (body["text"] as? String)
                ?? (body["detail"]).flatMap { try? JSONSerialization.data(withJSONObject: $0, options: [.fragmentsAllowed]) }
                    .map { String(decoding: $0, as: UTF8.self) } ?? ""
            privateLog("aztecEngine| %@ | %@", event, String(detail.prefix(600)))
            // Which chain and rollup the PXE opened on: the reading is kept per rollup.
            if event == "storeBroken" { AztecStoreLog.storage(detail) }
            if event == "pxeReady", let d = body["detail"] as? [String: Any],
               let chain = d["chainId"] as? String, let version = d["version"] as? String {
                Task { @MainActor in AztecAccountStore.shared.onRollup(chainId: chain, version: version) }
            }
        case "engineSent":
            AztecMove.sent(body)
        case "engineExitSent":
            ShieldBridge.exitSent(body)
        case "engineStep":
            // A send's steps, for the screen that started it.
            PrivateSendSteps.shared.received(body, plan: .send(.aztec))
        default:
            break
        }
    }

    fileprivate func pageFailed(_ message: String) {
        NSLog("aztecEngine| page | %@", message)
        isReady = false
        for waiter in readyWaiters { waiter.resume(throwing: Failure(message: message)) }
        readyWaiters = []
        for (_, done) in calls { done.resume(throwing: Failure(message: message)) }
        calls = [:]
        // Off the window too: a view the window still holds keeps its page.
        webView?.removeFromSuperview()
        webView = nil
        server?.stop()
        server = nil
    }
}

extension AztecEngine: WKNavigationDelegate {
    /// The engine's page never leaves its own origin (security review
    /// 2026-12-18): a top-level navigation elsewhere would keep the network
    /// bridges and the keys in memory under another page.
    nonisolated func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                             decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        MainActor.assumeIsolated {
            let url = navigationAction.request.url
            let main = navigationAction.targetFrame?.isMainFrame ?? true
            decisionHandler(!main || (url?.host == "127.0.0.1" && url?.port == Int(AztecEngineServer.port)) ? .allow : .cancel)
        }
    }

    nonisolated func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        MainActor.assumeIsolated { pageFailed("the engine's process ended") }
    }
    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        MainActor.assumeIsolated { pageFailed(error.localizedDescription) }
    }
    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        MainActor.assumeIsolated { pageFailed(error.localizedDescription) }
    }
}

/// The page's messages, held weakly so the content controller does not keep
/// the engine alive.
private final class AztecEngineMessages: NSObject, WKScriptMessageHandler {
    weak var engine: AztecEngine?
    init(engine: AztecEngine) { self.engine = engine }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame,
              message.frameInfo.securityOrigin.host == "127.0.0.1",
              message.frameInfo.securityOrigin.port == Int(AztecEngineServer.port) else { return }
        let text = message.body as? String ?? ""
        let body = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] ?? [:]
        MainActor.assumeIsolated { engine?.received(message.name, body) }
    }
}
