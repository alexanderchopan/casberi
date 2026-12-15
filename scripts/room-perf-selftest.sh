#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# room-perf-selftest.sh — the 2026-08-21 perf pass's invariants, as checks.
#
# Two costs were removed from paths a person feels, and BOTH removals are
# correct only while a condition holds that no compiler and no existing audit
# can see. That is what this file is for.
#
#   A. THE ROOM HEAD IS MEMOISED (`FeedScreen.headMemo` / `heads` / the
#      `.task(id: headKey)`). The head chain used to be derived inline in
#      `shapedSections`, i.e. once per body evaluation over the room's whole
#      contents — and since §265 made a room change a REMOUNT, every swipe paid
#      it from zero inside the slide's own frames.
#
#      The condition: nothing in `RoomHeads` may hold a `Thing`. A cached model
#      reference outliving the mount is the SwiftData liveness class this repo
#      has six corollaries for, arriving by a seventh route none of them covers
#      — and it would render perfectly right up until the heal pass that deletes
#      under it.
#
#   B. THE SWIPE BOUNDS THE INCOMING QUERY (`FeedScreen.rowBudget` /
#      `MainSurface.swipeRowBudget`). A source room's query is deliberately
#      unbounded (the 2026-08-14 ruling: a head must see the room's full span,
#      so a permanent `fetchLimit` was written there and taken back OUT).
#
#      The condition: the head must never be computed while the bound is set.
#      Break it and the room draws "your loudest year" over the newest 150
#      posts — the §83 fake status the 2026-08-14 ruling refuses, reintroduced
#      by the very change that was careful not to.
#
#   C. THE AGENT'S RISE MORPHS A SHAPE, NEVER THE CONTENT (2026-08-22,
#      prd §445). `matchedGeometryEffect` matches SIZE. Paired with the
#      composer's content container it proposed the agent bar's capsule to the
#      whole risen surface, so every frame of the rise laid the brief's entire
#      document out at an interpolating size on the main actor — a full layout
#      pass per frame, growing with the brief.
#
#      The condition: `MorphMatch` rides `RootShell`'s ground SHAPE (a fill,
#      which has no layout children) and never returns to `Composer`'s
#      container. Put it back and the build is green, the animation still
#      looks like the approved morph, and the open is janky again — which is
#      exactly how it survived four prior perf passes.
#
# All three failures are INVISIBLE to everything else: the build is green,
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
# FeedScreen is split across files (prd §718); the unmutated pass reads the room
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
COMPOSER="${ROOM_PERF_COMPOSER:-Casberi/Casberi/Shell/Composer.swift}"
ROOT="${ROOM_PERF_ROOT:-Casberi/Casberi/Shell/RootShell.swift}"
CHROME="${ROOM_PERF_CHROME:-Casberi/Casberi/Shell/ShellChrome.swift}"
CHIPS="${ROOM_PERF_CHIPS:-Casberi/Casberi/Shell/SourceChips.swift}"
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

# ---------------------------------------------------------------- A: the memo

# A1. The cache exists and survives the mount. `@State` would be destroyed by
#     the very remount this exists to make cheap, so `static` is the invariant,
#     not a style choice.
check "headMemo is static (survives the room remount)" \
      "$FEED" 'static var headMemo' yes

# A2. NOTHING IN THE CACHE HOLDS A MODEL. The struct's own fields are the whole
#     surface here, so they are checked by name rather than by a blanket grep:
#     a new field is exactly what this guard is for.
FEED_STRIPPED="$(strip_comments "$FEED")"
MAIN_STRIPPED="$(strip_comments "$MAIN")"

head_fields="$(perl -0777 -ne 'print $1 if /struct RoomHeads \{(.*?)\n    \}/s' "$FEED_STRIPPED")"
if [[ -z "$head_fields" ]]; then
  fail "RoomHeads not found (did it move or get renamed?)"
elif print -r -- "$head_fields" | grep -Eq '\bThing\b'; then
  fail "RoomHeads holds a Thing — a cached model reference outlives its mount"
else
  ok "RoomHeads holds no Thing"
fi

# A3. `liveStream` and `anniversary` stay COMPUTED, never cached — they are the
#     two head candidates that do hold a `Thing`, which is why the gates had to
#     stay in the body when everything else moved out.
check "liveStream still derived in the body" \
      "$FEED" 'let liveStream = visible\.first' yes
check "anniversary still derived in the body" \
      "$FEED" 'let anniversary: OnThisDay\.Echo\? = liveStream == nil' yes

# A4. The head is READ from the cache in `shapedSections`, not recomputed there.
#     This is the cost removal itself; without it the memo is dead weight and
#     every swipe pays exactly what it paid before, with a cache beside it
#     saying otherwise.
# `leaderboard` left this list with the ranked board itself (prd §723), and
# `mosaic` with the art wall (prd §832).
for field in topicMap distribution; do
  check "shapedSections reads heads?.$field" \
        "$FEED" "heads\?\.$field" yes
  check "shapedSections no longer calls FeedInsight.$field inline" \
        "$FEED" "FeedInsight\.$field\(source: source, things: visible\)" no
