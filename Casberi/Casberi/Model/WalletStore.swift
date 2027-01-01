import Foundation
import Observation
import UIKit

/// The addresses Zerion watches (PRD Zerion ruling) — the person pastes an
/// address, it joins the watch list, its activity lands as things. Add, remove,
/// and reorder are the person's; order is meaningful (the first address leads
/// the wallet view). Read-only by nature: an address is public; watching one
/// can never trade or move funds.
@Observable
final class WalletStore {
    static let shared = WalletStore()
    /// The offer `offerBalance` is holding.
    @ObservationIgnored private var balanceOffer: Task<Void, Never>?
    private static let key = "wallet.addresses"

    struct WatchedAddress: Codable, Identifiable, Equatable {
        /// LOCAL, and never the merge identity (2026-08-13): two
        /// devices watching the same wallet each minted their own UUID, so
        /// keying a merge on this would carry one address home as two rows.
        /// `WalletStore.dedupeKey` is the identity; `applyMerged` keeps the
        /// local id for an address already here so SwiftUI's own diffing
        /// doesn't churn every row on every merge.
        var id = UUID()
        /// A name the person gave it ("Main", "Cold") — optional, address shows if empty.
        var label: String
        var address: String
        /// When this watch was last CHANGED here — the stamp the iCloud merge
        /// compares (`WalletStoreSync`, 2026-08-13).
        ///
        /// Optional, and it has to be: this struct is decoded with `try?` off
        /// one blob, and Swift's synthesized `Codable` does NOT fall back to a
        /// property's default for a missing key — so a non-optional addition
        /// would throw on decode and silently UNWATCH every wallet on every
        /// device that upgraded. The same trap `AddressBook.Entry.groups`
        /// documents, and the one hit in `RSSStore.Feed`.
        ///
        /// nil reads as `.distantPast`, which is the honest floor for a row
        /// written before the field existed: whatever the other device has
        /// that carries a real stamp is newer.
        var updatedAt: Date? = nil
        /// Your own Tacit key's address on Bitcoin, followed by itself
        /// (`TacitBitcoin`). Optional, as `updatedAt` is.
        var tacit: Bool? = nil

        /// "...4f4f" — the row form.
        var short: String { WalletStore.shortAddress(address) }

        var stamp: Date { updatedAt ?? .distantPast }
    }

    /// "...4f4f" — the one address-shortening rule, shared with every surface
    /// that shows an address it has no label for.
    ///
    /// TAIL ONLY (2026-08-12, user ruling: "i want any address that is
    /// truncated to be in this format only …XXXX i don't want double
    /// truncation"). It used to be `0x1a2B…4f4f` — cut at BOTH ends, which is
    /// two truncations spelled as one string, and the head is the half that
    /// says least: `0x` is every EVM address and what follows it is whatever
    /// the vanity generator produced. The tail is what distinguishes one
    /// address from another, so it is the half that is kept.
    ///
    /// It is also what stopped the double-truncation cascade. At 13 characters
    /// the old form did not fit the narrow label columns it was handed, so the
    /// system elided it a SECOND time into `0xd889…de…` — an ellipsis inside
    /// an ellipsis, naming nobody (reported on-device; `AgentPanelGrid` carried
    /// a private re-truncation to undo it, now deleted). Five characters fit
    /// everywhere, so nothing downstream has to cut this again.
    ///
    /// Two consequences worth knowing. `AddressSafety.displayForm` keys on
    /// this function on purpose — the display form IS the poisoning risk
    /// surface — so the lookalike check follows automatically and now catches
    /// a twin that matches on the last four alone, which is exactly what the
    /// person can see. And the short form is PERSISTED as a placeholder name
    /// by `WalletStore.add`, so books written before this ruling hold the old
    /// spelling: use `isAutoName(_:for:)`, never `== shortAddress(…)`.
    /// **BARE FOUR, no leading ellipsis** (user ruling, 2026-08-26:
    /// *"if there is no name given for an account it shows last four of the
    /// account not even …xxxx just xxxx"*).
    ///
    /// The ellipsis was doing one job — saying "this is a fragment" — and
    /// nothing that carries this string needs telling: it appears as a rail
    /// caption under a face, as a row's leading identity, or beside a name it
    /// is already the detail for. In every one of those the surrounding UI
    /// already says it is an account. What the character actually cost was the
    /// four glyphs that matter, in a 66pt rail slot, where a label truncates at
    /// roughly nine characters.
    ///
    /// **The poisoning check below is unaffected and that is the point** —
    /// `isAutoName` still keys on this function, so a lookalike matching on the
    /// last four is still caught on exactly the characters the person can see.
    /// Books written before this ruling hold the old spelling, which is why
    /// that helper accepts both.
    /// **THE ELLIPSIS IS BACK** (user 2026-08-27, reversing their own
    /// 2026-08-26 ruling "if it is an address then only has last four digits no
    /// ellipsis").
    ///
    /// The reason is what the short form is FOR. It is never decoration and
    /// never a caption in its own right: at every call site in this app it is
    /// the fallback half of `name(for:) ?? shortAddress(…)`, so it appears
    /// exactly where a NAME would have been. The ellipsis is the one mark that
    /// separates "this has no name, here is the tail of its address" from
    /// "this is called 9a0b" — and without it the app asserts a name nobody
    /// gave, which is a false status in the quietest possible voice.
    ///
    /// The width argument that motivated dropping it does not survive
    /// measurement: `…9a0b` at `label15` is about 34pt inside the rail's 66pt
    /// caption slot.
    ///
    /// **What survives from that ruling is the half that was never about the
    /// ellipsis — NO DOUBLE TRUNCATION.** `0xd889…de…` was the real defect,
    /// an ellipsis arriving twice because two layers each truncated, and
    /// `address-safety-selftest` still counts them: exactly one, never two.
    /// **THREE DOTS, THE TAIL ONLY** (user 2026-10-26): `...9a0b`,
    /// spelled by `AddressTail` — the one shortener every surface shares.
    static func shortAddress(_ address: String) -> String {
        AddressTail.short(address)
    }

    /// Is `name` a placeholder this app generated, rather than something the
    /// person typed?
    ///
    /// `add`/`addBulk` file a bare address under its own short
    /// form so every watched wallet is findable in its own book — a display
    /// fallback, not a name. Three callers need to tell the two apart: the
    /// book's merge (a real ENS name must beat a placeholder), `Verbs`'
    /// wallet-place clause, and `CounterpartyRetitle` (which must never push a
    /// hash into a title). All three compared against `shortAddress` directly
    /// until the tail-only ruling above, which silently broke every one of
    /// them for books already on disk: a stored `0x9a2E…44b1` stopped matching
    /// the new form and started reading as a name the person had chosen. So
    /// the LEGACY spelling is recognised here too, permanently — the entries
    /// are in iCloud on people's devices and nothing rewrites them.
    static func isAutoName(_ name: String, for address: String) -> Bool {
        guard !name.isEmpty else { return false }
        if name == shortAddress(address) { return true }
        guard address.count > 12 else { return false }
        // Books written before a spelling change still hold the OLD placeholder,
        // and a placeholder we no longer recognise reads as a name the person
        // typed — so the wallet would stop being offered a real one. Both dead
        // forms stay listed: the ellipsis-four (to 2026-10-26; and to
        // 2026-08-26) and the pre-2026-08-12 head-and-tail.
        if name == "…\(address.suffix(4))" { return true }
        return name == "\(address.prefix(6))…\(address.suffix(4))"
    }

    /// Bumped when a landed transfer threw out a wallet's holdings window
    /// (`WalletIngest.invalidateHoldings(addresses:)`), so the
    /// Wallet room re-reads the number instead of standing on the old one
    /// until the window ran out.
    var holdingsRevision = 0

