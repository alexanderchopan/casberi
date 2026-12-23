import Foundation

/// Hex text to bytes, one strict reading: digits only (callers strip `0x`),
/// and nil for an odd length or anything that is not a hex digit. Never a
/// partial read: truncated calldata hashes to a plausible wrong word.
enum Hex {
    static func bytes(_ digits: some StringProtocol) -> [UInt8]? {
        var out: [UInt8] = []
        var high: UInt8?
        for c in digits.utf8 {
            guard let v = nibble(c) else { return nil }
            if let h = high { out.append(h << 4 | v); high = nil } else { high = v }
        }
        return high == nil ? out : nil
    }

    static func nibble(_ c: UInt8) -> UInt8? {
        switch c {
        case 48...57: return c - 48
        case 65...70: return c - 55
        case 97...102: return c - 87
        default: return nil
        }
    }
}

/// Numbers wider than any Swift integer (uint256), as big-endian bytes and
/// decimal text. Exact: nothing here goes through `Double` or `Decimal`.
enum Wide {
    /// Big-endian bytes of any length as decimal digits.
    static func decimal(_ bytes: [UInt8]) -> String {
        decimal(digits: bytes, base: 256)
    }

    /// Hex digits (no `0x`, any length, odd allowed) as decimal digits;
    /// nil for a non-hex character. Empty is "0".
    static func decimal(hexDigits: some StringProtocol) -> String? {
        var nibbles: [UInt8] = []
        for c in hexDigits.utf8 {
            guard let v = Hex.nibble(c) else { return nil }
            nibbles.append(v)
        }
        return decimal(digits: nibbles, base: 16)
    }

    /// ASCII decimal digits as one 32-byte word; nil for anything else and
    /// past 2^256, rather than wrapping.
    static func word(decimal: some StringProtocol) -> [UInt8]? {
        guard !decimal.isEmpty else { return nil }
        var acc = [UInt8](repeating: 0, count: 32)
        for c in decimal.utf8 {
            guard (48...57).contains(c) else { return nil }
            var carry = UInt32(c - 48)
            for i in stride(from: 31, through: 0, by: -1) {
                let v = UInt32(acc[i]) * 10 + carry
                acc[i] = UInt8(v & 0xFF)
                carry = v >> 8
            }
            if carry != 0 { return nil }
        }
        return acc
    }

    private static func decimal(digits: [UInt8], base: Int) -> String {
        var out: [UInt8] = [0]   // decimal, least significant first
        for digit in digits {
            var carry = Int(digit)
            for i in out.indices {
                let v = Int(out[i]) * base + carry
                out[i] = UInt8(v % 10)
                carry = v / 10
            }
            while carry > 0 { out.append(UInt8(carry % 10)); carry /= 10 }
        }
        return String(out.reversed().map { Character(String($0)) })
    }
}
