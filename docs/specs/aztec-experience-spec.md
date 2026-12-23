# Aztec in Casberi: what to improve (2026-12-11)

A proposal, ranked. Built from a read of Casberi's Aztec code (`Model/Aztec/`,
`tools/aztec-engine/`, the frozen prd) and checked against Aztec's own v6 skill
(`AztecProtocol/aztec-skill` at 0638bf6, its §17.1 wallet checklist, §8.10, §11.4,
§18.10, §10.1). What was built since is under Status. Each item says what is wrong, what fixes it,
and how it is checked.

## Status, 2026-12-18 (the owner's yes/no, item by item)

- **Built:**
  - 1: a first payment is said, built 12-11; the owner kept sending.
  - 2: padding through the PXE hook, built 12-11; expiry stays the PXE's default, and the max fee is not fuzzed because the fee contract charges the whole limit.
  - 4, parts 1–2: the saved reading draws at once, stamped stale after a day, and Tor and the engine start on activation (prd §1700v).
  - 7: store failures are logged on the phone in `aztec-store.log`, with the call, foreground or background, time since active, and the page's storage use (`AztecStoreLog`).
  - 9: no promised waits; a first payment's line promises only who sent it, what and how much; a send at `proposed` is "on its way".
  - 10: the saved reading is keyed by chain and rollup, and set aside on a new one (`AztecAccountStore.onRollup`). The PXE's store was already split per chain and rollup. The prover comment was already right.
- **Waits:** 3 is built (`AztecClaimTask`) but unmeasured on a phone; looked at again after 4.
- **Declined:** 5, 6, 8 and 11.

## How it stands

- **What works.** One account per person, shown once Your account exists; Receive;
  money in through Shield (Shield key under $100 a day, the co-signer over it); up
  to five private payments in one send (about 10 s warm, the proof 3–6 s on an
  iPhone 17 Pro Max); a send out to Ethereum through Shield, then Finish from Needs
  you; private gas through the shared PrivateFPC (the skill's recommended "wFJ
  FPC") with a 30 AZTEC top-up riding along with a move in.
- **Where it hurts.** A cold engine takes 51 s to name the account and 108 s to
  show balances (simulator; Tor's first circuit is about 22 s of it). Claims run
  only while the app is open. The store can die (`SQLITE_IOERR`) for reasons not
  measured. Shield's limits ($100 a day each way without a score, counted when a
  limit is asked, held 35 minutes) and its key link to the wrong account (§2077)
  are the commonest failures the user has hit. An exit takes about an hour before
  Finish.

## Ranked

### 1. Private sends may reveal who was paid (privacy, honesty). Measure first.

The skill's firmest wallet Rule: never let a send use the recipient-revealing
handshake. Aztec's PXE uses it **by default** for the first payment to any address
that has no handshake yet, unless the wallet sets `resolveTaggingSecretStrategy`
(skill §8.10, §17.1). Casberi's engine sets no such hook (`tools/aztec-engine/src`
has no `resolveTaggingSecretStrategy`). If the default applies, every first payment
to a new person publishes, on the HandshakeRegistry, that this person was sent
something, while the facts line says "Who, what and how much stay private".

- **Check:** read one of the user's past private sends on Aztec mainnet for a
  HandshakeRegistry call, and read the PXE's resolved strategy in the engine.
- **If it is so:** set the hook so it never returns `non-interactive-handshake`;
  take the route §8.10's How to decide gives for a wallet with no channel to the
  recipient (the interactive handshake needs one; Casberi has one only where both
  people use Casberi). Until a private route exists for strangers, the facts line
  must say what a first payment reveals.
- **Also:** the same Rule covers a token's change note to your own account.

### 2. Transaction fingerprint (privacy)

The §17.1 Rules every wallet must meet, none set today:

- pad every transaction to shared targets through the PXE's padding hook (v6.1.0),
  each phase separately;
- expiry on a coarse shared boundary (keep the PXE default);
- a small random extra on the max fee (Casberi uses the estimate as is; priority
  fee is already 0, which is right);
- anchor to a recent block, never an old one.

Check each against the engine's built transaction; one harness that asserts all four.

### 3. Arrivals and claims while the app is shut (reliability)

