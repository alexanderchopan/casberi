#!/bin/zsh
# money-forks-check.sh — every kind of transaction on the Tests page, nobody
# holding the phone, no real money. Three ways, the strongest each can have:
#   moved      on private copies of Ethereum, Base and Robinhood: it passes only
#              when the copy's own balances say the money moved
#   rehearsed  in the app, filled, held and followed to its last words, with a
#              stand-in for a private place's servers (`MoneyRehearsal`)
#   opened     its page alone, by the walk: what follows is another company's
# A kind none of them can answer is named in BYHAND, with why.
# Then Tacit's own contracts, in the Tide Pool and Starfish, on a copy.
#
#   money-forks-check.sh [<simulator udid> [<Casberi.app>]]   the shared simulator, the newest build
#   ONLY=tacit money-forks-check.sh    Tacit's moves alone, no simulator
#   ONLY=rehearse money-forks-check.sh   the rehearsed ones alone
#   ONLY=across money-forks-check.sh    the swap to another network alone
#   ONLY=send money-forks-check.sh      the first send on Base alone: paid in while the app is already open
#   ONLY=run money-forks-check.sh   money-real-run.sh itself, on pretend money
#   ONLY=open:<id>,<id> money-forks-check.sh   those pages alone, opened and not held
#   money-forks-check.sh --self-test
#
# It can't answer for Pimlico, a bridge or a private place's servers: those
# are docs/specs/phone-test-checklist.md. The app is opened once for the whole
# run, because opening it reads Alchemy.
set -uo pipefail
cd "$(dirname "$0")/.."
ETH=http://127.0.0.1:8545 BASE=http://127.0.0.1:8546 ROBIN=http://127.0.0.1:8548
USDC=0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913   # Base
DAI=0x50c5725949A6F0c72E6C4a641F24049A917DB0Cb    # Base
AUSDC=0x4e65fE4DbA92790696d040ac24Aa414708F5c0AB  # Aave's USDC on Base
TAC=0xa1313eb9f3a445606d9583bcac3ebeb56a858279    # Ethereum
OTHER=0x7de2a10054fc3AAD8e352a84C2e95a45Ae6C6A66   # nobody's: made from a phrase. anvil's own accounts have forwarders on Ethereum

# Another company takes these from here (Peer, Bitrefill): the walk opens their
# pages, and an order or a payment to a stranger is made by hand.
OPENED="handle gift-card"
# Real money alone answers these: a private deposit or send that crosses by
# Across, a tag zk.money pays out, and AZTEC Olla holds for about a day. The
# walk still opens their pages. The top-up is the swap the nightly makes, the
# other way round.
BYHAND="top-up pools-base pools-away pools-tag olla-claim"

# moved <before> <after> up|down <at least>: whether a balance changed enough.
moved() { python3 -c 'import sys; b,a,w,n=int(sys.argv[1]),int(sys.argv[2]),sys.argv[3],int(sys.argv[4]); sys.exit(0 if (a-b if w=="up" else b-a)>=n else 1)' "$@"; }

# node_refused <the app's lines>: whether the app said the copy's own node turned
# the move away. A cold copy asks a public node for all it reads, and the first
# move can run into that node's limit, or ask for a block it has since dropped:
# the check's node, not the app.
node_refused() { grep -qE 'moveSign: failed .*(HTTP error 429|Rate limit|Max retries exceeded|did not answer|historical state [0-9a-f]+)' <<< "$1"; }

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
# farm, a private send, a link claimed. Those are rehearsed in the app below,
# and done for real from Settings › Tests.
tacit_all() {
  [[ -d tools/tacit-engine/node_modules ]] || { echo "✗ Tacit's moves not run: tools/tacit-engine has no node_modules (npm ci there)"; fail=1; return; }
  PASSED=0
  engine "Tide Pool: in, given back, out, and an address anyone can pay, in both pools" test/tide-fork.mjs $ETH
  engine "Starfish: deposits from an account, ETH, bought with ETH, your own DAI and your own TAC" test/deposit-fork.mjs $ETH
  engine "Starfish: an address any wallet can pay, in four tokens, and given back" test/receive-fork.mjs $ETH
  engine "Starfish: a swap inside it, in all six pairs, and one the relay brings in" test/swap-fork.mjs $ETH
  engine "Starfish: taken out as another token, at the address named" test/out-fork.mjs $ETH
  engine "Starfish live: its room, and what Tacit's relay asks" test/receive.mjs --live
  engine "TAC on Bitcoin live: Tacit's set is the one Ethereum attests" test/btc-tac.mjs --live
  echo "Tacit: $PASSED of 7"
}

