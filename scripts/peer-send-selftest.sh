#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Send to a payment-app handle, compiled AS SHIPPED.
#
# `Model/PeerSend.swift` is Foundation-only, so this compiles it WHOLE. Every
# failure it catches is a send that looks right and pays the wrong place:
#
#   • a $cashtag offered on Venmo, or an @name offered on Cash App
#   • an ENS name or an 0x address read as a handle, so a crypto send turns
#     into a payment-app send
#   • the $ or @ sent to Peer, so the payee check misses a real account
#   • Venmo's day-long wait said as "an hour"
#   • dollars turned into the wrong number of USDC units
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/PeerSend.swift"
VERIFY="scripts/verify.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }

cat > "$work/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }

check(PeerSend.apps(forTyped: "$alex") == [.cashapp], "$ is Cash App's alone")
check(PeerSend.apps(forTyped: "@alex") == [.revolut, .venmo, .wise], "@ asks Revolut, Venmo and Wise, A–Z")
check(PeerSend.apps(forTyped: "@andrew-w") == [.revolut, .venmo, .wise], "a Venmo name with a dash")
check(PeerSend.apps(forTyped: "paypal.me/andrewl") == [.paypal], "a paypal.me link is PayPal's")
check(PeerSend.apps(forTyped: "https://paypal.me/andrewl/") == [.paypal], "a full paypal.me link")
check(PeerSend.apps(forTyped: "ana@example.com") == [.zelle], "an email is Zelle's")
check(PeerSend.apps(forTyped: "(415) 555-0100") == [.zelle], "a US number is Zelle's")
check(PeerSend.apps(forTyped: "vitalik.eth").isEmpty, "an ENS name is not a handle")
check(PeerSend.apps(forTyped: "0x1234567890abcdef1234567890abcdef12345678").isEmpty, "an address is not a handle")
check(PeerSend.apps(forTyped: "alex").isEmpty, "a bare word is a name, not a handle")
check(PeerSend.apps(forTyped: "$").isEmpty && PeerSend.apps(forTyped: "@").isEmpty, "a sign alone is nothing")
check(PeerSend.apps(forTyped: "$a b").isEmpty, "a space ends a handle")

check(PeerSend.bare("$alex", for: .cashapp) == "alex", "Cash App without its $")
check(PeerSend.bare("@@alex", for: .venmo) == "alex", "Venmo without its @")
check(PeerSend.bare("https://www.paypal.me/Andrew/", for: .paypal) == "Andrew", "PayPal's link stripped")
check(PeerSend.bare("Ana@Example.com", for: .zelle) == "ana@example.com", "Zelle lowercased")
check(PeerApp.cashapp.shown("alex") == "$alex" && PeerApp.venmo.shown("$alex") != "$alex", "each app shows its own sign")

check(PeerSend.waitWords(seconds: 3278) == "Usually within an hour", "Cash App's 55 minutes")
check(PeerSend.waitWords(seconds: 7843) == "Usually within 3 hours", "Revolut's 2.2 hours, rounded up")
check(PeerSend.waitWords(seconds: 28573) == "Usually within 8 hours", "Zelle's 7.9 hours")
check(PeerSend.waitWords(seconds: 83217) == "Usually within a day", "Venmo's 23 hours")
check(PeerSend.waitWords(seconds: 200000) == "Usually within 3 days", "past a day, in days")

check(PeerSend.units(dollars: 20) == 20_000_000, "$20 is 20,000,000 units")
check(PeerSend.units(dollars: Decimal(string: "0.015")!) == 15_000, "a cent and a half")
check(PeerSend.units(dollars: 0) == nil, "nothing is not a send")

check(PeerSend.stage(state: "awaiting-buyer") == .waiting && PeerSend.stage(state: "matched") == .waiting, "matched is still waiting")
check(PeerSend.stage(state: "delivered") == .paid, "delivered is paid")
check(PeerSend.stage(state: "returned") == .cancelled, "returned is cancelled")
check(PeerApp.allCases.map(\.name) == PeerApp.allCases.map(\.name).sorted(), "the apps are A–Z")