done
check "shapedSections reads heads?.sourceHead" "$FEED" 'heads\?\.sourceHead' yes
check "shapedSections no longer calls sourceHead(visible) inline" \
      "$FEED" 'sourceHead\(visible\)' no

# A5. The recompute reads live models. `visible` is re-read INSIDE the task and
#     `.live`-filtered — liveness corollary 6, and the reason the audit's own
#     check 6 exists. A perf change that moves a fetch is always also a
#     liveness change.
#     AMENDED 2026-09-04 (prd §600): the read moved to `fullRoomRows`, so the
#     `.live` filter moved with it — onto the fallback it is handed and onto its
#     own return. The invariant is unchanged and now has two sites, both pinned;
#     a guarded function that moves takes its guard with it.
check "recomputeHeads filters .live at the read" \
      "$FEED" 'let onScreen = visible\.live' yes
check "fullRoomRows filters .live before it hands rows back" \
      "$FEED" 'let full = liveVisible\(rawOverride: raw\)\.live' yes

# A6. THE ROOM HAS NO NARROWING LEFT, and the guard is that none comes back.
#     Two helpers have now held this slot and both were deleted with the room
#     they scoped: `x402Scoped` with the Circle x402 seat (2026-09-06), and
#     `roomScoped` with the ranked board that was its only control (prd §723).
#     The rule they encoded still stands for whatever comes third — ONE
#     narrowing rule, shared by the rows and the head, because two spellings of
#     one scope is how a head ends up describing rows the reader filtered away.
check "the x402 lane scoping is gone with its room" \
      "$FEED" 'x402Scoped' no
check "the reading-board scoping is gone with its board" \
      "$FEED" 'roomScoped' no
check "shapedSections takes the room whole" \
      "$FEED" 'let visible = allVisible' yes
check "recomputeHeads takes its base whole" \
      "$FEED" 'let rows = base' yes

# A7. The key covers every scope the head describes. A head that survived a
#     scope change would be a card about rows no longer on screen.
head_key="$(perl -0777 -ne 'print $1 if /var headIdentity: String \{(.*?)\n    \}/s' "$FEED_STRIPPED")"
# `x402Lane` was one of these until 2026-09-06 and `readingScope` until prd
# §723; both were per-room view filters, and both were deleted with the control
# that set them. No per-room filter survives, so this list is the shell-held
# scopes plus the revision.
#
# `chrome.refreshPulse` was this list's bridge-state term until 2026-09-08
# (prd §655 amendment). The pulse was doing two unrelated jobs — it deals the
# rain AND it was the term this memo recomputed on — so six sites that only
# changed a LIST had to bump it, and each dealt a shower as a side effect. The
# jobs are two counters now: `roomRevision` moves the head and draws nothing,
# `refreshPulse` deals the rain. `rain()` bumps BOTH, so `roomRevision` alone
# still covers every case the pulse term covered here.
for term in 'source' 'filter.tag' 'selectedWallet' 'chrome.personScope' \
            'chrome.roomRevision' 'revision'; do
  if print -r -- "$head_key" | grep -qF -- "$term"; then
    ok "headIdentity covers $term"
  else
    fail "headIdentity does not cover $term"
  fi
done

# …and the pulse must NOT come back into the key. It would re-couple the two
# jobs the amendment separated: every shower would invalidate every memoised
# head, which is the recompute-on-a-gesture cost this memo exists to avoid,
# and it would do it silently — the screen stays correct, only slower.
if print -r -- "$head_key" | grep -qF -- 'refreshPulse'; then
  fail "headIdentity keys on refreshPulse again (prd §655 amendment: the rain counter is not the head's)"
else
  ok "headIdentity does not key on the rain counter"
fi

# A8. The key's content term is a COUNT, never the query's own `.count`. That
#     property is the `@Query` getter and materialises every row it counts —
#     paying, in the key, the exact price the memo exists to avoid. This is the
#     trap `corpusRevision`'s own doc already records once.
# The MEMO key must NOT carry the budget (a room re-entered mid-swipe has to hit
# its cached head — the whole point of a cache that survives the remount), and
# the TASK key must (or the head is not deferred but dropped when the bound
# lifts). Two spellings, and collapsing them breaks one of them either way.
if print -r -- "$head_key" | grep -q 'rowBudget'; then
  fail "headIdentity carries rowBudget — a re-entry mid-swipe would miss its own cached head"
else
  ok "headIdentity excludes rowBudget (the memo still hits mid-swipe)"
