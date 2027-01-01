#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Known-risks self-test (user, 2026-12-09) — Risks' "What you rely on":
#
#   Casberi/Casberi/Model/KnownRisks.swift   compiled WHOLE and unmodified
#
# What would make it lie or nag, each silent on screen:
#
#   • TACIT ON THE CURVE. Its chain proves on Pasta; only its Ethereum pool is BN254.
#   • A PLACE WITH NOTHING IN IT NAMED for the curve; one still reading left out.
#   • PASSPORT OR SHIELD WITHOUT AZTEC, TACIT'S SERVERS WITHOUT TACIT.
#   • A NON-RISK BACK IN RISKS: 0xBow's approval is a feature, its relayer has a
#     way around it, Base/Robinhood balances are a fact on Nodes (owner, 2026-12-10).
#   • AN OPERATOR COUNTED WITH NO ACCOUNT over a place holding nothing ("Risks 3"
#     on a wallet with no account, 2026-12-10).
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
check(K.risks(all, hasAccount: true).map(\.kind) == [.curve, .passport, .shield, .tacitServers], "all apply: \(K.risks(all, hasAccount: true).map(\.kind))")
check(K.risks(all).map(\.kind) == [.curve, .tacitServers], "no account: only places showing money, Aztec's unread figure not: \(K.risks(all).map(\.kind))")
check(K.risks([K.Place(id: "tacit", name: "Tacit", usd: nil)]).isEmpty, "no account: a Tacit place with only a status line is no risk")
check(K.risks([K.Place(id: "tacit", name: "Tacit", usd: 900)]).map(\.kind) == [.tacitServers], "Tacit alone: its servers, never the curve")
check(K.risks([]).isEmpty, "no places: nothing")
let empty = [K.Place(id: "aztec", name: "Aztec", usd: 0), K.Place(id: "pools", name: "Privacy Pools", usd: 0)]
check(K.risks(empty, hasAccount: true).map(\.kind) == [.passport, .shield], "empty places with an account: no curve, Aztec's operators still")
check(K.risks([K.Place(id: "pools", name: "Privacy Pools", usd: 900)], hasAccount: true).map(\.kind) == [.curve], "Privacy Pools: the curve only, 0xBow is a feature")
check(K.risks(empty).isEmpty, "empty places, no account: nothing relied on (owner, 2026-12-10: \"Risks 3\" with no account)")
check(K.risks([K.Place(id: "pools", name: "Privacy Pools", usd: 0), K.Place(id: "railgun", name: "Railgun", usd: 0)]).isEmpty, "a new install's $0 Privacy Pools and Railgun, no account: no risk")
check(!K.risks([K.Place(id: "railgun", name: "Railgun", usd: 5)]).contains { $0.kind != .curve }, "Railgun alone: the curve only")
check(K.risks([], hasAccount: true).isEmpty, "an account alone: nothing (its balances' source is said on Nodes)")
check(K.risks(all, hasAccount: true).map(\.kind) == [.curve, .passport, .shield, .tacitServers], "order: curve, Passport, Shield, Tacit")
let r = K.risks(all, hasAccount: true)
check(K.unseen(r) { _ in false } == 4, "none seen: 4")
check(K.unseen(r) { $0 == K.Kind.curve.id } == 3, "curve seen: 3")
check(K.unseen(r) { _ in true } == 0, "all seen: 0")
check(K.risks([K.Place(id: "railgun", name: "Railgun", usd: 5), K.Place(id: "tacit", name: "Tacit", usd: 5)]).map(\.kind) == [.curve, .tacitServers], "Railgun and Tacit: the curve names Railgun only, Tacit its servers")
check(Set(K.Kind.allCases.map(\.id)).count == K.Kind.allCases.count, "every risk has its own id")
check(K.Kind.curve.id == UUID(uuidString: "B2540000-2026-1206-0000-000000000254")!, "the curve keeps its shipped id")
check(K.Kind.curve.page.host == "blog.ethereum.org", "the curve opens the Foundation's post")
if failures > 0 { print("✗ known-risks-selftest: \(failures) failure(s)"); exit(1) }
print("✓ known-risks-selftest: each risk shown where it touches you, counted until seen")
SWIFT

swiftc -O -o "$TMP/run" "$SRC" "$TMP/main.swift" 2>"$TMP/build.log" \
  || { cat "$TMP/build.log"; echo "✗ known-risks-selftest did not compile"; exit 1; }
"$TMP/run"

grep -q 'walletKnownRisksSection' Casberi/Casberi/Screens/FeedScreen+WalletPages.swift || { echo "✗ Risks no longer draws What you rely on"; exit 1; }
n=$(grep -c '+ knownRisksUnseen' Casberi/Casberi/Screens/FeedScreen+WalletPages.swift Casberi/Casberi/Screens/FeedScreen+HomeHead.swift | awk -F: '{s+=$2} END {print s}')
# Two places count them: the older cards, and the one number Home's row, the
# door and the page all read (`risksUnseen`).
[[ "$n" -ge 2 ]] || { echo "✗ a count of risks no longer adds the known risks ($n of 2)"; exit 1; }
