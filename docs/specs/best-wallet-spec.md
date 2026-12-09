# The wallet spec: what is left

*Rewritten 2026-12-09 to hold only what is left. Finished work leaves this
page the day it is done (git keeps the history); what the product is lives
in `docs/product.md`, and where a line here meets a ruling there, the
ruling stands. A budget marked "proposed" is a target to argue with.*

## The goal

**Casberi believes** in everyone's right to information, the internet and
digital privacy.

**Casberi believes in the world computer**, and Ethereum is it. Casberi
holds to Ethereum's principles: censorship-resistant, open source, private
and secure (CROPS).

**From these, Casberi is built on four principles.** The bar is one of the
best-designed apps in the world, measured against the apps people love,
not against other wallets.

1. **Yours.** On device, self-custody, more than one key, safe backups. No servers, no tracking, verified on your phone, fallbacks. Open source, exportable, portable. Accessible.
2. **Private.** Private by default, private reads, proofs on your phone. Several privacy systems, not one.
3. **Posted.** Onchain and offchain, your money and your apps on one Home. What's new, what needs you. Risks, dependencies.
4. **Crafted.** Calm is minimal and smooth. Polished is fast, exact and consistent. Alive is responsive and never in the way.

Yours leads: privacy held by someone else is a promise, so where the two
conflict, Yours wins.

