#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Route it: a payment split between private places. The plan only ever fills
# a figure into a place's own page, but a figure that is wrong is still a
# figure about money: parts that add up to more than there is, a share taken
# out of another place, a part sent twice, or a fill larger than what is held
# now would each put a confident wrong amount on a page that sends. It also
# asserts the USE: the page asks this model, the places' pages read their
# part, a plan with a part to send is never left where nothing opens it, and
# nothing is routed while balances are hidden.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="Casberi/Casberi/Model/RoutePlan.swift"
FACTS="Casberi/Casberi/Model/PrivatePlaces.swift"
DESK="Casberi/Casberi/Model/RouteDesk.swift"
CHAT="Casberi/Casberi/Screens/MakePrivateChat.swift"
MOVE="Casberi/Casberi/Screens/MoveSentence.swift"
HOME_ASK="Casberi/Casberi/Screens/FeedScreen+HomeHead.swift"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }

cat > "$work/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias R = RoutePlan

// A share is of the whole, Max is what is free; nothing is taken from another place.
var p = R(token: "1|usdc", whole: 250, decimals: 6)
check(p.stays == 250 && p.gets.isEmpty && !p.pending && !p.done, "a new plan gives nothing and is not done")
p.give(.aztec, part: 0.5)
check(p.gets[.aztec] == 125 && p.stays == 125, "half goes to Aztec, half stays")
p.give(.pools, part: 1)
check(p.gets[.pools] == 125 && p.stays == 0, "Max is what is left, never the whole")
p.give(.railgun, part: 1)
check(p.gets[.railgun] == nil, "a place given all of nothing gets nothing")
p.give(.aztec, part: 0.25)
check(p.gets[.aztec] == 62.5 && p.gets[.pools] == 125 && p.stays == 62.5, "a quarter of the whole, and the others left alone")
check(p.holds(.aztec, part: 0.25) && !p.holds(.aztec, part: 0.5) && p.holds(.pools, part: 1) && !p.holds(.railgun, part: 1), "the key that set a part is the one lit, whatever the others got since")
p.give(.railgun, part: 0.5)
check(p.gets[.railgun] == 62.5 && p.stays == 0 && p.gets[.pools] == 125, "half the whole asked with a quarter free: what is free, and nothing from another place")
check(p.given + p.stays <= p.whole + 1e-9, "the parts never add up to more than there is")
p.clear(.pools)
check(p.gets[.pools] == nil && !p.holds(.pools, part: 1) && p.stays == 125, "a part given back is free again, its key dark")

// Cut down, never rounded up.
var third = R(token: "1|eth", whole: 1, decimals: 18)
third.give(.aztec, part: 0.25); third.give(.pools, part: 0.5); third.give(.railgun, part: 1)
check(third.decimals == 6, "no more than six decimals")
check(third.given <= 1 && third.stays == 0, "0.25 + 0.5 + the rest is the whole, to the last figure kept")
check(R.cut(0.3, 6) == 0.3 && R.cut(0.1234567, 6) == 0.123456 && R.cut(2.9999999, 2) == 2.99, "figures are cut down")
check(R.plain(100, 6) == "100" && R.plain(0.05, 6) == "0.05" && R.plain(1234.5, 2) == "1234.5", "a fill is digits and a point")
var dust = R(token: "1|usdc", whole: 0.000001, decimals: 6)
dust.give(.aztec, part: 0.25)
check(dust.gets[.aztec] == nil, "a share too small to write gives nothing")

// Sending: in the page's order, once each.
var q = R(token: "1|usdc", whole: 250, decimals: 6)
q.give(.pools, part: 0.5); q.give(.aztec, part: 1)
let order: [R.Place] = [.aztec, .pools, .railgun]
check(q.next(in: order) == .aztec && q.pending && !q.done, "the first place listed that gets something is next")
check(q.fill(.aztec, held: 250) == "125" && q.fill(.railgun, held: 250) == nil, "its part fills its page; a place that gets nothing has no fill")
check(q.fill(.aztec, held: 80) == "80" && q.fill(.aztec, held: 0) == nil, "never more than is held now")
q.markSent(.aztec)
check(q.next(in: order) == .pools && q.fill(.aztec, held: 250) == nil, "a part that has gone is not filled again")
q.give(.aztec, part: 0.25); q.clear(.aztec)
check(q.gets[.aztec] == 125, "a part that has gone no longer changes")
q.markSent(.railgun)
check(!q.sent.contains(.railgun), "a place that gets nothing is never marked sent")
q.markSent(.pools)
check(q.done && !q.pending && q.next(in: order) == nil, "every part gone, the plan is done")
q.unsend(.pools)
check(!q.done && q.next(in: order) == .pools, "a send that moved nothing is to do again")

if failures > 0 { print("\(failures) assertion(s) failed"); exit(1) }
print("  ok   shares of the whole within what is free, cut down, sent once in order, never more than is held")
SWIFT

xcrun swiftc -O "$FACTS" "$SRC" "$work/main.swift" -o "$work/t" 2>&1 | grep -v "^$" || true
[[ -x "$work/t" ]] || fail "the shipped source did not compile"
"$work/t" || fail "assertions failed against the shipped source"

