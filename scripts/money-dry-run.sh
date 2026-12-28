#!/bin/zsh
# money-dry-run.sh — every way Casberi moves money, opened on the real
# networks with the test account and nobody holding: each test in Settings ›
# Tests opens its page filled in, and this reads how far the page got. A page
# that reaches a slip it could hold has asked its servers and been answered:
# the quote, the fee, the route. Nothing is held, signed or sent.
# A page builds no slip for money the account does not hold, so it covers
# only what the test account can pay for (MUST below); the rest is listed as
# not covered, with the word each page stopped at.
#
#   money-dry-run.sh [<simulator udid> [<Casberi.app>]]   the test account's simulator, the newest build
#   money-dry-run.sh --self-test
#
# It can't say the money lands: that is scripts/money-forks-check.sh for what
# the contracts decide, and scripts/money-real-run.sh for the rest.
set -uo pipefail
cd "$(dirname "$0")/.."
# The test account's own simulator ("Casberi Test Money"): its keys live
# nowhere else, so nothing here erases it or uninstalls the app.
HOME_SIM=E226A7C8-A81A-4017-B3A7-4DBB5E7D2CC8
WAIT="${DRY_WAIT:-40}"

# judge <slips file>: one line a test. "✓" reached a slip it could hold (or,
# for the two pages with no hold, opened); "–" is not covered, with the word
# the page stopped at; "✗" is a page that must reach its slip and did not.
judge() { python3 - "$1" "${2:-real}" <<'PY'
import sys
# What the test account can pay for today (USDC on Base alone, 2026-12-23):
# these must reach a slip. Add an id here when the account holds what it needs.
MUST = {"send-base", "limit", "lend"}
# On pretend money (`money-forks-check.sh`'s walk) the account holds ETH, USDC
# and DAI on both networks, so more pages must reach a slip.
# These seven did on 2026-12-23 with the Mac at a load of 200; Send and Swap
# had not filled by then, and the check's own moves answer for those.
if sys.argv[2] == "pretend":
    MUST = {"limit", "sweep", "pools-eth", "pools-usdc", "rail-in", "aztec-in", "lend"}
# No hold on the page the test opens: the person picks first. The foot's word there.
OPENS = {"handle": "Choose an address", "gift-card": "Choose a token"}
bad = ready = opened = 0
rows = [l.rstrip("\n").split("\t") for l in open(sys.argv[1]) if l.strip()]
seen = set()
for r in rows:
    if len(r) != 3:
        print(f"✗ a line this could not read: {r}"); bad += 1; continue
    tid, state, word = r
    seen.add(tid)
    if state == "ready": print(f"✓ {tid}: {word}"); ready += 1
    elif tid in MUST: print(f"✗ {tid}: no slip to hold ({state}: {word})"); bad += 1
    elif tid in OPENS and state == "asks" and word == OPENS[tid]: print(f"✓ {tid}: its page opened"); opened += 1
    elif tid in OPENS: print(f"✗ {tid}: its page did not open ({state}: {word})"); bad += 1
    else: print(f"– {tid}: not covered ({word})")
for tid in sorted((MUST | set(OPENS)) - seen):
    print(f"✗ {tid}: never opened"); bad += 1
print(f"Money pages: {ready} reached a slip, {opened} opened, {len(rows) - ready - opened - bad} not covered, {bad} failed")
sys.exit(1 if bad else 0)
PY
}

if [[ "${1:-}" == --self-test ]]; then
  T=$(mktemp -d); bad=0
  GOOD=("send-base\tready\tHold to send" "limit\tready\tHold to place" "lend\tready\tHold to deposit" "handle\tasks\tChoose an address" "gift-card\tasks\tChoose a token")
  plant() { printf '%b\n' "$@" > "$T/slips"; judge "$T/slips" >/dev/null; }
  plant $GOOD                                              || { echo "✗ a good run failed"; bad=1; }
  plant $GOOD "swap\tasks\tChoose a token"                 || { echo "✗ a page the account can't pay for read as a failure"; bad=1; }
  plant $GOOD[2,5] "send-base\tasks\tChoose a token"       && { echo "✗ a send with no slip passed"; bad=1; }
  plant $GOOD[2,5] "send-base\twaiting\tHold to send"      && { echo "✗ a slip that can't be held passed"; bad=1; }
  plant $GOOD[2,5]                                         && { echo "✗ a run that never opened Send passed"; bad=1; }
  plant $GOOD[1,4] "gift-card\tnone\t-"                    && { echo "✗ a page that did not open passed"; bad=1; }
  plant $GOOD "send-eth ready"                             && { echo "✗ a line it could not read passed"; bad=1; }
  : > "$T/slips"; judge "$T/slips" >/dev/null              && { echo "✗ an empty run passed"; bad=1; }
  PRETEND=("limit\tready\tHold to place" "sweep\tready\tHold to sweep" "pools-eth\tready\tHold to send" "pools-usdc\tready\tHold to send" "rail-in\tready\tHold to send" "aztec-in\tready\tHold to send" "lend\tready\tHold to deposit" "handle\tasks\tChoose an address" "gift-card\tasks\tChoose a token")
  printf '%b\n' $PRETEND > "$T/slips"; judge "$T/slips" pretend >/dev/null || { echo "✗ a good pretend walk failed"; bad=1; }
  printf '%b\n' $PRETEND[2,9] "limit\tasks\tChoose a token" > "$T/slips"; judge "$T/slips" pretend >/dev/null && { echo "✗ a pretend page with no slip passed"; bad=1; }
  printf '%b\n' $GOOD > "$T/slips"; judge "$T/slips" pretend >/dev/null && { echo "✗ a pretend walk missing its pages passed"; bad=1; }
  rm -rf "$T"
  (( bad )) || echo "✓ money-dry-run: every planted case caught"
  exit $bad
