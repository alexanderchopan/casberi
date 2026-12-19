#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# The ask capsule's arithmetic (prd §543, 2026-08-31) — compiled AS SHIPPED.
#
# `Model/AskDestination.swift` is Foundation-only BY DESIGN so this harness can
# compile the whole file unmodified: no stubs, no copy, no drift between what
# is tested and what runs.
#
# Why it exists: a device label that says "iPhone" on a Mac or iPad is a
# claim about where the answer runs. (The agent keys and their split
# arithmetic left with the bring-your-own-key agent, 2026-12-19.)
#
# Mutation-proven: each assertion block below is followed by a mutation that
# must break it. A check that cannot fail proves nothing.
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/AskDestination.swift"
[[ -f "$SRC" ]] || { print -u2 "missing $SRC"; exit 1 }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

run_case() {
  local file="$1" label="$2"
  # `-Onone`, not `-O`: 97% of a pure-logic harness's wall time is the optimizer,
  # and it buys nothing an assertion can see. NOT a blanket rule — `-O` can change
  # a harness's OBSERVABLE behaviour (a trapping one prints NOTHING under `-O`) —
  # so this file was proven equivalent run-for-run by
  # `scripts/support/harness-opt-probe.sh` before the swap (2026-09-05, 2.1x faster).
  # Re-probe before trusting it again after adding mutations.
  if ! swiftc -Onone "$file" "$WORK/main.swift" -o "$WORK/bin" 2>"$WORK/err"; then
    print -u2 "✗ $label — did not compile"; sed -n '1,12p' "$WORK/err" >&2; return 1
  fi
  "$WORK/bin"
}

cat > "$WORK/main.swift" <<'SWIFT'
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { print("  ✗ \(what)"); failures += 1 }
}

// ---- the device names itself --------------------------------------------
check(AskDestination.deviceLabel(isMac: false, isPad: false) == "iPhone", "phone says iPhone")
check(AskDestination.deviceLabel(isMac: false, isPad: true) == "iPad", "pad says iPad")
check(AskDestination.deviceLabel(isMac: true, isPad: false) == "Mac", "mac says Mac")
// isMac wins: Catalyst reports a pad idiom in some configurations, and a Mac
// labelled "iPad" is the same wrong claim one step quieter.
check(AskDestination.deviceLabel(isMac: true, isPad: true) == "Mac", "mac beats pad")

if failures == 0 { print("  ok   AskDestination — every assertion") }
exit(failures == 0 ? 0 : 1)
SWIFT

print "AskDestination self-test"
cp "$SRC" "$WORK/AskDestination.swift"
run_case "$WORK/AskDestination.swift" "shipped source" || exit 1

# ---- mutations: each must FAIL the assertions above ----------------------
mutate() {
  local label="$1" from="$2" to="$3"
  cp "$SRC" "$WORK/mutant.swift"
  if ! grep -qF -- "$from" "$WORK/mutant.swift"; then
    print -u2 "  ✗ mutation '$label' matched nothing — the guard is stale"; exit 1
  fi
  # A LITERAL replace, in python, deliberately not perl: a mutation string
  # containing `$0` (every Swift closure shorthand) is interpolated by perl
  # INSIDE the regex even under \Q, so the pattern silently matches nothing,
  # the mutant is identical to the shipped file, and the mutation "survives"
  # for a reason that has nothing to do with the code. Paid for on this
  # harness's first run — the dedupe guard was the one that could never fire.
  MUT_FROM="$from" MUT_TO="$to" python3 - "$WORK/mutant.swift" <<'PYEOF' || { echo "  ✗ STALE MUTATION: the applier exited non-zero (anchor not found — nothing was tested)"; exit 1; }
import os, sys
path = sys.argv[1]
src = open(path).read()
open(path, 'w').write(src.replace(os.environ['MUT_FROM'], os.environ['MUT_TO'], 1))
PYEOF
  if run_case "$WORK/mutant.swift" "$label" >/dev/null 2>&1; then
    print -u2 "  ✗ mutation SURVIVED: $label"; exit 1
  fi
  print "  ok   mutation caught — $label"
}

mutate "a Mac claims to be an iPhone" \
       'if isMac { return String(localized: "Mac") }' \
       'if false { return String(localized: "Mac") }'
mutate "iPad is reported as iPhone" \
       'return isPad ? String(localized: "iPad") : String(localized: "iPhone")' \
       'return String(localized: "iPhone")'
