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

    /// A refusal of the operation itself (prefund, signature, a revert in
    /// validation): it can land nowhere. Asked of the bundler's own text.
    static func isFinal(_ raw: String) -> Bool {
        raw.range(of: #"AA(2[0-4]|3\d)"#, options: .regularExpression) != nil
    }

    /// A host turning this phone away for its own load, never an answer about
    /// what was asked: the next host, or the same one a moment later, may
    /// take it. A token can revert with "rate limit" in its reason, and that
    /// is the chain's answer.
    static func isBusy(_ error: String) -> Bool {
        let low = error.lowercased()
        guard !low.contains("revert") else { return false }
        return ["http 429", "rate limit", "rate-limit", "ratelimit", "too many requests", "request limit", "quota exceeded"]
            .contains { low.contains($0) }
    }

    /// A host's own words about its load name its plans and its website, so
    /// they are never the reason a move gives.
    static func busy(network: String) -> String {
        String(localized: "\(network)'s public nodes are busy")
    }

    /// A bundler's refusal in the app's words. They carry no code, so
    /// `isFinal` and `mayBeQueued` are never asked of them.
    static func worded(_ error: String, network: String) -> String {
        if isBusy(error) { return busy(network: network) }
        if error.hasPrefix("HTTP ") { return String(localized: "No bundler answered on \(network)") }
        let lower = error.lowercased()
        if lower.contains("max gas") || lower.contains("gas limits exceed") || lower.contains("gas limit too high") {
            return String(localized: "Too much for one transaction on \(network): send less at once")
        }
        if lower.contains("aa21") || lower.contains("didn't pay prefund") || lower.contains("insufficient funds") {
            return String(localized: "Not enough ETH on \(network) for the fee")
        }
        if lower.contains("aa25") || lower.contains("invalid account nonce") {
            return String(localized: "\(network) is still taking your last send: try again in a minute")
        }
        if lower.contains("replacement") || lower.contains("already known") || lower.contains("already in the mempool") {
            return String(localized: "This send is already on its way on \(network)")
        }
        return error
    }

    /// A bundler's refusal that can mean the operation is already in a
    /// queue: a duplicate, a replacement refused, or the nonce (AA25).
    /// Followed, never thrown as nothing sent (`YourAccountChain.submit`).
    static func mayBeQueued(_ refusal: String) -> Bool {
        let low = refusal.lowercased()
        return low.contains("already known") || low.contains("already in the mempool") || low.contains("replacement") || low.contains("aa25") || low.contains("invalid account nonce")
    }
}
