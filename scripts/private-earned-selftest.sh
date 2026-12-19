#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# private-earned-selftest.sh — what your private money has earned (spec
# 2026-12-14 item 13, owner 2026-12-18).
#
# The figure beside a Privacy Pools rate is 0xBow's own (`earned.compute` in
# the SDK), shown only when every account's answer is "ok", the SDK's own
# bound rounds to nothing and the figure does not round to zero. Compiles
# `PrivateEarned.swift` WHOLE and drives it: an "unavailable" answer, alone
# or beside an ok one, shows NOTHING (no zero, no dash). It also asserts the
# use: the engine asks the SDK and computes nothing itself, the store reads
# through `PrivateEarned.figure`, Holdings' line carries it, a changed set of
# notes drops the answer. Mutations prove the assertions bite, each checked
# to have CHANGED the source.
set -euo pipefail
cd "$(dirname "$0")/.."
EARNED="Casberi/Casberi/Model/PrivateEarned.swift"
STORE="Casberi/Casberi/Model/PrivateMoneyStore.swift"
WATCH="Casberi/Casberi/Model/PrivateWatch.swift"
ENGJS="tools/privacy-pools-engine/src/engine.js"
BUNDLE="Casberi/Casberi/Resources/privacy-engine.js"
for f in "$EARNED" "$STORE" "$WATCH" "$ENGJS" "$BUNDLE"; do
    [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done
echo "private-earned self-test"

use() { grep -qF -- "$2" "$1" || { echo "✗ $3"; exit 1; } }
# The engine hands back the SDK's own figure and computes none of its own.
use "$ENGJS" 'r = await y.earned.compute({ depositFacts, rateSeries, events });' "the engine no longer asks the SDK for the earned figure"
use "$ENGJS" 'events = yieldEarnedEventsFromSnapshot(await feed.getEventSnapshot());' "the engine no longer reads the pool's events through the SDK"
use "$ENGJS" "earned: r.earnedTotal.toString(10), bound: r.maxUnderstatement.toString(10)" "the engine no longer passes the SDK's figure and its bound through untouched"
use "$ENGJS" "let r = { status: 'unavailable', reason: 'read-failed' };" "a failed read no longer answers unavailable"
if grep -nE 'earnedTotal *[-+*/]|maxUnderstatement *[-+*/]|exchangeRateNow|valueIn|valueOut' "$ENGJS" | grep -q .; then
    echo "✗ the engine does arithmetic on the earned figure: it is the SDK's alone"; exit 1
fi
use "$BUNDLE" 'async yieldEarned()' "the shipped bundle cannot read earned — rebuild with tools/privacy-pools-engine/build.mjs"
# The store shows it through the one gate, beside the rate, and forgets it.
use "$STORE" 'return PrivateEarned.figure(readings, decimals: pool.underlyingDecimals, symbol: row.symbol)' "the earned line no longer goes through PrivateEarned.figure"
use "$STORE" 'return [rate, earnedLine(row)].compactMap { $0 }.joined(separator: " · ")' "the rate's line no longer carries the earned figure"
use "$STORE" 'let reading = earned[account]?[share] else { return nil }' "an account with no answer no longer hides the figure"
use "$STORE" 'Date().timeIntervalSince(at) < Self.earnedFor' "a stale earned answer is no longer dropped"
use "$STORE" 'earned[root ?? PrivateRoot.legacy] = nil' "a changed set of notes no longer drops the earned answer"
use "$WATCH" 'try? await PrivacyEngine.shared.yieldEarned()' "finding notes no longer reads what they earned"
# No basis or P&L anywhere near it.
if grep -niE 'cost ?basis|p&l|profit' "$EARNED" | grep -v '///' | grep -q .; then echo "✗ the earned figure speaks of basis or profit"; exit 1; fi

TMP=$(mktemp -d /tmp/private-earned-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failed = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("✗ \(what)"); failed += 1 } }
typealias E = PrivateEarned
typealias R = PrivateEarned.Reading
let en = Locale(identifier: "en_US")
func fig(_ r: [R], _ d: Int, _ s: String) -> String? { E.figure(r, decimals: d, symbol: s, locale: en) }
let ok = R(status: "ok", earned: "1370000", bound: "1")
// Unavailable shows NOTHING: alone, beside an ok answer, or with a figure attached.
check(fig([R(status: "unavailable", reason: "deposit-fact-missing")], 6, "USDC") == nil, "an unavailable answer shows nothing")
check(fig([R(status: "unavailable", earned: "5000000", bound: "0", reason: "inconsistent")], 6, "USDC") == nil,
      "an unavailable answer carrying a figure still shows nothing")
