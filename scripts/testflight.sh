#!/bin/bash
# testflight.sh — archive Casberi and upload it to App Store Connect (TestFlight).
#
# One-time setup (App Store Connect → Users and Access → Integrations →
# App Store Connect API → generate a Team key with the "App Manager" role):
#   • download the AuthKey_XXXXXXXXXX.p8 (you only get to download it once)
#   • note the Key ID and the Issuer ID shown on that page
#
# Then run (fill these in, or export them in your shell profile):
#   ASC_KEY_ID=XXXXXXXXXX \
#   ASC_ISSUER_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx \
#   ASC_KEY_PATH="$HOME/asc/AuthKey_XXXXXXXXXX.p8" \
#   scripts/testflight.sh            for TestFlight: Settings has Tests
#   scripts/testflight.sh --store    for the App Store: no Tests in it
#
# The Tests page (Shell/PhoneTests.swift) is compiled in by TESTS, so a build
# for the App Store is its own upload. The ledger marks the others "(Tests)"
# and appstore-release.sh and appstore-swap-build.sh refuse them.
#
# Why the copy dance: the repo lives in iCloud Drive, whose xattrs make
# codesign fail ("resource fork … not allowed"). We build from a stripped
# local copy — the same reason the debug builds use a custom derivedData path.

set -euo pipefail

case "${1:-}" in
  "")      PLATFORM_WORDS="iOS (Tests)"; CONDITIONS='$(inherited) TESTS' ;;
  --store) PLATFORM_WORDS="iOS";         CONDITIONS='$(inherited)' ;;
  *) echo "✗ unknown argument: $1 (only --store)"; exit 2 ;;
esac

# --- config ---------------------------------------------------------------
SRC="$(cd "$(dirname "$0")/../Casberi" && pwd)"          # the .xcodeproj folder
WORK="$HOME/CasberiBuild"                                 # local, NON-iCloud
ARCHIVE="$WORK/Casberi.xcarchive"
EXPORT_DIR="$WORK/export"
EXPORT_OPTS="$(cd "$(dirname "$0")" && pwd)/exportOptions.plist"
DD="$HOME/Library/Developer/CasberiReleaseDD"

# --- checks ---------------------------------------------------------------
for v in ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_PATH; do
  if [ -z "${!v:-}" ]; then echo "✗ missing env var: $v (see the header of this script)"; exit 1; fi
done
[ -f "$ASC_KEY_PATH" ] || { echo "✗ key file not found: $ASC_KEY_PATH"; exit 1; }

# --- CloudKit Production carries every Thing field ------------------------
# A TestFlight build mirrors to Production, where CloudKit never creates a
# field, and an undeployed one fails its export silently (docs/cloudkit-deploy.md).
# verify.sh checks only the checked-in snapshot; this reads the live schema.
# `CD_authorAvatarData` sat recorded as owed for five weeks (2026-11-02 → 12-11).
"$(dirname "$0")/cloudkit-schema-audit.py" --live production \
  || { echo "✗ CloudKit Production is missing a Thing field — import and promote it first (docs/cloudkit-deploy.md)"; exit 1; }

# --- sweep abandoned keys -------------------------------------------------
# The staged `.p8` is the ONE real secret in this flow — it grants upload
# access to the App Store Connect account. This script deletes its own copy on
# the way out, but a ship that fails, is interrupted, or is killed mid-archive
# never gets there, and the key is left readable on disk indefinitely. Found
# 2026-08-01: THREE copies in /tmp, the oldest a day old, from earlier ships
# that never reached their own cleanup.
#
# Two guards make this safe to run while another ship is in flight (the key
# paths are build-unique precisely because concurrent sessions happen):
#   • never the key THIS run is using, whatever it's named;
#   • only files untouched for 2h — an archive+upload is ~10 min and the
#     public-beta handoff caps at 20 more, so 2h is a 4× margin over the
#     slowest real ship. A live session's key is minutes old and survives.
# Nothing is lost either way: the Keychain copy is the source of truth
# (`dev-keys.sh get-file asc-p8 …` re-stages it in a second).
# BOTH paths are resolved with `pwd -P`, and that is load-bearing on macOS,
# where /tmp is a symlink to /private/tmp. Two ways this bites, both found by
# testing the sweep against decoy files rather than trusting it (2026-08-01):
#   • `find /tmp …` descends nothing at all — find does not follow a symlinked
#     start point without -L, so the sweep was a silent no-op that would have
#     "worked" forever while deleting nothing;
#   • fixing only that half is WORSE than not fixing it: find would then emit
#     /private/tmp/asc-N.p8 while a logical `pwd` gave /tmp/asc-N.p8 for the
#     current key, the guard would fail to match, and the sweep would delete
#     the key of the ship running right now.
TMP_DIR="$(cd /tmp && pwd -P)"
CURRENT_KEY="$(cd "$(dirname "$ASC_KEY_PATH")" && pwd -P)/$(basename "$ASC_KEY_PATH")"
while IFS= read -r stale; do
  [ "$stale" = "$CURRENT_KEY" ] && continue
  rm -f "$stale" && echo "  swept abandoned key: $stale"
done < <(find "$TMP_DIR" -maxdepth 1 -name 'asc-*.p8' -mmin +120 2>/dev/null)

