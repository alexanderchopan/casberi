# Casberi

[![Static checks](https://github.com/casberi-app/casberi/actions/workflows/static-checks.yml/badge.svg?branch=main)](https://github.com/casberi-app/casberi/actions/workflows/static-checks.yml)
[![App build](https://github.com/casberi-app/casberi/actions/workflows/app-build.yml/badge.svg?branch=main)](https://github.com/casberi-app/casberi/actions/workflows/app-build.yml)
[![Logic self-tests](https://github.com/casberi-app/casberi/actions/workflows/logic-selftests.yml/badge.svg?branch=main)](https://github.com/casberi-app/casberi/actions/workflows/logic-selftests.yml)
[![Engine reproducibility](https://github.com/casberi-app/casberi/actions/workflows/engine-reproducibility.yml/badge.svg?branch=main)](https://github.com/casberi-app/casberi/actions/workflows/engine-reproducibility.yml)

**Keep it moving, privately.**

Your money is scattered across apps and your crypto moves in public. Casberi Wallet links accounts, shows activity and moves money privately, on your phone, with no server of its own.

**[Get it on the App Store](https://apps.apple.com/us/app/casberi/id6788637831)** · iPhone and iPad · [casberi.app](https://casberi.app)

<p>
  <a href="https://casberi.app"><img src="docs/images/at-work.webp" alt="Casberi at work: a payment arrives on Home, Make private lists the four places it can go, and a hold sends it into Privacy Pools" width="200"></a>
  <img src="docs/images/receive.jpg" alt="Receive: pick a token and a network, then copy a private or a public address" width="200">
  <img src="docs/images/make-private.jpg" alt="Make private: the places USDC can go, with what you have in each, what it costs, what it earns and when it is ready" width="200">
</p>

## What it is

- **One wallet.** Onchain and offchain balances and activity on one Home. Link exchanges (Coinbase, Kraken, Binance, Gemini), cards (MetaMask Card, ether.fi, Plasma One, Apple Card), banks through SimpleFIN, and Wise.
- **Money only.** Every app you can link is about money, including what you earn: Stripe, Polar, Dodo Payments and App Store Connect. Linked money is read, never moved.
- **What needs you.** A stuck transfer, a signature, a price rise, a loan near its line, on Home as it happens.
- **Public account.** A Safe on Base, Ethereum and Robinhood. No seed phrase: multisig, a co-signer, rotating passkeys, keys you can export.
- **Private accounts.** Privacy Pools, Railgun, Aztec and Tacit. Send, receive, swap and earn privately.
- **Make private.** In Send, pick a public token, then **Yours, private**. Casberi shows what you have in each place, what it costs, what it earns and when it is ready.
- **Five keys on Home.** Buy, Earn, Receive, Send and Swap, each from your public account or your private ones.
  - **Buy** tokens with a card, or gift cards through Bitrefill.
  - **Earn** publicly on Aave and Olla, privately through Privacy Pools and Tacit.
  - **Receive** at a private or a public address.
  - **Send** publicly, or privately from Privacy Pools, Railgun, Aztec or Tacit, to an address, an ENS name, a contact, a zk.money tag or anyone with a claim link. Send to several at once in one batch, or cash out to Venmo, Cash App, Revolut, Wise, Zelle and PayPal.
  - **Swap** publicly on Uniswap and Aerodrome, across networks with Across, at your price on CoW, in a batch, or sweep small tokens into ETH. Swap privately inside Railgun, Privacy Pools and Tacit.
- **Your month.** What you spent, where it went, what came in and every transaction, day by day. Round-ups save the change from each move into your private account.
- **Private reads.** Reads that name your wallet go through Tor. A host that refuses Tor is listed first in the app, under Who sees what. No sign-up, no analytics, no server.
- **Checked on your phone.** Balances proven by Helios and Kohaku, and every signature in plain words before Face ID.
- **Risks.** Permissions to revoke, a privacy check on your addresses, independent ratings.

**Not audited yet.** Casberi's own code has no independent audit and no bug bounty; the account's contracts are Safe's, Rhinestone's and the ERC-4337 EntryPoint, audited by their authors. Start with small amounts. To report a vulnerability, see [`SECURITY.md`](SECURITY.md).

## Repository map

| Path | What it holds |
| --- | --- |
| `Casberi/` | The Xcode project and all app source. |
| `Casberi/Casberi/` | The app: `Model/` (logic, bridges, wallet), `Screens/`, `Shell/`, `Design/`, `GenUI/`, `Resources/`. |
| `Casberi/Shared/` | Source compiled into both the app and its extensions (the data model, the shared store). |
| `Casberi/CasberiWidgets/`, `Casberi/NotificationContent/` | The extensions. |
| `Casberi/CasberiTests/`, `CasberiUITests/` | Tests that need a real model container. |
| `Vendor/` | Vendored dependencies and where each comes from. See [`Vendor/README.md`](Vendor/README.md). |
| `tools/` | JavaScript engines bundled into the app, and the spikes that measured them. See [`tools/README.md`](tools/README.md). |
| `scripts/` | The verification suite and release tooling. See [`scripts/README.md`](scripts/README.md). |
| `docs/` | Rulings, specs and build records. See [`docs/README.md`](docs/README.md). |
| `website/` | casberi.app, published by GitHub Pages. |
| `design/app-icon/` | Icon sources. |
| `.github/workflows/` | CI: static checks, logic self-tests, site integrity, Pages. |

## Where to look in a security review

| Area | Files |
| --- | --- |
| The account's signing path | `Casberi/Casberi/Model/YourAccount*.swift`, `Model/Safe*.swift`, `Model/SignerKey.swift`, `Screens/Move*.swift` |
| What a signature is shown as before it is made | `Model/ClearSign.swift`, `Model/SafeSignChecks.swift`, `Model/MoveWarnings.swift`, `Model/YourAccountPreview.swift` |
| Key and credential storage | `Model/TokenVault.swift`, `Model/SafeEnclaveKey.swift`, `Model/YourAccountKey.swift` |
| Every host the app may contact | `Model/NetworkReach.swift` (declared), `Model/NetworkLedger.swift` (recorded at runtime) |
| Private-money engines | `tools/aztec-engine/`, `tools/privacy-pools-engine/`, `tools/railgun-engine/`, built into `Casberi/Casberi/Resources/*-engine.js` |
| Start here | `docs/architecture.md`: what the app holds, what signs, what leaves the device, what it trusts |
| Check the claims | [`docs/verify-it-yourself.md`](docs/verify-it-yourself.md): one command per claim, with the output to expect |
| Every host contacted | [`docs/hosts.md`](docs/hosts.md): generated from the code |
| Every dependency | [`docs/dependencies.md`](docs/dependencies.md): version, source and licence |
| Specs | `docs/specs/signing-safety-spec.md`, `safe-wallet-spec.md`, `signer-spec.md`, `aztec-security-model.md` |

The checks that guard these areas run on every pass and in CI. The ones to read first: `scripts/keychain-audit.py`, `scripts/network-reach-audit.sh`, `scripts/safe-signer-selftest.sh`, `scripts/clearsign-selftest.sh`, `scripts/secret-scan-selftest.py`, `scripts/redaction-coverage-audit.py`. `docs/verify.md` says what each one catches.

No signing key, user credential or developer key is committed. Development keys live in the developer's login Keychain (`scripts/dev-keys.sh`). Two shared read-only data keys (Alchemy, Zerion) ship in the binary and are in the source on purpose, beside public identifiers such as the WalletConnect project id; `docs/architecture.md` says where.

## Building

Requires Xcode 27 and macOS with an iPhone simulator. One dependency is fetched rather than committed:

```sh
scripts/aztec-engine.sh
```

Then build:

```sh
scripts/xcb.sh -project Casberi/Casberi.xcodeproj -scheme Casberi -destination "id=$(scripts/sim-device.py)" build
```

Run every iOS check (build, audits, self-tests, simulator sweep):

```sh
scripts/verify.sh --ios-only
```

The static audits and logic self-tests need no simulator and run on their own; each accepts `--self-test`.

## How the project is run

One developer, commits straight to `main`. Each shipped build is recorded in [`docs/builds.md`](docs/builds.md) with the commit it was archived from, and a build made from a clean tree is tagged `build-<n>`. Product and design decisions live in [`docs/product.md`](docs/product.md) and [`docs/design-system.md`](docs/design-system.md), changed in the same commit as the code. A `prd §N` in an old code comment points to a ledger that has been deleted; the code and `docs/product.md` are what hold. `.claude/CLAUDE.md` is the working rule sheet for AI coding sessions, and [`docs/hooks/index.md`](docs/hooks/index.md) indexes the DEBUG launch hooks. Unfamiliar words are in [`docs/glossary.md`](docs/glossary.md).

## License

Copyright (C) 2026 Casberi Labs.

Casberi is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version. See `LICENSE`.

**Additional permission under GNU GPL version 3 section 7.** If you modify this program, or any covered work, by linking or combining it with Reown's `reown-swift` SDK (or a modified version of that library), containing parts covered by the terms of the WalletConnect Community License Agreement, the licensors of this program grant you additional permission to convey the resulting work.

The license covers the code. The Casberi name, app icon and logo are not licensed: a fork must use its own.

Third-party code bundled with the app, and its licences, are listed in [`Casberi/Casberi/Resources/Licenses.md`](Casberi/Casberi/Resources/Licenses.md).

## Contributing

Casberi does not take outside contributions. See [`CONTRIBUTING.md`](CONTRIBUTING.md).