    var addresses: [WatchedAddress] {
        didSet {
            persist()
            // A dropped wallet takes its value history with it — watching
            // ended, so the record ends (and re-watching starts honest, at
            // zero history, not a resurrected line with a hole in it).
            let kept = Set(addresses.map { $0.address.lowercased() })
            // With the last wallet go the balance's lines.
            if kept.isEmpty, !oldValue.isEmpty {
                for side in HoldingsLens.allCases {
                    ScratchDefaults.standard.removeObject(forKey: Self.historyKey(Self.sideKey(side)))
                }
            }
            for old in oldValue where !kept.contains(old.address.lowercased()) {
                ScratchDefaults.standard.removeObject(forKey: Self.historyKey(old.address))
                ScratchDefaults.standard.removeObject(forKey: Self.placesKey(old.address))
                // The high-water mark leaves with the watch too — else a
                // re-watch would judge its "new high" against a peak from a
                // prior watch period whose history was already wiped (the same
                // "re-watching starts honest, at zero" rule the history obeys).
                ScratchDefaults.standard.removeObject(forKey: "wallet.high.\(old.address.lowercased())")
                // The approval block cursors leave too — a stale
                // cursor would back-fill the unwatched gap into the feed on
                // re-watch, instead of the silent fresh-baseline seed.
                WalletApprovals.clearCursors(address: old.address)
                // The Peer fill cursor leaves with the watch for the same
                // reason.
                PeerBridge.clearCursor(address: old.address)
                // Privacy Pools' cursor and that wallet's pending-status
                // watchlist leave too — same back-fill reason,
                // plus a stale pending entry would alert for a wallet no
                // longer watched.
                PrivacyPoolsBridge.clearState(address: old.address)
                // Railgun's cursor and its evidence mark leave too
                // — same back-fill reason, plus a stale mark would keep the
                // seat lit for a wallet that's gone.
                RailgunBridge.clearState(address: old.address)
                // MetaMask Card's cursor and its card-account mark leave too
                // (2026-09-20) — same back-fill reason, plus a stale mark would
                // keep the seat lit for a card whose wallet is gone.
                MetaMaskCardBridge.clearState(address: old.address)
                // Plasma One's cursor, role, card and balance.
                PlasmaOneCard.clearState(address: old.address)
                // Morpho's activity cursor and risk buckets leave too
                // (2026-07-21) — same back-fill reason, plus a stale
                // "at-risk" bucket would suppress a real alert on re-watch.
                MorphoDeFi.clearState(address: old.address)
                // Uniswap's activity cursor and range buckets leave too
                // (2026-07-30) — same back-fill reason, plus a stale
                // "out-of-range" bucket would suppress a real re-entry alert
                // on re-watch.
                UniswapLiquidity.clearState(address: old.address)
                // Hyperliquid's position snapshot leaves too (2026-07-30) —
                // a stale snapshot would read every live position back as
                // freshly "opened" on re-watch instead of the honest silent
                // reseed.
                HyperliquidDeFi.clearState(address: old.address)
                // Aerodrome keeps no cursor (both its events are reconciling
                // dueAt rows, read fresh every pass) — but its catalog seat's
                // evidence mark leaves with the watch like every sibling's,
                // or the seat stays lit for a wallet that's gone.
                AerodromeDeFi.clearState(address: old.address)
                // ether.fi Cash's spend cursor and risk bucket leave too
                // (2026-07-31) — same back-fill reason, plus a stale "at-risk"
                // bucket would suppress a real alert on re-watch.
                EtherFiCash.clearState(address: old.address)
                // The unstake queue keeps no cursor (its rows are reconciling
                // dueAt, read fresh every pass) — but the discovered-id cache
                // and walk floor leave with the watch, or a re-watch would
                // trust ids it never re-verified.
                EtherFiUnstake.clearState(address: old.address)
                AztecStaking.clearState(address: old.address)
                // The EIP-7702 delegation baseline leaves too (2026-07-20) —
                // a re-watch should seed fresh, not compare against a
                // delegate state from a prior, unrelated watch period.
                WalletSafety.clearDelegation(address: old.address)
                // Aave's catalog-seat mark leaves too (2026-07-30) — the
                // risk buckets above already reset themselves, this is the
                // seat's own record.
                WalletDeFi.clearSeatEvidence(address: old.address)
                // The gas-spent running total leaves too (2026-07-20) — a
                // re-watch starts the count at zero, honest about what it can
                // actually know.
                WalletGas.clearTotals(address: old.address)
                // The Safe-detection cache leaves too (2026-07-20) — also
                // the only way to recover from a negative result still
                // inside its TTL.
                SafeBridge.clearCache(address: old.address)
                // Bitcoin's pending-confirmation watchlist leaves too
                // (2026-07-27) — same back-fill reason; a no-op for any
                // non-Bitcoin address, like every sibling clear above.
                BitcoinBridge.clearState(address: old.address)
                // Every clear above is passed the TYPED spelling, while the
                // sweeps key their state on the RESOLVED hex — so a wallet
                // watched as "vitalik.eth" leaves its state behind (review,
                // 2026-07-30). Repeat the round for the resolved form when
                // the two differ; each clear is idempotent and a no-op for a
                // key that isn't there. The seats don't depend on this
                // landing (`WalletSeatEvidence.count(in:)` intersects with
                // the live watch list either way) — but a stale cursor still
                // back-fills the unwatched gap on re-watch, which is what
                // every one of these clears exists to prevent.
                if let hex = self.resolvedForm(of: old.address),
                   hex.lowercased() != old.address.lowercased() {
                    WalletApprovals.clearCursors(address: hex)
                    PeerBridge.clearCursor(address: hex)
                    PrivacyPoolsBridge.clearState(address: hex)
                    RailgunBridge.clearState(address: hex)
                    MetaMaskCardBridge.clearState(address: hex)
                    PlasmaOneCard.clearState(address: hex)
                    MorphoDeFi.clearState(address: hex)
                    UniswapLiquidity.clearState(address: hex)
                    HyperliquidDeFi.clearState(address: hex)
                    AerodromeDeFi.clearState(address: hex)
                    WalletSafety.clearDelegation(address: hex)
                    WalletDeFi.clearSeatEvidence(address: hex)
                    WalletGas.clearTotals(address: hex)
                    SafeBridge.clearCache(address: hex)
                    BitcoinBridge.clearState(address: hex)
                }
                // A wallet unwatched HERE has to be remembered as unwatched, or
                // whichever device still holds it pushes it straight back
                // (2026-08-13). Recorded after the mutation but
                // before the push below, which is the ordering that matters —
                // the tombstone has to be in hand when the blob goes up.
                //
                // This also runs for a wallet a MERGE dropped, which is correct
                // and is why it sits in `didSet` rather than at the call sites:
                // every teardown above is equally owed to a watch that ended on
                // another device.
                WalletStoreSync.shared.noteRemoval(Self.mirrorKey(old.address))
                // Its landed rows are owed the same way: queued
                // here under both spellings, taken by
                // `FollowPrune.pruneUnwatchedWallets`, which needs a context
                // this observer does not have.
                noteUnwatched([old.address] + [self.resolvedForm(of: old.address)].compactMap { $0 })
            }
            WalletStoreSync.shared.push()
        }
    }

    // MARK: - Sync (WalletStoreSync's own two doors)

    /// The merge key for one watched wallet — the address AS WATCHED, folded,
    /// and deliberately NOT put through `resolvedForm`.
    ///
    /// `add` keys its `alreadyWatching` check on the RESOLVED form, which is
    /// right there and wrong here: `resolutions` is a LOCAL cache of ENS/SNS
    /// lookups this device happens to have made, so the same wallet keys
    /// differently on two devices depending on which of them has resolved it.
    /// A phone that had resolved `vitalik.eth` would push it under `0xd8da…`,
    /// an iPad that hadn't would hold it under `vitalik.eth`, and the merge —
    /// seeing two keys — would watch one wallet TWICE and charge the watch cap
    /// for both. A merge key must be a pure function of what's stored, or it
    /// isn't an identity.
    ///
    /// The cost is the mirror image and it is far milder: watch a wallet by
    /// hex on one device and by name on the other and they merge as two rows.
    /// `applyMerged` catches that case where it can, and `add`'s own dedupe is
    /// untouched on both devices.
    static func mirrorKey(_ address: String) -> String { dedupeKey(address) }

