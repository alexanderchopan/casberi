import Foundation

/// **CHAIN-SPECIFIC ADDRESSES IN SEND'S TO (2026-12-06; Walletbeat's
/// "Chain-Specific Address Resolution").** An address or a name that says
/// which network it is on, in either draft standard:
///
/// - ERC-7828: `<address or name>@<chain>[#<checksum>]`, the chain a CAIP-2
///   `eip155:<id>` or a label (`alice.eth@base`,
///   `0xFe89…44b7@eip155:1#80B12379`). The checksum is the first four bytes
///   of Keccak-256 over ERC-7930's fields after the version.
/// - ERC-7831: `<address or name>:<chain>[:<root>]`, optionally in
///   parentheses (`(example.eth:optimism)`).
///
/// Labels are read off a table here, not ENS's `on.eth`: neither ERC names
/// a deployed registry yet, and Send only goes to its own three networks.
/// Pure (Foundation + `Keccak256`); held by `chain-address-selftest.sh`.
enum ChainAddress {
    struct Parsed: Equatable {
        /// What To reads once the chain is taken off: an address or a name.
        let recipient: String
        /// The chain as written, and its id when it is known.
        let chain: String
        let chainId: Int?
        /// Nil when no checksum was written; false on a mismatch.
        let checksumOK: Bool?
    }

    /// Chain labels, by the names people write (lowercased).
    static let labels: [String: Int] = [
        "ethereum": 1, "eth": 1, "mainnet": 1,
        "base": 8453,
        "robinhood": 4663,
        "arbitrum": 42161, "arb": 42161, "arb1": 42161,
        "optimism": 10, "op": 10,
        "polygon": 137,
    ]

    static func parse(_ raw: String) -> Parsed? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // ERC-7828: the LAST "@" splits (a zk.money `@bob` has no recipient
        // before it, so it never reads as one).
        if let at = text.lastIndex(of: "@") {
            let recipient = String(text[..<at])
            var chain = String(text[text.index(after: at)...])
            var written: String?
            if let hash = chain.firstIndex(of: "#") {
                written = String(chain[chain.index(after: hash)...])
                chain = String(chain[..<hash])
            }
            guard isRecipient(recipient), let id = chainId(chain), !chain.isEmpty else { return nil }
            var ok: Bool?
            if let written {
                guard written.count == 8, written.allSatisfy(\.isHexDigit) else { return nil }
                ok = isHex(recipient) && written.uppercased() == checksum(address: recipient, chainId: id)
            }
            return Parsed(recipient: recipient, chain: chain, chainId: id, checksumOK: ok)
        }
        // ERC-7831: `local:chain[:root]`, in parentheses or not.
        if text.hasPrefix("("), text.hasSuffix(")") { text = String(text.dropFirst().dropLast()) }
        let parts = text.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2 || parts.count == 3, !parts[0].isEmpty, !parts[1].isEmpty,
              !parts[1].contains("."), let id = labels[parts[1].lowercased()] else { return nil }
        // The root part is an EIP-155 chain id; Casberi reads names on Ethereum.
        if parts.count == 3 { guard parts[2] == "1" else { return nil } }
        var local = parts[0]
        // ERC-7831 writes a hex address without its 0x.
        if local.count == 40, local.allSatisfy(\.isHexDigit) { local = "0x" + local }
        guard isRecipient(local) else { return nil }
        return Parsed(recipient: local, chain: parts[1], chainId: id, checksumOK: nil)
    }

    /// `eip155:<id>` or a known label; nil for anything else.
    static func chainId(_ chain: String) -> Int? {
        let c = chain.lowercased()
        if c.hasPrefix("eip155:") { return Int(c.dropFirst("eip155:".count)).flatMap { $0 > 0 ? $0 : nil } }
        return labels[c]
    }

    /// ERC-7828's checksum of an EVM address on `chainId`: Keccak-256 over
    /// ChainType (0x0000) · ChainReferenceLength · ChainReference ·
    /// AddressLength · Address, its first four bytes in uppercase hex.
    static func checksum(address: String, chainId: Int) -> String {
        var ref: [UInt8] = []
        var n = chainId
        while n > 0 { ref.insert(UInt8(n & 0xff), at: 0); n >>= 8 }
        let addr = bytes(hex: String(address.dropFirst(2)))
        let body: [UInt8] = [0x00, 0x00, UInt8(ref.count)] + ref + [UInt8(addr.count)] + addr
        return Keccak256.hash(body).prefix(4).map { String(format: "%02X", $0) }.joined()
    }

    private static func isHex(_ s: String) -> Bool {
        s.count == 42 && s.lowercased().hasPrefix("0x") && s.dropFirst(2).allSatisfy(\.isHexDigit)
    }

    /// An EVM address, or a name with a dot (ENS, .wei, a zk.money tag).
    private static func isRecipient(_ s: String) -> Bool {
        if s.lowercased().hasPrefix("0x") { return isHex(s) }
        return s.contains(".") && !s.contains(" ") && !s.contains(":") && !s.contains("@")
    }

    private static func bytes(hex: String) -> [UInt8] {
        var out: [UInt8] = []
        var i = hex.startIndex
        while i < hex.endIndex, let j = hex.index(i, offsetBy: 2, limitedBy: hex.endIndex) {
            out.append(UInt8(hex[i..<j], radix: 16) ?? 0)
            i = j
        }
        return out
    }
}
