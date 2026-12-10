import Foundation

/// **YOUR OWN SEND MOVES HOME'S FIGURE AT ONCE (user, 2026-12-09: "send
/// yes").** A send that landed left Home on the old balance until the
/// reader caught up, half a minute to several: you had just paid $20 and the
/// figure still counted it. Home drops by what the receipt says left (the
/// amount and the fee) straight away, with one grey line, "After your send
/// of $20 · checking", until a read shows the drop.
///
/// **THE READ WINS.** The drop is a guess between two readings, never a
/// second ledger: a read that fell by at least half the send ends it, and so
/// does the second re-read (`WalletIngest.afterOwnMove`, 150 s) whatever it
/// says. Nothing here is stored past the launch.
///
/// Pure: `own-send-pending-selftest.sh`.
enum OwnSendPending {
    struct Note: Equatable {
        /// What left: the amount and the fee, in dollars.
        let usd: Double
        /// Home's balance as last read before the send, when one was.
        let before: Double?
        let at: Date
        /// Nothing left for somebody else: only a swap's or a sweep's fee.
        var feeOnly = false
    }

    /// The second re-read after your own move: past it the read stands alone.
    static let window: TimeInterval = 150

    /// Under a dollar Home's whole-dollar figure would not move.
    static func worthNoting(_ usd: Double) -> Bool { usd.isFinite && usd >= 1 }

    /// The read has caught up, or its time is over.
    static func settled(read: Double, note: Note, now: Date) -> Bool {
        if now.timeIntervalSince(note.at) >= window { return true }
        if let before = note.before, read <= before - note.usd / 2 { return true }
        return false
    }

    /// Home's figure while the send is being checked; nil once the read stands.
    static func shown(read: Double, note: Note, now: Date) -> Double? {
        settled(read: read, note: note, now: now) ? nil : max(0, read - note.usd)
    }
}
