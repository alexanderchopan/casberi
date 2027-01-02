#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Private send rules: the relayer's fee is compared in one unit, and a send to
# Base or Robinhood whose answer was lost is never taken for one that did not go.
# Compiles Model/PrivateAwayRules.swift whole and unmodified. No network, no key.
# `--self-test` is the same run: the mutations below are always tried.
set -euo pipefail
cd "$(dirname "$0")/.."
RULES="Casberi/Casberi/Model/PrivateAwayRules.swift"
AWAY="Casberi/Casberi/Model/PrivateSendAway.swift"
POOLS="Casberi/Casberi/Model/PrivateOnEthereum.swift"
use() { grep -qF -- "$2" "$1" || { echo "✗ $3"; exit 1; } }
TMP=$(mktemp -d /tmp/private-away-selftest.XXXXXX); trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var bad = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); bad += 1 } }
// $100 of USDC with a $1 fee, as the relayer states it: shares of 18 places.
check(RelayFeeRule.holds(fee: 1e18, first: 1e18, amount: 100e6, tokenDecimals: 6, shareDecimals: 18), "a private USDC send is refused for its fee")
check(!RelayFeeRule.holds(fee: 60e18, first: 60e18, amount: 100e6, tokenDecimals: 6, shareDecimals: 18), "a USDC fee over half is let through")
check(RelayFeeRule.holds(fee: 1e15, first: 1e15, amount: 1e17, tokenDecimals: 18, shareDecimals: 18), "a private ETH send is refused for its fee")
check(!RelayFeeRule.holds(fee: 6e16, first: 6e16, amount: 1e17, tokenDecimals: 18, shareDecimals: 18), "an ETH fee over half is let through")
check(!RelayFeeRule.holds(fee: 2e15, first: 1e15, amount: 1e17, tokenDecimals: 18, shareDecimals: 18), "a second quote at twice the first is let through")
check(RelayFeeRule.holds(fee: 2.4e18, first: 2.4e18, amount: 100e6, shown: 1e6, tokenDecimals: 6, shareDecimals: 18), "five notes at a gas price that rose are refused for the fee one was shown")
check(!RelayFeeRule.holds(fee: 4e18, first: 4e18, amount: 100e6, shown: 1e6, tokenDecimals: 6, shareDecimals: 18), "a fee four times the one shown is let through")
check(!RelayFeeRule.holds(fee: 4e16, first: 4e16, amount: 1e17, shown: 1e14, tokenDecimals: 18, shareDecimals: 18), "a small fee shown and a large one signed is let through")
// A move's gas: 0.0000568 ETH sent for a 0.00035 ETH fee, as mainnet's relayer
// quoted it (gas 0.15 gwei at the node, so at most 0.3 with its headroom).
let quoted = 348_328_339_750_084.0, node = 3e8
check(!RelayFeeRule.holds(fee: quoted, first: quoted, amount: 5.68e13, tokenDecimals: 18, shareDecimals: 18), "the ordinary rule lets a fee over the amount through")
check(RelayFeeRule.holdsGas(fee: quoted, first: quoted, quoted: quoted, maxFee: node), "a move's gas is refused for its fee")
check(RelayFeeRule.holdsGas(fee: 528_625_048_697_823, first: 528_625_048_697_823, quoted: quoted, maxFee: node), "a move's gas out of four notes is refused for its fee")
check(!RelayFeeRule.holdsGas(fee: quoted * 2.1, first: quoted * 2.1, quoted: quoted, maxFee: node * 10), "a gas fee at twice its quote is let through")
check(!RelayFeeRule.holdsGas(fee: quoted * 1.6, first: quoted, quoted: quoted, maxFee: node), "a gas fee raised after a stale answer is let through")
check(!RelayFeeRule.holdsGas(fee: 5e16, first: 5e16, quoted: 5e16, maxFee: node), "a relayer that quotes high from the start is let through")
check(!RelayFeeRule.holdsGas(fee: quoted, first: quoted, quoted: 0, maxFee: node) && !RelayFeeRule.holdsGas(fee: 0, first: 0, quoted: quoted, maxFee: node), "a move's gas goes with no quote, or no fee")
// Cheap gas: a base fee of 0.03 gwei is a cap of 0.06 at the node, and the
// relayer asks 0.13 for its own tenth of a gwei. Five notes, priced on one.
let cheap = 6e7 + 1, five = 2_400_000 * 1.3e8, one = 1_420_000 * 1.3e8
check(RelayFeeRule.holdsGas(fee: five, first: five, quoted: one, maxFee: cheap), "an honest fee is refused when gas is cheap")
check(RelayFeeRule.holdsGas(fee: one, first: one, quoted: one, maxFee: 1), "an honest fee is refused when gas is all but free")
check(!RelayFeeRule.holdsGas(fee: five * 3, first: five * 3, quoted: five * 3, maxFee: cheap), "a fee at three times cheap gas is let through")
// What is paid out is what was asked for. The two rates are read one after the
// other: 5,329 units on 100,000 USDC and a unit on ten cents are a node five
// blocks behind, as measured on Ethereum.
check(RelayFeeRule.pays(out: 100e6, amount: 100e6) && RelayFeeRule.pays(out: 100_000e6 - 5_329, amount: 100_000e6), "a send is refused for the time between two reads")
check(RelayFeeRule.pays(out: 99_999, amount: 100_000) && RelayFeeRule.pays(out: 0, amount: 1), "a small send is refused for one unit's rounding")
check(RelayFeeRule.pays(out: 56_799_999_999_000, amount: 56_800_000_000_000), "a move's gas is refused for its rounding")
check(!RelayFeeRule.pays(out: 99e6, amount: 100e6) && !RelayFeeRule.pays(out: 7.99e15, amount: 1e16), "a send that pays out less than was asked for goes")
check(!RelayFeeRule.pays(out: RelayFeeRule.units(""), amount: 1e6) && !RelayFeeRule.pays(out: 1e6, amount: RelayFeeRule.units("")), "a payout nobody can read goes")
// The wire writes hex; the relayer writes decimal. The same digits are not the same fee.
check(RelayFeeRule.units("0x13ccd82f4bcc4") == quoted && RelayFeeRule.units("348328339750084") == quoted, "a fee is read in the wrong base")
check(["", "0x", "12.5", "3a", "0xzz", "-1"].allSatisfy { RelayFeeRule.units($0) == .infinity }, "a fee nobody can read is let through")
typealias P = PrivateAwayPending
let t = Date(timeIntervalSince1970: 1_000_000)
check(P.step(hash: "0x1", handedAt: t, held: "0", now: t) == .follow("0x1"), "a known withdrawal is followed")
check(P.step(hash: "", handedAt: t, held: "0", now: t + 60) == .wait, "a lost answer is withdrawn again at once")
check(P.step(hash: "", handedAt: t, held: "5", now: t + 60) == .ready, "money at the sender is not used")
check(P.step(hash: nil, handedAt: nil, held: "0", now: t) == .withdraw, "a leg that never went does not go")
check(P.step(hash: "", handedAt: t, held: "0", now: t + P.patience) == .withdraw, "a lost withdrawal holds its payee up forever")
check(P.capped("900", at: "500") == "500", "money there for another reason is paid to this payee")
check(P.capped("400", at: "500") == "400" && P.capped("400", at: nil) == "400", "the deposit is more than the sender holds")
let v1 = #"{"index":7,"address":"0xa","root":"r","chainId":8453,"payee":"0xB","withdrawal":"0xgas","symbol":"USDC"}"#
let old = P.migrated(try! JSONDecoder().decode(P.self, from: Data(v1.utf8)))
check(old.gasWithdrawal == "0xgas" && old.withdrawal.isEmpty, "an old record's gas is read as its dollars")
check(P.step(hash: old.withdrawal, handedAt: old.handedAt, held: "0", now: t) == .withdraw, "an old record's dollars are waited for and never went")
let whole = #"{"index":7,"address":"0xa","root":"r","chainId":8453,"payee":"0xB","withdrawal":"0xu","symbol":"USDC","gasWithdrawal":"0xg","amount":"5"}"#
check(P.migrated(try! JSONDecoder().decode(P.self, from: Data(whole.utf8))).withdrawal == "0xu", "a whole old record is changed")
check(old.pays("0xb", on: 8453) && !old.pays("0xb", on: 4663) && !old.pays("0xc", on: 8453), "a send is finished for someone else")
check(!P.forgets(until: t, now: t + 1, weth: nil, usdc: "0"), "a sender nobody could read is forgotten")
check(!P.forgets(until: t, now: t + 1, weth: "0", usdc: "9"), "a sender holding a refund is forgotten")
check(P.forgets(until: t, now: t + 1, weth: "0", usdc: "0") && !P.forgets(until: t + 9, now: t, weth: "0", usdc: "0"), "an empty sender is forgotten early, or never")
// What the page says before the hold is what the send is held to.
for (amount, fee) in [(7e14, 3e14), (7e14, 3.5e14), (7e14, 3.6e14), (7e14, 9e14)] {
    let said = Decimal(amount) < RelayFeeRule.least(fee: Decimal(fee))
    check(said == !RelayFeeRule.holds(fee: fee, first: fee, amount: amount, tokenDecimals: 18, shareDecimals: 18), "the page and the send disagree on a fee over half")
    check(said == RelayFeeRule.overHalf(fee: fee, amount: amount, tokenDecimals: 18, shareDecimals: 18), "a fee over half is refused by another name")
}
check(!RelayFeeRule.overHalf(fee: 1e18, amount: 100e6, tokenDecimals: 6, shareDecimals: 18) && RelayFeeRule.overHalf(fee: 60e18, amount: 100e6, tokenDecimals: 6, shareDecimals: 18), "a dollar fee over half is read in the wrong places")
exit(bad == 0 ? 0 : 1)
SWIFT
swiftc -Onone -o "$TMP/run" "$RULES" "$TMP/main.swift" 2>"$TMP/err" || { cat "$TMP/err"; echo "✗ did not compile"; exit 1; }
"$TMP/run" || { echo "✗ private away: a rule is wrong"; exit 1; }
use "$POOLS" 'RelayFeeRule.holds(fee: fee, first: first, amount: Self.units(hex), shown: feeShown.map(Self.units),' "the relayer's fee is no longer held by the rule"
use "Casberi/Casberi/Model/PrivateMove.swift" 'to: destination, payee: to, feeShown: feeShown)' "a send to Base is not held to the fee on the page"
use "Casberi/Casberi/Model/PrivateMove.swift" 'feeShown: tag == nil && balanceToBalance == true ? nil : feeShown,' "the fee on the page is not the one a send is held to"
use "$POOLS" 'gasLeg.map({ RelayFeeRule.holdsGas(fee: fee, first: first, quoted: $0.quoted, maxFee: $0.maxFee) })' "a move's gas is no longer held by its own rule"
use "Casberi/Casberi/Screens/MovePrivate.swift" 'if let floor = move.feeLeast {' "a send whose fee is over half is not said before the hold"
use "Casberi/Casberi/Model/PrivateMove.swift" '>= (Decimal(string: least) ?? 1) && feeLeast == nil' "a send whose fee is over half can be held"
use "$POOLS" 'RelayFeeRule.pays(out: Self.units($0), amount: Self.units(hex)) }) == true else {' "what a send pays out is no longer held to what was asked for"
use "$POOLS" 'guard balanceToBalance || upTo' "Max, or a transfer inside the pool, is refused for paying out less than it holds"
use "$POOLS" 'Double(PrivateRPC.fees(network).maxFee)' "a gas fee is no longer held to the node's own price"
for f in RailgunPocket FreshReceive; do
  [[ $(grep -c 'PrivateOnEthereum.send(' "Casberi/Casberi/Model/$f.swift") -eq $(grep -c 'gasQuote: ' "Casberi/Casberi/Model/$f.swift") ]] || { echo "✗ $f sends a move's gas without its quote: every one is refused"; exit 1; }
