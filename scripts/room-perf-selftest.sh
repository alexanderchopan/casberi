#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# room-perf-selftest.sh — the 2026-08-21 perf pass's invariants, as checks.
#
# THE SWIPE BOUNDS THE INCOMING QUERY (`FeedScreen.rowBudget` /
# `MainSurface.swipeRowBudget`), and a source room carries a permanent ceiling.
# Both are correct only while conditions hold that no compiler and no other
# audit can see: the bound is lifted, nothing expensive runs under it, and the
# list never draws its bound as the end of the corpus. (The memoised room head
# this file also guarded went with the reading rooms it summed up.)
#
# A failure is INVISIBLE to everything else: the build is green,
# every static audit is green, the screen renders, and the number — or the
# frame rate — is simply wrong.
#
# Static text checks over the shipped source, plus a mutation pass proving each
# guard can actually fail — a check that cannot fail certifies nothing.
#
# Negative guards read a COMMENT-STRIPPED copy: all three files DOCUMENT these
# rules by naming exactly what they must not do, so a guard grepping raw source
# scores the prose explaining the rule as a violation of it. (The Obsidian /
# Cursor lesson; this is at least the sixth instance in this repo.)

set -euo pipefail
SELF="${0:A}"           # absolute BEFORE the cd, so the mutation pass can re-enter
cd "$(dirname "$SELF")/.."

# The mutation pass NEVER writes to the tracked tree — it copies the four files
# somewhere else, breaks the copy, and re-runs the checks against that. Proving
# a guard means holding a deliberately broken file for a moment, and this repo
# is a PUBLIC remote with a post-commit hook that pushes immediately; a
# concurrent session's `git add -A` landing in that moment publishes the
# mutation under someone else's commit message. Copies remove the window
# entirely rather than narrowing it.
# FeedScreen is split across files; the unmutated pass reads the room
# as ONE text, and the mutation pass copies that text, so both see every half.
if [[ -n "${ROOM_PERF_FEED:-}" ]]; then
  FEED="$ROOM_PERF_FEED"
else
  FEED_DIR="$(mktemp -d -t feedscreen)"
  FEED="$FEED_DIR/FeedScreen.swift"
  cat Casberi/Casberi/Screens/FeedScreen.swift Casberi/Casberi/Screens/FeedScreen+*.swift > "$FEED"
fi
MAIN="${ROOM_PERF_MAIN:-Casberi/Casberi/Shell/MainSurface.swift}"
SIGNAL="${ROOM_PERF_SIGNAL:-Casberi/Casberi/Model/CorpusSignal.swift}"
CLOCK="${ROOM_PERF_CLOCK:-Casberi/Casberi/Shell/SwipeClock.swift}"
ROOT="${ROOM_PERF_ROOT:-Casberi/Casberi/Shell/RootShell.swift}"
CHROME="${ROOM_PERF_CHROME:-Casberi/Casberi/Shell/ShellChrome.swift}"
GATE="${ROOM_PERF_GATE:-Casberi/Casberi/Model/GestureGate.swift}"

fails=0
ok()   { print -r -- "  ✓ $1" }
fail() { print -r -- "  ✗ $1"; fails=$((fails + 1)) }

# A comment-stripped copy of a file: block comments and line comments removed.
#
# `//` must be preceded by whitespace or a line start, which does two jobs at
# once — it leaves `https://` alone (the `:` before it is not whitespace), and it
# keeps the match inside ONE line. The first cut spelled that gap `\s*`, and
# because `\s` matches a newline it happily ran from a code character on one
# line to a `//` several lines below and deleted everything between: thirteen
# checks reported MISSING against source that was sitting right there. A
# stripper that eats code is a guard that fails for reasons unrelated to the
# rule it protects, which is the one failure mode worse than no guard at all.
#
# Written to a FILE rather than passed around as a shell string: `FeedScreen`
# is ~208KB stripped, and a value that size going through a variable and a pipe
# is a way to get an empty match with no error anywhere — which reads exactly
# like the rule being broken. Grepping a file has neither problem.
STRIP_DIR="$(mktemp -d)"
trap 'rm -rf "$STRIP_DIR"' EXIT

