# The wallet path

**Written 2026-12-08. A proposal, not a ruling.** How Casberi becomes one of
the best-designed and best-featured wallets, and the steps to get there. Once
a step is decided, it edits `docs/product.md` or `docs/design-system.md` in
the same commit as its code, as for any decision.

**The constraint: no server.** Casberi runs no server of its own: no backend,
no push service, no relayer, no indexer, no analytics. Every host the app
reaches belongs to a third party, is declared in `NetworkReach`, and goes
through Tor where it names a wallet. Every step below holds to that. Section
4 lists what the constraint rules out and what takes its place.

## 1. What "best" means, measured

Reviewers pick a wallet by use: Rabby for EVM safety and DeFi, Phantom for
onboarding and recovery, Rainbow for design. No wallet leads on all three, and
none of them leads on privacy. Casberi can lead on four counts at once:

| Count | Who leads today | Measure |
|---|---|---|
| Signing safety | Rabby | every signature clear-signed or refused with a reason; simulation before the hold; Walletbeat's stage |
| Privacy | no EVM wallet; Zcash's Zashi on its own chain | private by default; Tor on every wallet read; no server |
| Verification | none on mobile | reads proven by a light client, labelled when they are not |
| Craft | Rainbow, Family | Apple Design Award criteria; App Store rating; a task timed from tap to done |

Choosing a fifth count, breadth of chains or tokens, would be a race against
Phantom and MetaMask that a solo developer loses. This plan does not enter it.

**The scorecard** (kept in `docs/wallet-scorecard.md` once Phase 0 runs; each
row gets a number, a date and how it was measured):