    /// Addresses this app INVENTED rather than the person choosing: the demo's
    /// three wallets and the DEBUG-only placeholder `init` seeds below.
    ///
    /// **They must never touch iCloud, in either direction (2026-08-28).** The
    /// mirror is a shared key-value store keyed on the app, not on the build, so
    /// a simulator install and a shipped phone write to the SAME place — and
    /// every one of these addresses is minted with `updatedAt: .now`, a stamp
    /// that BEATS a tombstone (`KeyValueMirror.mergeRemote`'s
    /// `deletedHere >= remote.mirrorStamp`). So a demo poured on any device, or
    /// a fresh sim install seeding "Main", pushed fixtures onto the person's
    /// real phone, past the watch cap via `applyMerged`'s grandfathering, and
    /// deleting them there did not stick: the next pour re-minted a newer stamp
    /// and they came back. Reported 2026-08-28 as a real address book holding
    /// "Main", "Everyday", "Savings" and "Hardware" at "6 of 5".
    ///
    /// Named by ADDRESS rather than by a stored flag deliberately: a flag would
    /// have to survive a CloudKit round trip and a decode written before it
    /// existed, and these are invented literals nobody can legitimately watch.
    static let fixtureAddresses: Set<String> = {
        var out = Set(DemoSeedAll.demoWallets.map { dedupeKey($0.address) })
        out.insert(dedupeKey(debugSeedAddress))
        #if DEBUG
        out.insert(dedupeKey(TacitBitcoin.sampleAddress))
        #endif
        return out
    }()

    /// The DEBUG-only wallet `init` plants when there is nothing saved. Spelled
    /// once, here, so the seed and the fixture list cannot drift apart.
    static let debugSeedAddress = "0x1a2B3c4D5e6F70819283a4B5c6D7e8F901234f4f"

    static func isFixture(_ address: String) -> Bool {
        fixtureAddresses.contains(dedupeKey(address))
    }

    /// Whether THIS build/session is entitled to hold fixtures at all — a debug
    /// install that seeds them, or a demo actually running. Everywhere else they
    /// are litter that arrived over the wire, and `applyMerged` sweeps them.
    static var keepsFixtures: Bool {
        DemoState.seedsDemoData || DemoMode.isActive
    }

    /// The watch list keyed for merging — by ADDRESS, never by `WatchedAddress.id`
    /// (see that property).
    ///
    /// Fixtures are withheld, so a demo or a debug seed can never leave this
    /// device — see `fixtureAddresses`.
    var syncSnapshot: [String: WatchedAddress] {
        var out: [String: WatchedAddress] = [:]
        for entry in addresses where !Self.isFixture(entry.address) {
            out[Self.mirrorKey(entry.address)] = entry
        }
        return out
    }

    /// Replaces the watch list with a merged one. Only `WalletStoreSync` calls
    /// this.
    ///
    /// ## Order is preserved, because order MEANS something here
    ///
    /// Unlike the address book — a set of names the UI sorts however it likes —
    /// this list is ordered by the person and the first address leads the wallet
    /// view. So a merge keeps the local order for every address already here and
    /// appends the ones that arrived, stalest first, which is deterministic
    /// across devices and never reshuffles what you were looking at.
    ///
    /// The local `id` is kept for an address already present, so a merge that
    /// changes only a label doesn't churn every row's identity in SwiftUI.
    ///
    /// ## The cap is GRANDFATHERED, not enforced
    ///
    /// Two devices can each watch five different wallets, and their union is
    /// ten against a limit of five. Nothing is evicted: `add` already
    /// says "GRANDFATHERED, never evicted" for an install that predates the
    /// cap, and this is that rule reached by a second road. `canWatchMore`
    /// keeps returning false, so no NEW watch is accepted until the person
    /// drops below five themselves.
    ///
    /// Choosing five winners instead would silently discard a wallet the person
    /// deliberately watched, on a device they weren't holding, with nothing on
    /// screen to say so — the failure this app's honesty rule exists to refuse.
    /// The cost of the other choice is bounded and visible: a few more reads per
    /// foreground until they prune.
    func applyMerged(_ merged: [String: WatchedAddress]) {
        // Fixtures never survive a merge on a build that has no business
        // holding them (see `fixtureAddresses`). This is the half that HEALS a
        // phone already carrying them: `syncSnapshot` stops the leak at the
        // source, but the copies that already landed are only swept here, on
        // the sync that `attach()` runs at launch. Scoped to a build that is
        // not seeding and a demo that is not running, so pouring the demo does
        // not have its own wallets pulled out from under it.
        let sweepFixtures = !Self.keepsFixtures
        var standing: [WatchedAddress] = []
        var taken = Set<String>()
        for entry in addresses {
            let key = Self.mirrorKey(entry.address)
            if sweepFixtures, Self.isFixture(entry.address) {
                taken.insert(key)
                continue
            }
            // Absent from the merge means it was unwatched on another device.
            guard let winner = merged[key] else { continue }
            // Keep OUR id, take THEIR fields.
            standing.append(WatchedAddress(id: entry.id, label: winner.label,
                                           address: winner.address,
                                           updatedAt: winner.updatedAt,
                                           // An older build drops the mark; keep ours.
                                           tacit: winner.tacit ?? entry.tacit))
            taken.insert(key)
        }
        // The same wallet watched by NAME on one device and by HEX on the
        // other arrives under a second key — `mirrorKey` cannot fold those
        // together without a local cache, and deliberately doesn't try (see
        // its doc). Here, where the resolution cache IS available, an arrival
        // that resolves onto a wallet already standing is dropped rather than
        // watched twice. Best-effort by nature: a device that has resolved
        // neither spelling still ends up with two rows, which is visible and
        // removable, unlike a silently doubled cap.
        let standingResolved = Set(standing.map {
            Self.dedupeKey(resolvedForm(of: $0.address) ?? $0.address)
        })
        // Stalest first, then by key so two devices land on the same order for
        // rows that carry no stamp at all.
        let arrivals = merged.filter { !taken.contains($0.key) }
            .sorted { ($0.value.stamp, $0.key) < ($1.value.stamp, $1.key) }
            .map(\.value)
            // A fixture that arrived over the wire is never adopted, whatever
            // its stamp — the rule that makes deleting one STICK, since a
            // re-poured demo mints a newer stamp than the tombstone.
            .filter { !Self.isFixture($0.address) }
            .filter { !standingResolved.contains(
                Self.dedupeKey(resolvedForm(of: $0.address) ?? $0.address)) }
        // `standing` is already in the person's own order and is never re-sorted.
        addresses = standing + arrivals
    }

    /// Which of two versions of one watch stands, or nil when the standing one
    /// does — the watch list's half of the merge rule `AddressBook.newer` states
    /// for the book. Strictly newer wins, so a tie leaves the local row alone.
    static func newer(_ incoming: WatchedAddress, than standing: WatchedAddress?) -> WatchedAddress? {
        guard let standing else { return incoming }
        return incoming.stamp > standing.stamp ? incoming : nil
    }

    // MARK: - Value history (2026-07-14)

    /// One point of a wallet's USD value line — sampled whenever holdings are
    /// really fetched (WalletIngest), at most one per 4 hours, capped at 240
    /// points. Forward-only and honest: history exists from the moment
    /// watching began, sampled as the app is used — never back-filled.
    struct ValueSample: Codable, Equatable {
        let at: Date
        let usd: Double
        /// The wallet's top positions by USD at this moment (symbol → USD),
        /// snapshotted so the combined sheet can attribute a move to a token
        /// ("mostly ETH", 2026-07-15). Optional — samples from before this field
        /// decode with nil (synthesized Codable uses decodeIfPresent for
        /// optionals), so attribution only draws once enough new samples carry it.
        var holdings: [String: Double]? = nil
    }

