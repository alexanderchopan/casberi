import Foundation

/// **One list of networks, said one way (design pass 2026-12-10, D32).**
/// Account said "On Base, Ethereum, and Robinhood", Receive "Base, Ethereum,
/// Robinhood". The words are product.md's and `ReceivePools`': "Base,
/// Ethereum and Robinhood" — the system's list, without English's serial
/// comma. Every place that names a list of networks says it through here.
enum NetworkList {
    /// "Base, Ethereum and Robinhood".
    static func words(_ names: [String]) -> String {
        let joined = ListFormatter.localizedString(byJoining: names)
        guard Locale.current.language.languageCode == .english else { return joined }
        return joined.replacingOccurrences(of: ", and ", with: " and ")
    }

    /// "On Base, Ethereum and Robinhood": an account's networks as its line.
    static func on(_ names: [String]) -> String {
        String(localized: "On \(words(names))")
    }
}
