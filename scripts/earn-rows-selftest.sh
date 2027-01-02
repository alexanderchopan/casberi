#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# earn-rows-selftest.sh — what Earn's table does with a row.
#
# Earn is one table: a row a pool, and a tap on a row leads to its Deposit or
# its Withdraw. A row that led to the wrong side, a dimmed row that still
# took a tap, or a row you have money in folded out of sight would each send
# somebody's money, or hide it, against what the page says. Compiles
# `EarnRows.swift` WHOLE and drives it, then mutates it to prove each check
# bites. `--self-test` is the same run.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="Casberi/Casberi/Model/EarnRows.swift"
PAGE="Casberi/Casberi/Screens/MoveLend.swift"
TABLE="Casberi/Casberi/Screens/EarnTable.swift"
echo "earn-rows self-test"
use() { grep -qF -- "$2" "$1" || { echo "✗ $3"; exit 1; } }
gone() { ! grep -rqF -- "$2" ${=1} || { echo "✗ $3"; exit 1; } }
use "$PAGE" 'switch EarnRows.door(held: has, asks: asks)' "a row's tap is no longer decided by the rules checked here"
use "$PAGE" 'EarnRows.dims(held: has, name: name, asks: asks, wanted: wanted)' "a row's dimming is no longer decided by the rules checked here"
use "$PAGE" 'EarnRows.pointsADollar(perDay: perDay, usd: poolsPriced ? poolsUSD : 0)' "the points rate is no longer the one checked here"
use "$PAGE" 'dim: asks != nil), at: after + 1)' "the points row would take a tap under Deposit or Withdraw, and it moves nothing"
# The cards hold still: Deposit and Withdraw stand where Send's From and To do,
# the first row lands on Home's first card, and pressing a key moves nothing.
use "$PAGE" 'restHead.opacity(asking == nil ? 1 : 0)' "Earn's two keys no longer stand in From and To's place"
use "$PAGE" 'askedHead(.takeBack).hidden()' "Earn's head is no longer as tall as its question, so the rows shift when a key goes down"
use "$PAGE" 'private static var cardTop: CGFloat { -(DS.Space.s1 * 6) }' "Earn's top moved: measure its first row against Home's first card before changing it"
gone "$PAGE" 'earningHead' "Earn's figure is back over the table, pushing its rows off Home's cards"
gone "$PAGE" 'proxy.scrollTo(Self.earnTop' "pressing a key on Earn scrolls the page again"
use "$TABLE" 'HomeStack(cards: lines.count, lines: HomeHeadShape.lines)' "Earn's table no longer shares Home's height, as Send's does"
# Private and Public first, as Receive and Send ask, and one side's table alone.
use "$PAGE" 'EarnTable(side: table, rows: rows.filter(table.has), mask: mask)' "Earn's table shows both sides again, or shows its figures while balances are hidden"
use "$PAGE" 'switch EarnRows.back(open: side != nil, asks: asking != nil, askedInside: askedInside)' "Back on Earn is no longer decided by the rules checked here"
use "$PAGE" '.transition(.cardOpens(from: sides.firstIndex(of: table) ?? 0' "a side of Earn no longer opens out of its card"
use "$TABLE" 'here.contains(where: \.unread) ? mask ?? "–"' "a side's card adds up money it has no price for as nothing"
use "$TABLE" 'mask ?? MoveSentence.money(have, whole: true)' "a side's card says what you have while balances are hidden"
use "$TABLE" 'EarnRows.fold(held: here.map(\.held), whole: whole.contains(place) || rows.count <= EarnRows.fits)' "the table folds its rows by another rule"
use "$TABLE" 'if let act = r.act, !r.dim {' "a dimmed row still takes a tap"
# Every cell says something a column can hold. A real account holds dust, waits on rates and has AZTEC on its way back,
# and the demo none of them: "$0.000022" ran over the rate beside it, a rate not read left a hole, and AZTEC asked back said "$0.00".
SEND="Casberi/Casberi/Screens/MoveSentence.swift"
use "$SEND" 'if usd > 0, usd < 0.01 { return BalancePrivacy.shared.value("<1¢") }' "dust is written out to its last digit again, over the column beside it"
use "$PAGE" 'EarnRows.have(held: has, read: read, usd: usd)' "what You have says is no longer decided by the rules checked here"
use "$PAGE" 'usd: move.there(m).flatMap' "AZTEC on its way back from Olla is counted as nothing again"
use "$PAGE" 'read: move.emptyIsKnown(m)' "AZTEC says nothing is there when Olla's requests were not heard"
use "$PAGE" '!PrivateMoney.testnets.contains(row.chainId), let network' "a test network's money takes the real token's row"
use "$PAGE" 'read: starfish.isCurrent,' "an old reading of Tacit says nothing is there"
use "$PAGE" 'read: tide.isCurrent,' "an old reading of the Tide Pool says nothing is there"
use "$PAGE" 'was: was.map { MoveSentence.money($0, whole: true) }' "a first deposit's row starts at a dash, not at nothing"
use "$PAGE" 'Task { await readPoolsRates() }' "Earn waits for Home to ask for Privacy Pools' rates, and has none when opened first"
use "$TABLE" 'cell(r.earns ?? "–")' "a rate not known leaves a hole in the table"
use "$TABLE" '?? (r.held && !r.unread ? nil : "–"), quiet: !r.held)' "what you have, not known, leaves a hole in the table"
use "$TABLE" '.dsText(stacked ? .heading20 : .label15)' "a pair's name shrinks beside a token's that does not"
use "$TABLE" 'noted: noted, folds: true)' "N more is drawn by another row, a size larger than the names over it"
use "$TABLE" '.padding(.leading, DS.Space.s1).frame(minWidth: earnedWide, alignment: .trailing)' "a six-figure sum runs over the figure beside it"
gone "$TABLE" 'ViewThatFits' "a network stands beside one token and under the next"
# A deposit goes into Earn: its bar into the key, never the month's "spent", and its row says the old figure until it gives.
STEPS="Casberi/Casberi/Screens/PrivateStepRows.swift"
LAND="Casberi/Casberi/Shell/EarnLanding.swift"
use "$STEPS" 'PageRow.shown(deposit ? EarnLanding.key : HomeChat.Row.month.id, itself: deposit)' "a deposit's bar goes into what you spent again"
use "$LAND" 'usd >= one.before + one.added / 2 else { return nil }' "a row could roll to a figure the chain has not said"
use "$TABLE" 'r.rises ? r.was : r.have' "Earn shows the deposit before its row gives"
use "$STEPS" 'if dropped != run.started { stands = $0 }' "the bar measures itself while it moves, so it stops halfway to where it goes"
# One Earn page: the page that asked where a token earns is gone, and nothing leads to it.
gone "Casberi/Casberi/Screens Casberi/Casberi/Model Casberi/Casberi/Shell" 'earnAskDraft' "something still opens the page Earn's table replaced"
gone "Casberi/Casberi/Screens Casberi/Casberi/Model Casberi/Casberi/Shell" 'Make it earn' "the app still names the page Earn's table replaced"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/earn-rows.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failed = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("✗ \(what)"); failed += 1 } }
typealias R = EarnRows
check(R.door(held: true, asks: nil) == .take, "at rest, a row with money in it opens its Withdraw")
check(R.door(held: false, asks: nil) == .put, "at rest, a row with none opens its Deposit")
check(R.door(held: true, asks: .deposit) == .put && R.door(held: false, asks: .deposit) == .put, "Deposit down, every row deposits")
check(R.door(held: true, asks: .withdraw) == .take, "Withdraw down, a row with money in it withdraws")
check(R.door(held: false, asks: .withdraw) == .none, "Withdraw down, a row with nothing in it opens nothing")
check(R.back(open: false, asks: false, askedInside: false) == .leave, "with nothing open, Back leaves")
check(R.back(open: true, asks: false, askedInside: false) == .shut, "a side open, Back shuts it")
check(R.back(open: false, asks: true, askedInside: false) == .letGo, "a key down, Back lets it go")
check(R.back(open: true, asks: true, askedInside: true) == .letGo, "a key put down inside a side goes first")
check(R.back(open: true, asks: true, askedInside: false) == .shut, "a side opened under a key shuts first")
check(R.dims(held: false, name: "ETH", asks: .withdraw, wanted: nil), "withdrawing, a row with nothing in it dims")
check(!R.dims(held: true, name: "ETH", asks: .withdraw, wanted: "USDC"), "withdrawing, what you have never dims for a token held on Home")
check(!R.dims(held: false, name: "ETH", asks: nil, wanted: nil), "at rest nothing dims")
check(!R.dims(held: false, name: "ETH", asks: .deposit, wanted: nil), "depositing with no token said, nothing dims")
check(R.dims(held: true, name: "ETH", asks: .deposit, wanted: "USDC"), "held for USDC, an ETH row dims")
check(!R.dims(held: false, name: "USDC", asks: .deposit, wanted: "USDC"), "held for USDC, a USDC row stays lit")
check(R.takes("TAC/ETH", "ETH") && R.takes("TAC/ETH", "TAC"), "a pool takes either side")
check(R.takes("ETH/cETH", "eth") && R.takes("cETH/TAC", "ETH"), "Tacit's cETH is ETH")
check(!R.takes("wstETH", "ETH") && !R.takes("USDC", "USD") && !R.takes("TAC/ETH", "USDC"), "a token is not taken for another by part of its name")
check(R.have(held: true, read: true, usd: 12) == 12 && R.have(held: true, read: true, usd: nil) == nil, "held with no price is not known, never nothing")
check(R.have(held: false, read: true, usd: nil) == 0, "read and empty is nothing")
check(R.have(held: false, read: false, usd: nil) == nil, "not read is not known, never nothing")
check(R.leads((true, 1), (false, 0)) && !R.leads((false, 0), (true, 1)), "what you have leads what you do not")
check(R.leads((true, 0), (false, 0)) && !R.leads((false, 0), (true, 0)), "and leads it with no price to its name")
check(R.leads((true, 9), (true, 1)) && !R.leads((true, 1), (true, 9)), "more leads less")
check(!R.leads((false, 0), (false, 0)), "two you have nothing in keep their order")
func f(_ h: [Bool], _ whole: Bool = false) -> [Int] { let x = R.fold(held: h, whole: whole); return [x.shown, x.more] }
check(f([true, true, false, false, false, false]) == [2, 4], "the two you have, then four more")
check(f([true, true, true, true, true]) == [3, 2], "your biggest three, then the rest")
check(f([false, false, false, false]) == [1, 3], "a place you have nothing in shows its first row")
check(f([true, false]) == [2, 0] && f([true, true, true, true]) == [4, 0], "one row left over is simply shown")
check(f([true]) == [1, 0] && f([]) == [0, 0], "a short place is shown whole")
check(f([true, false, false, false], true) == [4, 0], "opened, every row stands")
check(R.fold(held: [true, true, false, false], whole: false).shown >= 2, "a row you have money in is never folded behind another you have none in")
check(R.pointsADollar(perDay: 1366, usd: 1366) == 1, "a point a dollar a day")
check(R.pointsADollar(perDay: 8196, usd: 1366) == 6, "six, early")
check(R.pointsADollar(perDay: 0, usd: 1366) == 1 && R.pointsADollar(perDay: 50, usd: 0) == 1, "unread, the plain rate")
check(R.pointsADollar(perDay: 100, usd: 1000) == 1, "never under the plain rate")
exit(failed == 0 ? 0 : 1)
SWIFT
run() { swiftc -Onone "$1" "$TMP/main.swift" -o "$2" 2>"$2.err" || { head -20 "$2.err"; return 2; }; "$2"; }
run "$SRC" "$TMP/run" || { echo "✗ EarnRows failed its checks"; exit 1; }
n=0
mutate() {
    local d="$TMP/m$((++n))"; mkdir "$d"
    python3 - "$SRC" "$d/EarnRows.swift" "$2" "$3" <<'P'
import sys
s=open(sys.argv[1]).read(); assert s.count(sys.argv[3])==1, "mutation does not apply: "+sys.argv[3]
open(sys.argv[2],'w').write(s.replace(sys.argv[3],sys.argv[4]))
P
    local rc=0; run "$d/EarnRows.swift" "$d/run" >"$d/out" || rc=$?
    [[ $rc == 1 ]] || { echo "✗ not caught (rc $rc): $1"; exit 1; }
    echo "  ✓ caught: $1"
}
mutate "Withdraw opening a deposit where nothing is held" "case .withdraw: held ? .take : .none" "case .withdraw: held ? .take : .put"
mutate "Deposit down, a held row still withdrawing" "case .deposit: .put" "case .deposit: held ? .take : .put"
mutate "at rest, a held row depositing" "case nil: held ? .take : .put" "case nil: .put"
mutate "withdrawing, empty rows left lit" "if asks == .withdraw { return !held }" ""
mutate "Back shutting a side before the key put down in it" "if open, !(asks && askedInside) { return .shut }" "if open { return .shut }"
mutate "Back leaving with a key down" "return asks ? .letGo : .leave" "return .leave"
mutate "a held token dimming nothing" "return !takes(name, wanted)" "return false"
mutate "a token taken by part of its name" '$0.uppercased() == want || $0.uppercased() == "C" + want' '$0.uppercased().contains(want)'
mutate "cETH not taken for ETH" ' || $0.uppercased() == "C" + want' ""
mutate "an unread place said to be empty" "held ? usd : read ? 0 : nil" "held ? usd : 0"
mutate "money with no price said to be nothing" "held ? usd : read ? 0 : nil" "held ? usd ?? 0 : read ? 0 : nil"
mutate "what you have not leading" "a.held != b.held ? a.held : a.worth > b.worth" "a.worth > b.worth"
mutate "a place you have nothing in shown whole" "mine == 0 ? min(1, held.count) : min(3, mine)" "mine == 0 ? held.count : min(3, mine)"
mutate "more than three of yours standing" "min(3, mine)" "mine"
mutate "one row behind 1 more" "rest > 1 ?" "rest > 0 ?"
mutate "an opened place still folded" "guard !whole else { return (held.count, 0) }" ""
mutate "the points rate under one" "return max(1, Int((perDay / usd).rounded()))" "return Int((perDay / usd).rounded())"
echo "✓ earn-rows self-test passed ($n mutations caught)"
