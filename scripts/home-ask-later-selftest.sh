#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Home's "Not now" (owner, 2026-12-21): Model/HomeAskLater.swift compiled whole.
#
#   • IT NAGS. An ask you put off stands again with nothing new to say.
#   • IT IS LOST. A backup you put off never comes back, and neither does an
#     ask whose words changed.
set -euo pipefail
cd "$(dirname "$0")/.."
RULE="Casberi/Casberi/Model/HomeAskLater.swift"
[[ -f "$RULE" ]] || { echo "✗ $RULE not found"; exit 1; }
TMP=$(mktemp -d /tmp/home-ask-later-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias R = HomeAskLaterRule
let t = Date(timeIntervalSince1970: 1_000_000)
let kept = R.Kept(at: t, words: "Wise is holding $20")
let year = t.addingTimeInterval(365 * 86_400), day = t.addingTimeInterval(86_400)
check(!R.hides(nil, words: "x", returns: false, arrived: nil, now: t), "never put off: it stands")
check(R.hides(kept, words: kept.words, returns: false, arrived: day, now: year), "a small one stays away")
check(!R.hides(kept, words: "Wise is holding $40", returns: false, arrived: nil, now: day), "until it says something new")
check(R.hides(kept, words: kept.words, returns: true, arrived: nil, now: day), "backup is quiet for the week")
check(!R.hides(kept, words: kept.words, returns: true, arrived: nil, now: t.addingTimeInterval(R.week)), "and back after it")
check(!R.hides(kept, words: kept.words, returns: true, arrived: day, now: day), "or once money arrives")
check(R.hides(kept, words: kept.words, returns: true, arrived: t.addingTimeInterval(-60), now: day), "money from before is not news")
check(!R.hides(kept, words: kept.words, returns: true, arrived: nil, now: t.addingTimeInterval(-R.week)), "a clock set back never hides it for good")
let many = Dictionary(uniqueKeysWithValues: (0..<120).map { ("\($0)", R.Kept(at: t.addingTimeInterval(Double($0)), words: "")) })
check(R.trimmed(many).count == 100 && R.trimmed(many)["119"] != nil && R.trimmed(many)["0"] == nil, "the oldest go")
if failures > 0 { print("✗ home-ask-later-selftest: \(failures) failure(s)"); exit(1) }
print("✓ home-ask-later-selftest: Not now keeps, and your account's asks come back")
SWIFT
swiftc -O -o "$TMP/run" "$RULE" "$TMP/main.swift" 2>"$TMP/build.log" \
  || { cat "$TMP/build.log"; echo "✗ home-ask-later-selftest did not compile"; exit 1; }
"$TMP/run"
grep -q 'HomeAskLaterRule.hides(' Casberi/Casberi/Screens/FeedScreen+HomeNeeds.swift || { echo "✗ Home no longer reads what you put off"; exit 1; }
