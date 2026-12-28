#!/bin/zsh
# selftest-lock.sh — one machine-wide lock for self-tests, as xcb.sh is for
# builds (and held by xcb.sh's own flock holder, on a different file).
#
# Why (2026-12-15): three sessions each running self-tests took the Mac to a
# load average of 73 on 8 cores. Each one fans out a `swiftc` per mutation, and
# only `xcodebuild` was queued.
#
# Every `*-selftest.sh` starts with GUARD below, which re-runs the test through
# this script, so however a session starts one it queues. verify.sh and
# verify-mac.sh take the lock ONCE round their whole parallel batch; a test
# started under a holder sees SELFTEST_LOCK_HELD and runs straight away.
#
#   SELFTEST_LOCK_HELD=1  run without the lock (also how a holder marks its children)
#   SELFTEST_BUILD_LOCK=<path>  the build lock to look at (the self-test's own)
#   CI                    set on a hosted runner: no lock, one batch owns the box
#   SELFTEST_LOCK=<path>  a different lock file (selftest-lock-selftest.sh's own)
#   --guard               print the line every self-test carries under its shebang
#
# Not the build lock on purpose: a cold app build would hold every test for
# minutes. So at most one build and one self-test run together.
# Not covered: the python audits (one core, seconds) and swiftc run by hand.

if [[ "${1:-}" == "--guard" ]]; then
  print -r -- '[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"'
  exit 0
fi
(( $# )) || { print -u2 "usage: selftest-lock.sh <command> [args…]"; exit 2; }
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" ]] && exec "$@"

export SELFTEST_LOCK_HELD=1
cmd="$1"; shift
# Beside a build, a batch takes half the cores: the build already runs a
# compiler per core, and both at full width starve each other. Read once, at the
# start, so a batch that began beside a build stays narrow to its end.
if ! /usr/bin/perl -MFcntl=:flock -e 'open(my $f, "+>>", $ARGV[0]) or exit 0; exit !flock($f, LOCK_EX | LOCK_NB)' \
     "${SELFTEST_BUILD_LOCK:-/tmp/casberi-xcodebuild.lock}"; then
  export HARNESS_INNER_JOBS=2
  [[ "$cmd" == xargs && "${1:-}" == -P && "${2:-0}" -gt 4 ]] && { shift 2; set -- -P 4 "$@"; }
fi
XCB_LOCK="${SELFTEST_LOCK:-/tmp/casberi-selftest.lock}" XCB_WHAT="self-test lock" XCB_CMD="$cmd" \
  exec "${0:A:h}/xcb.sh" "$@"
