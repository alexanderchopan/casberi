# The wallet spec: what is left

*Rewritten 2026-12-09 to hold only what is left. Finished work leaves this
page the day it is done (git keeps the history); what the product is lives
in `docs/product.md`, and where a line here meets a ruling there, the
ruling stands. A budget marked "proposed" is a target to argue with.*

## The goal

Your life is scattered across a hundred apps and wallets. You spend the
day switching apps to get anything done. **Casberi is a wallet that keeps
you posted and private.** Keep it Moving, Privately.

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

Settled 2026-12-09: Receive from another network is taken off, and Relay with it (its key must stay on a server; Casberi has none); sites and apps do not connect (few connect from a phone's browser, and it is the largest signing risk the app could take on); with your own node, Home keeps asking Zerion and Alchemy which tokens you hold, reads every amount from your node, and says so; Privacy Pools money opens in Casberi only (Export keys has nothing for it); 0xBow asked to open an account from a pasted root secret, and whether its placeholder app id is final (privacy-pools-website-v2#164); private exits (Railgun, Tacit) offer a fresh address,
with no "wait a day" advice of Casberi's own; Tacit keeps one deposit
address per network; Zerion keeps reading holdings before transactions
(the balance is what you open the app for); Railgun's broadcaster line
stays as drawn; Buy by card's lines are flipped, name left.

## Left for Claude

- Railgun's and Tacit's exits to a fresh address (settled 2026-12-09).
- Take off Receive from another network, and Relay with it.
- With your own node: Home's token list from Zerion and Alchemy, every
  amount from your node, and a line saying so.
- MetaMask Card's three chains side by side: 24–28 s down to 12–21 s on
  the phone; still the pass's slowest rider.
- A warm circuit load for private proofs (6–11 s today, proving 0.4–2.2 s
  of it); Railgun's proof not yet timed.
- The live total: 10.1 s on the phone, the holdings read 9 s of it
  (budget 5 s).
- A4: drop the unfiltered Zerion retry after a day of logs (2 of 2 failed).
- Read MetricKit's hangs once a release.

## Checks for later

Tests, not decisions; none is needed now. The first five move money.

- A send through Robinhood's second bundler (Alchemy answers and serves
  Casberi's EntryPoint; no send has gone through it), and the "Get ETH
  on Robinhood" door with a real refusal.
- Home after your own send: the "After your send of $20 · checking" line
  with a real send.
- Hold to "Sent" timed: Base 5 s, Ethereum 20 s.
- "Without Casberi": opening your account in Safe's app and the others,
  on a funded account.
- Walletbeat #1744: a traffic recording of each flow on a funded phone.
- Move walked with VoiceOver on.
- A real money-arriving slip, and Move's motion recorded.
- First open to an account that can receive (10 s), and new phone to
  money back (2 min, two phones).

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
