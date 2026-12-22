import Foundation
import Observation

/// What `HomeAskLaterRule` keeps, and whether iCloud is signed out here.
@MainActor @Observable
final class HomeAskLater {
    static let shared = HomeAskLater()
    private static let key = "home.asks.later.v1"

    private(set) var kept: [String: HomeAskLaterRule.Kept]
    /// No iCloud on this phone, so your account's key is on it alone. Read as
    /// Home stands, never in a body.
    private(set) var signedOut = false

    private init() {
        kept = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([String: HomeAskLaterRule.Kept].self, from: $0) } ?? [:]
    }

    func later(_ id: String, words: String) {
        kept[id] = .init(at: .now, words: words)
        save()
    }

    /// What was put off ended by itself: the next time it is asked, it shows.
    func forget(_ ids: [String]) {
        guard ids.contains(where: { kept[$0] != nil }) else { return }
        ids.forEach { kept[$0] = nil }
        save()
    }

    func readICloud() {
        let out = !DemoMode.isActive && !PrivateRootKey.iCloudSignedIn
        if out != signedOut { signedOut = out }
    }

    private func save() {
        kept = HomeAskLaterRule.trimmed(kept)
        if let data = try? JSONEncoder().encode(kept) { DefaultsWrite.set(data, forKey: Self.key) }
    }
}