strip_comments() {
  local out="$STRIP_DIR/$(basename "$1").stripped"
  perl -0777 -pe 's{/\*.*?\*/}{}gs; s{(^|[ \t])//[^\n]*}{$1}gm' "$1" > "$out"
  print -r -- "$out"
}

check() {  # check <description> <file> <pattern> <expect: yes|no>
  local desc="$1" file="$2" pattern="$3" expect="$4"
  local body
  body="$(strip_comments "$file")"
  if grep -Eq -- "$pattern" "$body"; then
    [[ "$expect" == yes ]] && ok "$desc" || fail "$desc (found what must not be there)"
  else
    [[ "$expect" == no ]] && ok "$desc" || fail "$desc (missing)"
  fi
}

# The same, over the WHOLE file at once. Section C's invariant is an ORDER of
# modifiers spread across several lines — that the matched view is a fill and
# not the surface above it — and a line-wise grep can only ever prove the words
# appear somewhere in the file, which the broken version satisfies just as well
# as the fixed one.
checkm() {  # checkm <description> <file> <perl-regex> <expect: yes|no>
  local desc="$1" file="$2" pattern="$3" expect="$4"
  local body
  body="$(strip_comments "$file")"
  if perl -0777 -ne "exit(/$pattern/s ? 0 : 1)" "$body"; then
    [[ "$expect" == yes ]] && ok "$desc" || fail "$desc (found what must not be there)"
  else
    [[ "$expect" == no ]] && ok "$desc" || fail "$desc (missing)"
  fi
}

print -r -- "room-perf-selftest"

FEED_STRIPPED="$(strip_comments "$FEED")"
MAIN_STRIPPED="$(strip_comments "$MAIN")"

check "the scoped revision is a fetchCount" \
      "$SIGNAL" 'fetchCount\(d\)' yes

# ------------------------------------------------------------- B: the budget

# B1. A SWIPE'S BOUND DECLINES BOTH `@Query`-STALENESS SAFETY NETS (2026-09-01).
#      Those nets compare a real SQL COUNT against `things.count` and run a
#      recovery fetch on a mismatch — and while the swipe's bound is set the
#      mismatch is GUARANTEED, because we set it: 150 rows against a room of
#      thousands. Without this guard every room swipe runs a full, main-actor,
#      fully-hydrated fetch inside the slide's own frames, which is the largest
#      single cost in this file and goes red nowhere. Anchored to the line each
#      guard precedes, since both share one spelling.
net_all="$(perl -0777 -ne 'print $1 if /\.task\(id: safetyNetKey\) \{(.*?)\n        \}/s' "$FEED_STRIPPED")"
if print -r -- "$net_all" | grep -Eq 'guard rowBudget == nil else \{ return \}'; then
  ok "the All-room staleness net declines while rowBudget is set"
else
  fail "the All-room staleness net does NOT decline while rowBudget is set"
fi
# The two anchors may now have LINES BETWEEN THEM (2026-09-06 — a
# `#if DEBUG` roomNet| log sits in the gap). What this guard is actually
# asserting is that the decline comes FIRST, before the net does any work, so
# the gap is allowed but must contain no fetch: `[^\n]*\n` repeated, with a
# negative lookahead that keeps a `fetch(`/`FetchDescriptor` out of it. Pinning
# strict adjacency instead would make any future logging line look like a
# regression, which is how this guard went red without the behaviour moving.
if grep -Eq 'guard rowBudget == nil else \{ return \}\s*$' "$FEED_STRIPPED" \
   && perl -0777 -ne 'exit(/guard rowBudget == nil else \{ return \}\n(?:(?![^\n]*(?:\bfetch\(|FetchDescriptor))[^\n]*\n){0,12}            if things\.isEmpty/s ? 0 : 1)' "$FEED_STRIPPED"; then
  ok "the per-source staleness net declines while rowBudget is set"
else
  fail "the per-source staleness net does NOT decline while rowBudget is set"
fi
# Both nets must be keyed so the check RE-FIRES when the bound lifts. Keyed on
# `scenePhase` alone the guard above would not defer the net but DISABLE it for
# the life of the mount — and a room entered by swiping is most rooms.
check "the staleness nets re-fire when the bound lifts" \
      "$FEED" 'var safetyNetKey' yes
check "safetyNetKey carries the budget" \
      "$FEED" 'rowBudget == nil \? "\|full" : "\|bounded"' yes

