import CryptoKit
import Foundation
import SwiftData

/// Safe (formerly Gnosis Safe) multisig support (2026-07-20, extended
/// 2026-07-30) — three ways a watched wallet touches a Safe, all keyless
/// against Safe's own Transaction Service, all riding `WalletIngest.refresh`
/// exactly like approvals (no separate connect step, "watching is
/// consent"):
///
/// (1) The watched address IS a Safe — its pending queue lands as things
///     ("2 of 3 signatures collected on a transfer"); the sheet card
///     re-reads live confirmation counts.
/// (2) The watched address is a SIGNER on a Safe it doesn't itself watch
///     (2026-07-30) — `/owners/{eoa}/safes/` finds every Safe naming that
///     address as an owner, on every active chain. This is the common case
///     (a person watches their own EOA, not the multisig), but the endpoint
///     answers for ANY address ever named an owner at deployment — nothing
///     requires that owner's consent, so a spam-deployed decoy naming a
///     stranger is free to create. Surfaced only when the candidate Safe has
///     both a non-empty pending queue AND `nonce > 0` (it has actually
///     executed something) — a decoy nobody funds or uses fails one of the
///     two for free, so this stays a real-signal filter, not a guess.
/// (3) Either kind of Safe's OWN CONFIGURATION changing — a new/removed
///     owner, a changed threshold, a newly enabled module or guard — lands
///     as its own alert, on change only (`WalletSafety`'s delegation-cursor
///     idiom: seed the baseline silently on first sight, alert on drift).
///     A module in particular can move funds outside the threshold
///     entirely, so this is the highest-stakes fact this bridge can state.
///
/// Verified live (2026-07-20, curl against the real API, not from docs
/// prose): the base URL migrated off the old per-chain
/// `safe-transaction-<network>.safe.global` subdomains to
/// `api.safe.global/tx-service/<seg>/...`; `seg` is a Safe-internal short
/// name, NOT always the chain's EIP-3770 shortName — Polygon is `pol`, not
/// `matic`. Keyless access works (capped at 2 RPS on the free tier).
///
/// The Safe WEB APP's door-URL chain-prefix was originally omitted rather
/// than guessed (only "eth" had been confirmed live). It is no longer a
/// guess: every `shortName` below is read from Safe's own config service
/// (2026-07-30), `safeAppURL` builds the queue link from it, and since
/// 2026-07-31 `pendingCounts` hands that link to the Worth-a-look
/// row that asks a person to go sign something — which until then named the
/// Safe app in a sentence and offered no way to reach it.
///
/// Re-verified live 2026-07-30 while adding (2)/(3): `/owners/{addr}/safes`
/// answers per chain (vitalik.eth: 59 on eth, more on base — overwhelmingly
/// NOT his, confirming the spam-decoy risk above is real, not theoretical);
/// `/safes/{addr}` carries `nonce`/`threshold`/`owners`/`modules`/`guard`;
/// a single transaction can be read by its hash (the original bridge assumed
/// it might not and always re-fetched the whole queue instead); and Gnosis
/// Chain answers cleanly — not previously in this bridge's chain list despite
/// Gnosis Pay accounts being Safes themselves.
///
/// Those four reads left `api.safe.global` for Safe's Client Gateway on
/// 2026-09-17 — same facts, same four questions, a host with no
/// shared monthly pool. `SafeGatewayShape` is the whole translation.
///
/// Three enrichments (2026-08-11), all keyless, no new endpoint:
/// (4) Row titles now name an AMOUNT ("a transfer of 1,500 USDC to
///     alice.eth") when the target token's symbol/decimals are cached
///     (`prefetchFacts`, riding the same `WalletApprovals.tokenFacts` read
///     the approvals card uses), and call an unlimited ERC-20 approval
///     "unlimited" rather than a number nobody can read.
/// (5) A pending transaction's eventual RESOLUTION — executed, or replaced
///     by a rival at the same nonce — now lands its own closing thing,
///     with how long it sat pending read off Safe's own `submissionDate`/
///     `executionDate` (`resolveTracking`/`landOutcome`). Before this the
///     feed opened the question ("2 of 3 signatures collected") and never
///     answered it; a replaced transaction — usually a co-signer rejecting
///     it — was previously invisible outside the sheet's own live recheck.
/// (6) Safe's own "reject" shape (a zero-value, no-data call to the Safe
///     itself, proposed to burn a nonce so a rival can't execute) is named
///     for what it is instead of falling through to the generic "a
///     transaction" — the one Safe-native action whose whole point is that
///     it moves nothing, previously described identically to a mystery.
/// (7) This bridge finally reaches the lock screen (`NotifySweep.classify`):
///     a pending transaction tagged "Your turn" at landing time fires
///     `.safeSignatureNeeded` — the clearest "needs YOU" shape this app has,
///     since a co-signer's own app has no way to page you — and a config
///     change tagged "Module added" reuses `.approvalGranted` (structurally
///     the same "something new can move your funds" news). Both tags are
///     set structurally at landing time, never parsed from the title, the
///     Stripe/Cursor/Apple-Wallet shape. An owner/threshold/guard change
///     alone still doesn't notify — real news, but not the fund-draining-
///     outside-the-threshold shape the right-hand slot is reserved for; nor
///     does an executed or replaced outcome (5) — closure with nothing left
///     to act on, so it stays a feed row rather than a buzz.
/// (8) Safe gets its OWN source and its own room head (2026-08-11,
///     amendment). It used to land under `source: "Wallet"` like Aave/Morpho/
///     Hyperliquid/Aerodrome — folded in as a sub-lens because it had no chip
///     of its own to fold. That premise no longer held: Peer/Privacy Pools/
///     Gnosis Pay (since removed)/Railgun/ether.fi all carried their own chip, so
///     "Wallet" was one lens with its own chip beside five that shared it —
///     an inconsistency, not a design. `sourceName` is now `"Safe"`;
///     `retagToOwnSource` is a one-time pass that re-stamps every ALREADY-
///     LANDED Safe row (found by its `wallet:safe*` ref prefix, which never
///     changed) from `"Wallet"` to `"Safe"`, so nobody's existing queue items
///     vanish from the feed history the day this ships. `Model/SafeRoom.swift`
///     draws the room head — the signature queue as rings, ranked "your turn"
///     first then longest-waiting — off the SAME tracking snapshot this file
///     already keeps for the loop-closers in (5), extended with the fields a
///     card needs (`have`/`required`/`yourTurn`/`submittedAt`/a cached
///     description), so the head spends no extra read.
enum SafeBridge {

    /// The seat's own source name — `PeerBridge.sourceName`'s shape, joined
    /// 2026-08-11. Read here rather than spelled as a literal at every landing
    /// site, the same reason that one is.
    static let sourceName = "Safe"

    private struct Chain {
        let network: String?   // WalletChainStore id; nil = not chain-toggle-gated (always active)
        let seg: String        // Safe Transaction Service's own path segment
        /// The Safe WEB APP's chain prefix (EIP-3770 shortName) — NOT the same
        /// string as `seg`. Polygon proves it: the tx-service segment is
        /// `pol` while the web app's shortName is `matic`. Read from Safe's
        /// own config service (2026-07-30, `safe-config.safe.global/api/v1/
        /// chains/`, the authoritative list) rather than assumed equal to
        /// `seg` — which is exactly the guess the original bridge refused to
        /// make, correctly, when it omitted this door entirely.
        let shortName: String
        /// The EVM chain id, which is how Safe's Client Gateway names a chain
        /// — a third spelling beside `seg` and `shortName`, and the reason
        /// all three are carried rather than derived from each other.
        let chainId: Int
    }
    /// `gno` (Gnosis Chain) carries `network: nil` — it isn't a
    /// WalletChainStore/Alchemy-selectable chain at all (same reason
    /// `GnosisChainRPC` reads it over its own public RPCs rather than
    /// through the chain picker), so its Safe reads aren't gated by that
    /// toggle either — they run whenever a watched EOA might be a Safe
    /// signer.
    private static let chains: [Chain] = [
        Chain(network: "eth-mainnet",   seg: "eth",  shortName: "eth",   chainId: 1),
        Chain(network: "base-mainnet",  seg: "base", shortName: "base",  chainId: 8453),
        Chain(network: "arb-mainnet",   seg: "arb1", shortName: "arb1",  chainId: 42161),
        Chain(network: "opt-mainnet",   seg: "oeth", shortName: "oeth",  chainId: 10),
        Chain(network: "matic-mainnet", seg: "pol",  shortName: "matic", chainId: 137),
        Chain(network: nil,             seg: "gno",  shortName: "gno",   chainId: 100),
    ]

    /// The door out — the person's own Safe app, open on this Safe's queue.
    /// The one action this bridge can't do and shouldn't: signing happens
    /// there, never here, and until now there was no way to get there at all.
    private static func safeAppURL(chain: Chain, safeAddress: String) -> String {
        "https://app.safe.global/transactions/queue?safe=\(chain.shortName):\(EIP55.checksum(safeAddress))"
    }

    /// ONE transaction's page in Safe{Wallet} — the route the web
    /// app itself links a queued or executed row to (`multisig_<safe>_<hash>`
    /// is Safe's own id shape for a multisig transaction). Until this pass a
    /// pending row had no door at all: the person read "your signature is
    /// needed" and had nowhere to go and sign (a dead row). An executed
    /// outcome takes the same page rather than an explorer: the gateway row
    /// shape carries no on-chain `transactionHash` (`SafeGatewayShape.txRow`),
    /// and Safe's page states the outcome either way.
    private static func safeTxURL(chain: Chain, safeAddress: String, safeTxHash: String) -> String {
        let safe = EIP55.checksum(safeAddress)
        return "https://app.safe.global/transactions/tx?safe=\(chain.shortName):\(safe)&id=multisig_\(safe)_\(safeTxHash)"
    }

