# The wallet spec: best to use, purest to hold

*2026-12-08. A proposal, not a ruling. Where a line here meets a ruling in
`docs/product.md`, `docs/design-system.md` or a parked decision, the ruling
stands. A number marked "proposed" is a target to argue with. "Unmeasured"
and "to check" mean exactly that: nothing is ranked against them until they
are filled in. Competitor facts are from a web read on this date (sources at
the foot). Casberi's are from a read of the code on this date (three passes
over `Model/`, `Screens/`, `Shell/`, `tools/` and `NetworkReach.swift`),
cited by file; none is from a walk on a phone, and a line marked "read, not
run" has not been confirmed by a build.*

## 1. The claim

**Casberi is the wallet with nothing in between: no server, no account and
no tracker between you and your money, and it is still the calmest wallet to
use.**

No wallet leads on both halves today.

- **The best to use** (Rainbow, Phantom, Coinbase Wallet, MetaMask, Rabby,
  Zerion) each run servers that hold your addresses with your IP, and pay
  for themselves from order flow: a swap fee of 0.85% at Rainbow and
  Phantom, 0.875% at MetaMask, up to 1% at Coinbase. In 2026 every one of
  them added perps, predictions or a card. That is scope bought with
  partners, not a better wallet.
- **The most private** are hard to use or gone from the phone: Railway's
  mobile apps are discontinued, RailOxide and Sparrow are desktop, Zodl is
  Zcash. On Walletbeat every rated software wallet is Stage 0; the leader,
  Ambire, fails private transfers, chain verification and app isolation.
- **Vendors fail.** Phantom's backend went down in April and balances
  vanished. Fluidkey's server-held viewing keys cost its users $1.6M in
  November. Family, Legend and Gnosis Pay's consumer card all wound down in
  2026.

### Best at, and each must stay checkable

1. **Nothing in between.** No Casberi server in any path. Every host
   declared and shown. Every read that names a wallet goes through Tor.
   Ethereum reads are proven on the phone. No Walletbeat-rated wallet does
   the last two. *The Tor sentence is not yet true: section 4 lists four
   services that carry your address outside it without saying so. The
   claim is not to be made until section 8, B is done.*
2. **Private is the ordinary path.** Send leads with the private places;
   proofs are made on the phone; four protocols in one Move. No other
   Ethereum wallet offers private first.
3. **Calm.** One root, one button, one page per verb, paper for what
   happened, and a state that never claims more than its data.
4. **Posted.** Your money and the apps you build with on one Home, with no
   server needed for it. No other wallet has this.

### Conceded on purpose

A card, tap to pay, perps, points, gas paid for you, fifty networks, a
social login, a push the second money lands. Each costs a server, a licence
or a partner. Section 5 gives what Casberi has in place of each, and says
where there is nothing.

## 2. Where it stands

