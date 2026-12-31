import Foundation
import Observation

/// **PRIVACY POOLS POINTS.** 0xBow gives points for money held in its pools:
/// a point a dollar a day, times an early-rate multiplier. The figure is
/// 0xBow's own (the SDK's `computePoints`, in the engine's `points`), worked
/// out on this phone from your notes and the ASP's published epochs, which
/// are the same for everyone, so no request says what you hold.
///
/// It is an estimate: 0xBow says points can't be claimed yet and may be
/// recalculated, so the words say "About" and nothing offers a claim. A spent
/// note whose spend time the engine can't tell counts nothing, so the figure
/// is never above 0xBow's own (`tools/privacy-pools-engine/src/points.js`).
///
/// Read with the notes (`PrivateWatch.findNotes`), one answer per account,
/// summed. Never kept: a launch reads them again.
@MainActor @Observable
final class PoolPoints {
    static let shared = PoolPoints()

    struct Reading: Equatable {
        /// Whole points, claimable, under review and since the last epoch.
        let total: Double
        /// What it grows by a day at today's holdings.
        let perDay: Double
        /// The highest early-rate multiplier among notes still earning
        /// (60000 = 6×); nil at 1×.
        let earlyMax: Int?
    }

    private(set) var byAccount: [String: Reading] = [:]

    func record(_ answer: PrivacyEngineWire.Points, root: String?) {
        let account = root ?? PrivateRoot.legacy
        guard answer.status == "ok", let total = answer.total.flatMap(Self.points) else {
            #if DEBUG
            NSLog("poolPoints| %@ | unavailable | %@", account, answer.reason ?? "-")
            #endif
            return
        }
        byAccount[account] = Reading(total: total, perDay: answer.perDay.flatMap(Self.points) ?? 0, earlyMax: answer.earlyRate?.max)
        #if DEBUG
        NSLog("poolPoints| %@ | %.0f points | %.0f a day", account, total, byAccount[account]?.perDay ?? 0)
        #endif
    }

    /// Your points across every account, nil before any answer or at none.
    var total: Double? {
        #if DEBUG
        // `-poolPoints 18420`: a reading, so the line shows on a simulator.
        if let raw = UserDefaults.standard.string(forKey: "poolPoints"), let v = Double(raw) { return v }
        #endif
        if DemoMode.isActive { return 18_420 }
        let sum = byAccount.values.map(\.total).reduce(0, +)
        return byAccount.isEmpty || sum <= 0 ? nil : sum
    }

    /// "About 18,420 points", "Under 1 point"; nil with none.
    var words: String? { total.map(Self.words) }

    static func words(_ total: Double) -> String {
        guard total >= 1 else { return String(localized: "Under 1 point") }
        let whole = Int(total.rounded(.down))
        return whole == 1 ? String(localized: "About 1 point") : String(localized: "About \(whole.formatted()) points")
    }

    /// Points-wei (18 decimals, a decimal string) in whole points.
    static func points(_ wei: String) -> Double? {
        guard let v = Double(wei) else { return nil }
        return v / 1e18
    }
}
