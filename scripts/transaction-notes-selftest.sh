#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Casberi transaction-notes self-test — the SHIPPED store behind the note on a
# transaction's sheet (`Model/TransactionNotes.swift`), compiled whole and
# unmodified against a scratch suite, then broken three ways to prove each
# assertion is live.
#
#   scripts/transaction-notes-selftest.sh [--self-test]
set -u
cd "${0:A:h}/.."
SRC="Casberi/Casberi/Model/TransactionNotes.swift"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/txnotes.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failed = 0
func check(_ name: String, _ ok: Bool) {
    if ok { print("  ✓ \(name)") } else { print("  ✗ \(name)"); failed += 1 }
}
let suiteName = "casberi.txnotes.selftest.\(ProcessInfo.processInfo.processIdentifier)"
let suite = UserDefaults(suiteName: suiteName)!
defer { suite.removePersistentDomain(forName: suiteName) }
let a = "wallet:ethereum:0xabc:0", b = "bank:acct:row9"

check("no note yet", TransactionNotes.note(for: a, defaults: suite) == nil)
TransactionNotes.set("  the plumber  ", for: a, defaults: suite)
check("stored, trimmed", TransactionNotes.note(for: a, defaults: suite) == "the plumber")
TransactionNotes.set("Sam's half", for: b, defaults: suite)
check("one note per transaction", TransactionNotes.all(defaults: suite).count == 2)
TransactionNotes.set("the roofer", for: a, defaults: suite)
check("a second write replaces the first",
      TransactionNotes.note(for: a, defaults: suite) == "the roofer"
      && TransactionNotes.all(defaults: suite).count == 2)
TransactionNotes.set("  \n ", for: a, defaults: suite)
check("blank text removes the note",
      TransactionNotes.note(for: a, defaults: suite) == nil
      && TransactionNotes.all(defaults: suite).count == 1)
TransactionNotes.set("orphan", for: "", defaults: suite)
check("a record with no ref takes no note", TransactionNotes.all(defaults: suite).count == 1)
check("a pasted paragraph is one line",
      TransactionNotes.tidy("rent\n\n  March \nflat") == "rent March flat")
check("held to its limit",
      TransactionNotes.tidy(String(repeating: "x", count: 900)).count == TransactionNotes.limit)
TransactionNotes.set("", for: b, defaults: suite)
check("the last note out leaves no key", suite.object(forKey: TransactionNotes.key) == nil)
exit(failed == 0 ? 0 : 1)
SWIFT

xcrun swiftc -Onone -o "$TMP/run" "$SRC" "$TMP/main.swift" 2>&1 | grep -v "warning:" | grep -v "^$" || true
[[ -x "$TMP/run" ]] || { echo "✗ compile failed"; exit 1; }
"$TMP/run" || { echo "✗ transaction-notes self-test failed"; exit 1; }

# --- mutations ----------------------------------------------------------------
mutate() {
  local frm="$1" to="$2" label="$3"
  local dir; dir=$(mktemp -d "$TMP/mut.XXXXXX")
  cp "$SRC" "$TMP/main.swift" "$dir/"
  python3 - "$dir/TransactionNotes.swift" "$frm" "$to" <<'PY'
import sys
path, frm, to = sys.argv[1], sys.argv[2], sys.argv[3]
src = open(path).read()
if frm not in src:
    print(f"✗ mutation anchor not found in {path}: {frm!r}"); sys.exit(2)
open(path, "w").write(src.replace(frm, to, 1))
PY
  [[ $? -eq 0 ]] || { echo "✗ STALE mutation anchor: $label"; exit 1; }
  if xcrun swiftc -Onone -o "$dir/run" "$dir/TransactionNotes.swift" "$dir/main.swift" >/dev/null 2>&1 \
     && "$dir/run" >/dev/null 2>&1; then
    echo "✗ MUTATION SURVIVED: $label"; exit 1
  fi
  echo "  ✓ mutation caught: $label"
}
mutate 'if clean.isEmpty { book.removeValue(forKey: ref) } else { book[ref] = clean }' \
       'book[ref] = clean' "a blank note is stored as a note"
mutate 'guard !ref.isEmpty else { return }' '' "a record with no ref takes a note"
mutate '.joined(separator: " ")' '.joined(separator: "\n")' "a note keeps its line breaks"
mutate 'String(line.prefix(limit))' 'String(line)' "a note runs past its limit"
echo "✓ transaction-notes self-test: 9 checks, 4 mutations"
