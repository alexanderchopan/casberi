#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Casberi reading-room self-test — Media's tiles since Reading folded into
# Media (prd §1204):
#
#   Casberi/Casberi/Model/MediaScope.swift     (compiled whole)
#
# Pure, local, deterministic. Exit non-zero on failure.
set -euo pipefail
cd "$(dirname "$0")/.."

ROOM="Casberi/Casberi/Screens/FeedScreen+MediaRoom.swift"
MEDIA="Casberi/Casberi/Model/MediaScope.swift"
for f in "$ROOM" "$MEDIA"; do
  [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done
# The wiring the pure rules rely on.
grep -q 'RoomAccounts.readSources' "$ROOM" \
  || { echo "✗ Media no longer tells its Read half from Play — articles would tile"; exit 1; }
grep -q '!read.contains($0.source) && Self.isMediaTile' "$ROOM" \
  || { echo "✗ an article with a picture tiles in All — only Play's apps tile (prd §1204)"; exit 1; }
grep -q 'followingSections(.reading' "$ROOM" \
  || { echo "✗ Media's Subscriptions no longer lists the sites you follow"; exit 1; }
grep -q 'mediaRoomSections(' Casberi/Casberi/Screens/FeedScreen+ShapedSections.swift \
  || { echo "✗ the Media room no longer draws its own sections"; exit 1; }
! grep -q 'readingRoomSections(' Casberi/Casberi/Screens/FeedScreen+ShapedSections.swift \
  || { echo "✗ a Reading room draws again — it folded into Media (prd §1204)"; exit 1; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
cp "$MEDIA" "$TMP/"
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { failures += 1; print("✗ \(what)") }
}
// ── The tiles ────────────────────────────────────────────────────────
check(MediaScope.allCases == [.all, .play, .read, .subscriptions], "Media's tiles are All, Play, Read, Subscriptions, A–Z after All (prd §1204); no verb: Follow is the Subscriptions list's first row (prd §1118)")

if failures > 0 { print("✗ \(failures) failed"); exit(1) }
print("✓ reading room: Media's tiles")
SWIFT
swiftc -O -o "$TMP/run" "$TMP/MediaScope.swift" "$TMP/main.swift" 2>&1 | grep -v "^$" || true
"$TMP/run"
