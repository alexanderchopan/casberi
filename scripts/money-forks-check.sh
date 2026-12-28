#!/bin/zsh
# money-forks-check.sh — the public account's moves, made for real on private
# copies of Ethereum and Base with pretend money, nobody holding the phone:
# two sends, a swap, a sweep, a lend and its take-back, and a deposit into
# Privacy Pools; then Tacit's own moves, in the Tide Pool and Starfish. Each
# passes only when the copy's own balances say the money moved.
#
#   money-forks-check.sh [<simulator udid> [<Casberi.app>]]   the shared simulator, the newest build
#   ONLY=tacit money-forks-check.sh    Tacit's moves alone, no simulator
#   money-forks-check.sh --self-test
#
# It can't answer for Pimlico, a bridge or a private place's servers: those
# are docs/specs/phone-test-checklist.md. The app is opened once for the whole
# run, because opening it reads Alchemy.
set -uo pipefail
cd "$(dirname "$0")/.."
ETH=http://127.0.0.1:8545 BASE=http://127.0.0.1:8546
USDC=0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913   # Base
DAI=0x50c5725949A6F0c72E6C4a641F24049A917DB0Cb    # Base
AUSDC=0x4e65fE4DbA92790696d040ac24Aa414708F5c0AB  # Aave's USDC on Base
OTHER=0x7de2a10054fc3AAD8e352a84C2e95a45Ae6C6A66   # nobody's: made from a phrase. anvil's own accounts have forwarders on Ethereum

# moved <before> <after> up|down <at least>: whether a balance changed enough.
moved() { python3 -c 'import sys; b,a,w,n=int(sys.argv[1]),int(sys.argv[2]),sys.argv[3],int(sys.argv[4]); sys.exit(0 if (a-b if w=="up" else b-a)>=n else 1)' "$@"; }

# engine <words> <test> [<argument>]: one of Tacit's own tests, in a line, and
# the line that names what broke.
PASSED=0
engine() {
  local words=$1 out snap="" ok=0; shift
  # A test that moves the clock on leaves the next one's quotes out of date, so
  # each hands the copy back as it found it.
  [[ "${*[-1]}" == $ETH ]] && snap=$(cast rpc evm_snapshot --rpc-url $ETH 2>/dev/null | tr -d '"')
  if out=$(cd "${ENGINE:-tools/tacit-engine}" && node "$@" 2>&1); then ok=1; fi
  [[ -n $snap ]] && cast rpc evm_revert $snap --rpc-url $ETH >/dev/null 2>&1
  (( ok )) && { print -r -- "✓ $words"; (( ++PASSED )); return; }
  print -r -- "✗ $words:"; fail=1
  { grep -m1 -E '((receive|swap|tide)-fork|receive|Error): |✗ ' <<< "$out" || tail -n 3 <<< "$out"; } | cut -c1-240 | sed 's/^/  /'
}
# Tacit's money moved on the copy of Ethereum by its real contracts, then two
# reads of what is live. No proof, payment or link reaches Tacit's servers.
# What only those servers can do is not here: TAC made private or sent back, a
# farm, a private send, a link claimed. Settings › Tests has those.
tacit_all() {
  [[ -d tools/tacit-engine/node_modules ]] || { echo "✗ Tacit's moves not run: tools/tacit-engine has no node_modules (npm ci there)"; fail=1; return; }
  PASSED=0
  engine "Tide Pool: in, given back, out, and an address anyone can pay, in both pools" test/tide-fork.mjs $ETH
  engine "Starfish: an address any wallet can pay, in four tokens, and given back" test/receive-fork.mjs $ETH
  engine "Starfish: a swap inside it, in all six pairs" test/swap-fork.mjs $ETH
  engine "Starfish live: its room, and what Tacit's relay asks" test/receive.mjs --live
  engine "TAC on Bitcoin live: Tacit's set is the one Ethereum attests" test/btc-tac.mjs --live
  echo "Tacit: $PASSED of 5"
}

if [[ "${1:-}" == --self-test ]]; then
  bad=0
  moved 0 100000 up 100000 || { echo "✗ a send that landed was not seen"; bad=1; }
  moved 5 5 up 1 && { echo "✗ nothing moved and it passed"; bad=1; }
  moved 100 50 up 1 && { echo "✗ money that went the wrong way passed"; bad=1; }
  moved 100 50 down 50 || { echo "✗ a take-back was not seen"; bad=1; }
  moved 0 99999 up 100000 && { echo "✗ a send short of its amount passed"; bad=1; }
  T=$(mktemp -d); print -r -- "console.log('fine')" > $T/good.mjs
  print -r -- "console.log('one'); console.error('tide-fork: the share is gone'); process.exit(1)" > $T/broke.mjs
  fail=0; ENGINE=$T engine good good.mjs >/dev/null; (( fail )) && { echo "✗ a Tacit test that passed counts as failed"; bad=1; }
  fail=0; ENGINE=$T engine broke broke.mjs > $T/said; (( fail )) || { echo "✗ a Tacit test that failed passed"; bad=1; }
  grep -q "the share is gone" $T/said || { echo "✗ a Tacit test's failure is not named"; bad=1; }
  rm -rf $T
  (( bad )) || echo "✓ money-forks-check: every planted case caught"
  exit $bad
