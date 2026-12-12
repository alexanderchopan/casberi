# Casberi

[![Static checks](https://github.com/alexanderchopan/casberi/actions/workflows/static-checks.yml/badge.svg?branch=main)](https://github.com/alexanderchopan/casberi/actions/workflows/static-checks.yml)
[![App build](https://github.com/alexanderchopan/casberi/actions/workflows/app-build.yml/badge.svg?branch=main)](https://github.com/alexanderchopan/casberi/actions/workflows/app-build.yml)
[![Logic self-tests](https://github.com/alexanderchopan/casberi/actions/workflows/logic-selftests.yml/badge.svg?branch=main)](https://github.com/alexanderchopan/casberi/actions/workflows/logic-selftests.yml)
[![Engine reproducibility](https://github.com/alexanderchopan/casberi/actions/workflows/engine-reproducibility.yml/badge.svg?branch=main)](https://github.com/alexanderchopan/casberi/actions/workflows/engine-reproducibility.yml)

**Keep it moving, privately.**

Your life is scattered across a hundred apps and wallets. Casberi is a wallet that keeps you posted and private: your money and what is new in the apps you use, on one Home, on your phone, with no server of its own.

**[Get it on the App Store](https://apps.apple.com/us/app/casberi/id6788637831)** · iPhone and iPad · [casberi.app](https://casberi.app)

<p>
  <img src="docs/images/01-posted-private.jpg" alt="Home: your balance, private, public and linked, and what needs you" width="200">
  <img src="docs/images/02-balances.jpg" alt="Holdings: all your balances, onchain and offchain" width="200">
  <img src="docs/images/03-every-app.jpg" alt="Every app in one place" width="200">
  <img src="docs/images/05-send-private.jpg" alt="Send from private balances" width="200">
</p>

## What it is

- **One wallet.** Onchain and offchain balances and activity on one Home. Link exchanges (Coinbase, Kraken, Binance, Gemini), cards (MetaMask Card, ether.fi, Plasma One, Apple Card), banks through SimpleFIN, and Wise.
- **100+ apps.** What is new and what needs you, by category: Build (GitHub, Vercel, Linear, Cloudflare), Agents (Claude Code, ChatGPT), Social (Telegram, X, Gmail), Media (YouTube, RSS), Life (Calendar, Reminders, Photos).
- **Public account.** A Safe on Base, Ethereum and Robinhood. No seed phrase: multisig, a co-signer, rotating passkeys, keys you can export.
- **Private balances.** Privacy Pools, Railgun, Aztec and Tacit. Send, receive, swap and earn privately.
- **Move.** One button: Buy, Send, Swap and Earn, with Receive on a hold. Each works from your public account or your private balances.
  - **Buy** tokens, or gift cards through Bitrefill.
  - **Send** publicly, or privately from Privacy Pools, Railgun, Aztec or Tacit, to an address, an ENS name, a contact or a zk.money tag. Send to several at once in one batch, or cash out to Venmo, Cash App, Revolut, Zelle and PayPal.
  - **Swap** publicly on Uniswap and Aerodrome, across networks with Across, as limit orders on CoW, in a batch, or sweeping small tokens. Swap privately inside Railgun and through Tacit.
  - **Earn** publicly on Aave and Olla, privately on Tacit.
  - **Receive** at a private or a public address.
  - **Round-ups** on every move, saved into your private balance.
- **Private reads.** Every read that names your wallet goes through Tor. No sign-up, no analytics, no server.
- **Checked on your phone.** Balances proven by Helios and Kohaku, and every signature in plain words before Face ID.
- **Risks.** Permissions to revoke, a privacy check on your addresses, independent ratings.

**Not audited yet.** Casberi's own code has no independent audit and no bug bounty; the account's contracts are Safe's, Rhinestone's and the ERC-4337 EntryPoint, audited by their authors. Start with small amounts. To report a vulnerability, see [`SECURITY.md`](SECURITY.md).

## Repository map

| Path | What it holds |
| --- | --- |
| `Casberi/` | The Xcode project and all app source. |
| `Casberi/Casberi/` | The app: `Model/` (logic, bridges, wallet), `Screens/`, `Shell/`, `Design/`, `GenUI/`, `Resources/`. |
| `Casberi/Shared/` | Source compiled into both the app and its extensions (the data model, the shared store). |
| `Casberi/ShareExtension/`, `CasberiWidgets/`, `NotificationContent/` | The extensions. |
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

Requires Xcode 27 and macOS with an iPhone simulator. Two dependencies are fetched rather than committed:

```sh
scripts/tdlib.sh
```

```sh
scripts/aztec-engine.sh
```

Then build:

```sh
scripts/xcb.sh -project Casberi/Casberi.xcodeproj -scheme Casberi -destination "id=$(scripts/sim-device.py)" build
```

Run every check (build, Mac Catalyst, audits, self-tests, simulator sweep):

```sh
scripts/verify.sh
```

The static audits and logic self-tests need no simulator and run on their own; each accepts `--self-test`.

## How the project is run

One developer, commits straight to `main`. Each shipped build is recorded in [`docs/builds.md`](docs/builds.md) with the commit it was archived from, and a build made from a clean tree is tagged `build-<n>`. Product and design decisions live in [`docs/product.md`](docs/product.md) and [`docs/design-system.md`](docs/design-system.md), changed in the same commit as the code; the older numbered rulings in `docs/prd.md` (cited in code as `prd §N`) are frozen. `.claude/CLAUDE.md` is the working rule sheet for AI coding sessions; it imports `docs/hooks/index.md`, the index of the DEBUG launch hooks. Unfamiliar words are in [`docs/glossary.md`](docs/glossary.md).

## License

Copyright (C) 2026 Alexander Chopan.

Casberi is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version. See `LICENSE`.

**Additional permission under GNU GPL version 3 section 7.** If you modify this program, or any covered work, by linking or combining it with Reown's `reown-swift` SDK (or a modified version of that library), containing parts covered by the terms of the WalletConnect Community License Agreement, the licensors of this program grant you additional permission to convey the resulting work.

The license covers the code. The Casberi name, app icon and logo are not licensed: a fork must use its own.

Third-party code bundled with the app, and its licences, are listed in [`Casberi/Casberi/Resources/Licenses.md`](Casberi/Casberi/Resources/Licenses.md).

## Contributing

Casberi does not take outside contributions. See [`CONTRIBUTING.md`](CONTRIBUTING.md).
