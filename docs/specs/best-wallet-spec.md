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

## Needs you

Everything left that only you can settle, as one question each. Nothing
here is done; what is done is gone from this spec (git keeps it).

### Decide

1. **Receive from another network is broken (live in 3.0.55).** Relay now
   refuses deposit addresses without a key. Pick one: a Relay API key (you
   make the account; it ships in the app like the Alchemy key), or NEAR
   Intents' 1Click (no key, 0.25% more, covers Ethereum, Base and
   Robinhood). Round-ups to another network wait until then.
2. **Your own node and Home.** A node can't list which tokens you hold.
   With your node set, should Home count only the tokens Casberi knows on
   that network, or keep asking Zerion and Alchemy for the list and say so?
3. **Privacy Pools keys only open in Casberi.** 0xBow's app derives keys
   from a plain key's signature; a Safe can't make one. Derive Casberi's the
   same way once 0xBow fixes its placeholder app id (money already in would
   move), or ask 0xBow to accept a seed?
4. **Private exits (ETHBEAT's checks).** Railgun's and Tacit's exits go
   back to the account that shielded: offer a fresh address, or say the
   link on the page? Should Privacy Pools' "Wait a day" advice apply to
   Railgun and Tacit too? One Tacit deposit address per network, not per
   payer: keep and say so, or change?
5. **Zerion order.** Holdings are re-read before transactions (prd §1722),
   so new transactions can wait up to 36 s. Keep, or transactions first?
6. **Two Move layouts.** Railgun's "A Railgun broadcaster sends it" now puts
   its amount on the next line at normal size; keep? Buy by card prints the
   value above its name ("Stripe / Card taken by"), unlike every other
   page; flip it?
7. **Connect (sites and apps).** Ruled "do it" 2026-12-08; it needs your
   call on a drawing: a fresh account per app by default, what a site may
   ask, and how a request reads before Face ID.

### With your phone and real money

Each moves money, so each needs you there to approve it.

8. A send through Robinhood's second bundler (Alchemy answers and serves
   Casberi's EntryPoint; no send has gone through it), and the "Get ETH
   on Robinhood" door with a real refusal.
9. Home after your own send: the "After your send of $20 · checking" line
   with a real send.
10. Hold to "Sent" timed: Base 5 s, Ethereum 20 s.
11. "Without Casberi": opening your account in Safe's app and the others,
    on a funded account.
12. Walletbeat #1744: a traffic recording of each flow on a funded phone.

### With your phone, no money

13. Move walked with VoiceOver on.
14. A real money-arriving slip, and Move's motion recorded.
15. First open to an account that can receive (10 s), and new phone to
    money back (2 min, two phones).

### Your yes to send

16. Walletbeat `#1881` review comments as they come; the ETHBEAT ask to
    check Casberi's pages (after 4); listing asks to Safe, Railgun,
    Privacy Pools, Aztec, Tacit, Helios and Tor, drafted in
    `docs/marketing/listing-asks.md`. All after Apple approves the release.

## Left for Claude

- MetaMask Card's three chains side by side (24–28 s, the pass's floor):
  built, measuring on the phone.
- A warm circuit load for private proofs (6–11 s today, proving 0.4–2.2 s
  of it); Railgun's proof not yet timed.
- The live total: 10.1 s on the phone, the holdings read 9 s of it
  (budget 5 s).
- A4: drop the unfiltered Zerion retry after a day of logs (2 of 2 failed).
- Read MetricKit's hangs once a release.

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
