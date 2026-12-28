import Foundation
import SwiftData

/// Bitcoin (2026-07-27) — the third address family the Wallet seat reads,
/// beside EVM and Solana. An address is watched the same way (the paste
/// field in `WalletScreen`, gated on `BitcoinAddress.isAddress`), but the
/// read is its own arm: Bitcoin has no EVM-style RPC, no account model, and
/// no approval/DeFi surface at all — UTXOs and a public REST API (Esplora),
/// not JSON-RPC.
///
/// Keyless, via Esplora's own shape — mempool.space first, blockstream.info
/// second (measured 2026-07-27: identical JSON on `/address/<addr>`,
/// `/address/<addr>/txs`, `/tx/<txid>/status`, and `/fee-estimates`; only
/// `/v1/fees/recommended` is a mempool.space-only extension, which is why
/// the fee read below uses the shared `/fee-estimates` endpoint instead —
/// blockstream.info 404s the other one). `/blocks/tip/height` answers a bare
/// integer body, not a JSON object, so it can't ride `IngestSupport.getJSON`
/// (`JSONSerialization` refuses a top-level scalar with no `.fragmentsAllowed`
/// option — confirmed empirically, not assumed) — `rawInt` below is the one
/// place this file talks to `URLSession` directly, mirroring `LinkTitle`'s
/// same non-JSON-body pattern.
///
/// **What this bridge does NOT claim.** No merchant names (nothing to read —
/// a UTXO carries no counterparty identity at all, only addresses and
/// amounts). No Lightning: a Lightning address is LNURL-pay, and payments
/// over it are not publicly readable — there is nothing here to watch, so
/// the catalog copy says so rather than offering a dead field. No approvals,
/// no DeFi positions: Bitcoin has no approval surface and no Peer/0xBow/
/// card analog to read.
///
/// **MEASURED 2026-07-27, don't "fix" without re-measuring:** (1) a busy
/// address's `/utxo` call 400s outright once it holds more than 500 UTXOs
/// ("Too many unspent transaction outputs… contact support") — `getJSON`
/// already returns nil on a non-200, so this fails open (no consolidation
/// insight lands) rather than crashing or lying about a count it can't read;
/// (2) `/address/<addr>/txs` (the default, no pagination cursor) returns the
/// **50 most recent** confirmed + mempool transactions, newest first — a
/// heavily used address can carry thousands, and walking full history would
/// bury the feed the same way an unbounded EVM backfill would (the Gnosis Pay
/// seat's lesson, generalized); this bridge deliberately reads ONLY that
/// bounded recent page, every pass, and relies on ref-dedupe rather than a block-
/// style cursor, since Esplora has no cheap "since" filter to walk forward
/// from and a personal wallet's real gap between refreshes is a handful of
/// transactions, well inside one page; (3) JSON amounts (`value` on a vout,
/// `funded_txo_sum`/`spent_txo_sum`) are plain integers, satoshis, no string
/// wrapping — unlike the EVM legs' hex-encoded values elsewhere in this app.
enum BitcoinBridge {

    static let hosts = ["https://mempool.space/api", "https://blockstream.info/api"]
    /// The public web explorer a landed thing's content links to — same host
    /// as the primary API, a plain `/tx/<txid>` permalink. Internal (not
    /// private) because `WalletIngest.chainName(forContent:)` matches on it
    /// to name the chain a landed transfer belongs to — kept as ONE constant
    /// so a chain can't reach the feed without also naming itself, the same
    /// anti-drift rule that function's own doc states.
    static let explorer = "https://mempool.space/tx/"

    /// The confirmation depth a receipt counts as SETTLED, not just seen —
    /// the number miners and exchanges both treat as final for a sizeable
    /// payment, and the one worth a distinct alert (item 2): "arrived" and
    /// "settled" are two different moments here, a day or more apart for a
    /// slow block, unlike every EVM/Solana transfer this app reads, which is
    /// either happened or not.
    static let settledConfirmations = 6

    // MARK: - Price (DeFiLlama, keyless, already used as the wallet's SPL
    // pricing backstop — `coingecko:bitcoin` is its own coin id, same host).

    static func priceUSD() async -> Double? {
        guard let root = await IngestSupport.getJSON(
            "https://coins.llama.fi/prices/current/coingecko:bitcoin") as? [String: Any],
              let coins = root["coins"] as? [String: Any],
              let btc = coins["coingecko:bitcoin"] as? [String: Any],
              let price = btc["price"] as? Double, price.isFinite, price > 0
        else { return nil }
        return price
    }

    // MARK: - Balance (folds into the combined USD total, `WalletIngest.holdings`)

    struct Stats {
        let fundedSats: Int
        let spentSats: Int
        let txCount: Int
        /// Outputs this address has received — the times it was paid, change
        /// sent back to it included. The reuse fact's count.
        let receipts: Int
        var balanceSats: Int { fundedSats - spentSats }
    }

    static func addressStats(_ address: String) async -> Stats? {
        for host in hosts {
            guard let root = await IngestSupport.getJSON("\(host)/address/\(address)") as? [String: Any],
                  let chain = root["chain_stats"] as? [String: Any],
                  let funded = chain["funded_txo_sum"] as? Int,
                  let spent = chain["spent_txo_sum"] as? Int,
                  let txCount = chain["tx_count"] as? Int
            else { continue }
            let mempool = root["mempool_stats"] as? [String: Any]
            let mFunded = (mempool?["funded_txo_sum"] as? Int) ?? 0
            let mSpent = (mempool?["spent_txo_sum"] as? Int) ?? 0
            let mCount = (mempool?["tx_count"] as? Int) ?? 0
            let receipts = ((chain["funded_txo_count"] as? Int) ?? 0)
                + ((mempool?["funded_txo_count"] as? Int) ?? 0)
            return Stats(fundedSats: funded + mFunded, spentSats: spent + mSpent,
                        txCount: txCount + mCount, receipts: receipts)
        }
        return nil
    }

