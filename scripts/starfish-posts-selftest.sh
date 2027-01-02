#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# A Starfish send nobody answered for holds the next one
# (`Model/StarfishPosts.swift`): a second try would pay the same person again
# with other money. Compiles the shipped file, no network, and holds the places
# that must ask it. Every rule is broken once below and must be caught.
set -euo pipefail
cd "$(dirname "$0")/.."
M="Casberi/Casberi/Model"
SRC="$M/StarfishPosts.swift"
fail() { print "✗ starfish-posts-selftest: $1"; exit 1; }
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
cat > "$work/main.swift" <<'SWIFT'
import Foundation
typealias P = StarfishPosts
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
let suite = "starfish-posts-" + UUID().uuidString
P.store = UserDefaults(suiteName: suite)!
defer { P.store.removePersistentDomain(forName: suite) }
let now = Date(timeIntervalSince1970: 2_000_000_000), leader = "https://leader.invalid/v2"

// The leader's name: SHA-256 of the bytes ("abc" is FIPS 180's own vector).
let abc = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
check(P.name("0x616263") == abc && P.name("616263") == abc, "a spend is not named by the hash of its bytes")
check(P.name("0x61626") == nil && P.name("0xzz") == nil && P.name("0x") == nil, "nonsense is named")

// Only a spend handed to Starfish's leader.
let body = Data(#"{"payload":"0x616263"}"#.utf8)
func spend(_ url: String, _ method: String = "POST") -> String? { P.payload(URL(string: url)!, method: method, body: body, leader: leader) }
check(spend(leader + "/spend") == "0x616263", "a spend leaves unseen")
check(spend("https://other.invalid/spend") == nil && spend(leader + "/spend", "GET") == nil && spend(leader + "/receipt/ff") == nil, "another request is taken for a spend")

// What settles a post.
check(P.settles(200, numbered: true, again: false) && P.settles(400, numbered: false, again: false), "the leader's own word is not taken")
for lost in [nil, 408, 429, 500, 502, 503] as [Int?] { check(!P.settles(lost, numbered: false, again: false), "\(lost ?? 0) is taken for an answer") }
check(!P.settles(200, numbered: false, again: false), "a yes with no number is taken for one")
check(!P.settles(400, numbered: false, again: true), "a refusal of a second try lets go of the first")

// Kept before it leaves, across a launch, and crossed off once answered.
check(!P.leaving("0x616263", now: now) && P.load() == [.init(name: abc, at: now)], "a send is not written down before it leaves")
check(P.last?.payload == "0x616263", "its proof is not at hand")
P.answered("0x616263", status: nil, numbered: false, again: false)
check(P.posts.count == 1, "no answer lets go of it")
check(P.leaving("0x616263", now: now + 60) && P.posts == [.init(name: abc, at: now + 60)], "a second try is a second send, or the wait is not from the last")
P.answered("0x616263", status: 200, numbered: true, again: true)
check(P.posts.isEmpty && P.load().isEmpty, "an answered send still holds the next")

// What its receipt says.
func fate(_ http: Int, _ status: String?, after: TimeInterval, evicted: Bool = false) -> P.Fate { P.fate(http: http, status: status, evicted: evicted, at: now, now: now + after) }
for s in ["queued", "pending", "waiting", "building", "landed"] { check(fate(200, s, after: 1) == .taken, "\(s) is not taken") }
check(fate(200, "refused", after: 1) == .refused, "a refusal is not one")
check(fate(404, nil, after: 329) == .unknown && fate(404, nil, after: 331) == .refused, "one still on the road is said not to have gone, or one that never came holds for good")
check(fate(200, "refused", after: 1, evicted: true) == .unknown, "one let go of for now is said to be refused")
for down in [500, 502, 503, 429] { check(fate(down, nil, after: 9_999) == .unknown, "a leader that is down (\(down)) says it never went") }
check(fate(200, nil, after: 9_999) == .unknown, "an answer that says nothing settles it")

// Asked after: held while nobody knows, told once it is known.
P.leaving("0x616263", now: now); P.leaving("0x64", now: now)
var told: [P.Fate] = []
await P.settle(ask: { _ in .unknown }, told: { told.append($1) })
check(P.posts.count == 2 && told.isEmpty, "an unknown send stops holding the next")
await P.settle(ask: { $0.name == abc ? .taken : .unknown }, told: { told.append($1) })
check(P.posts.count == 1 && told == [.taken], "a known send is not let go of, or is not told")
// It leaves again while it is asked about: that answer is about the last time.
await P.settle(ask: { _ in P.leaving("0x64", now: now + 400); return .refused }, told: { told.append($1) })
check(P.posts.count == 1 && told == [.taken], "an answer about the try before lets go of this one")

if failures > 0 { print("\(failures) assertion(s) failed"); exit(1) }
SWIFT
xcrun swiftc "$SRC" "$work/main.swift" -o "$work/t" > "$work/log" 2>&1 || { cat "$work/log"; fail "the shipped source did not compile"; }
"$work/t" || fail "assertions failed against the shipped source"

mutate() {
  cp "$SRC" "$work/m.swift"; perl -0pi -e "$2" "$work/m.swift"
  cmp -s "$SRC" "$work/m.swift" && fail "mutation matched nothing: $1"
  xcrun swiftc "$work/m.swift" "$work/main.swift" -o "$work/m" >/dev/null 2>&1 || fail "mutation did not compile: $1"
  "$work/m" >/dev/null 2>&1 && fail "mutation SURVIVED: $1"
  print "  ok   catches  $1"
}
mutate "a lost answer settles it"            's/guard let status else \{ return false \}\n        if/guard let status else { return true }\n        if/'
mutate "a busy leader settles it"            's/ && status != 408 && status != 429//'
mutate "a second refusal lets go"            's/!again && //'
mutate "a post on the road is called gone"   's/>= onTheRoad/>= 60/'
mutate "a leader that is down says gone"     's/http == 404 \|\|/http != 200 ||/'
mutate "an old answer lets go of a new try"  's/, posts\.contains\(post\)//'

# The places that must ask it, in the shipped code.
holds() { # file, from, until, what
  sed -n "/$2/,/$3/p" "$1" | grep -qE 'clearToSend\(\)' || { [[ -n "${4:-}" ]] && fail "$4"; return 1; }
}
T="$M/TacitStarfish.swift"; W="$M/StarfishSwap.swift"
holds "$T" 'func quoteTakeOut(' 'starfishExitStart(' "a take-out, send or link starts without asking after the last"
holds "$T" 'func quoteCombine(' 'starfishCombineStart(' "combining starts without asking after the last"
holds "$W" 'func swap(coSigner' 'starfishSwapStart(' "a swap starts without asking after the last"
sed 's/try await clearToSend()//' "$T" > "$work/bare.swift"
holds "$work/bare.swift" 'func quoteTakeOut(' 'starfishExitStart(' && fail "a take-out that asks nobody was not missed"
leaves=$(grep -n 'StarfishPosts.leaving' "$M/TacitEngine.swift" | head -1 | cut -d: -f1)
sends=$(grep -n 'await Self.send(request)' "$M/TacitEngine.swift" | head -1 | cut -d: -f1)
[[ -n $leaves && -n $sends ]] && (( leaves < sends )) || fail "a send leaves before it is written down"
grep -qE "Starfish didn't answer\. (Retry|Try)" "$T" && fail "Starfish's silence says to retry"
print "✓ starfish-posts-selftest: a send nobody answered for holds the next one"