# B2. The bound is TRANSIENT. A `rowBudget` that no one clears is the permanent
#     `fetchLimit` the 2026-08-14 ruling refused, wearing a new name.
check "MainSurface arms the budget on a room change" \
      "$MAIN" 'swipeRowBudget = Self\.swipeRowBudgetRows' yes
check "MainSurface releases it" \
      "$MAIN" 'swipeRowBudget = nil' yes
check "the release is wired to a task keyed on the source" \
      "$MAIN" '\.task\(id: filter\.source\) \{ await releaseSwipeBudget\(\) \}' yes

# B3. The budget is armed BEFORE the source changes, or the unbounded query is
#     built once and thrown away — the whole cost, paid and discarded.
if awk '/swipeRowBudget = Self\.swipeRowBudgetRows/{a=NR} /filter\.source = target/{s=NR} END{exit !(a && s && a < s)}' "$MAIN_STRIPPED"; then
  ok "the budget is armed before filter.source changes"
else
  fail "the budget is armed after the source change (the bound arrives too late to bound anything)"
fi

# B4. `rowBudget` is part of FeedScreen's Equatable. It changes by being
#     CLEARED, and `.equatable()` is what decides whether the parent's new value
#     reaches the child at all — so without this the room keeps its 150-row
#     query for the life of the mount and "Show older" stops at the bound with
#     nothing on screen able to say why.
eq_body="$(perl -0777 -ne 'print $1 if /extension FeedScreen: Equatable \{(.*?)\n\}/s' "$FEED_STRIPPED")"
if print -r -- "$eq_body" | grep -q 'rowBudget'; then
  ok "rowBudget is compared in FeedScreen: Equatable"
else
  fail "rowBudget is missing from FeedScreen: Equatable (the bound would never lift)"
fi

# B5. The bound applies to the rooms that can be enormous, and the All room's
#     own ceiling still wins when both are present.
# AMENDED 2026-09-04, not loosened: the source room took a PERMANENT
# ceiling that day, so the transient budget is now the lower of the two rather
# than the only bound. The invariant is unchanged — the budget must still reach
# the descriptor — and the new spelling proves strictly more, since `min` also
# pins that the permanent ceiling cannot be lost by arming a swipe.
check "the source room honours rowBudget" \
      "$FEED" 'min\(Self\.sourceRoomFetchLimit, rowBudget \?\? \.max\)' yes
check "the All room takes the lower of its ceiling and the budget" \
      "$FEED" 'min\(Self\.allRoomFetchLimit, rowBudget \?\? \.max\)' yes

# B6. The budget is smaller than nothing a person can open inside a slide, and
#     comfortably above the feed's own first window. Arithmetic, not taste.
budget="$(grep -Eo 'swipeRowBudgetRows = [0-9]+' "$MAIN" | grep -Eo '[0-9]+')"
# Since 2026-11-23 the target is a closure (a DEBUG `-feedRowTarget` override,
# then the shipped default), so read the default it RETURNS; the old literal
# grep matched nothing and `pipefail` ended the script with no ✗ line.
target="$(perl -0777 -ne 'print $1 if /windowRowTarget: Int = \{.*?\n\s*return ([0-9]+)\n\s*\}\(\)/s' "$FEED")"
if [[ -n "$budget" && -n "$target" ]] && (( budget >= target * 4 )); then
  ok "swipeRowBudgetRows ($budget) is ≥ 4 windows of $target"
else
  fail "swipeRowBudgetRows ($budget) is too small against windowRowTarget ($target)"
fi

# B7. THE LIFT WAITS FOR A STILL HAND, AND THE FLAG IT WAITS ON CANNOT STICK
#     (amended 2026-09-09 — user: "the nav bar is now very laggy").
#     The release polls `ShellChrome.scrolling`; the observer that writes it
#     only ever sees its own screen's phases, and a screen swapped out
#     mid-deceleration never reports `.idle`. Left set, the flag held EVERY
#     later room at the cap — head declined, rows bounded, then the unbounded
#     build landing three seconds after arrival under whatever the finger was
#     doing. Each check below is one door the flag is cleared through, or the
#     dock's own hold on the lift.
# THE FEED'S CAP DOES NOT APPLY TO THE DOCK (2026-09-13 — user: "the
# dock sometimes freezes when scrolling back and forth"). `stillnessCapMs` is
# the honesty trade for a person reading the ROOM, who can see its head go stale;
# a person flicking the dock can see nothing of the kind, and at three
# seconds of back-and-forth the 1,200-row build landed under the strip. The
# dock holds the lift until its flick is over; only a stuck flag bounds it.
check "the lift waits on the dock in hand past the feed's own cap" \
      "$MAIN" 'while chrome\.dockBusy \|\| \(chrome\.scrolling && waited < Self\.stillnessCapMs\),' yes