fi
task_key="$(perl -0777 -ne 'print $1 if /var headKey: String \{(.*?)\n    \}/s' "$FEED_STRIPPED")"
if print -r -- "$task_key" | grep -q 'rowBudget'; then
  ok "headKey carries rowBudget (the task re-fires when the bound lifts)"
else
  fail "headKey omits rowBudget — deferred silently becomes dropped"
fi
if grep -q 'headMemo\[headIdentity\]' "$FEED_STRIPPED"; then
  ok "the memo is keyed on headIdentity, not on source alone"
else
  fail "the memo is not keyed on headIdentity — a scope change would flash the previous scope's head"
fi
if print -r -- "$head_key" | grep -Eq 'things\.count'; then
  fail "headIdentity reads things.count — the @Query getter materialises to count"
else
  ok "headIdentity does not read things.count"
fi
check "the scoped revision is a fetchCount" \
      "$SIGNAL" 'fetchCount\(d\)' yes

# ------------------------------------------------------------- B: the budget

# B1. THE HEAD DECLINES WHILE THE BOUND IS SET. The single most load-bearing
#     line in the pass: without it the 2026-08-14 ruling is broken by the
#     change that was written specifically not to break it.
task_body="$(perl -0777 -ne 'print $1 if /\.task\(id: headKey\) \{(.*?)\n        \}/s' "$FEED_STRIPPED")"
if print -r -- "$task_body" | grep -Eq 'guard rowBudget == nil else \{ return \}'; then
  ok "the head task declines while rowBudget is set"
else
  fail "the head task does NOT decline while rowBudget is set (§83: a head over a truncated room)"
fi
# …and it must come BEFORE the computation, not merely appear in the file.
if print -r -- "$task_body" \
   | awk '/guard rowBudget == nil/{g=NR} /recomputeHeads\(\)/{c=NR} END{exit !(g && c && g < c)}'; then
  ok "the decline is above recomputeHeads()"
else
  fail "the rowBudget guard does not precede recomputeHeads()"
fi

# B1b. THE SAME DECLINE ON BOTH `@Query`-STALENESS SAFETY NETS (2026-09-01).
#      Those nets compare a real SQL COUNT against `things.count` and run a
#      recovery fetch on a mismatch — and while the swipe's bound is set the
#      mismatch is GUARANTEED, because we set it: 150 rows against a room of
#      thousands. Without this guard every room swipe runs a full, main-actor,
#      fully-hydrated fetch inside the slide's own frames, which is the largest
#      single cost in this file and goes red nowhere. Anchored to the line each
#      guard precedes, since all three now share one spelling.
net_all="$(perl -0777 -ne 'print $1 if /\.task\(id: safetyNetKey\) \{(.*?)\n        \}/s' "$FEED_STRIPPED")"
if print -r -- "$net_all" | grep -Eq 'guard rowBudget == nil else \{ return \}'; then
  ok "the All-room staleness net declines while rowBudget is set"
else
  fail "the All-room staleness net does NOT decline while rowBudget is set"
fi
# The two anchors may now have LINES BETWEEN THEM (§623, 2026-09-06 — a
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
# AMENDED 2026-09-04 (prd §600), not loosened: the source room took a PERMANENT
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
#     (prd §658, amended 2026-09-09 — user: "the nav bar is now very laggy").
#     The release polls `ShellChrome.scrolling`; the observer that writes it
#     only ever sees its own screen's phases, and a screen swapped out
#     mid-deceleration never reports `.idle`. Left set, the flag held EVERY
#     later room at the cap — head declined, rows bounded, then the unbounded
#     build landing three seconds after arrival under whatever the finger was
#     doing. Each check below is one door the flag is cleared through, or the
#     dock's own hold on the lift.
# THE FEED'S CAP DOES NOT APPLY TO THE DOCK (prd §725, 2026-09-13 — user: "the
# dock sometimes freezes when scrolling back and forth"). `stillnessCapMs` is
# §83's trade for a person reading the ROOM, who can see its head go stale;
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
# of the whole window 900ms after a landing) is DELETED with its only reader
# (prd §898): the swipe's cover draws the next room's name on the brand
# ground, not a picture of the room. Nothing else may bring the draw back.
check "no resting snapshot is taken (prd §898)" "$MAIN" 'drawHierarchy|RoomSnapshots\.capture' no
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
if [[ -f "$CHIPS" ]]; then
  check "the strip reports its own scroll phase to the dock flag" \
        "$CHIPS" 'viewport\.moving = phase != \.idle' yes
  # A finger DRAGGING the strip is its scroll phase (2026-09-09, prd §660) —
  # the separate touch tracker that used to report it was the never-recognising
  # UIKit recognizer, deleted with the catcher. The scrub that was the flag's
  # other half is DELETED too (prd §662h), so the flick is the whole fact.
  check "the dock flag is the flick, and only the flick (the scrub is gone)" \
        "$CHIPS" 'let busy = viewport\.moving$' yes
  # §725 review: a strip that leaves mid-flick clears its flag, as the feed's
  # observer does — a stuck dock flag would hold every waiter for the cap.
  checkm "the dock flag is cleared when the strip leaves" \
         "$CHIPS" '\.onDisappear \{\s*if viewport\.moving \{ viewport\.moving = false; publishDockBusy\(\) \}' yes
