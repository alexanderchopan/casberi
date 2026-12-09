import Foundation

/// **THE CURVE UNDER PRIVATE MONEY (user, 2026-12-09: "risks is where it is
/// supposed to go. that's why we have it").** The Ethereum Foundation says
/// BN254 is unsafe now, against classical attackers too (2026-12-06). Aztec,
/// Railgun and Privacy Pools prove on it (checked in the bundled engines,
/// `docs/pq-inventory.md`). Risks names the places you hold money in, opens
/// the Foundation's post, and counts it among what you have not seen until
/// you mark it seen. It tells nobody to move money: the post does not say
/// the pools can be drained, and leaving a pool links the money back to an
/// address (the 2026-12-06 ruling: each app's own guidance decides).
///
/// Tacit is not named: its own chain proves on the Pasta curves, and only
/// its pool on Ethereum is BN254, which its flows here are not traced to.
///
/// Pure: the caller hands it the places and what each holds.
/// `curve-warning-selftest.sh`.
enum CurveWarning {
    /// One id, so `ThreatsSeen` keeps it with the findings.
    static let id = UUID(uuidString: "B2540000-2026-1206-0000-000000000254")!
    static let post = URL(string: "https://blog.ethereum.org/2026/12/06/bn254-security-warning")!
    /// Home's place ids (`FeedScreen.homePoolsPlace` and its siblings).
    static let covered: [String] = ["aztec", "railgun", "pools"]

    /// The covered places that hold money, in the order given. A place
    /// still reading (nil) counts: what it holds is not known to be nothing.
    static func places(_ held: [(id: String, name: String, usd: Double?)]) -> [String] {
        held.filter { covered.contains($0.id) && ($0.usd.map { $0 > 0 } ?? true) }.map(\.name)
    }

    /// 1 while it applies and has not been seen, else 0.
    static func unseen(places: [String], seen: Bool) -> Int {
        !places.isEmpty && !seen ? 1 : 0
    }

    /// The row's name: the places, joined as the reader's language joins a list.
    static func name(_ places: [String]) -> String {
        ListFormatter.localizedString(byJoining: places)
    }
}
