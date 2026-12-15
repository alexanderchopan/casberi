#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Swap price-check self-test (improve spec 2026-12-10 item 17):
#
#   Casberi/Casberi/Model/SwapPriceCheck.swift   compiled WHOLE and unmodified
#
# What would make a swap's minimum rest on one unchecked node again, each
# silent on screen:
#
#   • NO PRICE BLOCKS. A token DeFiLlama does not price must leave the swap alone.
#   • DECIMALS IGNORED. USDC's 6 against ETH's 18 must not read as a 10^12 gap.
#   • FEES COUNTED AS LOSS. A 1% pool paying 1% under the market is fine.
#   • THE DIRECTION FLIPPED. Paying MORE than the market is never a warning.
#   • A DYNAMIC v4 FEE (the 0x800000 flag) READ AS 838%.
#
# And the wiring: the quote checks, refuses and carries the warning.
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/SwapPriceCheck.swift"
[[ -f "$SRC" ]] || { echo "✗ $SRC not found"; exit 1; }
TMP=$(mktemp -d /tmp/swap-price-check-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias C = SwapPriceCheck
func near(_ a: Double?, _ b: Double) -> Bool { a.map { abs($0 - b) < 1e-6 } ?? false }

// 1 ETH (18) for 3,000 USDC (6), ETH $3,000, USDC $1: at the market.
let eth = "1000000000000000000"
check(near(C.shortfall(sold: eth, bought: "3000000000", sellDecimals: 18, buyDecimals: 6, sellUSD: 3000, buyUSD: 1), 0),
      "decimals: 1 ETH for 3,000 USDC is the market")
check(near(C.shortfall(sold: eth, bought: "2700000000", sellDecimals: 18, buyDecimals: 6, sellUSD: 3000, buyUSD: 1), 0.1),
      "2,700 USDC for 1 ETH is 10% under")
check((C.shortfall(sold: eth, bought: "3300000000", sellDecimals: 18, buyDecimals: 6, sellUSD: 3000, buyUSD: 1) ?? 0) < 0,
      "paying more than the market is negative")
check(C.shortfall(sold: eth, bought: "3000000000", sellDecimals: 18, buyDecimals: 6, sellUSD: nil, buyUSD: 1) == nil, "no sell price: nil")
check(C.shortfall(sold: eth, bought: "3000000000", sellDecimals: 18, buyDecimals: 6, sellUSD: 3000, buyUSD: 0) == nil, "zero price: nil")
check(C.shortfall(sold: "0", bought: "3000000000", sellDecimals: 18, buyDecimals: 6, sellUSD: 3000, buyUSD: 1) == nil, "nothing sold: nil")

check(C.verdict(shortfall: nil, fees: 0.003) == .unchecked, "no price never blocks")
check(C.verdict(shortfall: 0.01, fees: 0.01) == .fine, "a 1% pool 1% under is fine")
check(C.verdict(shortfall: -0.2, fees: 0.003) == .fine, "paying more is fine")
check(C.verdict(shortfall: 0.05, fees: 0.003) == .warn(0.05), "5% under a 0.3% pool warns")
check(C.verdict(shortfall: 0.12, fees: 0.003) == .refuse(0.12), "12% under a 0.3% pool refuses")
check(C.verdict(shortfall: 0.033, fees: 0.003) == .fine, "at the allowance: fine")

check(near(C.feeFraction([3000], hops: 1), 0.003), "one 0.3% hop")
check(near(C.feeFraction([3000, 500], hops: 2), 1 - 0.997 * 0.9995), "two hops compound")
check(near(C.feeFraction([], hops: 2), 1 - 0.99 * 0.99), "unread fees: 1% a hop")
check(near(C.feeFraction([8_388_608], hops: 1), 0.01), "a dynamic v4 fee is 1%, not 838%")

check(C.words(.warn(0.072)) == "Pays 7.2% under the market price", "words: \(C.words(.warn(0.072)) ?? "nil")")
check(C.words(.warn(0.15)) == "Pays 15% under the market price", "words whole from 10%")
check(C.words(.fine) == nil && C.words(.unchecked) == nil && C.words(.refuse(0.2)) == nil, "only a warning has words")
if failures > 0 { print("✗ swap-price-check-selftest: \(failures) failure(s)"); exit(1) }
print("✓ swap-price-check-selftest: the pools' price is held to the market's, never blocked without one")
SWIFT

swiftc -O -o "$TMP/run" "$SRC" "$TMP/main.swift" 2>"$TMP/build.log" \
  || { cat "$TMP/build.log"; echo "✗ swap-price-check-selftest did not compile"; exit 1; }
"$TMP/run"

W="Casberi/Casberi/Model/YourAccountChain+Swap.swift"
grep -q 'SwapPriceCheck.verdict' "$W" || { echo "✗ swapQuote no longer checks the market price"; exit 1; }
grep -q 'case .refuse(let off): throw' "$W" || { echo "✗ swapQuote no longer refuses far off the market"; exit 1; }
grep -q 'quote.offMarket = off' "$W" || { echo "✗ swapQuote no longer carries the warning"; exit 1; }
