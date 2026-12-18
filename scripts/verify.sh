#!/bin/zsh
# Casberi deterministic verify: build → install → screen sweep → answer probe.
# Exit 0 = everything green. Screenshots land in scripts/output/<timestamp>/.
#
# Usage: scripts/verify.sh [--build-only | --ios-only]
#   --ios-only   SKIP_MAC=1 SKIP_CATALYST=1 as one flag: no Mac verify, no
#                Catalyst compile. The Mac no longer ships (2026-11-23), and the
#                nightly stopped checking it (user, 2026-11-28).
set -euo pipefail
if [[ "${1:-}" == "--ios-only" ]]; then export SKIP_MAC=1 SKIP_CATALYST=1; shift; fi

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DD="$HOME/Library/Developer/CasberiDD"          # NEVER build inside iCloud Drive (codesign xattr failure)
DEVICE="iPhone 17 Pro"
BUNDLE="com.casberi.app"
OUT="$ROOT/scripts/output/$(date +%Y%m%d-%H%M%S)"
# Created HERE, not at the screenshot sweep that used to be its first writer
# (2026-08-13). Any earlier step that wants to keep a log — the category-fold
# self-test does — otherwise redirects into a directory that does not exist
# yet, and under `set -e` the failed redirect fails the step it was meant to
# make diagnosable.
mkdir -p "$OUT"

# ── Per-step wall clock (PERF, 2026-09-05) ─────────────────────────
# WHY. For a year the only number this pass produced was its TOTAL, so "verify
# takes forever" could not be answered without instrumenting it by hand — which
# is prd §257 exactly ("a metric with no breakdown tells you to panic, not what
# to do"), applied to the test suite itself. The harness phase already timed its
# own children (`.sec` files, 2026-09-01); every OTHER phase — the build, the
# unit tests, the Catalyst compile, the launch cycles, the demo probes — was
# untimed, and between them they are most of the pass.
#
# `step` closes the PREVIOUS step before announcing the next one, so a step's
# cost is the span until its successor starts and no step needs to remember to
# stop its own clock. The closing report is printed by the EXIT trap rather than
# at the bottom of the file, because a FAILED pass is exactly when you want to
# know what the fifteen minutes before the failure went on.
zmodload zsh/datetime 2>/dev/null || true
STEP_TSV="$OUT/step-times.tsv"
: > "$STEP_TSV"
_STEP_NAME=""
_STEP_T0=""
_step_close() {
  [[ -z "$_STEP_NAME" ]] && return 0
  printf '%.1f\t%s\n' $(( EPOCHREALTIME - _STEP_T0 )) "$_STEP_NAME" >> "$STEP_TSV"
  _STEP_NAME=""
}
step() {
  _step_close
  _STEP_NAME="$1"
  _STEP_T0=$EPOCHREALTIME
  print -P "%F{cyan}▶ $1%f"
}
# The report is INFORMATION, never a gate: a slow step is not a wrong one, and a
# threshold here would be a flaky gate over a number that legitimately doubles
# on a machine doing something else (the perf pass's own warn-only reasoning).
_step_report() {
  _step_close
  [[ -s "$STEP_TSV" ]] || return 0
  local total
  total=$(awk -F'\t' '{s+=$1} END {printf "%.0f", s}' "$STEP_TSV")
  print -P "%F{cyan}▶ Where the time went (${total}s over $(wc -l < "$STEP_TSV" | tr -d " ") steps, slowest 10 → $STEP_TSV)%f"
  sort -rn "$STEP_TSV" | head -10 | awk -F'\t' '{printf "  %6.1fs  %s\n", $1, $2}'
}
fail() { print -P "%F{red}✗ $1%f"; exit 1; }

# ── ONE SIMULATOR, BY UDID (2026-09-21) ────────────────────────────
# A ship verify died at second 30 on `-destination "...,name=$DEVICE"` with no
# OS: xcodebuild resolved against the LATEST runtime, matched by DEVICE TYPE,
# and found two iPhone 17 Pro device types NAMED something else
# (`Casberi Shots 27`, `Casberi AI Seat`) while the plainly-named one existed
# only on iOS 26.5. `xcrun simctl boot "iPhone 17 Pro"` was ambiguous for the
# same reason one layer down — two devices carry that exact name. So the whole
# pass, build destinations included, runs on a UDID resolved ONCE here, which
# is CLAUDE.md's recorded "pin the udid on every call" applied to the step that
# had never obeyed it. The reasoning, the runtime policy (newest carrying the
# exact name; `VERIFY_SIM_OS` pins it) and the ambiguity report live in
# `scripts/sim-device.py`; `$DEVICE` survives only as prose in a step line.
#
# FIRST, before the DerivedData sweep and the audits: an ambiguity you cannot
# resolve should cost a second, not a build.
# Its own `--self-test` first, and inline rather than in the harness list,
# because the harness phase runs scripts BARE and a bare run of this one
# resolves (and may create) a real device. Ten checks over fixtures, the
# 2026-09-21 census among them: ~40ms for the rule that everything below
# trusts.
python3 "$ROOT/scripts/sim-device.py" --self-test >/dev/null \
  || fail "the simulator resolver's own checks do not hold — run scripts/sim-device.py --self-test"
DEVICE_ID="$(python3 "$ROOT/scripts/sim-device.py" "$DEVICE")" \
  || fail "could not resolve a simulator for \"$DEVICE\" — see the message above"

# ── Stale build-cache sweep (2026-09-02; scripts/disk-sweep.sh since 2026-11-01)
# Every concurrent Claude session mints its OWN one-off `-derivedDataPath`
# dir, and Xcode mints a `Casberi-*` per checkout. Nothing ever removed any of
# them: 2026-08-18 the Mac was at 3.0 GB free of 460, 2026-09-02 at 3.8 GB.
# The cause is the normal multi-session workflow, so it WILL recur, and it is
# invisible until the disk is full. Hence a sweep in the pass that already
# runs on every change, rather than a note somebody has to remember.
#
# The RULE lives in scripts/disk-sweep.sh, which the nightly also runs over
# the rest of the disk: what survives (five fixed dirs and the newest
# `Casberi-*`, by ABSOLUTE PATH), the age read (newest mtime among what a
# build writes, via `zstat`), and the proof a dir is a build cache before
# anything goes (a worktree named `casberi-ship-wt` matches every glob).
# It lived here, inline, until 2026-11-01; two copies of one rule drift.
# Here it runs its filesystem arms only (build caches and upload temp; never
# the simulators this pass is about to boot, nor worktrees), at the 2-day
# floor this pass has used since 2026-10-09, and writes no ledger row. $DD
# is passed as a keeper so a change to it here can never expose it there.
#
# REPORTS, NEVER GATES: housekeeping must never fail a verification pass.
# SKIP_DD_SWEEP=1 opts out.
if [[ -z "${SKIP_DD_SWEEP:-}" ]]; then
  _sweep=$(DISK_SWEEP_ONLY=files DISK_SWEEP_DAYS=2 DISK_SWEEP_LEDGER=/dev/null DISK_SWEEP_KEEP="$DD" \
           zsh "$ROOT/scripts/disk-sweep.sh" 2>/dev/null | head -2 | paste -sd" " -) || true
  [[ -z "$_sweep" || "$_sweep" == *" 0 item(s)"* ]] || step "${_sweep#disk-sweep| }"
fi

# ── Mac verify runs IN PARALLEL (user rule, 2026-08-21) ────────────
# One command verifies both platforms: the Catalyst compile gate below proves
# the Mac still BUILDS, verify-mac.sh is the only pass that proves it still
# RUNS, and the two being separate scripts was discovered by the user, not
# chosen. So verify-mac.sh is launched in the background here and GATED at the
# end of this pass — a red Mac run fails verify.sh.
#
# Safe concurrently by construction, not hope: the derivedData dirs never
# overlap (CasberiDD/CasberiCatalystDD here, CasberiMacDD there), every
# harness scratches through mktemp, and verify-mac.sh never touches the
# simulator. LAUNCH_CYCLES / SKIP_LIVE / VERIFY_NO_CACHE propagate through the
# environment, so one knob tunes both passes. SKIP_LOGIC is the one knob this
# script SETS rather than forwards — the harnesses are platform-independent
# and this pass runs them, so the Mac leg would only be re-proving them.
#
#   SKIP_MAC=1     opt out (offline docs-only runs, or when the Mac pass is
#                  being driven separately).
#   --build-only   never launches it — that flag is the quick compile gate,
#                  and the Catalyst compile below already covers the Mac half.
#
# If a verify-mac.sh is ALREADY running (the nightly, another session), the
# launch is SKIPPED AND SAID — a second run against the same CasberiMacDD
# would fight its build DB — and the closing gate says this pass did not
# certify the Mac, so the skip can't read as a green.
MACPID=""
MACLOG="$OUT/verify-mac-parallel.log"
if [[ "${1:-}" == "--build-only" || -n "${SKIP_MAC:-}" ]]; then
  [[ -n "${SKIP_MAC:-}" ]] && print -P "%F{yellow}⚠ Mac verify skipped (SKIP_MAC=1) — this pass certifies iOS only%f"
elif pgrep -f "scripts/verify-mac.sh" >/dev/null 2>&1; then
  print -P "%F{yellow}⚠ a verify-mac.sh is already running — not starting a second (shared CasberiMacDD); this pass will NOT gate on the Mac%f"
else
  # SKIP_LOGIC=1 — the parallel Mac pass must NOT re-run the 86 pure-logic
  # harnesses, because this pass runs that exact set itself a few lines below.
  # From 2026-08-21 until 2026-09-01 it did, so every interactive verify ran
  # all 86 TWICE, two `xargs -P ncpu` swarms contending for the same 8 cores.
  # They are pure and platform-independent by construction (each compiles a
  # Foundation-only file — no UIKit, no simulator), so the second run could
  # only ever reach the same verdict more slowly. See verify-mac.sh's own
  # SKIP_LOGIC block for what this costs and why the unattended passes — the
  # nightly and CI, both uncached — are deliberately left running all of them.
  SKIP_LOGIC=1 "$ROOT/scripts/verify-mac.sh" >"$MACLOG" 2>&1 &
  MACPID=$!
  step "Mac verify launched in parallel (pid $MACPID, logic self-tests left to this pass) → $MACLOG"
fi
# ── The iOS build runs ALONGSIDE the static head and the harnesses ─────────
# (PERF, 2026-09-05.) `xcodebuild` needs nothing the audits or the pure-logic
# harnesses produce — it reads the same source tree they read and writes only
# into `$DD` — so it was pure sequencing that made a whole build wait behind
# them. It matters most at the END of the harness swarm: those run under
# `xargs -P ncpu`, and the last minutes of that phase are ONE long harness on
# ONE core while seven sit idle. That is the window this build now occupies.
#
# THE FAILURE LATENCY IS UNCHANGED, and that is the point of waiting where the
# build step already stood rather than at the first use of the bundle. A broken
# build is still reported at exactly the same place in the pass — after the
# audits and the harnesses, before the simulator work — so nothing about the
# order in which failures are learned has moved. Only the CPU idled less.
#
# Reaped with the Mac leg below, or an audit failing at second 30 leaves an
# orphan xcodebuild churning behind a finished pass (which reads as a hang —
# `verify-mac.sh`'s own 2026-08-02 lesson about a run that looks silent).
# TDLib (prd §1575) is built once into a Mac-wide cache and linked, never
# committed; a no-op once it is here.
"$ROOT/scripts/tdlib.sh"
BUILDPID=""
BUILDLOG="$OUT/ios-build.log"
"$ROOT/scripts/xcb.sh" -project "$ROOT/Casberi/Casberi.xcodeproj" -scheme Casberi \
  -destination "id=$DEVICE_ID" \
  -derivedDataPath "$DD" build -quiet >"$BUILDLOG" 2>&1 &
BUILDPID=$!

# On an iOS failure the parallel Mac run is stopped rather than orphaned: its
# verdict would be about a tree that is about to change, and a leftover
# xcodebuild + GUI launch cycle churning behind a red pass reads as a hang.
# The kill is pid-scoped (this run's own child), never a bare pkill.
_mac_reap() {
  local rc=$?
  _step_report
  if [[ -n "$MACPID" ]] && kill -0 "$MACPID" 2>/dev/null && (( rc != 0 )); then
    pkill -P "$MACPID" 2>/dev/null || true
    kill "$MACPID" 2>/dev/null || true
    print -P "%F{yellow}⚠ iOS pass failed — the parallel Mac verify was stopped (partial log: $MACLOG)%f"
  fi
  if [[ -n "${BUILDPID:-}" ]] && kill -0 "$BUILDPID" 2>/dev/null && (( rc != 0 )); then
    pkill -P "$BUILDPID" 2>/dev/null || true
    kill "$BUILDPID" 2>/dev/null || true
  fi
}
trap _mac_reap EXIT

# ── Pure-logic harness runner (PERF, 2026-08-19) ───────────────────
# The 51 harnesses registered below are INDEPENDENT PROCESSES over
# Foundation-only sources: each compiles its file WHOLE and mutation-tests it
# by editing a scratch copy and recompiling, so one pass is ~600 optimizing
# `swiftc` runs. Run strictly one at a time — as they were until this date —
# that is the bulk of a ~20-minute verify spent on ONE core of eight, and it
# grows linearly with every harness added.
#
# They parallelize safely, and that is a MEASURED property rather than a hope:
# every one allocates its scratch through `mktemp`, so no two can collide on a
# path. Nothing here is shared but the read-only source tree.
#
# STILL A HAND LIST, deliberately. Each `harness` line names its script
# literally, so the completeness guard above still finds it by grep, and the
# comment above each line — the only written record of WHY that check exists —
# is untouched. A glob would run the same checks while throwing all of that
# away (`catalog-sync.sh`'s shape).
#
# `xargs -P`, NOT a hand-rolled `jobs -r` slot loop. Job control is OFF in a
# non-interactive zsh, so `jobs -r` reports NOTHING and such a loop degrades
# silently to "launch all 51 at once" — measured while writing this, and on an
# 8-core box that thrashes to SLOWER than serial while every check still
# passes. The bug would have been invisible: green, and wrong.
#
# OUTPUT IS KEPT FOR EVERY HARNESS, not just the one that earned the rule.
# `category-fold` bought that lesson on 2026-08-13 — two ~20-minute runs died
# having printed nothing but a ✗ because stdout went to /dev/null. A parallel
# run has to capture anyway, so every harness now gets the diagnosability one
# of them had to ask for.
#
# ALL failures are reported, never just the first: under `fail`'s exit-on-first
# a second broken harness costs another full pass to discover.
typeset -a _H_LABEL _H_OK _H_SCRIPT _H_MSG
harness() { _H_LABEL+=("$1"); _H_OK+=("$2"); _H_SCRIPT+=("$3"); _H_MSG+=("$4"); }

