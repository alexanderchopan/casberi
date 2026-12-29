import SwiftUI

/// **THE MONTH'S FIGURE WAITS FOR THE BAR THAT SAYS THE MOVE.** A move behind
/// its page is said in one place, the glass bar at the foot, and when it has
/// said how the move ended it goes into the month's row on Home. The row's
/// figure turns as the bar arrives: turned earlier, while the bar still said
/// "Sending", the row told the end before the bar did.
///
/// So the figure the row stood on as the bar came up is kept until the bar
/// has gone, and no longer: a move that fails, or one put away, lets it go at
/// once. Nothing is made up here. What the row says after is the reading's
/// own figure, whenever that lands.
@MainActor @Observable
final class HomeMonthHold {
    static let shared = HomeMonthHold()

    /// What the month had come to as the bar came up; nil while no bar is.
    private(set) var held: Double?

    /// The figure the row says: the reading's, or the one kept under a bar.
    func shown(_ spent: Double) -> Double {
        max(0, (held ?? spent) - (sampleLess ?? 0))
    }

    /// A bar came up: the row stays on what it says now.
    func hold(_ spent: Double) {
        if held == nil { held = spent }
    }

    /// The bar has gone into the row, or will not: the row says the reading.
    func release() {
        guard held != nil else { return }
        held = nil
        if sampleLess != nil { sampleLess = nil }
    }

    /// Only a sample sets it (`-awayReceiptSample`): its move is not a real
    /// one and changes no reading, so the row starts this much under its
    /// figure and turns to the real one as the sample's bar arrives. Declared
    /// outside the DEBUG block so that a change to it is seen by the row.
    private var sampleLess: Double?
    #if DEBUG
    func sample(less: Double) { sampleLess = less }
    #endif
}