else
  fail "SourceChips.swift is missing"
fi

# B8. A ROW MET BY SCROLLING ARRIVES AT REST, AND THE MENU IS BUILT ON PRESS
#     (prd §661, 2026-09-09 — user: "it's not great on scrolling"). Three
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
# "the resting look is not captured while the feed is moving" (prd §661) is
# retired with the capture itself (prd §898) — see the §898 negative above.

# ------------------------------------------------------------ the instrument

# The clock must cost nothing in a shipped build that was not asked to report.
#
# INVERTED 2026-09-04 (prd §600), the way C5's fade assertion was: this used to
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

# ------------------------------------- D: the permanent bound (prd §600)
#
# The 2026-08-14 ruling refused a `fetchLimit` on a source room because
# `sourceHead` composed from `visible` — so a bound made "your loudest year"
# describe the newest N posts, the §83 fake status. §600 takes the bound and
# keeps the ruling by SEPARATING THE TWO READERS: the list is bounded, and the
# head reads the whole room through `fullRoomRows`.
#
# Every check below pins one half of that separation. Break any of them and the
# build is green, the room renders, and a reading about years of history is
# quietly computed over six hundred rows.

# D1. The list is bounded.
check "the source room's query carries the permanent ceiling" \
      "$FEED" 'd\.fetchLimit = min\(Self\.sourceRoomFetchLimit, rowBudget \?\? \.max\)' yes

# D2. The head does NOT read that bounded list. This is the §83 condition, and
#     it is the whole reason the bound is allowed to exist.
heads_body="$(perl -0777 -ne 'print $1 if /func recomputeHeads\(\) \{(.*?)\n    \}/s' "$FEED_STRIPPED")"
if print -r -- "$heads_body" | grep -Eq 'fullRoomRows\(fallback:'; then
  ok "recomputeHeads reads the whole room, not the bounded list"
else
  fail "recomputeHeads composes from the bounded query (§83: a head over a truncated room)"
fi
# …and nothing in it may take `visible` as the head's base any more. Negative,
# so read from the stripped copy — this file documents the change by naming the
# expression it no longer uses.
# The pattern names the BASE. A bare `= visible\b` also matches §600's own
# `let onScreen = visible.live`, which is only fullRoomRows' fallback (§723
# widened it, unrun — no zsh on that machine).
if print -r -- "$heads_body" | grep -Eq '(base|rows) = visible\b'; then
  fail "recomputeHeads still takes 'visible' as the head's base (the bound would truncate the head)"
else
  ok "recomputeHeads takes its base from fullRoomRows alone"
fi

# D3. The full read is genuinely full. A `fetchLimit` here re-introduces §83
#     through the back door; `propertiesToFetch` re-introduces the iOS 18.6
#     empty-room defect on a PREDICATED fetch, which is the worst bug this app
#     has shipped recently.
full_body="$(perl -0777 -ne 'print $1 if /private func fullRoomRows\(fallback: \[Thing\]\) -> \[Thing\] \{(.*?)\n    \}/s' "$FEED_STRIPPED")"
if [[ -z "$full_body" ]]; then
  fail "fullRoomRows is missing (the head has nothing to read the whole room from)"
else
  if print -r -- "$full_body" | grep -Eq 'fetchLimit'; then
    fail "fullRoomRows bounds its own fetch (§83: the head sees a truncated room again)"
  else
    ok "fullRoomRows fetches unbounded"
  fi
  if print -r -- "$full_body" | grep -Eq 'propertiesToFetch'; then
    fail "fullRoomRows projects columns on a predicated fetch (the iOS 18.6 empty-room defect)"
  else
    ok "fullRoomRows carries no propertiesToFetch"
  fi
  # D4. It can never make the head WORSE than before §600. If this device is one
  #     where `$0.source == source` disagrees with a plain fetch, the read comes
  #     back short — and without this the room's every reading is deleted.
  if print -r -- "$full_body" | grep -Eq 'full\.count >= fallback\.count \? full : fallback'; then
    ok "fullRoomRows never returns fewer rows than the list already has"
  else
    fail "fullRoomRows can return fewer rows than the list (a broken predicate would erase every reading)"
  fi
fi

# D5. A reachable bound must never render as the end of the corpus.
check "reachedFetchCeiling covers source rooms" \
      "$FEED" 'windowRowBudget >= Self\.sourceRoomFetchLimit' yes