    /// Internal, not private (2026-08-07) — `DemoSeedAll`'s seed and
    /// `DemoMode`'s staleness re-stamp both need this exact key, and a
    /// literal duplicated a third time is how the two silently drift.
    static func historyKey(_ address: String) -> String {
        "wallet.history.\(address.lowercased())"
    }

    // MARK: - Faces (ENS avatars, 2026-07-15)

    /// Resolved ENS avatar URLs, keyed by lowercased hex address — read by
    /// WalletFace, populated by loadAvatars(). Observed, so a face swaps from
    /// its identicon to the real avatar the moment resolution lands. In-memory
    /// only: avatars are cheap to re-resolve and can change, so nothing
    /// persists (the identicon is always a correct answer meanwhile).
    private(set) var avatarURLs: [String: String] = [:]

    /// The avatar for a hex address, if one resolved — nil means "draw the
    /// identicon", never a broken image.
    func avatarURL(for address: String) -> String? {
        avatarURLs[address.lowercased()]
    }

    /// The demo's bundled faces for named counterparties (2026-08-12).
    ///
    /// `avatarURLs` is `private(set)` and filled only by `loadAvatars()`, an
    /// ENS resolve — so the demo's own people, who have faces in every social
    /// room, were identicons in the one room that names them by name. Owned
    /// here rather than written from `DemoSeedAll` because that is where the
    /// property lives (`demo-selftest.py` check H).
    ///
    /// In-memory like every other entry, so `forgetDemoAvatars` is really only
    /// needed for a demo exit inside one launch; it is spelled anyway, because
    /// "it happens to be ephemeral" is how a seed becomes permanent later.
    func seedDemoAvatars(_ faces: [String: String]) {
        for (address, ref) in faces { avatarURLs[address.lowercased()] = ref }
    }

    func forgetDemoAvatars(_ addresses: [String]) {
        for address in addresses { avatarURLs.removeValue(forKey: address.lowercased()) }
    }

    /// Resolves each watched address's ENS avatar once, filling `avatarURLs`.
    /// Tries the hex first (reverse resolve), then the label when it's an ENS
    /// name (a name resolve carries the avatar even when reverse doesn't).
    /// Skips any address already resolved this launch — ENS.avatar caches
    /// misses too, so a faceless wallet costs one lookup, not one per visit.
    ///
    /// Cached under BOTH the watched spelling AND the resolved hex
    /// (2026-07-23) — a wallet watched by ENS name ("vitalik.eth") showed its
    /// real avatar in the roster/chip strip (which draw `WalletFace` from
    /// `entry.address` directly) but fell back to a bare identicon anywhere a
    /// landed `Thing`'s `walletAddress`/`counterpartyAddress` was the lookup
    /// key instead — those always store the resolved hex, never the ENS
    /// spelling, so the single-key cache missed every time (caught on-device:
    /// the "You" face in a transaction's from/to visualization). Same
    /// `avatarURL(for:)` reader either way; this just makes both spellings
    /// answer.
    @MainActor
    func loadAvatars() async {
        for entry in addresses {
            let key = entry.address.lowercased()
            guard avatarURLs[key] == nil else { continue }
            var found = await ENS.avatar(for: entry.address)
            if found == nil, ENS.looksLikeName(entry.label) {
                found = await ENS.avatar(for: entry.label)
            }
            // A World App wallet's own picture, after ENS — the
            // face a person chose in World App, verified with its username.
            if found == nil, ENS.isHexAddress(entry.address) {
                found = await WorldAppDeFi.username(for: entry.address)?.pictureURL
            }
            guard let found else { continue }
            avatarURLs[key] = found
            if !ENS.isHexAddress(entry.address),
               let hex = await ENS.resolve(entry.address) {
                avatarURLs[hex.lowercased()] = found
            }
        }
    }

    /// **DECODED ONCE PER WRITE, NOT ONCE PER BODY PASS (docs/specs/wallet-perf-spec.md
    /// B1).** The Wallet's crown asked for these on every body evaluation, twice
    /// (the line and the face chips), and each ask decoded up to a thousand
    /// samples, each carrying a holdings map, per wallet. The memo is keyed on
    /// the stored BYTES, not on a revision a writer must remember to bump: the
    /// demo seed, its re-stamp and a probe write this key from outside this
    /// type, and each is seen the moment its bytes differ. Comparing two
    /// `Data` is a length check and a memcmp; the decode it saves is the cost.
    /// Positive and negative alike are safe for the same reason.
    func valueSamples(forAddress address: String) -> [ValueSample] {
        let key = Self.historyKey(address)
        guard let data = ScratchDefaults.standard.data(forKey: key) else { return [] }
        sampleMemoLock.lock()
        if let hit = sampleMemo[key], hit.data == data {
            sampleMemoLock.unlock()
            return hit.samples
        }
        sampleMemoLock.unlock()
        WalletPerf.countSampleDecode()
        let samples = (try? JSONDecoder().decode([ValueSample].self, from: data)) ?? []
        sampleMemoLock.lock()
        sampleMemo[key] = (data, samples)
        sampleMemoLock.unlock()
        return samples
    }

    @ObservationIgnored private let sampleMemoLock = NSLock()
    @ObservationIgnored nonisolated(unsafe) private var sampleMemo: [String: (data: Data, samples: [ValueSample])] = [:]
    @ObservationIgnored nonisolated(unsafe) private var combinedMemo: (lines: [[ValueSample]], value: [ValueSample])?

    /// Every watched wallet's value line merged into ONE portfolio net-worth
    /// series (2026-07-15) — the combined "bundle" line. At each sampled moment
    /// it sums the most recent known value of every wallet (forward-filled from
    /// that wallet's last sample at or before the moment). Forward-only and
    /// honest, exactly like the per-wallet samples it's built from — nothing is
    /// back-filled.
    ///
    /// The series starts only once EVERY watched wallet has a sample (the
    /// latest of the wallets' first-sample times). Before that, a just-added
    /// wallet would contribute nothing and the total would jump the moment it
    /// first prices — a real +millions-% artifact when wallets are watched at
    /// different times (paid for 2026-07-15). Starting at the aligned point
    /// means the line only ever shows the true combined net worth, never a
    /// composition change masquerading as a gain. Empty until at least two such
    /// aligned points exist, so a single-point line never draws.
    /// **YOUR MONEY'S LINE:** your Casberi account's, never a
    /// wallet you follow. Every summary of "your money" reads this one.
    func yourValueSamples() -> [ValueSample] {
        guard let yours = YourAccountDemo.shownAddress else { return [] }
        return combinedValueSamples(only: [yours])
    }

    func combinedValueSamples(only: [String]? = nil) -> [ValueSample] {
        let lines = addresses
            .filter { a in only.map { $0.contains { WalletWatch.sameAddress($0, a.address) } } ?? true }
            .map { valueSamples(forAddress: $0.address) }
            .filter { !$0.isEmpty }
        // The merge is a pure function of the lines, so the last answer stands
        // while they are the same lines (B1). Equal arrays compare element by
        // element, which is the size of the input, never of the merge.
        sampleMemoLock.lock()
        if let hit = combinedMemo, hit.lines == lines {
            sampleMemoLock.unlock()
            return hit.value
        }
        sampleMemoLock.unlock()
        let value = Self.merged(lines)
        sampleMemoLock.lock()
        combinedMemo = (lines, value)
        sampleMemoLock.unlock()
        return value
    }

    /// The combined line: at each moment from the aligned start, each line's
    /// last value at or before it, summed. One forward pass per line (the
    /// moments and every line are in time order), where it was a backward
    /// search per line per moment.
    static func merged(_ lines: [[ValueSample]]) -> [ValueSample] {
        guard !lines.isEmpty, let start = lines.compactMap({ $0.first?.at }).max()
        else { return [] }
        let moments = Set(lines.flatMap { $0.map(\.at) })
            .filter { $0 >= start }
            .sorted()
        guard moments.count >= 2 else { return [] }
        // Sorted copies: the stored lines are appended in time order, but the
        // forward pass must not depend on that.
        let sortedLines = lines.map { $0.sorted { $0.at < $1.at } }
        var cursor = Array(repeating: -1, count: sortedLines.count)
        return moments.map { moment in
            var total = 0.0
            for i in sortedLines.indices {
                let line = sortedLines[i]
                while cursor[i] + 1 < line.count, line[cursor[i] + 1].at <= moment { cursor[i] += 1 }
                if cursor[i] >= 0 { total += line[cursor[i]].usd }
            }
            return ValueSample(at: moment, usd: total)
        }
    }

