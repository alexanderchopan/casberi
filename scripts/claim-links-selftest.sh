#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Casberi claim-links self-test (docs/specs/claim-links-spec.md):
#
#   Casberi/Casberi/Model/ClaimLink.swift   (compiled whole)
#   Casberi/Casberi/Model/ClaimLinks.swift  (its signing, read for shape)
#   Casberi/Casberi/Model/FreshTx.swift     (the one move a link key makes)
#   website/claim.html, website/claim/claim.js, tools/claim-page/claim.js
#
# WHY A HARNESS. A claim link is money behind a URL. Every failure here is
# silent and costs that money: a link whose format the page does not read
# strands it; a page that reaches one more host breaks the promise printed
# under its button; a served bundle that is not the source in the repo is a
# page nobody reviewed; a key that could sign anything but the way home lets
# a bug on the phone pay a stranger; a "claimed" read off a zero balance
# says claimed while dust still sits there, or never says it.
#
# Pure, local, deterministic. Exit non-zero on failure. Every plain run also
# proves its checks can fail: plausible mutations must be CAUGHT.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="Casberi/Casberi/Model/ClaimLink.swift"
STORE="Casberi/Casberi/Model/ClaimLinks.swift"
FTX="Casberi/Casberi/Model/FreshTx.swift"
PAGE="website/claim.html"
BUNDLE="website/claim/claim.js"
PAGESRC="tools/claim-page/claim.js"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }
for f in "$SRC" "$STORE" "$FTX" "$PAGE" "$BUNDLE" "$PAGESRC"; do [[ -f "$f" ]] || fail "$f not found"; done

# ── 1. The link, its states and its arithmetic ─────────────────────────
cat > "$work/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias C = ClaimLink

let key = (0..<32).map { UInt8($0 * 7 & 0xff) }
let hex = key.map { String(format: "%02x", $0) }.joined()
check(C.url(chainId: 1, key: key) == "https://casberi.app/claim#v1.eth.\(hex)", "an Ethereum link's shape")
check(C.url(chainId: 8453, key: key) == "https://casberi.app/claim#v1.base.\(hex)", "a Base link's shape")
check(C.url(chainId: 4663, key: key) == nil, "no link on a network the page does not read")
check(C.url(chainId: 1, key: Array(key.prefix(31))) == nil, "no link for a short key")
let parsed = C.parse(C.url(chainId: 8453, key: key)!)
check(parsed?.chainId == 8453 && parsed?.key == key, "a link reads back to its network and key")
check(C.parse("https://casberi.app/claim#v1.eth.\(hex.uppercased())") == nil, "upper-case hex is not a link (the page reads lower)")
check(C.parse("https://casberi.app/claim#v1.eth.\(hex.dropLast())") == nil, "a cut link is not a link")
check(C.parse("https://evil.example/claim#v1.eth.\(hex)") == nil, "another site's link is not a link")
check(C.parse("https://casberi.app/claim#v2.eth.\(hex)") == nil, "another version is not read as this one")
check(C.networks.first?.chainId == 1, "Ethereum is first")

let now = Date(timeIntervalSince1970: 1_800_000_000)
var l = C.Link(index: 0, chainId: 1, address: "0x00000000000000000000000000000000000000aa", root: "r", made: now)
check(!C.reads(l, now: now), "a link never sent is not read")
l.sent = now
check(C.reads(l, now: now), "a link just sent is read")
check(!C.reads(l, now: now.addingTimeInterval(3 * 86400)), "a send never seen to land is let go after two days")
check(C.next(l, nonce: "0", balance: "1000", now: now) == .waiting, "money there, nothing moved: waiting")
check(C.next(l, nonce: "0", balance: "0", now: now) == .made, "nothing there yet: still made")
l.state = .waiting
check(C.next(l, nonce: "0", balance: "0", now: now) == .waiting, "a zero balance alone is not a claim")
check(C.next(l, nonce: "1", balance: "4200", now: now) == .claimed, "the key moved and dust is left: claimed")
l.backTx = "0xabc"
check(C.next(l, nonce: "1", balance: "0", now: now) == .back, "the key moved by this phone: taken back")
l.backTx = nil; l.state = .claimed
check(C.next(l, nonce: "1", balance: "9", now: now) == .claimed && !C.reads(l, now: now), "claimed stays claimed and is not read")
l.state = .waiting
check(!C.nudges(l, now: now.addingTimeInterval(6 * 86400)), "six days: no nudge")
check(C.nudges(l, now: now.addingTimeInterval(7 * 86400)), "a week: the row says so")

check(C.sendable(balance: "1000000", gas: 21000, maxFee: "10") == "790000", "balance less gas")
check(C.sendable(balance: "1000000", gas: 21000, maxFee: "10", l1Fee: "90000") == "700000", "less Base's L1 fee too")
check(C.sendable(balance: "210000", gas: 21000, maxFee: "10") == nil, "nothing left, nothing sent")
check(C.sendable(balance: "1000000000", gas: 100_001, maxFee: "1") == nil, "gas over the cap is refused")
check(C.l1FeeCall == "0xf1c7a58b" + String(repeating: "0", count: 62) + "c8", "the oracle asked for 200 bytes")

if failures > 0 { print("\(failures) assertion(s) failed"); exit(1) }
print("  ok   the link reads back, a claim is the key moving, the arithmetic leaves the gas")
SWIFT
xcrun swiftc -Onone "$SRC" "$work/main.swift" -o "$work/t" 2>"$work/err" || { cat "$work/err"; fail "ClaimLink.swift did not compile alone"; }
"$work/t" || fail "assertions failed against the shipped source"