    /// The combined USD value of every watched Bitcoin address — folded into
    /// `bySymbol["BTC"]` the same way `SolanaStaking.stakedUSD` folds a stake
    /// balance in under `"SOL"`: a native holding with no ERC-20-shaped
    /// "token" object behind it. nil only when NEITHER the price nor any
    /// address could be read — a single unreachable address among several
    /// still counts the rest, matching every other multi-address fold here.
    /// A watched wallet counts every address its key owns.
    @MainActor
    static func balanceUSD(addresses: [String]) async -> Double? {
        guard !addresses.isEmpty, let price = await priceUSD() else { return nil }
        var totalSats = 0
        var reachedAny = false
        for address in addresses {
            let sats = BitcoinHD.isWallet(address)
                ? await walletBalanceSats(address)
                : await addressStats(address)?.balanceSats
            guard let sats else { continue }
            reachedAny = true
            totalSats += sats
        }
        guard reachedAny else { return nil }
        return Double(totalSats) / 100_000_000 * price
    }

    // MARK: - Activity sync

    @MainActor private static var running = false

    /// Reads the recent page of each watched address's activity and lands
    /// new sends/receives, then walks the pending-confirmation watchlist for
    /// any that just crossed into settled. Returns the landed count, nil
    /// when nothing could be reached at all.
    ///
    /// Takes the pass's `existing` refs set like every sibling arm — and
    /// unlike them, actually DEPENDS on it. Peer/Privacy Pools
    /// dedupe cross-pass through their own persistent block cursors and
    /// treat that set as a same-pass safety net their differently-sourced
    /// refs could never match anyway (see `PeerBridge.sync`'s doc). This arm
    /// has no cursor — it re-reads the same bounded recent page every pass
    /// BY DESIGN (see the header) — so ref-dedupe is the real mechanism. It
    /// works because Bitcoin things land under `source: "Wallet"`, the same
    /// source the caller scoped that set to.
    @MainActor
    static func sync(context: ModelContext, addresses: [String],
                     existing: Set<String>) async -> Int? {
        guard !addresses.isEmpty else { return 0 }
        guard !running else { return 0 }
        running = true
        defer { running = false }
        return await syncLocked(context: context, addresses: addresses, existing: existing)
    }

    @MainActor
    private static func syncLocked(context: ModelContext, addresses: [String],
                                   existing: Set<String>) async -> Int? {
        guard let tip = await tipHeight() else { return nil }
        let price = await priceUSD()   // nil is fine — things still land, just unpriced
        var added = 0
        var reachedAny = false

        for watched in addresses {
            guard let unit = await readUnit(watched, transactions: true) else { continue }
            reachedAny = true
            var landed: [Thing] = []
            var freshlyPending: [String] = []
            var unconfirmedSends: [[String: Any]] = []

            for tx in unit.txs {
                guard let txid = tx["txid"] as? String,
                      let net = netSats(tx: tx, owned: unit.owned), net != 0,
                      // A move between the entry's own addresses is not a
                      // payment — every input and every output is its own.
                      !isInternal(tx, owned: unit.owned)
                else { continue }
                let status = tx["status"] as? [String: Any]
                let confirmed = (status?["confirmed"] as? Bool) ?? false
                if !confirmed && net < 0 { unconfirmedSends.append(tx) }
                let ref = activityRef(key: unit.key, txid: txid)
                guard !existing.contains(ref) else { continue }
                let blockHeight = status?["block_height"] as? Int
                let when: Date = (status?["block_time"] as? Double)
                    .map { Date(timeIntervalSince1970: $0) } ?? .now
                let amount = formatAmount(sats: abs(net))
                let received = net > 0
                // A Tacit token arrives on a few hundred sats: that is its
                // carrier, not bitcoin somebody paid you.
                if received, net <= dustSats, TacitBitcoin.isIt(watched) { continue }
                let title = received
                    ? String(localized: "Received \(amount)")
                    : String(localized: "Sent \(amount)")
                let thing = Thing(kind: .transaction, title: title,
                                  content: explorer + txid, source: "Wallet",
                                  capturedAt: when, sourceRef: ref)
                thing.walletAddress = unit.watched
                thing.transferDirection = received ? "received" : "sent"
                thing.transferAmount = amount
                // The other side: who funded a receive, where a send
                // went — so the sheet's Who row and the address-book verbs
                // reach a Bitcoin row as they do an EVM one. Same walk as
                // `netSats`, same owned set, so a wallet's change is never it.
                thing.counterpartyAddress = counterparty(tx: tx, owned: unit.owned, received: received)
                // Dust: a receipt this small costs more to spend than
                // it holds, and spending it beside your other coins links them —
                // the reason it is sent. Named on the sheet, never hidden.
                if received && net <= dustSats { thing.tags = [dustTag] }
                // The block as provenance (2026-07-27). A block is a NAMED
                // moment on Bitcoin — numbered, ~10 minutes wide, permanent —
                // in a way it simply isn't on a 2-second Base chain, where a
                // height is noise. It rides `transferVenue`, the same
                // un-renameable "where it happened" slot Solana's program
                // name uses, so `ThingStage` renders it with no new UI:
                // "Bitcoin · Block 959,701". An unconfirmed tx has no block
                // yet and honestly says so rather than showing a guess.
                thing.transferVenue = blockHeight.map {
                    String(localized: "Block \($0.formatted(.number.grouping(.automatic)))")
                } ?? String(localized: "In the mempool")
                if let price {
                    thing.priceValue = Double(abs(net)) / 100_000_000 * price
                    thing.priceCurrency = "USD"
                }
                landed.append(thing)

                // Only a tx that ISN'T already settled at first sight joins
                // the watchlist — deep history (thousands of confirmations)
                // needs no alert; only a receipt genuinely fresh right now
                // does. Mirrors PrivacyPoolsBridge's "a months-old approved
                // backfill never fakes a 'cleared!' moment" rule.
                let confirmations = confirmed ? max(0, tip - (blockHeight ?? tip) + 1) : 0
                if confirmations < settledConfirmations {
                    freshlyPending.append(txid)
                }
            }

            if !landed.isEmpty {
                for thing in landed {
                    context.insert(thing)
                    SpotlightIndex.index([thing])
                }
                guard context.saveHonestly() else { continue }
                added += landed.count
            }
            if !freshlyPending.isEmpty { addPending(watched: unit.watched, txids: freshlyPending) }
            noteWaiting(unit, sends: unconfirmedSends)

            // The UTXO set — ONE read serving both the standing vintage and
            // the one-shot consolidation nudge. Skipped entirely in the
            // steady state: the pile of pieces can only change when a
            // transaction moves, so it's re-read when something landed this
            // pass, when nothing is cached yet, or while the nudge is still
            // unanswered. A quiet address costs zero requests here.
            let needsUTXOs = !landed.isEmpty
                || vintage(for: watched) == nil
                || !existing.contains(consolidationRef(unit.key))
            let utxoSet = needsUTXOs ? await utxos(of: unit.funded) : nil
            if let utxoSet { cacheVintage(watched: watched, utxos: utxoSet) }
            UserDefaults.standard.set(unit.balanceSats, forKey: balanceKey(watched))

            added += await landInsights(context: context, unit: unit,
                                        utxos: utxoSet, existing: existing)
        }

        added += await settlePending(context: context, tip: tip)
        added += await reconcileWaiting(context: context)
        added += await landHalving(context: context, tip: tip)
        return reachedAny ? added : nil
    }

