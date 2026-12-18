import Foundation
import Observation

/// The spotted subscriptions you said are not one (owner, 2026-12-18): Home's
/// Needs you never asks about them again. Keys are `Subscriptions.key`'s, on
/// this phone only.
@MainActor @Observable
final class SubscriptionAsks {
    static let shared = SubscriptionAsks()
    /// The most Home asks about at once, dearest first.
    static let shown = 2
    private static let defaultsKey = "subscriptions.declined.v1"

    private(set) var declined: Set<String>

    private init() {
        let data = UserDefaults.standard.data(forKey: Self.defaultsKey)
        declined = data.flatMap { try? JSONDecoder().decode(Set<String>.self, from: $0) } ?? []
    }

    func decline(_ key: String) {
        guard declined.insert(key).inserted else { return }
        if let data = try? JSONEncoder().encode(declined) {
            DefaultsWrite.set(data, forKey: Self.defaultsKey)
        }
    }
}
