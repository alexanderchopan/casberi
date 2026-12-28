#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# The 48-hour waits: a new face, and a recovery onto the same phone.
#
#   Casberi/Casberi/Model/MoneyWait.swift   compiled WHOLE and unmodified
#
# What would open one early, each silent on screen:
#
#   • THE PHONE'S CLOCK read for either end of it.
#   • A START STILL AHEAD (an earlier build kept the phone's time) counted as
#     already served, or a wait that never started read as over.
#   • NO ANSWER from the network read as a yes.
#   • THE MARKS WIPED with the keys, so the next face is the first one known.
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/MoneyWait.swift"
OWNER="Casberi/Casberi/Model/OwnerCheck.swift"
MARKS="Casberi/Casberi/Model/OwnerMarks.swift"
VAULT="Casberi/Casberi/Model/TokenVault.swift"
RECOVERY="Casberi/Casberi/Model/YourAccountRecovery.swift"
CHAIN="Casberi/Casberi/Model/YourAccountChain.swift"
MOVE="Casberi/Casberi/Screens/MoveSecurity.swift"
for f in "$SRC" "$OWNER" "$MARKS" "$VAULT" "$RECOVERY" "$CHAIN" "$MOVE"; do [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }; done
TMP=$(mktemp -d /tmp/money-wait-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias W = MoneyWait
let h: TimeInterval = 3600, wait = 48 * h, week = 168 * h
let clock = Date(timeIntervalSince1970: 1_800_000_000)
func at(_ hours: Double) -> W.Step { W.step(started: clock - hours * h, clock: clock, wait: wait) }

check(W.step(started: nil, clock: clock, wait: wait) == .starts(until: clock + wait), "a wait never started starts now, whole")
check(at(0) == .holds(until: clock + wait), "just started: 48 hours to go")
check(at(47.99) != .over && at(47.99) == .holds(until: clock - 47.99 * h + wait), "a minute short still holds")
check(at(48) == .over && at(5000) == .over, "48 hours on, it is over")
check(W.step(started: clock + h, clock: clock, wait: wait) == .starts(until: clock + wait), "a start still ahead starts now, never over")
check(W.step(started: clock - 100 * h, clock: clock, wait: wait, lapses: week) == .over, "served and inside the week: open")
check(W.step(started: clock - week, clock: clock, wait: wait, lapses: week) == .starts(until: clock + wait), "a week old: starts again")
check(W.step(started: clock - 10 * h, clock: clock, wait: wait, lapses: week) == .holds(until: clock + 38 * h), "the week shortens no wait")
check(W.start(nil) == nil && W.start("") == nil && W.start("seen") == nil && W.start("0") == nil && W.start("inf") == nil, "a mark with no date is no start")
check(W.start(W.raw(clock)) == clock, "a kept start reads back")
if failures > 0 { print("✗ money-wait-selftest: \(failures) failure(s)"); exit(1) }
print("✓ money-wait-selftest: a wait starts whole, holds to its end, and never reads a missing or future start as served")
SWIFT

swiftc -O -o "$TMP/run" "$SRC" "$TMP/main.swift" 2>"$TMP/build.log" \
  || { cat "$TMP/build.log"; echo "✗ money-wait-selftest did not compile"; exit 1; }
"$TMP/run"

# The wiring.
fail() { echo "✗ $1"; exit 1; }
grep -q 'guard let clock = await YourAccountChain.latestBlockTime() else {' "$OWNER" && grep -q 'guard let clock = await YourAccountChain.latestBlockTime() else {' "$RECOVERY" \
  || fail "a wait is not counted by the network's time"
! grep -v '^ *///' "$OWNER" | grep -qE 'Date\.now|\.now\b|Date\(\)' || fail "the new face's wait reads the phone's clock"
awk '/static func sameDeviceOpens/,/^    }$/' "$RECOVERY" > "$TMP/same.txt"
[[ -s "$TMP/same.txt" ]] && ! grep -qE 'Date\.now|\.now\b|Date\(\)' "$TMP/same.txt" || fail "the recovery's wait reads the phone's clock"
# The time comes from the app's own list of nodes, never one typed into Settings.
awk '/static func latestBlockTime/,/^    }$/' "$CHAIN" > "$TMP/time.txt"
[[ -s "$TMP/time.txt" ]] && ! grep -q 'OwnNode' "$TMP/time.txt" || fail "a node of someone's choosing can say what time it is"
awk '/static func deleteAll/,/^    }$/' "$VAULT" | grep -q 'OwnerMarks.adopt()' || fail "Delete access forgets whose face this phone knew"
grep -q 'com.casberi.app.ownermarks' "$MARKS" && ! grep -q 'ownermarks' "$VAULT" || fail "the vault's sweep names the marks' service"
grep -q 'ThisDeviceOnly' "$MARKS" || fail "the marks leave this phone"
[[ $(grep -c 'sameDeviceOpens()' "$MOVE") -ge 1 && $(grep -c 'sameDeviceOpens()' "$CHAIN") -ge 1 ]] || fail "a recovery onto the same phone does not ask its wait"

echo "Mutations — each opens a wait early:"
mutate() {
  local name="$1" from="$2" to="$3"
  python3 - "$SRC" "$TMP/mut.swift" "$from" "$to" <<'PY' || fail "the mutation '$name' no longer applies"
import sys
s = open(sys.argv[1]).read()
if s.count(sys.argv[3]) != 1: sys.exit(1)
open(sys.argv[2], "w").write(s.replace(sys.argv[3], sys.argv[4]))
PY
  if swiftc -Onone -o "$TMP/mut" "$TMP/mut.swift" "$TMP/main.swift" 2>/dev/null && "$TMP/mut" >/dev/null 2>&1; then fail "$name — the checks still passed"; fi
  echo "  ✓ $name"
}
mutate "a start still ahead is counted" 'guard let started, started <= clock,' 'guard let started,'
mutate "a wait never started is over" 'guard let started, started <= clock,' 'guard started != nil else { return .over }; guard let started, started <= clock,'
mutate "a wait ends a moment early" 'return until > clock ? .holds(until: until) : .over' 'return until > clock.addingTimeInterval(60) ? .holds(until: until) : .over'
mutate "an old recovery stays open for ever" 'lapses.map({ clock.timeIntervalSince(started) < $0 }) != false else {' 'lapses != 0 else {'
mutate "an undated mark reads as a start" 'let t = Double(raw), t > 0, t.isFinite else { return nil }' 'let t = Optional(Double(raw) ?? 1) else { return nil }'