check "a stuck flag still bounds the lift" \
      "$MAIN" 'waited < GestureGate\.stuckFlagCapMs, !Task\.isCancelled' yes
if [[ -f "$GATE" ]]; then
  # A cap a deliberate hand can reach is a cap that lands every waiter at
  # once, under the finger. Eight seconds is past any back-and-forth; five is
  # the floor this guard accepts.
  check "the gate's cap is for a stuck flag, not a hand (>= 5s)" \
        "$GATE" 'static let stuckFlagCapMs = ([5-9][0-9]{3}|[0-9]{5,})$' yes
  check "idle() defaults to that cap" \
        "$GATE" 'static func idle\(cap: Duration = stuckFlagCap\) async' yes
  # A cancelled waiter must leave: `Task.sleep` throws on cancellation and a
  # `try?` around it turns the poll into a main-actor spin for the whole cap.
  check "a cancelled idle() waiter leaves the loop" \
        "$GATE" 'while busy, !Task\.isCancelled, ContinuousClock\.now < deadline' yes
else
  fail "GestureGate.swift is missing"
fi
# The resting snapshot (`captureRestingLook`, a synchronous `drawHierarchy`
# of the whole window 900ms after a landing) is DELETED with its only reader:
# the swipe's cover draws the next room's name on the brand
# ground, not a picture of the room. Nothing else may bring the draw back.
check "no resting snapshot is taken" "$MAIN" 'drawHierarchy|RoomSnapshots\.capture' no
checkm "a room change clears the scroll flag for the arriving room" \
       "$MAIN" 'private func land\(_ target: String[^)]*\) \{(?:(?!\n    \}).)*chrome\.scrolling = false' yes
if [[ -f "$CHROME" ]]; then
  checkm "the scroll observer clears its flag when its screen leaves" \
         "$CHROME" '\.onDisappear \{\s*if active, chrome\.scrolling \{ chrome\.scrolling = false; GestureGate\.set\(scrolling: false\) \}' yes
  # Neither flag may be a body's dependency: both are written from scroll and
  # touch callbacks, and an observable write there invalidates every reader
  # on every scroll. Ignored, a body that read one would simply never update,
  # which is the mechanical form of "read from a task, never a body".
  check "scrolling is observation-ignored" \
        "$CHROME" '@ObservationIgnored var scrolling = false' yes
  check "dockBusy is observation-ignored" \
        "$CHROME" '@ObservationIgnored var dockBusy = false' yes
else
  fail "ShellChrome.swift is missing"
fi
# B8. A ROW MET BY SCROLLING ARRIVES AT REST, AND THE MENU IS BUILT ON PRESS
#     (2026-09-09 — user: "it's not great on scrolling"). Three
#     costs inside the scroll's own frames, each build-green and each drawing
#     a room that looks right: the row's context menu derived its verbs per
#     row build (a `content` fault plus a detector pass in the All room);
#     every row that scrolled in waited out the first screen's stagger
#     (`min(index, 12) × step`) invisible before its fade; and the resting
#     look's `drawHierarchy` fired inside a scroll still under the fold's
#     60pt floor.
check "a row appearing after the cascade window shows at rest, unanimated" \
      "$FEED" 'if let waveAt, Date\.timeIntervalSinceReferenceDate - waveAt >= Self\.cascadeWindow \{ shown = true; return \}' yes
check "the entrance helper passes the wave's stamp to every row" \
      "$FEED" 'instant: rowBudget != nil, waveAt: shapeWaveAt' yes
