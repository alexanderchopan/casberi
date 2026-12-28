# Post-quantum inventory (2026-12-02)

Prompted by NSA's 2026-12-02 release ("NSA Advises Immediate Transition to
Post-Quantum Cryptography"): it is addressed to National Security Systems, cites
quantum computing plus undisclosed findings that frontier AI companies reported to
the government, and gives step 1 as "inventory your cryptographic dependencies".
This is that step for Casberi. It was gathered with grep over the Swift sources and
bundled engines. Nothing here has been changed.

Two kinds of risk:
- **Theft later (T):** a quantum adversary forges a signature. This can be headed
  off at any time before it happens: rotate the key, move the money.
- **Harvest now, read later (H):** ciphertext or public data recorded today is
  read once the curve falls. It **cannot be undone afterwards**: what is on chain
  stays there, and what crossed the network may already be recorded.

## The account and its keys

| What | File | Crypto | Risk | Ours to fix? |
|---|---|---|---|---|
| Your account | `YourAccountKey`, `SafeEnclaveKey`, `SafeWebAuthnSignature` | Safe owned by a Secure Enclave **P-256** key through Safe's WebAuthn signer contract | T | **Yes, partly.** A Safe owner is a contract, so a post-quantum verifier contract (ML-DSA/Falcon) can be added as an owner without waiting for Ethereum. The relayer that pays gas still signs ECDSA, but that puts only its gas at risk. |
| Recovery key | `YourAccountRecovery` | P-256 in iCloud Keychain, second Safe owner | T | Same as above: swap the owner type |
| Co-signer | `SignerKey` | secp256k1 (libsecp256k1) | T | Swap via `swapOwner` |
| Exported key | `YourAccountExport` | secp256k1 created as an owner | T | Holder's; the Safe can remove it |
| Fresh addresses | `FreshAddress` | secp256k1 from HMAC of a root | T, short | Fine as designed: the public key is revealed by the one sweep that also empties the address |
| Private root | `PrivateRoot` | HKDF-SHA256, 32-byte root in iCloud Keychain | none | Symmetric: already fine |
| Tacit identity | `TacitIdentity` | key = SHA-256 of a `personal_sign` signature | **T, inherited** | If the opening wallet's key falls, an RFC 6979 (deterministic) signature can be recomputed, so the Tacit key falls too, **including money already in Tacit**. Follows Tacit's own design. |

## On chain, private money (the sharp one)

zk-SNARK proofs (Groth16, PLONK/Honk, halo2) are zero-knowledge regardless of the
attacker's computing power, so **past proofs do not leak**. A quantum adversary
breaks *soundness* (forged proofs, meaning theft from the pool) and every **ECDH-encrypted
note posted on chain** (H: past private history becomes readable).

| Engine | Proofs | Note encryption on chain | H exposure |
|---|---|---|---|
| Aztec (`AztecEngine/`) | UltraHonk over BN254 | Grumpkin ECDH (+ AES-128-CBC) | **High**: every note's sender, recipient and amount |
| Railgun (`railgun-engine.js`) | Groth16 BN254 | X25519/ed25519 ECDH + XChaCha20 | **High** |
| Privacy Pools (`privacy-engine.js`) | Groth16 BN254 | none for deposits (secrets derive from the seed) | Low: hash preimages and zero-knowledge proofs only |
| Tacit (`tacit-engine.js`, halo2 wasm) | halo2 (Pasta) + Groth16 | not checked | Unknown. The bundle carries ML-KEM code (noble), but whether it is used is unconfirmed |
| zk.money links (`Shared/ZkMoneyLink.swift`) | n/a | Ed25519-signed link | T on link authenticity only |

None of this is Casberi's to fix: it waits on the protocols. What Casberi owns is
**the words**: "private" must not read as "private forever".

## In transit (H on traffic)

| What | File | Crypto | Note |
|---|---|---|---|
| Every HTTPS call | URLSession | TLS 1.3 | **Measured 2026-12-02** (below): iOS 27 offers X25519MLKEM768, and 173 of 215 declared hosts accept it. Alchemy (every RPC host) and mempool.space do not. |
| WalletConnect | `WalletConnectBridge` (SDK) | X25519 + ChaCha20 via WC's relay | Session contents (addresses, requests) are recorded by a relay we do not run |
| Peer session sealing | `PeerSessionEnvelope`, `PeerAttestation` | **RSA-OAEP-256** + AES-256-GCM to Peer's Nitro enclave; ES384 attestation | Payment-app cookies; low value later because sessions expire |
| Fileverse docs | `FileverseCrypto`, `FileverseKey` | secp256k1 ECDH + AES-GCM | Document contents, under Fileverse's scheme |
| Tor | Tor SDK | ntor (Curve25519) | Which wallets were read; Tor's post-quantum handshake is upstream work |
| App Store Connect, exchanges | `AppStoreConnectBridge`, `ExchangeBridge` | P-256 JWT signing | T on API tokens only; vendor's to change |