# ---- drift guards: the wiring the compiled file cannot prove -------------
# Comments are stripped first: this file DOCUMENTS the rules by naming the very
# things it must not do ("never a hardcoded iPhone", "there is no send button"),
# so a guard grepping raw source fires on the prose explaining it — the
# Obsidian/Cursor lesson, earned again here.
#
# REWRITTEN 2026-09-03 (prd §581). Everything below used to guard the deck, the
# capsule, the greeting, the kept pills, the Send-to chips, the brief nav, the
# receipt paper and the turn disc. All of them are deleted with the chat they
# belonged to, so guarding them would be a suite proving a surface that is not
# on any screen. The MUTATION half above is untouched: `AskDestination` is the
# picker's own arithmetic and every rule in it still holds.
strip_comments() { perl -pe 's{//.*$}{}' "$1"; }

COMPOSER="Casberi/Casberi/Shell/Composer.swift"
TERMINAL="Casberi/Casberi/Shell/AgentTerminal.swift"
REPLY="Casberi/Casberi/Model/AgentReply.swift"
strip_comments "$COMPOSER" > "$WORK/composer.nc"
strip_comments "$TERMINAL" > "$WORK/terminal.nc"
strip_comments "$REPLY"    > "$WORK/reply.nc"
# A WHITESPACE-FLATTENED copy for the guards that span lines. `grep` is
# line-based, so a multi-line pattern matches NOTHING — and this file already
# records paying for exactly that once ("the first cut of this guard matched
# nothing and passed vacuously"). Flattening makes the span expressible instead
# of forcing each guard down to a single line it can be satisfied by alone.
tr '\n' ' ' < "$WORK/composer.nc" | tr -s ' ' > "$WORK/composer.flat"

guard() {
  local what="$1" file="$2" pattern="$3"
  if grep -qE "$pattern" "$file"; then print "  ok   $what"
  else print -u2 "  ✗ drift: $what"; exit 1; fi
}
guard_absent() {
  local what="$1" file="$2" pattern="$3"
  if grep -qE "$pattern" "$file"; then print -u2 "  ✗ drift: $what"; exit 1
  else print "  ok   $what"; fi
}

# ---- THE KEYCHAIN IS NOT READ PER KEYSTROKE (prd §579) ------------------
# The foot's body reads `draft`, so a Keychain read there fires on every
# character typed.
guard_absent "the foot reads no key from the Keychain" "$WORK/composer.nc" \
      'AgentKey\.configured'

# ---- THE FOOT IS ONE KEY (prd §973) -------------------------------------
# The verb changes and the key stays, so a glyph that changes MORPHS (§867)
# instead of one key hard-cutting to another. Five `AgentWideKey`s in the slot
# was five identities, and nothing could travel between them.
foot_keys=$(awk '/private var footSlot/,/^    }$/' "$WORK/composer.nc" | grep -c 'AgentWideKey(')
if [[ $foot_keys -ne 1 ]]; then
  print -u2 "  ✗ drift: the foot draws $foot_keys wide keys, expected ONE whose verb changes"
  exit 1
fi
guard_absent "no wide key is drawn outside the foot's one" "$WORK/composer.nc" \
      'AgentWideKey\(title: String\(localized: "(Ask|Send|Stop)"\)'
print "  ok   the foot draws one key and footVerb names it"

# ---- THE VERB IS WHATEVER IS AVAILABLE ----------------------------------
# A dim Send with nothing to send is the dead control §83 bans. At rest the
# slot carries Record — the voice-note capture path, a thing that really enters
# the corpus — which is also how the mic keeps its door without taking a key.
# The resting verb is the mic, and it is a CAPSULE like every other verb — a
# round mic beside the round destination keys read as a fourth destination.
guard "the resting verb is the mic, not a dead send" "$WORK/composer.flat" \
      'FootVerb\(glyph: "mic", tone: .ink'
# THERE IS A WAY BACK, AND IT IS VISIBLE (prd §581c amendment, reported in
# capitals: "THERE IS NO WAY TO GO BACK TO THE APP"). §581 deleted the ✕ and
# the chevron as duplicated exits and replaced them with a swipe that was
# described in a mockup caption and never built — so the risen agent had NO
# exit and the app was a trap. An invisible way out is indistinguishable from
# none, so BOTH halves are guarded: a control you can see, and the gesture.
guard "the surface has a visible way back" "$WORK/composer.flat" \
      'Image\(systemName: "chevron.down"\)'
