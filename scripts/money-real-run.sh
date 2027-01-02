#!/bin/zsh
# money-real-run.sh — the moves in Settings › Tests made for real by the
# throwaway test account, nobody holding. It is what private copies of the
# networks can't answer for: the real bundler, the bridge, and the private
# places' own servers.
#
#   money-real-run.sh              the rows not passed yet, or changed since
#   money-real-run.sh <id> ...     these, whatever was passed before
#   money-real-run.sh --all        every row
#   money-real-run.sh --list       what would run, and what it needs; no money moves
#   money-real-run.sh --self-test
#
# REAL MONEY: A PERSON STARTS IT. Never a nightly, a hook or an agent. It runs
# on the test account's own simulator ("Casberi Test Money"), the app refuses
# to hold for any other account (`PhoneTests.realRun`), and each row's amount
# has a most it may reach (`PhoneTestLeast.refusal`). MOST=<dollars> is the most
# that may leave its public balance in one run, 15 unless said; what goes into a
# private place counts, though it is still the account's.
#
# It stops at the first move that was held and never seen to end, and does not
# make that one again unless it is named: the money may have gone. A row that
# is only not ready yet (a private deposit takes a while) is passed over at
# once where the app knows, and tried again at the end: when it said it would
# be ready, if that is inside LATER minutes of the run's last move (45 unless
# said). What is still not ready is left for the next run.
#
# APP=<Casberi.app> skips the build. OTHER=<address> is where the dime goes;
# unset, an address nobody holds. What leaves a private place comes back to the
# test account.
set -uo pipefail
cd "$(dirname "$0")/.."
U="${RUN_SIM:-E226A7C8-A81A-4017-B3A7-4DBB5E7D2CC8}"
A="${RUN_ACCOUNT:-0x23cd62DA9098cA5C53f28Fe5168d42f9eA5E529a}"
BASE="${BASE_RPC:-https://mainnet.base.org}"
ETH="${ETH_RPC:-https://ethereum.reth.rs/rpc}"
USDC=0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913    # Base
USDC1=0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48   # Ethereum
AUSDC=0x4e65fE4DbA92790696d040ac24Aa414708F5c0AB
OTHER="${OTHER:-0x7de2a10054fc3AAD8e352a84C2e95a45Ae6C6A66}"
# `money-forks-check.sh` with ONLY=run sets this: the same rows on this Mac's
# own copies, with pretend money. Only ever those copies.
PRETEND="${RUN_PRETEND:-}"
if [[ -n $PRETEND && ( $BASE != http://127.0.0.1:* || $ETH != http://127.0.0.1:* ) ]]; then echo "✗ a pretend run reads this Mac's copies only"; exit 2; fi
MOST="${MOST:-15}"
KEPT="${RUN_KEPT:-$HOME/Library/Application Support/Casberi money run}"

# id | what says it passed | up or down | the least | seconds to wait | what it needs | where it sends
# What says it: `<network>:<token or eth>:<me|other>` is a balance read off the
# chain; `orders` is CoW's own list; `app` is the app saying its steps ended.
# In order: a place is filled before the rows that spend from it, and Privacy
# Pools takes money from Base only once it has had a deposit from Ethereum.
# That row is last, because Across refuses it when Ethereum is dear.
ROWS=(
  "send-base|base:$USDC:other|up|100000|180|base:$USDC:150000|other"
  "top-up|base:eth:me|up|500000000000000|180|base:$USDC:2050000|"
  "swap|base:$USDC:me|up|1000|180|base:eth:80000000000000|"
  "lend|base:$AUSDC:me|up|99000|180|base:$USDC:150000|"
  "lend-back|base:$AUSDC:me|down|49000|180|base:$AUSDC:50000|"
  "limit|orders|up|1|180|base:$USDC:150000|"
  "swap-across|eth:$USDC1:me|up|900000|900|base:eth:1000000000000000|"
  "pools-eth|eth:eth:me|down|4000000000000000|900|eth:eth:4700000000000000|"
  "aztec-in|eth:$USDC1:me|down|160000|900|eth:$USDC1:160000|"
  "aztec-out|app|||900||me"
  "pools-send|app|||900||me"
  "pools-swap|app|||900||"
  "pools-away|app|||1200||me"
  "rail-in|eth:eth:me|down|1000000000000000|900|eth:eth:2500000000000000|"
  "rail-send|app|||900||me"
  "rail-swap|app|||900||"
  "rail-back|app|||900||"
  # A co-signer opens these; the app is the test account's own there (`TestCoSigner`).
  # What goes into the Tide Pool usually arrives within the hour.
  "tide-in|eth:eth:me|down|3000000000000000|900|eth:eth:4200000000000000|"
  "tide-out|app|||900||"
  "tacit-join|eth:eth:me|down|70000000000000|900|eth:eth:900000000000000|"
  "tacit-claim|app|||900||"
  "tacit-leave|app|||900||"
  "pools-base|base:eth:me|down|4000000000000000|900|base:eth:4900000000000000|"
)
# Not here yet, each with why; the self-test holds this beside the app's list.
LEFT="send-eth send-robinhood sweep olla olla-back olla-claim pools-usdc pools-link pools-tag rail-pay aztec-pay handle gift-card"
LEFT+=" sf-usdc sf-tac sf-eth sf-buy sf-link sf-back sf-pay sf-name sf-out sf-out-as sf-out-to sf-in sf-swap sf-move sf-force"
LEFT+=" tacit-in tacit-out tacit-pay tacit-swap"

row() { local r; for r in $ROWS; do [[ ${r%%|*} == "$1" ]] && { echo "$r"; return 0; }; done; return 1; }
ids() { local r; for r in $ROWS; do echo "${r%%|*}"; done; }
moved() { python3 -c 'import sys; b,a,w,n=int(sys.argv[1]),int(sys.argv[2]),sys.argv[3],int(sys.argv[4]); sys.exit(0 if (a-b if w=="up" else b-a)>=n else 1)' "$@"; }
enough() { python3 -c 'import sys; sys.exit(0 if int(sys.argv[1])>=int(sys.argv[2]) else 1)' "$1" "$2"; }

# The code each kind of move stands on: a pass is good until this changes.
code() {
  echo Casberi/Casberi/Model/YourAccountChain.swift Casberi/Casberi/Model/YourAccountOp.swift
  case $1 in
    pools-*) ls Casberi/Casberi/Model/Priva*.swift Casberi/Casberi/Model/Pools*.swift Casberi/Casberi/Screens/MovePrivate.swift; echo tools/privacy-pools-engine/src ;;
    aztec-*) echo Casberi/Casberi/Model/Aztec Casberi/Casberi/Screens/MoveAztecPrivate.swift tools/aztec-engine/src ;;
    rail-*) ls Casberi/Casberi/Model/Railgun*.swift; echo Casberi/Casberi/Screens/MoveRailgunPrivate.swift tools/railgun-engine/src ;;
    tide-*|tacit-*) ls Casberi/Casberi/Model/Tacit*.swift Casberi/Casberi/Screens/Tacit*.swift; echo tools/tacit-engine ;;
    lend*) echo Casberi/Casberi/Model/LendMove.swift Casberi/Casberi/Screens/MoveLend.swift ;;
    swap-across) echo Casberi/Casberi/Model/YourAccountAcross.swift Casberi/Casberi/Screens/MoveSentence.swift ;;
    *) ls Casberi/Casberi/Model/YourAccountChain*.swift; echo Casberi/Casberi/Screens/MoveSentence.swift ;;
  esac
}
# kept <id>: its last line, `<id> <passed|held> <commit> <when>`.
kept() { grep "^$1 " "$KEPT/rows.txt" 2>/dev/null | tail -1; }
keep() { mkdir -p "$KEPT" && echo "$1 $2 $(git rev-parse HEAD) $(date +%Y-%m-%dT%H:%M)" >> "$KEPT/rows.txt"; }
# due <id>: run, passed (and nothing under it changed), or held (never seen to end).
due() {
  local k=(${(s: :)$(kept "$1")}) c
  [[ ${k[2]:-} == held ]] && { echo held; return; }
  [[ ${k[2]:-} == passed ]] || { echo run; return; }
  c=(${=$(code "$1")})
  # A line that only opens a page for these tests moves no money: it is no change.
  [[ -z $(git diff -I PhoneTests "${k[3]}" -- $c 2>/dev/null || echo unknown) ]] && echo passed || echo run
}
# past <dollars at the start> <now> <the most>: whether the run has moved all it may.
past() { python3 -c 'import sys; s,n,m=map(float,sys.argv[1:]); sys.exit(0 if s-n>=m else 1)' "$@"; }
# verdict <held?> <seen?> <failed?>: what a row's end is called.
verdict() {
  if (( $3 )); then echo failed; elif (( $2 )); then echo passed; elif (( $1 )); then echo unseen; else echo waiting; fi
}