# Counted, not grepped for a shape: a bump anywhere in the file without its
# stamp beside it leaves every later scrolled-in row inside the window — the
# stagger back, invisibly. The mount's own stamp is the plus one.
bumps="$(grep -c 'shapeWave += 1' "$FEED_STRIPPED" || true)"
stamps="$(grep -c 'shapeWaveAt = Date.timeIntervalSinceReferenceDate' "$FEED_STRIPPED" || true)"
if (( bumps >= 1 && stamps == bumps + 1 )); then
  ok "every wave bump stamps its time ($bumps bumps, plus the mount)"
else
  fail "a shapeWave bump without its shapeWaveAt stamp ($bumps bumps, $stamps stamps; the mount is one)"
fi
checkm "the row's verbs are derived when the menu rises, not when the row builds" \
       "$FEED" '\.contextMenu \{\s*RowVerbMenu\(thing: thing, room: source[,)]' yes
# Negative: `contextMenu(menuItems:)` is non-escaping, so anything between the
# brace and its first closing brace runs per row per body build.
checkm "nothing in the menu builder derives verbs inline" \
       "$FEED" '\.contextMenu \{[^}]*VerbDerivation\.verbs' no
# "the resting look is not captured while the feed is moving" is
# retired with the capture itself — see the swipe ground's negative above.

# ------------------------------------------------------------ the instrument

# The clock must cost nothing in a shipped build that was not asked to report.
#
# INVERTED 2026-09-04, the way C5's fade assertion was: this used to
# demand that every `NSLog` sit under `#if DEBUG`, and that compile-time gate is
# exactly what made the one instrument built for the one reported symptom unable
# to say anything about Release on a phone — the configuration this project has
# never measured. The rule it was protecting ("a shipped build is silent") is
# unchanged; what changed is that the gate is now a runtime flag nobody passes,
# which is `LaunchClock.reports`' and `SweepClock.isOn`'s own shape.
#
# So the check is now that the gate EXISTS and is a flag, not that the logs are
# compiled out — and it still refuses a clock that prints unconditionally.
if [[ -f "$CLOCK" ]]; then
  CLOCK_STRIPPED="$(strip_comments "$CLOCK")"
  if grep -Eq 'UserDefaults\.standard\.bool\(forKey: "swipeTimer"\)' "$CLOCK_STRIPPED"; then
    ok "SwipeClock reports in Release only under -swipeTimer"
  else
    fail "SwipeClock has no release gate (it either cannot report on a phone, or always does)"
  fi
  # `step` is the only entry point that starts a trace, so gating it gates every
  # `mark` below it — which is why `mark` may guard on `t0` alone. Without this
  # the flag exists and governs nothing.
  step_body="$(perl -0777 -ne 'print $1 if /static func step\(to source: String\) \{(.*?)\n    \}/s' "$CLOCK_STRIPPED")"
  if print -r -- "$step_body" | grep -Eq 'guard isOn else \{ return \}'; then
    ok "SwipeClock.step is gated on isOn"
  else
    fail "SwipeClock.step does not consult its own gate"
  fi
else
  fail "SwipeClock.swift is missing"
fi

# ------------------------------------- D: the permanent bound

# D1. The list is bounded.
check "the source room's query carries the permanent ceiling" \
      "$FEED" 'd\.fetchLimit = min\(Self\.sourceRoomFetchLimit, rowBudget \?\? \.max\)' yes

# D5. A reachable bound must never render as the end of the corpus.
check "reachedFetchCeiling covers source rooms" \
      "$FEED" 'windowRowBudget >= Self\.sourceRoomFetchLimit' yes

# D6. The per-source staleness net compares against the SAME ceiling the query
#     carries. Uncapped, every bulk-import room is a permanent mismatch and runs
#     the recovery fetch on every foreground — the exact cost the split removed,
#     arriving through the safety net instead of through the list, invisibly.
check "the per-source staleness net caps its comparison at the room's ceiling" \
      "$FEED" 'min\(rawCount, Self\.sourceRoomFetchLimit\) != things\.count' yes

# D7. The swipe suppression must not swallow Reduce Motion. `instant` and
#     `reduceMotion` both mean "arrive at rest", and replacing one with the
#     other would restore the accessibility gap this modifier already had
#     once.
entrance_body="$(perl -0777 -ne 'print $1 if /private func reveal\(\) \{(.*?)\n    \}/s' "$FEED_STRIPPED")"
if print -r -- "$entrance_body" | grep -Eq 'guard !reduceMotion, !instant else'; then
  ok "RowEntrance honours Reduce Motion and the swipe suppression independently"
