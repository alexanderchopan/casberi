import Foundation
import Observation

/// The savings goal, kept on this phone (prd §1667): read once, written
/// through `DefaultsWrite`, never synced. The demo shows its own goal when
/// none is set, so the row is never an empty promise there (§1618).
@MainActor
@Observable
final class SavingsGoalStore {
    static let shared = SavingsGoalStore()

    private(set) var goal: SavingsGoal.Goal?

    private init() {
        goal = SavingsGoal.decode(UserDefaults.standard.data(forKey: SavingsGoal.key))
        #if DEBUG
        // `-savingsGoal "<dollars>[|<days>]"|clear`: set or clear the goal at
        // launch, so the row can be looked at on a simulator (NSLogs
        // `savingsGoal:`).
        if let arg = UserDefaults.standard.string(forKey: "savingsGoal") {
            if arg == "clear" {
                set(nil)
            } else {
                let parts = arg.split(separator: "|").map(String.init)
                if let dollars = parts.first.flatMap(SavingsGoal.dollars(typed:)) {
                    let by = parts.dropFirst().first.flatMap(Double.init).map { Date().addingTimeInterval($0 * 86_400) }
                    set(.init(dollars: dollars, by: by))
                }
            }
            NSLog("savingsGoal: %@", goal.map { "\($0.dollars) by \($0.by.map { "\($0)" } ?? "none")" } ?? "none")
        }
        #endif
    }

    /// What the row draws: yours, else the demo's.
    var shown: SavingsGoal.Goal? {
        goal ?? (YourAccountDemo.isOn ? .init(dollars: 500, by: Date().addingTimeInterval(56 * 86_400)) : nil)
    }

    func set(_ goal: SavingsGoal.Goal?) {
        self.goal = goal
        if let goal, let data = SavingsGoal.encode(goal) {
            DefaultsWrite.set(data, forKey: SavingsGoal.key)
        } else {
            DefaultsWrite.remove(SavingsGoal.key)
        }
    }
}

extension SavingsGoal {
    /// What the goal counts now (prd §1700f item 10): both private balances,
    /// 0xBow's approved notes and your Aztec account's private tokens, in
    /// dollars at the last prices read.
    @MainActor
    static func savedNow() -> Double {
        let pools = PrivateMoneyStore.shared
        let held = pools.rows.filter { $0.kind == .held }
            .compactMap { PrivateMoney.rowUSD($0, prices: pools.shownPrices) }.reduce(0, +)
        let aztec = AztecAccountStore.shared
        let onAztec = aztec.isShown
            ? aztec.privateHeld.compactMap { aztec.usd($0, units: $0.privateUnits) }.reduce(0, +) : 0
        return held + onAztec
    }
    /// What a week has to put away to reach the goal by its day: "about $14
    /// a week". Nil with nothing left to save, or a day under a week off.
    static func weekly(goal: Double, saved: Double, by: Date, now: Date) -> String? {
        let left = goal - saved
        let weeks = by.timeIntervalSince(now) / (7 * 24 * 3600)
        guard left > 0, weeks >= 1 else { return nil }
        return String(localized: "about \(WalletValue.money((left / weeks).rounded(.up))) a week")
    }
}