# pause <ready at, 0 unknown> <now> <the latest to wait to>: the seconds to
# wait before trying again, or "no" when that is past what this run waits.
pause() {
  if (( $1 == 0 )); then echo 0; elif (( $1 + 45 > $3 )); then echo no; elif (( $1 + 45 > $2 )); then echo $(( $1 + 45 - $2 )); else echo 0; fi
}
# Whether a page that has said this for a while will not change by itself.
settled() { [[ $1 == "Try again" ]] && (( $2 >= 20 )); }

if [[ "${1:-}" == --self-test ]]; then
  bad=0; no() { echo "✗ $1"; bad=1; }
  moved 0 100000 up 100000 || no "a send that landed was not seen"
  moved 5 5 up 1 && no "nothing moved and it passed"
  moved 100 50 up 1 && no "money that went the wrong way passed"
  moved 0 99999 up 100000 && no "a send short of its amount passed"
  moved 9000000000000000000 4000000000000000000 down 5000000000000000000 || no "an amount too big for the shell was misread"
  enough 5 6 && no "too little money was called enough"
  row send-base >/dev/null || no "a row it runs was refused"
  row gift-card >/dev/null && no "a row it can't run was let through"
  row "" >/dev/null && no "an empty id was let through"
  past 20 5 15 || no "a run that had moved all it may went on"
  past 20 12 15 && no "a run inside its most was stopped"
  [[ $(verdict 1 0 0) == unseen ]] || no "a move held and never seen to end was not stopped on"
  [[ $(verdict 0 0 0) == waiting ]] || no "a page that was never held was called a failure"
  [[ $(verdict 1 1 1) == failed ]] || no "the app said it failed and it passed"
  [[ $(pause 1000 400 2000) == 645 ]] || no "money ready in ten minutes was not waited for"
  [[ $(pause 5000 400 2000) == no ]] || no "a run would hold the simulator past what it may wait"
  [[ $(pause 100 400 2000) == 0 && $(pause 0 400 2000) == 0 ]] || no "money already ready was waited for"
  settled "Try again" 20 || no "a page that failed was waited on"
  settled "Try again" 4 && no "a page was given up on at once"
  settled "Choose a token" 200 && no "a page still reading was given up on"
  T=$(mktemp -d); KEPT=$T
  [[ $(due send-base) == run ]] || no "a row never run was skipped"
  keep send-base held; [[ $(due send-base) == held ]] || no "a move whose end nobody saw would be made twice"
  keep send-base passed; [[ $(due send-base) == passed ]] || no "a row just passed would spend again"
  echo "lend passed 0000000000000000000000000000000000000000 x" >> $T/rows.txt; [[ $(due lend) == run ]] || no "a pass of unknown code was trusted"
  rm -rf "$T"
  RUN_PRETEND=1 BASE_RPC=https://mainnet.base.org "$0" --list >/dev/null 2>&1 && no "a pretend run was let onto a real network"
  python3 - "$(ids)" "$LEFT" <<'P' || bad=1
