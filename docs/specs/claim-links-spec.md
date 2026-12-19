# Claim links — spec (2026-12-11, decided)

**Pay anyone with a link, privately.** The sender makes a link in Send; the
money leaves their private account for a new one-time address whose key is
only in the link; the recipient opens the link on casberi.app, says where
the money should go, and claims it. No app, no sign-up, no address needed
up front.

Decided 2026-12-11 (the owner's answers are under **Decisions**). The
commit that builds it edits `product.md` in the same change.

## The problem

1. **The recipient's end is public.** A private send ends at the recipient's
   public address: anyone can see who received it and how much. The
   sender's end is private today (Privacy Pools, Railgun, Aztec, Tacit); the
   receiving end is private only when the recipient is in a privacy system.
2. **Someone with no wallet can't be paid.** You need their address first.
3. **"Private" should be checkable.** A small open-source page that works
   without Casberi shows exactly what happens to the money.

## What it is, end to end

1. **Make.** Send's To gains one row, **Anyone, with a link**. Pick the
   network (Ethereum first, or Base) and the amount (ETH or USDC, from your
   private balance). The receipt says what leaves, what the link will hold,
   and the fees, before the hold.
2. **Fund.** Nothing new moves money; the payee is the link's address.
   - **Ethereum:** the existing private send to an address
     (`PrivateOnEthereum.send(token: "ETH", …, to:)`): 0xBow's relayer
     withdraws your private ETH straight to the link address.
   - **Base:** the existing private send to Base (`PrivateSendAway`, prd
     §1879): withdrawn to a fresh sender on Ethereum, one Across deposit,
     Across pays the link address on Base.

   Either way nothing on-chain connects your account to the link.
3. **Share.** Once Across has filled (seconds to minutes), the page shows
   the link with **Copy** and **Share**, as Receive's Request shares
   Tacit's pay link; the link itself is never printed on screen. The link: `https://casberi.app/claim#v1.<eth|base>.<key>` — the key
   is in the fragment, which browsers never send to a server.
4. **Claim.** The page reads the link address's balance on its network,
   asks for an address or an ENS name, and signs one plain ETH transfer of
   the balance less gas to it. A claim on Ethereum costs its gas out of the
   link (the page says how much before Claim); on Base, a fraction of a
   cent.
5. **Watch.** The send's Activity row says it went "to a link"; while it
   waits, Holdings › Private shows "ETH · Link · waiting", which opens the
   link (Copy, Share, Take it back). A link is settled when its key sends
   (its nonce leaves 0; a claim leaves gas dust, so never by balance), and a
   claim is told by a notification.
6. **Take back.** An unclaimed link can be taken back from its row at any
   time: the phone signs the same transfer to your public account on the
   link's network. After a week unclaimed, its row says so in amber.

## A USDC link (built 2026-12-18, the owner's approval)

A USDC link holds USDC and ETH beside it for its claim's gas, so the
claimer needs nothing of their own.

- **The ETH goes first.** A link holding USDC and no ETH could be neither
  claimed nor taken back, so the send withdraws the gas ETH to the link,
  then the USDC. Should the USDC not go, the link is kept as the ETH link it
  is (`ClaimLinks.gasOnly`), shown and taken back as one.
- **How much ETH.** On Ethereum, the claim's gas (90,000: the USDC's
  transfer and a plain transfer of what is left) at twice today's cap, so a
  week of rising fees still claims it (`ClaimLink.gasBeside`). To Base the
  ETH crosses with Across like any send there, and Across carries no less
  than about 0.00032 ETH (measured 2026-12-18), so the link gets 0.0005 ETH
  plus its fresh sender's deposit gas (`ClaimLink.awayGasBeside`). What the
  claim doesn't spend goes to the claimer with the USDC.
- **Ready says the total.** The receipt adds one fact, "Gas for the claim ·
  about X ETH" (the ETH beside it and that withdrawal's relayer fee), beside
  the USDC's relayer fee (and to Base, the USDC's own sender gas and
  Across). Short of private ETH, the foot says "Needs X private ETH for gas".
