#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# The self-test lock, proven (2026-12-15): two tests from two sessions queue, a
# test inside a batch does not, the exit code and arguments survive, and every
# self-test in the repo carries the guard line. Also runs xcb.sh's own
# --self-test, since that holder is what both locks stand on.
set -euo pipefail
cd "$(dirname "$0")/.."
zmodload zsh/datetime
unset SELFTEST_LOCK_HELD CI
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export SELFTEST_LOCK="$T/lock"
GUARD="$(scripts/selftest-lock.sh --guard)"
die() { print "✗ $1"; exit 1; }

# 1. Every self-test carries the guard, directly under its shebang.
missing() { local f; for f in "$@"; do [[ "$(sed -n 2p "$f")" == "$GUARD" ]] || print -r -- "$f"; done }
gone="$(missing scripts/*-selftest.sh)"
[[ -z "$gone" ]] || die "no lock guard on line 2 (paste \`scripts/selftest-lock.sh --guard\`): $gone"
print '#!/bin/zsh\nexit 0' > "$T/bare-selftest.sh"
[[ -n "$(missing "$T/bare-selftest.sh")" ]] || die "a self-test with no guard was not caught"

# 2. A fake self-test behind the real guard, beside the real lock scripts.
cp scripts/selftest-lock.sh scripts/xcb.sh "$T/"
print -r -- "#!/bin/zsh
$GUARD
sleep 1; print -r -- \"args:\$*\"; exit \${1:-0}" > "$T/fake-selftest.sh"
chmod +x "$T/fake-selftest.sh"
pair() {  # wall time of two at once
  local t0=$EPOCHREALTIME a b
  "$T/fake-selftest.sh" >/dev/null 2>"$T/a.err" & a=$!
  "$T/fake-selftest.sh" >/dev/null 2>"$T/b.err" & b=$!
  wait $a; wait $b; took=$(( EPOCHREALTIME - t0 ))
}
pair; (( took >= 1.9 )) || die "two self-tests ran together (${took}s)"
grep -q "waiting for the self-test lock" "$T/a.err" "$T/b.err" || die "the waiter never said what it waits on"
queued=$took

# 3. Exit code and arguments survive the re-run.
rc=0; out="$("$T/fake-selftest.sh" 7 "two words" 2>/dev/null)" || rc=$?
[[ $rc == 7 && "$out" == "args:7 two words" ]] || die "exit code or arguments lost (rc=$rc, $out)"

# 4. A batch holds the lock once and its tests still run side by side; a
#    nested take would deadlock here, so it is bounded by the clock below.
t0=$EPOCHREALTIME
print -l x x | scripts/selftest-lock.sh xargs -P 2 -I{} "$T/fake-selftest.sh" >/dev/null &
batch=$!
( sleep 8; kill $batch 2>/dev/null ) & dog=$!
wait $batch || die "a batch did not finish (a nested test waited on its own batch)"
kill $dog 2>/dev/null || true
(( EPOCHREALTIME - t0 < 1.9 )) || die "a batch's own tests queued behind each other"

# 5. A batch is narrower beside a build, and full width without one. The fake
#    xargs only reports the width it was given.
print '#!/bin/zsh\nprint -r -- "$2 ${HARNESS_INNER_JOBS:-full}"' > "$T/xargs"; chmod +x "$T/xargs"
width() { PATH="$T:$PATH" SELFTEST_BUILD_LOCK="$T/build" scripts/selftest-lock.sh xargs -P 8 true; }
unset HARNESS_INNER_JOBS
[[ "$(width)" == "8 full" ]] || die "a batch with no build running was narrowed ($(width))"
XCB_LOCK="$T/build" XCB_CMD=sleep scripts/xcb.sh 3 & builder=$!
sleep 1
beside="$(width)"; wait $builder
[[ "$beside" == "4 2" ]] || die "a batch beside a build kept its full width ($beside)"

# 6. Both passes take it round their batch.
for f in scripts/verify.sh scripts/verify-mac.sh; do
  grep -q 'selftest-lock.sh" xargs -P' "$f" || die "$f runs its self-tests outside the lock"
done

scripts/xcb.sh --self-test >/dev/null || die "xcb.sh --self-test failed"
print "✓ self-test lock: queued in ${queued}s, batch side by side, guard on every self-test"
