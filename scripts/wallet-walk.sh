#!/bin/zsh
# Every button on every wallet page, pressed from a clean launch on the demo
# (`CasberiUITests/WalletWalkTests.swift`); nothing real is signed or sent.
# Usage: scripts/wallet-walk.sh [page ...]   pages are scripts/wallet-walk.json
# Output: scripts/output/wallet-walk-<ts>/walk.tsv and a screenshot per press.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/scripts/output/wallet-walk-$(date +%Y%m%d-%H%M%S)-$$"; mkdir -p "$OUT"
ID="${WALK_DEVICE:-$(python3 "$ROOT/scripts/sim-device.py" "iPhone 17 Pro" 2>/dev/null)}"
"$ROOT/scripts/sim-turn.py" hold $$ "$ID" || exit 1
xcrun simctl boot "$ID" 2>/dev/null; xcrun simctl bootstatus "$ID" -b >/dev/null 2>&1
for svc in photos reminders contacts calendar; do xcrun simctl privacy "$ID" grant "$svc" com.casberi.app 2>/dev/null; done
print "▶ $OUT"
IDS="${(j:,:)@}"
# WALK_NOBUILD=1 reuses the last build, so a second simulator can take a share.
RUN=("$ROOT/scripts/xcb.sh") ACT=test
[[ -n "${WALK_NOBUILD:-}" ]] && { RUN=(xcodebuild); ACT=test-without-building; }
TEST_RUNNER_WALK_OUT="$OUT" TEST_RUNNER_WALK_PAGES="$ROOT/scripts/wallet-walk.json" TEST_RUNNER_WALK_IDS="$IDS" \
"$RUN[@]" -project "$ROOT/Casberi/Casberi.xcodeproj" -scheme Casberi -destination "id=$ID" \
  -derivedDataPath "${WALK_DD:-$HOME/Library/Developer/CasberiDD}" -only-testing:CasberiUITests/WalletWalkTests $ACT > "$OUT/xcodebuild.log" 2>&1
print "xcodebuild exited $?"
grep -cE $'\t(NOTHING|CRASHED|LEFT-APP|UNREACHED|DISABLED|GONE)' "$OUT/walk.tsv"