- **The claim** signs two: the USDC to the address (nonce 0), then the ETH
  its gas left (nonce 1, skipped when nothing is left). The page says what
  arrived: "25.00 USDC and 0.0003 ETH is on its way to …9f3c."
- **Take back** signs the same two, to your public account. The link key's
  signer may send only the network's USDC by `transfer` to your account, or
  plain ETH to it (`FreshTx.linkBackAllowed`).
- **The link's format is unchanged** (`v1.<eth|base>.<key>`): the page reads
  the link address's USDC beside its ETH, so a link says what it holds by
  what is in it.
- **Gas is no reason to leave Ethereum out** (decision 2): a USDC link on
  Ethereum costs about two withdrawals' relayer fees and the claim's gas;
  the receipt says it.

## Print (built 2026-12-18, the owner's approval)

Once a link is made, Copy and Share gain **Print**: one row that raises the
system print sheet with a page holding the amount, the link as a QR code,
"Scan to claim it." and "Anyone holding this card can claim it."
(`ClaimLinkPrint`, a US Letter PDF, the QR three inches square). The QR is
drawn only on that page, never on a screen, and never where an address
shows: Receive stays QR-free, because the owner has several addresses and a
laptop can't scan a phone.

## The key

- Derived, not random: `PrivateRoot.derive(root, .claimLinks, counter: n)`,
  a new purpose beside `.freshAddresses`, its index booked on this phone
  before the send (never handed out twice). A new phone walks the same keys
  back from iCloud Keychain, so **losing the phone or the link never loses
  the money**: take-back still works.
