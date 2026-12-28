import Foundation
import SwiftData

/// The wallet bridge (2026-07-08) — reads a public wallet's onchain activity
/// (received/sent, tokens in and out) across chains and lands it as things.
/// Called directly from this iPhone: no server. The address is public and
/// read-only — watching one can never trade or move funds.
///
/// EVM fungible activity rides Zerion first (2026-07-19, once Alchemy went
/// pay-as-you-go and hit quota): one `/transactions` call per wallet covers
/// every chain and both directions, replacing Alchemy's `alchemy_getAssetTransfers`
/// fan-out (up to 10 requests/wallet). Only when Zerion actually reaches a
/// wallet — a miss falls straight through to the original full Alchemy fetch
/// for that wallet (see `fetch`). NFT-category activity (erc721/erc1155)
/// keeps riding Alchemy UNCONDITIONALLY even when Zerion covers the fungible
/// side — this file has no measured Zerion NFT-transfer schema, and
/// degrading an NFT receipt to silently-dropped would be worse than the
/// small, cheap Alchemy call it still costs.
enum WalletIngest {

    /// Which family a chain belongs to — the wallet's two pipelines, not a
    /// cosmetic tag. Both read holdings through the same Zerion-first call
    /// (`collectCandidates`), but ACTIVITY forks: EVM rides Zerion-first/
    /// Alchemy-fallback here (`fetch`), Solana rides `SolanaActivity`
    /// (Alchemy, batched getSignaturesForAddress + getTransaction) —
    /// untouched for now, already cheap (2 requests/wallet) and its
    /// signing-based direction model doesn't map onto Zerion's fungible
    /// `Transfer` shape the way EVM's from/to model does. Same feed either
    /// way.
    private enum ChainKind { case evm, solana }

    /// Every chain we CAN read, and where a tx opens. One `getAssetTransfers`
    /// per direction per EVM chain.
    private struct Chain {
        let network, explorer, symbol, displayName: String
        var kind: ChainKind = .evm
        /// The native coin's decimals. The Portfolio endpoint returns a native
        /// balance with NULL metadata, so this can't be read off the response —
        /// and getting it wrong is silent, not loud: SOL scaled by 10^18 instead
        /// of 10^9 computes to $0.00005, drops under `holdingFloor`, and the
        /// coin simply vanishes from the treemap (measured 2026-07-16).
        var nativeDecimals: Int = 18
        /// Whether Alchemy's `getAssetTransfers` takes the `internal`
        /// category here. MEASURED 2026-09-16 against every chain
        /// in this table: Ethereum, Base and Polygon answer; Arbitrum,
        /// Optimism, HyperEVM, Monad, Robinhood and World Chain REFUSE THE
        /// WHOLE CALL ("The 'internal' category is not supported for this
        /// network"). Asking anyway is not a missing category, it is a nil for
        /// that chain — so the Alchemy arm landed no activity at all on six
        /// chains, which is every read Robinhood (no Zerion mapping) ever made.
        var internalTransfers: Bool = false
        /// Whether this app's Alchemy key serves the chain. MEASURED 2026-09-17
        /// on Arc: Alchemy lists `arc-mainnet`, but until the network was
        /// enabled for our app every call answered HTTP 403 ("ARC_MAINNET is
        /// not enabled for this app") —
        /// and `BridgeHealth` reads a 403 as a refused KEY, so one NFT call on
        /// Arc would paint the whole Wallet seat as broken. A chain with this
        /// off is read through Zerion only: never in the Alchemy transfer sync,
        /// never in the Portfolio fallback's body. Flip it on once the chain is
        /// enabled on the Alchemy dashboard, and not before.
        var onAlchemy: Bool = true
    }
    private static let allChains: [Chain] = [
        Chain(network: "eth-mainnet",  explorer: "https://etherscan.io/tx/",              symbol: "ETH",   displayName: "Ethereum", internalTransfers: true),
        Chain(network: "base-mainnet", explorer: "https://basescan.org/tx/",              symbol: "ETH",   displayName: "Base", internalTransfers: true),
        Chain(network: "arb-mainnet",  explorer: "https://arbiscan.io/tx/",               symbol: "ETH",   displayName: "Arbitrum"),
        Chain(network: "opt-mainnet",  explorer: "https://optimistic.etherscan.io/tx/",   symbol: "ETH",   displayName: "Optimism"),
        Chain(network: "matic-mainnet",explorer: "https://polygonscan.com/tx/",           symbol: "MATIC", displayName: "Polygon", internalTransfers: true),
        // HyperEVM and Monad (2026-08-28). Both explorers are Etherscan-family
        // and were checked on a REAL hash and a REAL address (200 on both
        // `/tx/<hash>` and `/address/<addr>`), which is what
        // `explorerAddressURL`'s `/tx/` → `/address/` rewrite rests on — a
        // Blockscout-style explorer would answer the first and 404 the second.
        // `hyperliquid-mainnet` is Alchemy's id for HyperEVM, chain id 999;
        // see `WalletChainStore.selectable` for why the row is not called
        // "Hyperliquid".
        Chain(network: "hyperliquid-mainnet", explorer: "https://hyperevmscan.io/tx/",    symbol: "HYPE",  displayName: "HyperEVM"),
        Chain(network: "monad-mainnet", explorer: "https://monadscan.com/tx/",            symbol: "MON",   displayName: "Monad"),
        Chain(network: "solana-mainnet", explorer: "https://solscan.io/tx/",              symbol: "SOL",   displayName: "Solana",
              kind: .solana, nativeDecimals: 9),
        Chain(network: "robinhood-mainnet", explorer: "https://robinhoodchain.blockscout.com/tx/", symbol: "ETH", displayName: "Robinhood"),
        // World Chain (2026-09-16) — the OP-stack chain World App's
        // accounts live on, so a person who holds WLD or spends from World App
        // reads it here beside every other chain. `worldscan.org` is
        // Etherscan-family, which is what `explorerAddressURL`'s `/tx/` →
        // `/address/` rewrite rests on. MEASURED end to end the same day
        // and ON by default since — see `WalletChainStore.selectable`.
        Chain(network: "worldchain-mainnet", explorer: "https://worldscan.org/tx/", symbol: "ETH", displayName: "World Chain"),
        // Arc (2026-09-17) — Circle's L1, mainnet since 2026-09-16,
        // chain id 5042 (`0x13b2`, from `eth_chainId` on `rpc.mainnet.arc.io`).
        // USDC is its gas coin, 18 decimals as the native balance (docs.arc.io).
        // Zerion (`arc`) accepts it in both filters. Alchemy served it only once
        // the network was enabled for this app (403 before, 200 after, the same
        // day) — and then `getAssetTransfers` took `internal` too, so it joins
        // the three chains that do. `explorer.arc.io` answers 200 on `/tx/` and
        // `/address/`.
        Chain(network: "arc-mainnet", explorer: "https://explorer.arc.io/tx/", symbol: "USDC", displayName: "Arc",
              internalTransfers: true),
        // Tempo (2026-09-17) — Stripe's payments L1, chain id 4217
        // (`0x1079` from `eth_chainId`). It has NO native coin: fees are paid in
        // stablecoins, and `eth_getBalance` answers a meaningless 60-digit
        // number, so nothing may read a native balance here — the symbol is
        // only the fee line's label. Zerion (`tempo`) serves positions
        // (USDC, pathUSD) and transactions; Alchemy serves the RPC but refuses
        // `getAssetTransfers` ("EAPIs not enabled on specified network") and
        // Portfolio ("Unsupported network"), so the row stays off Alchemy.
        // `explore.tempo.xyz` answers 200 on `/tx/` and `/address/`.
        Chain(network: "tempo-mainnet", explorer: "https://explore.tempo.xyz/tx/", symbol: "USD", displayName: "Tempo",
              onAlchemy: false),
        // Plasma (2026-10-15) — the stablecoin L1 Plasma One's card
        // settles on, chain id 9745 (`0x2611` from `eth_chainId` on
        // `rpc.plasma.to`). XPL is its gas coin, 18 decimals. Zerion (`plasma`,
        // `external_id` 0x2611) served positions (WXPL, Plasma One USD) and
        // dated transactions for a live Plasma One account with the chain in
        // the filter. Off Alchemy like Tempo: Alchemy serves Plasma's RPC but
        // not its Transfers API. `plasmascan.to` answers 200 on `/tx/` and
        // `/address/`.
        Chain(network: "plasma-mainnet", explorer: "https://plasmascan.to/tx/", symbol: "XPL", displayName: "Plasma",
              onAlchemy: false),
    ]

    /// The chains the Alchemy calls may name (see `Chain.onAlchemy`).
    private static let alchemyNetworks = Set(allChains.filter(\.onAlchemy).map(\.network))

    /// The chain a landed transfer belongs to, read off its stored explorer
    /// link (exact prefix match, so etherscan.io never claims
    /// optimistic.etherscan.io's links). The thing sheet's stage subline —
    /// kept HERE so a new chain can't reach transfers without also naming
    /// itself (the catalog-drift class).
    static func chainName(forContent content: String) -> String? {
        // Bitcoin names itself here rather than joining `allChains` — that
        // table drives the Zerion/Alchemy pipelines (networks, transfer
        // chains, holdings routing) that Bitcoin rides none of, so an entry
        // there would leak a phantom network into every one of them. This
        // keeps the anti-drift property the doc above states: a chain still
        // can't reach the feed without naming itself in this one function.
        if content.hasPrefix(BitcoinBridge.explorer) { return "Bitcoin" }
        return allChains.first { content.hasPrefix($0.explorer) }?.displayName
    }

    /// The chain's native coin symbol ("ETH", "MATIC", "SOL") — the prepare
    /// path's fee line (WalletPrepare) quotes fees in it. Read off
    /// THIS table so a fee can never disagree with the treemap's own label
    /// (review 2026-07-17: a hand-rolled second map said "POL" where the
    /// holdings screen says "MATIC").
    static func nativeSymbol(forNetwork network: String) -> String? {
        allChains.first { $0.network == network }?.symbol
    }

    /// The chain's own address-page URL (2026-07-20, for the EIP-7702
    /// delegation thing's content link) — not a mechanical fact of its own:
    /// every explorer here is Etherscan-family and takes `/address/<addr>`
    /// the same way `/tx/<hash>` names a transaction, so this is a rewrite of
    /// the SAME measured `explorer` prefix `chainName(forContent:)` already
    /// reads, not a second host to keep in sync.
    static func explorerAddressURL(forNetwork network: String, address: String) -> String? {
        guard let tx = allChains.first(where: { $0.network == network })?.explorer else { return nil }
        return tx.replacingOccurrences(of: "/tx/", with: "/address/") + address
    }

    /// The chain's own transaction-page URL prefix (2026-07-21, for the
    /// Morpho activity things' content links) — the same measured `explorer`
    /// prefix `chainName(forContent:)` reads, so a Morpho thing's link
    /// routes back to a chain name for free.
    static func explorerURL(forNetwork network: String) -> String? {
        allChains.first { $0.network == network }?.explorer
    }

    /// The chain's own display name ("Base", "Arbitrum") — for a title clause
    /// that names WHICH chain a cross-chain signal happened on (2026-07-20,
    /// the Aave health-factor alert).
    static func displayName(forNetwork network: String) -> String? {
        allChains.first { $0.network == network }?.displayName
    }

    /// The chains actually read this pass — the person's selection (default: all
    /// of them). Filtered from `allChains` so turning a chain off drops it from
    /// the transfer sync, the holdings read, and the value samples alike, and
    /// spends no requests on it. Read off Observation (`activeNetworkIDs`), so
    /// the background holdings fetches can call it safely (2026-07-15).
    private static var chains: [Chain] {
        let active = Set(WalletChainStore.activeNetworkIDs())
        return allChains.filter { active.contains($0.network) }
    }

    /// The chains the TRANSFER sync reads — EVM only, since that pipeline IS
    /// `getAssetTransfers`. Firing it at `solana-mainnet` would spend a request
    /// per watched address per direction to be told the method doesn't exist.
    private static var transferChains: [Chain] { chains.filter { $0.kind == .evm && $0.onAlchemy } }

    /// The chains this app's Alchemy key REFUSES, learned from the endpoint
    /// rather than hand-listed (replacing `unprovenNetworks`).
    ///
    /// The holdings read sends every selected network for up to three wallets
    /// in ONE body, so a chain the endpoint refuses does not fail alone: it
    /// takes the whole chunk with it, and Ethereum, Base and the rest vanish
    /// from a person's treemap because of a switch they flipped for a chain
    /// they were curious about.
    ///
    /// **A hand-kept list could only ever name the chain we already knew
    /// about.** `unprovenNetworks` was that list, it was EMPTY, and an empty
    /// list made its own retry dead code — so the next chain the endpoint
    /// refused took every wallet's holdings down with it and nothing in the
    /// app was left to catch it. That is not a debt to pay by measuring
    /// harder; it is the wrong shape. `collectCandidatesAlchemy` now ISOLATES
    /// a failing body — it asks one network at a time and records the ones
    /// that fail ALONE while a sibling answers — so a refusal costs only its
    /// own chain, whichever chain that turns out to be, and nobody has to have
    /// heard of it first.
    ///
    /// Persisted, because a key's refusal is a property of the key and not of
    /// the pass, and re-tested after a week, because "enable this network" is
    /// a checkbox on the Alchemy dashboard and a chain that was refused on
    /// Monday can serve on Tuesday (Arc did exactly that, 2026-09-17).
    private actor RefusedNetworks {
        static let shared = RefusedNetworks()
        private static let storeKey = "wallet.alchemy.refused.v1"
        /// How long a learned refusal stands before the chain is tried again.
        private static let retestAfter: TimeInterval = 7 * 86_400
        private var at: [String: Date]

        init() {
            at = (UserDefaults.standard.data(forKey: Self.storeKey))
                .flatMap { try? JSONDecoder().decode([String: Date].self, from: $0) } ?? [:]
        }

        /// The refusals still standing — an expired one is dropped, so the
        /// chain rejoins the next body and proves itself or is marked again.
        func current(now: Date = .now) -> Set<String> {
            let live = at.filter { now.timeIntervalSince($0.value) < Self.retestAfter }
            if live.count != at.count { at = live; persist() }
            return Set(live.keys)
        }

        func mark(_ network: String, at when: Date = .now) {
            guard at[network] == nil else { return }
            at[network] = when
            persist()
            NSLog("[Casberi] holdings: Alchemy refused %@ — dropped for a week", network)
        }

        /// A network that answered is not refused, whatever we learned before.
        func clear(_ networks: Set<String>) {
            let kept = at.filter { !networks.contains($0.key) }
            guard kept.count != at.count else { return }
            at = kept
            persist()
        }

        /// Forget every learned refusal — `-refusedForget YES`.
        ///
        /// A refusal stands for a WEEK, which is right in the field and wrong
        /// at a desk: a chain marked because our network ID was misspelled, or
        /// because one call went out malformed, is then invisible for seven
        /// days with no way back but a reinstall. `robinhood-mainnet` has never
        /// been sent on a request that could succeed (the Alchemy body
        /// was only built when Zerion was unreached, and the chain was off by
        /// default), so its spelling is UNPROVEN — exactly the case that would
        /// otherwise cost a week to re-test.
        func forget() {
            guard !at.isEmpty else { return }
            at = [:]
            DefaultsWrite.remove(Self.storeKey)
        }

        private func persist() {
            guard let data = try? JSONEncoder().encode(at) else { return }
            DefaultsWrite.set(data, forKey: Self.storeKey)
        }
    }

    /// The chains where a pass HELD a native balance and could price nothing.
    /// The second way a followed chain contributes zero, and the
    /// one the chain line could not see: Alchemy answers Robinhood with every
    /// balance and no price, so the chain was never refused and never named —
    /// the exact failure three passes were spent on, silent after all of them.
    ///
    /// Keyed on the NATIVE row on purpose. A native coin always has a real
    /// price, so a held one that comes back unpriced is the read failing, never
    /// "this is worthless"; an unpriced airdrop proves nothing and would name
    /// every chain a wallet has ever been spammed on. Persisted, because the
    /// holdings window serves a cold launch from cache without re-pricing, and
    /// cleared by the first pass that prices anything on the chain.
    private actor UnpricedNetworks {
        static let shared = UnpricedNetworks()
        private static let storeKey = "wallet.unpriced.v1"
        private var nets: Set<String>

        init() {
            nets = (UserDefaults.standard.data(forKey: Self.storeKey))
                .flatMap { try? JSONDecoder().decode(Set<String>.self, from: $0) } ?? []
        }

        func current() -> Set<String> { nets }

        /// `touched` is every chain this pass held anything on; of those,
        /// `stuck` is marked and the rest are cleared. A chain the pass never
        /// touched keeps whatever an earlier pass learned.
        func record(stuck: Set<String>, touched: Set<String>) {
            let next = nets.subtracting(touched).union(stuck)
            guard next != nets else { return }
            nets = next
            if let data = try? JSONEncoder().encode(next) { DefaultsWrite.set(data, forKey: Self.storeKey) }
            if !stuck.isEmpty {
                NSLog("[Casberi] holdings: held native on %@ and priced nothing", stuck.sorted().joined(separator: ", "))
            }
        }
    }

    /// Followed chains the last pass HELD money on and could not price, by
    /// display name — the crown's second honesty line, beside
    /// `unreadableNetworks`. "Didn't answer" and "couldn't be priced" are
    /// different facts, and both leave the chain out of the total.
    static func unpricedNetworks() async -> [String] {
        let stuck = await UnpricedNetworks.shared.current()
        guard !stuck.isEmpty else { return [] }
        let active = Set(WalletChainStore.activeNetworkIDs())
        return allChains
            .filter { stuck.contains($0.network) && active.contains($0.network) }
            .map(\.displayName)
            .sorted()
    }

    /// What the Alchemy holdings arm has learned to stop asking for — read by
    /// `-portfolioProbe` and by Diagnostics, never by a surface that would
    /// present it as a fact about the chain itself.
    static func refusedAlchemyNetworks() async -> [String] {
        await RefusedNetworks.shared.current().sorted()
    }

    /// Clears every learned Alchemy refusal so the next pass asks again — for
    /// `-refusedForget YES`. See `RefusedNetworks.forget`.
    static func forgetRefusedNetworks() async {
        await RefusedNetworks.shared.forget()
        await invalidateHoldingsCache()
    }

    /// The chains the person FOLLOWS that this pass could not read, by display
    /// name — a chain Zerion does not map and Alchemy rejects.
    ///
    /// **A total that silently omits a chain you switched on is a false
    /// number.** Three passes at "Robinhood shows nothing" all ended with the
    /// room drawing the money it could read and saying nothing about the money
    /// it could not, so nobody could tell "you hold nothing there" from "we
    /// never got an answer". The crown states this; it is not a diagnostic.
    static func unreadableNetworks() async -> [String] {
        let refused = await RefusedNetworks.shared.current()
        guard !refused.isEmpty else { return [] }
        let active = Set(WalletChainStore.activeNetworkIDs())
        return allChains
            .filter { refused.contains($0.network) && active.contains($0.network) }
            .map(\.displayName)
            .sorted()
    }

    /// The networks one address can actually live on, by its SHAPE — base58
    /// reads Solana, `0x…` reads the EVM chains. This is what makes Solana free
    /// for an EVM-only person: their wallets never carry `solana-mainnet` into
    /// the holdings call, so turning it on costs them no requests. (The endpoint
    /// tolerates the mismatch — measured 2026-07-16, it returns nothing for the
    /// wrong pair rather than 400ing — but paying for a guaranteed-empty read on
    /// every address every foreground is waste, not safety.)
    private static func networks(for address: String) -> [String] {
        // Bitcoin rides none of this — it isn't part of the Zerion/Alchemy
        // Portfolio call at all (see `BitcoinBridge`), and without this check
        // a legacy/P2SH address (base58, the same 25–34-char band Solana
        // pubkeys occupy) would fall into `SNS.isAddress`'s shape-only test
        // below and get routed to Solana's networks by mistake.
        guard !BitcoinAddress.isWatchable(address) else { return [] }
        // One followed before Tron was refused lives on no chain read here.
        guard !TronAddress.isAddress(address) else { return [] }
        let wantsSolana = SNS.isAddress(address)
        return chains.filter { ($0.kind == .solana) == wantsSolana }.map(\.network)
    }

    @MainActor private static var running = false
    /// The pass in flight is the short one after your own move (`landOwnMove`).
    @MainActor private static var ownMovePass = false
    /// Whether a transfer pass is in flight — read by `FollowPrune`, which
    /// keeps an unwatched wallet's tombstone standing until the pass that
    /// may still be landing its rows has ended.
    @MainActor static var isRefreshing: Bool { running }

    /// The USD floor a holding must clear to count (ruling 2026-07-15, up from
    /// $1). Airdrop-spam tokens that carry a fake price were sneaking past the
    /// old $1 line and inflating the "across N tokens" count / treemap; $1.99
    /// drops the dust while keeping genuine small positions.
    static let holdingFloor: Double = 1.99

    /// The upper sanity bound a single priced position must stay UNDER to count
    /// (2026-07-17). Symmetric to `holdingFloor`. A fake-priced airdrop can
    /// report an astronomically large on-chain balance that, times any nonzero
    /// price, computes to a garbage or non-finite USD value (`hexToDouble` of a
    /// huge/overlong balance hex → a >1e59 amount, even ±Infinity). Such a
    /// token isn't a real holding: no single position approaches $1T. Left
    /// unfiltered it poisoned the aggregated total AND crashed the treemap's
    /// `Int(usd.squareRoot() * 10)` cell-scaling on a tester's wallet (a
    /// non-finite / out-of-range `Double`→`Int` is a hard runtime trap), while
    /// loading fine for a dev whose wallets held no such token.
    static let holdingCeiling: Double = 1e12

