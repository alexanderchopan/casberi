# Railgun: what's new and what to do with it (2026-12-11)

This is a read of Casberi's Railgun code (`tools/railgun-engine`, `Model/Railgun*.swift`, `Screens/MoveRailgunPrivate.swift`) against everything Railgun shipped from September to December 2026. No money was moved and nothing was measured on a phone. The items are ranked by what each would change for a person, against its cost.

## Upstream, in brief

- **Development moved to GitLab** (`gitlab.com/railgun-protocol/community/*`). The GitHub repos stop at June–August 2026, and the npm metadata now points to GitLab. Anything that watches Railgun for updates has to watch GitLab.
- **Our pins are current in substance.**
  - wallet 11.3.0 → 11.3.5: `dist/` is byte-identical.
  - shared-models 8.2.1 → 8.2.3: the only change is Base's screening launch block.
  - engine 9.9.1 and waku-broadcaster-client 10.0.1 are still the latest releases.
- **Already in the version we ship, but not used:**
  - unshield-to-origin: a shield that is still waiting, or was blocked, goes back to the account that paid it;
  - the V2 screening circuits;
  - Base.
- **Unreleased, worth taking:**
  - engine MR !21 makes sync and screening proofs survive flaky RPCs;
  - the wallet branch `feat/rpc-fetch-hook` sends the SDK's JSON-RPC through an app-supplied fetch, and fails closed.
- **Railway's mobile app is being dropped** because of store policy. Its users will need a phone wallet that opens their Railgun wallet.

## Ranked

### 1. Say when it is really private, and what to do when it isn't

**What:** The "Private in about an hour" line is a guess today. `RailgunHoldings.privateBy` is the time the shield was seen plus 3600 s. The engine already reads each note's real screening state (`getTXOsReceivedPOIStatusInfo` in `reportPOIs`), but only for the log. Instead, read that state in `balances()` and pass it per token:
- waiting, with the node's own time;
- ready;
- blocked.

**Why:** A shield the screening node refuses never becomes spendable, and nothing in Casberi says so. The row says "about an hour" forever. This breaks the honesty rule (no fake status), and the money looks stuck with no way out.

**Fix:**
- Waiting rows count down to the node's time.
- A blocked shield says "Railgun didn't accept this" in attention ink, with one verb, Send it back, which uses unshield-to-origin (no new SDK, it is in 11.3.0).
- A waiting shield also gets Send it back, so "I changed my mind" in the first hour costs one tap.
- The notification for ready comes from the real status, not the clock.

**Cost:** Medium. This touches the engine page, the wire format, `RailgunHoldings` and the Holdings row. Origin returns must check the paying account: ours is the Safe, so the money comes back to Public.

### 2. Make sync survive Tor

**What:** Take engine MR !21 into our bundle. It adds:
- retried root validation;
- `getLogs` ranges that retry, then split when a node refuses them;
- backoff for a screening proof that keeps failing (30 s doubling to 30 min).

Apply it with patch-package until 9.9.2 ships.

**Why:** Every Railgun read has gone through Tor since 2026-12-09. Tor exits get refused and rate-limited, and the SDK's sync stops on the first bad range. Our own `syncTxidTree` workaround already exists because of one such stall (2026-11-18, the tree stuck for five days). The proof backoff also stops the engine from proving again on every balance read, which costs battery.

**Fix:**
- Patch, rebuild with `node build.mjs`, and keep `--check` reproducible (the patch is committed).
- Measure a cold first sync through Tor before and after: time, requests and failures.
- Retire the hand fix in `syncTxidTree` if the patch covers it.

**Cost:** Small to medium. It is vendored code, but the change is contained.

### 3. Open an existing Railgun wallet (Railway's users)

**What:** Add "Add a Railgun wallet": paste 12 or 24 words, and it becomes a private place beside yours, read the same way. `RailgunEngine.open(mnemonic:)` already takes words; today only a probe uses it.

**Why:** Railway is leaving the app stores, and Casberi already exports Railgun's 24 words. Import is the other half, and it is what brings a Railway user over. It is also how someone who exported from Casberi comes back without iCloud.

**Fix:**
- The words go to the Keychain (device-only, or synced like the private root; decide which).
- Its own wallet ID, its own sync, and holdings merged into Private, labelled by name.
- Sending from it uses the same paths.
- Words are never typed into a field that autocorrects or logs.

**Cost:** Medium to large. It is a second wallet in one engine, so sync and balance are per wallet. Decide first whether it is one more place or replaces yours.

### 4. Railgun on Base: measure first

