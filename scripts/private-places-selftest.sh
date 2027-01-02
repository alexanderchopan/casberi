#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Make private's thread (docs/specs/make-private-chat-spec.md): which private
# places take a public Ethereum token, A–Z, and each one's answer to each
# question. A place that answers nothing, a figure printed while unread, a
# place listed for a token it refuses, or Receive's 20 seconds standing in for
# Aztec's move in would all draw a confident wrong line, and no screen sweep
# reads the words. It also asserts the USE: the thread asks this model, never
# Receive's facts, and nothing in it says "best".
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="Casberi/Casberi/Model/PrivatePlaces.swift"
CHAT="Casberi/Casberi/Screens/MakePrivateChat.swift"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }

cat > "$work/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias P = PrivatePlaces
let all = P.Open(aztec: true, pools: true, railgun: true, tacit: true)
let none = P.Read()
let read = P.Read(poolsRate: 0.0203, poolsVettingBps: 50, tacitRate: 0.08)

// Which places take what, A–Z.
check(P.takes("USDC", open: all) == [.aztec, .pools, .railgun, .starfish], "USDC: Aztec, Privacy Pools, Railgun, Starfish")
check(P.earns(.starfish, symbol: "USDC", read: none) == "Earns a variable amount, as DAI" && P.earns(.starfish, symbol: "DAI", read: none) == "Earns a variable amount", "a dollar Starfish holds as DAI says so")
check(P.takes("ETH", open: all) == [.aztec, .pools, .railgun, .starfish], "ETH adds Starfish")
check(P.takes("usdt", open: all) == [.pools, .railgun, .starfish], "USDT, any case: Privacy Pools, Railgun, Starfish")
check(P.takes("LINK", open: all) == [.railgun], "LINK: Railgun alone")
check(P.takes("TAC", open: all) == [.railgun, .starfish, .tacit], "TAC: Railgun, Starfish, Tacit")
check(P.takes("ETH", open: P.Open(railgun: true)) == [.railgun], "a place not open here is not listed")
// Tacit takes ETH where its pool's deposit address is on Ethereum (2026-12-18).
let tacitETH = P.Open(aztec: true, pools: true, railgun: true, tacit: true, tacitETH: true)
check(P.takes("ETH", open: tacitETH) == [.aztec, .pools, .railgun, .starfish, .tacit], "ETH: Tacit beside Starfish when its pool takes ETH")
check(!P.takes("ETH", open: all).contains(.tacit), "ETH: no Tacit without its pool's address on Ethereum")
var shut = tacitETH; shut.firstPool = false
check(P.takes("TAC", open: shut) == [.railgun, .starfish] && !P.takes("ETH", open: shut).contains(.tacit), "Tacit's first pool, shut, is offered for nothing")
check(P.takes("ETH", open: shut).contains(.starfish), "Starfish goes with the first pool")
check(!P.takes("USDC", open: tacitETH).contains(.tacit), "USDC never goes to Tacit")
// Starfish's measured rate, once a day of marks gives one (2026-12-18).
check(P.earns(.starfish, symbol: "ETH", read: none) == "Earns a variable amount", "Starfish with no marks says so")
var measured = read; measured.starfishRate = 0.021
check(P.earns(.starfish, symbol: "ETH", read: measured) == "Earns about 2.1%", "Starfish's measured rate stands")
check(P.earns(.tacit, symbol: "ETH", read: read) == "Earns nothing", "ETH in Tacit's pool earns nothing: the fees are TAC's")
check(P.answer(.cost, .tacit, symbol: "ETH", read: read) == "Just the network fee", "ETH into Tacit costs its send's fee")

