import Foundation

/// Whether a connected bridge is still being LET IN — the one failure this app
/// could not see.
///
/// **Why this exists.** Every bridge here is written so that a failed read
/// returns nil and lands nothing, which is the right shape (a hiccup must
/// never wipe a room) and has one consequence nobody could observe: a bridge
/// whose key was revoked, whose token expired, or whose account was closed
/// looks *exactly* like a bridge with no news. The room goes quiet, the tile
/// stays connected, and nothing anywhere says why. With ~60 seats and most of
/// them never measured against a live account, that is the likeliest real
/// failure in the product and the only one with no symptom.
///
/// **The ruling that keeps it honest: health means DID WE REACH IT, never DID
/// IT HAVE NEWS.** A quiet room is usually a correct room — that is the point
/// of most of these bridges — so a check that flags silence is a lint that
/// cries wolf, and this codebase's own history says those get ignored inside a
/// week. Whether a specific bridge's silence is meaningful is per-bridge
/// knowledge and already lives where it belongs (`StripeSilence`,
/// `TokenBridge.emptyReadNote`, `FeedFreshness`'s three-miss floor). This
/// answers the one question that needs no tuning at all.
///
/// **And only one state is ever shown.** A 401/403 is unambiguous, actionable
/// and never heals on its own, so it is sticky and it is surfaced. Everything
/// else — 429, 5xx, a dead network — is transient by definition, so it is
/// recorded and shown to nobody: a marker that appears and disappears on its
/// own is the badge this was explicitly asked not to be (user, 2026-08-10:
/// "i don't want to have some badge on it for users").
enum BridgeHealth {

    struct Record: Codable {
        /// Last time this bridge answered with a 2xx.
        var lastOK: Date?
        /// The last status seen, whatever it was — diagnostic only, never a
        /// user-facing state on its own.
        var lastStatus: Int?
        /// When the CURRENT run of auth refusals began. Held at its first
        /// sighting rather than restamped, so the surface can say how long
        /// this has been broken rather than "just now" forever. nil = fine.
        var authFailedAt: Date?
    }

    private static let key = "bridge.health.v1"

    // MARK: - Recording

    /// Fold one response into the record. Called from `IngestSupport.send`,
    /// which is the single transport funnel for ~167 bridge call sites and
    /// already holds the `HTTPURLResponse` it was throwing away for everyone
    /// but the immediate caller — so this costs no new request anywhere.
    ///
    /// `named` is what the CALL SITE says it reached, used only when the host
    /// itself can't be attributed. Host attribution wins because it is the
    /// registry's answer rather than a caller's claim — the same order
    /// `NetworkLedger` already uses, deliberately reused rather than a second
    /// opinion that could disagree with the receipts screen.
    static func record(host: String?, status: Int, named: String?) {
        guard let bridge = owningBridge(host: host, named: named) else { return }
        // READ AND WRITE UNDER ONE LOCK (prd §710). This is reached from
        // `IngestSupport.send`, which is not main-actor and runs a sweep's
        // bridges concurrently — so load-modify-save raced itself, and two
        // responses landing together dropped one of the two records. A
        // dropped 401 is the one this feature exists to catch.
        lock.lock(); defer { lock.unlock() }
        var book = loaded()
        book[bridge] = folded(book[bridge] ?? Record(), status: status, now: .now)
        save(book)
    }

    /// The whole state machine, pure — one response folded into one record.
    ///
    /// Split out from the plumbing above so it can be compiled and
    /// mutation-tested with no stubs at all (`scripts/bridge-health-selftest.sh`).
    /// That matters more here than usual: no key for most of these bridges
    /// exists on any machine this is developed on, so there is no live path
    /// that can ever exercise a 401 — a harness is the only proof these three
    /// rules hold, and every way they can break is a silent wrong answer that
    /// renders as a perfectly ordinary tile.
    static func folded(_ record: Record, status: Int, now: Date) -> Record {
        var next = record
        next.lastStatus = status
        switch status {
        case 200...299:
            next.lastOK = now
            // A good read is the ONLY thing that clears the flag. Not a
            // timeout, not a retry, not app launch — being let back in.
            next.authFailedAt = nil
        case 401, 403:
            // Sticky, and FIRST SIGHTING WINS. Restamping on every pass would
            // make a month-old breakage read as a fresh one, which is exactly
            // backwards: the longer a bridge has been shut out, the more it
            // matters and the more certain it is that it will not self-heal.
            if next.authFailedAt == nil { next.authFailedAt = now }
        default:
            // Transient — 429, a 5xx, a dead network. Recorded for the probe,
            // shown to nobody. A marker that appears and disappears on its own
            // is the badge this feature was asked not to be.
            break
        }
        return next
    }

