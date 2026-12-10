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

    /// A send from your account landed, `usd` out (amount and fee).
    /// `feeOnly`: a swap or a sweep, whose only cost to Home is its fee.
    func sent(usd: Double, feeOnly: Bool = false) {
        guard OwnSendPending.worthNoting(usd) else { return }
        // A second send while the first is checked: both are out.
        let standing = note.flatMap { n in OwnSendPending.settled(read: lastRead ?? .infinity, note: n, now: .now) ? nil : n }
        note = .init(usd: usd + (standing?.usd ?? 0), before: standing?.before ?? lastRead, at: .now,
                     feeOnly: feeOnly && (standing?.feeOnly ?? true))
        NSLog("[Casberi] ownSend: checking, $%.2f out", usd)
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
            note = .init(usd: sample, before: nil, at: .now)
            NSLog("[Casberi] ownSendSample: $%.2f", sample)
        }
        #endif
    }
}
