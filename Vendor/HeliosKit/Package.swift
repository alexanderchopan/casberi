// swift-tools-version: 6.0

// Helios, embedded: a16z's Ethereum light client (github.com/a16z/helios,
// 0.12.1, commit 77a88ee), so Your account's Ethereum reads are checked against
// the beacon chain before they are used. `scripts/helios-build.sh` builds it
// from that commit with `patches/` applied (upstream fixes #871 and #872, and
// Casberi's: per-session proxies for Tor, four proofs at once with a second node for a
// slow one, no hickory-dns,
// no OpenSSL) and the C interface in `rust/`, as a LIBRARY xcframework
// (`helios.xcframework.zip`), linked and never embedded, like TorKit.
//
// Device and arm64 simulator slices and NO Mac Catalyst slice, so the app
// links `HeliosShim` on iOS only (`platformFilter = ios`), as it does Tor; the
// Mac reads unverified and says so. MIT/Apache-2.0: Helios and its crates.

import PackageDescription

let package = Package(
    name: "HeliosKit",
    platforms: [.iOS(.v18)],
    products: [
        .library(name: "HeliosShim", targets: ["HeliosShim"])
    ],
    targets: [
        .binaryTarget(name: "helios", path: "helios.xcframework.zip"),
        .target(
            name: "HeliosShim",
            dependencies: ["helios"],
            linkerSettings: [
                .linkedFramework("Security"),
                .linkedFramework("SystemConfiguration"),
                .linkedFramework("CoreFoundation"),
                .linkedLibrary("iconv"),
                .linkedLibrary("c++"),
            ]),
    ]
)
