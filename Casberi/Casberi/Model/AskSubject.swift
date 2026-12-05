import Foundation

/// WHAT THE DESTINATION YOU PICKED CAN ACTUALLY SEE (prd §577, 2026-09-02).
///
/// The ask surface turns blue and gives the chosen destination a 176pt face;
/// under it there is room for one reading. This decides what that reading is,
/// and it exists as its own Foundation-only type for one reason: **every
/// candidate for that slot is a claim about somebody else's system, and the
/// wrong claim there is the §83 fake status on the screen where believing it
/// costs money.**
///
/// The watched wallets' combined value is **not available to any agent**,
/// and the type says so by having no case for it: an agent is handed the
/// numbered candidates (`OnDeviceModel.numberedCandidates`), so the live match
/// count is the true statement about what that destination will read.
///
/// ## WHY THE CAPTION IS PART OF THE READING
///
/// A bare "3" under an agent's face is unreadable, and a figure whose caption is
/// written at the call site is a figure whose caption drifts away from it. The
/// two travel together or neither is trustworthy.
enum AskSubject {

    /// What a destination reads from before it answers.
    enum Ground: Equatable {
        /// The things you saved — the numbered candidates this destination is
        /// handed. The device and every model-behind-a-key.
        case corpus
        /// A local search over the corpus. Find.
        case search
    }

    /// Every agent reads the things handed to it; nothing answers from an
    /// account of its own since Bankr left the catalogue (2026-12-05).
    static func ground(forAgent raw: String?) -> Ground {
        _ = raw
        return .corpus
    }

    // MARK: - The reading

    /// A figure and the words that make it readable. Never one without the
    /// other.
    struct Reading: Equatable {
        let figure: String
        let caption: String
    }

    /// The corpus reading — what the live search has matched so far.
    ///
    /// **Nil under one match, and nil while the read is still out.** A `0` at
    /// the crown rung is a verdict on your typing delivered in the largest type
    /// the app owns, and a count still in flight is honestly absent rather than
    /// stale — so the two silences read the same and neither is a claim.
    /// (`draftCrown`'s own 2026-09-02 rule, carried here whole.)
    static func corpus(matches: Int?) -> Reading? {
        guard let matches, matches > 0 else { return nil }
        return Reading(figure: "\(matches)",
                       caption: String(localized: "match so far"))
    }

    /// The invitation, per ground.
    static func invitation(ground: Ground) -> String {
        switch ground {
        case .corpus: return String(localized: "Ask or search")
        // Find alone (prd §1047: the ask is deleted) says so (prd §1386).
        case .search: return String(localized: "Search")
        }
    }
}