fi

# --judge <slips file> [pretend]: the verdict alone, for a walk made elsewhere.
if [[ "${1:-}" == --judge ]]; then judge "${2:?a slips file}" "${3:-real}"; exit $?; fi

U="${1:-$HOME_SIM}"
APP="${2:-$(ls -dt ~/Library/Developer/Xcode/DerivedData/Casberi-*/Build/Products/Debug-iphonesimulator/Casberi.app 2>/dev/null | head -1)}"
[[ -d $APP ]] || { echo "✗ no debug simulator build"; exit 1; }
WAS_OFF=0
"${0:A:h}/sim-turn.py" hold $$ "$U" || exit 1
xcrun simctl list devices | grep "$U" | grep -q Booted || { WAS_OFF=1; xcrun simctl boot "$U" || exit 1; }
xcrun simctl bootstatus "$U" -b >/dev/null 2>&1
finish() {
  xcrun simctl terminate "$U" com.casberi.app >/dev/null 2>&1
  for k in phoneTests phoneTestsWalk phoneTestsWalkAfter phoneTestsWalkReady phoneTests.other privateNetwork liveChains; do xcrun simctl spawn "$U" defaults delete com.casberi.app $k >/dev/null 2>&1; done
  (( WAS_OFF )) && xcrun simctl shutdown "$U" >/dev/null 2>&1
}
trap finish EXIT
xcrun simctl terminate "$U" com.casberi.app >/dev/null 2>&1
# Installed over the one there: the account and its keys stay.
xcrun simctl install "$U" "$APP" || exit 1
D=$(xcrun simctl get_app_container "$U" com.casberi.app data)
rm -f "$D/tmp/phone-test.txt" "$D/tmp/phone-test-slips.txt"
# A debug simulator build reads no chain unless told to (`-liveChains`), and
# the first reading of what the account holds took 79 s here (2026-12-23): a
# page fills only once that is in, so the walk starts after it
# (`-phoneTestsWalkAfter`). A page that reaches its slip is left at once
# (`-phoneTestsWalkReady`); the rest get WAIT seconds.
# An address to send to, so the sends can open: nobody's, and nothing is sent.
PID=$(xcrun simctl launch "$U" com.casberi.app -onboarded YES -liveChains YES -phoneTests YES -phoneTestsWalk "$WAIT" -phoneTestsWalkAfter "${DRY_AFTER:-100}" -phoneTestsWalkReady YES -privateNetwork ethereum \
  -phoneTests.other 0x7de2a10054fc3AAD8e352a84C2e95a45Ae6C6A66 | awk '{print $2}')
[[ -n $PID ]] || { echo "✗ the app did not open"; exit 1; }
# Each test stays open WAIT seconds; a minute a test is the most it is given.
for i in {1..3000}; do
  sleep 1
  [[ $(cat "$D/tmp/phone-test.txt" 2>/dev/null) == done ]] && break
  kill -0 "$PID" 2>/dev/null \
    || { echo "✗ the app closed part-way, after $(cat "$D/tmp/phone-test.txt" 2>/dev/null || echo nothing)"; break; }
done
[[ -f "$D/tmp/phone-test-slips.txt" ]] || { echo "✗ the walk wrote nothing down"; exit 1; }
judge "$D/tmp/phone-test-slips.txt"; fail=$?
[[ $(cat "$D/tmp/phone-test.txt" 2>/dev/null) == done ]] || { echo "✗ the walk did not finish"; fail=1; }
exit $fail
