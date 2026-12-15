#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Exit-match self-test (improve spec 2026-12-10 item 13): a private exit in
# the amount a deposit came in, or soon after one, is said in Move.
#
#   Casberi/Casberi/Model/ExitMatch.swift   compiled WHOLE and unmodified
#
# What would make it lie or nag, each silent on screen:
#
#   • A DIFFERENT AMOUNT NAMED THE SAME, or 1% of yield read as a new amount.
#   • AN OLD DEPOSIT (past the window) or A FUTURE ONE counted.
#   • A SUGGESTION THAT MATCHES another deposit, or is more than the exit.
#   • SOON SAID TWICE where the screen already says it.
#
# And the wiring: Privacy Pools and Railgun ask it.
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/ExitMatch.swift"
[[ -f "$SRC" ]] || { echo "✗ $SRC not found"; exit 1; }
TMP=$(mktemp -d /tmp/exit-match-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias E = ExitMatch
func d(_ s: String) -> Decimal { Decimal(string: s)! }
let now = Date(timeIntervalSince1970: 1_800_000_000)
let h: TimeInterval = 3600
let deps = [E.Deposit(amount: d("1"), at: now - 2 * h), E.Deposit(amount: d("0.5"), at: now - 10 * 86_400)]

if case .sameAmount(let ago, let s)? = E.finding(exit: d("1"), deposits: deps, now: now) {
    check(ago == 2 * h, "names the matching deposit's age: \(ago)")
    check(s == d("0.9"), "suggests nine tenths: \(String(describing: s))")
} else { check(false, "1 ETH out after 1 ETH in is the same amount") }
check(E.finding(exit: d("1.005"), deposits: deps, now: now).map { if case .sameAmount = $0 { true } else { false } } == true,
      "within 1% (a little yield) is still the same amount")
check(E.finding(exit: d("0.7"), deposits: deps, now: now) == .soonAfter(ago: 2 * h), "a different amount 2h after: soon")
check(E.finding(exit: d("0.7"), deposits: deps, now: now, saysSoon: false) == nil, "soon not said twice")
check(E.finding(exit: d("0.7"), deposits: [E.Deposit(amount: d("1"), at: now - 3 * 86_400)], now: now) == nil,
      "a different amount days later: nothing")
check(E.finding(exit: d("0.5"), deposits: deps, now: now).map { if case .sameAmount = $0 { true } else { false } } == true,
      "the same amount 10 days later still matches")
check(E.finding(exit: d("1"), deposits: [E.Deposit(amount: d("1"), at: now - 40 * 86_400)], now: now) == nil, "past the window: nothing")
check(E.finding(exit: d("1"), deposits: [E.Deposit(amount: d("1"), at: now + h)], now: now) == nil, "a future deposit: nothing")
check(E.finding(exit: 0, deposits: deps, now: now) == nil, "no amount: nothing")
// 0.9 would match a 0.9 deposit, so eight tenths.
check(E.suggestion(d("1"), avoiding: [d("1"), d("0.9")]) == d("0.8"), "the suggestion skips one that matches")
check(E.suggestion(d("1"), avoiding: [d("1"), d("0.9"), d("0.8")]) == nil, "none simple: no suggestion")
check(E.suggestion(d("2500"), avoiding: [d("2500")]) == d("2200"), "2,500 USDC: 2,200 (two digits, down): \(String(describing: E.suggestion(d("2500"), avoiding: [])))")
check(E.twoDigits(d("0.04567")) == d("0.045"), "two significant digits, down")
let en = Locale(identifier: "en_US")
check(E.words(.sameAmount(ago: 2 * h, suggest: nil), locale: en) == "Same amount as your deposit 2 hours ago: easy to match",
      "words: \(E.words(.sameAmount(ago: 2 * h, suggest: nil), locale: en))")
check(E.suggestionText(.sameAmount(ago: h, suggest: d("0.9"))) == "0.9", "the field's figure")
check(E.suggestionText(.soonAfter(ago: h)) == nil, "soon has no figure")
if failures > 0 { print("✗ exit-match-selftest: \(failures) failure(s)"); exit(1) }
print("✓ exit-match-selftest: an exit matching a deposit is said, with an amount that does not")
SWIFT

swiftc -O -o "$TMP/run" "$SRC" "$TMP/main.swift" 2>"$TMP/build.log" \
  || { cat "$TMP/build.log"; echo "✗ exit-match-selftest did not compile"; exit 1; }
"$TMP/run"

grep -q 'ExitMatch.finding' Casberi/Casberi/Screens/MovePrivate.swift || { echo "✗ Privacy Pools' exit no longer asks ExitMatch"; exit 1; }
grep -q 'ExitMatch.finding' Casberi/Casberi/Screens/MoveRailgunPrivate.swift || { echo "✗ Railgun's exit no longer asks ExitMatch"; exit 1; }
