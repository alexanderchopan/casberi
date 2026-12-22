#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# A stablecoin into Starfish as DAI (`Model/StarfishStables.swift`): the calls
# your account signs. Compiles the shipped file; no network. Each amount below
# was run whole against Ethereum with `eth_simulateV1` on 2026-12-21: all six
# tokens' swaps, approvals and deposits passed at $500 and $20,000.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="Casberi/Casberi/Model/StarfishStables.swift"
M="Casberi/Casberi/Model"
fail() { print "✗ starfish-stables-selftest: $1"; exit 1; }
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
cat > "$work/main.swift" <<'SWIFT'
import Foundation
typealias S = StarfishStables
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
func w(_ v: UInt128) -> String { let s = String(v, radix: 16); return String(repeating: "0", count: 64 - s.count) + s }
let me = "0x00000000000000000000000000000000C0ffee01", landing = "0x000000000000001a8f86d612db457d7c0252a282"
let mine = String(repeating: "0", count: 56) + "c0ffee01"
/// Each pool pays `rate` per ten thousand of par.
func pool(_ rate: UInt128) -> (String, String) async throws -> String {
    { to, data in
        let dx = UInt128(data.suffix(64), radix: 16)!, j = data.dropFirst(74).prefix(64)
        // USDC or USDT to DAI gains twelve places; BOLD to USDC loses them.
        let out = to == S.threePool ? dx * 1_000_000_000_000 : to == S.boldPool ? dx / 1_000_000_000_000 : dx
        check(data.hasPrefix("0x5e0d443f") && j.count == 64, "a pool is asked its own quote")
        return "0x" + w(out * rate / 10_000)
    }
}
func deposit(_ units: UInt64, asset: UInt128 = 3, refund: String = mine) -> String { "0xc86a63b1" + w(asset) + w(99) + w(UInt128(units)) + w(7) + refund }

check(S.raw(500.25, S.pay("USDC")!) == 500_250_000, "USDC counts six places")
check(S.raw(500.25, S.pay("DAI")!) == 500_250_000_000_000_000_000, "DAI counts eighteen")
check(S.raw(0.0000001, S.pay("USDC")!) == nil && S.raw(-1, S.pay("DAI")!) == nil, "nothing typed is nothing sent")
check(S.raw(1.23456789, S.pay("USDC")!) == 1_234_567, "never more than was typed")

