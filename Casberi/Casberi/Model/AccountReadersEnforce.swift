import Foundation
import SwiftData

/// The half of `AccountReaders` that needs the app (prd §639): which readers
/// THIS device actually has, and the filter every model-bound corpus passes
/// through. Split from the Foundation-only file so the harness can compile
/// the storage and the caption without a store, a model or a Keychain.
extension AccountReaders {

    /// The readers the page draws, in the order it draws them: Apple
    /// Intelligence when its seat is on and can answer (prd §833), then every
    /// agent key that is actually stored. **Only readers that EXIST.** A mark
    /// for a model that never answers here is a toggle governing nothing — the
    /// §83 dead control — so the row on a phone with no keys and the seat off
    /// is empty and the caption says the default. The on-device model stopped
    /// being a reader when it stopped answering (2026-10-01).
    static func available() -> [Reader] {
        var out: [Reader] = []
        if AskModel.usesCloud {
            out.append(Reader(id: ID.device, name: String(localized: "Apple Intelligence"), mark: nil))
        }
        for provider in AgentKey.configured {
            out.append(Reader(id: ID.agent(provider.rawValue), name: provider.agent,
                              mark: provider.agent))
        }
        return out
    }

    /// The reader id of the agent that answers a keyed ask right now.
    static var activeAgentID: String? {
        AgentKey.active.map { ID.agent($0.rawValue) }
    }

    /// What a reader may be handed. The ONE subtraction the answer path makes
    /// before a thing reaches a model — a source shut out
    /// of this reader simply is not in the corpus it sees. Cheap when nothing
    /// is denied (one dictionary read, no filter pass), which is every
    /// install that never touched the row.
    static func readable(_ things: [Thing], by reader: String) -> [Thing] {
        let denied = deniedSources(for: reader).union(neverRead)
        return things.filter { !denied.contains($0.source) }
    }

    /// **PRIVATE MONEY IS NEVER READ (privacy pass 2026-12-18).** A provider
    /// handed private-pool rows beside the public wallet's sees both sides
    /// of every move between them, the one link private money exists to
    /// break. No seat can turn these on.
    static let neverRead: Set<String> = ["Privacy Pools", "Railgun", "Aztec", "Tacit"]
}
