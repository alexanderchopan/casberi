import Foundation

/// What the chain's answers mean for a public send taken and not yet seen
/// (`PublicPending`). Pure: `move-failure-selftest.sh`.
enum PublicPendingRule {
    enum Verdict: Equatable {
        case waiting
        case landed(tx: String?)
        case failed
        /// Some operation took the nonce and no bundler names a receipt.
        case unknown
        /// Never seen, the nonce never moved, past `givesUp`.
        case dropped
    }

    /// A bundler drops an operation it could not include long before this.
    static let givesUp: TimeInterval = 30 * 60
    /// A nonce taken with no receipt is asked about this long before it is
    /// said as "can't tell" (a receipt can come late from another bundler).
    static let receiptGrace: TimeInterval = 5 * 60

    /// Pure: what the chain's answers mean for an operation `age` old.
    static func verdict(receipt: Bool?, tx: String?, nonceMoved: Bool?, age: TimeInterval) -> Verdict {
        if receipt == true { return .landed(tx: tx) }
        if receipt == false { return .failed }
        if nonceMoved == true { return age >= receiptGrace ? .unknown : .waiting }
        if nonceMoved == false, age >= givesUp { return .dropped }
        return .waiting
    }

    /// A bundler's refusal that can mean the operation is already in a
    /// queue: a duplicate, a replacement refused, or the nonce (AA25).
    /// Followed, never thrown as nothing sent (`YourAccountChain.submit`).
    static func mayBeQueued(_ refusal: String) -> Bool {
        let low = refusal.lowercased()
        return low.contains("already known") || low.contains("replacement") || low.contains("aa25")
    }
}