# A backup worth putting back: the app keeps hundreds of settings, never a few.
whole() { (( $(plutil -p "$1" 2>/dev/null | grep -c '^  "') > 5 )) }

if [[ "${1:-}" == --self-test ]]; then
  bad=0
  moved 0 100000 up 100000 || { echo "✗ a send that landed was not seen"; bad=1; }
  moved 5 5 up 1 && { echo "✗ nothing moved and it passed"; bad=1; }
  moved 100 50 up 1 && { echo "✗ money that went the wrong way passed"; bad=1; }
  moved 100 50 down 50 || { echo "✗ a take-back was not seen"; bad=1; }
  moved 0 99999 up 100000 && { echo "✗ a send short of its amount passed"; bad=1; }
  node_refused "Casberi: moveSign: failed failed to get account: Max retries exceeded HTTP error 429 with body" || { echo "✗ a node over its limit was not seen"; bad=1; }
  node_refused "Casberi: moveSign: failed Base did not answer" || { echo "✗ a node that did not answer was not seen"; bad=1; }
  node_refused "Casberi: moveSign: failed failed to get storage for 0x00 at 3: server returned an error response: error code -32000: historical state f210801c3bb2609d3fb0b210b4e5d3c5" || { echo "✗ a node that dropped an old block was not seen"; bad=1; }
  node_refused "Casberi: moveSign: failed the simulation reverted" && { echo "✗ the app's own failure was taken for the node's"; bad=1; }
  node_refused "Casberi: moveClock| Base | not sent | 11s" && { echo "✗ a move that says no cause would be tried again"; bad=1; }
  T=$(mktemp -d); print -r -- "console.log('fine')" > $T/good.mjs
  print -r -- "console.log('one'); console.error('tide-fork: the share is gone'); process.exit(1)" > $T/broke.mjs
  fail=0; ENGINE=$T engine good good.mjs >/dev/null; (( fail )) && { echo "✗ a Tacit test that passed counts as failed"; bad=1; }
  fail=0; ENGINE=$T engine broke broke.mjs > $T/said; (( fail )) || { echo "✗ a Tacit test that failed passed"; bad=1; }
  grep -q "the share is gone" $T/said || { echo "✗ a Tacit test's failure is not named"; bad=1; }
  rm -rf $T
  # What the Tests list leaves out because this moves it, this must move.
  unmoved() { python3 - "$1" "$2" <<'PY'
import re, sys
listed = re.search(r'static let nightly: Set<String> = \[(.*?)\]', open(sys.argv[1]).read(), re.S)
if not listed: sys.exit("no nightly list in PhoneTests")
script = open(sys.argv[2]).read()
moved = set(re.findall(r'\btry ([a-z-]+) (?:up|down)', script))
for test, ids in {"deposit-fork.mjs": ["sf-eth", "sf-buy"], "receive-fork.mjs": ["sf-in"]}.items():
    if re.search(r'engine "[^"]*" test/' + test, script): moved |= set(ids)
left = sorted(set(re.findall(r'"([a-z-]+)"', listed.group(1))) - moved)
if left: sys.exit("not on the phone and not moved here: " + ", ".join(left))
PY
  }
  L=Casberi/Casberi/Shell/PhoneTests.swift; P=$(mktemp)
  unmoved $L scripts/money-forks-check.sh || { echo "✗ a test left off the phone's list is not run here"; bad=1; }
  grep -v 'try send-eth up' scripts/money-forks-check.sh > $P
  unmoved $L $P 2>/dev/null && { echo "✗ a move dropped from this run was not missed"; bad=1; }
  # Every kind on the Tests page has its line here, by one of the three ways or by hand.
  uncovered() { python3 - "$1" "$2" <<'PY'
import re, sys
kinds = set(re.findall(r'Test\(id: "([a-z-]+)"', open(sys.argv[1]).read()))
if len(kinds) < 40: sys.exit("the Tests page could not be read")
script = open(sys.argv[2]).read()
has = set(re.findall(r'\btry ([a-z-]+) (?:up|down)', script)) | set(re.findall(r'^\s*rehearsed ([a-z-]+) "', script, re.M))
for ids in re.findall(r'^\s*for id in ([a-z -]+); do rehearsed', script, re.M): has |= set(ids.split())
for ids in re.findall(r'^(?:OPENED|BYHAND)="([a-z -]+)"', script, re.M): has |= set(ids.split())
left = sorted(kinds - has)
if left: sys.exit("no line for: " + ", ".join(left))
PY
  }
  uncovered $L scripts/money-forks-check.sh || { echo "✗ a kind of transaction has no line here"; bad=1; }
  grep -v 'rehearsed sf-pay' scripts/money-forks-check.sh > $P
  uncovered $L $P 2>/dev/null && { echo "✗ a rehearsed kind dropped from this run was not missed"; bad=1; }
  grep -v '^OPENED=' scripts/money-forks-check.sh > $P
  uncovered $L $P 2>/dev/null && { echo "✗ a kind only opened, dropped, was not missed"; bad=1; }
  grep -v '^BYHAND=' scripts/money-forks-check.sh > $P
  uncovered $L $P 2>/dev/null && { echo "✗ a kind done by hand, dropped, was not missed"; bad=1; }
  rm -f $P; P=$(mktemp)
  plutil -create xml1 $P >/dev/null; whole $P && { echo "✗ an empty backup of the app's settings would be put back"; bad=1; }
  for k in a b c d e f; do plutil -insert $k -string x $P; done
  whole $P || { echo "✗ a real backup of the app's settings was refused"; bad=1; }
  rm -f $P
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
# The app's own settings, by path: the bare name is the simulator's domain,
# which the app never writes to. A backup read there was empty.
own() { echo "$(xcrun simctl get_app_container "$U" com.casberi.app data)/Library/Preferences/com.casberi.app"; }
forget() { local o=$(own); for k in "$@"; do xcrun simctl spawn "$U" defaults delete "$o" "$k" >/dev/null 2>&1; done; }
SAID="" KEPT=""
# A rehearsal leaves balances, contacts and moves that never were: what the app
# kept before it is written down, and put back after.
put_back() {
  [[ -n $KEPT ]] || return
  local o=$(own)
  xcrun simctl spawn "$U" defaults delete "$o" >/dev/null 2>&1
  xcrun simctl spawn "$U" defaults import "$o" "$KEPT" || echo "✗ the simulator's own settings were not put back ($KEPT)"
  rm -rf "$D/Library/Application Support/StarfishSpends/localrehearsal"
  KEPT=""
}
finish() {
  [[ -n $SAID ]] && kill "$SAID" 2>/dev/null
  xcrun simctl terminate "$U" com.casberi.app >/dev/null 2>&1
  put_back
  forget moneyForks moneyForksRun moneyRehearse privateNetwork phoneTests phoneTests.other phoneTestsWalk phoneTestsWalkAfter phoneTestsWalkReady phoneTestsWalkOnly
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
xcrun simctl spawn "$U" log stream --style compact --predicate 'process == "Casberi" AND (eventMessage BEGINSWITH "forkRun|" OR eventMessage BEGINSWITH "phoneTests|" OR eventMessage BEGINSWITH "moneyRehearsal|" OR eventMessage BEGINSWITH "moveSign" OR eventMessage BEGINSWITH "moveSendDraft" OR eventMessage BEGINSWITH "moveDraft" OR eventMessage BEGINSWITH "movePreview|" OR eventMessage BEGINSWITH "moveClock|")' \
  > "$SHOTS/said.log" 2>/dev/null &
SAID=$!
open_app() {
  PID=$(xcrun simctl launch "$U" com.casberi.app -onboarded YES -moneyForks YES -moneyForksRun YES -privateNetwork ethereum \
    -phoneTests YES -phoneTests.other $OTHER | awk '{print $2}')
}
open_app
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
# A move the copy's node refused is tried once more, and says so; any other
# failure stands the first time.
MOVED=0
try() {
  local id=$1 way=$2 least=$3 again=${AGAIN:-0}; shift 3
  # A read that got no answer is no balance: asked again, never counted.
  read_() { local v; v=$("$@" 2>/dev/null); [[ $v == <-> ]] && echo "$v"; }
  local before="" after=""
  for i in {1..20}; do before=$(read_ "$@") && break; sleep 2; done
  [[ -n $before ]] || { echo "✗ $id: not tried, the copy did not answer"; fail=1; return; }
  local from=$(( $(wc -l < "$SHOTS/said.log") + 1 ))
  echo "$id" > "$D/tmp/fork-next.txt"
  for i in {1..240}; do   # a cold copy can take a minute to check a move, a proof another
    sleep 1; after=$(read_ "$@") || continue
    moved "$before" "$after" "$way" "$least" && { echo "✓ $id (${i}s)"; (( ++MOVED )); sleep 4; return; }
  done
  if (( ! again )) && node_refused "$(tail -n "+$from" "$SHOTS/said.log")"; then
    echo "  $id: the node behind the copy refused it; once more"
    rm -f "$D/tmp/fork-next.txt"
    xcrun simctl terminate "$U" com.casberi.app >/dev/null 2>&1; open_app; sleep 60   # its limit is by the minute
    AGAIN=1 try "$id" "$way" "$least" "$@"; return
  fi
  echo "✗ $id: the money did not move ($before, still ${after:-unread})"; fail=1
  # Addresses are cut to their tails: a finding can quote these lines.
  tail -n "+$from" "$SHOTS/said.log" | grep Casberi | sed -E 's/^[^)]*\) /  the app: /; s/0x[0-9a-fA-F]{36}([0-9a-fA-F]{4})/...\1/g' | cut -c1-200 | tail -12
  xcrun simctl io "$U" screenshot "$SHOTS/$id.png" >/dev/null 2>&1
  # What the app was doing: a test it never picked up means it froze.
  sample "$PID" 2 -file "$SHOTS/$id.sample.txt" >/dev/null 2>&1
  [[ -f "$D/tmp/fork-next.txt" ]] && echo "  the app never took it up: it is frozen, or gone ($SHOTS/$id.sample.txt)"
  rm -f "$D/tmp/fork-next.txt"
  # The page that failed is still up, and closing it can take the next one with it.
  xcrun simctl terminate "$U" com.casberi.app >/dev/null 2>&1; open_app; sleep 20
}
for t in $USDC $DAI $AUSDC; do token $t "$A" >/dev/null; done
sleep 8
usdc1() { cast call 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48 "balanceOf(address)(uint256)" "$1" --rpc-url $ETH | awk '{print $1}'; }
if [[ "${ONLY:-}" == pools ]]; then try pools-usdc down 10190000 usdc1 "$A"; exit $fail; fi
if [[ "${ONLY:-}" == send ]]; then try send-base up 100000 token $USDC $OTHER; exit $fail; fi
if [[ "${ONLY:-}" == across ]]; then try swap-across down 3400000000000000 cast balance "$A" --rpc-url $BASE; exit $fail; fi
allowed() { cast call "$1" "allowance(address,address)(uint256)" "$2" "$3" --rpc-url $BASE | awk '{print $1}'; }
eth1() { cast balance "$1" --rpc-url $ETH; }
# Railgun's page picks the token: what the account holds in all, in hundredths of a cent, ETH at about 3,000 dollars.
spent1() { local e u; e=$(eth1 "$1") && u=$(usdc1 "$1") && python3 -c 'import sys; print(int(sys.argv[1])*3000//10**14 + int(sys.argv[2])//100)' "$e" "$u"; }
private_in() { try pools-eth down 4100000000000000 eth1 "$A"; try aztec-in down 160000 usdc1 "$A"; try rail-in down 2000 spent1 "$A"; }
AZTEC=0xa27ec0006e59f245217ff08cd52a7e8b169e62d2; STAZTEC=0x5d422936ce2636f8a890cd73ac01e7f1523d20ca
held1() { cast call "$1" "balanceOf(address)(uint256)" "$2" --rpc-url $ETH | awk '{print $1}'; }
earn_olla() {
  cast rpc anvil_dealERC20 "$A" $AZTEC 0x3635c9adc5dea00000 --rpc-url $ETH >/dev/null || { echo "✗ olla: no pretend AZTEC could be made"; fail=1; return; }
  try olla up 100000000000000000000 held1 $STAZTEC "$A"
  try olla-back down 100000000000000000000 held1 $STAZTEC "$A"
}
if [[ "${ONLY:-}" == new ]]; then earn_olla; private_in; exit $fail; fi   # these five alone
if [[ -n "${ONLY_LEND:-}" ]]; then   # `ONLY_LEND=5`: Earn alone, that many times
  for n in {1..$ONLY_LEND}; do try lend up 99000 token $AUSDC "$A"; try lend-back down 49000 token $AUSDC "$A"; (( fail )) && break; done
  exit $fail
fi
# **REHEARSED: WHAT ONLY LIVE SERVERS CAN DO.** The app's own pages, holds,
# rows and notices, with a stand-in answering for the private place's servers
# (`MoneyRehearsal`). It says the app works; it says nothing of the place.
# rehearsed <test id> <words the app must say>
rehearsed() {
  local id=$1 want=$2 from=$(( $(wc -l < "$SHOTS/said.log") + 1 )) line=""
  echo "$id" > "$D/tmp/fork-next.txt"
  for i in {1..60}; do
    sleep 1
    # The words looked for may come before the page's own last ones.
    line=$(tail -n "+$from" "$SHOTS/said.log" | grep -oE "phoneTests\| $id \| (opened|failed) \| .*" | grep -v '| -$')
    line=$({ grep -F -- "$want" <<< "$line"; grep "| failed |" <<< "$line" } | tail -1 || true)
    [[ -n $line ]] && break
  done
  if [[ $line == *"| opened |"*"$want"* ]]; then echo "✓ $id, rehearsed (${i}s): ${line##*| }"; (( ++REHEARSED )); sleep 4; return; fi
  echo "✗ $id, rehearsed: ${line:-the app never said how it went}"; fail=1
  tail -n "+$from" "$SHOTS/said.log" | grep Casberi | sed -E 's/^[^)]*\) /  the app: /; s/0x[0-9a-fA-F]{36}([0-9a-fA-F]{4})/...\1/g' | cut -c1-200 | tail -12
  xcrun simctl io "$U" screenshot "$SHOTS/$id.png" >/dev/null 2>&1
  rm -f "$D/tmp/fork-next.txt"
  xcrun simctl terminate "$U" com.casberi.app >/dev/null 2>&1; open_rehearsal
}
REHEARSED=0
SIGNER=0x2c7536e3605d9c16a7a3d7b1898e529396a65c23   # nobody's: the sample co-signer
open_rehearsal() {
  local from=$(( $(wc -l < "$SHOTS/said.log") + 1 ))
  PID=$(xcrun simctl launch "$U" com.casberi.app -onboarded YES -moneyForks YES -moneyForksRun YES -moneyRehearse YES -privateNetwork ethereum \
    -yourAccount.coSigners "($SIGNER)" -phoneTests YES -phoneTests.other $OTHER | awk '{print $2}')
  for i in {1..90}; do sleep 1; tail -n "+$from" "$SHOTS/said.log" | grep -q "moneyRehearsal| ready" && { sleep 20; return; }; done
  echo "✗ the rehearsal did not open"; fail=1
}
rehearse_all() {
  xcrun simctl terminate "$U" com.casberi.app >/dev/null 2>&1; sleep 1
  local k="$SHOTS/before-rehearsal.plist" o=$(own)
  xcrun simctl spawn "$U" defaults export "$o" "$k"
  # An empty backup put back would wipe the app's settings: nothing starts on one.
  whole "$k" || { echo "✗ the app's settings could not be kept, so nothing was rehearsed"; fail=1; return; }
  KEPT="$k"
  # Nothing an earlier run left may stand in for this one's moves.
  forget $(plutil -p "$k" | sed -n 's/^  "\(tacit\.[^"]*\)" =>.*/\1/p')
  # TAC goes in as a plain send, so that half is made for real on the copy.
  cast rpc anvil_dealERC20 "$A" $TAC 0x8ac7230489e80000 --rpc-url $ETH >/dev/null || echo "  no pretend TAC could be made"
  open_rehearsal
  rehearsed sf-usdc "is in Starfish"
  rehearsed sf-tac "is in Starfish"
  rehearsed sf-eth "is in Starfish"
  rehearsed sf-buy "is in Starfish"
  rehearsed sf-out "left Starfish for your account"
  rehearsed sf-out-as "as USDC"
  rehearsed sf-out-to "left Starfish for"
  rehearsed sf-pay "sent privately"
  rehearsed sf-name "sent privately"
  rehearsed sf-link "link can be claimed"
  rehearsed sf-back "page finished"
  rehearsed sf-force "page finished"
  rehearsed sf-swap "Swapped"
  rehearsed sf-in "is in Starfish"
  rehearsed sf-move "moved into Starfish"
  rehearsed tide-in "is in the Tide Pool"
  rehearsed tide-out "is back in your account"
  rehearsed tacit-in "TAC is private"
  rehearsed tacit-out "TAC is public again"
  rehearsed tacit-pay "TAC sent privately"
  rehearsed tacit-swap "page finished"
  rehearsed tacit-join "page finished"
  rehearsed tacit-claim "page finished"
  rehearsed tacit-leave "page finished"
  for id in pools-link pools-send pools-swap rail-send rail-pay rail-swap rail-back aztec-out aztec-pay; do rehearsed $id "page finished"; done
  echo "Rehearsed: $REHEARSED of 33"
  xcrun simctl terminate "$U" com.casberi.app >/dev/null 2>&1; put_back
}
# `ONLY=run`: the real-money run's own script on these copies, in the rows a copy
# can answer. It makes the same holds and reads the same balances.
if [[ "${ONLY:-}" == run ]]; then
  RUN_PRETEND=1 RUN_SIM="$U" RUN_ACCOUNT="$A" BASE_RPC=$BASE ETH_RPC=$ETH OTHER=$OTHER RUN_AFTER="${RUN_AFTER:-45}" \
    scripts/money-real-run.sh ${=RUN_ROWS:-send-base top-up swap lend lend-back limit swap-across pools-eth pools-base aztec-in rail-in}
  exit $?
fi
if [[ "${ONLY:-}" == rehearse ]]; then rehearse_all; exit $fail; fi
# `ONLY=open:pools-base,pools-away`: those pages alone, with pretend money in the
# account, and how far each got. Nothing is held.
if [[ "${ONLY:-}" == open:* ]]; then
  ids=${ONLY#open:}
  xcrun simctl terminate "$U" com.casberi.app >/dev/null 2>&1; rm -f "$D/tmp/phone-test.txt" "$D/tmp/phone-test-slips.txt"
  PID=$(xcrun simctl launch "$U" com.casberi.app -onboarded YES -moneyForks YES -privateNetwork ethereum -phoneTests YES -phoneTests.other $OTHER \
    -phoneTestsWalk "${WALK_WAIT:-60}" -phoneTestsWalkAfter "${WALK_AFTER:-45}" -phoneTestsWalkReady YES -phoneTestsWalkOnly "$ids" | awk '{print $2}')
  for i in {1..600}; do
    sleep 1; [[ $(cat "$D/tmp/phone-test.txt" 2>/dev/null) == done ]] && break
    kill -0 "$PID" 2>/dev/null || { echo "✗ the app closed part-way"; fail=1; break; }
    xcrun simctl io "$U" screenshot "$SHOTS/open-$(( i / 10 )).png" >/dev/null 2>&1
  done
  cat "$D/tmp/phone-test-slips.txt"; echo
  [[ $(grep -c "	ready	" "$D/tmp/phone-test-slips.txt") == $(( $(tr -cd , <<< "$ids" | wc -c) + 1 )) ]] || fail=1
  exit $fail
fi
try send-base up 100000 token $USDC $OTHER
try send-eth up 70000000000000 cast balance $OTHER --rpc-url $ETH
try swap up 1000 token $USDC "$A"
try swap-across down 3400000000000000 cast balance "$A" --rpc-url $BASE
try limit up 99000 allowed $USDC "$A" 0xC92E8bdf79f0507f65a392b0ab4667716BFE0110   # CoW's relayer may take it; no order reaches CoW
try send-robinhood up 70000000000000 cast balance $OTHER --rpc-url $ROBIN
try sweep down 400000000000000000 token $DAI "$A"
try lend up 99000 token $AUSDC "$A"
try lend-back down 49000 token $AUSDC "$A"
earn_olla
private_in
try pools-usdc down 10190000 usdc1 "$A"   # last: its proof takes about a minute
echo "Money moves: $MOVED of 15"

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

rehearse_all

# New copies: the walk leaves the old ones an hour behind, and Tacit's prices are good for less.
scripts/money-forks.sh up || exit 1
tacit_all
exit $fail
