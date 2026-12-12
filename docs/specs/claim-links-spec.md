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
   network (Ethereum first, or Base) and the amount (ETH, from your private
   ETH). The receipt says what leaves, what the link will hold, and the
   fees, before the hold.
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

## Later

- Claim straight into a private account on the page (needs an in-browser
  prover; Tacit's prover measured 6–9 s on iPhone Safari).
- USDC links; a QR to print; NFC cards.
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
