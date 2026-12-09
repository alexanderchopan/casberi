#!/bin/zsh
# Curve-warning self-test (user, 2026-12-09) — Risks names the private
# places whose proofs are on BN254, which the Ethereum Foundation calls
# unsafe (2026-12-06):
#
#   Casberi/Casberi/Model/CurveWarning.swift   compiled WHOLE and unmodified
#
# What would make it lie or nag, each silent on screen:
#
#   • TACIT NAMED. Its chain proves on Pasta; only its Ethereum pool is BN254.
#   • A PLACE WITH NOTHING IN IT NAMED. It is about money you hold.
#   • A PLACE STILL READING LEFT OUT. Unknown is not nothing.
#   • COUNTED ONCE SEEN, or counted with no place to name.
#
# And the wiring: Risks draws it and every Risks count adds it.
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/CurveWarning.swift"
[[ -f "$SRC" ]] || { echo "✗ $SRC not found"; exit 1; }
TMP=$(mktemp -d /tmp/curve-warning-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias C = CurveWarning
let held: [(id: String, name: String, usd: Double?)] = [
    ("pools", "Privacy Pools", 1367), ("railgun", "Railgun", 0), ("aztec", "Aztec", nil), ("tacit", "Tacit", 50),
]
check(C.places(held) == ["Privacy Pools", "Aztec"], "held and still-reading places named, empty and Tacit not: \(C.places(held))")
check(C.places([("tacit", "Tacit", 900)]).isEmpty, "Tacit alone is never named")
check(C.places([]).isEmpty, "no places, no row")
check(C.unseen(places: ["Aztec"], seen: false) == 1, "new: counted once")
check(C.unseen(places: ["Aztec"], seen: true) == 0, "seen: not counted")
check(C.unseen(places: [], seen: false) == 0, "nothing held: not counted")
check(C.post.host == "blog.ethereum.org", "the post is the Foundation's")
if failures > 0 { print("✗ curve-warning-selftest: \(failures) failure(s)"); exit(1) }
print("✓ curve-warning-selftest: the three BN254 places you hold, counted until seen")
SWIFT

swiftc -O -o "$TMP/run" "$SRC" "$TMP/main.swift" 2>"$TMP/build.log" \
  || { cat "$TMP/build.log"; echo "✗ curve-warning-selftest did not compile"; exit 1; }
"$TMP/run"

grep -q 'walletCurveWarningSection' Casberi/Casberi/Screens/FeedScreen+WalletPages.swift || { echo "✗ Risks no longer draws the curve warning"; exit 1; }
n=$(grep -c '+ curveWarningUnseen' Casberi/Casberi/Screens/FeedScreen+WalletPages.swift Casberi/Casberi/Screens/FeedScreen+HomeHead.swift | awk -F: '{s+=$2} END {print s}')
[[ "$n" -ge 3 ]] || { echo "✗ a Risks count no longer adds the curve warning ($n of 3)"; exit 1; }