fi

if [[ "${ONLY:-}" == tacit ]]; then   # Tacit's moves alone: no simulator, no app
  trap 'scripts/money-forks.sh down' EXIT
  scripts/money-forks.sh up || exit 1
  fail=0; tacit_all; exit $fail
fi

U="${1:-$(scripts/sim-device.py)}"
APP="${2:-$(ls -dt ~/Library/Developer/Xcode/DerivedData/Casberi-*/Build/Products/Debug-iphonesimulator/Casberi.app 2>/dev/null | head -1)}"
[[ -n $U && -d $APP ]] || { echo "✗ no simulator, or no debug simulator build"; exit 1; }
"${0:A:h}/sim-turn.py" hold $$ "$U" || exit 1
xcrun simctl bootstatus "$U" -b >/dev/null 2>&1
# verify.sh leaves the shared simulator inside the demo, where the app makes no
# account and the run stopped at "the app made no account" (#693). So the run
# leaves the demo first, and puts it back on the way out.
WAS_DEMO=0
# Read from the app's own plist: `simctl spawn … defaults read` answers from the
# simulator's global domain, so it never saw the demo and no move ran (#693).
indemo() {
  local d; d=$(xcrun simctl get_app_container "$U" com.casberi.app data 2>/dev/null) || return 1
  [[ $(plutil -extract 'demo\.mode\.active' raw "$d/Library/Preferences/com.casberi.app.plist" 2>/dev/null) == true ]]
}
forget() { for k in "$@"; do xcrun simctl spawn "$U" defaults delete com.casberi.app "$k" >/dev/null 2>&1; done; }
SAID=""
finish() {
  [[ -n $SAID ]] && kill "$SAID" 2>/dev/null
  xcrun simctl terminate "$U" com.casberi.app >/dev/null 2>&1
  forget moneyForks moneyForksRun privateNetwork phoneTests phoneTests.other phoneTestsWalk phoneTestsWalkAfter phoneTestsWalkReady
  scripts/money-forks.sh down
  if (( WAS_DEMO )); then
    xcrun simctl launch "$U" com.casberi.app -onboarded YES -demoEnter YES >/dev/null 2>&1
    for i in {1..30}; do sleep 1; indemo && break; done
    sleep 5
    xcrun simctl terminate "$U" com.casberi.app >/dev/null 2>&1
    forget demoEnter
  fi
}
trap finish EXIT
scripts/money-forks.sh up || exit 1
xcrun simctl install "$U" "$APP" || exit 1
D=$(xcrun simctl get_app_container "$U" com.casberi.app data)
rm -f "$D/tmp/fork-next.txt"
if indemo; then
  WAS_DEMO=1
  xcrun simctl launch "$U" com.casberi.app -onboarded YES -demoExit 1 >/dev/null 2>&1
  for i in {1..30}; do sleep 1; indemo || break; done
  sleep 3
  xcrun simctl terminate "$U" com.casberi.app >/dev/null 2>&1
  forget demoExit
  indemo && { echo "✗ the simulator would not leave the demo, so the app can make no account"; exit 1; }
fi
SHOTS="${MONEY_FORKS_DIR:-${TMPDIR:-/tmp}/money-forks}"
# What the app says of each hold and send, printed for a move that failed:
# without it a hold that was never made and one that led nowhere look the same.
xcrun simctl spawn "$U" log stream --style compact --predicate 'process == "Casberi" AND (eventMessage BEGINSWITH "forkRun|" OR eventMessage BEGINSWITH "moveSign" OR eventMessage BEGINSWITH "moveSendDraft" OR eventMessage BEGINSWITH "movePreview|" OR eventMessage BEGINSWITH "moveClock|")' \
  > "$SHOTS/said.log" 2>/dev/null &
SAID=$!
PID=$(xcrun simctl launch "$U" com.casberi.app -onboarded YES -moneyForks YES -moneyForksRun YES -privateNetwork ethereum \
  -phoneTests YES -phoneTests.other $OTHER | awk '{print $2}')
[[ -n $PID ]] || { echo "✗ the app did not open"; exit 1; }

A=""
for i in {1..30}; do
  A=$(python3 -c 'import plistlib,sys; print(plistlib.load(open(sys.argv[1],"rb"))["yourAccount.address"])' \
    "$D/Library/Preferences/com.casberi.app.plist" 2>/dev/null) && break
  sleep 1
done
[[ -n $A ]] || { echo "✗ the app made no account"; exit 1; }
token() { cast call "$1" "balanceOf(address)(uint256)" "$2" --rpc-url $BASE | awk '{print $1}'; }
# A copy's first read of a contract is fetched and slow, so each is read, and
# paid in, until it answers. 0.5 DAI is for Sweep.
funded=0
for i in {1..5}; do
  scripts/money-forks.sh fund "$A" && cast rpc anvil_dealERC20 "$A" $DAI 0x6f05b59d3b20000 --rpc-url $BASE >/dev/null \
    && [[ $(token $DAI "$A") == 500000000000000000 && $(token $USDC "$A") == 50000000 ]] && { funded=1; break; }
  sleep 2