    /// Reads recent transfers for every watched address, across chains, and
    /// lands new ones. Returns the new count, or nil when nothing could be
    /// reached at all (offline / bad key).
    ///
    /// `ownMove` names your account after a move of its own: only its
    /// transfers are read, and the pass ends once their rows are saved. The
    /// riders below take a minute or more and none of them is that row.
    @MainActor
    static func refresh(context: ModelContext, ownMove: String? = nil) async -> Int? {
        // A whole pass asked for while the short one runs waits it out: it
        // would return at the guard below, and the sweep counts it as done.
        if ownMove == nil {
            for _ in 0..<60 where ownMovePass { try? await Task.sleep(for: .seconds(1)) }
        }
        // A wallet unwatched where no context was at hand (an iCloud merge),
        // or before the prune compared the resolved hex, leaves here.
        // Ahead of the empty guard: the last unwatch empties the list.
        FollowPrune.pruneUnwatchedWallets(context: context)
        let watched = WalletStore.shared.addresses.map(\.address)
        guard !watched.isEmpty, !running else { return watched.isEmpty ? nil : 0 }
        running = true
        ownMovePass = ownMove != nil
        let perf = WalletPerf.Pass()
        // **THE PASS ENDS WITH ITS OWN PRUNE.** This pass read
        // `watched` once, above; a wallet unfollowed while it runs keeps
        // landing through every arm below until the pass is over. The
        // unfollow's own prune took what had landed by then and, because
        // the pass was running, left the unwatched queue standing
        // (`FollowPrune.pruneUnwatchedWallets` consumes it only between
        // passes) — so this closing prune, declared first to run LAST, after
        // `running` is cleared, takes the late rows and consumes the queue.
        // Measured 2026-10-18: a follow of vitalik.eth, an unfollow two
        // minutes in, and 22 Safe rows (four "Your turn") landed after it
        // and stood in Needs you under no wallet at all.
        defer { FollowPrune.pruneUnwatchedWallets(context: context) }
        defer { running = false }
        defer { ownMovePass = false }
        // Tag payments still on their way.
        Task { @MainActor in await ZkMoneyArrivals.shared.read() }
        // Tacit deposits handed and not yet landed (2026-12-15).
        Task { @MainActor in TacitShield.shared.resume() }
        // Tacit take-outs handed and not yet landed or paid out (2026-12-17).
        Task { @MainActor in TacitOut.shared.resume() }
        // Starfish adds, take-outs, sends and TAC boxes under way (2026-12-17).
        Task { @MainActor in TacitStarfish.shared.resume(); TacitTide.shared.resume() }
        // Public sends taken and not yet seen, and Activity rows a save lost (improve spec 2026-12-10, items 1, 7).
        Task { @MainActor in await PublicPending.shared.settle(); PrivateActivity.retryUnsaved(context: context) }

        // Watched entries can be ENS or `.sol` names; the APIs need an address —
        // resolve first, or nothing ever lands (the bug: a watched name
        // returned empty silently).
        // On the SAVED resolution when every name has one (2026-12-10), the
        // names asked again beside the transfer reads; a name that moved
        // drops this pass before anything lands and a new one starts.
        let savedResolution = await savedAddresses(watched)
        async let movedRead = resolutionMoved(watched, saved: savedResolution)
        let resolved: [String]
        if let savedResolution { resolved = savedResolution } else { resolved = await resolvedAddresses(watched) }
        let addresses = ownMove.map { mine in resolved.filter { $0.caseInsensitiveCompare(mine) == .orderedSame } } ?? resolved
        guard !addresses.isEmpty else { return nil }
        perf.mark("resolved")

        // One-time backfill of the spoofed-symbol flag over things
        // that landed before the rule existed — they dedupe out of the pass
        // below and would otherwise stay unflagged forever. It spans every
        // Wallet thing (EVM, Solana, approvals), so it sits here at the top of
        // the pass rather than inside the EVM leg pipeline.
        let healed = WalletSafety.healSpoofedSymbols(context: context)
        if healed > 0 { NSLog("Symbol heal: flagged %d already-landed transfers", healed) }
        // The transfer sync is EVM-only, so a Solana wallet contributes nothing
        // here — it still reads holdings below. A person watching ONLY Solana
        // has no transfer jobs at all, which must not read as "unreachable":
        // `reachedAny` stays false, and the holdings path is what speaks.
        let evmAddresses = evmOnly(addresses)
        // **THE SPAM FILTERS' READS START NOW (docs/specs/wallet-perf-spec.md C2).**
        // What each wallet holds, and its NFT collections, are asked of the
        // addresses alone, never of the transfers; they were awaited one after
        // another below, after the transfer reads. Started here they run
        // beside those reads, and every row still waits for all of them before
        // the filter decides it. Values only: no model crosses these awaits.
        async let heldByOwnerRead = heldPricedContractsByOwner(addresses: addresses)
        async let ownedNFTsRead = ownedNFTContracts(addresses: evmAddresses)
        async let verifiedNFTsRead = verifiedNFTKeys(addresses: evmAddresses)

        let already = IngestSupport.existingRefsAndContent(context, source: "Wallet")
        let existing = already.refs
        // The cross-provider safety net for the Zerion cutover (2026-07-19):
        // a transfer Alchemy already landed carries a stable `content`
        // permalink (`chain.explorer + hash`) independent of whatever ref
        // scheme produced it. See `IngestSupport.existingContent`.
        let existingWalletContent = already.content
        // Transactions a labelled seat already owns — read once per
        // pass, consulted beside `existingWalletContent` below so a shield or a
        // Privacy Pools deposit never lands a second time as a bare transfer.
        // …and a send to a payment-app handle owns its transaction.
        let seatCovered = WalletRowSupersede.coveredContent(context).union(WalletPeerSends.coveredContent())

        // Every (address, chain) pair's NFT legs, both directions in ONE
        // JSON-RPC batch, started BESIDE Zerion's transactions (2026-12-10).
        // They were asked after Zerion, one request per direction: 2 × chains
        // per wallet, in a row behind the slowest Tor read of the pass. The
        // NFT categories are asked for every wallet whatever Zerion answers,
        // so nothing here is asked that was not asked before.
        let pairs = evmAddresses.flatMap { address in transferChains.map { (address, $0) } }
        async let nftReads = IngestSupport.boundedGather(pairs, maxConcurrent: 4) { pair in
            await fetchAlchemyBoth(address: pair.0, chain: pair.1, categories: ["erc721", "erc1155"])
        }

        // Zerion first for EVM fungible activity — one request per wallet,
        // covering every chain and both directions at once. Only used for a
        // wallet where it actually answers (`zerionByAddress[addr] != nil`);
        // a miss leaves that wallet's entry absent and that wallet's fungible
        // categories are asked of Alchemy for it.
        let zerionResults = await IngestSupport.boundedGather(evmAddresses, maxConcurrent: 4) { addr in
            (addr.lowercased(),
             await ZerionAPI.transactions(address: addr, networks: Set(networks(for: addr))))
        }
        // `uniquingKeysWith`, not `uniqueKeysWithValues`: two watched entries
        // (an ENS name and its raw hex, say) can resolve to the SAME address,
        // and `evmAddresses` carries no uniqueness guarantee — a duplicate key
        // would crash `uniqueKeysWithValues` on every refresh for that wallet.
        let zerionByAddress = Dictionary(zerionResults, uniquingKeysWith: { first, _ in first })
        perf.mark("zerionTransactions")

        // Each pair is one batched request for both directions now (was one
        // per direction, `addresses × chains × 2`), fanned out at 4 in flight
        // — Alchemy's shared key rate-limits per second (review 2026-07-13).
        // `boundedGather` preserves job order.
        let nfts = await nftReads
        let pairResults = await IngestSupport.boundedGather(Array(pairs.enumerated()), maxConcurrent: 4) { item in
            let (i, (address, chain)) = item
            let zerion = zerionByAddress[address.lowercased()] ?? nil
            return (address, chain,
                    await fetch(address: address, chain: chain, zerion: zerion, nfts: nfts[i]))
        }
        let results: [(String, Chain, Bool, [[String: Any]]?)] = pairResults.flatMap { r in
            [(r.0, r.1, true, r.2.received), (r.0, r.1, false, r.2.sent)]
        }
        perf.mark("transferReads")
        if savedResolution != nil, await movedRead != nil {
            // A name now names another wallet: nothing read here is that
            // wallet's. The next pass reads on the new address.
            NSLog("[Casberi] walletPass| a name moved; the pass starts again")
            Task { @MainActor in _ = await refresh(context: context) }
            return 0
        }

        // A hash whose SWAP already landed (ref "wallet:swap:<network>:<hash>")
        // must keep BOTH its legs suppressed forever — the legs' own per-uid
        // refs were never persisted (only the swap's was), so without this
        // every later refresh would re-fetch them and re-land the same trade.
        let swappedHashes = Set(existing.compactMap { ref -> String? in
            ref.hasPrefix("wallet:swap:") ? String(ref.dropFirst("wallet:swap:".count)) : nil
        })

        var reachedAny = false
        var fresh: [Leg] = []
        var seenThisPass = Set<String>()
        // Legs this pass re-read that are ALREADY landed (2026-08-02). The
        // read carries facts the stored thing may predate — what the leg was
        // worth, and whether it's a contract's fiction — so it heals on the
        // dedupe hit rather than reaching only transfers landed from today on.
        // The social bridges' own pattern, and mandatory here for the same
        // reason `healSpoofedSymbols` exists: `refresh` dedupes on `sourceRef`,
        // so a transfer landed yesterday is never rebuilt and never
        // re-examined, and without this the flag would ship doing nothing for
        // the very wallet that revealed the attack.
        var healLegs: [Leg] = []
        // Tacit's withdrawals where the transfer read is blind to them.
        let tacit = await tacitWithdrawals(addresses: evmAddresses, zerion: zerionByAddress)
        perf.mark("tacit")
        for (address, chain, received, transfers) in results + tacit {
            guard let transfers else { continue }
            reachedAny = true
            for t in transfers {
                guard let uid = t["uniqueId"] as? String else { continue }
                let ref = "wallet:\(uid)"
                // A transfer between two watched addresses comes back from
                // BOTH queries with the same uniqueId — land it once.
                if existing.contains(ref) {
                    // BOTH directions (2026-08-03). This was `!received`,
                    // inherited from the spam flag's own outbound-only scope —
                    // but the heal carries TWO facts now, and the price half
                    // has no reason to be outbound. The result was that every
                    // RECEIVED transfer landed before `transferUSD` existed
                    // stayed unpriced forever, which is most of an established
                    // corpus's inflow side, which is what kept the flow band
                    // permanently under its priced-share floor. The flag
                    // itself is still sent-only — gated inside the heal now,
                    // where its own reason lives.
                    if seenThisPass.insert("heal:\(ref)").inserted {
                        healLegs.append(Leg(t: t, chain: chain, received: received,
                                            ref: ref, address: address))
                    }
                    continue
                }
                guard seenThisPass.insert(ref).inserted else { continue }
                let leg = Leg(t: t, chain: chain, received: received, ref: ref, address: address)
                // Already folded into a landed swap — never re-land its legs.
                if !leg.hash.isEmpty,
                   swappedHashes.contains("\(chain.network):\(leg.hash)") { continue }
                // The Zerion-cutover safety net (2026-07-19): this exact
                // transaction may already be landed under an Alchemy-sourced
                // ref this pass's `ref` set can't see (different uid scheme
                // entirely) — its permalink can. See `zerionTransferDict`.
                if !leg.hash.isEmpty,
                   existingWalletContent.contains(chain.explorer + leg.hash) { continue }
                // …and the same check against the labelled seats:
                // Railgun, Privacy Pools and Peer each describe a
                // transaction that IS an ordinary transfer, so without this the
                // feed carries both "Sent 1.2 WETH" and "Shielded 1.2 WETH into
                // Railgun" for one movement of money. The labelled row wins.
                if !leg.hash.isEmpty,
                   seatCovered.contains(chain.explorer + leg.hash) { continue }
                fresh.append(leg)
            }
        }
        // Gas spent (2026-07-20): one receipt read per NEW outgoing tx this
        // wallet initiated this pass, deduped by (chain, address, hash) — a
        // batch tx can produce several legs but pays gas once. Doesn't touch
        // `added`/`reached`: a running total isn't a landed thing. Computed
        // here (from `fresh`, before it's landed), but NOT accumulated until
        // after the corresponding things are durably saved below — see the
        // note there.
        var seenGasTxs = Set<String>()
        let gasJobs: [WalletGas.Job] = fresh
            .filter { !$0.received && !$0.hash.isEmpty }
            .compactMap { leg in
                let key = "\(leg.chain.network)|\(leg.address.lowercased())|\(leg.hash)"
                guard seenGasTxs.insert(key).inserted else { return nil }
                return WalletGas.Job(network: leg.chain.network, address: leg.address, hash: leg.hash)
            }
        // **A SWAP TO ANOTHER NETWORK IS ONE ROW.** Its sending
        // transaction, its arrival on the other network and its refund are
        // the crossing's own row in Activity (`WalletAcross`), never legs of
        // their own: no stray "Sent to Across" and unexplained receive.
        // One sent from another phone is read off chain first.
        await WalletAcross.foldFromChain(fresh.compactMap { leg in
            guard let chainId = YourAccountOp.network(appName: leg.chain.network)?.chainId else { return nil }
            return WalletAcross.Seen(ref: leg.ref, hash: leg.hash, received: leg.received, wallet: leg.address, chainId: chainId,
                                     contract: leg.contract, symbol: leg.asset,
                                     counterparty: (leg.t[leg.received ? "from" : "to"] as? String)?.lowercased(),
                                     value: leg.value,
                                     at: IngestSupport.isoDate((leg.t["metadata"] as? [String: Any])?["blockTimestamp"]))
        })
        var crossings = YourAccountAcross.crossings
        if !crossings.isEmpty {
            fresh = fresh.filter { leg in
                guard let chainId = YourAccountOp.network(appName: leg.chain.network)?.chainId else { return true }
                let at = IngestSupport.isoDate((leg.t["metadata"] as? [String: Any])?["blockTimestamp"])
                guard let hit = YourAccountAcross.take(ref: leg.ref, hash: leg.hash, received: leg.received,
                                                       wallet: leg.address, chainId: chainId, contract: leg.contract,
                                                       from: leg.t["from"] as? String, value: leg.value, at: at,
                                                       in: crossings) else { return true }
                if case .settles(let state) = hit.take {
                    // A swap on arrival names what came.
                    YourAccountAcross.update(hit.id) { x in
                        YourAccountAcross.settle(&x, state, ref: leg.ref, contract: leg.contract,
                                                 value: leg.value, at: at)
                    }
                    crossings = YourAccountAcross.crossings
                }
                return false
            }
        }
        // The tokens the wallet actually HOLDS above the dust floor — an
        // airdrop-spam token that was never really held (unpriced, or under the
        // floor) is dropped from the ACTIVITY feed too now (2026-07-15), the
        // same way the holdings treemap already drops it. One batched read for
        // the whole pass.
        let heldByOwner = await heldByOwnerRead
        let heldPriced = heldByOwner.map { Set($0.values.joined()) }
        // …and the non-spam NFT contracts each wallet holds, for the NFT arm of
        // the same filter — an airdropped junk NFT is dropped from the feed the
        // way a junk token is (2026-07-15). Keyed "address|network". EVM only:
        // `getContractsForOwner` is an EVM method, and the legs it filters are
        // EVM legs anyway.
        let ownedNFTs = await ownedNFTsRead
        // …and the same cached bytes' other two answers, for the NFT-origin
        // rule (2026-08-26). Both are KEEP-ONLY signals: a collection
        // somebody picked for their shelf (the "a pick overrides the
        // vendor's guess", applied to the feed) and one OpenSea has safelisted.
        // Neither can remove a row, so a failed read costs nothing but a
        // narrower keep. `picks` is per-wallet because a pick is; `verified` is
        // flat because safelisting is a fact about the collection.
        let verifiedNFTs = await verifiedNFTsRead
        perf.mark("filters")
        var pickedNFTs: [String: Set<String>] = [:]
        for address in evmAddresses {
            let picks = WalletNFTStore.shared.book.picks(wallet: address)
            if !picks.isEmpty { pickedNFTs[address.lowercased()] = picks }
        }

        // Fold each wallet's legs by (address, chain, tx hash): a hash that
        // BOTH sends and receives for one wallet is a trade — one
        // "Swapped 0.5 ETH → 1,200 USDC on Uniswap" thing, not two half-stories
        // (a lone "Sent to Uniswap" and a lone "Received from Uniswap"). A hash
        // that only sends, or only receives, stays one thing per leg.
        var groups: [String: [Leg]] = [:]
        var order: [String] = []
        for leg in fresh {
            let key = "\(leg.address)|\(leg.chain.network)|\(leg.hash)"
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(leg)
        }

        // Address-poisoning tagging (2026-07-20): addresses THIS wallet has
        // sent to are the unambiguous trust anchor — never the received
        // side, which is exactly what a poisoner controls. One fetch for the
        // whole pass, before the per-leg loop below needs it.
        let knownGoodByOwner = WalletSafety.knownGoodCounterparties(context: context, owners: evmAddresses)

        // WHO SENT THE TRANSACTION each received NFT arrived in (2026-08-26,
        // ruled). The rule and the reasoning live in `WalletNFTOrigin`; what
        // matters here is that this is the LAST question asked, after every
        // free rung has declined, so a pass buys one keyless receipt read per
        // NFT row that would otherwise reach the feed and none at all for a
        // wallet nobody is airdropping.
        perf.mark("before-nftSignatures")
        let nftSigned = await nftSignatures(fresh: fresh, ownedNFTs: ownedNFTs,
                                            pickedNFTs: pickedNFTs,
                                            verifiedNFTs: verifiedNFTs,
                                            knownGood: knownGoodByOwner)

        // WHO SENT each outbound leg the token test cannot clear (2026-11-19):
        // the third half of the fake-transfer rule, and the one that tells a
        // send of yours from a contract's claim. See `sendSignatures`.
        // A received leg the spam rules drop (a junk token or NFT pushed at
        // the wallet). One test, read before the loop below and inside it,
        // so the two can never disagree.
        func dropsAsSpam(_ leg: Leg) -> Bool {
            guard leg.received, let contract = leg.contract else { return false }
            // Spam TOKEN: a received ERC-20 not held above the floor.
            if leg.category == "erc20", let heldPriced, !heldPriced.contains(contract) { return true }
            // Spam NFT (2026-08-26): the 2026-07-15 holdings
            // rule PLUS the question it could never answer — a mint puts
            // the piece in your wallet, so "do you hold it" passes by
            // construction and the only thing left is a reputation flag
            // on a contract minutes old. `WalletNFTOrigin` carries the
            // whole decision and its reasons; `askWhoSent` reaching here
            // means no receipt could be read, which keeps the row.
            if WalletNFTOrigin.isNFT(leg.category) {
                let owner = leg.address.lowercased()
                let verdict = WalletNFTOrigin.verdict(
                    WalletNFTOrigin.Leg(network: leg.chain.network,
                                        category: leg.category,
                                        contract: contract,
                                        counterparty: (leg.t["from"] as? String)),
                    ownedContracts: ownedNFTs["\(owner)|\(leg.chain.network)"],
                    picked: pickedNFTs[owner] ?? [],
                    verified: verifiedNFTs,
                    knownGood: knownGoodByOwner[owner] ?? [],
                    signed: nftSigned["\(leg.chain.network)|\(leg.hash)|\(owner)"])
                if verdict == .drop { return true }
            }
            return false
        }

        // Name the counterparties of what will LAND, before landing it — a
        // title is written once, so the name has to be there at write time.
        // **ONLY WHAT LANDS (2026-12-09).** Spam never lands, so it stays
        // "new" on every pass: 22 such legs on the owner's phone sent 14
        // senders to web3.bio on every launch, 10 s of the pass for names no
        // row would wear. A group holding a send of yours keeps every leg (a
        // swap's received half may be one the rule would drop).
        let signedGroups = Set(fresh.filter { !$0.received }.map { "\($0.address)|\($0.chain.network)|\($0.hash)" })
        let names = await counterpartyNames(for: fresh.filter {
            signedGroups.contains("\($0.address)|\($0.chain.network)|\($0.hash)") || !dropsAsSpam($0)
        })
        perf.mark("names")

        perf.mark("before-sendSignatures")
        let sendSigned = await sendSignatures(context: context, legs: fresh + healLegs,
                                              heldPriced: heldPriced, knownGood: knownGoodByOwner)

        var landed: [Thing] = []
        /// The watched wallets a transfer or swap landed at this pass: their
        /// holdings window is thrown out once the landing is saved.
        var touched: Set<String> = []
        /// The first wallet this pass received qualifying money at.
        /// ONE per pass, never one per transfer — see `WalletArrival.pulse`.
        var arrival: (address: String, amount: String?)?
        // Round-ups bought on the exchanges this phone signed, once a pass.
        var swapBuys = RoundUps.swapBuys
        for key in order {
            var legs = groups[key]!
            // A ROUND-UP BOUGHT ON THE EXCHANGES rides the same
            // transaction as the send it rounded up, so the transaction both
            // sends and receives: folded as a trade, it would swallow that
            // send. Its own two legs — this account's dollar in exactly the
            // buy's amount, and the token it bought — are found by the note
            // kept before Face ID, landed as legs of their own, and stamped
            // `.roundUp`; everything else in the transaction lands as if the
            // buy were not there.
            var roundUpLegs: [String: RoundUps.Target] = [:]
            if !swapBuys.isEmpty, let first = legs.first,
               let hit = RoundUps.swapBuy(legs.map { leg in
                   RoundUps.Leg(id: leg.ref, received: leg.received, contract: leg.contract, value: leg.value,
                                at: IngestSupport.isoDate((leg.t["metadata"] as? [String: Any])?["blockTimestamp"]))
               }, wallet: first.address, network: first.chain.network, buys: swapBuys) {
                roundUpLegs[hit.sent] = hit.buy.target
                if let filled = hit.filled { roundUpLegs[filled] = hit.buy.target }
                swapBuys.removeAll { $0 == hit.buy }
                RoundUps.spendSwapBuy(hit.buy)
            }
            let trade = legs.filter { roundUpLegs[$0.ref] == nil }
            let sends = trade.filter { !$0.received }
            let receives = trade.filter { $0.received }
            // Both directions with DIFFERENT assets = a swap (same asset both
            // ways is a wrap/self-route — left per-leg). The largest send and
            // largest receive are the trade; smaller same-hash legs are its fee
            // dust and fold in silently. A round-up's own legs still land.
            if let sMax = sends.max(by: { $0.value < $1.value }),
               let rMax = receives.max(by: { $0.value < $1.value }),
               sMax.asset.uppercased() != rMax.asset.uppercased() {
                let swapRef = "wallet:swap:\(sMax.chain.network):\(sMax.hash)"
                if !existing.contains(swapRef),
                   let thing = swapThing(sent: sMax, received: rMax, ref: swapRef, names: names) {
                    // A swap names two assets and either can be the spoof — the
                    // received side especially ("Swapped 1 ETH → 4,000 ÚЅDС").
                    WalletSafety.flagSpoofedSymbol(thing, symbols: [sMax.asset, rMax.asset])
                    landed.append(thing)
                    touched.insert(sMax.address.lowercased())
                }
                legs = legs.filter { roundUpLegs[$0.ref] != nil }
            }
            for leg in legs {
                // A received token/NFT the wallet doesn't actually hold (a junk
                // airdrop pushed at you) is dropped from the feed, mirroring the
                // holdings dust rule; native coins always pass. Both arms fail
                // OPEN — a failed holdings/NFT read leaves the key/set nil, so a
                // hiccup never eats real activity.
                //
                // The SENT side is handled below, not here, and it FLAGS rather
                // than drops. This comment used to read "sends are never spam
                // (you don't spam-send)" — true of a transfer you signed, false
                // of one a contract merely claimed you did. See
                // `WalletSafety.flagFakeTransfer` for the attack and for why
                // dropping an outbound leg would eat real history.
                if dropsAsSpam(leg) { continue }
                if let thing = thing(from: leg.t, chain: leg.chain, received: leg.received,
                                     ref: leg.ref, address: leg.address, names: names) {
                    // The round-up's dollar and the token it bought: kept,
                    // never spent, never a payment back.
                    if let target = roundUpLegs[leg.ref] {
                        SpendingSource.stampRoundUp(thing, symbol: target.symbol, network: target.network)
                    }
                    if leg.received {
                        let knownGood = knownGoodByOwner[leg.address.lowercased()] ?? []
                        WalletSafety.flagPoisoning(thing, knownGood: knownGood)
                    } else {
                        // The outbound half of the spam rule (2026-08-02): a
                        // token you've never held that nobody will price, sent
                        // by "you" — a contract's own fiction. Lands, wears the
                        // flag, and stops counting as a flow.
                        WalletSafety.flagFakeTransfer(thing, contract: leg.contract,
                                                      category: leg.category,
                                                      held: heldPriced,
                                                      pricedUSD: leg.pricedUSD,
                                                      priceWasRead: leg.priceWasRead,
                                                      sentByWallet: sendSigned[Self.sendKey(leg)])
                        if WalletSafety.isSentToLookalike(thing.counterpartyAddress,
                                                          knownGood: knownGoodByOwner[leg.address.lowercased()] ?? [],
                                                          sentByWallet: sendSigned[Self.sendKey(leg)]) {
                            thing.addSecurityFlag("poisoning")
                        }
                    }
                    // Both directions: a spoofed symbol lies on the way out
                    // too (see `flagSpoofedSymbol`).
                    WalletSafety.flagSpoofedSymbol(thing, symbols: [leg.asset])
                    landed.append(thing)
                    touched.insert(leg.address.lowercased())
                    // MONEY THAT REALLY ARRIVED — the four fences
                    // live on `WalletArrival`; three of them are testable
                    // right here, where the leg's direction, its read price
                    // and the flag it just took are all in hand. The fourth
                    // (a sync you are present for) is the room's, by design.
                    //
                    // Gathered rather than announced, because "really
                    // inserted" is only true after the save below: a landing
                    // that fails to write must not have rained.
                    if arrival == nil, leg.received, !thing.isFlagged, roundUpLegs[leg.ref] == nil,
                       let usd = leg.pricedUSD, usd >= Self.holdingFloor {
                        // What came, for the words the rain carries.
                        arrival = (leg.address, thing.transferAmount)
                    }
                }
            }
        }

        // The crossings' own rows, after the legs above settled them.
        perf.mark("before-across")
        var added = await WalletAcross.sync(context: context)
        // A send to a payment-app handle's own row.
        added += await WalletPeerSends.sync(context: context)
        for thing in landed {
            context.insert(thing)
            added += 1
        }
        // One index call for the pass's rows, where it was one per row
        // (docs/specs/wallet-perf-spec.md C3); same rows, same moment, before the save.
        if !landed.isEmpty { SpotlightIndex.index(landed) }
        // Durable before the gas total accumulates (2026-07-20 review):
        // gas is a bare running sum with no per-tx ledger, so a job whose
        // underlying thing never actually saved (an app kill, a rejected
        // write) would re-fetch and re-count its fee next launch with no
        // way to detect or undo the double-count — the same "land and SAVE
        // before advancing" lesson `WalletApprovals` already learned.
        let saved = added == 0 || context.saveHonestly()
        if WalletPerf.logs {
            NSLog("[Casberi] walletPerf| landed fresh=%d landed=%d", fresh.count, landed.count)
        }
        perf.mark("transfersLanded")
        if saved, !gasJobs.isEmpty { await WalletGas.accumulate(jobs: gasJobs) }
        // ANNOUNCED ONLY AFTER THE SAVE. "Really inserted" is the
        // first of the arrival fences and it is not knowable before this line:
        // a landing the store rejected must never have rained, or the shower
        // celebrates a row that is not there when you look for it.
        if saved, let arrival { WalletArrival.shared.announce(address: arrival.address, amount: arrival.amount) }
        // The balance behind a landed transfer is not the one the window
        // holds: drop it, and the room reads again.
        if saved, !touched.isEmpty { await invalidateHoldings(addresses: Array(touched)) }
        // Then the already-landed legs this pass re-read (2026-08-02): backfill
        // the price the row may predate, and flag the fictions among them.
        // Separate save — a heal must never be able to lose a landing.
        healLandedTransfers(context: context, legs: healLegs, heldPriced: heldPriced,
                            sendSigned: sendSigned, knownGood: knownGoodByOwner)
        // …and take the flag off the sends that were yours all along.
        unflagOwnSends(context: context, sendSigned: sendSigned)
        // After your own move, its row was all that was asked for.
        if ownMove != nil {
            let landed = reachedAny ? added : nil
            perf.end(added: landed)
            return landed
        }
        // New token approvals ride the same pass (2026-07-16) — an
        // incremental filtered-log read per wallet per chain, landing
        // "Approved X to spend unlimited Y" things whose link is the wallet's
        // Revoke.cash page. Inside the running guard like everything above.
        let approvalsAdded = await perf.rider("WalletApprovals.sync") { await WalletApprovals.sync(context: context,
                                                        addresses: evmAddresses,
                                                        existing: existing,
                                                        heldByOwner: heldByOwner,
                                                        ownedNFTs: ownedNFTs) }
        added += approvalsAdded
        // **THE DOORS' RIDERS RIDE FIRST (docs/specs/wallet-perf-spec.md C1).**
        // Needs you reads Safe's queue and Permissions reads approvals and
        // delegations; every other rider below fills a page behind a door. So
        // these go before the rest, and a pass that is still reading Morpho
        // has already answered the two doors on Home.
        // EIP-7702 delegation watch (2026-07-20) rides the same pass — one
        // eth_getCode per wallet per active EVM chain, landing a thing only
        // when the delegate CHANGES. Inside the running guard like everything
        // above.
        let delegationAdded = await perf.rider("WalletSafety.sync") { await WalletSafety.sync(context: context,
                                                      addresses: evmAddresses,
                                                      existing: existing) }
        added += delegationAdded
        // Safe multisig pending-queue watch (2026-07-20) rides the same
        // pass — detection + queue read per wallet per active EVM chain,
        // landing a thing for every newly seen pending transaction. Inside
        // the running guard like everything above.
        //
        // Safe lands under its OWN source now (2026-08-11, `SafeBridge.sourceName`
        // — see that file's top-of-file doc), so it needs its own existing-refs
        // set rather than the shared `source: "Wallet"` one every sub-bridge
        // above still reads.
        let safeAdded = await perf.rider("SafeBridge.sync") { await SafeBridge.sync(context: context,
                                              addresses: evmAddresses,
                                              existing: IngestSupport.existingSourceRefs(
                                                  context, source: SafeBridge.sourceName)) }
        added += safeAdded
        // Peer fills ride the same pass — a filtered-log read per
        // wallet against Peer's orchestrators on Base, landing "Bought 25
        // USDC with Venmo on Peer" things. Inside the running guard like
        // everything above. (Said "no-ops unless connected" until 2026-07-30;
        // that stopped being true when a change deleted the connect switch.
        // Nothing in this list is seat-gated — see `BridgeStore
        // .reconcileWalletSeats`, where the seats are written FROM what these
        // sweeps find, never the other way round.)
        // **THE RIDERS OVERLAP (perf spec C1 step 2, 2026-12-09).** Measured
        // on the phone: the pass took 105 s one rider at a time (MetaMask
        // Card 28 s, Hyperliquid 11 s). Each rider waits on the network on
        // the main actor, so lanes of them run side by side; within a lane
        // the order stands. Zerion still goes through `ZerionLane` and
        // Alchemy through `AlchemyBrake`. The seats join before the prune
        // below, which must see every row they claimed.
        async let seatsPools = { @MainActor () async -> (Int?, Int?, Int?) in
            let peerAdded = await perf.rider("PeerBridge.sync") { await PeerBridge.sync(context: context,
                                                  addresses: evmAddresses,
                                                  existing: existing) }
            // Privacy Pools rides the same pass — one filtered
            // Entrypoint-log read per wallet on mainnet, landing deposits, plus
            // the ASP status poll that lands "your deposit cleared" alerts.
            // Inside the running guard like everything above; not seat-gated
            // (see the Peer note).
            let privacyPoolsAdded = await perf.rider("PrivacyPoolsBridge.sync") { await PrivacyPoolsBridge.sync(context: context,
                                                                  addresses: evmAddresses,
                                                                  existing: existing) }
            // Railgun rides the same pass — two filtered ERC-20
            // Transfer reads per wallet on mainnet (into the pool, and back out),
            // landing "Shielded 1.2 WETH into Railgun" and "Received 500 USDC
            // from Railgun". Inside the running guard like everything above; not
            // seat-gated (see the Peer note).
            let railgunAdded = await perf.rider("RailgunBridge.sync") { await RailgunBridge.sync(context: context,
                                                         addresses: evmAddresses,
                                                         existing: existing) }
            return (peerAdded, privacyPoolsAdded, railgunAdded)
        }()
        async let seatsCards = { @MainActor () async -> (Int?, Int?) in
            // MetaMask Card spends ride the same pass (2026-09-20) — the shape the
            // Gnosis Pay seat set (since removed): one filtered
            // settlement-transfer read per wallet on Linea, both card programmes
            // in the same call, landing "Spent $12.40 with MetaMask Card" things. No-ops for a wallet that
            // holds no card, which is almost all of them.
            let metamaskCardAdded = await perf.rider("MetaMaskCardBridge.sync") { await MetaMaskCardBridge.sync(context: context,
                                                                  addresses: evmAddresses,
                                                                  existing: existing) }
            // Plasma One rides the same pass — an onchain card, and
            // the first that settles in a daily batch: one row a day per
            // card. A plain key costs one `eth_getCode`, re-asked daily, and no
            // scan; only an account with code on Plasma is walked.
            let plasmaOneAdded = await perf.rider("PlasmaOneCard.sync") { await PlasmaOneCard.sync(context: context,
                                                          addresses: evmAddresses,
                                                          existing: existing) }
            return (metamaskCardAdded, plasmaOneAdded)
        }()
        async let seatsCash = { @MainActor () async -> (Int?, Int?, Int?) in
            // Rows landed before this seat had a room of its own move ONCE, here,
            // so the first sync after updating leaves nothing behind in Wallet.
            // Cheap and self-terminating — see `moveToOwnRoomOnce`.
            EtherFiCash.moveToOwnRoomOnce(context: context)
            // ether.fi Cash card spends ride the same pass (2026-07-31) — one
            // filtered `Spend` read per Cash account on Optimism, plus the credit
            // line's risk crossing. Gated on `isEtherFiSafe`, so a wallet that
            // holds no Cash account costs exactly one eth_call and no scan.
            let etherfiCashAdded = await perf.rider("EtherFiCash.sync") { await EtherFiCash.sync(context: context,
                                                           addresses: evmAddresses,
                                                           existing: existing) }
            let etherfiRiskAdded = await perf.rider("EtherFiCash.syncRisk") { await EtherFiCash.syncRisk(context: context,
                                                               addresses: evmAddresses,
                                                               existing: existing) }
            // …and the ether.fi unstake queue (2026-07-31) — a reconciling row per
            // outstanding withdraw request, retitled in place when it turns
            // claimable. Gated on `balanceOf`, so a wallet with nothing unstaking
            // costs exactly one eth_call.
            let etherfiUnstakeAdded = await perf.rider("EtherFiUnstake.syncEvents") { await EtherFiUnstake.syncEvents(context: context,
                                                                       addresses: evmAddresses,
                                                                       existing: existing) }
            return (etherfiCashAdded, etherfiRiskAdded, etherfiUnstakeAdded)
        }()
        async let seatsAztec = { @MainActor () async -> (Int?, Int?) in
            // …and AZTEC staked on Aztec: an exit that can be taken
            // out, a staked sequencer that stopped attesting, an Aztec vote still
            // to come. Rides the same five-minute book the Positions card reads.
            let aztecAdded = await perf.rider("AztecStaking.syncEvents") { await AztecStaking.syncEvents(context: context, addresses: evmAddresses,
                                                           existing: existing) }
            // …and zFi orders whose escrow is waiting to be taken back,
            // off the same five-minute book Positions reads.
            let zfiAdded = await perf.rider("ZFiOrders.syncEvents") { await ZFiOrders.syncEvents(context: context, addresses: evmAddresses, existing: existing) }
            // …and changes to the contracts holding your money (owner,
            // 2026-12-18): a pause, an upgrade, a new admin, kept for Risks,
            // never a thing or a notification. Morpho's vaults come off the
            // same 60-second book the lending rider read.
            await perf.rider("ContractChangesWatch.sync") {
                let vaults = await MorphoDeFi.book(addresses: evmAddresses)?.vaults ?? []
                await ContractChangesWatch.shared.sync(
                    morphoVaults: vaults.map { ($0.network, $0.vaultAddress, $0.vaultName) },
                    holders: Dictionary(vaults.map { ($0.vaultAddress.lowercased(), $0.address.lowercased()) }, uniquingKeysWith: { a, _ in a }))
            }
            return (aztecAdded, zfiAdded)
        }()
        let (peerAdded, privacyPoolsAdded, railgunAdded) = await seatsPools
        let (metamaskCardAdded, plasmaOneAdded) = await seatsCards
        let (etherfiCashAdded, etherfiRiskAdded, etherfiUnstakeAdded) = await seatsCash
        let (aztecAdded, zfiAdded) = await seatsAztec
        for n in [peerAdded, privacyPoolsAdded, railgunAdded, metamaskCardAdded, plasmaOneAdded,
                  etherfiCashAdded, etherfiRiskAdded, etherfiUnstakeAdded, aztecAdded, zfiAdded] { added += n ?? 0 }
        // The seats have all run, so any generic row written earlier THIS pass
        // for a transaction one of them just claimed can now go.
        // Must run here, after them: the wallet sweep lands first, so on the
        // pass a shield first appears the bare "Sent 1.2 WETH" is already
        // written before anything knows it had a better name. The skip above
        // handles every later pass; this handles the overlap and the backlog.
        // Not counted into `added` — removing a duplicate isn't landing a thing.
        WalletRowSupersede.prune(context, covered: WalletRowSupersede.coveredContent(context))
        async let ridePlaces = { @MainActor () async -> (Int?, (added: Int, reached: Bool), Int?) in
            // for a transaction one of them just claimed can now go.
            // Must run here, after them: the wallet sweep lands first, so on the
            // pass a shield first appears the bare "Sent 1.2 WETH" is already
            // written before anything knows it had a better name. The skip above
            // handles every later pass; this handles the overlap and the backlog.
            // Not counted into `added` — removing a duplicate isn't landing a thing.
            // ENS names expire (2026-07-21) — keyless, one GET per readable name,
            // landing a dated row the "What's coming up?" chip sorts on. Inside the
            // running guard like everything above.
            let ensAdded = await perf.rider("ENSExpiry.sync") { await ENSExpiry.sync(context: context, addresses: evmAddresses,
                                                existing: existing) }
            // …and the Solana arm, which lands its own things off its own
            // two calls. Inside the running guard like everything above.
            let solana = await perf.rider("solanaSync") { await solanaSync(context: context, addresses: solanaOnly(addresses),
                                          existing: existing, heldPriced: heldPriced) }
            // …and Bitcoin (2026-07-27) — its own address family, its own read
            // (Esplora, not RPC), landing sends/receives, settlement alerts, the
            // halving deadline, and the two one-shot insights. Things land under
            // `source: "Wallet"` like the EVM and Solana arms: Bitcoin is a
            // CHAIN, not a product, and the chain is named by the explorer link
            // (`chainName(forContent:)`), never by a source of its own — a
            // "Bitcoin" source would mint a phantom chip beside Wallet for what
            // is the same wallet. `bitcoinAdded` is nil exactly when BOTH
            // Esplora hosts were unreachable for every watched BTC address.
            let bitcoinAdded = await perf.rider("BitcoinBridge.sync") { await BitcoinBridge.sync(context: context,
                                                        addresses: bitcoinOnly(addresses),
                                                        existing: existing) }
            return (ensAdded, solana, bitcoinAdded)
        }()
        async let rideLending = { @MainActor () async -> (Int, Int, Int?, Int) in
            // Aave health-factor risk watch (2026-07-20) rides the same pass —
            // one getUserAccountData read per wallet per Aave-supported chain,
            // landing a thing only on a NEW crossing into risk. Inside the
            // running guard like everything above.
            let defiAdded = await perf.rider("WalletDeFi.sync") { await WalletDeFi.sync(context: context,
                                                  addresses: evmAddresses,
                                                  existing: existing) }
            // Morpho rides the same pass (2026-07-21) — the risk-crossing alert
            // (the Aave rule, per chain on the wallet's worst market) plus the
            // settled-activity sweep (the Peer cursor shape, timestamps not
            // blocks). Both keyless via Morpho's own API; inside the running
            // guard like everything above.
            let morphoRiskAdded = await perf.rider("MorphoDeFi.sync") { await MorphoDeFi.sync(context: context,
                                                        addresses: evmAddresses,
                                                        existing: existing) }
            let morphoActivityAdded = await perf.rider("MorphoDeFi.syncActivity") { await MorphoDeFi.syncActivity(context: context,
                                                                    addresses: evmAddresses,
                                                                    existing: existing) }
            // Vault delight (2026-07-30) rides the same pass — a reallocation
            // alert when a held vault's collateral mix shifts materially, plus
            // a one-time toast when the vault's own rate falls meaningfully
            // behind Aave's for the same asset. Shares `sync()`'s own `book`
            // read rather than fetching a third time.
            let morphoVaultAdded = await perf.rider("MorphoDeFi.syncVaultDelight") { await MorphoDeFi.syncVaultDelight(context: context,
                                                                     addresses: evmAddresses,
                                                                     existing: existing) }
            return (defiAdded, morphoRiskAdded, morphoActivityAdded, morphoVaultAdded)
        }()
        async let rideMarkets = { @MainActor () async -> (Int?, Int?, Int?, Int?, Int, Int?) in
            // Hyperliquid (2026-07-30) rides the same pass — position-transition
            // events (opened/closed, never individual fills — see the file's own
            // design-constraint doc) plus a liquidation-proximity risk crossing,
            // then the staked-HYPE unlock's reconciling dueAt row. Both keyless
            // via Hyperliquid's own public info endpoint; inside the running
            // guard like everything above.
            let hyperliquidAdded = await perf.rider("HyperliquidDeFi.sync") { await HyperliquidDeFi.sync(context: context,
                                                              addresses: evmAddresses,
                                                              existing: existing) }
            let hyperliquidUnlockAdded = await perf.rider("HyperliquidDeFi.syncUnlocks") { await HyperliquidDeFi.syncUnlocks(context: context,
                                                                           addresses: evmAddresses,
                                                                           existing: existing) }
            // Aerodrome (2026-07-30) rides the same pass — the weekly vote-
            // deadline row and the lock-expiry row for any watched wallet's
            // veAERO locks on Base, both reconciling dueAt (the ENSExpiry
            // shape). Keyless via public Base RPC (WalletApprovals' shared host
            // pool); inside the running guard like everything above.
            let aerodromeAdded = await perf.rider("AerodromeDeFi.syncEvents") { await AerodromeDeFi.syncEvents(context: context,
                                                                addresses: evmAddresses,
                                                                existing: existing) }
            // World ID grants: the next grant's opening date and amount,
            // for watched wallets that have received a grant before.
            let worldAppGrantAdded = await perf.rider("WorldAppDeFi.syncGrantEvents") { await WorldAppDeFi.syncGrantEvents(context: context,
                                                                        addresses: evmAddresses,
                                                                        existing: existing) }
            // Uniswap V3 liquidity positions (2026-07-30) ride the same pass —
            // the range-crossing alert (both directions, unlike a liquidation
            // alert) plus the settled-activity sweep (Increase/Decrease/Collect,
            // the WalletApprovals cursor shape — blocks, not Morpho's
            // timestamps, since this rides raw RPC not a timestamp-filtered
            // API). Inside the running guard like everything above.
            let uniswapRangeAdded = await perf.rider("UniswapLiquidity.sync") { await UniswapLiquidity.sync(context: context,
                                                                addresses: evmAddresses,
                                                                existing: existing) }
            let uniswapActivityAdded = await perf.rider("UniswapLiquidity.syncActivity") { await UniswapLiquidity.syncActivity(context: context,
                                                                           addresses: evmAddresses,
                                                                           existing: existing) }
            return (hyperliquidAdded, hyperliquidUnlockAdded, aerodromeAdded, worldAppGrantAdded, uniswapRangeAdded, uniswapActivityAdded)
        }()
        let (ensAdded, solana, bitcoinAdded) = await ridePlaces
        let (defiAdded, morphoRiskAdded, morphoActivityAdded, morphoVaultAdded) = await rideLending
        let (hyperliquidAdded, hyperliquidUnlockAdded, aerodromeAdded, worldAppGrantAdded,
             uniswapRangeAdded, uniswapActivityAdded) = await rideMarkets
        added += (ensAdded ?? 0) + solana.added + (bitcoinAdded ?? 0) + defiAdded + morphoRiskAdded
            + (morphoActivityAdded ?? 0) + morphoVaultAdded + (hyperliquidAdded ?? 0) + (hyperliquidUnlockAdded ?? 0)
            + (aerodromeAdded ?? 0) + (worldAppGrantAdded ?? 0) + uniswapRangeAdded + (uniswapActivityAdded ?? 0)

        // `reachedAny` speaks only for the EVM TRANSFER sync, which a
        // Solana-only watch list never runs — left alone it is vacuously false
        // and the caller paints "Couldn't reach the chain" over a wallet whose
        // treemap is right there showing SOL. Each arm gets to vouch for
        // itself: Solana's RPC answering counts, and failing that the holdings
        // read does (`heldPriced` is non-nil exactly when the Portfolio API
        // answered) — so a Solana wallet whose activity RPC is down but whose
        // holdings load is still honestly "reached".
        // The approvals arm rides PUBLIC RPCs, not Alchemy — things it landed
        // are proof of reach in their own right (review 2026-07-16: without
        // this, a partial Alchemy outage could paint "couldn't reach" over
        // approvals that just landed).
        let reached = reachedAny || solana.reached || bitcoinAdded != nil || approvalsAdded > 0
            || (peerAdded ?? 0) > 0 || (privacyPoolsAdded ?? 0) > 0
            || delegationAdded > 0 || defiAdded > 0 || safeAdded > 0
            || morphoRiskAdded > 0 || (morphoActivityAdded ?? 0) > 0
            || hyperliquidAdded != nil || hyperliquidUnlockAdded != nil
            || aerodromeAdded != nil
            || (evmAddresses.isEmpty && heldPriced != nil)
        let result = reached ? added : nil
        perf.end(added: result)
        return result
    }