mutate() {
  local why="$1" expr="$2"
  cp "$SRC" "$work/m.swift"
  perl -0pi -e "$expr" "$work/m.swift"
  cmp -s "$SRC" "$work/m.swift" && fail "mutation matched nothing: $why"
  xcrun swiftc -O "$FACTS" "$work/m.swift" "$work/main.swift" -o "$work/m" >/dev/null 2>&1 || fail "mutation did not compile: $why"
  if "$work/m" >/dev/null 2>&1; then fail "mutation SURVIVED — $why"; fi
  print "  ok   catches  $why"
}
mutate "Max is the whole, not what is left"     's/part >= 1 \? free :/part >= 1 ? whole :/'
mutate "a share past what is free"              's/min\(Self\.cut\(whole \* part, decimals\), free\)/Self.cut(whole * part, decimals)/'
mutate "a key lit that did not set the part"    's/gets\[place\] != nil && keys\[place\] == part/gets[place] != nil \&\& keys[place] != nil/'
mutate "a figure rounded up"                    's/\.rounded\(\.down\)/.rounded(.up)/'
mutate "a part that has gone is filled again"   's/guard let own = gets\[place\], !sent\.contains\(place\) else \{ return nil \}\n        let amount/guard let own = gets[place] else { return nil }\n        let amount/'
mutate "a fill larger than what is held"        's/Self\.cut\(min\(own, max\(0, held\)\), decimals\)/Self.cut(own, decimals)/'
mutate "a part that has gone still changes"     's/guard !sent\.contains\(place\), part > 0 else \{ return \}/guard part > 0 else { return }/'
mutate "a sent place is sent to again"          's/order\.first \{ gets\[\$0\] != nil && !sent\.contains\(\$0\) \}/order.first { gets[\$0] != nil }/'
mutate "a place that gets nothing marked sent"  's/if gets\[place\] != nil \{ sent\.insert\(place\) \}/sent.insert(place)/'

# The use.
grep -q 'desk\.current(token: token\.id, whole: whole, decimals: token\.decimals)' "$CHAT" || fail "the page does not ask the plan"
grep -q 'let fee: Double? = own\.flatMap { routeDollars(\$0, token) } ?? token\.usd' "$CHAT" || fail "a place's cost is no longer worked out on its part"
grep -q 'return usd / have \* amount' "$CHAT" || fail "a part's dollars are a share of the holding as it is now, so they shrink once another part has gone"
grep -q 'case \.starfish: false' "$DESK" || fail "a send from somewhere else is counted as Starfish's part, whose move keeps no steps"
grep -q 'o\.held - held >= o\.part \* 0\.9' "$DESK" || fail "a part whose move keeps no steps is never seen to have gone"
grep -q 'o\.runs = false' "$DESK" || fail "a send begun after the thread came back with nothing sent is taken for the part"
grep -q 'static var routeWords: \[String\] { \[gets, cost, earns, ready\] }' "$CHAT" || fail "Gets no longer leads Route it's columns"
grep -q 'let token, let whole = token\.amount, whole > 0, !routable\.isEmpty' "$CHAT" || fail "the page routes with nothing to split or nowhere to send it"
grep -q 'amount: BalancePrivacy\.shared\.hidden ? nil :' "$MOVE" || fail "a holding can be worked back from a route while balances are hidden"
grep -q 'chatRoutes = d\.privateOnly && (d\.routes || RouteDesk\.shared\.underway)' "$MOVE" || fail "a plan under way is left where nothing opens it"
grep -q '\$0\.pending && !\$0\.sent\.isEmpty' "$DESK" || fail "a plan only drawn up turns every Make private door into Route it"
grep -q 'if v != \.send { privateOnly = false; chatRoutes = false; chatToken = nil; splitSend = false; splitFrom = nil; privateFrom = nil }' "$MOVE" || fail "another verb keeps the route, so Make private would open routing"
grep -q 'private var routable: \[PrivatePlaces\.Place\] { shown }' "$CHAT" || fail "a place that takes the token is left off the split (ETH into Tacit is a Send, and still a place)"
grep -q 'guard toPool, let part = RouteDesk\.shared\.take(\.tacit, symbol: t\.symbol) else { return }' "$MOVE" || fail "Send to Tacit's pool opens without its part"
grep -q 'from == \.move && token\.uppercased() == "ETH"' "$DESK" || fail "ETH sent to Tacit's pool is never seen to have gone"
grep -q 'privateOnly = true; chatRoutes = true' "$MOVE" || fail "back from Send to Tacit's pool leaves the plan behind"
grep -q 'Date\.now\.timeIntervalSince(f\.at) < 60 else { opened = nil; return nil }' "$DESK" || fail "a part nobody read is handed to a page opened by hand later"
grep -q 'guard f\.symbol\.caseInsensitiveCompare(symbol) == \.orderedSame,' "$DESK" || fail "a part is filled into a page that came up on another token"
grep -q 'run\.ok == false, !run\.reachedNetwork' "$DESK" || fail "a send that moved nothing still counts as sent"
grep -q 'MoveSentence\.arrivalDraft(ask)' "$HOME_ASK" || fail "Home's ask no longer opens the table with what arrived"
grep -q 'places\.count > 1, let t = handToken, (t\.amount ?? 0) > 0' "$MOVE" || fail "the table no longer leads to the split"
grep -q 'if privateOnly, splitReady { back\.routes = true }' "$MOVE" || fail "Back from Tacit's page opened by a split loses the split"
for f in MovePrivate:pools MoveAztecPrivate:aztec MoveRailgunPrivate:railgun StarfishDepositSheet:starfish TacitShieldSheet:tacit; do
  grep -q "RouteDesk\.shared\.take(\.${f#*:}, symbol: " "Casberi/Casberi/Screens/${f%:*}.swift" || fail "${f%:*} does not read its part, so its page opens empty"
done
for f in MovePrivate MoveAztecPrivate MoveRailgunPrivate; do
  grep -q 'move\.mode == \.deposit, let part = RouteDesk' "Casberi/Casberi/Screens/$f.swift" || fail "$f would fill a route's part into a send out of the place"
done
print "✓ Route it: the plan, its fills, and its use"
