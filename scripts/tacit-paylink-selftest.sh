#!/bin/zsh
# A request for TAC (`Model/TacitPayLink.swift`), compiled AS SHIPPED.
#
# Receive's Tacit place shares the link Tacit's own Request card makes, and
# Send reads one pasted. Each failure looks like an ordinary link:
#
#   • a link Tacit's site does not route (`/to/<who>/<TAC>`), so the payer
#     lands on a page with no address filled in
#   • an amount Tacit refuses (nine decimals, zero, a comma) shared anyway
#   • a pasted link read with the wrong amount, or a stranger's host read as
#     Tacit's, so Send fills in a payment no one asked for
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/TacitPayLink.swift"
VERIFY="scripts/verify.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }

cat > "$work/main.swift" <<'SWIFT'
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { print("  ✗ \(what)"); failures += 1 }
}

// Tacit's own derivation for the key 0x5a…5a (tools/tacit-engine/test/fingerprint.txt).
let me = "TACIT_ADDRESS"
let tc1 = "tc1" + String(repeating: "ab", count: 60)

// Making one: Tacit's Request card's shape, byte for byte.
check(TacitPayLink.link(to: me)?.absoluteString == "https://tacit.finance/to/\(me)", "a link with no amount is /to/<address>")
check(TacitPayLink.link(to: me, tac: "12.5")?.absoluteString == "https://tacit.finance/to/\(me)/12.5", "the amount is the path's last part")
check(TacitPayLink.link(to: me.uppercased(), tac: "3")?.absoluteString == "https://tacit.finance/to/\(me)/3", "the address is lowercased, as Tacit's page does")
check(TacitPayLink.link(to: me, tac: "1", note: "Lunch & co")?.absoluteString == "https://tacit.finance/to/\(me)/1?for=Lunch%20%26%20co", "a note rides ?for=, encoded")
check(TacitPayLink.link(to: "0x1234567890123456789012345678901234567890") == nil, "an Ethereum address is no Tacit request")
check(TacitPayLink.link(to: "ana.wei", tac: "2")?.absoluteString == "https://tacit.finance/to/ana.wei/2", "a name is a recipient, as on Tacit's page")

// Tacit's amount rule: ^\d{1,12}(\.\d{1,8})?$ and above zero.
check(TacitPayLink.amountText("0.00000001") == "0.00000001", "eight decimals are TAC's")
check(TacitPayLink.amountText("0.000000001") == nil, "nine decimals are refused")
check(TacitPayLink.amountText("0") == nil && TacitPayLink.amountText("0.0") == nil, "zero is no request")
check(TacitPayLink.amountText("1,5") == nil && TacitPayLink.amountText("1.") == nil && TacitPayLink.amountText(".5") == nil, "only Tacit's digits")
check(TacitPayLink.amountText("1234567890123") == nil, "thirteen digits are refused")
check(TacitPayLink.link(to: me, tac: "0.000000001")?.absoluteString == "https://tacit.finance/to/\(me)", "an amount Tacit refuses is left off, never shared")

// Reading one back.
let r = TacitPayLink.request(from: "  https://tacit.finance/to/\(me)/12.5?for=Lunch%20%26%20co \n")
check(r == .init(to: me, tac: "12.5", note: "Lunch & co"), "the /to/ link reads back whole")
check(TacitPayLink.request(from: "https://tacit.finance/to/\(me)")?.tac == nil, "no amount reads as none")
check(TacitPayLink.request(from: "https://tacit.finance/#card=send:ctac&to=\(tc1)&amt=4.2") == .init(to: tc1, tac: "4.2", note: nil), "the Send card's link reads")
check(TacitPayLink.request(from: "https://tacit.finance/tac/#to=\(me)&amt=7&for=hi") == .init(to: me, tac: "7", note: "hi"), "the page /to/ routes to reads")
check(TacitPayLink.request(from: "https://tacit.finance.evil.example/to/\(me)/5") == nil, "a stranger's host is not Tacit's")
check(TacitPayLink.request(from: "http://tacit.finance/to/\(me)/5") == nil, "only https")
check(TacitPayLink.request(from: "https://tacit.finance/#card=send:eth&to=\(me)&amt=1") == nil, "another card is not a TAC request")
check(TacitPayLink.request(from: "https://tacit.finance/to/0xabc/5") == nil, "a recipient Tacit cannot pay is refused")
check(TacitPayLink.request(from: "https://tacit.finance/to/\(me)/1.123456789")?.tac == nil, "a pasted amount Tacit refuses is dropped, never rounded")
check(TacitPayLink.request(from: "https://tacit.finance/to/\(me)/1?for=" + String(repeating: "a", count: 200))?.note?.count == 80, "a note is cut at Tacit's 80")

if failures > 0 { exit(1) }
SWIFT

addr=$(grep 'key 90 tacit' tools/tacit-engine/test/fingerprint.txt | awk '{print $4}')
[[ $addr == tacit1* ]] || fail "no Tacit address in tools/tacit-engine/test/fingerprint.txt"
sed -i '' "s/TACIT_ADDRESS/$addr/" "$work/main.swift"

build() { swiftc -Onone -o "$work/run" "$1" "$work/main.swift" 2>"$work/err" || return 1 }

cp "$SRC" "$work/TacitPayLink.swift"
build "$work/TacitPayLink.swift" || { cat "$work/err"; fail "the shipped source does not compile"; }
"$work/run" || fail "assertions failed against the shipped source"

mutate() {
  local why="$1" expr="$2"
  cp "$SRC" "$work/m.swift"
  perl -0pi -e "$expr" "$work/m.swift"
  cmp -s "$SRC" "$work/m.swift" && fail "mutation matched nothing: $why"
  if build "$work/m.swift" && "$work/run" >/dev/null 2>&1; then
    fail "mutation SURVIVED — $why"
  fi
  echo "  ok   catches  $why"
}

mutate "nine decimals let through" 's/\(1\.\.\.8\)\.contains\(parts\[1\]\.count\)/(1...9).contains(parts[1].count)/'
mutate "a zero amount shared" 's/value > 0 else/value >= 0 else/'
mutate "a lookalike host read as Tacit's" 's/h == host \|\| h == "www\." \+ host/h.hasPrefix(host)/'
mutate "the amount put in the query, which Tacit's route reads second" 's/text \+= "\/\\\(amount\)"/text += "?amt=\\(amount)"/'
mutate "any card read as a TAC request" 's/f\["card"\]\?\.lowercased\(\) == "send:ctac" \|\| //'

# Wiring: the one address rule lives here; Receive shares through it; the pass runs it.
grep -q 'static func isTacitAddress(_ text: String) -> Bool { TacitPayLink.isTacitAddress(text) }' Casberi/Casberi/Model/TacitOut.swift \
  || fail "drift: TacitOut keeps its own address rule again"
grep -q 'TacitPayLink.link(to: whole' Casberi/Casberi/Screens/ReceivePlace.swift \
  || fail "drift: Receive's Request no longer makes its link here"
grep -q "tacit-paylink-selftest.sh" "$VERIFY" \
  || fail "not wired into verify.sh — the completeness guard requires it, with its reason"

echo "✓ tacit pay link: Tacit's /to/ shape, its amount rule, the three pasted forms, no lookalike host, 5 mutations"