    /// One transfer leg in flight through a refresh pass — the raw Alchemy
    /// transfer plus where it came from. Computed accessors read the fields the
    /// swap-folding and spam filter need without re-indexing the dict each time.
    private struct Leg {
        let t: [String: Any]
        let chain: Chain
        let received: Bool
        let ref: String
        let address: String
        var hash: String { (t["hash"] as? String) ?? "" }
        var asset: String { (t["asset"] as? String) ?? chain.symbol }
        var value: Double { (t["value"] as? Double) ?? 0 }
        var category: String { (t["category"] as? String) ?? "" }
        /// The transferred token's contract, lowercased — nil for native coins.
        var contract: String? {
            ((t["rawContract"] as? [String: Any])?["address"] as? String)?.lowercased()
        }
        /// What the leg was worth when it moved — Zerion only, nil elsewhere.
        var pricedUSD: Double? { t["zerionValueUSD"] as? Double }
        /// Whether this leg came off the arm that ASKS for a price, so a nil
        /// `pricedUSD` can be read as "declined" rather than "never asked".
        var priceWasRead: Bool { (t["zerionPriceRead"] as? Bool) == true }
    }

    /// A trade folded from a matched send+receive on one hash — "Swapped 0.5
    /// ETH → 1,200 USDC on Uniswap". The counterparty is the router both legs
    /// met; it names the venue when the known-contracts table or ENS knows it,
    /// and is the address a "name this address" verb binds to.
    private static func swapThing(sent: Leg, received: Leg, ref: String,
                                  names: [String: String]) -> Thing? {
        guard !sent.hash.isEmpty else { return nil }
        let router = ((sent.t["to"] as? String) ?? (received.t["from"] as? String))?.lowercased()
        // The table's label first; else Zerion's own name for the app
        // — a swap through a router the table never met still says
        // "on Uniswap" instead of falling back to the bare "Swapped".
        let venue = router.flatMap { names[$0] }
            ?? (sent.t["zerionApplication"] as? String)
            ?? (received.t["zerionApplication"] as? String)
        let sentAmount = sent.value > 0 ? format(sent.value) : ""
        let recvAmount = received.value > 0 ? format(received.value) : ""
        // A meeting the SHAPE explains better than "swapped" does (2026-07-21):
        // a wrap and a stake both arrive here as a send+receive of two different
        // assets, and both used to render as trades — "Swapped 0.5 ETH → 0.5
        // WETH on WETH" for the wrap especially. nil (the common case: a real
        // trade, or any venue the table doesn't know) keeps the sentence below.
        // Zerion's classification first, for the same reason the single-leg path
        // prefers it: a deposit that hands back a receipt token is shaped
        // exactly like a trade, and only the source can tell them apart.
        let decoded = WalletVerbs.pairOperationVerb(
            operation: sent.t["zerionOperation"] as? String ?? received.t["zerionOperation"] as? String,
            sentAsset: sent.asset, sentAmount: sentAmount,
            receivedAsset: received.asset, receivedAmount: recvAmount,
            venueName: venue)
            ?? WalletVerbs.pairVerb(counterparty: router,
                                    sentAsset: sent.asset, sentAmount: sentAmount,
                                    receivedAsset: received.asset, receivedAmount: recvAmount,
                                    nativeSymbol: sent.chain.symbol)
        let out = sentAmount.isEmpty ? sent.asset : "\(sentAmount) \(sent.asset)"
        let inn = recvAmount.isEmpty ? received.asset : "\(recvAmount) \(received.asset)"
        let head = "Swapped \(out) → \(inn)"
        let title = decoded?.title ?? venue.map { "\(head) on \($0)" } ?? head
        let when = IngestSupport.isoDate((sent.t["metadata"] as? [String: Any])?["blockTimestamp"])
        let thing = Thing(
            kind: .transaction,
            title: title,
            content: sent.chain.explorer + sent.hash,
            source: "Wallet",
            capturedAt: when ?? .now,
            sourceRef: ref
        )
        thing.walletAddress = sent.address
        // The router is the swap's counterparty, and its name is the title's
        // " on …" clause — so it rides `transferCounterparty` (rename-safe),
        // not `transferVenue` (Solana's un-renameable program slot). No
        // direction/amount fields: a swap is two-legged, so SwapStage
        // (2026-07-21) parses its two leg amounts straight off this title's
        // "out → in" clause instead.
        thing.counterpartyAddress = router
        // A decoded verb owns its own clause — which for a wrap is NO clause, so
        // the stored name has to go nil with it rather than fall back to the
        // router's name and leave the stage saying "WETH" over a row that
        // doesn't. Only an undecoded swap uses the router name.
        thing.transferCounterparty = decoded == nil ? venue : decoded?.venueName
        return thing
    }

    // MARK: - Counterparty naming (2026-07-14)

    /// Contract addresses a counterparty slot actually meets, named — only
    /// canonical, publicly verifiable deployments (honesty rule: a wrong name
    /// is worse than no name). Keyed lowercased; several are deployed at the
    /// same address across EVM chains, so the table is chain-agnostic.
    private static let knownContracts: [String: String] = [
        // Uniswap routers (V2, V3, V3-2, Universal — Universal shares its
        // address across the chains we read).
        "0x7a250d5630b4cf539739df2c5dacb4c659f2488d": "Uniswap",
        "0xe592427a0aece92de3edee1f18e0157c05861564": "Uniswap",
        "0x68b3465833fb72a70ecdf485e0e4c7bd8665fc45": "Uniswap",
        "0x3fc91a3afd70395cd496c647d5a6cc9d4b2b7fad": "Uniswap",
        // OpenSea's Seaport (1.1, 1.5, 1.6).
        "0x00000000006c3852cbef3e08e8df289169ede581": "OpenSea",
        "0x00000000000000adc04c56bf30ac9d3c0aaf14dc": "OpenSea",
        "0x0000000000000068f116a894984e2db1123eb395": "OpenSea",
        // Aggregators.
        "0x1111111254eeb25477b68fb85ed929f73a960582": "1inch",
        "0x111111125421ca6dc452d289314280a0f8842a65": "1inch",
        "0xdef1c0ded9bec7f1a1670819833240f027b25eff": "0x Exchange",
        // Wrapped natives — a wrap/unwrap's counterparty IS the contract.
        "0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2": "WETH",
        "0x4200000000000000000000000000000000000006": "WETH",
        "0x0d500b1d8e8ef31e21c99d1db9a6444d3adf1270": "WMATIC",
        // ENS registrar controllers (name registrations/renewals).
        "0x253553366da8546fc250f225fe3d25d0c782303b": "ENS",
        "0x283af0b28c62c092c9727f1ee09c02ca627eb7f5": "ENS",
        // World App on World Chain (2026-09-16). Each is proven by
        // World's OWN chain state or its own published list, never by a
        // pattern of transfers:
        // • the two Safes a World ID grant is PAID FROM — the `holder()` that
        //   World's published `RecurringGrantDrop` (0x2c1c…b162) and
        //   `RecurringGrantDropReservations` (0xc2d2…6e18) contracts return
        //   (`eth_call`, keyless). A grant claim's WLD moves Safe → you
        //   through the allowance module, so the Safe is the counterparty a
        //   grant row actually meets; 20 of 20 recent payouts carried a
        //   `RecurringGrantDrop` log. A holder World rotates simply stops
        //   being named — a grant from a new holder reads "Received WLD".
        // • `WLDVault`, World App's WLD savings vault, from World's
        //   "Useful Contract Deployments" page and World App's own core
        //   (`worldcoin/bedrock`, wld_legacy_vault.rs).
        "0x30672ebb8d3c3b62c261a23b4a225712ff2cadbc": "World ID grants",
        "0xdaa7bbad496c4d4431423be64d878a769fbdebc8": "World ID grants",
        "0x14a028cc500108307947dca4a1aa35029fb66ce0": "WLD Vault",
        // Tacit: its chain's contract on Ethereum, `TacitBlocks`,
        // which pays out every back-to-public withdrawal (`withdraw(address)`,
        // seen paying the phone's account 5 TAC on 2026-11-25), and its
        // confidential pool, both as Tacit's own config names them
        // (`TacitChain.blocks`, the engine's `POOL`).
        "0x00000000000a9147ffd8d41d152d730ca5f84e6c": "Tacit",
        "0x000000c2a20657ce25f2ba99737933d031afbee9": "Tacit",
        // Starfish, Tacit's second chain (2026-12-16): its chain contract,
        // which takes ETH deposits and pays exits, and its zap, from Tacit's
        // own beta config (`TacitStarfish.landing`).
        "0x000000000000001a8f86d612db457d7c0252a282": "Starfish",
        "0x0000000000005d6d505cda49ff6c6b2fa23c3632": "Starfish",
        // Aztec mainnet's contracts on Ethereum: the Rollup, GSE,
        // Governance and Fee Juice portal as Aztec's own mainnet node lists
        // them (`node_getNodeInfo`), the two earlier Rollups and the
        // StakingRegistry off their events. MEASURED over 10,000 blocks of the
        // AZTEC token's transfers: wallets send stake to the StakingRegistry
        // (delegated staking) and the Rollup pays wallets back (rewards and
        // withdrawn stake). Fee Juice goes into Aztec through its portal.
        // All three Rollups are named because rewards are claimed on each.
        "0x91ff8bbd8ebb07893010d50a48a1609e5ebd8e34": "Aztec",
        "0x603bb2c05d474794ea97805e8de69bccfb3bca12": "Aztec",
        "0xae2001f7e21d5ecabf6234e9fdd1e76f50f74962": "Aztec",
        "0x042df8f42790d6943f41c25c2132400fd727f452": "Aztec staking",
        "0xa92ecfd0e70c9cd5e5cd76c50af0f7da93567a4f": "Aztec staking",
        "0x1102471eb3378fee427121c9efcea452e4b6b75e": "Aztec governance",
        "0xaf73dd51d1eb8a079bb097f39c832cdd00ac691c": "Aztec bridge",
        // zFi, every address from zFi's own README with its code
        // read on 2026-10-12. zRouter sits at one address on Ethereum, Base
        // and Robinhood Chain (a lighter build on each L2), so a swap through
        // it reads "on zFi" on all three. The order boards hold escrow (their
        // orders are drawn in Positions, `ZFiOrders`); the forwarders route
        // zRouter's fills into them, CoW Protocol and V4 pools. Superseded
        // forwarders keep their name: a past row met them.
        "0x000000000000fb114709235f1ccbffb925f600e4": "zFi",   // zRouter
        "0x000000da7bb4b2a9e3e80e9a4d4157e26ca6189b": "zFi",   // Swapboard
        "0x000000ff3d7a2d373615141d7489ca66683dbecf": "zFi",   // Swapboard v1
        "0x000000a213b430d14bae6062c176289b05e04489": "zFi",   // Dutchboard
        "0x00000080198137f790da4c52bb902cf87c276748": "zFi",   // Floorboard
        "0x000000e6c7a12c80525ee74e7434aab919447d95": "zFi",   // Orderbol
        "0x000000c1051acd54a03e967b647112fde17f518c": "zFi",   // Orderbol (superseded)
        "0x000000fada565c5608570a4f66fb5e0bd08ef91b": "zFi",   // Orderbol (superseded)
        "0x00000087a6dc5071779ed1f8274a39230768b976": "zFi",   // Swapbol
        "0x0000003069053df109f47acac630e03c77804ad8": "zFi",   // Swapbol (superseded)
        "0x000000fbde0567d1966fca91ef2a1ddccd1fedbd": "zFi",   // Swapbatch
        "0x0000005471eef58dd16aeccda21c37758e36a0b6": "zFi",   // Swapbatch (superseded)
        "0x000000798397834de6a60d9ccbfde0536a2699d9": "zFi",   // Fwabol
        "0x000000f2303c64ad38956b38917ade68b7a604fe": "zFi",   // Fwabol (superseded)
        "0x0000003b59007e8aa43b0e508aff8a304438333b": "zFi",   // Cowol
        "0x000000dfb53fa7f1c486470034741d5bcbe14be9": "zFi",   // V4Port
        // CoW Protocol: the settlement contract, and the relayer
        // it names as `vaultRelayer()` on Ethereum, Gnosis, Polygon, Base and
        // Arbitrum (read 2026-10-12). Every CoW swap first approves the relayer.
        "0x9008d19f58aabd9ed0d60971565aa8510560ab41": "CoW Protocol",
        "0xc92e8bdf79f0507f65a392b0ab4667716bfe0110": "CoW Protocol",
    ]

    /// Is this one of the Safes a World ID grant is paid from? Read
    /// off `knownContracts` so the name and the question can never disagree.
    static func isWorldGrantHolder(_ address: String?) -> Bool {
        guard let address else { return false }
        return knownContracts[address.lowercased()] == "World ID grants"
    }

    /// Where a grant row's door lands: World App's grants screen,
    /// through the link World's OWN page for its "Worldcoin — Claim your
    /// Worldcoin" app opens it with. MEASURED: World App's universal links
    /// claim only `/grant/*` and `/mini-app/*` WITH a trailing slash, so the
    /// documented `world.org/mini-app?app_id=` form opens Safari instead, and
    /// `world.org/grant/…` 404s on the web. A custom scheme opens nothing when
    /// the app is absent, so both dials gate on `HandOffState` answering it.
    static let worldAppGrantsLink = URL(string: "worldapp://grants")!

    /// Is this one of the canonical contracts above?
    ///
    /// Distinct from `knownLabel != nil`, which also answers for an address the
    /// PERSON named — so it can't be used to ask "is this machinery": naming a
    /// wallet "Mom" would make Mom a contract. The connections card
    /// needs the narrow question.
    /// A canonical contract's name, and only that — never a name the person
    /// gave an address, which is theirs to trust, not the sign block's.
    static func canonicalName(for address: String) -> String? {
        knownContracts[address.lowercased()] ?? ZkMoney.knownName(for: address) ?? Tacit.knownName(for: address)
    }

    static func isKnownContract(_ address: String) -> Bool {
        canonicalName(for: address) != nil
    }

    /// A synchronously-known name for a counterparty address — the person's own
    /// label, a linked contact, or a canonical contract (no async ENS).
    /// The thing sheet's "Who" row shows this over the raw hex.
    static func knownLabel(for address: String) -> String? {
        let a = address.lowercased()
        return AddressBook.shared.name(for: a)
            ?? ContactIndexSources.contact(forKey: Identity.key(.wallet, a)).flatMap { $0.isUnnamed ? nil : $0.name }
            ?? knownContracts[a]
            // The tag paid at a deposit address, else "zk.money".
            ?? ZkMoney.label(for: a)
            ?? Tacit.knownName(for: a)
            // The exchange routers the account swaps through:
            // a grant to one is that exchange's.
            ?? YourAccountSwap.exchange(ofRouter: a)
            // Relay's router and approval proxy, which swaps went through
            // earlier (pinned from Relay's `/chains`): a
            // grant in the history to one is still Relay's.
            ?? (relaySwapContracts.contains(a) ? "Relay" : nil)
            ?? acrossLabel(a)
    }

    /// Across's SpokePools and its handler: a crossing another
    /// device sent, or one this phone has no note of, still reads as Across's.
    private static func acrossLabel(_ a: String) -> String? {
        YourAccountAcross.isAcross(a) ? "Across" : nil
    }

    /// Relay's v3 and v3.2 router and approval proxy, the same on every chain
    /// Relay settles on (its `/chains`, read 2026-10-19).
    static let relaySwapContracts: Set<String> = [
        "0xb92fe925dc43a0ecde6c8b1a2709c170ec4fff4f", "0x0729e2a4716d9f7dd17858d5d504426d228697f7",
        "0xccc88a9d1b4ed6b0eaba998850414b24f1c315be", "0x5567954cd026cebfe486062cb75848e0f1c12e58",
    ]

    /// The other side of a transfer, lowercased hex — who it came from when
    /// received, where it went when sent.
    private static func counterparty(of t: [String: Any], received: Bool) -> String? {
        ((received ? t["from"] : t["to"]) as? String)?.lowercased()
    }

    /// Names for a batch of new transfers' counterparties: another watched
    /// wallet's own label first (a move between your wallets says so), then
    /// the known-contracts table, then reverse ENS — capped at 16 lookups per
    /// pass (a first-ever sync can land dozens of transfers; the cache —
    /// misses included — picks up the rest on later passes). An unnamed
    /// address stays unnamed: the title never carries a raw hash.
    @MainActor
    private static func counterpartyNames(for transfers: [Leg]) async -> [String: String] {
        var addrs: [String] = []
        var seen = Set<String>()
        for f in transfers {
            guard let a = counterparty(of: f.t, received: f.received) else { continue }
            if seen.insert(a).inserted { addrs.append(a) }
        }
        guard !addrs.isEmpty else { return [:] }

        var names: [String: String] = [:]
        var unknown: [String] = []
        for a in addrs {
            // A name the PERSON gave this address wins over everything — it's
            // their own record ("Mom", "my Ledger"), truer than any resolver.
            if let mine = AddressBook.shared.name(for: a) {
                names[a] = mine
            } else if let contact = ContactIndexSources.contact(forKey: Identity.key(.wallet, a)),
                      !contact.isUnnamed {
                // A contact the index LINKED to this address — a name, a
                // card — beats every resolver below:
                // "from Jesse", not "from 0x2211…7da9".
                names[a] = contact.name
            } else if let watched = WalletStore.shared.addresses.first(where: {
                $0.address.lowercased() == a
            }) {
                names[a] = watched.label.isEmpty ? watched.short : watched.label
            } else if let known = knownContracts[a] {
                names[a] = known
            } else if let zk = ZkMoney.knownName(for: a) {
                // A zk.money portal, or a deposit address already recognised.
                names[a] = zk
            } else if let tacit = Tacit.knownName(for: a) {
                names[a] = tacit
            } else if YourAccountAcross.isAcross(a) {
                // Across's SpokePool or handler: a crossing with
                // no note on this phone still names who carried it.
                names[a] = "Across"
            } else {
                unknown.append(a)
            }
        }
        // zk.money's DEPOSIT addresses (2026-10-11): single-use contracts a
        // relayer sweeps into the portal, recognisable only by their code.
        // Asked only for the unnamed recipients of stablecoins SENT on
        // Ethereum — the one shape a deposit can have — and before ENS, so a
        // deposit never spends a reverse-name lookup.
        let stableSends = Set(transfers.compactMap { f -> String? in
            guard !f.received, f.chain.network == "eth-mainnet",
                  ["DAI", "USDC", "USDT"].contains(f.asset.uppercased()) else { return nil }
            return counterparty(of: f.t, received: false)
        })
        // …and its SWAP escrows (2026-10-17): a withdrawal taken as USDC or
        // USDT is paid by a single-use escrow, asked only for the unnamed
        // senders of stablecoins RECEIVED on Ethereum.
        let stableReceipts = Set(transfers.compactMap { f -> String? in
            guard f.received, f.chain.network == "eth-mainnet",
                  ["USDC", "USDT"].contains(f.asset.uppercased()) else { return nil }
            return counterparty(of: f.t, received: true)
        })
        for a in await ZkMoney.recognize(sends: unknown.filter { stableSends.contains($0) },
                                         receipts: unknown.filter { stableReceipts.contains($0) }) {
            names[a] = ZkMoney.name
        }
        unknown.removeAll { names[$0] != nil }
        // The pool's size, once a pass that names a zk.money move: the
        // row's dated note (`ZkMoney.note`).
        if names.values.contains(ZkMoney.name) { ZkMoney.lastPortalTotal = await ZkMoney.portalTotal() }
        if WalletPerf.logs {
            NSLog("[Casberi] walletPerf| names legs=%d addresses=%d unknown=%d", transfers.count, addrs.count, unknown.count)
        }
        let resolved = await IngestSupport.boundedGather(Array(unknown.prefix(16)),
                                                         maxConcurrent: 4) { a in
            (a, await ENS.reverseName(for: a))
        }
        for (a, n) in resolved where n != nil { names[a] = n }
        // A World App wallet names itself by its World App username
        // — asked only for counterparties met on World Chain, where
        // World App wallets live, and only where ENS had nothing. Forward-
        // verified inside `username(for:)`; sequential, the pass's own bound.
        let worldChainCounterparties = Set(transfers.compactMap { f -> String? in
            f.chain.network == WorldApp.network ? counterparty(of: f.t, received: f.received) : nil
        })
        for a in unknown.prefix(16) where names[a] == nil && worldChainCounterparties.contains(a) {
            if let u = await WorldAppDeFi.username(for: a) { names[a] = u.name }
        }
        return names
    }

    /// Resolves watched entries to the addresses the APIs actually read — ENS,
    /// `.wei` and `.gwei` names to hex, `.sol` names to base58 — dropping any
    /// name that won't resolve (a typo'd name simply lands nothing, honestly).
    ///
    /// The result deliberately MIXES families: the holdings read serves both and
    /// routes each address by shape. Callers that can only serve EVM (the
    /// transfer sync, the NFT reads) narrow with `evmOnly`.
    ///
    /// The ORDER the families are tried in moved to `NameResolve` —
    /// it was spelled by hand here and in five other places, each with its own
    /// copy of the comment explaining why `.sol` must be asked before ENS.
    static func resolvedAddresses(_ raw: [String]) async -> [String] {
        var out: [String] = []
        for a in raw {
            if ENS.isHexAddress(a) || BitcoinAddress.isWatchable(a) || SNS.isAddress(a) { out.append(a) }
            else if let resolved = await NameResolve.resolve(a) {
                out.append(resolved)
                // Every resolution feeds the store's cache (2026-07-20) — the
                // scoped feed, history page, and row labels all need to match
                // a landed thing's RESOLVED hex back to the WATCHED spelling,
                // and this loop is the one place both forms meet.
                await MainActor.run { WalletStore.shared.noteResolution(a, resolved: resolved) }
            }
        }
        return out
    }

    /// Every watched entry at its SAVED address (2026-12-10): an address as
    /// itself, a name as its last resolution (`WalletStore.resolvedForm`).
    /// nil when any name has none yet, so the caller resolves first, as it
    /// always did.
    static func savedAddresses(_ raw: [String]) async -> [String]? {
        await MainActor.run {
            var out: [String] = []
            for a in raw {
                if ENS.isHexAddress(a) || BitcoinAddress.isWatchable(a) || SNS.isAddress(a) { out.append(a) }
                else if let r = WalletStore.shared.resolvedForm(of: a) { out.append(r) }
                else { return nil }
            }
            return out
        }
    }

    /// The names asked again, beside a read made on `saved`: the new list when
    /// one now names a DIFFERENT address, nil when every name still matches.
    /// A name that answers nothing this time (an outage, a node down) keeps its
    /// saved address for this read rather than dropping the wallet, or every
    /// pass under an outage would read twice.
    static func resolutionMoved(_ raw: [String], saved: [String]?) async -> [String]? {
        guard let saved, raw.count == saved.count else { return nil }
        var out = saved
        var moved = false
        for (i, a) in raw.enumerated() {
            guard !(ENS.isHexAddress(a) || BitcoinAddress.isWatchable(a) || SNS.isAddress(a)),
                  let resolved = await NameResolve.resolve(a) else { continue }
            if resolved.lowercased() != saved[i].lowercased() {
                await MainActor.run { WalletStore.shared.noteResolution(a, resolved: resolved) }
                out[i] = resolved
                moved = true
            }
        }
        return moved ? out : nil
    }

    /// The hex addresses among a resolved set. The EVM-only pipelines can't do
    /// anything with a base58 one but spend a request finding out.
    private static func evmOnly(_ addresses: [String]) -> [String] {
        addresses.filter { ENS.isHexAddress($0) }
    }

    /// The base58 addresses among a resolved set — the Solana arm's input.
    /// Excludes anything that checksum-verifies as Bitcoin FIRST — a legacy/
    /// P2SH address is base58-shaped too, and `SNS.isAddress` alone can't
    /// tell the two apart (see `BitcoinAddress`'s header).
    private static func solanaOnly(_ addresses: [String]) -> [String] {
        addresses.filter { SNS.isAddress($0) && !BitcoinAddress.isAddress($0) }
    }

    /// The Bitcoin addresses and wallet keys among a resolved
    /// set — `BitcoinBridge`'s input.
    private static func bitcoinOnly(_ addresses: [String]) -> [String] {
        addresses.filter { BitcoinAddress.isWatchable($0) }
    }

    /// Lands the Solana half of a pass — the non-EVM ingest. Sits
    /// beside the EVM arm rather than inside it because the two share almost
    /// nothing: a different call shape (batched JSON-RPC, not
    /// `getAssetTransfers`), a different notion of direction (signing, not
    /// from/to) and a different noise problem. What they DO share is the spam
    /// rule's input — `heldPriced`, already fetched once for the whole pass —
    /// and the honesty contract: `reached` false means the RPC was unreachable,
    /// never "nothing happened".
    ///
    /// Returns the count landed and whether Solana was actually reached.
    @MainActor
    private static func solanaSync(context: ModelContext, addresses: [String],
                                   existing: Set<String>,
                                   heldPriced: Set<String>?) async -> (added: Int, reached: Bool) {
        // Nothing to do, and — crucially — not a failure: `reached` false here
        // must not make the caller cry "couldn't reach the chain".
        guard !addresses.isEmpty, chains.contains(where: { $0.kind == .solana }),
              let solanaChain = allChains.first(where: { $0.kind == .solana })
        else { return (0, false) }

        let key = IngestSupport.alchemyKey
        let solPrice = await SolanaActivity.solPrice(key: key)
        // Two at a time — the same courtesy the EVM fan-out shows a free-tier
        // key, and each wallet is already only two requests.
        // Each wallet reads forward from its cursor — the newest signature its
        // last landed pass saw — so a busy stretch between two refreshes can't
        // push its own moves out of a ten-signature window.
        let cursors = Dictionary(addresses.map { ($0, SolanaActivity.cursor(for: $0)) },
                                 uniquingKeysWith: { a, _ in a })
        let results = await IngestSupport.boundedGather(addresses, maxConcurrent: 2) { address in
            (address, await SolanaActivity.moves(address: address, key: key,
                                                 since: cursors[address] ?? nil))
        }

        var reached = false
        var fresh: [(address: String, move: SolanaActivity.Move)] = []
        var seen = Set<String>()
        // The cursor each wallet may advance to once its moves have landed.
        var advance: [String: String] = [:]
        for (address, read) in results {
            guard let read else { continue }   // nil = unreachable, not empty
            reached = true
            if let newest = read.newest { advance[address] = newest }
            for move in read.moves {
                let ref = "wallet:sol:\(move.signature)"
                // One signature can name two watched wallets — land it once.
                guard !existing.contains(ref), seen.insert(ref).inserted,
                      SolanaActivity.isNews(move, heldPriced: heldPriced, solPrice: solPrice)
                else { continue }
                fresh.append((address, move))
            }
        }
        guard !fresh.isEmpty else {
            for (address, signature) in advance { SolanaActivity.advance(address, to: signature) }
            return (0, reached)
        }

        // The grants among the fresh moves that still stand — one batched
        // read a wallet, only when a pass found any. A wallet missing here
        // (unreachable) holds its cursor so the next pass asks again.
        // One naming call a wallet too, not one per move. Each wallet's on its
        // own circuit: a request holding two wallets' token accounts or
        // tokens says they are one person's.
        var standings: [String: Set<String>] = [:]
        var symbols: [String: String] = [:]
        for address in addresses {
            let moves = fresh.filter { $0.address == address }.map(\.move)
            guard !moves.isEmpty else { continue }
            await IngestSupport.$torIsolation.withValue(address) {
                let grants = moves.flatMap(\.grants)
                if !grants.isEmpty { standings[address] = await SolanaActivity.standing(grants, key: key) }
                let named = await SolanaActivity.symbols(
                    for: moves.flatMap { $0.legs.map(\.mint) + $0.grants.compactMap(\.mint) })
                symbols.merge(named) { first, _ in first }
            }
        }
        var landed: [Thing] = []
        for (address, move) in fresh {
            for grant in move.grants {
                guard let standing = standings[address] else { advance[address] = nil; break }
                let ref = "wallet:sol-approval:\(move.signature):\(grant.tokenAccount)"
                guard !existing.contains(ref),
                      standing.contains(grant.tokenAccount + ":" + grant.delegate) else { continue }
                landed.append(solanaGrantThing(grant, move: move, owner: address, ref: ref,
                                               explorer: solanaChain.explorer, symbols: symbols))
            }
            // An approval alone moved nothing, so it has no transfer story.
            guard !move.legs.isEmpty else { continue }
            // No story means a leg we couldn't name — dropped rather than
            // printed as a raw mint. See `SolanaActivity.story`. The wallet's
            // cursor holds where it was, so the next pass asks again.
            guard let story = SolanaActivity.story(for: move, symbols: symbols) else {
                advance[address] = nil
                continue
            }
            let thing = Thing(
                kind: .transaction,
                title: story.title,
                content: solanaChain.explorer + move.signature,
                source: "Wallet",
                capturedAt: move.when,
                sourceRef: "wallet:sol:\(move.signature)"
            )
            thing.walletAddress = address
            thing.transferDirection = story.direction
            thing.transferAmount = story.amount
            thing.transferVenue = story.venue
            // Solana's symbols come from Jupiter's token SEARCH, which is an
            // open index — a spoofed SPL is exactly as reachable there as on
            // an EVM chain, so the same flag rides this arm.
            WalletSafety.flagSpoofedSymbol(
                thing, symbols: move.legs.compactMap { symbols[$0.mint] })
            landed.append(thing)
        }
        for thing in landed {
            context.insert(thing)
            SpotlightIndex.index([thing])
        }
        // A save that failed leaves the cursors where they were: the next
        // pass re-reads the window, and the refs dedupe whatever did persist.
        let saved = landed.isEmpty || context.saveHonestly()
        if saved {
            for (address, signature) in advance { SolanaActivity.advance(address, to: signature) }
        }
        return (landed.count, reached)
    }

    /// A standing SPL delegate as a row — the Solana twin of an approval
    /// thing (`WalletApprovals`), under its own `wallet:sol-approval:`
    /// namespace: it wears the grant's mark and notifies as one
    /// (`WalletActionMark.approvalRefPrefixes`), but `WalletPrepare` — which
    /// reads EVM allowances and prepares an EVM revoke — never claims it. The
    /// door is the transaction on Solscan, the same as every Solana row.
    @MainActor
    private static func solanaGrantThing(_ grant: SolanaActivity.Grant, move: SolanaActivity.Move,
                                         owner: String, ref: String, explorer: String,
                                         symbols: [String: String]) -> Thing {
        let thing = Thing(
            kind: .transaction,
            title: SolanaActivity.grantTitle(grant, symbols: symbols),
            content: explorer + move.signature,
            source: "Wallet",
            capturedAt: move.when,
            sourceRef: ref)
        thing.walletAddress = owner
        thing.counterpartyAddress = grant.delegate
        // The block's own time, so "Granted <month>" is the real age.
        thing.grantedAt = move.when
        if let symbol = grant.mint.flatMap({ symbols[$0] }) {
            WalletSafety.flagSpoofedSymbol(thing, symbols: [symbol])
        }
        return thing
    }

    /// One (address, chain, direction) job's transfers, in the Alchemy
    /// `getAssetTransfers`-shaped dictionary form `Leg` and `thing(from:)`
    /// already know how to read. `zerion` is this address's prefetched
    /// Zerion activity (nil = Zerion didn't reach this wallet — the full
    /// Alchemy fetch below is unchanged for it). When Zerion DID reach the
    /// wallet, its matching fungible legs are used directly and Alchemy is
    /// asked ONLY for the NFT categories (small, cheap, unconditional — see
    /// the type header on `WalletIngest`).
    private static func fetch(address: String, chain: Chain, zerion: [ZerionAPI.Transfer]?,
                              nfts: Both) async -> Both {
        if let zerion {
            func mapped(_ received: Bool) -> [[String: Any]] {
                zerion.filter { $0.network == chain.network && $0.received == received }
                      .map(zerionTransferDict)
            }
            return (mapped(true) + (nfts.received ?? []), mapped(false) + (nfts.sent ?? []))
        }
        // Zerion did not answer this wallet: its fungible categories from
        // Alchemy, beside the NFT legs already read. A direction whose
        // fungible read failed is unreached, as the full read's was.
        let categories = chain.internalTransfers
            ? ["external", "internal", "erc20"]
            : ["external", "erc20"]
        let fungible = await fetchAlchemyBoth(address: address, chain: chain, categories: categories)
        return (fungible.received.map { $0 + (nfts.received ?? []) },
                fungible.sent.map { $0 + (nfts.sent ?? []) })
    }

    /// One (address, chain)'s transfers in both directions: nil for a
    /// direction that was not reached.
    private typealias Both = (received: [[String: Any]]?, sent: [[String: Any]]?)