    /// A refusal the STATUS hid (improve spec 2026-12-10 item 21). TikTok's
    /// dead session is a 200 with `status_code` 8, Instagram's a 200 or 400
    /// with `login_required`; the funnel above folded each as a good read (or
    /// a transient one), so the seat read as healthy while its door was shut.
    /// The reader that knows the body calls this right after, keyed by the
    /// seat's CATALOG NAME, and the next `reconcile` marks it, so Needs you
    /// shows Reconnect. Folded as a 401: sticky until a good read.
    static func refused(bridge: String) {
        lock.lock(); defer { lock.unlock() }
        var book = loaded()
        book[bridge] = folded(book[bridge] ?? Record(), status: 401, now: .now)
        save(book)
    }

    /// Which seat owns this call. `NetworkReach` already maps host → service
    /// and declares which bridge owns each service, so this reads that
    /// registry rather than introducing a second mapping to keep in step.
    /// The answer is the seat's CATALOG NAME, the key every reader uses
    /// (prd §1163) — the registry's audit holds it to that.
    private static func owningBridge(host: String?, named: String?) -> String? {
        guard let endpoint = owningEndpoint(host: host, named: named),
              // An import's rider (a public page, an avatar CDN, an export's
              // expiring link) carries no key of the seat's, so its 401/403
              // is not a refusal of the seat (prd §1163).
              endpoint.credentialed
        else { return nil }
        return endpoint.bridge
    }

    private static func owningEndpoint(host: String?, named: String?) -> NetworkReach.Endpoint? {
        // A host built from the person's own input (a followed feed, a
        // self-hosted PostHog) can never be in the registry — those call sites
        // name their service, and it counts only if the registry declares it,
        // the same guard `NetworkLedger` applies for the same reason.
        let claimed = named.flatMap(NetworkReach.endpoint(forService:))
        if let host {
            // A host two services share (`www.instagram.com`: the export's
            // captions and the live door) resolves to whichever is listed
            // first. The caller's claim settles it, believed only when the
            // claimed service itself lists this host (prd §1163).
            if let claimed, claimed.covers(host: host) { return claimed }
            if let service = NetworkReach.service(forHost: host),
               let found = NetworkReach.endpoint(forService: service),
               found.bridge != nil {
                return found
            }
        }
        return claimed
    }

    // MARK: - Reading

    /// Since when has this bridge been refusing us? nil = it is fine, or we
    /// have never had a reason to think otherwise.
    ///
    /// Note what this deliberately does NOT answer: whether the bridge has
    /// landed anything, or whether it is quiet. See the type's own doc.
    static func needsReconnect(_ bridge: String) -> Date? {
        load()[bridge]?.authFailedAt
    }

    static func record(for bridge: String) -> Record? { load()[bridge] }

    /// The whole book, name-ordered — for the probe. Keyed by bridge name
    /// already, so nothing here needs the `BridgeStore` (which the probe hook
    /// table's `(String, ModelContext)` signature cannot hand it anyway).
    static func allRecords() -> [(bridge: String, record: Record)] {
        load().map { (bridge: $0.key, record: $0.value) }.sorted { $0.bridge < $1.bridge }
    }

    /// Everything currently shut out — for the probe, and for any surface that
    /// wants to speak about the set rather than one seat.
    static func allNeedingReconnect() -> [String] {
        load().compactMap { $0.value.authFailedAt == nil ? nil : $0.key }.sorted()
    }

    /// The status line a health-driven `.attention` wears. Spelled once and
    /// compared, because the reconcile below must only ever clear an attention
    /// state IT set — Photos, Obsidian and Files reach the same state for
    /// local-access reasons this knows nothing about, and healing those would
    /// be a lie told by the wrong file.
    static let attentionLine = String(localized: "Needs reconnecting — it stopped letting Casberi in")

    /// Fold what the last sweep learned onto the seats' own status.
    ///
    /// Run at the START of a sweep, reflecting the PREVIOUS pass, and that is
    /// deliberate: this sweep's reads are staggered over seconds and have not
    /// happened yet when it begins, so reconciling at the end would report
    /// whatever the pass before it found anyway — one pass later, with a race
    /// in the middle. Reading last pass's settled result is the same
    /// information, honestly dated.
    @MainActor
    static func reconcile(store: BridgeStore) {
        let shutOut = Set(allNeedingReconnect())
        for bridge in store.bridges {
            let refusing = shutOut.contains(bridge.name)
            if refusing, bridge.status == .connected {
                store.markAttention(bridge.id, statusLine: attentionLine)
            } else if !refusing, bridge.status == .attention,
                      bridge.statusLine == attentionLine {
                // It let us back in. Only OUR line is cleared.
                store.reconnect(bridge.id, proof: String(localized: "Reconnected"))
            }
        }
    }

