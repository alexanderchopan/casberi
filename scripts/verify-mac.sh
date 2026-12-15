#!/bin/zsh
# Casberi Mac Catalyst verify — the macOS sibling of verify.sh, and the only
# pass that exercises the Mac build as a RUNNING APP rather than a compile.
#
#   build → cold-launch survival → screen sweep → on-device probes →
#   live-integration probes (warn-only) → perf metrics
#
# Exit 0 = every deterministic check green. Screenshots, logs and perf.txt land
# in scripts/output/mac-<timestamp>/.
#
# Usage: scripts/verify-mac.sh [--build-only]
#   LAUNCH_CYCLES=<n>  cold-launch cycles (default 5, 0 skips)
#   SKIP_LIVE=1        skip the network section entirely (offline runs)
#   SKIP_LOGIC=1       skip the discovered logic self-tests (step 0b) because the
#                      caller already ran the same set. `verify.sh` sets this
#                      on the pass it launches in parallel and NOTHING else
#                      does — see that block's own comment for the argument.
#
# ── Why this can't just be verify.sh with a different -destination ──────────
# verify.sh is `xcrun simctl` end to end: boot, install, launch, screenshot,
# log stream. NONE of that exists for Mac Catalyst — it's a real macOS process,
# not a simulator guest. Everything below is the Mac equivalent, and each
# substitution was measured on 2026-08-01 rather than assumed:
#
#   install        → none. The .app in DerivedData IS the artifact; `open` it.
#   simctl launch  → `open -n` (LaunchServices). Launching the binary directly
#                    (`Casberi.app/Contents/MacOS/Casberi &`) DOES run, and its
#                    NSLog reaches stderr — but the UI never mounts: no
#                    `launchTimer`, no first frame, process alive and idle
#                    forever. A Catalyst app needs the LaunchServices session.
#   log stream     → `open --stderr <path>`. `log stream`/`log show` filtered on
#                    process == "Casberi" captured NOTHING from an `open`-ed
#                    Catalyst app (tried both, twice, zero lines) while the same
#                    NSLog calls landed fine on stderr. So the harness redirects
#                    the process's own stderr and never touches unified logging.
#   simctl io ...  → the app screenshots ITSELF (`-macSnapshot`, RootShell).
#     screenshot     `screencapture` needs a Screen Recording grant, which a
#                    headless nightly cannot click through; a window rendering
#                    its own hierarchy needs no permission at all.
#
# ── Hermetic by construction ───────────────────────────────────────────────
# Every launch passes `-storeScratch YES`. On the simulator the guest sandbox
# isolates a test run for free; on the Mac a DEBUG build shares the REAL app
# group container with the person's installed Casberi. Without scratch, a
# nightly whose schema is ahead of the installed build would forward-migrate
# the daily driver's corpus, and every probe would read (and heal, and delete
# from) real things. Scratch is a throwaway on-disk store per process — a real
# open, so the container-open span stays honest, but nothing shared.
#
# For the same reason the kill pattern below is scoped to THIS DerivedData
# path: a bare `pkill Casberi` would quit the app the person has open.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DD="$HOME/Library/Developer/CasberiMacDD"       # Mac-only, never shared with verify.sh's iOS DD
APP="$DD/Build/Products/Debug-maccatalyst/Casberi.app"
BIN="$APP/Contents/MacOS/Casberi"
# Snapshots land in the APP GROUP container, not the app container. Measured
# from a real LaunchAgent on 2026-08-01: a launchd job reading
# ~/Library/Containers/com.casberi.app/Data is DENIED by TCC ("Operation not
# permitted"), while the group container reads fine. An interactive terminal
# usually holds the app-data grant, which is exactly why the first version of
# this passed by hand every time and failed on the first real nightly.
# The team prefix is required — the unprefixed path simply doesn't exist.
SNAPDIR="$HOME/Library/Group Containers/35428TQK3S.group.com.casberi.app/HarnessSnapshots"
OUT="$ROOT/scripts/output/mac-$(date +%Y%m%d-%H%M%S)"
HIST="$ROOT/scripts/output/perf-history-mac.csv"
CRASHDIR="$HOME/Library/Logs/DiagnosticReports"

# Perf ceilings. Separate history + ceilings from iOS on purpose: these are
# different silicon running a different binary, so a shared baseline would
# make every comparison meaningless in both directions.
#
# The RATIOS are deliberately looser than verify.sh's, from four back-to-back
# runs of identical code on 2026-08-01: launch 190/400/237/378ms and answer
# 1332/2178/3194ms. That is ~2x and ~2.4x of pure run-to-run noise — the
# answer metric ends in an on-device model inference, which is the least
# repeatable thing this app does, and launch varies with whatever else the Mac
# is doing at 03:20. At verify.sh's 140/160 every single night flags a
# REGRESSION, and a nightly that always warns is a nightly nobody reads.
# Memory is the stable one (104–126MB) and keeps a tight ratio.
# Tighten these when there is enough history to know the real distribution;
# the absolute ceilings are what catch a genuine blow-up in the meantime.
LAUNCH_CEIL=900;   LAUNCH_RATIO=200
MEM_CEIL=600;      MEM_RATIO=150
ANSWER_CEIL=12000; ANSWER_RATIO=250

step() { print -P "%F{cyan}▶ $1%f"; }
ok()   { print -P "%F{green}✓ $1%f"; }
warn() { print -P "%F{yellow}⚠ $1%f"; }
fail() { print -P "%F{red}✗ $1%f"; exit 1; }

mkdir -p "$OUT"
# Announced up front, not only in the closing line: a run that FAILS never
# reaches the closing line, so nightly-mac.sh had no run dir to record for
# exactly the nights whose artifacts someone would want to open.
print -r -- "OUTPUT_DIR $OUT"
typeset -a WARNINGS

# ── Launch helpers ─────────────────────────────────────────────────────────
# quit_app: only ever kills a process running from THIS harness's build path,
# so a nightly can't quit the Casberi the person is using.
quit_app() { pkill -f "$DD/Build/Products/Debug-maccatalyst/Casberi.app" 2>/dev/null; sleep 1; }

# launch <logfile> <args...> — cold-launch the Mac app with stderr captured.
# Always scratch-stored and past onboarding; callers add their own probe args.
#
# `-ApplePersistenceIgnoreState YES` (2026-09-25): `quit_app` force-kills, and
# AppKit answers the NEXT launch of an app that "closed unexpectedly" with a
# modal "reopen windows?" alert BEFORE the first frame — so every cycle after
# any failed one timed out with "process alive, frozen at launch", the main
# thread parked in `-[NSPersistentUIRestorer promptToIgnorePersistentState…]`
# → `-[NSAlert runModal]` (sampled). The container's defaults are TCC-walled
# from `defaults write`; the argument domain is not. Harness-only: it changes
# what the person's Mac restores on THEIR launches not at all.
launch() {
  local logfile="$1"; shift
  quit_app
  : > "$logfile"
  open -n "$APP" --stderr "$logfile" --stdout /dev/null \
    --args -storeScratch YES -onboarded YES -ApplePersistenceIgnoreState YES "$@" 2>/dev/null
}

