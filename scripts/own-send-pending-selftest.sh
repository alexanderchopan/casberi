#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Own-send-pending self-test (user, 2026-12-09) — Home's figure drops by your
# own send at once, until the read shows it:
#
#   Casberi/Casberi/Model/OwnSendPending.swift   compiled WHOLE and unmodified
#
# The failures, each a wrong balance on Home:
#
#   • COUNTED TWICE. The read already fell and the send is taken off again.
#   • NEVER ENDS. A read that never falls keeps the guess for good.
#   • BELOW ZERO. A send larger than the read.
#   • A FEW CENTS. Home prints whole dollars; a line for nothing.
#
# And the wiring: Move notes a landed send, Home draws it and hands its reads.
set -euo pipefail
cd "$(dirname "$0")/.."

RULE="Casberi/Casberi/Model/OwnSendPending.swift"
[[ -f "$RULE" ]] || { echo "✗ $RULE not found"; exit 1; }
TMP=$(mktemp -d /tmp/own-send-pending-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias P = OwnSendPending
let t0 = Date(timeIntervalSince1970: 1_000_000)
let note = P.Note(usd: 20, before: 500, at: t0)
check(P.shown(read: 500, note: note, now: t0.addingTimeInterval(5)) == 480, "the old read, less the send")
check(P.shown(read: 480, note: note, now: t0.addingTimeInterval(31)) == nil, "a read that fell stands alone: never twice")
check(P.shown(read: 489, note: note, now: t0.addingTimeInterval(31)) == nil, "fallen by over half the send is the send")
check(P.shown(read: 495, note: note, now: t0.addingTimeInterval(31)) == 475, "a price wobble is not the send")
check(P.shown(read: 500, note: note, now: t0.addingTimeInterval(149)) == 480, "still checking before the second re-read")
check(P.shown(read: 500, note: note, now: t0.addingTimeInterval(150)) == nil, "the second re-read ends it: the read wins")
let blind = P.Note(usd: 20, before: nil, at: t0)
check(P.shown(read: 12, note: blind, now: t0) == 0, "never under zero")
check(P.shown(read: 480, note: blind, now: t0.addingTimeInterval(31)) == 460, "no reading before: only time ends it")
check(P.settled(read: 480, note: blind, now: t0.addingTimeInterval(150)), "and time does")
check(!P.worthNoting(0.4) && P.worthNoting(1) && !P.worthNoting(.nan), "under a dollar is not noted")
if failures > 0 { print("✗ own-send-pending-selftest: \(failures) failure(s)"); exit(1) }
print("✓ own-send-pending-selftest: the drop is once, ends on the read or the clock, and never under zero")
SWIFT

swiftc -O -o "$TMP/run" "$RULE" "$TMP/main.swift" 2>"$TMP/build.log" \
  || { cat "$TMP/build.log"; echo "✗ own-send-pending-selftest did not compile"; exit 1; }
"$TMP/run"

grep -q 'OwnSendPendingStore.shared.sent(' Casberi/Casberi/Model/MoveRun.swift || { echo "✗ Move no longer notes a landed send"; exit 1; }
grep -q 'before: homeAtTap)' Casberi/Casberi/Model/MoveRun.swift && grep -q 'homeAtTap: OwnSendPendingStore.shared.balanceAtTap)' Casberi/Casberi/Screens/MoveSentence.swift || { echo "✗ the send is measured from Home's balance at landing, not at the tap: it can come off twice"; exit 1; }
grep -q 'endAtWindow(made)' Casberi/Casberi/Model/OwnSendPendingStore.swift || { echo "✗ the checking line ends only when Home draws, not at its window"; exit 1; }
grep -q 'OwnSendPending.shown(' Casberi/Casberi/Screens/FeedScreen+HomeHead.swift || { echo "✗ Home no longer draws the send being checked"; exit 1; }
grep -q 'OwnSendPendingStore.shared.read(' Casberi/Casberi/Screens/FeedScreen+HomeHead.swift || { echo "✗ Home no longer hands its reads over"; exit 1; }