    /// One vout/vin walk: the net satoshi change to the entry in this
    /// transaction — positive received, negative sent (spend amount plus
    /// the fee, the same net-effect-on-balance reading a bank statement
    /// gives). Counted against EVERY address the entry owns, so
    /// a wallet's change comes back to it instead of reading as spent.
    static func netSats(tx: [String: Any], owned: Set<String>) -> Int? {
        guard let vin = tx["vin"] as? [[String: Any]],
              let vout = tx["vout"] as? [[String: Any]] else { return nil }
        var net = 0
        for out in vout {
            guard owned.contains(norm((out["scriptpubkey_address"] as? String) ?? "")),
                  let value = out["value"] as? Int else { continue }
            net += value
        }
        for input in vin {
            guard let prevout = input["prevout"] as? [String: Any],
                  owned.contains(norm((prevout["scriptpubkey_address"] as? String) ?? "")),
                  let value = prevout["value"] as? Int else { continue }
            net -= value
        }
        return net
    }

    /// Every input and every output is the entry's own: a consolidation or a
    /// move between its addresses, which pays only a fee and pays nobody.
    static func isInternal(_ tx: [String: Any], owned: Set<String>) -> Bool {
        let vin = (tx["vin"] as? [[String: Any]]) ?? []
        let vout = (tx["vout"] as? [[String: Any]]) ?? []
        guard !vin.isEmpty, !vout.isEmpty else { return false }
        let insOwned = vin.allSatisfy { input in
            let prevout = input["prevout"] as? [String: Any]
            return owned.contains(norm((prevout?["scriptpubkey_address"] as? String) ?? ""))
        }
        // An OP_RETURN output carries no address and pays nobody.
        let outsOwned = vout.allSatisfy { out in
            guard let address = out["scriptpubkey_address"] as? String else {
                return (out["scriptpubkey_type"] as? String) == "op_return"
            }
            return owned.contains(norm(address))
        }
        return insOwned && outsOwned
    }

    /// The other side of a transaction, off the same vin/vout walk:
    /// for a receive, the largest input that is not ours (who paid); for a
    /// send, the largest output that is not ours (where it went — an output
    /// back to us is change, and skipped). nil for a coinbase receive (no
    /// prevout) or a transaction whose other side is only ourselves.
    static func counterparty(tx: [String: Any], owned: Set<String>, received: Bool) -> String? {
        var best: (address: String, value: Int)?
        if received {
            for input in (tx["vin"] as? [[String: Any]]) ?? [] {
                guard let prevout = input["prevout"] as? [String: Any],
                      let other = prevout["scriptpubkey_address"] as? String, !other.isEmpty,
                      !owned.contains(norm(other)),
                      let value = prevout["value"] as? Int else { continue }
                if best == nil || value > best!.value { best = (other, value) }
            }
        } else {
            for out in (tx["vout"] as? [[String: Any]]) ?? [] {
                guard let other = out["scriptpubkey_address"] as? String, !other.isEmpty,
                      !owned.contains(norm(other)),
                      let value = out["value"] as? Int else { continue }
                if best == nil || value > best!.value { best = (other, value) }
            }
        }
        return best?.address
    }

    /// Bech32 is lowercase by convention and case-INSENSITIVE as text;
    /// legacy/P2SH base58 is case-SENSITIVE (the same asymmetry `WalletStore`
    /// already keeps for EVM-vs-Solana). Esplora always answers a bech32
    /// address lowercased regardless of how it was watched.
    static func norm(_ address: String) -> String {
        let lower = address.lowercased()
        return lower.hasPrefix("bc1") ? lower : address
    }

    /// The name a watched entry goes by in refs and defaults keys: an address
    /// lowercased (every key the single-address read wrote), a wallet's key by its fingerprint —
    /// an extended key is 100+ characters where no address passes 74, so the
    /// length decides without parsing (this is read per row per render).
    static func unitKey(_ watched: String) -> String {
        watched.count > 90 ? BitcoinHD.fingerprint(watched) : watched.lowercased()
    }

    private static func activityRef(key: String, txid: String) -> String {
        "bitcoin:\(key):\(txid)"
    }

    static func balanceKey(_ watched: String) -> String {
        "bitcoin.balance.\(unitKey(watched))"
    }

    /// At or under this, a receipt is dust — the ceiling dusting
    /// sends sit under (546 sats is the legacy relay floor, 294 SegWit's), and
    /// far below what any payment worth the fee to send is.
    static let dustSats = 1_000
    static let dustTag = "Dust"

    /// Below this, an amount reads in SATS instead of BTC (2026-07-27).
    ///
    /// Not decoration — the denomination is doing legibility work, which is
    /// the test for delight ("does structural work"). "0.00042 BTC"
    /// reads as nothing; "42,000 sats" reads as an amount. Above 0.01 the
    /// relationship inverts (100,000,000 sats is a wall of digits where
    /// "1 BTC" is a fact), so the switch is genuinely about which unit tells
    /// the truth more plainly at that magnitude, not about which is cuter.
    static let satsThreshold = 1_000_000   // 0.01 BTC

