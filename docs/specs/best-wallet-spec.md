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
| Private | Privacy Pools, Railgun, Aztec, Tacit; proofs on the phone; private first in Send. | Each place has its own wait and rule. ETHBEAT's "Leaks more" flag on Privacy Pools v2 is fixed in `f8e49ab58` (2026-12-08), not yet released or re-reviewed. Railgun's screening node is asked about your own notes, through Tor since 2026-12-08. |
| Reads | Tor, a circuit a wallet. Helios proves Ethereum. Your own node per network, and your own beacon node. | Base and Robinhood are not proven. A Tor read has taken 6 to 45 s. **Five services carry your address outside Tor, and a failed proof falls back to the unproven answer** (section 4). |
| Speed | Instruments exist (`WalletPerf`, `MoveQuote`, MetricKit, `-perfReadingsProbe`). The last reading is kept and drawn first. | **First phone reading, 2026-12-09** (iPhone 17 Pro Max, Debug build, two launches): 300 and 241 ms to first screen; the first refresh after it took 9.5 and 18.4 s and froze the screen 22 and 18 times, the worst 1.1 s. Launch is fast; **the refresh's main-thread work is the hang.** Your own move does not change the balance until a Tor read returns. |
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
| 1 | Cold launch to Home, last reading drawn, hand free | 1 s | The last reading is kept and drawn before any read (`WalletLastReading`, `FeedScreen+Actions.swift:410`). No wallet time recorded. Whole app, build 525, iPhone 17 Pro: 1.3 s to first screen (2026-09-06). **iPhone 17 Pro Max, Debug, 2026-12-09: 241 to 300 ms init to ready.** | Measure `WalletOpen`; then `wallet-perf-spec.md` B |
| 2 | Last reading to live balance, on Tor | 5 s median, 15 s worst | Unmeasured on a phone. Tor's connect on a phone is unmeasured; Zerion took 6 to 45 s for a heavy wallet on a Mac (2026-10-24). Home says the reading's age, and "reading now" or "connecting to Tor" while a read is out (since 2026-12-08). | Measure `WalletCurrent` |
| 3 | Balance after your own move | at once, from the receipt | Your holdings are read again 30 s and 150 s after your own move lands (since 2026-12-08), so the figure follows within a Tor read. **Not at once:** nothing takes the amount off from the receipt. | Take the amount and fee off the figure when the move lands, stamped until the read confirms |
| 4 | Home to a send ready to hold, to someone you have paid | 4 taps and the amount | **4 taps and the amount**: Move, Send, token, the Recent row. "Again" makes it 4 with no typing, for the last send only. **Since 2026-12-08 To leads with your own places, then the wallets you follow, then three recent people**, so a send to yourself is 4 taps too. | Met |
| 5 | Hold to "Sent", Base | 5 s | 3.9 s and 3.7 s on Base Sepolia, iPhone 17 Pro Max (2026-10-19). Mainnet unmeasured. | Measure |
| 6 | Hold to "Sent", Ethereum | 20 s | Unmeasured. | Measure |
| 7 | Swap: quote after the last key | 2 s | Asked 0.3 s after the last key, the stale request cancelled, timed as `MoveQuote`; no number recorded. The last figure stays, dimmed, while the next is asked (`shownBack`, since 2026-12-08); signing reads only the live quote. | Measure |
| 8 | Private send: proof made | 10 s | Aztec 2.1 s a proof, 10.5 s a send (iPhone 17 Pro Max, a spike app). Tacit about 8 s (phone, 2026-11-25). Privacy Pools 3 to 4 s **on the simulator only**. Railgun: no proof time recorded; its first sync took 61 s on a phone. | `-privacyEngineProbe bench` and Railgun's on the phone |
| 9 | First open to an account that can receive | 10 s, nothing typed | One tap, nothing typed, no network: an Enclave key and a locally computed address (`YourAccountFirstOpen.swift:38`). Untimed. | Time it |
| 10 | First open to first dollar | 3 min | **No Apple Pay anywhere. The card seller on Base is switched off** (`shippedRampKey = nil`, `CardOnramp.swift`), so a first dollar by card arrives on Ethereum through Stripe. | Section 9, decision 9 |
| 11 | New phone to money back | 2 min, nothing typed | The account is offered from iCloud Keychain; a new key is made and the recovery key moves the account, network by network. 6.1 s and 3.9 s on one phone, testnet. **Never run on two phones.** | The walk's step 10 |
| 12 | Home to an address copied | 2 taps | **3 taps**: Move, Receive, the Public row. Nothing on Home copies. | A design round, or accept 3 |
| 13 | A wait over 2 s names its step | every one | Move does (the slip; "Connecting to Tor"). A slow Home read is a skeleton and "Loading…" (`WalletScopeEmptyFigure.swift:45`). | One line under the figure: what is being read |
| 14 | A wait over 10 s says when it ends, and notifies | every one | Every wait notifies: a public send, swap or crossing you leave keeps running and says when it lands (`MoveKeepsGoing`, since 2026-12-08). Aztec's exit counts down; Railgun says "about an hour"; Privacy Pools' review says "usually 15 min to a few hours" until your own approvals give a typical wait. | Met |
| 15 | A failed move: what happened, did money move, one next step | every one | Five ways of saying it. `RelayerRefusal` (Privacy Pools) is the model: eight cases, each ending "Nothing was sent". Since 2026-12-08 every failure passes one rule (`MoveFailure`): before the hand-off to a network it ends "Nothing was sent", after it "It may have gone through: check Transactions before trying again". The next step is still said only where a flow writes it by hand. | The next step, per failure |
| 16 | No hang over 250 ms on Home, Move, a sheet's rise | none | MetricKit keeps 90 days of hangs; **no screen or doc has ever shown them** (`-metricsProbe` only). The first refresh after launch froze 18 to 22 times, worst 1.1 s, on a phone (2026-12-09, `-sweepTimer`). | Move the refresh's labelling and saves off the main thread; read MetricKit once a release |
| 17 | VoiceOver, largest type, Reduce Motion: every verb finished | yes | Three static audits pass (labels and 44 pt, motion, type). Hold has a VoiceOver action. **Since 2026-12-08 a hold can be two taps: on by itself under VoiceOver and Switch Control, a switch in Account › App for anyone.** Move has never been walked with VoiceOver on. | Walk it |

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
| Lookalike address stopped, the two shown side by side | **Yes, in Send since 2026-12-08:** a pasted lookalike draws both addresses in full under To, the differing characters marked, with a row to send to the one you know; the verb becomes "Send anyway". It warns, it does not block. | `MoveWarnings.swift:134`, `AddressBookViews.swift:1791` |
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