// Which of Peer's listed sales a send became, newest first.
let went = Date(timeIntervalSince1970: 1_800_000_000)
func l(_ id: String, _ total: String, _ after: Double) -> PeerSend.Listed { .init(id: id, total: total, updatedAt: 1_800_000_000 + after) }
let new = l("e_9", "20000000", 5), other = l("e_8", "7000000", 3), old = l("e_2", "20000000", -86_400)
func became(_ listed: [PeerSend.Listed], _ before: [String]?, _ held: Set<String> = []) -> String? {
    PeerSend.became(listed, units: 20_000_000, at: went, before: before, held: held)
}
check(became([new, old], ["e_2"]) == "e_9", "the sale that was not there before is the send's")
check(became([old], ["e_2"]) == nil, "not listed yet: nothing is taken")
check(became([old], nil) == nil, "Peer's list unread before it went: an old sale is not this one")
check(became([new, other, old], nil) == "e_9", "unread before: the one of its amount that is new")
check(became([new], nil, ["e_9"]) == nil && became([new], [], ["e_9"]) == nil, "never one another send holds")
check(became([l("e_10", "20000000", 9), new], ["e_2"]) == "e_9", "of two new ones the oldest: sends are matched oldest first")
check(became([l("e_9", "20000000", 60), other], ["e_2"]) == "e_9", "a new one of its amount before a new one of another")
check(became([other, old], ["e_2"]) == "e_8", "new, whatever Peer says its amount is now")