**What:** Railgun launched on Base as a 7702-only chain:
- proxy `0x0047d1F9…AcF25`;
- RelayAdapt7702 `0xAcBC3De2…c8691`;
- screening live since 2026-08-20;
- quick sync from Railgun's indexer.

**Why:** Your account lives on Base, and Base gas is cents. Going private from Base without bridging to Ethereum first would make Railgun's in and out far cheaper.

**Open questions, measure these first:**
- Is there any broadcaster on Base?
- How long does the first sync take?
- Can a Safe shield there directly? That should be a plain call to the proxy.
- Does an unshield need the 7702 adapter? Our swaps use the classic adapter, which doesn't exist on Base, so private swaps there would need the ephemeral-EOA path.

**Fix if it measures well:** shared-models 8.2.3, a second chain in the engine page, and Base as a network on Railgun's rows.

**Cost:** Large. Do it only after a one-evening measurement in Node (`tools/railgun-engine/mainnet-test.mjs` pointed at Base).

### 5. Watch GitLab, not GitHub

**What:** Point the README, any dependency watch and our own checks at the GitLab projects (wallet `85566179`, engine `85566131`).

**Why:** A watch on GitHub will report "nothing new" forever. MR !21 was only found because this read went to GitLab.

**Cost:** Trivial.

### 6. Re-measure the broadcasters

**What:** Run the read-only Waku discovery again. Count the broadcasters on Ethereum and list their fee tokens. Check whether "Ophis requires confirmed prepaid fees" has spread.

**Why:** On 11-08 and 11-18 there was one broadcaster, and fees could only be paid in WETH/USDC. A send to someone else depends on it. If prepaid-fee broadcasters become the norm, the SDK we ship can't pay them, and sends fail with "No Railgun broadcaster answered". Today the fresh-sender path (Privacy Pools pays gas) is the fallback, so it must stay healthy.

**Cost:** Small: a Node script, no money moved.

## Not proposed, and why

- **Private earning through the new cookbook recipes** (Aave static aTokens, wstETH, sUSDS): you declined this on 11-23, and ETH and USDC already earn in Privacy Pools. The new recipes don't change the tokens Railgun usually holds.
- **The RPC fetch hook**: our page already sends every request through Swift (`net.js`, CSP allows no host), which is the same guarantee.
- **Hardware-wallet signing, Railgun ↔ Aztec bridge**: no hardware wallet in Casberi, and the bridge was parked twice.
- **Bumping to wallet 11.3.5 alone**: same code. Bump only with Base (item 4).

## Suggested order

1, 2 and 5 together: one pass on the engine page, nothing new to decide. Then 6 (a script). Then decide 3 and 4, which are product calls.

## Measured and done (2026-12-11, same day)

- **Item 6, broadcasters: the cause was ours.** Casberi started Waku's client
  with an empty screening list (`poiActiveListKeys: []`). Every broadcaster
  but one requires Railgun's list (`efc6ddb5…9e88`), so the client dropped
  their fees. Railgun has plenty of broadcasters: 57 addresses on Ethereum
  (35 viewing keys), and 27 usable with the list passed. Fee tokens include
  WETH, USDC, USDT, DAI and WBTC. No fee message mentions prepaid fees.
  Fixed in `engine.js` (`poiListKeys`). Two gaps are left upstream:
  - the client compares relay-adapt addresses case-sensitively, so a
    broadcaster that advertises one in lower case is skipped for swaps;
  - one Ethereum broadcaster advertises no classic adapter.
- **Item 4, Base: not now.**
  - Railgun's Base indexer (`base-indexer.railgun.org`) is down: TLS
    internal error.
  - The SDK has no TXID indexer for Base ("No railgun-transaction subsquid
    for this network").
  - A scan from public RPCs is refused or rate-limited (about 37,800
    getLogs calls).
  - A Safe can shield WETH there (simulated: 767,460 gas, no EOA check),
    and unshielding to a plain address needs no adapter. Three
    broadcasters are live on Base.
  - Revisit when the indexer answers. The weekly Railgun watch should check
    it.
- **Item 2:** engine MR !21 is carried as `tools/railgun-engine/patches/engine-mr21.mjs`,
  applied by `build.mjs`. The bundle still reproduces (`--check`). The range
  split and retry are tested in Node. `syncTxidTree` stays: it repairs an
  unshield the SDK never stored, which MR !21 does not cover.
- **Item 1:** built (`shieldList`, `prepareReturn`, `RailgunPocket.takeBack`).
  It is not tried with real money: the first Take it back is the user's.
- **Item 5:** the daily BN254 watch now reads Railgun's GitLab. The weekly
  Railgun task was not created: the permission check stopped it, so that
  is the user's call.
