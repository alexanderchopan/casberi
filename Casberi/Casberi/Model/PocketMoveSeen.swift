import Foundation

/// What Move's pockets last showed, so a move between them plays once
/// (`PocketMove`). Kept on this phone only.
@MainActor
enum PocketMoveSeen {
    private static let key = "pocketMove.seen.v1"

    /// The pockets as last shown and what moved since, or nil; either way
    /// `now` becomes what was shown.
    static func take(_ now: PocketMove.Figures) -> (from: PocketMove.Figures, usd: Double)? {
        var before = UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([Double].self, from: $0) }
        #if DEBUG
        // `-pocketMoveSample <usd>`: Move's next pockets play that much
        // moving from Public into Private, once a launch.
        if !sampled, let usd = Double(UserDefaults.standard.string(forKey: "pocketMoveSample") ?? "") {
            sampled = true
            before = [now.publicUSD + usd, now.privateUSD - usd]
            NSLog("pocketMove: sample %.2f", usd)
        }
        #endif
        if let data = try? JSONEncoder().encode([now.publicUSD, now.privateUSD]) { DefaultsWrite.set(data, forKey: key) }
        guard let before, before.count == 2 else { return nil }
        let old = PocketMove.Figures(publicUSD: before[0], privateUSD: before[1])
        return PocketMove.moved(from: old, to: now).map { (old, $0) }
    }

    #if DEBUG
    private static var sampled = false
    #endif
}
