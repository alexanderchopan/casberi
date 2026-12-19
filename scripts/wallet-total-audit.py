#!/usr/bin/env python3
"""Wallet-total audit (prd §825 + §826, 2026-09-18; §1048, 2026-10-01).

WHAT THE WALLET ROOM'S CROWN NUMBER IS MADE OF, AND HOW IT FAILS. Renamed from
`chain-filter-audit.py` when §826 added the composition rules — the chain filter
was only half of why that number was wrong.

WHY THIS EXISTS. The user opened the Wallet room and saw a Privy app wallet's
money — Zora's, a STORED last read — and nothing at all from their own wallets,
on "All" and on every individual page alike. Two providers had both come back
empty for every watched wallet at once, and nothing on the screen said so.

Both holdings arms ask for every chain in ONE request per wallet, so one chain
a provider refuses does not fail alone: it takes every chain, for every wallet.
Zerion's filter was built from `networkFor.keys` — every chain the file maps,
whatever the person had switched on — and Alchemy's guard against the same
thing was `unprovenNetworks`, a hand-kept list that was EMPTY, which made its
own retry dead code. A list of the chains we already knew about could never
have caught the next one.

So the shape is the check, not any particular chain:

  1. Neither Zerion read builds its chain filter from the whole map. It is
     built from the CALLER's routed networks (`wanted`), because a chain
     nobody enabled must not be able to refuse a call it was never wanted in.
  2. Each Zerion read retries UNFILTERED when the filtered call fails. The
     filter is an optimisation; `WalletIngest.collectCandidatesZerion` has
     always filtered the answer itself, so correctness never needed it.
  3. The Alchemy arm ISOLATES a rejected body — `portfolioTokens` asked with
     one network — and learns the refusal through `RefusedNetworks` rather
     than from a hand-kept list. `unprovenNetworks` may not come back.
  4. `portfolioRead` stands on the last known reading when the live read
     produced no group AND a wallet was UNREACHED (never merely empty), and
     stamps it (`asOf`), because a dated number may be shown and a dated
     number presented as current may not (§83).
  5. The crown DRAWS that stamp, and the room passes it. A fallback nothing
     says is a fallback that lies.

  6. Privy IS in the number again, and NEVER ALONE (prd §1048, user: "you need
     to include privy with wallet", reversing §826's "leave privy separate").
     §826's case against it stands as the guard: it is the one contributor
     read from a STORED last read while the chains are live, and a pass that
     reached no chain drew a crown made of nothing but app wallets. So
     `portfolioRead`'s no-portfolio guard may not name Privy, the merge has no
     toggle (`countsInWallet`, §803g's, stays deleted), and cash (`WalletCash`)
     joins at the COMBINED scope only, as the exchanges do.
  9. `activeNetworkIDs()` — the static path EVERY ingest reads — resolves
     through the same rule the picker's instance uses, so a `seeded` row
     actually reaches the wire. It did not for World Chain, Arc or Robinhood:
     the seed list mutated the singleton's `selected` and every read went
     through a separate static function that ignored it, so a chain could be ON
     in the picker and never once asked for. That is what made "Robinhood shows
     nothing" survive three passes.
  10. A selected chain the read could not reach is NAMEABLE by a surface
     (`unreadableNetworks`), because a total that silently omits a switched-on
     chain is §83's false number — and silence is exactly why nobody could tell
     "you hold nothing there" from "we never got an answer".
  8. Zerion answering does not END the read. A chain Zerion does not map can
     only be read through Alchemy, and Alchemy's body used to be built only
     when Zerion was UNREACHED — so such a chain was invisible while Zerion
     was up, its picker row was a dead control, and a wallet holding ten
     dollars there showed three. Every SELECTABLE chain with no Zerion mapping
     must also be in `defaultNetworkIDs` and carry a `seeded` row, or it is
     money the app silently cannot see.
  11. A chain Alchemy serves WITHOUT PRICES is read through Zerion, and an
     unpriced native coin is priced through its wrapped form (prd §828).
     MEASURED 2026-09-19 against the user's own wallet: Alchemy's Portfolio
     answered Robinhood with 25 rows and 0 prices, the native ETH included, so
     §826's union read the balances and dropped every dollar at `price > 0`.
     Zerion serves `robinhood` priced ($8.10 of ETH). `UNPRICED_ON_ALCHEMY` is
     that measurement; every chain in it must be Zerion-mapped, and the
     DeFiLlama backstop must reach `wrappedNativeContract` for a native row,
     which has no contract of its own and was skipped outright.
  12. A followed chain the pass HELD a native balance on and priced nothing is
     named on the crown too ("Couldn't price X"), beside "No answer from X"
     (prd §828). §827's line read only `RefusedNetworks`, and Alchemy never
     refuses Robinhood — it answers without prices — so the line stayed
     silent over the one failure it was written for.
  7. The dust floor is the ANSWERING ARM'S, not a constant. $1.99 predates
     Zerion's server-side trash filter by four days, and on that arm it drops
     only the person's genuine small positions — measured in §803j, fixed there
     for app wallets alone, and the watched wallets kept the old line until
     §826.

WHAT IT DELIBERATELY DOES NOT CHECK. Whether either provider actually accepts
any given chain — that is a measurement, not a static fact, and `-portfolioProbe`
is where it is read. This only holds the shape that keeps one refusal from
costing every wallet its balances.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FILES = {
    "WalletIngest": ROOT / "Casberi/Casberi/Model/WalletIngest.swift",
    "WalletPortfolio": ROOT / "Casberi/Casberi/Model/WalletPortfolio.swift",
    "WalletFeedTiles": ROOT / "Casberi/Casberi/Screens/WalletFeedTiles.swift",
    "FeedScreen": ROOT / "Casberi/Casberi/Screens/FeedScreen.swift",
    "PrivyHomeLive": ROOT / "Casberi/Casberi/Model/PrivyHomeLive.swift",
    "WalletChainStore": ROOT / "Casberi/Casberi/Model/WalletChainStore.swift",
    "ZerionAPI": ROOT / "Casberi/Casberi/Model/ZerionAPI.swift",
    "DefiLlamaPrices": ROOT / "Casberi/Casberi/Model/DefiLlamaPrices.swift",
    "DexPrices": ROOT / "Casberi/Casberi/Model/DexPrices.swift",
    "WalletStore": ROOT / "Casberi/Casberi/Model/WalletStore.swift",
    "BridgeRefresh": ROOT / "Casberi/Casberi/Model/BridgeRefresh.swift",
    "RootShell": ROOT / "Casberi/Casberi/Shell/RootShell.swift",
    "WalletCash": ROOT / "Casberi/Casberi/Model/WalletCash.swift",
}

# Chains whose Alchemy Portfolio answer carries balances and NO prices —
# measured, not reasoned (curl the by-address endpoint with `withPrices: true`
# and count `tokenPrices`). Robinhood, 2026-09-19: 25 rows, 0 priced (§828).
UNPRICED_ON_ALCHEMY = {"robinhood-mainnet"}


def strip_comments(text: str) -> str:
    """Code only. Every rule below is named in a doc comment somewhere in these
    files — matching against the comments would pass a file whose CODE had been
    reverted, which is the one thing this must never do."""
    out = []
    for line in text.split("\n"):
        stripped = line.lstrip()
        if stripped.startswith("//"):
            continue
        out.append(re.sub(r"\s+//(?!/).*$", "", line))
    return "\n".join(out)


def body(code: str, signature: str) -> str:
    """The braced body of the declaration whose signature line contains
    `signature`, by brace balance from the first `{` after it."""
    i = code.find(signature)
    if i < 0:
        return ""
    j = code.find("{", i)
    if j < 0:
        return ""
    depth, k = 0, j
    while k < len(code):
        if code[k] == "{":
            depth += 1
        elif code[k] == "}":
            depth -= 1
            if depth == 0:
                return code[j:k + 1]
        k += 1
    return code[j:]


def audit(texts: dict) -> list:
    code = {k: strip_comments(v) for k, v in texts.items()}
    bad = []
    zerion = code["ZerionAPI"]
    ingest = code["WalletIngest"]

    # 1 + 2 — both Zerion reads, held to the same two rules.
    for name, sig in (("holdings", "static func holdings(address:"),
                      ("transactions", "static func transactions(address:")):
        b = body(zerion, sig)
        if not b:
            bad.append(f"ZerionAPI.{name} is gone — this audit can no longer see the chain filter")
            continue
        if "filter[chain_ids]" not in b:
            continue   # no filter at all is safe by construction
        # The filter's source set must READ the `networks` parameter — a bare
        # `networkFor` on that line is the whole-map spelling this exists to
        # stop, and it is not enough that the variable is merely named.
        source = [ln for ln in b.split("\n") if re.search(r"\blet wanted\b", ln)]
        fed = any(re.search(r"(?<!networkFor\.)\bnetworks\b(?!\s*For)", re.sub(r"networkFor\.\w+", "", ln))
                  for ln in source)
        if not source or not fed:
            bad.append(f"ZerionAPI.{name} builds its chain filter without the caller's "
                       f"`networks` — a chain nobody enabled can refuse this call (prd §825)")
        if b.count("dataRows(") < 2:
            bad.append(f"ZerionAPI.{name} has no unfiltered retry — one refused chain id "
                       f"empties this read for every wallet (prd §825)")

    # 3 — the Alchemy arm isolates, and learns.
    alch = body(ingest, "static func collectCandidatesAlchemy(")
    if not alch:
        bad.append("WalletIngest.collectCandidatesAlchemy is gone — this audit is blind")
    else:
        if "portfolioTokens(" not in alch or "networks: [network]" not in alch:
            bad.append("collectCandidatesAlchemy no longer asks one network at a time when a "
                       "body is rejected — one chain takes every wallet's balances (prd §825)")
        if "RefusedNetworks.shared.mark(" not in alch:
            bad.append("collectCandidatesAlchemy no longer LEARNS a refusal — the guard is "
                       "back to a hand-kept list (prd §825)")
    if re.search(r"\bunprovenNetworks\s*:", ingest) or "unprovenNetworks =" in ingest:
        bad.append("`unprovenNetworks` is back — a list of the chains we already knew about "
                   "cannot catch the next one (prd §825)")
    pt = body(ingest, "static func portfolioTokens(")
    if pt and "status" not in pt:
        bad.append("portfolioTokens no longer reads the status — an outage would be isolated "
                   "chain by chain as though it were a refusal (prd §825)")

    # 4 — the last-known fallback, gated and stamped.
    pr = body(ingest, "static func portfolioReading(")
    if not pr:
        bad.append("WalletIngest.portfolioReading is gone — this audit is blind")
    else:
        if "lastKnownHoldingsByWallet()" not in pr:
            bad.append("portfolioRead no longer falls back to the last known holdings — an "
                       "unreachable pass shows Privy's stored money and none of yours (prd §825)")
        # The fallback's own line: the no-portfolio guard names `unreached`
        # too (its nil says the read failed), so the whole body proves nothing.
        elif not any("unreached" in l for l in pr.split("\n") if "lastKnownHoldingsByWallet()" in l):
            bad.append("portfolioRead's last-known fallback is not gated on UNREACHED — a "
                       "wallet that answered and holds nothing would show a stale figure (prd §825)")
        if "asOf" not in pr:
            bad.append("portfolioRead does not stamp the fallback — §83 forbids a dated "
                       "number presented as current (prd §825)")
    if "var asOf: Date?" not in code["WalletPortfolio"]:
        bad.append("WalletPortfolio dropped `asOf` — nothing can carry the stamp (prd §825)")

    # 6 — Privy counts, never alone; cash counts at the combined scope only.
    if "PrivyHomeStore.shared.walletHoldings" not in pr:
        bad.append("portfolioRead no longer reads Privy's app wallets — the merged Wallet "
                   "counts them (prd §1048)")
    if "venues: cash + privy" not in pr:
        bad.append("portfolioRead reads Privy and cash but doesn't hand them to the "
                   "portfolio — read and never counted (prd §1048)")
    guard_line = next((l for l in pr.split("\n") if "else { return (read: nil," in l and "groups.isEmpty" in l), "")
    if not guard_line:
        bad.append("portfolioRead's no-portfolio guard is gone — this audit is blind (prd §1048)")
    elif "privy" in guard_line.lower():
        bad.append("Privy can stand ALONE as the wallet total — a pass that reached no chain "
                   "draws a crown made of stored app-wallet money (prd §826, §1048)")
    if "countsInWallet" in code["PrivyHomeLive"]:
        bad.append("the Privy toggle is back (`countsInWallet`) — the merged Wallet counts "
                   "Privy with no switch (prd §1048)")
    # Combined means no address AND no group: Following (prd §1536) reads
    # wallets only, so cash is gated on both.
    # Since docs/specs/wallet-perf-spec.md A2 the cash read starts beside the
    # holdings, through one helper whose first line is the gate.
    # Each extra is timed through `WalletPerf.extra` since 2026-12-09; the
    # read inside it is the same call.
    if not re.search(r"async let cashRead = (WalletPerf\.extra\(\"cash\", since: extrasBegan\) \{ await )?Self\.cashIfCombined\(combined\)", pr) \
            or "guard combined else { return ([], []) }" not in body(ingest, "func cashIfCombined(") \
            or "let combined = address == nil && only == nil" not in pr:
        bad.append("cash is not gated on the combined scope — a page scoped to one address "
                   "would count a bank balance (prd §1048)")

    # 7 — the dust floor belongs to the arm that answered.
    fh = body(ingest, "static func fetchHeldTokensUncached(")
    if not fh:
        bad.append("WalletIngest.fetchHeldTokensUncached is gone — this audit is blind")
    else:
        if "c.trashFiltered" not in fh:
            bad.append("fetchHeldTokensUncached no longer varies its floor by the answering "
                       "arm — $1.99 on Zerion's trash-filtered read drops the person's own "
                       "small positions (prd §826)")
        if "c.contract == nil" not in fh.split("let floor =")[-1].split("\n")[0]:
            bad.append("fetchHeldTokensUncached puts a native coin under the $1.99 spam "
                       "floor again — nobody can airdrop a chain's own coin, and the "
                       "Alchemy fallback drops every small ETH balance (2026-09-28)")
        if re.search(r">=\s*holdingFloor", fh):
            bad.append("fetchHeldTokensUncached is back to the flat `holdingFloor` (prd §826)")

    # 8 — the union, and the chains that depend on it.
    cc = body(ingest, "static func collectCandidates(addresses:")
    if not cc:
        bad.append("WalletIngest.collectCandidates is gone — this audit is blind")
    # `addresses:` names whichever wallets Zerion ANSWERED (prd §934 — a wallet
    # it refused is asked on Alchemy for every chain, in a call of its own).
    elif not re.search(r"collectCandidatesAlchemy\(addresses: \w+, only:", cc):
        bad.append("collectCandidates no longer asks Alchemy for the chains Zerion cannot map "
                   "— a chain only Alchemy serves is invisible whenever Zerion answers, and "
                   "its picker row is a dead control (prd §826)")
    # Any selectable chain with no Zerion mapping rides that union, so it must
    # be on by default and seeded — otherwise it is money nobody can see.
    store = code["WalletChainStore"]
    mapped = set(re.findall(r'"[a-z0-9-]+":\s*"([a-z0-9-]+)"', code["ZerionAPI"]))
    selectable = re.findall(r'\("([a-z0-9-]+-mainnet)"\s*,\s*"[^"]+"\)', store)
    defaults = re.search(r"defaultNetworkIDs\s*=\s*\[(.*?)\]", store, re.S)
    defaults = set(re.findall(r'"([a-z0-9-]+)"', defaults.group(1))) if defaults else set()
    seeded = re.search(r"seeded:\s*\[\(id:.*?\n\s*\]", store, re.S)
    seeded = set(re.findall(r'"([a-z0-9-]+-mainnet)"', seeded.group(0))) if seeded else set()
    for net in selectable:
        if net in mapped:
            continue
        if net not in defaults:
            bad.append(f"`{net}` has no Zerion mapping and is OFF by default — it can only be "
                       f"read through the Alchemy union, so nobody sees its money unless they "
                       f"find the row (prd §826)")
        if net not in seeded:
            bad.append(f"`{net}` is on by default with no `seeded` row — every install that "
                       f"already saved a chain set keeps it off forever (prd §826)")

    # 9 — one rule for which chains are on, and the static path uses it.
    store = code["WalletChainStore"]
    active = body(store, "static func activeNetworkIDs(")
    if not active:
        bad.append("WalletChainStore.activeNetworkIDs is gone — this audit is blind")
    elif "effectiveIDs" not in active:
        bad.append("activeNetworkIDs no longer resolves through the shared rule — every "
                   "ingest reads this path, so a `seeded` chain is ON in the picker and "
                   "never asked for on the wire (prd §827)")
    eff = body(store, "static func effectiveIDs(")
    if not eff:
        bad.append("WalletChainStore.effectiveIDs is gone — the two copies of 'which chains "
                   "are on' are back (prd §827)")
    elif "seeded" not in eff:
        bad.append("effectiveIDs does not apply `seeded` — a chain added after somebody saved "
                   "their set reaches only installs made afterwards (prd §827)")

    # 10 — an unreachable selected chain can be stated.
    if "static func unreadableNetworks(" not in ingest:
        bad.append("WalletIngest.unreadableNetworks is gone — the crown cannot say which "
                   "followed chain it failed to read (prd §827, §83)")
    note = body(code["FeedScreen"], "var walletTotalNote: String?")
    if "note: walletTotalNote" not in code["FeedScreen"] or "if !unreadableChains.isEmpty" not in note:
        bad.append("the wallet room no longer states the chains it could not read — a total "
                   "that quietly omits one is a false number (prd §827, §83)")
    # 12 — and the chains it read and could not PRICE (prd §828). Alchemy
    # answers Robinhood with every balance and no price, so it was never
    # refused and §827's line stayed silent over the exact failure it was for.
    if "if !unpricedChains.isEmpty" not in note or "WalletIngest.unpricedNetworks()" not in code["FeedScreen"]:
        bad.append("the wallet room no longer names a chain it read and could not price — "
                   "a native balance with no price leaves the total silently (prd §828, §83)")
    held = body(ingest, "static func fetchHeldTokensUncached(")
    if "UnpricedNetworks.shared.record(" not in held:
        bad.append("fetchHeldTokensUncached no longer records a held native balance it could "
                   "not price — the crown's second honesty line reads nothing (prd §828)")

    # 11 — a chain Alchemy cannot price is read where it is priced, and a
    # native coin is never skipped by the backstop for having no contract.
    for net in sorted(UNPRICED_ON_ALCHEMY):
        if net not in mapped:
            bad.append(f"`{net}` is not Zerion-mapped — Alchemy answers it with NO prices "
                       f"(measured), so every dollar there drops at `price > 0` (prd §828)")
        if f'"{net}"' not in code["DefiLlamaPrices"]:
            bad.append(f"`{net}` has no DeFiLlama chain key — when Zerion is down, the "
                       f"backstop cannot price anything Alchemy left unpriced there (prd §828)")
    bp = body(ingest, "static func backstopPrices(")
    if not bp:
        bad.append("WalletIngest.backstopPrices is gone — this audit is blind")
    elif "wrappedNativeContract[" not in bp:
        bad.append("backstopPrices no longer prices a native coin through its wrapped form — "
                   "a native row has no contract, so the coin a wallet holds most of is the "
                   "one thing guaranteed to vanish when Alchemy leaves it unpriced (prd §828)")

    # 13 — a chain Zerion answers INCOMPLETELY is read on Alchemy too, and
    # what comes back unpriced is priced off a deep enough pool (2026-09-28:
    # ~$185 of MUSEGOD on Robinhood, left out by Zerion, crown read $8).
    omits = re.search(r"static let zerionOmits: Set<String> = \[(.*?)\]", ingest)
    omits = set(re.findall(r'"([a-z0-9-]+)"', omits.group(1))) if omits else set()
    if not omits:
        bad.append("WalletIngest.zerionOmits is gone or empty — a token Zerion leaves out "
                   "of a chain it maps can never be read (2026-09-28)")
    if cc and "zerionOmits" not in cc:
        bad.append("collectCandidates no longer asks Alchemy for the chains in `zerionOmits` "
                   "— Robinhood's memecoins vanish whenever Zerion answers (2026-09-28)")
    if cc and "zerionHeld.contains(heldKey(" not in cc:
        bad.append("collectCandidates no longer drops the Alchemy copy of a token Zerion "
                   "returned — every such holding counts twice (2026-09-28)")
    dex_nets = set(re.findall(r'"([a-z0-9-]+-mainnet)":', code["DexPrices"]))
    for net in sorted(omits - dex_nets):
        bad.append(f"`{net}` is in zerionOmits with no DexPrices network — Alchemy lists "
                   f"its balances unpriced, so reading it adds nothing (2026-09-28)")
    if bp and "DexPrices.prices(" not in bp:
        bad.append("backstopPrices no longer asks DexPrices — a token that trades only on a "
                   "DEX stays unpriced and drops at `price > 0` (2026-09-28)")
    if bp and "admits(amount:" not in bp:
        bad.append("backstopPrices takes a pool price without the depth gate — an airdrop "
                   "quoted in a one-dollar pool can inflate the total (2026-09-28)")
    admits = body(code["DexPrices"], "func admits(amount:")
    if "reserveFloor" not in admits or "depthShare" not in admits:
        bad.append("DexPrices.admits no longer checks both the reserve floor and the depth "
                   "share (2026-09-28)")

    # 5 — and it is drawn, and passed.
    if "asOf" not in body(code["WalletFeedTiles"], "struct WalletBalanceHeadline"):
        bad.append("WalletBalanceHeadline no longer draws `asOf` — the crown would show a "
                   "dated figure as though it were current (prd §825)")
    if "asOf: portfolio?.asOf" not in code["FeedScreen"]:
        bad.append("the wallet room no longer passes `asOf` to its crown — the stamp exists "
                   "and reaches nobody (prd §825)")

    # 6 — a failure never reads as an empty wallet (prd §1592).
    # The status guard lives in `dataRowsStatus`, which `dataRows` wraps
    # (2026-12-09: the retry reads the status to tell a refusal from no reach).
    if "guard lastStatus == 200," not in body(code["ZerionAPI"], "func dataRowsStatus("):
        bad.append("ZerionAPI.dataRows takes a non-200 `data` as an answer — a wallet Zerion "
                   "is still indexing (202) reads as holding nothing (prd §1592)")
    if "guard !result.isEmpty else {" not in body(code["WalletIngest"], "func collectCandidatesZerion("):
        bad.append("an empty Zerion answer is believed alone — your account can stand empty "
                   "beside its private balance (prd §1592)")
    # Twice: the live read and the read behind a standing entry (2026-12-10).
    if code["WalletIngest"].count("if let result, !result.tokens.isEmpty { store(") < 2:
        bad.append("HoldingsCache keeps an empty read — one wrong 'holds nothing' outlives a "
                   "relaunch for ten minutes (prd §1592)")
    if "guard hydrated else { return }" not in body(code["WalletStore"], "private func persist("):
        bad.append("WalletStore saves before it has read the disk — a locked launch writes an "
                   "empty list over every wallet you follow (prd §1592)")
    if "WalletStore.shared.hydrateIfNeeded()" not in code["BridgeRefresh"] \
            or "WalletStore.shared.keepYourAccount()" not in code["BridgeRefresh"]:
        bad.append("the foreground sweep no longer re-reads the watched wallets and puts your "
                   "account back — a locked launch knows no account until a relaunch (prd §1592)")

    # 7 — the Wallet opens on a number (prd §1593).
    # Since docs/specs/wallet-perf-spec.md A3: on activation itself, ahead of the
    # sleep that holds the foreground work back, not inside that work.
    act = body(code["RootShell"], "private func handleActivation(").split("let runForegroundWork", 1)[0]
    if "TorClient.shared.start()" not in act:
        bad.append("Tor no longer starts on activation, ahead of the foreground work's sleep — a "
                   "cold launch waits out the whole connect before any balance (prd §1593)")
    sb = body(code["FeedScreen"], "func streamBlock(")
    if "WalletLastReading.reading(scope: scopeKey" not in sb.split("holdingsReads += 1", 1)[0]:
        bad.append("streamBlock no longer draws the last reading before the live read — the "
                   "Wallet stands on Reading for as long as Tor takes (prd §1593)")
    if "WalletLastReading.remember(read.portfolio" not in sb:
        bad.append("streamBlock no longer keeps a live reading — the next open has nothing to "
                   "draw at once (prd §1593)")
    # §1722: the reading says when it was READ (`readAt`, nil when it stands on
    # last-known samples), and the Wallet remembers it as of that moment.
    if "if let at = reading.readAt" not in sb or "wallets: watched, at: at)" not in sb:
        bad.append("a last-known reading can overwrite the kept live one, or a window hit is "
                   "remembered as read now (prd §1593, §1722)")

    # §1722 — the holdings window is dated and thrown out by a landing: a hit
    # older than a minute stamps the crown, a transfer the pass landed drops
    # its wallet's entries once saved, and the room reads again on the store's
    # revision rather than standing on the pre-transfer figure.
    wi = code["WalletIngest"]
    if "if asOf == nil, let windowAt, Date().timeIntervalSince(windowAt) >= Self.windowStampAfter" not in wi:
        bad.append("a holdings-window hit is drawn as current — a ten-minute-old figure "
                   "with no 'as of' (prd §1722, §83)")
    if "if saved, !touched.isEmpty { await invalidateHoldings(addresses:" not in body(wi, "static func refresh(context:"):
        bad.append("a landed transfer leaves the holdings window standing — the balance "
                   "reads pre-transfer for up to ten minutes (prd §1722)")
    if ".onChange(of: wallet.holdingsRevision)" not in code["FeedScreen"]:
        bad.append("the Wallet room never re-reads after a landing dropped its window (prd §1722)")

    # §1702 — Plasma One's card balance stands in Holdings on its pick and is
    # NEVER counted: the card contract may itself be a watched address whose
    # tokens the portfolio already reads, so adding the card's read would
    # count the same dollars twice. Nothing that builds the Wallet's number
    # may read it.
    for name in ("WalletIngest", "WalletPortfolio", "WalletCash"):
        if re.search(r"PlasmaOneCard\.(balance|storedBalances)\(", code[name]):
            bad.append(f"{name} reads Plasma One's card balance — the card's money may "
                       "already be in the total through its watched contract (prd §1702)")
    own = body(code["FeedScreen"], "func walletSeatItems(")
    if "case PlasmaOneCard.source" not in own or "walletPlasmaOneCard" not in code["FeedScreen"]:
        bad.append("Plasma One's card balance no longer stands in its Holdings (prd §1702)")

    # §1703 — every other app's own holdings (MetaMask Card's "Can spend",
    # Privacy.com's limits, ether.fi's Cash accounts, ENS's
    # names, CardPointers' cards, §1704's Rocket Money accounts, whose banks
    # may already be in through SimpleFIN) stand in Holdings on the pick and NEVER in
    # the Wallet's number: a card's wallet and a Cash safe are already in it,
    # and a limit and a name are no money.
    for name in ("WalletIngest", "WalletPortfolio", "WalletCash"):
        if "SeatHoldings" in code[name]:
            bad.append(f"{name} reads an app's own holdings (SeatHoldings) — they stand in "
                       "Holdings on its pick and are never counted (prd §1703)")
    for seat in ("MetaMaskCardBridge.source", "WalletCards.privacySource", "EtherFiCash.source",
                 "ENSWatch.source", "CardPointersIngest.source",
                 "RocketMoneyLive.source"):
        if f"case {seat}" not in own:
            bad.append(f"{seat}'s holdings no longer stand in its Holdings (prd §1703)")

    # §1738 — Safe, Privacy Pools and Railgun are no pick: their money is a
    # section of the Wallet already (Holdings' Private, Your account), counted
    # there once. A pick-holdings branch for one of them is a second place
    # the same money could be drawn, behind a pick no menu offers (§723).
    held = own + body(code["FeedScreen"], "func walletSeatOwnHeld(")
    for seat in ("RailgunBridge.sourceName", "PrivacyPoolsBridge.sourceName", "SafeBridge.sourceName"):
        if seat in held:
            bad.append(f"{seat} has a pick-holdings branch again — it is no pick, its money "
                       "is already a section of the Wallet (prd §1738)")
    return bad


def read() -> dict:
    out = {}
    for name, path in FILES.items():
        if not path.exists():
            print(f"✗ missing: {path}")
            sys.exit(1)
        out[name] = path.read_text()
        if name == "FeedScreen":
            # FeedScreen is split across files (prd §718): read the room as ONE text.
            out[name] += "".join(p.read_text() for p in sorted(path.parent.glob("FeedScreen+*.swift")))
    return out


def self_test() -> int:
    """Every rule above, broken on purpose. A check that cannot demonstrate it
    catches anything certifies nothing."""
    base = read()
    if audit(base):
        print("✗ self-test: the tree does not pass, so no mutation proves anything")
        for line in audit(base):
            print("   ", line)
        return 1
    ok = True
    cases = [
        ("the whole-map chain filter comes back", "ZerionAPI",
         lambda t: t.replace("let wanted = networks.isEmpty ? Set(networkFor.values) : networks",
                             "let wanted = Set(networkFor.values)")),
        ("the unfiltered retry is dropped", "ZerionAPI",
         lambda t: t.replace("if rows == nil { rows = await dataRows(stem, auth: auth) }", "", 1)),
        ("the Alchemy arm stops isolating", "WalletIngest",
         lambda t: t.replace("networks: [network]", "networks: asked")),
        ("the Alchemy arm stops learning", "WalletIngest",
         lambda t: t.replace("RefusedNetworks.shared.mark(", "RefusedNetworks.shared.noop(")),
        ("a hand-kept unproven list returns", "WalletIngest",
         lambda t: t.replace("    private actor RefusedNetworks {",
                             "    private static let unprovenNetworks: Set<String> = []\n"
                             "    private actor RefusedNetworks {")),
        ("the last-known fallback is dropped", "WalletIngest",
         lambda t: t.replace("groups = lastKnownHoldingsByWallet()", "groups = []")),
        ("the fallback stops being gated on unreached", "WalletIngest",
         lambda t: t.replace("if groups.isEmpty, read.unreached > 0 { groups = lastKnownHoldingsByWallet(); standsOnLast = true }",
                             "if groups.isEmpty { groups = lastKnownHoldingsByWallet(); standsOnLast = true }")),
        ("a 202 is an answer again", "ZerionAPI",
         lambda t: t.replace("guard lastStatus == 200, let root", "guard let root", 1)),
        ("an empty Zerion answer is believed", "WalletIngest",
         lambda t: t.replace("guard !result.isEmpty else {", "guard true else {", 1)),
        ("the cache keeps an empty read", "WalletIngest",
         lambda t: t.replace("if let result, !result.tokens.isEmpty { store(", "if let result { store(", 1)),
        ("WalletStore saves unhydrated", "WalletStore",
         lambda t: t.replace("        guard hydrated else { return }\n", "", 1)),
        ("the sweep stops putting your account back", "BridgeRefresh",
         lambda t: t.replace("WalletStore.shared.keepYourAccount()", "", 1)),
        ("Tor waits for the first wallet read again", "RootShell",
         lambda t: t.replace("{ TorClient.shared.start() }", "{ }", 1)),
        ("the last reading is not drawn", "FeedScreen",
         lambda t: t.replace("WalletLastReading.reading(scope: scopeKey", "WalletLastReading.unread(scope: scopeKey", 1)),
        ("a live reading is not kept", "FeedScreen",
         lambda t: t.replace("WalletLastReading.remember(read.portfolio", "WalletLastReading.noop(read.portfolio", 1)),
        ("a window hit is drawn as current", "WalletIngest",
         lambda t: t.replace("if asOf == nil, let windowAt, Date().timeIntervalSince(windowAt) >= Self.windowStampAfter",
                             "if false, let windowAt, Date().timeIntervalSince(windowAt) >= Self.windowStampAfter", 1)),
        ("a landing keeps the window", "WalletIngest",
         lambda t: t.replace("if saved, !touched.isEmpty { await invalidateHoldings(addresses:",
                             "if false, !touched.isEmpty { await invalidateHoldings(addresses:", 1)),
        ("the room ignores the revision", "FeedScreen",
         lambda t: t.replace(".onChange(of: wallet.holdingsRevision)", ".onChange(of: wallet.addresses.count)", 1)),
        ("the portfolio loses its stamp", "WalletPortfolio",
         lambda t: t.replace("var asOf: Date? = nil", "var stampedAt: Date? = nil", 1)),
        ("the crown stops passing the stamp", "FeedScreen",
         lambda t: t.replace("asOf: portfolio?.asOf,", "")),
        ("Privy may stand alone", "WalletIngest",
         lambda t: t.replace("|| !cash.isEmpty || ((!privately.isEmpty",
                             "|| !cash.isEmpty || !privy.isEmpty || ((!privately.isEmpty")),
        ("Privy is read and never counted", "WalletIngest",
         lambda t: t.replace("venues: cash + privy + privately + lent,", "venues: cash + privately + lent,")),
        ("Privy leaves the total", "WalletIngest",
         lambda t: t.replace("await MainActor.run { PrivyHomeStore.shared.walletHoldings }",
                             "await MainActor.run { [(symbol: String, usd: Double, appID: String, app: String)]() }")),
        ("the Privy toggle returns", "PrivyHomeLive",
         lambda t: t.replace("    var walletHoldings:",
                             "    var countsInWallet = true\n    var walletHoldings:")),
        ("cash leaks into a scoped page", "WalletIngest",
         lambda t: t.replace("guard combined else { return ([], []) }", "", 1)),
        ("cash leaks into Following", "WalletIngest",
         lambda t: t.replace("let combined = address == nil && only == nil",
                             "let combined = address == nil")),
        ("Zerion answering ends the read again", "WalletIngest",
         lambda t: t.replace("collectCandidatesAlchemy(addresses: addresses, only: blind)",
                             "collectCandidatesAlchemy(addresses: addresses)")),
        # Generic since §828: Robinhood is Zerion-mapped now, so a mutation
        # naming it would test nothing (and one did — it still named the `.v1`
        # key §827a had already bumped, and "passed" by not running).
        ("an Alchemy-only chain goes back to off-by-default", "WalletChainStore",
         lambda t: t.replace('("arc-mainnet",', '("zz-mainnet", "Zz"),\n        ("arc-mainnet",', 1)),
        ("an Alchemy-only chain loses its seed row", "WalletChainStore",
         lambda t: t.replace('("arc-mainnet",', '("zz-mainnet", "Zz"),\n        ("arc-mainnet",', 1)
                    .replace('"worldchain-mainnet", "arc-mainnet"]', '"worldchain-mainnet", "arc-mainnet", "zz-mainnet"]')),
        ("Robinhood loses its Zerion mapping", "ZerionAPI",
         lambda t: t.replace('"robinhood": "robinhood-mainnet",', "")),
        ("Robinhood loses its DeFiLlama key", "DefiLlamaPrices",
         lambda t: t.replace('"robinhood-mainnet": "robinhood",', "")),
        ("the backstop skips native coins again", "WalletIngest",
         lambda t: t.replace("c.contract ?? wrappedNativeContract[c.network]", "c.contract")),
        ("the static read path stops applying the seed rule", "WalletChainStore",
         lambda t: t.replace("static func activeNetworkIDs() -> [String] { effectiveIDs() }",
                             "static func activeNetworkIDs() -> [String] { defaultNetworkIDs }")),
        ("effectiveIDs stops applying seeded", "WalletChainStore",
         lambda t: t.replace("let pending = Set(seeded.filter", "let pending = Set([String]().filter")),
        ("the crown stops naming an unreadable chain", "FeedScreen",
         lambda t: t.replace("note: walletTotalNote", "note: nil")),
        ("the note drops the unreadable half", "FeedScreen",
         lambda t: t.replace("if !unreadableChains.isEmpty {", "if false {")),
        ("the note drops the unpriced half", "FeedScreen",
         lambda t: t.replace("if !unpricedChains.isEmpty {", "if false {")),
        ("an answered-but-unpriced chain is never recorded", "WalletIngest",
         lambda t: t.replace("await UnpricedNetworks.shared.record(", "_ = (")),
        ("Zerion-omitted chains stop riding the Alchemy union", "WalletIngest",
         lambda t: t.replace(".subtracting(Set(ZerionAPI.networkFor.values).subtracting(zerionOmits))",
                             ".subtracting(ZerionAPI.networkFor.values)")),
        ("the Alchemy copy of a Zerion row is kept", "WalletIngest",
         lambda t: t.replace(".filter { !zerionHeld.contains(heldKey($0)) }", "")),
        ("Robinhood loses its pool prices", "DexPrices",
         lambda t: t.replace('"robinhood-mainnet": "robinhood",', "")),
        ("the pool backstop is skipped", "WalletIngest",
         lambda t: t.replace("await DexPrices.prices(for: dexAsk)",
                             "[String: DexPrices.Priced]()")
                    .replace("await DexPrices.prices(for: mine)",
                             "[String: DexPrices.Priced]()")),
        ("the depth gate is dropped", "WalletIngest",
         lambda t: t.replace("p.admits(amount: c.amount) else { return c }", "p.price > 0 else { return c }")),
        ("the reserve floor is dropped", "DexPrices",
         lambda t: t.replace("reserveUSD >= DexPrices.reserveFloor\n                && ", "")),
        ("native coins lose the cent floor", "WalletIngest",
         lambda t: t.replace("(c.trashFiltered || c.contract == nil) ? unwatchedFloor", "c.trashFiltered ? unwatchedFloor")),
        ("Plasma One's card joins the cash total", "WalletCash",
         lambda t: t.replace("        return out\n    }\n",
                             "        _ = PlasmaOneCard.balance(watched: [])\n        return out\n    }\n", 1)),
        ("Plasma One's card joins the portfolio read", "WalletIngest",
         lambda t: t.replace("await DexPrices.prices(for: dexAsk)",
                             "await DexPrices.prices(for: dexAsk + { _ = PlasmaOneCard.balance(watched: []); return [] }())", 1)),
        ("an app's own holdings join the cash total", "WalletCash",
         lambda t: t.replace("        return out\n    }\n",
                             "        _ = SeatHoldingsStore.items(.privacy)\n        return out\n    }\n", 1)),
        ("an app's own holdings join the portfolio", "WalletPortfolio",
         lambda t: t + "\nlet _leak = SeatHoldingsStore.items(.etherFi)\n"),
        ("ether.fi's Cash accounts leave its Holdings", "FeedScreen",
         lambda t: t.replace("case EtherFiCash.source:", "case \"none\":", 1)),
        ("Railgun's doors come back as a pick's holdings", "FeedScreen",
         lambda t: t.replace("case EtherFiCash.source:          return SeatHoldingsStore.items(.etherFi)",
                             "case EtherFiCash.source:          return SeatHoldingsStore.items(.etherFi)\n"
                             "        case RailgunBridge.sourceName:    return []", 1)),
        ("Privacy Pools' private money comes back as a pick's holdings", "FeedScreen",
         lambda t: t.replace("        walletSeatItems(things).map {",
                             "        if selectedSeat?.source == PrivacyPoolsBridge.sourceName { return [] }\n"
                             "        return walletSeatItems(things).map {", 1)),
        ("Plasma One's card leaves its Holdings", "FeedScreen",
         lambda t: t.replace("case PlasmaOneCard.source:", "case \"none\":", 1)),
        ("the flat $1.99 floor comes back", "WalletIngest",
         lambda t: t.replace("let floor = (c.trashFiltered || c.contract == nil) ? unwatchedFloor : holdingFloor",
                             "let floor = holdingFloor").replace("usd >= floor", "usd >= holdingFloor")),
    ]
    for label, key, mutate in cases:
        texts = dict(base)
        texts[key] = mutate(texts[key])
        if texts[key] == base[key]:
            print(f"✗ self-test: mutation '{label}' changed nothing — it did not run")
            ok = False
            continue
        if not audit(texts):
            print(f"✗ self-test: '{label}' was not caught")
            ok = False
        else:
            print(f"  ok   {label}")
    return 0 if ok else 1


if __name__ == "__main__":
    if "--self-test" in sys.argv:
        sys.exit(self_test())
    findings = audit(read())
    if findings:
        print("✗ wallet-total audit findings:")
        for line in findings:
            print("  " + line)
        print("\nThe crown counts the person's OWN accounts, their cash and their Privy apps "
              "(never Privy alone); one refused chain must not empty them all; a real position "
              "is not dust; and a wallet we could not reach stands on its last reading, stamped "
              "(prd §825, §826, §1048).")
        sys.exit(1)
    print("✓ wallet-total audit: the crown counts the person's own accounts, one refused "
          "chain costs only itself, no real position is dropped as dust, and an unreachable "
          "pass stands on its last reading with a date on it")