else
  fail "RowEntrance's entrance guard no longer names both reduceMotion and instant"
fi
# One construction site, so the flag cannot drift across twenty call sites.
check "every row entrance is built through one helper" \
      "$FEED" '(private )?func rowEntrance\(_ index: Int\) -> RowEntrance' yes
check "the helper suppresses the entrance during a swipe" \
      "$FEED" 'instant: rowBudget != nil' yes

# D8. Arithmetic, not taste: the ceiling must be many windows past anything a
#     person opens in one visit, or the footer people meet is the bound.
src_limit="$(grep -Eo 'sourceRoomFetchLimit = [0-9]+' "$FEED" | grep -Eo '[0-9]+')"
win="$target"  # B6 read the closure's shipped default
if [[ -n "$src_limit" && -n "$win" ]] && (( src_limit >= win * 10 )); then
  ok "sourceRoomFetchLimit ($src_limit) is ≥ 10 windows of $win"
else
  fail "sourceRoomFetchLimit ($src_limit) is too small against windowRowTarget ($win)"
fi

# ---------------------------------------------------------------- mutations
#
# Each mutation is a real defect this file is here to catch. A guard that has
# never been shown to fail is a guard nobody should trust.

mutate() {  # mutate <description> <which: feed|main> <perl-expression>
  local desc="$1" which="$2" expr="$3"
  local dir; dir="$(mktemp -d)"
  cp "$FEED"   "$dir/FeedScreen.swift"
  cp "$MAIN"   "$dir/MainSurface.swift"
  cp "$SIGNAL" "$dir/CorpusSignal.swift"
  cp "$CLOCK"  "$dir/SwipeClock.swift"
  cp "$ROOT"     "$dir/RootShell.swift"
  cp "$CHROME"   "$dir/ShellChrome.swift"
  cp "$GATE"     "$dir/GestureGate.swift"
  local src tgt
  case "$which" in
    feed)     src="$FEED";     tgt="$dir/FeedScreen.swift"  ;;
    main)     src="$MAIN";     tgt="$dir/MainSurface.swift" ;;
    root)     src="$ROOT";     tgt="$dir/RootShell.swift"   ;;
    clock)    src="$CLOCK";    tgt="$dir/SwipeClock.swift"  ;;
    chrome)   src="$CHROME";   tgt="$dir/ShellChrome.swift" ;;
    gate)     src="$GATE";     tgt="$dir/GestureGate.swift"  ;;
    *)    print -r -- "  ✗ unknown mutation target: $which"; rm -rf "$dir"; return 1 ;;
  esac
  perl -0777 -i -pe "$expr" "$tgt"
  # A MUTATION THAT CHANGED NOTHING IS NOT A PASSING MUTATION (2026-09-06).
  #
  # This is the one gap that let a real regression through here. A later change put a
  # `#if DEBUG` log line between the two lines the per-source net's mutation
  # anchored on, so its regex matched nothing, the mutant was byte-identical
  # to the shipped file, the checks passed against it — and the run reported
  # "MUTATION SURVIVED", which is the correct verdict about a file nobody
  # mutated and a completely misleading one about the guard it names.
  #
  # A `perl -pe` substitution is silent about a miss by design, unlike the
  # python string-replace every other harness in this repo uses (which fails
  # on `if frm not in src`). So the comparison has to be made here. Every
  # other mutation-testing harness in `scripts/` already detects this, by one
  # wording or another; this was the last one that did not.
  if cmp -s "$src" "$tgt"; then
    print -r -- "  ✗ STALE MUTATION (changed nothing, so it tested the shipped code): $desc"
    rm -rf "$dir"
    return 1
  fi
  local survived=0
  ROOM_PERF_FEED="$dir/FeedScreen.swift" \
  ROOM_PERF_MAIN="$dir/MainSurface.swift" \
  ROOM_PERF_SIGNAL="$dir/CorpusSignal.swift" \
  ROOM_PERF_CLOCK="$dir/SwipeClock.swift" \
  ROOM_PERF_ROOT="$dir/RootShell.swift" \
  ROOM_PERF_CHROME="$dir/ShellChrome.swift" \
  ROOM_PERF_GATE="$dir/GestureGate.swift" \
    "$SELF" --checks-only >/dev/null 2>&1 && survived=1
  rm -rf "$dir"
  if (( survived )); then
    print -r -- "  ✗ MUTATION SURVIVED: $desc"
    return 1
  fi
  print -r -- "  ✓ caught: $desc"
  return 0
}


