# The wallet spec: what is left

*Rewritten 2026-12-09 to hold only what is left. Finished work leaves this
page the day it is done (git keeps the history); what the product is lives
in `docs/product.md`, and where a line here meets a ruling there, the
ruling stands. A budget marked "proposed" is a target to argue with.*

## The goal

**Keep it Moving, Privately.**

Your life is scattered across a hundred apps and wallets. You spend the
day switching apps to get anything done. Casberi is a wallet that keeps
you posted and private.

## How the work is guided

The bar is one of the best-designed apps in the world, measured against
the apps people love, not only against other wallets.

1. **Yours.** On device, self-custody, more than one key, safe backups. No servers, no tracking, verified on your phone, fallbacks. Open source, exportable, portable. Accessible.
2. **Private.** Private by default, private reads, proofs on your phone. Several privacy systems, not one.
3. **Posted.** Onchain and offchain, your money and your apps on one Home. What's new, what needs you. Risks, dependencies.
4. **Crafted.** Calm is minimal and smooth. Polished is fast, exact and consistent. Alive is responsive and never in the way.

Yours leads: privacy held by someone else is a promise, so where the two
conflict, Yours wins.

Conceded on purpose: a card, tap to pay, perps, points, gas paid for you,
fifty networks, receiving from another network, sites and apps connecting to the account, a social login, a push the second money lands, Android, a
Mac build, a browser extension.

## Needs you

Nothing waits on you today; what is done is gone from this spec (git
keeps it).

## Left for Claude

- Railgun's and Tacit's exits to a fresh address (settled 2026-12-09).
- MetaMask Card's three chains side by side: 24–28 s down to 12–21 s on
  the phone; still the pass's slowest rider.
- A warm circuit load for private proofs (6–11 s today, proving 0.4–2.2 s
  of it); Railgun's proof not yet timed.
- The live total: 10.1 s on the phone (budget 5 s). Measured per stage
  2026-12-09: Earn's lent read ran out its 10 s wait every launch, now 5 s
  (it no longer sets the total); the holdings read is 9–10 s, finding the
  tokens 6 s (Tor 2.7–2.9 s, Zerion 4.2–4.6 s through it) and pricing them
  3–4 s (DeFiLlama, then pools; asking both at once measured no gain). With
  Tor kept, the finding alone is past the budget; the last reading, dated,
  is what Home draws until then.
- Read MetricKit's hangs once a release (read 2026-12-09 through App Store
  Connect: no hang signatures on builds 1137–1148, and no hang rate
  published, too few devices yet; read again after the next release).
- Move's selecting pass (the 2026-12-09 review, items 1–15).

## Ruled, and not reopened here

So nobody proposes them off this page, by the principle each serves.

**Yours.** No seed phrase or key import; no Keycard, hardware tap or
hardware wallet; no backup-key step or any change to how accounts are made
or recovered; no L2 escape hatch; no post-quantum owner before the Ethereum
Foundation's account ships; not Candide's module. Pimlico's public endpoint
stays the first bundler until one send in a hundred is refused.
WalletConnect's library stays linked (its analytics are off). No audit or
bounty for now, and nothing claims one.

**Private.** No private gas tank; no viewing-key reads; no app-side change
for the Privacy Pools label leak; no direct reads to save time, and Tor is
not traded for speed. Railgun's screening node through Tor is enough. No
"Scan all" on Risks: each address scans on its own tap (2026-12-09).

**Posted.** No new network without send, receive and swap together; no
request links of Casberi's own (an app's own format, Tacit's, is read and
shared); no public lending as its own venue; no writing through a connected
app; no switch to leave an app off Home; no profit, average cost or cost
basis per token (2026-12-09: it may make errors); no scam checks on Sweep,
Earn or the private deposits. A card buys on Ethereum only.

**Crafted.** No sliders, no QR on Receive, no line of subtext, no renamed
Move label; no new engine for a verb used rarely; no Buy price in the token
before the hold.

**Money.** Nothing is charged; subscriptions when the app is mature. Never
a swap fee, never affiliate links.