    /// ONE formatter, not one per call (PERF): `formatAmount` is
    /// read from the address book's vintage line, so it ran per row per
    /// render. Thread-safe for formatting since iOS 7, never mutated after
    /// this.
    private static let satsCount: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return f
    }()

    /// "0.05 BTC" or "42,000 sats" — the unit that reads as an amount at
    /// this magnitude. Its own formatter, never `WalletIngest.format`, whose
    /// 4-decimal cap would round a typical sub-0.0001 BTC receipt to
    /// "0.0000" and read as nothing arriving at all.
    static func formatAmount(sats: Int) -> String {
        guard abs(sats) >= satsThreshold else {
            let grouped = satsCount.string(from: NSNumber(value: sats)) ?? String(sats)
            return String(localized: "\(grouped) sats")
        }
        return "\(formatBTC(sats)) BTC"
    }

    /// Trimmed, full satoshi precision, no unit — for the callers that need
    /// the bare BTC number (`transferAmount`'s structured field, which the
    /// stage re-renders itself).
    private static func formatBTC(_ sats: Int) -> String {
        var s = String(format: "%.8f", Double(sats) / 100_000_000)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    // MARK: - Confirmation watchlist (item 2 — settlement as news)

    private static func pendingKey(_ watched: String) -> String {
        "bitcoin.pending.\(unitKey(watched))"
    }

    /// Is this landed transfer still on the confirmation watchlist? Read by the
    /// receipt to decide whether the paper is torn — a transfer that
    /// can still be reorganized out of the chain is not a finished record.
    ///
    /// Matched on the ref's SUFFIX rather than by rebuilding `activityRef`: the
    /// watchlist stores bare txids, the ref is `bitcoin:<address>:<txid>`, and a
    /// suffix test survives a change to the ref's own shape. It reports false
    /// for a transfer with no address or no ref, which is the safe direction —
    /// an unknown state reads as settled, and the row simply looks the way it
    /// did before this existed.
    static func isSettling(address: String?, ref: String?) -> Bool {
        guard let address, !address.isEmpty, let ref, !ref.isEmpty else { return false }
        let pending = (UserDefaults.standard.array(forKey: pendingKey(address)) as? [String]) ?? []
        return pending.contains { !$0.isEmpty && ref.hasSuffix($0) }
    }

    private static func addPending(watched: String, txids: [String]) {
        let key = pendingKey(watched)
        var known = Set((UserDefaults.standard.array(forKey: key) as? [String]) ?? [])
        known.formUnion(txids)
        UserDefaults.standard.set(Array(known), forKey: key)
    }

    /// Walks every watched address's pending list, lands a settlement alert
    /// for anything that has now reached `settledConfirmations`, and drops
    /// it from the list either way it resolves (settled, or the tx vanished
    /// from the mempool — a dropped/replaced tx has nothing left to wait
    /// for). Cheap by construction: a personal wallet's pending list is a
    /// handful of entries at most, each one `/tx/<id>/status` call.
    @MainActor
    private static func settlePending(context: ModelContext, tip: Int) async -> Int {
        var added = 0
        for entry in WalletStore.shared.addresses {
            let address = entry.address
            let key = pendingKey(address)
            let pending = (UserDefaults.standard.array(forKey: key) as? [String]) ?? []
            guard !pending.isEmpty else { continue }
            var stillPending: [String] = []
            for txid in pending {
                // On the wallet's circuit: a hash alone would open one of its own.
                guard let status = await IngestSupport.$torIsolation.withValue(address, operation: { await txStatus(txid) })
                else { stillPending.append(txid); continue }
                guard status.confirmed, let height = status.height else {
                    stillPending.append(txid)   // still unconfirmed — keep watching
                    continue
                }
                let confirmations = max(0, tip - height + 1)
                guard confirmations >= settledConfirmations else {
                    stillPending.append(txid)
                    continue
                }
                let ref = "bitcoin:settled:\(unitKey(address)):\(txid)"
                guard !IngestSupport.hasSourceRef(context, source: "Wallet", ref: ref) else { continue }
                let thing = Thing(kind: .transaction,
                                  title: String(localized: "Your Bitcoin transfer settled (\(settledConfirmations)+ confirmations)"),
                                  content: explorer + txid, source: "Wallet",
                                  capturedAt: .now, sourceRef: ref)
                thing.walletAddress = address
                context.insert(thing)
                SpotlightIndex.index([thing])
                if context.saveHonestly() { added += 1 }
            }
            UserDefaults.standard.set(stillPending, forKey: key)
        }
        return added
    }

    // MARK: - The halving (the one scheduled event everyone shares)

    /// Blocks per halving epoch — consensus, not a tunable.
    private static let halvingInterval = 210_000

    /// How far ahead the halving becomes a row.
    ///
    /// Wider than `ENSExpiry`'s 90 days, deliberately. That horizon exists
    /// because "a deadline is news when it is near, and noise when it isn't"
    /// — and an admin deadline you can act on is news for about a quarter.
    /// The halving is a different animal: nobody can act on it, it is
    /// genuinely anticipated further out, and it recurs only every ~4 years,
    /// so even a 180-day window shows it for roughly 12% of the cycle rather
    /// than parking a row in the feed forever.
    private static let halvingHorizonDays = 180

    /// DEBUG override for the horizon (`-bitcoinHalvingHorizon <days>`), so
    /// the landing branch is verifiable today — the real next halving is
    /// ~90,000 blocks out, well past any shippable horizon, which would
    /// otherwise make this code unrunnable until 2028.
    static var halvingHorizonOverrideDays: Int?

    struct Halving {
        let height: Int
        let blocksRemaining: Int
        let estimated: Date
    }

    /// The next halving, computed off the tip this pass already fetched.
    ///
    /// **600 seconds per block, NOT the live average — a deliberate choice
    /// against the more precise-looking number.** mempool.space's
    /// `/v1/difficulty-adjustment` reports a real `timeAvg` (617.6s when
    /// measured 2026-07-27, i.e. blocks running ~3% slow), and using it
    /// would look more accurate while being less so: difficulty retargets
    /// every 2,016 blocks specifically to pull block time back to 600s, and
    /// a halving is up to 210,000 blocks — a hundred retargets — away.
    /// Extrapolating a two-week sample across that span projects a
    /// transient. 600s is what the protocol actively steers toward, so it is
    /// the honest long-horizon estimator. It also keeps this computation
    /// host-independent: `/v1/difficulty-adjustment` is mempool.space-only
    /// (blockstream.info 404s it, measured), and the halving must not go
    /// dark just because one host is down.
    static func nextHalving(tip: Int) -> Halving {
        let height = ((tip / halvingInterval) + 1) * halvingInterval
        let remaining = height - tip
        return Halving(height: height, blocksRemaining: remaining,
                       estimated: Date.now.addingTimeInterval(Double(remaining) * 600))
    }

    /// Lands — or reconciles — the halving row.
    ///
    /// The ENSExpiry shape exactly (the forward-deadline chip): the
    /// ref is the TARGET HEIGHT, stable for the whole epoch, and `dueAt`
    /// carries the date structurally so the "What's coming up?" chip and the
    /// brief's what's-next module both pick it up with no new surface. The
    /// estimate drifts as real blocks come in, so the row is reconciled in
    /// place every pass rather than re-landed — it quietly sharpens as the
    /// date approaches.
    ///
    /// No "in N days" in the title, for ENSExpiry's own recorded reason: a
    /// stored title would start lying the next morning.
    @MainActor
    private static func landHalving(context: ModelContext, tip: Int) async -> Int {
        let halving = nextHalving(tip: tip)
        let ref = "bitcoin:halving:\(halving.height)"
        let fresh = halvingTitle(halving)
        if let landed = try? context.fetch(
            FetchDescriptor<Thing>(predicate: #Predicate { $0.sourceRef == ref })).first {
            if landed.dueAt != halving.estimated || landed.title != fresh {
                landed.dueAt = halving.estimated
                landed.title = fresh
                context.saveHonestly()
            }
            return 0
        }
        let horizonDays = halvingHorizonOverrideDays ?? halvingHorizonDays
        guard let horizon = Calendar.current.date(byAdding: .day, value: horizonDays, to: .now),
              halving.estimated <= horizon else { return 0 }
        // `.link`, NOT `.event` — the ENSExpiry precedent, and the reason is
        // an honesty one found on screen (2026-07-27): `.event` renders the
        // calendar sheet, which put the block URL in a "When" row and
        // captioned the halving "on your calendar". It is not on anyone's
        // calendar. A deadline-bearing row is a `.link` whose `dueAt` carries
        // the date structurally; the kind describes what the thing IS, and
        // this one is a pointer to a block that hasn't been mined yet.
        let thing = Thing(
            kind: .link,
            title: fresh,
            content: "https://mempool.space/block/\(halving.height)",
            source: "Wallet",
            capturedAt: .now,
            sourceRef: ref)
        thing.dueAt = halving.estimated
        context.insert(thing)
        SpotlightIndex.index([thing])
        return context.saveHonestly() ? 1 : 0
    }

    /// "The Bitcoin halving lands around March 2028, at block 1,050,000" —
    /// the date and the height are the facts. Past tense once it's happened,
    /// so a row can never sit in the feed claiming the future about
    /// something already done (the ENSExpiry lesson).
    private static func halvingTitle(_ h: Halving) -> String {
        let when = h.estimated.formatted(.dateTime.month(.wide).year())
        let height = h.height.formatted(.number.grouping(.automatic))
        return h.estimated < .now
            ? String(localized: "The Bitcoin halving has happened, at block \(height)")
            : String(localized: "The Bitcoin halving lands around \(when), at block \(height)")
    }

    // MARK: - Coin vintage (the oldest unspent piece)

    private static func vintageKey(_ watched: String) -> String {
        "bitcoin.vintage.\(unitKey(watched))"
    }

    /// The date of the OLDEST unspent piece of this address's balance, or nil
    /// when nothing is cached yet.
    ///
    /// Bitcoin is the only asset in this app whose balance is made of
    /// individually dated pieces: an ETH balance is one number with no
    /// history inside it, while a Bitcoin balance is a pile of UTXOs each
    /// stamped with the block that created it. So "how long have you held
    /// this" is a fact here and an unanswerable question everywhere else —
    /// which is exactly the kind of thing worth showing, and it costs ZERO
    /// extra requests: `/utxo` (already fetched for the consolidation
    /// nudge) carries `status.block_time` per entry.
    ///
    /// A standing line, not a moment: it changes honestly as coins are spent
    /// and received, so it must never fire a toast (a spend that consumes
    /// your oldest UTXO would "celebrate" your vintage going DOWN).
    static func vintage(for address: String) -> Date? {
        let t = UserDefaults.standard.double(forKey: vintageKey(address))
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    /// The cached balance in sats, for the address card's own line — written
    /// by the same sweep that writes the vintage so the two always agree.
    static func cachedBalanceSats(for address: String) -> Int? {
        let key = balanceKey(address)
        guard UserDefaults.standard.object(forKey: key) != nil else { return nil }
        return UserDefaults.standard.integer(forKey: key)
    }

    private static func cacheVintage(watched: String, utxos: [[String: Any]]) {
        let times = utxos.compactMap { utxo -> Double? in
            guard let status = utxo["status"] as? [String: Any],
                  (status["confirmed"] as? Bool) == true,
                  let t = status["block_time"] as? Double, t > 0 else { return nil }
            return t
        }
        guard let oldest = times.min() else { return }
        UserDefaults.standard.set(oldest, forKey: vintageKey(watched))
    }

    // MARK: - One-shot insights (the consolidation nudge and dormancy note)

    /// The consolidation nudge and the dormancy note — each lands AT MOST
    /// ONCE per address, ever (ref-deduped like everything else): a true
    /// fact worth stating once, not a live status worth restating every
    /// refresh. `txs` is the same recent page the caller already fetched for
    /// activity — the dormancy read is free.
    private static func consolidationRef(_ key: String) -> String {
        "bitcoin:utxo:\(key)"
    }

    /// How many receipts at one address make reuse worth saying:
    /// twice can be a refund; three times is an address being handed out.
    static let reuseReceipts = 3

    @MainActor
    private static func landInsights(context: ModelContext, unit: BitcoinUnit,
                                     utxos: [[String: Any]]?,
                                     existing: Set<String>) async -> Int {
        // Its outputs carry Tacit tokens: combining them, as this would
        // advise, destroys the tokens, and one address is how Tacit works.
        guard !TacitBitcoin.isIt(unit.watched) else { return 0 }
        var added = 0
        func land(_ title: String, ref: String) {
            let thing = Thing(kind: .transaction, title: title, content: explorer,
                              source: "Wallet", capturedAt: .now, sourceRef: ref)
            thing.walletAddress = unit.watched
            context.insert(thing)
            SpotlightIndex.index([thing])
            if context.saveHonestly() { added += 1 }
        }

        // Dormancy: the newest tx in the page IS the most recent activity —
        // Esplora returns newest-first regardless of total history size, and a
        // wallet's merged page is sorted the same way.
        let dormantRef = "bitcoin:dormant:\(unit.key)"
        if !existing.contains(dormantRef),
           let newest = unit.txs.first,
           let status = newest["status"] as? [String: Any],
           (status["confirmed"] as? Bool) == true,
           let blockTime = status["block_time"] as? Double {
            let last = Date(timeIntervalSince1970: blockTime)
            let days = Date.now.timeIntervalSince(last) / 86400
            if days >= 180 {
                let month = last.formatted(.dateTime.month(.wide).year())
                land(unit.isWallet
                        ? String(localized: "This account hasn't moved since \(month)")
                        : String(localized: "This address hasn't moved since \(month)"),
                     ref: dormantRef)
            }
        }

        // Consolidation: only when the UTXO read actually succeeded (a busy
        // address's own /utxo call 400s past 500 pieces — see the header) and
        // the fragmentation is real enough to be worth a nudge.
        let consolidateRef = consolidationRef(unit.key)
        if !existing.contains(consolidateRef),
           let utxos, utxos.count >= 15,
           let rate = await feeRateSatPerVByte(), let price = await priceUSD() {
            // A rough mixed-input estimate (43 vbytes overhead + one output,
            // 68 vbytes per input — native SegWit's own weight, the median
            // real-world case) — a nudge, not a quote; `WalletPrepare`'s
            // `eth_estimateGas` reads are exact because the EVM will answer
            // that precisely, but Esplora's `/utxo` carries no script type
            // per entry, so an honest exact figure isn't available here.
            let estimatedVBytes = 43 + utxos.count * 68
            let feeSats = Double(estimatedVBytes) * rate
            let feeUSD = feeSats / 100_000_000 * price
            land(String(localized: "Your bitcoin balance sits in \(utxos.count) pieces — consolidating costs about \(PriceFormat.string(feeUSD, currency: "USD") ?? String(format: "$%.2f", feeUSD)) today"),
                 ref: consolidateRef)
        }

        // Reuse: every payment to one address is linked to every
        // other payment to it, in public, forever. A standing fact, so the row
        // is RECONCILED as the count climbs (the halving's shape), never
        // re-landed and never stated with a count that has gone stale.
        let reuseRef = "bitcoin:reuse:\(unit.key)"
        if unit.mostReceipts >= reuseReceipts {
            let n = unit.mostReceipts.formatted(.number.grouping(.automatic))
            // Short enough that the row's one line holds the count; the seam's
            // second half is the row's line under it (`TitleSeam`).
            let title = unit.isWallet
                ? String(localized: "One address took \(n) payments — each is linked to the others")
                : String(localized: "This address took \(n) payments — each is linked to the others")
            if existing.contains(reuseRef) {
                if let row = try? context.fetch(FetchDescriptor<Thing>(
                    predicate: #Predicate { $0.sourceRef == reuseRef })).first, row.title != title {
                    row.title = title
                    context.saveHonestly()
                }
            } else {
                land(title, ref: reuseRef)
            }
        }

        return added
    }

    // MARK: - A send that waits

    /// An unconfirmed send, as first seen: when, and the fee rate it paid.
    struct Waiting: Codable {
        var firstSeen: Date
        var rate: Double
        /// Passes on which every host answered "no such transaction".
        var misses = 0
    }

    /// How long a send waits before it is worth a row — longer than the ten
    /// minutes a block takes on average, short enough to still be news.
    private static let waitingAfter: TimeInterval = 3600

    private static func waitingKey(_ watched: String) -> String {
        "bitcoin.waiting.\(unitKey(watched))"
    }

    static func loadWaiting(_ watched: String) -> [String: Waiting] {
        guard let data = UserDefaults.standard.data(forKey: waitingKey(watched)),
              let list = try? JSONDecoder().decode([String: Waiting].self, from: data)
        else { return [:] }
        return list
    }

    private static func saveWaiting(_ list: [String: Waiting], _ watched: String) {
        if list.isEmpty {
            UserDefaults.standard.removeObject(forKey: waitingKey(watched))
        } else if let data = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(data, forKey: waitingKey(watched))
        }
    }

    /// Starts the clock on every unconfirmed send this pass saw. The rate is
    /// the transaction's own: its fee over its virtual size (weight / 4).
    private static func noteWaiting(_ unit: BitcoinUnit, sends: [[String: Any]]) {
        var list = loadWaiting(unit.watched)
        let before = list.count
        for tx in sends {
            guard let txid = tx["txid"] as? String, list[txid] == nil,
                  let fee = tx["fee"] as? Int, let weight = tx["weight"] as? Int, weight > 0
            else { continue }
            list[txid] = Waiting(firstSeen: .now, rate: Double(fee) / (Double(weight) / 4))
        }
        if list.count != before { saveWaiting(list, unit.watched) }
    }

    /// "Your send is waiting — it paid 3 sat/vB, and the next hour needs 12."
    /// Both numbers are facts at the moment of writing, and the row is
    /// reconciled every pass, so neither goes stale.
    static func waitingTitle(paid: Double, need: Double) -> String {
        let style = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))
        let p = paid.formatted(style), n = need.formatted(style)
        return paid < need
            ? String(localized: "Send waiting: paid \(p) sat/vB, next hour needs \(n)")
            : String(localized: "Still waiting: \(p) sat/vB, enough for the next hour")
    }

    /// Walks every watched entry's waiting sends: lands a row for one that has
    /// waited an hour on a fee below what the next hour takes, keeps that row
    /// true each pass, and closes it when the send confirms or leaves the
    /// mempool. Nothing is advised: raising the fee is the wallet's act.
    @MainActor
    private static func reconcileWaiting(context: ModelContext) async -> Int {
        var added = 0
        var hourRate: Double??   // asked once, and only when a send has waited long enough
        for entry in WalletStore.shared.addresses {
            var list = loadWaiting(entry.address)
            guard !list.isEmpty else { continue }
            let key = unitKey(entry.address)
            for (txid, w) in list {
                let ref = "bitcoin:waiting:\(key):\(txid)"
                let row = try? context.fetch(FetchDescriptor<Thing>(
                    predicate: #Predicate { $0.sourceRef == ref })).first
                func retitle(_ title: String) {
                    guard let row, row.title != title else { return }
                    row.title = title
                    context.saveHonestly()
                }
                let state = await IngestSupport.$torIsolation.withValue(entry.address) { await txState(txid) }
                switch state {
                case .unreachable:
                    continue
                case .confirmed(let height):
                    retitle(String(localized: "Your send confirmed in block \(height.formatted(.number.grouping(.automatic)))"))
                    list[txid] = nil
                case .gone:
                    var missed = w
                    missed.misses += 1
                    if missed.misses >= 3 {
                        retitle(String(localized: "Waiting send left the mempool: replaced or dropped"))
                        list[txid] = nil
                    } else {
                        list[txid] = missed
                    }
                case .pending:
                    if w.misses > 0 { list[txid]?.misses = 0 }
                    guard Date.now.timeIntervalSince(w.firstSeen) >= waitingAfter else { continue }
                    if hourRate == nil { hourRate = .some(await feeRateSatPerVByte()) }
                    guard let need = hourRate ?? nil else { continue }
                    let title = waitingTitle(paid: w.rate, need: need)
                    if row != nil { retitle(title); continue }
                    guard w.rate < need else { continue }
                    let thing = Thing(kind: .transaction, title: title, content: explorer + txid,
                                      source: "Wallet", capturedAt: .now, sourceRef: ref)
                    thing.walletAddress = entry.address
                    context.insert(thing)
                    SpotlightIndex.index([thing])
                    if context.saveHonestly() { added += 1 }
                }
            }
            saveWaiting(list, entry.address)
        }
        return added
    }

    // MARK: - Wallet unwatch cleanup

    /// Wallet unwatch takes this seat's live watch state with it — the
    /// pending-confirmation list, the waiting sends and a wallet's scan —
    /// mirroring every sibling bridge's `clearState`. The landed things and
    /// their one-shot insight refs stay (they're history, like every other
    /// bridge's landed activity).
    static func clearState(address: String) {
        UserDefaults.standard.removeObject(forKey: pendingKey(address))
        UserDefaults.standard.removeObject(forKey: waitingKey(address))
        if BitcoinHD.isWallet(address) { clearScan(BitcoinHD.fingerprint(address)) }
    }

    // MARK: - Esplora reads (mempool.space first, blockstream.info second)

    static func fetchTxs(_ address: String) async -> [[String: Any]]? {
        for host in hosts {
            if let arr = await bounded({ await IngestSupport.getJSON("\(host)/address/\(address)/txs") })
                as? [[String: Any]] { return arr }
        }
        return nil
    }

    /// How long one host gets to finish a page before the next host is asked.
    /// MEASURED 2026-10-03: mempool.space trickled a busy address's `/txs`
    /// for over two minutes — never idle, so the session's 15-second idle
    /// timeout never fired — while blockstream.info answered the same page in
    /// 0.1s. A wall clock, not an idle clock, is what moves on.
    private static let hostDeadline: Duration = .seconds(20)

    /// `read`, or nil once `hostDeadline` passes.
    static func bounded(_ read: @escaping @Sendable () async -> Any?) async -> Any? {
        await withTaskGroup(of: (Bool, Any?).self) { group in
            group.addTask { (true, await read()) }
            group.addTask {
                try? await Task.sleep(for: hostDeadline)
                return (false, nil)
            }
            let first = await group.next() ?? (false, nil)
            group.cancelAll()
            return first.0 ? first.1 : nil
        }
    }

    private static func txStatus(_ txid: String) async -> (confirmed: Bool, height: Int?)? {
        for host in hosts {
            if let root = await IngestSupport.getJSON("\(host)/tx/\(txid)/status") as? [String: Any],
               let confirmed = root["confirmed"] as? Bool {
                return (confirmed, root["block_height"] as? Int)
            }
        }
        return nil
    }

    enum TxState { case pending, confirmed(Int), gone, unreachable }

    /// A transaction's state, telling "no such transaction" (every host
    /// answered, none knows it — replaced or dropped) apart from "could not
    /// ask" (some host never answered), which `txStatus` cannot.
    private static func txState(_ txid: String) async -> TxState {
        var allSaidMissing = true
        for host in hosts {
            let (json, code) = await IngestSupport.getJSONStatus("\(host)/tx/\(txid)/status")
            if code == 200, let root = json as? [String: Any], let confirmed = root["confirmed"] as? Bool {
                if confirmed, let height = root["block_height"] as? Int { return .confirmed(height) }
                return .pending
            }
            if code != 404 && code != 400 { allSaidMissing = false }
        }
        return allSaidMissing ? .gone : .unreachable
    }

    /// Every piece across the entry's funded addresses; nil if any one could
    /// not be read, so a partial pile is never counted as the whole.
    private static func utxos(of addresses: [String]) async -> [[String: Any]]? {
        var all: [[String: Any]] = []
        for address in addresses {
            guard let page = await utxos(address) else { return nil }
            all += page
        }
        return all
    }

    private static func utxos(_ address: String) async -> [[String: Any]]? {
        for host in hosts {
            if let arr = await bounded({ await IngestSupport.getJSON("\(host)/address/\(address)/utxo") })
                as? [[String: Any]] { return arr }
        }
        return nil
    }

    /// The ~1-hour target (key `"6"`) from Esplora's shared `/fee-estimates`
    /// map (block-target → sat/vB) — NOT mempool.space's own
    /// `/v1/fees/recommended`, which blockstream.info 404s (measured
    /// 2026-07-27). A consolidation is never urgent, so the not-rushing rate
    /// is the honest one to quote.
    private static func feeRateSatPerVByte() async -> Double? {
        for host in hosts {
            guard let root = await IngestSupport.getJSON("\(host)/fee-estimates") as? [String: Any]
            else { continue }
            if let v = root["6"] as? Double, v.isFinite, v > 0 { return v }
            if let v = root["6"] as? Int { return Double(v) }
        }
        return nil
    }

    /// The chain tip's block height — served as a bare integer body by both
    /// hosts, not JSON, so it can't ride `IngestSupport.getJSON`.
    private static func tipHeight() async -> Int? {
        for host in hosts {
            if let h = await bounded({ await rawInt("\(host)/blocks/tip/height") }) as? Int { return h }
        }
        return nil
    }

    /// Through the same door as the reads beside it: asked directly, it told
    /// both hosts your IP at the moment your addresses were asked for over Tor.
    private static func rawInt(_ url: String) async -> Int? {
        guard let u = URL(string: url), let text = await IngestSupport.getText(u) else { return nil }
        return Int(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    // MARK: - Probe

    /// `-bitcoinProbe <address>` — runs the sweep for one address directly
    /// (bypassing the watch list) and NSLogs everything: balance, tx count,
    /// landed things, pending confirmations, and the two insights' verdicts.
    @MainActor
    static func probe(context: ModelContext, address: String) async -> Int? {
        if let refusal = BitcoinHD.refusal(address) {
            NSLog("[Casberi] bitcoinProbe: refused — %@", refusal)
            return nil
        }
        guard BitcoinAddress.isWatchable(address) else {
            NSLog("[Casberi] bitcoinProbe: not a valid Bitcoin address or wallet key")
            return nil
        }
        let price = await priceUSD()
        if let wallet = BitcoinHD.parse(address) {
            // A wallet: what the walk found, then the same sweep.
            let unit = await readUnit(address, transactions: false)
            let state = loadScan(BitcoinHD.fingerprint(address))
            NSLog("[Casberi] bitcoinWallet: %@ — scripts %@ (%@), branches %@, owned %d, used %d, balance %@ sats, most receipts %d, BTC $%@",
                  BitcoinHD.fingerprint(address),
                  (wallet.scriptKnown ? wallet.scripts : state.scripts ?? []).map(\.rawValue).joined(separator: ","),
                  wallet.scriptKnown ? "named" : "probed",
                  wallet.branches.map { $0.map(String.init).joined(separator: "/") }.joined(separator: " "),
                  unit?.owned.count ?? -1,
                  state.seen.values.filter { $0.txCount > 0 }.count,
                  unit.map { String($0.balanceSats) } ?? "UNREAD",
                  unit?.mostReceipts ?? -1,
                  price.map { String(format: "%.2f", $0) } ?? "UNREAD")
            if let first = wallet.scripts.first,
               let a = BitcoinHD.address(wallet, script: state.scripts?.first ?? first,
                                         branch: wallet.branches.first ?? [0], index: 0) {
                NSLog("[Casberi] bitcoinWallet: first receive %@", a)
            }
        } else {
            let kind = BitcoinAddress.scriptKind(address) ?? "?"
            let stats = await addressStats(address)
            NSLog("[Casberi] bitcoinProbe: %@ (%@) — %@ txs, balance %@ sats, %@ receipts, BTC $%@",
                  address, kind,
                  stats.map { String($0.txCount) } ?? "UNREAD",
                  stats.map { String($0.balanceSats) } ?? "UNREAD",
                  stats.map { String($0.receipts) } ?? "UNREAD",
                  price.map { String(format: "%.2f", $0) } ?? "UNREAD")
        }
        // The halving math, logged EVERY run whether or not the row is
        // inside its horizon — otherwise this branch is unverifiable until
        // 2028 and the arithmetic would ship unchecked. Pair with
        // `-bitcoinHalvingHorizon 9999` to exercise the landing itself.
        if let tip = await tipHeight() {
            let h = nextHalving(tip: tip)
            NSLog("[Casberi] bitcoinHalving: tip %d → block %d in %d blocks, est %@ (horizon %d days)",
                  tip, h.height, h.blocksRemaining,
                  h.estimated.formatted(.dateTime.year().month().day()),
                  halvingHorizonOverrideDays ?? halvingHorizonDays)
        }
        for _ in 0..<60 where running {
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        guard !running else { return 0 }
        running = true
        defer { running = false }
        let n = await syncLocked(
            context: context, addresses: [address],
            existing: IngestSupport.existingSourceRefs(context, source: "Wallet"))
        let pending = (UserDefaults.standard.array(forKey: pendingKey(address)) as? [String]) ?? []
        NSLog("[Casberi] bitcoinProbe: %@ landed; %d pending confirmation; %d sends waiting",
              n.map(String.init) ?? "FAILED", pending.count, loadWaiting(address).count)
        NSLog("[Casberi] bitcoinVintage: %@ · balance %@",
              vintage(for: address).map {
                  $0.formatted(.dateTime.month(.wide).year())
              } ?? "UNREAD",
              cachedBalanceSats(for: address).map { formatAmount(sats: $0) } ?? "UNREAD")
        return n
    }
}
