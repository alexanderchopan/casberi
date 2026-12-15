#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Holdings-where self-test (2026-12-11, compact map 2026-12-15) — Holdings ›
# All's "Where it sits", Private beside Public, each by place:
#
#   Casberi/Casberi/Model/HoldingsWhere.swift   compiled WHOLE and unmodified
#
# The failures, each a picture that lies about where money is:
#
#   • A BLOCK THAT IS NOT ITS SHARE. The lead was held to a column, so $3,392
#     stood barely larger than $848.
#   • TWO BLOCKS FOR ONE PLACE, or a sliver of cents nobody can press.
#   • MONEY LEFT OUT when small places fold into one block.
#   • A BLOCK PAST THE EDGE, over another, or a side not filled.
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
let b = W.blocks([("a", "Aztec", 840), ("t", "Tacit", 1620), ("t", "Tacit", 2940), ("r", "Railgun", 0.4), ("x", "", 9), ("b", "Base", .nan)])
check(b.map(\.id) == ["t", "a"], "one block per place, biggest first, no sliver, no nameless, no NaN")
check(b.first?.usd == 4560, "a place's pieces add")
check(W.blocks([("2", "Base", 5), ("1", "Aztec", 5)]).map(\.name) == ["Aztec", "Base"], "a tie goes by name: the order never flickers")
func blocks(_ usd: [Double]) -> [W.Block] { usd.enumerated().map { W.Block(id: "\($0)", name: "P\($0)", usd: $1) } }
check(!W.shows(private: [], public: blocks([9])), "one block says nothing")
check(W.shows(private: blocks([1]), public: blocks([9])), "two blocks stand")
let w = W.widths(private: 4028, public: 1256, total: 374, gap: 8, floor: 80)
check(abs(w.private + w.public - 366) < 0.001 && abs(w.private / w.public - 4028.0 / 1256) < 0.001, "each side as wide as its share")
let lo = W.widths(private: 1, public: 99, total: 374, gap: 8, floor: 88)
check(lo.private == 88 && lo.public == 278, "a small side keeps its floor")
check(W.widths(private: 0, public: 9, total: 374, gap: 8, floor: 88) == (0, 374), "one side alone takes the band")
func fits(_ usd: [Double], _ width: Double, _ what: String, least: Double = 31.99) {
    let t = W.layout(blocks(usd), width: width, height: 150, gap: 3, minSide: 32)
    check(abs(t.reduce(0) { $0 + $1.usd } - usd.reduce(0, +)) < 0.001, "\(what): every dollar is in a block")
    check(t.allSatisfy { $0.rect.minX >= -0.01 && $0.rect.minY >= -0.01 && $0.rect.maxX <= width + 0.01 && $0.rect.maxY <= 150.01 }, "\(what): inside the band")
    check(t.allSatisfy { min($0.rect.width, $0.rect.height) >= least }, "\(what): every block can be pressed")
    for i in t.indices { for j in t.indices where j > i {
        let o = t[i].rect.intersection(t[j].rect)
        check(o.isNull || o.width * o.height < 0.01, "\(what): no block over another")
    } }
    let area = t.reduce(0) { $0 + $1.rect.width * $1.rect.height }
    check(area > width * 150 * 0.9, "\(what): the side is filled")
}
fits([2133, 1367, 380, 148], 279, "private")
fits([848, 210, 198], 88, "public")
fits([9000, 12, 8, 5, 3], 200, "slivers fold")
fits([500, 1], 88, "one sliver")
fits(Array(repeating: 10, count: 14), 120, "many networks", least: 28)
let area = W.squarify([3392, 848], width: 300, height: 150, gap: 0)
check(abs(area[0].width * area[0].height / (area[1].width * area[1].height) - 4) < 0.001, "four times the money, four times the block")
check(W.layout(blocks([9000, 12, 8, 5, 3]), width: 200, height: 150, gap: 3, minSide: 32).count == 2, "the small ones share one block")
if failures > 0 { print("✗ holdings-where-selftest: \(failures) failure(s)"); exit(1) }
print("✓ holdings-where-selftest: every block is its share, every dollar is in one, every one can be pressed")
SWIFT

swiftc -O -o "$TMP/run" "$RULE" "$TMP/main.swift" 2>"$TMP/build.log" \
  || { cat "$TMP/build.log"; echo "✗ holdings-where-selftest did not compile"; exit 1; }
"$TMP/run"

grep -q 'holdingsWhereRow' Casberi/Casberi/Screens/FeedScreen+WalletPages.swift || { echo "✗ Holdings › All no longer draws Where it sits"; exit 1; }
grep -q 'homePrivatePlaces' Casberi/Casberi/Screens/FeedScreen+HoldingsWhere.swift || { echo "✗ Private's blocks no longer come from Home's own place sums"; exit 1; }
grep -q 'homePublicPlaces()' Casberi/Casberi/Screens/FeedScreen+HoldingsWhere.swift || { echo "✗ Public's blocks no longer come from Home's own networks"; exit 1; }