for pay in S.all {
    let raw = S.raw(1000, pay)!
    let plan = try await S.plan(pay, raw: raw, read: pool(9_999))
    let dep = S.Call(to: landing, data: deposit(plan.units))
    let calls = S.calls(plan, account: me, deposit: dep)
    check(calls.last == dep, "\(pay.symbol): the deposit is last")
    let last = calls[calls.count - 2]
    check(last.to == S.dai && last.data.hasPrefix("0x095ea7b3") && last.data.hasSuffix(w(UInt128(plan.units) * 10_000_000_000)), "\(pay.symbol): DAI is approved for exactly the deposit")
    check(calls.filter { $0.data.hasPrefix("0x095ea7b3") }.allSatisfy { !$0.data.hasSuffix(String(repeating: "f", count: 64)) }, "\(pay.symbol): no approval is without end")
    let first = calls.first { $0.data.hasPrefix("0x095ea7b3") && !$0.data.hasSuffix(w(0)) }!
    check(first.to == pay.contract && (!pay.swaps || first.data.hasSuffix(w(raw))), "\(pay.symbol): only what was typed is approved")
    check(plan.quoted >= UInt128(plan.units) * 10_000_000_000, "\(pay.symbol): the deposit is never above what the swap pays")
    check(calls.count == ["USDC": 4, "USDT": 5, "DAI": 2, "USDS": 4, "USDe": 4, "BOLD": 6][pay.symbol], "\(pay.symbol): its calls")
    check(S.matches(dep.data, plan: plan, account: me), "\(pay.symbol): its own deposit is taken")
    check(!S.matches(deposit(plan.units + 1), plan: plan, account: me), "\(pay.symbol): another amount is refused")
    check(!S.matches(deposit(plan.units, asset: 1), plan: plan, account: me), "another token's deposit is refused")
    check(!S.matches(deposit(plan.units, refund: w(5)), plan: plan, account: me), "a deposit refunded elsewhere is refused")
    check(!S.matches("0x4965c9d5" + dep.data.dropFirst(10), plan: plan, account: me), "another function is refused")
}
let usdt = S.calls(try await S.plan(S.pay("USDT")!, raw: 5_000_000, read: pool(10_000)), account: me, deposit: .init(to: landing, data: "0x"))
check(usdt[0].data.hasSuffix(w(0)) && usdt[0].to == S.usdt, "USDT's approval is cleared before it is set")
let usdc = try await S.plan(S.pay("USDC")!, raw: 1_000_000_000, read: pool(10_000))
check(usdc.units == 99_850_000_000, "the floor is 0.15% under the quote")
check(abs(usdc.change - 1.5) < 1e-9, "what stays in the account is the rest")
check(S.calls(usdc, account: me, deposit: .init(to: landing, data: "0x"))[1].data.hasSuffix(w(UInt128(usdc.units) * 10_000_000_000)), "the swap is held to the floor")
let sky = try await S.plan(S.pay("USDS")!, raw: 1_000_000_000_000_000_000, read: { _, _ in "0x" })
check(sky.units == 100_000_000 && sky.change == 0, "USDS goes in one for one")
check(S.calls(sky, account: me, deposit: .init(to: landing, data: "0x"))[1].data.contains(mine), "USDS's DAI comes to your account")
do { _ = try await S.plan(S.pay("USDe")!, raw: 1_000_000_000_000_000_000, read: pool(9_700)); check(false, "a pool 3% under a dollar is refused") } catch { check(error as? S.Stop == .thin, "a thin pool says so") }
do { _ = try await S.plan(S.pay("USDC")!, raw: 1_000_000, read: { _, _ in "0x" }); check(false, "no answer is no price") } catch { check(error as? S.Stop == .unread, "an unread price says so") }
if failures > 0 { exit(1) }
SWIFT
build() { xcrun swiftc -target arm64-apple-macos15 "$1" "$work/main.swift" -o "$2" >/dev/null 2>&1; }
build "$SRC" "$work/t" || fail "the shipped source did not compile"
"$work/t" || fail "assertions failed against the shipped source"
n=0
mutate() {
  local why="$1" expr="$2" d="$work/m$((++n))"; mkdir -p "$d"
  cp "$SRC" "$d/StarfishStables.swift"; perl -0pi -e "$expr" "$d/StarfishStables.swift"
  cmp -s "$SRC" "$d/StarfishStables.swift" && fail "mutation matched nothing: $why"
  build "$d/StarfishStables.swift" "$d/t" || fail "mutation did not compile: $why"
  "$d/t" >/dev/null 2>&1 && fail "mutation SURVIVED — $why"
  print "  ok   catches  $why"
}
mutate "the deposit's amount goes unchecked"   's/at\(2\) == hex\(UInt128\(plan\.units\)\) && //'
mutate "the amount is checked in DAI's units"  's/at\(2\) == hex\(UInt128\(plan\.units\)\)/at(2) == hex(UInt128(plan.units) * unit)/'
mutate "a refund elsewhere is taken"           's/ && at\(4\) == address\(account\)//'
mutate "a thin pool is used"                   's/leastBps: UInt128 = 9_800/leastBps: UInt128 = 0/'
mutate "the swap has no floor"                 's/hex\(amount\) \+ hex\(floor\)/hex(amount) + hex(0)/'
mutate "USDT's approval is not cleared"        's/token == usdt \? \[set\(0\), set\(amount\)\] : \[set\(amount\)\]/[set(amount)]/'
has() { grep -qF -- "$2" "$1" || fail "$3"; }
has "$M/TacitStarfish.swift" "StarfishStables.matches(tx.data, plan: plan, account: owner) else {" "a stablecoin deposit is sent without being checked"
has "$M/TacitStarfish.swift" "plan.units == units, to == Self.landing, value == 0," "a stablecoin deposit is not held to Starfish's contract"
has "tools/tacit-engine/src/starfish.js" "asked.has(String(data).replace(/^0x/, '').toLowerCase())" "Tacit's wallet is answered for more than this account's own DAI"
print "✓ starfish stables: six tokens in as DAI, exact approvals, a floor on every swap (6 mutations)"
