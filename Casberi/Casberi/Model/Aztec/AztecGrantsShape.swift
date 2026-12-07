import Foundation

/// **THE AUTHORIZATIONS YOU HAVE GIVEN ON AZTEC (prd §1762).** An app asked
/// for one (§1760), you approved it, and it was kept on this phone with the
/// hash that names it in Aztec's public registry; Wallet › Permissions lists
/// the ones the registry still holds and takes one back with one transaction.
/// Casberi no longer connects to Aztec apps (2026-12-06), so no new one is
/// added: the list is what was approved before, kept so it can be revoked.
///
/// This file is the part with no screen, no store and no chain: the record,
/// what its app is called, and which records a reading of the registry leaves.
enum AztecGrantsShape {
    struct Grant: Codable, Equatable, Identifiable {
        /// The hash Aztec's registry holds: what a take-back names.
        let hash: String
        /// The site that asked, as the browser read it.
        let host: String
        let caller: String
        let contract: String
        let method: String
        /// The call's arguments in short words, as the sheet drew them.
        let args: [String]
        let transaction: String
        let at: Date
        var id: String { hash }
    }

    /// A record this young is kept whatever the registry says: its own
    /// transaction may not be in a block the node has read yet.
    static let settling: TimeInterval = 10 * 60

    static func removed(_ grants: [Grant], hash: String) -> [Grant] {
        grants.filter { $0.hash.lowercased() != hash.lowercased() }
    }

    /// The list after the registry was read: one that still stands, one that
    /// could not be read, and one too young to have landed stay. The rest
    /// were used by their app or taken back, and are dropped: an
    /// authorization is for one call (§1760).
    static func kept(_ grants: [Grant], standing: [String], unread: [String], now: Date) -> [Grant] {
        let stands = Set(standing.map { $0.lowercased() }), unknown = Set(unread.map { $0.lowercased() })
        return grants.filter {
            stands.contains($0.hash.lowercased()) || unknown.contains($0.hash.lowercased())
                || now.timeIntervalSince($0.at) < settling
        }
    }

    /// The names Aztec's own directory gave its apps, by host (read
    /// 2026-11-12), for the apps a kept authorization can be from.
    static let names: [String: String] = [
        "dfaztec-s1.dfarchon.xyz": "Dark Forest",
        "privateinference.gg": "Galactica",
        "nemi.fi": "Nemi",
        "olla.finance": "Olla",
        "app.olla.finance": "Olla",
        "app.ravenhouse.xyz": "RavenHouse",
        "rolling.chat": "RollingChat",
        "xochi.fi": "Xochi",
    ]

    /// What the app that asked is called: the directory's name for it, else
    /// the site's own address. Never the page's title: a page writes its own.
    static func appName(host: String) -> String {
        var h = host.lowercased()
        if let known = names[h] { return known }
        if h.hasPrefix("www.") { h.removeFirst(4) }
        return names[h] ?? h
    }

    /// The row's line: the call and who may make it. "set authorized · ...63f2".
    static func line(_ grant: Grant) -> String {
        grant.method.replacingOccurrences(of: "_", with: " ") + " · " + tail(grant.caller)
    }

    /// An address by its last four, as every address in the app is drawn.
    static func tail(_ address: String) -> String { AddressTail.short(address) }
}
