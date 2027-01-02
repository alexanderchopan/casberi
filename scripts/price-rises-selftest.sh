#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# A linked card's charge that repeats and went up, compiled AS SHIPPED.
#
# `Model/PriceRises.swift`'s pure half, the `AppleWalletRoom.swift` it reads and
# the `RoomLede.swift` that one needs are Foundation-only. What it guards reads
# as an ordinary notice:
#
#   • a grocery bill or a weekly coffee told as a price that rose
#   • a rise told twice, once for each card that paid it
#   • a rise Apple Wallet's own row already tells
#   • a fall told as a rise
set -euo pipefail
cd "$(dirname "$0")/.."

FILE="Casberi/Casberi/Model/PriceRises.swift"
AWR="Casberi/Casberi/Model/AppleWalletRoom.swift"
LEDE="Casberi/Casberi/Model/RoomLede.swift"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }

# The pure half: everything above the reading half, which needs SwiftData.
SRC="$work/PriceRises.swift"
sed -e '/^import SwiftData$/d' -e '/^\/\/\/ The reading half/,$d' "$FILE" > "$SRC"
grep -q "static func found" "$SRC" || fail "the pure half was not cut out of $FILE"

cat > "$work/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { print("  ✗ \(what)"); failures += 1 }
}
let now = Date(timeIntervalSince1970: 1_791_000_000)
func ago(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }
func payer(_ source: String, _ rows: [(String, Double, Double)]) -> PriceRises.Payer {
    .init(source: source, spends: rows.map { .init(merchant: $0.0, amount: $0.1, currency: "USD", date: ago($0.2)) })
}
func found(_ payers: [PriceRises.Payer]) -> [PriceRises.Rise] { PriceRises.found(payers, told: "Apple Wallet", now: now) }

let risen: [(String, Double, Double)] = [("Netflix.com", 13, 65), ("Netflix.com", 13, 35), ("Netflix.com", 15, 5)]
let one = found([payer("SimpleFIN", risen)])
check(one.count == 1 && one.first?.id == "netflix" && one.first?.was == 13 && one.first?.now == 15,
      "a monthly price that rose is told, with what it was (\(one))")
check(one.first.map { PriceRises.monthlyDays.contains($0.cadenceDays) } ?? false, "its cadence reads as a month")
check(found([payer("SimpleFIN", [("Netflix", 15, 65), ("Netflix", 15, 35), ("Netflix", 15, 5)])]).isEmpty, "a steady price is silent")
check(found([payer("SimpleFIN", [("Netflix", 15, 65), ("Netflix", 15, 35), ("Netflix", 13, 5)])]).isEmpty, "a fall is silent")
check(found([payer("SimpleFIN", [("Whole Foods", 61, 65), ("Whole Foods", 73, 35), ("Whole Foods", 95, 5)])]).isEmpty,
      "a bill that moves every month is no price that rose")
check(found([payer("SimpleFIN", [("Blue Bottle", 6, 21), ("Blue Bottle", 6, 14), ("Blue Bottle", 6, 7), ("Blue Bottle", 8, 0.5)])]).isEmpty,
      "a weekly coffee is no plan")
// Two cards that both paid one shop are one notice, off the later card.
let two = found([payer("SimpleFIN", risen),
                 payer("Privacy.com", [("Netflix", 13, 66), ("Netflix", 13, 36), ("Netflix", 16, 4)])])
check(two.count == 1 && two.first?.now == 16, "two cards paying one shop tell it once, off the later charge (\(two))")
// Apple Wallet lands its own row for a rise.
check(found([payer("Apple Wallet", risen)]).isEmpty, "Apple Wallet's own rise is not told twice")
check(found([payer("Apple Wallet", risen), payer("SimpleFIN", [("Netflix", 13, 64), ("Netflix", 13, 34), ("Netflix", 15, 4)])]).isEmpty,
      "a shop Apple Wallet also pays is Apple Wallet's to tell")
check(PriceRises.key("Cal.com") == "cal" && PriceRises.key("iCloud+") == "icloud+", "only a web suffix is dropped from the key")
if failures > 0 { print("\(failures) assertion(s) failed"); exit(1) }
print("  ok   rises, falls, shopping, weekly charges, two cards, Apple Wallet's own")
SWIFT

build() { swiftc -Onone -o "$work/run" "$1" "$AWR" "$LEDE" "$work/main.swift" 2>"$work/err" || return 1 }
build "$SRC" || { cat "$work/err"; fail "the shipped source does not compile"; }
"$work/run" || fail "assertions failed against the shipped source"

mutate() {
  local why="$1" expr="$2"
  cp "$SRC" "$work/m.swift"
  perl -0pi -e "$expr" "$work/m.swift"
  cmp -s "$SRC" "$work/m.swift" && fail "mutation matched nothing: $why"
  build "$work/m.swift" || { cat "$work/err"; fail "mutation does not compile: $why"; }
  if "$work/run" >/dev/null 2>&1; then fail "mutation SURVIVED — $why"; fi
  echo "  ok   catches  $why"
}
mutate "a weekly charge believed"          's/guard series\.cadenceDays >= minCadenceDays else \{ return false \}//'
mutate "a bill that moves believed"        's/return earlier\.allSatisfy \{ abs\(\$0 - median\) <= median \* steadyTolerance \}/return true/'
mutate "Apple Wallet's rise told twice"    's/if payer\.source == told \{ spoken\.insert\(k\) \}//'
mutate "the earlier card's price told"     's/standing\.date >= s\.last\.date/standing.date <= s.last.date/'
mutate "one shop under two names"          's/return String\(k\[\.\.<dot\]\)/return k/'

grep -qF "PriceRises.found(payers(" "$FILE" || fail "drift: the notice no longer reads PriceRises.found"
grep -qF "Notifications.outcome(.priceRose" "$FILE" || fail "drift: a rise is found and never told"
grep -q "price-rises-selftest.sh" scripts/verify.sh || fail "not wired into verify.sh"
echo "✓ price rises: told once, for a plan and never for shopping, 5 mutations"