    /// Maps one Zerion fungible leg into the Alchemy-shaped dictionary —
    /// only this fetch layer differs by source; every downstream rule (swap
    /// folding, counterparty naming, the spam filter) runs unchanged.
    /// `uniqueId` is deterministic and Zerion-namespaced (never collides with
    /// an Alchemy uid's own format) — stable across passes so a re-run
    /// doesn't re-land the same leg, but by construction DIFFERENT from
    /// whatever ref an earlier Alchemy sync gave the same real transaction.
    /// That's exactly why `refresh` also cross-checks `existingWalletContent`
    /// — it's what stops a transfer Alchemy already landed from landing a
    /// SECOND time under this new ref the day Zerion takes over a wallet.
    private static func zerionTransferDict(_ t: ZerionAPI.Transfer) -> [String: Any] {
        var d: [String: Any] = [
            "hash": t.hash,
            "asset": t.symbol,
            "value": t.amount,
            "category": t.contract != nil ? "erc20" : "external",
            "uniqueId": "zerion:\(t.hash):\(t.received ? "in" : "out"):\(t.symbol):"
                + "\(t.counterparty ?? ""):\(t.amount)",
            "metadata": ["blockTimestamp": IngestSupport.isoString(t.when)],
        ]
        if let contract = t.contract { d["rawContract"] = ["address": contract] }
        if let cp = t.counterparty { d[t.received ? "from" : "to"] = cp }
        // Zerion's own read of what the transaction WAS (2026-07-21). Carried
        // under a Zerion-only key: the Alchemy arm never sets it, so its absence
        // is exactly the signal that this leg came from the fallback path and
        // has to be decoded from shape instead (WalletVerbs).
        if let op = t.operationType { d["zerionOperation"] = op }
        // The app Zerion says it went through, Zerion-only for the
        // same reason: the venue a title names when the table has no label.
        if let app = t.applicationName { d["zerionApplication"] = app }
        // What the leg was WORTH when it moved (2026-08-01, the flow band).
        // Under a Zerion-only key beside the operation type, for the same
        // reason: the Alchemy arm can't supply it, so its absence is the
        // signal that this leg came from the fallback path and has no price
        // rather than a price of zero.
        if let usd = t.valueUSD { d["zerionValueUSD"] = usd }
        // What the transaction cost in gas, Zerion-only like the
        // price: the Alchemy arm reads no receipt here.
        if let fee = t.feeUSD { d["zerionFeeUSD"] = fee }
        // That a price was ASKED FOR, separately from whether one came back
        // (2026-08-02, the fake-transfer flag). `zerionValueUSD`'s absence is
        // two different facts — "Zerion declined to price this token" on this
        // arm, "no price exists on this arm at all" on the Alchemy one — and
        // `WalletSafety.isFakeOutboundTransfer` may only read the first as
        // evidence. Set unconditionally, which is the whole point: it marks
        // the ARM, not the outcome.
        d["zerionPriceRead"] = true
        return d
    }

    /// Both directions of one (address, chain) in ONE JSON-RPC batch
    /// (2026-12-10): `toAddress` as id 1, `fromAddress` as id 2.
    private static func fetchAlchemyBoth(address: String, chain: Chain,
                                         categories: [String]) async -> Both {
        let url = "https://\(chain.network).g.alchemy.com/v2/\(IngestSupport.alchemyKey)"
        func call(_ id: Int, received: Bool) -> [String: Any] {
            let params: [String: Any] = [
                "fromBlock": "0x0", "toBlock": "latest",
                received ? "toAddress" : "fromAddress": address,
                // "internal" added (2026-07-09): ETH that moves through a
                // contract call — swap proceeds, unwrapped WETH, a DeFi
                // withdrawal — rides an internal transfer, not "external". A
                // wallet whose recent activity is mostly onchain interactions
                // rather than direct sends was showing "connected, nothing
                // landed" because that whole category was unfetched.
                "category": categories,
                "withMetadata": true, "excludeZeroValue": true,
                "maxCount": "0xa", "order": "desc",
            ]
            return ["id": id, "jsonrpc": "2.0", "method": "alchemy_getAssetTransfers", "params": [params]]
        }
        guard let answers = await IngestSupport.postJSONArray(url, body: [call(1, received: true),
                                                                         call(2, received: false)]) else {
            return (nil, nil)
        }
        func transfers(_ id: Int) -> [[String: Any]]? {
            guard let answer = answers.first(where: { ($0["id"] as? Int) == id }),
                  let result = answer["result"] as? [String: Any] else { return nil }
            return result["transfers"] as? [[String: Any]]
        }
        var received = transfers(1), sent = transfers(2)
        if let r = received { received = await withBlockTimes(r, url: url, network: chain.network) }
        if let s = sent { sent = await withBlockTimes(s, url: url, network: chain.network) }
        return (received, sent)
    }

    /// The rows fixed only going forward: every Alchemy transfer already
    /// stored on HyperEVM or World Chain was dated with the sync's clock.
    /// Re-reads each one's transaction and block, and rewrites
    /// `capturedAt` when the stored date is not the block's.
    ///
    /// Bounded (`perPass` rows, stop after three failures in a row) and
    /// resumable by a ledger of refs already answered, in UserDefaults — NOT a
    /// done flag, because a row can arrive from iCloud after any flag was set.
    /// A ref is written to the ledger only when the chain answered
    /// definitively (a time, or "no such transaction"); a network failure
    /// leaves it to the next pass. Rows are found again by ref AFTER each
    /// network wait and checked live, never held across it.
    @MainActor
    @discardableResult
    static func healUntimedTransferDates(context: ModelContext) async -> Int {
        guard !DemoMode.isActive else { return 0 }
        let ledgerKey = "wallet.transferTimeHeal.checked.v1"
        let perPass = 20
        var checked = UserDefaults.standard.stringArray(forKey: ledgerKey) ?? []
        let checkedSet = Set(checked)

        var descriptor = FetchDescriptor<Thing>(predicate: #Predicate {
            $0.source == "Wallet" && $0.sourceRef != nil
        })
        descriptor.propertiesToFetch = [\.sourceRef, \.content]
        let jobs = Array(((try? context.fetch(descriptor)) ?? []).compactMap { t -> TransferTimes.HealJob? in
            guard t.isLive, let ref = t.sourceRef, !checkedSet.contains(ref) else { return nil }
            return TransferTimes.healJob(ref: ref, content: t.content)
        }.prefix(perPass))
        guard !jobs.isEmpty else { return 0 }

