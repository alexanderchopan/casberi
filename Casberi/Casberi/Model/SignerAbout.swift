import Foundation

/// What your co-signer is asked to sign, for the sheet that asks
/// (`SignerRequestSheet`): set round the ask where the operation is known, so
/// the sheet can say the amount instead of only naming a wallet.
struct SignerAbout: Sendable {
    /// The words Face ID was asked under, all of them.
    let words: String
    /// One payment alone: "250 USDC", and who it goes to. Nil when the
    /// signature covers anything else, which `words` then names.
    var figure: String? = nil
    var to: String? = nil

    @TaskLocal static var now: SignerAbout?

    /// The account's own key has already signed this, so only the co-signer's
    /// signature is missing.
    @TaskLocal static var keySigned = false

    /// One send with nothing riding on it is said by its amount.
    static func of(_ items: [YourAccountChain.Item], words: String, alone: Bool) -> SignerAbout {
        guard alone, items.count == 1, case .send(let p)? = items.first else { return SignerAbout(words: words) }
        return SignerAbout(words: words,
                           figure: YourAccountOp.spoken(p.amount, decimals: p.token.decimals) + " " + p.token.symbol,
                           to: p.toName ?? AddressTail.short(p.to, wholeUpTo: 4))
    }
}
