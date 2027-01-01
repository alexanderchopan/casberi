import Foundation

/// Which addresses a position is read for. With nothing picked, Home is your
/// own account, so what a wallet you follow lent or borrowed stays off it.
///
/// Pure (Foundation only): `followed-since-selftest.sh` compiles it whole.
enum WalletLiveScope {
    /// `resolved` narrowed to your own. `own` is nil where nothing is left
    /// out (a wallet is picked, or you follow nobody); `watched` gives the
    /// spelling an address was added under, a name or the hex itself.
    static func own(_ resolved: [String], own: [String]?, watched: (String) -> String?) -> [String] {
        guard let own else { return resolved }
        let mine = Set(own.map { $0.lowercased() })
        return resolved.filter { hex in
            mine.contains(hex.lowercased()) || (watched(hex).map { mine.contains($0.lowercased()) } ?? false)
        }
    }

    /// The addresses whose permissions are listed: your own, and a Safe you
    /// follow that one of your keys signs for. What can spend from a wallet
    /// you only follow is not yours to revoke, so it is on that wallet's
    /// page. With `mine` the whole list (a wallet picked, or nobody
    /// followed), nothing is left out.
    static func acts(_ resolved: [String], mine: [String], signed: [String]) -> [String] {
        let keep = Set((mine + signed).map { $0.lowercased() })
        return resolved.filter { keep.contains($0.lowercased()) }
    }
}
