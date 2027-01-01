#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Casberi holdings-assets self-test — Holdings' one list (user
# 2026-12-03: "i really like the one list"; and: "i like the small balances
# folded"):
#
#   Casberi/Casberi/Model/HoldingsAssets.swift   compiled WHOLE and unmodified
#
# Every failure here draws as an ordinary list: a token counted twice still
# reads as a row with dollars beside it, money that is being checked summed
# into an asset still reads as a total, a fold that hides a whole network
# still reads as a tidy page. So the fold, the split under $10 and where a
# token is are asserted on the demo's own shape, then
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
check(usdc.places == "Tacit, Base +2", "where it is: two places by worth, then how many more (\(usdc.places))")
check(usdc.entries.map(\.place) == ["Tacit", "Base", "Ethereum", "Aave"], "its places by worth")
check(eth.usd == 1691, "money being checked is never summed (\(eth.usd))")
check(eth.places == "Privacy Pools, Base", "nor named twice where it already is (\(eth.places))")
let split = HoldingsAssets.fold([E(symbol: "USDC", place: "Ethereum", usd: 100), E(symbol: "USDC", place: "Base", usd: 60), E(symbol: "USDC", place: "Base", fact: "5.1% on Aave", usd: 60)])
check(split[0].places == "Base, Ethereum", "a place is named by everything there (\(split[0].places))")
let waiting = HoldingsAssets.fold([E(symbol: "ETH", place: "Privacy Pools", fact: "Being checked", usd: 2600, counted: false),
                                   E(symbol: "USDC", place: "Base", usd: 40), E(symbol: "DAI", place: "Base", usd: 5), E(symbol: "X", place: "Base", usd: 1)])
check(waiting.first?.symbol == "ETH" && waiting.first?.usd == 0 && waiting.first?.places == "Privacy Pools", "money only being checked leads by what it will be, summing nothing")
check(HoldingsAssets.foldIndex(waiting.map(\.worth)) == 2, "and is never folded among small change")
check(eth.entries.count == 3 && eth.entries.last?.counted == false, "but it is listed, last")
let alerted = HoldingsAssets.fold([E(symbol: "ETH", place: "Base", fact: "1.5% on Aave", usd: 50), E(symbol: "ETH", place: "Ethereum", fact: "Doesn't match Ethereum", usd: 9, warns: true)])
check(alerted[0].alert == "Doesn't match Ethereum", "a place's warning is its closed row's line")
check(eth.alert == nil, "and a state nobody waits on you for is not a warning")
check(assets[2].amount == nil, "an entry with no amount leaves the asset with none, never a short one")
check(Set(assets.map(\.id)).count == assets.count, "ids are one per token")

// What folds: rows under $10, two or more, and something left standing.
check(HoldingsAssets.foldIndex([324, 248, 150, 119, 6.2, 0.55]) == 4, "two small rows under four big ones fold at the fifth")
check(HoldingsAssets.foldIndex([324, 248, 6.2]) == nil, "one small row is not folded into one row")
check(HoldingsAssets.foldIndex([6.2, 0.55, 0.2]) == nil, "a place of only small rows is never hidden whole")
check(HoldingsAssets.foldIndex([324, 10, 9.99, 1]) == 2, "$10 stands, $9.99 folds")