check(fig([ok, R(status: "unavailable", reason: "no-rate-series")], 6, "USDC") == nil, "one unavailable account hides the sum")
check(fig([], 6, "USDC") == nil, "no answer shows nothing")
check(fig([R(status: "ok", earned: nil, bound: "0")], 6, "USDC") == nil, "an ok answer with no figure shows nothing")
check(fig([R(status: "ok", earned: "100", bound: nil)], 6, "USDC") == nil, "an ok answer with no bound shows nothing")
check(fig([R(status: "ok", earned: "abc", bound: "0")], 6, "USDC") == nil, "an unreadable figure shows nothing")
// The SDK's bound must round to nothing at the shown precision.
check(fig([R(status: "ok", earned: "1370000", bound: "6000")], 6, "USDC") == nil, "a bound that shows (0.006 → 0.01) hides the figure")
check(fig([R(status: "ok", earned: "1370000", bound: "4999")], 6, "USDC") == "1.37 USDC", "a bound that rounds to nothing keeps it")
check(fig([R(status: "ok", earned: "1370000", bound: "-1")], 6, "USDC") == nil, "a negative bound is refused")
// A figure that rounds to zero shows nothing: no zero, no sign.
check(fig([R(status: "ok", earned: "4000", bound: "0")], 6, "USDC") == nil, "0.004 USDC rounds to zero and shows nothing")
check(fig([R(status: "ok", earned: "-3", bound: "5")], 6, "USDC") == nil, "a slightly negative figure shows nothing")
// The figure: two places for dollars, up to four for ETH, never a sign.
check(fig([ok], 6, "USDC") == "1.37 USDC", "USDC earned is two places")
check(fig([R(status: "ok", earned: "1000000", bound: "0")], 6, "USDC") == "1.00 USDC", "a whole dollar keeps its cents")
check(fig([R(status: "ok", earned: "1840000000000000", bound: "0")], 18, "ETH") == "0.0018 ETH", "ETH earned is four places")
check(fig([R(status: "ok", earned: "20000000000000000", bound: "0")], 18, "ETH") == "0.02 ETH", "ETH drops trailing zeros")
check(fig([R(status: "ok", earned: "40000000000000", bound: "0")], 18, "ETH") == nil, "0.00004 ETH rounds to zero")
// Accounts add up; their bounds too.
check(fig([ok, R(status: "ok", earned: "630000", bound: "1")], 6, "USDC") == "2.00 USDC", "two accounts add up")
check(fig([R(status: "ok", earned: "1000000", bound: "3000"), R(status: "ok", earned: "1000000", bound: "3000")], 6, "USDC") == nil,
      "two bounds that show together hide the figure")
check(!(fig([ok], 6, "USDC") ?? "").hasPrefix("+"), "earned carries no sign")
exit(failed == 0 ? 0 : 1)
SWIFT

run() { swiftc -Onone "$1" "$TMP/main.swift" -o "$TMP/run" 2>"$TMP/err" || { head -20 "$TMP/err"; return 2; }; "$TMP/run"; }
run "$EARNED" || { echo "✗ PrivateEarned failed its checks"; exit 1; }

# Mutations: each must change the source and be caught.
mutate() {
    local name="$1" from="$2" to="$3"
    local m="$TMP/PrivateEarned.swift"
    python3 - "$EARNED" "$m" "$from" "$to" <<'PY' || { echo "✗ mutation '$name' is STALE: its anchor is gone"; exit 1; }
import sys
src, dst, a, b = sys.argv[1:]
s = open(src).read()
if a not in s: sys.exit(f"mutation anchor not found: {a}")
open(dst, "w").write(s.replace(a, b, 1))
PY
    cmp -s "$EARNED" "$m" && { echo "✗ mutation '$name' changed nothing"; exit 1; }
    if run "$m" >/dev/null 2>&1; then echo "✗ mutation '$name' was not caught"; exit 1; fi
}
mutate "unavailable shown" 'guard r.status == "ok", let e' 'guard let e'
mutate "bound ignored" 'guard rounded(bound / scale, places) == 0 else { return nil }' ''
mutate "zero shown" 'guard shown > 0 else { return nil }' ''
mutate "signed" 'return "\(number) \(symbol)"' 'return "+\(number) \(symbol)"'
echo "✓ private-earned: unavailable shows nothing, the SDK's bound gates it, zero hides, 4 mutations caught"
