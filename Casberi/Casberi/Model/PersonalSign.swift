import Foundation

/// EIP-191 `personal_sign`: `keccak256("\u{19}Ethereum Signed Message:\n" + <byte count> + message)`.
///
/// The count is the message's UTF-8 BYTE length, not its character count.
enum PersonalSign {
    static func digest(_ message: String) -> [UInt8] {
        let body = Array(message.utf8)
        let prefix = Array("\u{19}Ethereum Signed Message:\n\(body.count)".utf8)
        return Keccak256.hash(prefix + body)
    }
}