import re, sys
app = set(re.findall(r'Test\(id: "([a-z-]+)"', open("Casberi/Casberi/Shell/PhoneTests.swift").read()))
runs, left = set(sys.argv[1].split()), set(sys.argv[2].split())
for why, s in (("in neither list", app - runs - left), ("in both lists", runs & left), ("not in the app", (runs | left) - app)):
    if s: print("✗ %s: %s" % (why, ", ".join(sorted(s)))); bad = 1
sys.exit(1 if (app ^ (runs | left)) or runs & left else 0)
P
  for i in $(ids); do [[ -n $(code $i) ]] || no "$i stands on no code"; for f in ${=$(code $i)}; do [[ -e $f ]] || no "$i stands on $f, which is gone"; done; done
  (( bad )) || echo "✓ money-real-run: every planted case caught"
  exit $bad
fi

# read_ <network>:<token|eth>:<me|other>
read_() {
  local p=(${(s/:/)1}) url=$BASE who=$A v
  [[ ${p[1]} == eth ]] && url=$ETH
  [[ ${p[3]:-me} == other ]] && who=$OTHER
  if [[ ${p[2]} == eth ]]; then v=$(cast balance "$who" --rpc-url $url 2>/dev/null)
  else v=$(cast call "${p[2]}" "balanceOf(address)(uint256)" "$who" --rpc-url $url 2>/dev/null | awk '{print $1}'); fi
  [[ $v == <-> ]] && echo "$v"
}
# What the row's check reads now: a balance, or how many orders CoW has of this account.
now_() {
  if [[ $1 != orders ]]; then read_ "$1"; return; fi
  if [[ -n $PRETEND ]]; then cast call $USDC "allowance(address,address)(uint256)" "$A" 0xC92E8bdf79f0507f65a392b0ab4667716BFE0110 --rpc-url $BASE 2>/dev/null | awk '{print $1}'; return; fi
  curl -fsS -m 20 "https://api.cow.fi/base/api/v1/account/$A/orders?limit=100" 2>/dev/null | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))' 2>/dev/null
}
# What the account holds in public, in dollars; nothing when any part went unread.
worth() {
  local a b c d e
  a=$(read_ base:eth:me) && b=$(read_ eth:eth:me) && c=$(read_ base:$USDC:me) && d=$(read_ eth:$USDC1:me) && e=$(read_ base:$AUSDC:me) || return
  python3 -c 'import sys; p,a,b,c,d,e=map(float,sys.argv[1:]); print(round((a+b)/1e18*p+(c+d+e)/1e6,2))' $PRICE $a $b $c $d $e
}
# Asked again while a network is slow to answer.
worth_() { local v; for i in {1..10}; do v=$(worth); [[ -n $v ]] && { echo "$v"; return; }; sleep 3; done; }
say_need() {   # <network>:<token>:<amount>
  python3 - "$1" "$USDC" "$USDC1" "$AUSDC" <<'P'
import sys
net, tok, n = sys.argv[1].split(":"); where = "Ethereum" if net == "eth" else "Base"
name = "ETH" if tok == "eth" else "USDC lent" if tok == sys.argv[4] else "USDC"
print("%.4f %s on %s" % (int(n) / (1e18 if tok == "eth" else 1e6), name, where))
P
}