# D6. The per-source staleness net compares against the SAME ceiling the query
#     carries. Uncapped, every bulk-import room is a permanent mismatch and runs
#     the recovery fetch on every foreground — the exact cost §600 removed,
#     arriving through the safety net instead of through the list, invisibly.
check "the per-source staleness net caps its comparison at the room's ceiling" \
      "$FEED" 'min\(rawCount, Self\.sourceRoomFetchLimit\) != things\.count' yes

# D7. The swipe suppression must not swallow Reduce Motion. `instant` and
#     `reduceMotion` both mean "arrive at rest", and replacing one with the
#     other would restore the §299 accessibility gap this modifier already had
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
  cp "$COMPOSER" "$dir/Composer.swift"
  cp "$ROOT"     "$dir/RootShell.swift"
  cp "$CHROME"   "$dir/ShellChrome.swift"
  cp "$CHIPS"    "$dir/SourceChips.swift"
  cp "$GATE"     "$dir/GestureGate.swift"
  local src tgt
  case "$which" in
    feed)     src="$FEED";     tgt="$dir/FeedScreen.swift"  ;;
    main)     src="$MAIN";     tgt="$dir/MainSurface.swift" ;;
    composer) src="$COMPOSER"; tgt="$dir/Composer.swift"    ;;
    root)     src="$ROOT";     tgt="$dir/RootShell.swift"   ;;
    clock)    src="$CLOCK";    tgt="$dir/SwipeClock.swift"  ;;
    chrome)   src="$CHROME";   tgt="$dir/ShellChrome.swift" ;;
    chips)    src="$CHIPS";    tgt="$dir/SourceChips.swift" ;;
    gate)     src="$GATE";     tgt="$dir/GestureGate.swift"  ;;
    *)    print -r -- "  ✗ unknown mutation target: $which"; rm -rf "$dir"; return 1 ;;
  esac
  perl -0777 -i -pe "$expr" "$tgt"
  # A MUTATION THAT CHANGED NOTHING IS NOT A PASSING MUTATION (2026-09-06).
  #
  # This is the one gap that let a real regression through here. §623 put a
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
  ROOM_PERF_COMPOSER="$dir/Composer.swift" \
  ROOM_PERF_ROOT="$dir/RootShell.swift" \
  ROOM_PERF_CHROME="$dir/ShellChrome.swift" \
  ROOM_PERF_CHIPS="$dir/SourceChips.swift" \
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

# ------------------------------------------------------------- C: the rise

# C1. The morph is OFF the composer's content container. This is the whole
#     removal: `matchedGeometryEffect` proposes the paired frame, so a content
#     container wearing it is re-laid-out at every frame of the rise.
#
#     Negative, and therefore read from the comment-stripped copy — `Composer`
#     documents this rule by naming the exact modifier it must no longer carry.
check "the composer's container carries no MorphMatch" \
      "$COMPOSER" '\.modifier\(MorphMatch' no

# C2/C3. It rides the ground SHAPE instead, in `RootShell`'s agent layer. C3 is
#     the one that matters: a fill has no layout children, so the same
#     interpolation costs nothing to run. Checked as an ORDER, not as a set of
#     words, or moving the modifier back onto `agentSurface` passes.
check "RootShell's agent layer carries the morph" \
      "$ROOT" 'MorphMatch\(ns: agentMorph\)' yes
checkm "the matched view is a shape fill, not the risen surface" \
       "$ROOT" 'RoundedRectangle\(.*?\)\s*\.fill\(DS\.page\)\s*\.ignoresSafeArea\(\)\s*\.modifier\(MorphMatch\(ns: agentMorph\)\)' yes

# C4. The flat ground stays BENEATH it. The matched shape carries a corner
#     radius, and a rounded rectangle sized to a square-cornered window (iPad,
#     Mac) shows the feed through its four corners once the rise settles. A
#     phone hides them behind the display's own mask; the other two surfaces
#     this app ships on do not.
#
#     AMENDED 2026-09-02 (prd §577b), not loosened. §577b made this ground the
#     ask surface's TINT while a keyed job runs — `(chrome.askOnTint ? DS.tint
#     : DS.page)` — because a `.background` inside the composer is laid out
#     within the agent layer's safe-area insets and could never reach the
#     status bar or the home indicator. The ruling C4 exists for is about the
#     ground being FLAT, FULL-BLEED and UNDERNEATH; which colour it is was
#     never the point. So the pattern accepts either the bare token or a
#     ternary that resolves to one, and still demands `.ignoresSafeArea()`
#     immediately before the `RoundedRectangle` — which is the whole of what
#     the corners depend on.
#     AMENDED 2026-10-17 (prd §1385): the ask's blue tint went with the ask, so
#     the ground is the bare page token again — flat, full-bleed, underneath.
checkm "a flat ground still sits under the matched shape" \
       "$ROOT" 'DS\.page\.ignoresSafeArea\(\)\s*RoundedRectangle' yes

