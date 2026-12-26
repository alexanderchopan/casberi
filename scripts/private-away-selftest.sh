#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Private send rules: the relayer's fee is compared in one unit, and a send to
# Base or Robinhood whose answer was lost is never taken for one that did not go.
# Compiles Model/PrivateAwayRules.swift whole and unmodified. No network, no key.
# `--self-test` is the same run: the mutations below are always tried.
set -euo pipefail
cd "$(dirname "$0")/.."
RULES="Casberi/Casberi/Model/PrivateAwayRules.swift"
AWAY="Casberi/Casberi/Model/PrivateSendAway.swift"
POOLS="Casberi/Casberi/Model/PrivateOnEthereum.swift"
use() { grep -qF -- "$2" "$1" || { echo "✗ $3"; exit 1; } }
TMP=$(mktemp -d /tmp/private-away-selftest.XXXXXX); trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var bad = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); bad += 1 } }
// $100 of USDC with a $1 fee, as the relayer states it: shares of 18 places.
check(RelayFeeRule.holds(fee: 1e18, first: 1e18, amount: 100e6, tokenDecimals: 6, shareDecimals: 18), "a private USDC send is refused for its fee")
check(!RelayFeeRule.holds(fee: 60e18, first: 60e18, amount: 100e6, tokenDecimals: 6, shareDecimals: 18), "a USDC fee over half is let through")
check(RelayFeeRule.holds(fee: 1e15, first: 1e15, amount: 1e17, tokenDecimals: 18, shareDecimals: 18), "a private ETH send is refused for its fee")
check(!RelayFeeRule.holds(fee: 6e16, first: 6e16, amount: 1e17, tokenDecimals: 18, shareDecimals: 18), "an ETH fee over half is let through")
check(!RelayFeeRule.holds(fee: 2e15, first: 1e15, amount: 1e17, tokenDecimals: 18, shareDecimals: 18), "a second quote at twice the first is let through")
typealias P = PrivateAwayPending
let t = Date(timeIntervalSince1970: 1_000_000)
check(P.step(hash: "0x1", handedAt: t, held: "0", now: t) == .follow("0x1"), "a known withdrawal is followed")
check(P.step(hash: "", handedAt: t, held: "0", now: t + 60) == .wait, "a lost answer is withdrawn again at once")
check(P.step(hash: "", handedAt: t, held: "5", now: t + 60) == .ready, "money at the sender is not used")
check(P.step(hash: nil, handedAt: nil, held: "0", now: t) == .withdraw, "a leg that never went does not go")
check(P.step(hash: "", handedAt: t, held: "0", now: t + P.patience) == .withdraw, "a lost withdrawal holds its payee up forever")
check(P.capped("900", at: "500") == "500", "money there for another reason is paid to this payee")
check(P.capped("400", at: "500") == "400" && P.capped("400", at: nil) == "400", "the deposit is more than the sender holds")
let v1 = #"{"index":7,"address":"0xa","root":"r","chainId":8453,"payee":"0xB","withdrawal":"0xgas","symbol":"USDC"}"#
let old = P.migrated(try! JSONDecoder().decode(P.self, from: Data(v1.utf8)))
check(old.gasWithdrawal == "0xgas" && old.withdrawal.isEmpty, "an old record's gas is read as its dollars")
check(P.step(hash: old.withdrawal, handedAt: old.handedAt, held: "0", now: t) == .withdraw, "an old record's dollars are waited for and never went")
let whole = #"{"index":7,"address":"0xa","root":"r","chainId":8453,"payee":"0xB","withdrawal":"0xu","symbol":"USDC","gasWithdrawal":"0xg","amount":"5"}"#
check(P.migrated(try! JSONDecoder().decode(P.self, from: Data(whole.utf8))).withdrawal == "0xu", "a whole old record is changed")
check(old.pays("0xb", on: 8453) && !old.pays("0xb", on: 4663) && !old.pays("0xc", on: 8453), "a send is finished for someone else")
check(!P.forgets(until: t, now: t + 1, weth: nil, usdc: "0"), "a sender nobody could read is forgotten")
check(!P.forgets(until: t, now: t + 1, weth: "0", usdc: "9"), "a sender holding a refund is forgotten")
check(P.forgets(until: t, now: t + 1, weth: "0", usdc: "0") && !P.forgets(until: t + 9, now: t, weth: "0", usdc: "0"), "an empty sender is forgotten early, or never")
exit(bad == 0 ? 0 : 1)
SWIFT
swiftc -Onone -o "$TMP/run" "$RULES" "$TMP/main.swift" 2>"$TMP/err" || { cat "$TMP/err"; echo "✗ did not compile"; exit 1; }
"$TMP/run" || { echo "✗ private away: a rule is wrong"; exit 1; }
use "$POOLS" 'RelayFeeRule.holds(fee: fee, first: first, amount: Self.units(hex),' "the relayer's fee is no longer held by the rule"
[[ $(grep -c 'PrivateAwayPending.step(' "$AWAY") -ge 3 ]] || { echo "✗ a send away no longer asks what its legs need"; exit 1; }
[[ $(grep -c 'PrivateAwayPending.capped(' "$AWAY") -eq 2 ]] || { echo "✗ a deposit is no longer capped"; exit 1; }
use "$AWAY" 'PrivateAwayPending.forgets(' "a watched sender is dropped unread"
use "$AWAY" 'RailgunPocket.senderUsed((before.index' "a sender is not marked used before the relayer has the proof"
use "Casberi/Casberi/Model/RailgunPocket.swift" '!PrivateSendAway.holds(address)' "the sweep takes the ETH of a send still to finish"
grep -q 'DefaultsWrite' "$AWAY" && [[ $(grep -v '^ *//' "$AWAY" | grep -c 'DefaultsWrite\.') -gt 0 ]] && { echo "✗ a send's record is queued, so the relayer can be asked before it stands"; exit 1; }
[[ $(grep -c 'arrived(.*reverted: {' "$AWAY") -eq 3 ]] || { echo "✗ a reverted withdrawal holds its recipient up forever"; exit 1; }
mutate() {
  python3 - "$RULES" "$TMP/m.swift" "$2" "$3" <<'PY' || { echo "✗ STALE mutation: $1"; exit 1; }
import sys
s=open(sys.argv[1]).read(); assert sys.argv[3] in s
open(sys.argv[2],'w').write(s.replace(sys.argv[3],sys.argv[4],1))
PY
  swiftc -Onone -o "$TMP/m-$4" "$TMP/m.swift" "$TMP/main.swift" 2>/dev/null || { echo "✗ mutant did not compile: $1"; exit 1; }
  if "$TMP/m-$4" >/dev/null 2>&1; then echo "✗ mutation survived: $1"; exit 1; fi; echo "  ok   catches  $1"
}
mutate "the amount left in the token's places" 'amount * pow(10, Double(shareDecimals - tokenDecimals))' 'amount' 1
mutate "a lost answer withdrawn again" '< patience ? .wait : .withdraw' '< patience ? .withdraw : .withdraw' 2
mutate "the whole balance deposited" 'return h <= a ? held : amount' 'return held' 3
mutate "an unread sender forgotten" 'weth == "0" && usdc == "0"' '(weth ?? "0") == "0" && usdc == "0"' 4
echo "✓ private away: fees compared in one unit, lost answers waited for, deposits capped, refunds kept; 4 mutations"
