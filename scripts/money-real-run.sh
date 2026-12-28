#!/bin/zsh
# money-real-run.sh — a few dime-sized moves made for real on Base by the test
# account, nobody holding: what private copies of the networks can't answer
# for, the real bundler and the paymaster that takes the fee in USDC. Each
# passes only when Base's own balances say the money moved.
#
#   money-real-run.sh [<test id> ...]   default: send-base lend lend-back
#   money-real-run.sh --self-test
#
# REAL MONEY. It runs on the test account's own simulator ("Casberi Test
# Money") and the app refuses to hold for any other account
# (`PhoneTests.realRun`). A run costs the dime it sends and the fees, a few
# cents on Base. Before a ship, never nightly. OTHER=<address> is where the
# dime goes; unset, it goes to an address nobody holds.
set -uo pipefail
cd "$(dirname "$0")/.."
U=E226A7C8-A81A-4017-B3A7-4DBB5E7D2CC8
A=0x23cd62DA9098cA5C53f28Fe5168d42f9eA5E529a
BASE="${BASE_RPC:-https://mainnet.base.org}"
USDC=0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913
AUSDC=0x4e65fE4DbA92790696d040ac24Aa414708F5c0AB
OTHER="${OTHER:-0x7de2a10054fc3AAD8e352a84C2e95a45Ae6C6A66}"
# What a run may do, and the least each must move: only these, so a mistyped
# id can't open a test that costs more.
typeset -A WAY LEAST READ
WAY=(send-base up lend up lend-back down)
LEAST=(send-base 100000 lend 99000 lend-back 49000)
READ=(send-base "$USDC $OTHER" lend "$AUSDC $A" lend-back "$AUSDC $A")

moved() { python3 -c 'import sys; b,a,w,n=int(sys.argv[1]),int(sys.argv[2]),sys.argv[3],int(sys.argv[4]); sys.exit(0 if (a-b if w=="up" else b-a)>=n else 1)' "$@"; }
known() { [[ -n ${WAY[$1]:-} ]]; }

if [[ "${1:-}" == --self-test ]]; then
  bad=0
  moved 0 100000 up 100000 || { echo "✗ a send that landed was not seen"; bad=1; }
  moved 5 5 up 1 && { echo "✗ nothing moved and it passed"; bad=1; }
  moved 100 50 up 1 && { echo "✗ money that went the wrong way passed"; bad=1; }
  moved 0 99999 up 100000 && { echo "✗ a send short of its amount passed"; bad=1; }
  known send-base || { echo "✗ a test it runs was refused"; bad=1; }
  known pools-eth && { echo "✗ a test that costs dollars was let through"; bad=1; }
  known "" && { echo "✗ an empty id was let through"; bad=1; }
  (( bad )) || echo "✓ money-real-run: every planted case caught"
  exit $bad
fi

TESTS=("$@"); (( $# )) || TESTS=(send-base lend lend-back)
for t in $TESTS; do known "$t" || { echo "✗ $t is not a test this runs (${(k)WAY})"; exit 2; }; done
APP="${APP:-$(ls -dt ~/Library/Developer/Xcode/DerivedData/Casberi-*/Build/Products/Debug-iphonesimulator/Casberi.app 2>/dev/null | head -1)}"
[[ -d $APP ]] || { echo "✗ no debug simulator build"; exit 1; }
token() { cast call "$1" "balanceOf(address)(uint256)" "$2" --rpc-url $BASE 2>/dev/null | awk '{print $1}'; }
have=$(token $USDC $A)
[[ $have == <-> ]] || { echo "✗ Base did not answer"; exit 1; }
(( have >= 500000 )) || { echo "✗ the test account holds under \$0.50 of USDC on Base ($have): nothing tried"; exit 1; }

WAS_OFF=0
"${0:A:h}/sim-turn.py" hold $$ "$U" || exit 1
xcrun simctl list devices | grep "$U" | grep -q Booted || { WAS_OFF=1; xcrun simctl boot "$U" || exit 1; }
xcrun simctl bootstatus "$U" -b >/dev/null 2>&1
finish() {
  xcrun simctl terminate "$U" com.casberi.app >/dev/null 2>&1
  for k in moneyRealRun liveChains phoneTests phoneTests.other; do xcrun simctl spawn "$U" defaults delete com.casberi.app $k >/dev/null 2>&1; done
  (( WAS_OFF )) && xcrun simctl shutdown "$U" >/dev/null 2>&1
}
trap finish EXIT
xcrun simctl terminate "$U" com.casberi.app >/dev/null 2>&1
# Installed over the one there: the account and its keys stay.
xcrun simctl install "$U" "$APP" || exit 1
D=$(xcrun simctl get_app_container "$U" com.casberi.app data)
rm -f "$D/tmp/fork-next.txt"
xcrun simctl launch "$U" com.casberi.app -onboarded YES -liveChains YES -moneyRealRun YES -phoneTests YES -phoneTests.other $OTHER >/dev/null \
  || { echo "✗ the app did not open"; exit 1; }
sleep 15
SHOTS="${TMPDIR:-/tmp}/money-real-run"; mkdir -p "$SHOTS"
fail=0
for id in $TESTS; do
  read -r tok who <<< "${READ[$id]}"
  before=$(token $tok $who)
  [[ $before == <-> ]] || { echo "✗ $id: not tried, Base did not answer"; fail=1; continue; }
  echo "$id" > "$D/tmp/fork-next.txt"
  ok=0
  for i in {1..90}; do
    sleep 2; after=$(token $tok $who); [[ $after == <-> ]] || continue
    moved "$before" "$after" "${WAY[$id]}" "${LEAST[$id]}" && { echo "✓ $id ($((i * 2))s)"; ok=1; break; }
  done
  if (( ! ok )); then
    echo "✗ $id: the money did not move ($before, still ${after:-unread})"; fail=1
    xcrun simctl io "$U" screenshot "$SHOTS/$id.png" >/dev/null 2>&1 && echo "  $SHOTS/$id.png"
    rm -f "$D/tmp/fork-next.txt"
    break   # the next test may stand on this one
  fi
  sleep 6
done
echo "USDC left on Base: $(python3 -c 'import sys; print(int(sys.argv[1])/1e6)' "$(token $USDC $A)")"
exit $fail
