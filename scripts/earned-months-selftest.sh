#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# earned-months-selftest.sh — what your money earned, by month.
#
# Home's Earned row and its module add up the rise between
# two readings of each place's own figure. A deposit counted as interest, or
# a first reading counted into this month, would be a false number about
# somebody's money. Compiles `EarnedMonths.swift` WHOLE and drives it, then
# mutates it to prove each check bites. `--self-test` is the same run.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="Casberi/Casberi/Model/EarnedMonths.swift"
STORE="Casberi/Casberi/Model/Earned.swift"
echo "earned-months self-test"
use() { grep -qF -- "$2" "$1" || { echo "✗ $3"; exit 1; } }
use "$STORE" 'guard !DemoMode.isActive else { return }' "the demo's figures would be written into the real months"
use "$STORE" 'yearly: whole(units) * (rate * 3 + 0.01))' "Aave's rise is no longer held to its rate, so a deposit reads as interest"
use "$STORE" '(lend.map(Self.aave) ?? [])' "Aave is noted off another place's read, so an old figure counts twice"
use Casberi/Casberi/Model/LendMove.swift 'Earned.shared.note(lend: self)' "a read of Aave is no longer counted"
use Casberi/Casberi/Model/TacitAccount.swift 'Earned.shared.note()' "a read of Tacit is no longer counted"
use Casberi/Casberi/Model/TacitStarfish.swift 'Earned.shared.note()' "a read of Starfish is no longer counted"
use Casberi/Casberi/Model/PrivateMoneyStore.swift 'Earned.shared.note()' "a read of Privacy Pools is no longer counted"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/earned-months.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failed = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("✗ \(what)"); failed += 1 } }
typealias E = EarnedMonths
var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "UTC")!
func day(_ m: Int, _ d: Int, _ h: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: m, day: d, hour: h))! }
func src(_ total: Double, _ at: Date, id: String = "a", place: String = "Tacit", price: Double = 2, claimed: Bool = false,
         since: Date? = nil, yearly: Double? = nil) -> E.Source {
    .init(id: id, place: place, total: total, price: price, at: at, claimed: claimed, since: since, yearly: yearly)
}
func run(_ s: [E.Source], start: Date = day(11, 1)) -> E.Book { s.reduce(E.Book(start: start)) { E.noting([$1], in: $0, calendar: cal) } }
func usd(_ b: E.Book, _ m: Int) -> Double { (b.months[String(format: "2026-%02d", m)] ?? [:]).values.reduce(0, +) }
func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

