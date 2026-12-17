import Foundation

/// **A MOVE LANDS IN THE POCKETS (owner, 2026-12-17: "show it land").**
/// Your own move into a private place finishes in one of four engines, and
/// Privacy Pools' only once it is vetted, hours later. Move's pockets see
/// the result whatever the engine: Private grew and Public shrank by about
/// the same amount since Move last showed them. That plays once: the two
/// totals roll to their new figures and Private says what came in.
///
/// Money paid to you (Public grows alone), a price moving both, or a send
/// out of Private never matches: only a move between the two does.
enum PocketMove {
    struct Figures: Equatable {
        var publicUSD: Double
        var privateUSD: Double
    }

    /// The least that plays: under a dollar is a price wobbling.
    static let least = 1.0
    /// How far the two sides may differ (fees, prices) and still be one move.
    static let slack = 0.25

    /// What moved from Public into Private between two readings, or nil.
    static func moved(from old: Figures, to new: Figures) -> Double? {
        let rise = new.privateUSD - old.privateUSD
        let fall = old.publicUSD - new.publicUSD
        guard rise >= least, fall >= least else { return nil }
        guard abs(rise - fall) <= slack * max(rise, fall) else { return nil }
        return rise
    }
}