// The best on the choice: strictly best, every figure read, or none.
check(P.best(nil, among: [.aztec, .pools, .railgun], symbol: "USDC", read: read)?.place == .pools, "Privacy Pools earns most on USDC")
check(P.best(nil, among: [.aztec, .pools, .railgun], symbol: "USDC", read: none) == nil, "an unread rate stamps nothing")
check(P.best(nil, among: [.aztec, .railgun], symbol: "LINK", read: read) == nil, "nobody earning stamps nothing")
check(P.best(.cost, among: [.aztec, .pools, .railgun], symbol: "USDC", read: read)?.place == .railgun, "Railgun is cheapest at 0.25%")
check(P.best(.cost, among: [.aztec, .railgun, .starfish], symbol: "ETH", read: read) == nil, "a fee quoted later stamps nothing")
check(P.best(.soon, among: [.aztec, .pools, .railgun, .starfish], symbol: "ETH", read: read)?.word == "Fastest", "the fastest says Fastest")
check(P.best(.hides, among: [.aztec, .pools], symbol: "USDC", read: read) == nil, "Hides has no best")
check(P.Question.allCases.map(\.words) + [P.Question.earns] == ["Hides", "Ready", "Cost", "Earns"], "Send's choices are the matrix's words, in its order")
for place in P.Place.allCases {
    let both = P.hides(place) == "Both"
    check(P.answer(.hides, place, symbol: "ETH", read: none) == (both ? "Hides sender and receiver" : "Hides the sender"), "\(place.name)'s line hides what its cell does")
}
check(P.best(nil, among: [.pools], symbol: "USDC", read: read) == nil, "one place is no comparison")
check(P.takes("USDC", open: P.Open()).isEmpty, "nothing open, nothing listed")
check(!P.takes("WETH", open: all).contains(.pools), "Privacy Pools refuses WETH")
for s in ["ETH", "USDC", "USDT", "WETH", "TAC", "DAI", "LINK"] {
    let places = P.takes(s, open: all)
    check(places.map(\.name) == places.map(\.name).sorted(), "\(s): A–Z")
}

// Every place answers every question, read.
for place in P.Place.allCases {
    check(P.earns(place, symbol: "ETH", read: read) != nil, "\(place.name) says what it earns")
    for q in P.Question.allCases {
        check(P.answer(q, place, symbol: "ETH", read: read) != nil, "\(place.name) answers \(q.words)")
    }
}

// Unread is nil, never a number.
check(P.earns(.pools, symbol: "USDC", read: none) == nil, "an unread rate is not drawn")
check(P.answer(.cost, .pools, symbol: "USDC", read: none) == nil, "an unread vetting fee is not drawn")
check(P.earns(.tacit, symbol: "TAC", read: none).map { !$0.contains("%") } ?? false, "Tacit unread names no figure")

// The figures.
check(P.earns(.pools, symbol: "USDC", read: read) == "Earns 2.0% in Aave", "Privacy Pools earns in Aave at the rate read")
check(P.earns(.aztec, symbol: "USDC", read: read) == "Earns nothing", "Aztec says it earns nothing, never a bare Nothing")
for place in P.Place.allCases {
    check(P.earns(place, symbol: "ETH", read: read)?.hasPrefix("Earns") == true, "\(place.name)'s line says Earns")
}
check(P.answer(.cost, .pools, symbol: "USDC", read: read) == "0.5%", "the vetting fee as a percent")
check(P.answer(.cost, .pools, symbol: "USDC", read: P.Read(poolsVettingBps: 0)) == "Free to move in", "no vetting fee says so")
check(P.best(.soon, among: [.aztec, .pools, .railgun, .starfish, .tacit], symbol: "ETH", read: read) == nil, "a few minutes is not called faster than 5")
check(P.answer(.soon, .aztec, symbol: "USDC", read: read) == "5 to 15 minutes", "Aztec's move in is Shield's, not a send's 20 seconds")

// The matrix: a word or a number a cell, and a dash (nil) for what is not known.
check(P.hides(.aztec) == "Both" && P.hides(.railgun) == "Both", "Aztec and Railgun hide both")
check(P.hides(.pools) == "Sender" && P.hides(.tacit) == "Sender", "Privacy Pools and Tacit hide the sender alone")
check(P.hides(.starfish) == "Both", "Starfish publishes neither side")
check(P.ready(.aztec, symbol: "USDC") == "15 min", "a range says its far end")
check(P.cost(.aztec, symbol: "USDC", read: read, usd: 20) == "10¢", "0.5% of $20 is 10¢")
check(P.cost(.railgun, symbol: "USDC", read: read, usd: 20) == "5¢", "0.25% of $20 is 5¢")
check(P.cost(.railgun, symbol: "USDC", read: read, usd: 1) == "<1¢", "under a cent is never free")
check(P.cost(.aztec, symbol: "USDC", read: read, usd: 199.9) == "$1.00", "a hundred cents is a dollar")
check(P.cost(.railgun, symbol: "LINK", read: read, usd: nil) == "0.25%", "no price, the fee's own rate")
check(P.cost(.pools, symbol: "USDC", read: P.Read(poolsVettingBps: 0), usd: 20) == "Free", "no vetting fee is free")
check(P.cost(.pools, symbol: "USDC", read: none, usd: 20) == nil, "an unread fee is a dash")
check(P.cost(.starfish, symbol: "ETH", read: read, usd: 20) == nil, "an unread Starfish fee is a dash")
var fee = read; fee.starfishFeeShare = 0.05
check(P.cost(.starfish, symbol: "USDC", read: fee, usd: 120) == "$6.00", "Starfish's one fee, in money")
check(P.rate(.starfish, symbol: "USDC", read: read) == "Varies" && P.rate(.starfish, symbol: "ETH", read: measured) == "2.1%", "no rate measured varies; one measured is said")
check(P.cost(.pools, symbol: "USDC", read: P.Read(poolsVettingBps: 0), usd: 20, crosses: true) == nil, "a crossing takes a fee, so it is never free")
check(P.rate(.pools, symbol: "USDC", read: read) == "2%" && P.rate(.aztec, symbol: "USDC", read: read) == "0%", "the rates, short")
check(P.rate(.pools, symbol: "USDC", read: none) == nil, "an unread rate is a dash")
check(P.Place.allCases.allSatisfy { P.rate($0, symbol: "", read: none) != nil } && P.rate(.pools, symbol: "", read: none) == "Varies", "with no token asked, Earns is never blank")
check(P.cost(.aztec, symbol: "", read: none, usd: nil) == "0.5%" && P.cost(.railgun, symbol: "", read: none, usd: nil) == "0.25%", "with no token asked, Cost is the place's share")

