#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# A move lands in Move's pockets (PocketMove, 2026-12-17): Private grew and
# Public shrank by about the same since the pockets last showed. Money paid
# to you, a price moving both pockets, or a send out of Private must never
# play as a move: the screen would say "+$120 · just now" for money that did
# not move between them. It also asserts the USE: Move's pockets ask this rule.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="Casberi/Casberi/Model/PocketMove.swift"
USE="Casberi/Casberi/Screens/ReceivePlaces.swift"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }

cat > "$work/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias F = PocketMove.Figures
let before = F(publicUSD: 1256, privateUSD: 4028)

check(PocketMove.moved(from: before, to: F(publicUSD: 1136, privateUSD: 4148)) == 120, "120 from Public to Private plays as 120")
check(PocketMove.moved(from: before, to: F(publicUSD: 1134.5, privateUSD: 4147)) == 119, "a fee and a price tick are still one move")
check(PocketMove.moved(from: before, to: F(publicUSD: 1376, privateUSD: 4028)) == nil, "money paid to you is not a move")
check(PocketMove.moved(from: before, to: F(publicUSD: 1300, privateUSD: 4200)) == nil, "prices lifting both is not a move")
check(PocketMove.moved(from: before, to: F(publicUSD: 1256, privateUSD: 3900)) == nil, "a send out of Private is not a move")
check(PocketMove.moved(from: before, to: F(publicUSD: 1376, privateUSD: 3908)) == nil, "back to public is not a move in")
check(PocketMove.moved(from: before, to: F(publicUSD: 1255.6, privateUSD: 4028.4)) == nil, "under a dollar is a wobble")
check(PocketMove.moved(from: before, to: F(publicUSD: 1156, privateUSD: 4068)) == nil, "half the fall arriving is not one move")
check(PocketMove.moved(from: before, to: before) == nil, "nothing changed, nothing plays")
check(PocketMove.moved(from: before, to: F(publicUSD: 1136, privateUSD: 3908)) == nil, "prices dropping both is not a move")
check(PocketMove.moved(from: before, to: F(publicUSD: 1255.1, privateUSD: 4029.1)) == nil, "Public falling under a dollar is no move out of it")

if failures > 0 { print("\(failures) assertion(s) failed"); exit(1) }
print("  ok   only a move from Public into Private plays")
SWIFT

xcrun swiftc -O "$SRC" "$work/main.swift" -o "$work/t" 2>&1 | grep -v "^$" || true
[[ -x "$work/t" ]] || fail "the shipped source did not compile"
"$work/t" || fail "assertions failed against the shipped source"

mutate() {
  local why="$1" expr="$2"
  cp "$SRC" "$work/m.swift"
  perl -0pi -e "$expr" "$work/m.swift"
  cmp -s "$SRC" "$work/m.swift" && fail "mutation matched nothing: $why"
  xcrun swiftc -O "$work/m.swift" "$work/main.swift" -o "$work/m" >/dev/null 2>&1 || fail "mutation did not compile: $why"
  if "$work/m" >/dev/null 2>&1; then fail "mutation SURVIVED — $why"; fi
  print "  ok   catches  $why"
}
mutate "Public need not fall"            's/guard rise >= least, fall >= least else/guard rise >= least else/'
mutate "the two sides need not match"    's/guard abs\(rise - fall\) <= slack \* max\(rise, fall\) else \{ return nil \}//'
mutate "a wobble plays"                  's/static let least = 1\.0/static let least = 0.0/'
mutate "Private falling plays"           's/let rise = new\.privateUSD - old\.privateUSD/let rise = abs(new.privateUSD - old.privateUSD)/'

grep -q 'PocketMoveSeen\.take(' "$USE" || fail "Move's pockets no longer ask whether a move landed"
grep -q 'guard behindMove' "$USE" || fail "a move plays off Move's screen"
print "  ok   Move's pockets ask this rule, on Move's screen only"
