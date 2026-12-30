#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Make it earn: Make private's page asking where a token earns. Which places
# pay on a token, A–Z, and what each says under Earns, Hides, Ready and Cost.
# A place that pays nothing listed as somewhere to earn, a public place said
# to hide something, another place's rate printed under Aave, or one of two
# rates that print alike drawn as ahead would each be a confident wrong line
# on a page people choose where to put money from. It also asserts the USE:
# the page asks this model, the links exist only where something pays, and
# leaving the page clears the question.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="Casberi/Casberi/Model/EarnPlaces.swift"
FACTS="Casberi/Casberi/Model/PrivatePlaces.swift"
CHAT="Casberi/Casberi/Screens/MakePrivateChat.swift"
MOVE="Casberi/Casberi/Screens/MoveSentence.swift"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }

cat > "$work/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias E = EarnPlaces
typealias P = PrivatePlaces
let all = P.Open(aztec: true, pools: true, railgun: true, tacit: true, tacitETH: true)
let read = P.Read(poolsRate: 0.0203, poolsVettingBps: 0, tacitRate: 0.08)
var measured = read; measured.starfishRate = 0.038; measured.starfishFeeShare = 0.05
let aave = E.Lends(place: .aave, rate: 0.0421)
let olla = E.Lends(place: .olla, rate: 0.31)
func takes(_ s: String, _ r: P.Read = read, _ l: E.Lends? = aave) -> [E.Place] { E.takes(s, privately: P.takes(s, open: all), read: r, lends: l) }

// Who pays on what, A–Z. A private place that pays nothing answers Make
// private's question, not this one.
check(takes("USDC") == [.aave, .hidden(.pools), .hidden(.starfish)], "USDC: Aave, Privacy Pools, Starfish; Aztec and Railgun pay nothing")
check(takes("LINK", read, nil).isEmpty, "LINK earns nowhere: Railgun takes it and pays nothing")
check(takes("AZTEC", read, olla) == [.olla], "AZTEC: Olla alone")
check(takes("TAC", read, nil) == [.hidden(.starfish), .hidden(.tacit)], "TAC: Starfish and Tacit")
check(!takes("ETH").contains(.hidden(.tacit)), "ETH in Tacit's pool pays nothing, so Tacit is not listed for it")
check(takes("USDC", P.Read(), aave).contains(.hidden(.pools)), "a rate not read yet keeps its place, with a dash")
check(takes("USDC", P.Read(poolsRate: 0), aave) == [.aave, .hidden(.starfish)], "a rate read as nothing leaves the list")
check(E.takes("USDC", privately: [.pools], read: read, lends: aave) == [.aave, .hidden(.pools)], "from a network it crosses from: Aave there, and Privacy Pools")

// The four columns.
check(E.hides(.aave) == "Nothing" && E.hides(.olla) == "Nothing", "a public place hides nothing")
check(E.hides(.hidden(.pools)) == "Sender" && E.hides(.hidden(.starfish)) == "Both", "a private place says what Make private says")
check(E.ready(.aave, symbol: "USDC") == "Now" && E.ready(.hidden(.pools), symbol: "USDC") == "Hours", "Ready")
check(E.cost(.aave, symbol: "USDC", read: read, usd: 120, crosses: false) == "Free", "Aave takes no fee of its own to enter")
check(E.cost(.hidden(.starfish), symbol: "USDC", read: measured, usd: 120, crosses: false) == "$6.00", "Starfish's fee, in money")
check(E.cost(.hidden(.pools), symbol: "USDC", read: read, usd: 120, crosses: true) == nil, "a crossing's cost is its page's to quote")
check(E.rate(.aave, symbol: "USDC", read: read, lends: aave) == "4.2%", "Aave's rate, short")
check(E.rate(.aave, symbol: "USDC", read: read, lends: E.Lends(place: .aave, rate: nil)) == nil, "an unread rate is a dash")
check(E.rate(.olla, symbol: "USDC", read: read, lends: aave) == nil, "Aave's rate is never printed under Olla")
check(E.rate(.hidden(.pools), symbol: "USDC", read: read, lends: aave) == "2%", "Privacy Pools' rate is Make private's")

// What stands heavier: strictly ahead, every figure known, as printed.
let three: [E.Place] = [.aave, .hidden(.pools), .hidden(.starfish)]
check(E.lead(nil, among: three, symbol: "USDC", read: measured, lends: aave) == .aave, "4.2% is ahead of 2% and 3.8%")
check(E.lead(nil, among: three, symbol: "USDC", read: read, lends: aave) == nil, "one rate unread, none is called ahead")
check(E.lead(nil, among: three, symbol: "USDC", read: measured, lends: E.Lends(place: .aave, rate: 0.0376)) == nil, "3.76% and 3.84% both print 3.8%: neither is ahead")
check(E.lead(.soon, among: three, symbol: "USDC", read: measured, lends: aave) == .aave, "Now is soonest")
check(E.lead(.cost, among: [.aave, .hidden(.pools)], symbol: "USDC", read: read, lends: aave) == nil, "Free and Free tie")
check(E.lead(.hides, among: three, symbol: "USDC", read: measured, lends: aave) == nil, "Hides has no better")