    /// What the proposer's app said about the transaction: the
    /// transaction service's `origin` is a JSON STRING, `{"name","url","note"}`
    /// — the note a person typed when proposing, else the app that proposed
    /// it. DISPLAY copy (`summary`): the payload authored it. nil whenever the
    /// row does not carry the field, which is every gateway-shaped row today
    /// (`SafeGatewayShape.txRow` maps no origin), so this reads nothing until
    /// that mapping exists — a guarded read, never a guessed sentence.
    private static func originNote(_ tx: [String: Any]) -> String? {
        guard let raw = tx["origin"] as? String,
              let data = raw.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return nil }
        for key in ["note", "name"] {
            if let text = (object[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !text.isEmpty {
                return BodyClamp.clamp(text)   // the one body ceiling
            }
        }
        return nil
    }

    private static func isChainActive(_ chain: Chain) -> Bool {
        guard let network = chain.network else { return true }
        return WalletChainStore.activeNetworkIDs().contains(network)
    }

    /// Safe's Client Gateway, which is what `app.safe.global` itself reads.
    /// It replaced `api.safe.global/tx-service` for every READ
    /// in this file: the transaction service meters keyless callers against
    /// one 5,000-a-month pool shared with every keyless caller on earth, and
    /// that pool was measured empty, so cutting this app's share of it
    /// could not have brought the queue back. The gateway publishes no
    /// `x-ratelimit` header, declares no authentication scheme in its own
    /// OpenAPI, and answers all six of these chains without a key; its only
    /// cap is a per-IP burst that a sequential pass does not reach.
    ///
    /// The one WRITE — `SafeSigner`'s confirmation POST — stays on the
    /// transaction service, because that is where a signature has to land.
    ///
    /// Still named `baseURL` on purpose: `safe-gate-selftest.sh` proves no
    /// read goes around `SafeServiceGate` by looking for this call beside a
    /// direct `IngestSupport.getJSON`, and renaming it would make that guard
    /// pass by matching nothing.
    private static func baseURL(_ chain: Chain) -> String {
        "https://safe-client.safe.global/v1/chains/\(chain.chainId)"
    }

    /// A pending queue is single digits in practice, and the gateway's list
    /// carries no `dataDecoded`, so each row costs one more read. Bounded so
    /// a pathological queue cannot spend a pass — and sequentially, because
    /// the burst cap is the only limit this host has.
    private static let queueDetailCap = 40

    private static func isSafeKey(_ seg: String, _ address: String) -> String {
        "wallet.safe.isSafe.\(seg).\(address.lowercased())"
    }
    private static func isSafeCheckedAtKey(_ seg: String, _ address: String) -> String {
        "wallet.safe.isSafe.checkedAt.\(seg).\(address.lowercased())"
    }

    /// A negative result stays trusted for a day before re-checking
    /// (2026-07-20, fixed in review) — Safe deploys counterfactually via
    /// CREATE2, so an address can be a real, precomputed Safe address today
    /// that genuinely becomes one later once the contract lands there; a
    /// permanent negative cache would freeze that as "not a Safe" forever.
    /// A POSITIVE, in contrast, really is permanent — nothing un-deploys a
    /// Safe once it exists.
    private static let negativeCacheTTL: TimeInterval = 24 * 3600

    /// Detects whether `address` is a Safe on this chain — a confirmed
    /// positive caches forever; a negative is re-checked periodically (see
    /// `negativeCacheTTL`). nil means the read itself failed (offline,
    /// rate-limited) — never cached, so a transient outage can't freeze a
    /// real Safe as permanently "not one". Every tx-service read goes through
    /// `SafeServiceGate`, so a 429 is a nil here and never a 404.
    private static func isSafe(chain: Chain, address: String) async -> Bool? {
        let key = isSafeKey(chain.seg, address)
        if let cached = UserDefaults.standard.object(forKey: key) as? Bool {
            if cached { return true }
            let checkedAt = UserDefaults.standard.double(forKey: isSafeCheckedAtKey(chain.seg, address))
            if Date.now.timeIntervalSince1970 - checkedAt < negativeCacheTTL { return false }
        }
        // api.safe.global requires a strict EIP-55 checksum, not just any
        // hex casing — measured 2026-07-28: a lowercased AND an all-caps
        // WETH address both 422 as "Checksum address validation failed";
        // only the mixed-case checksum form gets an honest 200/404. Every
        // address this bridge ever sees arrives lowercased (AddressBook's
        // own comparison form), so without this every Safe watched via a
        // pasted or ENS-resolved address failed silently, forever (a 422
        // reads as "unreachable" below, never cached, retried every pass).
        let result: Bool
        switch await SafeServiceGate.get("\(baseURL(chain))/safes/\(EIP55.checksum(address))") {
        case .ok: result = true
        case .missing: result = false
        case .throttled, .unreachable: return nil
        }
        UserDefaults.standard.set(result, forKey: key)
        if !result {
            UserDefaults.standard.set(Date.now.timeIntervalSince1970,
                                      forKey: isSafeCheckedAtKey(chain.seg, address))
        }
        return result
    }

    /// Is this address a Safe on ANY chain (every chain this bridge knows,
    /// unfiltered by the person's chain toggle — detection is cheap and
    /// cached, and the address book wants the answer regardless of which
    /// chains the wallet feed currently reads)? For the address book's kind
    /// detection — the person supplies a name, the chain supplies
    /// what the thing is.
    ///
    /// Nil when no chain said yes and at least one did not answer.
    /// It was a `Bool`, so a throttled service read as "not a Safe on any
    /// chain", and `AddressKind` went on to file the Safe as a smart account.
    static func isSafeAnywhere(_ address: String) async -> Bool? {
        var unknown = false
        for chain in chains {
            switch await isSafe(chain: chain, address: address) {
            case true?: return true
            case false?: continue
            case nil: unknown = true
            }
        }
        return unknown ? nil : false
    }

    /// Unwatching wipes the Safe-detection cache, the config snapshot, and
    /// the owner-lookup cache too (called from `WalletStore.addresses.didSet`,
    /// next to every sibling cursor) — the same "re-watching starts honest"
    /// rule; also the only way to recover from a negative that's still
    /// inside its TTL.
    static func clearCache(address: String) {
        for chain in chains {
            UserDefaults.standard.removeObject(forKey: isSafeKey(chain.seg, address))
            UserDefaults.standard.removeObject(forKey: isSafeCheckedAtKey(chain.seg, address))
            UserDefaults.standard.removeObject(forKey: ownerCacheKey(chain.seg, address))
        }
        let lower = address.lowercased()
        let tracking = loadTracking().filter {
            $0.value.safeAddress.lowercased() != lower && ($0.value.ownerAddress?.lowercased() ?? "") != lower
        }
        saveTracking(tracking)
    }

    /// `[String: Any]` (raw JSON) isn't provably `Sendable` to the compiler
    /// even though it's plain, immutable data passed only by value here —
    /// this thin wrapper asserts that explicitly rather than restructuring
    /// every raw-dictionary call site into a typed model just to cache it.
    private struct JSONRows: @unchecked Sendable {
        let rows: [[String: Any]]
    }
    /// Coalesced (2026-07-20) — the same three independent callers as
    /// `WalletDeFi.accountData` (the sync arm, the Wallet screen's live
    /// state, the Safe kept ask) hit this exact endpoint every foreground
    /// pass, against Safe's 2-RPS free-tier cap. `isSafe`'s OWN cache is
    /// untouched (a different kind of cache, for a different reason — see
    /// its own doc comment); this only coalesces the QUEUE read.
    private static let queueCache = CoalescingCache<JSONRows>()

    /// The pending (unexecuted) queue for a confirmed Safe — nil only on an
    /// unreachable read, never on "empty queue" (that's `[]`).
    private static func pendingQueue(chain: Chain, address: String) async -> [[String: Any]]? {
        let key = "\(chain.seg)|\(address.lowercased())"
        let boxed = await queueCache.value(key: key, ttl: 60) {
            await fetchPendingQueue(chain: chain, address: address).map(JSONRows.init)
        }
        return boxed?.rows
    }

    /// The gateway answers the queue in two steps: a list that names each
    /// pending transaction, then one read per transaction for the decoded
    /// call the batch reading needs (`multiSend` is 96% of real Safe
    /// traffic, and the list carries only `methodName`/`actionCount`).
    ///
    /// **A detail that does not answer fails the whole read, on purpose.** A
    /// queue of four returned as three is the refused-read bug one layer down — a
    /// refused read rendering as a smaller queue rather than as "we could not
    /// look". nil here means unreachable, and the room says so.
    private static func fetchPendingQueue(chain: Chain, address: String) async -> [[String: Any]]? {
        let listed = await SafeServiceGate.get(
            "\(baseURL(chain))/safes/\(EIP55.checksum(address))/transactions/queued")
        guard let ids = SafeGatewayShape.queuedIDs(listed.json) else { return nil }
        var rows: [[String: Any]] = []
        for id in ids.prefix(queueDetailCap) {
            // The background task's expiration cancels it; a read
            // cut short is an unreachable queue, never a shorter one.
            guard !Task.isCancelled else { return nil }
            let read = await SafeServiceGate.get("\(baseURL(chain))/transactions/\(id)")
            guard let row = SafeGatewayShape.txRow(read.json) else { return nil }
            rows.append(row)
        }
        return rows
    }

    // MARK: - Owner reverse-lookup (2026-07-30)

    private struct JSONStrings: @unchecked Sendable { let rows: [String] }
    private static let ownerCache = CoalescingCache<JSONStrings>()

    private static func ownerCacheKey(_ seg: String, _ address: String) -> String {
        "safe:owners:\(seg)|\(address.lowercased())"
    }

    /// Every Safe address that names `address` as an owner, on this chain —
    /// `[]` for none, nil only on an unreachable read. Ownership doesn't
    /// churn minute to minute, so this rides a longer TTL than the queue
    /// read.
    private static func ownerSafes(chain: Chain, address: String) async -> [String]? {
        let boxed = await ownerCache.value(key: ownerCacheKey(chain.seg, address), ttl: 600) {
            let read = await SafeServiceGate.get(
                "\(baseURL(chain))/owners/\(EIP55.checksum(address))/safes")
            guard let safes = SafeGatewayShape.ownerSafes(read.json) else { return nil }
            return JSONStrings(rows: safes)
        }
        return boxed?.rows
    }

    // MARK: - Safe detail (nonce + config, shared by the spam filter and the config-change alert)

    private struct SafeConfig: Codable, Equatable {
        let threshold: Int
        let owners: [String]   // lowercased, sorted
        let modules: [String]  // lowercased, sorted
        let guardAddr: String? // lowercased; nil for the zero address (no guard)
        /// The fallback handler and the Safe's own code (its singleton), both
        /// lowercased, nil for none — the two other ways a Safe's
        /// control changes besides owners, threshold, modules and guard.
        var fallbackHandler: String? = nil
        var implementation: String? = nil
        /// True on a snapshot that READ the two fields above. A snapshot
        /// written before the loop closed decodes them as nil, which is "not read", not
        /// "none" — so a change is stated only between two snapshots that
        /// both read them, and the first pass after the update is silent.
        var extrasRead: Bool? = nil
    }
    private struct SafeDetail: Sendable {
        let nonce: Int
        let config: SafeConfig
    }
    private static let detailCache = CoalescingCache<SafeDetailBox>()
    private struct SafeDetailBox: @unchecked Sendable { let detail: SafeDetail }

    private static func safeDetail(chain: Chain, address: String) async -> SafeDetail? {
        let boxed = await detailCache.value(key: "\(chain.seg)|\(address.lowercased())", ttl: 60) {
            let read = await SafeServiceGate.get(
                "\(baseURL(chain))/safes/\(EIP55.checksum(address))")
            guard let d = SafeGatewayShape.detail(read.json) else { return nil }
            let config = SafeConfig(threshold: d.threshold, owners: d.owners,
                                    modules: d.modules, guardAddr: d.guardAddr,
                                    fallbackHandler: d.fallbackHandler,
                                    implementation: d.implementation, extrasRead: true)
            return SafeDetailBox(detail: SafeDetail(nonce: d.nonce, config: config))
        }
        return boxed?.detail
    }

    /// One Safe this pass touched, reachable either because the address
    /// itself is watched (`viaOwner == nil`) or because a watched EOA is one
    /// of its signers (`viaOwner` is that EOA — the "you" `describe`'s
    /// yourTurn wording is computed against).
    private struct Candidate {
        let chain: Chain
        let safeAddress: String
        let viaOwner: String?
        /// `viaOwner` is one of THIS PHONE's signer keys, not a
        /// watched wallet — so rows file under the Safe itself, since the
        /// key is not an account anybody watches.
        var viaPhone = false

        /// The wallet a landed row is filed under.
        var rowWallet: String { viaPhone ? safeAddress : (viaOwner ?? safeAddress) }
    }

    // MARK: - A Safe nobody follows

    /// Does a current follow reach this Safe: watched itself, or one of its
    /// owners, as last read, a wallet you follow or this phone's key? nil
    /// when no owner list was ever read for it on this chain, so nothing can
    /// be said. `followed` is lowercased.
    static func reached(seg: String, safe: String, followed: Set<String>) -> Bool? {
        if followed.contains(safe.lowercased()) { return true }
        guard let data = UserDefaults.standard.data(forKey: configSnapshotKey(seg, safe)),
              let config = try? JSONDecoder().decode(SafeConfig.self, from: data) else { return nil }
        return config.owners.contains { followed.contains($0.lowercased()) }
    }

    /// Takes one Safe out of the registry, with its config snapshot and its
    /// tracked queue: the seat, the room's Safe pick and the background read
    /// all stop at it.
    static func forgetDetected(seg: String, safe: String) {
        let lower = safe.lowercased()
        var known = (UserDefaults.standard.array(forKey: detectedKey) as? [String]) ?? []
        let before = known.count
        known.removeAll { $0 == "\(seg):\(lower)" }
        if known.count != before { UserDefaults.standard.set(known, forKey: detectedKey) }
        UserDefaults.standard.removeObject(forKey: configSnapshotKey(seg, lower))
        let tracking = loadTracking()
        let kept = tracking.filter { !($0.value.seg == seg && $0.value.safeAddress.lowercased() == lower) }
        if kept.count != tracking.count { saveTracking(kept) }
    }

    /// EVERY LAUNCH: every detected Safe that no follow reaches
    /// any more is forgotten, and every row filed under it leaves. Unfollowing
    /// a wallet pruned the wallet's own rows and left the Safes it had led to
    /// in the registry, whose queue went on landing under the Safe. A Safe
    /// whose owners were never read, or a follow still known only by a name
    /// that never resolved, is left alone: nothing can be said of it.
    /// Returns the rows removed.
    @MainActor
    @discardableResult
    static func forgetUnfollowed(context: ModelContext) -> Int {
        guard !DemoMode.isActive else { return 0 }
        let store = WalletStore.shared
        guard store.everyNameResolved else { return 0 }
        let followed = store.followedForms().union(phoneOwners())
        let detected = (UserDefaults.standard.array(forKey: detectedKey) as? [String]) ?? []
        var gone = Set<String>()
        for entry in detected {
            let parts = entry.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2, reached(seg: parts[0], safe: parts[1], followed: followed) == false
            else { continue }
            forgetDetected(seg: parts[0], safe: parts[1])
            gone.insert(parts[1].lowercased())
        }
        // A Safe still detected on another chain keeps its rows.
        let still = detectedAddresses()
        gone.subtract(still)
        guard !gone.isEmpty else { return 0 }
        return FollowPrune.removeRows(context: context) { thing in
            guard let wallet = thing.walletAddress?.lowercased() else { return false }
            return gone.contains(wallet) && !followed.contains(wallet)
        }
    }

    // MARK: - This phone's own keys as owners

    /// This phone's signer addresses, lowercased: the co-signer key's own, and the
    /// Enclave key's signer contract where one has been read (the
    /// same address on every chain the factory reached, so one cached read
    /// names it, `SafeSigner.standing`'s rule). Reads `UserDefaults` only —
    /// never the Keychain — so it costs nothing and raises no prompt.
    ///
    /// At first neither was ever an owner candidate: a Safe naming only
    /// this phone (the co-signer) was invisible to the queue, and a
    /// Safe watched directly never said whose turn it was even when the
    /// phone was the owner it waited on.
    static func phoneOwners() -> [String] {
        var out: [String] = []
        if let k1 = SignerKey.address() { out.append(k1.lowercased()) }
        if SafeEnclaveKey.exists, let proxy = SafeEnclaveSigner.anyCachedAddress() {
            out.append(proxy.lowercased())
        }
        return out
    }

    /// "You" on a Safe whose owner list is `owners`: the first of `known` (the
    /// watched wallets, then this phone's keys) that is an owner now. Nil
    /// when none is — then nobody's turn is claimed.
    private static func knownOwner(in owners: [String], known: [String]) -> String? {
        let set = Set(owners.map { $0.lowercased() })
        return known.first { set.contains($0.lowercased()) }
    }

    /// Every Safe this app has ever confirmed real (cleared the spam filter
    /// below, or was watched directly) — an append-only local cache, NOT
    /// re-derived live, so the catalog seat (`BridgeStore.reconcileWalletSeats`)
    /// can gate "connected" synchronously the way `WalletSeatEvidence`
    /// does, without a network round trip on every foreground.
    private static let detectedKey = "wallet.safe.detected.v1"
    private static func rememberDetected(_ chain: Chain, _ safeAddress: String) {
        let entry = "\(chain.seg):\(safeAddress.lowercased())"
        var known = Set((UserDefaults.standard.array(forKey: detectedKey) as? [String]) ?? [])
        guard known.insert(entry).inserted else { return }
        UserDefaults.standard.set(Array(known), forKey: detectedKey)
    }
    /// Every detected Safe's address, lowercased, across chains — what the
    /// Wallet's Safe pick slices the total by.
    static func detectedAddresses() -> Set<String> {
        let entries = (UserDefaults.standard.array(forKey: detectedKey) as? [String]) ?? []
        return Set(entries.compactMap { $0.split(separator: ":").last.map { $0.lowercased() } })
    }

    static func detectedCount() -> Int {
        ((UserDefaults.standard.array(forKey: detectedKey) as? [String]) ?? []).count
    }

    /// Demo-only direct seed of the detected registry and the pending
    /// tracking snapshot (2026-08-11) — bypasses the network entirely, the
    /// `CloudflareEstateStore.save`/`ASCState.standing` shape every other
    /// bridge-STATE room head's demo seed already uses. `SafeRoomSource`
    /// reads bridge state, not `Thing` rows, so a demo corpus seeding only
    /// the `.transaction` things (`DemoSeedAll.wallet`) would leave
    /// `detectedCount() == 0` and the room head would never compose — this
    /// is the other half. NOT gated `#if DEBUG`: the furnished demo is a
    /// Release-reachable mode, and `demo-selftest.py` check A fails the
    /// build on a demo-facing seed function that isn't.
    static func seedDemoSnapshot(safeAddress: String,
                                 pending: [(ref: String, have: Int, required: Int,
                                           yourTurn: Bool, daysAgo: Double, descriptionText: String,
                                           nonce: Int?, unsignedOwners: [String])],
                                 safeNonce: Int? = nil,
                                 owners: [String] = [], threshold: Int? = nil) {
        rememberDetected(chains[0], safeAddress)
        // Its owners, so the Safe pick's box can say who holds it.
        if let threshold, !owners.isEmpty,
           let data = try? JSONEncoder().encode(SafeConfig(threshold: threshold,
                                                          owners: owners.map { $0.lowercased() }.sorted(),
                                                          modules: [], guardAddr: nil)) {
            UserDefaults.standard.set(data, forKey: configSnapshotKey(chains[0].seg, safeAddress))
        }
        for p in pending {
            trackPending(ref: p.ref, seg: chains[0].seg, safeAddress: safeAddress, ownerAddress: safeAddress,
                        have: p.have, required: p.required, yourTurn: p.yourTurn,
                        submittedAt: Date.now.addingTimeInterval(-p.daysAgo * 86_400),
                        descriptionText: p.descriptionText, nonce: p.nonce,
                        unsignedOwners: p.unsignedOwners, safeNonce: safeNonce)
        }
    }

    /// Unwinds `seedDemoSnapshot` — called from `DemoSeedAll.teardown`. Same
    /// accepted risk as Cloudflare/ASC's own demo teardown: one registry, no
    /// per-account key, so this can't tell a demo detection from a real one
    /// it might overwrite — exactly what `AccountScreen.demoReentryAvailable`
    /// exists to keep off a lived-in install.
    static func clearDemoSnapshot() {
        for entry in (UserDefaults.standard.array(forKey: detectedKey) as? [String]) ?? [] {
            let parts = entry.split(separator: ":", maxSplits: 1).map(String.init)
            if parts.count == 2 { UserDefaults.standard.removeObject(forKey: configSnapshotKey(parts[0], parts[1])) }
        }
        UserDefaults.standard.removeObject(forKey: detectedKey)
        saveTracking([:])
    }

    /// Every owner across every detected Safe, deduped — read straight off the
    /// config snapshots `syncConfig` already persists, so the roster costs no
    /// network at all and is available synchronously for a screen's body.
    /// Empty until at least one Safe's config has been read once.
    static func knownCoSigners() -> [String] {
        let detected = (UserDefaults.standard.array(forKey: detectedKey) as? [String]) ?? []
        var seen = Set<String>()
        var out: [String] = []
        for entry in detected {
            let parts = entry.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            guard let data = UserDefaults.standard.data(forKey: configSnapshotKey(parts[0], parts[1])),
                  let config = try? JSONDecoder().decode(SafeConfig.self, from: data) else { continue }
            for owner in config.owners where seen.insert(owner).inserted {
                out.append(owner)
            }
        }
        return out
    }

    /// One detected Safe's currently-enabled modules, read straight off the
    /// config snapshots `syncConfig` already persists (2026-08-03)
    /// — so this costs no network at all, exactly like `knownCoSigners`.
    ///
    /// `syncConfig` has always ALERTED on a module being enabled, and that
    /// alert scrolls away with the rest of the stream. Nothing has ever stated
    /// the standing inventory: which modules can move this Safe's funds
    /// WITHOUT a signature, right now. That's what `WalletActingParties` asks
    /// for.
    struct SafeModules {
        let seg: String
        let safeAddress: String
        let modules: [String]
        let threshold: Int
        let ownerCount: Int
    }

    static func knownModules() -> [SafeModules] {
        let detected = (UserDefaults.standard.array(forKey: detectedKey) as? [String]) ?? []
        return detected.compactMap { entry in
            let parts = entry.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2,
                  let data = UserDefaults.standard.data(forKey: configSnapshotKey(parts[0], parts[1])),
                  let config = try? JSONDecoder().decode(SafeConfig.self, from: data)
            else { return nil }
            return SafeModules(seg: parts[0], safeAddress: parts[1], modules: config.modules,
                               threshold: config.threshold, ownerCount: config.owners.count)
        }
    }

    struct SafeGuard {
        let seg: String
        let safeAddress: String
        let guardAddress: String
    }

    /// One detected Safe as its config snapshot last read it: who owns it,
    /// how many must sign, and what can move it without a signature (the Safe pick's box and "Without a signature"). Costs no
    /// network, the `knownModules` read with every field.
    struct KnownSafe: Equatable {
        let seg: String
        let safeAddress: String
        let threshold: Int
        let owners: [String]
        let modules: [String]
        let guardAddress: String?
    }

    static func knownSafes() -> [KnownSafe] {
        let detected = (UserDefaults.standard.array(forKey: detectedKey) as? [String]) ?? []
        return detected.sorted().compactMap { entry in
            let parts = entry.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2,
                  let data = UserDefaults.standard.data(forKey: configSnapshotKey(parts[0], parts[1])),
                  let config = try? JSONDecoder().decode(SafeConfig.self, from: data)
            else { return nil }
            return KnownSafe(seg: parts[0], safeAddress: parts[1], threshold: config.threshold,
                             owners: config.owners, modules: config.modules, guardAddress: config.guardAddr)
        }
    }

    /// The Safe web app's home for one Safe (EIP-3770's `shortName:address`),
    /// or nil for a segment this bridge does not read.
    static func webURL(seg: String, safeAddress: String) -> URL? {
        guard let chain = chains.first(where: { $0.seg == seg }) else { return nil }
        return URL(string: "https://app.safe.global/home?safe=\(chain.shortName):\(EIP55.checksum(safeAddress))")
    }

    /// Every detected Safe running a transaction GUARD, off the same persisted
    /// config snapshots `knownModules` reads (2026-09-07). Costs no network.
    ///
    /// `guardAddr` has been read and diffed since 2026-07-30 and the standing
    /// fact was never exposed to any surface — `syncConfig` alerts on a
    /// CHANGE and an alert scrolls away, which is the change-alert finding about
    /// modules and delegates, one field over.
    static func knownGuards() -> [SafeGuard] {
        let detected = (UserDefaults.standard.array(forKey: detectedKey) as? [String]) ?? []
        return detected.compactMap { entry in
            let parts = entry.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2,
                  let data = UserDefaults.standard.data(forKey: configSnapshotKey(parts[0], parts[1])),
                  let config = try? JSONDecoder().decode(SafeConfig.self, from: data),
                  let guardAddr = config.guardAddr
            else { return nil }
            return SafeGuard(seg: parts[0], safeAddress: parts[1], guardAddress: guardAddr)
        }
    }

    /// Every Safe worth reading this pass for `addresses`: each address
    /// directly, PLUS every Safe it's a signer on that clears the spam
    /// filter (non-empty pending queue AND `nonce > 0` — a decoy naming a
    /// stranger as owner is free to deploy but costs the deployer real gas
    /// to also submit a pending tx to, and a never-executed Safe fails the
    /// nonce check even if someone bothers with a fake pending tx too).
    ///
    /// `phone` adds every Safe naming one of this phone's keys as
    /// a CURRENT owner, with no `nonce > 0` and no non-empty-queue filter: a
    /// decoy has to be deployed naming an address that already exists, and a
    /// key this app generated has appeared nowhere — `signerSafes`'
    /// `requireExecuted: false` argument, for the same address. Ownership is
    /// re-read from the Safe's own state, since the reverse index says "was
    /// named", not "is". A Safe already reached another way is not added twice.
    @MainActor
    private static func candidates(addresses: [String], phone: [String] = []) async -> [Candidate] {
        var out: [Candidate] = []
        var discovered = Set<String>()
        for chain in chains where isChainActive(chain) {
            for address in addresses {
                if let safe = await isSafe(chain: chain, address: address), safe {
                    rememberDetected(chain, address)
                    out.append(Candidate(chain: chain, safeAddress: address, viaOwner: nil))
                }
                guard let owned = await ownerSafes(chain: chain, address: address) else { continue }
                for safeAddress in owned {
                    guard let pending = await pendingQueue(chain: chain, address: safeAddress),
                          !pending.isEmpty else { continue }
                    guard let detail = await safeDetail(chain: chain, address: safeAddress),
                          detail.nonce > 0 else { continue }
                    rememberDetected(chain, safeAddress)
                    discovered.insert(safeAddress.lowercased())
                    out.append(Candidate(chain: chain, safeAddress: safeAddress, viaOwner: address))
                }
            }
            for key in phone {
                guard let owned = await ownerSafes(chain: chain, address: key) else { continue }
                for safeAddress in owned {
                    let lower = safeAddress.lowercased()
                    guard !out.contains(where: {
                        $0.chain.seg == chain.seg && $0.safeAddress.lowercased() == lower
                    }) else { continue }
                    guard let detail = await safeDetail(chain: chain, address: safeAddress),
                          detail.config.owners.contains(key)
                    else { continue }
                    rememberDetected(chain, safeAddress)
                    discovered.insert(lower)
                    out.append(Candidate(chain: chain, safeAddress: safeAddress,
                                         viaOwner: key, viaPhone: true))
                }
            }
        }
        return out
    }

    /// The chain's native gas token symbol — `WalletIngest.nativeSymbol`
    /// wherever a chain has a WalletChainStore id; Gnosis Chain (`network ==
    /// nil`, see `Chain`'s own doc) isn't in that table, so its native
    /// token is named here instead of guessed as "ETH".
    private static func nativeSymbol(_ chain: Chain) -> String {
        if let network = chain.network, let symbol = WalletIngest.nativeSymbol(forNetwork: network) {
            return symbol
        }
        return "xDAI"
    }

    private static func label(_ addr: String) -> String {
        WalletIngest.knownLabel(for: addr) ?? WalletStore.shortAddress(addr)
    }

    private static func param(_ params: [[String: Any]], _ name: String) -> String? {
        params.first { ($0["name"] as? String)?.caseInsensitiveCompare(name) == .orderedSame }?["value"] as? String
    }

    // MARK: - Clear signing

    /// A call `describe` can only name by its method, in its protocol's own
    /// words — as a quoted phrase, because it lands inside a sentence we
    /// wrote ("2 of 3 signatures collected on “Supply 2 WETH as collateral”").
    /// nil when the registry has no descriptor or the bytes do not decode.
    private static func clearPhrase(_ tx: [String: Any], chain: Chain, safeAddress: String,
                                    facts: TokenFacts) -> String? {
        guard let to = tx["to"] as? String, let data = tx["data"] as? String,
              let bytes = SafeABI.hexBytes(data), bytes.count >= 4,
              let reading = ClearSign.describe(chainId: chain.chainId, to: to, data: bytes,
                                               value: (tx["value"] as? String) ?? "0",
                                               from: safeAddress, style: .casberi(facts: facts))
        else { return nil }
        if reading.sentence == nil, let contract = reading.contract {
            return String(localized: "“\(reading.intent)” on \(contract)")
        }
        return "“\(reading.headline)”"
    }

    // MARK: - Amounts (2026-08-11)

    private typealias TokenFacts = [String: (symbol: String?, decimals: Int?)]

    /// Every ERC-20 a batch of transactions might quote an amount for — a
    /// plain transfer/approve's own target, at any nesting level inside a
    /// multiSend batch — fetched ONCE per pass off the same cached-forever
    /// read the approvals card already uses, rather than once per
    /// transaction. Gnosis Chain (`chain.network == nil`) can't resolve a
    /// network id to key the read on, so it falls back to no amount stated
    /// there — the same "a read that answers with nothing states nothing"
    /// rule `tokenFacts` itself follows.
    private static func prefetchFacts(chain: Chain, txs: [[String: Any]]) async -> TokenFacts {
        // Every caller describes right after this, on the main actor; the
        // clear-signing snapshot is decoded off it first.
        await ClearSign.warm()
        guard let network = chain.network else { return [:] }
        var contracts = Set<String>()
        for tx in txs {
            contracts.formUnion(neededContracts(tx))
            contracts.formUnion(clearSignTokens(tx, chain: chain))
        }
        // A CoW order a transaction pre-signs, proven against its
        // id before its tokens join the read.
        contracts.formUnion(await CowOrders.prefetch(txs, chainId: chain.chainId))
        guard !contracts.isEmpty else { return [:] }
        var out: TokenFacts = [:]
        for contract in contracts.prefix(12) {
            out[contract] = await WalletApprovals.tokenFacts(network: network, contract: contract)
        }
        return out
    }

    /// Every contract a decoded `transfer`/`approve` names as its target,
    /// top-level or nested inside a multiSend batch.
    private static func neededContracts(_ tx: [String: Any]) -> Set<String> {
        var out = Set<String>()
        func walk(_ decoded: [String: Any]?, to: String?) {
            guard let decoded, let method = decoded["method"] as? String else { return }
            if method == "multiSend" {
                let params = (decoded["parameters"] as? [[String: Any]]) ?? []
                for call in (batchCalls(params) ?? []) {
                    walk(call["dataDecoded"] as? [String: Any], to: call["to"] as? String)
                }
                return
            }
            if method == "transfer" || method == "approve", let to {
                out.insert(to.lowercased())
            }
        }
        walk(tx["dataDecoded"] as? [String: Any], to: tx["to"] as? String)
        return out
    }

    /// The tokens a clear-signing phrase for `tx` would state an amount in,
    /// so `prefetchFacts` reads their decimals in the same pass.
    private static func clearSignTokens(_ tx: [String: Any], chain: Chain) -> Set<String> {
        guard let to = tx["to"] as? String, let data = tx["data"] as? String,
              let bytes = SafeABI.hexBytes(data), bytes.count >= 4
        else { return [] }
        return ClearSign.tokensAsked(chainId: chain.chainId, to: to, data: bytes,
                                     value: (tx["value"] as? String) ?? "0")
    }

    /// "1,500 USDC" for a decoded call's amount param, given its target
    /// contract's cached facts — nil when either isn't known, which leaves
    /// the caller's older, amount-free wording untouched rather than
    /// guessing at decimals.
    private static func tokenAmountText(contract: String?, rawParam: String?, facts: TokenFacts) -> String? {
        guard let contract, let rawParam, let raw = Double(rawParam),
              let fact = facts[contract.lowercased()],
              let symbol = fact.symbol, let decimals = fact.decimals
        else { return nil }
        return "\(WalletIngest.format(raw / pow(10, Double(decimals)))) \(symbol)"
    }

    /// "a transfer of 1,500 USDC to <label>" / "an approval for <label> to
    /// spend 1,500 USDC" / "an unlimited approval for <label>" / "a batch of
    /// 3 transfers" / "a rejection" / the decoded contract call's humanized
    /// method name / the honest "a transaction" when nothing is known —
    /// never a guess. `facts` (2026-08-11) names the amount when the target
    /// token's symbol/decimals are cached; absent, the older amount-free
    /// wording stands.
    private static func describe(_ tx: [String: Any], chain: Chain, safeAddress: String,
                                 facts: TokenFacts) -> String {
        // A TOP-LEVEL DELEGATECALL outside a known MultiSend is
        // named for what it does to the Safe, before anything its calldata
        // claims — the sign block's `.delegateCall` reading, in the feed's
        // words, so the row and the sheet cannot disagree about it.
        if SafeGatewayShape.int(tx["operation"]) == 1, let to = tx["to"] as? String,
           !SafeCalldata.isKnownMultiSend(to) {
            return String(localized: "a call that runs another contract's code as the Safe")
        }
        // A CoW order proven against the id it pre-signs names
        // the row by what it trades, as the sign block will.
        if let cow = CowOrders.title(tx, chainId: chain.chainId, token: { address in
            if address == CowOrders.native { return ClearSign.Token(ticker: nativeSymbol(chain), decimals: 18) }
            guard let fact = facts[address.lowercased()], let s = fact.symbol, let d = fact.decimals else { return nil }
            return ClearSign.Token(ticker: s, decimals: d)
        }) {
            return cow
        }
        // An executed batch read off the history LIST, which
        // carries the gateway's own count and no decoded calls.
        if tx["dataDecoded"] == nil, let count = SafeGatewayShape.int(tx["actionCount"]), count > 1 {
            return String(localized: "a batch of \(count) actions")
        }
        if let decoded = tx["dataDecoded"] as? [String: Any] {
            // The protocol's own words beat a method name split on its
            // capitals — but never the readings above that already name a
            // transfer, an approval or a batch by what it moves.
            let method = decoded["method"] as? String
            if !["transfer", "approve", "multiSend"].contains(method ?? ""),
               let phrase = clearPhrase(tx, chain: chain, safeAddress: safeAddress, facts: facts) {
                return phrase
            }
            return describe(decoded: decoded, fallbackTo: tx["to"] as? String, chain: chain, facts: facts)
        }
        let to = tx["to"] as? String
        let rawValue = Double(tx["value"] as? String ?? "0") ?? 0
        let dataStr = tx["data"] as? String
        let hasData = !(dataStr == nil || dataStr == "0x")
        // Safe's own "reject" shape: a zero-value, no-data call to the Safe
        // ITSELF, proposed solely to burn this nonce so a rival pending
        // transaction can never execute. It carries no `dataDecoded` (there's
        // nothing to decode), so without this check it fell through to the
        // generic "a transaction" — the one Safe-native action whose whole
        // point is that it moves nothing, described identically to a mystery.
        if rawValue == 0, !hasData, let to, to.lowercased() == safeAddress.lowercased() {
            return String(localized: "a rejection — blocks any other transaction at this nonce")
        }
        if hasData, let phrase = clearPhrase(tx, chain: chain, safeAddress: safeAddress, facts: facts) {
            return phrase
        }
        if rawValue > 0 {
            let amountText = "\(WalletIngest.format(rawValue / pow(10, 18))) \(nativeSymbol(chain))"
            if let to {
                return String(localized: "a transfer of \(amountText) to \(label(to))")
            }
            return String(localized: "a transfer of \(amountText)")
        }
        return String(localized: "a transaction")
    }

    /// One decoded call, described. Split out from `describe` so a batch's
    /// NESTED calls are named by the exact same rules as a top-level one.
    private static func describe(decoded: [String: Any], fallbackTo: String?, chain: Chain,
                                 facts: TokenFacts) -> String {
        guard let method = decoded["method"] as? String, !method.isEmpty else {
            return String(localized: "a transaction")
        }
        let params = (decoded["parameters"] as? [[String: Any]]) ?? []
        // A BATCH (2026-07-30). `multiSend` is not an edge case — it was 96 of
        // 100 transactions on a real measured Safe, because every Safe web-app
        // action that touches more than one thing bundles this way. Rendering
        // the overwhelmingly common case as "multi send" was honest and
        // useless. The nested calls arrive fully decoded on the parameter's
        // own `valueDecoded` (measured: 114 nested entries, each with its own
        // `dataDecoded`), so a batch is named by what it actually DOES.
        if method == "multiSend", let inner = batchCalls(params) {
            return describeBatch(inner, chain: chain, facts: facts)
        }
        if let phrase = controlPhrase(method: method, params: params) {
            return phrase
        }
        if method == "transfer", let to = param(params, "to") {
            if let amountText = tokenAmountText(contract: fallbackTo, rawParam: param(params, "value"), facts: facts) {
                return String(localized: "a transfer of \(amountText) to \(label(to))")
            }
            return String(localized: "a transfer to \(label(to))")
        }
        if method == "approve", let spender = param(params, "spender") {
            // ERC-20's own max-uint256 approval, the same threshold the
            // approvals card prices a grant unlimited at — read here so the
            // two surfaces can never disagree about which grants are
            // unlimited.
            if let raw = param(params, "value").flatMap(Double.init), raw >= WalletApprovals.unlimitedThreshold {
                return String(localized: "an unlimited approval for \(label(spender))")
            }
            if let amountText = tokenAmountText(contract: fallbackTo, rawParam: param(params, "value"), facts: facts) {
                return String(localized: "an approval for \(label(spender)) to spend \(amountText)")
            }
            return String(localized: "an approval for \(label(spender))")
        }
        if params.isEmpty, let fallbackTo {
            return String(localized: "\(humanize(method)) on \(label(fallbackTo))")
        }
        return humanize(method)
    }

    /// A call that changes who controls the Safe, named for that
    /// rather than split on its capitals — "enable module" said nothing about
    /// a contract that can move funds without a signature. The address is
    /// read POSITIONALLY: `disableModule(prevModule, module)` puts the module
    /// second behind a list cursor, and `changeMasterCopy`'s parameter is
    /// `_masterCopy` in Safe's own ABI, so a name lookup would miss it.
    /// Nil for anything else, and for a call whose address is not there.
    private static func controlPhrase(method: String, params: [[String: Any]]) -> String? {
        func address(at index: Int) -> String? {
            guard params.indices.contains(index) else { return nil }
            return params[index]["value"] as? String
        }
        switch method {
        case "enableModule":
            guard let module = address(at: 0) else { return nil }
            return String(localized: "a new module (\(label(module))) that can move funds without a signature")
        case "disableModule":
            guard let module = address(at: 1) else { return nil }
            return String(localized: "removing a module (\(label(module)))")
        case "setGuard":
            guard let guardAddress = address(at: 0) else { return nil }
            return String(localized: "a new transaction guard (\(label(guardAddress)))")
        case "setFallbackHandler":
            guard let handler = address(at: 0) else { return nil }
            return String(localized: "a new fallback handler (\(label(handler))) that can answer for the Safe")
        case "changeMasterCopy":
            guard let code = address(at: 0) else { return nil }
            return String(localized: "replacing the Safe's own code (\(label(code)))")
        default:
            return nil
        }
    }

    /// The nested calls inside a `multiSend` parameter list, or nil when the
    /// service didn't decode them (an undecodable batch stays "multi send"
    /// rather than claiming a count it can't see).
    private static func batchCalls(_ params: [[String: Any]]) -> [[String: Any]]? {
        for p in params {
            if let decoded = p["valueDecoded"] as? [[String: Any]], !decoded.isEmpty {
                return decoded
            }
        }
        return nil
    }

    /// A batch named by its contents: one call describes itself, a uniform
    /// batch names its verb ("a batch of 12 transfers"), a mixed one stays
    /// honestly generic ("a batch of 5 actions") rather than naming whichever
    /// call happened to be first.
    private static func describeBatch(_ calls: [[String: Any]], chain: Chain, facts: TokenFacts) -> String {
        if calls.count == 1, let only = calls[0]["dataDecoded"] as? [String: Any] {
            return describe(decoded: only, fallbackTo: calls[0]["to"] as? String, chain: chain, facts: facts)
        }
        let methods = Set(calls.compactMap { ($0["dataDecoded"] as? [String: Any])?["method"] as? String })
        guard methods.count == 1, let verb = methods.first else {
            return String(localized: "a batch of \(calls.count) actions")
        }
        if verb == "transfer" {
            return String(localized: "a batch of \(calls.count) transfers")
        }
        return String(localized: "a batch of \(calls.count) \(humanize(verb)) calls")
    }

    /// "multiSend" → "multi send", "depositETH" → "deposit ETH" — an ABI
    /// method's camelCase as words, through `WalletRowWords.method`
    /// (splitting on every capital read "deposit e t h"). Purely
    /// cosmetic; never changes WHICH method is named, only how it reads.
    private static func humanize(_ method: String) -> String {
        WalletRowWords.method(method)
    }

    private static func hasSigned(_ tx: [String: Any], owner: String) -> Bool {
        let confs = (tx["confirmations"] as? [[String: Any]]) ?? []
        return confs.contains { ($0["owner"] as? String)?.lowercased() == owner.lowercased() }
    }

    // MARK: - The roster (2026-07-30)

    /// One owner of a Safe, and whether they've signed the transaction in
    /// hand. A Safe is the only object in this app where OTHER PEOPLE act on
    /// your behalf and you wait on them — every other bridge is solo. So the
    /// queue is rendered as the people it's actually waiting on, not as the
    /// fraction "2 of 3".
    struct Signer: Identifiable, Equatable {
        let address: String
        /// When they signed — nil means they haven't.
        let signedAt: Date?
        /// True for the watched wallet this Safe was reached through, so the
        /// roster can mark which seat is yours. False when we can't know
        /// (a directly-watched Safe doesn't say which of its N owners you are).
        let isYou: Bool
        var signed: Bool { signedAt != nil }
        var id: String { address }

        /// The person's own naming first (address book), then a Farcaster
        /// handle, then short hex — `WalletIngest.knownLabel`'s existing
        /// chain, which is exactly what it was built for.
        var displayName: String {
            WalletIngest.knownLabel(for: address) ?? WalletStore.shortAddress(address)
        }
    }

    /// The full owner roster for one pending transaction, in the Safe's own
    /// owner order (signed and unsigned alike — an unsigned owner is the whole
    /// point of the view). Empty when the Safe's config couldn't be read.
    private static func roster(owners: [String], tx: [String: Any], you: String?) -> [Signer] {
        let confs = (tx["confirmations"] as? [[String: Any]]) ?? []
        var signedAt: [String: Date] = [:]
        for c in confs {
            guard let owner = (c["owner"] as? String)?.lowercased() else { continue }
            // Safe stamps microseconds (6 fractional digits) — the exact shape
            // `ISODate.parse` already handles tolerantly, rather than
            // a second ISO8601 formatter pair here that would drift from it.
            signedAt[owner] = ISODate.parse(c["submissionDate"] as? String)
                ?? Date.distantPast
        }
        return owners.map { owner in
            Signer(address: owner,
                   signedAt: signedAt[owner.lowercased()],
                   isYou: you.map { $0.lowercased() == owner.lowercased() } ?? false)
        }
    }

    /// Reads every Safe this pass touches (watched directly, watched through
    /// a signer, or — now — owned by one of this phone's keys)
    /// and lands a thing for every newly seen pending `safeTxHash`, plus a
    /// config-change alert for any Safe whose owners, threshold, modules,
    /// guard, fallback handler or code drifted since last seen, plus
    /// the executed transactions on its history's first page. Rides
    /// `WalletIngest.refresh` inside its running guard, like the other arms.
    /// Which of `addresses` are Safes that one of `signers`, or a key of this
    /// phone's, signs for now: read from each Safe's own owners, not the
    /// index of where an address was once named. A Safe whose owners cannot
    /// be read is kept, since a Safe you follow is most often one you sign
    /// for and dropping it would hide what can move it.
    @MainActor
    static func signed(among addresses: [String], by signers: [String],
                       budget: Duration = .seconds(6)) async -> [String] {
        let keys = Set((signers + phoneOwners()).map { $0.lowercased() })
        guard !addresses.isEmpty, !keys.isEmpty else { return [] }
        // A slow host does not hold the page: what was not reached in time
        // is left for the next read, which finds the answers kept.
        let deadline = ContinuousClock.now.advanced(by: budget)
        var out: [String] = []
        for address in addresses {
            for chain in chains where isChainActive(chain) {
                guard ContinuousClock.now < deadline else { return out }
                guard let safe = await isSafe(chain: chain, address: address), safe else { continue }
                if let detail = await safeDetail(chain: chain, address: address),
                   keys.isDisjoint(with: detail.config.owners.map { $0.lowercased() }) { continue }
                out.append(address)
                break
            }
        }
        return out
    }

    @MainActor
    static func sync(context: ModelContext, addresses: [String], existing: Set<String>) async -> Int {
        let phone = phoneOwners()
        guard !addresses.isEmpty || !phone.isEmpty else { return 0 }
        var pass = Pass(seen: existing)
        for candidate in await candidates(addresses: addresses, phone: phone) {
            await syncSafe(candidate, context: context, known: addresses + phone,
                           history: true, pass: &pass)
        }
        let healed = apply(pass.heals, context: context)
        if pass.added > 0 || healed { context.saveHonestly() }
        return pass.added
    }

    /// One pass's running state, threaded through `syncSafe` so a Safe
    /// reached twice in one pass (watched directly AND through a watched
    /// owner, or on two of its owners) is checked once and never lands the
    /// same ref twice. At first the second sighting read the same
    /// `existing` snapshot as the first, so it could insert a duplicate row
    /// (found by reading, not measured).
    private struct Pass {
        /// Every ref already in the store, plus every ref landed this pass.
        var seen: Set<String>
        var added = 0
        var heals: [Heal] = []
        var configChecked = Set<String>()    // one config check per (chain,safe) per pass
        var historyChecked = Set<String>()   // one history read per (chain,safe) per pass
    }

    /// The Safe-at-a-time half of a pass — the SAME routine for the
    /// foreground sync and the background task, so the two cannot
    /// land the same transaction two different ways. `known` is who "you"
    /// may be: the watched wallets, then this phone's keys. `history` reads
    /// the executed history too, which the background task does not.
    @MainActor
    private static func syncSafe(_ candidate: Candidate, context: ModelContext, known: [String],
                                 history: Bool, pass: inout Pass) async {
        let chain = candidate.chain
        let safeAddress = candidate.safeAddress
        let configKey = "\(chain.seg)|\(safeAddress.lowercased())"

        if pass.configChecked.insert(configKey).inserted,
           let detail = await safeDetail(chain: chain, address: safeAddress) {
            if syncConfig(context: context, chain: chain, safeAddress: safeAddress,
                          ownerAddress: candidate.rowWallet, existing: pass.seen, config: detail.config) {
                pass.added += 1
            }
        }

        guard let pending = await pendingQueue(chain: chain, address: safeAddress) else { return }
        // ONE read for both facts. `safeDetail` is coalesced with a 60s
        // TTL so a second call was free, but two call sites for one fact
        // is how a nonce and an owner list end up describing different
        // moments of the same Safe.
        let detail = await safeDetail(chain: chain, address: safeAddress)
        let currentNonce = detail?.nonce
        let owners = detail?.config.owners ?? []
        // WHO "you" are. Reached through a watched signer, that
        // signer, as before. Watched directly, it used to be nobody — "we
        // don't know which of its N owners you are" — which was true only
        // while nothing in the app was an owner. Now it is the first watched
        // wallet or phone key the Safe's own owner list names; still nobody
        // when none is, and then no turn is claimed.
        let you = candidate.viaOwner ?? knownOwner(in: owners, known: known)
        let facts = await prefetchFacts(chain: chain, txs: pending)
        for tx in pending {
            guard let safeTxHash = tx["safeTxHash"] as? String else { continue }
            // STRANDED: the Safe has already executed past this nonce, so
            // this transaction can never execute — its signatures are
            // spent. Landing it as "2 of 3 signatures collected" would
            // ask for a signature that cannot possibly help, which is the
            // dead control the honesty rule forbids. It still shows in
            // the sheet's own recheck (as `.replaced`) if it was landed
            // before it went stale, and `resolveTracking` below lands its
            // own closing thing the pass it goes stale.
            if let currentNonce, let txNonce = tx["nonce"] as? Int, txNonce < currentNonce {
                continue
            }
            let ref = "wallet:safe:\(chain.seg):\(safeTxHash)"
            let required = (tx["confirmationsRequired"] as? Int) ?? 0
            let have = (tx["confirmations"] as? [[String: Any]])?.count ?? 0
            let description = describe(tx, chain: chain, safeAddress: safeAddress, facts: facts)
            // Only when we know which of the Safe's owners is "you" can we
            // honestly say whose turn it is — see `you` above.
            let yourTurn = you.map { !hasSigned(tx, owner: $0) } ?? false
            let face = rowFace(have: have, required: required, yourTurn: yourTurn,
                               knowsYou: you != nil, description: description,
                               nonce: tx["nonce"] as? Int, safeNonce: currentNonce)
            let door = safeTxURL(chain: chain, safeAddress: safeAddress, safeTxHash: safeTxHash)
            if !pass.seen.contains(ref) {
                // The door is this transaction's own page in Safe{Wallet}
                // — where the signature it asks for happens.
                let thing = Thing(kind: .transaction, title: face.title, content: door,
                                  source: sourceName, sourceRef: ref)
                thing.walletAddress = candidate.rowWallet
                thing.summary = originNote(tx)
                // Tagged structurally (not parsed from the title above) so
                // `NotifySweep.classify` can tell "your turn" apart from
                // "waiting on others" without the localized-string trap —
                // the Stripe/Cursor/Apple-Wallet tag shape.
                thing.tags = face.tags
                context.insert(thing)
                SpotlightIndex.index([thing])
                pass.seen.insert(ref)
                pass.added += 1
            } else {
                // ALREADY LANDED — and until 2026-08-17 that meant the row
                // was never touched again, while `trackPending` below kept
                // refreshing the very same counts for the room head. So the
                // feed went on saying "2 of 3 — your signature is needed"
                // after two more owners signed, or after YOU signed in the
                // Safe app, until execution finally landed a closing row;
                // the head one line above it said something else. Collected
                // as a value and applied after the loop — see `heals`.
                pass.heals.append(Heal(ref: ref, title: face.title, tags: face.tags, content: door))
            }
            // Seed/refresh tracking so this pending transaction's eventual
            // resolution (executed, or replaced by a rival at the same
            // nonce) can land its own closing thing, and so
            // `SafeRoomSource` always reads this pass's live counts
            // rather than whatever was true when the thing first landed.
            // WHO is still outstanding, from the same `confirmations` the
            // counts above come from — `roster` is the one reader of that
            // array, so the head and the sheet cannot disagree about who
            // has signed (the people rule, finally reaching the head).
            let outstanding = roster(owners: owners, tx: tx, you: you)
                .filter { !$0.signed }.map { $0.address.lowercased() }
            trackPending(ref: ref, seg: chain.seg, safeAddress: safeAddress,
                         ownerAddress: candidate.viaPhone ? nil : candidate.viaOwner,
                         have: have, required: required, yourTurn: yourTurn,
                         submittedAt: ISODate.parse(tx["submissionDate"] as? String),
                         descriptionText: description, nonce: tx["nonce"] as? Int,
                         unsignedOwners: outstanding, safeNonce: currentNonce)
        }
        // The hashes the loop-closer owns, taken BEFORE it runs: whatever it
        // closes this pass, the history below must not land a second time.
        let tracked = Set(loadTracking().filter {
            $0.value.seg == chain.seg && $0.value.safeAddress.lowercased() == safeAddress.lowercased()
        }.keys.compactMap { $0.split(separator: ":", maxSplits: 3).last.map { String($0).lowercased() } })
        let closed = await resolveTracking(context: context, chain: chain, safeAddress: safeAddress,
                                           pending: pending, currentNonce: currentNonce, existing: pass.seen)
        pass.added += closed
        if history, pass.historyChecked.insert(configKey).inserted {
            await landHistory(context: context, chain: chain, safeAddress: safeAddress,
                              rowWallet: candidate.rowWallet,
                              skip: tracked.union(pending.compactMap {
                                  ($0["safeTxHash"] as? String)?.lowercased()
                              }),
                              pass: &pass)
        }
    }

    // MARK: - Executed history

    /// The first page of a Safe's executed history, at most this many rows.
    /// The gateway's own page is twenty; one page per Safe per foreground is
    /// one request, and a Safe busier than that between two foregrounds is
    /// read back to its last twenty, never paged further.
    private static let historyCap = 20

    /// Lands every executed multisig transaction on the history's first page
    /// that the corpus does not hold yet, as the SAME closing row the
    /// loop-closer lands (`wallet:safeoutcome:<seg>:<hash>`, `landOutcome`),
    /// dated by its EXECUTION, never by this pass (the no-time rule: a row the
    /// parse cannot date is dropped by `SafeGatewayShape.history`).
    ///
    /// At first the feed knew only what it had watched go pending, so a
    /// Safe first seen today, or a transaction proposed and executed between
    /// two foregrounds, had no history at all in the corpus.
    @MainActor
    private static func landHistory(context: ModelContext, chain: Chain, safeAddress: String,
                                    rowWallet: String, skip: Set<String>, pass: inout Pass) async {
        let read = await SafeServiceGate.get(
            "\(baseURL(chain))/safes/\(EIP55.checksum(safeAddress))/transactions/history")
        guard let rows = SafeGatewayShape.history(read.json, cap: historyCap) else { return }
        let fresh = rows.filter { row in
            guard let hash = (row["safeTxHash"] as? String)?.lowercased() else { return false }
            return !skip.contains(hash) && !pass.seen.contains("wallet:safeoutcome:\(chain.seg):\(hash)")
        }
        guard !fresh.isEmpty else { return }
        let facts = await prefetchFacts(chain: chain, txs: fresh)
        for row in fresh {
            guard let hash = (row["safeTxHash"] as? String)?.lowercased(),
                  let executedAt = ISODate.parse(row["executionDate"] as? String)
            else { continue }
            let landed = await landOutcome(context: context, chain: chain, hash: hash, tx: row,
                                           executed: true, safeAddress: safeAddress,
                                           ownerAddress: rowWallet, existing: pass.seen,
                                           capturedAt: executedAt, facts: facts)
            if landed > 0 {
                pass.seen.insert("wallet:safeoutcome:\(chain.seg):\(hash)")
                pass.added += landed
            }
        }
    }

    // MARK: - Background reach

    /// The background task's Safe read: the queue of every Safe this app has
    /// confirmed real, read through the Client Gateway and landed exactly as
    /// the foreground does (`syncSafe`), so a signature waiting on you is a
    /// row — and, through the notify sweep that runs next, a notification —
    /// while the app is closed. At first a Safe was read only on a
    /// foreground, so "your signature is needed" reached the lock screen only
    /// after you had already opened the app.
    ///
    /// BOUNDED, because iOS gives this task seconds: Safes one at a time,
    /// each queue's detail reads sequential and capped (`queueDetailCap`),
    /// the gateway's burst discipline unchanged; a wall-clock `budget`; and
    /// the task's expiration handler cancels it, which every read honours.
    /// No history and no owner lookups — the detected registry IS the list,
    /// and every entry in it already cleared the spam filter once.
    @MainActor
    static func backgroundSweep(context: ModelContext, budget: Duration = .seconds(20)) async -> Int {
        guard !DemoMode.isActive, !running else { return 0 }
        let detected = ((UserDefaults.standard.array(forKey: detectedKey) as? [String]) ?? []).sorted()
        guard !detected.isEmpty else { return 0 }
        running = true
        // The sweep ends with its own prune, for the same reason the
        // foreground pass does: `watched` is read once below, and
        // a wallet unfollowed mid-sweep keeps filing until the sweep is over.
        // Declared first, so it runs after `running` is cleared and consumes
        // the queue.
        defer { FollowPrune.pruneUnwatchedWallets(context: context) }
        defer { running = false }
        // Resolved, so an owner followed by name still reaches its Safe:
        // the arm below forgets a Safe nobody reaches.
        let watched = WalletStore.shared.followedAddresses
        let phone = phoneOwners()
        let deadline = ContinuousClock.now.advanced(by: budget)
        var pass = Pass(seen: IngestSupport.existingSourceRefs(context, source: sourceName))
        for entry in detected {
            guard !Task.isCancelled, ContinuousClock.now < deadline else { break }
            let parts = entry.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2, let chain = chains.first(where: { $0.seg == parts[0] }),
                  isChainActive(chain) else { continue }
            let safeAddress = parts[1]
            // File the rows where the foreground would: under the Safe when
            // it is watched itself, else under the watched owner that reaches
            // it, else (a phone-only Safe) under the Safe.
            let owners = await safeDetail(chain: chain, address: safeAddress)?.config.owners ?? []
            let candidate: Candidate
            if watched.contains(safeAddress.lowercased()) {
                candidate = Candidate(chain: chain, safeAddress: safeAddress, viaOwner: nil)
            } else if let owner = knownOwner(in: owners, known: watched) {
                candidate = Candidate(chain: chain, safeAddress: safeAddress, viaOwner: owner)
            } else if let key = knownOwner(in: owners, known: phone) {
                candidate = Candidate(chain: chain, safeAddress: safeAddress, viaOwner: key, viaPhone: true)
            } else {
                // NOBODY YOU FOLLOW REACHES IT. The registry is
                // append-only, so a Safe found through a wallet you have since
                // unfollowed stayed in it, and this arm filed its queue under
                // the Safe every night: the unfollowed person's Safe kept
                // landing in your Wallet. Read nothing; and when the owner
                // list answered, forget the Safe so the launch sweep and the
                // seat agree. An unanswered read keeps it for the next pass.
                if !owners.isEmpty, WalletStore.shared.everyNameResolved {
                    forgetDetected(seg: chain.seg, safe: safeAddress)
                }
                continue
            }
            await syncSafe(candidate, context: context, known: watched + phone,
                           history: false, pass: &pass)
        }
        let healed = apply(pass.heals, context: context)
        if pass.added > 0 || healed { context.saveHonestly() }
        NSLog("safeBackground| safes=%d landed=%d healed=%@ cancelled=%@",
              detected.count, pass.added, healed ? "yes" : "no", Task.isCancelled ? "yes" : "no")
        return pass.added
    }

    // MARK: - Keeping a landed row true

    /// One already-landed pending row's face as this pass reads it. A VALUE,
    /// collected inside the async walk and applied afterwards — never a
    /// `Thing` held across an `await`, which is the liveness class corollary 6
    /// exists for (`SafeBridge.sync` suspends on every chain, every queue read
    /// and every token-facts prefetch, and the app deletes `Thing`s on the
    /// main context throughout).
    private struct Heal {
        let ref: String
        let title: String
        let tags: [String]
        /// The row's door — healed too, so a row landed before the
        /// door existed gains it on the next pass instead of never.
        let content: String
    }

    /// Rewrites the landed rows whose face actually moved, and says whether
    /// anything changed.
    ///
    /// One fetch for the whole pass, taken HERE rather than before the walk so
    /// no model crosses a suspension, and the write is unconditional on
    /// nothing: a row whose title and tags already match is left alone, or
    /// every sync would dirty the context (and re-emit the feed's `@Query`)
    /// for a queue that hasn't moved in a week.
    @MainActor
    private static func apply(_ heals: [Heal], context: ModelContext) -> Bool {
        guard !heals.isEmpty else { return false }
        let landed = IngestSupport.thingsByRef(context, source: sourceName)
        var changed = false
        for heal in heals {
            guard let thing = landed[heal.ref], thing.isLive else { continue }
            guard thing.title != heal.title || thing.tags != heal.tags
                    || thing.content != heal.content else { continue }
            thing.title = heal.title
            thing.tags = heal.tags
            thing.content = heal.content
            SpotlightIndex.index([thing])
            changed = true
        }
        return changed
    }

    /// The title and tags one pending transaction wears — the SINGLE
    /// definition, read by both the landing path and the heal above so a row
    /// cannot say one thing when it arrives and another when it updates.
    ///
    /// "Ready to execute" is its own face rather than a fraction (2026-08-17).
    /// `have >= required` means the threshold is MET: nobody's signature is
    /// pending and what it waits on is an execution, so "3 of 3 signatures
    /// collected — waiting on others" was wrong twice in one line. An earlier ruling named
    /// this state for its delight toast and no row ever wore it.
    ///
    /// It also fixes a false alarm: `yourTurn` is `!hasSigned(you)` alone, so
    /// a 2-of-3 whose other two owners had both signed said "your signature is
    /// needed" and — since (7) — fired a lock-screen alarm for a transaction
    /// that needed nothing from you. The ready branch is tested FIRST, and the
    /// "Your turn" tag `NotifySweep` keys on now rides `awaitsYou`.
    ///
    /// The rule itself lives in `SafeRoom.Entry`, which is Foundation-only and
    /// harness-compiled — two copies of "what does ready mean" would drift,
    /// and then the feed row and the room head above it would disagree about
    /// the same transaction.
    static func rowFace(have: Int, required: Int, yourTurn: Bool, knowsYou: Bool,
                        description: String, nonce: Int? = nil, safeNonce: Int? = nil) -> (title: String, tags: [String]) {
        let entry = SafeRoom.Entry(ref: "", safeAddress: "", have: have, required: required,
                                   yourTurn: yourTurn, submittedAt: nil,
                                   descriptionText: description, nonce: nonce,
                                   safeNonce: safeNonce)
        if entry.isReady {
            // A THRESHOLD MET IS NOT A TRANSACTION THAT CAN BE SENT
            // (2026-09-07). A Safe executes one transaction per nonce, in
            // order, so a fully-signed one at position N+2 waits on the two
            // in front of it — and telling somebody it is "ready to execute"
            // sends them to their Safe app to press a button that is not
            // there. The room head above this row learned the same lesson in
            // the same pass; both read `SafeRoom.Entry.isExecutable`, so
            // there is one answer rather than two that can disagree (the
            // earlier finding: "the head one line above it said something
            // else").
            if let blocked = entry.blockedBy {
                let title = blocked == 1
                    ? String(localized: "Fully signed — \(description) is behind 1 earlier transaction")
                    : String(localized: "Fully signed — \(description) is behind \(blocked) earlier transactions")
                // NO "Ready to execute" TAG: that tag is what raises the
                // delight moment and marks the row as actionable, and neither
                // is true while something sits in front of it.
                return (title, [])
            }
            return (String(localized: "Fully signed — \(description) is ready to execute"),
                    ["Ready to execute"])
        }
        var title = String(localized: "\(have) of \(required) signatures collected on \(description)")
        // No suffix at all when no watched wallet or phone key is an owner —
        // see `you` at the call site: we don't know which owner
        // you are.
        guard knowsYou else { return (title, []) }
        if entry.awaitsYou {
            title += String(localized: " — your signature is needed")
            return (title, ["Your turn"])
        }
        title += String(localized: " — waiting on others")
        return (title, [])
    }

    // MARK: - Loop closers (2026-08-11)

    /// The "N of M signatures collected" thing opens a question the feed
    /// never used to answer: what happened? The threshold-met moment above
    /// closes it early, sometimes — but a Safe with a 1-of-1 threshold, or
    /// one where the last signature lands outside the app's own foreground
    /// pass, never crosses that moment at all, and a REPLACED transaction
    /// (a co-signer rejecting it, or a rival executing at the same nonce)
    /// never had a closing moment to begin with. This tracks every pending
    /// transaction this app has shown, and lands a second thing the pass it
    /// leaves the live queue — executed, or replaced — so the feed states
    /// an ending instead of just going quiet.
    /// The five new fields (2026-08-11) are all OPTIONAL on purpose, not
    /// because any of them is genuinely absent — every upsert below writes
    /// all five — but because a decode of the pre-2026-08-11 shape (`seg`/
    /// `safeAddress`/`ownerAddress` only) must not fail the WHOLE dictionary:
    /// `loadTracking`'s `try?` falls back to `[:]` on any decode error, which
    /// would silently drop every in-flight tracking entry on the update that
    /// ships this. Losing them is harmless self-healing (`sync` re-seeds
    /// within one pass), but a shape change should not be the reason.
    private struct TrackEntry: Codable {
        let seg: String
        let safeAddress: String
        let ownerAddress: String?
        var have: Int?
        var required: Int?
        var yourTurn: Bool?
        var submittedAt: Date?
        var descriptionText: String?
        /// The Safe's own nonce — the queue POSITION (2026-08-17). Two
        /// tracked transactions sharing one are rivals: a Safe executes
        /// exactly one per nonce, so a signature spent on the loser is spent
        /// for nothing (which could state this in the sheet and not at
        /// the room head, because this field wasn't kept). Optional like its
        /// neighbours, so an entry written before this shipped decodes fine
        /// and picks the nonce up on the next sync pass.
        var nonce: Int?
        /// The owners who have NOT signed this yet, lowercased (2026-09-07).
        ///
        /// An earlier ruling says this bridge is about PEOPLE — "who to go ask" is the
        /// only thing a fraction cannot say — and `SafeQueueCard` has drawn
        /// the full lit/dim roster since that day. The ROOM HEAD could not,
        /// and said so in `SafeRoom.stateLabel`'s own doc: "this card holds
        /// no owner roster … so '2 others' would be a claim about who, made
        /// from a number that only says how many more." That was true because
        /// this field did not exist, not because the fact was unavailable —
        /// `roster` computes it every pass from the same `confirmations` the
        /// counts come from. Keeping it costs one array of hex per pending
        /// transaction and no request at all.
        var unsignedOwners: [String]?
        /// The SAFE's own current nonce at the last sync (2026-09-07) — the
        /// position it will execute next, which is what turns this
        /// transaction's own `nonce` from a bare number into a place in a
        /// queue. Stored per entry rather than per Safe so `SafeRoom` stays
        /// Foundation-only with one store to read; it is rewritten every pass
        /// for every entry, so the copies cannot drift.
        var safeNonce: Int?
    }
    private static let trackingKey = "wallet.safe.tracking.v1"

    private static func loadTracking() -> [String: TrackEntry] {
        guard let data = UserDefaults.standard.data(forKey: trackingKey),
              let decoded = try? JSONDecoder().decode([String: TrackEntry].self, from: data)
        else { return [:] }
        return decoded
    }
    private static func saveTracking(_ dict: [String: TrackEntry]) {
        guard let data = try? JSONEncoder().encode(dict) else { return }
        UserDefaults.standard.set(data, forKey: trackingKey)
    }

    /// Seeds OR refreshes one pending transaction's tracking entry — called
    /// every pass for every live pending tx, not just newly-landed ones, so
    /// `have`/`required` stay current for `SafeRoomSource` even when no new
    /// `Thing` lands (2026-08-11). The loop-closer identity fields
    /// (`seg`/`safeAddress`/`ownerAddress`) are set once and never rewritten.
    private static func trackPending(ref: String, seg: String, safeAddress: String, ownerAddress: String?,
                                     have: Int, required: Int, yourTurn: Bool,
                                     submittedAt: Date?, descriptionText: String, nonce: Int? = nil,
                                     unsignedOwners: [String] = [], safeNonce: Int? = nil) {
        var tracking = loadTracking()
        var entry = tracking[ref] ?? TrackEntry(seg: seg, safeAddress: safeAddress, ownerAddress: ownerAddress)
        entry.have = have
        entry.required = required
        entry.yourTurn = yourTurn
        entry.submittedAt = submittedAt
        entry.descriptionText = descriptionText
        entry.nonce = nonce
        // EMPTY IS NOT "NOBODY IS OUTSTANDING". A pass that could not read the
        // owner list must not overwrite a roster it already has with silence —
        // that would render as "waiting on nobody" beside a count saying two
        // signatures are missing. So an empty read leaves the last known
        // roster in place, and only a real one replaces it.
        if !unsignedOwners.isEmpty { entry.unsignedOwners = unsignedOwners }
        if let safeNonce { entry.safeNonce = safeNonce }
        tracking[ref] = entry
        saveTracking(tracking)
    }

    /// One currently-open pending transaction, for `SafeRoomSource` — the
    /// public-facing shape of `TrackEntry`, read fresh off the tracking store
    /// every call rather than cached again, since `loadTracking` is already a
    /// single UserDefaults read.
    struct PendingSnapshot {
        let ref: String
        let safeAddress: String
        let ownerAddress: String?
        let have: Int
        let required: Int
        let yourTurn: Bool
        let submittedAt: Date?
        let descriptionText: String
        /// The queue position — see `TrackEntry.nonce`. Nil for an entry
        /// tracked before 2026-08-17 and not yet re-seen by a sync pass;
        /// `SafeRoom` never treats an unknown position as a rival, so the
        /// gap costs a missing warning and never a false one.
        let nonce: Int?
        /// Owners who have not signed yet — see `TrackEntry.unsignedOwners`.
        /// Empty means "not known", never "nobody".
        let unsignedOwners: [String]
        /// The Safe's own next-to-execute nonce — see `TrackEntry.safeNonce`.
        let safeNonce: Int?
    }

    /// Every pending transaction this app is currently watching for a
    /// resolution — i.e. exactly the set `resolveTracking` will check next
    /// pass. Costs no network: it is the loop-closer's own persisted state.
    static func pendingSnapshot() -> [PendingSnapshot] {
        loadTracking().map { ref, e in
            PendingSnapshot(ref: ref, safeAddress: e.safeAddress, ownerAddress: e.ownerAddress,
                            have: e.have ?? 0, required: e.required ?? 0, yourTurn: e.yourTurn ?? false,
                            submittedAt: e.submittedAt, descriptionText: e.descriptionText ?? "",
                            nonce: e.nonce, unsignedOwners: e.unsignedOwners ?? [],
                            safeNonce: e.safeNonce)
        }
    }

    /// How many live pending transactions each owner has yet to sign, keyed by
    /// lowercased address (2026-09-07) — for the account page's roster, which
    /// said "signs with you" under every name and so said nothing about any of
    /// them.
    ///
    /// Reads the same tracking store the room head does, so it costs one
    /// UserDefaults read and no network. An owner absent from the map owes
    /// nothing THAT WE KNOW OF — see the caller, which will not turn that into
    /// an all-clear unless there is a queue for them to have cleared.
    static func outstandingCounts() -> [String: Int] {
        var out: [String: Int] = [:]
        for entry in pendingSnapshot() {
            for owner in entry.unsignedOwners { out[owner.lowercased(), default: 0] += 1 }
        }
        return out
    }

    /// How many pending transactions are tracked at all — the denominator the
    /// roster needs to tell "signed everything" apart from "we never read the
    /// owner list".
    static func pendingCountForRoster() -> Int { pendingSnapshot().count }

    /// "under a day" / "a day" / "N days" — composes into both the executed
    /// and replaced closing sentences below.
    private static func elapsedPhrase(_ seconds: TimeInterval) -> String {
        let days = max(0, Int(seconds / 86_400))
        if days == 0 { return String(localized: "under a day") }
        if days == 1 { return String(localized: "a day") }
        return String(localized: "\(days) days")
    }

    /// Lands the closing thing for one resolved transaction and stops
    /// tracking it. Duration reads Safe's OWN `submissionDate`/`executionDate`
    /// (the transaction's real clock) rather than an app-observed timestamp —
    /// more accurate, and needs nothing persisted beyond the tracking entry
    /// itself.
    ///
    /// `capturedAt` dates the row by the transaction's own clock when the
    /// caller has one (the executed history); `facts` is a
    /// prefetch the caller already made for several rows at once.
    @MainActor
    private static func landOutcome(context: ModelContext, chain: Chain, hash: String, tx: [String: Any],
                                    executed: Bool, safeAddress: String, ownerAddress: String?,
                                    existing: Set<String>, capturedAt: Date? = nil,
                                    facts prefetched: TokenFacts? = nil) async -> Int {
        let ref = "wallet:safeoutcome:\(chain.seg):\(hash)"
        guard !existing.contains(ref) else { return 0 }
        let facts: TokenFacts
        if let prefetched { facts = prefetched } else { facts = await prefetchFacts(chain: chain, txs: [tx]) }
        let description = describe(tx, chain: chain, safeAddress: safeAddress, facts: facts)
        let elapsed = ISODate.parse(tx["submissionDate"] as? String).map { start -> String in
            let end = executed ? (ISODate.parse(tx["executionDate"] as? String) ?? .now) : .now
            return elapsedPhrase(end.timeIntervalSince(start))
        }
        let title: String
        let failed = executed && (tx["isSuccessful"] as? Bool) == false
        if failed {
            title = elapsed.map { String(localized: "Failed after \($0) — \(description) didn't go through") }
                ?? String(localized: "Failed — \(description) didn't go through")
        } else if executed {
            title = elapsed.map { String(localized: "Executed after \($0) — \(description) went through") }
                ?? String(localized: "Executed — \(description) went through")
        } else {
            title = elapsed.map {
                String(localized: "Replaced after \($0): \(description) never ran; another transaction took its nonce")
            } ?? String(localized: "Replaced: \(description) never ran; another transaction took its nonce")
        }
        // The closing row opens the same transaction page the pending row did:
        // Safe's page states executed or replaced by itself.
        let thing = Thing(kind: .transaction, title: title,
                          content: safeTxURL(chain: chain, safeAddress: safeAddress, safeTxHash: hash),
                          source: sourceName, sourceRef: ref)
        thing.walletAddress = ownerAddress ?? safeAddress
        thing.summary = originNote(tx)
        // The receipt reads the outcome here: the title is in the phone's language.
        thing.tags.append(failed ? "Failed" : executed ? "Executed" : "Replaced")
        if let capturedAt { thing.capturedAt = capturedAt }
        context.insert(thing)
        SpotlightIndex.index([thing])
        return 1
    }

    /// Checks every tracked pending transaction for THIS (chain, Safe)
    /// against this pass's own queue read — no extra request for the common
    /// case (still pending). A tracked hash that vanished from the
    /// `executed=false` queue is executed (confirmed via the single-tx
    /// endpoint rather than assumed, so a flaky page can't read as a false
    /// "went through"). One that never ran and whose nonce the Safe has passed
    /// was replaced by a rival: the gateway drops it from the queue too, so
    /// it is closed only once the rival itself is seen, because the Safe's
    /// nonce can move before this transaction's own execution is indexed.
    @MainActor
    private static func resolveTracking(context: ModelContext, chain: Chain, safeAddress: String,
                                        pending: [[String: Any]], currentNonce: Int?,
                                        existing: Set<String>) async -> Int {
        var tracking = loadTracking()
        let scoped = tracking.filter {
            $0.value.seg == chain.seg && $0.value.safeAddress.lowercased() == safeAddress.lowercased()
        }
        guard !scoped.isEmpty else { return 0 }
        var byHash: [String: [String: Any]] = [:]
        for tx in pending {
            guard let h = tx["safeTxHash"] as? String else { continue }
            byHash[h] = tx
        }
        var added = 0
        for (ref, entry) in scoped {
            let hash = ref.split(separator: ":", maxSplits: 3).map(String.init).last ?? ""
            guard !hash.isEmpty else { tracking.removeValue(forKey: ref); continue }
            if let tx = byHash[hash] {
                let txNonce = tx["nonce"] as? Int
                if let currentNonce, let txNonce, txNonce < currentNonce {
                    added += await landOutcome(context: context, chain: chain, hash: hash, tx: tx,
                                               executed: false, safeAddress: safeAddress,
                                               ownerAddress: entry.ownerAddress, existing: existing)
                    tracking.removeValue(forKey: ref)
                }
                continue   // still live — leave tracked
            }
            // The gateway takes a bare `safeTxHash` as a transaction id
            // (measured), so this stays one read keyed on what we hold. On the
            // Safe's circuit, already open: a hash alone would open its own.
            guard let root = SafeGatewayShape.txRow(
                    await IngestSupport.$torIsolation.withValue(safeAddress.lowercased(), operation: {
                        await SafeServiceGate.get("\(baseURL(chain))/transactions/\(hash)")
                    }).json)
            else { continue }   // unreachable or throttled this pass — recheck next time
            let executed = (root["isExecuted"] as? Bool) == true
            if executed {
                // Went through or failed: not said until the body says which.
                guard root["isSuccessful"] is Bool else { continue }
            } else {
                guard let currentNonce, let txNonce = root["nonce"] as? Int, txNonce < currentNonce,
                      SafeGatewayShape.rivalExecuted(
                        await SafeServiceGate.get("\(baseURL(chain))/safes/\(EIP55.checksum(safeAddress))/multisig-transactions?nonce=\(txNonce)").json,
                        nonce: txNonce, hash: hash)
                else { continue }
            }
            added += await landOutcome(context: context, chain: chain, hash: hash, tx: root,
                                       executed: executed, safeAddress: safeAddress,
                                       ownerAddress: entry.ownerAddress, existing: existing)
            tracking.removeValue(forKey: ref)
        }
        saveTracking(tracking)
        return added
    }

    // MARK: - Connect-time discovery (2026-08-13)

    /// What `signerSafes` found, with "couldn't look" kept apart from "found
    /// none" (the rule `FollowImportSheet` quotes: a read that FAILED and
    /// a read that found nothing are two different facts and never share a
    /// line). A connect picker that says "you sign on no Safes" because
    /// api.safe.global was down has stated something it doesn't know.
    struct SignerLookup {
        var safes: [WalletConnectPlan.FoundSafe] = []
        /// False when NO chain answered. A partial read is `true` with
        /// `truncated` set — some chains answering is still a real finding.
        var reachable = true
        /// Set when the budget or the cap cut the walk short, so the caller
        /// can say so rather than presenting a prefix as the whole list.
        var truncated = false
    }

    /// Every Safe that currently names one of `addresses` as an owner —
    /// BOUNDED, because this runs while somebody is waiting on a sheet.
    ///
    /// Three bounds, each measured against a real hazard rather than picked:
    ///
    /// (1) **The spam filter is `nonce > 0` PLUS current ownership.**
    ///     `/owners/{addr}/safes/` answers for any address ever named an
    ///     owner at deployment, and nothing requires that owner's consent —
    ///     measured 2026-07-30, vitalik.eth returns 59 on eth alone,
    ///     overwhelmingly not his. A decoy is free to deploy; one that has
    ///     actually EXECUTED something cost its deployer real gas. Ownership
    ///     is then re-confirmed against the Safe's own live owner list, since
    ///     the reverse index is not the same claim as "is an owner today".
    ///     This is deliberately WEAKER than `candidates`' filter, which also
    ///     demands a non-empty pending queue: that is right for a feed (only
    ///     surface what needs doing) and wrong here, because a Safe you use
    ///     every week has an empty queue most of the time and is exactly what
    ///     somebody connecting a wallet wants offered.
    ///
    /// (2) **A hard read cap.** The free tier is 2 RPS, so detailing 59
    ///     candidates is a 30-second sheet. `detailBudget` caps how many
    ///     Safes are confirmed per connect; the rest are not silently
    ///     dropped, they set `truncated`.
    ///
    /// (3) **A wall-clock budget**, `TodayBrief.liveReadBudget`'s shape: a
    ///     flaky host must not own a screen the person is standing in front
    ///     of. Missing the budget contributes nothing and says so.
    ///
    /// Solana accounts are skipped — Safe is EVM only, and asking about a
    /// base58 address is a request that can only ever 404.
    @MainActor
    /// `requireExecuted: false` drops the `nonce > 0` spam filter, and there
    /// is exactly one caller allowed to ask for that: `SafeSigner`, about the
    /// address THIS APP generated moments ago (an amendment). The filter
    /// exists because `/owners/{addr}/safes/` answers for any address ever
    /// named an owner and a decoy Safe is free to deploy — but a decoy has to
    /// be deployed naming an address that already exists, and a freshly
    /// generated 32-byte key has never appeared anywhere. So for that one
    /// address the spam risk is not merely low, it is impossible by
    /// construction — while a brand-new 2-of-2 the person just added us to
    /// has `nonce == 0` and would otherwise be invisible on the very screen
    /// that has to warn them about it.
    static func signerSafes(for addresses: [String],
                            budget: Duration = .seconds(8),
                            detailBudget: Int = 12,
                            requireExecuted: Bool = true) async -> SignerLookup {
        let owners = addresses.filter { ENS.isHexAddress($0) }
        guard !owners.isEmpty else { return SignerLookup() }

        let deadline = ContinuousClock.now.advanced(by: budget)
        var out = SignerLookup()
        var answered = false
        var details = 0
        var seen = Set<String>()

        for chain in chains where isChainActive(chain) {
            for owner in owners {
                guard ContinuousClock.now < deadline else {
                    out.truncated = true
                    out.reachable = answered
                    return out
                }
                guard let owned = await ownerSafes(chain: chain, address: owner) else { continue }
                answered = true
                for safeAddress in owned {
                    guard seen.insert(safeAddress.lowercased()).inserted else { continue }
                    guard details < detailBudget else { out.truncated = true; continue }
                    guard ContinuousClock.now < deadline else { out.truncated = true; break }
                    details += 1
                    guard let detail = await safeDetail(chain: chain, address: safeAddress),
                          !requireExecuted || detail.nonce > 0,
                          // The reverse index says "was named an owner"; this
                          // says "is one now". A removed signer must not be
                          // offered a wallet they can no longer act on.
                          detail.config.owners.contains(owner.lowercased())
                    else { continue }
                    out.safes.append(WalletConnectPlan.FoundSafe(address: safeAddress,
                                                                owner: owner,
                                                                chain: chain.seg))
                }
            }
        }
        out.reachable = answered
        return out
    }

    @MainActor private static var running = false
    /// Whether the background sweep is in flight — `FollowPrune` reads it
    /// beside `WalletIngest.isRefreshing`.
    @MainActor static var isSweeping: Bool { running }

    /// A standalone sync for `SafeScreen`'s on-appear, matching
    /// `PeerBridge.syncNow`/`PrivacyPoolsBridge.syncNow`'s shape: resolves the
    /// watched wallets itself and reads the existing-refs set scoped to
    /// `sourceName` (2026-08-11 — Safe earned its own chip, so this is no
    /// longer the "Wallet" set `WalletIngest.refresh`'s own pass uses).
    /// What a sync on the Safe page may say. `landed(0)` is
    /// "Up to date", so it is returned ONLY when the pass was answered: a
    /// pass in which Safe refused every read used to land exactly there, in
    /// confirm green, and `SafeScreen`'s "Couldn't reach Safe" branch was
    /// unreachable code because this returned `Int?` and never nil.
    enum SyncResult: Equatable {
        case landed(Int)
        /// Safe's shared keyless quota refused the pass. `landed` counts what
        /// arrived before it did.
        case throttled(until: Date?, landed: Int)
        case unreachable
    }

    @MainActor
    static func syncNow(context: ModelContext) async -> SyncResult {
        guard !running else { return .landed(0) }
        running = true
        defer { running = false }
        let watched = WalletStore.shared.addresses.map(\.address)
        let addresses = await WalletIngest.resolvedAddresses(watched).filter { ENS.isHexAddress($0) }
        // A phone that holds a key reads its own Safes with no wallet watched
        // at all — the co-signer is an owner in its own right.
        guard !addresses.isEmpty || !phoneOwners().isEmpty else { return .landed(0) }
        let mark = SafeServiceGate.mark()
        var added = await sync(context: context, addresses: addresses,
                               existing: IngestSupport.existingSourceRefs(context, source: sourceName))
        // Statements waiting on this phone — read only when it
        // holds a key, on the same pass, so "your signature is needed" says
        // so for a vote as it does for a transaction.
        let statements = await SafeStatementSigner.sweep(
            context: context, existing: IngestSupport.existingSourceRefs(context, source: sourceName))
        if statements > 0 { added += statements; context.saveHonestly() }
        switch SafeServiceGate.health(since: mark) {
        case .answered: return .landed(added)
        case .throttled(let until): return .throttled(until: until, landed: added)
        case .unreachable: return added > 0 ? .landed(added) : .unreachable
        }
    }

    /// Phrases describing what changed between two config snapshots — empty
    /// when nothing that matters differs. Several can fire from ONE Safe
    /// transaction (e.g. `addOwnerWithThreshold` changes owners AND
    /// threshold together), so this always bundles into one landed thing
    /// rather than one per field.
    private static func configChangeDescriptions(old: SafeConfig, new: SafeConfig, safe: String) -> [String] {
        var out: [String] = []
        let oldOwners = Set(old.owners), newOwners = Set(new.owners)
        // A key this device exported from your account is named as yours:
        // "...b2b6" read as a stranger taking the Safe.
        func label(_ owner: String) -> String {
            if YourAccountExport.isExported(owner, for: safe) { return String(localized: "your exported key") }
            return WalletIngest.knownLabel(for: owner) ?? WalletStore.shortAddress(owner)
        }
        for added in newOwners.subtracting(oldOwners).sorted() {
            let label = label(added)
            out.append(String(localized: "gained a new owner (\(label))"))
        }
        for removed in oldOwners.subtracting(newOwners).sorted() {
            let label = label(removed)
            out.append(String(localized: "lost an owner (\(label))"))
        }
        if old.threshold != new.threshold {
            out.append(String(localized: "changed its signature threshold from \(old.threshold) to \(new.threshold)"))
        }
        let oldModules = Set(old.modules), newModules = Set(new.modules)
        // A module bypasses the owner threshold entirely — the highest-stakes
        // config fact this bridge can state, worded plainly rather than
        // folded into a generic "settings changed" line.
        for added in newModules.subtracting(oldModules).sorted() {
            let label = WalletIngest.knownLabel(for: added) ?? WalletStore.shortAddress(added)
            out.append(String(localized: "enabled a module (\(label)) that can move funds without a signature"))
        }
        for removed in oldModules.subtracting(newModules).sorted() {
            let label = WalletIngest.knownLabel(for: removed) ?? WalletStore.shortAddress(removed)
            out.append(String(localized: "removed a module (\(label))"))
        }
        if old.guardAddr != new.guardAddr {
            if let g = new.guardAddr {
                out.append(String(localized: "set a transaction guard (\(WalletIngest.knownLabel(for: g) ?? WalletStore.shortAddress(g)))"))
            } else {
                out.append(String(localized: "removed its transaction guard"))
            }
        }
        // The fallback handler and the Safe's own code, stated
        // only between two snapshots that both READ them — see `extrasRead`.
        if old.extrasRead == true, new.extrasRead == true {
            if old.fallbackHandler != new.fallbackHandler {
                if let h = new.fallbackHandler {
                    out.append(String(localized: "set a new fallback handler (\(WalletIngest.knownLabel(for: h) ?? WalletStore.shortAddress(h))) that can answer for it"))
                } else {
                    out.append(String(localized: "removed its fallback handler"))
                }
            }
            if old.implementation != new.implementation, let code = new.implementation {
                out.append(String(localized: "replaced its own code (\(WalletIngest.knownLabel(for: code) ?? WalletStore.shortAddress(code)))"))
            }
        }
        return out
    }

    /// The config changes that hand somebody new a way to act as the Safe
    /// without its owners' signatures: a new fallback handler
    /// (it answers EIP-1271 signature checks on the Safe's behalf) or new
    /// code. Tagged `Control changed`, which `NotifySweep` raises exactly as
    /// it raises `Module added` — the same news, "something new can move your
    /// funds". Only between snapshots that both read the fields.
    private static func controlChanged(old: SafeConfig, new: SafeConfig) -> Bool {
        guard old.extrasRead == true, new.extrasRead == true else { return false }
        return (old.fallbackHandler != new.fallbackHandler && new.fallbackHandler != nil)
            || (old.implementation != new.implementation && new.implementation != nil)
    }

    /// A change's name: the first 16 hex of SHA-256 over both snapshots'
    /// fields in a fixed order, so every device that saw the same move
    /// writes the same `sourceRef`.
    private static func changeDigest(old: SafeConfig, new: SafeConfig) -> String {
        func line(_ c: SafeConfig) -> String {
            [String(c.threshold), c.owners.joined(separator: ","), c.modules.joined(separator: ","),
             c.guardAddr ?? "", c.fallbackHandler ?? "", c.implementation ?? ""].joined(separator: "|")
        }
        let digest = SHA256.hash(data: Data((line(old) + ">" + line(new)).utf8))
        return digest.prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    private static func configSnapshotKey(_ seg: String, _ address: String) -> String {
        "wallet.safe.config.\(seg).\(address.lowercased())"
    }

    /// Lands a thing only when `config` differs from the last-seen snapshot
    /// for this (chain, safe) — first sight seeds the baseline silently
    /// (the `WalletSafety` delegation-cursor idiom: presence of the key, not
    /// its value, is "first sight", since a config that never changes would
    /// otherwise look identical to "never checked").
    @MainActor
    private static func syncConfig(context: ModelContext, chain: Chain, safeAddress: String,
                                   ownerAddress: String, existing: Set<String>,
                                   config: SafeConfig) -> Bool {
        let key = configSnapshotKey(chain.seg, safeAddress)
        let defaults = UserDefaults.standard
        let neverChecked = defaults.data(forKey: key) == nil
        let previous: SafeConfig? = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(SafeConfig.self, from: $0) }
        guard let encoded = try? JSONEncoder().encode(config) else { return false }
        defaults.set(encoded, forKey: key)
        guard !neverChecked, let previous, previous != config else { return false }
        let phrases = configChangeDescriptions(old: previous, new: config, safe: safeAddress)
        guard !phrases.isEmpty else { return false }
        // **THE CHANGE NAMES ITSELF, NOT THE MOMENT IT WAS SEEN.**
        // Each device keeps its own snapshot, so the iPhone and the Mac both
        // land one change; named by when each noticed it, the two never
        // collapsed (`SyncReconcile.dedupeBySourceRef`), and each sheet's
        // History listed the other, a walk with no end. Named by the two
        // snapshots it moved between, every device names it alike.
        let ref = "wallet:safeconfig:\(chain.seg):\(safeAddress.lowercased()):"
            + changeDigest(old: previous, new: config)
        guard !existing.contains(ref) else { return false }
        let title = phrases.count == 1
            ? String(localized: "Your Safe \(phrases[0])")
            : String(localized: "Your Safe's settings changed: \(phrases.joined(separator: ", "))")
        // A settings change opens the Safe itself: there is no
        // per-change page, and the queue is where the owners and modules it
        // names are read and changed back.
        let thing = Thing(kind: .transaction, title: title,
                          content: safeAppURL(chain: chain, safeAddress: safeAddress),
                          source: sourceName, sourceRef: ref)
        thing.walletAddress = ownerAddress
        // Tagged structurally, not parsed from `title` — a module can move
        // this Safe's funds WITHOUT a signature, which is the same shape of
        // news as an ERC-20/permit2 approval landing (`NotifySweep.classify`
        // reuses `.approvalGranted` for it rather than a near-duplicate kind).
        var tags: [String] = []
        if !Set(config.modules).subtracting(previous.modules).isEmpty {
            tags.append("Module added")
        }
        if controlChanged(old: previous, new: config) { tags.append("Control changed") }
        if !tags.isEmpty { thing.tags = tags }
        context.insert(thing)
        SpotlightIndex.index([thing])
        return true
    }

    /// Each address's total ACTIONABLE pending-signature count — for a
    /// directly-watched Safe, every pending item (we don't know which owner
    /// "you" are, so the honest count is the whole queue); for a Safe
    /// reached through a signer, only the ones still missing THAT signer's
    /// signature, matching the "Worth doing" framing the warnings tray
    /// already gives `.safe` (an already-signed item isn't yours to act on
    /// anymore). Absent (not just zero) for an address with nothing pending
    /// anywhere. The Wallet screen's live summary row.
    /// What's pending for one address, and the door to it (2026-07-31). The count was always here; `queueURL` is `SafeBridge`'s own
    /// verified `safeAppURL(chain:safeAddress:)` — built since 2026-07-30 and,
    /// until now, never handed to the one surface that asks a person to go
    /// sign something.
    ///
    /// `queueURL` is nil when this address's pending items span MORE THAN ONE
    /// Safe or chain: the count legitimately sums across them, and picking
    /// one queue to open would send someone to a page that doesn't hold most
    /// of what the row just counted. No door beats an arbitrary one.
    struct Pending: Equatable {
        var count: Int = 0
        var queueURL: String?
        /// Set once the second contributor lands, which is what makes
        /// `queueURL` nil — tracked rather than inferred, since two Safes can
        /// each contribute a legitimately different queue.
        var spansSafes = false
    }

    @MainActor
    static func pendingCounts(addresses: [String]) async -> [String: Pending] {
        guard !addresses.isEmpty else { return [:] }
        var out: [String: Pending] = [:]
        for candidate in await candidates(addresses: addresses) {
            var pending = await pendingQueue(chain: candidate.chain, address: candidate.safeAddress) ?? []
            // Stranded entries never count — see `sync`. A tray row asking for
            // a signature on a transaction that can no longer execute is a
            // dead control wearing a number.
            if let currentNonce = await safeDetail(chain: candidate.chain,
                                                   address: candidate.safeAddress)?.nonce {
                pending = pending.filter { ($0["nonce"] as? Int) ?? Int.max >= currentNonce }
            }
            let count: Int
            if let owner = candidate.viaOwner {
                count = pending.filter { !hasSigned($0, owner: owner) }.count
            } else {
                count = pending.count
            }
            guard count > 0 else { continue }
            let key = (candidate.viaOwner ?? candidate.safeAddress).lowercased()
            let door = safeAppURL(chain: candidate.chain, safeAddress: candidate.safeAddress)
            var entry = out[key] ?? Pending()
            entry.count += count
            if entry.queueURL == nil && !entry.spansSafes {
                entry.queueURL = door
            } else if entry.queueURL != door {
                // A second Safe (or the same Safe on another chain) — the
                // count keeps summing, the door drops out.
                entry.spansSafes = true
                entry.queueURL = nil
            }
            out[key] = entry
        }
        return out
    }

    // MARK: - Live recheck (the sheet card)

    struct Check {
        enum Status {
            /// Still in the queue — the live confirmation count.
            case pending(have: Int, required: Int)
            /// Executed — the transaction went through.
            case executed
            /// It ran and its call failed: the nonce is spent, nothing it
            /// asked for happened.
            case failed
            /// No longer pending and never executed — a different
            /// transaction executed at the same nonce instead (a Safe
            /// allows exactly one live transaction per nonce), so this one
            /// can never execute now.
            case replaced
        }
        let status: Status
        /// Every owner of the Safe, signed and unsigned — the people the
        /// queue is waiting on.
        var roster: [Signer] = []
        /// The person's own Safe app, open on this Safe's queue — the one
        /// action this app deliberately can't do.
        var doorURL: String?
        /// How many OTHER pending transactions share this one's nonce. A Safe
        /// executes exactly one transaction per nonce, so a conflict means
        /// signing this one may be wasted — the subtle multisig fact almost
        /// no interface surfaces.
        var conflicts: Int = 0
        /// The Safe has already executed past this nonce while this stayed
        /// pending: it can never execute now, and the signatures on it are
        /// spent. Distinct from `.replaced`, which is the same fact observed
        /// after the transaction left the queue.
        var stranded: Bool = false

        /// Waiting on whom, in words — nil when nobody is (threshold met) or
        /// when the roster couldn't be read.
        var waitingOn: [Signer] { roster.filter { !$0.signed } }
        /// True when the threshold is met and only execution remains.
        var readyToExecute: Bool {
            if case .pending(let have, let required) = status { return required > 0 && have >= required }
            return false
        }
    }

    enum Outcome {
        case ok(Check)
        case fail(String)
    }

    static func applies(to thing: Thing) -> Bool {
        thing.sourceRef?.hasPrefix("wallet:safe:") == true && !(thing.walletAddress ?? "").isEmpty
    }

    @MainActor
    static func check(for thing: Thing) async -> Check? {
        if case .ok(let check) = await outcome(for: thing) { return check }
        return nil
    }

    /// Re-fetches the single transaction by hash (verified live 2026-07-30 —
    /// the original bridge assumed only the whole-queue endpoint was safe to
    /// rely on) and, if it's no longer pending, checks the Safe's CURRENT
    /// nonce to tell "executed" apart from "replaced by a same-nonce tx"
    /// instead of conflating both into one "resolved" state.
    @MainActor
    static func outcome(for thing: Thing) async -> Outcome {
        // Build 256: a detached Task runs LATER than it was created, so this
        // row can already be deleted by the time this line does.
        guard thing.isLive else { return .fail("That thing is no longer here.") }
        guard applies(to: thing), let ref = thing.sourceRef, let address = thing.walletAddress
        else { return .fail("not a safe thing") }
        let parts = ref.split(separator: ":", maxSplits: 3).map(String.init)
        guard parts.count == 4 else { return .fail("malformed ref") }
        let seg = parts[2], safeTxHash = parts[3]
        guard let chain = chains.first(where: { $0.seg == seg }) else { return .fail("unknown chain") }
        guard isChainActive(chain) else { return .fail("chain switched off") }
        // THE DEMO'S QUEUE: a demo ref never reaches the gateway,
        // so the sheet's Signatures block was unshowable in the demo while the
        // room's head read the seeded snapshot. The Check is built off that
        // snapshot: the unsigned owners as seeded, the signed ones the demo's
        // named people, so the block shows people, as it does live.
        if DemoMode.isActive, safeTxHash.hasPrefix("demo"),
           let entry = loadTracking()[ref], let have = entry.have, let required = entry.required {
            let unsigned = (entry.unsignedOwners ?? []).map { $0.lowercased() }
            let since = entry.submittedAt ?? .now
            let signed = ["Sam", "Mia", "Dad"].map(DemoSeedAll.counterpartyAddress(for:))
                .filter { !unsigned.contains($0.lowercased()) }
                .prefix(max(0, have))
            var people: [Signer] = signed.enumerated().map { i, owner in
                Signer(address: owner, signedAt: since.addingTimeInterval(Double(i) * 5 * 3_600), isYou: false)
            }
            people += unsigned.map {
                Signer(address: $0, signedAt: nil, isYou: $0 == entry.ownerAddress?.lowercased())
            }
            let rivals = loadTracking().filter {
                $0.key != ref && $0.value.safeAddress == entry.safeAddress
                    && $0.value.nonce != nil && $0.value.nonce == entry.nonce
            }.count
            return .ok(Check(status: .pending(have: have, required: required), roster: people,
                             doorURL: safeAppURL(chain: chain, safeAddress: entry.safeAddress),
                             conflicts: rivals))
        }
        // On the Safe's circuit when it is known here; the hash's own if not.
        let known = loadTracking()[ref]?.safeAddress.lowercased()
        let read = await IngestSupport.$torIsolation.withValue(known) {
            await SafeServiceGate.get("\(baseURL(chain))/transactions/\(safeTxHash)")
        }
        if case .throttled = read { return .fail("throttled") }
        guard let root = SafeGatewayShape.txRow(read.json) else { return .fail("unreachable") }
        // `thing.walletAddress` is either the Safe itself (directly watched)
        // or the signer that led us here — either way the transaction's own
        // `safe` field names the Safe to re-check nonce against.
        let safeAddress = (root["safe"] as? String) ?? address
        let door = safeAppURL(chain: chain, safeAddress: safeAddress)
        let detail = await safeDetail(chain: chain, address: safeAddress)
        // "You" is knowable only when the watched address is an OWNER and not
        // the Safe itself — the same rule the landing wording follows.
        let owners = detail?.config.owners ?? []
        // …or, for a row filed under the Safe itself, this phone's key when
        // the Safe names it.
        let you = owners.contains(address.lowercased()) ? address
            : knownOwner(in: owners, known: phoneOwners())
        let people = roster(owners: owners, tx: root, you: you)

        let isExecuted = (root["isExecuted"] as? Bool) ?? false
        if isExecuted {
            return .ok(Check(status: (root["isSuccessful"] as? Bool) == false ? .failed : .executed,
                             roster: people, doorURL: door))
        }
        let txNonce = (root["nonce"] as? Int) ?? -1
        if let detail, detail.nonce > txNonce {
            return .ok(Check(status: .replaced, roster: people, doorURL: door))
        }
        let required = (root["confirmationsRequired"] as? Int) ?? 0
        let have = (root["confirmations"] as? [[String: Any]])?.count ?? 0
        // Same-nonce rivals still sitting in the queue: only one of them can
        // ever execute, so signing this one may be spent effort.
        var conflicts = 0
        if let pending = await pendingQueue(chain: chain, address: safeAddress) {
            conflicts = pending.filter {
                ($0["nonce"] as? Int) == txNonce && ($0["safeTxHash"] as? String) != safeTxHash
            }.count
        }
        return .ok(Check(status: .pending(have: have, required: required),
                         roster: people, doorURL: door, conflicts: conflicts))
    }

    /// `-safeProbe YES` — reports which watched wallets are detected Safes
    /// or Safe signers (per chain), their pending counts, and any config
    /// drift about to be flagged — or the honest unreachable/none.
    @MainActor
    static func probe() async -> String {
        let watched = WalletStore.shared.addresses.map(\.address)
        let addresses = await WalletIngest.resolvedAddresses(watched).filter { ENS.isHexAddress($0) }
        guard !addresses.isEmpty else { return "no EVM wallets watched" }
        var lines: [String] = []
        for chain in chains where isChainActive(chain) {
            for address in addresses {
                guard let safe = await isSafe(chain: chain, address: address) else {
                    let why = SafeServiceGate.throttledUntil().map {
                        "throttled until \($0.formatted(.iso8601))"
                    } ?? "unreachable"
                    lines.append("\(WalletStore.shortAddress(address)) \(chain.seg): \(why)")
                    continue
                }
                if safe {
                    let pending = await pendingQueue(chain: chain, address: address) ?? []
                    lines.append("\(WalletStore.shortAddress(address)) \(chain.seg): SAFE, \(pending.count) pending")
                }
                guard let owned = await ownerSafes(chain: chain, address: address), !owned.isEmpty else { continue }
                for safeAddress in owned {
                    let pending = await pendingQueue(chain: chain, address: safeAddress) ?? []
                    let nonce = await safeDetail(chain: chain, address: safeAddress)?.nonce ?? 0
                    guard !pending.isEmpty, nonce > 0 else { continue }
                    let yourTurn = pending.filter { !hasSigned($0, owner: address) }.count
                    let live = pending.filter { ($0["nonce"] as? Int) ?? Int.max >= nonce }
                    let stranded = pending.count - live.count
                    // Nonce rivalry across the WHOLE live queue — the count of
                    // positions holding more than one transaction.
                    let byNonce = Dictionary(grouping: live) { ($0["nonce"] as? Int) ?? -1 }
                    let contested = byNonce.values.filter { $0.count > 1 }.count
                    let facts = await prefetchFacts(chain: chain, txs: Array(live.prefix(3)))
                    let titles = live.prefix(3)
                        .map { describe($0, chain: chain, safeAddress: safeAddress, facts: facts) }
                        .joined(separator: "; ")
                    lines.append("\(WalletStore.shortAddress(address)) \(chain.seg): signer on "
                        + "\(WalletStore.shortAddress(safeAddress)), \(pending.count) pending "
                        + "(\(yourTurn) need your signature, \(stranded) stranded, "
                        + "\(contested) contested nonce\(contested == 1 ? "" : "s")) "
                        + "door=\(safeAppURL(chain: chain, safeAddress: safeAddress))"
                        + (titles.isEmpty ? "" : " → \(titles)"))
                }
            }
        }
        return lines.isEmpty ? "no Safes detected" : lines.joined(separator: " | ")
    }
}

// MARK: - Clear signing's style in this app

extension ClearSign.Style {
    /// How a clear-signing description names things in Casberi: an address
    /// the way every Safe line does (`…abcd`), a contract or token the
    /// registry itself describes by that description's name, the Safe as
    /// "this Safe", and an amount in base units unless its decimals are known
    /// — `facts` are read off the token contract itself (`WalletApprovals`),
    /// never guessed. An amount it cannot state keeps the reading out of a
    /// sentence and on its labelled line.
    static func casberi(facts: [String: (symbol: String?, decimals: Int?)] = [:]) -> Self {
        Self(address: { WalletStore.shortAddress(EIP55.checksum($0)) },
             name: { _ in nil },
             token: { address in
                 guard let fact = facts[address.lowercased()],
                       let symbol = fact.symbol, let decimals = fact.decimals else { return nil }
                 return ClearSign.Token(ticker: symbol, decimals: decimals)
             },
             collection: { _ in nil },
             sender: String(localized: "this Safe"),
             date: { $0.formatted(date: .abbreviated, time: .shortened) },
             rawFallbacks: false,
             namesFromRegistry: true)
    }
}