run_harnesses() {
  local n=${#_H_SCRIPT} i rc bad=0 skipped=0 ran=0
  local jobs; jobs=$(sysctl -n hw.ncpu 2>/dev/null || print 4)
  export H_ROOT="$ROOT" H_OUT="$OUT"

  # ── The skip cache ────────────────────────────────────────────────
  # These harnesses are PURE: the same script over the same source bytes gives
  # the same verdict every time, so one whose script and whose every named
  # input are byte-identical to a run that PASSED has nothing new to say.
  # `scripts/support/harness-key.py` computes that key (harness + every repo
  # file it names + the swift version) and carries the full safety argument,
  # including its stated ceiling: it proves the inputs are unchanged, never
  # that the input SET is complete.
  #
  # OFF for any unattended pass. CI and the nightly export VERIFY_NO_CACHE=1,
  # because the one unacceptable outcome here is a cached ✓ standing in for a
  # check that a real change should have re-run — and an unattended green is
  # exactly the one nobody re-reads. Every skip is PRINTED, never silent.
  local cache="${VERIFY_CACHE_DIR:-$HOME/Library/Caches/casberi-verify/harness}"
  local use_cache=1
  [[ -n "${VERIFY_NO_CACHE:-}" ]] && use_cache=0
  mkdir -p "$cache"

  typeset -A _KEY
  if (( use_cache )); then
    local line name k cnt
    # One process for all 51, not one each — the keys are cheap, the python
    # start-up is not.
    while IFS=$'\t' read -r name k cnt; do
      # A harness naming NO input is never trusted to a cache: an empty set
      # cannot prove anything about what changed.
      (( cnt > 0 )) && _KEY[$name]="$k"
    done < <(python3 "$ROOT/scripts/support/harness-key.py" \
               ${_H_SCRIPT[@]/#/$ROOT/} 2>/dev/null || true)
  fi

  # A harness may fan its OWN mutations out concurrently (wallet-rooms,
  # once frames-tx). Nested at full width that is ncpu x ncpu —
  # 64 `swiftc` on 8 cores against 16 GB — and the failure mode is memory pressure
  # and swap, which reads as the machine hanging rather than as a slow test. Three
  # keeps the tail of this swarm (one long harness alone on one core, which is
  # what those ports exist to fix) genuinely parallel without letting the head of
  # it oversubscribe by eight. Unset when a harness is run on its own, where it
  # should take the whole machine.
  export HARNESS_INNER_JOBS=3
  typeset -a _TODO
  for (( i = 1; i <= n; i++ )); do
    local b="${_H_SCRIPT[i]:t:r}" nm="${_H_SCRIPT[i]:t}"
    if (( use_cache )) && [[ -n "${_KEY[$nm]:-}" && -f "$cache/$nm.${_KEY[$nm]}" ]]; then
      print 0 > "$H_OUT/$b.rc"; print -r -- "cached" > "$H_OUT/$b.log"
      skipped=$((skipped+1))
    else
      _TODO+=("${_H_SCRIPT[i]}"); ran=$((ran+1))
    fi
  done

  # ── LONGEST FIRST (PERF, 2026-09-05) ──────────────────────────────────
  # `xargs -P` starts jobs in the order it is fed them, and the list was fed in
  # REGISTRATION order — so a harness whose name sorts late started late, and
  # the phase ended with it running alone while every other core sat idle.
  # Measured on the full uncached suite the day the mutation ports landed:
  # 739s wall, of which the last 127s was one devnet harness on its own, having
  # started near the end. Starting the long ones first is the classic fix and
  # costs nothing: the short ones fill the gaps around them.
  #
  # The cost model is each harness's OWN last recorded wall time, written to
  # the cache directory beside the skip stamps and refreshed every run — no
  # hand list to drift, and a harness that is not there yet simply sorts last
  # (it has no evidence of being slow, and being wrong about a fast one costs
  # a few seconds of ordering). REPORTING is untouched: the summary below still
  # walks registration order, because a pass whose lines reshuffle between runs
  # cannot be diffed against the last one.
  local _dur="${VERIFY_CACHE_DIR:-$HOME/Library/Caches/casberi-verify/harness}/durations"
  mkdir -p "$_dur" 2>/dev/null || true
  if (( ran > 1 )); then
    typeset -a _ORDERED
    _ORDERED=(${(f)"$(
      for i in "${_TODO[@]}"; do
        local b="${i:t:r}" sec=0
        [[ -f "$_dur/$b" ]] && sec="$(<"$_dur/$b")"
        printf '%s\t%s\n' "$sec" "$i"
      done | sort -rn -k1,1 | cut -f2-
    )"})
    (( ${#_ORDERED} == ${#_TODO} )) && _TODO=("${_ORDERED[@]}")
  fi

  # The cache's STATE is always legible in the log. "51 to run" reads the same
  # whether the cache was cold or switched off, and on an unattended run that
  # is exactly the distinction someone reading the log later needs.
  if (( ! use_cache )); then
    step "Pure-logic harnesses ($n, up to $jobs at once, cache OFF via VERIFY_NO_CACHE)"
  elif (( skipped )); then
    step "Pure-logic harnesses ($ran to run, $skipped unchanged since they passed, up to $jobs at once)"
  else
    step "Pure-logic harnesses ($n, up to $jobs at once, cache cold)"
  fi

  if (( ran )); then
    export H_DUR="$_dur"
    { for i in "${_TODO[@]}"; do print -r -- "$i"; done } \
      | "$ROOT/scripts/selftest-lock.sh" xargs -P "$jobs" -I{} zsh -c '
          s="$1"; b="${s:t:r}"
          # Wall time per harness (PERF, 2026-09-01). This suite grew 52 → 86
          # harnesses in twelve days and nothing recorded what any one of them
          # cost, so the only visible number was the total — and prd §257 is
          # exactly the lesson that a metric with no breakdown tells you to
          # panic rather than what to do. `zsh/datetime` because macOS `date`
          # has no sub-second format.
          zmodload zsh/datetime 2>/dev/null
          t0=$EPOCHREALTIME
          "$H_ROOT/$s" > "$H_OUT/$b.log" 2>&1
          rc=$?
          printf "%.1f\n" $(( EPOCHREALTIME - t0 )) > "$H_OUT/$b.sec"
          # …and beside the skip stamps, so the NEXT run can start the long
          # ones first. Written whatever the verdict: a harness that failed
          # slowly is still a harness that should start early.
          [[ -n "${H_DUR:-}" ]] && printf "%.1f\n" $(( EPOCHREALTIME - t0 )) > "$H_DUR/$b" 2>/dev/null
          print $rc > "$H_OUT/$b.rc"
          exit 0
        ' _ {}
  fi

  # Reported in REGISTRATION order, never completion order: a pass whose lines
  # reshuffle between runs cannot be diffed against the last one.
  for (( i = 1; i <= n; i++ )); do
    local b="${_H_SCRIPT[i]:t:r}" nm="${_H_SCRIPT[i]:t}"
    rc=$(<"$H_OUT/$b.rc" 2>/dev/null) || rc=99   # no rc file = never ran
    if [[ "$rc" == 0 ]]; then
      if [[ "$(<"$H_OUT/$b.log" 2>/dev/null)" == "cached" ]]; then
        print -P "%F{green}✓ ${_H_OK[i]} (unchanged)%f"
      else
        print -P "%F{green}✓ ${_H_OK[i]}%f"
        # Stamped only on a REAL pass, so a failure can never leave a green key
        # behind for the next run to trust.
        [[ -n "${_KEY[$nm]:-}" ]] && : > "$cache/$nm.${_KEY[$nm]}"
      fi
    else
      bad=$((bad+1))
      print -P "%F{red}✗ ${_H_MSG[i]}%f"
      print -P "%F{red}    full log: $OUT/$b.log%f"
      tail -20 "$OUT/$b.log" 2>/dev/null | sed 's/^/    /'
      [[ -n "${_KEY[$nm]:-}" ]] && rm -f "$cache/$nm.${_KEY[$nm]}"
    fi
  done
  (( bad == 0 )) || fail "$bad of $n pure-logic harnesses failed — see the logs above"

  # The slowest few that actually RAN, always printed. Wall time under
  # `xargs -P` is contended and therefore not a clean per-harness cost — it is
  # still the only number that says which harness to look at, and the ordering
  # it gives has been stable across runs. A cached harness has no .sec file
  # and correctly appears nowhere.
  #
  # NO `| head` HERE, and that is not style: this script runs `set -euo
  # pipefail`, and `head` closing the pipe early makes `sort` die of SIGPIPE
  # (141), which pipefail promotes to the pipeline's status and `set -e` turns
  # into an exit — the pass would die on its own summary line. It is the exact
  # `cmd | grep -q X` race this file already records, and it is SIZE-DEPENDENT
  # (86 short rows fit the 64KB pipe buffer, so `sort` finishes writing before
  # `head` leaves and it passes on an idle machine), which is the worst way for
  # it to be wrong. Sorting into an array closes the whole class.
  local -a _rows
  _rows=( ${(f)"$(for f in "$OUT"/*.sec(N); do print -r -- "$(<$f) ${f:t:r}"; done | sort -rn)"} )
  if (( ${#_rows} )); then
    print -r -- "  slowest harnesses (contended wall time):"
    for _r in ${_rows[1,8]}; do printf '    %6.1fs  %s\n' "${_r%% *}" "${_r##* }"; done
  fi

  # Prune stamps nothing can match again. The key covers every input, so an
  # edit to a hot file leaves one dead stamp per harness that names it — 1,388
  # files for 86 harnesses when this was added, ~16 dead keys each. Harmless
  # but unbounded, and a directory nobody can read is one nobody will check.
  # Anything untouched for 14 days is older than any tree still being verified.
  find "$cache" -type f -mtime +14 -delete 2>/dev/null || true

  print -P "%F{green}✓ all $n pure-logic harnesses%f"
}

# ── 0. Catalog sync (static, fast — fails before the slow build) ────
# Enforces BridgeCatalog.offers as the single source of truth for the app
# catalog, the website #catalog shelf, and the onboarding tiles. See the
# catalog-sync RULE in CLAUDE.md.
# ── Last nightly verdict (REPORTS, never gates — 2026-09-01) ──────────
# The nightly ledger was written to and never read back. Measured the day this
# landed: `nightly-mac` was RED on six of the last eight nights, and nobody
# noticed, because the only place that verdict appeared was a log file nothing
# opens. Four of the five named failures already passed on the tree hours
# later — so they were real at that commit and fixed during the following day,
# which is worth knowing at the START of a pass rather than never.
#
# NEVER GATES, and the reason is not politeness: that verdict describes a
# DIFFERENT COMMIT on a different day, so failing this pass over it would
# block work on a tree that may already have the fix. It is a note, not a
# check. STALENESS is reported too — the nightly is a LaunchAgent driving a
# GUI app, so a closed lid means the night is skipped rather than queued, and
# "no row since Tuesday" and "Tuesday passed" are different facts.
NIGHTLY_LOG="$ROOT/scripts/output/nightly-mac.log"
if [[ -r "$NIGHTLY_LOG" ]] && [[ -s "$NIGHTLY_LOG" ]]; then
  _nrow=$(tail -1 "$NIGHTLY_LOG")
  _nts=${_nrow%% *}
  # A row whose timestamp will not parse is reported as unreadable rather than
  # silently treated as fresh — an unparseable date must never read as "fine".
  _nepoch=$(date -j -f "%Y-%m-%dT%H:%M:%S" "$_nts" +%s 2>/dev/null || print 0)
  _nage=$(( ($(date +%s) - _nepoch) / 3600 ))
  _nverdict=$(print -r -- "$_nrow" | awk '{$1="";$2="";print}' | sed 's/^ *//' | cut -c1-96)
  if (( _nepoch == 0 )); then
    print -P "%F{yellow}⚠ last nightly: unreadable ledger row — $NIGHTLY_LOG%f"
  elif (( _nage > 36 )); then
    print -P "%F{yellow}⚠ last nightly ran ${_nage}h ago (lid closed? it is a LaunchAgent, so a missed night is skipped, not queued): $_nverdict%f"
  elif [[ "$_nrow" == *"FAIL"* ]]; then
    print -P "%F{yellow}⚠ last nightly (${_nage}h ago) FAILED — on that commit, not necessarily this tree: $_nverdict%f"
  else
    print -P "%F{green}✓ last nightly (${_nage}h ago): $_nverdict%f"
  fi
fi

# ── Last nightly LIVE verdict (REPORTS, never gates — 2026-09-08, prd §654) ──
# The devnet drift detectors — Frames' genesis and envelope rows — live in
# `live-integrations.sh`, which by contract stays out of this pass and which,
# until §654, NOTHING RAN. `scripts/nightly-live.sh` (a 02:45 LaunchAgent)
# runs it and writes one row per night to this ledger, with the flagged rows
# indented beneath. Same reasoning as the Mac ledger above: a third party on
# a different day never gates a pass on this tree, and staleness is a fact of
# its own. The flagged rows are printed because "amber=3" tells nobody whether
# a devnet restarted or Jupiter 503'd.
LIVE_LOG="$ROOT/scripts/output/nightly-live.log"
if [[ -r "$LIVE_LOG" ]] && [[ -s "$LIVE_LOG" ]]; then
  # The last UNINDENTED line is the row; indented lines beneath it are its
  # flagged detail.
  _lrow=$(grep -E '^[0-9]{4}-' "$LIVE_LOG" | tail -1)
  _lts=${_lrow%% *}
  _lepoch=$(date -j -f "%Y-%m-%dT%H:%M:%S" "$_lts" +%s 2>/dev/null || print 0)
  _lage=$(( ($(date +%s) - _lepoch) / 3600 ))
  _lverdict=$(print -r -- "$_lrow" | awk '{print $3, $4}')
  if (( _lepoch == 0 )); then
    print -P "%F{yellow}⚠ last live nightly: unreadable ledger row — $LIVE_LOG%f"
  elif (( _lage > 36 )); then
    print -P "%F{yellow}⚠ last live nightly ran ${_lage}h ago (lid closed? a missed night is skipped, not queued): $_lverdict%f"
  elif [[ "$_lrow" == *"  CLEAN  "* ]]; then
    print -P "%F{green}✓ last live nightly (${_lage}h ago): every third-party row clean%f"
  else
    print -P "%F{yellow}⚠ last live nightly (${_lage}h ago) flagged $_lverdict — third parties, not this tree:%f"
    # Everything indented after the last row, up to 8 lines.
    awk -v row="$_lrow" 'found && /^    / {print} $0==row {found=1}' "$LIVE_LOG" | head -8 \
      | sed 's/^    /    /' | while IFS= read -r _l; do print -P "%F{yellow}$_l%f"; done
  fi
else
  print -P "%F{yellow}⚠ no live nightly ledger yet — bootstrap scripts/com.casberi.nightly-live.plist (see scripts/nightly-live.sh)%f"
fi

# ── Context budget: CLAUDE.md stays a rule sheet ─────────────────────
# CLAUDE.md is loaded into EVERY session before the user types a word, so its
# size is a tax on every piece of work done in this repo. On 2026-09-05 it had
# reached 489KB (~135k tokens) because it had become a second ledger: each
# DEBUG hook carried the full design narrative of its feature, duplicating the
# `docs/prd.md` entry it already cites. It was split — rules and a one-line
# hook index here, the verbatim long-form record in `docs/verify.md` and
# `docs/hooks/*.md` — and this gate is what stops it regrowing.
#
# A GATE rather than a written reminder, for this repo's standing reason: the
# file's own history is that written rules get forgotten and re-broken (115
# edits in five weeks took it from a rule sheet to half a megabyte, one
# reasonable-looking entry at a time). Nothing is lost by the limit — a long
# entry goes to `docs/`, where it is greppable and reachable by the index line.
#
# 2026-12-18: cut from ~100KB (with the hook index it imported) to ~13KB, after
# the Claude Code best-practices pass: the sheet keeps only what the code can't
# show, and the one-line indexes moved to docs/rules-index.md and
# docs/hooks/index.md, read on demand. 24KB leaves room for honest entries.
CLAUDE_MD_MAX=24576
step "CLAUDE.md context budget"
# The rule sheet is `.claude/CLAUDE.md`. Any file it imports with an `@path` line
# is loaded into every session too, so the budget is the sum.
_cmfiles=("$ROOT/.claude/CLAUDE.md")
for _imp in ${(f)"$(grep -E '^@' "$ROOT/.claude/CLAUDE.md" | sed 's/^@//')"}; do
  _cmfiles+=("$ROOT/.claude/$_imp")
done
_cmsize=$(cat "${_cmfiles[@]}" | wc -c | tr -d ' ')
if (( _cmsize > CLAUDE_MD_MAX )); then
  fail "CLAUDE.md plus its imports is ${_cmsize}b, over the ${CLAUDE_MD_MAX}b budget — it is loaded into every session. Put the entry in docs/rules-index.md or docs/hooks/<area>.md and keep only what the code can't show here."
fi
print -P "%F{green}✓ CLAUDE.md ${_cmsize}b / ${CLAUDE_MD_MAX}b%f"

# Which commit a shipped build is (scripts/build-record.sh): both ship scripts
# refuse a tree that matches no commit and write the row a tag is cut from, so
# a rule there that stopped holding would be found at the next ship, not here.
step "Build record"
"$ROOT/scripts/build-record.sh" --self-test > /dev/null || fail "build-record.sh fails its self-test — run scripts/build-record.sh --self-test"
print -P "%F{green}✓ build record%f"

# The published list of every host the app contacts (docs/hosts.md) is
# generated from NetworkReach.swift; a page that drifted from the code would be
# the one privacy claim a reader checks and finds wrong.
step "Hosts page"
python3 "$ROOT/scripts/hosts-doc.py" --self-test > /dev/null || fail "hosts-doc.py fails its self-test"
python3 "$ROOT/scripts/hosts-doc.py" --check || fail "docs/hosts.md is stale — run python3 scripts/hosts-doc.py"

# The website's docs are one text in three places: the page, its plain-text
# copy for a model (llms-full.txt) and the FAQ's structured data. Edited by
# hand they drifted, and "Library", "Threats" and "the slider" stood on
# casberi.app for days after the app stopped saying them (2026-11-14). The
# copies are generated from the page now, and a retired word fails here.
step "Website docs"
python3 "$ROOT/scripts/website-docs-audit.py" --self-test > /dev/null || fail "the website-docs audit's own self-test failed — the check is broken, not the docs"
python3 "$ROOT/scripts/website-docs-audit.py" || fail "the website's docs drifted — run python3 scripts/website-docs-audit.py --write, and reword any retired word it names"

step "Catalog sync"
"$ROOT/scripts/catalog-sync.sh" || fail "catalog surfaces drifted — run scripts/catalog-sync.sh"
print -P "%F{green}✓ catalog sync%f"

# A RENAMED SEAT'S OLD ROWS MUST STILL RESOLVE (prd §647). An offer's name is
# also its rows' `Thing.source`, so renaming a seat strands every row already
# landed under the old name: no catalog offer, therefore no category (its chip
# escapes `CategoryFold` and draws as a bare circle beside a row of category
# words) and no mark (`BridgeGlyph`'s blank `app` fallback). This checks the
# alias table resolves, that the join and every source→identity resolver read
# it, and that the convergence sweep stays OUTSIDE the migration version gate —
# a one-shot cannot be complete against a CloudKit-mirrored store, which is how
# §629's rename reached a device looking exactly like a rendering fault.
step "Source alias audit"
"$ROOT/scripts/source-alias-audit.py" --self-test >/dev/null \
  || fail "the source-alias audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/source-alias-audit.py" || fail "a renamed source resolves to no seat — see the output above"
print -P "%F{green}✓ source alias audit%f"

# ONE CYCLE, NOT A SWITCH (prd §901, 2026-09-23). A feed row's lead turns over
# to its dock CATEGORY's glyph and back when the row lands while you look or
# its title moves in place. The two rules a later pass could undo while the
# row still animates: the glyph comes from `CategoryFold.glyph(for:)` and
# nothing else (a tick for "delivered" is a second vocabulary to learn), and
# the turn comes BACK. Also: one caller, the ledger opted out of the change
# cycle (§171's ripple is its motion), the wave set on the List, a fresh
# window so a scrolled-to row never cycles, Reduce Motion at the fire.
step "Lead-cycle audit"
"$ROOT/scripts/lead-cycle-audit.py" --self-test >/dev/null \
  || fail "the lead-cycle audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/lead-cycle-audit.py" || fail "a row lead turns to something other than its dock category's glyph, or does not turn back — see the output above"
print -P "%F{green}✓ lead-cycle audit%f"

# ONE GLYPH, ONE MEANING, FOR EVERY TILE (prd §815, §831, moved here by §1059).
# A tile's glyph is its meaning, so a symbol two tiles share reads as one thing
# and a meaning that changes symbol reads as two. Every `DSTileScope` spells no
# literal, a case wears its own name's constant or a declared alias, the table
# and the dock's categories share no symbol, the reserved ones keep their
# owner, and no constant outlives the tile that wore it. Invisible to a build
# and a screenshot sweep: the tile draws, in a real symbol. These rules lived in
# the kind tiles' self-test, deleted with the rooms that wore them.
step "Tile-glyph audit"
"$ROOT/scripts/tile-glyph-audit.py" --self-test >/dev/null \
  || fail "the tile-glyph audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/tile-glyph-audit.py" || fail "a tile glyph carries two meanings, or a meaning two glyphs — see the output above"
print -P "%F{green}✓ tile-glyph audit%f"

# A STATUS WORD TAKES THE INK, NEVER THE HUE (the HIG sweep, 2026-09-29).
# `DS.attention`/`confirm`/`destructive` are 2.2:1 and 3.6:1 on the light page,
# so 157 words were readable only under Increase Contrast; they moved to the
# `*Ink` rungs. A glyph or fill keeps the hue. Invisible to a build and to a
# screenshot sweep: the word draws, in the right colour, too faint to read.
step "Status-ink audit"
"$ROOT/scripts/status-ink-audit.py" --self-test >/dev/null \
  || fail "the status-ink audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/status-ink-audit.py" || fail "a status word is drawn in the vivid hue, not its ink — see the output above"
print -P "%F{green}✓ status-ink audit%f"

# LICENSES, ONE ROW PER LIBRARY (2026-10-30). Each library in Licenses.md has
# its line under its name in Settings › Licenses, and every line its library.
step "Licenses audit"
"$ROOT/scripts/licenses-audit.py" --self-test >/dev/null \
  || fail "the licenses audit's own self-test failed — it cannot catch what it claims to"
"$ROOT/scripts/licenses-audit.py" || fail "a library in Licenses.md has no line, or a line no library — see the output above"
print -P "%F{green}✓ licenses audit%f"

# AN ACCOUNT MARKED `mine` LANDS ITS OWN REPLIES (2026-09-17). §239's inbound
# half — who replied to you, who liked your posts — reads through
# `SocialInbound.ownRecentPosts`, which walks YOUR posts out of the corpus. So
# what it can see is decided by the account page's landing rule, four files
# away, and both pages declined replies: Farcaster's `topLevelOnly: true`,
# Bluesky's `filter=posts_no_replies`. Right for a stranger, and on your own
# account it meant `landReplies` only ever asked about top-level posts — so
# every answer to anything you said in a THREAD, which is where nearly all
# conversation on either network happens, had no source at all. Two
# correct-looking filters, nothing failing to compile, and no other check here
# could see it. This pins both filters to the `mine` flag, and pins the two
# reads that the fix could have broken the other way: `ownRecentPosts` still
# filtering on a nil `socialContext` (else a reply sent to YOU reads as a post
# of yours), and `repliesReceived` still keyed on that marker (else your own
# replies, which now land unmarked, would notify you about yourself).
step "Social inbound audit"
"$ROOT/scripts/social-inbound-audit.py" --self-test >/dev/null \
  || fail "the social-inbound audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/social-inbound-audit.py" || fail "an account marked mine does not land its own replies — see the output above"
print -P "%F{green}✓ social inbound audit%f"

# The catalogue row's verb and the setup screen's mode chip are ONE fact (prd
# §653): a dark row says its price — Allow / Sign in / Add key / Import /
# Connect — from `Offer.mode`, and each screen passes its own `mode:` literal.
# Two declarations of how a seat connects is the shape that drifts; the first
# life of that table missed three imports and nothing read it. Checks every
# literal-named screen, every TokenBridge and HandleBridge seat, and that each
# set entry is a real offer.
step "Catalog mode audit"
"$ROOT/scripts/catalog-mode-audit.py" --self-test >/dev/null \
  || fail "the catalog-mode audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/catalog-mode-audit.py" || fail "a seat's catalogue verb and its setup screen's mode disagree — see the output above"
print -P "%F{green}✓ catalog mode audit%f"

# Ask-and-remove audit (prd §1302): a connect page's one ask (a key, a name)
# takes the keyboard as the page opens, through `AccountPage` and
# `DSSlabField` (never on a Sign in page), and every subscription, mail list
# and followed row in the Feed's and Wallet's lists removes from a hold.
step "Ask-and-remove audit"
"$ROOT/scripts/ask-and-remove-audit.py" --self-test >/dev/null \
  || fail "the ask-and-remove audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/ask-and-remove-audit.py" || fail "a connect page no longer focuses its ask, or an added row lost its hold menu — see the output above"
print -P "%F{green}✓ ask-and-remove audit%f"

# Sheet-sweep audit (prd §1308): every `.sheet`, `.fullScreenCover`,
# `.dsOneSheet` and router case in the code has an entry in
# `scripts/sheet-sweep.json` (which the nightly's sheet sweep opens and
# closes on the simulator) or an exempt row saying why, and the manifest names
# no sheet that has moved. A sheet added with neither is never swept.
step "Sheet-sweep audit"
"$ROOT/scripts/sheet-sweep-audit.py" --self-test >/dev/null \
  || fail "the sheet-sweep audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/sheet-sweep-audit.py" || fail "a sheet is missing from the sheet sweep, or the sweep names one that moved — see the output above"
print -P "%F{green}✓ sheet-sweep audit%f"

# Every screen has a way back (way-back-audit.py). A full-screen cover cannot
# be swiped away, so its view carries a close control on every branch — the
# thing sheet's photo zoom drew an EMPTY cover once its row was deleted under
# it. A sheet's swipe is never switched off unlisted, and a hidden back button
# keeps its edge swipe (prd §767).
step "Way-back audit"
"$ROOT/scripts/way-back-audit.py" --self-test >/dev/null \
  || fail "the way-back audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/way-back-audit.py" || fail "a screen has no way back — see the output above"
print -P "%F{green}✓ way-back audit%f"

# A control that calls a closure property nothing ever supplies (prd §669). The
# no-op default (`var onRename: (String) -> Void = { _ in }`) compiles, renders
# and does nothing for every call site there will ever be — §83's dead control
# with a type signature in front of it, shipped three times in one file. The
# last of them was long-pressed by the user and reported as "when i click it
# nothing happens". A forward under the property's own name does NOT count as
# supplying it; a trailing closure does.
step "Dead-closure audit"
"$ROOT/scripts/dead-closure-audit.py" --self-test >/dev/null \
  || fail "the dead-closure audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/dead-closure-audit.py" || fail "a control calls a closure nothing supplies — see the output above"
print -P "%F{green}✓ dead-closure audit%f"

# THE DEMO IS MARKED ONCE, CONTINUOUSLY (prd §864, §919, §946). A real person
# landed in the demo without realising; the cover now says "Here's a demo."
# in words (§1083) and a blue pill carrying the fact and the Exit floats
# over every demo screen, All included (the All feed's own `DemoLead` was the
# demo said twice, and is deleted). Four ways that quietly stops being true,
# none of which breaks a build, moves a pixel on a screen the sweep opens, or
# shows in a demo census: a second copy of the exit that drops a step of the
# leave; a pill that stands down for anything (a screen with NO marking), or
# the deleted lead coming back; a hardcoded `"demo"` spelling Latin letters
# across a translated cover; and a second spelling of the `-hideDemoBanner`
# capture door.
step "Demo-marking audit"
python3 "$ROOT/scripts/demo-marking-audit.py" --self-test >/dev/null \
  || fail "the demo-marking audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/demo-marking-audit.py" \
  || fail "the demo's marking has drifted — see the output above"
print -P "%F{green}✓ demo-marking audit%f"

# One drawn picture per demo subject (prd §890). Every picture the demo showed
# was one of four football photos cycled by `art(n % 4)` across thirty rooms,
# and the prd had filed the repetition as "by design" (§344). The poured rows'
# half — no two rows share a picture, by ref or by bytes — is
# `CasberiTests/DemoPictureTests`; this is the files' half: the table, the
# seed's `art("…")` literals and the asset catalog agree, nothing bundled is
# orphaned, the index cycle cannot return, and the pictures fit a budget.
step "Demo-picture audit"
python3 "$ROOT/scripts/demo-picture-audit.py" --self-test >/dev/null \
  || fail "the demo-picture audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/demo-picture-audit.py" \
  || fail "the demo's pictures and their table disagree — see the output above"
print -P "%F{green}✓ demo-picture audit%f"

# The screenshot VISION pass (prd §889). On iOS 27 the naming and facts passes
# hand the model the shot itself beside its OCR text. No simulator has the
# on-device model, so this is the only check on its shape: the picture is gated
# on iOS 27 AND an Apple Intelligence device, the text-only branch survives for
# every older phone, `grounded` still rejects words the OCR text lacks, the
# keyed librarian is never handed the picture, and the loader takes a ref, never
# a `Thing` (docs/liveness.md).
step "Screenshot-vision audit"
python3 "$ROOT/scripts/screenshot-vision-audit.py" --self-test >/dev/null \
  || fail "the screenshot-vision audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/screenshot-vision-audit.py" \
  || fail "the screenshot vision pass lost a gate, its text branch or its honesty rail — see the output above"
print -P "%F{green}✓ screenshot-vision audit%f"

# The app icon's three luminosity variants (prd §869, amended by §1639: the
# light PNG is now the dark art ON PURPOSE, the black tile in every appearance,
# and the audit requires the copy it once forbade). The light PNG had been a
# BYTE-FOR-BYTE COPY of the dark one — same md5 — so everyone on the light or
# default appearance saw the dark drawing, hot pink on a black tile, on a light
# home screen. Nothing here could see it: the asset compiler ships the same
# bytes twice without complaint, the build is green, and the screen sweep only
# photographs surfaces the APP draws. The home screen is composited by the
# system and is outside every check this pass owns, which is precisely why the
# icon README could carry a note saying the light and tinted PNGs had never
# been opened, and have that note fail nothing for as long as it sat there.
#
# It also pins the rule that makes the fix cheap: all three variants carry ONE
# coverage mask. The eyes and suckers are knocked OUT of the mark rather than
# painted on it, so a variant redrawn by hand loses them and the arms stop
# reading at small sizes; all three written from one mask keep them for free
# (design/app-icon/tentacle.py).
step "App-icon audit"
python3 "$ROOT/scripts/app-icon-audit.py" --self-test >/dev/null \
  || fail "the app-icon audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/app-icon-audit.py" \
  || fail "an app-icon variant is wrong — see the output above"
print -P "%F{green}✓ app-icon audit%f"

# WHAT THE WALLET ROOM'S CROWN IS MADE OF, AND HOW IT FAILS (prd §825, §826).
# The user opened the Wallet room and saw "$6" — a Privy app wallet's stored
# figure, Zora's — with their own wallets under-read or missing, on "All" and on
# every individual page. Four separate things made that one number wrong, and
# this holds all four: Privy's app wallets are OUT of the total (an app's money
# is stated in the app's own room, and it was the one stored read standing
# beside live ones); the dust floor is the answering arm's, since $1.99 predates
# Zerion's trash filter and on that arm drops only the person's real small
# positions; a chain filter is built from the caller's networks and a failed
# filtered read retries unfiltered; a rejected Alchemy body is isolated one
# network at a time and the refusal is LEARNED rather than hand-listed. And a
# pass that reached nothing stands on the last known reading, with a date on it.
step "Wallet-total audit"
python3 "$ROOT/scripts/wallet-total-audit.py" --self-test >/dev/null \
  || fail "the wallet-total audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/wallet-total-audit.py" \
  || fail "the wallet crown counts the wrong money, or one chain can empty it — see above"
print -P "%F{green}✓ wallet-total audit%f"

# The onchain-card seats (2026-09-20) — ether.fi Cash, MetaMask Card and
# Plasma One read the same object on three chains (Gnosis Pay too, until prd
# §1318), and every way they break
# is a way that COMPILES AND LOOKS RIGHT. A lookup key carrying one capital
# letter never matches the lowercased log address, so the seat lands nothing
# and reads as "this wallet holds no card" — which is the healthy answer for
# almost every wallet, so nobody can tell. A `priceValue` written for a token
# with no currency (MetaMask Card can spend WETH, and the chain carries no
# price) publishes a bare number every surface downstream reads as dollars.
# A cursor advanced before the save skips those blocks FOREVER on a failed
# save. And a bridge nothing sweeps, or whose `clearState` unwatch never calls,
# is a seat that can only be empty or one that stays lit for a wallet that is
# gone. None of the four can be seen by reading the feed.
step "Card-spend audit"
python3 "$ROOT/scripts/card-spend-audit.py" --self-test >/dev/null \
  || fail "the card-spend audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/card-spend-audit.py" \
  || fail "an onchain-card seat can silently land nothing, or claim money it cannot know — see above"
print -P "%F{green}✓ card-spend audit%f"

# A lead that would draw AIR (prd §772). §766 ruled that a room's lead is a
# statement, a body and a foot and that "nothing in it is air it could honestly
# fill" — and the body zone shipped with one possible filler, `summary`, which
# an article has and a notice, a screenshot, a chat and a contact do not. The
# ruling reached RSS and left every other kind drawing a sentence over 176pt of
# black, and it took a user's screenshot to see it, because the lead RENDERS
# perfectly and what is wrong is what is not there. Holds the ladder's wiring:
# every face reaches it, the `ViewThatFits` candidates are literal (a `ForEach`
# inside one is a single subview, so the fit silently stops working), the cast
# is a shelf rather than an overlapping pile, and the lead holds one well.
step "Lead-body audit"
python3 "$ROOT/scripts/lead-body-audit.py" --self-test >/dev/null \
  || fail "the lead-body audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/lead-body-audit.py" || fail "a lead's body would draw air — see the output above"
print -P "%F{green}✓ lead-body audit%f"

# A share control left on the AUTOMATIC button style inside a `List` row is
# not a button in a row — SwiftUI gives the ROW its action (prd §693). The
# account pages draw their whole act as one row, so RSS's unstyled "Export as
# OPML" took the follow field's taps: the user could not paste a fourth feed
# because reaching for the field raised the share sheet, and the empty state
# worked because with no feeds the link is not drawn. Five of six sites
# already carried `.buttonStyle(.plain)`; one did not, and nothing could see
# it — the build is clean and the screen renders identically either way.
step "ShareLink style audit"
"$ROOT/scripts/sharelink-style-audit.py" --self-test >/dev/null \
  || fail "the sharelink-style audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/sharelink-style-audit.py" || fail "a share control in content takes its row's taps — see the output above"
print -P "%F{green}✓ sharelink style audit%f"

# Two hand-rolled template shapes a text check can tell apart objectively
# (prd §715): a plain ProgressView and the reading sheet's detents. Everything
# else the §715 sweep moved is a judgement a lint would cry wolf on, and is not
# checked. Check C is a capsule drawn by hand (prd §746); check D is a Button
# styled `.plain`, which presses with a flicker (prd §965).
step "Design-template audit"
"$ROOT/scripts/ds-template-audit.py" --self-test >/dev/null \
  || fail "the design-template audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/ds-template-audit.py" || fail "a template is drawn by hand outside Design/ — see the output above"
print -P "%F{green}✓ design-template audit%f"

# Design drawn by hand outside Design/ — raw font sizes, literal colours,
# curves, radii and paddings, and row views that compose no row component —
# held to the count each file had on 2026-12-18 (scripts/handrolled-baseline.json).
# A file over its count fails; a fix that lowers one is taken in with --lower.
step "Hand-rolled design audit"
"$ROOT/scripts/handrolled-audit.py" --self-test >/dev/null \
  || fail "the hand-rolled design audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/handrolled-audit.py" || fail "design drawn by hand outside Design/ grew — see the output above"
print -P "%F{green}✓ hand-rolled design audit%f"

# A `UserDefaults` write inside a lock is a synchronous notification post
# inside a lock, and SwiftUI observes that notification: its observer takes
# the update lock that every view body already holds while waiting for the
# store's own lock. That is a two-lock deadlock, and it killed build 570 on
# the user's phone — main thread stuck in `ViewBodyAccessor.updateBody`, a
# bridge sweep stuck in `UserDefaultObserver.userDefaultsDidChange`, the app
# frozen on every page until the watchdog took it (prd §721). Five stores
# shipped the shape; the audit reported exactly those five and nothing else
# over the pre-fix tree, and zero after. Persist through `DefaultsWrite`.
step "Defaults-lock audit"
"$ROOT/scripts/defaults-lock-audit.py" --self-test >/dev/null \
  || fail "the defaults-lock audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/defaults-lock-audit.py" || fail "a lock is held across a defaults write — see the output above"
print -P "%F{green}✓ defaults-lock audit%f"

# The day divider is the one line of type in the brand pink, and only a label
# that names a TIME wears it (prd §740). A room grouped by something else
# ("Your wallets", a repository, "Waiting on you") passes `dated: false`; the
# nine that do are a floor, and `#FA2D48` is spelled once, in DesignTokens, so
# the mark and the dividers cannot drift to two pinks. It reads shapes, not
# colours: a wrong hex value or a room that should have opted out and didn't
# passes this and is wrong on screen.
step "Day-divider audit"
"$ROOT/scripts/day-divider-audit.py" --self-test >/dev/null \
  || fail "the day-divider audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/day-divider-audit.py" || fail "a day divider lost the brand ink, or a named group lost its opt-out — see the output above"
print -P "%F{green}✓ day-divider audit%f"

# A title carries no separators (prd §915): a bridge that composes a title
# with ` · ` puts two facts in one slot, and every failure renders as a
# perfectly ordinary row. The audit fails a `title:` / `title =` / demo
# `row(.kind, "…"` literal carrying the dot outside the money allowances
# (`BandRow.titleMoney`'s own seam, §900), a stale allowance, and any hand
# split of `" — "` that bypasses `TitleSeam.split`.
step "Title-seam audit"
"$ROOT/scripts/title-seam-audit.py" --self-test >/dev/null \
  || fail "the title-seam audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/title-seam-audit.py" || fail "a title carries a separator, or a seam is split by hand — see the output above"
print -P "%F{green}✓ title-seam audit%f"

# A shortened address is its tail, `...e07a` (prd §1553): one spelling, in
# `Shared/AddressTail.swift`. A both-ends shortener, a tail spelled by hand
# or an old-spelling short id in data renders as an ordinary row, so only a
# check sees it.
step "Address-tail audit"
"$ROOT/scripts/address-tail-audit.py" --self-test >/dev/null \
  || fail "the address-tail audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/address-tail-audit.py" || fail "an address is shortened somewhere other than AddressTail, or at both ends — see the output above"
print -P "%F{green}✓ address-tail audit%f"

# Every Move page is one deck, its bodies the template's (prd §1992): a
# scroll, a sentence or a fact row drawn by hand on one page drifts from the
# rest, and a fix made to one never reaches the others.
step "Move-deck audit"
"$ROOT/scripts/move-deck-audit.py" --self-test >/dev/null \
  || fail "the move-deck audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/move-deck-audit.py" || fail "a Move page draws its own body or foot instead of MoveDeck.swift's — see the output above"
print -P "%F{green}✓ move-deck audit%f"

# Every token list in Move is `MoveTokenGrid` (prd §1910): a token and its
# network are one pick, drawn one way. A token tile or row drawn by hand on
# one verb renders fine and looks different from every other, so only a
# check sees it.
step "Move token-grid audit"
"$ROOT/scripts/move-token-grid-audit.py" --self-test >/dev/null \
  || fail "the Move token-grid audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/move-token-grid-audit.py" || fail "a Move screen draws a token list by hand — see the output above"
print -P "%F{green}✓ Move token-grid audit%f"

# Every source room's head composes the shared chassis (prd §745). Twenty-two of
# twenty-six heads were drawn by hand the day their source landed — one anatomy
# at four gap rungs, two footnote rungs and ten copies of one row — and §495
# already recorded that shared components never held a shared template. It fails
# a `*RoomCard` whose own body names neither `DSRoomChassis` nor `DSRoomSlot`,
# or paints its own widget surface. It reads shapes, not layouts: a hand-drawn
# stack wrapped in one `Block` passes it and is wrong on screen.
step "Room-chassis audit"
"$ROOT/scripts/room-chassis-audit.py" --self-test >/dev/null \
  || fail "the room-chassis audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/room-chassis-audit.py" || fail "a room head is drawn by hand instead of composing DSRoomChassis — see the output above"
print -P "%F{green}✓ room-chassis audit%f"

# THE ELEVATED CARD HAS ONE CALLER LEFT (prd §759). Five passes deleted
# `dsWidgetSurface` from every kind of block in the app, each after its own
# report: rows and the reading cover (§749), account pages (§708), the wallet
# family's Actions and Readings (§757), every room head (§758), and the
# remaining forty-four (§759). The sixth session will paste it onto the next
# block it writes — it is one line, it reads as harmless, and it renders as a
# tidy card in every screenshot, every sweep and every build. Only a grep
# catches that. `DSScopeTiles` keeps it: a tile you press needs an edge.
step "Plate audit"
"$ROOT/scripts/plate-audit.py" --self-test >/dev/null \
  || fail "the plate audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/plate-audit.py" || fail "the elevated card is back on content — see the output above"
print -P "%F{green}✓ plate audit%f"

# Section-glyph audit (2026-10-23, user: "look how all this stuff has different
# indentation on the headers"; "can you sweep the app and check everywhere"): a
# section name's 17pt glyph drawn at its own width pushed each title to its own
# x — Security's Signatures, Delegations and Approvals, Home's Overview and
# Accounts. Six headers drew the shape by hand; every one frames the glyph at
# `DSRoomChassis.headGlyph`. A screenshot shows a 3pt step only beside its
# neighbour, so only a read of the source catches the seventh.
step "Section-glyph audit"
"$ROOT/scripts/section-glyph-audit.py" --self-test >/dev/null \
  || fail "the section-glyph audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/section-glyph-audit.py" || fail "a section name's glyph stands at its own width — see the output above"
print -P "%F{green}✓ section-glyph audit%f"

# Verb-row audit (prd §1324): the slab buttons — `DSSlabButton`, `DSSlabDoor` —
# draw as rows. A `.background(` or the slab's own shape coming back inside
# either is the backed button the user retired; no screen sweep tells a row
# from a slab, so only a read of `Design/DSSlab.swift` catches it.
step "Verb-row audit"
"$ROOT/scripts/verb-row-audit.py" --self-test >/dev/null \
  || fail "the verb-row audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/verb-row-audit.py" || fail "a slab button has a backing again — see the output above"
print -P "%F{green}✓ verb-row audit%f"

# The best-wallet spec's code read (2026-12-08) found five things the wallet
# showed or sent untruly: Home's age stamp never drawn, Swap's figure blanking
# on every key, your own move not moving the balance, a move left in the
# background never saying it landed, and Railgun's screening node asked about
# your notes outside Tor. None fails a build or a sweep, so each is held here.
step "Wallet-honesty audit"
"$ROOT/scripts/wallet-honesty-audit.py" --self-test >/dev/null \
  || fail "the wallet-honesty audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/wallet-honesty-audit.py" || fail "the wallet shows or sends something untrue again — see the output above"
print -P "%F{green}✓ wallet-honesty audit%f"

# Every Wallet service goes through Tor or is a written exception with its
# reason (best-wallet spec, check 3). A new service declared without
# `throughTor` compiles, ships and shows your IP beside your address.
print -P "%F{cyan}▶ Address-route audit%f"
"$ROOT/scripts/address-route-audit.py" --self-test >/dev/null \
  || fail "the address-route audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/address-route-audit.py" || fail "a Wallet service is outside Tor with no written exception — see the output above"
print -P "%F{green}✓ address-route audit%f"
# Faces and token icons load through Tor (spec 2026-12-10 item 9): an
# AsyncImage or URLSession.shared beside a face shows your IP to the host.
print -P "%F{cyan}▶ Image-route audit%f"
"$ROOT/scripts/image-route-audit.py" --self-test >/dev/null \
  || fail "the image-route audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/image-route-audit.py" || fail "a face or icon loads outside Tor — see the output above"
print -P "%F{green}✓ image-route audit%f"

# A landed row carries its door (prd §909, §912). `Thing.init` defaults
# `content` to "", so a row with nowhere to go is the path of least resistance
# and looks like every other row in every screenshot — the Safe signature that
# asks you to go and sign shipped that way, beside Wise and Privy, each
# with the hash or id naming its page in hand. Only a grep over the
# constructions catches it; the root-page case is §912's per-bridge list.
step "Empty-door audit"
"$ROOT/scripts/empty-door-audit.py" --self-test >/dev/null \
  || fail "the empty-door audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/empty-door-audit.py" || fail "a landed row has no door — see the output above"
print -P "%F{green}✓ empty-door audit%f"

# Keeps the "What this app reaches" registry complete (prd §205): every host
# the app calls must be disclosed in NetworkReach.swift or the explicit
# non-reach denylist — an undisclosed fetch host fails here.
step "Network-reach audit"
"$ROOT/scripts/network-reach-audit.sh" --self-test >/dev/null \
  || fail "the network-reach audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/network-reach-audit.sh" || fail "a network host isn't disclosed — see scripts/network-reach-audit.sh"
print -P "%F{green}✓ network-reach audit%f"

# THE DEMO REACHES NOTHING, checked at the function that reads the network,
# not at whichever caller happens to be gated today (2026-08-15). This is
# ENS.swift's own version of the rule `WalletIngest.holdings()` already
# follows: `resolve`/`reverseName`/`avatar` are the ONLY doors to
# api.ensideas.com, and every one of them must refuse before its network
# read when `DemoMode.isActive`. Caught live: `WalletScreen.onAppear` calls
# `WalletStore.loadAvatars()` directly, bypassing `BridgeRefresh`'s demo
# early-return, and nothing downstream noticed until the dynamic "Demo
# reaches nothing" step (further down) had its own false-positive fixed —
# a dirty NetworkLedger from real testing had been hiding a real leak
# behind 29 lines of noise. This static check is cheap insurance against
# a FOURTH caller doing the same thing silently: it can't prove the demo
# reaches nothing (only the dynamic step, on-device, can), but it can prove
# the one choke point every caller goes through still refuses.
step "ENS demo gate"
ENS_FILE="$ROOT/Casberi/Casberi/Model/ENS.swift"
for fn in "static func resolve" "static func reverseName" "static func avatar"; do
  # The guard must appear in the ~3 lines after the signature — right at the
  # top, before any network read, not merely somewhere in the function body.
  if ! awk -v fn="$fn" 'index($0, fn) { found=1; count=0 }
       found && count<=3 { if (index($0, "DemoMode.isActive")) { print "OK"; exit }; count++ }' \
       "$ENS_FILE" | grep -q OK; then
    fail "ENS.$(echo "$fn" | awk '{print $NF}') has no DemoMode.isActive guard at its top — see scripts/verify.sh's own comment above this check"
  fi
done
print -P "%F{green}✓ ens demo gate (resolve/reverseName/avatar all refuse in demo)%f"

# Keeps every catalogued Info.plist key carrying a real source-language value
# (ITMS-90738). Static, no build — and the only gate that can see this class:
# a key with no `en` entry compiles to its own key NAME in en.lproj and
# overrides the target's INFOPLIST_KEY_* string, so builds 267/268 shipped
# every permission prompt reading "NSPhotoLibraryUsageDescription" and the
# app name reading "CFBundleDisplayName". xcodebuild succeeded, the sweep
# passed, and App Store Connect caught it hours after upload, by email.
step "Info.plist strings audit"
"$ROOT/scripts/infoplist-strings-audit.py" --self-test >/dev/null \
  || fail "the Info.plist strings audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/infoplist-strings-audit.py" || fail "a purpose string resolves to its own key name — see the output above"
print -P "%F{green}✓ infoplist strings audit%f"

# Keeps the product ledger navigable (docs/prd.md). Static, no build. Every
# rule in this repo is cited by `§N` from CLAUDE.md, the audits and ~200 places
# in the source, and until 2026-08-11 nothing checked that one of them resolved:
# twenty-two numbers named two unrelated rulings each, two sections shipped as
# H1, and a whole day of work (nine commits on 2026-08-08) landed with no entry
# at all while forty-eight comments cited its number. All of it invisible — a
# wrong `§N` in a comment builds, ships, and answers confidently and wrongly.
step "PRD index audit"
"$ROOT/scripts/prd-index-audit.py" --self-test >/dev/null \
  || fail "the PRD index audit's own self-test failed — the check is broken, not the ledger"
"$ROOT/scripts/prd-index-audit.py" || fail "the PRD ledger's numbering or citations drifted — see the output above"
print -P "%F{green}✓ prd index audit%f"

# The generator behind `Model/WalletbeatDirectory.swift` (prd §419), proving its
# own rules still hold. PURE — it runs against fixtures, reaches no host, and is
# therefore the half of this generator that belongs in a deterministic pass; the
# STALENESS half needs the network and lives in `live-integrations.sh` instead.
#
# It is here because the self-test existed and NOTHING RAN IT — the same class
# §422 found twice in this feature (`NoteMoments.checkLinkCrossings` and
# `checkWikilinkReachBack` shipped with no caller). What it catches is a
# generator that has stopped distilling correctly: an EXEMPT rating folded into
# UNRATED, an unknown rating silently dropped (which SHRINKS the bar rather than
# erroring), a hardware wallet losing its `maintenance` dimension, or a quote in
# a wallet name breaking the Swift file it emits. Every one of those renders as
# a perfectly plausible directory row carrying Walletbeat's name over numbers
# they did not publish (§83). Note this file is a `*-snapshot.py`, so the
# "Self-test completeness" guard above — which globs `*-selftest.*` and
# `*-audit.*` — could never have found it.
step "Walletbeat snapshot generator self-test"
"$ROOT/scripts/walletbeat-snapshot.py" --self-test >/dev/null \
  || fail "the Walletbeat snapshot generator's own self-test failed — the generator is broken, so the next regenerate would write a wrong directory"
print -P "%F{green}✓ walletbeat snapshot generator self-test%f"

# The L2BEAT bundle's GENERATOR, self-tested (prd §428). Pure and offline — it exercises the
# distilling, the milestone parse and the Swift rendering against fixtures, so a change to
# how the snapshot is built is caught here rather than at the next regeneration.
#
# Its `--check` (does the checked-in bundle still match what L2BEAT publishes) is NOT here
# and must not be: that needs network, which would break this pass's deterministic contract
# — the same line `live-integrations.sh` exists on the other side of. It runs there,
# warn-only, and again at ship time.
# The Uniswap v4 pool list's MEASURER, self-tested (prd §1682). Offline: the parser
# against the shipped YourAccountSwap.swift (so an edit to the lists that it can no
# longer read is caught here, not by a silent nightly), the key hash against a
# measured pool id, and the drift diff. Its `--check` needs the network and minutes,
# so it runs nightly in `live-integrations.sh`, warn-only, and its findings come
# back to this pass through the live ledger read above.
step "Uniswap v4 pool list self-test"
python3 -I "$ROOT/scripts/uniswap-v4-pools.py" --self-test >/dev/null \
  || fail "the Uniswap v4 pool measurer's self-test failed — run scripts/uniswap-v4-pools.py --self-test"
python3 -I "$ROOT/scripts/aztec-drift.py" --self-test >/dev/null \
  || fail "the Aztec drift check's self-test failed — run scripts/aztec-drift.py --self-test"
print -P "%F{green}✓ uniswap v4 pool list self-test%f"

# The v4 swap fixtures' RECORDER (prd §1680): re-quotes and re-simulates
# `fixtures/direct-swap/uniswap-v4-<network>.json` when the pool list moves.
# Recording needs the network; its self-test (payloads, quote and status
# decoding, one failed call writes nothing) is offline and runs here.
step "Direct-swap recorder self-test"
python3 -I "$ROOT/scripts/direct-swap-record.py" --self-test >/dev/null \
  || fail "the direct-swap recorder's self-test failed — run scripts/direct-swap-record.py --self-test"
print -P "%F{green}✓ direct-swap recorder self-test%f"

step "L2BEAT snapshot generator self-test"
python3 "$ROOT/scripts/l2beat-snapshot.py" --self-test >/dev/null \
  || fail "the L2BEAT snapshot generator's self-test failed — run scripts/l2beat-snapshot.py --self-test"
print -P "%F{green}✓ l2beat snapshot generator%f"

# The Themes treemap draws every tag it isn't told to exclude, so a bridge's own
# state label ("Post", "Watchlist", "Pending") clusters as a THEME — and being
# machine-stamped on every row it lands, it outnumbers any real subject by
# orders of magnitude and takes the cells. Mechanical because the failure is
# invisible: the map renders perfectly, and only someone who knows what their
# own corpus is about can see the cell is bookkeeping. `mechanicalTags`'s facet
# half derives from `Retriever.facetTags`; this is what keeps its hand half —
# the bridge status labels, which have no registry to read — provably complete.
step "Theme tags audit"
"$ROOT/scripts/theme-tags-audit.py" --self-test >/dev/null \
  || fail "the theme-tags audit's own self-test failed — the check is broken, not the tree"
"$ROOT/scripts/theme-tags-audit.py" || fail "a stamped tag is ruled neither subject nor mechanical — see the output above"
print -P "%F{green}✓ theme tags audit%f"

# Keeps the connect pages from regrowing their wall of text (prd §315).
# Static, no build. It is mechanical for the reason every rule in this file is
# mechanical: the copy has now been de-walled twice from memory (§218b's "one
# gray sentence", §314's single footer) and grown back both times — by §315
# Instagram's connect page ran ~145 words before you had done anything, and the
# fact that mattered most ("this is an import, nothing syncs") was last on the
# screen in the tier reserved for timestamps.
step "Setup copy audit"
"$ROOT/scripts/setup-copy-audit.py" --self-test >/dev/null \
  || fail "the setup copy audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/setup-copy-audit.py" || fail "a connect page drifted past its copy budget — see the output above"
print -P "%F{green}✓ setup copy audit%f"

# The same rule for every OTHER screen (prd §748, user: "one explaining
# sentence per screen at most, and only if it says something the controls
# don't"). The audit above holds the connect pages; everywhere else the rule
# lived in memory, which is how §218b's "one gray sentence" grew back to five.
# An explaining sentence has one view, `DSFootnote`, and this counts it: one
# per screen file unless a reasoned allowance names the file, and no footer or
# footnote-rung sentence drawn by hand in tertiary ink.
step "Footnote audit"
"$ROOT/scripts/footnote-audit.py" --self-test >/dev/null \
  || fail "the footnote audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/footnote-audit.py" || fail "a screen grew a second explaining sentence, or drew one by hand — see the output above"
print -P "%F{green}✓ footnote audit%f"

# The setup screen's SHAPE, where the copy audit above governs its words
# (prd §608). Static, no build. Mechanical for the reason the copy audit is:
# the vocabulary was standard and the ANATOMY was not — sixty-two screens
# arranging the same six shared blocks in forty-eight distinct orders, seven
# chassis modifiers copy-pasted sixty-two times with two copies already
# missing one, and a failure tone carried in a separate Bool that §252 had
# already caught five screens getting wrong. None of that is visible from a
# build, a screenshot, or the copy audit.
step "Setup anatomy audit"
python3 "$ROOT/scripts/setup-anatomy-audit.py" --self-test >/dev/null   || fail "the setup anatomy audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/setup-anatomy-audit.py"   || fail "a setup screen drifted out of the family's anatomy — see the output above"
print -P "%F{green}✓ setup anatomy audit%f"

# The connect family's ARRANGEMENT, after §315 made its WORDS mechanical.
# Static, no build. Same reason, one layer over: on 2026-08-29 the L2BEAT
# connect page was reported as "totally messy like it was just thrown together
# with the thing to watch at the bottom" and every check here was green over
# it — and its Walletbeat twin carried all five defects line for line, so the
# drift had already propagated once by copy-paste, which is the shape a script
# catches and a reading does not. Three checks, each MEASURED against the clean
# tree before it was kept (a check that fires on healthy code gets turned off
# within a week, and then the rule is back in memory where it started): one
# control is one shape, the sync result reports LAST in its block, and a
# control below a connect screen's identity area is a slab and not a blue text
# link. Two more were built, measured and REFUSED in the script's own header —
# the shelf-gate check reports five findings on a clean tree and none of them
# is real, so that one defect is PREVENTED instead, by `AssetRosterShelf`
# refusing to draw at count 0, which this audit's fourth check guards.
step "Connect shape audit"
"$ROOT/scripts/connect-shape-audit.py" --self-test >/dev/null \
  || fail "the connect shape audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/connect-shape-audit.py" || fail "a connect page's arrangement drifted — see the output above"
print -P "%F{green}✓ connect shape audit%f"

# The VERB half of the same family (prd §613). §190 gave a manage page one
# shape and the audits above made its words and its arrangement mechanical;
# the one control every connect screen is FOR stayed hand-rollable, and four
# of them were hand-rolled — a tint-filled Capsule on the token sheet and
# three glass pills on the bridge detail screen, each a different height,
# radius and material from the slab beside it. Renders perfectly, every time,
# which is why a doc comment could not hold it. Full-width is what keeps this
# from crying wolf and it is MEASURED: without that clause the count on a
# clean tree goes 0 → 14, every one a chip ("Max", "Watch", "Approve") that is
# correctly not a slab.
step "Primary verb audit"
python3 "$ROOT/scripts/primary-verb-audit.py" --self-test >/dev/null \
  || fail "the primary verb audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/primary-verb-audit.py" \
  || fail "a screen's filled verb is hand-rolled — use DSSlabButton / DSActVerb (prd §613)"
print -P "%F{green}✓ primary verb audit%f"

# Every Wallet list row at one pitch (prd §1482). Static, no build. The user
# reported it three times ("the spacing of text is different on each screen
# in wallet"); two passes fixed the rows they looked at and nothing held the
# rest, so the fourth row written drifted again. A screenshot sweep cannot
# see a 55pt row beside a 52pt one; a check that names the numbers can.
step "Wallet row audit"
python3 "$ROOT/scripts/wallet-row-audit.py" --self-test >/dev/null \
  || fail "the wallet row audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/wallet-row-audit.py" \
  || fail "a Wallet row stands off the one pitch — use walletListRow() / walletStackRow() / walletRowPitch() (prd §1482)"
print -P "%F{green}✓ wallet row audit%f"

# Every row in the app is one pitch (prd §1957): a hand-set `minHeight` on a
# row drifts from `DSFeed.headHeight` one file at a time, and a 48pt row
# beside 40pt ones is caught by eye only. A per-file ratchet of the controls.
step "Row pitch audit"
python3 "$ROOT/scripts/row-pitch-audit.py" --self-test >/dev/null \
  || fail "the row pitch audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/row-pitch-audit.py" \
  || fail "a row sets its own height — name DSFeed.headHeight (prd §1957)"
print -P "%F{green}✓ row pitch audit%f"

# The Wallet's waits stay cut (prd §1732, docs/specs/wallet-perf-spec.md). Static,
# no build. It fails the balance history decoded per read, a second holdings
# read per wallet in a pass, the total's extras or the filters' reads waiting
# behind the holdings, a rider or the pass run untimed, and the scope
# resolved per row: each compiles and draws right, only slower.
step "Wallet perf audit"
python3 "$ROOT/scripts/wallet-perf-audit.py" --self-test >/dev/null \
  || fail "the wallet perf audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/wallet-perf-audit.py" \
  || fail "a Wallet wait came back — see the output above (prd §1732)"
print -P "%F{green}✓ wallet perf audit%f"

# Every row in the APP at one pitch (prd §1496), the Wallet audit's rule
# carried everywhere. Static, no build. Asked to sweep the app, 52 rows drawn
# by hand outside the templates were found, 33 off the 2pt title gap and
# several at 48–64pt heads (Move's choices, Markets, the follow trays,
# Addresses, every account page). It finds a row by its anatomy — a body20
# title over a 12pt line — in any file, so a new screen is held without
# being listed.
step "Row anatomy audit"
python3 "$ROOT/scripts/row-anatomy-audit.py" --self-test >/dev/null \
  || fail "the row anatomy audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/row-anatomy-audit.py" \
  || fail "a row stands off the one pitch — the 2pt title gap and DSFeed.headHeight (prd §1496)"
print -P "%F{green}✓ row anatomy audit%f"

# Keeps every Keychain write device-only and non-syncing (prd §277). Static,
# no build. The failure it catches is invisible at runtime — a key stored with
# the wrong accessibility works perfectly and also rides an encrypted backup
# onto another device — so it can only ever be caught mechanically.
# Keeps the "Hide wallet balances" toggle's promise true (prd §374). A wallet
# view that calls a raw formatter instead of `WalletValue` renders perfectly
# and leaks the figure the setting says it hides, while the toggle still sits
# in Privacy claiming otherwise — invisible at runtime, so mechanical or not at
# all. Static, no build.
step "Hide-balances audit"
python3 "$ROOT/scripts/hide-balances-audit.py" --self-test >/dev/null \
  || fail "the hide-balances audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/hide-balances-audit.py" \
  || fail "a wallet view prints a figure outside the §374 gate — see the output above"
print -P "%F{green}✓ hide-balances audit%f"

step "Keychain policy audit"
"$ROOT/scripts/keychain-audit.py" --self-test >/dev/null \
  || fail "the keychain audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/keychain-audit.py" || fail "a keychain write isn't device-only — see the output above"
print -P "%F{green}✓ keychain audit%f"

# Keeps the receipts screen's coverage claim true (prd §277). A new bridge
# written with its own URLSession is invisible to the ledger, and the screen
# goes on implying it saw everything — which is exactly how the first version
# of this feature shipped.
step "Receipts coverage audit"
"$ROOT/scripts/receipts-coverage-audit.py" --self-test >/dev/null \
  || fail "the receipts audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/receipts-coverage-audit.py" || fail "a network call isn't recorded — see the output above"
print -P "%F{green}✓ receipts coverage audit%f"

# Every stored `Thing` property has a CloudKit field (docs/cloudkit-deploy.md).
# A TestFlight/App Store build mirrors to PRODUCTION and CloudKit never
# auto-creates schema there, so an undeployed field doesn't fail loudly — plain
# notes keep syncing while every voice note, social post and screenshot fails
# its export forever. Found 25 fields behind on 2026-08-01, invisible for
# months. Static: it proves the model matches the checked-in snapshot, which
# makes the deploy impossible to FORGET; `--live production` is what proves it
# HAPPENED, and stays out of here because it needs network.
step "CloudKit schema audit"
"$ROOT/scripts/cloudkit-schema-audit.py" --self-test >/dev/null \
  || fail "the CloudKit schema audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/cloudkit-schema-audit.py" || fail "a Thing property has no CloudKit field — see the output above"
print -P "%F{green}✓ cloudkit schema audit%f"

# `SecretScan` is well tested and nothing checked it was still CALLED. The
# scrubber's own fixtures prove it classifies; this proves the ~20 call sites
# across the eight egress files still exist, so one deleted `redacted(` can no
# longer leave every check green while the app hands a recovery phrase to a
# provider, to Spotlight, or to whatever is on the far end of the MCP
# listener. It found a real one on its first run: `SearchCasberiIntent` built
# the dialog Siri SPEAKS out of raw titles while the snippet rows beside it,
# and both of `AskCasberiIntent`'s paths, all redacted correctly.
step "Redaction coverage audit"
python3 "$ROOT/scripts/redaction-coverage-audit.py" --self-test >/dev/null \
  || fail "the redaction audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/redaction-coverage-audit.py" \
  || fail "corpus text leaves the process unscrubbed — see the output above"
print -P "%F{green}✓ redaction coverage audit%f"

# The OTHER redaction — the app-switcher privacy cover (§14, goal 6), which
# `handleDeactivation` raises over the whole shell on any non-active scene
# phase and exactly one line ever lowers again. That line sat BELOW
# `handleActivation`'s two-second debounce, so a Control Centre pull, a
# notification swipe or a quick peek at the app switcher left the entire corpus
# on screen as grey placeholder bars with no way back but leaving again and
# waiting the window out. Reported 2026-08-29 as "the app is loading very
# slowly" — nothing was loading. Mechanical because it is invisible to
# everything else here: it compiles, every audit passes, the screen sweep
# photographs a redacted screen that looks exactly like a screen mid-load, and
# no harness in this repo can drive a scene phase at all.
step "Privacy cover audit"
python3 "$ROOT/scripts/privacy-cover-audit.py" --self-test >/dev/null \
  || fail "the privacy-cover audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/privacy-cover-audit.py" \
  || fail "the app-switcher redaction can be raised and not lowered — see the output above"
print -P "%F{green}✓ privacy cover audit%f"

# The THIRD watchdog of the same family, and the first one nobody was looking
# at (prd §642). iOS launches this app with nobody there — `WalletBackgroundRefresh`
# submits a `BGAppRefreshTask` on every background — and a scene-based app still
# gets its window scene connected, so SwiftUI built the whole shell for a frame
# that would never be shown. Build 534 died in one graph update:
# `GraphHost.flushTransactions` → `DynamicBody.updateValue` →
# `_swift_getGenericMetadata`, `procRole: Background`, "exhausted real (wall
# clock) time allowance of 10.00 seconds". The arithmetic is the app's own:
# first paint is 1.3s (§628) and the report reads 16% CPU, so that build is
# about eight seconds of wall clock against a ten-second wall.
#
# Mechanical because NO MACHINE HERE CAN BACKGROUND-LAUNCH AN APP. The
# simulator will not do it; `-forceBackgroundLaunch YES` proves the branch
# renders and proves nothing about the watchdog. The build is clean, every
# other audit passed on the crashing binary, and the screen sweep photographs a
# perfectly healthy app. A rule nothing can exercise is held statically or not
# at all.
step "Background launch audit"
python3 "$ROOT/scripts/background-launch-audit.py" --self-test >/dev/null \
  || fail "the background-launch audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/background-launch-audit.py" \
  || fail "the shell can be built for a scene connected in the background — see the output above"
print -P "%F{green}✓ background launch audit%f"

# A view body must not write the @Observable state it reads (PERF 2026-09-01).
# `ShellChrome`'s generated setter mutates unconditionally, so a body that
# assigns `chrome.x` and reads it back in the same pass invalidates itself for
# as long as the room is on screen. Mechanical because the rule was ALREADY
# WRITTEN DOWN — `FeedScreen.memo`'s own doc states it, which is why `memo` is a
# plain class — and it still reached two rooms: one devnet wrote its sections
# from inside `roomBody`, Frames copied it three weeks later, and both shipped
# while Wallet did the same publish correctly from `.onChange` in the same
# file. Invisible to everything else here: it compiles, it renders
# perfectly, and the screen sweep photographs a correct screen. Its second check
# guards the swipe budget's own one-line guard on the two `@Query`-staleness
# safety nets, whose absence puts an unbounded main-actor fetch inside every
# room swipe and goes red nowhere.
step "Body-publish audit"
python3 "$ROOT/scripts/body-publish-audit.py" --self-test >/dev/null \
  || fail "the body-publish audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/body-publish-audit.py" \
  || fail "a view body writes the observable state it reads — see the output above"
print -P "%F{green}✓ body-publish audit%f"

# THE SAME FAMILY, COUNTED RATHER THAN SHAPED (prd §646). Reading a `@Query`
# array is a fetch AND a per-model `Codable` snapshot, and it is not cached
# between reads — so build 537 materialised one room FOUR times per body pass
# (twice for `safetyNetKey`, which two `.task(id:)` modifiers share, once for
# the emptiness test, once for the rows) and died `0x8BADF00D` process-exit with
# 5.588s of application CPU at 16%. It is the one watchdog of that family whose
# report symbolicates, and it named `FeedScreen.roomBody.getter` exactly.
# Nothing else here can see it: the build is clean, every other audit passed on
# the crashing binary, and no simulator asks an app to terminate under a real
# CPU quota. Mutation-probed against FeedScreen.swift itself — an inline
# `things.count` key, `safetyNetKey` losing its guard, and a second read
# returning to `roomBody` all go 0 → 1.
step "Query-read audit"
python3 "$ROOT/scripts/query-read-audit.py" --self-test >/dev/null \
  || fail "the query-read audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/query-read-audit.py" \
  || fail "a view materialises its @Query more than it needs to — see the output above"
print -P "%F{green}✓ query-read audit%f"

# An UNBOUNDED whole-corpus `FetchDescriptor<Thing>` on a main-actor path is
# this codebase's most-repeated performance bug: it has re-entered at least
# four times by four different routes (the kept-ask branches, the Composer's
# settle block, the two `@Query`-staleness safety nets, and the rooms' own body
# writes), and every one of them was found by sampling a device rather than by
# any check here. It is invisible to everything else: it compiles, it renders
# correctly, and it only hurts in proportion to how much the person has saved —
# so it ships fine and then degrades for exactly the people who use the app
# most. The registry is the point: an entry names the mechanism that makes an
# unbounded read correct there (a dedupe must see every row; arithmetic over
# the corpus must see every row; the pinned room is as long as you made it by
# hand), so switching the check off for a file is not something anyone can do
# quietly. Its stated ceiling, in its own docstring: it holds the WHOLE-corpus
# class plus the @Query-backed render-path cases, NOT every predicated fetch in
# the tree — that was measured at 163 entries, nearly all off-render-path
# bridge dedupe reads, which is a snooze wearing a registry's clothes
# (`ref-shape-audit.py`'s refused reverse direction, same reasoning).
# Five costs that ran PER ROW PER BODY EVALUATION (prd §626), each fixed by
# removing work and each re-introducible by one plausible edit: a quadratic
# watched-id walk (O(n^2) in the room's size), an app-group suite rebuilt per
# read, a Set rebuilt per access, an allocation to prove a negative, and an
# image decoded inside a row's body. Plus a sweep for the last of those
# anywhere in the tree.
#
# There is NO scroll instrument in this project (docs/specs/perf-spec.md P3), so
# nothing that RUNS can tell you these are still in place: the build is happy
# either way, every self-test passes either way, and the only symptom is "the
# feed feels slower on a big corpus" — the report this repo has already chased
# four times down three wrong paths.
# A mutation that changed nothing is not a passing mutation — it is a mutation
# that did not run, printing a line that claims coverage (prd §627). A perl
# substitution is SILENT about a miss, unlike the python string-replace most
# harnesses here use, so a drifted anchor leaves the mutant byte-identical to
# the shipped file: every check passes against it and the run reports
# SURVIVED. That is a correct verdict about a file nobody mutated and a
# completely misleading one about the guard it names. It happened for real in
# room-perf-selftest under §623.
step "Mutation-liveness audit"
python3 "$ROOT/scripts/mutation-liveness-audit.py" --self-test >/dev/null \
  || fail "the mutation-liveness audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/mutation-liveness-audit.py" \
  || fail "a mutation-testing harness cannot tell a dead mutation from a caught one — see above and prd §627"

step "Row-cost audit"
python3 "$ROOT/scripts/row-cost-audit.py" --self-test >/dev/null \
  || fail "the row-cost audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/row-cost-audit.py" \
  || fail "a per-row-per-render cost is back — see the finding above and prd §626"

step "Fetch-bound audit"
python3 "$ROOT/scripts/fetch-bound-audit.py" --self-test >/dev/null \
  || fail "the fetch-bound audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/fetch-bound-audit.py" \
  || fail "an unbounded whole-corpus fetch sits on a main-actor path — see the output above"
print -P "%F{green}✓ fetch-bound audit%f"

# A room head matches its rows by ref prefix, the bridge stamps that prefix in
# a different file, and nothing checked the two agree. When they stop agreeing
# the room does not break, it goes QUIET — every row still landed, the head
# matching none of them, which from outside is "you have none yet". §311's
# retag fetched `privacypools:deposit:` while deposits land `privacypools:dep:`
# so no state tag ever moved and every deposit read Pending for life, cleared
# ones included, for as long as the feature existed. Proven against that exact
# shape in that exact file. Its reverse direction (a row produced under a ref
# no room matches) is deliberately NOT built — measured at 82 findings on a
# clean tree, see the script's header.
step "Ref-shape audit"
python3 "$ROOT/scripts/ref-shape-audit.py" --self-test >/dev/null \
  || fail "the ref-shape audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/ref-shape-audit.py" \
  || fail "a room matches a ref prefix nothing produces — see the output above"
print -P "%F{green}✓ ref-shape audit%f"

# NEVER PRUNE ON AN EMPTY UPSTREAM READ. An un-materialized iCloud folder
# enumerates EMPTY, as does a revoked bookmark and an unmounted volume — read
# as "everything upstream was deleted", any of them wipes a source out of the
# corpus and CloudKit carries that to every other device. Mechanical because
# it had already drifted: `ObsidianBridge` guarded both sides and said why,
# and `FilesBridge` — the bridge it was modelled on, pointed at iCloud Drive
# by its own setup copy — guarded only one. Nine other prunes in the tree get
# this right by four different idioms; each is named in KNOWN_SAFE with the
# literal that proves it, so an exemption defends its own mechanism instead of
# switching the check off.
step "Delete-guard audit"
python3 "$ROOT/scripts/delete-guard-audit.py" --self-test >/dev/null \
  || fail "the delete-guard audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/delete-guard-audit.py" \
  || fail "a prune can fire on an empty upstream read — see the output above"
print -P "%F{green}✓ delete-guard audit%f"

# A wallet-riding seat has NO connect switch (§207) — watching a wallet is the
# whole consent — so its catalog Connect must route to the wallet manager, and
# its Open to the room its rows land in. Both live in `BridgeRouter` and NEITHER
# is a compile-time requirement: `destination(forOffer:)` returns an Optional
# and `HomeRoute.openSetup` guards out on nil, so a seat missing from that list
# has a Connect button that does NOTHING AT ALL, silently. A wallet-riding seat
# shipped exactly that on 2026-08-18 and it was reported ten days later; nothing here
# could see it, because a missing switch case is not an error, catalog-sync
# checks the catalog against the WEBSITE, and the screen sweep proves a page
# painted, never that its button did anything. Mutation-proven three ways
# against the real tree, including a brand-new seat with neither door.
step "Wallet-seat route audit"
python3 "$ROOT/scripts/wallet-seat-route-audit.py" --self-test >/dev/null \
  || fail "the wallet-seat route audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/wallet-seat-route-audit.py" \
  || fail "a wallet-riding seat's Connect or Open leads nowhere — see the output above"
print -P "%F{green}✓ wallet-seat route audit%f"

# The credential tripwire's fixtures (prd §277) — that the shipped patterns and
# thresholds still hide a recovery phrase and still leave an ordinary shopping
# list alone. Reads both out of the Swift source, so re-tuning a number here
# fails rather than silently changing what the app hides.
step "Secret-scan self-test"
"$ROOT/scripts/secret-scan-selftest.py" || fail "the credential tripwire changed behaviour — see the output above"
print -P "%F{green}✓ secret-scan self-test%f"

# The findings filer (2026-10-14) — the nightlies and the screen audit file
# what they find as `claude` issues through it, unattended, into a PUBLIC repo.
# Against a stub `gh`: one issue per finding, a return reopens, only a
# complete run closes by absence, a credential-shaped field files nothing.
step "File-findings self-test"
"$ROOT/scripts/file-findings-selftest.py" || fail "the findings filer changed behaviour — see the output above"
print -P "%F{green}✓ file-findings self-test%f"

# The journeys report (2026-10-14) — what `scripts/journeys.sh` flags when a
# job takes more taps, more typing or more time than its last good run. A
# broken run must never become the baseline the next run is compared with.
step "Journeys report self-test"
"$ROOT/scripts/journeys-selftest.py" || fail "the journeys report changed behaviour — see the output above"
print -P "%F{green}✓ journeys report self-test%f"

# The worker gate (2026-10-14, docs/workers.md) — what lets a Claude worker run
# and commit to public `main` with no review: the switch, the owner's stop
# issue, the daily cap, a suspect a red nightly descends from, the issues it
# may take, the paths and sizes it may commit, and exact reverts. In a scratch
# repo against a stub `gh`; each rule is broken in a copy and must be caught.
step "Worker-gate self-test"
"$ROOT/scripts/worker-gate-selftest.py" || fail "the worker gate changed behaviour — see the output above"
print -P "%F{green}✓ worker-gate self-test%f"

# The recurring "reads a dead Thing" crash class (builds 137/138/139/142/150 —
# five TestFlight-found crashes, one defect). The rule was written down and
# re-broken twice because memory was enforcing it; this makes it mechanical.
# `--self-test` runs first on purpose: a check that cannot fail proves nothing,
# so the audit demonstrates it catches each shape before it certifies the tree.
step "SwiftData liveness audit"
"$ROOT/scripts/swiftdata-liveness-audit.py" --self-test >/dev/null \
  || fail "the liveness audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/swiftdata-liveness-audit.py" || fail "a Thing is read without a liveness guard — see the output above"
print -P "%F{green}✓ swiftdata liveness audit%f"

# A BOUNDED `@Query`'s `.count` is not a change signal (2026-08-12). Static,
# self-tested, no build. It exists because the failure is SILENT and unreachable
# from here: past the fetch bound the count stops changing, so the watcher keyed
# on it simply never fires again — which shipped in both `FeedScreen` and
# `MainSurface` for five days, on corpora larger than any simulator carries.
# See the script's own header.
"$ROOT/scripts/query-count-signal-audit.py" --self-test >/dev/null \
  || fail "the query-count-signal audit's own self-test failed — the check is broken, not the code"
"$ROOT/scripts/query-count-signal-audit.py" || fail "a bounded @Query's count is used as a change signal — see the output above"
print -P "%F{green}✓ query-count-signal audit%f"

# The parity a Catalyst COMPILE cannot see (2026-08-12). Step 1b proves the
# Mac still BUILDS; this is the half that proves nothing quietly went
# Mac-shaped-but-broken — a screen no pass ever opens, an entitlement that
# fails a signed archive weeks later at ship time, a ⌘-digit aimed at a room
# the strip no longer shows there. All three read a REGISTRY IN THE SOURCE
# rather than a hand list, so a new screen/capability/shortcut is covered the
# day it lands and nobody has to remember to flag it.
step "Mac parity audit"
python3 "$ROOT/scripts/mac-parity-audit.py" --self-test >/dev/null \
  || fail "the Mac parity audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/mac-parity-audit.py" || fail "Mac parity drifted — see the output above"
print -P "%F{green}✓ mac parity audit%f"

# The parity NEITHER the Catalyst compile NOR the parity audit above can see
# (2026-08-20). Catalyst honours none of iOS's sheet sizing — `presentationDetents`
# is inert there — so a modal with no explicit sizing becomes a fixed ~540x620
# form sheet, the same size in a 2000pt window as in a 980pt one, reporting a
# COMPACT size class so `dsAdaptiveContentWidth()` no-ops inside it. That was
# the whole of the "made for mobile" report. It is invisible to every other
# check here: it compiles, the iOS build is unaffected by construction, and
# even `verify-mac.sh` opens none of these sheets during its five-screen sweep.
step "Mac sheet audit"
python3 "$ROOT/scripts/mac-sheet-audit.py" --self-test >/dev/null \
  || fail "the Mac sheet audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/mac-sheet-audit.py" || fail "a sheet has no Mac sizing — see the output above"
print -P "%F{green}✓ mac sheet audit%f"

# Demo↔bridge parity: does the demo produce the same SHAPE of record the real
# bridge produces? `demo-selftest.py` checks the demo against itself and the
# catalog; this asks whether a seeded row could pass for a real one. Its own
# self-test runs first — a check that cannot fail proves nothing.
step "Demo parity audit"
python3 "$ROOT/scripts/demo-parity-audit.py" --self-test >/dev/null \
  || fail "the demo parity audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/demo-parity-audit.py" || fail "demo parity drifted — see the output above"
print -P "%F{green}✓ demo parity audit%f"

# ── Self-test COMPLETENESS guard (2026-08-12) ───────────────────────
# The self-tests below are hand-listed, because the comment above each one is
# the only written record of WHY that harness exists and what silent wrong
# answer it catches — collapsing them into a glob would run the same checks
# and throw all of that away. A hand list is fine; a hand list nobody proves
# COMPLETE is not, and this one had quietly drifted: `address-safety`,
# `chatimport`, `claudecode`, `cursor-room`, `frontpage`, `keccak256` and
# `wallet-viz` all existed in `scripts/` and were never run by this pass, so
# seven harnesses someone wrote to protect seven features had been dead
# weight — passing or failing, nobody would have known. `verify-mac.sh` ran
# them the whole time (it globs), so the MAC pass had strictly more logic
# coverage than the iOS one.
#
# So: keep the list, keep the reasons, and make the list provable. This is
# `catalog-sync.sh`'s own shape — a hand-curated set is allowed, as long as
# every member resolves and nothing real is missing from it. A new harness
# fails this pass until it is named below WITH its reason, which is the point:
# the reason is the part that gets skipped when it isn't enforced.
step "Self-test completeness"
typeset -a UNWIRED
# `.sh` AND `.py`: the guard covered only `*-selftest.sh`, so a self-test
# spelled `.py` could be added and never run by either pass with nothing
# complaining. Both that exist today (`secret-scan`, `demo`) happen to be
# wired by hand; that is luck, not a guarantee.
for _st in "$ROOT"/scripts/*-selftest.sh "$ROOT"/scripts/*-selftest.py; do
  [[ -e "$_st" ]] || continue
  grep -q "${_st:t}" "$0" || UNWIRED+=("${_st:t}")
done
# AUDITS TOO (2026-08-19). This guard's own reasoning applied to `*-selftest`
# and stopped there, so the audits stayed a HAND LIST with nothing checking it
# — the exact drift `verify-mac.sh` fixed for itself on 2026-08-12, running
# the other way. That script DISCOVERS `scripts/*-audit.{py,sh}`, so an audit
# added today runs on the Mac nightly and never here, and the failure is
# silent: this pass prints its audits green while skipping the new one.
#
# Still a hand list here rather than a glob, deliberately, for the reason the
# self-test block below gives: the comment above each invocation is the only
# written record of WHY that check exists, and a glob would run all of them
# while throwing every one of those reasons away. So the list stays curated
# and this makes it provably complete — `catalog-sync.sh`'s shape.
for _a in "$ROOT"/scripts/*-audit.py "$ROOT"/scripts/*-audit.sh; do
  [[ -e "$_a" ]] || continue
  grep -q "${_a:t}" "$0" || UNWIRED+=("${_a:t}")
done
(( ${#UNWIRED} == 0 )) \
  || fail "check never run by verify.sh: ${UNWIRED[*]} — add it below with a comment saying what it catches"
print -P "%F{green}✓ check completeness ($(ls "$ROOT"/scripts/*-selftest.sh "$ROOT"/scripts/*-selftest.py "$ROOT"/scripts/*-audit.py "$ROOT"/scripts/*-audit.sh 2>/dev/null | wc -l | tr -d ' ') wired)%f"

# **AND THE OTHER WAY: A CHECK THE PASS RUNS MUST EXIST.** The guard above
# globs the disk and fails on a check nothing runs. Its mirror went unwritten,
# and on 2026-09-08 a commit took one session's harness wiring, ledger entry and
# index lines without the three untracked files doing the work (`git add -A`
# picks untracked files up; a plain `git commit -a` does not). HEAD then wired a
# harness that was not in the repo. **Nobody's build could see it** — every
# working tree had both halves, so only a fresh clone failed, and it failed
# here, confusingly, at the completeness step above. Check 2 is framed
# HEAD-against-HEAD so it never sees your uncommitted work: writing a harness
# and wiring it before committing is fine, and it fires only when the COMMITTED
# tree is broken for everyone else. Mutation-tested against 08b98bc0 itself.
step "Harness-exists audit"
python3 "$ROOT/scripts/harness-exists-audit.py" --self-test >/dev/null \
  || fail "the harness-exists audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/harness-exists-audit.py" \
  || fail "verify.sh runs a script that is not there (see above) — commit it, or fix the citation"
print -P "%F{green}✓ harness-exists audit%f"

# ── The seven the guard above found unwired (2026-08-12) ────────────
# Each existed in `scripts/` and had never once run in this pass. Grouped
# rather than scattered so the gap they came from stays legible.

# Keccak-256 (`Model/Keccak256.swift`), checked against pycryptodome ground
# truth and EIP-55's four published vectors. A hand-rolled crypto primitive
# that drifts from a separately-maintained copy of its tests is worse than no
# primitive: a wrong checksum is a DIFFERENT BUT VALID address, with no crash
# and no warning — and the wrong wallet/Safe label rides along with it.
# Claim links (docs/specs/claim-links-spec.md): the link format the app makes
# and the page reads, a claim known by the key moving (never a zero balance),
# the one transaction a link key signs on the phone (home to your account),
# and the page reaching its two nodes only, serving the source in the repo.
harness "Claim-links self-test" "claim-links self-test" "scripts/claim-links-selftest.sh" "the claim-links self-test failed — run scripts/claim-links-selftest.sh"
# Make private's thread (docs/specs/make-private-chat-spec.md): which places
# take a token and what each answers; an unread figure is never a number.
harness "Private-places self-test" "private-places self-test" "scripts/private-places-selftest.sh" "the private-places self-test failed — run scripts/private-places-selftest.sh"
harness "Pocket-move self-test" "pocket-move self-test" "scripts/pocket-move-selftest.sh" "the pocket-move self-test failed — run scripts/pocket-move-selftest.sh"

# One NFT's approval (2026-12-12): which log is one, whether getApproved still
# names the spender, the revoke's calldata, the token number drawn.
harness "Single-NFT approval self-test" "nft-approval self-test" "scripts/nft-approval-selftest.sh" "the single-NFT approval self-test failed — run scripts/nft-approval-selftest.sh"

harness "Keccak-256 self-test" "keccak256 self-test" "scripts/keccak256-selftest.sh" "the Keccak-256 self-test failed — run scripts/keccak256-selftest.sh"

# Key shape (prd §1162): whose key a paste is, by its issuer's prefix, and what
# a failed paste says by what the provider answered (`KeyShape`, `ConnectFailure`).
harness "Key-shape self-test" "key-shape self-test" "scripts/key-shape-selftest.sh" "the key-shape self-test failed — run scripts/key-shape-selftest.sh"

# Your own model (prd §1478): the address rule (http only to a local host, /v1
# appended, no guessed port), the connect check's status codes, the tool-less
# memory keyed by address and model, and the answer path's wiring (`OwnModel`).
harness "Own-model self-test" "own-model self-test" "scripts/own-model-selftest.sh" "the own-model self-test failed — run scripts/own-model-selftest.sh"

# Address safety (`Model/AddressSafety.swift`). Both functions are pure and
# both fail SILENTLY: a checksum check that answers `unavailable` for
# everything simply never warns, and a lookalike test with a mis-shaped
# display key finds nothing. Neither has any on-screen symptom — the screen
# looks exactly as safe as it did before.
harness "Address-safety self-test" "address-safety self-test" "scripts/address-safety-selftest.sh" "the address-safety self-test failed — run scripts/address-safety-selftest.sh"

# The one shortener (`Shared/AddressTail.swift`, prd §1553): `...xxxx` on every
# family of id, whole below a caller's floor, and the six forwarders pinned to
# it; eight mutations, each caught.
harness "Address-tail self-test" "address-tail self-test" "scripts/address-tail-selftest.sh" "the address-tail self-test failed — run scripts/address-tail-selftest.sh"

# Holdings' one list (`Model/HoldingsAssets.swift`, prd §2046): a token's rows
# across places folded to one, uncounted money never summed, where it is named
# by worth, the fold under $10; each mutation caught.
harness "Holdings-assets self-test" "holdings-assets self-test" "scripts/holdings-assets-selftest.sh" "the holdings-assets self-test failed — run scripts/holdings-assets-selftest.sh"

# The price surface's honesty rails (2026-08-16). Every failure it catches
# renders as a perfectly good-looking chart made of real numbers that are about
# something other than what the label beside them says: a breathing "live"
# endpoint over an hour-old price, a 40pt figure and its delta pill describing
# different moves, a change that rounds to zero given a colour, a range tap that
# deletes the chips you tapped. Nothing else in the tree can see any of it —
# `design-motion-audit.py` structurally cannot reach the Reduce Motion guard
# here (it carves out `withAnimation` inside an `async` func, and the reveal is
# called from `load()`).
harness "Price-chart self-test" "price-chart self-test" "scripts/price-chart-selftest.sh" "the price-chart self-test failed — run scripts/price-chart-selftest.sh"

# Wallet visualizations — the flow band's grouping, the distance-to-liquidation
# axis, the stable share. Arithmetic behind three cards that render perfectly
# whatever number is in them (it already caught an unparseable allowance
# printing "$0", i.e. "reaches nothing" for a grant we had failed to read).
harness "Wallet-visualization self-test" "wallet-viz self-test" "scripts/wallet-viz-selftest.sh" "the wallet-visualization self-test failed — run scripts/wallet-viz-selftest.sh"

# The wallet manager's map (prd §435) — where every body in the sky sits. Every
# way this can be wrong draws a beautiful picture that says something false: a
# person placed between two wallets they never touched, two people stacked on
# one spot, a layout that reshuffles between opens, a group named over a
# cluster that isn't its own. It also carries the negatives no assertion can
# reach — no link carries a weight (§295), and no figure appears anywhere on
# this screen (the 2026-08-21 ruling).
harness "Address-book shape self-test" "address-book self-test" "scripts/address-book-selftest.sh" "the address-book self-test failed — run scripts/address-book-selftest.sh"

# WHERE TWO LOOK-ALIKE ADDRESSES PART (prd §444) — the arithmetic behind the
# address card's poisoning warning. Every failure renders as a perfectly
# ordinary highlighted character: an off-by-one marks the wrong column and the
# person concludes two addresses agree past a point they do not; the EIP-55
# case fold applied where it must not be hides a real difference, and not
# applied where it must be marks two spellings of ONE address; overlapping head
# and tail runs leave a warning that prints two strings and marks nothing.
harness "Address-diff self-test" "address-diff self-test" "scripts/address-diff-selftest.sh" "the address-diff self-test failed — run scripts/address-diff-selftest.sh"

# Every row on an address's own profile (prd §443). The split it guards is the
# one place in the app where a stamped amount is re-composed for DISPLAY rather
# than read whole, and every way it can be wrong renders as an ordinary row on
# the screen where you decide whether to trust somebody: a sent transfer
# wearing a `+`, a spoofed token's phishing domain promoted into the one slot
# §374's mask leaves visible, a masked figure that survived the mask anyway, or
# an approval that quietly lost its sentence. It also carries the negative no
# assertion can reach — the row never paints a verdict colour over what is,
# on this screen, a fact.
harness "Address history row self-test" "address history row self-test" "scripts/address-history-row-selftest.sh" "the address history-row self-test failed — run scripts/address-history-row-selftest.sh"

# THE ADDRESS CARD'S ONE DATED SPINE (prd §446) — which events exist, in what
# order, and what each one says. Every failure renders as a perfectly ordinary
# card on the screen where you decide whether to trust somebody: a fold saying
# "9 more" over a preview that hid eight, so the door beside it opens a screen
# with a different number; the fold's span read off the SHOWN rows, which
# reprints two dates already on screen and says nothing about how far back you
# two go; a root telling you that you named an address still standing under a
# placeholder, or dating one to the day you opened its card because it was
# never in your book at all; an unpriceable grant dropped from the caption,
# leaving a figure that looks complete over a permission it does not cover; and
# — on the one screen where a wrong character is a different address — a
# chunking that loses one or pads a group that was short. It also carries the
# negatives no assertion can reach: the four blocks the spine replaced stay
# gone, the look-alike condition still sits ABOVE it, the address is never
# truncated again, and the money gate stays at the call site.
harness "Address spine self-test" "address spine self-test" "scripts/address-spine-selftest.sh" "the address spine self-test failed — run scripts/address-spine-selftest.sh"

# The WalletConnect picker's arithmetic (`Model/WalletConnectPlan.swift`, prd
# §376). The bug it replaces was unreportable, not merely unnoticed: the
# connect door looped `WalletStore.add` over every shared account and flagged
# trouble only when EVERY add failed, so the 5-wallet cap ate the overflow in
# silence — and nobody knows how many accounts their wallet chose to share, so
# there was no number to notice was wrong. `overflow` is that number, and
# nothing in the app represented it before this. No simulator can reach the
# real path (no wallet app claims `wc:` there, so `-wcConnectProbe` can only
# ever time out), which makes this harness the only proof these numbers hold.
harness "WalletConnect-picker self-test" "wallet-connect-plan self-test" "scripts/wallet-connect-plan-selftest.sh" "the WalletConnect-picker self-test failed — run scripts/wallet-connect-plan-selftest.sh"

# The three chat import rooms (ChatGPT / Claude / Gemini) — the shared flatten
# and clamp, plus ChatGPT's GRAPH walk, which must recover conversation order
# rather than dictionary order. A transcript in the wrong order still reads as
# a transcript.
harness "Chat-import self-test" "chat-import self-test" "scripts/chatimport-selftest.sh" "the chat-import self-test failed — run scripts/chatimport-selftest.sh"

# Claude Code import (`ClaudeCodeSession`, compiled WHOLE — Foundation-only by
# design, which is why it is a separate type from the SwiftData landing beside
# it).
harness "Claude Code import self-test" "claude code self-test" "scripts/claudecode-selftest.sh" "the Claude Code import self-test failed — run scripts/claudecode-selftest.sh"


# Pure-logic self-test for the X work (prd §280). Static, no build, no
# network: the archive importer was authored against no real X archive, and
# its failure mode is a silent wrong answer — a misdated like, a file that
# parses to zero rows and reads as an empty account. Runs here with the rest
# of the static head so it's part of `verify.sh` rather than something to
# remember (the reach-audit lesson, 2026-07-31).

harness "X pure-logic self-test" "X pure-logic self-test" "scripts/x-selftest.sh" "the X logic self-test failed — run scripts/x-selftest.sh"

# The Instagram room's head and the §395 wiring under it. Same reason as the X
# row above and one grade stronger: that seat could at least be measured by
# anyone who requests an archive, and this one cannot be measured on this host
# at all — every failure is a silent wrong answer over a corpus nobody here has.
# Saves and likes summed into one board (§247's ruling, broken), a board that
# reshuffles between two opens, "from 6 accounts" over a library of four
# hundred, a year printed as a quantity. It also carries the negative guard that
# keeps `og:image`'s SIGNED url out of `previewImageURL` — art that 404s within
# the week, which is precisely what §245 measured and refused.
harness "Instagram pure-logic self-test" "Instagram pure-logic self-test" "scripts/instagram-selftest.sh" "the Instagram logic self-test failed — run scripts/instagram-selftest.sh"

# The Telegram channel parse (prd §429) — the one read in this tree with NO
# CONTRACT AT ALL behind it: `t.me/s/<channel>` is somebody's web page, not a
# feed, so every rule the parser follows is a class name measured on one
# afternoon. `live-integrations.sh` watches the PAGE nightly; only this can
# watch the PARSE, and every failure of the parse renders as an ordinary feed —
# nineteen of twenty posts landing with the missing one being the NEWEST (the
# page publishes oldest-first, so the room fills and never shows today), every
# video post dated "now" because the first `<time>` in its fragment is a clip
# duration carrying no `datetime` (15 of 20 measured), an emoji sprite landing
# as the post's photograph, a post truncated where its text container nested a
# div, or a row whose words are Telegram's own "Please open Telegram to view
# this post". It also carries the negative guard keeping the view count out:
# the page publishes it PRE-ROUNDED ("12.6M"), so landing it in an Int would
# fabricate precision on the one figure that looks most like a fact.
harness "Telegram pure-logic self-test" "Telegram pure-logic self-test" "scripts/telegram-selftest.sh" "the Telegram logic self-test failed — run scripts/telegram-selftest.sh"
# TikTok's live door (prd §731): a read must never mark the inbox read, a dead
# session is a 200 whose body says "Login expired", and the notices' prefix must
# sit inside `tiktok:` and in Corpus.liveRefPrefixes.
harness "TikTok live self-test" "TikTok live self-test" "scripts/tiktok-live-selftest.sh" "the TikTok live self-test failed — run scripts/tiktok-live-selftest.sh"
# Threads' live door (prd §1131): a read never sends the page's mark-seen
# mutation, a stale query id is found again rather than read as a refusal, and
# only a refusal clears the session.
harness "Threads live self-test" "Threads live self-test" "scripts/threads-live-selftest.sh" "the Threads live self-test failed — run scripts/threads-live-selftest.sh"
# X's notices carry their own time and a landed aggregate is rewritten when its
# sentence grows (prd §741): every magnitude a time can arrive in, and the rule
# for when a stored notice moves. A notice stamped with the sweep's clock reads
# "minutes ago" for a like from hours ago, and nothing on screen can tell.
harness "X live self-test" "X live self-test" "scripts/x-live-selftest.sh" "the X live self-test failed — run scripts/x-live-selftest.sh"
# Your X Following timeline (prd §1582): an ad lands as a post, a reply thread
# lands a stranger's root, your own posts come back as news, a stale post is
# landed and pruned on every read, an opened post is pruned, or the "New post"
# notices land beside the posts that replace them.
harness "X Following self-test" "X Following self-test" "scripts/x-following-selftest.sh" "the X Following self-test failed — run scripts/x-following-selftest.sh"
# The X and Instagram DM reads (prd §1244): a message request lands beside your
# conversations, your own lines carry your name or a one-to-one is titled with
# yourself, Instagram's microseconds date a chat decades away, a second read
# doubles a transcript — each renders as an ordinary row. Also holds the
# switches, the no-mark-read rule and the probes' no-words rule.
harness "Live messages self-test" "live messages self-test" "scripts/live-messages-selftest.sh" "the live messages self-test failed — run scripts/live-messages-selftest.sh"
# Telegram's chats through TDLib (prd §1575): a login code from the service
# account lands in the corpus, a channel or a bot reads as somebody you talk
# to, a service line lands as a message. Also the switch and no-write rules.
harness "Telegram messages self-test" "telegram messages self-test" "scripts/telegram-messages-selftest.sh" "the Telegram messages self-test failed — run scripts/telegram-messages-selftest.sh"
# Fileverse (prd §1346, §1355): the dDoc read path — Yjs's integration rule,
# the doc decryption and the chain read, held to recorded vectors, so a reader
# that reorders racing edits fails here instead of rewriting someone's words.
harness "Fileverse self-test" "Fileverse self-test" "scripts/fileverse-selftest.sh" "the Fileverse self-test failed — run scripts/fileverse-selftest.sh"
# Privy Home (prd §803c) — an email account read as a wallet, a "deprecated"
# refresh token stored, a millisecond date in the year 57000, and every empty
# wallet re-read each pass on the shared Zerion allowance.
harness "Privy self-test" "Privy self-test" "scripts/privy-selftest.sh" "the Privy self-test failed — run scripts/privy-selftest.sh"
# SimpleFIN (prd §1663) — a pasted token followed off simplefin.org with the
# person's bank credentials, a read past the bridge's ~24 a day (it turns the
# token off), one transaction id in two accounts landed once, and a transfer
# off checking counted as spending.
harness "SimpleFIN self-test" "SimpleFIN self-test" "scripts/simplefin-selftest.sh" "the SimpleFIN self-test failed — run scripts/simplefin-selftest.sh"
# Nymis (prd §1701, §1701a, §1701c, §1701d) — Threats' Privacy rows: an address or scan
# token in a URL, an unknown status read as done, a 429 read as failure, another
# address's reply filed here, a score drawn, a scan started by anything but a
# tap, Nymis's summaries lost, or its web report or a legacy endpoint fetched.
harness "Nymis self-test" "Nymis self-test" "scripts/nymis-selftest.sh" "the Nymis self-test failed — run scripts/nymis-selftest.sh"
# What an app picked holds under Holdings (prd §1703): ENS's names, the
# cards CardPointers tracks, Privacy.com's limits, MetaMask Card's "Can
# spend" and ether.fi's Cash accounts — an unregistered name, a closed
# card or an allowance taken for a balance each read as a good-looking page.
harness "Seat holdings self-test" "seat holdings" "scripts/seat-holdings-selftest.sh" "the seat-holdings self-test failed — run scripts/seat-holdings-selftest.sh"
# Muse through the person's own muse.ai chat (prd §1619) — the reply is every
# assistant message after the one sent, once the page goes quiet, and only the
# question is ever typed into it: never a saved thing, never a log line.
harness "Muse thread self-test" "Muse thread self-test" "scripts/muse-thread-selftest.sh" "the Muse thread self-test failed — run scripts/muse-thread-selftest.sh"
# ChatGPT through the person's own chatgpt.com (prd §1623) — the answer is the
# current node once finished and newer than the question, the session's
# bearer never leaves the page, and only the question is typed in.
harness "ChatGPT thread self-test" "ChatGPT thread self-test" "scripts/chatgpt-thread-selftest.sh" "the ChatGPT thread self-test failed — run scripts/chatgpt-thread-selftest.sh"
# Claude through the person's own claude.ai (prd §1624) — the answer is the
# last message once stopped and newer than the question, its text and never
# its thinking, and only the question is typed in.
harness "Claude thread self-test" "Claude thread self-test" "scripts/claude-thread-selftest.sh" "the Claude thread self-test failed — run scripts/claude-thread-selftest.sh"
# Claude Code's cloud sessions (prd §1625) — state, line and repo are
# Claude's own, the read is GETs inside claude.ai's page, and nothing logs.
harness "Claude Code cloud self-test" "Claude Code cloud self-test" "scripts/claude-code-cloud-selftest.sh" "the Claude Code cloud self-test failed — run scripts/claude-code-cloud-selftest.sh"
# Grok through the person's own grok.com (prd §1626) — the answer is the last
# response once not partial and newer than the question; grok.com only, never
# x.com, and only the question is typed in.
harness "Grok thread self-test" "Grok thread self-test" "scripts/grok-thread-selftest.sh" "the Grok thread self-test failed — run scripts/grok-thread-selftest.sh"
# Gemini through the person's own gemini.google.com (prd §1627) — the answer
# is the newest model-response once there is one more than before; only the
# question is typed in, and the sheet never clears Google's cookies.
harness "Gemini thread self-test" "Gemini thread self-test" "scripts/gemini-thread-selftest.sh" "the Gemini thread self-test failed — run scripts/gemini-thread-selftest.sh"

# The onboarding fork's card ordering (prd §422) — the screen where a new
# person decides whether to keep the app, so every failure here is expensive
# and every one of them renders as a perfectly good fork: leading with the
# card they showed the LEAST interest in, cards that reshuffle between two
# draws of identical data, or reordering on no evidence at all because a
# category that argues for nothing got mapped to an arm anyway.
#
# Its drift half matters more than its arithmetic. The signal is written in
# `ChipMemory`, has to survive a teardown that erases the store it shadows,
# and is read one screen later by the fork — break any link and the fork
# silently returns to a fixed order with every assertion still green. It also
# guards the two acting arms handing back to the feed BEFORE their sync
# (positionally, not by presence: both calls exist in either order and which
# comes first IS the feature), and that the three follow examples stay the
# ones measured against the live services rather than plausible fakes.

# The All feed under app headers (prd §1103, which deleted the folds §377
# drew): every app a header, each as its newest thing, the away section's days
# grouped apart. A wrong grouping renders perfectly on the LANDING SCREEN, so
# the rule is pure (`Model/AppGroups.swift`) and compiled whole here, with the
# provenance tier (§378) that outlived the folds.
harness "Feed-groups self-test" "feed-groups self-test" "scripts/feed-groups-selftest.sh" "the feed-groups self-test failed — run scripts/feed-groups-selftest.sh"

# One self-test at a time across sessions (2026-12-15): three sessions each
# fanning out `swiftc` took 8 cores to a load of 73. Fails a new self-test that
# lacks the guard line, so the lock cannot quietly stop covering them.
harness "Self-test lock self-test" "self-test lock" "scripts/selftest-lock-selftest.sh" "the self-test lock failed — run scripts/selftest-lock-selftest.sh"

# The bound that keeps a long list from costing a sheet drag ten seconds of
# wall clock (prd §657, build 539's `0x8BADF00D`). The person room drew EVERY
# row the corpus holds about one person into one `List` section inside a
# drag-resizable sheet — and UIKit re-runs a sheet's whole list update
# synchronously on every drag offset, with SwiftUI resolving each row's index
# by a linear walk. Backgrounded at ~16% of a core (§614's throttle), that
# render exceeded the watchdog's ten-second wall.
#
# Mechanical because NOTHING here can reach it: the build is clean, every
# static audit passed on the crashing binary, and no simulator backgrounds an
# app under a CPU quota. What this proves is the arithmetic and the wiring —
# that the slice bounds, that the opener appears only when rows were held back,
# and that the room still draws THROUGH the window rather than around it.
harness "Row-window self-test" "row-window self-test" "scripts/row-window-selftest.sh" "the row-window self-test failed — run scripts/row-window-selftest.sh"

# A refused Safe read is never an empty answer (prd §789). Safe's keyless quota
# is one pool shared by every keyless caller, and when it ran dry every reader
# folded the 429 into "nothing": the page said "Up to date", the ask said "No
# Safe wallets detected", the address book filed a Safe as a smart account.
# Nothing here can make Safe's quota refuse on demand, so this proves the gate's
# fold (compiled whole) and that each surface still asks it before saying none.
harness "Safe gate self-test" "safe gate self-test" "scripts/safe-gate-selftest.sh" "the Safe gate self-test failed — run scripts/safe-gate-selftest.sh"
harness "Safe gateway self-test" "safe gateway self-test" "scripts/safe-gateway-selftest.sh" "the Safe Client Gateway self-test failed — run scripts/safe-gateway-selftest.sh"

# ERC-7730 clear signing (prd §834). The sign block describes a call its own
# reader cannot name in the words the call's protocol published — fluent by
# construction, on the one screen where a fluent wrong summary costs money. So
# the renderer is held to the registry's OWN test vectors (the display its
# maintainers expect for real transactions) and to its refusals: hostile
# calldata, a failed `mustMatch`, a shared selector, an unknown token inside a
# sentence, and the Safe reader's own cases keeping priority.
harness "Clear-signing self-test" "clear-signing self-test" "scripts/clearsign-selftest.sh" "the clear-signing self-test failed — run scripts/clearsign-selftest.sh --self-test"

# "Is this address a feed?" — the discriminator every RSS follow hangs off
# (2026-08-16), from a user report of following a site that publishes none.
# Every failure it catches is invisible to a build, a screen sweep AND a landed
# count, because the address answers 200 with zero failures: a follow that can
# never produce a post reading as perfectly healthy forever (§83), a web page's
# own `<title>` adopted as the feed's name, a real-but-empty feed sending an
# eight-request crawl off its host on every refresh, and a crawl cut short by
# its own time budget muting a good address for a week. It also guards the two
# bounds — a per-candidate timeout and a total crawl budget — that keep one
# slow host from pinning the whole bridge, which is the reported symptom.
harness "RSS discovery self-test" "RSS discovery self-test" "scripts/rss-discovery-selftest.sh" "the RSS discovery self-test failed — run scripts/rss-discovery-selftest.sh"
harness "NerdWallet self-test" "NerdWallet self-test" "scripts/nerdwallet-selftest.sh" "the NerdWallet self-test failed — run scripts/nerdwallet-selftest.sh"
harness "Rocket Money read-only self-test" "rocket money self-test" "scripts/rocketmoney-selftest.sh" "the Rocket Money read-only self-test failed — run scripts/rocketmoney-selftest.sh"

# Pure-logic self-test for the Cloudflare DNS change detector (prd §296). Same
# reasoning as the X harness above: the bridge was authored against Cloudflare's
# published API reference with no token and no authenticated access, and every
# failure in `diffDNS` is a silent wrong answer that renders perfectly — a
# partial read reporting live records as deleted, a proxy flag flipped off
# passing as no change, a second change to a record deduping into the first.
harness "Cloudflare pure-logic self-test" "cloudflare self-test" "scripts/cloudflare-selftest.sh" "the Cloudflare logic self-test failed — run scripts/cloudflare-selftest.sh"

# (Circle x402's harness, `x402-selftest.sh`, ran between here and the App
# Store Connect one from 2026-08-06 until 2026-09-06 — deleted with the seat's
# catalog entry, prd §638. The bridge file stays one release; nothing offers
# it, so nothing proves it. Its UnitTreemap half had nothing to do with x402
# and is `unit-treemap-selftest.sh` since 2026-09-15.)
# App Store Connect (2026-08-06, prd §323). Its conduct guard is the strongest
# reason any harness here exists: an App Store Connect key carries a ROLE, not
# scopes, and no role is read-only for what this bridge reads — the narrowest
# one that works can also upload a build and submit a version. "Casberi only
# ever reads" is kept by that one file issuing GET alone. It also pins the
# claim set: `iss` and `sub` are mutually exclusive in Apple's token spec, and
# getting it wrong is a 401 indistinguishable from a wrong key.
harness "App Store Connect pure-logic self-test" "app store connect self-test" "scripts/appstoreconnect-selftest.sh" "the App Store Connect logic self-test failed — run scripts/appstoreconnect-selftest.sh"

# AWS (2026-08-30) — Signature Version 4 is the single most consequential
# piece of arithmetic in this bridge: a wrong canonical request or HMAC chain
# order produces a well-formed Authorization header AWS refuses with a 401
# indistinguishable from a wrong key, and there is no live account to catch
# that against. `scripts/support/aws-sigv4-vectors.py` is a SECOND,
# independent implementation of the published algorithm this harness checks
# the shipped Swift against. It also enforces the conduct guard: the bridge
# may issue only Describe*/List*/Get* actions, mechanically, not by memory.
harness "AWS pure-logic self-test" "aws self-test" "scripts/aws-selftest.sh" "the AWS logic self-test failed — run scripts/aws-selftest.sh"

# Polar (2026-08-30) — Stripe's exact room-head shape applied to a second
# Merchant of Record. Neither bridge has ever run against a live account, and
# the failure mode is always a SILENT WRONG ANSWER: a dispute deadline placed
# at the wrong point on the rail, an overdue window sorted last, a genuinely
# zero MRR reading as "never read" — see the harness's own header. Also
# guards the DOCTRINE: no individual order may ever be read for landing,
# the whole reason this bridge follows Stripe's rule rather than Dodo
# Payments'.
harness "Polar pure-logic self-test" "polar self-test" "scripts/polar-selftest.sh" "the Polar logic self-test failed — run scripts/polar-selftest.sh"

# Dodo Payments (2026-09-01, prd §558) — the THIRD Merchant of Record, and the
# only one whose head states a revenue figure, which is what makes this harness
# the sharpest of the three. Its bridge has never run against a live account
# either, and every failure renders as a perfectly ordinary money card: an
# unsettled refund subtracted from revenue, two currencies summed into one
# figure, a payment with no readable amount counted as zero, a window-on-window
# claim made against a window the room never observed, a dispute joined to the
# wrong half of its own ref so it never closes. It also PINS the two window
# constants equal across two files — drift there states a 30-day total over a
# fortnight of rows and looks correct doing it.
harness "Dodo Payments pure-logic self-test" "dodo self-test" "scripts/dodo-payments-selftest.sh" "the Dodo Payments logic self-test failed — run scripts/dodo-payments-selftest.sh"

# The contract between the app and its Home Screen (prd §382, 2026-08-14).
# Mechanical because the widget extension is the ONE surface nothing else in
# this pass can see: `xcodebuild` compiles it and never runs it, the screen
# sweep drives the app rather than the Home Screen, and no probe can attach to
# another process's timeline. Every failure it catches draws a perfectly
# good-looking tile — a flat wallet curve along the FLOOR (which reads as "went
# to zero"), a reading from yesterday printed as current, a change that rounds
# to zero painted green, or a publish that spends the system's reload budget on
# every foreground. It found that last one on its first run: comparing the
# serialized BYTES of two identical payloads reports a change every time,
# because `JSONEncoder` is not byte-stable.
harness "Widget payload self-test" "widget self-test" "scripts/widget-selftest.sh" "the widget self-test failed — run scripts/widget-selftest.sh"

# The sources tray's row packer was DELETED in §591 (2026-09-03) along with the
# tray it packed. Its reason to exist was that a tray packed one row worse than
# it could be renders perfectly and is merely taller — invisible to a build, a
# screenshot and the screen sweep — and past the 620pt resting cap "taller"
# means the picker scrolls. There is no picker: the source strip moved to the
# bottom edge and the panel behind the agent bar became four labelled doors
# (`DoorsPanel`), which has one row height and nothing to optimise.
#
# Recorded here rather than silently removed because this list is a CURATED set
# and the comment above each line is the only written record of why that check
# exists — so a deletion needs its reason on the record exactly as an addition
# does. `SourceRowPacking.swift` went with it; the harness had no other subject.

# The dock (prd §591, 2026-09-03). Mechanical because every failure here
# renders as an app that works: a band that drifted back to the top edge is one
# word and entirely usable afterwards; an agent seat spelled as a literal in one
# of the two files that need it puts the leading source under the bar, where it
# is a room you can see and cannot tap; a bar pinned trailing again covers the
# LAST chip instead of standing before the first; and a returning long press
# re-opens the §384/§390/§550 argument while the panel ALSO offers the agent —
# two doors to one room, one of them unmarked. No build, no static audit and no
# screen sweep can see any of it.
harness "Dock self-test" "dock self-test" "scripts/dock-selftest.sh" "the dock self-test failed — run scripts/dock-selftest.sh"

# Every folded chip's ordering and resolution rules (prd §351, 2026-08-11 —
# supersedes the Markets-only harness this line used to run, generalizing it
# to every catalog category, unconditionally folded). Mechanical for the
# reason every rule in this file is: the failures render as a perfectly good
# strip. A fold that lands at the TAIL silently moves the one chip whose
# position you had learned; a `chipLabel` that hands back the raw source lights
# no chip at all while you stand in the room; and a category LABEL reaching
# `FeedFilter.source` puts that name into every query and deep link, where it
# matches nothing forever with no error anywhere.
# Output KEPT, not discarded (2026-08-13). This test has now failed twice
# inside a full run and passed standalone every time it was re-checked
# afterwards — including with this exact `>/dev/null` invocation — so the
# failure is intermittent and load-related, not a defect in the fold logic.
# Both times the run died having printed nothing but the ✗ line: stdout went
# to /dev/null and stderr was empty, so two ~20-minute runs were spent
# learning nothing. Keeping the output makes the next occurrence
# diagnosable instead of a third mystery.
harness "Category fold self-test" "category fold self-test" "scripts/category-fold-selftest.sh" "the category fold self-test failed — see $OUT/category-fold-selftest.log (it often passes standalone: scripts/category-fold-selftest.sh)"

# The category chips' order, now that it's the person's and not a constant
# (prd §533, 2026-08-29) — reconcile, rank, and the store's own idempotence.
harness "Category order self-test" "category order self-test" "scripts/category-order-selftest.sh" "the category order self-test failed — see $OUT/category-order-selftest.log"

# What a chip tap is allowed to FETCH (PERF 2026-08-13). Tapping an agent chip
# used to materialise the entire store twice on the main actor — once in
# `answerDocument` before any composer ran, once in the settle path above the
# line that paints the answer — which is why opening the agent felt fast (its
# board fetch moved off the critical path in the 2026-08-11 pass) and tapping a
# chip did not. The fix scopes the first fetch per KIND, and that trade is only
# safe while the declared scope keeps matching what the composer actually
# reads. Every way it can rot is silent: a `.none` kind handed `things` reads an
# EMPTY corpus and answers "nothing" over a full room; a `moneyFlow` leg added
# without its source reaching the fetch quietly stops counting; a `showtag:`
# scope narrowed to a `#Predicate` over the transformable `tags` attribute
# compiles clean and TRAPS at runtime; and the settle bookkeeping drifting back
# above the paint restores half the latency with nothing on screen to say so.
# None of it is visible to the build, the sweep, or the nightly perf pass —
# which times launch, RSS and answer latency, all of them upstream of this work.
harness "Ask-scope self-test" "ask-scope self-test" "scripts/ask-scope-selftest.sh" "the ask-scope self-test failed — run scripts/ask-scope-selftest.sh"

# The deterministic figure above a free-text answer's prose (2026-08-15) — the
# app's own arithmetic over the rows the model is about to read. Every way it
# fails renders as a perfectly good-looking answer, and three of them render as
# a perfectly good-looking CHART: `dailyBars` floors on the count it is HANDED
# rather than what falls inside its seven-day window, so an archive retrieval
# clears the floor and draws seven columns of zero (the exact rendering
# `archiveRecap` cites as its reason to carry no bars at all); a floor that
# drifts, a ranking that always picks the emitter that declined, or an eyebrow
# that stops being passed all show up as "no figure", which is indistinguishable
# from the answer shape we had yesterday; and the splice is string surgery on
# `root = Stack([…])`, where one wrong bracket makes GenParser drop the prose and
# the grounding rows along with the chart. Plus the standing promise: the figure
# is composed BEFORE the model call, so no model output can reach the component
# grammar and no `Thing` is read across that suspension (build 250's class, in
# this very function). Unreachable by every other check here — the synthesis
# branch needs Apple Intelligence, which no simulator has.
harness "Answer-figure self-test" "answer-figure self-test" "scripts/answer-figure-selftest.sh" "the answer-figure self-test failed — run scripts/answer-figure-selftest.sh"

# Whether the All feed's source tint is READABLE (2026-08-14). A `BandRow`'s
# trailing label wears its source's own brand hue, and this is the second time
# that slot has been colored: the first ink was pulled on 2026-07-30 having
# measured ~3.4:1 at `label15`, under the 4.5:1 bar `DS.textTertiary` was raised
# to meet. Nothing caught it, because nothing here CAN — a contrast failure
# compiles, launches, screenshots and ships looking exactly like a success, and
# the type ramp's own audits check size, not legibility. So the arithmetic is
# extracted from the shipped source and held to the bar on every page the seven
# themes can produce, in both appearances. Its sharpest assertion is the one a
# surviving mutation forced: clearing the bar is necessary and NOT sufficient —
# a search that bails to the identity floor also clears it, while washing Wallet
# blue, Stripe indigo and Aerodrome blue into the same pale tint.
harness "Legible-ink self-test" "legible-ink self-test" "scripts/legible-ink-selftest.sh" "the legible-ink self-test failed — run scripts/legible-ink-selftest.sh"

# What anatomy a social thing sheet wears, and the reading under it (prd §363,
# 2026-08-12). INVISIBLE, and shipped invisible for months: the gate asked
# `SocialThread.isSocial` — three source NAMES — so an X post drew its own
# 80-character clamp in display type, an X like drew a link card over a page
# that serves no og: tags, and a new follower drew a link preview of a person.
# Every one of those renders perfectly. So do the failures this guards against
# now: a save classified as a post sets a URL as somebody's sentence, and a
# 2019 archive's counts shown with no date read as numbers just measured.
harness "Social sheet self-test" "social sheet self-test" "scripts/social-sheet-selftest.sh" "the social sheet self-test failed — run scripts/social-sheet-selftest.sh"

# What anatomy a social ROOM's rows wear (prd §489, 2026-08-26) — the sheet's
# guard above, one level out, and for a stronger reason: until this pass these
# rules lived inside five hand-rolled branches in an 8,900-line SwiftUI view,
# where NO check in this repo could reach them. Not a `swiftc` harness (the file
# needs SwiftData and SwiftUI), not the screen sweep (it proves a room painted,
# never that it painted the right anatomy). So they drifted with every gate
# green: Nostr and TikTok had no case at all, and §396a's "a post card never
# merges" was repaired for X and never carried to Instagram or Telegram. Its
# last block is the one that matters — every catalog `Network` seat must resolve
# in `SocialRoom.table`, so the ninth network cannot ship without a room.
harness "Social room self-test" "social room self-test" "scripts/social-room-selftest.sh" "the social room self-test failed — run scripts/social-room-selftest.sh"

# One row per object in Work and Reading (prd §1079): which links NAME a PR, an
# issue, an incident or an article, and which are dashboards and messages that
# must never fold. The fold hides rows, so a wrong key renders as a calm room.
harness "Object fold self-test" "object fold self-test" "scripts/object-fold-selftest.sh" "the object fold self-test failed — run scripts/object-fold-selftest.sh"

# What leads Work's Coming up as "Needs you" (prd §1080): asks and breakages by
# stable signal per service, never the to-do mark, and a week at most.
harness "Work ask self-test" "work ask self-test" "scripts/work-ask-selftest.sh" "the work ask self-test failed — run scripts/work-ask-selftest.sh"

# Day gathers every place's Needs you (prd §1327 item 9): newest first, a thing
# once, Work folded before it asks, and the Wallet's one rule shared with Home.
# It also holds Day's own page, its tiles and Coming up deleted (prd §1344;
# Coming up's DayDated and its self-test went with them).
harness "Needs-you self-test" "needs-you self-test" "scripts/needs-you-selftest.sh" "the needs-you self-test failed — run scripts/needs-you-selftest.sh"
harness "Reading room self-test" "reading room self-test" "scripts/reading-room-selftest.sh" "the reading room self-test failed — run scripts/reading-room-selftest.sh"
harness "Social to-you self-test" "social to-you self-test" "scripts/social-toyou-selftest.sh" "the social to-you self-test failed — run scripts/social-toyou-selftest.sh"
harness "Wallet makeover self-test" "wallet makeover self-test" "scripts/wallet-makeover-selftest.sh" "the wallet makeover self-test failed — run scripts/wallet-makeover-selftest.sh"
harness "YouTube player self-test" "youtube player self-test" "scripts/youtube-player-selftest.sh" "the YouTube player self-test failed — run scripts/youtube-player-selftest.sh"

# Markets' watchlist and alerts (prd §1081): when an alert fires and turns
# itself off, which line a row says, and a heat map that fills its box.

# The tray's one search, grouped by category (prd §1185): which hits match
# (a word's start in a sentence, a coin by any name), which group leads, and
# the closest names when nothing does.
harness "Tray search self-test" "tray search" "scripts/tray-search-selftest.sh" "the tray search self-test failed — run scripts/tray-search-selftest.sh"

# The Social room's faces, one per person across networks (prd §1079): joined
# only by the Addresses index, never by a handle or a display name.
harness "Followed people self-test" "followed people self-test" "scripts/followed-people-selftest.sh" "the followed people self-test failed — run scripts/followed-people-selftest.sh"

# An event's enrichment (`Model/EventDetails.swift`, 2026-08-14) — which link
# in an invite is the way to JOIN the call, and how a collapsed series says it
# repeats. UNTESTABLE ANY OTHER WAY: every input is a real invite, and the
# simulator's calendar cannot be seeded with one (`EKParticipant` is read-only
# and has no initializer), so no sweep and no launch-arg hook touches a line of
# it. It carries this pass's only host allowlist applied to text a STRANGER
# wrote — a join link is dug out of the invite BODY and becomes a one-tap disc
# — so a `contains` in place of a label-boundary match hands that disc to
# `zoom.us.attacker.example`. The rest are silent wrong answers that render
# perfectly: a Teams "Join" opening the settings page, a Meet link filed as a
# location running a Maps SEARCH for a URL, and "Every Tuesday" on a rule that
# means every OTHER Tuesday.
harness "Calendar self-test" "calendar self-test" "scripts/calendar-selftest.sh" "the calendar self-test failed — run scripts/calendar-selftest.sh"

# `MailMIME.attachmentNames` (2026-08-14) — the names of what somebody emailed
# you, read out of bytes THEY wrote. Every header it parses is attacker-
# controlled, and nothing else in this pass can see a filename read wrongly:
# a name drawn from `../../etc/passwd`, a `text/plain; name="body.txt"` part
# reported as a file you were sent, or the inverse — a PDF sent
# `Content-Disposition: inline`, which is extremely common — silently reporting
# nothing attached. All three render as a perfectly ordinary row.
harness "MIME self-test" "MIME self-test" "scripts/mailmime-selftest.sh" "the MIME self-test failed — run scripts/mailmime-selftest.sh"

# What a NOTE thing sheet shows (prd §366, 2026-08-12) — the category whose
# whole job is to show you words and which showed the fewest of them. Same
# class again: a word count taken over a clamped body understates a real note
# by thousands and looks exactly like a measurement; a read time on a
# twelve-word note is the app padding itself out. Nothing in a build or a
# screen sweep can see any of it.
harness "Note sheet self-test" "note sheet self-test" "scripts/note-sheet-selftest.sh" "the note sheet self-test failed — run scripts/note-sheet-selftest.sh"
harness "Note checklist self-test" "note checklist self-test" "scripts/note-checklist-selftest.sh" "the note checklist self-test failed — run scripts/note-checklist-selftest.sh"

# Where a share lands (prd §1200): an article in Reading, a video in Media,
# words and pictures in Notes, the pill naming the place. Wrong, a share is
# filed where nobody looks, and nothing on any screen says so.
harness "Share home self-test" "share home self-test" "scripts/share-home-selftest.sh" "the share home self-test failed — run scripts/share-home-selftest.sh"

# The Notes room's folders (prd §980): one folder per name whatever its case,
# and a folder a row carries listed before the key-value mirror has landed —
# both render as an ordinary folder list when wrong.
harness "Note folders self-test" "note folders self-test" "scripts/note-folders-selftest.sh" "the note folders self-test failed — run scripts/note-folders-selftest.sh"

# The music rooms' tiles (prd §995): A–Z sections with # last, one album per
# name whatever its case, Spotify's year off the album — and every room's
# tile grid drawn A–Z with its lead first. Each renders as an ordinary list
# when wrong.

# Recently Deleted (prd §985): a note archived before it is deleted, a window
# that never reads 0 while a note can come back, and Delete everything that
# empties the archive — each a loss nobody sees until the note is needed.
harness "Note trash self-test" "note trash self-test" "scripts/note-trash-selftest.sh" "the note trash self-test failed — run scripts/note-trash-selftest.sh"

# What a WORK thing sheet says HAPPENED (prd §364, 2026-08-12). Same class as
# the social sheet above and the same reason: every failure renders as a
# perfectly good-looking receipt. A dispute that reads "won" when it was lost,
# a build that wears green when it broke, a row labelled "Project:" holding
# half a commit subject — `xcodebuild` is happy with all of them and the
# screen sweep passes. The sharpest one it guards is §340's: the outcome must
# come from a stable English tag or a raw state in the ref, NEVER from the
# localized title, or a device that changed language reports every past
# failure as a success.
harness "Work sheet self-test" "Work sheet self-test" "scripts/work-stage-selftest.sh" "the Work sheet self-test failed — run scripts/work-stage-selftest.sh"

# What an AGENT thing sheet shows (prd §367, 2026-08-12) — the category holding
# more text than any other and drawing the least of it. The parse is the sharp
# part: the speaker labels in a stored transcript are a WIRE FORMAT four
# importers write, in stable English, and every way of getting it wrong is
# silent. A renamed label parses nothing and falls back to the one-line
# rendering this pass exists to end; the seat name used as the speaker name
# ("Claude Code" for a transcript that says "Claude") does the same; splitting
# on every newline turns one answer's paragraphs into six messages; and a
# missing assistant label folds the agent's words into a turn attributed to
# YOU. It also holds the clamp clause honest in both directions — an 84-turn
# chat must say what it is missing, and a chat that was never clamped must not
# claim turns went missing that never existed.
harness "Agent sheet self-test" "agent sheet self-test" "scripts/agent-sheet-selftest.sh" "the agent sheet self-test failed — run scripts/agent-sheet-selftest.sh"
harness "Agent landing self-test" "agent landing self-test" "scripts/agent-landing-selftest.sh" "the agent landing self-test failed — run scripts/agent-landing-selftest.sh"

# What a PURCHASE sheet says (prd §368, 2026-08-12) — the shopping category's
# receipt, and the card behind a product you're only watching. Same class as
# the two above: an authorization stated as settled, a deal introduced as "a
# store you follow", a Nutri-Score beside a food this app never graded, a
# merchant that is really the first half of somebody's product name — every one
# of them renders as a perfectly good-looking card. The sharpest guard is the
# fork itself: the obvious "does it carry a price" test dresses Railgun, Peer
# and Bitcoin transfers as card purchases, so the archetype must come from a
# `sourceRef` prefix this app wrote.
harness "Purchase sheet self-test" "purchase sheet self-test" "scripts/purchase-stage-selftest.sh" "the purchase sheet self-test failed — run scripts/purchase-stage-selftest.sh"

# Pure-logic self-test for the retriever's scoring primitives (prd §318): term
# rarity, query coverage, phrase adjacency, match-centered snippets. The
# failure mode here is the one no build or sweep can see — a RANKING being
# wrong: a grounding set diluted by one-common-word matches still paints 16
# plausible rows, and the model's general prose over them reads as an answer.
harness "Retriever pure-logic self-test" "retriever self-test" "scripts/retriever-selftest.sh" "the retriever logic self-test failed — run scripts/retriever-selftest.sh"

# The vault reader (2026-08-06), plus the drift guards for the wiring it can't
# prove. Two of those guards cover SILENT TRUNCATIONS — this bridge and the
# Files bridge both capped their walk BEFORE filtering what they already held,
# so neither could ever land past its first hundred items — and nothing in a
# build, a screen sweep or a landed count can see that: the room renders
# perfectly and the sync reports success. The parsing half is the same class,
# one layer up: a note whose excerpt is its YAML frontmatter looks like a note.
# The picked-NFT shelf (prd §387). This feature's whole justification is that
# it costs LESS than the shelf it revives — §72/§124a's version was cut on
# 2026-07-19 as one of the two biggest credit sinks on the wallet path — and
# that claim rests entirely on wiring no build can check: the spam allowlist and
# the picker must stay ONE cached read with two projections, and the shelf's
# read must stay narrowed to picked contracts. Fork either and the app still
# builds, still renders, and quietly spends double. The pure half is the same
# silent class: an unsorted contract list is the shelf's own cache key, so it
# misses its cache at random and re-buys the read the window exists to avoid.
harness "Wallet-NFT pure-logic self-test" "wallet-nft self-test" "scripts/wallet-nft-selftest.sh" "the wallet-NFT logic self-test failed — run scripts/wallet-nft-selftest.sh"

# The mark a transaction row leads with (prd §516, 2026-08-28). Every onchain
# row is one ThingKind, so the wallet's own history drew a column of the
# identical glyph; this splits it by what the row DID, from stamped fields and
# the ref alone. Every failure renders as an ordinary row and three are
# actively misleading: the approval namespace drifting so a GRANT goes back to
# wearing the exchange arrow (§311 — the room does not break, it goes quiet),
# sent and received swapped so the mark contradicts the word beside it on a
# ledger, and the default arm claiming a shape for the swaps and self-moves it
# exists to refuse. No build, sweep or audit can see any of it.
harness "Wallet action-mark self-test" "wallet action mark" "scripts/wallet-action-mark-selftest.sh" "the wallet action-mark self-test failed — run scripts/wallet-action-mark-selftest.sh"
harness "Protocol-mark self-test" "protocol mark" "scripts/protocol-mark-selftest.sh" "the protocol-mark self-test failed — run scripts/protocol-mark-selftest.sh"

harness "Obsidian pure-logic self-test" "obsidian self-test" "scripts/obsidian-selftest.sh" "the Obsidian logic self-test failed — run scripts/obsidian-selftest.sh"

# The folder door on a folder-picked file (prd §408, 2026-08-19). Every failure
# it catches renders as a perfectly ordinary row: a ref that walks upward
# building a URL onto a folder OUTSIDE the one the person picked, the FILE's
# path where the folder's was meant (which opens a preview of the thing they
# are already looking at), an unencoded space or `#` making `URL(string:)`
# answer nil so the door silently stops existing for whoever has an ordinary
# folder name, and "in June.pdf" — the file named as the place it is in. Its
# drift guards cover the half the pure file cannot: the scheme is declared,
# probed and GATED, both verb dispatchers run it, and the hand-off does not
# quietly take the pasteboard on the way out.
harness "Files-location pure-logic self-test" "files-location self-test" "scripts/files-location-selftest.sh" "the Files-location self-test failed — run scripts/files-location-selftest.sh"

# The message door on a mail thing (prd §735) — the same request as the folder
# door above, one bridge over: the sheet's "From — in your inbox" row is a row
# that STATES a place, so it is a row people press. What it catches is invisible
# from a build, a sweep or a screenshot, and every failure renders as an
# ordinary row: a `NIL` atom or a truncated envelope reaching the URL (a door on
# every mail in the corpus, opening nothing on any of them), an unencoded `/`
# turning Gmail's one search into a PATH — a door onto the WRONG page, which is
# the only failure here worse than none — angle brackets kept for
# `rfc822msgid:`, which Gmail refuses, or stripped for `message:`, which Mail
# needs, and the two providers' arms crossed, which reads as "it just doesn't
# work" for exactly one mailbox. Its drift guards cover what the pure file
# cannot: the column exists and is in the deployed CloudKit schema (an
# undeployed field syncs NOWHERE and the door would exist only on the device
# that landed the mail), the ingest fills it AND backfills the rows that landed
# before it, the envelope parser still reads field 10, the Apple scheme is
# declared, probed and GATED while Gmail's `https` arm is deliberately not, and
# the front door stands down where the message door exists.
harness "Mail-location pure-logic self-test" "mail-location self-test" "scripts/mail-location-selftest.sh" "the Mail-location self-test failed — run scripts/mail-location-selftest.sh"

# The connected folder's byte reads must open the security scope THEMSELVES
# (2026-09-04). A picked folder's file is readable only inside an active
# `startAccessingSecurityScopedResource` window, and outside one the refusal is
# indistinguishable from "the bytes aren't here yet" — nil pixels, `attempted ==
# false`, `ocrAt` left nil, the same file re-read and re-failed on every
# foreground pass forever. From outside: a folder of screenshots drawn as a wall
# of filenames. It happened, for five weeks — a refactor moved the walk into a
# detached task and the scope went with it, leaving every read below unscoped —
# and nothing here could see it, because on the simulator a picked folder is
# usually in-sandbox and needs no scope at all.
harness "Files security-scope self-test" "files-scope self-test" "scripts/files-scope-selftest.sh" "the Files security-scope self-test failed — run scripts/files-scope-selftest.sh"

# The reading rooms, past §312 (prd §455, 2026-08-23). Every failure it catches
# renders as a perfectly ordinary room and none is visible to a build: a health
# line that names one feed and prints ANOTHER feed's reason; a line drawn for a
# follow whose feed URL was never resolved, i.e. the app reporting a failure it
# has never once observed; a count of the feeds you FOLLOW where the count of
# broken ones belonged; and — the expensive one — a tap fetching a podcast's
# audio enclosure to read its first 512KB as text, which is why the sweep's
# eligibility rule and the tap's are one extracted function whose sharing this
# guards. Its drift half covers what the pure file cannot: that the tap does
# not consult the background ledger and does write it, that the board carries
# the FIELD it ranked (RSS picks between two boards at runtime, so a scope
# assuming one narrows to nothing on the corpora that took the other), that the
# rows narrow while the BOARD does not — a board recomputed over one publisher
# is one bar naming the choice you already made, with no way back — and that
# reading aloud never reaches the network.
harness "Feed-reading pure-logic self-test" "feed-reading self-test" "scripts/feed-reading-selftest.sh" "the feed-reading self-test failed — run scripts/feed-reading-selftest.sh"

# The draw condition, and only it (prd §645 pass 1, 2026-09-08). Separate from
# the harness above on purpose: that one guards the FETCH — one shared
# eligibility rule so neither the tap nor the sweep downloads a podcast's audio
# file to read as text — and every guard in it is POSITIVE, i.e. still true of
# the condition this pass replaced. What §645 adds is a NEGATIVE rule about a
# different question ("has a body" may not consult a source list), and a lone
# negative buried among positives about the opposite question is how a rule
# gets deleted as a tidy-up. The reversion it catches renders as a perfectly
# ordinary sheet: put `sources.contains(thing.source)` back in front and
# ninety-five seats silently stop drawing words they are still holding — no
# crash, no empty frame, no build error, and the ask keeps working because the
# words are still in the store. That bug was invisible for exactly one year.
harness "Reading-draw self-test" "reading-draw self-test" "scripts/reading-draw-selftest.sh" "the reading-draw self-test failed — run scripts/reading-draw-selftest.sh"

# The extractor itself (prd §645 pass 5, 2026-09-08). `ReadableParse` was
# `private` inside `LinkTitle.swift` — a file that imports SwiftData and
# reaches `Thing`, `OEmbed` and `ProductMeta` — so NOTHING could compile it and
# every claim about what the app extracts from a page was a claim. Since pass 1
# its output is drawn on the sheet at `reading20` rather than merely indexed,
# and pass 5 moved the two constants that bound it. What this catches renders
# as an ordinary sheet holding the wrong words: the cap back at a lede's
# length, so every article ends mid-sentence in an ellipsis; the paragraph
# limit back to a handful, which does NOT protect the excerpt from chrome but
# guarantees it (a news page's first six paragraphs are share rows and
# topic-subscribe blurbs, and its first sentence is paragraph nine); the
# content region not narrowed, so a page WITH a `<main>` is read from its
# navigation down; the prose test or the script strip dropped, so menu items
# and a page's own JavaScript are drawn as an article. It also pins the ONE
# bound across two binaries — the share extension clamps the same column in
# another process, and a literal in either is the same article read at two
# lengths depending on whether you pasted it or shared it.
harness "Readable-body self-test" "readable-body self-test" "scripts/readable-body-selftest.sh" "the readable-body self-test failed — run scripts/readable-body-selftest.sh"

# Next and previous, following the list you opened from (prd §645 pass 3,
# 2026-09-08). Every failure it catches draws a perfectly ordinary pair of
# chevrons: the scope dropped on the way into the route, so the doors walk the
# whole corpus from inside a room; the import-receipt filter lost, which §399
# paid for by hand (a door onto our own note about a sync, from inside
# somebody's diary); the All room walking into a bulk import's dump, which that
# list deliberately hides; a kind-filtered room walking rows of every other
# kind; a room narrowed by something no `source ==` predicate can rebuild
# (pinned, a wallet, a person) drawing doors at all; and the
# scope left out of the route's `id`, so the same thing opened from two rooms
# is ONE identity to SwiftUI and the second open reuses the first's doors. Its
# drift half pins what the pure file cannot see: that the route carries the
# scope BY VALUE and never a `[Thing]` (corollary 4, build 177), that the iPad
# pane is handed it too, and that the sheet gates on it rather than on a note
# shape.
harness "Feed-walk self-test" "feed-walk self-test" "scripts/feed-walk-selftest.sh" "the feed-walk self-test failed — run scripts/feed-walk-selftest.sh"

# The GitHub room's ROW TAG and WATCH SCOPE (user ruling, 2026-09-11). This
# replaces the §401 room-head harness, which went with the card it guarded: the
# room draws no head at all now, and what that card was ranking is carried by
# the rows themselves. What the new logic gets wrong is invisible everywhere
# else — a tag derived from the wrong half of a URL renders exactly as well as a
# right one and simply calls a pull request an issue, and a scope that matches
# the wrong rows paints a plausible feed about somebody else. It also guards the
# one rule that is counter-intuitive: a notification's face is the REPOSITORY's
# owner, so it may never answer "whose is this".
harness "GitHub row-tag pure-logic self-test" "github-rowtag self-test" "scripts/github-rowtag-selftest.sh" "the GitHub row-tag self-test failed — run scripts/github-rowtag-selftest.sh"
# The GitHub person watch (prd §519). What a pasted string ADDRESSES, which no
# build and no screen sweep can see and which fails as a watch that looks like
# it worked: a repo URL read as its owner watches somebody nobody asked for, a
# loosely-matched host trusts a spoof, and an unvalidated login goes straight
# into `/users/<login>/events`. It also guards the two ref prefixes staying
# distinct — `watchedRepos` and `watchedPeople` scan the same rows — and
# `activityLogins`, whose two directions are each a silent failure: drop your
# own account unconditionally and watching yourself reads nothing forever;
# never drop it and one endpoint is read twice every sweep.
harness "GitHub person-watch pure-logic self-test" "github-person self-test" "scripts/github-person-selftest.sh" "the GitHub person self-test failed — run scripts/github-person-selftest.sh"
# What a GitHub EVENTS row says (prd §909). `GitHubFeeds.swift` touches `Thing`
# and no harness can compile it, which is how "Opened a pull request in
# owner/repo" — no title, no body, a door to the repo's README — shipped
# unproven for two months while the payload carried all three. Every failure
# here renders: a merged PR worded Closed, a door falling back to the repo, a
# branch counted instead of named, an empty body as a blank block. It also
# pins the feed builder to ONE wording and ONE body ceiling, and the
# notification body read to its cap and to GitHub's own host.
harness "GitHub event-shape pure-logic self-test" "github-event self-test" "scripts/github-event-selftest.sh" "the GitHub event-shape self-test failed — run scripts/github-event-selftest.sh"
# The pushes GitHub's events feed has not listed (2026-12-08: 14 hours behind
# on pushes, measured). A gap never read, a push landed twice, or a read past
# what the feed vouches for all render as an ordinary room.
harness "GitHub push-gap pure-logic self-test" "github-push-gap self-test" "scripts/github-push-gap-selftest.sh" "the GitHub push-gap self-test failed — run scripts/github-push-gap-selftest.sh"

# The Wei/Gwei name services (prd §597). Nothing on this host can register a
# name, so this is the ONLY proof the encodings are right — and every failure
# is a lookup that looks like it worked. The worst is measured and specific: an
# unregistered name computes a perfectly good token id and resolves to the ZERO
# ADDRESS, so a reader that trusts the id watches `0x0000…0000`, which holds
# burned funds and a huge transfer history and therefore renders as a busy
# wallet belonging to nobody. Beside it: `alice.gwei` claimed by the `.wei`
# registry because it ends in `wei` (both contracts answer; the wrong one
# answers zero), the two contracts transposed, and a 256-bit token id parsed
# as an Int. The drift guards hold the parts the encoders cannot: that a
# reverse record is FORWARD-VERIFIED before this app prints it beside money,
# that the family order still asks the specific suffixes before ENS's
# catch-all, and that a resolved name never overwrites one somebody typed.
harness "Wei/Gwei name pure-logic self-test" "wei-names self-test" "scripts/wei-names-selftest.sh" "the Wei/Gwei name self-test failed — run scripts/wei-names-selftest.sh"
# web3.bio (prd §916) — the resolver behind `ENS` and the linked Base/Linea/
# Lens rows on an address card. What it catches: a reverse answer
# that names OTHER addresses read as this address's names (web3.bio's graph
# joins them in — measured on vitalik's, three of four rows), a 404 or an
# unreadable body cached as "no names", the placeholder row read as a name,
# a throttle cached as a miss, the demo reaching out, and a `/` turning the
# query into a path. Compiles the file whole over a canned network; 13
# mutations.
harness "web3.bio pure-logic self-test" "web3bio self-test" "scripts/web3bio-selftest.sh" "the web3.bio self-test failed — run scripts/web3bio-selftest.sh"
# The Addresses index (prd §916, step 2) — the contact index over the link
# ledger. What it catches: a display name used as a merge key (§632), a
# suggestion that merges, a "No" that does not stick or that blocks a later
# verified fact, a mixed-case address missing its own key, a contact edge in
# the mirror payload (§169), a lead that moves when a later identity joins,
# a typed name losing to a seat's display name, and a GitHub notification
# filed under the repo owner. Two files compiled whole; 14 mutations.
harness "Addresses index pure-logic self-test" "addresses self-test" "scripts/addresses-selftest.sh" "the Addresses self-test failed — run scripts/addresses-selftest.sh"

# World ID (prd §785). The read is one `eth_call` whose every failure arrives as
# the same silence, and the silence is also the CORRECT answer for almost every
# address on earth — so a broken read here looks exactly like a working one,
# forever. The mutations name the four: a mistyped selector (reverts; every
# address reads "not in the book"), an unreadable return counted as a zero (the
# app certain about people it never asked about), an expired mark still saying
# "verified human" beside an address you are about to pay, and a zero read as a
# verification, which would hand the mark to the poisoned look-alike this fact
# exists to separate from its target. The drift guards hold what the decoder
# cannot: that a read which did not answer is never WRITTEN, that `.absent` and
# `.unknown` draw nothing on either surface (§83 — "not in World ID's book" is
# not a claim about a person), that the host is disclosed under its own service
# rather than the Wallet bridge's, and that World Chain stays OFF by default
# while its Alchemy reads are unmeasured.
harness "World ID pure-logic self-test" "worldid self-test" "scripts/worldid-selftest.sh" "the World ID self-test failed — run scripts/worldid-selftest.sh"

# Transfer times (prd §790). Alchemy returns no `blockTimestamp` on HyperEVM and
# World Chain, and a transfer with no time landed dated NOW — a year-old mint as
# today's news, with nothing empty and nothing crashed to notice. Catches a
# timeless transfer passed through, a hex block or timestamp read as decimal, a
# timed transfer rewritten from the cache, and `fetchAlchemy` bypassing the fill.
harness "Bundler-tally self-test" "bundler tally self-test" "scripts/bundler-tally-selftest.sh" "the bundler-tally self-test failed — run scripts/bundler-tally-selftest.sh"
harness "Move-failure self-test" "move failure self-test" "scripts/move-failure-selftest.sh" "the move-failure self-test failed — run scripts/move-failure-selftest.sh"
harness "Transfer-times self-test" "transfer times self-test" "scripts/transfer-times-selftest.sh" "the transfer-times self-test failed — run scripts/transfer-times-selftest.sh"
# Receive › From another wallet (prd §1506). What another wallet of yours is
# asked to send: the network's own coin last and short of the gas, no token
# asked for on a network with no coin to pay, nothing sent to a Relay route it
# does not take or under its floor, and `transfer` calldata to the word.
# Move › Sweep (prd §1537). What is swapped for ETH: under $1 or $5 only, never
# ETH, a stranger's token, an unpriced one or round-ups' change; ten at most;
# a swap returning under half of what it sells stays.
harness "Dust-sweep self-test" "dust sweep self-test" "scripts/dust-sweep-selftest.sh" "the dust-sweep self-test failed — run scripts/dust-sweep-selftest.sh"
# Risks' What you rely on (user, 2026-12-09): each risk where it touches
# you, never Tacit on the curve, never counted once seen.
harness "Known-risks self-test" "known risks self-test" "scripts/known-risks-selftest.sh" "the known-risks self-test failed — run scripts/known-risks-selftest.sh"
# A swap's quote against DeFiLlama's price (improve spec 2026-12-10 item 17):
# warned or refused past the fees, never blocked without a price.
harness "Swap price-check self-test" "swap price check self-test" "scripts/swap-price-check-selftest.sh" "the swap price-check self-test failed — run scripts/swap-price-check-selftest.sh"
# A private exit matching a deposit is said (improve spec 2026-12-10 item 13).
harness "Exit-match self-test" "exit match self-test" "scripts/exit-match-selftest.sh" "the exit-match self-test failed — run scripts/exit-match-selftest.sh"
# A private exit to a new address of yours (ETHBEAT's exit unlinkability),
# switched off in Release: never a used or unsignable address, never the
# account in its place.
# Transactions folds a stranger's cents (user, 2026-12-09): never a send, a
# marked lookalike, an unpriced arrival, a friend's, or money that stayed yours.
harness "Wallet-dust self-test" "wallet dust self-test" "scripts/wallet-dust-selftest.sh" "the wallet-dust self-test failed — run scripts/wallet-dust-selftest.sh"
# Steady rows on Transactions (owner, 2026-12-10): a swap absorbs its money-
# less legs and its approval, a day's repeats fold, nothing counted is hidden.
harness "Wallet-row-fold self-test" "wallet row fold self-test" "scripts/wallet-row-fold-selftest.sh" "the wallet-row-fold self-test failed — run scripts/wallet-row-fold-selftest.sh"
# Home drops by your own send at once (user, 2026-12-09): taken off once,
# ended by the read or the second re-read, never under zero.
harness "Own-send-pending self-test" "own send pending self-test" "scripts/own-send-pending-selftest.sh" "the own-send-pending self-test failed — run scripts/own-send-pending-selftest.sh"
harness "NEAR Intents self-test" "near intents self-test" "scripts/near-intents-selftest.sh" "the NEAR Intents self-test failed — run scripts/near-intents-selftest.sh"
# Move's swaps, straight to the exchanges (prd §1539, §1542). The calls the
# phone writes, byte for byte against swaps simulated on Base; only pinned
# routers, exact approvals to the router that swaps, the quote less the
# slippage limit; the best output wins; a real multicall answer read back.
harness "Direct-swap self-test" "direct swap self-test" "scripts/direct-swap-selftest.sh" "Move's direct swap drifted — run scripts/direct-swap-selftest.sh"
# Move's swap to another network, through Across (prd §1555). The SpokePool
# deposit the phone writes, byte for byte against deposits simulated on each
# network; the account as depositor and recipient, ETH through the handler's
# message; Across's terms bounded; the relay hash a real pool's; one row.
harness "Across-swap self-test" "across swap self-test" "scripts/across-swap-selftest.sh" "Move's swap to another network drifted — run scripts/across-swap-selftest.sh"
harness "Move-clock self-test" "move clock self-test" "scripts/move-clock-selftest.sh" "Move's stage clock drifted — run scripts/move-clock-selftest.sh"
harness "Private-bridge self-test" "private bridge self-test" "scripts/private-bridge-selftest.sh" "round-ups saved from Base or Robinhood drifted — run scripts/private-bridge-selftest.sh"
# Round-ups set aside as you go (prd §1690): the step, Across's floor, the
# pot held to the chain, the move at $10, and the change carried to Aave on Base.
harness "Round-ups self-test" "round-ups self-test" "scripts/round-ups-pot-selftest.sh" "Round-ups drifted — run scripts/round-ups-pot-selftest.sh"
harness "Voice-timeline self-test" "voice timeline self-test" "scripts/voice-timeline-selftest.sh" "the voice-timeline self-test failed — run scripts/voice-timeline-selftest.sh"

# The feed's day seam and the corpus floor (prd §866). Every failure here is
# FELT and never seen, which is the one category the screen sweep, the demo
# census and every room probe are blind to. Catches the four guards that each
# read like a line you could simplify away — a tick for a divider that merely
# MOUNTED (the rattle), a tick through a fling with no finger on the glass, an
# unbounded rate during a fast drag, and a parked divider's jitter read as a
# crossing every frame — plus the drift no assertion can see: the divider no
# longer observing, the hand flag never written or never cleared, a counter
# bumped with no `.sensoryFeedback` mapping behind it (a haptic that compiles,
# runs and is never felt), and the floor's mark losing its draw-on or its
# Reduce Motion guard.
harness "Feed-seam self-test" "feed seam self-test" "scripts/feed-seam-selftest.sh" "the feed-seam self-test failed — run scripts/feed-seam-selftest.sh"

# One grammar down the feed's column (prd §900): a payment's money trails its
# title and a fold never shows one, blue is only for what you tap, the older
# door counts what it holds, and rows carry one padding. `MoneyClause` decides
# what is money and a wrong split moves a word out of a title, so it is
# compiled and driven over the titles the bridges actually land.
harness "Feed-grammar self-test" "feed grammar self-test" "scripts/feed-grammar-selftest.sh" "the feed-grammar self-test failed — run scripts/feed-grammar-selftest.sh"

# World App (prd §795). Every read answers with the same silence when wrong: a
# mistyped selector reverts (this file's first draft had two), a vault balance
# over 18.4 WLD overflows a UInt64 into nothing, an off-by-one grant month
# states the wrong amount on the wrong date, and a username record for a
# different address would put a stranger's handle beside your money.
harness "World App self-test" "world app self-test" "scripts/world-app-selftest.sh" "the World App self-test failed — run scripts/world-app-selftest.sh"

# ENS (prd §534). Catches the silent wrong answer this ladder is built around: a lapsed
# name reads as "expires" for its whole ninety-day grace period (the exact bug ENSExpiry
# shipped with), a subname is followed into a row the registrar 404s forever, or a
# followed name and the wallet's own ENSExpiry row disagree about which one it is.
harness "ENS pure-logic self-test" "ens self-test" "scripts/ens-selftest.sh" "the ENS logic self-test failed — run scripts/ens-selftest.sh"
# The ENS RENEWAL encoding (prd §540). Its own harness rather than a section of
# the one above, because what it guards is a different KIND of failure: every
# other prepared transaction this app produces carries "value": "0x0", and this
# one moves real money when signed. A wrong byte here is not a crash — it is a
# well-formed transaction a wallet will sign and a chain will execute.
harness "ENS renewal encoding self-test" "ens renew self-test" "scripts/ens-renew-selftest.sh" "the ENS renewal encoding self-test failed — run scripts/ens-renew-selftest.sh"

harness "zk.money pure-logic self-test" "zkmoney self-test" "scripts/zkmoney-selftest.sh" "the zk.money logic self-test failed — run scripts/zkmoney-selftest.sh"
# The Aztec testnet signer (prd §1276): the phone rebuilds the hash from the calls and
# refuses anything not on an Aztec testnet, so a mainnet request or a blind hash never
# reaches Face ID.
harness "Aztec staking self-test" "aztec staking self-test" "scripts/aztec-stake-selftest.sh" "the Aztec staking self-test failed — run scripts/aztec-stake-selftest.sh"
# Shield, the bridge into and out of your Aztec account (prd §1700d, §1700e): the portal's
# deposit and withdraw bytes against viem, the outbox's leaf id, the deposit's event, the
# exit's proxy authwit and content selector, and Passport only (never Clean Hands' ID).
harness "Shield bridge self-test" "shield bridge self-test" "scripts/shield-bridge-selftest.sh" "the Shield bridge self-test failed — run scripts/shield-bridge-selftest.sh"
# Your Aztec account's engine (the old connect self-test; Aztec apps are not connected since
# 2026-12-06): the account keeps its address, a send's steps, private gas.
harness "Aztec connect self-test" "aztec connect self-test" "scripts/aztec-connect-selftest.sh" "the Aztec connect self-test failed — run scripts/aztec-connect-selftest.sh"
# The authorizations given to Aztec apps before 2026-12-06 (prd §1762): kept until used or
# revoked, an unread one never dropped, a revoke behind Face ID and the co-signer.
harness "Aztec authorizations self-test" "aztec authorizations self-test" "scripts/aztec-grants-selftest.sh" "the Aztec authorizations self-test failed — run scripts/aztec-grants-selftest.sh"
# Every Aztec transaction padded to shared counts (aztec-skill §4.8): no count left bare or
# below the real one, two phases apart and within 64, the PXE's own default expiry.
harness "Aztec padding self-test" "aztec padding self-test" "scripts/aztec-padding-selftest.sh" "the Aztec padding self-test failed — run scripts/aztec-padding-selftest.sh"
# zFi's order boards and Tacit's pools (prd §1281): a stranger's or a closed order drawn
# as yours, an expired one read as open, a router's leg titled as a pool move.
harness "zFi + Tacit self-test" "zfi + tacit self-test" "scripts/zfi-selftest.sh" "the zFi + Tacit self-test failed — run scripts/zfi-selftest.sh"
# Casberi's own clear-signing descriptors (prd §1282): zRouter, zFi's boards, Tacit and CoW
# read through ClearSign on real mainnet calldata; an exact-out swap or an NFT bid refused.
# A CoW order the Safe sign block states (prd §1285): drawn only if CoW's answer hashes
# to the id being signed; nine real orders, tampered copies refused.
harness "CoW order self-test" "cow order self-test" "scripts/cow-order-selftest.sh" "the CoW order self-test failed — run scripts/cow-order-selftest.sh"
harness "Casberi clear-signing descriptors self-test" "casberi clear-signing descriptors self-test" "scripts/clearsign-casberi-selftest.sh" "Casberi's clear-signing descriptors failed — run scripts/clearsign-casberi-selftest.sh"
# Walletbeat (prd §419). Catches the silent wrong answer this seat is built around: a
# coverage gate that stops firing draws a confident ratings bar for a wallet Walletbeat has
# never examined, so the one nobody has looked at renders as the cleanest on the screen.
# Also pins the incident parser against their real file shapes — the registry is a third
# party's live TypeScript, and a field that stops parsing degrades to a row that is merely
# less true rather than to an error anything can see.
harness "Walletbeat pure-logic self-test" "walletbeat self-test" "scripts/walletbeat-selftest.sh" "the Walletbeat logic self-test failed — run scripts/walletbeat-selftest.sh"
# Walletbeat and ETHBEAT as scans on Risks (`BeatScan`, 2026-12-06): ETHBEAT's privacy page
# parse, the grades, an unrated place said rather than dropped, and what moved.
harness "Beat scan self-test" "beat scan self-test" "scripts/beat-scan-selftest.sh" "the Walletbeat/ETHBEAT scan self-test failed — run scripts/beat-scan-selftest.sh"
harness "Chain address self-test" "chain address self-test" "scripts/chain-address-selftest.sh" "the chain-specific address self-test failed — run scripts/chain-address-selftest.sh"

# L2BEAT (prd §428). Walletbeat's twin one layer down, and the failures it catches are the
# same class wearing different words: a sentiment that silently defaults to good paints a
# clean strip for a chain L2BEAT flagged, and a stage that sorts "not applicable" as a zero
# turns a cited composite into an invented league table. Its sharpest guard is the SECOND
# READING — thirteen risks publish a `regular` block beneath the headline one, Arbitrum's
# exit window among them, and dropping it or merging it both render perfectly. The data is a
# third party's live document served from an UNDOCUMENTED site endpoint (their documented
# API is keyed), so nothing else in this tree can see any of it.
harness "L2BEAT pure-logic self-test" "l2beat self-test" "scripts/l2beat-selftest.sh" "the L2BEAT logic self-test failed — run scripts/l2beat-selftest.sh"

# CardPointers (prd §420). The wire was MEASURED once, on 2026-08-20, against a free
# account — and that measurement corrected three things a careful reading of their CLI had
# got wrong, each of which alone ships a bridge that silently never returns a row: the host,
# the SSE framing, and a pending poll answering HTTP 400. Nothing else in this tree can
# re-derive any of it (their docs are unreachable and their CLI is the thing that was wrong),
# so this harness is not the best record of that measurement, it is the ONLY one. Every
# failure it catches is silent: a mis-parsed frame and an account with no offers render
# identically.
harness "CardPointers wire self-test" "cardpointers self-test" "scripts/cardpointers-selftest.sh" "the CardPointers wire self-test failed — run scripts/cardpointers-selftest.sh"

# The four bridges added 2026-08-04. Three of them (Sentry, Vercel, PagerDuty)
# have never run against a live account from this host, so these harnesses are
# the only proof their shaping is right — and every failure in them is a silent
# wrong answer that renders perfectly: a failed build reading as a ship, a
# resolved incident reading as one still burning, a second regression swallowed
# by the first. Vercel's also carries a CONDUCT GUARD (its token cannot be
# scoped read-only, so the catalog's promise is kept only by that file's
# behaviour) and the package harness carries a COST guard (the obvious npm
# endpoint is 6.8 MB and is exactly what a future simplification would reach
# for).
# The foreground-sweep instrument (2026-08-06). It measures the one regression
# class this whole script is blind to — a sweep holding the main actor after
# launch — so its own correctness has no other check: `perf.sh` reports launch,
# RSS and answer latency, and a wrong number here moves none of them. Also
# carries the drift guards tying the instrument to the sweeps it names and to
# the off-main-actor hop that fixed them.
harness "Sweep-clock self-test" "sweep-clock self-test" "scripts/sweep-clock-selftest.sh" "the sweep-clock self-test failed — run scripts/sweep-clock-selftest.sh"

# The one check a live probe can never replace: no key for most of these
# bridges exists on any machine this is built on, so nothing here or on a
# device can produce the 401 the feature exists to notice. Also carries the
# drift guards tying the state machine to the transport funnel that feeds it
# and the sweep that surfaces it.
harness "Bridge-health self-test" "bridge-health self-test" "scripts/bridge-health-selftest.sh" "the bridge-health self-test failed — run scripts/bridge-health-selftest.sh"

harness "Sentry pure-logic self-test" "sentry self-test" "scripts/sentry-selftest.sh" "the Sentry logic self-test failed — run scripts/sentry-selftest.sh"

harness "Vercel pure-logic self-test" "vercel self-test" "scripts/vercel-selftest.sh" "the Vercel logic self-test failed — run scripts/vercel-selftest.sh"

harness "PagerDuty pure-logic self-test" "pagerduty self-test" "scripts/pagerduty-selftest.sh" "the PagerDuty logic self-test failed — run scripts/pagerduty-selftest.sh"

harness "npm/PyPI pure-logic self-test" "packages self-test" "scripts/packages-selftest.sh" "the package-registry logic self-test failed — run scripts/packages-selftest.sh"

# Apple Wallet / FinanceKit (prd §313). Carries more weight than the other
# room harnesses: NO SIMULATOR SHIPS FINANCEKIT DATA, so the sweep below can
# never exercise one line of this room — `isDataAvailable` is false there and
# every path takes its unavailable branch. Stripe and PostHog could at least be
# measured by anyone who mints a key; this needs a real device, a real Apple
# Card and a US account. Until then this file IS the verification. It also
# guards the entitlement's own terms (the disconnect that deletes, the
# no-server line on the setup screen, FinanceKit staying out of the Catalyst
# entitlements) — those are promises on file with Apple, not preferences.
harness "Apple Wallet pure-logic self-test" "apple wallet self-test" "scripts/applewallet-selftest.sh" "the Apple Wallet logic self-test failed — run scripts/applewallet-selftest.sh"

# Pure-logic self-test for notifications (prd §306). The ONLY automated check
# this feature can have: the simulator never runs a BGAppRefreshTask, so the
# pass that decides what fires cannot be exercised there by any means, and on a
# device the wrong answer arrives hours later on a lock screen with nobody
# watching. A like claiming the level that breaks a Sleep Focus, a dispute that
# never fires, eleven alarms where there should be one and a count.
harness "Notification pure-logic self-test" "notify self-test" "scripts/notify-selftest.sh" "the notification logic self-test failed — run scripts/notify-selftest.sh"

# The wallet room's SCOPE rules (prd §483) — which of its six readings is on
# screen. Every failure renders as a perfectly ordinary room: a scope that never
# appears (indistinguishable from a wallet that genuinely has no positions), a
# remembered scope resolving to the wrong one so the room opens somewhere nobody
# picked, a CONDITIONAL scope landing mid-strip so every chip after it shifts the
# day an approval is revoked, or a strip drawn over a single scope, which is a
# label wearing a control's clothes (§83). None of that fails a build or a sweep.
harness "Wallet section scopes" "wallet sections" "scripts/wallet-section-selftest.sh" "the wallet section self-test failed — run scripts/wallet-section-selftest.sh"
harness "Wallet card roll" "wallet card roll" "scripts/wallet-card-roll-selftest.sh" "the wallet card roll self-test failed — run scripts/wallet-card-roll-selftest.sh"
# The Wallet's Spending (prd §1201, §1330): which onchain sends are money spent.
# A swap, a bridge, a deposit or a wallet the person no longer follows counted
# as spending draws an ordinary list of places with a plausible total.
harness "Wallet spending" "spending" "scripts/spending-selftest.sh" "the spending self-test failed — run scripts/spending-selftest.sh"
# The rating ask (prd §1477): Apple's sheet only for someone using the app on
# their own things, on four different days, once per version — never the demo.
harness "Rating ask" "rating ask" "scripts/rating-ask-selftest.sh" "the rating ask self-test failed — run scripts/rating-ask-selftest.sh"
# Spend pays with anything (prd §1666): ETH or USDC on Base or Ethereum is
# turned into USDC on Base first, sold with room, asked again when short.
harness "Spend top-up" "spend top-up" "scripts/spend-topup-selftest.sh" "the spend top-up self-test failed — run scripts/spend-topup-selftest.sh"
# A savings goal on the private balance (prd §1667): the percent never rounds
# up, the weekly pace divides what is left over whole weeks, a passed day is said.
harness "Savings goal" "savings goal" "scripts/savings-goal-selftest.sh" "the savings goal self-test failed — run scripts/savings-goal-selftest.sh"
harness "Tacit engine" "tacit engine" "scripts/tacit-engine-selftest.sh" "the Tacit engine self-test failed — run scripts/tacit-engine-selftest.sh"
harness "Tacit permit" "tacit permit" "scripts/tacit-permit-selftest.sh" "the Tacit permit self-test failed — run scripts/tacit-permit-selftest.sh"
harness "Tacit farms" "tacit farms" "scripts/tacit-farms-selftest.sh" "the Tacit farms self-test failed — run scripts/tacit-farms-selftest.sh"
# Lend (prd §1674): the Aave calls byte for byte as simulated, nothing signed
# that goes anywhere but the market's asset or Pool, the rate read and compounded.
harness "Aave lend" "aave lend" "scripts/aave-lend-selftest.sh" "the Aave lend self-test failed — run scripts/aave-lend-selftest.sh"
# Olla in Earn (prd §1970): AZTEC staked through Olla's vault, the calls byte for
# byte as simulated, nothing signed that is not checked, the queue and the rate read.
harness "Olla stake" "olla stake" "scripts/olla-stake-selftest.sh" "the Olla stake self-test failed — run scripts/olla-stake-selftest.sh"
# The Wallet's watchlist (prd §1632): its order, the price window, the day's
# change, the keyless answers, and that it never reads Zerion or a sweep.
harness "Watchlist" "watchlist" "scripts/watchlist-selftest.sh" "the watchlist self-test failed — run scripts/watchlist-selftest.sh"
# The Safe pick's roster (prd §1614): your account leads, who signs each Safe,
# and what moves one without a signature — never your account's own send path.
harness "Safe roster" "safe roster" "scripts/safe-roster-selftest.sh" "the Safe roster self-test failed — run scripts/safe-roster-selftest.sh"
# Move's Buy (prd §1599): one card seller per network — Stripe on Ethereum, Ramp
# on Base only with its key — and the page told the coin, network and dollars.
harness "Card onramp" "card onramp" "scripts/card-onramp-selftest.sh" "the card onramp self-test failed — run scripts/card-onramp-selftest.sh"

# Buy, Move's fourth verb (prd §1473): Bitrefill's accountless door — the fold
# of its forty category slugs, the sign-in message the server took byte for
# byte, the invoice, the x402 authorization the account signs, the order.
harness "Bitrefill Buy" "bitrefill-buy" "scripts/bitrefill-buy-selftest.sh" "the Buy self-test failed — run scripts/bitrefill-buy-selftest.sh"

# Plasma One's settlement decoder (prd §1311), against a REAL batch of twenty
# settlements: the amount read off the paired transfer, the hash that proves it,
# the one recipient, a day keyed in UTC, and a part never counted twice. Each
# failure draws an ordinary row with the wrong money.
harness "Plasma One settlements" "plasma one" "scripts/plasma-one-selftest.sh" "the Plasma One settlement self-test failed — run scripts/plasma-one-selftest.sh"

# The Wallet's Subscriptions tile (prd §1105): which repeating charges are
# subscriptions, how a card charge, a bill and a hand-added one merge, and the
# monthly total. Every failure is an ordinary-looking list with wrong numbers:
# a ride or a grocery bill listed as a plan, a cancelled plan still counted,
# $20.29 for a $20 plan, one plan counted twice, a euro plan counted at par.
harness "Subscriptions pure-logic self-test" "subscriptions" "scripts/subscriptions-selftest.sh" "the subscriptions self-test failed — run scripts/subscriptions-selftest.sh"

# Under the Wallet's "Needs you" heading a row does not say it needs you (prd
# §1378): Wise's stuck word and Safe's "your signature is needed" are dropped
# there, the Safe count stays, and the Feed keeps them all.
harness "Needs-you words self-test" "needs-you words" "scripts/needs-you-words-selftest.sh" "the needs-you words self-test failed — run scripts/needs-you-words-selftest.sh"

# A money row's name fits its one line (prd §1414): a swap reads pair · venue,
# in on the right, out on the line; a Safe row names the act and counts on the
# line; an ABI method keeps a run of capitals whole ("deposit ETH", never
# "deposit e t h"). Four mutations.
harness "Wallet-row words self-test" "wallet-row words" "scripts/wallet-row-words-selftest.sh" "the wallet-row words self-test failed — run scripts/wallet-row-words-selftest.sh"

# What a wallet you follow did since you last looked (prd §1969): one phrase a
# move, newest first, three then "N more", a money figure kept; and the rule
# the screens keep: All is your money, no switch. Six mutations.
harness "Followed-since self-test" "followed-since" "scripts/followed-since-selftest.sh" "the followed-since self-test failed — run scripts/followed-since-selftest.sh"

# One identity per service (prd §1113): a plan is an app by name, an app
# known by its own registrable domain only. Every failure is a wrong door:
# "Apple Store" opening Apple Music, a provider's domain naming the seat.
harness "Service identity pure-logic self-test" "service identity" "scripts/service-identity-selftest.sh" "the service identity self-test failed — run scripts/service-identity-selftest.sh"
harness "Calendar ICS pure-logic self-test" "calendar ICS" "scripts/calendar-ics-selftest.sh" "the calendar ICS self-test failed — run scripts/calendar-ics-selftest.sh"
# What you follow, listed where you read it (prd §1118): whose row is which
# follow's, the thirty-day figure, the cadence, the feed's site and
# its plan. Every failure is an ordinary list: a YouTube row under the RSS feed
# of the same name, a year counted as a month.
harness "Following pure-logic self-test" "following" "scripts/following-selftest.sh" "the following self-test failed — run scripts/following-selftest.sh"

# Send to a payment-app handle (prd §2034): which apps a typed $ or @ means,
# the handle as Peer keeps it, the wait as a fact, dollars to USDC units, and
# the engine held to building calls, never signing them or buying. Every
# failure pays the wrong place or says the wrong wait.
harness "Peer send pure-logic self-test" "peer send" "scripts/peer-send-selftest.sh" "the Peer send self-test failed — run scripts/peer-send-selftest.sh"

# Billers in the address book (prd §1106): every merchant that charges on a
# schedule, the moving bills a subscription refuses included. Every failure is
# an ordinary-looking address book: the power bill missing, a coffee shop filed
# as a biller, a cancelled plan still standing, a plan twice, a biller page
# with no charges because its key and its charges' keys disagree.
harness "Billers pure-logic self-test" "billers" "scripts/billers-selftest.sh" "the billers self-test failed — run scripts/billers-selftest.sh"

# A request for TAC (2026-12-08): Receive shares the link Tacit's own Request
# card makes and Send reads one pasted. Caught: a link Tacit's site does not
# route, an amount it refuses shared, a lookalike host read as Tacit's.
harness "Tacit pay-link self-test" "tacit-paylink" "scripts/tacit-paylink-selftest.sh" "the Tacit pay-link self-test failed — run scripts/tacit-paylink-selftest.sh"

# Joining a Tacit farm (2026-12-08): the phone's own check of Tacit's zap
# transaction before Face ID. Caught: another contract, more ETH than shown.
harness "Tacit farm-check self-test" "tacit-farmcheck" "scripts/tacit-farmcheck-selftest.sh" "the Tacit farm-check self-test failed — run scripts/tacit-farmcheck-selftest.sh"

# A source's row looks like its app (prd §1645): the one table that decides
# each look, compiled as shipped; a GitHub "Merged" it never stored, a like
# drawn as a post, a payment's figure pushed into its title all fail here.
harness "Feed look table self-test" "feed-look" "scripts/feed-look-selftest.sh" "the feed look self-test failed — run scripts/feed-look-selftest.sh"

# Apple's receipt mails, read strictly (Model/AppleReceipts.swift) — a MEASUREMENT reader
# with SYNTHETIC fixtures: proves it fails closed (a non-Apple sender, a lookalike domain,
# a half-recognised body, a charge matched weeks away or to one of two apps), and that
# nothing but the probe calls it. It does not prove the real format is handled.
harness "Apple receipts fail-closed self-test" "apple receipts" "scripts/apple-receipts-selftest.sh" "the Apple receipts self-test failed — run scripts/apple-receipts-selftest.sh"

# Pure-logic self-test for the Stripe and PostHog room heads (prd §298). Neither
# bridge has ever run against a live account from this host, and every failure
# here is a silent wrong answer: a dispute due tomorrow placed at the far end of
# the rail, an overdue window sorted last, a metric that stopped firing ranked
# below a busy one.
harness "Room-head pure-logic self-test" "room-head self-test" "scripts/room-heads-selftest.sh" "the room-head logic self-test failed — run scripts/room-heads-selftest.sh"

# The deadline runway's arithmetic, shared by FOUR rooms (Stripe, Polar, Dodo
# Payments, Cloudflare). Each carried a byte-identical copy of `position` until
# 2026-09-04, and each of their four harnesses asserted the same six properties
# of its own copy — so the rule was proven four times and could still drift.
# Every failure is a wrong reading that draws beautifully: an unclamped position
# puts the deadline you have already missed off the left edge, where it does not
# look wrong, it looks absent.
harness "Room-runway pure-logic self-test" "room-runway self-test" "scripts/room-runway-selftest.sh" "the room-runway logic self-test failed — run scripts/room-runway-selftest.sh"

# Pure-logic self-test for the WALLET-RIDING room heads — the onchain
# cards (prd §349; Peer's head went with its room, 2026-12-05). These seats ride the watched wallets, so there
# is no key to mint and nothing on this host can make a fill settle, a screener
# rule, or a card get swiped: the harness is the only proof these numbers are
# right. Every failure is a silent wrong answer — a deposit with no state tag
# claimed as "in review", EUR added to GBP, "up 400%" against a window the room
# never observed.
harness "Wallet-room pure-logic self-test" "wallet-room self-test" "scripts/wallet-rooms-selftest.sh" "the wallet-room logic self-test failed — run scripts/wallet-rooms-selftest.sh"

# Pure-logic self-test for the MONEY RECEIPT — every money thing's sheet hero
# (prd §369). This pass replaced a labelled spec table with SENTENCES, and a
# sentence is exactly what nothing else here can check: the build is happy
# either way, and a screen sweep photographs fluent prose without being able to
# tell whether it is true. Every failure is a silent wrong answer that renders
# beautifully — a receive wearing a minus, a PENDING authorization drawn with a
# torn edge (a claim of finality over an amount that can still change), "mostly
# them sending you" over a 3–2 split, a mean reported as "usually", a phishing
# domain promoted into the currency slot beside the figure.
# The Safe co-signer's arithmetic and its six refusals (prd §425). Every other
# harness here guards a wrong READING; this one guards a wrong SIGNATURE — a
# wrong domain separator, type hash, ABI padding or inlined `data` field
# produces a signature that is well-formed, recovers to a real address, and is
# valid over a DIFFERENT transaction than the one shown. Nothing in a build, a
# screen sweep, a probe or even a device test can see that: the screen is
# right, the tap is right, and the money leaves. It also holds the conduct
# guard for this app's FIRST outbound write (one POST of one signature to
# Safe's own service) and the no-export-path assertion on the key.
harness "Safe co-signer self-test" "safetx self-test" "scripts/safetx-selftest.sh" "the Safe co-signer self-test failed — run scripts/safetx-selftest.sh"

# The same reader, held to transactions this repo did not write: Safe
# Research's 29 sentinel vectors (Bybit, WazirX, a dozen address-poisoning
# payments, CoW, Safenet), each with the verdict a sentinel must give. It
# proves the sign block states what a person needs to decide — a delegatecall
# as a delegatecall, a recipient in full, an approval named — never the verdict
# itself, which rests on history the reader does not have.
harness "Safe vectors self-test" "Safe-vectors self-test" "scripts/safe-vectors-selftest.sh" "the Safe vectors self-test failed — run scripts/safe-vectors-selftest.sh"

# The co-signer's OTHER three preimages and its one door (prd §913): EIP-712
# in general (pinned to the spec's own vector), a Safe message under the
# Safe's domain, Candide's ExecuteRecovery under the module's, and the
# WebAuthn digest the Secure Enclave owner signs — plus the peer's allowlist,
# which is the whole of what a paired app may ask. Same shape as the harness
# above: fixtures derived, not recalled; every refusal mutation-proven; the
# writes counted and their hosts pinned to Safe's own.
harness "Safe signer §913 self-test" "safe-signer self-test" "scripts/safe-signer-selftest.sh" "the §913 signer self-test failed — run scripts/safe-signer-selftest.sh"
harness "Your account self-test" "your-account self-test" "scripts/your-account-selftest.sh" "your account's address arithmetic or the Move gate drifted — run scripts/your-account-selftest.sh"
# A limit order is the one CoW names back (prd §1673): its id, exact calls,
# prices rounded down, "when" only where CoW fills.
harness "Limit-order self-test" "limit-order self-test" "scripts/limit-order-selftest.sh" "a limit order could be pre-signed that is not the one the sentence said — run scripts/limit-order-selftest.sh"
# A Signer is a key that answered (prd §1516): the proof's EIP-712 digest
# against an independent encoder, and the proof before every add.
harness "Signer-proof self-test" "signer-proof self-test" "scripts/signer-proof-selftest.sh" "a Signer could be added without signing for its address — run scripts/signer-proof-selftest.sh"
# The co-signer's sheet is never stuck on one wallet (prd §1644): Use another
# wallet re-pairs on the same ask, Cancel drops a wallet that never answered,
# one door per installed wallet onto its own `wc?uri=` link, `wc:` otherwise.
harness "Signer-switch self-test" "signer-switch self-test" "scripts/signer-switch-selftest.sh" "the co-signer's sheet can be stuck on one wallet again — run scripts/signer-switch-selftest.sh"
# Face ID at the tap (prd §1687): asked beside preparing, taken by the send's
# first signature only, a turned-down one ending the send at once.
harness "Face ID-ahead self-test" "faceid-ahead self-test" "scripts/faceid-ahead-selftest.sh" "Face ID could sign twice, or wait for preparing again — run scripts/faceid-ahead-selftest.sh"
# Off never needs the co-signer (prd §1647): the phone's key and the recovery
# key as Safe reads two contract signatures, offered only where both are
# owners, and the walk asking no co-signer there.
harness "Co-signer Off self-test" "cosigner-off self-test" "scripts/cosigner-off-selftest.sh" "turning the co-signer off would need the co-signer again — run scripts/cosigner-off-selftest.sh"

# Move's Details (prd §1509): the fee ceiling and its words, ERC-8213's
# Calldata Digest pinned to the ERC's own vector, the revert words pinned to
# Base's measured answer, the calls in words; and the wiring — every send
# simulated before Face ID, a refusal dims the verb, "Not checked" never
# green, and signing takes the kept preview so Raw's hash is Face ID's.
harness "Move details self-test" "move-details self-test" "scripts/move-details-selftest.sh" "Move's Details drifted — run scripts/move-details-selftest.sh"
# Move's warnings (prd §1513): the lookalike of history, the known set's
# one-way rule, OFAC's list guard, red over amber, the services' answers as
# measured; and the second tap that replaced §1438b's block.
harness "Move warnings self-test" "move-warnings self-test" "scripts/move-warnings-selftest.sh" "Move's warnings drifted — run scripts/move-warnings-selftest.sh"
# The co-signer's checks (prd §1514): Verify's answer read (missing is
# unknown), unlimited approvals from the bytes with selectors pinned, the
# three EIP-712 hashes; and an unconfirmed pairing held, never auto-approved.
harness "Safe sign checks self-test" "safe-sign-checks self-test" "scripts/safe-sign-checks-selftest.sh" "the co-signer's checks drifted — run scripts/safe-sign-checks-selftest.sh"
# The monthly recovery check (prd §1515): the due rule's edges, each
# network's standing, the sentence; the signature verified on the phone, not
# by a chain (§1456's threshold), only a good check dated, no badge.
harness "Recovery check self-test" "recovery-check self-test" "scripts/recovery-check-selftest.sh" "the recovery check drifted — run scripts/recovery-check-selftest.sh"
# Your own node (prd §1517): the address rule, the chain-id check (a wrong
# chain never kept), the switch; and no fall-through to Casberi's list.
harness "Own node self-test" "own-node self-test" "scripts/own-node-selftest.sh" "your own node drifted — run scripts/own-node-selftest.sh"
# Chain verification (Walletbeat Stage 2): Ethereum's state reads proven by
# Helios before your node or the list, the checkpoint's 13 days, mainnet's
# beacon chain or none, a revert apart from a failure; 9 mutations.
harness "Chain verification self-test" "chain-verify self-test" "scripts/chain-verify-selftest.sh" "chain verification drifted — run scripts/chain-verify-selftest.sh"

harness "Money-receipt pure-logic self-test" "money-receipt self-test" "scripts/money-receipt-selftest.sh" "the money-receipt logic self-test failed — run scripts/money-receipt-selftest.sh"

# Pure-logic self-test for the agent's open (prd §332). This is the first screen
# a person sees every day, and every failure in it renders perfectly: a tile
# printing a tally, a tile drawn from a reading nobody took, a row filed under
# two threads, threads that reshuffle between opens over identical data. No
# crash, no empty state, no log line — a build succeeds and the room simply
# says something untrue in the largest type on it.
harness "Agent-panel pure-logic self-test" "agent-panel self-test" "scripts/agent-panel-selftest.sh" "the agent-panel logic self-test failed — run scripts/agent-panel-selftest.sh"

# What a KEY may reach and what it may cost (2026-08-20). Two failure classes
# that a build, a sim sweep and every static audit are blind to, because no
# provider key is stored on this host and there is no egress to any of them.
#
# The link policy decides which of a person's saved URLs are handed to
# Anthropic's page fetcher. Too loose and it forwards a `file://` path, a
# private hostname off a self-hosted bridge, or a signed CDN link with a token
# in its query — a leak that renders as an ordinary answer. Too tight and it
# silently shows the model nothing, which is indistinguishable from a page the
# model simply chose not to read.
#
# The month arithmetic decides when organizing stops. OpenRouter reports a
# LIFETIME total, so a baseline that fails to roll over charges January's spend
# to every later month: the ceiling fires on day one, forever, while the
# settings row states a confident wrong figure.
harness "Keyed-agent reach and budget self-test" "agent keyed self-test" "scripts/agent-keyed-selftest.sh" "the keyed-agent self-test failed — run scripts/agent-keyed-selftest.sh"
# The one seat whose answer carries a proof (prd §848). Pure logic, no key,
# no network — the curve operation itself is exercised in `CasberiTests`.
harness "NEAR AI verification self-test" "nearai verify self-test" "scripts/nearai-verify-selftest.sh" "the NEAR AI verification self-test failed — run scripts/nearai-verify-selftest.sh"

# Pure-logic self-test for the receipts screen's reach map (prd §300). The
# card's whole job is to be checkable, so a silent wrong answer here is worse
# than in any other visualization in the app: an undeclared host folded into
# "3 more" hides the one row the screen exists to surface, and a truncated tail
# makes a nine-service ledger look exactly like a six-service one.
harness "Receipts-insight pure-logic self-test" "receipts-insight self-test" "scripts/receipts-insight-selftest.sh" "the receipts-insight logic self-test failed — run scripts/receipts-insight-selftest.sh"

# The ONE 4×3 table every treemap tiles on (`Design/UnitTreemap.swift`): one
# cell per count, area never rising with rank, no hole or overlap, no second
# table anywhere in the app, and the leader lockup kept off the word maps
# (prd §565). It lived in `x402-selftest.sh` and went with that seat on
# 2026-09-06; nothing guarded it until 2026-09-15. Its scan walks all of
# `Casberi/`, which the skip cache cannot key — see the script's stated ceiling.
harness "Unit-treemap table self-test" "unit-treemap self-test" "scripts/unit-treemap-selftest.sh" "the unit-treemap table self-test failed — run scripts/unit-treemap-selftest.sh"

# The circle pack under the wallet's holdings map and the brief's source mix
# (prd §917): area is the share, a 44pt floor instead of a fold, no overlap,
# input order kept for §501's travel. Compiles the shipped Foundation-only
# geometry with swiftc, so it reads the real code.
harness "Circle-pack self-test" "circle-pack self-test" "scripts/circle-pack-selftest.sh" "the circle-pack self-test failed — run scripts/circle-pack-selftest.sh"

# The 2026-08-21 perf pass's two invariants (see the script's own header). Both
# removed a real cost from a path a person feels, and both are correct only
# while a condition holds that nothing else here can see: the room-head cache
# must never hold a `Thing` (a model reference outliving its mount is the
# SwiftData liveness class this repo has six corollaries for, arriving by a
# seventh route none of them covers), and the head must never be computed while
# the swipe's transient row bound is set (a head over the newest 150 rows,
# presented as the room's own reading, is the §83 fake status the 2026-08-14
# "no permanent fetchLimit" ruling exists to refuse — reintroduced by the very
# change written not to break it). Both failures build green, pass every audit,
# render perfectly, and are simply wrong.
harness "Room-perf invariants self-test" "room-perf self-test" "scripts/room-perf-selftest.sh" "the room-perf self-test failed — run scripts/room-perf-selftest.sh"

# What a DRAWING says out loud (prd §299, 2026-08-23). Compiles
# `Casberi/Shared/FigureVoice.swift` whole — the sentences a heatmap, a
# runway, a ranked board, a split bar and a curve speak to VoiceOver.
#
# The reason this deserves a harness is stronger than for any visible reading
# in the app: a wrong number on a card is checkable by whoever is looking at
# the card, and a wrong number in an accessibility label is heard by somebody
# who by definition cannot see the drawing it describes. There is no second
# opinion anywhere in the loop, and every failure is invisible to the build,
# to the screen sweep and to every audit — same pixels, same card, green pass.
#
# What it catches: a heatmap that says how MUCH without how many DAYS (300
# things on four days and 300 across three hundred then read identically,
# which is the one reading the grid exists to give); a peak count floating
# free of any date; A RUNWAY THAT NEVER SAYS HOW MANY ARE LATE — the
# load-bearing one, since `GenRunway` and the widget's `HeroRunway` carry
# lateness in HUE ALONE with no tooltip on iOS, the single place the
# 2026-07-16 colour law was genuinely broken rather than merely unenforced;
# "next" picked from dots already gone; a ranked figure dropping its folded
# tail (§307's silent truncation, which looks exactly like nothing to
# truncate); a share over the wrong denominator; and a move that rounds away
# being called "up", which reintroduces the claim `isFlat` refuses to make.
#
# It is HALF a guarantee and says so: it proves the sentence is right, never
# that it is attached to anything. `accessibility-audit.py` check 4 holds the
# wiring, and a correct composer with no caller is green to this one alone.
harness "Figure-voice pure-logic self-test" "figure-voice self-test" "scripts/figure-voice-selftest.sh" "the figure-voice self-test failed — run scripts/figure-voice-selftest.sh"

# WHO CAN ACT FOR YOU — the wallet Permissions scope's rungs (prd §490),
# compiled whole. It exists because the failure class is invisible to every
# other check here: a Safe module and an EIP-7702 delegate have NO dollar
# amount, so a rung ordered by anything but reach draws a capped grant above
# something that can spend without a signature at all, and the card renders
# perfectly either way. It also pins the two refusals that would otherwise
# rot — a PARTIAL sum printed as a rung's total (which looks complete, and is
# therefore worse than no total), and an unpriced holder counted as ZERO,
# which sorts the most dangerous things in the scope last.
#
# No simulator can install a Safe module or make a delegate appear, so this is
# the only proof these rungs are ordered right.
harness "Wallet Permissions rungs self-test" "11 mutations, 10 drift guards" "scripts/wallet-permissions-selftest.sh" "the wallet Permissions self-test failed — run scripts/wallet-permissions-selftest.sh"

harness "Zerion lane self-test" "one request at a time, spaced, a 429 waited out on schedule, 4 mutations" "scripts/zerion-lane-selftest.sh" "the zerion lane self-test failed — run scripts/zerion-lane-selftest.sh"
harness "Alchemy brake self-test" "a 429 holds every Alchemy request, then lets them go spaced, 5 mutations" "scripts/alchemy-brake-selftest.sh" "the alchemy brake self-test failed — run scripts/alchemy-brake-selftest.sh"
# Tor (prd §1495): every failure here is silent. A wallet read that slipped off
# Tor looks exactly like one that didn't, a Feed app routed through Tor shows
# up as a locked-out session days later, and a fallback to a direct read is
# invisible by design. The rule, its use in the funnel, and no failover.
harness "Tor route self-test" "wallets through Tor on their own circuits, refusers and Feed apps direct, 4 mutations" "scripts/tor-route-selftest.sh" "the tor route self-test failed — run scripts/tor-route-selftest.sh"
# Tor after it connects (prd §1546): a watch that stops at 100% reads "On" for
# the life of the process over circuits that died minutes ago, and a tor that
# exited leaves every request at a dead port. Both look like a slow network.
harness "Tor health self-test" "the watch keeps asking, a return renews, a new network resets, an ended run runs again, 7 mutations" "scripts/tor-health-selftest.sh" "the tor health self-test failed — run scripts/tor-health-selftest.sh"
harness "Privacy engine self-test" "the wire, the network door, testnet only, 27 pinned circuits, 6 mutations" "scripts/privacy-engine-selftest.sh" "the privacy engine self-test failed — run scripts/privacy-engine-selftest.sh"
# The Wallet's Ethereum holdings checked against Ethereum itself through
# Kohaku's verified provider (prd §1825): what is picked, when two amounts
# agree, two disagreements in a row before a row says so, and a check starts
# only off a live read and never in the demo.
harness "Holdings check self-test" "picked, compared, two in a row, live reads only, 6 mutations" "scripts/holdings-check-selftest.sh" "the holdings check self-test failed — run scripts/holdings-check-selftest.sh"
# Private money (prd §1554, §1560–§1567): Send privately, fresh receive, Needs
# you and Take it back, round-ups into private, recovery from the iCloud root,
# Ethereum with Aave yield. A wrong amount, owner or key here moves real money.
harness "Private money self-test" "send, receive, take back, round-ups, recovery, yield, mainnet calls pinned, every mutation caught" "scripts/private-money-selftest.sh" "the private money self-test failed — run scripts/private-money-selftest.sh"
# Export keys' recovery phrase (2026-12-08): Railgun's 24 words held to
# BIP-39's own vectors, made from the entropy the wallet is opened with.
harness "Recovery phrase self-test" "BIP-39's vectors, the wallet's own entropy, the owner asked first, 5 mutations" "scripts/recovery-phrase-selftest.sh" "the recovery phrase self-test failed — run scripts/recovery-phrase-selftest.sh"
# Railgun (prd §1713, §1721): which private pocket a token goes to (ETH and
# USDC never to Railgun, nothing off Ethereum), the $10 floor and the no-price
# refusal, the Safe's unshield as the proxy's plain call, and no screen sending
# Railgun money to anyone but your own account until the broadcaster ships.
harness "Railgun self-test" "routing by token, the ten-dollar ladder, the Safe unshield, your account sends only to you, the broadcaster's fee and relays" "scripts/railgun-selftest.sh" "the Railgun self-test failed — run scripts/railgun-selftest.sh"
# The ask capsule (prd §543) — the one control that says who will answer, and
# the deletions that made it the only one. Every failure renders as a perfectly
# ordinary capsule: an agent silently missing (a stale recency entry outranking
# a configured key, or a cap that drops instead of overflowing) is
# indistinguishable from a key never configured; a non-total order reshuffles
# the row between opens, which destroys the one property it needs — being in
# the same place every time; and a device segment reading "iPhone" on Mac
# Catalyst is a claim about where the answer runs, made on the control whose
# whole job is to say where the answer runs. Its drift half was rewritten for
# the terminal (prd §581) and is what keeps the deletions deleted: the deck,
# the capsule, the greeting, the kept pills, the Send-to chips and the brief
# nav were each a part added to fix the chat, and together they were the
# confusion — a return needs an argument, not an omission. It also holds the
# two wiring bugs §579 found, both of which render as perfectly ordinary
# controls: a send routed to `askWithKey` does nothing on the first message of
# every conversation, and a foot reading `AgentKey.configured` spends seven
# decrypting Keychain round trips per keystroke.
harness "Ask destination self-test" "16 mutations, 47 drift guards — incl. the send actually sending the draft" "scripts/ask-destination-selftest.sh" "the ask destination self-test failed — run scripts/ask-destination-selftest.sh"

# THE ANSWER IS THE SCREEN (prd §581). `AgentReply` decides how every written
# answer is set, and both of its judgements are invisible to a build: `prose`
# must recognise the ONE document shape it can safely re-set — a false positive
# takes a brief, a Find or an answer with things attached and draws it as a
# bare paragraph, silently dropping every row — and `split` must never cut
# inside a number, because an agent writes about money and a decimal read as a
# sentence end puts "Swapped 0." at 40pt across the top of the screen. Both
# failures render as a perfectly ordinary answer.
harness "Agent reply self-test" "32 assertions, 10 mutations, 7 drift guards — the prose split behind the terminal" "scripts/agent-reply-selftest.sh" "the agent reply self-test failed — run scripts/agent-reply-selftest.sh"
# The Data tray's iCloud sentence, the guard that can switch sync off on the
# person's behalf, and the Mac's own relaunch wording (prd §607). The strongest
# harness reason in this block: NOTHING that exists can see this code run.
# `verify-mac.sh` launches every run with `-storeScratch YES`, so it has never
# opened the mirror; the simulator has no second device to receive from; and
# every failure renders as an ordinary settings row a screenshot certifies as
# correct — which is how the Catalyst group-container bug ran for weeks with
# every Mac save landing in an in-memory store and every gate green.
harness "Cloud-sync self-test" "20 assertions, 6 mutations, 14 drift guards — the tray's sentence, the trap guard, and ⌘Q" "scripts/cloud-sync-selftest.sh" "the cloud-sync self-test failed — run scripts/cloud-sync-selftest.sh"

# MetricKit — the reading of a payload, and the wiring that makes one arrive
# (prd §620). The strongest harness argument in this block, stronger than the
# cloud-sync one above: that feature at least COULD run somewhere. **Nothing on
# any machine here can produce a MetricKit payload.** It is delivered on real
# hardware only, from a shipped build, at most once every 24h — so the
# simulator reports an empty read forever and `-metricsProbe` passing there
# proves only that the read path executes. `AppMetricsDigest.swift` is
# Foundation-only precisely so this compiles the SHIPPED file verbatim against
# fixtures, and the drift guards cover what the assertions structurally cannot:
# the subscriber registration (without it the system keeps nothing and every
# surface reads empty forever, which is indistinguishable from an app that has
# not crashed), the one-renderer rule, the honest empty, no network, the
# Catalyst availability guard, and the signpost call-site rule — MXSignpost
# snapshots process metrics on every call and Apple's own header warns in
# capitals against bulk use, so a span reaching a view body would be an
# instrument that costs what it measures, inside the very spans it exists to
# protect.
harness "MetricKit self-test" "11 mutations, 14 drift guards — the payload read, and the signposts that make one worth reading" "scripts/metrics-selftest.sh" "the MetricKit self-test failed — run scripts/metrics-selftest.sh"
# The phone's own perf numbers, on the phone (prd §623): the digest the
# Diagnostics screen draws, the ONE switch that flips BOTH measurement gates,
# and the OS gate keeping the source room's light-column projection off iOS
# 18.x, where it returns rows the predicate never selected (§592). Every
# failure it catches is a silently wrong number on a screen meant to be
# screenshotted and believed.
harness "Perf-readings self-test" "4 mutations, 14 drift guards — the on-device perf digest, the measurement switch, and the light-column OS gate" "scripts/perf-readings-selftest.sh" "the perf-readings self-test failed — run scripts/perf-readings-selftest.sh"

# The save coalescer (prd §658, 2026-09-08): ~45 per-bridge saves a sweep,
# each re-running every mounted @Query, become a handful — and nothing but a
# bridge pass's own saves is ever held. Compiled against SwiftData on the
# Mac; test 0 re-checks the premise (autosave never fires on its own).
harness "Save-coalescer self-test" "22 assertions, 5 mutations, 7 drift guards — one save per burst, and only inside a bridge pass" "scripts/save-coalescer-selftest.sh" "the save-coalescer self-test failed — run scripts/save-coalescer-selftest.sh"

# The account page (prd §639): the shipped words and order of every migrated
# setup screen — the state line, the meta line, the row facts, the roster
# split — plus the two stores behind the page (a private note, and the
# per-account deny list that decides which reader may be handed a source).
# Every failure it catches renders as an ordinary page: "0 today" on a seat
# that reads nothing, a key row showing a character of the key, a reader mark
# lit for an agent the page shut out, a second removal verb creeping back, or
# the reader filter wired at the candidates and not at the tool snapshot.
harness "Account-page self-test" "6 mutations, 12 drift guards — the account page's words, order, note, and who-may-read list" "scripts/account-page-selftest.sh" "the account-page self-test failed — run scripts/account-page-selftest.sh"

# The working copy's own sync (scripts/repo-sync.sh). Two opposite behaviours,
# and either one failing is silent by nature: it must fast-forward a clean stale
# copy, or the drift it exists to end simply continues; and it must not touch a
# tree somebody is editing, or the thing meant to protect a session's work is
# what eats it. Both mutations are proven to fail this harness — deleting the
# dirty-tree guard reds the refusal cases, stubbing the fast-forward reds the
# catch-up case — and the dirty case deliberately edits a file the incoming
# commit does NOT touch, because on the same file git's own conflict refusal
# saves the tree with or without our guard, and the check then certifies nothing.
# Earned: on 2026-09-17 this copy sat 13 commits behind origin with a clean
# `git status`, because the post-commit hook only ever integrated on a REJECTED
# push and skipped even that whenever the tree was dirty.
harness "Repo-sync self-test" "6 checks, 2 mutations — the working copy catches up when it is safe, and never when a session is mid-edit" "scripts/repo-sync-selftest.sh" "the repo-sync self-test failed — run scripts/repo-sync-selftest.sh"
harness "Unfollow-prune self-test" "3 drift guards, 4 mutations — an unwatch's tombstone outlives the pass still landing its rows, and every pass ends with its own prune (prd §1411)" "scripts/unfollow-prune-selftest.sh" "the unfollow-prune self-test failed — run scripts/unfollow-prune-selftest.sh"

# The design system's first mechanical check (prd §299). Every other rule in
# this file is enforced by a script; the design system was enforced by memory,
# which is how fourteen data drawings shipped with no entrance and how the
# app's two most-used entrances (`SettleIn`, `RowEntrance`) ignored Reduce
# Motion from the day they shipped. Neither is visible in a build or a
# screenshot.

# The skip cache is load-bearing for CORRECTNESS now, not just speed: a key
# that fails to change when a source does turns a real regression into a
# printed ✓. So its own self-test runs first, every pass — the rule this repo
# already applies to every other check, applied to the thing that decides
# which checks get to be skipped.
step "Harness-key self-test"
python3 "$ROOT/scripts/support/harness-key.py" --self-test \
  || fail "the harness-key self-test failed — the skip cache is unsound, run with VERIFY_NO_CACHE=1"

run_harnesses

# §8's OTHER half. `.kerning()` has been banned in writing since the type ramp
# landed and the caps half of the same sentence was left to memory, which lost:
# `AddressSpine.eyebrow` ran every day stamp through `localizedUppercase` (so
# the address spine printed TODAY), and twelve more labels had accumulated
# across the tree — nine of them on `DSSlabField`'s verb, propagated for
# CONSISTENCY by §190, which rules on slab shape and never on case.
#
# Mechanical because a shouting label renders perfectly: it survives the build,
# every screen sweep, the design-ramp audit (which reads type SIZES, not the
# letters in them) and every `swiftc` harness. Nothing is wrong with it except
# the house style, and a house style with no check drifts one label at a time,
# each justified by the last.
step "ALL-CAPS audit"
python3 "$ROOT/scripts/allcaps-audit.py" --self-test >/dev/null \
  || fail "the ALL-CAPS audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/allcaps-audit.py" \
  || fail "a display string is set in ALL CAPS (build-brief §8) — see the output above"
print -P "%F{green}✓ allcaps audit%f"

# §8's OTHER half. `allcaps-audit.py` catches a label that shouts; this catches
# the far commoner drift — a label that Title Cases every word — and the two
# are the same failure at different volumes. The quiet one spreads further:
# when this landed (2026-09-01) the tree carried "Address Book" as the ONE
# Title Case entry among sixty-one screen titles, "Copy Address" and "Move to
# Front" beside siblings reading "Copy all as text" and "Remove from book",
# and — the tell — BOTH casings live at once in `Localizable.xcstrings`, each
# translated into four languages, because a drifted label does not collide
# with its twin, it quietly doubles it and the translator bills for both.
step "Sentence-case audit"
python3 "$ROOT/scripts/sentence-case-audit.py" --self-test >/dev/null \
  || fail "the sentence-case audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/sentence-case-audit.py" \
  || fail "a display label is Title Case (build-brief §8) — see the output above"
print -P "%F{green}✓ sentence-case audit%f"

# ONE TINTED HERO TILE PER SCREEN (prd §563). `DSActVerb` reads loud because
# its fill is the only saturated block on the surface — §553's own panel says
# so ("the colour is the only thing saying which one the room is for"), pairing
# one tint half with one ink half. A second tinted tile leaves the 40pt verb
# exactly as big and takes away the thing that made it read.
#
# Mechanical because the failure is invisible where it happens: two hero tiles
# compile, render, pass the ramp and motion audits, and look deliberate on the
# screen that has them. What degrades is every OTHER screen's tile, which is
# not open at the time. Also catches the drift that actually happens — a tile
# copied by hand instead of imported, which loses §559's honesty contract
# silently, since `.disabled` dims a label and not a fill.
step "Hero-tint audit"
python3 "$ROOT/scripts/hero-tint-audit.py" --self-test >/dev/null \
  || fail "the hero-tint audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/hero-tint-audit.py" \
  || fail "a screen draws more than one hero tile, or hand-rolls one (prd §563) — see the output above"
print -P "%F{green}✓ hero-tint audit%f"

# **A SHOWER STANDS FOR THE SOURCES IT NAMES, and confetti is gone (prd §655).**
# `TileRain` has one branch now — source tiles — and `ShellChrome.rain(sources:)`
# is the only door, because `refreshRoster` is STORED STATE and a pulse bump is
# not a reset. Eight writers set the hue and the pulse by hand and never
# mentioned the roster, so they rained the LAST PULL'S set: pull on All, walk
# into the Hegotá room, tap top up, and Photos and Gmail and Strava fall over a
# devnet faucet claim. It compiles, it renders smoothly, it honours Reduce
# Motion, and no other check here can see it.
step "Rain-tiles audit"
python3 "$ROOT/scripts/rain-tiles-audit.py" --self-test >/dev/null \
  || fail "the rain-tiles audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/rain-tiles-audit.py" \
  || fail "a shower deals confetti or stands for an unnamed set (prd §655) — see the output above"
print -P "%F{green}✓ rain-tiles audit%f"

step "Design-motion audit"
python3 "$ROOT/scripts/design-motion-audit.py" >/dev/null \
  || fail "the design-motion audit failed — run python3 scripts/design-motion-audit.py"
print -P "%F{green}✓ design-motion audit%f"

# A SHEET'S HEAD MUST NOT REPEAT ITS TRAY'S TITLE (prd §538/§539, 2026-08-31).
# Mechanical because memory lost FOUR TIMES in one afternoon, across two
# products: two devnet key sheets each passed the byte-identical expression
# to `DSTray(title:)` and `DSSheetHead(title:)`, a create sheet said its noun
# in three tiers, and a third key sheet said it reordered. The cost is never cosmetic — the head is `heading24` under a
# `heading40` saying the same thing, so whatever the sheet exists to show is
# pushed down, and in two of the four it was pushed below the fold.
#
# Two objective checks (one expression used twice; one literal reachable from
# both) with a stated ceiling — it cannot catch a paraphrase, and its own
# self-test asserts that so the gap can never read as coverage. Mutation-proven
# against the real tree: restoring either shipped fault turns it red.
#
# **THREE since 2026-09-02**, and the third exists because the paragraph above
# went stale: "the head is `heading24` under a `heading40`" was the shape §538
# described and §560 ended, raising the head to the tray's own rung on
# reasoning that is right for a head standing alone and false inside a tray.
# Five of the six heads in the app are inside one, so five sheets drew two
# heads — 120pt of headline before the first fact, which sliced the create
# sheet's address under its pinned action. Check C is the RUNG rather than the
# words: `DSTray` declares it has spent the head rung, `DSSheetHead` steps down
# when it reads that, and no caller can get it wrong.
step "Sheet-title audit"
python3 "$ROOT/scripts/sheet-title-audit.py" --self-test >/dev/null \
  || fail "the sheet-title audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/sheet-title-audit.py" \
  || fail "a sheet head repeats its tray's title — see the output above"
print -P "%F{green}✓ sheet-title audit%f"

# The pointer vocabulary (2026-08-17). Three failures, each invisible from a
# build AND from a screenshot — the second half matters here, because a
# tooltip only exists under a cursor and no sweep in this repo has one: an
# element wearing BOTH hover treatments (it scales and rises against a doubled
# shadow, which reads as a rendering bug), a tooltip that shouts or trails a
# full stop (build-brief §8 holds in system chrome too), and the vocabulary
# bypassed — a raw `.help()` outside `Design/` doubles the VoiceOver hint on
# iOS, so a Mac tooltip silently degrades the phone's accessibility.
#
# `verify-mac.sh` discovers this one by its `*-audit.py` name; this list is
# hand-kept by design, so it needs its own line here.
"$ROOT/scripts/mac-pointer-audit.py" --self-test >/dev/null \
  || fail "the Mac pointer audit's own self-test failed — run scripts/mac-pointer-audit.py --self-test"
"$ROOT/scripts/mac-pointer-audit.py" \
  || fail "the Mac pointer vocabulary drifted — see the output above"

# The design system's SECOND mechanical check, and it exists for the same
# reason the first one does: the rule lived in memory and memory lost. Face
# sizes had drifted to sixteen literals across forty-seven call sites — two
# face shelves doing the identical job disagreed, and so did two picker lists
# — because every call site spelled its own number and nothing could see the
# set. Invisible in a build and in a screenshot: any single value renders
# perfectly on its own.
step "Face-ramp audit"
python3 "$ROOT/scripts/face-ramp-audit.py" >/dev/null \
  || fail "the face-ramp audit failed — run python3 scripts/face-ramp-audit.py"
print -P "%F{green}✓ face-ramp audit%f"

# The design system's THIRD mechanical check, and the complement of the one
# above: `DS.Face` is the ramp for a ROUND identity mark, `DS.Mark` the ramp
# for a SQUARE brand mark, which that audit's own header leaves out by name.
# Same failure shape — `BridgeIcon` had drifted to fourteen literals, and two
# were real defects: a token row's leading square CHANGED SIZE depending on
# whether its art had loaded (thumbnail 36, fallback mark 38, same HStack), and
# a bridge's setup header drew at 60 while its connected header drew at 54.
# It also carries the glyph half: an SF Symbol sized with a frozen
# `.font(.system(size:))` does not grow with the label beside it, so at an
# accessibility size the words grow and the icons don't. All of it renders
# perfectly in a build and in a default-size screenshot.
step "Design-ramp audit"
python3 "$ROOT/scripts/design-ramp-audit.py" --self-test >/dev/null \
  || fail "the design-ramp audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/design-ramp-audit.py" >/dev/null \
  || fail "a glyph is frozen or a brand mark is off the DS.Mark ramp — run python3 scripts/design-ramp-audit.py"
print -P "%F{green}✓ design-ramp audit%f"

# The feed's own grammar (prd §586). The five feed rows already agreed on a
# skeleton — mark, title at body20, one supporting line, the time in the same
# corner, one vertical rhythm — and NOTHING enforced it: they were written
# months apart and arrived there independently, which is the shape of every
# drift this repo keeps a ledger entry for. The same check covers the rolling
# figures, because `.numericText()` on proportional digits reflows the line
# mid-animation and that was measured 12 sites unpaired against 8 paired.
step "Feed-row skeleton audit"
python3 "$ROOT/scripts/feed-row-skeleton-audit.py" --self-test >/dev/null \
  || fail "the feed-row audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/feed-row-skeleton-audit.py" >/dev/null \
  || fail "a feed row left the skeleton, or a figure rolls without tabular digits — run python3 scripts/feed-row-skeleton-audit.py"
print -P "%F{green}✓ feed-row skeleton audit%f"

# The VoiceOver and touch-target half of the same system (2026-08-13). The
# design-ramp and design-motion audits already cover Dynamic Type and Reduce
# Motion, and `ContrastStore` covers Increase Contrast — what nothing covered
# was whether a control ANNOUNCES itself and whether it can be HIT. The sweep
# that produced this found seven room heads whose whole face was
# `contentShape` + `onTapGesture` (a pair that carries no trait and no action,
# so VoiceOver never offered them at all — and on four of them the card's lead
# has no row of its own, so that was the only route to it), ten icon buttons
# under the 44pt floor in a repo that had already written that rule down three
# times, and two icon-only buttons with no label. Every one of them renders
# perfectly, builds clean, and works for whoever is testing it.
step "Accessibility audit"
python3 "$ROOT/scripts/accessibility-audit.py" --self-test >/dev/null \
  || fail "the accessibility audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/accessibility-audit.py" >/dev/null \
  || fail "a control is unlabelled, untraited or under the 44pt floor — run python3 scripts/accessibility-audit.py"
print -P "%F{green}✓ accessibility audit%f"

# A localization sweep (2026-08-04) found 194 previously-translated strings
# had regressed into bare Swift literals — unreachable, rendering English in
# every language — plus missing InfoPlist/AppShortcuts catalogs and 44
# hand-composed English-only plurals. All three render perfectly in a build
# or a screen sweep. See scripts/localization-audit.py.
step "Localization audit"
python3 "$ROOT/scripts/localization-audit.py" --self-test >/dev/null \
  || fail "the localization audit's own self-test failed — the check is broken, not the code"
python3 "$ROOT/scripts/localization-audit.py" >/dev/null \
  || fail "a translation is unreachable, a catalog is missing, or a plural is hand-composed — see the output above"
print -P "%F{green}✓ localization audit%f"

# Pure-logic self-test for the on-device-intelligence pass (prd §282). Static,
# no build, no network — and the ONLY automated check that pass can have: the
# simulator ships no on-device language model, so every model path there runs
# its unavailable branch and a sim sweep exercises none of them. What it covers
# is the deterministic logic around the model, where every failure is a silent
# wrong answer: a vector header off by a byte makes every cosine 0 (which reads
# as "no related things" forever), an accepted status-bar clock puts "9:41
# today" on nearly every screenshot's calendar hand-off, and a permissive
# grounding check turns §218's honesty rail off while still logging that it ran.
# The main-thread profiler's PARSER, not the profiler (which needs a Mac app
# and a GUI, so it reports rather than gates — `perf.sh`'s contract). What is
# guarded here is the one part that can rot silently: a summariser whose regex
# stops matching prints "no hot spots" and reads as a healthy app. That is
# §257's lesson exactly — perf.sh spent three weeks recording a launch climbing
# 293→763ms while its own log predicate dropped the markers the app was
# emitting. Static, pure, sub-second.
step "Main-thread profiler self-test"
"$ROOT/scripts/main-thread-profile.sh" --self-test >/dev/null \
  || fail "the main-thread profiler's summariser failed — run scripts/main-thread-profile.sh --self-test"
print -P "%F{green}✓ main-thread profiler self-test%f"

step "On-device pure-logic self-test"
"$ROOT/scripts/ondevice-selftest.sh" >/dev/null \
  || fail "the on-device logic self-test failed — run scripts/ondevice-selftest.sh"
print -P "%F{green}✓ on-device self-test%f"

# The demo mode's guard rails (prd §217 amendment, 2026-08-07) — every check
# re-catches a bug that already shipped once during this feature's own
# development: `ChipMemory.seedDemo` inside `#if DEBUG` broke the Release
# build outright, invisible to every other check here (they all compile
# DEBUG); and two sessions independently re-fixed the same "eight seats
# furnish nothing" bug, which without `Thing.sourceRef`'s missing unique
# constraint would have silently landed duplicate rows. `--self-test` first,
# same reason as every sibling: a check that can't fail proves nothing.
step "Demo mode guard rails"
python3 "$ROOT/scripts/demo-selftest.py" --self-test >/dev/null \
  || fail "the demo guard's own self-test failed — run scripts/demo-selftest.py --self-test --verbose"
python3 "$ROOT/scripts/demo-selftest.py" >/dev/null \
  || fail "the demo guard found a real violation — run scripts/demo-selftest.py --verbose"
print -P "%F{green}✓ demo guard rails%f"

# ── 1. Build ────────────────────────────────────────────────────────
step "Building Casberi (derivedData: $DD — started at the top, waiting)"
# Launched beside the static head; see the note where `$BUILDPID` is set. The
# log is kept and printed only on failure, because `-quiet` still emits enough
# on a green build to bury the harness output this pass was reading.
if ! wait "$BUILDPID"; then
  tail -40 "$BUILDLOG"
  fail "build failed (full log: $BUILDLOG)"
fi
print -P "%F{green}✓ build%f"

# ── 1a. The unit-test target ────────────────────────────────────────
# `CasberiTests` has existed the whole time — a real `bundle.unit-test` target
# in the pbxproj, wired into the shared scheme's TestAction, holding eleven
# swift-testing cases over `GenParser` — and NOTHING HAS EVER RUN IT. This
# pass built the app scheme and stopped, so the tests could have rotted
# against any `GenParser` change with no signal anywhere. (CLAUDE.md said "no
# test target" until 2026-08-19, which is how it stayed invisible: the doc
# described the absence and the target was right there.)
#
# It runs AFTER the app build on purpose — the build gate above is the faster,
# broader failure, and a compile error should read as "the app is broken", not
# "the tests are broken". `-only-testing` keeps it to this target so an added
# UI-test bundle can never quietly turn a 40-second step into a 20-minute one.
#
# This is also the one door in the pass that can reach `@testable import` —
# the whole SwiftData half of the tree (`Thing`, every `…Source.swift`) is
# invisible to the `swiftc` harnesses by construction, because they compile
# Foundation-only files against stubs. Anything needing a real `ModelContext`
# belongs here.
step "Unit tests (CasberiTests)"
"$ROOT/scripts/xcb.sh" test -project "$ROOT/Casberi/Casberi.xcodeproj" -scheme Casberi \
  -destination "id=$DEVICE_ID" \
  -derivedDataPath "$DD" -only-testing:CasberiTests -quiet \
  || fail "unit tests failed — run the same xcodebuild test line for the output"
print -P "%F{green}✓ unit tests%f"

# ── 1b. Mac parity (Catalyst COMPILE only) ──────────────────────────
# The one platform gap this pass had: everything above builds and runs for
# iOS alone, so a mobile change that breaks Mac Catalyst sailed through green
# and was caught only by `verify-mac.sh` — a nightly LaunchAgent that drives a
# real GUI app, so a closed lid means the night is SKIPPED, not queued — or by
# a failing archive at ship time. Twenty-two files carry a
# `#if targetEnvironment(macCatalyst)` branch that no iOS build ever compiles,
# and the ReownAppKit `platformFilter = ios` in the pbxproj (measured
# 2026-08-01: without it Catalyst fails on `'NSColor' is not a member type of
# class 'ReownAppKit.AppKit'`) is one careless project edit from gone, with
# nothing else asserting it.
#
# COMPILE ONLY, and that ceiling is the point — this proves the Mac still
# BUILDS, never that it still WORKS. Running it is `verify-mac.sh`'s job and
# none of its plumbing transfers (see its header: `open -n` not `simctl`,
# `open --stderr` not `log stream`, the app screenshotting itself). This is the
# cheap half that belongs on every pass; that is the expensive half that
# belongs on a nightly.
#
# Its OWN derivedData, never `$DD`: a shared dir would make the iOS build and
# this one evict each other's module cache, so each pass would pay a cold
# build. Warm and separate, this is incremental (measured 2026-08-12: 101s
# from an EMPTY dir, all SPM dependencies included — that is the worst case,
# not the per-run cost). `SKIP_CATALYST=1` skips it, the LAUNCH_CYCLES=0
# escape hatch for a run that is only chasing an iOS-side answer.
# SKIPPED WHEN THE PARALLEL MAC LEG IS RUNNING (PERF, 2026-09-05), and that is
# a subtraction of duplicated work rather than of coverage. This gate landed
# 2026-08-12, when the Mac was verified only by a closed-lid nightly; the
# 2026-08-21 rule then made `verify.sh` LAUNCH `verify-mac.sh` and GATE on it,
# and that pass builds the very same Mac Catalyst target — and then runs it.
# So whenever `$MACPID` is live this step re-compiles Catalyst a second time,
# in a second derivedData dir, to prove something a stricter check downstream
# already proves: a Catalyst compile error fails the Mac leg, which fails this
# pass. Measured 2026-08-12: 72s warm, 101s cold, every run.
#
# It is KEPT — unconditionally — for every path where no Mac leg will answer:
# `--build-only` (which never launches one and for which this IS the Mac half
# of the compile gate), `SKIP_MAC=1`, and the case where another verify-mac.sh
# was already running so ours was not launched. `$MACPID` is empty in all
# three, which is why the condition is that variable and not a new flag: the
# one thing that must never happen is a pass that certifies neither.
#
# WHAT IT COSTS, said rather than left to be discovered: a Catalyst compile
# error is now reported at the END of the pass (where the Mac leg is waited on)
# instead of before the simulator work. The Mac leg compiles it just as early —
# only the WAIT is late — so nothing is missed, but a Mac-only break costs a
# full iOS pass to hear about. `SKIP_MAC=1` restores the early gate for a
# session that is deliberately chasing Catalyst.
if [[ -z "${SKIP_CATALYST:-}" && -n "$MACPID" ]]; then
  # The Catalyst build this pass actually performs is the parallel Mac leg's,
  # and it writes `CasberiMacDD` — NOT `CasberiCatalystDD`, which step 1b
  # owned and which nothing has written since this deferral landed. The
  # localization coverage gate below reads a Catalyst stringsdata dir, so
  # leaving that default in place fed it a DerivedData frozen at whatever
  # commit last ran step 1b: every string deleted since then reported as
  # "in source but NOT in the catalog" (five phantoms on 2026-09-21, all of
  # them §870/§871 deletions), and a genuinely missing Mac-only translation
  # would have passed unseen. Name the dir the build wrote.
  CATDD="$HOME/Library/Developer/CasberiMacDD"
  print -P "%F{green}✓ mac parity (deferred to the parallel Mac verify, which builds and RUNS Catalyst)%f"
elif [[ -z "${SKIP_CATALYST:-}" ]]; then
  CATDD="$HOME/Library/Developer/CasberiCatalystDD"
  step "Mac parity (Catalyst compile, derivedData: $CATDD)"
  CATLOG="$(mktemp -t casberi-catalyst)"
  # NOT `xcodebuild … | grep error:` the way verify-mac.sh spells it. That
  # script runs under `set -uo pipefail` and this one under `set -euo
  # pipefail`, so here a SUCCESSFUL build is what kills the run: grep finds no
  # `error:`, exits 1, and pipefail hands that to `set -e`. Gate on
  # xcodebuild's own exit, then print the errors out of the log — which also
  # keeps the verify-mac.sh 2026-08-01 lesson (an incremental dir keeps
  # yesterday's bundle, so an exit code is the only honest gate; a bundle
  # existing proves nothing).
  if ! "$ROOT/scripts/xcb.sh" -project "$ROOT/Casberi/Casberi.xcodeproj" -scheme Casberi \
       -destination 'platform=macOS,variant=Mac Catalyst' \
       -derivedDataPath "$CATDD" build -quiet >"$CATLOG" 2>&1; then
    grep -E "error:" "$CATLOG" | head -20 || true
    fail "Mac Catalyst build failed (errors above, full log: $CATLOG) — the Mac has drifted; iOS is green"
  fi
  rm -f "$CATLOG"
  print -P "%F{green}✓ mac parity (catalyst compiles)%f"
fi

# Localization COVERAGE (2026-08-13). Distinct from the "Localization audit"
# above, which catches a translation that EXISTS and became UNREACHABLE. This
# one catches the opposite and, until it existed, invisible case: a string that
# never reached the catalog at all, and so ships English in every language.
#
# It is here rather than in the static head because it reads the `.stringsdata`
# the compiler just emitted — the only honest input. A regex over Swift source
# was tried and reported 57 false positives on a clean tree (a literal `%` is
# `%%` in the catalog key, a nested string literal ends the match early,
# `\u{201c}` is not decoded), and a lint that cries wolf gets turned off within
# a week. Sitting BEFORE the `--build-only` exit means that flag still gets it.
#
# BOTH platforms' dirs are passed on purpose: 22 files carry a
# `#if targetEnvironment(macCatalyst)` branch no iOS build ever compiles, so an
# iOS-only run cannot see the Mac-only strings — that is exactly how five MCP
# settings strings stayed untranslated through the 2026-08-13 sweep until a
# Catalyst pass was added. Under `SKIP_CATALYST=1` the Catalyst dir is NOT
# passed: it is not rebuilt, so it is not "simply not there" but STALE, and
# a stale config dir is exactly the false finding below (2026-11-30: the
# nightly stopped compiling Catalyst on 11-28, and its 11-28 stringsdata failed
# every --ios-only run on two strings since rewritten). The audit NAMES what it
# checked, so a narrower run can never read as a complete one.
#
# Why it caught nothing for nine days before it existed: Xcode's IDE syncs a
# String Catalog on build, `xcodebuild` from the CLI does NOT. Every session
# here builds from the CLI, so the catalog only advanced when somebody ran
# `xcstringstool sync` by hand — and on 2026-08-13 it was 767 keys and 248
# commits behind, with every string of nine days' features English-only.
step "Localization coverage"
python3 "$ROOT/scripts/localization-coverage-audit.py" --self-test >/dev/null \
  || fail "the localization coverage audit's own self-test failed — the check is broken, not the code"
# The paths are ONE CONFIGURATION'S dir each, never the `Intermediates.noindex`
# root, and that is a measured fix rather than tidiness: a long-lived
# derivedData accumulates stringsdata from every configuration ever built into
# it, and those are never recompiled again. Pointing this at the root of a real
# `CasberiDD` reported 102 false findings — it held a months-old
# `Release-iphonesimulator` (157 files) and a stray `Debug-maccatalyst` (477)
# beside the fresh `Debug-iphonesimulator`, so strings deleted long ago (e.g.
# `ADD A FEED`, which the design system banned in July 2026) still had live
# stringsdata. Filtering on "the source file still exists" does NOT fix it: 86
# of the 102 came from files that are still in the tree and had simply been
# edited since that configuration was last built. Within a single config dir
# the data is exact, because an incremental build rewrites the stringsdata of
# every file it recompiles.
COVERAGE_DIRS=("$DD/Build/Intermediates.noindex/Casberi.build/Debug-iphonesimulator")
if [[ -z "${SKIP_CATALYST:-}" ]]; then
  COVERAGE_DIRS+=(
    "${CATDD:-$HOME/Library/Developer/CasberiCatalystDD}/Build/Intermediates.noindex/Casberi.build/Debug-maccatalyst")
fi
python3 "$ROOT/scripts/localization-coverage-audit.py" --stringsdata "${COVERAGE_DIRS[@]}" \
  || fail "a string never reached the catalog, or is missing a shipped translation — see the output above"
print -P "%F{green}✓ localization coverage%f"

[[ "${1:-}" == "--build-only" ]] && exit 0

# ── 2. Boot sim + install ──────────────────────────────────────────
step "Booting $DEVICE"
xcrun simctl bootstatus "$DEVICE_ID" -b >/dev/null 2>&1 || xcrun simctl boot "$DEVICE_ID" 2>/dev/null || true
xcrun simctl bootstatus "$DEVICE_ID" -b >/dev/null

APP="$DD/Build/Products/Debug-iphonesimulator/Casberi.app"
[[ -d "$APP" ]] || fail "app bundle not found at $APP"
xcrun simctl install "$DEVICE_ID" "$APP" || fail "install failed"
print -P "%F{green}✓ installed%f"

mkdir -p "$OUT"

# ── 2.5 Cold-launch survival loop ───────────────────────────────────
# The first-frame stack-overflow class (CLAUDE.md: recurred 2026-07-10 /
# 07-13 / 07-15) is INTERMITTENT and worst on the first launch after
# `simctl install` — one green launch proves nothing. Reinstall + cold
# launch LAUNCH_CYCLES times (default 10, the confidence bar from the
# 07-10 fix) and require the first-frame marker (launchTimer, the same
# line perf.sh times) on every cycle. A cycle with no marker fails the
# run: pid dead = the crash class; pid alive = frozen before first frame
# (the 07-15 symptom). LAUNCH_CYCLES=0 skips (e.g. quick doc-only runs).
CYCLES=${LAUNCH_CYCLES:-10}
if (( CYCLES > 0 )); then
  step "Cold-launch survival ($CYCLES cycles)"
  SURV="$OUT/launch-survival.log"
  CRASHDIR="$HOME/Library/Logs/DiagnosticReports"
  IPS_BEFORE=$(find "$CRASHDIR" -maxdepth 1 -name 'Casberi-*.ips' 2>/dev/null | wc -l | tr -d ' ')
  # One stream for the whole loop; cycle i waits for the i-th marker line.
  xcrun simctl spawn "$DEVICE_ID" log stream \
    --predicate 'process == "Casberi" AND eventMessage CONTAINS "launchTimer"' \
    --style compact > "$SURV" 2>/dev/null &
  SURVPID=$!
  sleep 1
  for (( i=1; i<=CYCLES; i++ )); do
    xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
    xcrun simctl install "$DEVICE_ID" "$APP" || { kill $SURVPID 2>/dev/null; fail "reinstall failed (cycle $i)"; }
    PID=$(xcrun simctl launch "$DEVICE_ID" "$BUNDLE" -onboarded YES 2>/dev/null | awk -F': ' '{print $NF}')
    READY=""
    for (( t=0; t<15; t++ )); do
      sleep 1
      # Match the timing line, not log stream's predicate-echo header.
      (( $(grep -Ec 'launchTimer.*[0-9]+ms' "$SURV" 2>/dev/null || true) >= i )) && { READY=1; break; }
    done
    if [[ -z "$READY" ]]; then
      kill $SURVPID 2>/dev/null || true
      if [[ -n "${PID:-}" ]] && kill -0 "$PID" 2>/dev/null; then
        fail "cold-launch cycle $i: no first frame in 15s, pid $PID still alive — frozen at launch"
      else
        fail "cold-launch cycle $i: process died before first frame — the launch-crash class (check $CRASHDIR)"
      fi
    fi
  done
  kill $SURVPID 2>/dev/null || true
  IPS_AFTER=$(find "$CRASHDIR" -maxdepth 1 -name 'Casberi-*.ips' 2>/dev/null | wc -l | tr -d ' ')
  if (( IPS_AFTER > IPS_BEFORE )); then
    fail "cold-launch loop passed but $((IPS_AFTER - IPS_BEFORE)) new Casberi crash report(s) in $CRASHDIR"
  fi
  print -P "%F{green}✓ cold-launch survival ($CYCLES/$CYCLES)%f"
fi

# ── 3. Screen sweep via deeplink hook ───────────────────────────────
sweep() {  # sweep <name> <casberi-url>
  xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
  # -onboarded YES skips first-launch onboarding so the sweep sees the real screens
  xcrun simctl launch "$DEVICE_ID" "$BUNDLE" -onboarded YES -deeplink "$2" >/dev/null || fail "launch failed ($1)"
  sleep 4
  xcrun simctl io "$DEVICE_ID" screenshot "$OUT/$1.png" >/dev/null || fail "screenshot failed ($1)"
  print -P "%F{green}✓ $1%f"
}
step "Screen sweep"
sweep home    "casberi://home"
sweep feed    "casberi://feed"
sweep apps    "casberi://account"
# Settings was swept on the MAC and never here (found by mac-parity-audit.py,
# 2026-08-12) — the screen carrying the privacy copy, the sync toggle and both
# delete verbs had no iOS screenshot in any automated pass.
sweep settings "casberi://settings"

# ── 4. Answer-path probe (headless, logs to console) ────────────────
step "Answer probe"
xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
# Stream the app's log DURING the probe (log show --last is unreliable for
# fresh lines); on-device inference can take ~15s cold, so give it 25.
xcrun simctl spawn "$DEVICE_ID" log stream --predicate 'process == "Casberi" AND eventMessage CONTAINS "answerProbe"' \
  --style compact > "$OUT/answer-probe.log" 2>/dev/null &
LOGPID=$!
xcrun simctl launch "$DEVICE_ID" "$BUNDLE" -onboarded YES -answerProbe "what did I save about work" -probeDelay 2 >/dev/null
for i in {1..25}; do
  sleep 1
  grep -q "answerProbe(" "$OUT/answer-probe.log" 2>/dev/null && break
done
xcrun simctl io "$DEVICE_ID" screenshot "$OUT/answer-probe.png" >/dev/null
kill $LOGPID 2>/dev/null || true
if [[ -s "$OUT/answer-probe.log" ]]; then
  print -P "%F{green}✓ answer probe logged%f"
else
  print -P "%F{yellow}⚠ no probe log lines captured (model may be unavailable on this host) — check $OUT/answer-probe.png%f"
fi

xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true

# ── 6. Demo room-head coverage (headless, HARD FAIL) ─────────────────
# Extends the same "does the demo have parity" question (2026-08-08 ruling)
# to a second surface: `FeedScreen.SourceHead` (prd §349's runway/stripeHead/
# posthogHead/appleWallet/x402/appStoreConnect/cursorHead/
# privacyPoolsHead/metamaskCardHead) — the per-source hero card a room draws
# when you open it directly, read via `-roomInsightProbe <Source>` the same
# way the panel check above reads `-agentOpenProbe`.
#
# UNLIKE the panel check, this is a HARD FAIL, not a warning — and that's a
# considered difference, not an oversight. The agent panel caps at 20 cards
# ranked by affinity, so a kind that CAN compose can still lose one run's
# ranking race; a room head has no such competition; `sourceHead(_:)` is
# gated one-source-at-a-time (`case "Cloudflare": …`, `case "Stripe": …`),
# so exactly one candidate is ever even asked, and a demo corpus that can
# make it compose makes it compose every time. There's no ranking noise
# here to protect against — an absence is a real gap, full stop.
#
# It found SIX real gaps on its first real run (2026-08-10), not a
# hypothetical, and each was a distinct failure shape worth remembering:
#   • Peer/Privacy Pools rows carried "demo:"-prefixed refs, but their room
#     heads match on the REAL bridges' own ref shapes (`peer:…`,
#     `privacypools:dep:…`) — every seeded fill/deposit was silently
#     dropped before it was even counted.
#   • PostHog's demo seeded READINGS (`PostHogState.Metric`) but never a
#     WATCH row (`sourceRef: "posthog:metric:<event>"`) — the head has
#     nothing to iterate without one, and even with one the seeded readings
#     never stamped `fetchedAt`, so they read as permanently "unread".
#   • Apple Wallet's head gates on its own bespoke `connected` UserDefaults
#     flag, distinct from the generic catalog "connected" status every
#     other seat gets — nothing was setting it.
#   • App Store Connect's head gates on a REAL Keychain credential
#     (`ASCAuth.configured`), which a demo must never fake — so the gate
#     widens for `DemoMode.isActive` instead, and `ASCState` is seeded
#     directly.
#   • This probe's OWN card list (`ProbeHooks.swift`) had gone stale —
#     `appleWallet`/`x402`/`appStoreConnect` shipped without a line here,
#     which is the exact registry-drift class this probe's own header
#     warns about and would have reported three false "gaps" forever.
#
# The journal and agent heads (`dayOneHead`…`claudeCodeHead`, prd §398/§457) are
# DELETED (prd §832): those rooms lead with their newest entry or conversation.
#
# `instagramHead` (2026-08-18, prd §395) was the FOURTEENTH; it is deleted with
# its model (prd §821) — no view had drawn it since §751, and the room leads with
# its newest thing.
#
# `railgunHead` (2026-08-11) is the ELEVENTH source head, added by a
# concurrent session mid-way through this list's own life — added here the
# same day, the exact discipline the registry-drift finding above argues
# for: a new `SourceHead` case is a new line here in the SAME commit, not a
# later "oh, we forgot one." `safeHead`, the TWELFTH, landed the same day for
# the identical reason — Safe earning its own source in the same pass that
# gave it a room head.
#
# `xHead` (2026-08-13, prd §375) is the THIRTEENTH and the first over an
# IMPORT rather than a live bridge, which changes what this check is worth
# for it: every head above composes from bridge state or from rows a sync
# lands, while this one composes from an archive's own SPAN — so it is also
# the first whose demo coverage depends on the demo corpus having years in
# it. `DemoSeedAll.xArchive` was seven posts inside one season until the same
# commit; the card would have declined correctly and this check would have
# read that as a gap, which is exactly the conversation worth having in the
# commit that adds it rather than in a nightly three weeks later.
#
# `privacyPoolsHead`, `railgunHead` and `safeHead` left with their heads (prd
# §1738): Safe, Privacy Pools and Railgun are no pick in the Wallet's menu, so
# no box draws a head for them and there is nothing here to cover.
#
# The (name, source) pairs mirror `ProbeHooks.swift`'s `roomInsightProbe`
# hook and `FeedScreen.sourceHead(_:)`'s switch — change one, change all
# three (the same acknowledged fragility that hook's own header already
# carries; there is no clean way to derive a Swift `case` → source-string
# mapping from a shell script without hand-parsing the same switch this
# hook already mirrors by hand).
# FURNISH THE DEMO — its own step since 2026-08-15, and it has to be.
#
# This block used to live inside "Demo panel figure-kind coverage", which was
# RETIRED with the agent panel the same morning (prd §386p). That step owned the
# demo entry, the pour wait AND the `POURED` flag — and FIVE later steps read
# that flag. Deleting it left every one of them dereferencing an unset variable
# under `set -euo pipefail`, so `verify.sh` aborted at the first of them with
# `POURED: parameter not set` and could not complete AT ALL. The ship gate was
# down from that commit until this one, which is the worst possible thing for a
# gate to be, because a pass that cannot finish looks from outside exactly like
# a pass nobody has run.
#
# The lesson is the one §386p's own entry already states about guards moving
# files, one level up: **when a step is deleted, whatever LATER steps take from
# it moves too.** A retired check that was the only producer of shared state is
# not a subtraction of one step, it is a subtraction of every step downstream.
#
# Kept deliberately generic — it furnishes the demo and says whether the pour
# finished, and nothing about any one surface — so the next coverage check to be
# retired takes only itself.
step "Demo pour"
POUR_LOG="$OUT/demo-pour.log"
xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
xcrun simctl spawn "$DEVICE_ID" log stream \
  --predicate 'process == "Casberi" AND eventMessage CONTAINS "demoMode:"' \
  --style compact > "$POUR_LOG" 2>/dev/null &
POURPID=$!
sleep 1
xcrun simctl launch "$DEVICE_ID" "$BUNDLE" -fresh YES -onboarded YES -demoEnter YES >/dev/null 2>&1 || true
POURED=""
for i in {1..25}; do
  sleep 1
  grep -q "demoMode: poured" "$POUR_LOG" 2>/dev/null && { POURED=1; break; }
done
kill $POURPID 2>/dev/null || true
if [[ -z "$POURED" ]]; then
  print -P "%F{yellow}⚠ demo never finished pouring (see $POUR_LOG) — the demo coverage checks below will skip%f"
else
  sleep 2
  print -P "%F{green}✓ demo poured%f"
fi

step "Demo room-head coverage"
ROOMHEAD_LOG="$OUT/demo-roomhead-coverage.log"
if [[ -z "$POURED" ]]; then
  print -P "%F{yellow}⚠ demo never finished pouring (see the Demo pour step above) — skipping room-head coverage%f"
else
  xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
  typeset -A ROOM_HEADS=(
    runway            "Cloudflare"
    stripeHead        "Stripe"
    polarHead         "Polar"
    dodoHead          "Dodo Payments"
    posthogHead       "PostHog"
    metamaskCardHead  "MetaMask Card"
    cardPointersHead  "CardPointers"
    walletbeatHead    "Walletbeat"

    l2beatHead        "ETHBEAT"
  )
  # ONE LAUNCH, not one per room (PERF, 2026-09-05). This asked about ~28 rooms
  # with a terminate + launch + poll each, ~3.4s apiece — a minute and a half of
  # `simctl` and `sleep` around a report that costs milliseconds. `-roomInsightSweep`
  # is the same `roomInsightReport` function in a loop inside one process, so what
  # is ASSERTED is unchanged; only the number of launches is.
  #
  # The assertion stays per-room and stays a HARD FAIL for step 6's own reason.
  # Two things this shape has to get right, both of which a single shared log
  # makes possible to get wrong:
  #   * the sweep is fed in a FIXED order and the verdict for each room is the
  #     `leads with` line that follows ITS OWN `source=` line, so one room's
  #     leader can never be read as another's;
  #   * the wait is on the sweep's own closing line, never on a fixed sleep — a
  #     sweep still running when the log is read reports every unreached room as
  #     a gap, which is the false failure this step must not invent.
  MISSING_HEADS=()
  SWEEP_ORDER=("${(@k)ROOM_HEADS}")
  SWEEP_SPEC=""
  for name in $SWEEP_ORDER; do
    [[ -n "$SWEEP_SPEC" ]] && SWEEP_SPEC="$SWEEP_SPEC|"
    SWEEP_SPEC="$SWEEP_SPEC${ROOM_HEADS[$name]}"
  done
  xcrun simctl spawn "$DEVICE_ID" log stream --predicate 'process == "Casberi" AND eventMessage CONTAINS "roomInsight"' \
    --style compact > "$ROOMHEAD_LOG" 2>/dev/null &
  RHPID=$!
  sleep 1
  xcrun simctl launch "$DEVICE_ID" "$BUNDLE" -onboarded YES -roomInsightSweep "$SWEEP_SPEC" >/dev/null 2>&1 || true
  SWEEP_DONE=""
  for i in {1..90}; do
    sleep 1
    if grep -q "roomInsightSweep: done" "$ROOMHEAD_LOG" 2>/dev/null; then SWEEP_DONE=1; break; fi
  done
  kill $RHPID 2>/dev/null || true
  xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
  if [[ -z "$SWEEP_DONE" ]]; then
    fail "the room-head sweep never finished — see $ROOMHEAD_LOG (a partial log would report every unreached room as a gap)"
  fi
  # Per room, the leader is the `leads with` line following that room's own
  # `source=` line. `awk` walks the log once and prints `<source>\t<leader>`.
  typeset -A SWEEP_LED
  while IFS=$'\t' read -r src led; do SWEEP_LED[$src]="$led"; done < <(
    awk '
      /roomInsight: source=/ {
        line = $0
        sub(/.*roomInsight: source=/, "", line)
        sub(/ things=.*/, "", line)
        cur = line
        next
      }
      /roomInsight: leads with / && cur != "" {
        line = $0
        sub(/.*roomInsight: leads with /, "", line)
        printf "%s\t%s\n", cur, line
        cur = ""
      }
    ' "$ROOMHEAD_LOG"
  )
  for name in $SWEEP_ORDER; do
    src="${ROOM_HEADS[$name]}"
    [[ "${SWEEP_LED[$src]:-}" == "$name" ]] || MISSING_HEADS+=("$name ($src → ${SWEEP_LED[$src]:-no report})")
  done
  if (( ${#MISSING_HEADS[@]} == 0 )); then
    print -P "%F{green}✓ demo room-head coverage (${#ROOM_HEADS[@]}/${#ROOM_HEADS[@]})%f"
  else
    fail "demo room head(s) never compose: ${MISSING_HEADS[*]} — see $ROOMHEAD_LOG"
  fi
fi

# ── 6b. THE DEMO REACHES NOTHING, measured (headless, HARD FAIL) ─────
# The empirical half of `demo-selftest.py`'s check J, and the reason it exists
# is that J is a HAND LIST. J names five per-view reads somebody thought to
# look for; this walks the demo and asks the app what it actually reached.
#
# Both reaches found on 2026-08-12 were found by READING, not by any check —
# `PredictionBrowseSection` fetching both exchanges' order books on a
# `.task(id:)`, and `LinkPreviewCard` scraping a linked page through
# `LPMetadataProvider`. Neither is in any foreground sweep, so `DemoMode`'s
# gate could not see them and no static check knew to look. `NetworkLedger`
# already records every request `IngestSupport`, `AgentAnswer` and `LinkTitle`
# make, and `-receiptsProbe` prints one `receipt|` line per host — so the
# question "did the demo reach anything?" has an answer the app can give
# directly, over whatever the rooms actually do rather than whatever we
# remembered to grep for.
#
# The ledger's own ceiling is stated on its screen and applies here: it does
# not see images loaded into rows, the two WebSocket paths, or the
# WalletConnect SDK's own hosts. So a clean run means "nothing the ledger can
# see", not "nothing at all" — which is still strictly more than a hand list
# of five entry points can promise.
step "Demo reaches nothing"
REACH_LOG="$OUT/demo-reaches-nothing.log"
if [[ -z "$POURED" ]]; then
  print -P "%F{yellow}⚠ demo never finished pouring (see the panel-coverage step above) — skipping the reach check%f"
else
  xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
  # CLEAR THE LEDGER FIRST (2026-08-15). `NetworkLedger` is cumulative and
  # persisted — correct for the screen it serves, fatal for a check that asks
  # "did the demo reach anything?", because without a baseline the answer covers
  # the whole life of the install. On a clean CI container that difference never
  # showed; on a dev machine that had spent an afternoon syncing a real wallet
  # this step failed naming 29 hosts, not one of them touched by the demo.
  # Measured immediately after, on a wiped container: the demo reaches ZERO.
  # A check that reports someone else's traffic as the demo's is worse than no
  # check, so the baseline is now established rather than assumed.
  # WAIT for the clear, never a fixed sleep (2026-09-24). The first launch
  # after a pour builds a heavy feed and had not reached its hooks by 2s, so
  # the forget never ran and a receipt from hours before the pour (measured:
  # api.ensideas.com, stamped 11:30 on a 14:19 pour) was reported as the
  # demo's. That was the "time-windowed ENS flake": a slow launch, not a leak.
  xcrun simctl launch "$DEVICE_ID" "$BUNDLE" -onboarded YES -receiptsForget YES >/dev/null 2>&1 || true
  # The DEVICE-LEVEL domain too (2026-09-28). `simctl spawn defaults write`
  # lands in the simulator's own Preferences dir, not the app container, and
  # the app reads that copy as a fallback the moment the container's key is
  # gone. A peer seeding the Reach screen that way at 10:57 left a five-host
  # fixture (one of them `tracker.example.net`, undeclared on purpose) that
  # the forget above could not touch, and this step reported it as the demo's
  # reach on a shared sim five hours later. The app never writes here, so
  # the delete only ever removes a hand-planted fixture.
  xcrun simctl spawn "$DEVICE_ID" defaults delete "$BUNDLE" network.receipts.v1 >/dev/null 2>&1 || true
  # Wait for the key to leave the plist the next launch reads — the removal
  # LANDING, not the hook running. It rides DefaultsWrite's queue and then
  # cfprefsd, and a terminate 1s after the hook's log line still lost it.
  # (A log-stream wait was tried first and was vacuous: `log stream` prints
  # its own predicate as a header, so grepping the file for the message
  # matched before the app had launched.)
  PREFS="$(xcrun simctl get_app_container "$DEVICE_ID" "$BUNDLE" data 2>/dev/null)/Library/Preferences/$BUNDLE.plist"
  for _ in {1..40}; do
    python3 -c "import plistlib,sys; sys.exit('network.receipts.v1' in plistlib.load(open(sys.argv[1],'rb')))" "$PREFS" 2>/dev/null && break
    sleep 0.5
  done
  if ! python3 -c "import plistlib,sys; sys.exit('network.receipts.v1' in plistlib.load(open(sys.argv[1],'rb')))" "$PREFS" 2>/dev/null; then
    print -P "%F{red}✗ the receipts ledger is still on disk 20s after its clear — the reach check would read a stale ledger%f"
    exit 1
  fi
  xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
  # Walk the rooms most likely to reach: the Markets room (its stock quotes
  # and company packs read on open; before it, the prediction books,
  # whose per-view fetch started this, left the catalog on 2026-09-06 — prd
  # §638 — and the drops room went with the OpenSea seat the same day, under
  # that ruling's second amendment; a retired seat earns no room to walk), and
  # a thing sheet (the page scrape). Each is a separate launch, because the
  # reach we are hunting is one a ROOM makes when it opens.
  for room in Markets; do
    xcrun simctl launch "$DEVICE_ID" "$BUNDLE" -onboarded YES \
      -deeplink "casberi://feed/source/$room" >/dev/null 2>&1 || true
    sleep 4
    xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
  done
  xcrun simctl spawn "$DEVICE_ID" log stream --predicate 'process == "Casberi" AND eventMessage CONTAINS "receipt|"' \
    --style compact > "$REACH_LOG" 2>/dev/null &
  RPID=$!
  sleep 1
  xcrun simctl launch "$DEVICE_ID" "$BUNDLE" -onboarded YES -receiptsProbe YES >/dev/null 2>&1 || true
  sleep 6
  # A plain `kill` (SIGTERM) only SIGNALS the background `log stream` — it
  # does not wait for it to die, and a killed process's buffered writes are
  # not guaranteed to be flushed to $REACH_LOG yet. Reading the file
  # immediately after raced that flush: two consecutive runs counted a real
  # match (REACHED != 0) that had vanished by the time the file was read
  # back a moment later by hand, and — under this script's own
  # set -e -o pipefail — the second grep (`-o`) finding nothing on the
  # now-drained file exits 1, which kills the WHOLE script right there,
  # before `fail` ever runs. A pure timing artifact looked like a silent
  # crash with no error message.
  #
  # The fix is NOT `wait $RPID` — tried first, and it hung the entire run
  # (measured: killed by the harness's own timeout, exit 143). `simctl spawn
  # … log stream`'s local process apparently does not exit on SIGTERM alone,
  # so an unbounded wait for it never returns. `kill -9` is unblockable and
  # a bounded sleep afterward is enough for the OS to deliver whatever was
  # already buffered — bounded beats correct-but-hangs here.
  kill -9 $RPID 2>/dev/null || true
  sleep 1
  xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
  # This capture has now produced FOUR different malformed shapes across
  # four separate runs, and every single one was this SCRIPT dying, never a
  # real reach: an empty extraction (pipefail killing the script before
  # `fail` ever ran), a literal two-line "0\n0" (failed the exact
  # string-equality test), an empty string ($REACH_LOG apparently never got
  # created/written that run, so grep found no file and `| head -1`'s own
  # success swallowed the `|| echo 0` fallback), and — the one that finally
  # explains all of it — this exact rewrite's own `REACHED=$(grep -c … )`
  # with NO fallback at all: `grep -c` matching zero times exits 1 like any
  # other grep, and under this script's own `set -e`, a bare command
  # substitution assignment inheriting a non-zero exit status kills the
  # WHOLE SCRIPT right there — before the validation regex below ever runs.
  # The common case (no reach at all) is the one that was crashing every
  # time. `|| echo 0` on the substitution itself is not optional here.
  REACHED=$(grep -c "receipt| " "$REACH_LOG" 2>/dev/null | head -1 || true)
  [[ "$REACHED" =~ ^[0-9]+$ ]] || REACHED=0
  if [[ "$REACHED" == "0" ]]; then
    print -P "%F{green}✓ demo reaches nothing (4 rooms walked, ledger empty)%f"
  else
    print -P "%F{red}hosts the demo reached:%f"
    # `|| true`: never let this listing itself be the reason `fail` below is
    # skipped — the exact failure mode this comment's incident describes.
    grep -o "receipt| .*" "$REACH_LOG" | sort -u | head -10 || true
    fail "the demo reached $REACHED host(s) — see $REACH_LOG"
  fi
fi

# ── 6c. Demo floor coverage (headless, HARD FAIL) ────────────────────
# The quietest demo failure: state that sits UNDER a control's minimum. A
# control gated on a count does not fail when the demo is short — it simply
# does not draw, and every other check passes. Four were found by eye this
# week, each needing a screenshot to notice.
#
# CURATED, not all 82 `.count >= N` gates in the tree — most are formatting
# (`parts.count > 1` choosing a separator) where being under is correct. The
# registry lives in `-floorProbe` and marks each entry required or optional,
# so "the demo need not satisfy this one" is written down rather than implied.
#
# HARD FAIL since 2026-08-17, on the trigger the warn note named. It was
# warn-only because `wallet.addresses` was genuinely under its floor (1
# watched, 3 seeded — the face rail could not draw), which is a bug rather
# than a tuning problem, and the note said the flip belonged with the fix.
# `seedBridgeState` now adds every entry in `demoWallets` rather than gating
# on an empty store, so the count is 3 against a floor of 2 and the last
# reason to warn is gone.
#
# It is a fail rather than a warn for the room-head step's reason exactly:
# there is no ranking here to lose. A floor is a fixed number compared to a
# count, so a demo that clears it clears it every run — an UNDER is a real
# gap, not noise.
step "Demo floor coverage"
FLOOR_LOG="$OUT/demo-floor-coverage.log"
if [[ -z "$POURED" ]]; then
  print -P "%F{yellow}⚠ demo never finished pouring — skipping floor coverage%f"
else
  xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
  xcrun simctl spawn "$DEVICE_ID" log stream --predicate 'process == "Casberi" AND eventMessage CONTAINS "floor|"' \
    --style compact > "$FLOOR_LOG" 2>/dev/null &
  FPID=$!
  sleep 1
  xcrun simctl launch "$DEVICE_ID" "$BUNDLE" -onboarded YES -floorProbe YES >/dev/null 2>&1 || true
  for i in {1..12}; do
    sleep 1
    grep -q "controls checked" "$FLOOR_LOG" 2>/dev/null && break
  done
  sleep 2
  kill $FPID 2>/dev/null || true
  xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
  # See the reach check above for the full story: `grep -c` PRINTS "0" and
  # EXITS 1 on zero matches, so `|| echo 0` appends a SECOND "0" and the
  # value becomes the literal two-line "0\n0" — which fails the `== "0"`
  # test below and sends a perfectly healthy run into the warn branch, where
  # the follow-up `grep -o` finds nothing, exits 1, and kills the whole
  # script under `set -e`. `head -1` drops the duplicate, and the regex
  # normalises anything else (empty, missing file) to a real 0.
  UNDER=$(grep -c ") UNDER " "$FLOOR_LOG" 2>/dev/null | head -1 || true)
  [[ "$UNDER" =~ ^[0-9]+$ ]] || UNDER=0
  if [[ "$UNDER" == "0" ]]; then
    print -P "%F{green}✓ demo floor coverage (every required control clears its floor)%f"
  else
    # `|| true` on the LISTING only: the run is about to fail on the count, and
    # a grep that finds nothing must not pre-empt that with its own exit code
    # and a less useful message.
    grep -o "floor| .*UNDER.*" "$FLOOR_LOG" | sort -u || true
    fail "$UNDER required control(s) under their demo floor (listed above) — a control gated on a count does not fail when the demo is short, it silently does not draw"
  fi
fi

# ── 7. Demo sheet-anatomy coverage (headless, HARD FAIL) ─────────────
# The THIRD surface of the same 2026-08-08 parity ruling, and the one that
# covers the sheets rather than the rooms.
#
# Seven anatomies decide what a thing sheet IS, each by a DATA test over the
# record: `SocialSheet` (post/person/save/transcript), `NoteSheet`
# (entry/note), `AgentSheet` (conversation/grant), `PurchaseStage`
# (receipt/watch), `WorkStage` (by FACE — words/code/money/stars),
# `MoneyReceipt`, and §365's structured `facts` behind the Life sheets. A
# shape no demo row can reach is a feature a first-time opener cannot see,
# and NOTHING else in the tree notices: the rows are all present, every
# static check passes, the room renders — the sheet just quietly takes a
# weaker branch.
#
# HARD FAIL for the room-head step's reason: a sheet's anatomy is a pure
# function of one record, decided the moment it opens. No ranking, no
# competition, no noise to protect against — an absence is a real gap.
#
# It found FIVE on its first real run (2026-08-12), each a different cause:
#   • `social.person` was 0 — the anatomy built to say a follower is a PERSON
#     and not a link to one needs `socialContext == "follow"`, and no demo
#     row set it.
#   • `note.note` was 0 — the vault's rows wore `demo:obsidian:N` refs while
#     `NoteSheetSource.isNamed` asks `ObsidianLink.relativePath` for an
#     `obsidian:` one, so every vault note degraded to `.entry`.
#   • `work.code`/`work.stars` were 0 — Sentry's rows carried no tag and
#     `WorkStage.outcome` is keyed on (source, TAG), while App Store
#     Connect's `demo:asc:N` refs could not satisfy `ascOutcome`, which
#     parses the outcome out of the ref itself.
#   • `work.money` was 0 in the WORST way: the demo landed Stripe as
#     `.transaction` where the bridge lands `.link`, so every row drew a
#     MONEY RECEIPT (an anatomy §369 built for the nine wallet sources, never
#     for Stripe) and `workReading` stood down because a receipt existed.
#     The demo showed the wrong anatomy and suppressed the right one, both
#     rendering perfectly. Parity runs in BOTH directions.
#
# Three of those five are the same underlying class — a gate that keys on a
# REF SHAPE cannot be satisfied by a row that merely looks right — which is
# the fourth, fifth and sixth time it has bitten (Peer, Privacy Pools and the
# Obsidian vault were the others).
step "Demo sheet-anatomy coverage"
SHEET_LOG="$OUT/demo-sheet-coverage.log"
if [[ -z "$POURED" ]]; then
  print -P "%F{yellow}⚠ demo never finished pouring (see the panel-coverage step above) — skipping sheet-anatomy coverage%f"
else
  # Every shape the app can draw. Hand-maintained against the five `Shape`
  # enums, `WorkStage.Face` and `MoneyReceipt` — the same contract the
  # room-head map above keeps, and the same rule: add a shape, add a row.
  # `agent.grant` is NOT here (2026-09-08). §638 retired the 1Claw seat and
  # kept the grant sheet only for rows connected before that build — check D
  # forbids the demo claiming a seat the catalog no longer offers, so no demo
  # can reach it by ruling. It stayed in this list for two days and the pass
  # was green anyway: the sim's store still held 1Claw rows poured before the
  # retirement, and `pourIfNeeded` never removes a row. A fresh store is what
  # found it. The shape itself is alive for its shipped rows (prd §638).
  # `purchase.watch` left with Deals and Shopify (prd §1051): no seat lands a
  # product row any more, so the demo cannot reach it by ruling. The archetype
  # stays for rows already stored until the dead-view cleanup removes it.
  # `note.passage` left with Kindle and Readwise (8f52392d8, 2026-12-05):
  # `NoteSheet.Shape` has no passage case, so nothing can draw it.
  EXPECTED_SHAPES=(
    social.post social.person social.save social.transcript
    note.entry note.note
    agent.conversation
    purchase.receipt
    work.words work.code work.money work.stars
    money.receipt life.facts
  )
  xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
  xcrun simctl spawn "$DEVICE_ID" log stream --predicate 'process == "Casberi" AND eventMessage CONTAINS "sheetShape"' \
    --style compact > "$SHEET_LOG" 2>/dev/null &
  SHPID=$!
  sleep 1
  xcrun simctl launch "$DEVICE_ID" "$BUNDLE" -onboarded YES -sheetShapeProbe YES >/dev/null 2>&1 || true
  for i in {1..15}; do
    sleep 1
    grep -q "sheetShape| corpus=" "$SHEET_LOG" 2>/dev/null && break
  done
  sleep 2
  kill $SHPID 2>/dev/null || true
  xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
  MISSING_SHAPES=()
  for shape in "${EXPECTED_SHAPES[@]}"; do
    # `= 0` can't appear (the probe only emits shapes it counted), so the
    # test is presence of the line at all.
    grep -q "sheetShape| $shape = " "$SHEET_LOG" 2>/dev/null || MISSING_SHAPES+=("$shape")
  done
  if (( ${#MISSING_SHAPES[@]} == 0 )); then
    print -P "%F{green}✓ demo sheet-anatomy coverage (${#EXPECTED_SHAPES[@]}/${#EXPECTED_SHAPES[@]})%f"
  else
    fail "demo sheet anatomies unreachable: ${MISSING_SHAPES[*]} — see $SHEET_LOG"
  fi
fi

# ── 8. Demo All-room coverage (headless, WARN until calibrated) ──────
# The FOURTH surface of the 2026-08-08 parity ruling, and the one that covers
# the room the demo actually OPENS ON.
#
# Every demo step above reaches a SOURCE room — the room-head step names ten
# of them, the sheet step opens records, and `demo-selftest.py`'s check F
# exempts `Shape.all` outright (`SHAPE_NO_SOURCE = {"all"}`). So the first
# screen a first-time opener sees was the one surface with no parity check at
# all, and it is not a thin one: All is the ONLY room that runs
# `bundledSections`, which means the cover card (§389c), folding into strips
# and bundles (§377), the image-only and wide-art treatments, the coarse tail
# and its subjects (§379) and the away split (§389) live nowhere else in the
# app. A demo that cannot produce a strip, or a bundle, or a cover, opens on a
# flat list of singles and looks a generation behind the app — with every
# other check in this file green, because every other check is looking at a
# different room.
#
# The census is emitted BY THE RENDER (`FeedScreen.logAllFeedCensus`), not
# re-derived in `ProbeHooks` — `MainSurface.categoryFold|`'s 2026-08-11
# reasoning, and the answer to `-roomInsightProbe`'s own admitted weakness
# ("the ORDER lives in `FeedScreen.shapedSections` — this mirrors it"). A
# mirror can only ever prove its own copy of the rule; this reports the values
# the room is about to draw with.
#
# CALIBRATED 2026-08-17, and a HARD FAIL from that point. The first run over
# the poured demo read `single=378 strip=0 bundle=2 imageOnly=0` — the opening
# screen was 99.5% plain rows, and two of its own treatments could not draw at
# all. Both causes were wiring, not content: no demo screenshot ever set
# `ocrAt`, so none could satisfy `isWordless`; and every cast, post and article
# sat on its own day, while `FeedFold` needs three of one source on one day, so
# the corpus was too EVENLY SPREAD to fold. Now `strip=3 bundle=3 imageOnly=2`.
#
# `coarse` is deliberately NOT required — the one honest absence here.
# `coarsenIfSparse` fires only when the older-than-7-days tail averages under
# 1.5 DRAWN rows per day, and the demo measures `tailDays=55 tailDrawn=218`,
# i.e. 3.96. Reaching the gate means cutting the tail's drawn rows by 62% or
# roughly tripling the corpus's date span — and that is padding a demo to
# satisfy a check, which `demo-parity-audit.py`'s own header forbids. The
# feature is a REMEDY for a sparse tail (it exists to prevent a ladder of
# one-row day cards); the demo's tail is dense, so it correctly does not fire.
# If the demo's history is ever thinned for its own reasons, move `coarse` into
# REQUIRED in the same change.
#
# **`cover` LEFT REQUIRED ON 2026-09-04, and it is a RULING that moved it, not
# a gap.** §591b — reported from a device — found the All feed opening on a
# live-stream hero, a day header AND `FeedLedeCard` stacked, and gated the
# cover on `heroShown`: one cover per feed. Its own commit message records that
# "the demo corpus reproduces every time", which is the whole of why this
# entry moves: the demo always earns a hero on All, so with that ruling in
# force the cover can NEVER draw here. Reaching the gate would mean stripping
# the demo's live stream to satisfy a check — padding a demo in reverse, which
# `demo-parity-audit.py`'s own header forbids just as firmly.
#
# **STATED CEILING, because this is a real subtraction in ship coverage.** The
# cover's own drawing is now proven by nothing in this pass. It is still
# CENSUSED — `cover=` prints every run — so the number is visible and a future
# reader can see it sitting at zero rather than wonder whether it was checked.
# If the cover ever stops being mutually exclusive with the hero, move it back
# into REQUIRED in the same change.
#
# It was red from §591b landing (09:34) until this ran, across builds 513–516,
# because none of those shipped a full pass — the standing lesson being that a
# gate is only as good as the ship that runs it.
step "Demo All-room coverage"
ALLFEED_LOG="$OUT/demo-allfeed-coverage.log"
if [[ -z "$POURED" ]]; then
  print -P "%F{yellow}⚠ demo never finished pouring (see the Demo pour step above) — skipping All-room coverage%f"
else
  # Each entry is one feature of the All room that exists in NO other room.
  # `appHeads` is the load-bearing one since prd §1103 deleted the folds
  # (`strip`/`bundle`): without it the opening screen is a flat list.
  ALLFEED_REQUIRED=(appHeads imageOnly)
  xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
  xcrun simctl spawn "$DEVICE_ID" log stream --predicate 'process == "Casberi" AND eventMessage CONTAINS "allFeed|"' \
    --style compact > "$ALLFEED_LOG" 2>/dev/null &
  AFPID=$!
  sleep 1
  xcrun simctl launch "$DEVICE_ID" "$BUNDLE" -onboarded YES -allFeedProbe YES >/dev/null 2>&1 || true
  for i in {1..15}; do
    sleep 1
    grep -q "allFeed| census complete" "$ALLFEED_LOG" 2>/dev/null && break
  done
  sleep 2
  kill $AFPID 2>/dev/null || true
  xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
  if ! grep -q "allFeed| census complete" "$ALLFEED_LOG" 2>/dev/null; then
    # A census that never ran and a room that drew nothing look identical from
    # outside — the terminator is the only thing separating them, which is why
    # the probe emits one.
    print -P "%F{yellow}⚠ the All-room census never ran (see $ALLFEED_LOG) — the demo may not have landed on All%f"
  else
    print -P "%F{cyan}All-room census:%f"
    grep -o "allFeed| .*" "$ALLFEED_LOG" | sort -u || true
    ALLFEED_MISSING=()
    for feature in "${ALLFEED_REQUIRED[@]}"; do
      # A feature is MISSING only if it was zero in EVERY census this launch
      # emitted — not if it was zero in one of them. Measured 2026-08-17: the
      # All room composes more than once per launch (the debounced snapshot
      # lands after the first body pass), so an early partial census reports
      # zeros for a room that fills in a moment later. Testing for `=0`
      # anywhere would make that partial pass a permanent false gap, which is
      # the lint-that-cries-wolf failure arriving through the back door of a
      # check written to prevent it. So the test is POSITIVE: did this feature
      # ever draw?
      #
      # Anchored on the LEADING SPACE, not a `\b` word boundary: BSD grep's
      # ERE does not carry `\b`, so the portable spelling is the one that
      # cannot silently match nothing here and everything on a Linux runner.
      # The space also keeps `strip=` from matching inside `stripTiles=`.
      grep -qE " ${feature}=[1-9]" "$ALLFEED_LOG" 2>/dev/null || ALLFEED_MISSING+=("$feature")
    done
    if (( ${#ALLFEED_MISSING[@]} == 0 )); then
      print -P "%F{green}✓ demo All-room coverage (${#ALLFEED_REQUIRED[@]}/${#ALLFEED_REQUIRED[@]})%f"
    else
      fail "All-room features the demo cannot draw: ${ALLFEED_MISSING[*]} — see $ALLFEED_LOG"
    fi
  fi
fi

# ── 9. Demo CENSUS — every other surface, one launch (HARD FAIL) ────────
# The FIFTH surface family of the 2026-08-08 parity ruling, and the one that
# closes the list. Asked directly ("make sure every part of the demo reflects
# what the app really looks like when populated", 2026-09-05), the honest
# answer was that steps 6–8 cover four surface families — room heads, sheet
# anatomies, floors and the All room — and the app draws a great deal more
# than that over a populated corpus: every ask kind the composer offers,
# search, the widgets, the notify plan, related/links/facts, the wallet's own
# cards under the crown, the social rosters and their inbound half, the verbs
# a sheet offers, and every ROOM the demo furnishes that the head map above
# never named (~28 named; the demo seeds ~68).
#
# Each of those has had a `-…Probe` hook for weeks and NONE ran over the demo,
# because each is a terminate + launch + poll and nobody strung thirty of them
# together. `Shell/DemoCensus.swift` calls the same composers in ONE process
# and prints one line per surface:
#
#     demoCensus| <surface> | required|ranked | ok|empty|skipped | <detail>
#
# `required` + `empty` FAILS (a pure function of the corpus — no ranking, no
# model, no network — so a gap draws empty every run); `ranked` + `empty`
# WARNS (the surface competes for a slot or reads the on-device model);
# `skipped` is printed and never counted either way (the host cannot meet a
# precondition — the simulator ships no on-device model). The closing line
# carries the row count and this step refuses a log whose rows do not match
# it, so a surface that crashed the census mid-way cannot pass by silence.
step "Demo census"
CENSUS_LOG="$OUT/demo-census.log"
if [[ -z "$POURED" ]]; then
  print -P "%F{yellow}⚠ demo never finished pouring (see the Demo pour step above) — skipping the census%f"
else
  xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
  xcrun simctl spawn "$DEVICE_ID" log stream --predicate 'process == "Casberi" AND eventMessage CONTAINS "demoCensus"' \
    --style compact > "$CENSUS_LOG" 2>/dev/null &
  CSPID=$!
  sleep 1
  xcrun simctl launch "$DEVICE_ID" "$BUNDLE" -onboarded YES -demoCensus YES >/dev/null 2>&1 || true
  CENSUS_DONE=""
  for i in {1..180}; do
    sleep 1
    grep -q "demoCensus: done" "$CENSUS_LOG" 2>/dev/null && { CENSUS_DONE=1; break; }
  done
  sleep 1
  kill $CSPID 2>/dev/null || true
  xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
  if [[ -z "$CENSUS_DONE" ]]; then
    fail "the demo census never finished — see $CENSUS_LOG (a partial census would pass by silence, so it fails instead)"
  fi
  CENSUS_ROWS=$(grep -c "demoCensus| " "$CENSUS_LOG" || true)
  CENSUS_SAID=$(grep -o "demoCensus: done ([0-9]* surfaces" "$CENSUS_LOG" | grep -o "[0-9]*" | head -1)
  if [[ "$CENSUS_ROWS" != "$CENSUS_SAID" ]]; then
    fail "the census printed $CENSUS_ROWS rows but said $CENSUS_SAID surfaces — see $CENSUS_LOG"
  fi
  print -P "%F{cyan}Demo census ($CENSUS_ROWS surfaces):%f"
  grep -o "demoCensus: begin.*" "$CENSUS_LOG" | head -1 || true
  # A PLAIN room that leads with rows is a gap only if the app defines an
  # insight for that source — the sources named in `FeedInsight.swift`'s own
  # switches (`case "Steam":`) and the head map `roomInsightReport` carries
  # (`source == "Stripe"`). A source named in neither leads with rows in the
  # real app too, so the demo is faithful and the row is INFO, not a failure.
  # Derived from the two files each run, never a hand list.
  INSIGHT_NAMED=$(python3 - "$ROOT" <<'PY'
import re, sys, pathlib
root = pathlib.Path(sys.argv[1]) / "Casberi/Casberi"
names = set()
fi = (root / "Model/FeedInsight.swift").read_text()
names |= set(re.findall(r'case\s+((?:"[^"]+"\s*,\s*)*"[^"]+")\s*:', fi) and
             [n for grp in re.findall(r'case\s+((?:"[^"]+"\s*,\s*)*"[^"]+")\s*:', fi)
              for n in re.findall(r'"([^"]+)"', grp)])
ph = (root / "Shell/ProbeHooks.swift").read_text()
start = ph.find("static func roomInsightReport(")
names |= set(re.findall(r'source == "([^"]+)"', ph[start:start + 40000]))
print("\n".join(sorted(names)))
PY
)
  CENSUS_FAIL=()
  CENSUS_WARN=()
  CENSUS_INFO=()
  CENSUS_SKIP=0
  while IFS='|' read -r _ name gate verdict detail; do
    name="${name## }"; name="${name%% }"; gate="${gate// /}"; verdict="${verdict// /}"
    detail="${detail# }"
    case "$verdict" in
      empty)
        if [[ "$name" == room.* ]] && ! print -r -- "$INSIGHT_NAMED" | grep -qxF -- "${name#room.}"; then
          CENSUS_INFO+=("$name — $detail")
          print -P "  %F{blue}· $name%f — $detail (no insight or head names this source; rows-only in the real app too)"
        elif [[ "$gate" == "required" ]]; then
          CENSUS_FAIL+=("$name — $detail")
          print -P "  %F{red}✗ $name%f — $detail"
        else
          CENSUS_WARN+=("$name — $detail")
          print -P "  %F{yellow}⚠ $name%f — $detail"
        fi ;;
      skipped) CENSUS_SKIP=$((CENSUS_SKIP + 1)); print -P "  %F{blue}· $name%f — $detail" ;;
      *) print -P "  %F{green}✓ $name%f — $detail" ;;
    esac
  done < <(grep -o "demoCensus| .*" "$CENSUS_LOG")
  if (( ${#CENSUS_WARN[@]} > 0 )); then
    print -P "%F{yellow}⚠ ${#CENSUS_WARN[@]} ranked surface(s) drew nothing (warn-only — they compete for a slot or read the model)%f"
  fi
  if (( ${#CENSUS_INFO[@]} > 0 )); then
    print -P "%F{blue}· ${#CENSUS_INFO[@]} plain room(s) lead with rows, as the real app would — no insight is defined for them%f"
  fi
  if (( ${#CENSUS_FAIL[@]} == 0 )); then
    print -P "%F{green}✓ demo census ($((CENSUS_ROWS - CENSUS_SKIP)) judged, $CENSUS_SKIP skipped on this host)%f"
  else
    fail "${#CENSUS_FAIL[@]} demo surface(s) draw nothing over the poured demo — see $CENSUS_LOG"
  fi
fi

# ── 9a. Demo room SHOTS — the pixels, for the eye (opt-in, never a gate) ─
# Every step above judges a surface by its composed VALUES; this captures what
# the rooms actually look like, one screenshot per furnished room in both
# themes, into $OUT/demo-shots/ with an index.html. Nothing is asserted about a
# pixel — pixels are the user's ruling, not a gate's — so it is opt-in
# (DEMO_SHOTS=1) because ~70 rooms × 2 themes × ~1.5s is minutes the standing
# pass should not pay on every run. The room list is read from the census log
# (the `room.<source>` rows), so it is the demo's own list, never a hand copy.
#
# `casberi://feed/source/<name>` is opened INTO the running app via
# `simctl openurl` (a launch arg would not reach `onOpenURL`), so it is one
# launch per theme, not one per room.
if [[ "${DEMO_SHOTS:-0}" == "1" && -n "$POURED" ]]; then
  step "Demo room shots"
  SHOTS="$OUT/demo-shots"
  mkdir -p "$SHOTS"
  ROOM_LIST=$(grep -o "demoCensus| room\.[^|]*|" "$CENSUS_LOG" | sed 's/demoCensus| room\.//; s/ *|$//' | sort -u)
  INDEX="$SHOTS/index.html"
  print '<!doctype html><meta charset="utf-8"><title>Demo room shots</title><style>body{font:13px -apple-system;margin:16px}figure{display:inline-block;margin:6px;text-align:center}img{width:220px;border-radius:12px}</style>' > "$INDEX"
  for theme in light dark; do
    xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
    xcrun simctl launch "$DEVICE_ID" "$BUNDLE" -onboarded YES -theme.light $([[ "$theme" == light ]] && echo YES || echo NO) >/dev/null 2>&1 || true
    sleep 3
    print "<h2>$theme</h2>" >> "$INDEX"
    while IFS= read -r room; do
      [[ -z "$room" ]] && continue
      enc=$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1]))' "$room")
      xcrun simctl openurl "$DEVICE_ID" "casberi://feed/source/$enc" >/dev/null 2>&1 || true
      sleep 1.4
      safe=$(print -r -- "$room" | tr -c 'A-Za-z0-9' '_')
      xcrun simctl io "$DEVICE_ID" screenshot "$SHOTS/$theme-$safe.png" >/dev/null 2>&1 || true
      print "<figure><img src=\"$theme-$safe.png\"><figcaption>$room</figcaption></figure>" >> "$INDEX"
    done <<< "$ROOM_LIST"
  done
  xcrun simctl terminate "$DEVICE_ID" "$BUNDLE" 2>/dev/null || true
  print -P "%F{green}✓ demo room shots → $INDEX%f"
fi

# ── Mac verify gate (user rule, 2026-08-21 — launched at the top) ──────────
# The wait is LAST so the whole iOS pass ran alongside it; wall time is now
# max(iOS, Mac), and verify-mac.sh (build + cold launches + probes + perf) is
# usually the long pole. Gated, not reported: a green verify.sh means BOTH
# platforms, running — not just compiling.
if [[ -n "$MACPID" ]]; then
  step "Mac verify (parallel — waiting)"
  if wait "$MACPID"; then
    grep -E "^SUMMARY" "$MACLOG" || true
    print -P "%F{green}✓ verify-mac.sh green ($(grep -m1 -o 'OUTPUT_DIR .*' "$MACLOG" | cut -d' ' -f2-))%f"
  else
    tail -30 "$MACLOG"
    fail "verify-mac.sh failed — full log: $MACLOG"
  fi
elif [[ "${1:-}" != "--build-only" ]]; then
  # Reached when SKIP_MAC=1 or another verify-mac.sh was already running.
  # Said again at the end because the launch-time note scrolled away 15
  # minutes ago, and a closing ✓ with a silent gap is the failure mode this
  # repo's checks exist to prevent.
  print -P "%F{yellow}⚠ this pass did NOT gate on the Mac (skipped or already running elsewhere)%f"
fi

print -P "%F{green}✓ verify complete → $OUT%f"