**The check now exists** (`address-route-audit.py`, in verify): every
Wallet service is `throughTor` or one of seven written exceptions, each
with its reason; today 25 of 32 go through Tor.

### Where an address meets your IP today

Routed through Tor since this was first read, and so off the table: Nymis,
Railgun's screening node and Human Passport's page (2026-12-08).
Passport answers every Tor exit "Forbidden" (two circuits, 2026-12-08), so
its page says so and offers Copy link; a note asking them to allow Tor is
drafted in `docs/marketing/passport-tor-note.md`, not sent. What is left:

Nothing listed these in one place before this read. "Own" is your own
account; it is always among the wallets read, so anything a followed wallet
reaches, yours reaches too (`WalletStore.swift:1035`).

| Host | Carries | Why direct | Said to the person |
|---|---|---|---|
| `api.bitrefill.com` | **own address**, at Buy › Gift cards | never routed | named at the act; not as direct |
| `api.relay.link` | own address | refuses Tor | yes: "Relay, not through Tor" |
| 0xBow's relayer | the payee of a private send, when every circuit is refused | refuses Tor at times | at the quote, and since 2026-12-09 on the receipt when the send itself went direct |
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
| 0xBow | reviews each Privacy Pools deposit; runs the one relayer | your deposits' labels; the payee of a send; **no address in a fee quote since `f8e49ab58`** | hold a deposit out of private use | the public exit is always open | done 2026-12-09 |
| Railgun | indexer for the trees; broadcasters carry sends; the screening node | your notes' blinded commitments, from a Tor exit (done 2026-12-08) | refuse | you can send it yourself | RailOxide keeps the lists on the device |
| Aztec, Shield | a public node (dRPC) through Tor; Shield's gate on money in and out | Shield: your signer and your Aztec address together, and amounts | refuse entry or exit | money inside moves freely | none until Shield opens; say so |
| Tacit | leader, keepers, relay, all through Tor | your notes' nullifiers on one circuit, so linked to each other and not to you; a farm withdrawal's amounts | refuse | feeds checked against the pool; opening fails if Tor is down | the vendored wallet file's own batching is unread |
| Tor | carries the reads | nothing tied to you | be slow; exits get blocked | a circuit a wallet; health watched | none |
| WalletConnect (Reown) | connects an outside wallet; the co-signer's link | your IP; its own analytics, **switched off** before the SDK is configured (both keys, held by `wallet-honesty-audit.py`) | drop it | used for these two only | switch its analytics off; correct the registry ("only when you tap Connect" is not true: the co-signer starts it too) — **fixed 2026-12-08** |
| Nymis | scans an address's public trail | your address, from a Tor exit, on your tap | lie by silence | kept on the phone | done 2026-12-08 |
| Human Passport | a web page your account signs in to | your address, from a Tor exit | — | you open it | done 2026-12-08 |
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
   and web views.*
