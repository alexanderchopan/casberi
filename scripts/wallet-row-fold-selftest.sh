#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Steady-rows self-test (owner, 2026-12-10) — Transactions draws one row shape,
# a swap as one row, and a day's repeats as one row that opens in place:
#
#   Casberi/Casberi/Model/WalletRowFold.swift   compiled WHOLE and unmodified
#   Casberi/Casberi/Model/WalletDust.swift      compiled WHOLE (the zero rule)
#
# The failures that would read fine on screen and be wrong:
#
#   • MONEY DROPPED. A leg with dollars of its own absorbed into a swap, or a
#     row hidden that the day's figure counts and the list no longer shows.
#   • ACROSS DAYS. Monday's sends folded into Sunday's.
#   • A WARNING FOLDED. A marked row, a row still moving, a move between your
#     own accounts: they stand.
#   • A LONE APPROVAL HIDDEN. A key given with no swap to say it is its own row.
#   • A ZERO SEND HIDDEN. "0.0000 ETH" you sent is yours, not a stranger's dust.
#
# Each mutation below breaks one rule in a copy of the file and must make the
# checks fail: a check that cannot fail certifies nothing.
#
# And the wiring: Transactions asks this plan, inside its one layout pass.
set -euo pipefail
cd "$(dirname "$0")/.."

