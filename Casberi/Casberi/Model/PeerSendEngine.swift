import Foundation
import UIKit
import WebKit

/// THE PEER ENGINE: SEND TO A PAYMENT-APP HANDLE.
///
/// Peer's own SDK (`@zkp2p/sdk`, MIT), its sell half only, bundled into one
/// script (`Resources/peer-engine.js`, built reproducibly by
/// `tools/peer-engine`), running in a hidden `WKWebView` on the Tacit
/// engine's pattern (`TacitEngine`).
///
/// **It holds no key and signs nothing.** It asks Peer whether an app knows a
/// handle, reads how long each app usually takes and where a send stands,
/// and builds the two UNSIGNED calls of a send (approve Base USDC, then
/// Peer's escrow deposit). Your account signs those (`PeerSend.send`).
///
/// **Two doors, both Swift's.** The page and its script come from the app
/// over `casberi-peer://`; every request the SDK makes is handed to Swift
/// (`engineNet`), which sends it only to a host the "Peer engine" entry in
/// `NetworkReach` declares, through `IngestSupport`'s one funnel (Tor on
/// iOS, a receipt for each). Nothing is persisted.
@MainActor
final class PeerSendEngine: NSObject {

    static let shared = PeerSendEngine()

    static let service = "Peer engine"
    static let scheme = "casberi-peer"
    /// Base's public node, the one the "Peer" seat already reads through, or
    /// your own where you gave one.
    nonisolated static var rpcUrl: String { OwnNodeStore.nodes(for: 8453, else: ["https://mainnet.base.org"])[0] }

    typealias Failure = PrivacyEngineWire.Failure

    private var webView: WKWebView?
    private var readyWaiters: [CheckedContinuation<Void, Error>] = []
    private var isReady = false

    static let contentSecurityPolicy = [
        "default-src 'none'",
        "script-src \(scheme):",
        "connect-src \(scheme):",
    ].joined(separator: "; ")

    static var page: String {
        """
        <!doctype html><html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="\(contentSecurityPolicy)">
        </head><body><script src="peer-engine.js"></script></body></html>
        """
    }

    static let readyTimeout: Double = 30

    // MARK: - Starting and stopping

    func start() async throws {
        if isReady { return }
        if webView == nil {
            let config = WKWebViewConfiguration()
            config.websiteDataStore = .nonPersistent()
            config.setURLSchemeHandler(PeerSendEngineScheme.shared, forURLScheme: Self.scheme)
            let controller = config.userContentController
            controller.addScriptMessageHandler(PeerSendEngineNet(), contentWorld: .page, name: "engineNet")
            controller.add(PeerSendEngineLog(engine: self), name: "engineLog")
            let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: config)
            #if DEBUG
            view.isInspectable = true
            #endif
            view.navigationDelegate = self
            // In the window, as Tacit's: outside it WebKit freezes a
            // background page's timers.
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
                self.pageFailed(Failure(name: "NotReady", message: "the engine did not load in \(Int(Self.readyTimeout)) s"))
                self.stop()
            }
        }
        try await withCheckedThrowingContinuation { readyWaiters.append($0) }
    }

    func stop() {
        webView?.configuration.userContentController.removeAllScriptMessageHandlers()
        webView?.removeFromSuperview()
        webView = nil
        isReady = false
        for waiter in readyWaiters { waiter.resume(throwing: Failure(name: "Stopped", message: "engine stopped")) }
        readyWaiters = []
    }

    fileprivate func pageSaid(_ line: String) {
        if line == "ready" {
            isReady = true
            for waiter in readyWaiters { waiter.resume() }
            readyWaiters = []
            return
        }
        NSLog("peerEngine| page | %@", line)
    }

    fileprivate func pageFailed(_ error: Error) {
        for waiter in readyWaiters { waiter.resume(throwing: error) }
        readyWaiters = []
    }

    // MARK: - Calls

    private func call<Params: Encodable, Value: Decodable>(_ method: String, _ params: Params,
                                                          as type: Value.Type) async throws -> Value {
        try await start()
        guard let webView else { throw Failure(name: "Stopped", message: "engine stopped") }
        let reply = try await webView.callAsyncJavaScript(
            "return await casberiEngine.call(method, params)",
            arguments: ["method": method, "params": try PrivacyEngineWire.encode(params)],
            in: nil, contentWorld: .page)
        guard let json = reply as? String else { throw Failure(name: "BadReply", message: "not a string") }
        return try PrivacyEngineWire.decode(type, from: json)
    }

    private struct RPC: Encodable { var rpcUrl = PeerSendEngine.rpcUrl }

    struct Apps: Decodable, Equatable {
        struct App: Decodable, Equatable { let app: String; let hint: String; let needsIdentity: Bool }
        let apps: [App]
        let min: String
        let recommendedMin: String
    }
    func apps() async throws -> Apps { try await call("apps", RPC(), as: Apps.self) }

    struct Waits: Decodable, Equatable {
        struct Wait: Decodable, Equatable { let seconds: Double; let fills: Int }
        let waits: [String: Wait]
    }
    func waits() async throws -> Waits { try await call("waits", RPC(), as: Waits.self) }

    private struct CheckAsk: Encodable { let app: String; let handle: String }
    private struct Checked: Decodable { let valid: Bool }
    /// Peer's own check of a handle on one app.
    func check(app: String, handle: String) async throws -> Bool {
        try await call("check", CheckAsk(app: app, handle: handle), as: Checked.self).valid
    }

    struct Call: Decodable, Equatable { let to: String; let data: String; let value: String }
    struct Plan: Decodable, Equatable { let txs: [Call]; let steps: [String] }

    private struct PrepareAsk: Encodable { var rpcUrl = PeerSendEngine.rpcUrl; let amount: String; let app: String; let handle: String }
    /// Registers the payee with Peer and returns the two unsigned calls.
    /// `units` is Base USDC's six-decimal units.
    func prepare(units: UInt64, app: String, handle: String) async throws -> Plan {
        try await call("prepare", PrepareAsk(amount: String(units), app: app, handle: handle), as: Plan.self)
    }

    struct Order: Decodable, Equatable {
        let state: String
        let inFlight: Bool
        let withdrawn: Bool
        let total: String
        let filled: String
        let pending: String
        let returned: String
        let canWithdraw: Bool
        let deliveredAt: Double?
        let explain: String
    }
    private struct OrderAsk: Encodable { var rpcUrl = PeerSendEngine.rpcUrl; let depositId: String }
    func order(_ depositId: String) async throws -> Order {
        try await call("order", OrderAsk(depositId: depositId), as: Order.self)
    }

    struct Orders: Decodable, Equatable {
        struct Row: Decodable, Equatable { let depositId: String; let state: String; let total: String; let updatedAt: Double? }
        let orders: [Row]
    }
    private struct OrdersAsk: Encodable { var rpcUrl = PeerSendEngine.rpcUrl; let owner: String }
    func orders(owner: String) async throws -> Orders {
        try await call("orders", OrdersAsk(owner: owner), as: Orders.self)
    }

    /// Cancel: the unsigned withdrawal of what no buyer holds.
    func cancel(_ depositId: String) async throws -> Plan {
        try await call("cancel", OrderAsk(depositId: depositId), as: Plan.self)
    }

    static var declaredHosts: [String] {
        NetworkReach.endpoint(forService: service)?.hosts ?? []
    }
}