// Home's card, shut: four rows (2026-12-19, so Home's bubbles fit), and a
// door only where something waits behind it.
func shut(_ n: Int, _ linked: Bool, _ extras: Bool) -> [Int] { let s = HoldingsAssets.shut(n, linked: linked, extras: extras); return [s.shown, s.lines] }
check(shut(10, true, true) == [2, 4], "two tokens, N more, Linked")
let some = HoldingsAssets.counted([("DAI", 3.6), ("TAC", nil), ("TAC", nil)])
check(some.usd == 3.6 && some.unpriced == ["TAC"], "the priced tokens count and the other is named once")
let none = HoldingsAssets.counted([("TAC", nil)])
check(none.usd == nil && none.unpriced == ["TAC"], "nothing priced is no figure, never $0")
let all = HoldingsAssets.counted([("DAI", 3.0), ("ETH", 1.0)])
check(all.usd == 4 && all.unpriced.isEmpty, "every token priced is their sum")
check(HoldingsAssets.counted([]).usd == 0, "an empty place is $0")
check(shut(10, false, true) == [3, 4], "a third token where nothing is linked")
check(shut(3, true, false) == [3, 4], "a list that fits draws whole, with no door to one row")
check(shut(4, false, false) == [4, 4], "and four tokens alone are four rows")
check(shut(3, true, true) == [2, 4], "unless something else waits behind it")
check(shut(1, false, true) == [1, 2], "one token and a door to the rest")
check(HoldingsAssets.empties([]) == ["ETH", "USDC", "USDT"], "nothing held stands three empty cards")
check(HoldingsAssets.empties(["usdc"]) == ["ETH", "USDT"], "one held stands two empty ones behind it, never its own twin")
check(HoldingsAssets.empties(["AZTEC", "TAC"]) == ["ETH"], "two held stand one")
check(HoldingsAssets.empties(["ETH", "USDC", "TAC"]).isEmpty, "three are enough")
check(HoldingsAssets.placePitch(4, lines: 5, line: 37, tallest: 52) == 46.25, "four places fill five rows' height")
check(HoldingsAssets.placePitch(2, lines: 5, line: 37, tallest: 52) == 52, "two stop at the tallest")
check(HoldingsAssets.placePitch(7, lines: 5, line: 37, tallest: 52) == 37, "seven never squeeze")
check(HoldingsAssets.foldIndex([]) == nil, "nothing folds in nothing")
check(HoldingsAssets.foldIndex(assets.map(\.usd)) == 3, "the small assets fold too")

check(HoldingsLens.allCases.map(\.rawValue) == ["all", "private", "public"], "All leads the switch, then Private, Public")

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
  'amounts.count == entries.count ? amounts.reduce(0, +) : nil' \
  '!amounts.isEmpty ? amounts.reduce(0, +) : nil'
mutate "assets in the order they were read" \
  '        .sorted { $0.worth > $1.worth }' \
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
mutate "a token's places in the order they were read" \
  'x == y ? a.offset < b.offset : x > y' \
  'a.offset < b.offset'
mutate "a place named twice" \
  'if by[e.place] == nil { order.append(e.place) }' \
  'order.append(e.place)'
mutate "money being checked sorted as nothing" \
  'usd > 0 ? usd : entries.reduce(0) { $0 + $1.usd }' \
  'usd'
mutate "any fact said as a warning" \
  '$0.warns && $0.fact != nil' \
  '$0.fact != nil'
mutate "Linked pushes the card a row taller" \
  'shutRows - (linked ? 1 : 0)' \
  'shutRows'
mutate "a door to nothing" \
  'let door = extras || count > room' \
  'let door = true'
mutate "what waits behind the list has no door" \
  'let door = extras || count > room' \
  'let door = count > room'
mutate "a long list of places squeezed" \
  'min(tallest, max(line, ' \
  'min(tallest, max(0, '
mutate "Private leading the switch" \
  'case all, privately = "private"' \
  'case privately = "private", all'
mutate "one unpriced token takes its place out of the balance" \
  'unpriced.isEmpty || usd >= 0.01 ? usd : nil' \
  'unpriced.isEmpty ? usd : nil'
mutate "a place with nothing priced said as nothing held" \
  'unpriced.isEmpty || usd >= 0.01 ? usd : nil' \
  'usd'
mutate "a token left out and not named" \
  '{ unpriced.append(h.symbol) }' \
  '{ }'