if [[ "${1:-}" == "--checks-only" ]]; then
  exit $(( fails > 0 ))
fi

if (( fails > 0 )); then
  print -r -- "room-perf-selftest: FAILED ($fails)"
  exit 1
fi

print -r -- "mutations"
mfails=0
# The guard on each safety net, pinned separately — each is the whole
# reason a room swipe no longer runs a full main-actor fetch mid-animation, and
# each is one line that reads as redundant.
mutate "the All-room staleness net stops declining on a bound room"  feed \
  's/guard rowBudget == nil else \{ return \}\n            let cappedRaw/let cappedRaw/' || mfails=$((mfails + 1))
# The gap between the guard and `if things.isEmpty` is no longer empty (a later change
# put a `#if DEBUG` roomNet| log in it), so this mutation has to delete the
# guard line ACROSS that gap rather than assume adjacency. It stopped being a
# mutation at all when the gap appeared — it matched nothing, changed nothing,
# and was reported as "survived", which is the correct reading of a mutation
# that never ran. Non-greedy, so it takes the nearest anchor and cannot reach
# past the per-source net into another block.
mutate "the per-source staleness net stops declining on a bound room"  feed \
  's/guard rowBudget == nil else \{ return \}\n((?:[^\n]*\n){0,14}?            if things\.isEmpty)/$1/s' || mfails=$((mfails + 1))
mutate "rowBudget leaves FeedScreen: Equatable"  feed 's/\n            && a\.rowBudget == b\.rowBudget//' || mfails=$((mfails + 1))
mutate "the source room stops honouring rowBudget"  feed \
  's/d\.fetchLimit = min\(Self\.sourceRoomFetchLimit, rowBudget \?\? \.max\)/d.fetchLimit = Self.sourceRoomFetchLimit/g' \
  || mfails=$((mfails + 1))
mutate "the budget is never released"  main 's/        swipeRowBudget = nil\n//' || mfails=$((mfails + 1))

# B7 (an amendment, 2026-09-09). Each of these is build-green and renders
# a room that arrives correctly — three seconds late, with its biggest build
# landing under the next gesture, which is how it was reported.
mutate "the lift stops waiting on the dock in hand"  main \
  's/while chrome\.dockBusy \|\| \(chrome\.scrolling && waited < Self\.stillnessCapMs\),/while chrome.scrolling && waited < Self.stillnessCapMs,/' || mfails=$((mfails + 1))
# the dock's hold capped at the feed's three seconds again — build 570's
# shape, the freeze as reported.
mutate "the dock's hold on the lift is capped at the feed's three seconds"  main \
  's/while chrome\.dockBusy \|\| \(chrome\.scrolling && waited < Self\.stillnessCapMs\),/while chrome.scrolling || chrome.dockBusy, waited < Self.stillnessCapMs,/' || mfails=$((mfails + 1))
# the capture is deleted with its reader. These two put a window
# snapshot back — the one thing left for the swipe ground's negative to refuse — one as
# the old capture call, one as a bare `drawHierarchy` under another name.
mutate "a resting snapshot capture comes back"  main \
  's/    private func dragMove\(_ t: CGFloat\) \{\n/    private func dragMove(_ t: CGFloat) {\n        RoomSnapshots.capture(source: filter.source, frame: chrome.pagerFrame)\n/' || mfails=$((mfails + 1))
mutate "a window drawHierarchy comes back under another name"  main \
  's/^import SwiftUI$/import SwiftUI\nlet reDrawn = UIGraphicsImageRenderer(size: .zero).image { _ in UIView().drawHierarchy(in: .zero, afterScreenUpdates: false) }/m' || mfails=$((mfails + 1))
mutate "a cancelled waiter spins the gate for the whole cap"  gate \
  's/while busy, !Task\.isCancelled, ContinuousClock\.now < deadline/while busy, ContinuousClock.now < deadline/' || mfails=$((mfails + 1))