// Peer's real calls for $1 to @venmo, built by the bundle on 2026-12-01.
let approveData = "0x095ea7b3000000000000000000000000777777779d229cdf3110e9de47943791c26300ef00000000000000000000000000000000000000000000000000000000000f4240706565722d636173682c62635f6e626e36716b6e69150080218021802180218021802180218021"
let usdc = "0x833589fcd6edb6e08f4c7c32d4f71b54bda02913", escrow = "0x777777779d229cdF3110e9de47943791c26300Ef"
// The deposit: the deployed escrow's createDeposit (0xab3532c8), encoded
// by viem from the SDK's own ABI for $1 of Base USDC (2026-12-19).
let depositData = "0xab3532c80000000000000000000000000000000000000000000000000000000000000020000000000000000000000000833589fcd6edb6e08f4c7c32d4f71b54bda0291300000000000000000000000000000000000000000000000000000000000f424000000000000000000000000000000000000000000000000000000000000186a000000000000000000000000000000000000000000000000000000000000f4240000000000000000000000000000000000000000000000000000000000000014000000000000000000000000000000000000000000000000000000000000001800000000000000000000000000000000000000000000000000000000000000260000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000100000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000000001000000000000000000000000000000000000000000000000000000000000002000000000000000000000000011111111111111111111111111111111111111110000000000000000000000000000000000000000000000000000000000000009000000000000000000000000000000000000000000000000000000000000006000000000000000000000000000000000000000000000000000000000000000021234000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000100000000000000000000000000000000000000000000000000000000000000200000000000000000000000000000000000000000000000000000000000000001000000000000000000000000000000000000000000000000000000000000002000000000000000000000000000000000000000000000000000000000000000050000000000000000000000000000000000000000000000000de0b6b3a7640000000000000000000000000000000000000000000000000000000000000000006000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000080000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000"
let otherToken = "0xab3532c80000000000000000000000000000000000000000000000000000000000000020000000000000000000000000111111111111111111111111111111111111111100000000000000000000000000000000000000000000000000000000000f424000000000000000000000000000000000000000000000000000000000000186a000000000000000000000000000000000000000000000000000000000000f4240000000000000000000000000000000000000000000000000000000000000014000000000000000000000000000000000000000000000000000000000000001800000000000000000000000000000000000000000000000000000000000000260000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000100000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000000001000000000000000000000000000000000000000000000000000000000000002000000000000000000000000011111111111111111111111111111111111111110000000000000000000000000000000000000000000000000000000000000009000000000000000000000000000000000000000000000000000000000000006000000000000000000000000000000000000000000000000000000000000000021234000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000100000000000000000000000000000000000000000000000000000000000000200000000000000000000000000000000000000000000000000000000000000001000000000000000000000000000000000000000000000000000000000000002000000000000000000000000000000000000000000000000000000000000000050000000000000000000000000000000000000000000000000de0b6b3a7640000000000000000000000000000000000000000000000000000000000000000006000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000080000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000"
let good: [(to: String, data: String, value: String)] = [(usdc, approveData, "0"), (escrow, depositData, "0")]
check(PeerSend.depositTermsOk(depositData, units: 1_000_000), "the real deposit's terms read")
check(!PeerSend.depositTermsOk(depositData, units: 2_000_000), "a deposit of another amount is refused")
check(!PeerSend.depositTermsOk(otherToken, units: 1_000_000), "a deposit of another token is refused")
check(!PeerSend.depositTermsOk("0x1abcbe63" + depositData.dropFirst(10), units: 1_000_000), "another function is refused")
let withdraw = "0x33289a46" + String(repeating: "0", count: 62) + "2a", prune = "0x3abb7c06" + String(repeating: "0", count: 62) + "2a"
check(PeerSend.cancelIsOurs([(escrow, prune, "0"), (escrow, withdraw, "0")], depositId: "42"), "cancel's prune and withdraw of this deposit sign")
check(!PeerSend.cancelIsOurs([(escrow, withdraw, "0")], depositId: "43"), "a withdraw of another deposit is refused")
check(!PeerSend.cancelIsOurs([(escrow, depositData, "0")], depositId: "42"), "a deposit dressed as a cancel is refused")
let named = escrow.lowercased() + "_"
check(PeerSend.cancelIsOurs([(escrow, prune, "0"), (escrow, withdraw, "0")], depositId: named + "42"), "the cancel signs with the deposit named as Peer names it")
check(!PeerSend.cancelIsOurs([(escrow, withdraw, "0")], depositId: named + "43"), "a withdraw of another deposit is refused, named as Peer names it")
check(!PeerSend.cancelIsOurs([(escrow, withdraw, "0")], depositId: named), "a deposit with no number is not signed for")
check(PeerSend.planIsOurs(steps: ["approve", "createDeposit"], calls: good, units: 1_000_000), "Peer's real $1 send is signed")
check(!PeerSend.planIsOurs(steps: ["approve", "createDeposit"], calls: good, units: 2_000_000), "an approve for another amount is not")
check(!PeerSend.planIsOurs(steps: ["approve", "createDeposit"], calls: [(usdc, approveData.replacingOccurrences(of: "777777779d229cdf", with: "666666669d229cdf"), "0"), good[1]], units: 1_000_000), "an approve to another spender is not")
check(!PeerSend.planIsOurs(steps: ["approve", "createDeposit"], calls: [good[0], ("0x1111111111111111111111111111111111111111", "0xab3532c8", "0")], units: 1_000_000), "a deposit to another contract is not")
check(!PeerSend.planIsOurs(steps: ["approve", "createDeposit"], calls: [good[0], (escrow, depositData, "1")], units: 1_000_000), "a deposit carrying ETH is not")
check(!PeerSend.planIsOurs(steps: ["approve", "createDeposit", "approve"], calls: good + [good[0]], units: 1_000_000), "a third call is not")
check(PeerSend.dollarsText(20_000_000) == "20" && PeerSend.dollarsText(20_500_000) == "20.50", "units said as dollars")

if failures > 0 { print("\(failures) assertion(s) failed"); exit(1) }
SWIFT

build() { swiftc -Onone -o "$work/run" "$1" "$work/main.swift" 2>"$work/err" || return 1 }
cp "$SRC" "$work/PeerSend.swift"
build "$work/PeerSend.swift" || { cat "$work/err"; fail "the shipped source does not compile"; }
"$work/run" || fail "assertions failed against the shipped source"

