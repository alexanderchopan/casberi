#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# tacit-portfolio-selftest.sh — what Tacit's bubble on Home says is new.
#
# It says "You earned 3.42 TAC" once, and then its own name. News said twice,
# a price that moved told as money earned, or a claim that leaves the bubble
# silent for weeks would each be a false word on Home. Compiles
# `TacitPortfolio.swift` WHOLE and drives it, then mutates it to prove each
# check bites. `--self-test` is the same run.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="Casberi/Casberi/Model/TacitPortfolio.swift"
STORE="Casberi/Casberi/Model/TacitPortfolioSeen.swift"
echo "tacit-portfolio self-test"
use() { grep -qF -- "$2" "$1" || { echo "✗ $3"; exit 1; } }
use "$STORE" 'if DemoMode.isActive { if next != demoSeen' "looking at the demo's money is written down as yours"
use "$STORE" 'TacitAccount.shared.connected && TacitAccount.shared.isMine' "an account another wallet opened has a portfolio"
use Casberi/Casberi/Screens/AccountDetailSheet.swift 'TacitPortfolioSeen.shared.forget()' "Delete everything keeps what the portfolio showed"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/tacit-portfolio.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failed = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("✗ \(what)"); failed += 1 } }
typealias P = TacitPortfolio
func now(_ earned: [String: Double], _ endings: [P.Ending] = [], account: String = "a") -> P.Now { .init(account: account, earned: earned, endings: endings) }
let prices = ["TAC": 0.8, "ETH": 4000.0]
let soon = P.Ending(pair: "TAC/ETH", day: "Jan 24", ended: false), over = P.Ending(pair: "TAC/ETH", day: "Jan 24", ended: true)
func near(_ n: P.News, _ a: Double, _ s: String) -> Bool { if case .earned(let x, let t) = n { return abs(x - a) < 1e-9 && t == s }; return false }

check(P.news(now([:]), seen: .init(), prices: prices) == .none, "nothing earned is no news")
check(near(P.news(now(["TAC": 3.42]), seen: .init(), prices: prices), 3.42, "TAC"), "what you earned is news")
let looked = P.looked(now(["TAC": 3.42], [soon]))
check(P.news(now(["TAC": 3.42], [soon]), seen: looked, prices: prices) == .none, "looked at, it is not said again")
check(near(P.news(now(["TAC": 4.42]), seen: looked, prices: prices), 1, "TAC"), "only what came since is said")
check(P.news(now(["TAC": 3.421]), seen: looked, prices: prices) == .none, "under a cent is not news")
check(near(P.news(now(["TAC": 4.42, "ETH": 0.001]), seen: looked, prices: prices), 0.001, "ETH"), "the most by worth, not by count")
check(P.news(now(["XYZ": 50]), seen: .init(), prices: prices) == .none, "no price, no claim about it")
check(P.news(now(["TAC": 9], [soon]), seen: .init(), prices: prices) == .ending(soon), "a farm that ends comes first")
check(P.news(now(["TAC": 3.42], [over]), seen: looked, prices: prices) == .ending(over), "ended is news though ending was seen")
check(near(P.news(now(["TAC": 3.42], account: "b"), seen: looked, prices: prices), 3.42, "TAC"), "another account's look is not this one's")
let claimed = P.settled(looked, now: now(["TAC": 0]))
check(claimed.earned["TAC"] == 0, "a claim brings the mark down")
check(near(P.news(now(["TAC": 1]), seen: claimed, prices: prices), 1, "TAC"), "so what it earns next is news")
check(P.settled(looked, now: now(["TAC": 5])) == looked, "a rise leaves the mark where it was")
check(P.settled(looked, now: now(["TAC": 0], account: "b")) == looked, "another account moves no mark")
check((try? JSONDecoder().decode(P.Seen.self, from: JSONEncoder().encode(looked))) == looked, "it is kept whole")
let parts = now(["private|TAC": 2, "farm|TAC": 1, "starfish|TAC": 4]), partsSeen = P.looked(parts)
check(near(P.news(parts, seen: .init(), prices: prices), 7, "TAC"), "one token's places are said as one sum")
let gone = P.settled(partsSeen, now: now(["farm|TAC": 1]))
check(gone == partsSeen, "a place that is not read moves no mark")
check(P.news(parts, seen: gone, prices: prices) == .none, "so read again, it is not said again")
check(near(P.news(now(["private|TAC": 3, "farm|TAC": 0]), seen: partsSeen, prices: prices), 1, "TAC"), "a claim hides nothing another place earned")
exit(failed == 0 ? 0 : 1)
SWIFT
run() { swiftc -Onone "$1" "$TMP/main.swift" -o "$2" 2>"$2.err" || { head -20 "$2.err"; return 2; }; "$2"; }
run "$SRC" "$TMP/run" || { echo "✗ TacitPortfolio failed its checks"; exit 1; }
# Each mutant is its own compile, so they run side by side.
mutant() {
    local d="$TMP/m$1"; mkdir "$d"
    python3 - "$SRC" "$d/TacitPortfolio.swift" "$3" "$4" <<'P' || return 1
import sys
s=open(sys.argv[1]).read(); assert s.count(sys.argv[3])==1, "mutation does not apply: "+sys.argv[3]
open(sys.argv[2],'w').write(s.replace(sys.argv[3],sys.argv[4]))
P
    local rc=0; run "$d/TacitPortfolio.swift" "$d/run" >"$d/out" || rc=$?
    [[ $rc == 1 ]] && echo "  ✓ caught: $2" || { echo "✗ not caught (rc $rc): $2"; return 1; }
}
pids=()
mutant 1 "news said twice" "max(0, total - (seen.earned[key] ?? 0))" "total" & pids+=$!
mutant 2 "dust told as news" "rise * price >= floor" "rise * price >= 0" & pids+=$!
mutant 3 "another account's look counted" "let seen = seen.account == now.account ? seen : Seen()" "" & pids+=$!
mutant 4 "a claim that silences the bubble" "now < total { out.earned[symbol] = now }" "now < 0 { out.earned[symbol] = now }" & pids+=$!
mutant 5 "a claim that hides what another place earned" "+= max(0, total - (seen.earned[key] ?? 0))" "+= total - (seen.earned[key] ?? 0)" & pids+=$!
wait_all() { local bad=0 p; for p in $pids; do wait $p || bad=1; done; return $bad; }
wait_all || exit 1
echo "✓ tacit-portfolio self-test passed (5 mutations caught)"
