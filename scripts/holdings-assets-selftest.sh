#!/bin/zsh
# Casberi holdings-assets self-test — Holdings' two lenses (prd §2015, user
# 2026-11-28: "places vs assets"; "i like the small balances folded"; "no
# repeated numbers"):
#
#   Casberi/Casberi/Model/HoldingsAssets.swift   compiled WHOLE and unmodified
#
# Every failure here draws as an ordinary list: a token counted twice still
# reads as a row with dollars beside it, money that is being checked summed
# into an asset still reads as a total, a fold that hides a whole network
# still reads as a tidy page. So the fold, the split under $10, the repeated
# amount and the band's widths are asserted on the demo's own shape, then
# each rule is broken on purpose and the run must notice.
#
# Pure, local, deterministic. Exit non-zero on failure.
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/HoldingsAssets.swift"
[[ -f "$SRC" ]] || { echo "✗ $SRC not found"; exit 1; }

TMP=$(mktemp -d /tmp/holdings-assets-selftest.XXXXXX)
WORK="$TMP/work"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) {
    print("  \(ok ? "✓" : "✗") \(what)")
    if !ok { failures += 1 }
}
typealias E = HoldingsAssets.Entry

// The demo's shape: USDC in six places, ETH in four, one being checked.
let entries: [E] = [
    E(symbol: "ETH", place: "Base", amount: 0.125, usd: 324),
    E(symbol: "USDC", place: "Base", amount: 248, usd: 248),
    E(symbol: "usdc", place: "Ethereum", amount: 201, usd: 201),
    E(symbol: "USDC", place: "Aave", fact: "Base", amount: 150, usd: 150),
    E(symbol: "USDC", place: "Tacit", fact: "Private", amount: 1800, usd: 1800),
    E(symbol: "ETH", place: "Privacy Pools", fact: "Private", amount: 0.527, usd: 1367),
    E(symbol: "ETH", place: "Privacy Pools", fact: "Being checked", amount: 1, usd: 2600, counted: false),
    E(symbol: "AERO", place: "Base", amount: 1.1, usd: 0.55),
    E(symbol: "DEGEN", place: "Base", amount: 64, usd: 0.20),
    E(symbol: "FARM", place: "Tacit", fact: "Tacit farm", usd: 40),
    E(symbol: "FARM", place: "Base", amount: 2, usd: 15),
]
let assets = HoldingsAssets.fold(entries)
check(assets.map(\.symbol) == ["USDC", "ETH", "FARM", "AERO", "DEGEN"], "one row per token, biggest first (\(assets.map(\.symbol)))")
let usdc = assets[0], eth = assets[1]
check(usdc.usd == 2399, "USDC is every place's dollars, 'usdc' and 'USDC' one token (\(usdc.usd))")
check(usdc.amount == 2399, "its amount is every place's amount")
check(usdc.entries.map(\.place) == ["Tacit", "Base", "Ethereum", "Aave"], "its places by worth")
check(eth.usd == 1691, "money being checked is never summed (\(eth.usd))")
check(eth.amount == 0.652, "nor counted in how many you hold (\(eth.amount ?? -1))")
check(eth.entries.count == 3 && eth.entries.last?.counted == false, "but it is listed, last")
check(assets[2].amount == nil, "an entry with no amount leaves the asset with none, never a short one")
check(Set(assets.map(\.id)).count == assets.count, "ids are one per token")

// What folds: rows under $10, two or more, and something left standing.
check(HoldingsAssets.foldIndex([324, 248, 150, 119, 6.2, 0.55]) == 4, "two small rows under four big ones fold at the fifth")
check(HoldingsAssets.foldIndex([324, 248, 6.2]) == nil, "one small row is not folded into one row")
check(HoldingsAssets.foldIndex([6.2, 0.55, 0.2]) == nil, "a place of only small rows is never hidden whole")
check(HoldingsAssets.foldIndex([324, 10, 9.99, 1]) == 2, "$10 stands, $9.99 folds")
check(HoldingsAssets.foldIndex([]) == nil, "nothing folds in nothing")
check(HoldingsAssets.foldIndex(assets.map(\.usd)) == 3, "the small assets fold too")

// The amount that says what the dollars say.
check(HoldingsAssets.repeatsDollars(amount: 248, usd: 248), "USDC 248 beside $248 repeats")
check(HoldingsAssets.repeatsDollars(amount: 248, usd: 248.9), "within half a percent still repeats")
check(!HoldingsAssets.repeatsDollars(amount: 248, usd: 252), "a stable off its peg by 1.6% does not")
check(!HoldingsAssets.repeatsDollars(amount: 0.125, usd: 324), "ETH 0.125 beside $324 does not")
check(!HoldingsAssets.repeatsDollars(amount: 5, usd: 0), "no price, nothing repeated")

