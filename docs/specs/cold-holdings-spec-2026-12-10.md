# Home opens on its last reading, always (spec, 2026-12-10)

**Goal:** Home's total draws in under a second on every open, not only within
ten minutes of the last one. Pillar: Crafted, Alive ("never in the way").

## What was measured (owner's iPhone, Release, 2026-12-10)

| Open | Home's total |
|---|---|
| Within 10 min of the last read | 0.27–0.36 s |
| After 10+ min | 9.1 s (holdings 9.1 s, everything else 0.04 s) |
| First after a reinstall | 28 s (Tor starts from nothing; Zerion 21 s) |

The 9 s is the holdings read alone: Zerion's positions over Tor, then
Alchemy's. Everything else in the total (lent, private places, cash) already
stands on a reading of its own and answers in under 0.2 s.

## Why it waits

`HoldingsCache.tokens` (Model/WalletIngest.swift, the window) serves a stored
entry only while it is under ten minutes old. Past that it fetches live, and
the total waits for the fetch. The entry is already on disk
(`wallet.holdings.window`), so the reading Home needs is on the phone; it is
just not used.

## The change

1. **Past the window, serve the stored entry and read behind it.** A hit
   older than `window` returns at once with its own date, and starts the live
   read (joined through `inFlight`, never doubled). When the read lands it is
   stored and `holdingsRevision` bumps, so Home re-totals: the same path a
   transfer landing already takes.
2. **Dated as every last reading is.** Past a minute the figure carries its
   time (`windowStampAfter`, prd §1722, §825). Past ten minutes the stamp
   reads "checking" while the read behind it runs, and the time after if it
   fails.
3. **A floor.** An entry older than three days is not served (the same floor
   as Earn's lent reading, `LendMove.readingFloor`); Home waits, as now.
4. **What still re-reads live, unchanged:** pull to refresh (clears the
   window), a transfer that landed at the wallet (throws its entry out), and
   your own send (`OwnSendPending` already lowers the figure).
5. **Never an empty entry** (prd §1592, unchanged): a read that found nothing
   is not stored, so it cannot stand.

## Honesty

The figure on screen is a real reading of yours, dated; the live read
replaces it within the 9 s it takes today. Nothing new is said that was not
already said for a stale place. Money moved elsewhere (another wallet app)
shows late by up to that read, as it does now inside the window.

## Checks

- A harness over `HoldingsCache`'s verdict: fresh → hit, no read; stale under
  the floor → hit and a read behind; over the floor → read and wait; empty →
  never stored; pull → live.
- On the phone, `-walletPerf YES` after 10+ min away: `current ms` under 1000,
  then a second `current` line when the read behind lands.
- `wallet-total-audit.py` and `holdingsWindowProbe` keep passing.

## Not in scope

- The 28 s after a reinstall: nothing is stored yet, so there is nothing to
  stand on. Starting Tor earlier is the only lever there, already taken.
- Making Zerion faster over Tor.

Size: S. One function and a harness.
