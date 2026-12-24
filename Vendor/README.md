# Vendored dependencies

What the app links that is not fetched by Swift Package Manager, where each comes from, and how to check it.

| Folder | What it is | Source | In git |
| --- | --- | --- | --- |
| `swift-secp256k1/` | The `P256K` Swift module and the `libsecp256k1` C library. | `21-DOT-DEV/swift-secp256k1` 0.21.1, revision `8c62aba8`, cut down to the two targets the app links. One patched line, marked `CASBERI PATCH` in `Sources/P256K/UInt256.swift`. MIT. | Yes, as source. |
| `TorKit/` | Tor, embedded: tor 0.4.9.14, libevent 2.1.13, OpenSSL 3.6.5. iOS only; there is no Mac Catalyst slice. | `iCepa/Tor.framework` release `v409.14.1`, repackaged as a static library. | Yes, as `tor.xcframework.zip`. |
| `HeliosKit/` | Helios 0.12.1, a16z's Ethereum light client, behind a small C interface (`rust/src/lib.rs`): chain verification for Your account. iOS only; there is no Mac Catalyst slice. | `a16z/helios` at `77a88ee2`, with two upstream consensus fixes (#871, #872) and Casberi's two patches (proxies; four proofs at once with a second node) in `HeliosKit/patches/`, built by `scripts/helios-build.sh`. MIT/Apache-2.0. | Yes, as `helios.xcframework.zip`, with the wrapper's source and `Cargo.lock`. |
| `TDLib/` | Telegram's client library. | Built from Telegram's source at commit `4c6377aa` by `scripts/tdlib.sh`. | No. Built into a local cache and linked here. |

The Aztec prover is also fetched rather than committed: `scripts/aztec-engine.sh` downloads Aztec's official v6.0.0 static libraries from the `AztecProtocol/aztec-packages` release into `Casberi/vendor/aztec/`.

## Checking the Tor binary

`TorKit/tor.xcframework.zip` is one of two binaries committed here (the other is Helios, below). `scripts/tor-repackage.sh` rebuilds it from the upstream release:

1. Downloads `tor-nolzma.xcframework.zip` for the pinned tag.
2. Refuses it unless its SHA-256 is `138f75d43757e1eac748b3ba7f9939e74a02fadab06a2408e8613a4547b5bfc2`.
3. Lifts the static archives out of the device and arm64 simulator slices, strips debug and local symbols, and wraps them as a library xcframework.

```sh
scripts/tor-repackage.sh
```

The committed zip's SHA-256 is `138f75d43757e1eac748b3ba7f9939e74a02fadab06a2408e8613a4547b5bfc2`. A rebuild is not guaranteed to match it byte for byte, because zip records file times; compare the two `libtor.a` archives inside instead.

Only tor's C embedding API is used (`feature/api/tor_api.h`), restated in `TorKit/Sources/TorShim/`.

## Checking the Helios binary

`HeliosKit/helios.xcframework.zip` is built from source by `scripts/helios-build.sh`: it checks out Helios at the pinned commit, applies `HeliosKit/patches/*.patch` in order, builds `HeliosKit/rust` with the committed `Cargo.lock` (`--locked`) and Rust 1.94.0 for the device and the arm64 simulator, and wraps both as a library xcframework. It is not stripped: `strip` breaks aws-lc's assembly objects and the app's link fails.

```sh
scripts/helios-build.sh
```

The committed zip's SHA-256 is `138f75d43757e1eac748b3ba7f9939e74a02fadab06a2408e8613a4547b5bfc2`. A rebuild is not guaranteed to match it byte for byte (zip records file times, and the Rust build embeds paths); compare what the library exports instead.
