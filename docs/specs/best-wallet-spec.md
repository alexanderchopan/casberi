# The wallet spec: what is left

*Rewritten 2026-12-09 to hold only what is left. Finished work leaves this
page the day it is done (git keeps the history); what the product is lives
in `docs/product.md`, and where a line here meets a ruling there, the
ruling stands. A budget marked "proposed" is a target to argue with.*

## The goal

**Casberi is the wallet with nothing in between: no server, no account and
no tracker between you and your money, and it is still the calmest wallet to
use.** The best-to-use wallets run servers that hold your addresses with
your IP and charge up to 1% a swap; the most private are hard to use or gone
from the phone. Casberi means to lead on both:

1. **Nothing in between.** No Casberi server; every host declared and
   shown; every read that names a wallet through Tor; reads proven on the
   phone.
2. **Private is the ordinary path.** Private places first in Send, proofs
   on the phone.
3. **Calm.** One root, one button, one page per verb, and a state that never
   claims more than its data.
4. **Posted.** Your money and the apps you build with on one Home.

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
- The live total takes 10 s because it waits that long for Earn; Earn's own
  read (Aave per market, Olla's archive call, gas and prices, over Tor) is
  what is slow.
- Your own move changes the balance only when a read returns (it reads
  again at 30 s and 150 s). Taking the amount and fee off at once, from the
  receipt, needs a stamp on Home's figure until the read confirms: how it
  looks is your ruling. **(canvas)**
- The full refresh takes about 2½ minutes: approvals 78 s, Peer 31 s.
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

**D. Proven, or says it is not.** Every figure on Base and Robinhood is
proven by nothing and says nothing. Saying it on every such row ("Base ·
not proven") is wording on every list, so it waits on your ruling. Where a proof fails on Ethereum, the
unproven answer is used and only Move, Holdings and the Nodes page say so.
*Pass: no figure stands as proven that is not.*

**E. Never stuck.** One bundler on Robinhood (Pimlico) and no path
without a bundler, so one party can stop a send there. Candide's public
endpoint refuses chain 4663; Alchemy's bundler answers there with
EntryPoint v0.7 on the key the app already ships (2026-12-09). Adding it
second, after Pimlico, makes that read-only key carry sends: your call. Robinhood's gas needs ETH: the "Get ETH
on <network>" door is built and never seen with a real refusal. The
bundler's refusal count has never been read off a real phone. *Pass: a
send on every network survives one vendor down.*

**F. Safe in every verb.** Both need your ruling:
- Dust in ETH, or in a token you hold, shows in the list; a lookalike
  sender is marked, not hidden. Hide dust under a floor, or keep it?
- Profit and average cost per token: nothing computes a cost basis.
  Build it, or rule it out?
*Pass: each is met or ruled out.*

**G. Fewer things, and one voice.** **(canvas)**
- Move at the largest text: its rows overlap (From over To). Cap Move's
  text at the first accessibility size, or rebuild its rows to grow.
- From Fable's read, not yet drawn: the Watchlist names ETH three times
  with one token; Round-ups' rows all start "Send … USDC"; Accounts' "Aztec
  · On Aztec"; Linked and Statement give a figure both an eyebrow and a
  sub-line; Transactions' count and caption repeat the chart.
- Words: titles are stored in English as they land ("Settled … of card
  spending"), so another language reads them in English.
- An arrival slip drew over Statement and Move's menu on the demo; check a
  real arrival. Move's motion, recorded on the phone. **(phone)**
*Pass: each ruled and built.*

**H. Every hand, every page.**
- Move has never been walked with VoiceOver on. **(phone)**
- The page pass (2026-12-09, `move-deck-sweep.sh` on the SE, 17 decks):
  in Spanish every deck fits. At the largest text every deck overlaps
  (rows over rows, Earn and Gift cards cut at the sides), which waits on
  G's cap-or-rebuild ruling. Still unshot: each deck failed or waiting,
  and Buy by card and Receive past the menu (no hook reaches them).
*Pass: every verb finished with VoiceOver, the largest type and Reduce
Motion.*

**I. Trust you can check.**
- "Without Casberi" (`docs/without-casberi.md`) has never been walked end
  to end.
- Your Home figure still comes from Zerion and Alchemy; with your own node
  set they are not asked of it (the sovereign path).
- No screen says that the Ethereum Foundation's BN254 warning covers every
  private place (`pq-inventory.md` step 3).
- Privacy Pools' keys cannot be exported (0xBow takes no seed).
- Relay sees your address with your IP; another route whenever one is
  within a stated margin. Bitrefill through Tor, if it answers there.
- Tacit's vendored wallet file's own batching is unread.
*Pass: a stranger can run every check from the repo.*

**J. Connect.** Sites and apps connect to the account (ruled 2026-12-08:
do it). It starts with a design: a fresh account per app by default (a Safe
with another salt), what a site may ask, and how a request is read before
Face ID. The provider is half built (`Aztec/BrowserEthereum.swift`,
signing only, two pages). **(canvas)** *Pass: a site connects, and every
request is read in plain words before Face ID.*

**K. After Apple approves the release in review.** Nothing goes out
before, and each needs your yes: the Walletbeat pull request (38 blank
fields, evidence in `design/walletbeat-infographic/make.py`); ETHBEAT's
note (`docs/marketing/ethbeat-note.md`) and an ask to be checked on its
Railgun, zk.money and Tacit pages; Human Passport's Tor note
(`docs/marketing/passport-tor-note.md`); being listed by Safe, Railgun,
Privacy Pools, Aztec, Tacit, Helios and Tor.

## Before every store release: the money walk

Done on a phone with real money, each to a pass line; the release note
says which were walked.

1. Make an account. Receive on Base.
2. Buy by card.
3. Send to a name, publicly. Send to the same person again.
4. Send privately from each private place that holds money.
5. Make money private in each place; wait it out; get the notice.
6. Swap on one network. Swap across two. Place and cancel a limit order.
7. Earn: in and out.
8. Sweep.
9. Revoke a permission.
10. Lose the phone: recover on a second device.
11. Export a key; open the account outside Casberi with it.
12. Break it on purpose: no gas, under a minimum, offline, Tor down, the
    first bundler down, a quote that moved. Each ends in words and a next
    step.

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
privacy, 2026-12-09); a switch to leave an app off Home; Buy's price in the
token before the hold; scam checks on Sweep, Earn and the private deposits.

No audit or bounty for now, and nothing claims one. Nothing is charged;
subscriptions when the app is mature, never a swap fee. A card buys on
Ethereum only. The bundler stays on Pimlico's public endpoint until the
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
