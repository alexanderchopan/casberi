import LocalAuthentication
import SwiftData
import SwiftUI

/// **ROUND-UPS INTO PRIVACY POOLS, WHEN YOU SAY SO.** The move rides the next
/// send on Base; with none sent it waited for as long as you did, and nothing
/// on its page could start it. The same move, simulated the same way, under
/// one Face ID (`MoveRun.moveRoundUps`).
@MainActor
enum RoundUpsMoveNow {
    /// Enough is set aside, and none of it is already on its way.
    static var offered: Bool {
        guard !YourAccountDemo.isOn, !DemoMode.isActive, RoundUps.setting.on, PrivateMove.available,
              YourAccountKey.address != nil, RoundUpsFirstMove.shared.crossing == nil, !RoundUpsPot.moving else { return false }
        return RoundUpsPot.due(pot: RoundUpsPot.pot, moveAt: RoundUpsPot.shownTarget)
    }

    static func run(_ chrome: ShellChrome, context: ModelContext?) {
        guard offered, let account = YourAccountKey.address else { return }
        let unlock = YourAccountKey.unlockAhead(reason: String(localized: "Move Round-ups to Privacy Pools"))
        // Held from the tap: a payment made meanwhile starts no second move.
        RoundUpsPot.moving = true
        Task {
            // Turned down, nothing is read or proved.
            if let unlock, !(await unlock.passed()) {
                stop(unlock)
                chrome.flash(String(localized: "Not sent"), tone: .failure)
                return
            }
            chrome.flash(String(localized: "Moving to Privacy Pools…"), seconds: 4)
            if let why = await waits() {
                RoundUpsPot.stayed = why.kept
                stop(unlock)
                chrome.flash(why.words, tone: .failure, seconds: 5)
                return
            }
            switch await MoveRun.moveRoundUps(account: account, unlock: unlock, crossing: "0", context: context).value {
            case .went(let seen):
                chrome.flash(seen ? String(localized: "Round-ups is in Privacy Pools") : String(localized: "Sent, not yet seen"),
                             tone: seen ? .success : .neutral)
            case .crossing:
                chrome.flash(String(localized: "Going to Ethereum. Then one Face ID moves it private."), seconds: 5)
            case .stayed(let words):
                chrome.flash(words, tone: .failure, seconds: 5)
            case .dryRun:
                break
            }
            if let account = YourAccountKey.address { await LendMove.holdings.read(account: account) }
            chrome.refreshRooms()
        }
    }

    private static func stop(_ unlock: FaceIDAhead<LAContext>?) {
        RoundUpsPot.moving = false
        unlock?.context.invalidate()
    }

    /// What the pool asks, read before anything is written: nothing moves on
    /// a guess. Why it waits, and the part the page keeps as its last try.
    private static func waits() async -> (words: String, kept: String?)? {
        if RoundUpsFirstMove.minimum == nil { await PrivateMoneyStore.shared.readYield(force: true, including: .ethereum) }
        guard let at = RoundUpsPot.moveAt(poolMinimum: RoundUpsFirstMove.minimum) else {
            // Its first move, and Ethereum's fee is too much of it to go.
            let dear = PrivateMoneyStore.shared.roundUpsMinimum != nil
                && RoundUpsFirstMove.shared.unregistered.contains(YourAccountKey.address?.lowercased() ?? "")
            let words = dear ? String(localized: "Ethereum's fee is too high right now")
                : String(localized: "\("Privacy Pools") did not answer")
            return (words, words)
        }
        guard !RoundUpsPot.due(pot: RoundUpsPot.pot, moveAt: at) else { return nil }
        // A first move needs a little more than $10: the page's own sentence,
        // now that the figure is known.
        let words = RoundUpsPot.pageWords(have: RoundUpsPot.dollars(RoundUpsPot.pot), target: RoundUpsPot.dollars(at),
                                          targetWords: RoundUpsPot.targetWords, stayed: nil,
                                          masked: BalancePrivacy.shared.withheld) { AppleWalletRoom.money($0, "USD") }
        return (words, nil)
    }
}
