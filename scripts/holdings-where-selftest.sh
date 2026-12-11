#!/bin/zsh
# Holdings-where self-test (2026-12-11) — Holdings › All's "Where it sits",
# your own money's private and public sides by network:
#
#   Casberi/Casberi/Model/HoldingsWhere.swift   compiled WHOLE and unmodified
#
# The failures, each a picture that lies about where money is:
#
#   • TWO BLOCKS FOR ONE NETWORK. Privacy Pools and Railgun are both Ethereum.
#   • A SLIVER. Cents drawn as a block nobody can read or press.
#   • TACIT COUNTED TWICE. Its networks plus its rest must be its one line.
#   • A BLOCK WITH NO ROOM FOR ITS NAME, or the sides not filling their height.
#
# And the wiring: All draws it, from Home's own place sums.
set -euo pipefail
cd "$(dirname "$0")/.."

RULE="Casberi/Casberi/Model/HoldingsWhere.swift"
[[ -f "$RULE" ]] || { echo "✗ $RULE not found"; exit 1; }
TMP=$(mktemp -d /tmp/holdings-where-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias W = HoldingsWhere
let b = W.blocks([("Ethereum", 1620), ("Aztec", 840), ("Ethereum", 2940), ("Tacit", 0.4), ("", 9), ("Base", .nan)])
check(b.map(\.name) == ["Ethereum", "Aztec"], "one block per network, biggest first, no sliver, no nameless, no NaN")
check(b.first?.usd == 4560, "a network's pieces add")
check(W.blocks([("Base", 5), ("Aztec", 5)]).map(\.name) == ["Aztec", "Base"], "a tie goes by name: the order never flickers")
let t = W.tacit(perNetwork: [("Ethereum", 300), ("Robinhood", 30), ("Base", nil)], counted: 500)
check(t.map(\.name) == ["Ethereum", "Robinhood", "Tacit"], "Tacit's ETH by network, the rest as Tacit")
check(abs(t.reduce(0) { $0 + $1.usd } - 500) < 0.001, "Tacit adds up to its one line")
check(W.tacit(perNetwork: [("Ethereum", 300)], counted: nil).isEmpty, "nothing while Tacit counts nothing")
let over = W.tacit(perNetwork: [("Ethereum", 300), ("Robinhood", 400)], counted: 500)
check(over.reduce(0) { $0 + $1.usd } <= 500.001, "never more than Tacit counts")
check(!W.shows(private: [], public: [W.Block(name: "Base", usd: 9)]), "one block says nothing")
check(W.shows(private: [W.Block(name: "Aztec", usd: 1)], public: [W.Block(name: "Base", usd: 9)]), "two blocks stand")
let h = W.heights(private: 1, public: 99, total: 380, floor: 96, single: 220)
check(h.private == 96 && h.public == 284, "a small side keeps its floor, and the two fill the budget")
let h2 = W.heights(private: 5710, public: 9870, total: 380, floor: 96, single: 220)
check(abs(h2.private + h2.public - 380) < 0.001 && h2.private > 96, "by share otherwise")
check(W.heights(private: 0, public: 9, total: 380, floor: 96, single: 220) == (0, 220), "one side alone")
check(W.percent(5710, of: 15580) == 37 && W.percent(1, of: 0) == 0, "percent, and none of nothing")
let r = W.layout([3392, 380, 150, 106], width: 358, height: 200, gap: 3, row: 30)
check(r.count == 4, "a rect per block")
check(r[0].width <= 355 * W.leadMax + 0.01 && r[0].height == 200, "the lead keeps its column, never the whole side")
check(r.dropFirst().allSatisfy { $0.height >= 29.99 && $0.width >= 100 }, "every other block has a line for its words")
check(abs((r.last!.maxY) - 200) < 0.01, "the column fills the side")
check(r[1].height >= r[2].height && r[2].height >= r[3].height, "bigger stays taller")
let two = W.layout([60, 40], width: 300, height: 100, gap: 3, row: 30)
check(abs(two[0].width - 297 * 0.6) < 0.01 && two[1].height == 100, "two blocks side by side by share")
let even = W.layout([1, 1, 1], width: 300, height: 100, gap: 3, row: 30)
check(abs(even[0].width - 297 * W.leadMin) < 0.01, "a small lead still gets its floor")
check(W.minHeight(count: 4, row: 30, gap: 3) == 96, "a side tall enough for three rows")
if failures > 0 { print("✗ holdings-where-selftest: \(failures) failure(s)"); exit(1) }
print("✓ holdings-where-selftest: one block per network, Tacit adds up, every block carries its name")
SWIFT

swiftc -O -o "$TMP/run" "$RULE" "$TMP/main.swift" 2>"$TMP/build.log" \
  || { cat "$TMP/build.log"; echo "✗ holdings-where-selftest did not compile"; exit 1; }
"$TMP/run"

grep -q 'holdingsWhereRow' Casberi/Casberi/Screens/FeedScreen+WalletPages.swift || { echo "✗ Holdings › All no longer draws Where it sits"; exit 1; }
grep -q 'homePrivatePlaces' Casberi/Casberi/Screens/FeedScreen+HoldingsWhere.swift || { echo "✗ Private's blocks no longer come from Home's own place sums"; exit 1; }
grep -q 'homePublicPlaces()' Casberi/Casberi/Screens/FeedScreen+HoldingsWhere.swift || { echo "✗ Public's blocks no longer come from Home's own networks"; exit 1; }