// Nothing ranks.
for place in P.Place.allCases {
    for q in P.Question.allCases {
        let a = (P.answer(q, place, symbol: "ETH", read: read) ?? "").lowercased()
        check(!a.contains("best") && !a.contains("recommend"), "\(place.name) \(q.rawValue) ranks nothing")
    }
}

if failures > 0 { print("\(failures) assertion(s) failed"); exit(1) }
print("  ok   who takes what, A–Z; every answer; unread is never a number")
SWIFT

xcrun swiftc -O "$SRC" "$work/main.swift" -o "$work/t" 2>&1 | grep -v "^$" || true
[[ -x "$work/t" ]] || fail "the shipped source did not compile"
"$work/t" || fail "assertions failed against the shipped source"

mutate() {
  local why="$1" expr="$2"
  cp "$SRC" "$work/m.swift"
  perl -0pi -e "$expr" "$work/m.swift"
  cmp -s "$SRC" "$work/m.swift" && fail "mutation matched nothing: $why"
  xcrun swiftc -O "$work/m.swift" "$work/main.swift" -o "$work/m" >/dev/null 2>&1 || fail "mutation did not compile: $why"
  if "$work/m" >/dev/null 2>&1; then fail "mutation SURVIVED — $why"; fi
  print "  ok   catches  $why"
}
mutate "Privacy Pools takes WETH"           's/poolsTokens: Set<String> = \["ETH", "USDC", "USDT"\]/poolsTokens: Set<String> = ["ETH", "USDC", "USDT", "WETH"]/'
mutate "Tacit takes ETH without its pool"   's/s == "ETH" \&\& open\.tacitETH/s == "ETH"/'
mutate "Tacit's first pool, shut, still takes TAC" 's/if open\.tacit, open\.firstPool, s == "TAC"/if open.tacit, s == "TAC"/'
mutate "an unknown figure counts as best"   's/guard figures\.allSatisfy\(\{ \$0 != nil \}\) else \{ return nil \}//'
mutate "a closed place is listed"           's/if open\.railgun \{ out\.append\(\.railgun\) \}/out.append(.railgun)/'
mutate "an unread rate is guessed"          's/return read\.poolsRate\.map \{ String\(localized: "Earns \\\(percent\(\$0\)\) in Aave"\) \}/return String(localized: "Earns \\(percent(read.poolsRate ?? 0.02)) in Aave")/'
mutate "a crossing says Free"               's/guard !crosses, let share/guard let share/'
mutate "Privacy Pools claims to hide both"  's/case \.aztec, \.railgun, \.starfish: return String\(localized: "Both"\)/case .aztec, .railgun, .starfish, .pools: return String(localized: "Both")/'
mutate "Send's line claims Tacit hides both" 's/case \(\.hides, \.pools\), \(\.hides, \.tacit\): return String\(localized: "Hides the sender"\)/case (.hides, .pools), (.hides, .tacit): return String(localized: "Hides sender and receiver")/'
mutate "the choices leave the matrix's order" 's/case hides, soon, cost\n/case soon, hides, cost\n/'
mutate "under a cent reads as nothing"      's/if cents < 1 \{ return "<1¢" \}//'
mutate "a few minutes beats 5 min"    's/case \.tacit: return eth \? 5 : 1/case .tacit: return eth ? 3 : 1/'
mutate "Aztec moves in at a send's pace"    's/case \(\.soon, \.aztec\): return String\(localized: "5 to 15 minutes"\)/case (.soon, .aztec): return String(localized: "About 20 seconds")/'
mutate "Starfish leads, not A–Z"            's/(        if open\.aztec, aztecTokens\.contains\(s\) \{ out\.append\(\.aztec\) \}\n)/        if open.tacit, starfishTokens.contains(s) { out.append(.starfish) }\n$1/'