    /// Forget a bridge entirely. Called on connect and disconnect: pasting a
    /// new key is the person asserting the old refusal is over, and keeping
    /// the stale flag would tell them their fresh credential is broken before
    /// it has been used once.
    static func forget(_ bridge: String) {
        lock.lock(); defer { lock.unlock() }
        var book = loaded()
        guard book.removeValue(forKey: bridge) != nil else { return }
        save(book)
    }

    /// Moves a seat's record to a new name (2026-09-06, prd §629) — the
    /// ledger is keyed by the bridge's NAME, so a catalog rename that left
    /// this behind would drop the seat's last-checked time and any standing
    /// refusal on the floor. A no-op when nothing is filed under the old name.
    static func rename(_ old: String, to new: String) {
        guard old != new else { return }
        lock.lock(); defer { lock.unlock() }
        var book = loaded()
        guard let record = book.removeValue(forKey: old) else { return }
        book[new] = record
        save(book)
    }

    /// Records filed under a seat ID before prd §1163, when `NetworkReach`
    /// spelled 27 bridges that way, move to the catalog name every reader
    /// asks for. Run at every launch (`SourceRename.sweepSeats`): a no-op
    /// once nothing is filed under an old key, and one save when something
    /// is. Where the name already holds a record, that one stands — it is
    /// the one the surfaces have been reading — and the stray is dropped.
    static func adoptCatalogNames(_ names: [String: String]) {
        lock.lock(); defer { lock.unlock() }
        var book = loaded()
        var moved = false
        for (old, new) in names where old != new {
            guard let record = book.removeValue(forKey: old) else { continue }
            if book[new] == nil { book[new] = record }
            moved = true
        }
        if moved { save(book) }
    }

    // MARK: - Storage

    // UserDefaults, the `FeedFreshness` shape — NOT a field on the
    // `Codable` bridge entry. Those decode with `try?` falling back to an EMPTY
    // list, and Swift's synthesized decoder does not apply defaults for a
    // missing key, so adding a field there silently unfollows every seat on
    // the device (measured, prd §312).
    //
    // MEMOISED, AND LOCK-GUARDED (prd §710) — `FeedFreshness`'s shape, for
    // `FeedFreshness`'s two reasons.
    //
    // READ: every account page asks this THREE TIMES PER BODY EVALUATION —
    // `AccountPageState.of` calls `needsReconnect` and `record(for:)`, and the
    // header's `metaLine` calls `record(for:)` again — and a body evaluates on
    // every keystroke in the act field above it. Each call was a `UserDefaults`
    // read plus a full `JSONDecoder` pass over the whole book (one entry per
    // seat the app has ever reached). That is prd §628's banned shape reached
    // from the chassis rather than from a screen, so it could not be fixed one
    // page at a time.
    //
    // WRITE: `record(host:status:named:)` is called off the main actor from
    // concurrent bridge reads, so the cache and the store must move together
    // under one lock — which is also what makes that writer stop losing
    // records (see its own note).
    private static let lock = NSLock()
    private static var cache: [String: Record]?

    /// Caller must hold `lock`.
    private static func loaded() -> [String: Record] {
        if let cache { return cache }
        let decoded = (UserDefaults.standard.data(forKey: key))
            .flatMap { try? JSONDecoder().decode([String: Record].self, from: $0) } ?? [:]
        cache = decoded
        return decoded
    }

    private static func load() -> [String: Record] {
        lock.lock(); defer { lock.unlock() }
        return loaded()
    }

    /// Caller must hold `lock`.
    ///
    /// The store write goes through `DefaultsWrite` and NOT
    /// `UserDefaults.standard.set` — a defaults write posts its change
    /// notification synchronously, SwiftUI observes it, and the observer takes
    /// the update lock a view body already holds while waiting for `lock`
    /// right here. That is the deadlock that killed build 570 (prd §721); this
    /// file was the one that shipped it.
    private static func save(_ book: [String: Record]) {
        cache = book
        guard let data = try? JSONEncoder().encode(book) else { return }
        DefaultsWrite.set(data, forKey: key)
    }
}