done
(( funded )) || { echo "✗ the copies took no pretend money: the public nodes behind them did not answer"; exit 1; }
fail=0
# try <test id> <up|down> <at least> <the balance's command...>
try() {
  local id=$1 way=$2 least=$3; shift 3
  # A read that got no answer is no balance: asked again, never counted.
  read_() { local v; v=$("$@" 2>/dev/null); [[ $v == <-> ]] && echo "$v"; }
  local before="" after=""
  for i in {1..20}; do before=$(read_ "$@") && break; sleep 2; done
  [[ -n $before ]] || { echo "✗ $id: not tried, the copy did not answer"; fail=1; return; }
  local from=$(( $(wc -l < "$SHOTS/said.log") + 1 ))
  echo "$id" > "$D/tmp/fork-next.txt"
  for i in {1..120}; do
    sleep 1; after=$(read_ "$@") || continue
    moved "$before" "$after" "$way" "$least" && { echo "✓ $id (${i}s)"; sleep 4; return; }
  done
  echo "✗ $id: the money did not move ($before, still ${after:-unread})"; fail=1
  # Addresses are cut to their tails: a finding can quote these lines.
  tail -n "+$from" "$SHOTS/said.log" | grep Casberi | sed -E 's/^[^)]*\) /  the app: /; s/0x[0-9a-fA-F]{36}([0-9a-fA-F]{4})/...\1/g' | cut -c1-200 | tail -12
  xcrun simctl io "$U" screenshot "$SHOTS/$id.png" >/dev/null 2>&1
  # What the app was doing: a test it never picked up means it froze.
  sample "$PID" 2 -file "$SHOTS/$id.sample.txt" >/dev/null 2>&1
  [[ -f "$D/tmp/fork-next.txt" ]] && echo "  the app never took it up: it is frozen, or gone ($SHOTS/$id.sample.txt)"
  rm -f "$D/tmp/fork-next.txt"
}
for t in $USDC $DAI $AUSDC; do token $t "$A" >/dev/null; done
sleep 8
usdc1() { cast call 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48 "balanceOf(address)(uint256)" "$1" --rpc-url $ETH | awk '{print $1}'; }
if [[ "${ONLY:-}" == pools ]]; then try pools-usdc down 10190000 usdc1 "$A"; exit $fail; fi
if [[ -n "${ONLY_LEND:-}" ]]; then   # `ONLY_LEND=5`: Earn alone, that many times
  for n in {1..$ONLY_LEND}; do try lend up 99000 token $AUSDC "$A"; try lend-back down 49000 token $AUSDC "$A"; (( fail )) && break; done
  exit $fail
fi
try send-base up 100000 token $USDC $OTHER
try send-eth up 70000000000000 cast balance $OTHER --rpc-url $ETH
try swap up 1000 token $USDC "$A"
try sweep down 400000000000000000 token $DAI "$A"
try lend up 99000 token $AUSDC "$A"
try lend-back down 49000 token $AUSDC "$A"
try pools-usdc down 10190000 usdc1 "$A"   # last: its proof takes about a minute

# **THE WALK (2026-12-23).** Every test in Settings › Tests opened in turn on
# the copies, nobody holding: here the account holds ETH, USDC and DAI on
# both networks, so a page can build the slip the real test account is too
# small for. `scripts/money-dry-run.sh --judge` reads how far each got.
# WALK=0 leaves it out.
if [[ "${WALK:-1}" != 0 ]]; then
  WAIT="${WALK_WAIT:-40}"
  xcrun simctl terminate "$U" com.casberi.app >/dev/null 2>&1
  scripts/money-forks.sh fund "$A" >/dev/null; cast rpc anvil_dealERC20 "$A" $DAI 0x6f05b59d3b20000 --rpc-url $BASE >/dev/null
  rm -f "$D/tmp/phone-test.txt" "$D/tmp/phone-test-slips.txt"
  PID=$(xcrun simctl launch "$U" com.casberi.app -onboarded YES -moneyForks YES -privateNetwork ethereum \
    -phoneTests YES -phoneTests.other $OTHER -phoneTestsWalk "$WAIT" -phoneTestsWalkAfter "${WALK_AFTER:-100}" -phoneTestsWalkReady YES | awk '{print $2}')
  for i in {1..3000}; do
    sleep 1
    [[ $(cat "$D/tmp/phone-test.txt" 2>/dev/null) == done ]] && break
    kill -0 "$PID" 2>/dev/null || { echo "✗ the walk: the app closed, after $(cat "$D/tmp/phone-test.txt" 2>/dev/null || echo nothing)"; fail=1; break; }
  done
  if [[ -f "$D/tmp/phone-test-slips.txt" ]]; then
    scripts/money-dry-run.sh --judge "$D/tmp/phone-test-slips.txt" pretend || fail=1
  else
    echo "✗ the walk wrote nothing down"; fail=1
  fi
fi

tacit_all
exit $fail
