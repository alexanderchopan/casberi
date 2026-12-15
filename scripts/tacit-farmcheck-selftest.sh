#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# What your account may send to join a Tacit farm (`Model/TacitFarmCheck.swift`),
# compiled AS SHIPPED. Tacit's zap answers with one transaction; this is the
# phone's own check before Face ID. Each failure signs something it shouldn't:
#
#   • a transaction to another contract than Tacit's router
#   • more ETH than the quote showed, past Tacit's own 1/50 slack
#   • an amount typed as "0.05" read as anything but 5e16 wei
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/TacitFarmCheck.swift"
VERIFY="scripts/verify.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }

cat > "$work/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }

check(TacitFarmCheck.wei("0.05") == "50000000000000000", "0.05 ETH is 5e16 wei")
check(TacitFarmCheck.wei("1,5") == "1500000000000000000", "a comma is a decimal point")
check(TacitFarmCheck.wei("2") == "2000000000000000000", "whole ETH")
check(TacitFarmCheck.wei(".5") == "500000000000000000", "a leading point")
check(TacitFarmCheck.wei("0") == nil && TacitFarmCheck.wei("0.0") == nil, "zero is no amount")
check(TacitFarmCheck.wei("1.") == nil && TacitFarmCheck.wei("1e3") == nil && TacitFarmCheck.wei("-1") == nil, "only digits")
check(TacitFarmCheck.wei("0." + String(repeating: "0", count: 18) + "1") == nil, "nineteen places are refused")
check(TacitFarmCheck.amount("0x2386f26fc10000") == Decimal(string: "0.01"), "0x hex wei reads as ETH")

let router = TacitFarmCheck.router
let shown = "0x2386f26fc10000"   // 0.01 ETH
let data = "0xc4294fac" + String(repeating: "00", count: 64)
check(TacitFarmCheck.problem(to: router.lowercased(), value: shown, data: data, quoted: shown) == nil, "the quoted transaction passes")
check(TacitFarmCheck.problem(to: router, value: "0x243cd890b58000", data: data, quoted: shown) == nil, "within 1/50 more passes (0.0102)")
check(TacitFarmCheck.problem(to: router, value: "0x243cefd92c6800", data: data, quoted: shown) != nil, "past 1/50 more is refused (0.010201)")
check(TacitFarmCheck.problem(to: "0x000000000Ed1eabD231Be41d93b719056F7febFC", value: shown, data: data, quoted: shown) != nil, "another contract is refused")
check(TacitFarmCheck.problem(to: router, value: shown, data: "0x", quoted: shown) != nil, "no call data is refused")
check(TacitFarmCheck.problem(to: router, value: shown, data: data, quoted: nil) != nil, "no quote, nothing sent")
if failures > 0 { exit(1) }
SWIFT

build() { swiftc -Onone -o "$work/run" "$1" "$work/main.swift" 2>"$work/err" || return 1 }
cp "$SRC" "$work/TacitFarmCheck.swift"
build "$work/TacitFarmCheck.swift" || { cat "$work/err"; fail "the shipped source does not compile"; }
"$work/run" || fail "assertions failed against the shipped source"

mutate() {
  local why="$1" expr="$2"
  cp "$SRC" "$work/m.swift"
  perl -0pi -e "$expr" "$work/m.swift"
  cmp -s "$SRC" "$work/m.swift" && fail "mutation matched nothing: $why"
  if build "$work/m.swift" && "$work/run" >/dev/null 2>&1; then fail "mutation SURVIVED — $why"; fi
  echo "  ok   catches  $why"
}
mutate "any contract let through" 's/guard to\.lowercased\(\) == router\.lowercased\(\) else/guard true else/'
mutate "the slack doubled" 's/static let slack: Decimal = 50/static let slack: Decimal = 25/'
mutate "wei padded to 17 places" 's/padding\(toLength: 18/padding(toLength: 17/'

grep -q 'TacitFarmCheck.problem(to: tx.to, value: tx.value, data: tx.data, quoted: shown.value)' Casberi/Casberi/Model/TacitFarmJoin.swift \
  || fail "drift: the join no longer checks Tacit's transaction before Face ID"
grep -q "tacit-farmcheck-selftest.sh" "$VERIFY" || fail "not wired into verify.sh"
echo "✓ tacit farm check: Tacit's router only, at most 1/50 over the quote, ETH read exactly, 3 mutations"
