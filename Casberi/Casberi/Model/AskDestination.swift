import Foundation

/// What the composer calls the device that answers (prd §543).
enum AskDestination {

    /// THE DEVICE NAMES ITSELF — never a hardcoded "iPhone".
    ///
    /// A line reading "iPhone" on an iPad is a claim about where the answer
    /// runs, made on the one line whose whole job is to say where the answer
    /// runs. Pure over the two platform facts so a harness can hold all three
    /// cases.
    static func deviceLabel(isMac: Bool, isPad: Bool) -> String {
        if isMac { return String(localized: "Mac") }
        return isPad ? String(localized: "iPad") : String(localized: "iPhone")
    }
}