- The phone's signer for a link key can make one transaction only: a
  transfer of the whole balance less gas to your own public account
  (`FreshSigner`'s shape). The link itself can do anything; that is what a
  link is.
- Export keys does not list link keys: they are in the links.

## The page

- `website/claim.html`, one file: no framework, no third-party script, no
  analytics, no fonts from elsewhere. The signing library (viem's
  secp256k1 and transaction encoding, or `@noble/curves` alone) is vendored
  under `website/claim/` and loaded with a pinned SHA-384 (SRI).
- **What it reaches:** one public Ethereum node, always (ENS names resolve
  there, through ENS's Universal Resolver, ENSIP-10 and ENSIP-19 for a
  Base address), and one public Base node for a Base link. Each is named
  on the page under the button, and in `docs/website.md`. A name shows the
  address it resolved to before Claim.
- **What it never does:** send the key anywhere (it is read from the
  fragment and kept in memory), store it, or show it.
- **A self-test** (`scripts/claim-page-selftest.sh`): the page's transaction
  for a fixture key and balance matches viem's byte for byte; the page names
  no host but the RPC; the SRI hashes match the vendored files; the key
  never reaches `fetch`, `localStorage` or the URL bar after load (the page
  replaces the fragment once read).

## Words (sentence case, no "us")

- Send's row: **Anyone, with a link** — "Make a link they can claim on the web."
- The receipt's foot: "Anyone with this link can claim it. Send it only to
  the person it's for."
- The page: "**0.01 ETH is waiting for you.** Where should it go?" ·
  "Claim" · after: "**Claimed.** 0.0099 ETH is on its way to …9f3c." ·
  already empty: "This link was already claimed."
- Under the button: "Sent privately with Casberi. This page is open source
  and talks only to an Ethereum node (and a Base node for a Base link)."

## Privacy, said exactly

- **Hidden from everyone, the recipient included:** who sent it. The link
  address is paid by an Across relayer from a fresh sender funded out of a
  privacy pool.
- **Hidden until the claim:** who receives it. No recipient address is on
  chain when the link is made.
- **Public:** the amount, and at claim, the link address paying the
  claimer's address.
- **The sender can see the claim** (they know the link's address). A claim
  into a private account, which would hide it from the sender too, is a
  later phase.

## Costs and minimum

- Ethereum: the link amount + 0xBow's relayer fee. The claim's gas comes
  out of the link, so the claimer receives the amount less that gas; the
  receipt says the gas at today's price.
- Base: the link amount + 0xBow's relayer fee + the fresh sender's Across
  deposit gas on Ethereum + Across's fee (at most 5%).
- The receipt says each before the hold. Minimum: **$5** in the link.

## Decisions (the owner, 2026-12-11)

1. **ETH only in v1.** A USDC link needs ETH beside it for its claim's gas.
   *Built 2026-12-18 (the owner approved it that day): a USDC link carries
   that ETH, see "A USDC link".*
2. **Ethereum and Base, Ethereum first.** Gas is not a reason to leave
   Ethereum out: Casberi makes Ethereum easier to use, because it is the
   world computer.
3. **Take-back lands in your public account** on the link's network, and
   the row says so.
4. **The row turns amber after a week** unclaimed (where take-back already lives since §1841, not Needs you); no automatic take-back (it
   would race a late claimer).
5. **$5 minimum** in the link.
6. **ENS names on the page**, resolved on the Ethereum node the page
   already talks to.
7. **A row in Send's To,** "Anyone, with a link"; Move keeps four verbs.

## Claim in Casberi (built 2026-12-18, the owner's approval)

The owner said yes to claiming into a private account, as option (b) of the notes at the end of this section:
in the app, which already proves, not on the page (no prover download, no
new host on the page). Then (same day) "nobody shares into casberi": the
link reaches the app as a **universal link**, not as a captured thing.

- **The way in.** `applinks:casberi.app` in the app's entitlements, and
  `website/.well-known/apple-app-site-association` matching `/claim` and
  `/claim.html` with a `v1.*` fragment, nothing else. On a phone with
  Casberi a claim link opens the app; without it, the page, as before. The
  shell routes it (`RootShell.route`, `onContinueUserActivity` too) to
  `ClaimReceived.open`. The key stays in memory while the sheet is up and
  is zeroed when it closes: never logged, stored or put in a row.
- **The sheet** (`ClaimReceivedSheet`, one root sheet): "Link · 0.01 ETH",
  one line ("On Ethereum"; "This link was already claimed" once its key has
  moved or it holds nothing), then one row each:
  - **Claim into your private account**, Ethereum only (Base has no v2
    pool, so a Base link has no private row: quieter than a row saying it
    can't). A deposit into ppETH or ppUSDC proved here for your account and
    signed by the link's key (`FreshTx.Tx(linkClaim:)`: Ethereum's ppETH and
    ppUSDC routers and USDC's approval of ppUSDC's, nothing else), its gas
    out of the link: an ETH link deposits its balance less 1.25M gas at
    today's cap (934,403 measured), and under the pool's least, or where the
    gas would cost more than what moves, the row is replaced by "Too little
    to claim privately after its gas." A USDC link's ETH covers a transfer,
    not a deposit, so your private ETH pays what it lacks, relayed to the
    link (nothing names you), and the footnote says so. An account not yet
    registered on Ethereum reads **Set up your private account** (its first
    private deposit registers it), which opens Receive.
  - **Claim to your public account**, either network: the link's way home
    (`ClaimLinks.sweep`, the same as Take it back on your own links).
  - Your own link opens its own sheet (`ClaimLinkSheet`), never a claim.
- **Why.** The page's claim shows the sender where the money went; a
  deposit names no owner, so the claimer is hidden from the sender too.
- **The one risk, said here and not in the app.** 0xBow reviews a deposit
  like any other, and the link's address is its depositor. A refused one
  comes back only by ragequit, which pays the note's OWNER, your account
  (`PoolVault`: `msg.sender == ownerAddress`, prd §1563), from Needs you's
  Take it back as every refused deposit does. So the sender can never take
  it back again, but a refusal links the link to your public account on
  chain. (The notes at the end, written before this was read, said the ragequit
  pays the link; it pays the owner, so no link key is kept.) The gas the
  deposit didn't burn stays at the link: sweeping it to you would name you.
- **Checks.** `claim-links-selftest.sh`: your own link never offers a
  claim, Base never deposits, the deposit leaves its gas, a spent link
  offers nothing, the key builds nothing but `linkClaim`, is never stored
  or logged, the note is kept under your root, a USDC claim's gas,
  approval and deposit in order, the site association opens claim links
  only; mutations caught. `-claimLinkOpen eth|usdc|empty|base|setup|own`
  raises the sheet over made-up balances.

### What was read first (2026-12-18)

Claim straight into a private account, on the page, looked at before
it was built: The idea was a Privacy Pools deposit from the link's
  key into the claimer's private account, no withdrawal proof needed. What
  0xBow's v2 SDK (1.1.0, the engine's) says:
  1. **A v2 deposit is proved.** `prepareDeposit` and `prepareDepositFor`
     build a witness and a Groth16 proof of the `deposit` circuit before the
     call (v1's deposit needed none; v2's does). The page would carry
     snarkjs, the SDK and the circuit: 2.3 MB wasm and a 1.0 MB key, about
     3.6 MB with the bundle. It is fast (0.2–1.2 s on a simulator, 0.33 s in
     Node) and could be served from casberi.app under SRI with no new host
     for the circuit, but it is the in-browser prover download this was
     ruled not to add.
  2. **The claimer must already hold a registered v2 account.**
     `prepareDepositFor({ discoveryData: { evmAddress } })` reads the
     claimer's viewing key from the keystore on Ethereum and throws
     `DepositRecipientViewingKeyUnregistered` without one. Registering is an
     account seed and two transactions, done in Casberi or privacypools.com,
     not on the page. The SDK's way round it (`allowOutOfBandFallback`)
     hands back a `noteSecret` the claimer must keep: a sign-up by another
     name. There is no payment request a recipient can hand out without an
     account (the SDK's `PaymentRequestService` is the account's own).
  3. **The ASP is asked, and a refusal returns to the link.** Each deposit
     carries a ciphertext to 0xBow's ASP key (`getASPPublicKey`, one more
     host: `api-v2.0xbow.io`), and its review applies. A declined deposit
     leaves only by ragequit to its depositor, the link's address, where the
     sender (who knows the key) could take it again.
  4. **Gas.** A deposit measured 934,403 gas: about 0.0009 ETH at 1 gwei,
     a fifth of a $5 link, paid from the link before the vetting fee.
  5. **Ethereum only.** Base has no v2 pool, so a Base link could not.
  What it would buy: the claimer hidden from the sender too (a deposit
  names no owner). **Options:** (a) build it for claimers who already have
  a v2 account, the prover served from casberi.app under SRI and
  `api-v2.0xbow.io` added to the page's CSP and disclosures, Ethereum
  links only, the gas said before Claim; (b) "Claim in Casberi": the link
  opens the app, which already proves, and deposits into your own private
  account (needs the app, so not the page's promise); (c) leave it, as now.
  The owner rules.

## Later

- NFC cards.
- **Claim to Cash App, Venmo and the rest through Peer** (the owner asked,
  2026-12-11): the claimer types a `$cashtag` or `@name`; the page swaps the
  link to USDC on Base and opens a Peer deposit paying that handle, as Send's
  Peer rows do. It costs the page Peer's API and contracts beyond one node,
  and arrives when a buyer fills (usually minutes), which the page says.
- A link to yourself as the exit for Privacy Pools money ("In Casberi only"
  today), behind a passphrase.

## Build order

1. `PrivateRoot.Purpose.claimLinks`, the booked index, the link key's
   signer (take-back only), and a harness for derivation and the signer's
   one transaction.
2. Send's row and receipt on `PrivateOnEthereum.send` (Ethereum) and
   `PrivateSendAway` (Base) with the link as payee; the Transactions row
   and its states (waiting, claimed, taken back).
3. `website/claim.html`, its vendored library and its self-test.
4. Demo hooks: `-claimLinkSample waiting|claimed|back`, and the page against
   a Sepolia and a Base Sepolia key.
5. `product.md` and `docs/website.md` in the same commit; the website
   catalogue untouched (no new app).