extension PeerSendEngine: WKNavigationDelegate {
    nonisolated func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        MainActor.assumeIsolated { stop() }
    }
    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        MainActor.assumeIsolated { pageFailed(error); stop() }
    }
    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        MainActor.assumeIsolated { pageFailed(error); stop() }
    }
}

private final class PeerSendEngineLog: NSObject, WKScriptMessageHandler {
    weak var engine: PeerSendEngine?
    init(engine: PeerSendEngine) { self.engine = engine }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let line = message.body as? String else { return }
        MainActor.assumeIsolated { engine?.pageSaid(line) }
    }
}

/// The page's one door to the network: a declared host, through the funnel.
private final class PeerSendEngineNet: NSObject, WKScriptMessageHandlerWithReply {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        guard let body = message.body as? [String: Any],
              let raw = body["url"] as? String, let url = URL(string: raw) else {
            replyHandler(nil, "malformed request")
            return
        }
        let declared = MainActor.assumeIsolated { PeerSendEngine.declaredHosts + OwnNodeStore.hosts }
        guard PrivacyEngineWire.allows(url, declared: declared) else {
            NSLog("peerEngine| refused | %@", url.host ?? raw)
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
            let service = OwnNodeStore.service(for: url.absoluteString, else: PeerSendEngine.service) ?? PeerSendEngine.service
            guard let (data, http) = await IngestSupport.sendRequest(request, service: service) else {
                replyHandler(nil, "no answer from \(url.host ?? "?")")
                return
            }
            var headers: [String: String] = [:]
            for (key, value) in http.allHeaderFields {
                if let key = key as? String, let value = value as? String { headers[key] = value }
            }
            replyHandler(["status": http.statusCode, "headers": headers, "body64": data.base64EncodedString()], nil)
        }
    }
}

final class PeerSendEngineScheme: NSObject, WKURLSchemeHandler {
    static let shared = PeerSendEngineScheme()

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        let path = task.request.url?.path(percentEncoded: false).trimmingCharacters(in: CharacterSet(charactersIn: "/")) ?? ""
        switch path {
        case "index.html":
            answer(task, 200, Data(PeerSendEngine.page.utf8), type: "text/html")
        case "peer-engine.js":
            guard let url = Bundle.main.url(forResource: "peer-engine", withExtension: "js"),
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
                  "Content-Security-Policy": PeerSendEngine.contentSecurityPolicy,
                  "Cache-Control": "no-store",
              ]) else { return }
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }
}
