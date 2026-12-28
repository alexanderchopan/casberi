import Foundation

/// The addresses paid from a private balance, each with the day it was last
/// paid, so a send can tell someone you have paid from a stranger who looks
/// like them.
///
/// The Activity row of a private send names its recipient by a name or a
/// tail, and a lookalike has the same tail: only the whole address tells them
/// apart. Kept on this phone alone, never synced, and gone with Delete things.
/// A payment made before this list existed is not in it, so one more "First
/// send" can show: saying too much, never too little.
enum PrivatePaid {
    private static let key = "private.paidAddresses.v1"

    static func record(_ address: String, at day: Date = .now) {
        let to = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !DemoMode.isActive, PrivateMoney.isAddress(to) else { return }
        var paid = all()
        paid[to] = day
        guard let data = try? JSONEncoder().encode(paid) else { return }
        DefaultsWrite.set(data, forKey: key)
    }

    static func all() -> [String: Date] {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([String: Date].self, from: $0) } ?? [:]
    }

    static func forget() { DefaultsWrite.remove(key) }
}