# The use: the thread asks this model and never Receive's facts.
[[ -f "$CHAT" ]] || fail "the thread ($CHAT) is gone"
grep -q 'PrivatePlaces\.takes(' "$CHAT" || fail "the thread does not ask which places take the token"
for f in hides ready cost rate answer; do
  grep -q "PrivatePlaces\.$f(" "$CHAT" || fail "the matrix does not ask the places' $f"
done
grep -q 'let share: Double? = BalancePrivacy\.shared\.hidden ? nil' Casberi/Casberi/Screens/MoveSentence.swift || fail "Starfish's flat fee as a share of the holding gives a hidden balance away"
grep -q 'figure: BalancePrivacy\.shared\.value(h\.usd' Casberi/Casberi/Screens/MoveSentence.swift || fail "the amount over the matrix shows while balances are hidden"
grep -q 'focus = with == nil ? nil : \.amount' Casberi/Casberi/Screens/MoveSentence.swift || fail "ETH into Tacit V1 opens with no keys, unlike every other place"
[[ $(grep -c 'String(localized: "\(Hides\|Ready\|Cost\|Earns\)")' "$CHAT") == 0 ]] && grep -q 'PrivatePlaces\.Question\.hides\.words' "$CHAT" \
  || fail "the matrix no longer takes its words from the places' questions"
# One table: Send's To draws the thread's own, and the thread's door lands on it.
SENT=Casberi/Casberi/Screens/MoveSentence.swift
grep -q 'struct PrivatePlaceTable: View' "$CHAT" || fail "the one table is gone"
grep -q 'What do you want to make private' "$CHAT" && fail "Make private asks on a page of its own again, in place of Send's From"
grep -q 'privateOnly && verb == \.send && !splitReady' "$SENT" || fail "Make private's doors no longer land on Send"
grep -q 'PrivateDoorNotes(token: t, open: chatOpen' "$SENT" || fail "Send's To no longer says what a token needs before it can be made private"
grep -q 'PrivatePlaceTable(places: places, symbol: token\.symbol' "$SENT" || fail "Send's To no longer draws Make private's table for a public token in hand"
grep -q 'struct PrivatePlaceTopics' "$CHAT" && fail "Send's To asks one question at a time again, beside the table that answers four"
grep -q 'tacitOpen && !doorOnSend' "$SENT" || fail "Make private's door, its token known, opens a page of its own again in place of Send"
grep -q 'crosses: rides' "$CHAT" || fail "a token crossing from another network is not told apart, so its cost would read Free"
grep -q 'rides: token\.rides' "$SENT" || fail "Send does not tell the table its token crosses from another network"
grep -q 'case \.starfish: twin ? HomePlaceBand\.starfishBesideTacit : HomePlaceBand\.starfish' "$CHAT" && grep -q 'twin: places\.contains(\.tacit)' "$CHAT" \
  || fail "Starfish and Tacit wear one mark, and beside Tacit's row Starfish's card is not told apart"
grep -q 'said: place == \.tacit ? "Tacit V1" : place\.name' "$CHAT" && grep -q '(\[said\] + cells' "$CHAT" || fail "a place's name is not said aloud: the card shows only its mark"
grep -qE 'ReceiveWords\.(lines|least)\(' "$CHAT" && fail "the thread reads Receive's facts, which describe being paid"
grep -qi '"[^"]*\bbest\b' "$CHAT" && fail "the thread says best"
print "  ok   the thread reads this model, never Receive's facts"
# A send made to Tacit's first pool before it shut is not one tap away.
SENTENCE="${SENTENCE:-Casberi/Casberi/Screens/MoveSentence.swift}"
grep -qF '!TacitFirstPool.isShut(a.address), TacitFirstPool.takesDeposits || a.to != TacitAccount.name else { return nil }' "$SENTENCE" \
  || fail "Send again offers Tacit's first pool while it takes nothing new"
grep -qF 'recentTo.filter { !TacitFirstPool.isShut($0) }' "$SENTENCE" \
  || fail "Recent offers Tacit's first pool while it takes nothing new"
print "  ok   a past send to Tacit's first pool is not offered again"
