#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Tacit's farms. Earn shows each farm's rate, priced from Tacit's
# own pools: a year's TAC over what the bonded shares are worth, the pool
# worth twice the side we can name, cETH named in TAC by the TAC/cETH pool.
# The figures are Ethereum's, read through Tacit's farm program 2026-11-26.
set -euo pipefail
cd "$(dirname "$0")/.."
M="Casberi/Casberi/Model"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }

cat > "$work/stub.swift" <<'SWIFT'
import Foundation
enum PrivacyEngineWire { struct Failure: Error, Equatable, Decodable { let name: String; let message: String } }
SWIFT

cat > "$work/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
func near(_ a: Double?, _ b: Double, _ tol: Double = 0.01) -> Bool { a.map { abs($0 - b) <= tol * abs(b) } ?? false }
typealias F = TacitFarms
typealias W = TacitEngineWire

// The wire as the engine hands it: 0x-hex, value units of 8 decimals.
let h = { (n: UInt64) in "0x" + String(n, radix: 16) }
let wire = W.Farms(active: true, remaining: 1_957_464, pools: [
    .init(pair: "TAC/cETH", lpAsset: "0x17C5", perYear: h(20_216_941_200_000), staked: h(104_617_537_650), shares: h(104_762_795_228),
          a: "cETH", b: "TAC", reserveA: h(2_582_372_527), reserveB: h(5_001_356_202_952)),
    .init(pair: "cETH/cUSD", lpAsset: "0xd608", perYear: h(12_130_164_720_000), staked: h(12_203_290_494), shares: h(12_218_544_622),
          a: "cETH", b: "cUSD", reserveA: h(376_331_492), reserveB: h(402_236_127_933)),
    .init(pair: "SPX/TAC", lpAsset: "0x6aee", perYear: h(2_433_317_760_000), staked: h(508_265_522_775), shares: h(508_265_523_775),
          a: "", b: "TAC", reserveA: h(933_267_334_991), reserveB: h(292_251_795_708)),
    .init(pair: "AAA/BBB", lpAsset: "0xaaaa", perYear: h(100_000_000), staked: h(1), shares: h(1),
          a: "AAA", b: "BBB", reserveA: h(1), reserveB: h(1)),
    .init(pair: "TAC/cETH-idle", lpAsset: "0xidle", perYear: h(100_000_000), staked: h(0), shares: h(10),
          a: "TAC", b: "cETH", reserveA: h(100_000_000), reserveB: h(100_000_000)),
    .init(pair: "TAC/HALF", lpAsset: "0xhalf", perYear: h(100_000_000_000), staked: h(5), shares: h(10),
          a: "TAC", b: "HALF", reserveA: h(100_000_000_000), reserveB: h(1)),
], ms: 1)
let now = Date(timeIntervalSince1970: 1_795_755_000)
guard let r = F.reading(wire, at: now) else { print("  ✗ the wire did not read"); exit(1) }
check(r.pools.count == 6, "a pool was dropped")
check(near(r.pools[0].tacPerYear, 202_169.412, 0.0001), "TAC per year is not 8-decimal value units")
check(r.endsAt == now.addingTimeInterval(1_957_464), "the round's end is not now plus what remains")
check(r.pools[0].lpAsset == "0x17c5", "the LP asset is not kept lower-case")

// One ETH in TAC, off the TAC/cETH pool, whichever side ETH stands.
check(near(F.ethInTAC(r.pools), 1_936.73), "ETH is not priced in TAC by the TAC/cETH pool")

// The rates Tacit's own pools put on them.
check(near(F.rate(r.pools[0], in: r), 2.0240), "TAC/cETH is not 202%")
check(near(F.rate(r.pools[1], in: r), 8.3355), "ETH/cUSD is not 833%: the cETH side is not priced in TAC")
check(near(F.rate(r.pools[2], in: r), 4.1631), "SPX/TAC is not 416%: the TAC side is not doubled")
check(near(F.rate(r.pools[5], in: r), 1.0), "half the shares bonded do not earn the whole stream")
check(F.rate(r.pools[3], in: r) == nil, "a pool with neither TAC nor cETH has a rate")
check(F.rate(r.pools[4], in: r) == nil, "a pool nobody is bonded in has a rate")
let ended = F.Reading(pools: r.pools, active: false, endsAt: now, asOf: now)
check(F.rate(r.pools[0], in: ended) == nil, "a farm whose rewards ended still has a rate")