3. An address never meets your IP; each exception is said at the act.
   *Routes held by `address-route-audit` (25 of 32 Wallet services through
   Tor, seven written exceptions; Human Passport's page since 2026-12-08).
   Still unsaid at the act: 0xBow's relayer when a send itself goes
   direct.*
4. What is shown is proven, or says it is not. *Met in Move since 2026-12-08: a
   balance Helios could not prove says so, and in Holdings the same day: a
   row whose check could not run says "Not checked against Ethereum". Not
   met on Base and Robinhood, which nothing proves.*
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
10. No analytics, no third-party crash reporter, no identifier. *Met since
    2026-12-08: WalletConnect's two senders are switched off at launch
    (`WalletConnectBridge`). The library itself is still not open source.*
11. No independent reviewer's flag stands unanswered. *One flag, fixed in
    `f8e49ab58`, to be answered when it ships
    (`docs/marketing/ethbeat-note.md`). Casberi is not yet checked on
    ETHBEAT's Railgun, zk.money or Tacit pages; the Railgun row above is
    what such a review would find.*

**Check 7 is not met today; 3 lacks one sentence and 4 its Holdings
half** (section 9, item 2). Check 7 waits on a second bundler for
Robinhood.

**The harness, built 2026-12-08.** `scripts/address-route-audit.py`: every
Wallet service declared in `NetworkReach` is through Tor, or is one of
eight written exceptions, each with its reason (24 of 32 through Tor). It
reads the declaration; a call site that reaches a host its service does not
declare is `network-reach-audit.sh`'s.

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

**Nothing goes out until Apple approves the release in review** (user,
2026-12-09): the Walletbeat pull request, ETHBEAT's note and every
listing ask wait for it. Drafts are made now and kept local.

- **Be counted.** Fill Walletbeat's 38 blank fields for Casberi with the
  evidence already in `design/walletbeat-infographic/make.py`: a pull
  request, no ask of anyone's time. Chain verification and private
  transfers are the two things the current leader fails. Send ETHBEAT the
  note (Railgun's screening route is fixed), then ask to be checked on its Railgun, zk.money and Tacit pages.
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

**Everything listed in this section is still to do.** What is built
moves to Done, section 11 (last pruned 2026-12-08, after the
Move column, Private-first, Sweep and Receive passes; again after the
night of 2026-12-08: To leads with yours (8), the lookalike pair (9),
Proven on Home (11), the hold well and two taps (13, 17), an address
under the amount's size (18), the slip on the foot (22)). Item 20 was
not looked at again since it was written.

### One voice (a words pass; no layout)

5. **Failure.** Whether money moved is said by every failed move now
   (`MoveFailure`, `move-failure-selftest.sh`). Left: the one next step.
   Privacy Pools', Railgun's and Tacit's sentences name theirs (Tacit's
   engine refusals each worded, 2026-12-09); Aztec's and Earn's say what
   happened and whether money moved, and stop there.
### Rounds to draw (a canvas each)

14. **Receive in two.** Three taps to copy an address. Either a long press
    on Move, or accept three.

### Move, as drawn (read off the simulator 2026-12-08)

The canvas "Move: where it is janky" holds the screens. Right in its parts,
loose in its seams:

20. **One Send.** Private Send is three labelled rows with an "Amount 0";
    public Send is two money lines. Its grey act gives no reason.
24. **Motion** was not seen: frames recorded on the phone, not screenshots.

### The walk (every page tapped by hand, 2026-12-08)

The canvas "Earn and Buy: where they are janky" holds the screens.

To do:

35. **Round-ups:** coins overlap and carry bare cents; a day heading over
    every row. (A peer session is in this page today; after it.)
37. **An arrival slip** drew over Statement and Move's menu on the demo's
    launch flags; check on a real arrival before treating it as a defect.

Ruled, not to do: Buy's price in the token before the hold (29): Bitrefill
prices only by creating an invoice, and Casberi makes no unpaid invoices
(user, 2026-12-09). The scam, sanction and contract-age checks stay Send's
and Swap's: they judge a counterparty or a token you are buying, and
Sweep sells only tokens on Uniswap's list through a pinned router, while
Earn and the private deposits call pinned contracts (Aztec has Shield's
own gate). Earn's "Swap for it" stays in the right column: it says what
a tap does when you hold none. a person, a merchant and a category keep the name over
its grey line (their lines are long; one shape per list, 2026-12-05), so
Move has two row shapes, the token's one line and theirs; Earn's farms
keep their sentence as a head. Transactions' amounts at three sizes are "size is the
amount" (2026-12-07); the Watchlist's hero wording is product.md's.

### The Feed's rules (read in code 2026-12-08)

Ruled, not to do: a switch to leave an app off Home (45, user 2026-12-09).

Ruled by you over the earlier rulings: a row on screen when you last left
Home is left out next visit (38); Needs you shows up to three asks, your
account's, the Wallet's, then your apps' (41).

To do, no ruling against them:

43. What you did yourself is not news: the You section is gone
    (2026-12-09); notes stay in Life, their category. Left: your own posts
    and prompts inside an app's newest thing.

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

**B. Make the claims true.** Section 9, item 2. (Saying it when a private
send itself goes direct to 0xBow's relayer: done 2026-12-09.) *Pass:
checks 3 and 4.*

**D. One voice.** Section 6, items 5 and 6. *Pass: the walk's steps 5 and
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

## 9. Decisions

Ruled 2026-12-08 (yours, or handed over), each still to build unless it
says otherwise:

1. **Sites and apps connect to the account: do it.** The largest new
   signing surface the app could take on, so it starts with a design: a
   fresh account per app by default (a Safe with another salt), what a
   site may ask, and how a request is read before Face ID. The provider is
   half built (`Aztec/BrowserEthereum.swift`, signing only, two pages).
2. **A failed proof**, the rest of it: Move says "not checked against
   Ethereum" beside "You have" when Helios could not prove the read.
   Holdings' rows say "Not checked against Ethereum", in grey, when
   the check of the eight largest tokens could not run. Still silent:
   every figure on Base and Robinhood, which nothing proves.
3. **Robinhood gas:** built as a door, "Get ETH on <network>", a swap
   from another network filled in (a fee cannot be bought inside the
   send it pays for). Not yet seen on a phone with a real refusal.
4. **The bundler:** staying on the public endpoint. Its refusals are
   counted per send and kept on the phone (`BundlerTally`,
   `-bundlerTallyProbe`); a shared Pimlico key, as Alchemy's and Zerion's
   are, the day the count says one send in a hundred is refused. Nothing
   reads the count off a real phone yet.
5. **Section 3's budgets** stand as guesses and are tested against the
   phone baseline.

Ruled, nothing to build: no audit or bounty for now, and nothing claims
one. No hardware wallet (too risky), so Walletbeat's stage stays 0 and is
not asked about. Nothing is charged; subscriptions when the app is mature,
never a swap fee. A card buys on Ethereum only; left as is.

Still open: whether WalletConnect's library, which is not open source,
stays linked (it carries the co-signer; settle it with item 1's design).
Railgun's lists kept on the phone, in place of the screening node now
asked through Tor.

## 10. Ruled, and not reopened here

So nobody proposes them off this spec: a seed phrase or key import; Keycard
or a hardware tap; a backup-key step or any change to how accounts are made
or recovered; the L2 escape hatch; a new network without send, receive and
swap together; request links of Casberi's own (an app's own format, Tacit's, is read and shared: user 2026-12-09); a private gas tank; public lending as its own
venue; a new engine for a verb used rarely; hardware wallet support; a swap fee; affiliate links; writing through
a connected app; viewing-key reads; a post-quantum owner before the Ethereum
Foundation's account ships; app-side changes for the Privacy Pools label
leak; sliders, a QR on Receive, a
line of subtext, a renamed Move label; Candide's module; direct reads to
save time.

## 11. Done

What already meets the bar, and every item as it lands. An item leaves its
section above and is added here, newest first, with its date and commit.

### Criteria met

| Criterion | Where it is met |
|---|---|
| No Casberi server in any path | check 1 |
| Signed on the phone, in the Enclave, for exactly what was shown | check 5 |
| No analytics, no third-party crash reporter, no identifier (2026-12-08) | check 10 |
| Every host declared, and the hosts reached shown to the person | check 2, the app's own requests |
| Every Wallet service through Tor, or a written exception (`address-route-audit`) | check 3, the routes |
| A balance Helios could not prove says so, in Move and Holdings | check 4, Ethereum |
| Private offered first in Send | check 8 |
| Open source, GPL-3.0, a build that matches a commit | check 9, but for one licence and four engines |
| Home to a send ready to hold: 4 taps and the amount | bar row 4 |
| An account that can receive in one tap, nothing typed, no network | bar row 9 (untimed) |
| A hold can be two taps, under VoiceOver, Switch Control or a switch | bar row 17, its hold half |
| Every failed move says whether money moved (`MoveFailure`) | bar row 15, its first two thirds |
| The last reading is drawn before any read | bar row 1, its shape |
| Lookalike address stopped, the two shown side by side | table stakes |
| A first payment to an address says "New" | table stakes |
| The same check on a paste; O for 0 mended; bad checksum refused | table stakes |
| Balance change simulated before signing, on all three networks | table stakes |
| Typed data and calls in plain words (ERC-7730) | table stakes |
| Unlimited approval flagged; revoke in a tap and Face ID | table stakes |
| One balance a token across networks | table stakes |
| Amount typed in dollars, one button to flip | table stakes |
| Approve and swap in one signature | table stakes |
| Every wait over 10 s says when it ends, and notifies | bar row 14 |
| An old reading carries its age on Home | bar row 2's rule |
| No wallet fee on a swap | section 1 |

### Landed

- **2026-12-08** Home draws the reading's age (bar row 2); Swap keeps
  its last figure, dimmed (row 7); your own move reads holdings again at
  30 s and 150 s (row 3, in part); a public send, swap or crossing you
  leave notifies when it lands (row 14); Railgun's screening through Tor;
  Helios credited (`a51cbc9e4`).
- **2026-12-09** Buy keeps a gift card's category and merchant when you
  leave and come back (47).
- **2026-12-09** One thing, one row across apps on Home (`ObjectFold`, 44).
- **2026-12-09** A GitHub ask leaves Needs you once it is answered on
  GitHub, not at seven days (`GitHubUnread`, 42).
- **2026-12-09** Who sees what: the reach page groups every service by
  what it sees, Refuse Tor first (`0076eba98`).
- **2026-12-09** Home: seen means on screen (39); no You section (43's
  first half); Tacit's failures name the next step (5) (`7954df3c9`).
- **2026-12-09** A private send that reaches 0xBow's relayer directly
  says "Not through Tor" (check 3's sentence, 8B) (`e05030006`).
- **2026-12-09** Swap: the dollars lead, one title; Sweep a row in From
  (`593e5c44c`). A gift card's merchant drops its ".com" (`32064c33e`).
- **2026-12-08** Home says when its balance is not all proven (11);
  Tacit's acts fail in an act's words (`8ed99708d`).
- **2026-12-08** An address with no name at a heading's size (18).
- **2026-12-08** Send's To leads with yours, then followed, then three
  recent (8).
- **2026-12-08** The hold is a well that fills; two taps where a hold is
  hard; the slip on the foot (13, 17, 22).
- **2026-12-08** Lookalike addresses shown whole, with a way to the one
  you know (9).
- **2026-12-08** Every failed move says whether money moved (`MoveFailure`).
- **2026-12-08** Home holds its shape while it reads; a wait names a
  time; an unrun check says so; bundler refusals counted.
- **2026-12-08** Human Passport and Nymis through Tor or not at all;
  unproven balances say so; Get ETH on a network.
- **2026-12-08** Private first in every list; one row for places and
  tokens; Move's fields on one axis; Receive's places wear their marks.
- **2026-12-08** `address-route-audit`: every Wallet service through Tor,
  or a written exception.
- **2026-12-08** WalletConnect's analytics switched off (check 10).
- **2026-12-08** ETHBEAT's "Leaks more" flag on Privacy Pools v2 fixed
  (`f8e49ab58`), to be answered when it ships.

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
