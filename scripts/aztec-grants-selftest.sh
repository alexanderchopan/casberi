#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Aztec authorizations self-test (prd §1762) — the authorizations you gave
# Aztec apps before Casberi stopped connecting to them (2026-12-06), listed in
# Wallet › Permissions until each is used or revoked. What a screen cannot show:
#
#   - one the registry no longer holds left on the list, or one it could not
#     read dropped (unread is not gone)
#   - one just approved dropped before its own transaction lands
#   - an app named by anything but the directory's name or its own address
#   - a revoke sent without Face ID or the co-signer
#
# Compiles Casberi/Casberi/Model/Aztec/AztecGrantsShape.swift (Foundation
# only) against the checks below, then proves each check can fail.
#
#   scripts/aztec-grants-selftest.sh               run it
#   scripts/aztec-grants-selftest.sh --self-test   the same (the pass's name for it)
set -u
cd "$(dirname "$0")/.."
GRANTS="Casberi/Casberi/Model/Aztec/AztecGrantsShape.swift"
TAIL="Casberi/Shared/AddressTail.swift"
STORE="Casberi/Casberi/Model/Aztec/AztecGrantsStore.swift"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failed = 0
func check(_ ok: Bool, _ what: String) {
    if ok { print("  ✓ \(what)") } else { print("  ✗ \(what)"); failed += 1 }
}
let now = Date(timeIntervalSince1970: 1_800_000_000)

check(AztecGrantsShape.appName(host: "app.ravenhouse.xyz") == "RavenHouse", "an app the directory names takes that name")
check(AztecGrantsShape.appName(host: "APP.OLLA.FINANCE") == "Olla" && AztecGrantsShape.appName(host: "www.nemi.fi") == "Nemi",
      "…whatever its case, and behind www")
check(AztecGrantsShape.appName(host: "ravenhouse.evil.example") == "ravenhouse.evil.example",
      "any other site is called by its own address")

func grant(_ hash: String, at: Date) -> AztecGrantsShape.Grant {
    .init(hash: hash, host: "app.ravenhouse.xyz", caller: "0x" + String(repeating: "0", count: 60) + "63f2", contract: "0x" + String(repeating: "0", count: 60) + "5e83", method: "set_authorized", args: [], transaction: "0x1", at: at)
}
let grants = [grant("0xaa", at: now.addingTimeInterval(120)), grant("0xbb", at: now.addingTimeInterval(60))]
let later = now.addingTimeInterval(3600)
check(AztecGrantsShape.kept(grants, standing: ["0xBB"], unread: [], now: later).map(\.hash) == ["0xbb"],
      "one the registry no longer holds (used, or revoked) leaves the list")
check(AztecGrantsShape.kept(grants, standing: [], unread: ["0xaa"], now: later).map(\.hash) == ["0xaa"],
      "one that could not be read stays: unread is not gone")
check(AztecGrantsShape.kept(grants, standing: [], unread: [], now: now.addingTimeInterval(180)).count == 2,
      "one just approved stays while its own transaction lands")
check(AztecGrantsShape.removed(grants, hash: "0xAA").map(\.hash) == ["0xbb"], "a revoke removes it, whatever the hash's case")
check(AztecGrantsShape.line(grants[0]) == "set authorized · ...63f2", "the row's line is the call and who may make it")
exit(failed == 0 ? 0 : 1)
SWIFT

if ! swiftc -Onone -o "$TMP/run" "$GRANTS" "$TAIL" "$TMP/main.swift" > "$TMP/build.log" 2>&1; then
  echo "✗ the Aztec authorizations harness does not compile"; tail -20 "$TMP/build.log"; exit 1
fi
"$TMP/run" || { echo "✗ Aztec authorizations self-test failed"; exit 1; }

# Each check must be able to fail: a change that breaks the rule must turn a check red.
mutate() { # what, old, new
  local what="$1" old="$2" new="$3"
  grep -qF -- "$old" "$GRANTS" || { echo "✗ mutation '$what' has nothing to change: its anchor is gone"; exit 1; }
  python3 - "$GRANTS" "$TMP/Mut.swift" "$old" "$new" <<'PY' || { echo "✗ mutation '$what' is STALE: its anchor is missing or not unique"; exit 1; }
import sys
src, dst, old, new = sys.argv[1:5]
text = open(src, encoding="utf-8").read()
assert text.count(old) == 1, "anchor is not unique"
open(dst, "w", encoding="utf-8").write(text.replace(old, new))
PY
  if ! swiftc -Onone -o "$TMP/mut" "$TMP/Mut.swift" "$TAIL" "$TMP/main.swift" > /dev/null 2>&1; then
    echo "✗ mutation '$what' does not compile, so it proves nothing"; exit 1
  fi
  if "$TMP/mut" > /dev/null 2>&1; then echo "✗ mutation '$what' still passes: no check catches it"; exit 1; fi
  echo "  ✓ $what"
}
mutate "an authorization that could not be read is dropped" \
  '|| unknown.contains($0.hash.lowercased())' \
  ''
mutate "an authorization the registry no longer holds stays listed" \
  'stands.contains($0.hash.lowercased()) || unknown' \
  'true || unknown'
mutate "one just approved is dropped at once" \
  '|| now.timeIntervalSince($0.at) < settling' \
  ''
mutate "an app behind www is called by its address" \
  'if h.hasPrefix("www.") { h.removeFirst(4) }' \
  ''

# Read: what the store must still do with it.
grep -q 'try await PrivateRootKey.unlock(reason: String(localized: "Revoke this authorization"))' "$STORE" \
  && grep -q 'try await AztecCoSign.approve(' "$STORE" \
  || { echo "✗ a revoke is sent without Face ID or the co-signer"; exit 1; }
echo "✓ Aztec authorizations self-test passed"
