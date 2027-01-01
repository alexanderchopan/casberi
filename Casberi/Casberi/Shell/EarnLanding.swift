import SwiftUI

/// **A DEPOSIT GOES INTO EARN.** A deposit ends behind its page, so you are on
/// Home when it does: the bar that said it goes into the Earn key, which goes
/// down under it and comes back. It went into the month's row, which says what
/// you spent, and a deposit spends nothing.
///
/// Opened after that, Earn shows the row you paid into at what it held before.
/// Then the row gives and its figure rolls to what it holds now. Nothing here
/// is made up: the figure it rolls to is the reading's own, and a row whose
/// reading has not risen yet says what it says and waits.
@MainActor @Observable
final class EarnLanding {
    static let shared = EarnLanding()

    /// What a row held before a deposit, in dollars, and what went in.
    private struct Paid { let before: Double, added: Double }
    /// By the row's id in Earn's table, until the table has shown it land.
    private var paid: [String: Paid] = [:]
    /// The row giving now.
    private(set) var gives: String?
    /// The Earn key is down under the bar.
    private(set) var keyDown = false
    /// When the last deposit landed: the bar asks which row is its own.
    @ObservationIgnored private var landedAt: Date?

    private init() {}

    /// A deposit went in. `before` is what its row held, in dollars.
    func paid(into row: String, before: Double, added: Double) {
        guard added > 0 else { return }
        // Two before you looked are one rise, from the first.
        let first = paid[row]
        paid[row] = Paid(before: first?.before ?? before, added: (first?.added ?? 0) + added)
        landedAt = .now
    }

    /// Money came out of the row: what it held before says nothing now.
    func left(_ row: String) { paid[row] = nil }

    /// Whether the move that began then was a deposit that landed.
    func took(since started: Date) -> Bool { landedAt.map { $0 >= started } ?? false }

    /// What the row goes on saying until it has been seen to rise; nil where
    /// it has nothing to show. Most of the deposit has to be in the reading,
    /// or a price that moved a few cents would pass for it.
    func before(_ row: String, now usd: Double?) -> Double? {
        guard let one = paid[row], let usd, usd >= one.before + one.added / 2 else { return nil }
        return one.before
    }

    /// The rows stand and have risen: each gives, and its figure rolls.
    func land(_ rows: [String], still: Bool) async {
        if still {
            withAnimation(DS.Motion.swap) { for row in rows { paid[row] = nil } }
            return
        }
        for row in rows where paid[row] != nil {
            DSHaptic.card()
            withAnimation(DS.Motion.press) { gives = row }
            try? await Task.sleep(for: .seconds(DS.Motion.giveHold))
            withAnimation(DS.Motion.stamp) {
                gives = nil
                paid[row] = nil
            }
        }
    }

    /// The bar has reached the key.
    func pressKey() {
        DSHaptic.key()
        withAnimation(DS.Motion.press) { keyDown = true }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(DS.Motion.giveHold))
            withAnimation(DS.Motion.stamp) { keyDown = false }
        }
    }

    /// The Earn key's place on the screen (`PageRow`).
    nonisolated static let key = "homeKey.earn"
}
