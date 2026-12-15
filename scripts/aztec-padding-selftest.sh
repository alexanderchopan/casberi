#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Aztec padding self-test (2026-12-11) — the engine's `resolveExpirationAndPadding`
# hook (tools/aztec-engine/src/padding.js). What no screen can show:
#
#   - a count left unpadded, or padded off the shared tranches (0 4 8 16 32 64)
#   - a count padded BELOW what the transaction really creates (the PXE refuses it)
#   - two phases padded past the per-transaction maximum (64), or as one total
#   - an expiry other than the PXE's own default (every wallet without a hook
#     publishes that one, so it is the biggest crowd)
#
# Runs src/padding.js under plain node against the checks below, then proves
# each check can fail by running them over broken copies.
#
#   scripts/aztec-padding-selftest.sh               run it
#   scripts/aztec-padding-selftest.sh --self-test   the same (the pass's name for it)
set -u
cd "$(dirname "$0")/.."
SRC="tools/aztec-engine/src/padding.js"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/check.mjs" <<'JS'
const { padCounts, defaultExpiry, paddingHook, TRANCHES } = await import(process.argv[2]);
let failed = 0;
const check = (ok, what) => { console.log(`  ${ok ? '✓' : '✗'} ${what}`); if (!ok) failed++; };
const K = ['noteHashes', 'nullifiers', 'privateLogs'];

const one = padCounts({ isPrivateOnlyTx: true, noteHashes: 3, nullifiers: 5, privateLogs: 0 });
check(one.noteHashes === 4 && one.nullifiers === 8 && one.privateLogs === 0, 'a private-only send pads each count to its tranche (3→4, 5→8, 0 stays 0)');
const exact = padCounts({ isPrivateOnlyTx: true, noteHashes: 8, nullifiers: 16, privateLogs: 4 });
check(exact.noteHashes === 8 && exact.nullifiers === 16 && exact.privateLogs === 4, 'a count already on a tranche is not padded further');
let onTranche = true, never = true;
for (let n = 0; n <= 64; n++) {
  const p = padCounts({ isPrivateOnlyTx: true, noteHashes: n, nullifiers: n, privateLogs: n });
  for (const k of K) { if (!TRANCHES.includes(p[k])) onTranche = false; if (p[k] < n) never = false; }
}
check(onTranche, 'every padded count is one of the shared tranches');
check(never, 'no count is padded below what the transaction creates');

const two = padCounts({ isPrivateOnlyTx: false,
  nonRevertible: { noteHashes: 1, nullifiers: 2, privateLogs: 0 },
  revertible: { noteHashes: 5, nullifiers: 3, privateLogs: 2 } });
check(two.nonRevertible.noteHashes === 4 && two.revertible.noteHashes === 8 && two.revertible.privateLogs === 4,
  'two phases are padded apart, each to its own tranche');
const big = padCounts({ isPrivateOnlyTx: false,
  nonRevertible: { noteHashes: 20, nullifiers: 33, privateLogs: 1 },
  revertible: { noteHashes: 30, nullifiers: 10, privateLogs: 1 } });
let fits = true, kept = true;
for (const k of K) if (big.nonRevertible[k] + big.revertible[k] > 64) fits = false;
if (big.nonRevertible.noteHashes < 20 || big.revertible.noteHashes < 30 || big.nonRevertible.nullifiers < 33 || big.revertible.nullifiers < 10) kept = false;
check(fits, 'two phases together never pass 64 of a kind');
check(kept, 'giving back to fit 64 never goes below the real counts');

const anchor = 1_800_000_000n;
check(defaultExpiry(anchor, anchor + 200_000n, 86400) === anchor + 86400n, 'no lower cap: the expiry is anchor + the full lifetime');
check(defaultExpiry(anchor, anchor + 7_300n, 86400) === anchor + 7_200n, 'a lower cap rounds down to the hour');
check(defaultExpiry(anchor, anchor + 2_000n, 86400) === anchor + 1_800n, 'under an hour rounds down to the half hour');
check(defaultExpiry(anchor, anchor + 900n, 86400) === anchor + 900n, 'under half an hour keeps its second');
let threw = false; try { defaultExpiry(anchor, anchor, 86400); } catch { threw = true; }
check(threw, 'an expiry at the anchor is refused, as the PXE refuses it');

const r = await paddingHook(86400)({ anchorBlockTimestamp: anchor, maxExpirationTimestamp: anchor + 99_999n,
  minSideEffects: { isPrivateOnlyTx: true, noteHashes: 2, nullifiers: 3, privateLogs: 3 } });
check(typeof r.expirationTimestamp === 'bigint' && r.expirationTimestamp === anchor + 86400n && r.sideEffects.noteHashes === 4,
  'the hook returns a bigint expiry and the padded counts');
process.exit(failed ? 1 : 0);
JS

run() { node "$TMP/check.mjs" "$1"; }
cp "$SRC" "$TMP/padding.mjs"
echo "Aztec padding self-test"
run "$TMP/padding.mjs" || { echo "FAIL: the padding hook broke a check above"; exit 1; }

# Each check must be able to fail: break the module one way at a time.
mutate() {
  local name="$1" from="$2" to="$3"
  python3 - "$SRC" "$TMP/m.mjs" "$from" "$to" <<'PY' || { echo "mutation '$name' did not apply"; exit 2; }
import sys; s=open(sys.argv[1]).read(); a,b=sys.argv[3],sys.argv[4]
assert a in s, a; open(sys.argv[2],'w').write(s.replace(a,b,1))
PY
  if run "$TMP/m.mjs" >/dev/null 2>&1; then echo "  mutation '$name' survived: a check is dead"; exit 1; fi
  echo "  mutation '$name' caught"
}
mutate "no padding"            "Math.min(PER_TX, tranche(min[k]))" "min[k]"
mutate "off-tranche"           "TRANCHES.find(t => t >= n) ?? n" "n + 1"
mutate "phases past 64"         "if (a + b > PER_TX) b = Math.max(min.revertible[k], PER_TX - a);
    if (a + b > PER_TX) a = Math.max(min.nonRevertible[k], PER_TX - b);" ""
mutate "below the real count"  "b = Math.max(min.revertible[k], PER_TX - a)" "b = PER_TX - a"
mutate "own expiry"            "if (max >= cap) return cap;" "if (max >= cap) return cap - 60n;"
mutate "no half hour"          "[3600n, 1800n, 1n]" "[3600n, 1n]"
echo "PASS"