        var healed = 0
        var failuresInARow = 0
        for job in jobs {
            guard failuresInARow < 3 else { break }
            let url = "https://\(job.network).g.alchemy.com/v2/\(IngestSupport.alchemyKey)"
            let txRoot = await IngestSupport.postJSON(url, body: [
                "id": 1, "jsonrpc": "2.0",
                "method": "eth_getTransactionByHash", "params": [job.hash],
            ]) as? [String: Any]
            guard let txRoot, txRoot["error"] == nil else { failuresInARow += 1; continue }
            // Answered "no such transaction": nothing to date it by, and asking
            // again will not change that.
            guard let block = TransferTimes.blockNumber(fromTransactionResult: txRoot["result"]) else {
                if txRoot["result"] is NSNull { checked.append(job.ref) }
                failuresInARow = 0
                continue
            }
            var actual = await TransferTimes.Cache.shared.time(network: job.network, block: block)
            if actual == nil {
                let blockRoot = await IngestSupport.postJSON(url, body: [
                    "id": 1, "jsonrpc": "2.0",
                    "method": "eth_getBlockByNumber", "params": [block, false],
                ]) as? [String: Any]
                actual = TransferTimes.time(fromBlockResult: blockRoot?["result"])
                if let actual {
                    await TransferTimes.Cache.shared.store(actual, network: job.network, block: block)
                }
            }
            guard let actual else { failuresInARow += 1; continue }
            failuresInARow = 0
            checked.append(job.ref)

            let ref: String? = job.ref
            let found = (try? context.fetch(FetchDescriptor<Thing>(predicate: #Predicate {
                $0.sourceRef == ref
            }))) ?? []
            for thing in found where thing.isLive && thing.source == "Wallet"
                && TransferTimes.needsRewrite(stored: thing.capturedAt, actual: actual) {
                thing.capturedAt = actual
                healed += 1
            }
        }
        if healed > 0 { context.saveHonestly() }
        UserDefaults.standard.set(Array(checked.suffix(5_000)), forKey: ledgerKey)
        return healed
    }

    /// Alchemy returns no `blockTimestamp` on HyperEVM and World Chain, and a
    /// transfer with no time was landing dated NOW. Reads each
    /// missing block's own time once, and drops a transfer whose block could
    /// not be read so the next sync asks again — see `TransferTimes`.
    private static func withBlockTimes(_ transfers: [[String: Any]], url: String,
                                       network: String) async -> [[String: Any]] {
        let missing = TransferTimes.blocksMissingTime(transfers)
        guard !missing.isEmpty else { return transfers }
        var times: [String: Date] = [:]
        for block in missing {
            if let cached = await TransferTimes.Cache.shared.time(network: network, block: block) {
                times[block] = cached
                continue
            }
            let body: [String: Any] = [
                "id": 1, "jsonrpc": "2.0",
                "method": "eth_getBlockByNumber", "params": [block, false],
            ]
            let root = await IngestSupport.postJSON(url, body: body) as? [String: Any]
            guard let date = TransferTimes.time(fromBlockResult: root?["result"]) else { continue }
            times[block] = date
            await TransferTimes.Cache.shared.store(date, network: network, block: block)
        }
        return TransferTimes.filled(transfers, times: times)
    }

    /// Tacit's withdrawals on a chain whose transfer read cannot see an
    /// internal call: read off the pool's own `Transact` event
    /// through the chain's own node (`Tacit.poolChains`; the request names
    /// the pool, never a wallet), then handed to the pass in the
    /// transfer read's shape. A hash Zerion already lists for the wallet is
    /// Zerion's row. Each wallet keeps a cursor, so a wallet newly watched
    /// walks the pool from its first event once, and later passes read only
    /// the blocks since.
    private static let tacitCursorKey = "wallet.tacit.cursor.v1"

    private static func tacitWithdrawals(addresses: [String], zerion: [String: [ZerionAPI.Transfer]?]) async
        -> [(String, Chain, Bool, [[String: Any]]?)] {
        var cursors = UserDefaults.standard.dictionary(forKey: tacitCursorKey) as? [String: Int] ?? [:]
        var out: [(String, Chain, Bool, [[String: Any]]?)] = []
        for chain in transferChains where !chain.internalTransfers {
            guard let pool = Tacit.poolChains[chain.network] else { continue }
            let first = pool.firstBlock, url = pool.node
            let mine = addresses.filter { networks(for: $0).contains(chain.network) }
            let key = { (address: String) in "\(chain.network)|\(address.lowercased())" }
            guard let from = mine.map({ cursors[key($0)] ?? first }).min() else { continue }
            guard let read = await tacitLogs(url: url, from: from) else { continue }
            let withdrawals = read.logs.compactMap(Tacit.withdrawal(fromLog:))
            for address in mine {
                let a = address.lowercased()
                let listed = Set(((zerion[a] ?? nil) ?? [])
                    .filter { $0.network == chain.network && $0.received }.map { $0.hash.lowercased() })
                let rows = withdrawals
                    .filter { $0.recipient == a && !listed.contains($0.hash) && hexToInt($0.block) >= (cursors[key(address)] ?? first) }
                    .map(Tacit.transfer)
                let timed = rows.isEmpty ? [] : await withBlockTimes(rows, url: url, network: chain.network)
                if !timed.isEmpty { out.append((address, chain, true, timed)) }
                // A row whose block could not be dated is asked again next pass.
                if timed.count == rows.count { cursors[key(address)] = read.through + 1 }
            }
        }
        UserDefaults.standard.set(cursors, forKey: tacitCursorKey)
        return out
    }

    /// The pool's events from `from` to the chain's head, in windows of the
    /// node's own 10M-block cap (measured), halved when a window is refused.
    /// nil when the head or a window could not be read.
    private static func tacitLogs(url: String, from: Int) async -> (logs: [[String: Any]], through: Int)? {
        let head = await IngestSupport.postJSON(url, body: [
            "id": 1, "jsonrpc": "2.0", "method": "eth_blockNumber", "params": [],
        ]) as? [String: Any]
        guard let hex = head?["result"] as? String else { return nil }
        let latest = hexToInt(hex)
        guard latest >= from else { return ([], from - 1) }
        var logs: [[String: Any]] = []
        var start = from
        var window = 10_000_000
        while start <= latest {
            let end = min(start + window - 1, latest)
            let reply = await IngestSupport.postJSONBody(url, body: [
                "id": 1, "jsonrpc": "2.0", "method": "eth_getLogs",
                "params": [["address": Tacit.evmPool, "topics": [Tacit.transactTopic],
                            "fromBlock": "0x" + String(start, radix: 16), "toBlock": "0x" + String(end, radix: 16)]],
            ])
            let root = reply.json as? [String: Any]
            if let page = root?["result"] as? [[String: Any]] {
                logs += page
                start = end + 1
            } else if window > 100_000 {
                #if DEBUG
                NSLog("tacitLogs| window %d refused, HTTP %d: %@", window, reply.status, String(describing: root?["error"] ?? "no body"))
                #endif
                window /= 2
            } else {
                return nil
            }
        }
        return (logs, latest)
    }

    #if DEBUG
    /// `-tacitProbe <address>`: the pool walked whole on every chain
    /// `tacitWithdrawals` reads, the address's withdrawals, and whether
    /// Zerion's transactions list each one. Reads only; no cursor moves.
    static func tacitDiagnostic(address: String) async -> [String] {
        let a = address.lowercased()
        var out: [String] = []
        for chain in allChains where !chain.internalTransfers {
            guard let pool = Tacit.poolChains[chain.network] else { continue }
            guard let read = await tacitLogs(url: pool.node, from: pool.firstBlock) else {
                out.append("\(chain.network) | pool log unreadable"); continue
            }
            let all = read.logs.compactMap(Tacit.withdrawal(fromLog:))
            let mine = all.filter { $0.recipient == a }
            let zerion = await ZerionAPI.transactions(address: address, networks: [chain.network])
            let listed = Set((zerion ?? []).filter { $0.received }.map { $0.hash.lowercased() })
            out.append("\(chain.network) | events \(read.logs.count) | withdrawals \(all.count) | to this wallet \(mine.count) | zerion \(zerion == nil ? "unreached" : "\(zerion!.count) legs")")
            for w in mine.suffix(10) {
                out.append("\(chain.network) | \(w.hash) | \(format(w.amount)) ETH | block \(hexToInt(w.block)) | zerion \(listed.contains(w.hash) ? "lists it" : "does not")")
            }
        }
        return out
    }
    #endif

    private static func thing(from t: [String: Any], chain: Chain,
                              received: Bool, ref: String, address: String,
                              names: [String: String] = [:]) -> Thing? {
        guard let hash = t["hash"] as? String else { return nil }
        let asset = (t["asset"] as? String) ?? chain.symbol
        let amount = (t["value"] as? Double).map(format) ?? ""
        let cp = counterparty(of: t, received: received)
        // A move between two of YOUR OWN watched wallets is housekeeping, not
        // news (delight 2026-07-15): the app understands your setup, so it
        // says "Main → Cold" instead of a one-sided "Sent … to Cold". Only
        // when more than one wallet is watched (labels are meaningful) and the
        // counterparty is itself watched. The amount leads so the row still
        // reads at a glance; "Moved" replaces the directional verb.
        let watched = WalletStore.shared.addresses
        let title: String
        // The directional facts, kept as data beside the sentence built from
        // them — so TransferStage reads fields, not words. nil on the "Moved"
        // arm: a self-transfer has no single direction. MovedStage (2026-07-21)
        // still earns a stage — it parses the "Moved … · From → To" title
        // directly, the same fallback grammar TransferStage uses for
        // pre-field transfers.
        var direction: String? = nil
        var amountText: String? = nil
        var counterpartyName: String? = nil
        var zkMoneyMove = false
        if watched.count > 1,
           let cp, let other = watched.first(where: { $0.address.lowercased() == cp }),
           let mine = watched.first(where: { $0.address.lowercased() == address.lowercased() }) {
            let otherLabel = other.label.isEmpty ? other.short : other.label
            let myLabel = mine.label.isEmpty ? mine.short : mine.label
            let from = received ? otherLabel : myLabel
            let to = received ? myLabel : otherLabel
            let head = amount.isEmpty ? "Moved \(asset)" : "Moved \(amount) \(asset)"
            title = "\(head) · \(from) → \(to)"
        } else if let op = WalletVerbs.operationVerb(
            operation: t["zerionOperation"] as? String, received: received,
            asset: asset, amount: amount,
            // Zerion's app name stands in where the table has no label.
            venueName: cp.flatMap({ names[$0] }) ?? (t["zerionApplication"] as? String)) {
            // Zerion already classified this transaction, so the verb is READ,
            // not inferred (2026-07-21) — "Claimed 12 CRV from Curve" where a
            // transfer read alone could only ever say "Received 12 CRV". Tried
            // before the shape rules below because a source that knows beats a
            // table that guesses.
            title = op.title
            counterpartyName = op.venueName
            direction = received ? "received" : "sent"
            amountText = amount.isEmpty ? asset : "\(amount) \(asset)"
        } else if let minted = WalletVerbs.voidVerb(
            received: received, counterparty: cp,
            category: (t["category"] as? String) ?? "",
            asset: t["asset"] as? String, amount: amount,
            tokenID: WalletVerbs.decimalTokenID(t["tokenId"] ?? t["erc721TokenId"])) {
            // Minted or burned — the other side is the void, which no table is
            // needed to recognise (2026-07-21). "Received CryptoPunks from
            // 0x0000…" was never the story; "Minted CryptoPunks #402" is. The
            // RAW asset is passed, not the chain-symbol-defaulted local: see
            // `voidVerb`. No AMOUNT field — a mint has no counterparty to rename
            // and no side to face, so it earns no TransferStage; every reader of
            // `transferDirection` that could print a figure also requires
            // `transferAmount`, which is what keeps the stamp below inert for
            // all of them.
            title = minted
            // THE SHAPE, STAMPED (2026-08-28). The field's own
            // contract calls it a raw string so that "an unknown future value
            // from a newer synced device degrades to the title-parse fallback"
            // — this is that clause used deliberately, and it is the only way
            // `WalletActionMark` can give a mint its own glyph without reading
            // the localized title. Every existing reader gates on
            // `"sent"`/`"received"` explicitly, so none of them sees these.
            direction = received ? WalletActionMark.minted : WalletActionMark.burned
        } else if let cp, names[cp] == ZkMoney.name, !amount.isEmpty {
            // zk.money (2026-10-11): a move into or out of a private wallet,
            // in the venue grammar `CounterpartyRetitle` already reads
            // ("Deposited … into", "Withdrew … from").
            // A deposit Send made to a tag names the person it paid:
            // the chain shows a one-time address and nothing else.
            if !received, let tag = ZkMoney.paidTag(at: cp) {
                title = "Sent \(amount) \(asset) to \(tag)"
                counterpartyName = tag
            } else {
                title = received ? "Withdrew \(amount) \(asset) from \(ZkMoney.name)"
                                 : "Deposited \(amount) \(asset) into \(ZkMoney.name)"
                counterpartyName = ZkMoney.name
            }
            zkMoneyMove = true
            direction = received ? "received" : "sent"
            amountText = "\(amount) \(asset)"
        } else if let cp, names[cp] == Tacit.name, !amount.isEmpty,
                  let verb = Tacit.verb(counterparty: cp, received: received) {
            // Tacit: into or out of a shielded pool, in the same
            // venue grammar. Keyed on the ADDRESS as well as the name, so a
            // router's leg stays "Sent … to Tacit" and a name the person gave
            // the address wins.
            title = Tacit.title(verb, amount: amount, asset: asset)
            counterpartyName = Tacit.name
            direction = received ? "received" : "sent"
            amountText = "\(amount) \(asset)"
        } else {
            let verb = received ? "Received" : "Sent"
            var t2 = amount.isEmpty ? "\(verb) \(asset)" : "\(verb) \(amount) \(asset)"
            // The counterparty, when it has a name (a watched wallet's label, a
            // known contract, or reverse ENS) — "Sent 0.5 ETH to Uniswap" is a
            // story where a bare receipt wasn't. Nameless stays plain: the
            // title never wears a raw hash.
            if let who = cp.flatMap({ names[$0] }) {
                t2 += received ? " from \(who)" : " to \(who)"
                counterpartyName = who
            }
            title = t2
            direction = received ? "received" : "sent"
            amountText = amount.isEmpty ? asset : "\(amount) \(asset)"
        }
        let when = IngestSupport.isoDate((t["metadata"] as? [String: Any])?["blockTimestamp"])
        let thing = Thing(
            kind: .transaction,
            title: title,
            content: chain.explorer + hash,
            source: "Wallet",
            capturedAt: when ?? .now,
            sourceRef: ref
        )
        thing.walletAddress = address
        // The void is not an address you can meet again, so it isn't one worth
        // offering to name — storing it would put a live "name this address"
        // disc on every mint for a counterparty that can never mean anything
        // (honesty rule: no dead controls).
        thing.counterpartyAddress = WalletVerbs.isVoid(cp) ? nil : cp
        // zk.money's dated note: what is public about the move, and the pool.
        if zkMoneyMove { thing.enrichedText = ZkMoney.note(portal: ZkMoney.lastPortalTotal) }
        // Tacit's: what is public about the move.
        if counterpartyName == Tacit.name { thing.enrichedText = Tacit.note }
        thing.transferDirection = direction
        thing.transferAmount = amountText
        thing.transferCounterparty = counterpartyName
        // Set on every arm, including the swap/self-move ones that carry no
        // direction — the value is a fact about the leg regardless of whether
        // a single direction could be named for it.
        thing.transferUSD = t["zerionValueUSD"] as? Double
        // What the read called the whole transaction, on a send that was not
        // a plain one: a trade whose other leg never landed, a
        // deposit, a call. Spending reads it; nothing draws it.
        if !received {
            SpendingSource.stampOperation(thing, t["zerionOperation"] as? String)
            // The gas it cost, on the sent leg, named for its network.
            SpendingSource.stampFee(thing, t["zerionFeeUSD"] as? Double, network: chain.displayName)
            // A round-up's buy, paid to a Relay deposit address this phone
            // asked for: kept, never spent.
            SpendingSource.stampRoundUp(thing, to: thing.counterpartyAddress, deposits: RoundUps.depositTargets())
        }
        return thing
    }

    /// Heals transfers already in the corpus from the same read that just
    /// landed the new ones (2026-08-02).
    ///
    /// Two facts, both of which a stored row can predate:
    ///
    /// - **`transferUSD`** — the field only exists since 2026-08-01, so every
    ///   transfer landed before it carries no price forever. That is what makes
    ///   the flow band decline on a corpus with any history ("only 7 of 40
    ///   moves are priced"), and it is a data gap rather than a quiet week.
    ///   Filling it from the read the wallet already performs costs nothing.
    /// - **The `"spam"` flag** — same reason `WalletSafety.healSpoofedSymbols`
    ///   exists: the ingest-time flag only ever sees NEW transfers.
    ///
    /// BOTH directions are healed for PRICE; the spam flag stays SENT-only,
    /// gated below rather than at the call site (2026-08-03). The two facts
    /// used to share the caller's `!received` filter, which silently made the
    /// price backfill outbound-only — so an established corpus kept its whole
    /// received side unpriced forever and the flow band never cleared its
    /// floor. Each fact is applied independently: a leg that gains a price is
    /// not thereby innocent, and a leg that gains a flag may still be worth
    /// something on a later read.
    /// Never UNFLAGS — a token can enter the held set long after the fiction
    /// landed (buying the real thing an impostor copied doesn't retire the
    /// impostor), so absence of evidence this pass is not evidence of absence.
    /// A flag comes off in one place, on a receipt: `unflagOwnSends`.
    @MainActor
    @discardableResult
    private static func healLandedTransfers(context: ModelContext, legs: [Leg],
                                            heldPriced: Set<String>?,
                                            sendSigned: [String: Bool],
                                            knownGood: [String: Set<String>]) -> Int {
        guard !legs.isEmpty else { return 0 }
        // Only the rows this pass read again, whole: every column below is
        // written. It fetched the wallet's entire history, on every refresh.
        let byRef = IngestSupport.things(context, source: "Wallet", among: legs.map(\.ref))
        var healed = 0
        // Relay's deposit addresses this phone paid a round-up to, once a pass.
        let roundUpDeposits = RoundUps.depositTargets()
        for leg in legs {
            guard let thing = byRef[leg.ref], thing.isLive else { continue }
            var touched = false
            if thing.transferUSD == nil, let usd = leg.pricedUSD {
                thing.transferUSD = usd
                touched = true
            }
            // The read's classification, for sends landed before it was kept.
            if !leg.received,
               SpendingSource.stampOperation(thing, leg.t["zerionOperation"] as? String) {
                touched = true
            }
            // The fee, for sends landed before the fee was kept.
            if !leg.received,
               SpendingSource.stampFee(thing, leg.t["zerionFeeUSD"] as? Double, network: leg.chain.displayName) {
                touched = true
            }
            // A round-up's buy that landed before its deposit address was
            // kept on this phone, or on another device.
            if !leg.received,
               SpendingSource.stampRoundUp(thing, to: thing.counterpartyAddress, deposits: roundUpDeposits) {
                touched = true
            }
            // THE VOID SHAPE, for rows landed before 2026-08-28.
            // A mint and a burn are the two events with no direction stamped
            // at all, so a row already in the store carries nothing that tells
            // them apart — and the one thing that would, the title, is the one
            // place a mark may not read. This fills it from the LEG, which is
            // the same evidence the landing arm used: the counterparty is the
            // void. Bounded by the read window like every other heal here, so
            // a mint older than that keeps the generic mark forever, which is
            // stated in `WalletActionMark`'s own header rather than papered
            // over. Never overwrites a stamped direction.
            if thing.transferDirection == nil,
               WalletVerbs.isVoid(counterparty(of: leg.t, received: leg.received)) {
                thing.transferDirection = leg.received ? WalletActionMark.minted
                                                       : WalletActionMark.burned
                touched = true
            }
            // Sent legs only — `isFakeOutboundTransfer` is a claim about
            // OUTBOUND fictions, and asking it about an inbound leg would be
            // asking a different question than the one it answers.
            let sentByWallet = sendSigned[sendKey(leg)]
            if !leg.received, !thing.hasSecurityFlag("spam"),
               WalletSafety.isFakeOutboundTransfer(contract: leg.contract,
                                                   category: leg.category,
                                                   held: heldPriced,
                                                   pricedUSD: leg.pricedUSD,
                                                   priceWasRead: leg.priceWasRead,
                                                   sentByWallet: sentByWallet) {
                thing.addSecurityFlag("spam")
                touched = true
            }
            // A look-alike's row, by the same receipt: flagged when the send
            // was not yours, and let go when it was.
            if !leg.received {
                let flagged = thing.hasSecurityFlag("poisoning")
                if !flagged, WalletSafety.isSentToLookalike(thing.counterpartyAddress,
                                                            knownGood: knownGood[leg.address.lowercased()] ?? [],
                                                            sentByWallet: sentByWallet) {
                    thing.addSecurityFlag("poisoning")
                    touched = true
                } else if flagged, sentByWallet == true {
                    thing.removeSecurityFlag("poisoning")
                    touched = true
                }
            }
            if touched { healed += 1 }
        }
        if healed > 0 { _ = context.saveHonestly() }
        return healed
    }

    /// One watched wallet's holdings — a label (name or short address) paired
    /// with its top-5-by-value cells ("ETH 34, USDC 12, …").
    struct HoldingsGroup {
        let label: String
        /// The watched wallet this group belongs to — nil for the combined
        /// "All wallets" group, which spans every address (2026-07-15, feeds
        /// the allocation bar which needs to key back to a wallet's face
        /// color without guessing from the label).
        var address: String? = nil
        let cells: [String]
        /// Total USD across every counted holding (the >= $1 set, not just
        /// the top-5 cells) and how many that is — the subline's fact.
        let totalUSD: Double
        let tokenCount: Int
        /// The counted positions summed by symbol (top few by value) — snapshotted
        /// into each value sample so the combined sheet can attribute a move to a
        /// token ("mostly ETH"). Empty when this group wasn't built for sampling.
        var topBySymbol: [String: Double] = [:]
        /// EVERY counted position summed by symbol — the unclipped twin of
        /// `topBySymbol` (2026-07-21). In memory only, never sampled: the
        /// combined read (`WalletPortfolio`) merges these across wallets, and a
        /// top-8 clip per wallet would under-count both the combined token
        /// count and any symbol a wallet holds just outside its own top 8.
        var bySymbolAll: [String: Double] = [:]
        /// symbol → "chain:address", the same route a cell's "@t:" marker
        /// carries — kept beside the amounts so the COMBINED treemap can rebuild
        /// its own cells (merged across wallets) without a second network read.
        var routeBySymbol: [String: String] = [:]
        /// symbol → contract key (`HiddenTokens.contractKey`) → USD: the
        /// contracts behind each symbol, so one can be hidden apart.
        /// On a last-known group, the last live read's (`WalletStore.places`):
        /// they say where a token is, its sample says how much.
        var partsBySymbol: [String: [String: Double]] = [:]
        /// symbol → contract key → how many TOKENS, keyed as
        /// `partsBySymbol`; a contract read without a count is absent. Empty
        /// on a last-known group, which keeps dollars only.
        var amountsBySymbol: [String: [String: Double]] = [:]
        /// Set only on a LAST-KNOWN group (an unreachable wallet showing its
        /// cached treemap): the moment it was sampled, so the subline can say
        /// "as of 2h ago" instead of claiming the number is current
        /// (2026-07-17). nil on a live group — the normal case.
        var stale: Date? = nil
        /// When the holdings behind a LIVE group were read: the window's own
        /// time on a hit (`HoldingsCache`), the moment of the fetch otherwise,
        /// nil on a last-known group. A figure served from the window is dated
        /// by this, never presented as now.
        var readAt: Date? = nil

        /// "$12.4K across 5 tokens" live, or "$12.4K · as of 2h ago" when the
        /// group is a stale last-known snapshot — compact, no cents theater.
        var subline: String { WalletIngest.subline(totalUSD: totalUSD, tokenCount: tokenCount, stale: stale) }
    }

    /// "$12.4K across 5 tokens" live, or "$12.4K · as of 2h ago" for a stale
    /// last-known reading — compact, no cents theater. ONE spelling for a
    /// wallet group and the combined portfolio: the room's holdings crown
    /// reads its number off this line (`GenTagMap.roomReading`).
    static func subline(totalUSD: Double, tokenCount: Int, stale: Date?) -> String {
        let amount: String
        if totalUSD >= 1_000_000 { amount = String(format: "$%.1fM", totalUSD / 1_000_000) }
        else if totalUSD >= 10_000 { amount = String(format: "$%.0fK", totalUSD / 1_000) }
        else if totalUSD >= 1_000 { amount = String(format: "$%.1fK", totalUSD / 1_000) }
        else { amount = String(format: "$%.0f", totalUSD) }
        if let stale {
            let mins = max(1, Int(Date.now.timeIntervalSince(stale) / 60))
            let ago: String
            if mins < 60 { ago = "\(mins)m ago" }
            else if mins < 60 * 24 { ago = "\(mins / 60)h ago" }
            else { ago = "\(mins / 1_440)d ago" }
            return String(localized: "\(amount) · as of \(ago)")
        }
        return String(localized: "\(amount) across \(tokenCount) token")
    }

    /// A treemap PER watched wallet, sized by USD value — the same TagMap
    /// idiom Home uses. Real, from Alchemy's Portfolio API (balances +
    /// metadata + prices in one call). Unpriced spam tokens have no price and
    /// drop out; the top 5 per wallet are shown. Separate, not combined
    /// (ruling 2026-07-09): two watched addresses are usually two different
    /// purposes (main vs. cold, personal vs. a DAO) and summing them into one
    /// total hid which wallet actually held what.
    /// Whether a wallet group's address is the one the feed is scoped to —
    /// hex compares case-insensitively (EIP-55 case is a checksum, not
    /// identity), base58 exactly (Solana case IS identity). Mirrors the
    /// asymmetry `WalletStore.dedupeKey` and the switcher's `sameAddress` use.
    private static func scopeMatch(_ groupAddress: String?, _ scope: String) -> Bool {
        guard let groupAddress else { return false }
        return ENS.isHexAddress(scope)
            ? groupAddress.lowercased() == scope.lowercased()
            : groupAddress == scope
    }

    /// The holdings treemap document AND the portfolio behind it — one read,
    /// both answers (2026-07-21). The doc is what the Wallet feed paints; the
    /// portfolio is what its balance headline, concentration line, and
    /// held-in breakdown all speak from, so no surface on that screen can
    /// disagree with the map above it.
    ///
    /// Two shapes, by scope:
    ///
    /// - **Unscoped, more than one wallet** → ONE combined map. The room whose
    ///   whole identity is "everything together" now answers what the
    ///   portfolio is MADE of, not what each wallet separately holds. (Ruling
    ///   2026-07-21, revising 2026-07-09's "separate, not combined":
    ///   that ruling protected "which wallet holds what" at a time when the
    ///   feed had no other way to ask — the wallet switcher, is that
    ///   way now, one chip tap per wallet, and the held-in breakdown carries
    ///   the same fact down to the position.)
    /// - **Scoped, or a single wallet** → that wallet's own map, unchanged.
    /// How old a window hit must be before the crown stamps it "as of":
    /// `AccountPageShape.ago` says "just now" under a minute.
    static let windowStampAfter: TimeInterval = 60

    @MainActor
    static func portfolioRead(scopeTo address: String? = nil) async -> (doc: [String], portfolio: WalletPortfolio)? {
        await portfolioReading(scopeTo: address).read
    }

    /// The same read, and whether a nil one is a read that FAILED: a wallet
    /// went unreached and nothing remembered stood in. The Wallet room keeps
    /// the map it already drew over such a nil, rather than "Nothing held"
    /// over money it showed a minute ago; a reached, empty nil clears it.
    @MainActor
    static func portfolioReading(scopeTo address: String? = nil, only: [String]? = nil,
                                 excluding: [String]? = nil) async
        -> (read: (doc: [String], portfolio: WalletPortfolio)?, failed: Bool, readAt: Date?) {
        // Following reads every wallet you follow and nothing
        // that is not a wallet: no exchange, cash or Privy app.
        let combined = address == nil && only == nil
        // **THE DEMO READS NOTHING, SO IT BUILDS ITS OWN**. Without
        // this the Holdings scope is absent from the demo entirely — the room's
        // most distinctive drawing, missing from the thing that exists to show
        // people what the app does. Derived from the demo's OWN seeded value
        // samples, so the map can never disagree with the crown; see
        // `WalletPortfolio.demoFixture`.
        if DemoMode.isActive {
            var privy: [(symbol: String, usd: Double, holderID: String, label: String)] = []
            if combined {
                privy = await MainActor.run { PrivyHomeStore.shared.walletHoldings }
                    .map { (symbol: $0.symbol, usd: $0.usd,
                            holderID: WalletPortfolio.privyHolderPrefix + $0.appID, label: $0.app) }
            }
            // **THE DEMO'S PRIVATE AND LENT MONEY COUNT, AS THEY DO LIVE**
            // (user, 2026-11-21: "the balances should add up"): Home's
            // balance is Accounts, Public and Private, so the demo's total
            // takes the places Home lists, exactly as the live read's venues.
            if combined {
                let privately = await PrivateMoneyStore.shared.walletHolding()
                    + (await RailgunHoldings.shared.walletHolding())
                    + (await AztecAccountStore.shared.walletHolding())
                let lentAccount: String? = AaveLend.on ? YourAccountDemo.shownAddress : nil
                privy += privately + (await Self.lentIfAsked(lentAccount)).venues
            }
            let account = await MainActor.run { WalletPortfolio.demoAccountHeld(scopeTo: address, only: only) }
            let portfolio = WalletPortfolio.demoFixture(scopeTo: address, only: only, privy: privy, account: account,
                                                        excluding: excluding)
            guard !portfolio.isEmpty else { return (read: nil, failed: false, readAt: nil) }
            // Cut by section, as the live read is.
            return (read: (doc: holdingsDoc(portfolio, appsApart: combined), portfolio: portfolio), failed: false, readAt: nil)
        }
        let perfStart = WalletPerf.counts()
        let perfT0 = Date()
        // **THE EXTRAS START WITH THE HOLDINGS (docs/specs/wallet-perf-spec.md A2).**
        // None of them reads another, or the holdings: each was awaited in a
        // row after the holdings returned, so the total waited for their sum.
        // Started here, it waits for the slowest. The number is still drawn
        // once, whole; each is used below exactly where it was before.
        let yours = address.map(YourAccountDemo.isYours) ?? false
        let privatelyOn = combined || yours
        let lentAccount: String? = privatelyOn && AaveLend.on ? YourAccountDemo.shownAddress : nil
        // Each extra timed on its own (`walletPerf| extra`): on the owner's
        // phone the extras took 103 s against the holdings' 0.27 s
        // (2026-12-09), and the sum said nothing about which.
        let extrasBegan = Date()
        async let exchangeRead = WalletPerf.extra("exchanges", since: extrasBegan) { combined ? await ExchangeBridge.pricedBalances() : [] }
        async let cashRead = WalletPerf.extra("cash", since: extrasBegan) { await Self.cashIfCombined(combined) }
        async let pooledRead = WalletPerf.extra("privacyPools", since: extrasBegan) {
            privatelyOn ? await Self.privateWithin(
                { await PrivateMoneyStore.shared.walletHolding() },
                standing: { (PrivateMoneyStore.shared.storedHolding(), PrivateMoneyStore.shared.pricedAt) }) : (venues: [], asOf: nil)
        }
        async let railgunRead = WalletPerf.extra("railgun", since: extrasBegan) {
            privatelyOn ? await Self.privateWithin(
                { await RailgunHoldings.shared.walletHolding() },
                standing: { (RailgunHoldings.shared.storedHolding(), RailgunHoldings.shared.shownReadAt) }) : (venues: [], asOf: nil)
        }
        async let aztecRead = WalletPerf.extra("aztec", since: extrasBegan) {
            privatelyOn ? await Self.privateWithin(
                { await AztecAccountStore.shared.walletHolding() },
                standing: { (AztecAccountStore.shared.storedHolding(), AztecAccountStore.shared.shownReadAt) }) : (venues: [], asOf: nil)
        }
        async let lentRead = WalletPerf.extra("lent", since: extrasBegan) { await Self.lentIfAsked(lentAccount) }
        let read = await holdingsByWallet()
        let perfHoldings = Date()
        var groups = read.groups
        // **A WALLET WE COULDN'T REACH STANDS ON ITS LAST READING, NOT ON
        // NOTHING.** A pass where the chains answered nothing left
        // this room with no number of its own at all, and a later change took
        // the one contributor that kept showing regardless — Privy's stored app
        // wallet figures — out of it, so there is nothing left to paper over a
        // failed read. The recorded value samples already carry each wallet's
        // last reading, `lastKnownHoldingsByWallet` already stamps them and
        // already refuses anything older than three days, and the Today brief
        // has stood on it since 2026-07-22 — the room that exists to state
        // this money was the one surface that didn't.
        //
        // UNREACHED, never merely empty: a wallet that answered and holds
        // nothing shows nothing, which is the truth. And only when the live
        // read produced NO group at all — one wallet answering is a real
        // portfolio, and mixing a live wallet with another's remembered
        // figures would date a number nothing on screen could date.
        var standsOnLast = false
        if groups.isEmpty, read.unreached > 0 { groups = lastKnownHoldingsByWallet(); standsOnLast = true }
        // The Wallet feed can scope to one watched wallet — filter
        // the groups AFTER the fetch, never before, so every wallet's value
        // history still samples (holdingsByWallet's recordSample side effect)
        // regardless of what the feed is currently showing.
        if let address { groups = groups.filter { scopeMatch($0.address, address) } }
        if let only { groups = groups.filter { g in only.contains { scopeMatch(g.address, $0) } } }
        // All is your money: a wallet you follow is never in it.
        if let excluding { groups = groups.filter { g in !excluding.contains { scopeMatch(g.address, $0) } } }
        // Stamped from the groups that SURVIVED the scope, so a scoped page
        // never wears another wallet's date (nil on a live read — the normal
        // case — because a live group carries no `stale`).
        var asOf = groups.compactMap(\.stale).min()
        // **A WINDOWED FIGURE IS DATED.** The holdings window
        // serves a read up to ten minutes old, and until now it was drawn
        // exactly like a live one. The oldest window hit among the groups
        // dates the number, once it is old enough for the stamp to say
        // something ("just now" says nothing under a minute). `readAt` is
        // what the Wallet remembers the reading AS (`WalletLastReading`):
        // the data's own time, nil when the groups stand on last-known
        // samples, which are never remembered.
        let windowAt = groups.compactMap(\.readAt).min()
        let readAt: Date? = standsOnLast ? nil : (windowAt ?? Date())
        if asOf == nil, let windowAt, Date().timeIntervalSince(windowAt) >= Self.windowStampAfter {
            asOf = windowAt
        }
        // Connected exchanges merge into the COMBINED read only. A
        // feed scoped to one wallet is answering "what does THIS address hold",
        // and folding a Kraken balance into that would make the scope a lie.
        let exchange = await exchangeRead
        // Cash at a bank — Wise and Apple Wallet's asset accounts — joins the
        // COMBINED read, as the exchanges do (user: "top number
        // should include cash and exchange balances").
        let (cash, unpricedCash) = await cashRead
        // **PRIVY IS IN THIS NUMBER AGAIN, AND NEVER ALONE (user:
        // "you need to include privy with wallet"; reverses an earlier cut).** That cut took
        // it out because it was the one STORED reading beside live ones, and a
        // pass that reached no chain drew a crown made of nothing but app
        // wallets ("it's showing my zora balance but not my wallets"). So it
        // counts only beside some other contributor: with none, there is no
        // portfolio, exactly as before.
        var privy: [(symbol: String, usd: Double, holderID: String, label: String)] = []
        if combined {
            privy = await MainActor.run { PrivyHomeStore.shared.walletHoldings }
                .map { (symbol: $0.symbol, usd: $0.usd,
                        holderID: WalletPortfolio.privyHolderPrefix + $0.appID, label: $0.app) }
        }
        // Any one source alone is a real portfolio — someone whose crypto is
        // all on an exchange still has one, and returning nil would paint the
        // empty state over a balance we successfully read. Privy is the one
        // that may not stand alone.
        // Private money: your own, approved, on a network whose
        // coins have value; one block, never folded into the token it is. It
        // may stand alone only where no wallet went unread. It is your Casberi
        // account's, so Yours counts it as All does (user:
        // "shouldn't my private balance number be part of my Yours?").
        // Your Aztec account counts the same way, its own block.
        // Railgun's tokens join Privacy Pools' in the one Private block:
        // the same symbol, summed.
        let privateParts = privatelyOn ? [await pooledRead, await railgunRead, await aztecRead] : []
        let privately = privateParts.flatMap(\.venues)
        let privateAsOf = privateParts.compactMap(\.asOf).min()
        // What your account has lent on Aave, Round-ups included:
        // counted where Private is, the same way, so Tokens, Lent and Private
        // add up to this number. Zerion leaves the aTokens out and
        // `collectCandidates` drops them from Alchemy's read: never twice.
        // A missed Aave read stands on Lent's last reading, and dates the
        // number: a dated number may be shown, never as current.
        let (lent, lentAsOf) = await lentRead
        WalletPerf.current(ms: Date().timeIntervalSince(perfT0) * 1000,
                           holdingsMs: perfHoldings.timeIntervalSince(perfT0) * 1000,
                           extrasMs: Date().timeIntervalSince(perfHoldings) * 1000,
                           combined: combined, counts: WalletPerf.since(perfStart))
        guard !groups.isEmpty || !exchange.isEmpty || !cash.isEmpty || ((!privately.isEmpty || !lent.isEmpty) && read.unreached == 0) else { return (read: nil, failed: read.unreached > 0, readAt: nil) }
        var portfolio = WalletPortfolio.from(groups: groups, exchange: exchange,
                                             venues: cash + privy + privately + lent,
                                             asOf: asOf)
        portfolio.unpricedCash = unpricedCash
        if let lentAsOf { portfolio.asOf = min(portfolio.asOf ?? lentAsOf, lentAsOf) }
        if let privateAsOf { portfolio.asOf = min(portfolio.asOf ?? privateAsOf, privateAsOf) }
        // What the total leaves out. Combined read only, as the
        // cash and Privy themselves are.
        if combined {
            portfolio.owed = WalletCash.owed()
        }

        // More than one PLACE, not more than one wallet — a single wallet plus
        // a connected exchange is exactly the case this feature exists for.
        // `groups.isEmpty` also routes here even with only one other source
        // (exchange-only, say): the per-wallet branch below
        // builds its doc by indexing INTO `groups`, so with none to index a
        // portfolio that's real (exchange balances) would otherwise
        // fall through to an empty, broken `root = Stack([])` document.
        // Yours with private money is two places too.
        if address == nil || !privately.isEmpty || !lent.isEmpty, groups.count + (exchange.isEmpty ? 0 : 1) + (cash.isEmpty ? 0 : 1)
            + (privy.isEmpty ? 0 : 1) + (privately.isEmpty ? 0 : 1) + (lent.isEmpty ? 0 : 1) > 1 || groups.isEmpty, !portfolio.isEmpty {
            // NO TITLE AND NO SUBLINE (2026-08-22) — the map draws
            // bare, and both empties are load-bearing rather than tidying.
            //
            // The title was "What you hold", chosen on 2026-07-21 over
            // "Across your wallets" because the balance headline above already
            // owned that phrase. The group headers then landed a 22pt
            // "What you hold" directly above this card, so the fix became the
            // bug: the room's biggest drawing introduced itself with the same
            // three words that sat one line above it, VERBATIM. The same repeat again,
            // one rung up.
            //
            // The subline was "$19.9K across 13 tokens in 3 wallets", and
            // every clause of it is already on screen: the money IS the crown
            // number two cards up (same read, same source), and the wallet
            // count IS the row of face chips immediately under that number.
            // Only "13 tokens" was new, and it moves to the allocation door,
            // which is where a count belongs — on the control that opens all
            // of them.
            //
            // Deleting them also squares the card up for free: `GenTagMap`
            // pads itself `.horizontal s4` AND pads its title/subline
            // `.leading s4`, so those two lines sat at 36pt while the cells,
            // the tail and the door all sit at 18pt. They were the only two
            // things in the card off the gutter.
            //
            // Safe as an empty string, not merely tolerated: `GenTagMap` gates
            // BOTH on `.isEmpty` already, so nothing renders and nothing needs
            // a renderer change. And this composer is feed-only — Home and the
            // Today brief build their own `TagMap` documents, where the title
            // is the only label there is and must stay.
            // The line carries the total the room's crown reads —
            // it was "" and the true-area treemap never drew for the
            // combined portfolio; `GenTagMap` hides it where the crown draws.
            return (read: (doc: holdingsDoc(portfolio, appsApart: combined), portfolio: portfolio), failed: false, readAt: readAt)
        }

        let ids = groups.indices.map { "w\($0)" }
        var doc = ["root = Stack([\(ids.joined(separator: ", "))])"]
        for (i, g) in groups.enumerated() {
            doc.append("w\(i) = TagMap(\(q(g.label)), \(q(g.subline)), [\(g.cells.joined(separator: ", "))], \(q("token")))")
        }
        return (read: (doc: doc, portfolio: portfolio), failed: false, readAt: readAt)
    }

    /// Cash at a bank, for the combined read only (`portfolioReading`).
    private static func cashIfCombined(_ combined: Bool) async
        -> (priced: [(symbol: String, usd: Double, holderID: String, label: String)], unpriced: [String]) {
        guard combined else { return ([], []) }
        let read = await WalletCash.priced()
        return (read.0, read.1)
    }

    /// What your account has lent on Aave, when the read asks for it.
    /// **THE PRIVATE PLACES WAIT LIKE LENT (2026-12-10).** Privacy Pools,
    /// Railgun and Aztec took 5–10 s of the phone's total, behind a cold price
    /// read and Railgun's engine start. Past `LendMove.totalWait` the total
    /// stands on each place's last reading (`standing`, nothing asked),
    /// dated once it is older than the window stamp, and the read
    /// finishes behind it for the next pass. Never cancelled.
    private static func privateWithin(
        _ read: @escaping @MainActor () async -> [(symbol: String, usd: Double, holderID: String, label: String)],
        standing: @escaping @MainActor () -> ([(symbol: String, usd: Double, holderID: String, label: String)], Date?)
    ) async -> (venues: [(symbol: String, usd: Double, holderID: String, label: String)], asOf: Date?) {
        let reading = Task { @MainActor in await read() }
        if await LendMove.within(seconds: LendMove.totalWait, Task { _ = await reading.value }) {
            return (await reading.value, nil)
        }
        let (venues, at) = await MainActor.run { standing() }
        let asOf = at.flatMap { Date().timeIntervalSince($0) >= windowStampAfter ? $0 : nil }
        if WalletPerf.logs { NSLog("[Casberi] walletPerf| private stands on its last reading") }
        return (venues, asOf)
    }

    private static func lentIfAsked(_ account: String?) async
        -> (venues: [(symbol: String, usd: Double, holderID: String, label: String)], asOf: Date?) {
        guard let account else { return ([], nil) }
        return await LendMove.holdings.walletHolding(account: account)
    }

    /// One map over a whole portfolio — the combined read's, and an app's
    /// slice of it when the menu picks one.
    /// The Holdings box: cut by section, `appsApart` on All,
    /// where Apps stands beside Tokens. Its count is the Tokens section's.
    static func holdingsDoc(_ portfolio: WalletPortfolio, appsApart: Bool) -> [String] {
        let line = subline(totalUSD: portfolio.totalUSD,
                           tokenCount: portfolio.tokensOnly(appsApart: appsApart).tokenCount,
                           stale: portfolio.asOf)
        return ["root = TagMap(\(q("")), \(q(line)), [\(portfolio.sectionCells(appsApart: appsApart).joined(separator: ", "))], \(q("token")))"]
    }

    private static func q(_ s: String) -> String {
        "\"\(s.replacingOccurrences(of: "\"", with: "'"))\""
    }

    /// The top 8 positions by USD from a by-symbol map — the snapshot each value
    /// sample stores (bounded so the persisted history stays small), enough for
    /// the combined sheet's "what moved" without carrying a whale's whole book.
    private static func topBySymbol(_ bySymbol: [String: Double]) -> [String: Double] {
        Dictionary(uniqueKeysWithValues:
            bySymbol.sorted { $0.value > $1.value }.prefix(8).map { ($0.key, $0.value) })
    }

    /// The LAST-KNOWN holdings per watched wallet, rebuilt from the recorded
    /// value samples (2026-07-22) — the fallback a caller shows when the live
    /// `topHoldingsByWallet()` read comes back empty (offline / rate-limited)
    /// but the wallet has synced at least once before. Each group is stamped
    /// `stale` with the sample's own time, so a caller can mark it "as of Xh
    /// ago" and never claim a cached number is current. The cells carry
    /// no tap routes — a sample stores only symbol→USD, not per-token
    /// addresses — so a stale cell shows its magnitude but doesn't open a
    /// chart; that's the honest limit of last-known data. Empty when no wallet
    /// has a snapshot yet (a brand-new watch before its first sync).
    @MainActor
    static func lastKnownHoldingsByWallet() -> [HoldingsGroup] {
        // A last-known read older than this stops standing in — a wallet that
        // hasn't priced in days is either abandoned or genuinely emptied (a
        // sold-out wallet records no new sample, so its last one just ages),
        // and a weeks-old treemap is worse than an absent one even marked "as
        // of". A normally-used wallet re-samples every few hours, so a
        // transient failure always has a fresh snapshot to fall back to.
        let floor = Date.now.addingTimeInterval(-3 * 86_400)
        return WalletStore.shared.addresses.compactMap { entry in
            let samples = WalletStore.shared.valueSamples(forAddress: entry.address)
            guard let sample = samples.last(where: { !($0.holdings?.isEmpty ?? true) }),
                  sample.at >= floor,
                  let bySymbol = sample.holdings, sample.usd > 0 else { return nil }
            return HoldingsGroup(label: entry.label.isEmpty ? entry.short : entry.label,
                                 address: entry.address,
                                 cells: treemapCells(bySymbol: bySymbol, routes: [:]),
                                 // The recorded FULL total (the snapshot is just
                                 // the top positions, so its sum under-reports).
                                 totalUSD: sample.usd,
                                 tokenCount: bySymbol.count,
                                 topBySymbol: topBySymbol(bySymbol),
                                 bySymbolAll: bySymbol,
                                 routeBySymbol: [:],
                                 partsBySymbol: WalletStore.shared.places(forAddress: entry.address),
                                 stale: sample.at)
        }
    }

    /// Builds a single-group treemap document (label + subline + cells) — the
    /// `q`-escaped form the combined "bundle" view paints. Kept here so the
    /// escaping matches `portfolioRead`'s and callers don't rebuild the string.
    static func groupDocument(_ g: HoldingsGroup) -> [String] {
        ["root = TagMap(\(q(g.label)), \(q(g.subline)), [\(g.cells.joined(separator: ", "))], \(q("token")))"]
    }

    /// Every watched wallet's holdings, one group per address — for a caller
    /// composing its own document rather than rendering the Wallet screen's
    /// standalone one. A wallet with nothing priced simply doesn't contribute
    /// a group (correct-but-empty, not a failure) — order follows watch
    /// order, the first address leads. The `pinnedOnly` restriction retired
    /// with the Home board (2026-07-20) — every watched wallet shows now,
    /// which is what the Wallet screen and Feed chip already did.
    @MainActor
    static func topHoldingsByWallet() async -> [HoldingsGroup] {
        await holdingsByWallet().groups
    }

    /// The same read, plus HOW MANY watched wallets could not be reached at
    /// all. `topHoldingsByWallet` collapses "reached, holds
    /// nothing" and "couldn't reach the chain" into the same absent group,
    /// which is right for a caller that only wants to draw what it has — and
    /// wrong for the one caller that has to decide whether a blank room means
    /// "you hold nothing" or "we couldn't look". `portfolioRead` is that
    /// caller; see the last-known fallback there.
    @MainActor
    static func holdingsByWallet() async -> (groups: [HoldingsGroup], unreached: Int) {
        let watched = WalletStore.shared.addresses
        guard !watched.isEmpty else { return ([], 0) }
        // Concurrent, not sequential — three watched wallets waiting on three
        // requests in a row is the difference between a couple seconds and
        // most of an app launch (2026-07-09: separating wallets must not
        // make the pinned module noticeably slower to appear than the old
        // single combined request was).
        let outcomes = await withTaskGroup(of: (Int, WalletHoldingsOutcome).self) { group in
            for (i, entry) in watched.enumerated() {
                group.addTask {
                    let outcome = await walletGroupOutcome(entry)
                    return (i, outcome)
                }
            }
            var collected: [(Int, WalletHoldingsOutcome)] = []
            for await result in group { collected.append(result) }
            return collected
        }
        var results: [(Int, HoldingsGroup?)] = []
        for (i, outcome) in outcomes {
            if case let .group(g) = outcome { results.append((i, g)) }
            else { results.append((i, nil)) }   // unreachable OR reached-but-empty
        }
        var unreached = 0
        for (_, outcome) in outcomes {
            if case .unreachable = outcome { unreached += 1 }
        }
        // Every real fetch feeds the wallet's value history (2026-07-14) —
        // forward-only, throttled inside recordSample, never back-filled.
        for (i, g) in results { if let g {
            WalletStore.shared.recordSample(address: watched[i].address, totalUSD: g.totalUSD,
                                            holdings: g.topBySymbol)
            WalletStore.shared.keepPlaces(g.partsBySymbol, forAddress: watched[i].address)
        } }
        let groups = results.sorted { $0.0 < $1.0 }.compactMap(\.1)
        return (groups, unreached)
    }

    /// One watched wallet's holdings outcome — the three states Home has to
    /// tell apart (2026-07-17). `topHoldingsByWallet` collapses `.empty` and
    /// `.unreachable` into "no group"; the pinned path below keeps them
    /// distinct so an unreachable wallet holds its last-known card (or an honest
    /// error) instead of silently vanishing.
    private enum WalletHoldingsOutcome {
        case group(HoldingsGroup)   // reached the chain, and it holds priced tokens
        case empty                  // reached the chain, nothing priced (correct-and-empty)
        case unreachable            // couldn't reach the chain (offline / rate-limited / unresolved)
    }

    /// WBTC's Ethereum contract, reused as BTC's own treemap chart route
    /// (2026-07-27) — Bitcoin has no "token" of its own for `TokenChart` to
    /// open, but WBTC is a 1:1-custodied wrapper of the same asset, and its
    /// Dexscreener pool tracks BTC's price closely enough that tapping the
    /// cell opens a real, relevant chart rather than nothing. Same reasoning
    /// `wrappedNativeContract` already uses for ETH/MATIC/SOL's own cells.
    private static let bitcoinChartRoute = "ethereum:0x2260fac5e5542a773aa44fbcfedf7c193bc2c599"

    /// **READ ON THE SAVED RESOLUTION, CHECK IT BESIDE (2026-12-10).** A
    /// named wallet re-resolved its name over Tor before every holdings read.
    /// The name's last address is read at once and the name is asked again
    /// beside it; if it now names another address, that read is dropped and
    /// the wallet is read again at the new one (`resolutionMoved`).
    private static func walletGroupOutcome(_ entry: WalletStore.WatchedAddress) async -> WalletHoldingsOutcome {
        // The demo reaches nothing, a name's resolution included (see below).
        if DemoMode.isActive { return .empty }
        guard let saved = await savedAddresses([entry.address])?.first else {
            guard let address = await resolvedAddresses([entry.address]).first else { return .unreachable }
            return await walletGroupOutcome(entry, address: address)
        }
        async let moved = resolutionMoved([entry.address], saved: [saved])
        let outcome = await walletGroupOutcome(entry, address: saved)
        if let now = await moved?.first {
            if WalletPerf.logs { NSLog("[Casberi] walletPerf| resolution moved %@", AddressTail.short(now)) }
            return await walletGroupOutcome(entry, address: now)
        }
        return outcome
    }

    private static func walletGroupOutcome(_ entry: WalletStore.WatchedAddress, address: String) async -> WalletHoldingsOutcome {
        // THE DEMO REACHES NOTHING, on the branch the funnel gate cannot see
        // (2026-08-22). `holdings(addresses:)` below gates the EVM path at
        // `fetchHeldTokens`, the funnel BOTH providers pass through — and
        // Bitcoin rides none of it, so a watched BTC address sent
        // `BitcoinBridge.balanceUSD` straight out to `coins.llama.fi` for the
        // price, once per feed mount, while the demo was active. Measured by
        // `verify.sh`'s reach walk, not reasoned: it named one host, and only
        // one, because every other read on this path was already gated.
        //
        // Same shape as the Zerion→Alchemy lesson that put the first gate at
        // the funnel rather than at one provider — a gate that closes one
        // branch just moves the request to its sibling.
        //
        // `.empty` (reached, holding nothing) and never `.unreachable`: the
        // latter paints "couldn't reach the chain" over a room whose balances
        // come from the demo's own seeded samples and are perfectly fine —
        // the reasoning `holdings(addresses:)`' own gate states.
        if DemoMode.isActive { return .empty }

        // Bitcoin rides none of the Portfolio/Zerion machinery below — its
        // own read, folded in here so the per-wallet card (and, through
        // `topHoldingsByWallet`, the combined "What you hold" merge) counts
        // it exactly like every other family's holding.
        if BitcoinAddress.isWatchable(address) {
            guard let usd = await BitcoinBridge.balanceUSD(addresses: [address]) else { return .unreachable }
            guard usd >= holdingFloor else { return .empty }
            let bySymbol = ["BTC": usd]
            let routes = ["BTC": bitcoinChartRoute]
            return .group(HoldingsGroup(label: entry.label.isEmpty ? entry.short : entry.label,
                                        address: entry.address,
                                        cells: treemapCells(bySymbol: bySymbol, routes: routes),
                                        totalUSD: usd, tokenCount: 1,
                                        topBySymbol: bySymbol, bySymbolAll: bySymbol,
                                        routeBySymbol: routes))
        }
        // A wallet with every chain switched off has nothing to ask — that's a
        // deliberate empty, not a chain we failed to reach. Classify it .empty
        // so Home shows no card rather than crying "couldn't reach the chain"
        // over a config the user chose (review 2026-07-17). Mirrors
        // fetchHeldTokens' own `routed.isEmpty` guard, which returns the same
        // nil this would otherwise read as unreachable.
        guard !networks(for: address).isEmpty else { return .empty }
        let h = await holdings(addresses: [address])
        guard h.reached else { return .unreachable }
        guard let g = h.group else { return .empty }
        return .group(HoldingsGroup(label: entry.label.isEmpty ? entry.short : entry.label,
                                    address: entry.address,
                                    cells: g.cells, totalUSD: g.total,
                                    tokenCount: g.count,
                                    topBySymbol: topBySymbol(g.bySymbol),
                                    bySymbolAll: g.bySymbol,
                                    routeBySymbol: g.routes,
                                    partsBySymbol: g.parts,
                                    amountsBySymbol: g.amounts,
                                    readAt: g.at))
    }

    /// One address that is NOT on the watch list, read for what it holds
    /// (a Privy app's wallet). The same funnel, cache, floor and
    /// spam rules as a watched wallet — and deliberately none of a watched
    /// wallet's side effects: no value sample, no book entry, and it never
    /// counts against the watch cap. nil = the chain could not be reached, which
    /// a caller must not store as "empty".
    static func unwatchedHoldings(address: String) async
        -> (totalUSD: Double, bySymbol: [String: Double])? {
        // nil, never "reached, empty": a caller STORES what this returns, and
        // the demo's zeros were saved as real reads and held for a week (
        // found on the simulator the demo had been entered on).
        guard !DemoMode.isActive else { return nil }
        guard !networks(for: address).isEmpty else { return (0, [:]) }
        // The same candidates, prices and backstop as a watched wallet — and a
        // CENT floor, unconditionally (measured). An app wallet holds
        // pocket change by design: Privy Home read $1.37, $1.00 and $0.96 for
        // the user's three funded apps, and the $1.99 line zeroed every one, so
        // the room said $0.00 over money the person could see. The spam defence
        // that line stood in for is already upstream: Zerion's
        // `filter[trash]=only_non_trash`, and `holdingCeiling` below.
        //
        // A later change carried that same reasoning to the WATCHED read, where the floor
        // is now the answering arm's (a cent on Zerion, $1.99 on Alchemy, which
        // has no trash filter). This path stays a flat cent because an app
        // wallet's whole point is small change and its addresses come from
        // Privy, not from a stranger's airdrop.
        // Uncached: the Privy seat's own six-hour/weekly budget is the bound.
        let (candidates, reached) = await heldCandidates(addresses: [address])
        guard reached else { return nil }
        let priced = await backstopPrices(await priceSPL(candidates))
        var bySymbol: [String: Double] = [:]
        for c in priced {
            guard let price = c.price, price > 0 else { continue }
            let usd = c.amount * price
            guard usd.isFinite, usd >= unwatchedFloor, usd < holdingCeiling else { continue }
            bySymbol[c.symbol, default: 0] += usd
        }
        return (bySymbol.values.reduce(0, +), bySymbol)
    }

    /// A cent: the floor for a wallet nobody watches (see `unwatchedHoldings`).
    static let unwatchedFloor: Double = 0.01

    /// The top-5-by-value cells for one or more hex addresses, combined —
    /// builds on `fetchHeldTokens` (the shared read), so the treemap and the
    /// activity spam filter agree on what "held" means. `bySymbol` (every
    /// counted position summed by symbol) rides out too, for the combined
    /// sheet's per-token attribution (2026-07-15).
    /// `reached` distinguishes "couldn't reach the chain" (nil group) from
    /// "reached, but nothing priced" (also nil group) — the two collapse to the
    /// same empty treemap, but only the first should surface an error or hold a
    /// last-known card; the second is correct-and-empty (2026-07-17).
    private static func holdings(addresses: [String])
        async -> (reached: Bool, group: (cells: [String], total: Double, count: Int,
                                         bySymbol: [String: Double], routes: [String: String],
                                         parts: [String: [String: Double]],
                                         amounts: [String: [String: Double]], at: Date)?) {
        // THE DEMO REACHES NOTHING, at the FUNNEL (2026-08-12). Gating
        // `ZerionAPI` alone was not enough and the measurement said so: this
        // path falls back to Alchemy the moment Zerion is unreached, so the
        // first gate simply moved the request from `api.zerion.io` to
        // `api.g.alchemy.com`. Both providers pass through
        // `fetchHeldTokens`, so this is the one place that closes it.
        //
        // `(reached: true, group: nil)` — reached, holding nothing — rather
        // than `(false, nil)`: the false form is `.unreachable`, which paints
        // "couldn't reach the chain" over a room whose balances come from the
        // demo's own seeded samples and are perfectly fine.
        if DemoMode.isActive { return (true, nil) }
        guard let dated = await fetchHeldTokensDated(addresses: addresses) else { return (false, nil) }
        let tokens = dated.tokens
        var bySymbol: [String: Double] = [:]
        // Each symbol's biggest single position also remembers WHERE it is
        // (chain slug + token address) so its treemap cell can open the same
        // chart a watched token gets (2026-07-14). Native coins have no token
        // address of their own — routed via that chain's wrapped-native
        // contract instead (2026-07-21), which carries the same USD price and
        // *does* have a real Dexscreener pool; before this, a native cell fell
        // back to the Wallet screen, which stopped making sense once that
        // screen's own holdings/treemap moved to the Feed (2026-07-20) —
        // tapping ETH landed on wallet management, not anything about ETH.
        var routeBySymbol: [String: (usd: Double, route: String)] = [:]
        // Each symbol's contracts apart: a spam token wearing a
        // real symbol sums into the real one's row, so a hide must be able
        // to take the one contract and leave the rest.
        var parts: [String: [String: Double]] = [:]
        // How many tokens each contract holds, beside its
        // dollars. A contract any read of which came without a count has
        // none: a partial count presented as the whole is a false number.
        var amounts: [String: [String: Double]] = [:]
        var uncounted: Set<String> = []
        for token in tokens {
            bySymbol[token.symbol, default: 0] += token.usd
            let partKey = HiddenTokens.contractKey(network: token.network, contract: token.contract)
            parts[token.symbol, default: [:]][partKey, default: 0] += token.usd
            if let amount = token.amount, amount.isFinite, amount >= 0 {
                amounts[token.symbol, default: [:]][partKey, default: 0] += amount
            } else {
                uncounted.insert(token.symbol + "|" + partKey)
            }
            guard token.usd > (routeBySymbol[token.symbol]?.usd ?? 0),
                  let slug = chainSlug[token.network] else { continue }
            if let contract = token.contract {
                routeBySymbol[token.symbol] = (token.usd, "\(slug):\(contract)")
            } else if let wrapped = wrappedNativeContract[token.network] {
                routeBySymbol[token.symbol] = (token.usd, "\(slug):\(wrapped)")
            }
        }
        // Delegated SOL sits in its own stake account, never in the wallet's
        // token balance the Portfolio endpoint just read — so it folds in
        // here, under the plain SOL symbol, the same way a Kraken `.S`
        // balance folds into its base asset. Solana-only (SNS.isAddress);
        // an EVM wallet has no stake account to ask about. A staking read
        // failure is silent — SOL priced from tokens still counts, and a
        // liquid-only wallet must not lose its whole total to one RPC hiccup.
        for address in addresses where SNS.isAddress(address) && !BitcoinAddress.isAddress(address) {
            guard let solPrice = await SolanaActivity.solPrice(key: IngestSupport.alchemyKey),
                  let staked = await SolanaStaking.stakedUSD(
                    address: address, key: IngestSupport.alchemyKey, solPrice: solPrice),
                  staked.isFinite, staked >= holdingFloor, staked < holdingCeiling else { continue }
            bySymbol["SOL", default: 0] += staked
        }

        guard !bySymbol.isEmpty else { return (true, nil) }

        let routes = routeBySymbol.mapValues(\.route)
        return (true, (treemapCells(bySymbol: bySymbol, routes: routes),
                       bySymbol.values.reduce(0, +), bySymbol.count, bySymbol, routes, parts,
                       amounts.reduce(into: [:]) { out, entry in
                           out[entry.key] = entry.value.filter { !uncounted.contains(entry.key + "|" + $0.key) }
                       }, dated.at))
    }

    /// The top-5-by-value treemap cells for a by-symbol map. Extracted
    /// (2026-07-21) so the COMBINED map — whose amounts are merged across
    /// wallets rather than read in one call — builds its cells through the
    /// exact same rule as a single wallet's, markers and all.
    ///
    /// Top 5 by value; sqrt-scale (`treemapWeight`) so a big holding doesn't
    /// slice the rest to slivers. Icons for "token" mode are a bundled local
    /// set keyed by symbol (TokenIcon) — Alchemy's own logo field turned out
    /// null for nearly everything, so the cell string carries no icon data. A
    /// routed cell trails "@t:chain:address" (stripped by KindCountRow.parse,
    /// never shown) so a tap can open that token's chart. "@v:" carries the
    /// position's display value (2026-07-21): the cell states the
    /// number its area encodes — the area says "big", the number says how big.
    /// Compact form only, so the marker never contains a space (the parser
    /// slices it as one token).
    static func treemapCells(bySymbol: [String: Double],
                             routes: [String: String]) -> [String] {
        let sorted = bySymbol.sorted { $0.value > $1.value }
        // **THE TAIL IS ONE CELL.** Everything past the top five
        // rides one "@other" cell, so the holdings treemap can size every tile
        // by its true share of the whole — the top five alone would call a
        // 60% holding 97%.
        let rest = sorted.dropFirst(5).reduce(0) { $0 + $1.value }
        let other = rest > 0 ? ["\(HoldingsTreemapLayout.otherID) \(treemapWeight(rest))\(exactMarker(rest))"] : []
        return sorted.prefix(5)
            .map { sym, usd in
                // A last reading keeps no routes, so a native coin
                // takes its wrapped token's by symbol: ETH charted
                // on a fresh read and opened nothing on a stale one.
                let route = (routes[sym] ?? nativeRoute[sym.uppercased()]).map { " @t:\($0)" } ?? ""
                // A spoofed symbol is marked HERE, on the display
                // cell, never on the `bySymbol` key it came from — the key is
                // the token's identity and is persisted in value samples. The
                // symbol keeps its real spelling; the glyph is added, nothing
                // is rewritten. It also drops the cell out of `TokenIcon`'s
                // lookup, so a fake USDC can't wear the real one's mark. No
                // space in the marker — the cell parser slices on one.
                let label = SymbolConfusables.isSuspicious(sym) ? "⚠︎" + sym : sym
                // **NO VALUE IN THE CELL (user ruling, *"if there is
                // a list of holdings below that will show amounts, then do we
                // need the amounts in the treemap? treemap is just to show
                // proportions… remove it on both, make the treemap just the
                // symbols"*).**
                //
                // The `@v:` marker put a compacted dollar figure in each cell,
                // and every one of them is repeated exactly by the token list
                // directly under the map — so the map spent its area saying
                // twice what the rows say once, and the figure it showed was
                // the ROUNDED one ("$21K"), which is the worse of the two
                // places to read a number.
                //
                // What the map is for is the comparison between cells, and
                // that is carried by area and rank, not by the labels. The
                // symbol stays because a cell nobody can name is not a
                // proportion of anything.
                return "\(label) \(treemapWeight(usd))\(exactMarker(usd))\(route)"
            } + other
    }

    /// **THE TILE'S DOLLARS ARE THE ROW'S (user, 2026-11-02: ETH read $416 on
    /// its tile and $417 in the list).** The weight is a whole number in
    /// square-root space, so a tile that read its money back off it was off
    /// by a dollar; " @u:<dollars>" carries the exact figure, never shown in
    /// the cell, read by the box's pressed reading alone.
    static func exactMarker(_ usd: Double) -> String {
        usd.isFinite && usd > 0 ? " @u:" + String(format: "%.2f", usd) : ""
    }

    /// One priced token a wallet holds — the shared read behind both the
    /// holdings treemap and the activity spam filter, so "what you hold" means
    /// the same thing to both. Native coins carry a nil contract.
    /// Sendable so a read can be cached in and returned across `HoldingsCache`.
    private struct HeldToken: Sendable, Codable {
        let symbol: String
        let contract: String?
        let network: String
        let usd: Double
        /// How many TOKENS, not dollars (2026-08-03) — the divisor
        /// that turns an allowance into a share of what's actually there, for
        /// `WalletApprovalExposure`. Optional so a cache entry written before
        /// this field existed still decodes (synthesized `Codable` uses
        /// `decodeIfPresent` for optionals — the `ValueSample.holdings`
        /// precedent); those entries simply price no capped grant until the
        /// ten-minute window turns over.
        var amount: Double? = nil
        /// The wallet that holds it, lowercased — the Portfolio endpoint names
        /// each token's owner, so a multi-address read stays attributable
        /// (the approvals spam filter is per-owner; a pooled set would let a
        /// spam-emitted fake approval on wallet A pass because wallet B holds
        /// the token — review 2026-07-16).
        let owner: String
    }

    /// Every priced token (>= the dust floor) the given addresses hold, across
    /// the read chains — Alchemy's Portfolio `by-address` (balances + metadata +
    /// prices in one call). Chunked at 3 addresses ("Maximum allowed addresses
    /// is 3", measured 2026-07-15 — a 4th 400s the whole call) and paged up to
    /// 8 pages (≈800 tokens) so a whale's real holdings surface without
    /// unbounded paging. nil only when nothing was reachable at all.
    /// One holding as the Portfolio endpoint hands it over, before the floor is
    /// applied. The price is optional because a missing one isn't always a
    /// junk token — on Solana it's the norm (see `priceSPL`).
    private struct Candidate {
        let symbol: String
        let contract: String?
        let network: String
        let amount: Double
        let owner: String
        var price: Double?
        /// Whether the arm that produced this had ALREADY dropped spam server
        /// side — true off Zerion (`filter[trash]=only_non_trash`),
        /// false off Alchemy's Portfolio endpoint, which has no equivalent.
        /// Per candidate rather than per read, because one read can now mix
        /// both arms: Zerion for the chains it maps, Alchemy for the ones it
        /// does not (see `collectCandidates`).
        var trashFiltered = false
        /// Already through the pricing chain (`priceSPL`, `backstopPrices`):
        /// the Robinhood arm is priced while Zerion is still answering
        /// (`collectCandidates`, 2026-12-10), so the second pass over the union
        /// must not ask DeFiLlama or the pools for it again.
        var priced = false
    }

    /// Coalesces concurrent holdings reads and briefly caches the result — the
    /// scaling relief for the shared Alchemy key (see `fetchHeldTokens`). Nested
    /// so it can hold `HeldToken`. An entry is stored only on a real read; a nil
    /// (nothing reached) never lands, so a rate-limited miss isn't remembered.
    private actor HoldingsCache {
        static let shared = HoldingsCache()

        /// How long a priced-holdings read stays good for (2026-07-25). Raised
        /// from 90s, and PERSISTED — the change that actually moves the quota.
        ///
        /// At 90s in-process this only ever coalesced ONE foreground's 5–8
        /// duplicate calls; every separate open, and every cold launch, paid a
        /// fresh `/positions` per wallet. On Zerion's free developer tier
        /// (60k calls/month on the one shipped key) that put the ceiling at
        /// roughly a couple hundred active wallet users — and a person at the
        /// 5-wallet cap costs 5× that. A ten-minute window over the warm AND
        /// cold cases takes most of it back.
        ///
        /// Why holdings can afford a window and the rest of the wallet pass
        /// cannot: **a holdings read reports a STATE, and every other read in
        /// `refresh` reports an EVENT.** A portfolio value that is ten minutes
        /// old is dated, not wrong. A Privacy Pools deposit clearing ASP
        /// review, a Peer fill settling, a new approval, a landed transfer —
        /// those are news, and news withheld is news missed. So the window sits
        /// HERE, on the metered `/positions` read, and never on
        /// `WalletIngest.refresh`, where the keyless sweeps live. Putting it a
        /// level up would have made "did my privacy pool clear?" unanswerable
        /// for ten minutes at a time, to save calls those sweeps never make.
        static let defaultWindow: TimeInterval = 10 * 60
        private static var window: TimeInterval {
            #if DEBUG
            // `-holdingsWindow <seconds>` — 0 disables the window entirely, so
            // a probe that needs a genuinely live read can have one.
            let override = UserDefaults.standard.double(forKey: "holdingsWindow")
            if UserDefaults.standard.object(forKey: "holdingsWindow") != nil { return override }
            #endif
            return defaultWindow
        }

        private struct Entry: Codable { let tokens: [HeldToken]; let at: Date }
        private var fresh: [String: Entry] = [:]
        private var inFlight: [String: Task<(tokens: [HeldToken], at: Date)?, Never>] = [:]
        /// Survives a cold launch, so a force-quit (or an OS eviction) doesn't
        /// re-buy holdings the app read a minute ago. Small — one entry per
        /// address-set actually used, dropped wholesale on invalidate.
        private static let storeKey = "wallet.holdings.window"

        /// A live-enough read for `key`: a fresh cache hit, the value of an
        /// already-running fetch for the same key, or a new fetch (whose task
        /// every concurrent caller then shares). The actor's serialization is
        /// what makes the check-then-register step race-free — there is no await
        /// between reading `inFlight` and writing it.
        /// With WHEN they were read: a hit is the entry's own
        /// time, so the number drawn from it can say "as of 4m ago" rather
        /// than stand as current (user: "it's often wrong at first").
        func tokens(key: String, fetch: @Sendable @escaping () async -> [HeldToken]?) async -> (tokens: [HeldToken], at: Date)? {
            if let e = entry(key), e.at.timeIntervalSinceNow > -Self.window {
                NSLog("[Casberi] holdingsWindow: HIT (age %.0fs of %.0fs, %d tokens) — no metered call",
                      -e.at.timeIntervalSinceNow, Self.window, e.tokens.count)
                return (e.tokens, e.at)
            }
            // **PAST THE WINDOW, THE LAST READING STANDS, DATED, AND THE READ
            // RUNS BEHIND IT (2026-12-10, docs/specs/cold-holdings-spec).**
            // Measured on the owner's phone: Home's total waited 9.1 s for
            // this read after ten minutes away, everything else in it 0.04 s.
            // The entry is the reading of yours already on disk; its own time
            // goes with it, and when the read lands it is
            // stored and `holdingsRevision` re-totals Home. Past the floor,
            // or with nothing stored, the total waits, as before.
            if let e = entry(key), e.at.timeIntervalSinceNow > -Self.standsFor {
                NSLog("[Casberi] holdingsWindow: STALE (age %.0fs) — stands, reading behind",
                      -e.at.timeIntervalSinceNow)
                if inFlight[key] == nil {
                    let task = Task { () -> (tokens: [HeldToken], at: Date)? in
                        guard let read = await fetch() else { return nil }
                        return (read, Date())
                    }
                    inFlight[key] = task
                    Task {
                        let result = await task.value
                        self.landed(key, result)
                        if let result, !result.tokens.isEmpty {
                            await MainActor.run { WalletStore.shared.holdingsRevision &+= 1 }
                        }
                    }
                }
                return (e.tokens, e.at)
            }
            if let running = inFlight[key] { return await running.value }
            NSLog("[Casberi] holdingsWindow: MISS — reading live")
            let task = Task { () -> (tokens: [HeldToken], at: Date)? in
                guard let read = await fetch() else { return nil }
                return (read, Date())
            }
            inFlight[key] = task
            let result = await task.value
            inFlight[key] = nil
            // A nil (nothing reached) is never stored, so a rate-limited or
            // offline miss isn't remembered and stays free to heal next try.
            // An empty read is never kept: the window outlives a
            // relaunch, so one wrong "holds nothing" stood ten minutes over
            // your account however often you opened the app again.
            if let result, !result.tokens.isEmpty { store(key, Entry(tokens: result.tokens, at: result.at)) }
            return result
        }

        /// How old a stored reading may be and still stand while the live read
        /// runs behind it: three days, Earn's lent reading's floor.
        static let standsFor: TimeInterval = 3 * 86_400

        /// A read behind a standing entry came back: kept as a live read is.
        private func landed(_ key: String, _ result: (tokens: [HeldToken], at: Date)?) {
            inFlight[key] = nil
            if let result, !result.tokens.isEmpty { store(key, Entry(tokens: result.tokens, at: result.at)) }
        }

        /// Memory first, then the persisted mirror — so the first read after a
        /// cold launch can still be served without a network call.
        private func entry(_ key: String) -> Entry? {
            if let e = fresh[key] { return e }
            guard let data = UserDefaults.standard.data(forKey: Self.storeKey),
                  let all = try? JSONDecoder().decode([String: Entry].self, from: data),
                  let e = all[key] else { return nil }
            fresh[key] = e
            return e
        }

        private func store(_ key: String, _ entry: Entry) {
            fresh[key] = entry
            guard let data = try? JSONEncoder().encode(fresh) else { return }
            UserDefaults.standard.set(data, forKey: Self.storeKey)
        }

        /// Drop every cached read so the next fetch goes live. A deliberate
        /// pull-to-refresh calls this so the window never serves stale holdings
        /// under a gesture whose whole contract is "re-fetch now" — the in-flight
        /// coalescing map is untouched, so a pull still joins (not doubles) a
        /// read already on the wire. Clears the PERSISTED mirror too, or a pull
        /// after a relaunch would be served the very entry it meant to discard.
        /// Also the only thing that bounds `fresh`, which otherwise only grows.
        func invalidate() {
            fresh.removeAll()
            UserDefaults.standard.removeObject(forKey: Self.storeKey)
        }

        /// **A TRANSFER THAT LANDED IS NEWS ABOUT THE STATE.**
        /// The window's own rule — holdings are a state, dated not wrong —
        /// held until the transactions pass landed the very transfer that
        /// changed the balance and the window kept serving the figure from
        /// before it, for up to ten minutes, under a number that looked
        /// current. So a landing drops every entry naming the wallet it
        /// landed at, memory and mirror both, and the next read goes live.
        /// Returns whether anything was dropped.
        func invalidate(addresses: [String]) -> Bool {
            let names = addresses.map { $0.lowercased() }.filter { !$0.isEmpty }
            guard !names.isEmpty else { return false }
            var all = fresh
            if let data = UserDefaults.standard.data(forKey: Self.storeKey),
               let stored = try? JSONDecoder().decode([String: Entry].self, from: data) {
                for (k, v) in stored where all[k] == nil { all[k] = v }
            }
            let gone = all.keys.filter { key in
                let lower = key.lowercased()
                return names.contains { lower.contains($0) }
            }
            guard !gone.isEmpty else { return false }
            for key in gone { all[key] = nil }
            fresh = all
            if all.isEmpty { UserDefaults.standard.removeObject(forKey: Self.storeKey) }
            else if let data = try? JSONEncoder().encode(all) { UserDefaults.standard.set(data, forKey: Self.storeKey) }
            return true
        }

        /// When the newest read that names `owner` was made.
        func lastKnownAt(owner: String) -> Date? {
            readings().values
                .filter { $0.tokens.contains { $0.owner.lowercased() == owner.lowercased() } }
                .map(\.at).max()
        }

        private func readings() -> [String: Entry] {
            if fresh.isEmpty, let data = UserDefaults.standard.data(forKey: Self.storeKey),
               let stored = try? JSONDecoder().decode([String: Entry].self, from: data) {
                return stored
            }
            return fresh
        }

        /// The newest read of every address set, whatever its age, never a
        /// fetch — Markets' "You hold" line speaks only of what
        /// the Wallet already read.
        func lastKnown() -> [HeldToken] {
            let all = readings()
            // Address sets overlap (one wallet's read, then all of them), so
            // each holding counts once, from the newest read that names it.
            var best: [String: (token: HeldToken, at: Date)] = [:]
            for entry in all.values {
                for token in entry.tokens {
                    let key = "\(token.owner)|\(token.network)|\(token.contract ?? token.symbol)"
                    if entry.at > (best[key]?.at ?? .distantPast) { best[key] = (token, entry.at) }
                }
            }
            return best.values.map(\.token)
        }
    }

    /// What the Wallet last read you hold, in dollars, by lowercased contract
    /// and by symbol (native coins carry no contract). Never a network read:
    /// Markets says "You hold" only from a reading already made.
    /// The same last reading as a list, biggest first — the Add sheet's
    /// "From your Wallet". Holdings under a dollar are dust.
    static func lastKnownHoldings() async -> [(symbol: String, contract: String?, network: String, usd: Double)] {
        var merged: [String: (symbol: String, contract: String?, network: String, usd: Double)] = [:]
        for token in await HoldingsCache.shared.lastKnown() {
            let key = "\(token.network)|\(token.contract?.lowercased() ?? token.symbol.uppercased())"
            let usd = (merged[key]?.usd ?? 0) + token.usd
            merged[key] = (token.symbol, token.contract, token.network, usd)
        }
        return merged.values.filter { $0.usd >= 1 }.sorted { $0.usd > $1.usd }
    }

    /// One address's last reading, unmerged: what Move's sentence offers to
    /// spend. Never a network read.
    static func lastKnownHoldings(owner: String) async -> [(symbol: String, contract: String?, network: String, usd: Double, amount: Double?)] {
        let key = owner.lowercased()
        return await HoldingsCache.shared.lastKnown()
            .filter { $0.owner.lowercased() == key }
            .map { ($0.symbol, $0.contract, $0.network, $0.usd, $0.amount) }
    }

    /// When the Wallet last read this address, for a figure drawn from it.
    static func lastKnownAt(owner: String) async -> Date? {
        await HoldingsCache.shared.lastKnownAt(owner: owner)
    }

    static func lastKnownHeld() async -> (byContract: [String: Double], bySymbol: [String: Double]) {
        var byContract: [String: Double] = [:]
        var bySymbol: [String: Double] = [:]
        for token in await HoldingsCache.shared.lastKnown() {
            if let contract = token.contract?.lowercased(), !contract.isEmpty {
                byContract[contract, default: 0] += token.usd
            }
            bySymbol[token.symbol.uppercased(), default: 0] += token.usd
        }
        return (byContract, bySymbol)
    }

    /// Clears the holdings cache so the next read is live — for pull-to-refresh
    /// (see `HoldingsCache.invalidate`). Automatic foreground fan-out does NOT
    /// call this; only a deliberate user pull does.
    static func invalidateHoldingsCache() async { await HoldingsCache.shared.invalidate() }

    /// Drops the holdings window of every wallet in `addresses` and tells the
    /// Wallet room to read again (`WalletStore.holdingsRevision`), once a
    /// transfer landed at one of them. Nothing moves when no
    /// entry named them.
    static func invalidateHoldings(addresses: [String]) async {
        guard await HoldingsCache.shared.invalidate(addresses: addresses) else { return }
        NSLog("[Casberi] holdingsWindow: dropped for %d wallet(s) after a landing", addresses.count)
        await MainActor.run { WalletStore.shared.holdingsRevision &+= 1 }
    }

    /// **YOUR OWN MOVE MOVES THE BALANCE (2026-12-08).** A landed send,
    /// swap or sweep from your account drops its holdings window and reads
    /// again, twice, as a private send's settle does: at 30 s and at 150 s,
    /// because the indexer can answer with the balance from before the move
    /// for a while, and a first read straight away would keep that answer
    /// for the whole window. Before, the figure waited for the next ingest
    /// pass to land the row, or for the window to lapse (up to 10 minutes).
    /// Each read bumps `holdingsRevision` even when no window named the
    /// account, so Home asks again whatever the cache held.
    static let afterOwnMove: [Duration] = [.seconds(30), .seconds(150)]

    /// **AND ITS ROW.** The balance moved and Transactions did
    /// not: only a whole pass lands a row, and with the app left open nothing
    /// started one, so a swap stood in no list until the next foreground or
    /// pull. Now your account's transfers are read at these times after a
    /// move until the indexer has it; `tx` ends it early.
    static let ownMoveRows: [Duration] = [.seconds(15), .seconds(45), .seconds(150)]

    private static func landOwnMove(account: String, tx: String?) {
        Task { @MainActor in
            guard !DemoMode.isActive else { return }
            var waited: Duration = .zero
            for at in ownMoveRows {
                try? await Task.sleep(for: at - waited)
                waited = at
                // A whole pass under way may have read before the move.
                for _ in 0..<180 where running { try? await Task.sleep(for: .seconds(1)) }
                guard let context = SharedStore.live?.mainContext else { return }
                if let tx, hasRow(tx, context: context) { return }
                let added = await refresh(context: context, ownMove: account)
                NSLog("[Casberi] ownMove: transfers read %@ after, %d new", String(describing: at), added ?? -1)
                if let tx { if hasRow(tx, context: context) { return } } else if (added ?? 0) > 0 { return }
            }
        }
    }

    /// Whether a Wallet row already links to transaction `tx`.
    @MainActor
    private static func hasRow(_ tx: String, context: ModelContext) -> Bool {
        let hash = tx.lowercased()
        return IngestSupport.existingRefsAndContent(context, source: "Wallet").content.contains { $0.lowercased().hasSuffix(hash) }
    }

    static func readAgainAfterOwnMove(account: String, tx: String? = nil) {
        landOwnMove(account: account, tx: tx)
        Task.detached(priority: .utility) {
            var waited: Duration = .zero
            for at in afterOwnMove {
                try? await Task.sleep(for: at - waited)
                waited = at
                _ = await HoldingsCache.shared.invalidate(addresses: [account])
                NSLog("[Casberi] holdingsWindow: read again %@ after your own move", String(describing: at))
                await MainActor.run { WalletStore.shared.holdingsRevision &+= 1 }
            }
        }
    }

    /// The priced-holdings read, coalesced and briefly cached (2026-07-17).
    ///
    /// One app foreground fans the SAME `by-address` Portfolio call out 5–8×:
    /// Home's pinned + combined passes, the Wallet screen's two, Feed's chip,
    /// BridgeRefresh, plus the approvals and Solana spam filters — none aware of
    /// the others. On the shared shipped key that multiplies the month's burn
    /// for byte-identical data (the shared-key capacity ceiling — Zerion's
    /// `/positions` since 2026-07-19, see `collectCandidates`). The wrapper sits
    /// at THIS boundary so every caller and the SPL/DeFiLlama price-fills below
    /// ride it. `HoldingsCache` does the coalescing (concurrent asks for one
    /// address-set await a single network task — zero staleness) and holds the
    /// freshness window under the existing stale-card layer (`recordSample` +
    /// "as of Xh ago"), which still owns anything older.
    ///
    /// This is the ONLY windowed read in the wallet pass, on purpose — see
    /// `HoldingsCache` for the state-vs-event rule that decides what may be
    /// cached and what must always go live.
    private static func fetchHeldTokens(addresses: [String]) async -> [HeldToken]? {
        await fetchHeldTokensDated(addresses: addresses)?.tokens
    }

    /// The same read, with WHEN it was made: the window's time on
    /// a hit, now on a live read. The watched wallets' groups carry it so the
    /// crown can date a windowed figure.
    private static func fetchHeldTokensDated(addresses: [String]) async -> (tokens: [HeldToken], at: Date)? {
        guard !addresses.isEmpty else { return nil }
        // **SEVERAL WALLETS ARE THEIR OWN READS, MERGED (docs/specs/wallet-perf-spec.md
        // A1).** The room asks one wallet at a time (`walletGroupOutcome`) and
        // the sweep asked all of them at once, and the window keyed the two
        // differently, so every wallet's `/positions` went out twice a pass.
        // Each wallet now rides its own entry, which the room's read already
        // filled or is filling (the in-flight map joins the two). nil only
        // when no wallet answered, as the one batched read was; a wallet that
        // did not answer is absent, as it was from a partial batched read. The
        // oldest wallet's time dates the whole.
        let unique = Array(Set(addresses))
        if unique.count > 1 {
            let reads = await withTaskGroup(of: (tokens: [HeldToken], at: Date)?.self) { group in
                for address in unique { group.addTask { await fetchHeldTokensDated(addresses: [address]) } }
                var out: [(tokens: [HeldToken], at: Date)] = []
                for await read in group { if let read { out.append(read) } }
                return out
            }
            guard let at = reads.map(\.at).min() else { return nil }
            return (tokens: reads.flatMap(\.tokens), at: at)
        }
        // Key on the ROUTED request, not the bare addresses: a chain toggled
        // off changes `networks(for:)`, and the key must move with it so a
        // config change can't be served a pre-toggle read from the cache.
        let key = addresses.sorted()
            .map { "\($0):\(networks(for: $0).joined(separator: ","))" }
            .joined(separator: "|")
        return await HoldingsCache.shared.tokens(key: key) {
            await fetchHeldTokensUncached(addresses: addresses)
        }
    }

    private static func fetchHeldTokensUncached(addresses: [String]) async -> [HeldToken]? {
        // Each stage timed per wallet (`walletPerf| wallet`, 2026-12-09): the
        // holdings read was 9.2 s of the phone's 10.1 s total, and the sum
        // said nothing about which stage.
        let t0 = Date()
        let tail = addresses.first.map { AddressTail.short($0) } ?? "?"
        let (candidates, reached) = await heldCandidates(addresses: addresses)
        let t1 = Date()
        guard reached else {
            if WalletPerf.logs { NSLog("[Casberi] walletPerf| wallet %@ candidates=%.0f unreached", tail, t1.timeIntervalSince(t0) * 1000) }
            return nil
        }
        // **THE FLOOR IS THE ARM'S, AND $1.99 WAS EATING REAL MONEY (
        // user: "my balance is showing 6$ but i have more than that").**
        //
        // `holdingFloor` was set to $1.99 on 2026-07-15, up from $1, to keep
        // fake-priced airdrop spam out of the treemap — four days BEFORE Zerion
        // became the primary read and brought `filter[trash]=only_non_trash`
        // with it. On that arm the spam is already gone when the candidates
        // arrive, so all the line still does is drop the person's genuine small
        // positions: a wallet holding a dollar of ETH on each of eight chains
        // reads as holding nothing at all, and every one of those dollars is
        // missing from the crown.
        //
        // An earlier pass already made exactly this argument and MEASURED it — "the $1.99
        // line zeroed every one, so the room said $0.00 over money the person
        // could see" — and then applied the cent floor to `unwatchedHoldings`
        // alone. The watched wallets, which are the room's whole subject, kept
        // the old line. This is that fix arriving where it was always due.
        //
        // Alchemy's arm keeps $1.99, because it has no trash filter and nothing
        // else upstream of here drops dust; `holdingCeiling` is unchanged on
        // both, since a fake-priced airdrop is caught by its size, not its
        // smallness. PER CANDIDATE, because one read mixes both arms now
        // (`collectCandidates`' union) and a set-wide flag would hand one arm's
        // floor to the other's rows.

        // Alchemy first — inline EVM prices, then its SPL Prices endpoint
        // (`priceSPL`) — then the keyless DeFiLlama backstop over anything still
        // unpriced. A token surfaces from the backstop EXACTLY when it would
        // otherwise be dropped by the `price > 0` guard below and vanish from
        // the treemap (worst on Solana, and worst under the shared Alchemy
        // key's rate limits — the two the backstop exists to cover).
        let priced = await priceSPL(candidates)
        let backstopped = await backstopPrices(priced)
        // A NATIVE BALANCE WITH NO PRICE IS A READ THAT FAILED.
        let touched = Set(backstopped.filter { $0.amount > 0 }.map(\.network))
        let pricedOn = Set(backstopped.filter { ($0.price ?? 0) > 0 }.map(\.network))
        let heldNative = Set(backstopped.filter { $0.contract == nil && $0.amount > 0 }.map(\.network))
        let stuck = heldNative.subtracting(pricedOn)
        await UnpricedNetworks.shared.record(stuck: stuck, touched: touched)
        let indexed: [HeldToken] = backstopped.compactMap { c in
            guard let price = c.price, price > 0 else { return nil }
            let usd = c.amount * price
            // `.isFinite` FIRST: an untrusted balance/price can overflow to inf
            // (or NaN), and `inf >= holdingFloor` is true — so the floor alone
            // lets a poison value through to the treemap's `Int(...)` (crash)
            // and into the persisted sample (crash again next launch). The
            // ceiling then drops a fake-priced airdrop whose value is FINITE but
            // still absurdly large (see `holdingCeiling`) — treemapWeight clamps
            // that safely, but left in it would inflate the displayed combined
            // total and dominate the allocation bar.
            // A NATIVE coin takes the cent floor on either arm (2026-09-28):
            // nobody can airdrop a chain's own coin, so the spam line has
            // nothing to catch there. Measured with Zerion's shared day pool
            // spent: the Alchemy fallback dropped every one of the user's
            // sub-$1.99 ETH and MON balances across seven chains.
            let floor = (c.trashFiltered || c.contract == nil) ? unwatchedFloor : holdingFloor
            guard usd.isFinite, usd >= floor, usd < holdingCeiling else { return nil }
            return HeldToken(symbol: c.symbol, contract: c.contract,
                             network: c.network, usd: usd, amount: c.amount,
                             owner: c.owner)
        }
        // **A COIN HELD AND PRICED NOWHERE IS NOT "HOLDS NOTHING".**
        // Every price source missing at once left a wallet with ETH reading
        // as empty: cached for the window, and never `.unreachable`, so the
        // last-known reading could not stand in and the page said "Nothing
        // held". nil is never cached and reads as unreached.
        if indexed.isEmpty, !stuck.isEmpty { return nil }
        let t2 = Date()
        let held = await ownNodeAmounts(indexed)
        if WalletPerf.logs {
            NSLog("[Casberi] walletPerf| wallet %@ candidates=%.0f prices=%.0f node=%.0f tokens=%d", tail,
                  t1.timeIntervalSince(t0) * 1000, t2.timeIntervalSince(t1) * 1000,
                  Date().timeIntervalSince(t2) * 1000, indexed.count)
        }
        // A live read, so a fresh one to check against Ethereum itself;
        // a window's hit never comes here, so once a window at most.
        for (owner, tokens) in Dictionary(grouping: held, by: \.owner) {
            let picked = HoldingsCheck.pick(network: tokens.map(\.network), contract: tokens.map(\.contract),
                                            amount: tokens.map(\.amount), usd: tokens.map(\.usd))
            if !picked.isEmpty {
                Task { @MainActor in HoldingsCheckStore.shared.consider(owner: owner, held: picked) }
            }
        }
        return held
    }

    /// **YOUR NODE'S AMOUNTS (`OwnNodeAmounts`).** On a network you set a
    /// node for, each holding's amount is read again from it and its dollars
    /// follow at the provider's price; one it did not answer for keeps the
    /// provider's, and its network is not named as your node's.
    private static func ownNodeAmounts(_ held: [HeldToken]) async -> [HeldToken] {
        let mine = held.indices.filter { OwnNodeAmounts.node(for: held[$0].network) != nil }
        guard !mine.isEmpty else {
            await MainActor.run { OwnNodeAmounts.fromNode = [] }
            return held
        }
        let read = await withTaskGroup(of: (Int, Double?).self) { group in
            for i in mine {
                let t = held[i]
                guard let net = OwnNodeAmounts.node(for: t.network) else { continue }; let owner = t.owner
                group.addTask { (i, await OwnNodeAmounts.read(net, contract: t.contract, owner: owner)) }
            }
            var out: [Int: Double?] = [:]
            for await (i, amount) in group { out[i] = amount }
            return out
        }
        var out = held
        var missed = Set<String>(), answered = Set<String>()
        for i in mine {
            let t = held[i]
            guard let node = read[i] ?? nil, let was = t.amount, was > 0, node.isFinite else {
                missed.insert(t.network); continue
            }
            answered.insert(t.network)
            out[i] = HeldToken(symbol: t.symbol, contract: t.contract, network: t.network,
                               usd: t.usd / was * node, amount: node, owner: t.owner)
        }
        let named = answered.subtracting(missed)
        await MainActor.run { OwnNodeAmounts.fromNode = named }
        return out.filter { $0.usd > 0 }
    }

    /// The raw holdings Alchemy's Portfolio `by-address` hands back for the
    /// given addresses — balances + metadata + whatever prices it joined —
    /// before any floor, SPL fill, or backstop. Split out of `fetchHeldTokens`
    /// (2026-07-17) so the DeFiLlama probe can walk the SAME candidate list the
    /// real read builds. `reached` is false only when NOTHING was reachable at
    /// all (the nil the caller turns into "couldn't reach the chain").
    ///
    /// **ZERION FIRST IS A UNION, NOT AN EITHER/OR.** Zerion
    /// answering used to end the read, and Alchemy's body was built only when
    /// Zerion was UNREACHED — so a chain Zerion does not map could never be
    /// read at all while Zerion was up. Robinhood Chain is exactly that chain,
    /// and the consequence was a dead control and missing money: the picker
    /// offered Robinhood, turning it on changed nothing, and a wallet holding
    /// ten dollars there showed three (user, 2026-09-18: "it has almost ten
    /// dollars on robinhood and almost three on ethereum"). `WalletChainStore`
    /// had even written down the premise — "Robinhood has no Zerion mapping, so
    /// it costs a real extra chain in the Alchemy body" — and weighed its COST
    /// without noticing that the body carrying it was never sent.
    ///
    /// So Zerion serves the chains it maps and Alchemy is asked for the
    /// selected chains it does NOT, in the same pass. That second call happens
    /// only when such a chain is switched on, so nobody pays for a chain they
    /// do not follow.
    /// **WHAT IS LENT IS NOT A TOKEN.** Every arm's holdings,
    /// less the Aave markets' aTokens Lend pins: Zerion already leaves them
    /// out (`only_simple`), Alchemy lists them as plain ERC-20s, and Lent
    /// counts your account's in the total once.
    private static func heldCandidates(addresses: [String])
        async -> (candidates: [Candidate], reached: Bool) {
        let read = await collectCandidates(addresses: addresses)
        return (read.candidates.filter { !AaveLend.isReceipt($0.contract) }, read.reached)
    }

    private static func collectCandidates(addresses: [String])
        async -> (candidates: [Candidate], reached: Bool) {
        guard !addresses.isEmpty else { return ([], false) }
        // Zerion first (2026-07-19): one keyed `/positions` call per wallet
        // covers EVM + Solana holdings, priced, OFF Alchemy's paid credits — the
        // move that stops the biggest burn. Only when it actually answers
        // (`reached`); an empty key or an unreachable read falls straight through
        // to the Alchemy path below, so holdings never depend on Zerion being up.
        // See `ZerionAPI`.
        if ZerionAPI.isConfigured {
            // The selected chains Zerion cannot see, for these addresses —
            // and the ones it maps but leaves real tokens out of
            // (`zerionOmits`).
            let blind = Set(addresses.flatMap { networks(for: $0) })
                .subtracting(Set(ZerionAPI.networkFor.values).subtracting(zerionOmits))
                .intersection(alchemyNetworks)
            // **ASKED BESIDE ZERION, AND PRICED AT ONCE (2026-12-10).** The
            // blind chains' rows are the unpriced ones (Robinhood: Alchemy
            // prices none of it), so their DeFiLlama and pool asks were
            // the price stage's 3–4 s, run only after Zerion's 4–5 s over Tor.
            // Now they overlap. Every wallet is asked here once; a wallet
            // Zerion then does not answer has its full Alchemy read LESS these
            // chains, so no chain is asked twice.
            @Sendable func blindRead() async -> (candidates: [Candidate], reached: Bool) {
                guard !blind.isEmpty else { return ([], false) }
                let t0 = Date()
                let read = await collectCandidatesAlchemy(addresses: addresses, only: blind)
                let t1 = Date()
                let rows = await backstopPrices(await priceSPL(read.candidates)).map { c -> Candidate in
                    var done = c; done.priced = true; return done
                }
                if WalletPerf.logs {
                    NSLog("[Casberi] walletPerf| blind find=%.0f price=%.0f rows=%d",
                          t1.timeIntervalSince(t0) * 1000, Date().timeIntervalSince(t1) * 1000, rows.count)
                }
                return (rows, read.reached)
            }
            async let early = blindRead()
            let z = await collectCandidatesZerion(addresses: addresses)
            let b = await early
            if z.reached {
                // A wallet Zerion did not answer (a refusal past the lane's
                // retries) is asked on Alchemy for EVERY chain it
                // routes — it was skipped here before, and one wallet's
                // holdings vanished from the total while the others' stood.
                var out = z.candidates
                if !z.unreached.isEmpty {
                    out += await collectCandidatesAlchemy(addresses: z.unreached, except: blind).candidates
                }
                // A token Zerion already returned is Zerion's row; the
                // Alchemy copy of it would count it twice.
                let zerionHeld = Set(z.candidates.map(heldKey))
                out += b.candidates.filter { !zerionHeld.contains(heldKey($0)) }
                return (out, true)
            }
            let a = await collectCandidatesAlchemy(addresses: addresses, except: blind)
            return (a.candidates + b.candidates, a.reached || b.reached)
        }
        let a = await collectCandidatesAlchemy(addresses: addresses)
        return (a.candidates, a.reached)
    }

    /// Chains Zerion maps and still answers INCOMPLETELY, so Alchemy is asked
    /// for them beside Zerion, never instead (2026-09-28). Measured on
    /// Robinhood: the user's wallet held ~$185 of MUSEGOD there and Zerion's
    /// `/positions` returned the chain without it, trash filter or not — its own
    /// chart dropped the token the same day. Alchemy lists every balance there
    /// unpriced, and `DexPrices` prices what has a deep enough pool.
    /// Every entry costs one Alchemy Portfolio call per holdings pass for
    /// anyone following the chain.
    static let zerionOmits: Set<String> = ["robinhood-mainnet"]

    /// One holding's identity across the two arms: the owner, the chain and the
    /// contract (a native coin has none). Lowercased for EVM hex only — a
    /// Solana mint's case is the address.
    private static func heldKey(_ c: Candidate) -> String {
        let contract = c.contract.map { $0.hasPrefix("0x") ? $0.lowercased() : $0 } ?? "native"
        return "\(c.owner.lowercased())|\(c.network)|\(contract)"
    }

    /// Zerion's holdings for the given wallets, mapped into `Candidate`s — the
    /// preferred read (see `collectCandidates`). `reached` is false only when NO
    /// wallet answered (the fall-back-to-Alchemy signal); one wallet answering is
    /// enough to prefer Zerion for the whole set. Each wallet is filtered to ITS
    /// OWN routed networks, so a chain toggled off in `WalletChainStore` is
    /// dropped even though the single Zerion call asked for every mapped chain.
    private static func collectCandidatesZerion(addresses: [String])
        async -> (candidates: [Candidate], reached: Bool, unreached: [String]) {
        let routed = addresses.map { (address: $0, networks: Set(networks(for: $0))) }
                              .filter { !$0.networks.isEmpty }
        guard !routed.isEmpty else { return ([], false, []) }
        // Bounded like the Alchemy fan-out — Zerion's free tier is 10 req/s, and
        // a watched set of a dozen wallets shouldn't burst past it.
        let holdings = await IngestSupport.boundedGather(routed, maxConcurrent: 4) { r in
            await ZerionAPI.holdings(address: r.address, networks: r.networks)
        }
        var candidates: [Candidate] = []
        var reached = false
        var unreached: [String] = []
        var icons: [(symbol: String, url: String)] = []
        var moves: [(owner: String, read: HoldingMoves.Read)] = []
        var answered: [String] = []
        for (i, result) in holdings.enumerated() {
            guard let result else {   // this wallet unreached — Alchemy asks for it, the set stands
                unreached.append(routed[i].address)
                continue
            }
            // An empty answer is checked, never believed alone: a
            // wallet Zerion has not indexed reads as holding nothing, and a
            // phone that just made an account is exactly that wallet.
            guard !result.isEmpty else {
                unreached.append(routed[i].address)
                continue
            }
            reached = true
            answered.append(routed[i].address)
            let allowed = routed[i].networks
            for h in result where allowed.contains(h.network) {
                // The mark this read named, into the book — the
                // same cleaned symbol the cell will be keyed by.
                if let icon = h.iconURL { icons.append((symbol: clean(h.symbol), url: icon)) }
                // The day's move, for the Holdings box, keyed by
                // the same cleaned symbol the tile is.
                if let change = h.change1d, let price = h.price {
                    moves.append((owner: routed[i].address,
                                  read: .init(symbol: clean(h.symbol), usd: h.amount * price, change: change)))
                }
                // `clean`, not the raw symbol (fixed 2026-07-21):
                // this arm is the PRIMARY holdings read now, and it was the
                // one path that skipped the shared label rule — so a spoofed
                // symbol reached the treemap unmarked here while the Alchemy
                // fallback marked it. Same call, same rule, both arms.
                candidates.append(Candidate(symbol: clean(h.symbol), contract: h.contract,
                                            network: h.network, amount: h.amount,
                                            owner: h.owner, price: h.price,
                                            trashFiltered: true))
            }
        }
        TokenIconBook.note(icons)
        HoldingMoves.note(owners: answered, moves)
        return (candidates, reached, unreached)
    }

    /// `only`, when given, restricts the body to those networks — the union
    /// pass above asks for the chains Zerion cannot map and nothing else, so a
    /// person following such a chain pays for it and for no other.
    private static func collectCandidatesAlchemy(addresses: [String], only: Set<String>? = nil,
                                                 except: Set<String> = [])
        async -> (candidates: [Candidate], reached: Bool) {
        guard !addresses.isEmpty else { return ([], false) }
        // network → the native coin's symbol AND decimals. A chain's own coin
        // comes back with null metadata, so neither can be read off the
        // response — both have to come from our table.
        let native = Dictionary(uniqueKeysWithValues:
            chains.map { ($0.network, (symbol: $0.symbol, decimals: $0.nativeDecimals)) })
        let url = "https://api.g.alchemy.com/data/v1/\(IngestSupport.alchemyKey)/assets/tokens/by-address"

        // Each address carries its OWN network list, by shape — so a chunk can
        // mix a `0x…` wallet and a `.sol` one and neither pays for the other's
        // chains. An address whose chains are all switched off has nothing to
        // ask and is dropped rather than sent with an empty list.
        let routed = addresses.map { (address: $0, networks: networks(for: $0)
                                        .filter(alchemyNetworks.contains)
                                        .filter { only?.contains($0) ?? true }
                                        .filter { !except.contains($0) }) }
                              .filter { !$0.networks.isEmpty }
        guard !routed.isEmpty else { return ([], false) }

        var candidates: [Candidate] = []
        var reached = false
        let refused = await RefusedNetworks.shared.current()
        // ONE WALLET PER REQUEST (security review 2026-12-18): a body naming
        // three told Alchemy they were one person's, whatever the circuit.
        for chunk in routed.map({ [$0] }) {
            let asked = Set(chunk.flatMap { $0.networks }).subtracting(refused)
            guard !asked.isEmpty else { continue }
            var rows = await portfolioTokens(url, chunk: chunk, networks: asked)
            // ONE CHAIN MAY NOT TAKE THE OTHERS WITH IT. A body
            // naming several networks that the endpoint REJECTS is the shape
            // that empties a person's whole treemap — every wallet, every
            // chain, over one chain nobody has proven — so it is asked again
            // ONE NETWORK AT A TIME, and what is rejected alone while a
            // sibling answers is recorded (see `RefusedNetworks`).
            //
            // Rejected, not merely failed: a 0, a 429 or a 5xx is an outage,
            // and probing ten chains one by one on a train would be the cure
            // doing the disease's work. `portfolioTokens` draws that line.
            //
            // The sibling is the second half of the same care. If nothing at
            // all answered, the refusal was not about the chains, so nothing
            // is recorded and the pass simply reports unreached — which is
            // what it is, and what the last-known fallback then stands on.
            if rows.refused, asked.count > 1 {
                var answered = Set<String>()
                var refusals: [String] = []
                for network in asked.sorted() {
                    let one = await portfolioTokens(url, chunk: chunk, networks: [network])
                    if one.reached {
                        answered.insert(network)
                        rows.tokens += one.tokens
                        rows.reached = true
                    } else if one.refused {
                        // Rejected on its own, not merely unlucky — a 429 or a
                        // dropped connection during the isolation pass says
                        // nothing about the chain and must not cost it a week.
                        refusals.append(network)
                    }
                }
                if !answered.isEmpty {
                    await RefusedNetworks.shared.clear(answered)
                    for network in refusals { await RefusedNetworks.shared.mark(network) }
                }
            } else if rows.refused, let only = asked.first, asked.count == 1 {
                // A ONE-CHAIN BODY THAT IS REJECTED NAMES ITS CHAIN.
                // The app only recorded a refusal when a SIBLING answered, which is
                // right for a mixed body and leaves the most informative case on
                // the floor: the union pass (`collectCandidates`) asks Alchemy
                // for the unmapped chains alone, so Robinhood arrives here by
                // itself. Unmarked, that doomed call was re-made every pass
                // forever and nothing anywhere recorded that the chain could not
                // be read — the room simply showed the money that WAS readable.
                // The weekly retest is the safety net if the rejection was the
                // body's fault rather than the chain's.
                await RefusedNetworks.shared.mark(only)
            } else if rows.reached {
                await RefusedNetworks.shared.clear(asked)
            }
            if rows.reached { reached = true }

            for t in rows.tokens {
                let md = t["tokenMetadata"] as? [String: Any]
                let mdSymbol = (md?["symbol"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                // A token that never registered a ticker still has a name —
                // the label rule (user, 2026-07-21): symbol when one exists,
                // name as the fallback, never both. Before this, a
                // symbol-less token was dropped from the map entirely.
                let mdName = (md?["name"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                let network = (t["network"] as? String) ?? ""
                // Native coin has no tokenAddress and no symbol — name it by
                // chain. NOT lowercased: an EVM contract is case-insensitive
                // hex, but a Solana mint is base58, where case IS the address.
                let contract = t["tokenAddress"] as? String
                let isNative = contract == nil
                guard let symbol = mdSymbol ?? (isNative ? native[network]?.symbol : nil) ?? mdName,
                      let balHex = t["tokenBalance"] as? String else { continue }
                let decimals = (md?["decimals"] as? Int)
                    ?? (isNative ? native[network]?.decimals : nil)
                    ?? 18   // an ERC-20 that didn't report its own
                candidates.append(Candidate(symbol: clean(symbol), contract: contract,
                                            network: network,
                                            amount: hexToDouble(balHex) / pow(10, Double(decimals)),
                                            owner: ((t["address"] as? String) ?? "").lowercased(),
                                            price: firstPrice(t["tokenPrices"])))
            }
        }
        return (candidates, reached)
    }

    /// Every `tokens` row the Portfolio endpoint returns for one chunk of
    /// addresses over one set of networks, paged out. `reached` is false when
    /// the FIRST page didn't answer — which is the signal
    /// `collectCandidatesAlchemy` isolates on; a later page dropping simply
    /// ends the walk with what already landed, exactly as before.
    ///
    /// Split out of `collectCandidatesAlchemy` so the whole-body
    /// read and the one-network-at-a-time retry are the same request made
    /// twice rather than two spellings that can drift.
    private static func portfolioTokens(
        _ url: String,
        chunk: [(address: String, networks: [String])],
        networks: Set<String>
    ) async -> (tokens: [[String: Any]], reached: Bool, refused: Bool) {
        var out: [[String: Any]] = []
        var reached = false
        var refused = false
        var pageKey: String? = nil
        for _ in 0..<8 {
            var addressesBody: [[String: Any]] = []
            for entry in chunk {
                let asked = entry.networks.filter(networks.contains)
                guard !asked.isEmpty else { continue }
                addressesBody.append(["address": entry.address, "networks": asked])
            }
            guard !addressesBody.isEmpty else { break }
            var body: [String: Any] = [
                "addresses": addressesBody,
                "withMetadata": true, "withPrices": true,
            ]
            if let pageKey { body["pageKey"] = pageKey }
            let answer = await fetchPortfolioPage(url, body: body)
            guard let root = answer.page,
                  let data = root["data"] as? [String: Any],
                  let tokens = data["tokens"] as? [[String: Any]] else {
                // Only on the FIRST page, and only for a status that says the
                // body itself was rejected — see `fetchPortfolioPage`.
                refused = !reached && (400...499).contains(answer.status) && answer.status != 429
                break
            }
            reached = true
            out += tokens
            guard let next = data["pageKey"] as? String, !next.isEmpty else { break }
            pageKey = next
        }
        return (out, reached, refused)
    }

    /// One Portfolio page, retried on a rate limit or a transient server drop
    /// (2026-07-17). The key is shared across every user on Alchemy's free
    /// tier, so a 429 is a normal, self-healing condition — treating it like a
    /// hard failure is exactly what made a pinned wallet's card vanish on Home
    /// for one user while it loaded fine for another (same code, different
    /// luck). Retries a 429, a 5xx, or a transport drop (status 0) with a short
    /// backoff; a 400/401 (bad request / bad key) won't self-heal, so it fails
    /// fast. Total added wait is bounded (~2s worst case) so an offline device
    /// still falls through to the last-known card quickly rather than hanging.
    ///
    /// The STATUS rides out with the page because the caller has to
    /// tell a refusal from an outage: a 4xx that is not a 429 is the endpoint
    /// understanding the body and rejecting it — the shape that means one of
    /// the chains named in it is not served — while a 0, a 429 or a 5xx is
    /// only "not now", and treating those the same would have the read probe
    /// every chain one by one on a train.
    private static func fetchPortfolioPage(_ url: String, body: [String: Any])
        async -> (page: [String: Any]?, status: Int) {
        let backoff: [UInt64] = [500_000_000, 1_500_000_000]   // 0.5s, then 1.5s
        var last = 0
        for attempt in 0...backoff.count {
            let (json, status) = await IngestSupport.postJSONStatus(url, body: body)
            last = status
            if let root = json as? [String: Any] { return (root, status) }
            let retriable = status == 429 || status == 0 || (500...599).contains(status)
            guard retriable, attempt < backoff.count else { return (nil, status) }
            try? await Task.sleep(nanoseconds: backoff[attempt])
        }
        return (nil, last)
    }

    /// Prices the Solana holdings the Portfolio endpoint left unpriced.
    ///
    /// Measured 2026-07-16: `withPrices` prices EVM tokens inline, but on Solana
    /// it prices native SOL and nothing else — two different wallets, 100 tokens
    /// each, exactly one priced. Alchemy DOES know the SPL prices; that endpoint
    /// just doesn't join them. So the mints go back out through the Prices
    /// endpoint, which answers them (USDC $0.9999, JUP $0.2016). Without this a
    /// Solana wallet's treemap shows SOL alone and reads as "holds only SOL" —
    /// false, and exactly the kind of false the honesty rule is pointed at.
    ///
    /// Capped at 25 mints per request (its documented limit, measured: a 26th
    /// errors the call) and 100 in total — a treemap's top 5 is long since
    /// decided by then, and an unbounded fan-out over a whale's junk-token tail
    /// would spend a rate limit the transfer sync shares. The cap is applied in
    /// the order the API returned, NOT by iterating a Set: a wallet just over
    /// 100 mints (the test wallet returns exactly 100) would otherwise price an
    /// arbitrary subset each pass — Swift's Set order is seeded per process —
    /// and its treemap cells would come and go with the holdings unchanged.
    ///
    /// Each wallet's mints apart, on its own circuit (`backstopPrices`'
    /// rule): one request carrying several wallets' tokens says they are one
    /// person's. A mint two wallets hold is asked once, with the first.
    private static func priceSPL(_ candidates: [Candidate]) async -> [Candidate] {
        var seen = Set<String>()
        var asks: [(owner: String, mints: [String])] = []
        for c in candidates where c.network == "solana-mainnet" && c.price == nil && !c.priced {
            guard let mint = c.contract, seen.count < 100, seen.insert(mint).inserted else { continue }
            let owner = c.owner.lowercased()
            if let i = asks.firstIndex(where: { $0.owner == owner }) {
                asks[i].mints.append(mint)
            } else {
                asks.append((owner, [mint]))
            }
        }
        guard !asks.isEmpty else { return candidates }
        let url = "https://api.g.alchemy.com/prices/v1/\(IngestSupport.alchemyKey)/tokens/by-address"

        let answers = await IngestSupport.boundedGather(asks, maxConcurrent: 4) { ask in
            await IngestSupport.$torIsolation.withValue(ask.owner) {
                var found: [String: Double] = [:]
                for chunk in stride(from: 0, to: ask.mints.count, by: 25).map({
                    Array(ask.mints[$0..<min($0 + 25, ask.mints.count)])
                }) {
                    let body: [String: Any] = [
                        "addresses": chunk.map { ["network": "solana-mainnet", "address": $0] },
                    ]
                    guard let root = await IngestSupport.postJSON(url, body: body) as? [String: Any],
                          let data = root["data"] as? [[String: Any]] else { continue }
                    for entry in data {
                        guard let address = entry["address"] as? String,
                              let price = firstPrice(entry["prices"]), price > 0 else { continue }
                        found[address] = price
                    }
                }
                return found
            }
        }
        let found = answers.reduce(into: [String: Double]()) { $0.merge($1) { first, _ in first } }
        guard !found.isEmpty else { return candidates }

        return candidates.map { c in
            guard c.price == nil, let contract = c.contract,
                  let price = found[contract] else { return c }
            var priced = c
            priced.price = price
            return priced
        }
    }

    /// Fills any candidate STILL unpriced after Alchemy — an EVM token its
    /// Portfolio didn't join a price for, or an SPL mint its Prices endpoint
    /// missed — from the keyless DeFiLlama backstop (`DefiLlamaPrices`). It only ever fills `price == nil` (never overrides Alchemy) and
    /// only trusts a price at or above the confidence floor, so a token
    /// surfaces here exactly when it would otherwise be dropped by
    /// `fetchHeldTokens`' `price > 0` guard and vanish from the treemap. The
    /// whole wallet's misses go out in one batched request that doesn't ride
    /// the shared Alchemy key.
    ///
    /// **A NATIVE COIN IS ASKED FOR THROUGH ITS WRAPPED FORM.**
    /// Its row has no contract, so it used to be skipped here outright — and
    /// Alchemy answers some chains with no price at all (Robinhood: 25 rows,
    /// 0 priced, the ETH included), so the coin a wallet holds most of was
    /// the one thing guaranteed to vanish. WETH trades at ETH's price.
    private static func backstopPrices(_ candidates: [Candidate]) async -> [Candidate] {
        func priceContract(_ c: Candidate) -> String? {
            c.contract ?? wrappedNativeContract[c.network]
        }
        var seen = Set<String>()
        let unpriced = candidates.compactMap { c -> (network: String, contract: String)? in
            guard c.price == nil, !c.priced, let contract = priceContract(c),
                  seen.insert("\(c.network)|\(contract)").inserted else { return nil }
            return (network: c.network, contract: contract)
        }
        // Capped like `priceSPL` (100), in API order: a spam-heavy whale reports
        // ~180 unpriced mints, almost all junk DeFiLlama will never price, and
        // re-asking that tail on every foreground refresh is wasted work — a
        // treemap's top cells and the "across N tokens" count are long decided
        // by the first 100. Deduped first (a token held by several watched
        // wallets appears once per owner) so the cap counts distinct mints.
        guard !unpriced.isEmpty else { return candidates }
        // **ON THE WALLET'S OWN CIRCUIT (2026-12-10, improve spec item 27).**
        // A price read names tokens, never a wallet, so `TorRoute` keyed it on
        // the first contract in the URL, and the order of a dictionary's keys
        // is random per process: a cold circuit built for every price read,
        // and token lists from different wallets on different exits for no
        // reason. One owner's read rides that owner's circuit, already warm
        // from Zerion; a read for several owners keys on its URL, sorted
        // (`DefiLlamaPrices`), so one set of tokens is one circuit.
        // **EACH WALLET'S TOKENS APART (privacy pass 2026-12-18).** One
        // request carrying several wallets' rare tokens tells the price
        // service those wallets are one person's. Several owners are read
        // one by one, each on its own circuit, with only its own tokens.
        let owners = Set(candidates.map { $0.owner.lowercased() })
        let isolation = owners.count == 1 ? owners.first : nil
        func asks(_ owner: String, _ keep: (Candidate) -> Bool) -> [(network: String, contract: String)] {
            var seen = Set<String>()
            return candidates.compactMap { c in
                guard c.owner.lowercased() == owner, keep(c), let contract = priceContract(c),
                      seen.insert("\(c.network)|\(contract)").inserted else { return nil }
                return (network: c.network, contract: contract)
            }
        }
        var found: [String: DefiLlamaPrices.Priced] = [:]
        if let isolation {
            found = await IngestSupport.$torIsolation.withValue(isolation) {
                await DefiLlamaPrices.prices(for: Array(unpriced.prefix(100)))
            }
        } else {
            for owner in owners.sorted() {
                let mine = asks(owner) { $0.price == nil && !$0.priced }
                guard !mine.isEmpty else { continue }
                let part = await IngestSupport.$torIsolation.withValue(owner) {
                    await DefiLlamaPrices.prices(for: Array(mine.prefix(100)))
                }
                found.merge(part) { first, _ in first }
            }
        }

        let llamaPriced = found.isEmpty ? candidates : candidates.map { c in
            guard c.price == nil, let contract = priceContract(c),
                  let p = found["\(c.network)|\(contract)"],
                  p.confidence >= DefiLlamaPrices.confidenceFloor else { return c }
            var priced = c
            priced.price = p.price
            return priced
        }

        // Last, a pool price for what is still unpriced on a chain whose real
        // money trades only on DEXes (`DexPrices`) — gated on the pool's
        // depth, per holding, so an airdrop quoted in a one-dollar pool stays
        // out of the total.
        let dexAsk = llamaPriced.compactMap { c -> (network: String, contract: String)? in
            guard c.price == nil, !c.priced, DexPrices.network[c.network] != nil,
                  let contract = c.contract else { return nil }
            return (network: c.network, contract: contract)
        }
        guard !dexAsk.isEmpty else { return llamaPriced }
        var pools: [String: DexPrices.Priced] = [:]
        if let isolation {
            pools = await IngestSupport.$torIsolation.withValue(isolation) { await DexPrices.prices(for: dexAsk) }
        } else {
            let asked = Set(dexAsk.map { "\($0.network)|\($0.contract)" })
            for owner in owners.sorted() {
                let mine = asks(owner) { asked.contains("\($0.network)|\($0.contract ?? "")") }
                guard !mine.isEmpty else { continue }
                let part = await IngestSupport.$torIsolation.withValue(owner) { await DexPrices.prices(for: mine) }
                pools.merge(part) { first, _ in first }
            }
        }
        guard !pools.isEmpty else { return llamaPriced }
        return llamaPriced.map { c in
            guard c.price == nil, let contract = c.contract,
                  let p = pools["\(c.network)|\(contract)"],
                  p.admits(amount: c.amount) else { return c }
            var priced = c
            priced.price = p.price
            return priced
        }
    }

    #if DEBUG
    /// The `-defillamaProbe <address>` walk: for one wallet, how many held
    /// tokens Alchemy leaves unpriced and how many DeFiLlama then rescues — the
    /// backstop's whole reason to exist, measured end-to-end on a real wallet.
    /// Reuses `collectCandidates` + `priceSPL`, so it exercises the
    /// exact path `fetchHeldTokens` runs, then reports the backstop's verdict
    /// per still-unpriced mint. Reads only.
    static func backstopDiagnostic(address: String) async -> [String] {
        // Resolve ENS / `.sol` names the way the real read does, or a name
        // routes as the wrong family and the Portfolio call comes back empty.
        let resolved = await resolvedAddresses([address])
        guard let addr = resolved.first else { return ["FAILED — couldn't resolve \(address)"] }
        // Deliberately the Alchemy path (not Zerion-first `collectCandidates`) —
        // this probe measures Alchemy's coverage vs the DeFiLlama backstop, and
        // Zerion-priced candidates would make "unpriced after Alchemy" a lie.
        let (candidates, reached) = await collectCandidatesAlchemy(addresses: [addr])
        guard reached else { return ["FAILED — nothing reachable (offline / bad key)"] }
        let afterAlchemy = await priceSPL(candidates)
        let unpriced = afterAlchemy.filter { $0.price == nil && $0.contract != nil }
        var out = [String(format: "%d held token(s), %d unpriced after Alchemy",
                          candidates.count, unpriced.count)]
        guard !unpriced.isEmpty else {
            out.append("nothing for the backstop to do")
            return out
        }
        let found = await DefiLlamaPrices.prices(for: unpriced.map {
            (network: $0.network, contract: $0.contract!)
        })
        var rescued = 0, lowConf = 0, missed = 0
        for c in unpriced {
            guard let p = found["\(c.network)|\(c.contract!)"] else {
                missed += 1
                out.append("  \(c.symbol) [\(c.network)]: no DeFiLlama price")
                continue
            }
            if p.confidence >= DefiLlamaPrices.confidenceFloor {
                rescued += 1
                out.append(String(format: "  %@: $%.4f (conf %.2f) → RESCUED", c.symbol, p.price, p.confidence))
            } else {
                lowConf += 1
                out.append(String(format: "  %@: $%.4f (conf %.2f) → below floor, skipped", c.symbol, p.price, p.confidence))
            }
        }
        out.append(String(format: "backstop: %d rescued, %d low-confidence, %d unpriced",
                          rescued, lowConf, missed))
        return out
    }
    #endif

    /// The contract addresses (lowercased) the given wallets hold above the
    /// dust floor — the activity spam filter's allowlist: a received token that
    /// isn't in this set was pushed at the wallet, not chosen by it. Native
    /// coins have no contract and are never spam-filtered anyway. nil (not an
    /// empty set) when the holdings read FAILED — the caller must then fail open
    /// and land everything, or a transient hiccup would silently drop every
    /// legitimate received token (an empty set is a real "holds nothing").
    static func heldPricedContracts(addresses: [String]) async -> Set<String>? {
        guard let tokens = await fetchHeldTokens(addresses: addresses) else { return nil }
        // Each entry normalised the way its OWN family compares, because this
        // set meets BOTH now. An EVM leg's contract arrives
        // lowercased and its hex is case-insensitive, so folding case is free.
        // A Solana mint is base58, where case IS the address: lowercasing one
        // would match nothing and quietly filter every real SPL receipt out as
        // spam. The two alphabets can't collide, so one set still serves both.
        return Set(tokens.compactMap { token -> String? in
            guard let contract = token.contract else { return nil }
            return token.network == SolanaActivity.network ? contract : contract.lowercased()
        })
    }

    /// The same allowlist keyed by OWNER (lowercased address) — the approvals
    /// spam filter's shape: a fake Approval event naming wallet A
    /// must not ride on wallet B's real holding, so the pooled set isn't
    /// allowed there. Entries are normalised per family exactly like
    /// `heldPricedContracts` (EVM lowercased, Solana mints case-preserved);
    /// `refresh` derives its pooled set from this map so the two filters ride
    /// ONE Portfolio fetch.
    static func heldPricedContractsByOwner(addresses: [String])
        async -> [String: Set<String>]? {
        guard let tokens = await fetchHeldTokens(addresses: addresses) else { return nil }
        var out: [String: Set<String>] = [:]
        for token in tokens {
            guard let contract = token.contract else { continue }
            let normalized = token.network == SolanaActivity.network
                ? contract : contract.lowercased()
            out[token.owner, default: []].insert(normalized)
        }
        return out
    }

    /// What one wallet actually holds of one token — symbol, dollars and token
    /// units (2026-08-03). `WalletApprovalExposure`'s pricing half:
    /// an unlimited grant reaches all of `usd`, a capped one reaches the share
    /// its allowance covers, and a token the wallet doesn't hold reaches
    /// nothing.
    ///
    /// Rides `fetchHeldTokens`, so it is served by the SAME ten-minute
    /// `HoldingsCache` window the treemap and the spam filter already share —
    /// the exposure card costs no metered `/positions` read of its own inside a
    /// pass. nil means "we don't know", never "zero": the token is absent from
    /// a read that succeeded, absent because the read failed, or under
    /// `holdingFloor` — and a card that printed $0 for all three would rank a
    /// live unlimited grant last on the day the network was worst.
    struct HeldPosition: Sendable {
        let symbol: String
        let usd: Double
        /// nil for an entry cached before the field existed (see `HeldToken`)
        /// — enough to price an unlimited grant, not enough for a capped one.
        let amount: Double?
    }

    static func heldPosition(owner: String, network: String, contract: String)
        async -> HeldPosition? {
        guard let tokens = await fetchHeldTokens(addresses: [owner]) else { return nil }
        // Normalised per family like every sibling here: EVM lowercased, Solana
        // mints case-PRESERVED (base58 is case-sensitive — lowercasing folds
        // distinct mints together).
        let solana = network == SolanaActivity.network
        let wanted = solana ? contract : contract.lowercased()
        return tokens.first { token in
            guard let c = token.contract, token.network == network,
                  WalletWatch.sameAddress(token.owner, owner) else { return false }
            return (solana ? c : c.lowercased()) == wanted
        }.map { HeldPosition(symbol: $0.symbol, usd: $0.usd, amount: $0.amount) }
    }

    /// The NON-spam NFT contracts each wallet holds, keyed "address|network"
    /// (2026-07-15) — the NFT spam filter's allowlist, the sibling of
    /// `heldPricedContracts`. Alchemy's `getContractsForOwner` flags each held
    /// contract `isSpam`; a received NFT whose contract isn't among the wallet's
    /// non-spam holdings on that chain was an airdrop pushed at you. A KEY being
    /// present means that (address, chain) was read successfully — a missing key
    /// is "couldn't read", so the caller fails OPEN (an NFT on an unread chain
    /// is never dropped).
    /// A PROJECTION of `WalletNFTShelf.collections` since 2026-08-15,
    /// not a read of its own — same endpoint, same five chains, same
    /// "address|network" keys, same fail-open contract, and now the same cached
    /// bytes the NFT picker draws its list from. The response has always
    /// carried each collection's name, artwork and held count; this arm keeps
    /// the two fields it needs and the picker keeps the rest, so opening the
    /// picker costs no request. See that file's header for why the shelf could
    /// only come back on those terms.
    static func ownedNFTContracts(addresses: [String]) async -> [String: Set<String>] {
        await WalletNFTShelf.collections(addresses: addresses)
            .mapValues { Set($0.lazy.filter { !$0.isSpam }.map(\.contract)) }
    }

    /// The collections OpenSea has SAFELISTED, as `NFTPickKey` keys, flattened
    /// across every watched wallet (2026-08-26).
    ///
    /// A THIRD projection of the same cached `WalletNFTShelf.collections` bytes
    /// `ownedNFTContracts` and the picker already share — no request of its own,
    /// which is the only reason this signal is worth having at all.
    ///
    /// FLAT rather than per-wallet on purpose: safelisting is a property of the
    /// COLLECTION, not of who holds it, so keying it per owner would be a
    /// narrower claim than the fact supports. Contrast `ownedNFTContracts`,
    /// whose whole content is "does THIS wallet hold it".
    ///
    /// A failed read contributes nothing rather than a wrong keep — the empty
    /// set is the safe direction for a rung that can only add rows.
    static func verifiedNFTKeys(addresses: [String]) async -> Set<String> {
        var out: Set<String> = []
        for (key, collections) in await WalletNFTShelf.collections(addresses: addresses) {
            // The map is keyed "address|network" and a pick key is
            // "network|contract" — different shapes for different questions, so
            // the network is taken from the OWNER key rather than assumed.
            guard let network = key.split(separator: "|", maxSplits: 1,
                                          omittingEmptySubsequences: false)
                                   .map(String.init).last, !network.isEmpty else { continue }
            for c in collections where c.isVerified {
                out.insert(NFTPickKey.make(network: network, contract: c.contract))
            }
        }
        return out
    }

    /// How many transaction receipts one pass will buy to answer "did you send
    /// this?".
    ///
    /// A budget rather than a limit on what is judged: reads are keyless (the
    /// measured public RPC pool, zero Alchemy credits) and paced, but a wallet
    /// being carpet-bombed could otherwise ask for dozens in one foreground.
    /// **Overflow is KEPT, not dropped** — the fail-open direction every arm of
    /// this filter takes, and the honest consequence is stated rather than
    /// hidden: a wallet taking more than this many NFTs in a single pass sees
    /// the excess until Alchemy's own `isSpam` catches up on the next one.
    private static let nftReceiptBudget = 24

    /// One (network, hash, address) whose receipt this pass needs. A top-level
    /// value type rather than a local struct, mirroring `WalletGas.Job` — it
    /// crosses into a task group, and a type that crosses concurrency domains
    /// should be one the compiler can see.
    private struct NFTReceiptJob {
        let network: String
        let hash: String
        let address: String
    }

    /// The budget, for `-nftOriginProbe` to print. Exposed rather than
    /// re-spelled in the probe: a probe quoting its own copy of a number can
    /// report a bound the app is not actually keeping.
    static var nftReceiptBudgetForProbe: Int { nftReceiptBudget }

    /// Which of this pass's received-NFT transactions the wallet actually SENT,
    /// keyed "network|hash|address" (2026-08-26).
    ///
    /// One `eth_getTransactionReceipt` per candidate on the same measured
    /// public hosts `WalletGas` already reads — keyless, so this costs no
    /// Alchemy credits — and the verdict comes from `WalletUserOps.attribution`
    /// rather than a bare `receipt.from == you`, which is wrong for every smart
    /// account: a 4337 bundle is sent by a bundler and a Safe transaction by an
    /// owner, so the naive test would call a mint you paid for somebody else's.
    /// `.paid` and `.sponsored` both mean the wallet is the ACTOR (a sponsored
    /// operation is still one you signed); only `.notYours` is somebody else.
    ///
    /// A hash absent from the returned map is one whose receipt could not be
    /// read, which the caller reads as "keep" — the nil-means-fail-open
    /// contract `ownedNFTContracts` already established.
    ///
    /// Candidates are scanned from `fresh` rather than from the folded groups,
    /// so an NFT PURCHASE that swap-folding will consume costs one wasted read.
    /// Deliberate: re-deriving the swap test here to save it would put a second
    /// copy of that rule in the file, and a rule with two copies drifts.
    @MainActor
    private static func nftSignatures(fresh: [Leg],
                                      ownedNFTs: [String: Set<String>],
                                      pickedNFTs: [String: Set<String>],
                                      verifiedNFTs: Set<String>,
                                      knownGood: [String: Set<String>]) async -> [String: Bool] {
        var candidates: [NFTReceiptJob] = []
        var seen = Set<String>()
        for leg in fresh where leg.received && WalletNFTOrigin.isNFT(leg.category) {
            guard !leg.hash.isEmpty else { continue }
            let owner = leg.address.lowercased()
            let verdict = WalletNFTOrigin.verdict(
                WalletNFTOrigin.Leg(network: leg.chain.network, category: leg.category,
                                    contract: leg.contract,
                                    counterparty: (leg.t["from"] as? String)),
                ownedContracts: ownedNFTs["\(owner)|\(leg.chain.network)"],
                picked: pickedNFTs[owner] ?? [],
                verified: verifiedNFTs,
                knownGood: knownGood[owner] ?? [],
                signed: nil)
            // Only the undecided cost a read. Every free rung has already had
            // its say, so this count is exactly "the NFT rows that would reach
            // the feed today" — which is the number being complained about.
            guard verdict == .askWhoSent else { continue }
            let key = "\(leg.chain.network)|\(leg.hash)|\(owner)"
            guard seen.insert(key).inserted else { continue }
            candidates.append(NFTReceiptJob(network: leg.chain.network,
                                            hash: leg.hash, address: owner))
        }
        guard !candidates.isEmpty else { return [:] }
        let budgeted = Array(candidates.prefix(nftReceiptBudget))
        let answers = await IngestSupport.boundedGather(budgeted, maxConcurrent: 4) { c -> (String, Bool)? in
            guard let sent = await nftTransactionWasSent(network: c.network, hash: c.hash,
                                                         address: c.address) else { return nil }
            return ("\(c.network)|\(c.hash)|\(c.address)", sent)
        }
        // `uniquingKeysWith` rather than `uniqueKeysWithValues`, which TRAPS on a
        // duplicate: `seen` already makes the keys unique, and a wallet refresh
        // is the wrong place to find out that an invariant slipped.
        return Dictionary(answers.compactMap { $0 }, uniquingKeysWith: { first, _ in first })
    }

    /// How many receipts one pass buys to ask who sent an outbound token leg.
    /// Overflow is left UNKNOWN, which never flags; a verdict is kept, so the
    /// next pass spends its budget on the legs this one did not reach.
    private static let sendReceiptBudget = 24

    private static func sendKey(_ leg: Leg) -> String {
        "\(leg.chain.network)|\(leg.hash.lowercased())|\(leg.address.lowercased())"
    }

    private static func sendKey(_ job: NFTReceiptJob) -> String {
        "\(job.network)|\(job.hash)|\(job.address)"
    }

    /// Which outbound token legs the wallet itself sent, keyed by `sendKey`
    /// (2026-11-19): the fake-transfer rule's third half.
    ///
    /// Asked only of a leg the token test cannot clear
    /// (`WalletSafety.couldBeFakeOutbound`) and of a row already wearing the
    /// flag, so a wallet nobody is spamming buys no read. One keyless
    /// `eth_getTransactionReceipt` each, the pool `nftSignatures` reads. A
    /// receipt never changes, so a verdict is kept (`SendVerdicts`) and asked
    /// once per phone. A key absent from the map is a receipt nobody read.
    @MainActor
    private static func sendSignatures(context: ModelContext, legs: [Leg],
                                       heldPriced: Set<String>?,
                                       knownGood: [String: Set<String>]) async -> [String: Bool] {
        var wanted: [NFTReceiptJob] = []
        for leg in legs where !leg.received && !leg.hash.isEmpty {
            // A send to a look-alike is asked about whatever it moved.
            guard WalletSafety.isSentToLookalike(counterparty(of: leg.t, received: false),
                                                 knownGood: knownGood[leg.address.lowercased()] ?? [], sentByWallet: false)
                    || WalletSafety.couldBeFakeOutbound(contract: leg.contract, category: leg.category,
                                                        held: heldPriced, pricedUSD: leg.pricedUSD,
                                                        priceWasRead: leg.priceWasRead)
            else { continue }
            wanted.append(NFTReceiptJob(network: leg.chain.network, hash: leg.hash.lowercased(),
                                        address: leg.address.lowercased()))
        }
        // The rows already flagged, whether or not this pass re-read them: a
        // send called fake last month is outside every read window.
        wanted += flaggedSends(context: context).map(\.job)
        var out: [String: Bool] = [:]
        var jobs: [NFTReceiptJob] = []
        var seen = Set<String>()
        for job in wanted {
            let key = sendKey(job)
            guard seen.insert(key).inserted else { continue }
            if let kept = SendVerdicts.shared[key] { out[key] = kept; continue }
            guard WalletApprovals.readsReceipts(network: job.network) else { continue }
            jobs.append(job)
        }
        guard !jobs.isEmpty else { return out }
        let budgeted = Array(jobs.prefix(sendReceiptBudget))
        let answers = await IngestSupport.boundedGather(budgeted, maxConcurrent: 4) { job -> (String, Bool)? in
            guard let sent = await sendWasYours(network: job.network, hash: job.hash,
                                                address: job.address) else { return nil }
            return (sendKey(job), sent)
        }
        for case let (key, sent)? in answers {
            out[key] = sent
            SendVerdicts.shared[key] = sent
        }
        SendVerdicts.shared.save()
        return out
    }

    /// Every landed transfer wearing the fake-transfer flag, with the
    /// transaction it names read back off the row: the hash and the network
    /// from its explorer link, the wallet from `walletAddress`.
    @MainActor
    private static func flaggedSends(context: ModelContext) -> [(thing: Thing, job: NFTReceiptJob)] {
        let flagged = (try? context.fetch(FetchDescriptor<Thing>(predicate: #Predicate {
            $0.source == "Wallet" && $0.securityFlag != nil
        }))) ?? []
        return flagged.compactMap { thing in
            guard thing.isLive, thing.hasSecurityFlag("spam"),
                  let address = thing.walletAddress?.lowercased(),
                  let sent = sentTransaction(of: thing) else { return nil }
            return (thing, NFTReceiptJob(network: sent.network, hash: sent.hash, address: address))
        }
    }

    /// The transaction a landed row names, read back off its explorer link.
    static func sentTransaction(of thing: Thing) -> (network: String, hash: String)? {
        guard let hash = MoneyReceipt.txHash(inLink: thing.content),
              let chain = allChains.first(where: { thing.content.hasPrefix($0.explorer) }) else { return nil }
        return (chain.network, hash)
    }

    /// What a landed send's receipt said, if it was read before.
    @MainActor
    static func keptVerdict(_ sent: (network: String, hash: String), address: String) -> Bool? {
        SendVerdicts.shared[sendKey(NFTReceiptJob(network: sent.network, hash: sent.hash.lowercased(), address: address))]
    }

    /// The same, read now and kept.
    @MainActor
    static func readVerdict(_ sent: (network: String, hash: String), address: String) async -> Bool? {
        guard let yours = await sendWasYours(network: sent.network, hash: sent.hash, address: address) else { return nil }
        SendVerdicts.shared[sendKey(NFTReceiptJob(network: sent.network, hash: sent.hash.lowercased(), address: address))] = yours
        return yours
    }

    /// Takes the fake-transfer flag off a send that was yours (user,
    /// 2026-11-19: "i have things listed as fake transfers but i did send
    /// them"). On a receipt saying the wallet sent it, or on a network with
    /// no receipt to read, where the rule can flag nothing and a flag from
    /// the two-half rule has no evidence left under it.
    @MainActor
    @discardableResult
    private static func unflagOwnSends(context: ModelContext, sendSigned: [String: Bool]) -> Int {
        var cleared = 0
        for (thing, job) in flaggedSends(context: context)
        where sendSigned[sendKey(job)] == true || !WalletApprovals.readsReceipts(network: job.network) {
            thing.removeSecurityFlag("spam")
            cleared += 1
        }
        if cleared > 0 { _ = context.saveHonestly() }
        return cleared
    }

    /// Whether `address` acted in transaction `hash` on `network`: nil when
    /// the receipt could not be read, and nil is never false. A Safe's own
    /// execution counts, which `nftTransactionWasSent` does not ask.
    static func sendWasYours(network: String, hash: String, address: String) async -> Bool? {
        guard let receipt = await WalletApprovals.rpcRead(
                network: network, method: "eth_getTransactionReceipt",
                params: [hash]) as? [String: Any] else { return nil }
        return WalletUserOps.walletActed(
            logs: (receipt["logs"] as? [[String: Any]]) ?? [],
            from: receipt["from"] as? String, wallet: address)
    }

    /// Whether `address` sent transaction `hash` on `network` — nil when the
    /// receipt could not be read at all.
    ///
    /// The nil and the false are DIFFERENT ANSWERS and the split is the whole
    /// point: nil is "we don't know", which keeps the row, and false is
    /// "somebody else sent it", which drops it. Collapsing them would turn a
    /// flaky RPC host into a silent spam filter — the mistake
    /// `ownedNFTContracts` already refuses to make one rung above.
    ///
    /// Internal rather than private so `-nftOriginProbe` reads through the SAME
    /// function the ingest does; a probe with its own copy of the read is a
    /// probe that can report a health the app never had.
    static func nftTransactionWasSent(network: String, hash: String,
                                      address: String) async -> Bool? {
        guard let receipt = await WalletApprovals.rpcRead(
                network: network, method: "eth_getTransactionReceipt",
                params: [hash]) as? [String: Any] else { return nil }
        return WalletUserOps.wasSentByWallet(
            logs: (receipt["logs"] as? [[String: Any]]) ?? [],
            from: receipt["from"] as? String, wallet: address)
    }

    /// Alchemy network ids → the Dexscreener chain slugs TokenChart routes
    /// on (the inverse of TokenChart's own alchemyNetwork table).
    private static let chainSlug: [String: String] = [
        "eth-mainnet": "ethereum", "base-mainnet": "base", "arb-mainnet": "arbitrum",
        "opt-mainnet": "optimism", "matic-mainnet": "polygon",
        // Measured 2026-08-28: GeckoTerminal AND Dexscreener both spell these
        // "monad" and "hyperevm" — note HyperEVM's slug is NOT Alchemy's
        // `hyperliquid` id, and GeckoTerminal carries a separate `hyperliquid`
        // network (the L1) that would route a HyperEVM token's chart at the
        // wrong book.
        "hyperliquid-mainnet": "hyperevm", "monad-mainnet": "monad",
        // Measured 2026-09-16: Dexscreener lists WLD's pairs under
        // `worldchain`; GeckoTerminal spells the same chain `world-chain`,
        // which `TokenChart.geckoTerminalNetwork` translates.
        "worldchain-mainnet": "worldchain",
        // Solana rides free: both chart tiers `TokenChart` falls through
        // (GeckoTerminal, then Dexscreener) spell it "solana", so an SPL cell's
        // tap opens a real chart the same way an ERC-20 cell's does.
        "solana-mainnet": "solana",
    ]

    /// Each chain's wrapped-native contract (2026-07-21) — a native coin
    /// (ETH, MATIC, SOL) holds no token address of its own, but its wrapped
    /// form trades on the same pools at the same price, so a native
    /// holdings cell can open a real chart through it instead of dead-ending
    /// on the Wallet screen — and the backstop prices an unpriced native coin
    /// through it (`backstopPrices`). `robinhood-mainnet` has no
    /// `chainSlug` entry (no Dexscreener coverage), so it stays routeless.
    /// A native coin's chart route by SYMBOL, for cells drawn
    /// from a last reading, which keeps symbols and dollars only. Each is the
    /// wrapped token on its home chain, from `wrappedNativeContract` and
    /// `CoinFollow.wrapped` (WBTC for BTC); a symbol the map never names stays
    /// routeless.
    private static let nativeRoute: [String: String] = [
        "ETH": "ethereum:0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2",
        "BTC": "ethereum:0x2260fac5e5542a773aa44fbcfedf7c193bc2c599",
        "POL": "polygon:0x0d500b1d8e8ef31e21c99d1db9a6444d3adf1270",
        "MATIC": "polygon:0x0d500b1d8e8ef31e21c99d1db9a6444d3adf1270",
        "HYPE": "hyperevm:0x5555555555555555555555555555555555555555",
        "MON": "monad:0x3bd359c1119da7da1d913d1c4d2b7c461115433a",
        "SOL": "solana:So11111111111111111111111111111111111111112",
    ]

    private static let wrappedNativeContract: [String: String] = [
        "eth-mainnet": "0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2",
        "base-mainnet": "0x4200000000000000000000000000000000000006",
        "arb-mainnet": "0x82af49447d8a07e3bd95bd0d56f35241523fbab1",
        "opt-mainnet": "0x4200000000000000000000000000000000000006",
        "matic-mainnet": "0x0d500b1d8e8ef31e21c99d1db9a6444d3adf1270",
        // Both read back off their own chain via `symbol()` (2026-08-28) —
        // WHYPE and WMON — rather than taken from a docs page: Monad's widely
        // quoted `0x760A…5701` is the TESTNET deployment and answers nothing
        // on mainnet, which would have left every MON cell chartless with no
        // error anywhere.
        "hyperliquid-mainnet": "0x5555555555555555555555555555555555555555",
        "monad-mainnet": "0x3bd359c1119da7da1d913d1c4d2b7c461115433a",
        // World Chain is OP-stack, so WETH sits at the predeploy — read back
        // off the chain via `symbol()` (2026-09-16, "WETH"), not assumed.
        "worldchain-mainnet": "0x4200000000000000000000000000000000000006",
        // Robinhood's WETH (2026-09-19) — Alchemy's metadata names
        // it WETH and DeFiLlama prices it at ETH's price (0.99 confidence).
        // It is here for the native backstop, not a chart: Robinhood has no
        // `chainSlug`, so its cells stay routeless.
        "robinhood-mainnet": "0x0bd7d308f8e1639fab988df18a8011f41eacad73",
        // Base58 is case-SENSITIVE (project rule) — never lowercase this one.
        "solana-mainnet": "So11111111111111111111111111111111111111112",
    ]

    /// A step-by-step trace of the holdings path for DiagnosticsScreen — the
    /// same call `topHoldings` makes, reporting each step's real result so a
    /// screenshot says WHY the treemap is (or isn't) on Home. Distinguishes an
    /// unreachable API from a wallet that simply holds nothing priced (all
    /// airdrop spam) — the latter is correct-but-empty, not a failure.
    @MainActor
    /// One read through the REAL cached path (`fetchHeldTokens`), for
    /// `-holdingsWindowProbe`. Deliberately not `holdingsDiagnostic`, which
    /// issues its own direct call and so would exercise none of the window —
    /// a probe that asked differently than the real read would prove nothing.
    static func holdingsWindowRead() async -> String {
        let watched = WalletStore.shared.addresses.map(\.address)
        guard !watched.isEmpty else { return "no followed address" }
        let addresses = await resolvedAddresses(watched)
        guard let tokens = await fetchHeldTokens(addresses: addresses) else {
            return "nothing reached"
        }
        return "\(tokens.count) priced tokens"
    }

    static func holdingsDiagnostic() async -> [String] {
        var out: [String] = []
        let watched = WalletStore.shared.addresses.map(\.address)
        guard !watched.isEmpty else { return ["No followed address"] }
        let addresses = await resolvedAddresses(watched)
        let evm = evmOnly(addresses)
        out.append("Resolved \(addresses.count)/\(watched.count) address(es) — \(evm.count) EVM, \(addresses.count - evm.count) Solana")
        guard !addresses.isEmpty else {
            out.append("FAIL address/ENS/.sol resolution — nothing to query")
            return out
        }

        // Routed by shape, exactly as `fetchHeldTokens` does — a diagnostic that
        // asked differently than the real read would be worse than none.
        let routed = addresses.map { (address: $0, networks: networks(for: $0).filter(alchemyNetworks.contains)) }
                              .filter { !$0.networks.isEmpty }
        guard !routed.isEmpty else {
            out.append("FAIL every followed address's chains are switched off")
            return out
        }
        // One wallet per request, as the real read asks (privacy pass
        // 2026-12-18): a single body listing every followed wallet told
        // Alchemy they were one person's.
        let url = "https://api.g.alchemy.com/data/v1/\(IngestSupport.alchemyKey)/assets/tokens/by-address"
        var tokens: [[String: Any]] = []
        var answered = false
        for one in routed {
            let body: [String: Any] = [
                "addresses": [["address": one.address, "networks": one.networks]],
                "withMetadata": true, "withPrices": true,
            ]
            guard let root = await IngestSupport.postJSON(url, body: body) as? [String: Any],
                  let data = root["data"] as? [String: Any],
                  let some = data["tokens"] as? [[String: Any]] else { continue }
            answered = true
            tokens += some
        }
        guard answered else {
            out.append("FAIL Portfolio API unreachable (no 200 JSON) — key or network")
            return out
        }
        let priced = tokens.filter { (firstPrice($0["tokenPrices"]) ?? 0) > 0 }.count
        let solTokens = tokens.filter { ($0["network"] as? String) == "solana-mainnet" }.count
        out.append("Tokens returned: \(tokens.count) (\(solTokens) Solana), priced inline: \(priced)")
        if solTokens > 0 {
            out.append("Solana: inline prices cover native SOL only — SPL prices come from the separate Prices call")
        }
        let groups = await topHoldingsByWallet()
        if !groups.isEmpty {
            for g in groups {
                out.append("OK \(g.label): \(g.cells.count) cells — \(g.cells.joined(separator: ", "))")
            }
        } else if priced == 0 && solTokens == 0 {
            out.append("Empty (correct): nothing priced held — only unpriced/airdrop tokens")
        } else {
            out.append(String(format: "Empty: %d priced token(s), all under the $%.2f floor (dust/spam)", priced, holdingFloor))
        }
        return out
    }

    private static func firstPrice(_ raw: Any?) -> Double? {
        guard let arr = raw as? [[String: Any]], let first = arr.first else { return nil }
        // `.isFinite`: `Double("1e400")` returns `.infinity`, not nil, so an
        // absurd/malformed price string would otherwise pass straight through.
        if let s = first["value"] as? String, let d = Double(s), d.isFinite { return d }
        if let d = first["value"] as? Double, d.isFinite { return d }
        return nil
    }

    static func hexToDouble(_ hex: String) -> Double {
        var s = hex.lowercased(); if s.hasPrefix("0x") { s.removeFirst(2) }
        var v = 0.0
        for c in s { guard let d = c.hexDigitValue else { return v }; v = v * 16 + Double(d) }
        return v
    }

    /// A treemap cell's area weight from a USD value, in a guaranteed-safe Int
    /// range. `Int(Double)` TRAPS on a non-finite or oversized value, and these
    /// USD numbers are built from untrusted on-chain data: a spam/airdrop
    /// token's bogus price string parses to `.infinity` (Swift's `Double(_:)`
    /// overflows to inf, it does NOT return nil), and a giant balance hex
    /// overflows `hexToDouble` to a huge/inf Double — either sails past the
    /// `usd >= holdingFloor` gate (inf and huge finite both compare `>=`) and,
    /// because inf sorts to the top, is guaranteed into the top-5 cells. A raw
    /// `Int(usd.squareRoot() * 10)` was therefore a launch crash for any wallet
    /// holding one such token, and — since the value is persisted in the
    /// last-known sample — it replayed on every later cold launch. Clamp so a
    /// bad value degrades to a small cell instead of killing the process.
    /// A held token's chart route ("base:0x…") off one of its contract
    /// keys (`HiddenTokens.contractKey`): a contract charts itself, a native
    /// coin its wrapped token; nil on a network no chart routes.
    static func route(forPartKey key: String) -> String? {
        let bits = key.split(separator: ":", maxSplits: 1).map(String.init)
        guard bits.count == 2, let slug = chainSlug[bits[0]] else { return nil }
        if bits[1] != "native" { return "\(slug):\(bits[1])" }
        return wrappedNativeContract[bits[0]].map { "\(slug):\($0)" }
    }

    static func treemapWeight(_ usd: Double) -> Int {
        let scaled = usd.squareRoot() * 10
        guard scaled.isFinite else { return 1 }
        return max(1, Int(min(scaled, 1_000_000)))
    }

    /// A hex quantity as an Int, clamped to a safe range. `Int(Double)` traps
    /// on a non-finite or oversized value, and these hex strings come from
    /// untrusted on-chain data / the flaky public RPCs the wallet reads — a
    /// malformed or adversarial response must degrade, not kill the process.
    /// Used for block numbers, log indices, and the like where a plain
    /// `Int(hexToDouble(...))` would be a crash on bad input. The cap (9e15) is
    /// far above any real block number yet below 2^53, so `Int(_:)` is exact.
    static func hexToInt(_ hex: String) -> Int {
        let v = hexToDouble(hex)
        guard v.isFinite, v >= 0 else { return 0 }
        return v < 9_000_000_000_000_000 ? Int(v) : 9_000_000_000_000_000
    }

    /// The treemap/holdings label for a token symbol.
    ///
    /// Note what the filter does NOT do: `isLetter` is true for Cyrillic and
    /// Greek, so a confusable symbol passes through untouched and paints
    /// "ÚЅDС" across a treemap cell at display size — the spoof in
    /// a bigger font than the row that started the hunt. That warning is
    /// added in `treemapCells`, NOT here: this return value is an IDENTITY,
    /// not a label — it keys `bySymbol`, `routeBySymbol`, and the holdings
    /// snapshot persisted in each `WalletStore.ValueSample`. Marking it here
    /// renamed the token in the record, so a holding sampled before the
    /// marker and after it read as one position vanishing and another
    /// appearing (caught in review, 2026-07-21).
    private static func clean(_ symbol: String) -> String {
        let up = symbol.uppercased().filter { $0.isLetter || $0.isNumber }
        return up.isEmpty ? "TOKEN" : String(up.prefix(6))
    }

    /// Compact amount: 1,240 · 0.53 · 0.00042. Shared with `SolanaActivity`,
    /// whose titles sit beside these in the same feed and must round alike.
    static func format(_ v: Double) -> String {
        if v == 0 { return "0" }
        if v >= 1000 {
            // `%.0f`, not `Int(v)`: the formatter returns nil exactly for
            // NaN/inf, and `Int(v)` would then trap on that same value.
            return whole.string(from: NSNumber(value: v)) ?? String(format: "%.0f", v)
        }
        if v >= 1 { return String(format: "%.2f", v) }
        return String(format: "%.4f", v)
    }

    /// ONE formatter, not one per call (PERF): `format` titles every
    /// wallet and Solana row in the feed, so this ran per row per render for
    /// any amount over a thousand. Thread-safe for formatting since iOS 7,
    /// never mutated after this.
    private static let whole: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return f
    }()
}

#if DEBUG
extension WalletIngest {
    /// The mark in every hash and ref the crypto sample lands under; the
    /// refs are the same on every launch, so a relaunch adds no second set.
    static let txSampleMark = "0x7e57a5"

    /// **`-txCryptoSample YES` (steady rows, 2026-12-10).** A crypto day set
    /// built through the ingest's OWN row builders (`thing(from:)`,
    /// `swapThing`, `zerionTransferDict`), so the rows carry the titles,
    /// fields and refs a real Zerion or Alchemy pass writes: NFT mints, a
    /// swap's money-less leg on its own transaction, sends to a named
    /// address, a stranger's zero-quantity arrival. Approvals and Aztec's
    /// private receives are written in their stores' own shapes
    /// (`WalletApprovals`, `PrivateActivity.landAztecReceived`). DEBUG only.
    @MainActor
    static func txCryptoSample(wallet: String, now: Date = .now) -> [Thing] {
        guard let base = allChains.first(where: { $0.network == "base-mainnet" }) else { return [] }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        func at(_ day: Int, _ hour: Double) -> Date {
            let start = calendar.date(byAdding: .day, value: -day, to: today) ?? today
            // Today's rows stay before now.
            return day == 0 ? min(now.addingTimeInterval(-60 * (12 - hour)), start.addingTimeInterval(hour * 3600))
                            : start.addingTimeInterval(hour * 3600)
        }
        var n = 0
        func hash() -> String { n += 1; return txSampleMark + String(format: "%058x", n) }
        let accountless = "0x7e57a5000000000000000000000000000000acc1"
        let names = [accountless: "accountless.eth"]
        let usdc = "0x833589fcd6edb6e08f4c7c32d4f71b54bda02913"
        let dai = "0x50c5725949a6f0c72e6c4a641f24049a917db0cb"
        let tac = "0x7e57a5000000000000000000000000000000ac01"
        let aBasUSDC = "0x4e65fe4dba92790696d040ac24aa414708f5c0ab"
        let aerodromeRouter = "0xcf77a3ba9a5ca399b7c97c74d54e5b1beb874e43"
        var out: [Thing] = []

        func zerion(_ h: String, _ received: Bool, _ symbol: String, _ contract: String?, _ amount: Double,
                    _ counterparty: String?, _ when: Date, op: String, usd: Double?) -> [String: Any] {
            zerionTransferDict(ZerionAPI.Transfer(hash: h, network: base.network, received: received, symbol: symbol,
                                                  contract: contract, amount: amount, counterparty: counterparty,
                                                  when: when, operationType: op, applicationName: nil,
                                                  valueUSD: usd, feeUSD: received ? nil : 0.01))
        }
        func leg(_ t: [String: Any], _ received: Bool) -> Leg {
            Leg(t: t, chain: base, received: received, ref: "wallet:\(t["uniqueId"] as? String ?? "")", address: wallet)
        }
        func transfer(_ t: [String: Any], received: Bool) {
            let ref = "wallet:\(t["uniqueId"] as? String ?? hash())"
            if let thing = thing(from: t, chain: base, received: received, ref: ref, address: wallet, names: names) {
                out.append(thing)
            }
        }
        /// An NFT leg as Alchemy's NFT read returns it: no asset, no value.
        func nft(_ h: String, received: Bool, from: String, when: Date) -> [String: Any] {
            ["hash": h, "category": "erc1155", received ? "from" : "to": from,
             "uniqueId": "\(h):log:\(n)", "metadata": ["blockTimestamp": IngestSupport.isoString(when)],
             "rawContract": ["address": "0x7e57a5000000000000000000000000000000f7f7"]]
        }
        func mint(_ when: Date) {
            let h = hash()
            transfer(["hash": h, "category": "erc721", "from": "0x0000000000000000000000000000000000000000",
                      "tokenId": "0x\(String(n, radix: 16))", "uniqueId": "\(h):log:0",
                      "metadata": ["blockTimestamp": IngestSupport.isoString(when)],
                      "rawContract": ["address": "0x7e57a5000000000000000000000000000000f7f7"]], received: true)
        }
        func swap(_ sold: (String, String?, Double, Double?), _ bought: (String, String?, Double, Double?),
                  router: String, when: Date, bareLeg: String? = nil) {
            let h = hash()
            let sent = leg(zerion(h, false, sold.0, sold.1, sold.2, router, when, op: "trade", usd: sold.3), false)
            let got = leg(zerion(h, true, bought.0, bought.1, bought.2, router, when, op: "trade", usd: bought.3), true)
            if let thing = swapThing(sent: sent, received: got, ref: "wallet:swap:\(base.network):\(h)", names: names) {
                out.append(thing)
            }
            // A leg of the same transaction that carries no amount, as the
            // NFT read lands one (the bare "…3c86" row on the owner's phone).
            if let bareLeg { transfer(nft(h, received: true, from: bareLeg, when: when), received: true) }
        }
        func aztec(_ when: Date) {
            let figure = PrivateMoney.figure("498000000000000", decimals: 18, symbol: "WETH")
            let title = String(localized: "Received \(figure) privately on Aztec")
            n += 1
            out.append(Thing(kind: .link, title: title, content: "", source: "Wallet", capturedAt: when,
                             sourceRef: PrivateMoney.activityPrefix + "aztec-in-\(txSampleMark)-\(n)"))
        }
        func approval(spender: String, label: String, amount: String, asset: String, when: Date) {
            let h = hash()
            let via = ""   // `WalletApprovals.title`'s Permit2 clause, absent
            let thing = Thing(kind: .transaction,
                              title: String(localized: "Approved \(label) to spend \(amount) \(asset)\(via)"),
                              content: "https://revoke.cash/address/\(wallet)?chainId=8453",
                              source: "Wallet", capturedAt: when,
                              sourceRef: "wallet:approval:\(base.network):\(h):0")
            thing.walletAddress = wallet
            thing.grantedAt = when
            thing.counterpartyAddress = spender
            out.append(thing)
        }

        // Today: one private receive.
        aztec(at(0, 9.5))
        // Yesterday: three mints, two private receives, two small swaps with
        // a bare leg each, three sends to one name, a stranger's zero.
        mint(at(1, 21.2)); aztec(at(1, 20.4)); aztec(at(1, 19.8))
        swap(("ETH", nil, 0.00004, 0.10), ("USDC", usdc, 0.1, 0.10), router: "0x7e57a5000000000000000000000000000000c0de",
                 when: at(1, 18.6), bareLeg: "0x7e57a500000000000000000000000000000c3c86")
        swap(("ETH", nil, 0.000004, 0.01), ("USDC", usdc, 0.01, 0.01), router: "0x7e57a5000000000000000000000000000000c0de",
                 when: at(1, 18.1), bareLeg: "0x7e57a500000000000000000000000000000cea1a")
        transfer(zerion(hash(), false, "ETH", nil, 0.0013, accountless, at(1, 16), op: "send", usd: 2.00), received: false)
        transfer(["hash": hash(), "asset": "ETH", "value": 0.00000001, "category": "external",
                  "from": "0x7e57a5000000000000000000000000000000a032", "uniqueId": "zero:\(n)",
                  "metadata": ["blockTimestamp": IngestSupport.isoString(at(1, 15))]], received: true)
        transfer(zerion(hash(), false, "ETH", nil, 0.0007, accountless, at(1, 14), op: "send", usd: 1.02), received: false)
        transfer(zerion(hash(), false, "ETH", nil, 0.0007, accountless, at(1, 13), op: "send", usd: 1.02), received: false)
        mint(at(1, 11)); mint(at(1, 10.5))
        // Two days ago: two mints, and an approval with no swap after it.
        mint(at(2, 15)); mint(at(2, 14.2))
        approval(spender: "0x111111125421ca6dc452d289314280a0f8842a65", label: "1inch", amount: "5.00", asset: "USDC",
                 when: at(2, 12))
        // Three days ago: swaps, an approval just before its swap, a send of
        // TAC after buying it, two receives from one name.
        swap(("DAI", dai, 1.17, 1.17), ("USDC", usdc, 1.17, 1.17), router: "0x7e57a5000000000000000000000000000000c0de",
                 when: at(3, 20))
        approval(spender: aerodromeRouter, label: "Aerodrome", amount: "1.16", asset: "USDC", when: at(3, 19.49))
        swap(("USDC", usdc, 1.16, 1.16), ("ETH", nil, 0.0008, 1.15), router: aerodromeRouter, when: at(3, 19.5))
        transfer(zerion(hash(), false, "TAC", tac, 5.74, "0x7e57a50000000000000000000000000000006414", at(3, 18),
                        op: "send", usd: 5.61), received: false)
        swap(("ETH", nil, 0.0019, 5.61), ("TAC", tac, 5.74, nil), router: "0x7e57a5000000000000000000000000000000c0de",
                 when: at(3, 17.5))
        transfer(zerion(hash(), true, "ETH", nil, 0.0037, accountless, at(3, 15), op: "receive", usd: 5.24), received: true)
        transfer(zerion(hash(), true, "ETH", nil, 0.0036, accountless, at(3, 14), op: "receive", usd: 5.23), received: true)
        swap(("ETH", nil, 0.0006, 1.65), ("USDC", usdc, 1.65, 1.65), router: "0x7e57a5000000000000000000000000000000c0de",
                 when: at(3, 12))
        swap(("USDC", usdc, 0.17, 0.17), ("aBasUSDC", aBasUSDC, 0.1701, 0.17), router: "0x7e57a5000000000000000000000000000000aa7e",
                 when: at(3, 11))
        return out
    }
}
#endif
