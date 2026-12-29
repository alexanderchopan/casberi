#!/bin/zsh
# money-forks.sh — pretend money: private copies of Ethereum, Base and Robinhood
# on this Mac, and a bundler that speaks only to them. The simulator app started with
# `-moneyForks YES` reads and sends there, so a throwaway account can hold and
# send with nothing real moving.
#
#   money-forks.sh up              start both copies and the bundler
#   money-forks.sh fund <address>  give an account pretend ETH, USDC and more
#   money-forks.sh down            stop what `up` started
#
# It covers what the contracts alone decide: sends, swaps, sweep, lending. A
# private send, a link, taking out, a bridge or a card needs live servers, so
# those stay on scripts/phone-tests.sh with real money.
set -euo pipefail
cd "$(dirname "$0")/.."
D="${MONEY_FORKS_DIR:-${TMPDIR:-/tmp}/money-forks}"; mkdir -p "$D"
ETH=http://127.0.0.1:8545 BASE=http://127.0.0.1:8546 ROBIN=http://127.0.0.1:8548

start() { nohup "${@:2}" > "$D/$1.log" 2>&1 & echo $! > "$D/$1.pid"; }

case "${1:-}" in
up)
  "$0" down
  # Each copy starts at the last whole hour's block, so runs close together
  # read what anvil already kept on disk instead of the public node again
  # (publicnode allows 1,200 reads a minute; three cold runs passed that).
  # Ethereum's copy passes log searches on to the node behind it, and a phone
  # with no records looks back 9,500 blocks at a time, so the node must answer
  # one that wide. Many public nodes refuse.
  N=""
  for n in https://ethereum.reth.rs/rpc https://rpc.mevblocker.io; do
    E=$(cast block-number --rpc-url $n 2>/dev/null) || continue
    cast logs --rpc-url $n --from-block $((E - 9500)) --to-block $E --address 0x000000000000001a8f86d612db457d7c0252a282 >/dev/null 2>&1 && { N=$n; break; }
  done
  [[ -n $N ]] || { echo "✗ no public Ethereum node answered a 9,500 block log search" >&2; exit 1; }
  echo "Ethereum copied from $N"
  B=$(cast block-number --rpc-url https://base-rpc.publicnode.com)
  start ethereum anvil --fork-url $N --fork-block-number $((E / 300 * 300)) --chain-id 1 --port 8545 --block-time 2 --hardfork osaka --silent --retries 8
  start base anvil --fork-url https://base-rpc.publicnode.com --fork-block-number $((B / 1800 * 1800)) --chain-id 8453 --port 8546 --block-time 2 --hardfork osaka --silent --retries 8
  # One small network's node being down must not stop the rest: its own move
  # then fails by name.
  RN="" R=50
  for n in https://rpc.mainnet.chain.robinhood.com https://robinhood-rpc.publicnode.com; do
    R=$(cast block-number --rpc-url $n 2>/dev/null) && { RN=$n; break; } || R=50
  done
  [[ -n $RN ]] || { echo "Robinhood's nodes did not answer: no copy of it" >&2; ROBIN=""; }
  [[ -z $RN ]] || start robinhood anvil --fork-url $RN --fork-block-number $((R - 50)) --chain-id 4663 --port 8548 --block-time 2 --hardfork osaka --silent --retries 8
  start bundler python3 scripts/money-forks-bundler.py 8547 1=8545 8453=8546 4663=8548
  for u in $ETH $BASE $ROBIN; do
    for i in {1..30}; do cast block-number --rpc-url $u >/dev/null 2>&1 && break; sleep 1; done
    # Its clock starts at the block it was made from, up to an hour ago, and
    # a move's time limit counts from the real one.
    cast rpc evm_setNextBlockTimestamp $(date +%s) --rpc-url $u >/dev/null && cast rpc evm_mine --rpc-url $u >/dev/null
    echo "$u at block $(cast block-number --rpc-url $u)"
  done ;;
fund)
  a="${2:?an address}"
  for u in $ETH $BASE; do cast rpc anvil_setBalance "$a" 0x16345785D8A0000 --rpc-url $u >/dev/null; done
  cast rpc anvil_setBalance "$a" 0x16345785D8A0000 --rpc-url $ROBIN >/dev/null 2>&1 || echo "no pretend ETH on Robinhood"
  cast rpc anvil_dealERC20 "$a" 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48 0x2faf080 --rpc-url $ETH >/dev/null
  cast rpc anvil_dealERC20 "$a" 0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913 0x2faf080 --rpc-url $BASE >/dev/null
  echo "0.1 pretend ETH on each, and 50 pretend USDC on Ethereum and Base" ;;
down)
  # A copy busy with a long read ignores the first word, and one left alive
  # keeps its port: the next run would be reading yesterday's stuck copy.
  for f in "$D"/*.pid(N); do
    p=$(cat "$f"); rm -f "$f"
    kill "$p" 2>/dev/null || continue
    for i in {1..20}; do kill -0 "$p" 2>/dev/null || break; sleep 0.5; done
    kill -9 "$p" 2>/dev/null || true
  done ;;
*) sed -n '2,15p' "$0"; exit 2 ;;
esac
