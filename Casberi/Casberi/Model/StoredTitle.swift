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
        // GitHub's new branch or tag: "Created branch <ref> in <repo>".
        for (kind, say) in created {
            let verb = "Created \(kind) "
            guard title.hasPrefix(verb),
                  let cut = title.range(of: " in ", options: .backwards),
                  cut.lowerBound > title.index(title.startIndex, offsetBy: verb.count) else { continue }
            let ref = String(title[title.index(title.startIndex, offsetBy: verb.count)..<cut.lowerBound])
            return say(ref, String(title[cut.upperBound...]))
        }
        let seam = TitleSeam.split(title)
        // A GitHub pull request or issue: "<title> — <Verb> · <repo>".
        if let line = seam.line {
            for (verb, say) in verbs where line.hasPrefix(verb + " · ") {
                return TitleSeam.join(seam.name, say + line.dropFirst(verb.count))
            }
        }
        // Snapchat's "Memory · <date>".
        if seam.name == "Memory", let line = seam.line {
            return TitleSeam.join(String(localized: "Memory"), line)
        }
        return title
    }

    private static var verbs: [(String, String)] {
        [("Opened", String(localized: "Opened")), ("Reopened", String(localized: "Reopened")),
         ("Merged", String(localized: "Merged")), ("Closed", String(localized: "Closed")),
         ("Updated", String(localized: "Updated"))]
    }

    private static let created: [(String, (String, String) -> String)] = [
        ("branch", { String(localized: "Created branch \($0) in \($1)") }),
        ("tag", { String(localized: "Created tag \($0) in \($1)") }),
    ]

    private static let shapes: [(String, (String) -> String)] = [
        ("Played ", { String(localized: "Played \($0)") }),
        ("Chat with ", { String(localized: "Chat with \($0)") }),
        ("Forked ", { String(localized: "Forked \($0)") }),
        ("Starred ", { String(localized: "Starred \($0)") }),
    ]
}