if failures > 0 { print("\(failures) assertion(s) failed"); exit(1) }
print("  ok   who pays on what, A–Z; the four columns; nothing unread or tied is called ahead")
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
mutate "a place that pays nothing is listed"   's/read: read\) != 0 \}\.map\(Place\.hidden\)/read: read) != -1 }.map(Place.hidden)/'
mutate "a public place claims to hide"         's/return String\(localized: "Nothing"\)/return String(localized: "Sender")/'
mutate "rates that print alike, one ahead"     's/\.map \{ q == nil \? \(\$0 \* 1000\)\.rounded\(\) : \$0 \}//'
mutate "an unread rate counts as ahead"        's/guard figures\.allSatisfy\(\{ \$0 != nil \}\) else \{ return nil \}//'
mutate "one place's rate under another"      's/guard lends\?\.place == place, let r = lends\?\.rate/guard let r = lends?.rate/'
mutate "the places leave A–Z"                  's/\n            \.sorted \{ \$0\.name\.localizedStandardCompare\(\$1\.name\) == \.orderedAscending \}//'

# The use.
grep -q 'EarnPlaces\.takes(' "$CHAT" || fail "the page does not ask which places pay on the token"
for f in hides ready cost rate lead; do
  grep -q "EarnPlaces\.$f(" "$CHAT" || fail "the matrix does not ask the places' $f"
done
grep -q 'static var earnWords: \[String\] { \[earns, hides, ready, cost\] }' "$CHAT" || fail "Earns no longer leads Make it earn's columns"
grep -q 'crosses = token\.rides && !place\.isPublic' "$CHAT" || fail "a private place reached by a crossing would read Free"
grep -q 'if v != \.send { privateOnly = false; chatEarns = false; chatRoutes = false; chatToken = nil' "$MOVE" || fail "another verb keeps Make it earn's question, so Make private would open asking where it earns"
grep -q 'canEarn(symbol\.uppercased(), on: d\.network) else { return nil }' "$MOVE" || fail "a link to Make it earn stands where nothing pays on the token"
for f in Casberi/Casberi/Screens/WalletTokenSheet.swift Casberi/Casberi/Screens/WalletTokens.swift Casberi/Casberi/Screens/HomePick.swift; do
  grep -q 'MoveSentence\.earnAskDraft(' "$f" || fail "Make it earn has no link in $f, beside Make private's"
done
# Privacy Pools' rate: a miss of one node left a dash on USDC, and held it there
# for a minute. The standby is asked, only a whole answer is held for a minute,
# a read under way is waited for, and a missed one keeps the rate just read.
STORE=Casberi/Casberi/Model/PrivateMoneyStore.swift
standby() { grep -q 'guard let standby = network\.standbyRpcUrl else { return nil }' "$1" && grep -q 'return await call(node: standby, to: to, data: data)' "$1"; }
held_whole() { grep -q 'if reads\.allSatisfy({ $0\.apy != nil && $0\.rate != nil }) { yieldRead\[network\.chainId\] = Date() }' "$1" && [[ $(grep -c 'yieldRead\[network\.chainId\] = ' "$1") -eq 1 ]]; }
waited() { grep -q 'if let task = yieldReading\[network\.chainId\] { return task }' "$1" && grep -q 'for task in running { await task\.value }' "$1"; }
kept() { grep -q 'timeIntervalSince(apyRead\[r\.key\] ?? \.distantPast) > 600 { apys\[r\.key\] = nil }' "$1"; }
drift() {
  local why="$1" check="$2" expr="$3"
  "$check" "$STORE" || fail "$why"
  cp "$STORE" "$work/d.swift"; perl -0pi -e "$expr" "$work/d.swift"
  cmp -s "$STORE" "$work/d.swift" && fail "mutation matched nothing: $why"
  "$check" "$work/d.swift" && fail "mutation SURVIVED — $why"
  print "  ok   catches  $why"
}
drift "one node's miss is the last word"      standby    's/return await call\(node: standby[^\n]*/return nil/'
drift "a missed read is held for a minute"    held_whole 's/if reads\.allSatisfy\([^\n]*\) \{ (yieldRead[^\n]*) \}/$1/'
drift "a read under way is not waited for"    waited     's/for task in running \{ await task\.value \}//'
drift "a miss takes the rate off the page"    kept       's/if Date\(\)\.timeIntervalSince\(apyRead[^{]*\{ (apys\[r\.key\] = nil) \}/$1/'
print "✓ Make it earn: who pays on what, the four columns, and its links"
