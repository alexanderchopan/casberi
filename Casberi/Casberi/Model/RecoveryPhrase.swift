import CryptoKit
import Foundation

/// **A RECOVERY PHRASE FROM ITS ENTROPY (BIP-39, English).** Export keys shows
/// Railgun's wallet as the 24 words another Railgun wallet imports. The
/// engine makes the same phrase from the same 32 bytes (`ethers`'
/// `Mnemonic.fromEntropy`, `tools/railgun-engine/src/engine.js`), so what is
/// shown is the wallet that holds the money.
///
/// The entropy, then the first `bits / 32` bits of its SHA-256, cut into
/// 11-bit words. Pure (Foundation + CryptoKit): `recovery-phrase-selftest.sh`
/// pins it to BIP-39's own test vectors.
enum RecoveryPhrase {
    /// The words for 16, 20, 24, 28 or 32 bytes of entropy; nil for any other
    /// length or a word list that is not the 2,048.
    static func words(entropy: [UInt8], list: [String] = SecretScanWordlist.ordered) -> [String]? {
        guard [16, 20, 24, 28, 32].contains(entropy.count), list.count == 2048 else { return nil }
        let checksumBits = entropy.count / 4
        let bytes = entropy + Array(SHA256.hash(data: Data(entropy)))
        let count = (entropy.count * 8 + checksumBits) / 11
        return (0..<count).map { word in
            var index = 0
            for bit in (word * 11)..<(word * 11 + 11) {
                index = index << 1 | Int(bytes[bit / 8] >> (7 - UInt8(bit % 8)) & 1)
            }
            return list[index]
        }
    }
}
