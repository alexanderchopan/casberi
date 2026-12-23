#!/bin/zsh
# Every mainnet move, simulated (prd §1563), then each mutation, which must be
# CAUGHT (its run fails). Writes mainnet-sim.json, the record, on a clean pass.
# Nothing is signed or sent: see mainnet-sim.mjs.
#   ./run-mainnet-sim.sh
cd "${0:A:h}"
WRITE_RECORD=1 node mainnet-sim.mjs || { echo "MAINNET SIM FAILED"; exit 1; }
tmp=$(mktemp)
for m in devkeys value proof notowner wethwithdraw recipient openclears relayedagain nocounts freshgas usdcgas transferto usdtzero swapfloor swapzap swapundeclared bridgedshort; do
  case $m in
    devkeys|value|proof) s=eth ;;
    notowner|wethwithdraw) s=ragequit ;;
    recipient|openclears) s=withdraw ;;
    relayedagain|nocounts) s=maxnotes ;;
    freshgas) s=fresh ;;
    usdcgas) s=freshusdc ;;
    transferto) s=transfer ;;
    usdtzero) s=usdt ;;
    bridgedshort) s=bridged ;;
    swapfloor|swapzap|swapundeclared) s=swap ;;
  esac
  if node mainnet-sim.mjs $s --mutate $m > $tmp 2>&1; then
    echo "mutation $m: caught ($(grep -m1 FAILED $tmp | cut -c1-160))"
  else
    echo "mutation $m: SURVIVED"; tail -5 $tmp; rm -f $tmp; exit 1
  fi
done
rm -f $tmp src/.engine-mutated.js
n=$(grep -m1 "^for m in" "$0" | sed "s/^for m in //; s/; do$//" | wc -w | tr -d " ")
echo "mainnet simulation: every move lands from a real Safe proxy; $n of $n mutations caught"
