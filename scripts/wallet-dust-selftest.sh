#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Wallet-dust self-test (user, 2026-12-09) — Transactions folds a few cents
# pushed at you by someone you never paid:
#
#   Casberi/Casberi/Model/WalletDust.swift   compiled WHOLE and unmodified
#
# The failures that would hide what matters, each silent on screen:
#
#   • A MARKED LOOKALIKE FOLDED. The mark is the warning; it must stand.
#   • A SEND FOLDED. You signed it: it is never somebody's dust.
#   • AN UNPRICED ARRIVAL FOLDED. Nothing says it is small.
#   • A FRIEND'S CENTS FOLDED. An address you paid or named is not a stranger.
#   • MONEY THAT STAYED YOURS FOLDED. A move between your accounts.
#
# And the wiring: Transactions asks this rule, and the day ends in the fold.
set -euo pipefail
cd "$(dirname "$0")/.."

DUST="Casberi/Casberi/Model/WalletDust.swift"
ROOM="Casberi/Casberi/Screens/FeedScreen+WalletRoom.swift"
[[ -f "$DUST" ]] || { echo "✗ $DUST not found"; exit 1; }
TMP=$(mktemp -d /tmp/wallet-dust-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias W = WalletDust
let paid: Set<String> = ["0xfriend"]
func f(_ received: Bool? = true, _ usd: Double? = 0.01, stayed: Bool = false, flagged: Bool = false, from: String? = "0xstranger") -> W.Facts {
    W.Facts(received: received, usd: usd, stayed: stayed, flagged: flagged, counterparty: from)
}
check(W.isDust(f(), paidOrNamed: paid), "a cent from a stranger is dust")
check(W.isDust(f(true, 0.0), paidOrNamed: paid), "a zero-dollar arrival is dust")
check(!W.isDust(f(true, 0.10), paidOrNamed: paid), "ten cents is not under the floor")
check(!W.isDust(f(true, 2.0), paidOrNamed: paid), "two dollars is not dust")
check(!W.isDust(f(false), paidOrNamed: paid), "a send is never dust")
check(!W.isDust(f(nil), paidOrNamed: paid), "a row that is not a transfer is never dust")
check(!W.isDust(f(true, nil), paidOrNamed: paid), "an unpriced arrival is never dust")
check(!W.isDust(f(true, .nan), paidOrNamed: paid), "a broken price is never dust")
check(!W.isDust(f(flagged: true), paidOrNamed: paid), "a marked lookalike stands as its own row")
check(!W.isDust(f(stayed: true), paidOrNamed: paid), "money that stayed yours is not dust")
check(!W.isDust(f(from: "0xFRIEND"), paidOrNamed: paid), "an address you paid, in any case, is not a stranger")
check(W.isDust(f(from: nil), paidOrNamed: paid), "no counterparty still folds a stranger's cent")
check(W.words(count: 1) == "1 small transaction" && W.words(count: 3) == "3 small transactions", "the fold's words")
if failures > 0 { print("✗ wallet-dust-selftest: \(failures) failure(s)"); exit(1) }
print("✓ wallet-dust-selftest: a stranger's cents fold; sends, marks, friends and unpriced rows stand")
SWIFT

swiftc -O -o "$TMP/run" "$DUST" "$TMP/main.swift" 2>"$TMP/build.log" \
  || { cat "$TMP/build.log"; echo "✗ wallet-dust-selftest did not compile"; exit 1; }
"$TMP/run"

grep -q 'WalletDust.isDust(' "$ROOM" || { echo "✗ Transactions no longer asks WalletDust"; exit 1; }
grep -q 'walletDustRow(' "$ROOM" || { echo "✗ a day no longer ends in the fold"; exit 1; }
