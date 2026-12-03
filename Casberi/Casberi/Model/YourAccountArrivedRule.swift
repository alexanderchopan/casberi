import Foundation

/// When an account that arrives from iCloud Keychain may take the place of
/// the one here (prd §2042): only when the one here is empty, since its key
/// leaves with it. Anything that cannot be priced counts as money, and a
/// network that did not answer proves nothing. Foundation only, so
/// `recovery-check-selftest.sh` runs it.
enum YourAccountArrivedRule {
    /// What a last send leaves behind for gas, at most.
    static let dustUSD = 0.10
    /// The same, for a network's own coin the Wallet has no price for.
    static let dustCoin = 0.00003

    /// One balance: whether it is the network's own coin, how much, and what
    /// it is worth when that is known.
    struct Balance: Equatable {
        let native: Bool
        let amount: Double
        let usd: Double?
    }

    static func isMoney(_ b: Balance) -> Bool {
        guard b.amount > 0 else { return false }
        if let usd = b.usd { return usd >= dustUSD }
        return !b.native || b.amount >= dustCoin
    }

    /// `balances` is one list per network, nil where none answered; `lastUSD`
    /// is the Wallet's last total for the account, which counts what is lent
    /// or staked; `privateHere` is private money only this account can open.
    static func isEmpty(balances: [[Balance]?], lastUSD: Double?, privateHere: Bool) -> Bool {
        guard !privateHere, !balances.isEmpty, (lastUSD ?? 0) < dustUSD else { return false }
        return balances.allSatisfy { list in list.map { !$0.contains(where: isMoney) } ?? false }
    }
}