Known gap: Portable does not yet cover Privacy Pools (its keys are "In
Casberi only"). Parked until the list below is done (user, 2026-12-09):
each principle's measures and features, then a polish pass against Crafted.

Conceded on purpose: a card, tap to pay, perps, points, gas paid for you,
fifty networks, a social login, a push the second money lands, Android, a
Mac build, a browser extension.

## What is left, in order

Each item ends in a pass line. Items marked **(phone)** need your phone
plugged in and unlocked; **(canvas)** need your ruling on a drawing first.

**B. Fast.** Budgets proposed: no freeze over 250 ms; the live total in
5 s median, 15 s worst.
- The launch refresh freezes the screen 9 to 12 times, 2.3 to 3.6 s in
  all, the worst 0.4 to 1.0 s (Release, your phone). No one sweep slot is
  the cause; a Time Profiler trace over the cable is next. **(phone)**
- The live total waits only on what is lent (`LendMove.readLent`, built
  2026-12-09): each market's aToken balance, Olla's stake and requests, and
  prices; gas, holdings, reserves and Olla's archive call follow behind it.
  Not yet timed on the phone (was 10 s). **(phone)**
- Home drops by your own send at once and says "After your send of $20 ·
  checking" until the read shows it (built 2026-12-09, `OwnSendPending`);
  never seen with a real send. A swap's fee and a sweep are not taken off.
  **(phone)**
- The full refresh took about 2½ minutes: approvals 78 s, Peer 31 s. Both
  now read every wallet side by side, four at a time, and ask Base's log
  host first instead of paying a refused round trip a chunk (`RPCLead`,
  built 2026-12-09). On the phone: the pass 116 s (was ~150), approvals
  7.9 s, Peer 0.9 s; after hours away Peer still takes 78 s catching up.
  Next: transfers landing (~55 s) and MetaMask Card (17.6 s).
- Transfers landing, read on the phone 2026-12-09: Zerion's transactions
  3 s, or 36 s when they queue behind the 10-minute holdings re-read;
  Alchemy's reads 3–6 s; Tacit 3–4 s; counterparty names 10 s every launch,
  because 22 spam transfers never land and their 14 senders were named
  again each pass. Names now go only to what lands (being built). Left:
  transactions queued behind holdings. **(phone)**
- The perf spec's open items: A4, C1 step 2, D (`wallet-perf-spec.md`).
- Read MetricKit's hangs once a release, and put the phone's spans in the
  release note.
*Pass: no freeze over 250 ms on Home, Move or a sheet's rise; the total
in 5 s median.*

**C. Measure.** Budgets proposed, none yet timed: **(phone)**
- Hold to "Sent": Base mainnet 5 s, Ethereum 20 s (real money).
- Swap: a quote 2 s after the last key (`MoveQuote`).
- A private proof in 10 s: Railgun's and Privacy Pools' on a phone
  (`-privacyEngineProbe bench`).
- First open to an account that can receive: 10 s, nothing typed.
- New phone to money back: 2 min, nothing typed, on two real phones.
- Tor's first connect.
*Pass: every budget has a number.*

**E. Never stuck.** No network has a path without a bundler. Robinhood
asks Alchemy's bundler after Pimlico's (built 2026-12-09, on the key the
app already ships); no send has gone through it yet, so whether it takes
one priced by the node is unmeasured. **(phone)** Robinhood's gas needs ETH: the "Get ETH
on <network>" door is built and never seen with a real refusal. The
bundler's refusal count has never been read off a real phone. *Pass: a
send on every network survives one vendor down.*

**G. Fewer things, and one voice.** **(canvas)**
- Words (read 2026-12-09, not built): a wallet title is stored in English
  on purpose: `WalletRowWords` and the receipt parse it back ("Swapped ",
  "Settled ", "Approved ") and say it in your language. Two gaps: Plasma
  One stores "Settled … of card spending" already translated, so in
  Spanish the row-words parse misses it; and GitHub events, Solana, Steam
  and Snapchat land English-only with no display layer. Fix: store English
  everywhere, translate at display.
- An arrival slip drew over Statement and Move's menu on the demo; check a
  real arrival. Move's motion, recorded on the phone. **(phone)**
*Pass: each ruled and built.*

**H. Every hand, every page.**
- Move has never been walked with VoiceOver on. **(phone)**
- The page pass (2026-12-09, `move-deck-sweep.sh` on the SE, 17 decks):
  in Spanish every deck fits. Move's text stops at the first accessibility
  size (ruled 2026-12-09); Send fits there whole, the other 16 decks are
  not reshot at it yet. Still unshot: each deck failed or waiting,
  and Buy by card and Receive past the menu (no hook reaches them).
*Pass: every verb finished with VoiceOver, the largest type and Reduce
Motion.*

**I. Trust you can check.**
- "Without Casberi" (`docs/without-casberi.md`) has never been walked end
  to end.
- Your Home figure still comes from Zerion and Alchemy; with your own node
  set they are not asked of it (the sovereign path).
- Privacy Pools' keys cannot be exported, so Yours is not fully portable
  (to come back to, user 2026-12-09). 0xBow's app makes keys from a
  wallet's signature and a Safe cannot make one, so Casberi enters a seed
  there and nothing else can open it. Not a recovery script (ruled out).
  Open: derive the keys from a signature an exportable plain key can
  repeat (0xBow's message unverified; money already in would move), or
  ask 0xBow to take a seed (outreach, after Apple approves).
- Relay sees your address with your IP; another route whenever one is
  within a stated margin.
- 0xbow's relayer refuses Tor: Google's 403 on 8 of 8 circuits, the same
  request direct got its quote (2026-12-09). Asked in
  `0xbow-io/privacy-pools-core#143`. Bitrefill through Tor, if it answers there.
- Tacit's vendored wallet file's own batching is unread.
*Pass: a stranger can run every check from the repo.*

**J. Connect.** Sites and apps connect to the account (ruled 2026-12-08:
do it). It starts with a design: a fresh account per app by default (a Safe
with another salt), what a site may ask, and how a request is read before
Face ID. The provider is half built (`Aztec/BrowserEthereum.swift`,
signing only, two pages). **(canvas)** *Pass: a site connects, and every
request is read in plain words before Face ID.*

**K. After Apple approves the release in review.** Nothing goes out
before, and each needs your yes: Walletbeat (one PR is already open,
`walletbeat/walletbeat#1744`, data collection; the rest is drafted in
`docs/marketing/walletbeat/`: 22 of 35 fields from build 1146, 13 open
questions, and five places where `make.py` claims more than 1146 does,
which the infographic must drop first); ETHBEAT's
note (`docs/marketing/ethbeat-note.md`, as an issue on `l2beat/l2beat`);
an ask to be checked on its Railgun, zk.money and Tacit pages only after
Casberi has run ETHBEAT's own checks on those three itself; Human Passport's Tor note
(`docs/marketing/passport-tor-note.md`); being listed by Safe, Railgun,
Privacy Pools, Aztec, Tacit, Helios and Tor.

## Ruled, and not reopened here

So nobody proposes them off this page: a seed phrase or key import; Keycard
or a hardware tap; hardware wallet support; a backup-key step or any change
to how accounts are made or recovered; the L2 escape hatch; a new network
without send, receive and swap together; request links of Casberi's own (an
app's own format, Tacit's, is read and shared); a private gas tank; public
lending as its own venue; a new engine for a verb used rarely; a swap fee;
affiliate links; writing through a connected app; viewing-key reads; a
post-quantum owner before the Ethereum Foundation's account ships; app-side
changes for the Privacy Pools label leak; sliders, a QR on Receive, a line
of subtext, a renamed Move label; Candide's module; direct reads to save
time; a "Scan all" on Risks (each address scans on its own tap, for
privacy, 2026-12-09); profit, average cost or any cost basis per token
(2026-12-09: it may make errors); a switch to leave an app off Home; Buy's price in the
token before the hold; scam checks on Sweep, Earn and the private deposits.

No audit or bounty for now, and nothing claims one. Nothing is charged;
subscriptions when the app is mature, never a swap fee. A card buys on
Ethereum only. Pimlico's public endpoint stays the first bundler until the
refusal count says one send in a hundred is refused. WalletConnect's
library stays linked (its analytics are off). Railgun's screening node
through Tor is enough. Tor is not traded for speed.

## Sources

Read 2026-12-08 by research passes; secondary where marked, and none
re-checked by hand. The code read is three passes on the same date; the
lines spot-checked by hand are the Home stamp, Nymis's route, the Railgun
refresh, the missing analytics switch and the proof fall-through.

- Walletbeat: `github.com/walletbeat/walletbeat`
  (`src/schema/stages/software-wallet-stages.ts`,
  `data/software-wallets/casberi.ts`), `beta.walletbeat.eth.limo`.
- ETHBEAT privacy reviews: `ethbeat.org/privacy/projects/privacy-pools-v2`,
  `/railgun`, `/zkmoneyv6`, `/tacit-pay`.
- BN254: `blog.ethereum.org/2026/12/06/bn254-security-warning`; and
  `docs/pq-inventory.md`.
- Swap fees, outages and shutdowns: The Block, Cointelegraph, each wallet's
  help pages and App Store notes (secondary).
- Pimlico's public endpoint:
  `docs.pimlico.io/references/bundler/public-endpoint`. Circle Paymaster:
  `developers.circle.com/paymaster`. Apple's NFC terms:
  `developer.apple.com/support/nfc-se-platform`.
- Kohaku: `github.com/ethereum/kohaku`. The privacy roadmap:
  `ethereum-magicians.org/t/a-maximally-simple-l1-privacy-roadmap/23459`.
