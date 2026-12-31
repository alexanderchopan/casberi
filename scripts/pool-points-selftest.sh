#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Privacy Pools points: what the engine hands 0xBow's `computePoints`
# (tools/privacy-pools-engine/src/points.js). The formula is the SDK's and is
# not tested here; what is ours is each note's status and when a spent note
# stopped earning. A send's rest stands under the deposit's label from the
# block it was made, so that is when the note before it was spent; a spend
# with no rest, an exit or a note with no time is "unknown" and counts
# nothing, so the total is never above 0xBow's. Then the answer: the total,
# the day's growth and the early-rate multiplier among notes still earning.
#
# `--self-test`: each rule broken in a copy must fail the run.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="tools/privacy-pools-engine/src/points.js"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

cat > "$work/test.mjs" <<'JS'
const { pointsInputs, pointsAnswer } = await import(process.argv[2]);
let failures = 0;
const check = (ok, what) => { if (!ok) { console.log(`  ✗ ${what}`); failures++; } };
const day = 86400n, now = 1_800_000_000n;
const n = (commitment, label, status, daysAgo, value = 10n ** 18n) =>
  ({ commitment, label, tokenId: '0xc246afb23482ff9596e9cee5f1f678efe0eb1ad6', value: value.toString(), status,
     createdAtBlock: daysAgo === null ? null : (now - BigInt(daysAgo) * day).toString() });
const notes = [
  n('0xa1', '0xaa', 'SPENT', 30), n('0xa2', '0xaa', 'SPENT', 10), n('0xa3', '0xaa', 'ACTIVE', 4),
  n('0xb1', '0xbb', 'SPENT', 5),
  n('0xc1', '0xcc', 'PENDING', 2), n('0xd1', '0xdd', 'REJECTED', 2),
  n('0xe1', '0xee', 'EXITED', 9), n('0xe2', '0xee', 'ACTIVE', 1),
  n('0xf1', '0xff', 'ACTIVE', null), n('0xg1', '0xgg', 'ACTIVE', 3, 0n), n('0xh1', '0xhh', 'WEIRD', 3),
];
const by = Object.fromEntries(pointsInputs(notes).map((i) => [i.commitment, i]));
check(by['0xa1']?.spentAt === now - 10n * day, 'a spent note stops when the next rest under its label was made');
check(by['0xa2']?.spentAt === now - 4n * day, 'the rest of a rest stops at the one after it, not the last');
check(by['0xa3']?.spentAt === null && by['0xa3']?.aspStatus === 'approved', 'a held note is still earning');
check(by['0xb1']?.spentAt === 'unknown', 'a spend with no rest is unknown, never still held');
check(by['0xc1']?.aspStatus === 'pending' && by['0xd1']?.aspStatus === 'declined', 'pending and refused deposits say so');
check(by['0xe1']?.spentAt === 'unknown', 'an exit is unknown, since its approval is not read');
check(by['0xf1']?.createdAt === 0n, 'a note with no time goes with none, which the SDK counts nothing for');
check(!('0xg1' in by) && !('0xh1' in by), 'empty notes and unknown states are left out');
check(Object.keys(by).length === 9, 'every other note is counted');

const answer = pointsAnswer({ total: 5n, pointsPerDay: 2n, notes: [
  { status: 'accruing', cohortBps: 60000 }, { status: 'activating', cohortBps: 40000 },
  { status: 'closed', cohortBps: 60000 }, { status: 'unknown-time', cohortBps: 0 }] });
check(answer.total === 5n && answer.pointsPerDay === 2n, 'the total and its day are the SDK\'s');
check(answer.earlyRate?.max === 60000 && answer.earlyRate?.min === 40000, 'the early rate spans the notes still earning');
check(answer.unknown === 1, 'the notes not counted are counted');
check(pointsAnswer({ total: 0n, pointsPerDay: 0n, notes: [{ status: 'accruing', cohortBps: 10000 }] }).earlyRate === null, 'no early rate at 1×');
check(pointsAnswer({ total: 0n, pointsPerDay: 0n, notes: [{ status: 'closed', cohortBps: 60000 }] }).earlyRate === null, 'a closed note sets no early rate');
process.exit(failures ? 1 : 0);
JS

run() { node "$work/test.mjs" "$1"; }

if [[ "${1:-}" == "--self-test" ]]; then
  mutate() {
    local what="$1" from="$2" to="$3"
    cp "$SRC" "$work/points.js"
    perl -0pi -e "s/\Q$from\E/$to/" "$work/points.js"
    cmp -s "$SRC" "$work/points.js" && { print -u2 "✗ the mutation did not apply: $what"; exit 1; }
    if run "$work/points.js" > /dev/null; then print -u2 "✗ not caught: $what"; exit 1; fi
    print "  caught  $what"
  }
  mutate "the last rest, not the next" '(b < a ? b : a)' '(b > a ? b : a)'
  mutate "a spend with no rest counted as held" ": 'unknown';" ": null;"
  mutate "an exit timed by its label" "(exited ? 'unknown' : spentAt(n))" "spentAt(n)"
  mutate "a refused deposit earns" "aspStatus = 'declined'" "aspStatus = 'approved'"
  mutate "an empty note counted" "if (value <= 0n) continue;" ""
  mutate "a closed note sets the early rate" "n.status === 'accruing' || n.status === 'activating'" "n.status !== 'unknown-time'"
  mutate "an early rate at 1×" "max > 10_000" "max >= 10_000"
  exit 0
fi

print "pool-points self-test"
run "$PWD/$SRC" || { print -u2 "✗ the points inputs are wrong"; exit 1; }
print "  ok   spend times, statuses and the answer"