# C5. THERE IS NO BOTTOM FADE, and this check is INVERTED (prd §586a).
#
#     It used to demand one: §445 gave the brief's document a gradient into the
#     chrome so the edge was a dissolve rather than a hard clip. §581b deleted
#     it FROM A DEVICE REPORT — the fade painted `DS.page` over the last 40pt
#     of the paper, and the last 40pt is where the newest sentence sits, so the
#     line you most want to read was the one being dimmed. A fade earns its
#     place where content runs under FLOATING chrome; this foot is opaque and
#     adjacent, so there is nothing to run under.
#
#     The guard was not updated with the ruling, so it has been RED on the tree
#     since 2026-09-03 — asserting a treatment a later ruling deliberately
#     removed. Inverted rather than deleted, exactly as §583's tear assertions
#     were: §445 is still in the ledger arguing for the gradient, and a fade is
#     easy to re-add by someone reading that entry and not this one.
checkm "the bottom fade stays gone (prd §581b)" \
       "$COMPOSER" 'LinearGradient\(colors: \[DS\.page\.opacity\(0\), DS\.page\]' no

if [[ "${1:-}" == "--checks-only" ]]; then
  exit $(( fails > 0 ))
fi

if (( fails > 0 )); then
  print -r -- "room-perf-selftest: FAILED ($fails)"
  exit 1
fi

print -r -- "mutations"
mfails=0
# ANCHORED to the line it follows, and that anchoring is the point (2026-09-01).
# `perl -0777` with no /g removes the FIRST match in the whole file, and this
# guard is no longer unique: the two `@Query`-staleness safety nets took the
# same one-line guard above, for the same swipe budget. Unanchored, this
# mutation deleted a SAFETY NET's guard, left the head task's intact, and
# survived — a mutation that no longer breaks the rule it names, which is this
# repo's own standing lesson about a fixture that passes for the wrong reason.
mutate "the head task stops declining on a bound room (§83)"  feed \
  's/guard rowBudget == nil else \{ return \}\n            recomputeHeads\(\)/recomputeHeads()/' || mfails=$((mfails + 1))
# The same guard on each safety net, pinned separately — each is the whole
# reason a room swipe no longer runs a full main-actor fetch mid-animation, and
# each is one line that reads as redundant.
mutate "the All-room staleness net stops declining on a bound room"  feed \
  's/guard rowBudget == nil else \{ return \}\n            let cappedRaw/let cappedRaw/' || mfails=$((mfails + 1))
# The gap between the guard and `if things.isEmpty` is no longer empty (§623
# put a `#if DEBUG` roomNet| log in it), so this mutation has to delete the
# guard line ACROSS that gap rather than assume adjacency. It stopped being a
# mutation at all when the gap appeared — it matched nothing, changed nothing,
# and was reported as "survived", which is the correct reading of a mutation
# that never ran. Non-greedy, so it takes the nearest anchor and cannot reach
# past the per-source net into another block.
mutate "the per-source staleness net stops declining on a bound room"  feed \
  's/guard rowBudget == nil else \{ return \}\n((?:[^\n]*\n){0,14}?            if things\.isEmpty)/$1/s' || mfails=$((mfails + 1))
mutate "RoomHeads gains a Thing"  feed 's/(struct RoomHeads \{)/$1\n        let row: Thing?/' || mfails=$((mfails + 1))
mutate "the memo is keyed by source alone (a scope change flashes the wrong head)"  feed \
  's/headMemo\[headIdentity\]/headMemo[source]/g' || mfails=$((mfails + 1))
mutate "the head is recomputed inline again"  feed 's/\? heads\?\.topicMap : nil/? FeedInsight.topicMap(source: source, things: visible) : nil/' \
  || mfails=$((mfails + 1))
# RETARGETED 2026-09-04 (prd §600): the head's base is `fullRoomRows(...)` now,
# and the `.live` filter it must keep moved with it — onto `let onScreen =
# visible.live` and onto `fullRoomRows`' own return. Left pointing at the old
# expression this matched nothing, which is a mutation that cannot fail and
# therefore proves nothing (the same no-op-survivor shape C5 announced).
mutate "recomputeHeads drops its .live filter"  feed 's/let onScreen = visible\.live/let onScreen = visible/' || mfails=$((mfails + 1))
mutate "headIdentity stops covering the wallet scope"  feed 's/selectedWallet \?\? "", //' || mfails=$((mfails + 1))
# The bug this pass wrote and caught by re-reading its own diff: without the
# budget in the key, the task never re-fires when the budget lifts and the head
# is not deferred but DROPPED.
mutate "headKey stops covering the row budget (deferred becomes dropped)"  feed \
  's/\+ \(rowBudget == nil \? "\|full" : "\|bounded"\)//' || mfails=$((mfails + 1))
