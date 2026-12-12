# Security

Casberi holds keys and signs transactions. If you find a way to move someone's money, read their keys, or make the app show one thing and sign another, please tell us privately first.

## Reporting a vulnerability

Use GitHub's private reporting: the **Security** tab of this repository, then **Report a vulnerability**. Please do not open a public issue.

Include what you did, what happened, and the build you saw it on (Settings shows the version).

## Scope

- The iOS and Mac app in `Casberi/`.
- The account's signing path: `Model/YourAccount*.swift`, `Model/Safe*.swift`, `Screens/Move*.swift`.

The contracts the account runs on are Safe's, Rhinestone's and the ERC-4337 EntryPoint, already deployed and audited by their authors. Report a contract bug to them; tell us too if Casberi uses the contract wrongly.

There is no bug bounty.

## Open dependency alerts

The repository's Dependabot alerts are left open on purpose, and none is dismissed. As of 2026-12-11 they are in two places:

- **The bundled JavaScript engines** (`tools/railgun-engine`, `tools/aztec-engine`, `tools/privacy-pools-engine`, `tools/peer-engine`). These packages sit inside the Railgun, Aztec, Privacy Pools and Peer SDKs. Each fix is a major version the SDK was not written for, or there is no fix, so they wait for the SDK to move them. Forcing them would risk breaking the engine that holds private money. When an SDK moves them, the engine is rebuilt and its probe run again before the bundle changes.
- **Helios's Rust build** (`Vendor/HeliosKit/rust`). These have patch-level fixes (openssl, rustls, quinn-proto and others) that are not yet taken: they need a dependency update and a rebuild of `helios.xcframework`.

An alert outside the shipped bundles is dismissed with its reason; nothing above is.