# --- build number ---------------------------------------------------------
# Bump the SOURCE pbxproj (all targets share one build number — App Store
# requires the extensions to match the app). We bump before staging so the
# local copy carries the new number; commit the bump so runs never collide.
# Set SKIP_BUMP=1 to reuse the current number (e.g. re-uploading a fix).
PBXPROJ="$SRC/Casberi.xcodeproj/project.pbxproj"
# Which commit this build is (scripts/build-record.sh): the archive is a copy
# of the working tree, so it matches a commit only if the tree is clean now.
# A tree that differs from HEAD is refused; ALLOW_DIRTY=1 ships it anyway and
# the ledger (docs/builds.md) says so.
RECORD="$(cd "$(dirname "$0")" && pwd)/build-record.sh"
TREE_STATE="$("$RECORD" check)"
if [ "${SKIP_BUMP:-0}" != "1" ]; then
  CUR=$(grep -oE 'CURRENT_PROJECT_VERSION = [0-9]+' "$PBXPROJ" | grep -oE '[0-9]+' | sort -n | tail -1)
  NEW=$((CUR + 1))
  sed -i '' "s/CURRENT_PROJECT_VERSION = [0-9]*;/CURRENT_PROJECT_VERSION = $NEW;/g" "$PBXPROJ"
  echo "▶ Build number: $CUR → $NEW  (commit the pbxproj change so it sticks)"
else
  echo "▶ Reusing current build number (SKIP_BUMP=1)"
fi

echo "▶ Staging a local copy (iCloud xattrs break codesign)"
# The Aztec engine page and prover (prd §1700) are gitignored build output
# that xcb.sh's `ensure` makes in the CHECKOUT, and xcb.sh runs after this
# copy. Make them first, or a clean worktree stages neither and the archive
# fails on CpResource AztecEngine (paid twice, last at build 948).
"$SRC/../scripts/aztec-engine.sh" ensure
rm -rf "$WORK"; mkdir -p "$WORK"
rsync -a --exclude '.git' --exclude 'build' "$SRC/" "$WORK/project/" >/dev/null
for need in AztecEngine/index.html AztecEngine/relay.js vendor/aztec/ios/libbb-external.a; do
  [ -f "$WORK/project/$need" ] || { echo "✗ staged copy lacks $need — run scripts/aztec-engine.sh ensure"; exit 1; }
done
# The project references the vendored curve library as ../Vendor/swift-secp256k1
# (prd §738), which sits beside the .xcodeproj folder rather than inside it, so
# it is staged beside project/ too. Without it the archive fails to resolve
# packages; verify.sh never sees that, because it builds the whole checkout.
# TDLib (prd §1575) is a gitignored link into a Mac-wide cache: make sure
# it is there before it is staged (built once, ~1h; then a no-op).
"$SRC/../scripts/tdlib.sh"
rsync -a "$SRC/../Vendor/" "$WORK/Vendor/" >/dev/null
xattr -rc "$WORK/project" 2>/dev/null || true

# Archive SIGNED (2026-08-01). The old unsigned-archive-then-sign-at-export
# trick STRIPPED EVERY ENTITLEMENT from every shipped build: an unsigned .app
# carries no record of what Casberi.entitlements asked for, so exportArchive
# re-signed all three binaries with only the four baseline keys
# (application-identifier / team / beta-reports / get-task-allow) — no app
# group, no keychain-access-groups, no iCloud, no HealthKit, no aps.
# Measured against build 229's archive: `codesign -d --entitlements` on the
# exported IPA shows exactly that. On-device symptoms it caused: the
# WalletConnect keychain preflight refusing with errSecMissingEntitlement
# (-34018), CloudKit mirroring silently off, the share extension unable to
# reach the shared store. The Mac script hit the same class on 2026-07-28
# ("App sandbox not enabled") and already signs at archive; the
# registered-device requirement this comment used to cite is met (two
# devices on the team profile), so iOS now signs the same way. Export then
# re-signs for distribution but PRESERVES the archive's entitlements.
echo "▶ Archiving (Release, signed automatic — entitlements ride the archive)"
"$(dirname "$0")/xcb.sh" \
  -project "$WORK/project/Casberi.xcodeproj" \
  -scheme Casberi \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE" \
  -derivedDataPath "$DD" \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$ASC_KEY_PATH" \
  -authenticationKeyID "$ASC_KEY_ID" \
  -authenticationKeyIssuerID "$ASC_ISSUER_ID" \
  "SWIFT_ACTIVE_COMPILATION_CONDITIONS=$CONDITIONS" \
  archive

echo "▶ Exporting + uploading to App Store Connect"
xcodebuild \
  -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportPath "$EXPORT_DIR" \
  -exportOptionsPlist "$EXPORT_OPTS" \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$ASC_KEY_PATH" \
  -authenticationKeyID "$ASC_KEY_ID" \
  -authenticationKeyIssuerID "$ASC_ISSUER_ID"

echo "✓ Uploaded. It appears in TestFlight after ~5–30 min of processing."
BUILT=$(grep -oE 'CURRENT_PROJECT_VERSION = [0-9]+' "$PBXPROJ" | grep -oE '[0-9]+' | sort -n | tail -1)
VERSION=$(grep -oE 'MARKETING_VERSION = [0-9.]+' "$PBXPROJ" | grep -oE '[0-9.]+$' | sort -V | tail -1)
# shellcheck disable=SC2086  # TREE_STATE is two words: the state and the commit
"$RECORD" add "$PLATFORM_WORDS" "$BUILT" "$VERSION" $TREE_STATE || echo "⚠ the build record was not written; add the row to docs/builds.md by hand"
echo "  Commit project.pbxproj and docs/builds.md together, push, then: scripts/build-record.sh tag $BUILT"
echo "  App Store Connect → Casberi → TestFlight → add yourself as an internal tester."
