#!/bin/zsh
# Known-risks self-test (user, 2026-12-09) — Risks' "What you rely on":
#
#   Casberi/Casberi/Model/KnownRisks.swift   compiled WHOLE and unmodified
#
# What would make it lie or nag, each silent on screen:
#
#   • TACIT ON THE CURVE. Its chain proves on Pasta; only its Ethereum pool is BN254.
#   • A PLACE WITH NOTHING IN IT NAMED for the curve; one still reading left out.
#   • PASSPORT WITHOUT AZTEC, 0XBOW WITHOUT PRIVACY POOLS.
#   • COUNTED ONCE SEEN, or two risks sharing one seen-id.
#
# And the wiring: Risks draws it and every Risks count adds it.
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/KnownRisks.swift"
[[ -f "$SRC" ]] || { echo "✗ $SRC not found"; exit 1; }
TMP=$(mktemp -d /tmp/known-risks-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias K = KnownRisks
let all = [K.Place(id: "pools", name: "Privacy Pools", usd: 1367), K.Place(id: "railgun", name: "Railgun", usd: 0),
           K.Place(id: "aztec", name: "Aztec", usd: nil), K.Place(id: "tacit", name: "Tacit", usd: 50)]
check(K.curvePlaces(all) == ["Privacy Pools", "Aztec"], "curve: held and still-reading named, empty and Tacit not: \(K.curvePlaces(all))")
check(K.risks(all).map(\.kind) == [.curve, .passport, .asp], "all three apply: \(K.risks(all).map(\.kind))")
check(K.risks([K.Place(id: "tacit", name: "Tacit", usd: 900)]).isEmpty, "Tacit alone: nothing")
check(K.risks([]).isEmpty, "no places: nothing")
let empty = [K.Place(id: "aztec", name: "Aztec", usd: 0), K.Place(id: "pools", name: "Privacy Pools", usd: 0)]
check(K.risks(empty).map(\.kind) == [.passport, .asp], "empty places: no curve, Passport and 0xBow still")
check(!K.risks([K.Place(id: "railgun", name: "Railgun", usd: 5)]).contains { $0.kind != .curve }, "Railgun alone: the curve only")
check(K.risks([], hasAccount: true).map(\.kind) == [.unproven], "an account alone: unproven balances")
check(K.risks(all, hasAccount: true).map(\.kind) == [.curve, .unproven, .passport, .asp], "order: curve, unproven, Passport, 0xBow")
check(K.Kind.unproven.page == nil, "unproven opens Nodes, not a page")
let r = K.risks(all)
check(K.unseen(r) { _ in false } == 3, "none seen: 3")
check(K.unseen(r) { $0 == K.Kind.curve.id } == 2, "curve seen: 2")
check(K.unseen(r) { _ in true } == 0, "all seen: 0")
check(Set(K.Kind.allCases.map(\.id)).count == K.Kind.allCases.count, "every risk has its own id")
check(K.Kind.curve.id == UUID(uuidString: "B2540000-2026-1206-0000-000000000254")!, "the curve keeps its shipped id")
check(K.Kind.curve.page?.host == "blog.ethereum.org", "the curve opens the Foundation's post")
if failures > 0 { print("✗ known-risks-selftest: \(failures) failure(s)"); exit(1) }
print("✓ known-risks-selftest: each risk shown where it touches you, counted until seen")
SWIFT

swiftc -O -o "$TMP/run" "$SRC" "$TMP/main.swift" 2>"$TMP/build.log" \
  || { cat "$TMP/build.log"; echo "✗ known-risks-selftest did not compile"; exit 1; }
"$TMP/run"

grep -q 'walletKnownRisksSection' Casberi/Casberi/Screens/FeedScreen+WalletPages.swift || { echo "✗ Risks no longer draws What you rely on"; exit 1; }
n=$(grep -c '+ knownRisksUnseen' Casberi/Casberi/Screens/FeedScreen+WalletPages.swift Casberi/Casberi/Screens/FeedScreen+HomeHead.swift | awk -F: '{s+=$2} END {print s}')
[[ "$n" -ge 3 ]] || { echo "✗ a Risks count no longer adds the known risks ($n of 3)"; exit 1; }