MODE=due; WANT=()
case "${1:-}" in --all) MODE=all ;; --list) MODE=list ;; "") ;; *) MODE=named; WANT=("$@") ;; esac
if [[ $MODE == named ]]; then for t in $WANT; do row "$t" >/dev/null || { echo "✗ $t is not a row this runs ($(ids | tr '\n' ' '))"; exit 2; }; done
else WANT=($(ids)); fi
[[ -n $PRETEND && $MODE == due ]] && MODE=all
TODO=()
for t in $WANT; do
  d=run; [[ $MODE == due || $MODE == list ]] && d=$(due "$t")
  case $d in
    passed) echo "· $t: passed $(kept $t | awk '{print $4}'), nothing under it changed" ;;
    held) echo "! $t: made before and never seen to end. Look at it, then name it to run it again" ;;
    *) TODO+=("$t"); [[ $MODE == list ]] && { r=("${(@s:|:)$(row $t)}"); echo "→ $t${r[6]:+, needs $(say_need ${r[6]})}"; } ;;
  esac
done
if [[ $MODE == list ]]; then
  for n in base:$USDC:me base:eth:me eth:eth:me eth:$USDC1:me; do v=$(read_ $n); echo "has ${v:+$(say_need ${n%:me}:$v)}${v:-(${n%%:*} did not answer)}" | sed -E 's/(Ethereum|Base)[0-9]+$/\1/'; done
  exit 0