# Home's private places count what the cards count, and name the rest; TAC in
# Railgun is priced by its contract.
HEAD="Casberi/Casberi/Screens/FeedScreen+HomeHead.swift"
RAIL="Casberi/Casberi/Model/RailgunHoldings.swift"
summed() {  # <head> <railgun>
  [[ $(grep -c 'HoldingsAssets.counted(' "$1") -eq 3 ]] \
    && [[ $(grep -cE 'unpriced: (pools|railgun|aztec)USD.unpriced' "$1") -eq 3 ]] \
    && grep -qF 'place.usd == nil ? [place.name] : place.unpriced.map' "$1" \
    && grep -qF 'homePrivatePlaces.allSatisfy({ $0.usd != nil && $0.unpriced.isEmpty })' "$1" \
    && grep -qF 'prices[h.id] ?? prices[h.symbol.uppercased()]' "$2" \
    && grep -qF 'upper[Self.tac] = tac ?? prices[Self.tac]' "$2"
}
summed "$HEAD" "$RAIL" || { echo "✗ a private place's cards come to more than the balance counts, or TAC in Railgun has no price"; exit 1; }
for cut in 'let railgunUSD = ' 'unpriced: aztecUSD' 'place.unpriced.map' '$0.unpriced.isEmpty' 'prices[h.id]' 'upper[Self.tac]'; do
  grep -vF -- "$cut" "$HEAD" > "$TMP/head"; grep -vF -- "$cut" "$RAIL" > "$TMP/rail"
  summed "$TMP/head" "$TMP/rail" && { echo "✗ losing '$cut' was not caught"; exit 1; }
done

# A last-known reading keeps each token's network, and Public's figure counts
# what its list shows: with neither, tokens on Base stood under "Other", $14
# over $365. A network's total on Move is its own tokens' sum: Ethereum said
# $2 over $351. Make private's leaves out what is lent, which it cannot take.
placed() {  # <ingest> <store> <head> <move>
  grep -q 'keepPlaces(g.partsBySymbol, forAddress: watched\[i\].address)' "$1" \
    && grep -q 'partsBySymbol: WalletStore.shared.places(forAddress: entry.address)' "$1" \
    && grep -q 'removeObject(forKey: Self.placesKey(old.address))' "$2" \
    && grep -q 'homePublicPlaces().reduce(0) { $0 + ($1.usd ?? 0) } + homeUnplacedUSD' "$3" \
    && grep -q 'Self.publicLentFigures = Dictionary(' "$3" \
    && grep -q 'return read + (FeedScreen.publicLentFigures\[net.name\] ?? 0)' "$4" \
    && grep -q 'let whole = verb == .buy ? 0 : placeWorth(net)' "$4" \
    && grep -q 'total: worth >= 0.01 ? WalletValue.exactMoney(worth) : nil)' "$4"
}
PLACED=(Casberi/Casberi/Model/WalletIngest.swift Casberi/Casberi/Model/WalletStore.swift Casberi/Casberi/Screens/FeedScreen+HomeHead.swift Casberi/Casberi/Screens/MoveSentence.swift)
placed $PLACED || { echo "✗ a last-known reading loses its networks, or Public's figure leaves tokens out"; exit 1; }
PT=$(mktemp -d)
for cut in 'keepPlaces(g.parts' 'WalletStore.shared.places(' 'Self.placesKey(old' '+ homeUnplacedUSD' \
           'Self.publicLentFigures = ' 'return read + (Feed' ': placeWorth(net)' \
           'total: worth >= 0.01'; do
  i=0; copies=()
  for f in $PLACED; do i=$((i+1)); grep -vF -- "$cut" "$f" > "$PT/$i"; copies+=("$PT/$i"); done
  placed $copies && { echo "✗ losing '$cut' was not caught"; rm -rf "$PT"; exit 1; }
done
rm -rf "$PT"

# The phone-test build reads the chains: blocked as a DEBUG build's are, Home
# stood on old figures and no new transaction landed.
reads() { grep -A2 'static var isOn: Bool {' "$1" | tr -d ' \n' | grep -q '#ifPHONE_TESTSfalse$'; }
OFF=Casberi/Casberi/Model/ChainReadsOff.swift
reads "$OFF" || { echo "✗ the phone-test build no longer reads the chains"; exit 1; }
reads <(sed 's/#if PHONE_TESTS/#if NEVER/' "$OFF") && { echo "✗ blocking the phone-test build's reads was not caught"; exit 1; }

echo "✓ holdings-assets self-test passed"
