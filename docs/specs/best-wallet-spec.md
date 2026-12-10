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

Conceded on purpose: a card, tap to pay, perps, points, gas paid for you,
fifty networks, a social login, a push the second money lands, Android, a
Mac build, a browser extension.

## What is left, by principle

Each item ends in a pass line. Items marked **(phone)** need your phone
plugged in and unlocked; **(canvas)** need your ruling on a drawing first.

Parked until this list is done (user, 2026-12-09): each principle's
measures and features, then a polish pass against Crafted.

### Yours

**A. Known gap.** Portable does not yet cover Privacy Pools (its keys are
"In Casberi only"). 0xBow's app makes keys from a wallet's signature and a
Safe cannot make one, so Casberi enters a seed there and nothing else can
open it. Not a recovery script (ruled out). Read 2026-12-09: 0xBow's v2
app signs EIP-712 `SecretDerivation` (its salt from an app identifier that
is still a placeholder, "TODO-privacy-pools-v2") and keeps only the
signature's `r`, so an exportable plain key (RFC 6979) repeats it; a Safe
cannot. Casberi seeds from its own random root instead. Your call: derive
from a plain key's signature once 0xBow fixes its identifier (money already
in would move), or ask 0xBow to take a seed (outreach, after approval).

**B. Never stuck.** No network has a path without a bundler. Robinhood
asks Alchemy's bundler after Pimlico's (built 2026-12-09, on the key the
app already ships); it answers and serves EntryPoint v0.7, Casberi's
(read 2026-12-09), but no send has gone through it yet. **(phone)** Robinhood's gas needs ETH: the "Get ETH
on <network>" door is built and never seen with a real refusal. The
bundler's refusal count has never been read off a real phone. *Pass: a
send on every network survives one vendor down.*

**C. Every hand, every page.**
- Move has never been walked with VoiceOver on. **(phone)**
- At the default size Railgun's "A Railgun broadcaster sends it" now
  stacks its amount under it; rule whether that stays. Buy by card's rows
  print the value over its name ("Stripe / Card taken by"), the other way
  from every other deck.
*Pass: every verb finished with VoiceOver, the largest type and Reduce
Motion.*

**D. Trust you can check.**
- "Without Casberi": the imports themselves, on a funded account.
  **(phone)** (Safe's app lists Robinhood: its config service answers chain
  4663 with a transaction service, read 2026-12-09.)
- Your Home figure still comes from Zerion and Alchemy; with your own node
  set they are not asked of it (the sovereign path). Your ruling first: a
  node answers balances but cannot list what you hold, so Home would count
  only the tokens Casberi knows on that network (and prices still come
  from a feed, which names no address). Count that list, or keep the
  indexers and say so.
*Pass: a stranger can run every check from the repo.*

### Private

**E. Private reads.**
- **Relay stopped making deposit addresses without a key (found
  2026-12-09, live in 3.0.55):** Receive from another network says so, and
  a send whose round-ups go to another network failed whole; it now goes
  and the change keeps counting. Your call: a Relay key (shipped in the app,
  like the Alchemy key; you make the account), or NEAR Intents' 1Click,
  which makes them with no key for 0.25% more and covers Ethereum, Base and
  Robinhood. Rhino.fi, Mayan, LI.FI and Across make them only with a key.
  Either still sees your address with your IP unless it answers over Tor.
- 0xbow's relayer refuses Tor; asked in `0xbow-io/privacy-pools-core#143`.
*Pass: no read names your address outside Tor without saying so.*

**F. Connect.** Sites and apps connect to the account (ruled 2026-12-08:
do it). It starts with a design: a fresh account per app by default (a Safe
with another salt), what a site may ask, and how a request is read before
Face ID. The provider is half built (`Aztec/BrowserEthereum.swift`,
signing only, two pages). **(canvas)** *Pass: a site connects, and every
request is read in plain words before Face ID.*

### Posted

**G. Home and your own send.**
- Home drops by your own send at once and says "After your send of $20 ·
  checking" (a swap or a sweep: "After a fee of $X") until the read shows
  it (`OwnSendPending`); never seen with a real send. **(phone)**
