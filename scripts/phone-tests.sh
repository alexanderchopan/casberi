#!/bin/zsh
# phone-tests.sh — the phone-test build: every way of moving money that needs a
# person, a list whose rows open the real pages filled in (Shell/PhoneTests.swift).
# What pretend money can answer is the nightly's (scripts/money-forks-check.sh).
#
#   scripts/phone-tests.sh            build it for a device
#   scripts/phone-tests.sh --install  build, then install it on the one paired
#                                     iPhone, over the app there (data stays)
#
# PHONE_TESTS on top of DEBUG: the list is always on, private money is on
# Ethereum (a DEBUG build's is Sepolia), and iCloud sync is off, because a
# development signature would mirror into CloudKit's Development copy.
# It replaces the app there and is never a second app beside it: every send moves
# the account to a new key, and each app keeps its own list of keys, so a send
# from one would leave the other unable to sign. Same app, same account, same
# co-signer. Put the App Store or TestFlight app back when the tests are done.
set -euo pipefail
cd "$(dirname "$0")/.."
DD="$PWD/.build-dd-phone"
scripts/xcb.sh -project Casberi/Casberi.xcodeproj -scheme Casberi -destination "generic/platform=iOS" \
  -derivedDataPath "$DD" -allowProvisioningUpdates \
  'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) DEBUG PHONE_TESTS' build 2>&1 | grep -E "error:|\*\* BUILD" | sort -u
APP="$DD/Build/Products/Debug-iphoneos/Casberi.app"
[[ -d "$APP" ]] || { print "no app was built"; exit 1; }
[[ "${1:-}" == --install ]] || { print "$APP"; exit 0; }
PHONE=$(xcrun devicectl list devices 2>/dev/null | awk '/iPhone/ && /physical/ && /paired|connected/' | grep -oE '[0-9A-F]{8}-[0-9A-F]{16}' | head -1)
[[ -n "$PHONE" ]] || { print "no paired iPhone"; exit 1; }
xcrun devicectl device install app --device "$PHONE" "$APP"