Claims run only in the foreground (every 3 s for 10 minutes after a deposit, then
30 s), so money "On its way" waits until the person opens Casberi. Proposed: a
background refresh that wakes the engine for a deposit with a known message, proves
the claim and notifies "Arrived privately". Measure first what iOS allows (a
`BGProcessingTask` with network, the WKWebView engine off screen; the 1×1 view
exists because WebKit throttles a detached one).

### 4. Cold start (speed)

51 s to a name and 108 s to balances is the first thing anyone sees. In order of
likely gain, each measured on a phone, not the simulator:
- show the last known balance and address at once, stamped, while the engine wakes
  (§17.10: "label cached balances");
- start Tor's circuit and the engine together at app launch, not when Wallet opens;
- narrow the sync scope (§13.19: PXE threads and sync scope);
- a second node besides dRPC's free plan (`maxBatchSize: 3` is its limit), switched
  only in the engine's wrapper and never during a send (§17.8).

### 5. Exit: fresh address, relayer, finality (privacy, money)

The skill's exit Rules (§11.4): pay out to a fresh Ethereum address per exit; pay
the relayer without linking it to the user; say "arrived" only once the consuming
Ethereum block is finalized; always give an exit a way out when no relayer acts.
Casberi's Finish withdraws from your Safe, which links the exit to your account.
Proposed: Finish to an address you type (Railgun and Tacit pay any address; the
"new address of yours" choice was removed 2026-12-14), by a relayer read from Aztec (Oxide's design) once one is
available for Shield's portal, with Finish-from-the-Safe kept as the way out. Also:
show the exit's wait from the epoch it landed in (§18.10: up to about 77 min to
proven, 13–19 min more to finalized) rather than "about an hour".

### 6. Shield: fewer refusals, plainer limits (money)

- Ask Shield for a limit only when the send is ready to go (a limit is counted when
  asked and held 35 minutes), and reuse it; most of this is done (§2059).
- Show what is left of today's $100 each way before the amount is typed, from
  Shield's own count, not the phone's.
- The linked-elsewhere Shield key (§2077) falls to the co-signer now; ask
  human.tech to unlink it only with the user's go-ahead.

### 7. Store health (reliability)

`SQLITE_IOERR` restarts the page at most once a minute; why it dies is unmeasured.
Log the failing call and the OPFS size on the phone for a week, then fix the cause.
The skill's Rules: never reset a PXE store on mainnet to clear an error, migrate
stored data rather than wipe it, and keep an encrypted backup of anything kept
only offchain (§8.14, §17.6).

### 8. Recovery: the laptop-in-the-ocean test (resilience)

The Aztec root syncs through iCloud Keychain, so a new phone opens the same account.
What it would not get back: handshakes the engine registered and secrets kept only
on the phone (§8.14, §8.11 Rules: back them up and carry them on device moves). Test:
open the account on a second simulator from the root alone and compare notes,
balances and pending claims.

### 9. Words (clarity)

- "In about 20 seconds" (Receive) and "5 to 15 minutes" (Shield in) against a
  measured 60 s end to end: say what was measured.
- "Who, what and how much stay private": true only once item 1 is settled.
- "Proposed" is not final (§18.10): a private send shown as "Sent privately" at
  proposed should say "Sent" until its block is checkpointed, and an exit never
  "arrived" before finalized.

### 10. Versions and the alpha network (operations)

- Keep the engine at least as new as the contracts its users call (§18.2), and
  re-check the pinned 6.0.0 account contract on every bump (§2045). The nightly
  `aztec-drift.py` and the daily BN254 watch already look.
- Key local state by network and rollup version (§14.11), so a v7 rollup cannot
  read v6 data as its own.
- The AztecProver comment says v6.0.0 while 6.1.0 is pinned: fix the comment.

### 11. Post-quantum (later)

Aztec's post-quantum handshake is in review upstream, planned before v7 (skill
§8.10), and note encryption on Grumpkin is the harvest-now risk in
`docs/pq-inventory.md`. Nothing to build until it ships; the daily watch reports it.

## Not proposed

- Swaps inside Aztec, Aztec apps (removed 2026-12-06), a Mac prover.
- zk.money as a way in (ruled out, §1907); Oxide only if Shield's portals move to it.

## Order

1 and 2 first: they are privacy promises the app already makes. Then 4 and 3, the
two things a person feels every time. 5 to 11 after, each its own change.