mutate "headIdentity counts through the @Query getter"  feed 's/String\(revision\.count\)/String(things.count)/' || mfails=$((mfails + 1))
mutate "rowBudget leaves FeedScreen: Equatable"  feed 's/\n            && a\.rowBudget == b\.rowBudget//' || mfails=$((mfails + 1))
mutate "the source room stops honouring rowBudget"  feed \
  's/d\.fetchLimit = min\(Self\.sourceRoomFetchLimit, rowBudget \?\? \.max\)/d.fetchLimit = Self.sourceRoomFetchLimit/g' \
  || mfails=$((mfails + 1))
mutate "the budget is never released"  main 's/        swipeRowBudget = nil\n//' || mfails=$((mfails + 1))

# B7 (prd §658 amendment, 2026-09-09). Each of these is build-green and renders
# a room that arrives correctly — three seconds late, with its biggest build
# landing under the next gesture, which is how it was reported.
mutate "the lift stops waiting on the dock in hand"  main \
  's/while chrome\.dockBusy \|\| \(chrome\.scrolling && waited < Self\.stillnessCapMs\),/while chrome.scrolling && waited < Self.stillnessCapMs,/' || mfails=$((mfails + 1))
# §725: the dock's hold capped at the feed's three seconds again — build 570's
# shape, the freeze as reported.
mutate "the dock's hold on the lift is capped at the feed's three seconds"  main \
  's/while chrome\.dockBusy \|\| \(chrome\.scrolling && waited < Self\.stillnessCapMs\),/while chrome.scrolling || chrome.dockBusy, waited < Self.stillnessCapMs,/' || mfails=$((mfails + 1))
# §898: the capture is deleted with its reader. These two put a window
# snapshot back — the one thing left for the §898 negative to refuse — one as
# the old capture call, one as a bare `drawHierarchy` under another name.
mutate "a resting snapshot capture comes back (prd §898)"  main \
  's/    private func dragMove\(_ t: CGFloat\) \{\n/    private func dragMove(_ t: CGFloat) {\n        RoomSnapshots.capture(source: filter.source, frame: chrome.pagerFrame)\n/' || mfails=$((mfails + 1))
mutate "a window drawHierarchy comes back under another name (prd §898)"  main \
  's/^import SwiftUI$/import SwiftUI\nlet reDrawn = UIGraphicsImageRenderer(size: .zero).image { _ in UIView().drawHierarchy(in: .zero, afterScreenUpdates: false) }/m' || mfails=$((mfails + 1))
mutate "a cancelled waiter spins the gate for the whole cap"  gate \
  's/while busy, !Task\.isCancelled, ContinuousClock\.now < deadline/while busy, ContinuousClock.now < deadline/' || mfails=$((mfails + 1))
mutate "the gate's cap shrinks back to a hand's length"  gate \
  's/static let stuckFlagCapMs = 8000/static let stuckFlagCapMs = 3000/' || mfails=$((mfails + 1))
mutate "a room change no longer clears the scroll flag (it sticks for every later room)"  main \
  's/\n        chrome\.scrolling = false\n//' || mfails=$((mfails + 1))
# Deletes the SCROLL CLAUSE, not the whole `.onDisappear`. It used to take the
# modifier entire, which stopped changing anything the moment prd §866 added a
# second clause (`FeedSeam.set(dragging: false)`) inside it — so from that
# commit on this mutation reported nothing and tested the shipped code. Caught
# by its own STALE MUTATION report the next time the file was verified, which
# is the `dead-mutations-print-a-passing-line` class doing its job. Scoped to
# the one line it is about, so a third clause landing here cannot kill it again.
mutate "the scroll flag outlives the screen that set it"  chrome \
  's/\n\s*if active, chrome\.scrolling \{ chrome\.scrolling = false; GestureGate\.set\(scrolling: false\) \}//' || mfails=$((mfails + 1))
mutate "scrolling becomes a body dependency (a rebuild per scroll phase)"  chrome \
  's/\@ObservationIgnored var scrolling = false/var scrolling = false/' || mfails=$((mfails + 1))
mutate "the dock flag outlives the strip that set it"  chips \
  's/\.onDisappear \{\n\s*if viewport\.moving \{ viewport\.moving = false; publishDockBusy\(\) \}\n\s*\}\n//' || mfails=$((mfails + 1))
mutate "the flick stops holding the lift (the dock flag goes dead)"  chips \
  's/let busy = viewport\.moving\n/let busy = false\n/' || mfails=$((mfails + 1))

# B8 (prd §661, 2026-09-09). Each is the shipped shape, restored.
mutate "a scrolled-in row waits out the first screen's stagger again"  feed \
  's/\n\s*if let waveAt, Date\.timeIntervalSinceReferenceDate - waveAt >= Self\.cascadeWindow \{ shown = true; return \}//' || mfails=$((mfails + 1))
mutate "the entrance helper stops passing the stamp"  feed \
  's/instant: rowBudget != nil, waveAt: shapeWaveAt/instant: rowBudget != nil/' || mfails=$((mfails + 1))