// The band: by share, none too thin to press, never wider than its room.
let widths = HoldingsAssets.bandWidths([33000, 1256, 4028], width: 342)
check(abs(widths.reduce(0, +) - (342 - 8)) < 0.001, "the segments fill the width less the gaps (\(widths))")
check(widths.allSatisfy { $0 >= 14 - 0.001 }, "none thinner than its floor")
check(widths[0] > widths[2] && widths[2] > widths[1], "wider for more money")
check(HoldingsAssets.bandWidths([1, 1], width: 100) == [48, 48], "equal money, equal widths")
check(HoldingsAssets.bandWidths([], width: 100).isEmpty, "no segments, no widths")
check(HoldingsAssets.bandWidths([0, 0, 0], width: 100).allSatisfy { abs($0 - 92.0 / 3) < 0.001 }, "nothing priced yet draws even")

// The band's tap on Places.
let all = ["accounts", "public", "private"]
check(HoldingsAssets.solo("public", of: all, shut: []) == ["accounts", "private"], "a tap shows that section alone")
check(HoldingsAssets.solo("public", of: all, shut: ["accounts", "private"]).isEmpty, "a tap on the one standing opens them all")
check(HoldingsAssets.solo("private", of: all, shut: ["accounts", "private"]) == ["accounts", "public"], "a tap on a folded one moves there")

check(HoldingsLens.allCases.first == .places, "Places leads the switch")

if failures > 0 { print("✗ \(failures) failed"); exit(1) }
SWIFT

echo "HoldingsAssets, compiled whole"
if ! swiftc -Onone -o "$TMP/run" "$SRC" "$TMP/main.swift" > "$TMP/build.log" 2>&1; then
  echo "✗ the harness did not compile:"; sed -n '1,30p' "$TMP/build.log"; exit 1
fi
"$TMP/run" || exit 1

echo
echo "mutations — each must be caught"
mutate() {
  local name="$1" from="$2" to="$3"
  rm -rf "$WORK"; mkdir -p "$WORK"
  cp "$SRC" "$WORK/HoldingsAssets.swift"
  if ! MUT_FROM="$from" MUT_TO="$to" python3 - "$WORK/HoldingsAssets.swift" <<'PY'
import os, sys
p = sys.argv[1]; s = open(p).read(); f, t = os.environ["MUT_FROM"], os.environ["MUT_TO"]
if f not in s: sys.exit(2)
open(p, "w").write(s.replace(f, t, 1))
PY
  then echo "  ✗ $name — the mutation did not apply"; exit 1; fi
  if cmp -s "$SRC" "$WORK/HoldingsAssets.swift"; then echo "  ✗ $name — changed nothing"; exit 1; fi
  if ! swiftc -Onone -o "$TMP/mut" "$WORK/HoldingsAssets.swift" "$TMP/main.swift" 2>/dev/null; then
    echo "  ✓ $name (rejected at compile)"; return
  fi
  if "$TMP/mut" > /dev/null 2>&1; then
    echo "  ✗ $name — the harness still passed, so nothing was testing this"; exit 1
  fi
  echo "  ✓ $name"
}

mutate "money being checked summed into the asset" \
  'usd: counted.reduce(0) { $0 + $1.usd },' \
  'usd: all.reduce(0) { $0 + $1.usd },'
mutate "a case-sensitive token (usdc apart from USDC)" \
  'let key = e.symbol.uppercased()' \
  'let key = e.symbol'
mutate "a short amount shown" \
  'amounts.count == counted.count ? amounts.reduce(0, +) : nil' \
  '!amounts.isEmpty ? amounts.reduce(0, +) : nil'
mutate "assets in the order they were read" \
  '        .sorted { $0.usd > $1.usd }' \
  ''
mutate "uncounted money listed first" \
  'a.counted != b.counted ? a.counted : a.usd > b.usd' \
  'a.usd > b.usd'
mutate "one small row folded into one row" \
  'usds.count - at >= 2' \
  'usds.count - at >= 1'
mutate "a place of small rows hidden whole" \
  'guard at >= 1, ' \
  'guard at >= 0, '
mutate "the small line moved to a dollar" \
  'static let smallUnder = 10.0' \
  'static let smallUnder = 1.0'
mutate 'ten dollars itself folded' \
  'usds.firstIndex(where: { $0 < smallUnder })' \
  'usds.firstIndex(where: { $0 <= smallUnder })'
mutate "a depegged stable called the same" \
  'abs(amount - usd) / usd < 0.005' \
  'abs(amount - usd) / usd < 0.05'
mutate "every amount dropped" \
  'return abs(amount - usd) / usd < 0.005' \
  'return true'
mutate "the band's floor gone" \
  'let low = widths.indices.filter { widths[$0] < floor }' \
  'let low = widths.indices.filter { widths[$0] < 0 }'
mutate "the band wider than its room" \
  'let room = max(0, width - gap * Double(n - 1))' \
  'let room = max(0, width)'
mutate "a second tap that opens nothing" \
  'if open == [id] { return [] }' \
  ''
mutate "a tap that folds the one tapped" \
  'return Set(sections.filter { $0 != id })' \
  'return Set(sections.filter { $0 == id })'
mutate "Assets leading the switch" \
  'case places, assets' \
  'case assets, places'

echo "✓ holdings-assets self-test passed"