### TLS, measured (2026-12-02)

**Client:** a URLSession probe against Cloudflare's `/cdn-cgi/trace` (which echoes
the negotiated `kex`) got `kex=X25519MLKEM768` on macOS 27.2 (HTTP/2 and HTTP/3) and
on the iOS 27.0 simulator (HTTP/2). Nothing in the app opts in or out; it is the
system default. **Not measured:** iOS 18 to 26. The app's deployment target is
18.0, and no simulator runtime older than 27 is installed. Apple's hybrid TLS
default is understood to begin at iOS 26, so iOS 18 users are presumed classical.

**Servers:** `openssl s_client -groups X25519MLKEM768` against every host in
`NetworkReach.swift` (215): 173 accept hybrid ML-KEM, 27 are classical only, 15
gave no answer to a bare handshake on 443.
- **Classical only, and they matter for money:** every `*.g.alchemy.com` RPC
  (Ethereum, Base, Arbitrum, Optimism, Polygon, Solana, World Chain, Robinhood,
  HyperEVM, Monad, Arc), `mempool.space` (Bitcoin), `dfaztec-s1.dfarchon.xyz`,
  `mainnet.checkpoint.sigp.io`, `xochi.fi`. What a recorder learns from them later:
  **which addresses this phone asked about**, which links a person's wallets.
  Tor covers that link where it is on.
- **Classical only, other:** GitHub, Stripe, Dropbox, Slack, PagerDuty, Firebase,
  npm, CardPointers (TLS 1.2).
- **Hybrid:** Zerion, 0xbow (Privacy Pools), zkp2p (Peer), CoW, Uniswap, Blockscout,
  WalletConnect's explorer/verify/pulse, Aztec's CRS and RPC, Tacit's keepers,
  Gmail IMAP (993).
- **Unknown:** WalletConnect relay, iCloud IMAP, Bluesky, PostHog, Acorns, Gemini,
  Privacy.com, Splits and others in the 15. They need a probe on their real port and path.

Reproduce: `/opt/homebrew/opt/openssl@3/bin/openssl s_client -connect <host>:443
-servername <host> -groups X25519MLKEM768 -tls1_3`. The line to look for is
`Negotiated TLS1.3 group: X25519MLKEM768`.

## At rest

| What | File | Crypto | Risk |
|---|---|---|---|
| Locked notes | `NoteLock` | ChaCha20-Poly1305, key in iCloud Keychain | none (symmetric) |
| Keychain sync | Apple | Apple's | Apple's |

## What we can do, in order