    /// The moments behind `combinedValueSamples()` — the WHEN of each point,
    /// so a chart drawn off that line can place things that happened in real
    /// time (a transaction) against it. Same series, same rules.
    func combinedSampleDates() -> [Date] { combinedValueSamples().map(\.at) }

    /// The combined move attributed by TOKEN, or one wallet's, or (nil) for all
    /// together — the scoped twin (2026-07-21), so the Wallet feed's "what
    /// moved" whisper can speak in whatever scope the switcher is standing in.
    /// A single-wallet scope needs no alignment across wallets, but goes
    /// through the identical path so the two can never diverge on what counts.
    ///
    /// `since` narrows the window to a recent stretch (the day brief's own
    /// anchor) — the start moves forward to the last snapshot at or
    /// before that date, but NEVER earlier than the cross-wallet alignment
    /// point, so a scoped read keeps the guarantee that a composition change
    /// can't masquerade as a move. nil (the default) reads the whole line, the
    /// behavior every existing caller already depends on.
    func holdingsDeltas(forAddress scope: String?,
                        since: Date? = nil) -> [(symbol: String, delta: Double)] {
        let watched = scope.map { s in addresses.filter { WalletWatch.sameAddress($0.address, s) } }
            ?? addresses
        let lines = watched
            .map { valueSamples(forAddress: $0.address).filter { $0.holdings != nil } }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty,
              let aligned = lines.compactMap({ $0.first?.at }).max(),
              let end = lines.compactMap({ $0.last?.at }).max()
        else { return [] }
        // The latest snapshot at or before `since`, across every line — the
        // day-scoped anchor, floored at the alignment point.
        let windowed = since.flatMap { cutoff in
            lines.compactMap { $0.last(where: { $0.at <= cutoff })?.at }.max()
        }
        let start = max(aligned, windowed ?? aligned)
        guard end > start else { return [] }
        func merged(at moment: Date) -> [String: Double] {
            var total: [String: Double] = [:]
            for samples in lines {
                guard let s = samples.last(where: { $0.at <= moment }),
                      let h = s.holdings else { continue }
                for (sym, usd) in h { total[sym, default: 0] += usd }
            }
            return total
        }
        let firstMap = merged(at: start)
        let lastMap = merged(at: end)
        let symbols = Set(firstMap.keys).union(lastMap.keys)
        return symbols
            .map { (symbol: $0, delta: (lastMap[$0] ?? 0) - (firstMap[$0] ?? 0)) }
            .filter { abs($0.delta) >= 1 }
            .sorted { abs($0.delta) > abs($1.delta) }
    }

    /// How long the line keeps FULL 4-hourly resolution. Older than this and a
    /// day's worth of points collapses to one — see `thinned`.
    static let fullResolutionDays = 30
    /// The hard ceiling, a backstop rather than the working limit: with the
    /// recent month at 4h (about 180 points) and everything before it at one a
    /// day, this holds well over two years.
    static let sampleCap = 1000

    /// Ages the history instead of truncating it.
    ///
    /// This used to be `if samples.count > 240 { removeFirst(…) }`, which with
    /// the 4-hour throttle is a hard **40-day** ceiling — so the "watched"
    /// window chip quietly meant "the last 40 days" for anyone who had been
    /// watching longer, and the beginning of their history was dropped with no
    /// sign it had ever existed. A person's first year of holding something is
    /// exactly the span worth keeping.
    ///
    /// Recent history keeps every point, because that is what the sparkline and
    /// the 7d/30d windows actually draw. Beyond the window each calendar day
    /// collapses to its LAST sample — closing value, the convention every price
    /// chart uses, and the sample most likely to carry `holdings` (the newest
    /// pass wrote it). Only then does the cap apply, and reaching it now means
    /// years rather than weeks.
    static func thinned(_ samples: [ValueSample]) -> [ValueSample] {
        guard let newest = samples.last?.at else { return samples }
        let cal = Calendar.current
        let cutoff = cal.date(byAdding: .day, value: -fullResolutionDays, to: newest) ?? newest
        var kept: [ValueSample] = []
        var lastOldDay: Date?
        for sample in samples {
            guard sample.at < cutoff else { kept.append(sample); continue }
            let day = cal.startOfDay(for: sample.at)
            // Same day as the previous old sample → replace it, so the one that
            // survives is the day's last.
            if lastOldDay == day { kept.removeLast() }
            kept.append(sample)
            lastOldDay = day
        }
        if kept.count > sampleCap { kept.removeFirst(kept.count - sampleCap) }
        return kept
    }

    /// Appends a sample unless one landed in the last 4 hours — holdings
    /// refresh every foreground, and a line of near-identical minutes-apart
    /// points is noise, not history. Main-actor because its only caller
    /// (WalletIngest) already is.
    @MainActor
    func recordSample(address: String, totalUSD: Double, holdings: [String: Double] = [:]) {
        var samples = valueSamples(forAddress: address)
        if let last = samples.last, Date.now.timeIntervalSince(last.at) < 4 * 3600 { return }
        samples.append(ValueSample(at: .now, usd: totalUSD,
                                   holdings: holdings.isEmpty ? nil : holdings))
        samples = Self.thinned(samples)
        if let data = try? JSONEncoder().encode(samples) {
            ScratchDefaults.standard.set(data, forKey: Self.historyKey(address))
        }
    }

    // MARK: - Where the last live read found each token

    /// Symbol → contract key ("base-mainnet:0x…") → dollars, of the last live
    /// read alone. A sample keeps symbols only, so a last-known reading had no
    /// networks: public tokens stood under "Other", and Robinhood had no row.
    typealias Places = [String: [String: Double]]
    static func placesKey(_ address: String) -> String { "wallet.places.\(address.lowercased())" }

    @MainActor
    func keepPlaces(_ places: Places, forAddress address: String) {
        guard !places.isEmpty, let data = try? JSONEncoder().encode(places) else { return }
        ScratchDefaults.standard.set(data, forKey: Self.placesKey(address))
    }

    func places(forAddress address: String) -> Places {
        ScratchDefaults.standard.data(forKey: Self.placesKey(address))
            .flatMap { try? JSONDecoder().decode(Places.self, from: $0) } ?? [:]
    }

    // MARK: - The balance's own lines

    /// **HOME'S BALANCE, RECORDED, AND ITS TWO SIDES (2026-12-16: the line
    /// follows All, Private and Public).** A wallet's history is what its
    /// chain read priced, so the combined line never held private or linked
    /// money. These are the figures Home prints, kept forward only, through a
    /// wallet line's own throttle and thinning. A key is never an address, so
    /// no watch, unwatch or combined read meets it.
    static func sideKey(_ side: HoldingsLens) -> String { "side." + side.rawValue }

    /// What Home printed for one side.
    typealias Sides = [HoldingsLens: Double]

    func balanceSamples(_ side: HoldingsLens = .all, wallets: () -> [ValueSample] = { [] }) -> [ValueSample] {
        if DemoMode.isActive { return demoBalanceSamples(side) }
        // All is Private and Public together. Its own record counted linked
        // accounts until they left the balance, so it is summed from the two
        // sides: the line has no step on the day they left.
        if side == .all {
            return Self.summed(public: balanceSamples(.publicly, wallets: wallets),
                               private: valueSamples(forAddress: Self.sideKey(.privately)))
        }
        let kept = valueSamples(forAddress: Self.sideKey(side))
        guard side == .publicly else { return kept }
        // Public is older than its own record: the wallets' line is its
        // history while the two say the same money.
        let line = wallets()
        guard let end = line.last?.usd, let now = offeredSides[side] ?? kept.last?.usd, now > 0,
              abs(end - now) / now < 0.05 else { return kept }
        return line
    }