// A position: its share of the whole pool, in TAC.
let mine = F.Position(pair: "TAC/cETH", lpAsset: "0x17c5", shares: 104_762_795_228 * 0.002, pendingTAC: 3.42)
check(near(F.worthTAC(mine, in: r), 200.054), "a position is not its share of the pool's worth")
check(F.position(.init(pair: "TAC/cETH", lpAsset: "0x17C5", shares: "0x0", pending: "0x1")) == nil, "an empty position is kept")
check(near(F.position(.init(pair: "TAC/cETH", lpAsset: "0x17C5", shares: "0x10", pending: h(342_000_000)))?.pendingTAC, 3.42), "unclaimed TAC is not 8 decimals")

// Words.
check(F.rateWords(2.024) == "202%", "a rate over 10% is not whole")
check(F.rateWords(0.045) == "4.5%", "a rate under 10% has no tenth")
check(F.rateWords(nil) == nil && F.rateWords(0) == nil, "no rate draws a figure")
check(F.name("TAC/cETH") == "TAC/ETH" && F.name("cETH/cBTC") == "ETH/BTC" && F.name("cETH/cUSD") == "ETH/cUSD", "the pair is not named as Tacit's page names it")

// What a farm pays back: TAC and cTAC are TAC; wTAC is its own coin; cETH is ETH.
let paid = F.coins([W.Held(ticker: "wTAC", value: h(342_000_000), decimals: 8), W.Held(ticker: "TAC", value: h(9_910_000_000), decimals: 8),
                    W.Held(ticker: "cTAC", value: h(100_000_000), decimals: 8), W.Held(ticker: "cETH", value: h(5_120_000), decimals: 8),
                    W.Held(ticker: "cUSDC", value: h(2_000_000), decimals: 6), W.Held(ticker: "SPX", value: "0x0", decimals: 8)])
check(near(paid.tac, 100.1), "cTAC is not counted as TAC, or wTAC is")
check(near(paid.others["wTAC"], 3.42), "wTAC is not its own coin")
check(near(paid.others["ETH"], 0.0512) && near(paid.others["USDC"], 2) && paid.others["SPX"] == nil, "a coin is misnamed, misread, or nothing is kept")

// What a withdrawal pays back: the position's share of each side, the fee
// off the coin it is paid in, what it earned as wTAC; a side with no ticker
// named from the pair.
let back = F.payout(mine, in: r, fee: (coin: "ETH", amount: 0.01))
check(back.map(\.name) == ["ETH", "TAC", "wTAC"], "the coins coming back are not ETH, TAC and wTAC")
check(near(back.first { $0.name == "ETH" }?.amount, 0.0416475, 0.0001), "the fee is not taken off the ETH, or the share is wrong")
check(near(back.first { $0.name == "TAC" }?.amount, 100.027124, 0.000001), "TAC is not the position's share of the pool")
check(near(back.first { $0.name == "wTAC" }?.amount, 3.42), "what it earned is not wTAC")
let spx = F.Position(pair: "SPX/TAC", lpAsset: "0x6aee", shares: 508_265_523_775 * 0.01, pendingTAC: 0)
check(F.payout(spx, in: r).map(\.name) == ["SPX", "TAC"], "a side with no ticker is not named from the pair, or nothing earned shows")

// Needs you: a week before the end, and after it, only for a farm you are in.
let soon = F.Reading(pools: r.pools, active: true, endsAt: now.addingTimeInterval(3 * 86_400), asOf: now)
let far = F.Reading(pools: r.pools, active: true, endsAt: now.addingTimeInterval(20 * 86_400), asOf: now)
check(F.asks([mine], in: soon, now: now).count == 1 && F.asks([mine], in: soon, now: now).first?.ended == false, "a farm ending in three days is not said")
check(F.asks([mine], in: far, now: now).isEmpty, "a farm ending in twenty days is said")
check(F.asks([mine], in: ended, now: now).first?.ended == true, "an ended farm you are in is not said")
check(F.asks([], in: ended, now: now).isEmpty, "a farm you are not in is said")
// A share in no farm: read, to be withdrawn, and never said to stop earning.
let loose = F.position(.init(pair: "TAC/cETH", lpAsset: "0x17C5", shares: "0x10", pending: "0x0", loose: true))
check(loose?.shares == 16 && loose?.loose == true, "a share in no farm is not read, or not told from a bonded one")
check(F.asks([loose].compactMap { $0 }, in: ended, now: now).isEmpty, "a share in no farm is said to stop earning")

if failures > 0 { print("\(failures) assertion(s) failed"); exit(1) }
print("  ok   the wire, ETH in TAC, every rate, a position's worth, and the words")
SWIFT

build() { xcrun swiftc -O "$1" "$M/TacitEngineWire.swift" "$work/stub.swift" "$work/main.swift" -o "$2"; }
build "$M/TacitFarms.swift" "$work/t" 2>&1 | grep -E "error" || true
[[ -x "$work/t" ]] || fail "the shipped source did not compile"
"$work/t" || fail "assertions failed against the shipped source"

