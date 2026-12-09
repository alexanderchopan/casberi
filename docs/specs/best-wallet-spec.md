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
open it. Not a recovery script (ruled out). Open: derive the keys from a
signature an exportable plain key can repeat (0xBow's message unverified;
money already in would move), or ask 0xBow to take a seed (outreach, after
Apple approves).

**B. Never stuck.** No network has a path without a bundler. Robinhood
asks Alchemy's bundler after Pimlico's (built 2026-12-09, on the key the
app already ships); no send has gone through it yet, so whether it takes
one priced by the node is unmeasured. **(phone)** Robinhood's gas needs ETH: the "Get ETH
on <network>" door is built and never seen with a real refusal. The
bundler's refusal count has never been read off a real phone. *Pass: a
send on every network survives one vendor down.*

**C. Every hand, every page.**
- Move has never been walked with VoiceOver on. **(phone)**
- The page pass (2026-12-09, `move-deck-sweep.sh` on the SE, 17 decks):
  in Spanish every deck fits. Move's text stops at the first accessibility
  size (ruled 2026-12-09); all 17 decks shot there (iPhone 17 Pro,
  `move-decks-20261209-152705`): they hold, but three cut words: Send's
  pay apps ("Cas…", "Ven…") and its field's hint, Railgun Swap's first
  fact label ("Y…"), Earn's title row at the edge. Still unshot: each deck
  failed or waiting, and Buy by card and Receive past the menu (no hook
  reaches them).
*Pass: every verb finished with VoiceOver, the largest type and Reduce
Motion.*

**D. Trust you can check.**
- "Without Casberi" was walked from a Mac (2026-12-09) and corrected: the
  source's path, Aztec's co-signer, the Safe owner add being one
  transaction a network, two Railgun phrases. Left: whether Safe's app
  lists Robinhood (its API refuses a script; look in a browser), and the
  imports themselves, which need a funded account. **(phone)**
- Your Home figure still comes from Zerion and Alchemy; with your own node
  set they are not asked of it (the sovereign path).
*Pass: a stranger can run every check from the repo.*

### Private

**E. Private reads.**
- Relay sees your address with your IP when it makes a deposit address
  for money on another network (`YourAccountChain.depositAddress`); no
  other provider makes those, so another route waits for one. Bitrefill
  does not answer through Tor (Cloudflare challenges every exit, three
  circuits, 2026-12-08): it goes direct and Move's receipt says so.
- 0xbow's relayer refuses Tor: Google's 403 on 8 of 8 circuits, the same
  request direct got its quote (2026-12-09). Asked in
  `0xbow-io/privacy-pools-core#143`.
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
  checking" until the read shows it (`OwnSendPending`); never seen with a
  real send. A swap's fee and a sweep are not taken off. **(phone)**
*Pass: Home is right the moment a send of yours goes.*

### Crafted

**H. Fast.** Budgets proposed: no freeze over 250 ms; the live total in
5 s median, 15 s worst.
- Launch freezes: none. Traced four times on the phone (Time Profiler,
  Release): six freezes (worst 1.08 s), then five, then three, then none
  (2026-12-09, e49983f08). Off the main thread or read once: the dedupe,
  GitHub's dedupe and watch lists, Home's Needs you and sections, the
  notify sweep (paged), the contact index.
- The refresh pass, 116 s on the phone; transfers land in 20 s (was
  24–57, names now go only to what lands). What is left in it: Zerion's
  transactions queue behind the 10-minute holdings re-read (3 s, or 36 s);
  Alchemy's transfer reads 9–12 s; MetaMask Card 17.6 s; Peer 78 s after
  hours away. **(phone)**
- The perf spec's open item A4: drop the unfiltered Zerion retry if a day
  of logs shows it never answers (2 of 2 failed so far). Then C1 step 2
  and D (`wallet-perf-spec.md`).
- Read MetricKit's hangs once a release, and put the phone's spans in the
  release note.
*Pass: no freeze over 250 ms on Home, Move or a sheet's rise; the total
in 5 s median.*

**I. Measure.** Budgets proposed, none yet timed: **(phone)**
- Hold to "Sent": Base mainnet 5 s, Ethereum 20 s (real money).
- Swap: a quote 2 s after the last key (`MoveQuote`).
- A private proof in 10 s: Railgun's and Privacy Pools' on a phone
  (`-privacyEngineProbe bench`).
- First open to an account that can receive: 10 s, nothing typed.
- New phone to money back: 2 min, nothing typed, on two real phones.
- Tor's first connect.
*Pass: every budget has a number.*

**J. Fewer things, and one voice.** **(canvas)**
- Words: card spends (Plasma One, MetaMask Card, ether.fi Cash) are
  stored in English and said in your language by `WalletRowWords`; Steam,
  Snapchat and GitHub's forks and stars by `StoredTitle` (2026-12-09).
  GitHub's new branches and tags too. A pull request's verb is still
  stored translated (`GitHubEventShape.verb`); it draws right, but a
  phone that changes language keeps the old word.
- An arrival slip drew over Statement and Move's menu on the demo; check a
  real arrival. Move's motion, recorded on the phone. **(phone)**
*Pass: each ruled and built.*

### After approval

**K. After Apple approves the release in review.** Nothing goes out
before, and each needs your yes: Walletbeat (3.0.55's transaction
privacy, bridging, app isolation and submission opened 2026-12-09 as
`walletbeat/walletbeat#1881`, branch `casberi-privacy-sovereignty` in
`~/Developer/walletbeat-privacy`, snippets by `pnpm collect:snippets fix`; open beside it #1816, #1817, #1866, #1867;
#1744, data collection, waits on a traffic recording of each flow on a
funded phone, with Walletbeat's `pnpm wallet-data-collection`); ETHBEAT's
note (posted 2026-12-09, `l2beat/l2beat#14372`);
an ask to be checked on its Railgun, zk.money and Tacit pages, after the
self-check below; Human Passport's Tor note (posted 2026-12-08,
`passportxyz/passport#3973`); being listed by Safe, Railgun,
Privacy Pools, Aztec, Tacit, Helios and Tor.

**L. ETHBEAT's checks, run on Casberi (2026-12-09, at build-1146).**
zk.money passes; Railgun's engine reads now go through Tor. Each of these
needs your ruling before the ask goes:
- Railgun's and Tacit's exits go back to the account that shielded
  (Railgun's submitted by it): offer a fresh address, or say the link.
- No timing or amount advice on a Railgun or Tacit exit; Privacy Pools'
  "Wait a day" could apply to all three.
- Tacit ignores your own node; one Tacit deposit address per network, not
  per payer; Railgun's screening proofs are made by the node, not here.
- Tacit's spent-checks share one circuit (disclosed). A circuit per note
  is not taken: seconds each, and timing links them anyway.
**(canvas)** *Pass: every check passes or is stated on its page.*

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