fi
(( ${#TODO} )) || { echo "Nothing to run."; exit 0; }

if [[ -z $PRETEND ]]; then
  if [[ -z "${APP:-}" ]]; then
    echo "Building…"; DD="$HOME/Library/Developer/CasberiDD/money-run"
    scripts/xcb.sh -project Casberi/Casberi.xcodeproj -scheme Casberi -destination "id=$U" -derivedDataPath "$DD" build 2>&1 | grep -E "error:|BUILD FAILED" | sort -u
    APP="$DD/Build/Products/Debug-iphonesimulator/Casberi.app"
    (( ${pipestatus[1]} )) && { echo "✗ it did not build"; exit 1; }
  fi
  [[ -d $APP ]] || { echo "✗ no debug simulator build"; exit 1; }
  WAS_OFF=0
  "${0:A:h}/sim-turn.py" hold $$ "$U" || exit 1
  xcrun simctl list devices | grep "$U" | grep -q Booted || { WAS_OFF=1; xcrun simctl boot "$U" || exit 1; }
  xcrun simctl bootstatus "$U" -b >/dev/null 2>&1
fi
SHOTS="${TMPDIR:-/tmp}/money-real-run"; mkdir -p "$SHOTS"
SAID=""
finish() {
  [[ -n $SAID ]] && kill "$SAID" 2>/dev/null
  xcrun simctl terminate "$U" com.casberi.app >/dev/null 2>&1
  [[ -n $PRETEND ]] && return
  for k in moneyRealRun liveChains privateNetwork phoneTests phoneTests.other; do xcrun simctl spawn "$U" defaults delete com.casberi.app $k >/dev/null 2>&1; done
  (( WAS_OFF )) && xcrun simctl shutdown "$U" >/dev/null 2>&1
}
trap finish EXIT
xcrun simctl terminate "$U" com.casberi.app >/dev/null 2>&1
# Installed over the one there: the account and its keys stay.
[[ -n $PRETEND ]] || xcrun simctl install "$U" "$APP" || exit 1
D=$(xcrun simctl get_app_container "$U" com.casberi.app data)
NEXT="$D/tmp/fork-next.txt"; rm -f "$NEXT"
xcrun simctl spawn "$U" log stream --style compact --predicate 'process == "Casberi" AND (eventMessage BEGINSWITH "forkRun|" OR eventMessage BEGINSWITH "phoneTests|" OR eventMessage BEGINSWITH "moveSign")' > "$SHOTS/said.log" 2>/dev/null &
SAID=$!
if [[ -n $PRETEND ]]; then HOW=(-moneyForks YES -moneyForksRun YES); else HOW=(-liveChains YES -moneyRealRun YES); fi
xcrun simctl launch "$U" com.casberi.app -onboarded YES $HOW -privateNetwork ethereum -phoneTests YES -phoneTests.other $OTHER >/dev/null \
  || { echo "✗ the app did not open"; exit 1; }
# A page fills only once what the account holds is read, 80 to 120 s here.
sleep "${RUN_AFTER:-100}"

# Written down as it is held, so a run cut short never makes that move twice.
wrote() { [[ -n $PRETEND ]] || keep $id held; }
PRICE=1600
if [[ -z $PRETEND ]]; then
  PRICE=$(curl -fsS -m 20 https://coins.llama.fi/prices/current/coingecko:ethereum | python3 -c 'import json,sys; print(json.load(sys.stdin)["coins"]["coingecko:ethereum"]["price"])')
  [[ -n $PRICE ]] || { echo "✗ ETH's price was not read, so the run could not be held to its most: nothing tried"; exit 1; }
fi
START=$(worth_); [[ -n $START ]] || { echo "✗ what the account holds was not read: nothing tried"; exit 1; }
typeset -A COUNT UNTIL; fail=0
QUEUE=($TODO) AGAIN=() round=1
while true; do
  if (( ! ${#QUEUE} )); then
    # Never one that was held: only what the app said was not ready.
    (( ${#AGAIN} && round < 3 )) || break
    (( round == 1 )) && last=$(( $(date +%s) + ${LATER:-45} * 60 ))
    for id in $AGAIN; do
      # Nothing says when: once more, after the others, and no waiting for it.
      (( ${UNTIL[$id]:-0} == 0 && round > 1 )) && continue
      [[ $(pause ${UNTIL[$id]:-0} $(date +%s) $last) == no ]] || QUEUE+=($id)
    done
    AGAIN=(); (( round++ ))
    (( ${#QUEUE} )) || break
    COUNT[left]=$(( ${COUNT[left]:-0} - ${#QUEUE} ))
    echo "Again, now the rest is done: $QUEUE"
    # The soonest ready goes first; a row keeps its place among equals.
    QUEUE=($(for id in $QUEUE; do echo "${UNTIL[$id]:-0} $id"; done | sort -s -n -k1,1 | awk '{print $2}'))
  fi
  id=${QUEUE[1]}; shift QUEUE
  if (( round > 1 )); then
    s=$(pause ${UNTIL[$id]:-0} $(date +%s) $last)
    [[ $s == <-> ]] && (( s )) && { echo "  waiting $(( (s + 59) / 60 )) min for $id"; sleep $s; }
  fi
  have=$(worth_)
  [[ -n $have ]] || { echo "✗ stopped: what the account holds was not read"; fail=1; break; }
  past $START $have $MOST && { echo "– stopped before $id: \$$MOST has left the public balance, the most one run may move"; break; }
  r=("${(@s:|:)$(row $id)}"); check=${r[2]} way=${r[3]} least=${r[4]} wait=${r[5]} need=${r[6]} to=$OTHER
  [[ ${r[7]} == me ]] && to=$A
  # A copy has no bridge behind it and no CoW: what leaves is what can be seen.
  # Railgun's amount there is the nightly's forty cents.
  if [[ -n $PRETEND ]]; then case $id in swap-across) check=base:eth:me way=down least=800000000000000 wait=180 ;; limit) least=99000 ;; rail-in) least=150000000000000 ;; esac; fi
  if [[ -n $need ]]; then
    have=$(read_ "${need%:*}:me")
    [[ -n $have ]] || { echo "– $id: not tried, the network did not answer"; (( ++COUNT[left] )); continue; }
    enough "$have" "${need##*:}" || { echo "– $id: needs $(say_need $need)"; (( ++COUNT[left] )); continue; }
  fi
  before=0
  if [[ $check != app ]]; then
    before=$(now_ "$check"); [[ $before == <-> ]] || { echo "– $id: not tried, its check did not answer"; (( ++COUNT[left] )); continue; }
  fi
  from=$(( $(wc -l < "$SHOTS/said.log") + 1 )); said() { tail -n "+$from" "$SHOTS/said.log"; }
  echo "$id $to" > "$NEXT"
  held=0 seen=0 broke=0 why="" t0=$SECONDS ready=${RUN_READY:-240} stuck=0
  # These read the whole Tacit account first, over Tor.
  # Railgun reads its own again when its hour is up.
  case $id in tide-out|tacit-claim|tacit-leave) ready=${RUN_READY:-720} ;; rail-send|rail-swap|rail-back) ready=${RUN_READY:-420} ;; esac
  while (( SECONDS - t0 < (held ? held + wait : ready) )); do
    sleep 2
    why=$(said | grep -oE "forkRun\| $id missing: .*" | tail -1 | sed 's/.*missing: //'); [[ -n $why ]] && break
    (( held )) || { said | grep -q "forkRun| hold .*| held |" && { held=$(( SECONDS - t0 )); wrote; }; }
    if (( ! held )); then
      stands=$(cat "$D/tmp/fork-stands.txt" 2>/dev/null)
      # Only this row's own page: the last one's words stand until it opens.
      if [[ $stands == "Try again" ]] && said | grep -q "forkRun| $id opened"; then (( stuck )) || stuck=$SECONDS; settled "$stands" $(( SECONDS - stuck )) && break; else stuck=0; fi
      continue
    fi
    line=$(said | grep -oE "phoneTests\| $id \| failed \| .*" | tail -1); [[ -n $line ]] && { broke=1 why=${line##*| }; break; }
    if [[ $check == app ]]; then said | grep -qF "phoneTests| $id | opened | page finished" && seen=1
    else after=$(now_ "$check"); [[ $after == <-> ]] && moved "$before" "$after" "$way" "$least" && seen=1; fi
    (( seen )) && break
  done
  if (( ! held )); then
    [[ -n $why ]] || why="its page says: $(cat "$D/tmp/fork-stands.txt" 2>/dev/null)"
    xcrun simctl io "$U" screenshot "$SHOTS/$id.png" >/dev/null 2>&1
    # Put away first, then asked once more: it may have been held just now.
    echo stop > "$NEXT"; for i in {1..10}; do sleep 1; [[ -f $NEXT ]] || break; done; sleep 2
    said | grep -q "forkRun| hold .*| held |" && { held=1; wrote; }
  fi
  case $(verdict $held $seen $broke) in
    passed) echo "✓ $id ($(( SECONDS - t0 ))s$([[ $check == app ]] && echo ', as the app says'))"; (( ++COUNT[passed] )); [[ -n $PRETEND ]] || keep $id passed ;;
    waiting) echo "– $id: not ready, $why"; (( ++COUNT[left] )); AGAIN+=($id)
      UNTIL[$id]=$(said | grep -oE "forkRun\| $id until: [0-9]+" | tail -1 | grep -oE "[0-9]+$"); : ${UNTIL[$id]:=0} ;;
    failed) echo "✗ $id: $why"; fail=1 ;;
    unseen) echo "✗ $id: held, and its end was not seen"; fail=1 ;;
  esac
  if (( fail )); then
    said | sed -E 's/^[^)]*\) /  the app: /; s/0x[0-9a-fA-F]{36}([0-9a-fA-F]{4})/...\1/g' | cut -c1-200 | tail -8
    xcrun simctl io "$U" screenshot "$SHOTS/$id.png" >/dev/null 2>&1 && echo "  $SHOTS/$id.png"
    break   # the next row may stand on this one
  fi
  sleep 6
done
echo "Public balance: \$$START before, \$$(worth) after."
echo "Passed ${COUNT[passed]:-0} of ${#TODO}, ${COUNT[left]:-0} left for another run$((( fail )) && echo ', stopped at a failure')."
exit $fail
