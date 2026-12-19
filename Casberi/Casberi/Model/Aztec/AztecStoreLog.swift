import Foundation
import UIKit

/// **WHY THE AZTEC STORE DIES, WRITTEN DOWN (aztec-experience-spec item 7,
/// 2026-12-18).** The engine's SQLite over WebKit's private files fails with
/// `SQLITE_IOERR` on phones, and the page is recycled (`AztecEngine.recycle`);
/// why it dies was never measured. Each failure adds one line here: when,
/// which call, the error, whether the app was in the foreground and how long
/// since it last was, and (from the engine) the page's storage use. A week of
/// lines says which cause to fix. Nothing leaves the phone: read it with
/// `xcrun devicectl device copy from --domain-type appDataContainer
/// --domain-identifier com.casberi.app --source Library/Application\ Support/aztec-store.log`.
@MainActor
enum AztecStoreLog {
    private static let keep = 300
    private static var lastActive = Date()

    static var url: URL? {
        try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                     appropriateFor: nil, create: true)
            .appendingPathComponent("aztec-store.log")
    }

    private static var watching: NSObjectProtocol?

    /// Counts "since active" from each time the app comes forward; started
    /// with the engine, once.
    static func watch() {
        guard watching == nil else { return }
        watching = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { lastActive = Date() }
        }
    }

    static func failed(call: String, _ message: String) {
        let state = UIApplication.shared.applicationState
        let where_ = state == .active ? "foreground" : state == .background ? "background" : "inactive"
        add("fail \(call) | \(where_) | \(Int(Date().timeIntervalSince(lastActive)))s since active | \(message.prefix(160))")
    }

    /// The engine's own line: the page's storage use when the store broke.
    static func storage(_ detail: String) { add("storage \(detail.prefix(200))") }

    private static func add(_ line: String) {
        guard let url else { return }
        let stamp = ISO8601DateFormatter().string(from: Date())
        var lines = ((try? String(contentsOf: url, encoding: .utf8)) ?? "")
            .split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        lines.append("\(stamp) \(line)")
        if lines.count > keep { lines.removeFirst(lines.count - keep) }
        try? (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        NSLog("aztecEngine| storeLog | %@", line)
    }
}
