import Foundation

/// **ONE FAILURE, THREE PARTS (2026-12-08, the best-wallet spec).** A move
/// that failed says what happened, then whether money moved. Privacy Pools'
/// relayer refusals were the model (`RelayerRefusal`) and Railgun's twelve
/// sentences followed it by hand; Aztec, Tacit, Earn and Move's own sends
/// said only what happened ("Tacit could not be read", "Couldn't finish"),
/// and left you to guess whether to try again.
///
/// The steps already know the one fact that decides it: whether the send
/// was handed to a network (`PrivateSendSteps.Run.reachedNetwork`, marked
/// before the hand-off in every flow). Before that, nothing was sent. After
/// it, a failure cannot know, and says so: check before sending again.
/// A caller that does know (your account's sends follow a refusal until the
/// chain shows nothing moved) says so with `.nothing`.
enum MoveFailure {
    enum Moved { case nothing, maybe }

    /// English markers: a reason that already says it is left as written.
    /// A backstop only; a flow whose every sentence says it passes
    /// `complete` (`PrivateSendSteps.fail`), which no language can miss.
    static let markers = ["nothing was sent", "nothing sent", "nothing was signed", "nothing was swapped", "nothing moved",
                          "nothing left", "did not move", "not sent", "not swapped",
                          "check activity", "check transactions", "may have gone through", "on its way"]

    static func says(_ reason: String) -> Bool {
        let low = reason.lowercased()
        return markers.contains { low.contains($0) }
    }

    /// Stands where one of `unsure`'s sentences takes a reason or a name.
    private static let gap = "\u{1}"
    /// The app's sentences for a send that may have gone, as this phone says
    /// them: matched in its own language, which the English markers miss.
    private static var unsure: [String] {
        [String(localized: "\(gap). It may have gone: check Transactions first."),
         String(localized: "Can't tell if it landed · check Transactions first"),
         String(localized: "Broadcaster didn't confirm. Check your Railgun balance before resending."),
         String(localized: "Not in a block after 4 minutes. Check your Railgun balance first."),
         String(localized: "Not landed after 30 minutes. Check Transactions first"),
         String(localized: "An earlier send is still on its way. Wait for your balance."),
         String(localized: "Ethereum would refuse it. It may be on its way already: wait for your balance."),
         String(localized: "Ethereum would refuse it (\(gap)). It may be on its way already: wait for your balance.")]
    }

    /// Whether a failure's own words say it may have gone: such a send is
    /// never headed "Not sent", nor followed by "Try again".
    static func mayHaveGone(_ reason: String) -> Bool {
        unsure.contains { sentence in
            sentence.components(separatedBy: gap).allSatisfy { $0.isEmpty || reason.contains($0) }
        }
    }

    /// The reason without its closing stop, so the join never doubles it.
    static func trimmed(_ reason: String) -> String {
        var out = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        while let last = out.last, ".。".contains(last) { out.removeLast() }
        return out
    }

    /// `next` is the one step to take (best-wallet spec 5), said after
    /// "Nothing was sent". After the hand-off the step is always to check
    /// Transactions first, so `next` is not said there.
    static func words(_ reason: String, moved: Moved, swap: Bool = false, next: String? = nil) -> String {
        let what = trimmed(reason)
        guard !what.isEmpty, !says(what) else { return reason }
        switch moved {
        case .nothing:
            if let next = next.map(trimmed), !next.isEmpty {
                return swap ? String(localized: "\(what). Nothing was swapped. \(next).")
                    : String(localized: "\(what). Nothing was sent. \(next).")
            }
            return swap ? String(localized: "\(what). Nothing was swapped.") : String(localized: "\(what). Nothing was sent.")
        case .maybe:
            return String(localized: "\(what). It may have gone: check Transactions first.")
        }
    }

    /// What a run that failed says: nothing was sent until a network had it.
    static func words(_ reason: String, reachedNetwork: Bool, nothingMoved: Bool, swap: Bool, next: String? = nil) -> String {
        words(reason, moved: nothingMoved || !reachedNetwork ? .nothing : .maybe, swap: swap, next: next)
    }
}