done
[[ $(grep -c 'PrivateAwayPending.step(' "$AWAY") -ge 3 ]] || { echo "✗ a send away no longer asks what its legs need"; exit 1; }
[[ $(grep -c 'PrivateAwayPending.capped(' "$AWAY") -eq 2 ]] || { echo "✗ a deposit is no longer capped"; exit 1; }
use "$AWAY" 'PrivateAwayPending.forgets(' "a watched sender is dropped unread"
use "$AWAY" 'RailgunPocket.senderUsed((before.index' "a sender is not marked used before the relayer has the proof"
use "Casberi/Casberi/Model/RailgunPocket.swift" '!PrivateSendAway.holds(address)' "the sweep takes the ETH of a send still to finish"
grep -q 'DefaultsWrite' "$AWAY" && [[ $(grep -v '^ *//' "$AWAY" | grep -c 'DefaultsWrite\.') -gt 0 ]] && { echo "✗ a send's record is queued, so the relayer can be asked before it stands"; exit 1; }
[[ $(grep -c 'arrived(.*reverted: {' "$AWAY") -eq 3 ]] || { echo "✗ a reverted withdrawal holds its recipient up forever"; exit 1; }
mutate() {
  python3 - "$RULES" "$TMP/m.swift" "$2" "$3" <<'PY' || { echo "✗ STALE mutation: $1"; exit 1; }
import sys
s=open(sys.argv[1]).read(); assert sys.argv[3] in s
open(sys.argv[2],'w').write(s.replace(sys.argv[3],sys.argv[4],1))
PY
  swiftc -Onone -o "$TMP/m-$4" "$TMP/m.swift" "$TMP/main.swift" 2>/dev/null || { echo "✗ mutant did not compile: $1"; exit 1; }
  if "$TMP/m-$4" >/dev/null 2>&1; then echo "✗ mutation survived: $1"; exit 1; fi; echo "  ok   catches  $1"
}
mutate "the amount left in the token's places" 'fee <= amount * scale / 2' 'fee <= amount / 2' 1
mutate "a lost answer withdrawn again" '< patience ? .wait : .withdraw' '< patience ? .withdraw : .withdraw' 2
mutate "the whole balance deposited" 'return h <= a ? held : amount' 'return held' 3
mutate "an unread sender forgotten" 'weth == "0" && usdc == "0"' '(weth ?? "0") == "0" && usdc == "0"' 4
mutate "a relayer's own quote is the only bound on gas" ' && fee <= relayGas * (maxFee + relayTip)' '' 5
mutate "a gas fee held to half of the gas" 'fee <= quoted * 2' 'fee <= quoted / 2' 6
mutate "a decimal fee read as hex" 'if amount.lowercased().hasPrefix("0x") {
            let digits = amount.dropFirst(2)' 'if true {
            let digits = amount.lowercased().replacingOccurrences(of: "0x", with: "")' 7
mutate "cheap gas without the relayer's tip" '(maxFee + relayTip)' 'maxFee' 8
mutate "the page warns only past the whole amount" 'Decimal { fee * 2 }' 'Decimal { fee }' 13
mutate "any payout" 'out.isFinite && out + 1 >= amount * 0.999' 'out.isFinite' 9
mutate "a payout nobody can read" 'out.isFinite && out + 1' 'out + 1' 10
mutate "a payout held to the unit" 'out + 1 >= amount * 0.999' 'out >= amount' 11
mutate "a fee nobody was shown" ' && shown.map { fee <= $0 * scale * 3 } != false' '' 12
echo "✓ private away: fees compared in one unit, a move's gas held to its quote and the node's price, what is paid out held to what was asked for, lost answers waited for, deposits capped, refunds kept; 12 mutations"
