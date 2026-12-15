import Foundation

/// **A DEPOSIT ARRIVES ON ITS OWN (prd §1700ac, user, 2026-11-10: "how will i
/// know when it arrives?").** A move into Aztec waits for Aztec to carry its
/// message (minutes), then has to be claimed, proved on this iPhone. The claim
/// ran only while Move's Aztec sentence stood, so a deposit you walked away
/// from sat unclaimed until you came back to that sentence, and nothing said
/// it was on its way. Now:
///   - Holdings › Private draws one grey row per deposit Aztec has not handed
///     over (`AztecAccountStore.arriving`): a state, nobody waiting on you, so
///     never amber and never in Needs you (§1713 item 5's rule for Railgun's
///     unlisted money; Needs you keeps what ends in a step of yours, as an
///     exit's Finish does);
///   - the claim runs wherever the account is looked at — the Wallet's open
///     (`AztecAccountStore.warm`), that row, Move's sentence — through
///     `settle()` here, one pass at a time whoever asks;
///   - a claimed deposit lands one Activity row (`ShieldBridge.settle`).
@MainActor
enum AztecArrivals {
    /// A claim proves for seconds: a second asker joins nothing and leaves.
    private static var settling = false

    /// Whether anything this phone sent into Aztec is still unclaimed.
    static var waiting: Bool {
        let s = AztecAccountStore.shared.snapshot
        return (s.gas ?? []).contains { !$0.claimed } || (s.shield ?? []).contains { !$0.claimed }
            || (s.underway ?? []).contains { Date().timeIntervalSince($0.at) < AztecUnderway.fresh }
    }

    /// Moves written down and not found yet, however old.
    private static var hasUnderway: Bool { !(AztecAccountStore.shared.snapshot.underway ?? []).isEmpty }

    /// Claims what Aztec has carried, gas first (a claim pays from gas).
    /// Only where there is a prover, never in the demo.
    static func settle() async {
        guard AztecProver.isAvailable, !DemoMode.isActive, waiting || hasUnderway, !settling else { return }
        settling = true
        defer { settling = false }
        // A move whose receipt was never read is found first (`AztecUnderway`).
        await AztecUnderway.find()
        await AztecGas.settle()
        await ShieldBridge.settle()
    }

    /// **CLAIMED THE MOMENT AZTEC HAS IT (prd §2023, user, 2026-11-29: "i did
    /// a transaction sending usdc to aztec and it took 60 seconds total. any
    /// way we can speed that up?").** The claim was asked only every 30 s
    /// (Move's sentence, the arriving row) or when the Wallet opened, so a
    /// deposit whose message Aztec had carried waited up to half a minute
    /// for its claim to start. A deposit just landed on Ethereum is now
    /// FOLLOWED: Aztec is asked every `followSeconds` whether its message is
    /// there (one node call), and the claim starts on the first yes. Ten
    /// minutes at most; the 30 s loops and the Wallet's open carry on after.
    static let followSeconds: Double = 3
    private static var following = false

    static func follow() {
        guard !following, AztecProver.isAvailable, !DemoMode.isActive else { return }
        following = true
        Task { @MainActor in
            defer { following = false }
            let until = Date().addingTimeInterval(600)
            while waiting, Date() < until, !Task.isCancelled {
                let asked = Date()
                await settle()
                guard waiting else { break }
                // A pass that ran long tried a claim (a proof) and it did not
                // land: back to the old half minute, never a proof every 3 s.
                let tried = Date().timeIntervalSince(asked) > 10
                try? await Task.sleep(for: .seconds(tried ? 30 : followSeconds))
            }
        }
    }

    /// **READY TO FINISH, SAID (prd §1963).** About an hour after a send out
    /// of Aztec, Aztec's proof reaches Ethereum and Needs you offers Finish;
    /// nothing said so. Each exit is told once, when it first reads ready.
    static func tellReadyExits() async {
        guard !DemoMode.isActive else { return }
        let key = "aztec.exits.toldReady"
        var told = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
        for exit in AztecAccountStore.shared.pendingExits where !told.contains(exit.transaction) {
            guard case .ready = await ShieldBridge.state(of: exit) else { continue }
            told.insert(exit.transaction)
            UserDefaults.standard.set(Array(told), forKey: key)
            let body = String(localized: "Claim on Ethereum: \(AztecAccountStore.figure(exit)) to \(AddressTail.short(exit.recipient))")
            await Notifications.outcome(.readyToFinish, id: "aztec:exit:" + exit.transaction, place: "Aztec",
                                        body: body, mark: "Aztec", awayOnly: true)
        }
    }
}