check(usd(run([src(50, day(12, 5))]), 12) == 0, "the first figure from a place counts for nothing")
check(usd(run([src(50, day(12, 5), since: day(10, 1))]), 12) == 0, "one begun before the phone counted is not this month's")
check(near(usd(run([src(3, day(12, 5), since: day(12, 1))]), 12), 6), "one begun since is counted whole, in dollars")
check(near(usd(run([src(50, day(12, 5)), src(53, day(12, 6))]), 12), 6), "a rise is what it earned, in dollars")
check(near(usd(run([src(50, day(12, 5)), src(53, day(12, 6)), src(53, day(12, 7)), src(54, day(12, 8))]), 12), 8), "rises add up, and nothing twice")
let same = run([src(50, day(12, 5)), src(53, day(12, 6))])
check(E.noting([src(53, day(12, 6))], in: same, calendar: cal) == same, "the same reading again changes nothing")
check(E.noting([src(60, day(12, 5, 12))], in: same, calendar: cal) == same, "an older reading changes nothing")
let across = run([src(10, day(11, 29)), src(14, day(12, 3))])
check(near(usd(across, 11), 4) && near(usd(across, 12), 4), "a rise over two months is shared between them by the days")
check(usd(run([src(50, day(12, 5)), src(20, day(12, 6))]), 12) == 0, "a figure that fell earned nothing")
check(near(usd(run([src(50, day(12, 5)), src(20, day(12, 6)), src(21, day(12, 7))]), 12), 2), "and counts on from where it fell to")
check(near(usd(run([src(50, day(12, 5), claimed: true), src(2, day(12, 6), claimed: true)]), 12), 4), "after a claim, what it says is new")
check(usd(run([src(2, day(12, 5), claimed: true), src(1.99, day(12, 6), claimed: true)]), 12) == 0, "a figure that dipped a hair is no claim")
// 100 a year at most: a day's 0.27.
check(usd(run([src(0, day(12, 5), yearly: 100), src(500, day(12, 6), yearly: 100)]), 12) == 0, "a deposit is not interest")
check(near(usd(run([src(0, day(12, 5), yearly: 100), src(500, day(12, 6), yearly: 100), src(500.2, day(12, 7), yearly: 100)]), 12), 0.4), "and interest counts on after it")
check(usd(run([src(500, day(12, 6), since: day(12, 5), yearly: 100)]), 12) == 0, "a deposit first seen is not interest either")
check(usd(run([src(1, day(12, 5)), src(9, day(12, 6), price: 0)]), 12) == 0, "no price, no dollars")
func part(_ total: Double, _ at: Date, _ name: String?) -> E.Source {
    .init(id: "p" + (name ?? ""), place: "Tacit", total: total, price: 2, at: at, part: name)
}
let split = run([part(1, day(12, 5), "farm"), part(1, day(12, 5), "starfish"), part(3, day(12, 6), "farm"), part(2, day(12, 6), "starfish")])
let parts = E.parts(split, of: "Tacit", month: day(12, 9), calendar: cal)
check(near(parts["farm"] ?? 0, 4) && near(parts["starfish"] ?? 0, 2), "each part says what it earned")
let mixed = run([part(1, day(12, 5), nil), part(1, day(12, 5), "farm"), part(3, day(12, 6), nil), part(2, day(12, 6), "farm")])
check(E.parts(mixed, of: "Tacit", month: day(12, 9), calendar: cal).isEmpty, "parts short of the whole say nothing")
let old = try! JSONDecoder().decode(E.Book.self, from: Data(#"{"start":0,"marks":{},"months":{"2026-12":{"Tacit":3}}}"#.utf8))
check(near(usd(old, 12), 3), "a book kept before there were parts still opens")
check(near(usd(run([src(1, day(12, 5)), src(9, day(12, 6), price: 0), src(9, day(12, 7))]), 12), 16), "and it is counted once there is one")
check(run([src(-1, day(12, 5)), src(.nan, day(12, 5))]).marks.isEmpty, "a figure that is no figure is not kept")
var b = E.Book(start: day(1, 1))
b.months = ["2026-10": ["Aave": 1], "2026-12": ["Tacit": 3, "Aave": 0.004, "Pools": 3.5]]
check(E.places(b, month: day(12, 9), calendar: cal).map(\.name) == ["Pools", "Tacit"], "places by what they made, none under half a cent")
check(E.months(b, now: day(12, 9), calendar: cal).map(\.usd) == [1, 0, 6.5], "from the first month that earned, an empty one between kept")
check(E.months(E.Book(start: day(1, 1)), now: day(12, 9), calendar: cal).isEmpty, "nothing earned draws no months")
exit(failed == 0 ? 0 : 1)
SWIFT
run() { swiftc -Onone "$1" "$TMP/main.swift" -o "$2" 2>"$2.err" || { head -20 "$2.err"; return 2; }; "$2"; }
run "$SRC" "$TMP/run" || { echo "✗ EarnedMonths failed its checks"; exit 1; }
n=0
mutate() {
    local d="$TMP/m$((++n))"; mkdir "$d"
    python3 - "$SRC" "$d/EarnedMonths.swift" "$2" "$3" <<'P'
import sys
s=open(sys.argv[1]).read(); assert s.count(sys.argv[3])==1, "mutation does not apply: "+sys.argv[3]
open(sys.argv[2],'w').write(s.replace(sys.argv[3],sys.argv[4]))
P
    local rc=0; run "$d/EarnedMonths.swift" "$d/run" >"$d/out" || rc=$?
    [[ $rc == 1 ]] || { echo "✗ not caught (rc $rc): $1"; exit 1; }
    echo "  ✓ caught: $1"
}
mutate "a figure from before counting began" "since >= book.start, " ""
mutate "a deposit taken for interest" "if let yearly = s.yearly, rise > yearly * span / (365 * 86_400) { return }" ""
mutate "a claim's new figure dropped" "s.claimed && s.total < mark.total / 2 ? s.total : 0" "0"
mutate "a fall counted as a claim" "s.claimed && s.total < mark.total / 2 ? s.total : 0" "s.total"
mutate "a dip counted as a claim" " && s.total < mark.total / 2" ""
mutate "an older reading let in" "guard s.at > mark.at else { continue }" ""
mutate "a rise all put in its last month" "var start = from" "var start = max(from, calendar.dateInterval(of: .month, for: s.at)!.start)"
mutate "tokens said as dollars" "let usd = rise * s.price *" "let usd = rise *"
mutate "a part short of its month said as all of it" "< 0.005 ? parts : [:]" "< 5000 ? parts : [:]"
echo "✓ earned-months self-test passed ($n mutations caught)"
