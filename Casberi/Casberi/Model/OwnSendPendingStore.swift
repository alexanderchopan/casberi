import Foundation
import Observation

/// The one send Home is still checking (`OwnSendPending`). Move notes it as
/// it lands; Home's own publish hands each balance it reads, which ends the
/// note once the read shows the drop. Held for the launch only.
@MainActor @Observable
final class OwnSendPendingStore {
    static let shared = OwnSendPendingStore()

    private(set) var note: OwnSendPending.Note?
    @ObservationIgnored private var lastRead: Double?

    /// Home's balance as last read, for Move to hold at the tap: the
    /// figure the send is measured from (improve spec 2026-12-10, item 6).
    /// Taken at landing, a read that already showed the drop was the
    /// "before", and the send came off twice.
    var balanceAtTap: Double? { lastRead }

    /// A send from your account landed, `usd` out (amount and fee).
    /// `feeOnly`: a swap or a sweep, whose only cost to Home is its fee.
    /// `before`: Home's balance at the tap (`balanceAtTap`).
    func sent(usd: Double, feeOnly: Bool = false, before: Double?) {
        guard OwnSendPending.worthNoting(usd) else { return }
        // A second send while the first is checked: both are out.
        let standing = note.flatMap { n in OwnSendPending.settled(read: lastRead ?? .infinity, note: n, now: .now) ? nil : n }
        let made = OwnSendPending.Note(usd: usd + (standing?.usd ?? 0), before: standing?.before ?? before, at: .now,
                                       feeOnly: feeOnly && (standing?.feeOnly ?? true))
        // A read since the tap may already show it: then it stands alone.
        if let lastRead, OwnSendPending.settled(read: lastRead, note: made, now: .now) {
            NSLog("[Casberi] ownSend: the read already shows $%.2f out", usd)
            return
        }
        note = made
        NSLog("[Casberi] ownSend: checking, $%.2f out", usd)
        endAtWindow(made)
    }

    /// The line ends at its window by the clock, not only when Home next
    /// draws (a still Home kept "checking" past its 150 s).
    private func endAtWindow(_ made: OwnSendPending.Note) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(OwnSendPending.window))
            guard note == made else { return }
            note = nil
            NSLog("[Casberi] ownSend: window over, the read stands")
        }
    }

    /// Home read its balance (the read's own figure, nothing taken off).
    func read(total: Double) {
        lastRead = total
        if let note, OwnSendPending.settled(read: total, note: note, now: .now) {
            self.note = nil
            NSLog("[Casberi] ownSend: the read stands")
        }
    }

    private init() {
        #if DEBUG
        // `-ownSendSample <dollars>`: Home's figure and line over that send,
        // for the window's 150 s.
        let sample = UserDefaults.standard.double(forKey: "ownSendSample")
        if sample > 0 {
            let made = OwnSendPending.Note(usd: sample, before: nil, at: .now)
            note = made
            NSLog("[Casberi] ownSendSample: $%.2f", sample)
            endAtWindow(made)
        }
        #endif
    }
}