    /// Public's line with what was private at each of its moments added:
    /// the last private figure read at or before it, none before the first.
    /// Public's whole history stands, so All is never shorter than Public.
    /// One pass over the two, each in the order it was recorded.
    static func summed(public pub: [ValueSample], private priv: [ValueSample]) -> [ValueSample] {
        var i = 0
        var held = 0.0
        return pub.map { p in
            while i < priv.count, priv[i].at <= p.at { held = priv[i].usd; i += 1 }
            return ValueSample(at: p.at, usd: p.usd + held)
        }
    }

    /// Home's last figures, held in memory only: on the demo the defaults are
    /// the person's own, so nothing of them is recorded.
    private var offeredSides: Sides = [:]

    /// The demo's lines take the shape of its wallets' line, scaled to end
    /// on Home's figures (user, 2026-12-05: "there is no balance line").
    private func demoBalanceSamples(_ side: HoldingsLens) -> [ValueSample] {
        let line = combinedValueSamples()
        guard let end = offeredSides[side], end > 0, let last = line.last?.usd, last > 0 else { return [] }
        return line.map { ValueSample(at: $0.at, usd: $0.usd * end / last) }
    }

    /// How long Home's figures must stand before they are a reading. A launch
    /// prints public money first and each private place as its own read
    /// lands; a sample taken between them would draw a dip that never was.
    static let balanceSettle: Duration = .seconds(30)