mutate "a wave bump stops stamping its time"  feed \
  's/(shapeWave \+= 1)\n(\s*)shapeWaveAt = Date\.timeIntervalSinceReferenceDate/$1/' || mfails=$((mfails + 1))
mutate "the menu derives its verbs per row build again"  feed \
  's/RowVerbMenu\(thing: thing, room: source, run: \{ run\(\$0, on: \$1\) \}/let verbs = VerbDerivation.verbs(for: thing)\n                if let v = verbs.first { Button { run(v, on: thing) } label: { Text(v.label) } }/' || mfails=$((mfails + 1))

# Section D (prd §600). Each of these builds green and renders a room that
# looks entirely correct while making a false claim about it, or pays back the
# cost the bound was added to remove.
mutate "the head reads the bounded list again (§83)"  feed \
  's/let base = fullRoomRows\(fallback: onScreen\)/let base = onScreen/' || mfails=$((mfails + 1))
mutate "the whole-room read is itself bounded (§83 through the back door)"  feed \
  's/        let d = FetchDescriptor<Thing>\(\n            predicate/        var d = FetchDescriptor<Thing>(\n            predicate/; s/(\n        guard let raw = try\? modelContext\.fetch\(d\) else \{ return fallback \})/\n        d.fetchLimit = Self.sourceRoomFetchLimit$1/' \
  || mfails=$((mfails + 1))
mutate "the whole-room read loses its never-fewer-rows guard"  feed \
  's/return full\.count >= fallback\.count \? full : fallback/return full/' || mfails=$((mfails + 1))
# Global since the merged rooms took the same ceiling (prd §1048, §1052): with
# two copies, dropping only the first left the second to satisfy the guard.
mutate "the source room's permanent ceiling is dropped"  feed \
  's/d\.fetchLimit = min\(Self\.sourceRoomFetchLimit, rowBudget \?\? \.max\)/if let rowBudget { d.fetchLimit = rowBudget }/g' \
  || mfails=$((mfails + 1))
mutate "the ceiling footer goes back to All-only (the bound reads as the end)"  feed \
  's/return windowRowBudget >= Self\.sourceRoomFetchLimit/return false/' || mfails=$((mfails + 1))
mutate "the per-source net compares against an uncapped count"  feed \
  's/min\(rawCount, Self\.sourceRoomFetchLimit\) != things\.count/rawCount != things.count/' \
  || mfails=$((mfails + 1))
mutate "the swipe suppression swallows Reduce Motion (§299)"  feed \
  's/guard !reduceMotion, !instant else/guard !instant else/' || mfails=$((mfails + 1))
mutate "the row entrance stops being suppressed during a swipe"  feed \
  's/instant: rowBudget != nil/instant: false/' || mfails=$((mfails + 1))
mutate "SwipeClock loses its release gate (the phone can never be measured)"  clock \
  's/UserDefaults\.standard\.bool\(forKey: "swipeTimer"\)/true/' || mfails=$((mfails + 1))
mutate "SwipeClock.step stops consulting its gate"  clock \
  's/        guard isOn else \{ return \}\n        t0 = \.now/        t0 = .now/' || mfails=$((mfails + 1))

# Section C. Each of these builds green, renders correctly, and re-introduces
# a defect a person feels rather than sees.
mutate "the morph goes back on the composer's content"  composer \
  's/(\.scaleEffect\(embedded \? 1 : \(isOpen \? 1 : 0\.3\), anchor: \.bottomTrailing\))/$1\n        .modifier(MorphMatch(ns: embedded ? glassNamespace : nil))/' \
  || mfails=$((mfails + 1))
mutate "the morph moves off the shape onto the risen surface"  root \
  's/\.modifier\(MorphMatch\(ns: agentMorph\)\)\n                    agentSurface/\n                    agentSurface\n                        .modifier(MorphMatch(ns: agentMorph))/' \
  || mfails=$((mfails + 1))
mutate "the flat ground under the matched shape is dropped (corners leak on iPad and Mac)"  root \
  's/                    DS\.page\.ignoresSafeArea\(\)\n(?=\s*\/\/ THE MORPH RIDES)//' \
  || mfails=$((mfails + 1))
# INVERTED with C5 (prd §586a): the old mutation DELETED the fade, and there is
# no longer one to delete — so it was a no-op that "survived" every run, which
# is how this pair announced that the ruling had moved out from under it. It
# now ADDS the gradient back and proves the check refuses it.
mutate "the bottom fade is re-added over the newest sentence"  composer \
  's/^import SwiftUI$/import SwiftUI\nlet reAdded = LinearGradient(colors: [DS.page.opacity(0), DS.page], startPoint: .top, endPoint: .bottom)/m' \
  || mfails=$((mfails + 1))

if (( mfails > 0 )); then
  print -r -- "room-perf-selftest: $mfails mutation(s) survived"
  exit 1
fi

print -r -- "room-perf-selftest: OK"