| Area | Have | Gap |
|---|---|---|
| Account | Safe on Base, Ethereum, Robinhood. Secure Enclave key, rotated every send. Recovery through iCloud Keychain. Optional co-signer. Export per place. No phrase, email or form. | Privacy Pools' keys cannot be exported (0xBow takes no seed). |
| Move | Five verbs on one template: pad, paper, hold, slip. Plain-word signing (ERC-7730, bundled), simulation before Face ID, lookalike warnings. No wallet fee on a swap. | No site or app can connect to the account. |
| Gas | In USDC on Base (Circle) and Ethereum (Pimlico). | Robinhood needs ETH. |
| Private | Privacy Pools, Railgun, Aztec, Tacit; proofs on the phone; private first in Send. | Each place has its own wait and rule. ETHBEAT's "Leaks more" flag on Privacy Pools v2 is fixed in `f8e49ab58` (2026-12-08), not yet released or re-reviewed. **Railgun's screening node is asked about your own notes, directly** (section 4). |
| Reads | Tor, a circuit a wallet. Helios proves Ethereum. Your own node per network, and your own beacon node. | Base and Robinhood are not proven. A Tor read has taken 6 to 45 s. **Five services carry your address outside Tor, and a failed proof falls back to the unproven answer** (section 4). |
| Speed | Instruments exist (`WalletPerf`, `MoveQuote`, MetricKit, `-perfReadingsProbe`). The last reading is kept and drawn first. | **Never baselined on a phone.** `wallet-perf-spec.md`'s Baseline is empty. Your own move does not change the balance until a Tor read returns. |
| Trust | Public GPL-3.0 repo, 110 services and 241 hosts declared and shown with receipts, `verify-it-yourself.md`, a threat model. By Casberi's own count it meets 25 of Walletbeat's 37 criteria. | No audit, no bounty. **Walletbeat lists Casberi with 38 fields unrated** (`data/software-wallets/casberi.ts`, last updated 2026-11-18): the light client, private transfers, scam alerts, own node, revoke and chain-specific addresses are all blank there. One linked library is not open source (WalletConnect's), and it sends its own analytics. |
| Money for the work | Nothing is charged. | Nothing pays for an audit or a second pair of eyes. |
| Reach | iPhone and iPad; five languages, four machine-drafted. | No Android, Mac or browser. |

## 3. The bar

"Best" has to be a number or a yes. No leading wallet publishes these
numbers, so the budgets are **proposed**. "Today" is what the code does,
with its file; a time is given only where one was recorded, with its device
and date. The first job (section 8, A) is to take each time on a real
phone, a Release build, the owner's accounts.

| # | Moment | Budget (proposed) | Today, from the code | What closes it |
|---|---|---|---|---|
| 1 | Cold launch to Home, last reading drawn, hand free | 1 s | The last reading is kept and drawn before any read (`WalletLastReading`, `FeedScreen+Actions.swift:410`). No wallet time recorded. Whole app, build 525, iPhone 17 Pro: 1.3 s to first screen (2026-09-06). | Measure `WalletOpen`; then `wallet-perf-spec.md` B |
| 2 | Last reading to live balance, on Tor | 5 s median, 15 s worst | Unmeasured on a phone. Tor's connect on a phone is unmeasured; Zerion took 6 to 45 s for a heavy wallet on a Mac (2026-10-24). **Home never says how old the reading is**: the stamp is drawn only if the line starts "as of", and the line is "$3.2K · as of 5m ago" (`FeedScreen+HomeHead.swift:191`). | Fix the stamp; measure `WalletCurrent` |
| 3 | Balance after your own move | at once, from the receipt | **Waits for a Tor read.** A landed send only bumps counters (`MoveSentence.swift:10253`); the figure moves when the next ingest pass lands the row, or the 10-minute window lapses. | Take the amount and fee off the figure when the move lands, stamped until the read confirms |
| 4 | Home to a send ready to hold, to someone you have paid | 4 taps and the amount | **4 taps and the amount**: Move, Send, token, the Recent row. "Again" makes it 4 with no typing, for the last send only. Recent shows one person; anyone else is typed (`MoveSentence.swift:6756`). | A design round on To: more than one recent |
| 5 | Hold to "Sent", Base | 5 s | 3.9 s and 3.7 s on Base Sepolia, iPhone 17 Pro Max (2026-10-19). Mainnet unmeasured. | Measure |
| 6 | Hold to "Sent", Ethereum | 20 s | Unmeasured. | Measure |
| 7 | Swap: quote after the last key | 2 s | Asked 0.3 s after the last key, the stale request cancelled, timed as `MoveQuote`; no number recorded. **The old figure is cleared on every key** (`quote = nil`, `MoveSentence.swift:10860`); `staleBack` holds it and nothing draws it. | Draw the held figure, dimmed, until the new one lands |
| 8 | Private send: proof made | 10 s | Aztec 2.1 s a proof, 10.5 s a send (iPhone 17 Pro Max, a spike app). Tacit about 8 s (phone, 2026-11-25). Privacy Pools 3 to 4 s **on the simulator only**. Railgun: no proof time recorded; its first sync took 61 s on a phone. | `-privacyEngineProbe bench` and Railgun's on the phone |
| 9 | First open to an account that can receive | 10 s, nothing typed | One tap, nothing typed, no network: an Enclave key and a locally computed address (`YourAccountFirstOpen.swift:38`). Untimed. | Time it |
| 10 | First open to first dollar | 3 min | **No Apple Pay anywhere. The card seller on Base is switched off** (`shippedRampKey = nil`, `CardOnramp.swift`), so a first dollar by card arrives on Ethereum through Stripe. | Section 9, decision 9 |
| 11 | New phone to money back | 2 min, nothing typed | The account is offered from iCloud Keychain; a new key is made and the recovery key moves the account, network by network. 6.1 s and 3.9 s on one phone, testnet. **Never run on two phones.** | The walk's step 10 |
| 12 | Home to an address copied | 2 taps | **3 taps**: Move, Receive, the Public row. Nothing on Home copies. | A design round, or accept 3 |
| 13 | A wait over 2 s names its step | every one | Move does (the slip; "Connecting to Tor"). A slow Home read is a skeleton and "Loading…" (`WalletScopeEmptyFigure.swift:45`). | One line under the figure: what is being read |
| 14 | A wait over 10 s says when it ends, and notifies | every one | Nine waits notify. **A public send or swap, and an Across crossing, do not.** Aztec's exit counts down; Railgun says "about an hour"; Privacy Pools' review gives no time on its row ("usually within 15 minutes" is in the guide only). | Notify the two; a time on the review row |
| 15 | A failed move: what happened, did money move, one next step | every one | Five ways of saying it. `RelayerRefusal` (Privacy Pools) is the model: eight cases, each ending "Nothing was sent". Railgun, Aztec, Tacit and Earn word theirs by hand; some Across failures do not say whether money moved. Robinhood with no ETH says "Add x ETH" and offers no way to. | One type for every verb |
| 16 | No hang over 250 ms on Home, Move, a sheet's rise | none | MetricKit keeps 90 days of hangs; **no screen or doc has ever shown them** (`-metricsProbe` only). | Read it off the phone once a release |
| 17 | VoiceOver, largest type, Reduce Motion: every verb finished | yes | Three static audits pass (labels and 44 pt, motion, type). Hold has a VoiceOver action (`MoveDeck.swift:874`). No other way round a 0.5 s hold, and Move has never been walked with VoiceOver on. | Walk it; decide Switch Control |

Two rules sit over the table.

- **Tor is not traded for speed** (ruled 2026-10-29). Speed comes from the
  last reading drawn at once, reads started early and in parallel, facts
  that rarely change kept, and the receipt updating the balance.
- **A budget missed is said, not hidden**: an old reading carries its age.
  Row 2 shows this rule is broken on Home today.

### Table stakes

What the leaders all have in late 2026 and that needs no server. Read from
the code 2026-12-08.

| The leaders do | Casberi | Where |
|---|---|---|
| Lookalike address stopped, the two shown side by side | **Partly.** Send warns in amber, shakes, and the verb becomes "Send anyway"; it does not block. The two addresses in full, the differing character marked, are drawn on the address card and a flagged transfer's sheet, not in Send. | `MoveWarnings.swift:134`, `AddressBookViews.swift:1791` |
| A first payment to an address says so | Yes: an amber "New" on To. | `MoveWarnings.swift:94` |
| The same check when an address is pasted | Yes; a paste also mends O for 0 and refuses a bad checksum. | `MoveSentence.swift:10979` |
| The same check when an address is copied | **Partly.** A flagged transfer's sheet offers the real address in place of Copy. An unflagged row copies unchecked. | `ThingSheetView.swift:3496` |
| Dust and zero-value poisoning kept out of the list | **Partly.** Tokens you do not hold, spam NFTs and zero-value transfers are dropped. A lookalike sender is marked, not hidden. Dust in ETH, or in a token you hold, shows. | `WalletIngest.swift:735` |
| Balance change simulated before signing | Yes, on all three networks; a swap that cannot be simulated is refused. A send that cannot be simulated goes ahead, marked "Not simulated". | `YourAccountChain.swift:908` |
| Typed data and calls in plain words | Yes. | `ClearSign.swift` |
| Unlimited approval flagged; revoke in one tap | Yes for your account (a tap and Face ID, or "Revoke all"). A followed wallet links out. | `FeedScreen+WalletSecurity.swift:432` |
| Scam, sanction and contract-age checks before a move | **Send and Swap only.** Sweep, Earn, Buy and the private deposits run none. | `MoveSentence.swift:5522` |
| One balance a token across networks | Yes. | Holdings › All |
| Amount typed in dollars | Yes, one button flips it. | `MoveSentence.swift:3746` |
| Approve and swap in one signature | Yes. | the account batches |
| Profit and average cost per token | **No.** Nothing computes a cost basis. | none |
| Balances and Send survive a vendor's outage | **Not proven.** Two bundlers on Base and Ethereum, **one on Robinhood**, and no path without a bundler. | `YourAccountOp.swift:43` |
| Connect to a site | **No**, but the part exists: an EIP-1193 provider named "Casberi" is injected for two pages (Human Passport, zk.money's claim), signing only. | `Aztec/BrowserEthereum.swift` |

### The money walk

One developer has no QA team, so the walk is the test. Before a store
release these are done on a phone with real money, each to a pass line;
`journeys.sh` and the DEBUG hooks drive what they can, and the release note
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

## 4. Purity: the trust ledger

"Purest" means every party that could see, lie, block or take is named, and
each has a guard or a plan. Drawn from the registry itself,
`Model/NetworkReach.swift`: **110 services, 241 named hosts**, 25 of the
services through Tor, each shown to the person with a count of the calls
actually made (`NetworkReachScreen.swift`). Licences are from
`docs/dependencies.md` and `Resources/Licenses.md`.

### How a request is routed

One function decides (`TorRoute.way`, `TorRoute.swift:45`). A request goes
through Tor when the service that owns its host is marked `throughTor`,
unless the host is listed as refusing Tor. One circuit a wallet. Tor is
iPhone and iPad only. `tor-route-selftest.sh` tests the rule.

**What no check does today:** prove that every service whose request names
a wallet is marked `throughTor`. That one missing check is why the list
below exists.

### Where an address meets your IP today

Nothing listed these in one place before this read. "Own" is your own
account; it is always among the wallets read, so anything a followed wallet
reaches, yours reaches too (`WalletStore.swift:1035`).

| Host | Carries | Why direct | Said to the person |
|---|---|---|---|
| `nymis.io` | **own address**, once on its own after your first transaction, and any address you scan | never routed (`NymisScans.swift:236`) | no |
| `ppoi.fdi.network` (Railgun's screening node) | **your notes' blinded commitments and screening proofs** (the SDK's `refreshPOIsForTXIDVersion`, `engine.js:292`) | never routed | no, and the registry says "asked about the whole pool, never about you" — **fixed 2026-12-08** |
| `app.passport.xyz` (Human Passport) | **own address**, to a web page | a web view, outside the router (`AztecBrowser.swift:150`); read, not run | no |
| `api.bitrefill.com` | **own address**, at Buy › Gift cards | never routed | named at the act; not as direct |
| `api.relay.link` | own address | refuses Tor | yes: "Relay, not through Tor" |
| 0xBow's relayer | the payee of a private send, when every circuit is refused | refuses Tor at times | at the quote only (`PrivateMove.swift:556`), not when the send itself goes direct |
| `gateway.tenderly.co`, `mainnet.optimism.io` | own and followed addresses (approval logs) | refuse Tor | on the reach screen |
| `rpc.gnosischain.com`, `rpc.gnosis.gateway.fm`, `9745.rpc.thirdweb.com` | a Safe's or card's address | refuse Tor | on the reach screen |
| WalletConnect (`relay`, `rpc.walletconnect.com`) | an outside wallet's address you connect; your IP | the SDK's own connection | named; not as direct |
| Your own node, your own beacon node | own address | by design | yes |

Carrying no address, and direct on purpose: prices, exchange rates, the
proving files (Aztec's, Privacy Pools', Railgun's), the two rating scans.

### The ledger

| Party | Does | Sees | Could | Guard today | Purer |
|---|---|---|---|---|---|
| Casberi | nothing at run time | nothing | ship a bad build | public source; a build matched to a commit | a second person who checks a release |
| Apple | iCloud Keychain holds the recovery key and the private roots; the App Store ships the app | sealed keys | remove the app; a stolen Apple account takes the money | accepted on purpose (2026-11-03); the co-signer makes it two keys | none sought; Export is the way out |
| Safe, the EntryPoint, the passkey signer | the account's contracts | the public chain | nothing after deploy | audited; the same on every network | stays on v0.7 until Safe ships its own newer module (ruled) |
| Public nodes (MEV Blocker, PublicNode, Base's, Robinhood's) | your account's reads, keyless | your address, from a Tor exit | lie on Base and Robinhood; refuse | Helios on Ethereum; two nodes a network; your own node | see "Proven" below |
| Pimlico's public bundler | puts a send on chain | the send | refuse or slow: 20 requests a minute per IP, "for testing and prototyping" | Candide's second on Base and Ethereum; **none on Robinhood** | a send with no bundler (no such path exists in the code) |
| Circle, Pimlico paymasters | take gas in USDC, only when ETH is short | the send | refuse; price it | ETH always works | the same on Robinhood |
| Zerion, Alchemy (shared keys in the tree) | holdings, activity and approvals of every wallet read, **yours included** | those addresses, from Tor | lie; run dry (one pool for every install) | Ethereum balances checked against the chain (Colibri); the last reading stands, stamped | your own account's Home figure from its own keyless reads alone |
| Uniswap, Aerodrome, CoW, Across | quotes and routes | the pair and amount; CoW and Across your address | quote badly | a swap that pays under its quote is refused | quotes read from the pools first |
| Relay | some routes | **your address with your IP** | quote badly | simulation; said at the act | another route whenever one is within a stated margin |
| 0xBow | reviews each Privacy Pools deposit; runs the one relayer | your deposits' labels; the payee of a send; **no address in a fee quote since `f8e49ab58`** | hold a deposit out of private use | the public exit is always open | say "not through Tor" when the send itself goes direct |
| Railgun | indexer for the trees; broadcasters carry sends; the screening node | **your notes' blinded commitments, with your IP** | refuse | you can send it yourself | route the screening node through Tor, and correct the registry's sentence; RailOxide keeps the lists on the device |
| Aztec, Shield | a public node (dRPC) through Tor; Shield's gate on money in and out | Shield: your signer and your Aztec address together, and amounts | refuse entry or exit | money inside moves freely | none until Shield opens; say so |
| Tacit | leader, keepers, relay, all through Tor | your notes' nullifiers on one circuit, so linked to each other and not to you; a farm withdrawal's amounts | refuse | feeds checked against the pool; opening fails if Tor is down | the vendored wallet file's own batching is unread |
| Tor | carries the reads | nothing tied to you | be slow; exits get blocked | a circuit a wallet; health watched | none |
| WalletConnect (Reown) | connects an outside wallet; the co-signer's link | your IP; **its own analytics**: modal opened, wallet picked, and a client id with the bundle id, on by default and never switched off | drop it | used for these two only | switch its analytics off; correct the registry ("only when you tap Connect" is not true: the co-signer starts it too) — **fixed 2026-12-08** |
| Nymis | scans an address's public trail | **your own address with your IP, once, unasked** | lie by silence | kept on the phone | through Tor, or on a tap only |
| Human Passport | a web page your account signs in to | **your address with your IP** | — | you open it | say it at the door; a web view cannot ride the router |
| Stripe, Bitrefill, Peer | money in and out of dollars | who you are; Bitrefill your address directly | refuse | named at the foot of the act | Bitrefill through Tor if it answers there |
| GoPlus, Blockscout, web3.bio, price hosts | checks, names, prices | an address or name looked up, through Tor; prices nothing | lie by silence | OFAC's list is downloaded whole and matched on the phone | the same for any other list that exists |

### Proven, and what happens when it is not

Helios proves five reads on Ethereum (balance, nonce, code, storage,
`eth_call`) against the beacon chain, on the phone. Simulation, receipts
and fees are not proven. Base and Robinhood are proven by nothing.

**When a proof fails, the unproven answer is used** and the Nodes page says
"Not verified" (`YourAccountChain.swift:65`, `ChainVerifyStore.swift:133`).
The code's own comment says "a node that will not prove is not believed".
The Wallet, Move and Details never say proven or not: only the Nodes page
does.

### Licences and rebuilding

- The repository is GPL-3.0. Every shipped dependency is MIT, Apache 2.0,
  BSD, Boost, CC0 or GPL-3.0 (snarkjs, circomlibjs), **but one**:
  `reown-swift` 2.3.0 is under the WalletConnect Community License, which
  is not open source. It requires use of Reown's gateway, assigns rights in
  changes to Reown, and asks a fee past 500 monthly users. It is linked
  into the app; the README carries a GPL section 7 permission for it.
- *Fixed 2026-12-08: Helios is listed in both; Peer's engine joins the CI rebuild.* Two gaps in the lists themselves: Helios (MIT or Apache 2.0) is in
  neither `Licenses.md` nor `dependencies.md`, and
  `@zkp2p/zkp2p-attestation` states no licence.
- Rebuilt byte for byte, and checked: Privacy Pools and Railgun (in CI,
  not in `verify.sh`); Tacit (in `verify.sh`, only when esbuild is
  installed). **Not checked by anything:** Peer's engine (the check exists,
  nothing runs it), Aztec's (its prover libraries are downloaded with no
  checksum, `aztec-engine.sh:35`), Helios, and Tor (rebuilt by hand
  against a pinned SHA-256).

### Eleven checks that define "pure"

Each is a yes or a no, with a line in `verify-it-yourself.md` or a harness.

1. No server of Casberi's in any path. *Met.*
2. Every host declared, and the hosts reached shown to the person. *Met
   for the app's own requests. Not recorded: WalletConnect's connections
   and web views. Two sentences in the registry are wrong (Railgun's
   screening node; when WalletConnect starts).*
3. An address never meets your IP; each exception is said at the act.
   ***Not met.** The table above has ten rows; four say nothing to the
   person, and no harness would catch an eleventh.*
4. What is shown is proven, or says it is not. ***Not met.** A failed proof
   is used anyway, and only the Nodes page says which is which.*
5. Signed on the phone, in the Enclave, for exactly what was shown. *Met.*
6. Keys leave only by your hand, and every place has a way out with Casberi
   gone. *Your account: a new owner key you export. Railgun: 24 words.
   Aztec: three keys. Privacy Pools and Tacit: nothing to export; the way
   out is a send. Never walked end to end.*
7. No one outside party can stop a send. ***Not met on Robinhood** (one
   bundler). Unproven on Base and Ethereum.*
8. Private is offered first, and nothing private is promised for longer
   than its mathematics holds. *Met in Send. The Ethereum Foundation's
   2026-12-06 warning on BN254 covers every private place, and no screen
   says so (`pq-inventory.md`'s step 3 is open).*
9. Open source; a build that matches a commit; engines that rebuild byte
   for byte. *Met but for one library's licence and the four unchecked
   engines above. An App Store binary cannot be rebuilt bit for bit by a
   stranger.*
10. No analytics, no third-party crash reporter, no identifier. ***Not
    met:** WalletConnect's SDK sends its own.*
11. No independent reviewer's flag stands unanswered. *One flag, fixed in
    `f8e49ab58`, to be answered when it ships
    (`docs/marketing/ethbeat-note.md`). Casberi is not yet checked on
    ETHBEAT's Railgun, zk.money or Tacit pages; the Railgun row above is
    what such a review would find.*

**Checks 3, 4, 7 and 10 are not met today.** Each is small and named: a
route, a switch or a sentence.

**The harness this asks for.** `address-route-audit`: every call site that
puts an address, a commitment or a nullifier in a request names a service
that is `throughTor`, or is on a written list of exceptions each with its
sentence at the act. With a mutation, as every check here has.

**The sovereign path.** A second harness, `sovereign-path-audit`, lists for
each of Move's verbs on Ethereum the hosts it touches with your own node
and beacon node set. From the code today: your account's reads go to your
node; the bundler stays public; the Wallet's Zerion and Alchemy reads never
ask your node (`WalletIngest` has no reference to it).

## 5. Competing with no server and no budget

| They offer | How they pay for it | Casberi's answer | State |
|---|---|---|---|
| No seed phrase (Phantom, Coinbase, Uniswap) | a key-share or passkey server | Enclave key, iCloud Keychain recovery, no email | have, and purer |
| Gas you never think about | a sponsorship budget | gas in USDC through public paymasters | Base and Ethereum; **Robinhood missing**, and no public paymaster is known there |
| A card, tap to pay | a card programme; Apple's NFC agreement, a licensed processor | gift cards (Bitrefill), sends to Cash App, Venmo, Revolut, Zelle and PayPal (Peer), your cards read in Linked | have; tap to pay is not possible without a programme |
| Buy with Apple Pay | an on-ramp partner | a card through Stripe, on Ethereum only | **gap; section 9** |
| A push the second money lands | a server holding the push key | background refresh, a local notice, the arrival dropping into Home | have, late by design; nothing serverless is faster |
| Connect to any site | nothing: WalletConnect is free | none | **the largest gap; section 9** |
| Best-price swaps | an aggregator, plus 0.25 to 1% | the exchanges direct, Across between networks, CoW for limits; no fee, no order flow sold | have; only Uniswap Wallet also charges nothing |
| Perps, predictions, launchpads | venue deals | none, on purpose | declined |
| Points and rewards | a token or revenue | round-ups and Earn: your own money, growing | have |
| Every network | indexer contracts | three networks done whole; many more read | have; a network joins only with parity (ruled) |
| One portfolio | their indexer | Following, Linked (banks, exchanges, cards), Statement | have, and wider |
| Simulation, scam warnings | Blockaid, DeBank, HashDit | simulated on public nodes; the registry bundled; lists matched on the phone | have, for Send and Swap; section 3's table |
| Hardware wallet | none | the co-signer: any outside wallet | have in effect; unlisted, and whether it counts for Walletbeat is unasked |
| Privacy | most have none | four places, on-device proofs, Tor, proven reads | far ahead |
| Audits, a bounty, support | money | public source, the threat model, verify it yourself | **gap; section 9** |
| Android, desktop, extension | teams | iPhone and iPad | gap, accepted |

### Where no server is the advantage

Lead with these; a server-backed wallet cannot copy them without taking
itself apart.

1. **Nobody has your address list.** No database to breach, subpoena or
   sell; no session token to leak.
2. **It cannot be turned off for you.** No account to suspend, no region
   switch.
3. **It works on the vendor's worst day**, and after the vendor is gone:
   every dependency is public and every key exports.
4. **No fee folded into a quote.** The price is the pool's.
5. **What you see is proven** (Ethereum), not relayed.
6. **Signing is read offline.** No simulation vendor sees a transaction
   before you sign it.
7. **Private money without another app.**

### The no-budget plays

- **Be counted.** Fill Walletbeat's 38 blank fields for Casberi with the
  evidence already in `design/walletbeat-infographic/make.py`: a pull
  request, no ask of anyone's time. Chain verification and private
  transfers are the two things the current leader fails. Send ETHBEAT the
  note, fix Railgun's screening route first, then ask to be checked on its Railgun, zk.money and Tacit pages.
- **Integration is the partnership.** Casberi is a phone client for Safe,
  Railgun, Privacy Pools, Aztec, Tacit, Helios and Tor. Each keeps a list
  of wallets; being on each is a pull request or a form, once.
- **Proof as the pitch.** `verify-it-yourself.md` is the thing to link. No
  other wallet invites the check.
- **Do less, finished.** Three networks done whole beat thirty done thin.
  The money walk is the claim.

## 6. Best designed

The design law is already written (`docs/design-system.md`); this is where
the code falls short of it, or of the bar. Each is a finding from the read,
not a ruling. Anything that changes a screen is a canvas first, built from
the real screen, and ruled before it is built. Fixes that change no layout
are marked "no canvas".

### Wrong today (fix; no canvas)

1. **Home never says a last reading's age.** The stamp is tested for a
   prefix it never has (`FeedScreen+HomeHead.swift:191`). An old balance
   reads as a live one, against the honesty rule.
2. **A swap's figure blanks on every key.** The held figure exists
   (`staleBack`) and is never drawn.
3. **Your own move leaves the balance wrong** until a Tor read returns.
4. **Two long waits end in silence**: a public send or swap, and an Across
   crossing, when you have left the app. Nine other waits notify.

### One voice (a words pass; no layout)

5. **Failure.** One type for every verb, on `RelayerRefusal`'s model: what
   happened, whether money moved ("Nothing was sent"), one next step.
   Today Railgun has twelve hand-written strings, Aztec, Tacit and Earn
   their own, and some Across failures do not say whether money moved.
6. **Not yet.** One grammar for the four private waits: what it is waiting
   on, when it ends, what you can do meanwhile. Privacy Pools' row gives no
   time; Railgun's is a fixed "about an hour"; Aztec's exit already counts
   down and is the model.
7. **Reading.** Home's slow read names what is being read, in one line
   under the figure, as Move names "Connecting to Tor".

### Rounds to draw (a canvas each)

8. **To.** Recent shows one person. The most common act in a wallet, paying
   someone you have paid, should need no typing for more than the last
   one.
9. **Lookalike, in Send.** The two addresses in full, the differing
   character marked, are already drawn on the address card
   (`lookalikeBand`). Send only shakes and says "They differ in the
   middle". Bring the band to the act.
10. **No ETH on Robinhood.** The line says "Add x ETH" and stops. A next
    step: swap for it, or receive.
11. **Proven.** Whether a figure is checked against Ethereum is said only
    on the Nodes page. Where it belongs on Home or Details, and in how few
    words.
12. **Checks on every verb.** Sweep, Earn and the private deposits skip the
    scam, sanction and contract-age checks that Send and Swap run.
13. **Hold.** A fixed 0.5 s hold with a VoiceOver action and no other way
    round. Decide what Switch Control and a tremor get.
14. **Receive in two.** Three taps to copy an address. Either a long press
    on Move, or accept three.

### Move, as drawn (read off the simulator 2026-12-08)

The canvas "Move: where it is janky" holds the screens. Right in its parts,
loose in its seams:

15. **One row, one icon size, one left edge.** Send's who page draws five
    icon sizes (27 to 44 pt) and three left edges (the field at 32, the
    rest at 48, the app tiles at 51). App captions sit under the 11 pt
    floor; a 10 pt arrow sits on the field's edge.
16. **Pink means "do this next".** "To" is drawn pink on an empty field,
    so it reads as an error before anything is done.
17. **The hold has no shape.** The act that moves money is a line of text
    beside a grey "+ Add another", with nothing saying it is held or for
    how long.
18. **Money is the only large thing.** An address tail ("…976f") is drawn
    at the amount's size and weight.
19. **Dollars lead on Swap.** "≈ 0.005179 ETH" fills the line; the dollars
    are the small label.
20. **One Send.** Private Send is three labelled rows with an "Amount 0";
    public Send is two money lines. Its grey act gives no reason.
21. **The menu.** Home shows through at half brightness behind the verbs.
    Its order is right: Swap is the most common act (user, 2026-12-08),
    and A to Z already puts it nearest the thumb.
22. **The paper sits on the foot**, not mid-screen with 320 pt of black
    under it.
23. **Folded is not disabled.** Swap's closed networks draw at half
    opacity. "Swap Sweep" is two titles where one is a tab.
24. **Motion** was not seen: frames recorded on the phone, not screenshots.

### The walk (every page tapped by hand, 2026-12-08)

The canvas "Earn and Buy: where they are janky" holds the screens. Each
page was drawn alone:

25. **One Move row.** Earn's rows are 30 pt leads at 32 pt, one line, grey
    bold figures to the edge. Send's and Swap's are 40 pt leads at 48 pt,
    two lines, white regular figures ending 16 pt short. Buy's tokens sit
    at 48 pt, its categories at 32. Swap's nested tokens add a fourth edge
    at 92 pt and are louder than their network.
26. **Fields and lists share no column.** Titles and rows start at 32 pt,
    From/To/Amount at 48, their words at 109, list words at 76. Amount has
    no lead where From and To have one.
27. **The next field opens, never an answered one.** On Deposit, picking To
    reopens From (already USDC) while the foot says "Choose an amount".
    On Buy › Gift cards, Amount is open before Category and Merchant.
28. **The foot names the open field.** Send and Swap say "Choose a token"
    over a list of places and networks.
29. **Deposit and Buy have no review.** "Hold to deposit" and "Hold to buy"
    are offered off the keypad: no rate, no fee, no cost in the token paid
    with, no Bitrefill named. Back from Buy drops the draft without a word.
30. **Earn's right column** holds dollars, a verb and a count; the dollars
    mean "you have" in one section and "you could move" in the next. Earn
    draws black for over a second before its content.
31. **Tab titles.** Earn/Deposit/Withdraw, Gift cards/Tokens and Swap/Sweep
    are two or three headings, the unpicked ones in the grey of "off", at
    two sizes across pages.
32. **Transactions: one amount size.** +$3,200 and −$612.00 are drawn at
    twice the others and cut their own titles; Netflix is lighter than its
    neighbours; a swap is a grey half-row.
33. **Transactions: a day's total counts what it lists**, or says what it
    counts. Sunday says −$12.99 and lists −0.2 ETH; Friday leaves a row
    out; totals round two ways.
34. **"More than by now in November"** is $786 on Transactions and $1,147
    on Statement, with nothing saying more of what. Statement's receipt
    names no month; "Earlier" holds the bar "So far".
35. **Round-ups:** coins overlap and carry bare cents; every row has a day
    heading of its own; the rows have no lead.
36. **Watchlist:** the hero is a percent said three times, the price is
    row-sized, the line is the wallet's only blue one, no act.
37. **An arrival slip** landed over Statement's rows, then played again on
    Home.

### The Feed's rules (read in code 2026-12-08; proposals, not ruled)

As built on the phone (`FeedScreen+Scroll.swift`, `ActivitySeen`):
each connected app's one newest thing of any age, from the newest 1,200;
seen (opened, or drawn and then left) greys an app row and never removes
it, though `ActivitySeen`'s own note and the ruling say seen rows leave
(true for wallet moves only); Needs you is one row, and an app with an ask
is taken out of its section whether or not its ask is the one drawn; an
app's ask ends only at seven days; product.md says "today's things".

38. Home is what is new since you last looked: seen app rows leave on the
    next visit, as money already does.
39. Seen means on screen, not built by the list.
40. A quiet Home says so in one line, with a door to Activity.
41. Every ask shows (account, money, apps; three rows and a door), and
    "N more" counts all of them.
42. An ask ends when it is answered where it lives, or by "Mark as seen".
43. What you did yourself (prompts, posts, notes) is not news; your own
    money moving stays as a receipt.
44. One thing, one row across apps (`ObjectFold` on Home).
45. An app can be left off Home from its page.
46. product.md and the code say the same rule.

### The page-by-page pass

After those, one pass a page against the law, in the order money moves:
Home, Send, Receive, Swap, Buy, Earn, the four private pages, Holdings,
Transactions, a receipt, Risks, Account. For each: the screen at the
smallest phone and the largest type, in English and the longest language;
every state it can be in (empty, loading, old, failed, waiting); and the
question "what here could be said in fewer things". Sibling Move pages are
swept together.

## 7. Fast

`docs/specs/wallet-perf-spec.md` is the plan and most of it is built. What
it lacks is the one thing it asked for first: **numbers from a phone.**

1. **Baseline (an hour, your phone).** A Release build, your accounts,
   five cold opens and five warm, with `-walletPerf YES`; then
   `-perfReadingsProbe`, `-metricsProbe`, `-privacyEngineProbe bench` and
   Railgun's. That fills rows 1, 2, 5 to 8 and 16 of the bar and the perf
   spec's empty Baseline. `devicectl` drives it; nothing is sent.
2. **Felt speed, needing no measurement:** the receipt updates the balance
   (row 3); the held swap figure (row 7); the stamp (row 2). These make
   the app feel faster without one request moving.
3. **Then what the baseline ranks**, from the perf spec's open items: A4
   (does the unfiltered retry ever succeed), C1 step 2 (overlapping the
   riders), D (when the engines start), B7 and B8 only if a sample asks.
4. **Tor's first connect on a phone** has never been timed, and it sits in
   front of every live figure. If it is the long pole, the answer is
   starting it earlier and keeping its state, never going round it.
5. **A budget per release.** `perf-history.csv` already records simulator
   launches. Add the phone's spans to the release note, so a regression is
   seen the day it ships.

## 8. The work, in order

Each item ends in a pass line.

**A. Measure.** Section 7, step 1. *Pass: every row of the bar has a
number, a count or a yes.*

**B. Make the claims true.** Section 4's "not met" checks: route Nymis,
Railgun's screening node and Bitrefill through Tor (or say each at the
act); switch WalletConnect's analytics off; correct the registry's two
sentences; decide what a failed proof does; add `address-route-audit`.
*Pass: checks 2, 3, 4 and 10.*

**C. Wrong today.** Section 6, items 1 to 4. *Pass: each with a test that
fails without it.*

**D. One voice.** Section 6, items 5 to 7. *Pass: the walk's steps 5 and
12.*

**E. Answer the reviewers.** Send ETHBEAT's note when the fix ships. Fill
Walletbeat's blank fields. *Pass: check 11.*

**F. The rounds.** Section 6, items 8 to 14, a canvas each, in your order.

**G. Never stuck.** A second bundler on Robinhood, or a send with no
bundler, measured. *Pass: check 7.*

**H. Trust you can check.** The four unchecked engines under a
byte-for-byte check; Helios and the zkp2p package in the licence lists;
one page, "Without Casberi": how each place opens with its exported key.
*Pass: check 9; a stranger can run every check from the repo.*

**I. Every hand, every page.** The VoiceOver walk of Move; then the
page-by-page pass. *Pass: row 17.*

## 9. Decisions that are yours

1. **ETHBEAT's flag on Privacy Pools.** Decided and done 2026-12-08:
   the fee quote names no address (`f8e49ab58`). The note to ETHBEAT waits
   for the release.
2. **Let sites and apps connect to the account.** Every competitor does;
   Casberi cannot pay at a Stripe stablecoin checkout or use any app with a
   "connect wallet" button. It was "Not now" on 2026-12-08, when the reason
   was WalletConnect's badge. Here it is the one table-stakes thing
   missing. It needs no server. It is also the largest new signing surface
   the app could take on, and the purest form (Walletbeat's Stage 2, the
   Ethereum Foundation's roadmap) is a fresh account per app by default,
   which a Safe with another salt already allows. The provider is half
   built: one named "Casberi" is injected for two pages today, signing
   only (`Aztec/BrowserEthereum.swift`).
3. **The bundler.** Every send rides an endpoint its owner describes as for
   testing, limited per IP, reached through shared Tor exits. Stay and
   measure how often it refuses; add a shared Pimlico key as Alchemy's and
   Zerion's are; or build the no-bundler path as the fallback.
4. **Audit and bounty with no budget.** Stay as is and say so; a small
   bounty from your own pocket with a public scope; or ask the protocols
   Casberi is a client of to read the part that touches them. Walletbeat's
   Stage 1 needs an audit within a year, and Stage 2 a bounty.
5. **Walletbeat's stage.** Casberi is one criterion from Stage 0.5:
   hardware wallet support, which is parked. Either ask Walletbeat, in the
   same pull request, whether a hardware wallet acting as co-signer counts,
   or leave the stage at 0 with every other software wallet and let the
   criteria speak.
6. **What pays for it.** Nothing is charged. A stated swap fee is the usual
   answer (0.25% would still be the lowest but Uniswap's, and it would be a
   line on the paper); a paid tier is the other; or it stays free and stays
   one person's work.
7. **Robinhood gas.** No public paymaster is known there. Leave it as ETH,
   or buy a little ETH inside the first swap.
8. **Section 3's budgets.** Guesses until A is done; rule on them then.
9. **The first dollar.** No Apple Pay exists, and the card seller on Base
   is switched off for want of a partner key, so a card buys on Ethereum
   only. Leave it; get Ramp's key; or lead a new account to Receive and
   Peer in place of a card.
10. **The four addresses outside Tor** (Nymis, Railgun's screening node,
    Human Passport, Bitrefill). For each: through Tor, on a tap only, or
    said at the act. Nymis scanning your account unasked is the one to
    rule first.
11. **WalletConnect's analytics.** Switch them off (one call), and decide
    whether a library that is not open source stays linked: it carries the
    co-signer today.
12. **A failed proof.** Use the unproven answer and say so where the figure
    is (today: only on Nodes), or refuse the read.
13. **Railgun's screening node.** Ask it through Tor (slower), or keep the
    lists on the phone as RailOxide does (a build). Either way the
    registry's sentence changes.

## 10. Ruled, and not reopened here

So nobody proposes them off this spec: a seed phrase or key import; Keycard
or a hardware tap; a backup-key step or any change to how accounts are made
or recovered; the L2 escape hatch; a new network without send, receive and
swap together; request links; a private gas tank; public lending as its own
venue; a new engine for a verb used rarely; affiliate links; writing through
a connected app; viewing-key reads; a post-quantum owner before the Ethereum
Foundation's account ships; app-side changes for the Privacy Pools label
leak; sliders, a QR on Receive, a
line of subtext, a renamed Move label; Candide's module; direct reads to
save time.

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