*Pass: Home is right the moment a send of yours goes.*

### Crafted

**H. Fast.** Budgets proposed: no freeze over 250 ms; the live total in
5 s median, 15 s worst.
- The refresh pass: 105 s on the phone with the riders one at a time,
  55 s with them in lanes (C1 step 2, 2026-12-09). MetaMask Card is now
  the floor, 24–28 s on its own. The live total: 10.1 s, the holdings read
  9 s of it (budget 5 s). Zerion's transactions wait behind the 10-minute
  holdings re-read (prd §1722's ruling, so yours to change).
- The perf spec's A4: drop the unfiltered Zerion retry if a day of logs
  shows it never answers (2 of 2 failed so far).
- Read MetricKit's hangs once a release, and put the phone's spans in the
  release note.
*Pass: no freeze over 250 ms on Home, Move or a sheet's rise; the total
in 5 s median.*

**I. Measure.** Budgets proposed, none yet timed: **(phone)**
- Hold to "Sent": Base mainnet 5 s, Ethereum 20 s (real money).
- Swap: a quote 2 s after the last key (`MoveQuote`).
- A private proof in 10 s: Privacy Pools on the phone (2026-12-09)
  deposit 6.4 s, send 8.4 s, send with change 10.7 s; proving is 0.4–2.2
  s of it, loading the circuit the rest, so a warm load would bring every
  one under 3 s. Railgun's not yet timed.
- First open to an account that can receive: 10 s, nothing typed.
- New phone to money back: 2 min, nothing typed, on two real phones.
- Tor's first connect: 2.3 s on the phone, a read over it 0.7 s
  (2026-12-09).
*Pass: every budget has a number.*

**J. Fewer things, and one voice.**
- A real arrival's slip, and Move's motion, recorded on the phone.
  **(phone)**
*Pass: each ruled and built.*

### After approval

**K. Outreach.** Each needs your yes.
- Walletbeat: `walletbeat/walletbeat#1881` is open (branch
  `casberi-privacy-sovereignty` in `~/Developer/walletbeat-privacy`,
  snippets by `pnpm collect:snippets fix`), beside #1816, #1817, #1866,
  #1867. #1744 (data collection) waits on a traffic recording of each flow
  on a funded phone, with Walletbeat's `pnpm wallet-data-collection`.
- ETHBEAT: the ask to check Casberi's Railgun, zk.money and Tacit pages,
  after L.
- Being listed by Safe, Railgun, Privacy Pools, Aztec, Tacit, Helios and
  Tor: each ask drafted in `docs/marketing/listing-asks.md` (local), its
  venue to confirm.

**L. ETHBEAT's checks, run on Casberi.** zk.money passes. Each of these
needs your ruling before the ask goes: **(canvas)**
- Railgun's and Tacit's exits go back to the account that shielded
  (Railgun's submitted by it): offer a fresh address, or say the link.
- No timing or amount advice on a Railgun or Tacit exit; Privacy Pools'
  "Wait a day" could apply to all three.
- One Tacit deposit address per network, not per payer; Railgun's screening proofs are made by the node, not here.
*Pass: every check passes or is stated on its page.*

## Done 2026-12-09

- Launch freezes: none on the phone (four Time Profiler traces: six
  freezes, worst 1.08 s, to none).
- Railgun's engine reads go through Tor.
- Card spends, Steam, Snapchat and GitHub's forks, stars, branches and
  tags stored in English and said in your language.
- Every Move deck fits at the first accessibility size, no word cut;
  Buy by card and Receive from another network shot too.
- The Wallet pass halves on the phone (105 s to 55 s), its riders in
  lanes.
- Home takes a swap's or a sweep's fee off at once; the arrival slip
  prints over Home only; GitHub's verbs stored in English; Tacit reads
  your own node.
- "Without Casberi" walked and corrected; Tacit's vendored wallet read
  (it batches nothing; its spent-checks share a circuit, disclosed).
- Posted: ETHBEAT's note (`l2beat/l2beat#14372`), 0xbow's Tor issue
  (#143), Human Passport's (`passportxyz/passport#3973`), Walletbeat #1881.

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