# wait_for <logfile> <extended-regex> <seconds> — poll the captured stderr.
wait_for() {
  local logfile="$1" pattern="$2" limit="$3" i
  for (( i=0; i<limit; i++ )); do
    sleep 1
    grep -Eq "$pattern" "$logfile" 2>/dev/null && return 0
  done
  return 1
}

app_pid() { pgrep -f "$DD/Build/Products/Debug-maccatalyst/Casberi.app" | head -1; }

# ── 0. Static audits (shared with verify.sh, seconds, no build) ────────────
# Run here too so a Mac-only nightly still certifies the whole tree — these
# are the checks that were each made mechanical after a real regression
# shipped (see CLAUDE.md). Cheap enough that duplication beats a gap.
# DISCOVERED rather than listed (2026-08-12), for the reason the self-test
# block below gives and this block proved by drifting: it hand-listed seven audits
# while `verify.sh` ran fifteen, so `cloudkit-schema`, `design-motion`,
# `design-ramp`, `face-ramp`, `localization`, `prd-index`,
# `query-count-signal`, `setup-copy` and `demo-selftest` had NEVER run on this
# platform — nine checks a Mac-only nightly silently skipped while printing
# "static audits ✓". A hand-copied list of the other script's checks is a
# promise to remember, and this repo's own history is that promises to
# remember get forgotten; a glob is a guarantee.
#
# The naming convention IS the registry: `scripts/*-audit.{py,sh}` is picked up
# the day it lands. The three that predate the convention are named explicitly
# below — a new check should be named `*-audit.py` so it needs no line here.
#
# Every audit in the tree accepts `--self-test` (verified 2026-08-12, all 13),
# so it is required of every discovered one rather than being optional: a check
# that cannot demonstrate it catches anything certifies nothing, which is the
# rule the audits themselves are written to.
step "Static audits (all discovered)"
typeset -a AUDIT_FAILS
run_audit() {  # run_audit <path> [--self-test-first]
  local p="$1" name="${1:t}" ; local -a cmd
  case "$p" in
    *.py) cmd=(python3 "$p") ;;
    *)    cmd=("$p") ;;
  esac
  "${cmd[@]}" --self-test >/dev/null 2>&1 || { AUDIT_FAILS+=("$name (its OWN self-test — the check is broken, not the code)"); return; }
  "${cmd[@]}" >/dev/null 2>&1 || AUDIT_FAILS+=("$name")
}
for _a in "$ROOT"/scripts/*-audit.py "$ROOT"/scripts/*-audit.sh; do
  [[ -e "$_a" ]] && run_audit "$_a"
done
# Pre-convention names, each a real audit that simply isn't spelled `*-audit`.
"$ROOT/scripts/catalog-sync.sh" >/dev/null 2>&1 || AUDIT_FAILS+=("catalog-sync.sh")
python3 "$ROOT/scripts/secret-scan-selftest.py" >/dev/null 2>&1 || AUDIT_FAILS+=("secret-scan-selftest.py")
python3 "$ROOT/scripts/demo-selftest.py" --self-test >/dev/null 2>&1 \
  || AUDIT_FAILS+=("demo-selftest.py (its OWN self-test)")
python3 "$ROOT/scripts/demo-selftest.py" >/dev/null 2>&1 || AUDIT_FAILS+=("demo-selftest.py")
(( ${#AUDIT_FAILS} == 0 )) \
  || fail "static audit failed: ${AUDIT_FAILS[*]} — run scripts/<name> for the output"
ok "static audits ($(ls "$ROOT"/scripts/*-audit.py "$ROOT"/scripts/*-audit.sh | wc -l | tr -d ' ') discovered + 3 named)"

# ── 0b. Every logic self-test, DISCOVERED rather than listed (2026-08-12) ───
# This pass ran ZERO of them until today. The list above is hand-copied from
# `verify.sh` and had drifted the way a hand-copied list always does — 27
# self-tests were in the iOS pass and none here, including every sheet anatomy
# shipped on 2026-08-12 and `wallet-viz-selftest.sh`'s ~700 assertions. Worse,
# the drift ran both ways: SEVEN harnesses (`address-safety`, `chatimport`,
# `claudecode`, `cursor-room`, `frontpage`, `keccak256`, `wallet-viz`) were in
# NEITHER pass, so their guards had no build to fail — `address-safety`'s own
# commit message that day claimed "a drift guard that fails the build".
#
# So this globs instead of enumerating: a self-test added tomorrow is covered
# the day it lands, and the only way to be uncovered is to not exist. That is
# the same reasoning `catalog-sync.sh` and `demo-selftest.py` checks D/E were
# built on — this codebase's own history is that written reminders get
# forgotten, so coverage has to be mechanical.
#
# Every one of these is a `swiftc` harness or a static text check: no network,
# no simulator, no device. They are slow (each compiles), which is why they run
# BEFORE the build and after the cheap audits — a broken harness should stop
# the pass before 3 minutes of xcodebuild, not after.
# CONCURRENTLY since 2026-08-19, the same pass that did it for `verify.sh`
# (32.8min → 15.2min there). These are ~600 optimizing `swiftc` runs and they
# ran one at a time on one core of eight; that is the largest single cost in an
# unattended night. Safe as a MEASURED property, not a hope: every harness
# allocates its scratch through `mktemp`, so no two can collide on a path.
#
# `xargs -P`, NOT a hand-rolled `jobs -r` slot loop — job control is OFF in a
# non-interactive zsh, so `jobs -r` reports NOTHING and such a loop degrades
# silently to "launch all of them at once", which on 8 cores thrashes to SLOWER
# than serial while every check still passes. Green, and wrong. That matters
# more here than it did in `verify.sh`: this runs under launchd, where nobody
# is watching the wall clock to notice.
#
# STILL DISCOVERED, never a hand list — this script's own 2026-08-12 ruling,
# and the opposite of `verify.sh`'s: there the comment above each invocation is
# the only record of why a check exists, here the glob is what guarantees a
# harness added today runs tonight.
#
# NO SKIP CACHE, deliberately, and this is the one place that rule is absolute:
# `verify.sh` may trade a re-run for "unchanged since it passed" because someone
# is sitting there, but an unattended green is the one nobody re-reads. The
# nightly exports VERIFY_NO_CACHE=1 for the same reason.
#
# OUTPUT IS KEPT, which it never was. The old loop sent every harness to
# /dev/null and reported bare names, so a failed NIGHT told you which harness
# broke and nothing about how — and re-running it by hand the next morning is
# exactly the "passed standalone every time" dead end `category-fold` cost two
# ~20-minute runs to learn (2026-08-13). At 03:20 there is no one to re-run it.
# ── SKIP_LOGIC: the caller already ran this exact set (PERF, 2026-09-01) ────
# `verify.sh` launches this script in parallel and then runs the SAME 86
# harnesses itself, so from 2026-08-21 every interactive pass has run all of
# them TWICE — 172 executions for 86 checks, both swarms `xargs -P ncpu` on
# the same 8 cores, each slowing the other down. Measured on the 08-31 runs:
# green passes took 38–57min and two overlapping sessions took 2.5h, against
# 3.6min the day the parallel runner landed. The duplication is pure loss:
# these harnesses are PURE and platform-independent by construction (every
# one compiles a Foundation-only file — no UIKit, no simulator, no device),
# so the same bytes give the same verdict whichever pass runs them.
#
# WHAT THIS COSTS, said plainly rather than left to be discovered: `verify.sh`
# runs its loop through the SKIP CACHE, so a harness cached there and skipped
# here runs in NEITHER leg of that pass. That is the cache's own bargain, not
# a new hole — its key is the harness plus every input it names, so a cached
# harness is one whose inputs are byte-identical to a run that passed. Running
# it again here was accidental redundancy, never designed coverage.
#
# THE UNATTENDED PASSES ARE UNTOUCHED, which is the whole safety argument:
# `nightly-mac.sh` invokes this script DIRECTLY and sets nothing, so the
# nightly still runs all 86 uncached, and CI runs them uncached on every push
# (.github/workflows/logic-selftests.yml). Only the pass with a person sitting
# in front of it takes the shortcut.
LOGIC_SKIPPED=0
if [[ "${SKIP_LOGIC:-0}" == "1" ]]; then
  # Recorded in the SUMMARY as well as printed, for the reason SKIP_LIVE is:
  # a ledger row that reads exactly like a full pass while 86 checks never ran
  # is the silent-coverage-gap this repo bans everywhere else.
  LOGIC_SKIPPED=1
  warn "logic self-tests skipped (SKIP_LOGIC=1 — the launching verify.sh runs the same 86)"
else
step "Logic self-tests (all $(ls "$ROOT"/scripts/*-selftest.sh | wc -l | tr -d ' ') discovered, up to $(sysctl -n hw.ncpu 2>/dev/null || print 4) at once)"
typeset -a SELFTEST_FAILS
export MST_OUT="$OUT"
# A harness may fan its OWN mutations out concurrently (wallet-rooms,
# once frames-tx). Nested at full width that is ncpu x ncpu —
# 64 `swiftc` on 8 cores against 16 GB — and the failure mode is memory pressure
# and swap, which reads as the machine hanging rather than as a slow test. Three
# keeps the tail of this swarm (one long harness alone on one core, which is
# what those ports exist to fix) genuinely parallel without letting the head of
# it oversubscribe by eight. Unset when a harness is run on its own, where it
# should take the whole machine.
export HARNESS_INNER_JOBS=3
# LONGEST FIRST (PERF, 2026-09-05). `xargs -P` starts jobs in the order it is
# fed them, and a GLOB feeds them alphabetically — so the longest harness in
# the suite, named late in the alphabet, started near the end and ran alone for the last two
# minutes while seven cores idled (measured: 739s wall, the last 127s of it one
# harness). The cost model is each harness's own last recorded wall time, kept
# beside `verify.sh`'s skip stamps and refreshed by whichever pass ran it; a
# harness with no record yet sorts last, which costs at most a little ordering.
# This loop stays a GLOB — a harness added today must still run tonight.
_MST_DUR="${VERIFY_CACHE_DIR:-$HOME/Library/Caches/casberi-verify/harness}/durations"
mkdir -p "$_MST_DUR" 2>/dev/null || true
export MST_DUR="$_MST_DUR"
{ for _st in "$ROOT"/scripts/*-selftest.sh; do
    _b="${_st:t:r}"; _sec=0
    [[ -f "$_MST_DUR/$_b" ]] && _sec="$(<"$_MST_DUR/$_b")"
    printf '%s\t%s\n' "$_sec" "$_st"
  done | sort -rn -k1,1 | cut -f2- } \
  | "$ROOT/scripts/selftest-lock.sh" xargs -P "$(sysctl -n hw.ncpu 2>/dev/null || print 4)" -I{} zsh -c '
      s="$1"; b="${s:t:r}"
      # Wall time per harness, so growth is visible the week it lands rather
      # than when a pass crosses an hour. `zsh/datetime` because macOS `date`
      # has no sub-second format; the module load is per-child and cheap.
      zmodload zsh/datetime 2>/dev/null
      t0=$EPOCHREALTIME
      "$s" > "$MST_OUT/selftest-$b.log" 2>&1
      rc=$?
      printf "%.1f\n" $(( EPOCHREALTIME - t0 )) > "$MST_OUT/selftest-$b.sec"
      # …and beside the skip stamps, so the NEXT pass on this machine — either
      # pass — can start the long ones first. Written whatever the verdict: a
      # harness that failed slowly should still start early.
      [[ -n "${MST_DUR:-}" ]] && printf "%.1f\n" $(( EPOCHREALTIME - t0 )) > "$MST_DUR/$b" 2>/dev/null
      print $rc > "$MST_OUT/selftest-$b.rc"
      exit 0
    ' _ {}
# Collected in glob order so a failing night reads the same way twice.
for _st in "$ROOT"/scripts/*-selftest.sh; do
  _b="${_st:t:r}"
  _rc=$(<"$OUT/selftest-$_b.rc" 2>/dev/null) || _rc=99   # no rc file = never ran
  if [[ "$_rc" != 0 ]]; then
    SELFTEST_FAILS+=("${_st:t}")
    print -P "%F{red}✗ ${_st:t} (rc=$_rc) → $OUT/selftest-$_b.log%f"
    tail -20 "$OUT/selftest-$_b.log" 2>/dev/null | sed 's/^/    /'
  fi
done
(( ${#SELFTEST_FAILS} == 0 )) \
  || fail "logic self-test failed: ${SELFTEST_FAILS[*]} — logs above, and in $OUT"
ok "logic self-tests"
# The slowest few, always — a total with no breakdown tells you to panic, not
# what to do (prd §257's lesson, applied to the test suite itself).
# NO `| head`: `head` leaving early kills `sort` with SIGPIPE (141), which
# `pipefail` promotes to the pipeline's status — the same race this repo
# already records for `cmd | grep -q X`, and size-dependent, so it passes on an
# idle machine. Sort into an array and slice it instead.
typeset -a _rows
_rows=( ${(f)"$(for _f in "$OUT"/selftest-*.sec(N); do
                  print -r -- "$(<$_f) ${${_f:t:r}#selftest-}"
                done | sort -rn)"} )
if (( ${#_rows} )); then
  print -r -- "  slowest harnesses:"
  for _r in ${_rows[1,8]}; do printf '    %6.1fs  %s\n' "${_r%% *}" "${_r##* }"; done
fi
fi

# ── 1. Build ───────────────────────────────────────────────────────────────
step "Building Casberi (Mac Catalyst, derivedData: $DD)"
"$ROOT/scripts/tdlib.sh"   # TDLib (prd §1575): linked from the cache, built once
"$ROOT/scripts/xcb.sh" -project "$ROOT/Casberi/Casberi.xcodeproj" -scheme Casberi \
  -destination 'platform=macOS,variant=Mac Catalyst' \
  -derivedDataPath "$DD" build -quiet 2>&1 | grep -E "error:" | head -20
# Gate on xcodebuild's OWN exit, not just the bundle's existence (2026-08-01):
# an incremental dir keeps yesterday's bundle around, so a broken build would
# otherwise sail through and every later step would certify a STALE binary.
(( pipestatus[1] == 0 )) || fail "xcodebuild failed (errors above) — the bundle at $APP is stale, not current"
[[ -d "$APP" ]] || fail "build produced no app bundle at $APP"
ok "build"

[[ "${1:-}" == "--build-only" ]] && { print -P "%F{green}✓ build-only → $APP%f"; exit 0; }

# ── 2. Cold-launch survival ────────────────────────────────────────────────
# The first-frame stack-overflow class (CLAUDE.md: 2026-07-10 / 07-13 / 07-15)
# is intermittent, so one green launch proves nothing. Mac Catalyst runs the
# same deep SwiftUI tree under the same 8MB `-stack_size` flag, and the eager
# head is if anything DEEPER here (the pane layout adds a level), so the class
# applies — it has simply never been checked on this platform until now.
CYCLES=${LAUNCH_CYCLES:-5}
if (( CYCLES > 0 )); then
  step "Cold-launch survival ($CYCLES cycles)"
  IPS_BEFORE=$(find "$CRASHDIR" -maxdepth 1 -name 'Casberi-*.ips' 2>/dev/null | wc -l | tr -d ' ')
  for (( i=1; i<=CYCLES; i++ )); do
    launch "$OUT/launch-$i.log"
    if ! wait_for "$OUT/launch-$i.log" 'launchTimer init→ready [0-9]+ms' 20; then
      if [[ -n "$(app_pid)" ]]; then
        quit_app
        fail "cold-launch cycle $i: no first frame in 20s, process alive — frozen at launch (see $OUT/launch-$i.log)"
      else
        fail "cold-launch cycle $i: process died before first frame — the launch-crash class (check $CRASHDIR)"
      fi
    fi
  done
  quit_app
  IPS_AFTER=$(find "$CRASHDIR" -maxdepth 1 -name 'Casberi-*.ips' 2>/dev/null | wc -l | tr -d ' ')
  (( IPS_AFTER > IPS_BEFORE )) && fail "launch loop passed but $((IPS_AFTER - IPS_BEFORE)) new crash report(s) in $CRASHDIR"
  ok "cold-launch survival ($CYCLES/$CYCLES)"
fi

# ── 2b. The app group is real (2026-08-18) ─────────────────────────────────
# THE GAP THAT SHIPPED 22 BROKEN MAC BUILDS. Every one of them fell all the way
# down `SharedStore.containerWithFallback`'s ladder to the EPHEMERAL in-memory
# store, because macOS grants the app group TEAM-PREFIXED and the container was
# asked for by the unprefixed id (see `SharedStore.containerGroupID`). Nothing a
# Mac user saved survived a relaunch.
#
# Nothing above could see it. The build is clean, the app launches, paints, and
# behaves correctly for one session — persistence is the only casualty, and no
# step here relaunches and looks for what the last one wrote. Worse, step 2's
# `-storeScratch YES` (which every `launch` passes, and must keep passing —
# without it a DEBUG run forward-migrates the REAL corpus of whoever is running
# the harness) opens a store at a temp path and never touches the group
# container at all. The one broken path was the one path never exercised.
#
# So this probes the group container DIRECTLY rather than dropping the scratch
# flag: the group id and its URL don't depend on which store file is opened, so
# the check is faithful without ever putting a real corpus at risk. The app
# writes and deletes one empty file there — proving the grant instead of
# inferring it from a path that merely looks right, which is the entire trap
# (the ungranted path is a perfectly well-formed URL until something writes).
step "App group container is granted and writable"
GROUP_LOG="$OUT/groupprobe.log"
launch "$GROUP_LOG" -groupProbe YES
if ! wait_for "$GROUP_LOG" 'groupProbe\| id=' 20; then
  quit_app
  fail "group probe never reported (see $GROUP_LOG)"
fi
quit_app
GROUP_LINE=$(grep -o 'groupProbe| .*' "$GROUP_LOG" | head -1)
if [[ "$GROUP_LINE" != *"writable=YES"* ]]; then
  fail "app group container NOT writable — the store will fall back to an in-memory container and nothing will persist: $GROUP_LINE"
fi
ok "app group container ($GROUP_LINE)"

# ── 2c. A Connect actually opens (2026-08-18) ──────────────────────────────
# App Review 2.1(a), build 363: tapping Connect on a catalog card crashed the
# app instantly. `ConnectFormSheet` opens with a REQUIRED
# `@Environment(BridgeStore.self)`, a sheet is built in its own hosting
# controller, and the shell's environment injections did not reach it — so the
# read trapped at mount ("No Observable object of type BridgeStore found")
# before a frame was drawn. `raisedByConnect` is true for every destination but
# the wallet, so this was EVERY setup bridge in the catalog, on the first
# Connect anyone tapped.
#
# Nothing here could see it, and the reason is worth keeping: `-openSetup`
# reaches that screen by `route.pushBridge`, while the button reaches it by
# `route.openSetup`, which RAISES it. The screen sweep opened the pushed copy,
# screenshotted it, and passed — proving the screen and never the presentation.
# So this step uses `-connectTap`, the door a person actually takes: since prd
# §1234 that is an unconnected app's Add row in Sources › Apps (`SettingsHome`,
# `offerRow` → `route.openSetup`), and the hook lives beside it. 111c5512
# deleted it with the Apps screen and this step failed every pass until it
# came back.
#
# RSS deliberately, not an Apple bridge: it is a plain setup form with no
# system permission behind it, so a failure here is the presentation and only
# the presentation. The reviewer's card happened to be Apple Notes; the bug
# never was.
# **What this proves on Mac CHANGED on 2026-08-20, and the grep had to change
# with it.** `raisedByConnect` is false for everything on Catalyst now (see
# `BridgeRouter.Destination`), so `route.openSetup` pushes the form into the
# navigation stack instead of raising it as a sheet. Two consequences, both
# worth stating rather than discovering:
#
#   • The 2.1(a) trap this step was built for CANNOT occur on that door — a
#     push inherits the stack's environment, and the bug was a sheet's own
#     hosting controller not inheriting it. The step is kept anyway because
#     its real lesson was "exercise the door a PERSON takes, not the one a
#     probe can reach"; that lesson outlives the presentation it was learned
#     from, and the iOS side still raises.
#   • The probe's own log line no longer says "raising" on Mac — it names the
#     door it took. Matching the bare marker rather than the verb is what
#     keeps this honest in BOTH directions: a build from before that change
#     still says "raising" and still matches, and a stale grep for "raising"
#     would otherwise have gone green on Mac while describing a presentation
#     that no longer happens.
step "Connect opens its form without crashing"
CONNECT_LOG="$OUT/connect.log"
launch "$CONNECT_LOG" -deeplink casberi://account -connectTap "RSS"
if ! wait_for "$CONNECT_LOG" 'connectTap\|' 20; then
  quit_app
  fail "connect probe never fired (see $CONNECT_LOG)"
fi
# The trap is synchronous with the presentation, so a moment after the raise is
# enough — and the process being GONE is the finding, not a log line.
sleep 3
if [[ -z "$(app_pid)" ]]; then
  fail "app DIED opening the connect form — every setup bridge's Connect is broken (see $CONNECT_LOG)"
fi
if grep -q "Fatal error" "$CONNECT_LOG"; then
  quit_app
  fail "connect form raised a Swift fatal error: $(grep -m1 'Fatal error' "$CONNECT_LOG")"
fi
quit_app
ok "connect form opens (RSS)"

# ── 2d. Every account detail sheet opens without crashing (2026-09-21) ─────
# Tapping ANY row in Accounts → Settings that opens an `AccountDetailSheet`
# killed the Mac app instantly — Notifications, Agents on this Mac, Data —
# on the shipped 1.0.30 (631) as well as on a dev build. EXC_BREAKPOINT on
# the main thread, and the message under it is 2c's, word for word: "No
# Observable object of type BridgeStore found".
#
# It is the SAME class as the connect form above and it still shipped, which
# is the part worth keeping. Two reasons nothing here could see it:
#
#   • **iOS is unaffected**, so every gate that runs on the simulator is
#     green. `verify.sh`'s screen sweep opens `-accountDetail data` and
#     passes. On Catalyst the sheet's own `PresentationHostingController`
#     evaluates the content's presentation preference (`bridgedPresentation`
#     — which nested sheet or dialog the content wants) in a graph the
#     presenter's `.environment(…)` has not reached, and the required read
#     traps there. A platform-only crash needs a platform-only gate.
#   • **`-accountDetail` appeared in neither verify script.** It has existed
#     as a screenshot hook since the sheet did; nothing ever asserted with it.
#
# Every case, derived from the enum rather than remembered — a fourth case
# added tomorrow fails this step until it is swept, which is the whole point
# of listing them here instead of trusting a comment.
step "Account detail sheets open without crashing"
DETAIL_FILE="$ROOT/Casberi/Casberi/Screens/AccountDetailSheet.swift"
DETAIL_SWEPT=(data notifications licenses)   # mcp left with the ask (prd §1047); licenses since §1508
DETAIL_DECLARED=($(awk '/^enum AccountDetail/{f=1} f && /^    case /{print $2} f && /^}/{exit}' "$DETAIL_FILE"))
if [[ "${(j:,:)${(o)DETAIL_SWEPT}}" != "${(j:,:)${(o)DETAIL_DECLARED}}" ]]; then
  fail "AccountDetail cases swept here (${(j:, :)DETAIL_SWEPT}) do not match the enum (${(j:, :)DETAIL_DECLARED}) — add the new case to DETAIL_SWEPT in this script"
fi
for DETAIL_CASE in $DETAIL_SWEPT; do
  DETAIL_LOG="$OUT/detail-$DETAIL_CASE.log"
  # `casberi://settings` is the door a person takes; the hook then opens the
  # row's sheet from `SettingsRows`' own onAppear, which is the presentation
  # that broke. The marker is logged by the SHEET (`AccountDetailSheet`'s
  # onAppear), so it cannot be produced by a flag that was set and never drawn.
  launch "$DETAIL_LOG" -deeplink casberi://settings -accountDetail "$DETAIL_CASE"
  if ! wait_for "$DETAIL_LOG" "accountDetail\| $DETAIL_CASE" 20; then
    if grep -q "Fatal error" "$DETAIL_LOG"; then
      quit_app
      fail "the '$DETAIL_CASE' detail sheet crashed the app: $(grep -m1 'Fatal error' "$DETAIL_LOG")"
    fi
    quit_app
    fail "account detail '$DETAIL_CASE' never mounted in 20s (see $DETAIL_LOG)"
  fi
  # The trap is synchronous with the presentation, so a moment after the
  # mount is enough — and the process being GONE is the finding.
  sleep 2
  if [[ -z "$(app_pid)" ]]; then
    fail "app DIED opening the '$DETAIL_CASE' detail sheet — that row in Accounts → Settings is a crash (see $DETAIL_LOG)"
  fi
  if grep -q "Fatal error" "$DETAIL_LOG"; then
    quit_app
    fail "the '$DETAIL_CASE' detail sheet raised a Swift fatal error: $(grep -m1 'Fatal error' "$DETAIL_LOG")"
  fi
  quit_app
  ok "account detail sheet: $DETAIL_CASE"
done

# ── 3. Screen sweep ────────────────────────────────────────────────────────
# The app renders its own key window (see the `-macSnapshot` rationale above)
# into its container tmp; we copy each PNG out and prove it's a real frame.
# A window that mounted but painted nothing still writes a valid PNG, so the
# size floor is the actual check — a blank 1024pt window compresses tiny.
sweep() {  # sweep <name> <launch-args...>
  # Split across two `local` lines on purpose: zsh expands every word on a
  # `local` line before it assigns any of them, so a same-line `log=…$name…`
  # reads an unset `name` and trips `set -u`.
  local name="$1"; shift
  local log="$OUT/sweep-$name.log"
  # No pre-clear of the destination: the harness has READ but not WRITE access
  # to the group container, so `rm` there fails. Freshness comes from waiting
  # on THIS run's own "wrote" line below — the app overwrites in place.
  launch "$log" "$@" -macSnapshot "$name" -snapshotDelay 4
  if ! wait_for "$log" "macSnapshot: wrote" 20; then
    quit_app
    fail "screen sweep '$name': no snapshot in 20s (see $log)"
  fi
  quit_app
  [[ -f "$SNAPDIR/$name.png" ]] || fail "screen sweep '$name': snapshot logged but no file at $SNAPDIR"
  cp "$SNAPDIR/$name.png" "$OUT/$name.png" \
    || fail "screen sweep '$name': cannot read the snapshot (TCC? see $SNAPDIR)"
  local bytes=$(stat -f%z "$OUT/$name.png" 2>/dev/null)
  : ${bytes:=0}
  (( bytes > 20000 )) || fail "screen sweep '$name': ${bytes}B PNG — window mounted but painted nothing"
  ok "$name (${bytes}B)"
}
# `casberi://home` and `casberi://feed` land on the SAME screen — the tab bar
# died in 0764ee3 and the app opens on the All feed, so sweeping both produced
# two byte-identical PNGs (verified by md5, 2026-08-01) and flattered the
# coverage count. These four are distinct surfaces, and the feed is seeded so
# its shot proves ROWS render rather than only the empty state that `home`
# already covers.
step "Screen sweep"
sweep home     -deeplink "casberi://home"
sweep feed     -seedThing "Bluesky:0" -deeplink "casberi://feed"
sweep composer -openComposer YES
sweep apps     -deeplink "casberi://account"
sweep settings -deeplink "casberi://settings"
# The demo banner (`Screens/DemoBanner.swift`) had never been rendered on Mac
# before this row existed — its Catalyst padding branch (`topInset`'s
# `isMacCatalystApp` check) was written and verified only against the iOS
# Simulator. `-demoEnter YES` (2026-08-07) is release-gated correctly;
# `-onboarded YES` is already global (see `launch()` above) so no cover blocks
# it. 4s of settle (the same `-snapshotDelay` every other sweep row gets) may
# be tight for a pour that measures ~1.8s on the simulator plus Catalyst's own
# slower first frame — widen it here first if this row starts failing before
# assuming the banner itself regressed.
#
# The snapshot proves a window painted. The step below proves WHAT it painted,
# which is a different claim and the one that matters for a first run.
sweep demo     -demoEnter YES -deeplink "casberi://feed"

# ── 3b. The demo actually pours, on THIS platform (2026-08-17) ─────────────
# Until this step the Mac's entire demo assurance was the >20KB PNG above, and
# a skeleton feed clears 20KB easily — so a pour that landed nothing, or died
# after two chunks, read as a pass. That is the surface a first-time Mac user
# meets before anything else in the product.
#
# **Why this is a pour gate rather than verify.sh's six demo gates ported.**
# `-storeScratch YES` (mandatory here — a Mac DEBUG build otherwise shares the
# REAL app-group container with the installed app) gives each RUN its own
# store, keyed per PID. On the simulator the guest sandbox isolates the whole
# pass for free, so verify.sh can pour once and then spend fourteen separate
# launches probing room heads against that same corpus. Here launch two opens
# an empty store. Room-head coverage would need the pour repeated inside every
# one of those launches, racing each probe's own delay against a chunked pour
# — a flaky gate, which is the one thing the audits in this repo refuse to be.
# It stays iOS-only on purpose, and this is the note saying so rather than a
# silent gap.
#
# What CAN be proven in one launch is proven: the pour finishes, it lands a
# real corpus rather than a handful of rows, the mode is genuinely active, and
# the seats registered. `-demoProbe` reports once the pour is no longer
# outstanding (3s minimum, 90s ceiling — 2026-09-06; a fixed 3s read 84 on a
# Mac still landing rows and failed this gate on a healthy tree), which is what
# lets one launch carry both halves.
# **It gates on the CORPUS, not on `poured` — measured 2026-08-17, and the
# obvious gate was wrong.** A first cut waited for `demoMode: poured N` and
# required N >= 250. Run against a real Mac build it read `poured 0 rows`
# beside `things=548`, and both numbers were correct: this is a DEBUG build,
# so `DemoSeedAll.seedIfNeeded` had already laid the whole table down at
# launch, leaving `-demoEnter`'s chunked pour correctly with nothing to do
# (it dedupes on `sourceRef`). `poured 0` is the HEALTHY answer on this
# platform, so a gate demanding otherwise fails every night on a working app —
# the flaky-gate class, arrived at from the opposite direction.
#
# What is asserted instead is the state a person would actually meet: rows are
# there, the mode is on, the seats registered. That holds whichever path put
# the rows down, which is the property a gate wants.
#
# Note `hasSeen`/`pending` live in UserDefaults, which is NOT per-PID and so
# persists across runs on this platform even though the STORE does not. That
# asymmetry is why this step never asserts on them.
step "Demo furnishes the Mac"
DEMO_LOG="$OUT/demo-pour.log"
launch "$DEMO_LOG" -demoEnter YES -demoProbe YES
# 110, not 45: the probe waits for the pour (3s floor, 90s ceiling) before it
# reports, so the listener has to outlast the ceiling or it times out on a
# healthy pour.
if ! wait_for "$DEMO_LOG" "demoProbe\| seats=" 110; then
  quit_app
  fail "demo probe never reported on Mac in 45s (see $DEMO_LOG) — the first thing a new Mac user sees"
fi
quit_app
DEMO_ROWS=$(grep -Eo "demoProbe\| active=[A-Z]+ hasSeen=[A-Z]+ pending=[A-Z]+ things=[0-9]+" "$DEMO_LOG" \
            | grep -Eo "things=[0-9]+" | grep -Eo "[0-9]+" | tail -1)
DEMO_SEATS=$(grep -Eo "demoProbe\| seats=[0-9]+" "$DEMO_LOG" | grep -Eo "[0-9]+" | tail -1)
: ${DEMO_ROWS:=0}; : ${DEMO_SEATS:=0}
# FLOORS, not exact counts — the seed grows constantly, and a gate pinned to a
# number is one somebody edits every week until they stop reading it. Both sit
# well under what a furnished demo measures (~400+ rows, ~82 seats), so only a
# real collapse trips them.
(( DEMO_ROWS >= 250 )) \
  || fail "demo corpus is only $DEMO_ROWS things on Mac (want >=250) — see $DEMO_LOG"
(( DEMO_SEATS >= 50 )) \
  || fail "demo registered only $DEMO_SEATS seats on Mac (want >=50) — see $DEMO_LOG"
grep -q "demoProbe| active=YES" "$DEMO_LOG" \
  || fail "demo rows landed but the mode is not active on Mac — see $DEMO_LOG"
ok "demo furnished ($DEMO_ROWS things, $DEMO_SEATS seats, mode active)"

# ── 3c. The store's own footing on THIS platform (prd §607) ────────────────
# The one thing about iCloud sync a Mac pass can prove deterministically, and
# it is the thing that broke: **does the app-group container actually
# resolve?**
#
# iOS grants `group.com.casberi.app` unprefixed and macOS grants it
# TEAM-PREFIXED, and `containerURL(forSecurityApplicationGroupIdentifier:)`
# does not resolve one spelling to the other — handed the wrong one it returns
# a perfectly real-looking URL to a directory the sandbox never granted. Both
# rungs of `containerWithFallback`'s ladder then throw and the Mac app runs on
# the EPHEMERAL in-memory store: nothing a Mac user saves survives a relaunch,
# with no symptom at launch and nothing in any log. That shipped, and ran for
# weeks. Every gate in this file was green throughout, including this script's
# five screenshots, because a screen paints identically over an in-memory
# store.
#
# **The group read is independent of which store was opened**, which is what
# makes this safe: `-syncProbe` asks `FileManager` directly, so the run keeps
# `-storeScratch YES` and never touches the person's real corpus. That
# mandatory flag is exactly why no earlier gate could see this — every launch
# here bypasses the group container by design.
#
# STATED CEILING, because a gate that implies more than it proves is worse
# than none: this proves the container RESOLVES. It does not prove the mirror
# engages, that a row ever crossed, or that the CloudKit schema is deployed —
# all three need a real iCloud account and a real container, which an
# unattended run cannot have deterministically. The remaining facts are
# REPORTED here, never gated, so a person reading a night's log can see them.
step "Store footing"
SYNC_LOG="$OUT/sync.log"
launch "$SYNC_LOG" -syncProbe YES
if ! wait_for "$SYNC_LOG" "syncProbe\| trayLine=" 30; then
  quit_app
  fail "sync probe never reported on Mac in 30s (see $SYNC_LOG)"
fi
quit_app
grep -q "syncProbe| group=.* resolved=YES" "$SYNC_LOG" \
  || fail "the app-group container did NOT resolve on this Mac — the app is running on an ephemeral store and nothing a Mac user saves survives a relaunch (see $SYNC_LOG)"
# Reported, never gated — see the ceiling above.
grep -Eo "syncProbe\| (wants|trapMarker|setup|liveError|trayLine)=.*" "$SYNC_LOG" \
  | sed 's/^/    /' || true
ok "app-group container resolves (mirror engagement NOT proven — needs a real account)"

# ── 4. On-device end-to-end (deterministic — these gate the run) ───────────
# Everything here is local: no network, no keys, no credits. A failure is a
# real regression, so these hard-fail. `-seedThing` lands a real Thing through
# the real ingest path first, so the answer/find probes retrieve against a
# non-empty corpus instead of exercising only the empty branch.
step "On-device probes"

probe() {  # probe <name> <success-regex> <timeout> <args...>
  local name="$1" pattern="$2" limit="$3"; shift 3
  local log="$OUT/probe-$name.log"
  launch "$log" "$@"
  if wait_for "$log" "$pattern" "$limit"; then
    quit_app; ok "$name"
  else
    quit_app; fail "$name probe produced no result in ${limit}s (see $log)"
  fi
}

# Answer path: retrieve → on-device compose → doc. Seeded first so the
# retriever has something to find; the model is cold, hence the wide window.
probe answer 'answerProbe\(.+\) [0-9]+ms' 60 \
  -seedThing "Bluesky:0" -answerProbe "what did I save" -probeDelay 6

# The Mac activation door (2026-08-01). Catalyst never delivers the launch
# scenePhase transition, so RootShell routes activation through
# `didBecomeActiveNotification` (+ a `.task` fallback). Before that fix, NO
# Mac process ever ran the foreground block — no bridge refresh, no whisper,
# no pane brief — and every sweep still passed, because nothing asserted the
# block ran. This does: the span only logs from inside the block itself, and
# the answer probe's process lives long past the 800ms deferral, so absence
# is a regression, not a race.
grep -q 'timed=refreshAllConnected' "$OUT/probe-answer.log" \
  || fail "activation work never ran — RootShell's Mac activation door (handleActivation) is dead again, so bridge refresh and the pane brief are too"
ok "activation door (refreshAllConnected span present)"

# Find: the composer's deterministic door (prd §215) — no model is reached,
# so a slow/absent model can't mask a retrieval regression here. Two details
# make this a real assertion rather than a smoke test: the hook is gated on
# `isOpen`, so it needs `-openComposer YES` or it silently never fires; and
# the query matches the seeded thing's own title ("Ring demo"), so the
# success pattern can demand a populated `Row(...)`. Searching a word the
# corpus doesn't contain would pass on "Nothing matches anymore." forever.
probe find 'findDoc\|.*Row\(' 30 \
  -seedThing "Bluesky:0" -openComposer YES -findProbe "Ring"

# The Today brief and the Shortcuts "Search/Ask Casberi" matcher had probes
# here (`-todayProbe`, `-intentProbe`) until both went with the ask
# (2026-10-01).

# ── 5. Live integrations (network — WARN-ONLY, never gates) ───────────────
# Same contract as scripts/live-integrations.sh: a third-party hiccup must
# never fail a build, and nothing here spends a metered credit. Every probe
# below is keyless by construction — the Alchemy-backed ones (-holdingsProbe,
# -portfolioProbe, -peerProbe, -approvalProbe, -prepareProbe) are deliberately
# absent, and adding one would put a bill on the nightly.
LIVE_SKIPPED=0
if [[ "${SKIP_LIVE:-0}" == "1" ]]; then
  # Recorded, not just printed. A skip is an operator's choice rather than a
  # failure, so it isn't a warning — but a ledger row that reads exactly like
  # a full pass while three checks never ran is the silent-coverage-gap this
  # repo bans everywhere else.
  LIVE_SKIPPED=1
  warn "live integrations skipped (SKIP_LIVE=1)"
else
  step "Live integrations (warn-only, keyless)"
  # A probe that ANSWERED is not a probe that SUCCEEDED: every hook here logs
  # its own honest miss ("FAILED", "handled=NO") rather than staying silent,
  # so matching the line alone would score an outage as green. Wait for the
  # line, then read it.
  live() {  # live <name> <line-regex> <timeout> <args...>
    local name="$1" pattern="$2" limit="$3"; shift 3
    local log="$OUT/live-$name.log"
    launch "$log" "$@"
    if ! wait_for "$log" "$pattern" "$limit"; then
      quit_app; warn "$name did not answer in ${limit}s (see $log)"
      WARNINGS+=("live: $name (no answer)"); return
    fi
    quit_app
    if grep -E "$pattern" "$log" | grep -Eq 'FAILED|handled=NO'; then
      warn "$name answered with an honest failure (see $log)"
      WARNINGS+=("live: $name (failed)")
    else
      ok "$name reachable"
    fi
  }
  # A real feed sync end to end: fetch → parse → land Things.
  live rss       'RSS probe:'      40 -rssFeed "https://hnrss.org/frontpage"
  # Link enrichment reading a page's own <head>.
  live linktitle 'LinkTitle probe:' 30 -linkTitleProbe "https://apple.com"
  # oEmbed: the allowlisted-host path that gives a saved link a real face.
  live oembed    'oembedProbe'      30 -oembedProbe "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
fi

# ── 6. Perf ────────────────────────────────────────────────────────────────
# One cold launch drives all three metrics, mirroring perf.sh's shape so the
# two platforms' numbers are gathered the same way. REPORTS, never gates.
# Seeded on purpose: against the empty scratch corpus the answer path
# short-circuits with nothing to retrieve and logged a meaningless 15ms
# (measured 2026-08-01) — a number that would have "improved" on any
# regression that broke retrieval. One seeded Thing makes the probe actually
# compose.
step "Perf pass"
PERFLOG="$OUT/perf-stream.log"
launch "$PERFLOG" -seedThing "Bluesky:0" -deeplink casberi://home \
  -answerProbe "what did I save about Ring" -probeDelay 5
sleep 3
MEM_MB="n/a"
PID=$(app_pid)
if [[ -n "$PID" ]]; then
  RSS_KB=$(ps -o rss= -p "$PID" 2>/dev/null | tr -d ' ')
  [[ "$RSS_KB" == <-> ]] && MEM_MB=$(( RSS_KB / 1024 ))
fi
wait_for "$PERFLOG" 'answerProbe\(.+\) [0-9]+ms' 60
quit_app

num() { grep -o '[0-9]\+ms' | grep -o '[0-9]\+' | head -1; }
LAUNCH_MS=$(grep 'launchTimer' "$PERFLOG" 2>/dev/null | num); : ${LAUNCH_MS:=n/a}
ANSWER_MS=$(grep 'answerProbe(' "$PERFLOG" 2>/dev/null | num); : ${ANSWER_MS:=n/a}

PREV_LAUNCH=n/a; PREV_MEM=n/a; PREV_ANSWER=n/a
if [[ -f "$HIST" ]]; then
  LAST=$(grep -v '^timestamp' "$HIST" | tail -1)
  if [[ -n "$LAST" ]]; then
    PREV_LAUNCH=$(echo "$LAST" | cut -d, -f2)
    PREV_MEM=$(echo "$LAST" | cut -d, -f3)
    PREV_ANSWER=$(echo "$LAST" | cut -d, -f4)
  fi
fi

typeset -a FLAGS
line() {  # line <name> <unit> <cur> <prev> <ceil> <ratio>
  local name=$1 unit=$2 cur=$3 prev=$4 ceil=$5 ratio=$6 msg
  if [[ "$cur" != <-> ]]; then
    FLAGS+=("$name not captured"); print -r -- "  $name: n/a (not captured)"; return
  fi
  msg="  $name: ${cur}${unit}"
  if [[ "$prev" == <-> ]]; then
    local pct=$(( cur * 100 / prev ))
    msg+="  (prev ${prev}${unit}, ${pct}%)"
    (( pct > ratio )) && { FLAGS+=("$name +${pct}% vs prev (${prev}→${cur}${unit})"); msg+="  ⚠REGRESSION"; }
  fi
  (( cur > ceil )) && { FLAGS+=("$name over ${ceil}${unit} ceiling (${cur})"); msg+="  ⚠CEILING"; }
  print -r -- "$msg"
}

SHA=$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)
TS=$(date +%Y-%m-%dT%H:%M:%S)
{
  print -r -- "Casberi Mac perf pass — $TS (build $SHA)"
  print -r -- "host: $(sw_vers -productName) $(sw_vers -productVersion) · $(uname -m)"
  print -r -- ""
  line "launch (init→ready)" "ms" "$LAUNCH_MS" "$PREV_LAUNCH" "$LAUNCH_CEIL" "$LAUNCH_RATIO"
  line "memory (RSS)"        "MB" "$MEM_MB"    "$PREV_MEM"    "$MEM_CEIL"    "$MEM_RATIO"
  line "answer (compose)"    "ms" "$ANSWER_MS" "$PREV_ANSWER" "$ANSWER_CEIL" "$ANSWER_RATIO"
  print -r -- ""
  # The span breakdown — the whole lesson of prd §257: a launch metric with no
  # breakdown tells you to panic, not what to do.
  if grep -q 'launchPerf' "$PERFLOG" 2>/dev/null; then
    print -r -- "launch spans (DEBUG markers, not gated):"
    grep -o 'timed=[^ ]* took=[0-9.]*ms' "$PERFLOG" | sort -u | while read -r span; do
      print -r -- "  ${span/ took=/  }"
    done
    for label in $(grep -o 'accum=[^ ]*' "$PERFLOG" | cut -d= -f2 | sort -u); do
      # -F is load-bearing: labels carry brackets (`feedList[All]`), which a
      # regex read as a character class — so the lookup silently matched
      # nothing and the row printed "  ms over  calls" (2026-08-01).
      last=$(grep -F "accum=$label " "$PERFLOG" | tail -1)
      calls=$(echo "$last" | grep -o 'calls=[0-9]*' | cut -d= -f2)
      total=$(echo "$last" | grep -o 'totalMs=[0-9.]*' | cut -d= -f2)
      print -r -- "  accum=$label  ${total}ms over ${calls} calls"
    done
    BUILDS=$(grep -c 'HEAVYBUILD' "$PERFLOG" 2>/dev/null || echo 0)
    if (( BUILDS > 0 )); then
      PAGES=$(grep -o 'HEAVYBUILD source=[^ ]*' "$PERFLOG" | cut -d= -f2 | sort -u | tr '\n' ' ')
      print -r -- "  feed page assemblies: $BUILDS across: $PAGES"
    fi
    print -r -- ""
  fi
  if (( ${#FLAGS} )); then
    print -r -- "FLAGS (${#FLAGS}):"
    for f in "${FLAGS[@]}"; do print -r -- "  ⚠ $f"; done
  else
    print -r -- "No flags — within ceilings and previous-run range."
  fi
} | tee "$OUT/perf.txt"

[[ -f "$HIST" ]] || echo "timestamp,launch_ms,mem_mb,answer_ms,build_sha" > "$HIST"
echo "$TS,$LAUNCH_MS,$MEM_MB,$ANSWER_MS,$SHA" >> "$HIST"

# ── Cleanup ────────────────────────────────────────────────────────────────
# Scratch stores are per-PID and would otherwise accumulate one dir per launch
# forever inside the container. The delete is best-effort AND BOUNDED, and the
# bound is not defensive decoration — it is the fix for a measured hang.
#
# This path sits inside the TCC-protected app container. Under launchd the
# delete is denied and skipped, which is what the old comment here described.
# From an interactive or automation shell TCC does NOT return an error: it
# BLOCKS, waiting on a consent decision that never arrives. Measured
# 2026-08-02 — `rm -rf` on this path never returned, and so did a bare `ls` of
# it, which is the part that makes a plain `timeout`-the-rm fix insufficient:
# the `casberi-scratch-*` GLOB has to read the directory to expand, so the
# parent shell blocks before `rm` is ever reached. The whole statement, glob
# included, therefore has to run inside the bounded child.
#
# The cost of getting this wrong is invisible and expensive: a run sat here for
# 39 minutes with every gate already passed, every screenshot and probe log
# written, and the perf-history row already appended — so it looked from the
# outside exactly like a verification that failed, when nothing had. The
# `SUMMARY` line below is what nightly-mac.sh parses, and it never printed.
#
# macOS ships no `timeout(1)`, so the watchdog is spelled out.
cleanup_scratch() {
  # `(N)` is load-bearing, not style: without it zsh treats a non-matching glob
  # as an ERROR ("no matches found") and the command never runs, which is
  # indistinguishable at the exit code from the watchdog killing a blocked
  # delete. The first cut of this fix reported "TCC blocked it" on a machine
  # that simply had nothing left to clean.
  local dirs=("$HOME/Library/Containers/com.casberi.app/Data/tmp"/casberi-scratch-*(N))
  (( ${#dirs} )) || return 0
  rm -rf -- "${dirs[@]}" 2>/dev/null
}
cleanup_scratch &
CLEAN_PID=$!
( sleep 10; kill -9 $CLEAN_PID 2>/dev/null ) >/dev/null 2>&1 &
CLEAN_WATCHDOG=$!
wait $CLEAN_PID 2>/dev/null
CLEAN_RC=$?
kill $CLEAN_WATCHDOG 2>/dev/null || true
# Only a SIGNAL death (>128) is the hang — report exactly that case, so the
# line means "the scratch dirs are still there on purpose" and never appears
# for the ordinary nothing-to-do run.
if (( CLEAN_RC > 128 )); then
  print -r -- "  (scratch cleanup skipped — the app container did not answer in 10s)"
fi
quit_app

print -r -- ""
if (( ${#WARNINGS} )); then
  warn "${#WARNINGS} live-integration warning(s) — deterministic checks all passed"
fi
# One machine-readable line for nightly-mac.sh to parse. It exists because the
# wrapper's first cut counted "⚠" characters in the console and scored a clean
# run as PASS(5warn): the perf section prints ⚠ for its own REGRESSION/CEILING
# flags, which are REPORTED BY DESIGN and never gate anything. Conflating those
# with a real third-party outage is how a ledger becomes noise. Two counts,
# kept apart, named.
print -r -- "SUMMARY live_warnings=${#WARNINGS} perf_flags=${#FLAGS} live_skipped=$LIVE_SKIPPED logic_skipped=$LOGIC_SKIPPED"
ok "mac verify complete → $OUT"
exit 0
