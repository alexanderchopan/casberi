import Foundation

/// **A TITLE IS STORED IN ENGLISH AND SAID IN YOUR LANGUAGE (2026-12-09).**
/// A row's title is a record: search, the receipt and `WalletRowWords`
/// parse it back, so a bridge stores it in English. These are the shapes
/// that landed English-only with nothing to translate them (Steam,
/// Snapchat, GitHub's events), said here as the row draws them. A title in
/// no shape below is drawn as stored.
enum StoredTitle {
    static func said(_ title: String) -> String {
        for (verb, say) in shapes {
            guard title.hasPrefix(verb) else { continue }
            let rest = String(title.dropFirst(verb.count))
            guard !rest.isEmpty else { return title }
            return say(rest)
        }
        // Snapchat's "Memory · <date>".
        let seam = TitleSeam.split(title)
        if seam.name == "Memory", let line = seam.line {
            return TitleSeam.join(String(localized: "Memory"), line)
        }
        return title
    }

    private static let shapes: [(String, (String) -> String)] = [
        ("Played ", { String(localized: "Played \($0)") }),
        ("Chat with ", { String(localized: "Chat with \($0)") }),
        ("Forked ", { String(localized: "Forked \($0)") }),
        ("Starred ", { String(localized: "Starred \($0)") }),
    ]
}