1. Walletbeat stage for Casberi (it is listed in `WalletbeatDirectory`).
2. Clear-signing coverage: share of signature requests drawn in words
   (`clearsign-selftest.sh` gives 528/530 of the registry's vectors today).
3. Share of wallet reads proven (Helios) per network.
4. Time to a first private send, from install, on a funded account.
5. Localized share of `Localizable.xcstrings`, per language.
6. VoiceOver: share of screens in the sheet sweep that can be completed by
   VoiceOver alone.
7. App Store rating and its count.
8. Crash-free sessions, from MetricKit on device (no server: read on the
   phone, reported by the user or the developer's own device).

## 2. Where Casberi stands

Read from the code and docs on 2026-12-08.

**Ahead of the field**
- Private places: Privacy Pools, Railgun, Aztec, Tacit, zk.money tags; Send
  is private by default.
- Every wallet read goes through Tor; the account's Ethereum reads are proven
  by Helios, and "Not verified" is said where they are not.
- A Safe account with a recovery key, an optional co-signer, ERC-7730 clear
  signing from the Ethereum Foundation's registry, transaction simulation,
  address-poisoning and fake-token checks, approvals and delegations with
  Revoke.
- Risks runs Walletbeat, ETHBEAT and Nymis scans on the phone.
- A design language of its own: paper for what you are handed (receipts,
  statements, toasts), type-led heads, size as amount, motion only for an
  event. Rules are enforced by audits, not memory.
- GPL-3 and public, which Walletbeat's source-visibility criteria ask for.
- A verification pipeline of ~93 harnesses and dozens of audits.

**Behind the field**
1. **No dapp connection for your own account.** `SafePeer` pairs over
   WalletConnect to sign for the Safe web app, and settles on one method; an
   app asking to send a transaction is refused. Rabby, Rainbow and Phantom
   connect to any app. This is the largest feature gap.
2. **Localization at 13%.** 1,361 of 10,222 strings are translated into
   Spanish, Japanese, Korean and Simplified Chinese.
3. **No hardware signer.** No Ledger, Keystone or Trezor signing in the code
   (the word "Ledger" there is the network ledger). A co-signer exists; a
   hardware key as an owner or co-signer does not.
4. **Notifications depend on iOS background time.** With no push server,
   money arriving is found when iOS grants a background refresh, which it
   schedules as it likes.
5. **Shared read keys.** Alchemy and Zerion are read with keys shipped in the
   app. At scale, a shared quota is one pool for every user (the Safe gateway
   already showed this, prd §789).
6. **Scope.** 412,000 lines of Swift and an 83-app catalogue, built and
   verified by one person. Each feed app competes with the wallet for polish
   time.
7. **Platform reach.** iPhone and iPad only. The Mac build compiles and is
   not shipped.

## 3. The four pillars

### Pillar A: the safest signing on a phone

The goal is Rabby's safety with fewer words.
- Every request is one of three: **read in words** (clear signing),
  **simulated** (what changes in your balances, from a third-party simulator
  through Tor), or **refused with its reason**. No blind signature, ever, and
  no setting to allow one.
- Connect to apps (A1 below), behind the same three-way gate.
- A hardware key as the co-signer (A2): the phone proposes, the device
  confirms. Keystone is QR-based and needs no cable, server or Bluetooth
  stack; Ledger over Bluetooth is the second.
- Policies on the co-signer side (a daily limit, a new-address delay) are
  enforced onchain by a Safe guard or module, not by a server.
- Exit: Walletbeat stage 1 with every criterion's evidence linked from the
  scorecard.

### Pillar B: private by default, with nothing to learn

Casberi is ahead here. The work is to make the advantage felt.
- **One private balance.** The person sees one figure; which place holds it
  (Privacy Pools, Railgun, Aztec, Tacit) is a line on the receipt. Send picks
  the place that can pay, and says which.
- **Arriving money goes private** on a rule the person sets once (round-ups
  already do this for change).
- **Private receive** through Tacit's pay link and zk.money tags, shared from
  Receive, needs no server: the link resolves on Tacit's site or in Casberi.
- Follow the Ethereum Foundation's Kohaku primitives (per-app account
  isolation, private broadcasting) as they ship, since the engines already
  use Kohaku's verified provider.
- Exit: a first private send under two minutes from install, measured.

### Pillar C: verified, not trusted

- Helios covers Ethereum. Extend proven reads to what Casberi shows most:
  token balances on Ethereum through proven `eth_call`, before Base.
- Every figure carries where it came from on its sheet: proven, read from a
  named provider, or the last reading with its time. This is the honesty
  rule, applied to data.
- Your own node, per network, on the Nodes page, as the way out of every
  shared key.
- Exit: the scorecard's proven-read share for Ethereum at 100% of the
  account's own reads, and stated per network.

### Pillar D: craft anyone can use

- **Inclusivity first.** Localization to 100% in the four languages already
  started; a VoiceOver pass driven by the sheet sweep (`journeys.sh sheets`)
  with an audit that fails a control with no label; Dynamic Type at the
  largest accessibility size on every Wallet page.
- **One moment per verb.** Each of Move's five verbs ends on one event worth
  feeling: the slip printing, "Received", "Saved". Nothing else moves.
- **Cut, then polish.** A screen that does not serve the loop (things land,
  you read them, you move money) is a candidate for removal before it is a
  candidate for polish.
- Exit: an Apple Design Award submission in the Inclusivity or Innovation
  category, and a rating of 4.7 or more with at least 200 ratings.

## 4. What "no server" rules out, and what replaces it

| A server would give | Serverless form | Cost |
|---|---|---|
| Push for money arriving | `BGAppRefreshTask` and `BGProcessingTask`; local notifications; a Live Activity started by the app for a move under way | delivery is late or missed when iOS withholds time; say so in Settings, never promise instant alerts |
| Dapp connection relay | WalletConnect's relay (Reown), a declared third party, already used by `SafePeer` | a third party sees encrypted envelopes and timing; disclosed |
| A paymaster or gas sponsor | the user's own ETH; Privacy Pools' private gas; a public bundler as a declared host | no gasless first send |
| A fiat on-ramp backend | the provider's own flow in `DSWebSheet` | the provider sees the user; said on the Buy page |
| Prices and history | Zerion and Alchemy through Tor; DEX pools onchain (`DexPrices`) | shared quota (see below) |
| Analytics | MetricKit on device; TestFlight feedback; App Store ratings; the developer's own devices | no funnels; measure with the scorecard's timed tasks instead |
| Sync and backup | iCloud Keychain and CloudKit's private database (Apple's, the user's own) | Apple-only; Export keys is the way out |
| An index of your history | third-party APIs, or the user's own node | slower on a fresh install |

**The shared-key risk is the one that grows with success.** Each user who
joins draws on the same Alchemy and Zerion quota. Serverless answers, in
order: cache harder (the holdings window, `HoldingsCache`); prove reads off a
public node with Helios instead of an indexer where one call does; let a
person paste their own key or node (Nodes page); and, when the shared quota
runs out, say "Prices paused until tomorrow" rather than show a stale figure
as current. A proxy that hides the key is a server and is ruled out.

## 5. The path

Sized for one developer. Each phase ends when its exit holds, not on a date;
the dates are targets.

### Phase 0: baseline (December 2026)
- Write `docs/wallet-scorecard.md` with the eight measures and today's values.
- Read Walletbeat's evaluation of Casberi criterion by criterion; list each
  failing one with its fix.
- Time the five verbs from tap to done on a device, by hand, and record it.
- **Freeze the catalogue at 83 apps.** New apps wait until Phase 3 ends.

### Phase 1: safety and connection (January to March 2027)
- **A1. Connect to apps.** Extend `SafePeer` from one method to the
  transaction and typed-data methods, behind Pillar A's three-way gate, for
  your account only. Connected apps are listed in Risks with Disconnect.
  Spec first: `docs/specs/connect-spec.md`.
- **A2. Hardware co-signer.** Keystone by QR as a Safe owner.
- Walletbeat stage 1, evidence linked.
- Notifications: say in Settings that alerts come when iOS allows; measure
  the delay on a device for a week and record it.

### Phase 2: anyone can use it (April to June 2027)
- Localization to 100% in es, ja, ko, zh-Hans; an audit that fails an
  untranslated string in a shipped screen.
- VoiceOver and Dynamic Type passes, each with an audit.
- Submit for an Apple Design Award (check Apple's dates for the cycle).

### Phase 3: one private balance (July to September 2027)
- Pillar B's one figure, the auto-private rule, and the two-minute first
  private send.
- Proven token balances on Ethereum (Pillar C).
- Re-open the catalogue.

### Phase 4: reach (October to December 2027)
- Ship the Mac build (it compiles and has its own verify).
- Walletbeat stage 2 if the criteria allow it for a mobile app.
- Repeat the scorecard; publish it on casberi.app as the page that says how
  Casberi measures itself.

## 6. Decisions for the user

1. **Connect to apps (A1).** It is the largest gap, and it widens what
   Casberi signs. Build it for your account, or keep Casberi a wallet that
   only signs its own five verbs?
2. **Freeze the catalogue** at 83 through Phase 3?
3. **Hardware signer:** Keystone (QR) first, or Ledger (Bluetooth)?
4. **Languages:** finish the four started, or cut to English and add them
   back one at a time when complete?
5. **Shared keys:** when the quota runs out, pause and say so (proposed), or
   require each person's own key past a threshold?

## Sources

- The Block, "Best crypto software wallets in 2026":
  https://theblock.co/ratings/best-crypto-software-wallets-in-2026-389349
- The Next Web, "The best Web3 wallets in 2026":
  https://thenextweb.com/news/best-web3-wallets-2026-onchain-trading
- Kohaku roadmap: https://notes.ethereum.org/@niard/KohakuRoadmap
- QuickNode, "A deep-dive into Kohaku":
  https://blog.quicknode.com/ethereum-kohaku-wallet-privacy-roadmap
- Walletbeat (Casberi's entry is in `Model/WalletbeatDirectory.swift`);
  stage criteria to be read from Walletbeat's own site in Phase 0.
