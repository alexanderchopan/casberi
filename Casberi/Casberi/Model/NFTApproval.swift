import Foundation

/// **ONE NFT'S APPROVAL (Walletbeat review, 2026-12-12).** ERC-721's
/// `approve(to, tokenId)` lets one address move one token, and emits the same
/// `Approval` signature as ERC-20 with a FOURTH topic, the token id. These were
/// skipped as low risk, high noise; Permissions now lists them beside the
/// allowances and the collection grants, so "can inspect and revoke" holds for
/// every ERC-721 approval, not only `setApprovalForAll`.
///
/// A transfer clears the approval without always saying so (OpenZeppelin 5
/// emits no `Approval` when it does), so a grant stands only while
/// `getApproved(tokenId)` still names its spender, read live like every other
/// grant. Pure (Foundation): `nft-approval-selftest.sh`.
enum NFTApproval {
    /// `getApproved(uint256)`.
    static let getApprovedSelector = "0x081812fc"
    /// `approve(address,uint256)`: the same selector as ERC-20's.
    static let approveSelector = "0x095ea7b3"

    /// The token id word (64 hex digits, no `0x`) of an `Approval` log, or nil
    /// for a log that is not a single-token grant (three topics: ERC-20).
    static func tokenWord(topics: [String]) -> String? {
        guard topics.count == 4 else { return nil }
        let word = topics[3].lowercased().replacingOccurrences(of: "0x", with: "")
        guard word.count == 64, word.allSatisfy(\.isHexDigit) else { return nil }
        return word
    }

    /// The calldata that asks who may move the token.
    static func stateCall(tokenWord: String) -> String {
        getApprovedSelector + tokenWord
    }

    /// Whether the grant stands: `getApproved` still names `spender`. A clear
    /// (the zero address) is never a standing grant, even to itself.
    static func stands(reply: String, spender: String) -> Bool {
        let word = reply.lowercased().replacingOccurrences(of: "0x", with: "")
        guard word.count >= 64 else { return false }
        let named = String(word.prefix(64).suffix(40))
        let wanted = spender.lowercased().replacingOccurrences(of: "0x", with: "")
        guard wanted.count == 40, named != String(repeating: "0", count: 40) else { return false }
        return named == wanted
    }

    /// The revoke: `approve(address(0), tokenId)`.
    static func revokeCall(tokenWord: String) -> String {
        approveSelector + String(repeating: "0", count: 64) + tokenWord
    }

    /// "#4021" for an id that fits in 64 bits, else its last four hex
    /// digits ("#…c41d"): some collections pack a hash into the id.
    static func number(tokenWord: String) -> String {
        let trimmed = String(tokenWord.drop { $0 == "0" })
        if trimmed.isEmpty { return "#0" }
        if trimmed.count <= 16, let value = UInt64(trimmed, radix: 16) { return "#\(value)" }
        return "#…\(trimmed.suffix(4))"
    }
}