mutate() {
  local why="$1" expr="$2"
  cp "$SRC" "$work/m.swift"
  perl -0pi -e "$expr" "$work/m.swift"
  cmp -s "$SRC" "$work/m.swift" && fail "mutation matched nothing: $why"
  xcrun swiftc -Onone "$work/m.swift" "$work/main.swift" -o "$work/m" >/dev/null 2>&1 || fail "mutation did not compile: $why"
  if "$work/m" >/dev/null 2>&1; then fail "mutation SURVIVED — $why"; fi
  print "  ok   catches  $why"
}
mutate "a zero balance reads as claimed"   's/if balance != "0" \{ return \.waiting \}\n        return link\.state/if balance != "0" { return .waiting }\n        return link.state == .waiting ? .claimed : link.state/'
mutate "a moved key reads as waiting"      's/if nonce != "0" \{ return link\.backTx == nil \? \.claimed : \.back \}/if nonce != "0", balance == "0" { return link.backTx == nil ? .claimed : .back }/'
mutate "the L1 fee is not left"            's/ - Decimal\(gas\) \* fee - l1/ - Decimal(gas) * fee/'
mutate "the gas cap is not held"           's/gas > 0, gas <= transferGasCap/gas > 0/'
mutate "the page moves"                    's|static let page = "https://casberi.app/claim"|static let page = "https://casberi.app/c"|'
mutate "a week becomes a month"            's/static let nudgeAfter: TimeInterval = 7 \*/static let nudgeAfter: TimeInterval = 30 */'

# ── 2. The phone signs one thing with a link's key: the way home ───────
grep -v '^ *///' "$STORE" | grep -c 'FreshTx.Tx(' | grep -qx 1 || fail "ClaimLinks builds a transaction other than FreshTx.Tx(linkBack:)"
grep -q 'guard let tx = FreshTx.Tx(linkBack: account,' "$STORE" || fail "a link key's transaction is not FreshTx's way home"
grep -q '?.lowercased() == link.address.lowercased() else {' "$STORE" || fail "a link key signs without checking it is the link's"
grep -q 'return to.lowercased() == account.lowercased() && (data == "0x" || data.isEmpty) && !carried.isEmpty' "$FTX" \
  || fail "a link key's way home is not plain ETH to your own account"
! grep -q 'TestnetTx.Tx(' "$STORE" || fail "a link key signs through the testnet sender"
# The link is derived when shown, never kept: no store of it anywhere.
[[ $(grep -c 'ClaimLink.url(' "$STORE") == 1 ]] || fail "the link is built somewhere other than ClaimLinks.url"
! grep -q 'DefaultsWrite.set.*url\|Thing(.*url' "$STORE" || fail "a link is stored"
print "  ok   a link key signs only its way home, and the link is never kept"

# ── 3. The page reads the app's links and reaches what it says ─────────
grep -qF "/^#?v1\\.(eth|base)\\.([0-9a-f]{64})\$/" "$PAGESRC" || fail "the page no longer reads v1.<eth|base>.<64 lower hex>"
grep -q 'const GAS_CAP = 100000n' "$PAGESRC" && grep -q 'static let transferGasCap = 100_000' "$SRC" || fail "the page's gas cap drifted from the app's"
grep -q "'0xf1c7a58b' + (200).toString(16)" "$PAGESRC" && grep -q 'static let transferBytes = 200' "$SRC" || fail "the page asks Base's oracle for another size than the app"
csp=$(grep -o 'Content-Security-Policy" content="[^"]*"' "$PAGE")
[[ "$csp" == *"default-src 'none'"* && "$csp" == *"script-src 'self';"* ]] || fail "the page may run scripts from elsewhere"
connect=$(print -r -- "$csp" | grep -o "connect-src [^;]*")
[[ "$connect" == "connect-src https://ethereum-rpc.publicnode.com https://base-rpc.publicnode.com" ]] || fail "the page reaches more than its two nodes: $connect"
grep -q "url: 'https://ethereum-rpc.publicnode.com'" "$PAGESRC" && grep -q "url: 'https://base-rpc.publicnode.com'" "$PAGESRC" || fail "the page's nodes are not the CSP's"
grep -q 'ccipRead: false' "$PAGESRC" || fail "ENS lookups may follow a name to its gateway"
[[ $(grep -c '<script' "$PAGE") == 1 ]] || fail "the page loads a second script"
grep -q 'history.replaceState(null, .., location.pathname)' "$PAGESRC" || fail "the key stays in the address bar"
! grep -qi 'localStorage\|sessionStorage\|document.cookie' "$PAGESRC" || fail "the page stores something"
want="sha384-$(openssl dgst -sha384 -binary "$BUNDLE" | openssl base64 -A)"
grep -qF "integrity=\"$want\"" "$PAGE" || fail "claim.html's integrity is not the served bundle's (run tools/claim-page/build.sh)"
# The served bundle is the source here, rebuilt where the engine's modules are.
if [[ -x tools/privacy-pools-engine/node_modules/.bin/esbuild ]]; then
  NODE_PATH="$PWD/tools/privacy-pools-engine/node_modules" tools/privacy-pools-engine/node_modules/.bin/esbuild "$PAGESRC" \
    --bundle --format=iife --platform=browser --target=es2020 --legal-comments=eof --outfile="$work/claim.js" --log-level=error
  cmp -s "$work/claim.js" "$BUNDLE" || fail "website/claim/claim.js is not tools/claim-page/claim.js built (run tools/claim-page/build.sh)"
  print "  ok   the served bundle is the source in the repo"
else
  print "  --   the bundle's rebuild skipped: tools/privacy-pools-engine has no node_modules here"
fi
print "  ok   the page reads the app's links, reaches two nodes, and keeps nothing"