mutate "the gate's cap shrinks back to a hand's length"  gate \
  's/static let stuckFlagCapMs = 8000/static let stuckFlagCapMs = 3000/' || mfails=$((mfails + 1))
mutate "a room change no longer clears the scroll flag (it sticks for every later room)"  main \
  's/\n        chrome\.scrolling = false\n//' || mfails=$((mfails + 1))
# Deletes the SCROLL CLAUSE, not the whole `.onDisappear`. It used to take the
# modifier entire, which stopped changing anything the moment a later change added a
# second clause (`FeedSeam.set(dragging: false)`) inside it — so from that
# commit on this mutation reported nothing and tested the shipped code. Caught
# by its own STALE MUTATION report the next time the file was verified, which
# is the `dead-mutations-print-a-passing-line` class doing its job. Scoped to
# the one line it is about, so a third clause landing here cannot kill it again.
mutate "the scroll flag outlives the screen that set it"  chrome \
  's/\n\s*if active, chrome\.scrolling \{ chrome\.scrolling = false; GestureGate\.set\(scrolling: false\) \}//' || mfails=$((mfails + 1))
mutate "scrolling becomes a body dependency (a rebuild per scroll phase)"  chrome \
  's/\@ObservationIgnored var scrolling = false/var scrolling = false/' || mfails=$((mfails + 1))

# B8 (2026-09-09). Each is the shipped shape, restored.
mutate "a scrolled-in row waits out the first screen's stagger again"  feed \
  's/\n\s*if let waveAt, Date\.timeIntervalSinceReferenceDate - waveAt >= Self\.cascadeWindow \{ shown = true; return \}//' || mfails=$((mfails + 1))
mutate "the entrance helper stops passing the stamp"  feed \
  's/instant: rowBudget != nil, waveAt: shapeWaveAt/instant: rowBudget != nil/' || mfails=$((mfails + 1))
mutate "a wave bump stops stamping its time"  feed \
  's/(shapeWave \+= 1)\n(\s*)shapeWaveAt = Date\.timeIntervalSinceReferenceDate/$1/' || mfails=$((mfails + 1))
mutate "the menu derives its verbs per row build again"  feed \
  's/RowVerbMenu\(thing: thing, room: source, run: \{ run\(\$0, on: \$1\) \}/let verbs = VerbDerivation.verbs(for: thing)\n                if let v = verbs.first { Button { run(v, on: thing) } label: { Text(v.label) } }/' || mfails=$((mfails + 1))

# Global since the merged rooms took the same ceiling: with
# two copies, dropping only the first left the second to satisfy the guard.
mutate "the source room's permanent ceiling is dropped"  feed \
  's/d\.fetchLimit = min\(Self\.sourceRoomFetchLimit, rowBudget \?\? \.max\)/if let rowBudget { d.fetchLimit = rowBudget }/g' \
  || mfails=$((mfails + 1))
mutate "the ceiling footer goes back to All-only (the bound reads as the end)"  feed \
  's/return windowRowBudget >= Self\.sourceRoomFetchLimit/return false/' || mfails=$((mfails + 1))
mutate "the per-source net compares against an uncapped count"  feed \
  's/min\(rawCount, Self\.sourceRoomFetchLimit\) != things\.count/rawCount != things.count/' \
  || mfails=$((mfails + 1))
mutate "the swipe suppression swallows Reduce Motion"  feed \
  's/guard !reduceMotion, !instant else/guard !instant else/' || mfails=$((mfails + 1))
mutate "the row entrance stops being suppressed during a swipe"  feed \
  's/instant: rowBudget != nil/instant: false/' || mfails=$((mfails + 1))
mutate "SwipeClock loses its release gate (the phone can never be measured)"  clock \
  's/UserDefaults\.standard\.bool\(forKey: "swipeTimer"\)/true/' || mfails=$((mfails + 1))
mutate "SwipeClock.step stops consulting its gate"  clock \
  's/        guard isOn else \{ return \}\n        t0 = \.now/        t0 = .now/' || mfails=$((mfails + 1))

if (( mfails > 0 )); then
  print -r -- "room-perf-selftest: $mfails mutation(s) survived"
  exit 1
fi

print -r -- "room-perf-selftest: OK"