mutate() {
  local why="$1" expr="$2"
  cp "$SRC" "$work/m.swift"
  perl -0pi -e "$expr" "$work/m.swift"
  cmp -s "$SRC" "$work/m.swift" && fail "mutation matched nothing: $why"
  if build "$work/m.swift" && "$work/run" >/dev/null 2>&1; then fail "mutation SURVIVED — $why"; fi
  echo "  ok   catches  $why"
}
mutate "a \$cashtag offered on Venmo too" 's/\? \[\.cashapp\] : \[\]/? [.cashapp, .venmo] : []/'
mutate "a dot let into an ENS-looking bare word" 's/        if isEmail\(t\) \|\| isUSPhone\(t\) \{ return \[\.zelle\] \}/        if isEmail(t) || isUSPhone(t) || t.contains(".") { return [.zelle] }/'
mutate "the \$ sent to Peer" 's/case \.cashapp: while h\.hasPrefix\("\$"\) \{ h\.removeFirst\(\) \}/case .cashapp: break/'
mutate "a day said as hours" 's/if hours <= 12 \{/if hours <= 24 {/'
mutate "dollars at five decimals" 's/dollars \* 1_000_000/dollars * 100_000/'
mutate "any spender let through the approve" 's/return spender == escrow && amount == units/return amount == units/'
mutate "the deposit's amount goes unread" 's/return amount == units\n/return true\n/'
mutate "cancel takes any deposit id" 's/ && UInt64\(word\.suffix\(16\), radix: 16\) == wanted//'
mutate "a deposit with no number signed for" 's/guard let wanted = (.*) else \{ return false \}/let wanted = $1 ?? 42/'
mutate "ETH let into the deposit" 's/approve\.value == "0", deposit\.value == "0",/approve.value == "0",/'
mutate "an old sale taken for this one" 's/same\.last \{ .* \}\?\.id/same.last?.id/'
mutate "a sale another send holds is taken" 's/!held\.contains\(\$0\.id\) && //'
mutate "the sales before it are not left out" 's/ && !\(before \?\? \[\]\)\.contains\(\$0\.id\)//'
mutate "another amount taken for this one" 's/same\.last \?\? free\.last/free.last/'
mutate "matched read as paid" 's/case "delivered": \.paid/case "delivered", "matched": .paid/'

# The engine holds no key and signs nothing: it may only BUILD
# Peer's calls. A sell with a signer, a withdraw that sends, or any of
# peer.buy() (Peer's Deposit stays parked) fails here.
JS="tools/peer-engine/src/engine.js"
calls=$(grep -oE "\.sell\.[A-Za-z]+" "$JS" | sort -u | tr '\n' ' ')
[[ "$calls" == ".sell.capabilities .sell.estimate .sell.fillStats .sell.order .sell.orders .sell.prepare .sell.prepareWithdraw " ]] \
  || fail "the engine calls a sell method it may not: $calls"
grep -v '^ *//' "$JS" | grep -qE "\.buy\b|signer|\.sell\(|topUp|speedUp" && fail "the engine reaches a signing or buying path"

# The send is kept as it is handed over, and said as what is known of it.
MOVE="Casberi/Casberi/Model/PeerSendMove.swift"
SHEET="Casberi/Casberi/Screens/PeerSendSheet.swift"
grep -q 'guard s == .sending else { return }' "$MOVE" && [[ $(grep -c 'PeerSends.shared.add(' "$MOVE") == 1 ]] \
  || fail "a send is not kept before the bundler has it"
grep -q 'if !failure.afterSending, let id = followed.id { PeerSends.shared.drop(id) }' "$MOVE" || fail "a send that may have gone loses its record"
grep -q 'guard case .landed = done.outcome else {' "$MOVE" || fail "a cancel not seen on Base is told as cancelled"
grep -q 'case .waiting, .paid, .unseen:' "$SHEET" || fail "a send that may have gone offers Try again"
grep -q 'await see()' Casberi/Casberi/Model/WalletPeerSends.swift || fail "a send not seen when it was made is never asked about again"

grep -q "peer-send-selftest.sh" "$VERIFY" || fail "verify.sh does not run this self-test"
echo "✓ peer send: handles to apps, bare handles, waits, units, stages, the calls signed, the sale it became, 14 mutations"
