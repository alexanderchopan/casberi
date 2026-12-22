import Foundation

/// A Tron address, recognised so it can be REFUSED: Casberi reads no Tron.
///
/// Tron spells an address as Bitcoin does (Base58Check, the same checksum)
/// under version byte 0x41, so it passed `BitcoinAddress.isAddress` and, by
/// shape, `SNS.isAddress`: a pasted one was followed as an account of another
/// chain and stayed empty for good.
///
/// Shape is enough here, no checksum: 0x41 over 25 bytes always spells 34
/// characters starting "T". A Bitcoin address starts "1", "3" or "bc1", and a
/// Solana key is 32 bytes, which no 34 characters starting "T" can hold. So a
/// mistyped Tron address is told the same thing.
enum TronAddress {
    private static let base58 = Set("123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz")

    static func isAddress(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.count == 34 && t.hasPrefix("T") && t.allSatisfy { base58.contains($0) }
    }

    /// The sentence a follow door says instead of following. nil for
    /// anything that isn't Tron's.
    static func refusal(_ s: String) -> String? {
        isAddress(s) ? String(localized: "That's a Tron address. Casberi doesn't support Tron.") : nil
    }
}