1. **Your account: add a post-quantum owner path.** This is the one real lever we have,
   because the account is a Safe whose owners can be contracts. It needs a
   ML-DSA or Falcon verifier deployed (gas-heavy, still research grade). The
   Enclave **can** hold the key: `SecureEnclave.MLDSA65` and `MLDSA87`, iOS 26+
   (corrected 2026-12-04). iOS 18 to 25 has neither, and the recovery key syncs
   through iCloud, so that one would be a software key. Falcon and hash-based keys
   have no Enclave type. Design question, not a patch.
   **Hash-based option: wait (2026-12-04).** Asked about SPHINCS, the Ethereum
   team (Nico, by chat) said LeanSPHINCS is being finalised and something usable
   comes "very soon", not now, and that **the parameters on ethlib today are not
   the right ones** (chosen before recent context). So: build nothing against
   ethlib's current SPHINCS parameters; a key or verifier made on them would
   have to be replaced. Revisit when LeanSPHINCS is announced.
   **LeanSPHINCS published (2026-12-07, github.com/ethereum/lean-sphincs), "Under
   audit … Do not use in production"; parameters may still change.** Hash-based,
   with a Lean 4 security proof and a reference EVM verifier: 36 B public key,
   32 B secret seed, 5,646 B signature, at most 340,000 signatures per key for an
   ordinary user. Verifying costs at most ~83K gas to run, and the signature's
   calldata sets a ~390K gas floor after Glamsterdam, against ~1.2M to 8.1M for
   a standard ML-DSA verifier in Solidity. The Secure Enclave has no hash-based
   type, so the key would be a 32-byte seed in the Keychain, signed in app memory.
   Revisit when the audit lands.
   **Settled as the protocol's scheme, parameters moved (Ethlabs note, read
   2026-12-20).** LeanSPHINCS is now settled as Ethereum's post-quantum signature.
   SLH-DSA and ML-DSA verifiers are still discussed; their priority is undecided.
   The Enclave ML-DSA path is no longer the likely one, so a LeanSPHINCS key would
   live outside the Enclave.
   **Current parameters (read 2026-12-28, repo now `ethereum/lean-sphincs-specs`,
   pre-releases v0.1 to v0.3, still under audit); the 12-07 figures above are
   stale.** 159-bit security; 40 B public key, 32 B secret seed; 6,772 B
   signature; ~81K gas to run, and a 469,912 gas calldata floor after Glamsterdam.
   At most 130,687 signing requests per key for an ordinary user, counting
   repeated and failed requests, and **the app must enforce that count itself**:
   a restored backup or a second device signing with the same seed has to share
   one counter.
   **Safe's path (read 2026-12-28).** The unreleased Safe 1.6.0 adds a LeanSPHINCS
   owner that a Safe 1.3.0 or later can add, so Casberi's 1.4.1 accounts could
   keep their address (PR safe-fndn/safe-smart-account#1195, open, no audit). A
   first draft of the canonical PQ account (kassandraoftroy/lean-account, by the
   EF, Ethlabs and wallet teams, "NOT SECURE") is a new account type, so a new
   address. Ethlabs: standards settle around January; don't ship PQ accounts
   before. Keep waiting.
   **Moving keys is per network, unless there is an onchain keystore (2026-12-04).**
   The account is a separate Safe on each network, so a new owner has to be swapped
   in on each one; on a missed network the P-256 key still controls the money. The
   address is also derived from the original owner (`YourAccount.swift`), so a
   network the account is first opened on later **starts with the old key**, and an
   attacker who has broken that key could open it there. A shared onchain keystore
   (one record of the account's keys that every network reads) would make it one
   change. It is useful, not required, and it must be post-quantum itself, including
   the proofs other networks read it through.
2. **TLS: done (2026-12-02), see above.** The gap is Alchemy: ask them for
   X25519MLKEM768, or route wallet reads over Tor by default.
3. **Words.** Check every Private/Receive/Holdings line under the honesty rule: no promise of
   permanent privacy on Aztec/Railgun.
4. **Watch upstream:** Ethereum post-quantum signatures, Aztec/Railgun note
   encryption, Tor's post-quantum handshake, WalletConnect.

## 2026-12-06: BN254 is broken classically, not only by quantum

The Ethereum Foundation (blog, 2026-12-06, "BN254 security warning") says BN254
should be treated as insecure now, against classical attackers too. It names
Tornado Cash, Railgun and Privacy Pools, and covers any rollup, bridge or app on
BN254 proofs, which includes Aztec. It does not say what broke, whether pools can
be drained today, or whether past notes become readable.

- **Casberi's engines on BN254:** Aztec (UltraHonk), Railgun (Groth16), Privacy
  Pools (Groth16); Tacit's Groth16 curve is unchecked.
- **Aztec's answer, Oxide (same day):** a withdrawal from zk.money's portal needs
  an enclave's signature as well as the proof, so a forged proof alone moves
  nothing. The enclave signs secp256k1 (hash-based LMS planned). Whether Shield's
  portals sit behind it is unknown.
- **Decision (user, 2026-12-06): wait for the apps.** Move keeps depositing into
  these pools; each protocol's own guidance decides what changes.

## 2026-12-06: ML-DSA-65 from the Secure Enclave, verified on the EVM (measured)

A `SecureEnclave.MLDSA65` key (iOS/macOS 26) signed a 32-byte message on this
Mac (1,952-byte public key, 3,309-byte signature, pure ML-DSA, empty context).
ZKNox's standard ML-DSA-65 verifier (`ZKNoxHQ/ETHDILITHIUM` branch `mldsa-65`,
unaudited, "do not use in production") accepted it in Foundry and refused it
with one byte flipped:

- **verify: 1,549,372 gas** (about $0.22 on Ethereum at 0.1 gwei and $1,445 ETH;
  about $11 at 5 gwei)
- **setKey, once per key: 8,743,528 gas** (the key expanded into two SSTORE2
  contracts; about $1.26 at 0.1 gwei)
- Safe's own overhead is not included.

Bunker mode (a fresh signer per transaction) is ruled out (user, 2026-12-06):
nobody rotates by hand. The Ethereum Foundation's standard leanSPHINCS 4337
account is said to be one to two months out.