guard "and a swipe that reaches the same verb" "$WORK/composer.flat" \
      'DragGesture\(minimumDistance: 24\)'
# STOPPING A DICTATION KEEPS NOTHING. The word `keep` promised the capture
# §581c retired, and it survived that retirement because the label lived in the
# foot while the behaviour lived in `commit`.
guard_absent "the stop-and-keep verb stays deleted" "$WORK/composer.nc" \
      'Stop and keep'
guard "a dictation ends in the field, asking nothing" "$WORK/composer.flat" \
      'private func endDictation\(\) \{'
guard_absent "the verb slot is never a circle" "$WORK/composer.nc" \
      '(AgentWideKey|FootVerb)\(.*compact: true'
guard "a live ask offers Stop" "$WORK/composer.nc" \
      'FootVerb\(title: String\(localized: "Stop"\)'
# ONE VERB, ALWAYS (prd §581 amendment). The device used to add a second round
# key for Find, which put four controls in the row that is meant to be read
# without looking. The foot holds exactly one wide verb per state — and that
# really does delete Find rather than move it, since Mac's "Find…" only ever
# raised the composer focused. Guarded so a fourth control cannot drift back
# in without the deletion being reconsidered on purpose.
guard_absent "Find is not a key in the foot" "$WORK/composer.nc" \
      '(AgentWideKey|FootVerb)\(glyph: "magnifyingglass"'
guard "the device's verb is Ask" "$WORK/composer.nc" \
      'FootVerb\(title: String\(localized: "Ask"\), tone: .tint\)'

# WHO ANSWERS IS SAID IN WORDS. Reported 2026-09-03: "you can't tell when you
# selected which agent" — a brand mark is opaque and full-bleed, so the lit
# key's fill survives only as a ring around it. Two independent things carry
# the selection now, and BOTH are guarded, because either alone is one
# refactor from leaving the control mute again.
guard "the foot names its destination" "$WORK/composer.nc" \
      'Text\(destinationLine\(now: tick.date\)\)'
# THE WAIT CLOCK IS DERIVED, NEVER STORED. `askWaitSeconds` is written once,
# by `closeWaitBeat`, when an ask SETTLES — so a live wait read it as nil and
# the counter sat on "0" for the whole minute (reported 2026-09-03).
guard "the line takes its ground from AskSubject, never its own words" \
      "$WORK/composer.nc" 'AskSubject.ground\(forAgent: nil'
# NO FLIP ON A TOGGLE (2026-09-03, user: "i don't like how the icons flip
# eihter, tit's too much"). `coinFlip` is for a mark that becomes the subject
# of a screen ONCE; on a row you tap to switch back and forth it fires every
# time, twice if you change your mind. The press already has a spring and a
# haptic, and the state is carried by the mark and by the line above it.
# NO RETRY ON A LIVE JOB (§580): a second identical job on an agent that can act
# can act twice.
# The foot draws ONE key and `footVerb` chooses what it says (prd §973), so
# the retry check reads both.
SLOT=$(awk '/private var footSlot/,/^    }$/' "$WORK/composer.nc"; \
       awk '/private var footVerb/,/^    }$/' "$WORK/composer.nc")
print -r -- "$SLOT" | grep -qiE 'retry|resend' \
  && { print -u2 "  ✗ drift: the foot offers a retry — a live job must never be re-sent"; exit 1 }
print "  ok   the foot offers no retry"

# ---- A STOP LEAVES NO TOMBSTONE (prd §580) ------------------------------
guard "stop and edit are one withdrawal with two answers about your words" \
      "$WORK/composer.nc" 'if keepingWords \{'
WITHDRAW=$(awk '/private func withdrawAsk/,/^    }$/' "$WORK/composer.nc")
print -r -- "$WITHDRAW" | grep -q 'Insight' \
  && { print -u2 "  ✗ drift: a withdrawal settles a card — the tombstone the user called weird"; exit 1 }
print "  ok   a withdrawal leaves no tombstone"

# ---- THE ANSWER IS THE SCREEN (prd §581) --------------------------------
# The question folds to a caption and the reply's first sentence takes the
# display rung. The user's verdict on every version before this one was that
# the text "blends into the question and bankr name" — three things in one
# voice with only size between them.
guard "the question is a caption, not a heading" "$WORK/composer.nc" \
      'AgentAskedCaption\(question:'
