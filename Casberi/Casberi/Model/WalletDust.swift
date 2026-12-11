import Foundation

/// **DUST FOLDS (user, 2026-12-09: "yes hide it").** A few cents pushed at
/// your address by someone you never paid is how address poisoning starts,
/// and it stood in Transactions as a row between real payments. Transactions
/// folds those arrivals into one grey row at the end of their day, "3 tiny
/// arrivals · $0.02", which opens them in place: hidden, never deleted.
///
/// What is never dust: anything you sent, anything that stayed yours (a move
/// between your accounts, a swap), anything with no price (nothing says it is
/// small) unless its quantity itself is zero ("0.0000 ETH", which is), and
/// anything from an address you paid or named. A flagged arrival
/// (a lookalike sender, a fake token) stands as its own marked row: the mark
/// is the point, so it is never folded away.
///
/// Pure: the caller hands it the row's facts. `wallet-dust-selftest.sh`.
enum WalletDust {
    /// Under ten cents.
    static let floorUSD = 0.10

    struct Facts {
        var received: Bool?
        var usd: Double?
        var stayed = false
        var flagged = false
        var counterparty: String?
        /// The quantity itself reads as nothing ("0.0000 ETH", steady rows
        /// 2026-12-10): small whether or not anything priced it.
        var zero = false
    }

    static func isDust(_ f: Facts, paidOrNamed: Set<String>) -> Bool {
        guard f.received == true, !f.stayed, !f.flagged else { return false }
        if !f.zero {
            guard let usd = f.usd, usd.isFinite, usd >= 0, usd < floorUSD else { return false }
        }
        if let who = f.counterparty?.lowercased(), paidOrNamed.contains(who) { return false }
        return true
    }

    /// "3 small transactions" / "1 small transaction".
    static func words(count: Int) -> String {
        count == 1 ? String(localized: "1 small transaction") : String(localized: "\(count) small transactions")
    }
}