FOLD="Casberi/Casberi/Model/WalletRowFold.swift"
DUST="Casberi/Casberi/Model/WalletDust.swift"
ROOM="Casberi/Casberi/Screens/FeedScreen+WalletRoom.swift"
for f in "$FOLD" "$DUST" "$ROOM"; do [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }; done
TMP=$(mktemp -d /tmp/wallet-row-fold-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias F = WalletRowFold
let t0 = Date(timeIntervalSince1970: 1_765_000_000)
func at(_ minutes: Double) -> Date { t0.addingTimeInterval(minutes * 60) }
func r(_ id: String, _ act: F.Act, day: String = "Yesterday", key: String? = nil, usd: Double? = nil,
       amount: String? = nil, symbol: String? = nil, tx: String? = nil, wallet: String? = "0xme",
       venue: String? = nil, party: String? = nil, minute: Double = 0, stands: Bool = false) -> F.Facts {
    F.Facts(id: id, day: day, act: act, key: key, usd: usd, amount: amount, symbol: symbol, tx: tx,
            wallet: wallet, venue: venue, party: party, at: at(minute), stands: stands)
}

// Repeats fold: one day, one act, one other side.
let sends = [r("s1", .sent, key: "0xaccountless", usd: 2.00, amount: "0.0013", symbol: "ETH", minute: 30),
             r("s2", .sent, key: "0xaccountless", usd: 1.02, amount: "0.0007", symbol: "ETH", minute: 20),
             r("s3", .sent, key: "0xaccountless", usd: 1.02, amount: "0.0007", symbol: "ETH", minute: 10)]
var p = F.plan(sends)
check(p.folds.count == 1 && p.folds[0].ids == ["s1", "s2", "s3"], "three sends to one name fold, in the order drawn")
check(abs((p.folds.first?.usd ?? 0) - 4.04) < 0.0001, "the fold's dollars are the sum")
check(p.folds.first?.amount == "0.0027", "the fold's quantity is the sum, to the places shown")
check(F.drawn(["s1", "s2", "s3"], plan: p, open: []) == [.head(p.folds[0])], "shut, the fold is one row")
check(F.drawn(["s1", "s2", "s3"], plan: p, open: [p.folds[0].key])
      == [.head(p.folds[0]), .child("s1", of: p.folds[0].key), .child("s2", of: p.folds[0].key), .child("s3", of: p.folds[0].key)],
      "open, its members stand under it")
check(p.folds[0].key.hasPrefix(F.keyPrefix), "a fold's key never meets a day label in the shared open set")

// Different days do not fold; different acts, tokens and people do not.
p = F.plan([r("a", .sent, day: "Monday", key: "0xa", usd: 1, amount: "1", symbol: "ETH"),
            r("b", .sent, day: "Sunday", key: "0xa", usd: 1, amount: "1", symbol: "ETH")])
check(p.folds.isEmpty, "Monday's send never folds into Sunday's")
p = F.plan([r("a", .sent, key: "0xa", usd: 1, amount: "1", symbol: "ETH"),
            r("b", .received, key: "0xa", usd: 1, amount: "1", symbol: "ETH")])
check(p.folds.isEmpty, "a send and a receive do not fold")
p = F.plan([r("a", .sent, key: "0xa", usd: 1, amount: "1", symbol: "ETH"),
            r("b", .sent, key: "0xa", usd: 1, amount: "1", symbol: "USDC")])
check(p.folds.isEmpty, "two tokens do not fold")
p = F.plan([r("a", .sent, key: "0xa", usd: 1, amount: "1", symbol: "ETH"),
            r("b", .sent, key: "0xb", usd: 1, amount: "1", symbol: "ETH")])
check(p.folds.isEmpty, "two people do not fold")
p = F.plan([r("a", .sent, key: "0xa", usd: 1, amount: "1", symbol: "ETH"),
            r("b", .sent, key: "0xa", amount: "1", symbol: "ETH")])
check(p.folds.isEmpty, "a priced row and an unpriced one do not fold (a part of a sum is no sum)")
p = F.plan([r("a", .sent, amount: "1", symbol: "ETH"), r("b", .sent, amount: "1", symbol: "ETH")])
check(p.folds.isEmpty, "rows with no other side never fold")
p = F.plan([r("a", .sent, key: "0xa", usd: 1, amount: "1", symbol: "ETH", stands: true),
            r("b", .sent, key: "0xa", usd: 1, amount: "1", symbol: "ETH")])
check(p.folds.isEmpty, "a marked or moving row stands")

// Aztec's private receives with no price fold, the sum to the places shown.
p = F.plan([r("z1", .receivedPrivately, key: "aztec", amount: "0.000498", symbol: "WETH"),
            r("z2", .receivedPrivately, key: "aztec", amount: "0.000498", symbol: "WETH")])
check(p.folds.count == 1 && p.folds[0].usd == nil && p.folds[0].amount == "0.000996",
      "two private receives fold, unpriced, 0.000996 WETH")

// NFT mints fold under one key.
p = F.plan([r("m1", .minted, key: "nft"), r("m2", .minted, key: "nft"), r("m3", .minted, key: "nft")])
check(p.folds.count == 1 && p.folds[0].ids.count == 3 && p.folds[0].amount == nil, "three mints fold, no quantity")

// A swap absorbs its money-less legs on its transaction, never one with dollars.
let swapDay = [r("sw", .swapped, key: "eth→usdc", amount: "0.1000", symbol: "USDC", tx: "0xh1", minute: 5),
               r("leg", .received, key: "0x3c86", amount: nil, symbol: "ETH", tx: "0xh1", minute: 5),
               r("zero", .sent, key: "0x3c86", amount: "0", symbol: "ETH", tx: "0xh1", minute: 5),
               r("paid", .sent, key: "0xrouter", usd: 3, amount: "0.001", symbol: "ETH", tx: "0xh1", minute: 5),
               r("other", .received, key: "0x765e", amount: nil, symbol: "ETH", tx: "0xh9", minute: 4),
               r("elsewhere", .received, key: "0x3c86", amount: nil, symbol: "ETH", tx: "0xh1", wallet: "0xother", minute: 5)]
p = F.plan(swapDay)
check(p.absorbed["leg"] == "sw" && p.absorbed["zero"] == "sw", "a swap's legs with no money leave the list")
check(p.absorbed["paid"] == nil, "a leg with its own dollars is never absorbed")
check(p.absorbed["other"] == nil, "a bare row on another transaction stands")
check(p.absorbed["elsewhere"] == nil, "a leg in another of your wallets is not this swap's")

// An approval for a swap becomes its line; a lone one stands.
let approvals = [r("ap", .approved, key: "aerodrome", amount: "1.16", symbol: "USDC", wallet: "0xme",
                   venue: "Aerodrome", party: "0xaero", minute: 0),
                 r("sw2", .swapped, key: "usdc→eth", amount: "0.0008", symbol: "ETH", tx: "0xh2", venue: nil,
                   party: "0xaero", minute: 1),
                 r("lone", .approved, key: "1inch", amount: "5", symbol: "USDC", venue: "1inch", party: "0x1inch", minute: 0),
                 r("late", .approved, key: "aerodrome", venue: "Aerodrome", party: "0xaero", minute: 300)]
p = F.plan(approvals)
check(p.absorbed["ap"] == "sw2" && p.venues["sw2"] == "Aerodrome", "an approval just before a swap to its venue becomes \"Swapped on Aerodrome\"")
check(p.absorbed["lone"] == nil, "an approval with no swap stands")
check(p.absorbed["late"] == nil, "an approval after the swap is not the swap's")
p = F.plan([r("ap", .approved, key: "uniswap", tx: "0xh3", venue: "Uniswap", minute: 0),
            r("sw", .swapped, key: "eth→usdc", tx: "0xh3", venue: "Uniswap", minute: 0)])
check(p.absorbed["ap"] == "sw" && p.venues["sw"] == nil, "an approval on the swap's transaction folds in; a swap that names its venue keeps it")
p = F.plan([r("ap", .approved, key: "aerodrome", venue: "Aerodrome", party: "0xaero", minute: 0),
            r("sw", .swapped, key: "eth→usdc", venue: "Uniswap", party: "0xuni", minute: 2)])
check(p.absorbed["ap"] == nil, "an approval to another venue is not the swap's")

// A swap never folds (owner, 2026-12-15): two trades at two prices are two rows.
p = F.plan([r("x1", .swapped, key: "eth→usdc", usd: 0.10, amount: "0.1000", symbol: "USDC", tx: "0x1"),
            r("x2", .swapped, key: "eth→usdc", usd: 0.01, amount: "0.0100", symbol: "USDC", tx: "0x2")])
check(p.folds.isEmpty, "two ETH → USDC swaps are two rows")

// A quantity loses the zeros that say nothing, never a digit that counts.
check(F.tidy("1240.0000", dollar: true) == "1240" && F.tidy("0.1000", dollar: true) == "0.10"
      && F.tidy("1.5000", dollar: false) == "1.5" && F.tidy("0.0042", dollar: true) == "0.0042"
      && F.tidy("0.000498", dollar: false) == "0.000498" && F.tidy("12", dollar: false) == "12",
      "a quantity is tidied without rounding")

// Nothing that counts is hidden: the signed sum over what is drawn equals the
// signed sum over every row, whatever folds and absorbs.
func signed(_ f: F.Facts) -> Double {
    guard let usd = f.usd else { return 0 }
    switch f.act { case .sent, .sentPrivately: return -usd
                   case .received, .receivedPrivately: return usd
                   default: return 0 }
}
let day = sends + swapDay + approvals + [r("z1", .receivedPrivately, key: "aztec", amount: "0.000498", symbol: "WETH")]
p = F.plan(day)
let all = day.reduce(0) { $0 + signed($1) }
let byID = Dictionary(uniqueKeysWithValues: day.map { ($0.id, $0) })
var shown = 0.0
for item in F.drawn(day.map(\.id), plan: p, open: []) {
    switch item {
    case .row(let id): shown += signed(byID[id]!)
    case .head(let fold): shown += fold.ids.reduce(0) { $0 + signed(byID[$1]!) }
    case .child: break
    }
}
check(abs(all - shown) < 0.0001, "the day's dollars are the same drawn as counted (\(all) vs \(shown))")
check(p.absorbed.keys.allSatisfy { byID[$0]?.usd == nil }, "nothing with dollars ever leaves the list")

// Zero quantities.
check(F.isZero("0.0000") && F.isZero("0") && !F.isZero(nil) && !F.isZero("0.0001"), "a zero quantity reads as zero")
check(F.sum(["1,240", "0.5"]) == "1,240.5", "a sum keeps the thousands")
check(F.sum(["1", nil]) == nil, "a sum with a missing quantity is none")

typealias W = WalletDust
check(W.isDust(.init(received: true, usd: nil, counterparty: "0xstranger", zero: true), paidOrNamed: []),
      "a stranger's zero-quantity arrival, unpriced, is dust")
check(!W.isDust(.init(received: false, usd: nil, counterparty: "0xstranger", zero: true), paidOrNamed: []),
      "a zero-quantity send of yours stands")
check(!W.isDust(.init(received: true, usd: nil, counterparty: "0xfriend", zero: true), paidOrNamed: ["0xfriend"]),
      "a friend's zero stands")
check(!W.isDust(.init(received: true, usd: nil, flagged: true, counterparty: "0xstranger", zero: true), paidOrNamed: []),
      "a marked zero stands with its mark")

if failures > 0 { print("✗ wallet-row-fold-selftest: \(failures) failure(s)"); exit(1) }
print("✓ wallet-row-fold-selftest: repeats fold by day, a swap absorbs its money-less legs and its approval, nothing counted is hidden")
SWIFT

run() {  # $1 fold file, $2 dust file → exit code of the checks
  swiftc -O -o "$TMP/run" "$1" "$2" "$TMP/main.swift" 2>"$TMP/build.log" \
    || { cat "$TMP/build.log"; echo "✗ wallet-row-fold-selftest did not compile"; return 2; }
  "$TMP/run"
}
run "$FOLD" "$DUST"

# Mutations: each must turn the checks red.
mutate() {  # $1 label, $2 file to mutate, $3 perl substitution
  local copy="$TMP/m-$(basename "$2")"
  perl -0pe "$3" "$2" > "$copy"
  cmp -s "$copy" "$2" && { echo "✗ mutation '$1' changed nothing — the selftest's anchor moved"; exit 1; }
  local fold="$FOLD" dust="$DUST"
  [[ "$2" == "$FOLD" ]] && fold="$copy"
  [[ "$2" == "$DUST" ]] && dust="$copy"
  if run "$fold" "$dust" > "$TMP/mut.log" 2>&1; then
    echo "✗ mutation '$1' survived — the checks cannot see it"; exit 1
  fi
}
mutate "fold across days" "$FOLD" 's/\[row\.day, row\.act\.rawValue/[row.act.rawValue/'
mutate "absorb a leg with dollars" "$FOLD" 's/guard let tx = row\.tx, row\.usd == nil, isNothing\(row\.amount\),\s+/guard let tx = row.tx, /'
mutate "fold a standing row" "$FOLD" 's/where plan\.absorbed\[row\.id\] == nil && !row\.stands && /where plan.absorbed[row.id] == nil && /'
mutate "fold two swaps" "$FOLD" 's/ && row\.act != \.swapped \{/ {/'
mutate "round a small dollar quantity" "$FOLD" 's/if dollar, places\.count == 1 \{ places \+= "0" \}/if dollar { places = places.prefix(2) }/'
mutate "absorb any approval" "$FOLD" 's/guard let swap = next else \{ continue \}/guard let swap = next ?? swaps.first else { continue }/'
mutate "fold a zero send as dust" "$DUST" 's/guard f\.received == true, /guard f.received != nil, /'
echo "✓ wallet-row-fold-selftest: 7 mutations caught"

grep -q 'WalletRowFold.plan(' "$ROOM" || { echo "✗ Transactions no longer asks WalletRowFold"; exit 1; }
grep -q 'WalletRowFold.drawn(' "$ROOM" || { echo "✗ Transactions no longer draws the plan"; exit 1; }