mutate() {
  local why="$1" expr="$2"
  cp "$M/TacitFarms.swift" "$work/m.swift"
  perl -0pi -e "$expr" "$work/m.swift"
  cmp -s "$M/TacitFarms.swift" "$work/m.swift" && fail "mutation matched nothing: $why"
  build "$work/m.swift" "$work/m" >/dev/null 2>&1 || fail "mutation did not compile: $why"
  if "$work/m" >/dev/null 2>&1; then fail "mutation SURVIVED — $why"; fi
  print "  ok   catches  $why"
}
mutate "the pool is not doubled"             's/return 2 \* side/return side/'
mutate "the bonded share is ignored"         's/let bonded = worth \* min\(1, pool\.staked \/ pool\.shares\)/let bonded = worth/'
mutate "ETH's price is inverted"             's/return p\.reserveB \/ p\.reserveA/return p.reserveA \/ p.reserveB/'
mutate "an ended round still pays"           's/guard reading\.active, pool\.shares > 0/guard pool.shares > 0/'
mutate "value units are not 8 decimals"      's/static let unit = 1e8/static let unit = 1e18/'
mutate "wTAC is folded into TAC"             's/\["TAC", "cTAC"\]/["TAC", "cTAC", "wTAC"]/'
mutate "Needs you speaks a month ahead"        's/static let askAhead: TimeInterval = 7 \* 86_400/static let askAhead: TimeInterval = 30 * 86_400/'
mutate "the fee is taken off every coin"       's/\$0\.coin == coin \? gross - \$0\.amount : gross/gross - \$0.amount/'
mutate "cETH's side is not priced"           's/else if pool\.a == "cETH" \{ side = ethInTAC\.map \{ pool\.reserveA \* \$0 \} \}//'
mutate "a share in no farm reads as bonded"    's/, loose: wire\.loose\)/)/'
mutate "a share in no farm is said to stop earning" 's/ && \$0\.loose != true//'

# Wiring: each is silent on screen, and each is money. Tokens released and not
# taken out were said to be out; a deposit not seen in the farm was said to be
# in it; and "Try again" over one that is in Tacit deposited a second time.
OUT="$M/TacitFarmOut.swift" JOIN="$M/TacitFarmJoin.swift" SHEET=Casberi/Casberi/Screens/TacitFarmJoinSheet.swift
still_in() { grep -q 'if freed != nil { throw TacitEngineWire.Failure(name: "TakeOut"' "$1" && grep -q 'if released.position { toTakeOut = (lpAsset, released.shares) }' "$1"; }
# The shares released are waited for by their amount, and the relay is held to the fee shown.
said_what() { grep -q 'let freed = toTakeOut?.lpAsset == lpAsset ? toTakeOut?.shares : nil' "$1" && grep -q 'farmTakeOut(lpAsset: lpAsset, shares: freed, fee: shown)' "$1" && grep -q 'let shown = feeFor == lpAsset ? feeUnits : nil' "$1"; }
not_seen() { grep -A2 'case .away:' "$1" | grep -q 'steps.unseen(' && grep -q 'if landed { step = .away; return }' "$1"; }
no_second() { awk '/case .failed where join.unbonded:/{a=NR} /case .failed:/{b=NR} END{exit (a&&b&&a<b)?0:1}' "$1"; }
still_in "$OUT" || fail "tokens released and not taken out are said to be out"
said_what "$OUT" || fail "an older loose share is taken for the released ones, or the relay takes more than the fee shown"
not_seen "$JOIN" || fail "a deposit not seen in the farm is said to be in it, or to have failed"
no_second "$SHEET" || fail "a deposit that is in Tacit can be made again"
drift() {
  local why="$1" check="$2" src="$3" expr="$4"
  cp "$src" "$work/d.swift"; perl -0pi -e "$expr" "$work/d.swift"
  cmp -s "$src" "$work/d.swift" && fail "mutation matched nothing: $why"
  "$check" "$work/d.swift" && fail "mutation SURVIVED — $why"
  print "  ok   catches  $why"
}
drift "tokens still in Tacit said to be out" still_in "$OUT" 's/if freed != nil \{ throw/if false { throw/'
drift "the released shares are not named"    said_what "$OUT" 's/shares: freed/shares: nil/'
drift "a deposit nobody saw is in the farm"  not_seen "$JOIN" 's/steps\.unseen\([^\n]*/steps.finish(from: .tacitJoin)/'
drift "a landed deposit is said to fail"     not_seen "$JOIN" 's/if landed \{ step = \.away; return \}//'
drift "a second deposit is offered"          no_second "$SHEET" 's/case \.failed where join\.unbonded:/case .failed where false:/'
print "✓ tacit farms: rates from Tacit's own pools, positions, what a farm pays back, a withdrawal's figures, Needs you, and what is in no farm (16 mutations)"