    /// Home's figures, offered as they change: the last ones standing after
    /// `balanceSettle` are recorded, an earlier offer is dropped. Never the
    /// demo's, whose defaults are the person's own; and never one a locked
    /// phone held past its time, an old figure under a new date.
    @MainActor
    func offerBalance(_ sides: Sides) {
        balanceOffer?.cancel()
        if offeredSides != sides { offeredSides = sides }
        guard !DemoMode.isActive else { return }
        let offered = Date.now
        balanceOffer = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.balanceSettle)
            guard !Task.isCancelled, !DemoMode.isActive, Date.now.timeIntervalSince(offered) < 90 else { return }
            for (side, usd) in sides { self?.recordSample(address: Self.sideKey(side), totalUSD: usd) }
        }
    }

    /// The name a Wallet transaction's row shows when more than one address
    /// is watched. Matched by exact string OR through the resolution cache —
    /// an ENS/SNS-named watch lands its things stamped with the RESOLVED hex
    /// (WalletIngest resolves before reading), so a raw compare missed every
    /// one of them. The old behavior ("no label then, never a wrong one") was
    /// an accepted degradation for a label; the same mismatch silently
    /// EMPTIED the scoped feed, which forced the real fix (2026-07-20).
    func label(forAddress address: String?) -> String? {
        guard let address, addresses.count > 1,
              let match = addresses.first(where: {
                  WalletWatch.sameAddress($0.address, address)
                      || resolvedForm(of: $0.address).map { WalletWatch.sameAddress($0, address) } == true
              })
        else { return nil }
        return displayName(for: match)
    }

    // MARK: - Resolution cache (2026-07-20)

    /// watched spelling → resolved on-chain address ("vitalik.eth" →
    /// "0xd8dA…6045"), filled as `WalletIngest.resolvedAddresses` runs — so
    /// by the time any landed thing exists to filter, its wallet's resolution
    /// has been seen at least once. Persisted: a fresh launch filters
    /// correctly before its first network read.
    @ObservationIgnored
    private var resolutions: [String: String] =
        ScratchDefaults.standard.dictionary(forKey: "wallet.resolutions") as? [String: String] ?? [:]

    func noteResolution(_ watched: String, resolved: String) {
        guard watched != resolved, resolutions[watched] != resolved else { return }
        resolutions[watched] = resolved
        ScratchDefaults.standard.set(resolutions, forKey: "wallet.resolutions")
        // The book keys on identity, not spelling — a name and the
        // address it stands for are one entry, and this is the moment the two
        // forms meet. Folds any row already standing under the name.
        AddressBook.shared.noteResolution(watched, resolved: resolved)
    }

    func resolvedForm(of watched: String) -> String? {
        resolutions[watched]
    }

    // MARK: - What you follow, as rows spell it

    /// Every followed wallet as an address, in the person's order: the hex
    /// itself, or the hex a name resolved to; lowercased. A name not yet
    /// resolved is left out (see `everyNameResolved`).
    var followedAddresses: [String] {
        var out: [String] = []
        for entry in addresses {
            let form = ENS.isHexAddress(entry.address) ? entry.address : (resolutions[entry.address] ?? "")
            let lower = form.lowercased()
            if !lower.isEmpty, !out.contains(lower) { out.append(lower) }
        }
        return out
    }

    /// Every spelling of every followed wallet, typed and resolved,
    /// lowercased — what a row's `walletAddress` is matched against.
    func followedForms() -> Set<String> {
        var out = Set<String>()
        for entry in addresses {
            out.insert(entry.address.lowercased())
            if let hex = resolutions[entry.address] { out.insert(hex.lowercased()) }
        }
        return out
    }

    /// False while a followed name ("vitalik.eth") has no resolution on this
    /// device: rows carry the hex, so anything that removes what nobody
    /// follows must wait, or it would take that wallet's own.
    var everyNameResolved: Bool {
        addresses.allSatisfy { entry in
            !entry.address.contains(".") || resolutions[entry.address] != nil
        }
    }

    // MARK: - Unwatched, rows still landed

    /// Every spelling of a wallet that stopped being watched, until
    /// `FollowPrune.pruneUnwatchedWallets` takes its rows. Filled in
    /// `addresses.didSet`, the one door every removal passes: the book's
    /// unfollow, the account page's swipe and its disconnect, and an iCloud
    /// merge. Only the first of those pruned before, and it compared the
    /// TYPED spelling against rows stamped with the resolved hex, so a wallet
    /// watched as "vitalik.eth" kept every row, its Safe queue included.
    private static let unwatchedKey = "wallet.unwatched.pending"

    private func noteUnwatched(_ forms: [String]) {
        var pending = ScratchDefaults.standard.stringArray(forKey: Self.unwatchedKey) ?? []
        for form in forms where !pending.contains(form) { pending.append(form) }
        ScratchDefaults.standard.set(pending, forKey: Self.unwatchedKey)
    }

    /// The spellings whose rows should leave: the queue, plus every name this
    /// device resolved and no longer watches, with its hex. The second half
    /// clears the rows the old prune left behind; it converges, because
    /// `forgetUnwatched` drops those names once their rows are gone.
    func unwatchedForms() -> [String] {
        var forms = ScratchDefaults.standard.stringArray(forKey: Self.unwatchedKey) ?? []
        let watched = Set(addresses.map(\.address))
        for (name, hex) in resolutions where !watched.contains(name) {
            for form in [name, hex] where !forms.contains(form) { forms.append(form) }
        }
        return forms
    }

    /// After the prune: the queue empties, and an unwatched name's resolution
    /// goes with it. A name watched again keeps its resolution.
    func forgetUnwatched(_ forms: [String]) {
        let taken = Set(forms)
        let left = (ScratchDefaults.standard.stringArray(forKey: Self.unwatchedKey) ?? [])
            .filter { !taken.contains($0) }
        ScratchDefaults.standard.set(left, forKey: Self.unwatchedKey)
        let watched = Set(addresses.map(\.address))
        let before = resolutions.count
        resolutions = resolutions.filter { watched.contains($0.key) || !taken.contains($0.key) }
        if resolutions.count != before {
            ScratchDefaults.standard.set(resolutions, forKey: "wallet.resolutions")
        }
    }

    /// Does a landed thing's stamped address belong to the given scope?
    /// Things carry the RESOLVED hex; a scope is the WATCHED spelling — so
    /// this matches raw-vs-raw first (a hex-watched wallet), then through
    /// the cache (an ENS/SNS-watched one). The bug this fixes: scoping the
    /// feed to "vitalik.eth" compared the name against stamped hex, matched
    /// nothing, and showed "Nothing from Wallet yet" over a corpus full of
    /// that wallet's own transactions (caught on camera, 2026-07-20).
    /// Whether `address` is one of the wallets you watch: a
    /// transfer between two of them is a move between your own wallets.
    func watches(_ address: String?) -> Bool {
        guard let address, !address.isEmpty else { return false }
        return addresses.contains { scopeMatches(address, scope: $0.address) }
    }

    func scopeMatches(_ stored: String?, scope: String) -> Bool {
        guard let stored else { return false }
        if WalletWatch.sameAddress(stored, scope) { return true }
        if let hex = resolvedForm(of: scope), WalletWatch.sameAddress(stored, hex) { return true }
        return false
    }

    /// Whether `addresses` stands on the saved list (the
    /// lesson). iOS can start the app before the phone's first unlock, when
    /// the defaults read as empty: the Wallet then knew no account, not even
    /// yours, until a relaunch (user: "it's like it doesn't even register i
    /// have an account", "i have to restart the app a few times"), and any
    /// write in that state would have saved the empty list over yours. An
    /// unhydrated store writes nothing until it has read the disk again.
    private var hydrated = true
    @ObservationIgnored private var unlockWatch: NSObjectProtocol?

    private static func savedList() -> [WatchedAddress]? {
        guard let data = ScratchDefaults.standard.data(forKey: key),
              let saved = try? JSONDecoder().decode([WatchedAddress].self, from: data) else { return nil }
        return saved
    }

    /// Whether the saved list can be read now: the phone has been unlocked
    /// since it started. Asked on the main thread, where every write to
    /// this store happens; elsewhere it answers yes.
    private static var defaultsReadable: Bool {
        guard Thread.isMainThread else { return true }
        return MainActor.assumeIsolated { UIApplication.shared.isProtectedDataAvailable }
    }

    /// Reads the saved list once it can be read, keeping any wallet this run
    /// added before then, and puts your account back. Called
    /// before every write, at every foreground sweep and when the phone
    /// unlocks.
    func hydrateIfNeeded() {
        guard !hydrated, Self.defaultsReadable else { return }
        hydrated = true
        if let saved = Self.savedList() {
            let have = Set(saved.map { $0.address.lowercased() })
            addresses = saved + addresses.filter { !have.contains($0.address.lowercased()) }
        }
        keepYourAccount()
    }

    private init() {
        if let saved = Self.savedList() {
            addresses = saved
        } else if DemoState.seedsDemoData {
            // The demo bridge's status line names this address — keep them in step.
            addresses = [WatchedAddress(label: "Main", address: Self.debugSeedAddress)]
        } else {
            addresses = []
            // Empty because the phone is still locked is not empty.
            if !Self.defaultsReadable {
                hydrated = false
                unlockWatch = NotificationCenter.default.addObserver(
                    forName: UIApplication.protectedDataDidBecomeAvailableNotification,
                    object: nil, queue: .main) { _ in
                        MainActor.assumeIsolated { WalletStore.shared.hydrateIfNeeded() }
                    }
            }
        }
        // The iCloud mirror, one runloop turn later — `attach`
        // reads `WalletStore.shared`, which does not exist until this
        // initializer returns. `AddressBook`'s own init does the same for the
        // same reason.
        DispatchQueue.main.async {
            WalletStoreSync.shared.attach()
            WalletStore.shared.keepYourAccount()
        }
    }

    /// **YOUR ACCOUNT IS ALWAYS FOLLOWED.** Create and recover
    /// add it, but a full list refused the add and nothing said so: its
    /// balance, moves and approvals never reached the Wallet, so Security had
    /// nothing to revoke. Every launch puts it back if it is missing.
    func keepYourAccount() {
        guard let account = YourAccountKey.address else { return }
        guard let kept = addresses.first(where: { WalletWatch.sameAddress($0.address, account) }) else {
            outcome(ofAdding: account, label: Self.yourAccountName)
            return
        }
        // Named "Your account" earlier; a name you gave it stays.
        if kept.label == "Your account" || kept.label == String(localized: "Your account") {
            rename(kept.id, to: Self.yourAccountName)
        }
    }

    /// **YOUR ACCOUNT IS NAMED YOU (user: "shouldn't the name be
    /// you").** The name it is followed under until you give it one, as the
    /// tab bar's face is You.
    static var yourAccountName: String { String(localized: "You") }

    /// Your own account is not a wallet you follow: the limit never counts it
    /// and never refuses it.
    private func isYourAccount(_ address: String) -> Bool {
        YourAccountKey.address.map { WalletWatch.sameAddress($0, address) } ?? false
    }

    /// The form two watched addresses are COMPARED in — never the form one is
    /// stored in.
    ///
    /// Normalises per family, and the asymmetry is load-bearing (2026-07-16).
    /// An EVM address is hex whose case is an EIP-55 checksum, not identity:
    /// the same wallet arrives cased differently from different sources and
    /// must collapse to one row. A Solana address is base58, where case IS
    /// identity — lowercasing it can fold two genuinely different wallets
    /// together and silently discard the second. So lowercase only what is
    /// provably hex, and leave everything else exactly as it came.
    private static func dedupeKey(_ address: String) -> String {
        ENS.isHexAddress(address) ? address.lowercased() : address
    }

    // MARK: - The watch cap (2026-07-21)

    /// How many wallets may be WATCHED at once. Watching is the expensive tier
    /// — a Zerion transactions call plus a share of the Portfolio holdings read
    /// per wallet on every foreground, forever, against a key shipped in the
    /// binary and shared by everyone. Naming an address stays unlimited
    /// (`AddressBook`), which is what makes this cap livable: the person
    /// tracking twenty addresses names twenty and watches their five.
    ///
    /// Five is also where the room's own design already tops out — the
    /// switcher chips crowd past six, and the combined line only starts once
    /// EVERY watched wallet has an aligned sample, so each extra wallet is one
    /// more thing that can stall the crown feature.
    static let watchLimit = 5

    /// Room for another watch? False when the list is full — the doors read
    /// this to STATE the limit up front rather than letting a person fill in a
    /// field that will refuse them (the dead-control rule).
    var canWatchMore: Bool { followed.count < Self.watchLimit }

    /// The wallets the limit counts: every watch but your own account and
    /// Tacit's on Bitcoin, which nobody added.
    var followed: [WatchedAddress] { addresses.filter { !isYourAccount($0.address) && $0.tacit != true } }

    /// Why an add didn't take, so a door can say the true thing.
    enum AddOutcome: Equatable {
        case added
        case alreadyWatching
        case limitReached
        case invalid
    }

    /// Adds a pasted address. Light validation only — an address is public
    /// data and a bad one simply never produces things.
    ///
    /// The ONE choke point for the cap: every door (paste, ENS, `.sol`,
    /// WalletConnect, a Farcaster profile, the address card's toggle, the
    /// probe hooks) already funnels through here, so the limit can't be
    /// side-stepped by adding a new entry point later.
    ///
    /// GRANDFATHERED, never evicted: an install already past the limit keeps
    /// every wallet it has and simply can't add more. Silently dropping
    /// someone's sixth wallet would delete their data to enforce our cost
    /// policy.
    @discardableResult
    func add(_ raw: String, label: String = "") -> Bool {
        outcome(ofAdding: raw, label: label) == .added
    }

    /// The same add, reporting WHY when it refuses — for doors that word the
    /// refusal (`add` keeps its Bool for the many call sites that only branch).
    @discardableResult
    func outcome(ofAdding raw: String, label: String = "") -> AddOutcome {
        let addr = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard addr.count >= 6, !TronAddress.isAddress(addr) else { return .invalid }
        // Two spellings, one wallet (2026-07-25): "vitalik.eth" and the hex it
        // resolves to are the same watch, so BOTH sides compare in their
        // resolved form. Without this, the field (which resolves before
        // adding) and a door that watches the raw name (a probe hook, a
        // starred book row) could each land the same wallet once.
        let key = Self.dedupeKey(resolvedForm(of: addr) ?? addr)
        guard !addresses.contains(where: {
            Self.dedupeKey(resolvedForm(of: $0.address) ?? $0.address) == key
        }) else { return .alreadyWatching }
        // Tacit's own address on Bitcoin, followed again by hand or by Undo.
        if TacitBitcoin.wasLeft(addr) {
            TacitBitcoin.setLeft(addr, false)
            followTacitOnBitcoin(addr, label: label)
            return .added
        }
        guard canWatchMore || isYourAccount(addr) else { return .limitReached }
        addresses.append(WatchedAddress(label: label, address: addr, updatedAt: .now))
        // A watched wallet is ALWAYS a book entry too (2026-07-24, user: "if
        // you watch one, it should automatically be in your address book").
        // This used to skip an unnamed watch (a raw hex paste with no ENS
        // name) entirely — reasoned at the time as "the person names it when
        // they mean to", but the actual result was a watched wallet that
        // silently didn't show up in its own book, which read as a bug, not
        // a choice. A blank label gets the same short-address fallback
        // `AddressBook.addBulk` already uses for a bare pasted address, so
        // every watched wallet is findable in one list from the moment it's
        // watched — renaming it later is one tap either way.
        let bookName = label.trimmingCharacters(in: .whitespacesAndNewlines)
        AddressBook.shared.setName(bookName.isEmpty ? Self.shortAddress(addr) : bookName,
                                   for: addr, kind: .wallet)
        // ITS FACE, NOW (2026-08-28, user: *"i'm also just adding a new wallet
        // and my avatar for ens doesn't show"*).
        //
        // `loadAvatars()` had ONE live caller — `BridgeRefresh`'s foreground
        // sweep — so a wallet added while the app was open wore a bare
        // identicon until the next background→foreground cycle, which on a
        // session where you add a wallet and stay put never comes. The moment
        // somebody adds a wallet is the moment they are looking at it.
        //
        // (`ENS.swift`'s own doc still says `WalletScreen.onAppear` calls this;
        // that call is gone, and this is the door that replaces it — an add is
        // a better trigger than a screen visit anyway, since the roster, the
        // rail and the book all draw the face without anyone opening Wallet.)
        //
        // Cheap and self-limiting: `loadAvatars` skips every address already
        // resolved this launch and `ENS.avatar` caches misses too, so this
        // costs exactly one lookup for the wallet just added.
        Task { @MainActor in await loadAvatars() }
        return .added
    }

    /// Follows your Tacit key's address on Bitcoin. No limit, and no address
    /// book entry: nobody is meant to be paid there from here. One you
    /// already follow keeps your name for it and takes the mark.
    func followTacitOnBitcoin(_ address: String, label: String = "") {
        if let i = addresses.firstIndex(where: { WalletWatch.sameAddress($0.address, address) }) {
            if addresses[i].tacit != true { addresses[i].tacit = true }
            return
        }
        addresses.append(WatchedAddress(label: label.isEmpty ? String(localized: "Tacit on Bitcoin") : label,
                                        address: address, updatedAt: .now, tacit: true))
    }

    /// Tacit was forgotten: its address goes, and is not one you unfollowed.
    func dropTacitOnBitcoin() {
        let gone = addresses.filter { $0.tacit == true }.map(\.address)
        guard !gone.isEmpty else { return }
        addresses.removeAll { $0.tacit == true }
        let kept = Set(UserDefaults.standard.stringArray(forKey: Self.tacitForgottenKey) ?? [])
        UserDefaults.standard.set(kept.union(gone.map { $0.lowercased() }).sorted(), forKey: Self.tacitForgottenKey)
    }

    private static let tacitForgottenKey = "tacit.bitcoin.forgotten.v1"

    /// Whether another device stopped following this address. A removal that
    /// was Tacit being forgotten here is not one.
    func wasUnfollowedElsewhere(_ address: String) -> Bool {
        guard !addresses.contains(where: { WalletWatch.sameAddress($0.address, address) }) else { return false }
        return WalletStoreSync.shared.wasRemoved(Self.mirrorKey(address))
            && !(UserDefaults.standard.stringArray(forKey: Self.tacitForgottenKey) ?? []).contains(address.lowercased())
    }

    func remove(at offsets: IndexSet) {
        // Stopping is yours to say once: Tacit opening never brings it back.
        for i in offsets where addresses.indices.contains(i) && addresses[i].tacit == true {
            TacitBitcoin.setLeft(addresses[i].address, true)
        }
        addresses.remove(atOffsets: offsets)
        // An unwatch really forgets: NFT picks are filed per wallet,
        // so leaving them behind would silently restore a previous life's shelf
        // if the same address is ever watched again — and would grow the book
        // forever behind a 5-wallet cap.
        let remaining = addresses.map(\.address)
        Task { @MainActor in WalletNFTStore.shared.retain(wallets: remaining) }
    }

    func move(from source: IndexSet, to destination: Int) {
        addresses.move(fromOffsets: source, toOffset: destination)
    }

    /// Renames a watched wallet — the missing half of the label story: an
    /// ENS add sets the label automatically, but a raw-hex watch had no way
    /// to ever become "Cold" or "Trading" (a real gap in a multi-wallet
    /// world, where every surface — feed tags, treemap eyebrows, self-
    /// transfer titles — leans on this label the moment more than one
    /// wallet is watched). Empty clears back to the address-only display.
    func rename(_ id: WatchedAddress.ID, to label: String) {
        guard let i = addresses.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        addresses[i].label = trimmed
        addresses[i].updatedAt = .now
        // Through to the book: renaming a watched wallet renames
        // the ADDRESS, so the name outlives the watch and every surface — feed
        // tags, transfer titles, the switcher — keeps reading one word.
        // A blank rename falls back to the short-address name rather than
        // passing "" through — `setName("")` REMOVES the entry, and a watched
        // wallet is always a book entry (`add`'s own invariant); the alert's
        // "a blank name shows the address instead" promise depends on this.
        let addr = addresses[i].address
        AddressBook.shared.setName(trimmed.isEmpty ? Self.shortAddress(addr) : trimmed,
                                   for: addr, kind: .wallet)
    }

    /// The name for a watched wallet, book first. The stored `label` remains
    /// the fallback so installs that predate the book (and probe hooks that
    /// set a label directly) still read correctly.
    func displayName(for entry: WatchedAddress) -> String {
        AddressBook.shared.name(for: entry.address)
            ?? (entry.label.isEmpty ? entry.short : entry.label)
    }

    /// The name for the watched wallet a LANDED thing belongs to (2026-07-31,
    /// a follow-up) — for a surface holding a thing's stamped address
    /// that needs to say whose wallet it is.
    ///
    /// Things carry the RESOLVED hex while the roster holds the watched
    /// spelling, so this goes through `scopeMatches` rather than comparing
    /// raw strings — the exact mismatch that once emptied an ENS-watched
    /// wallet's scoped feed. nil when the address belongs to no watched
    /// wallet, so a caller states nothing rather than guessing.
    func displayName(forStored stored: String?) -> String? {
        guard let stored, !stored.isEmpty else { return nil }
        guard let entry = addresses.first(where: { scopeMatches(stored, scope: $0.address) })
        else { return nil }
        return displayName(for: entry)
    }

    /// The name for a wallet named in its WATCHED spelling — what
    /// `WalletWarning.address` carries. Same nil-rather-than-guess contract as
    /// `displayName(forStored:)`; the two exist separately because the two
    /// callers genuinely hold different forms of an address.
    func displayName(forWatched watched: String?) -> String? {
        guard let watched, !watched.isEmpty else { return nil }
        guard let entry = addresses.first(where: { WalletWatch.sameAddress($0.address, watched) })
        else { return nil }
        return displayName(for: entry)
    }

    private func persist() {
        hydrateIfNeeded()
        guard hydrated else { return }
        if let data = try? JSONEncoder().encode(addresses) {
            ScratchDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