guard "a written reply is set rather than poured" "$WORK/composer.nc" \
      'AgentReply\.prose\(els\)'
# BOTH SIDES WEAR A BUBBLE, and the mirror is the point: the question trails,
# the reply leads. A lone bubble says somebody said this and not who.
guard "the reply sits in a bubble of its own" "$WORK/terminal.nc" \
      'Spacer\(minLength: DS.Space.s8\)'
guard "the question's bubble trails" "$WORK/terminal.nc" \
      'Spacer\(minLength: DS.Space.s6\)'
guard "the lead leads inside the bubble" "$WORK/terminal.nc" \
      'dsText\(.heading24\)'
guard "the rest steps down beneath it" "$WORK/terminal.nc" \
      'dsText\(.reading20\)'
# A DOCUMENT KEEPS ITS ROWS. `AgentReply.prose` recognises one shape and
# returns nil for everything else; a false positive would delete content.
guard "a document still renders through GenRender" "$WORK/composer.nc" \
      'GenRender\(id: "root", els: els\)'
guard "prose is recognised only as a lone Insight" "$WORK/reply.nc" \
      'only.comp == "Insight"'
guard "a growing document is never mistaken for prose" "$WORK/reply.nc" \
      'els.count == 2'

# ---- ONE ANSWER ON THE PAPER (prd §581a item 6) -------------------------
# The roll is retired. Reported on a device: "you can't tell what is history
# and what isn't" and "scrolling up is confusing to a user" — a settled answer
# and an earlier one were drawn identically, and the gesture that reached the
# stack was the gesture that reads one long answer. The paper holds one turn
# and the pager states WHERE you are, which is the fact the roll could not
# carry. No sheet either: a sheet over a surface that itself rose from a
# button reads as a stack of trays.
guard "the paper shows one turn" "$WORK/composer.nc" \
      'private var shownTurn: ConvoTurn\?'
guard "the pager says where you are, not just which way to go" "$WORK/composer.flat" \
      'Text\("\\\(index \+ 1\) of \\\(turns.count\)"\)'
guard "a new answer takes the paper back from history" "$WORK/composer.flat" \
      'onChange\(of: turns.count\) \{ _, _ in browsing = nil'
guard_absent "the dated roll does not return" "$WORK/composer.nc" \
      'AgentTurnDivider\('
guard_absent "no sheet of earlier questions returns" "$WORK/composer.nc" \
      'private var earlierSheet'

# ---- THE RETIRED CHROME STAYS RETIRED (prd §581) ------------------------
# Each of these was a part added to fix the chat, and together they were the
# confusion. A return needs an argument, not an omission.
for dead in draftCrown keptAskPills takeChips briefNav agentChoiceHeader \
            askWorking askConsole waitPaper sendPill lowerButton micButton \
            turnHeader turnDisc clockGreeting inputBar; do
  guard_absent "the retired $dead stays deleted" "$WORK/composer.nc" \
        "private (var|func) ${dead}[^A-Za-z0-9_]"
done
guard_absent "the 158pt deck stays deleted" "$WORK/composer.nc" \
      'AskDestinationRail\('
guard_absent "the ask capsule stays deleted" "$WORK/composer.nc" \
      'AskDestinationCapsule\('
[[ -e Casberi/Casberi/Shell/AskDestinationRail.swift ]] \
  && { print -u2 "  ✗ drift: the deck's file is back"; exit 1 }
[[ -e Casberi/Casberi/Shell/AskDestinationCapsule.swift ]] \
  && { print -u2 "  ✗ drift: the capsule's file is back"; exit 1 }
print "  ok   both retired picker files stay deleted"

# ---- THE BLUE GROUND IS GONE (prd §581) ---------------------------------
# §577 turned the whole surface `DS.tint` while a keyed ask was out; §577b
# pulled it back to the wait after "we really went overkill with all this
# blue". The one saturated block left is the armed verb, which is §563's budget
# spent on something you can act on.
guard_absent "nothing paints the surface blue" "$WORK/composer.nc" \
      'chrome.askOnTint = (now|true)'
# The flag itself went with the ask's blue ground (prd §1385): nothing reads or
# writes it, so there is no stale blue to clear.
guard_absent "the tint flag is gone with the blue ground (prd §1385)" \
      "$WORK/composer.nc" 'askOnTint'

print "  ok   AskDestination — assertions, mutations and drift guards"