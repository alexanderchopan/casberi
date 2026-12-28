#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Casberi claim-links self-test (docs/specs/claim-links-spec.md):
#
#   Casberi/Casberi/Model/ClaimLink.swift   (compiled whole)
#   Casberi/Casberi/Model/ClaimLinks.swift  (its signing, read for shape)
#   Casberi/Casberi/Model/FreshTx.swift     (the one move a link key makes)
#   Casberi/Casberi/Model/PrivateMove.swift (a USDC link's gas goes first)
#   Casberi/Casberi/Model/ClaimReceived.swift (a link someone gave you)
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
MOVE="Casberi/Casberi/Model/PrivateMove.swift"
RECV="Casberi/Casberi/Model/ClaimReceived.swift"
PAGE="website/claim.html"
BUNDLE="website/claim/claim.js"
PAGESRC="tools/claim-page/claim.js"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }
for f in "$SRC" "$STORE" "$FTX" "$MOVE" "$RECV" "$PAGE" "$BUNDLE" "$PAGESRC"; do [[ -f "$f" ]] || fail "$f not found"; done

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
check(C.reads(l, now: now.addingTimeInterval(20 * 86400)), "a link paid before three weeks away is still read")
check(!C.reads(l, now: now.addingTimeInterval(61 * 86400)), "a send never seen to land is let go after sixty days")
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

// A USDC link (2026-12-18): ETH beside it for its claim's gas, and both home.
check(C.dollars[1] == "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48" && C.dollars[8453] == "0x833589fcd6edb6e08f4c7c32d4f71b54bda02913",
      "USDC on Ethereum and Base")
check(C.gasBeside(maxFee: "1000000000") == "180000000000000", "the claim's gas at twice today's cap rides beside the USDC")
check(C.gasBeside(maxFee: "0") == nil, "no fee read, no gas figure")
check(C.awayGasBeside(homeMaxFee: "1000000000", depositGas: 200_000) == "800000000000000",
      "to Base: what Across carries and the sender's deposit at half again")
check(C.afterToken(eth: "1000000", gas: 50_000, maxFee: "10") == "500000", "the USDC's transfer is paid from the ETH")
check(C.afterToken(eth: "1000000", gas: 50_000, maxFee: "10", l1Fee: "500000") == "0", "and Base's L1 fee")
check(C.afterToken(eth: "400000", gas: 50_000, maxFee: "10") == nil, "too little ETH: the USDC can't move")
check(C.afterToken(eth: "1000000000", gas: 100_001, maxFee: "1") == nil, "a token transfer over its cap is refused")
let old = #"{"index":3,"chainId":1,"address":"0x00000000000000000000000000000000000000aa","root":"r","made":0,"state":"waiting"}"#
let ethLink = try! JSONDecoder().decode(C.Link.self, from: Data(old.utf8))
check(ethLink.token == nil && ethLink.symbol == "ETH" && ethLink.decimals == 18, "a link kept before USDC reads as ETH")
var usdcLink = ethLink; usdcLink.token = "USDC"
let back = try! JSONDecoder().decode(C.Link.self, from: JSONEncoder().encode(usdcLink))
check(back.symbol == "USDC" && back.decimals == 6, "a USDC link keeps its token")

// A second try at paying a link: what the first left there decides what goes.
var paying = C.Link(index: 4, chainId: 1, address: "0x00000000000000000000000000000000000000aa", root: "r", made: now)
paying.sent = now
func stands(_ l: C.Link, _ nonce: String, _ eth: String, _ usdc: String, after: TimeInterval = 60) -> C.Standing {
    C.standing(l, nonce: nonce, eth: eth, usdc: usdc, now: now.addingTimeInterval(after))
}
check(paying.gas == nil && ethLink.gas == nil && ethLink.asked == nil, "a link kept before its gas was marked reads as not marked")
check(stands(paying, "0", "0", "0") == .empty, "nothing came: paid whole")
check(stands(paying, "0", "9", "0") == .paid, "an ETH link that holds its ETH is not paid twice")
check(stands(paying, "1", "9", "0") == .spent, "a link whose key moved is not paid again")
paying.token = "USDC"
check(stands(paying, "0", "9", "0") == .gasOnly, "the gas came: the USDC alone goes")
check(stands(paying, "0", "9", "5") == .paid, "a USDC link that holds its USDC is not paid twice")
var gassed = paying; gassed.token = nil; gassed.gas = true
check(gassed.asked == "USDC" && gassed.symbol == "ETH", "a link that got only its gas is shown as ETH and still wants its USDC")
check(stands(gassed, "0", "0", "0") == .gasComing, "gas on its way is not sent twice, nor is its USDC sent without it")
check(stands(gassed, "0", "9", "0", after: 1) == .gasOnly, "gas that landed is followed by the USDC alone")
check(stands(gassed, "0", "0", "0", after: C.gasLands + 1) == .empty, "gas that never came is sent again")
let gassedBack = try! JSONDecoder().decode(C.Link.self, from: JSONEncoder().encode(gassed))
check(gassedBack.asked == "USDC", "the book remembers it")
// What a link holds is both balances, never what it was thought to hold.
let soon = now.addingTimeInterval(60), later = now.addingTimeInterval(2 * 3600)
func held(_ l: C.Link, _ eth: String, _ usdc: String, owed: Bool = false, _ at: Date) -> String {
    let h = C.holds(l, eth: eth, usdc: usdc, owed: owed, now: at)
    return "\(h.token ?? "ETH") \(h.amount)"
}
check(held(ethLink, "9", "5", soon) == "USDC 5" && held(gassed, "9", "5", soon) == "USDC 5", "USDC there is told, whatever the link was marked")
check(held(paying, "9", "0", soon) == "USDC 0", "a USDC link's gas landing first is not the link")
check(held(paying, "9", "0", later) == "ETH 9", "a USDC that never came leaves the ETH")
check(held(gassed, "9", "0", soon) == "ETH 9", "a USDC that failed leaves the ETH at once")
check(held(gassed, "9", "0", owed: true, later) == "ETH 0", "one still owed its USDC is not told as ETH")
check(held(ethLink, "9", "0", soon) == "ETH 9", "an ETH link is its ETH")

// A link someone gave you (2026-12-18): what its sheet offers.
check(C.offer(chainId: 1, own: true, spent: false, registered: true, budget: "1") == .own, "your own link never offers a claim")
check(C.offer(chainId: 8453, own: true, spent: false, registered: true, budget: "1") == .own, "your own Base link never offers a claim")
check(C.offer(chainId: 1, own: false, spent: true, registered: true, budget: "1") == .claimed, "a spent link offers nothing")
check(C.offer(chainId: 1, own: false, spent: false, registered: true, budget: "1") == .rows(privately: .claim, publicly: true), "an Ethereum link: both ways")
check(C.offer(chainId: 8453, own: false, spent: false, registered: true, budget: "1") == .rows(privately: nil, publicly: true), "a Base link never deposits")
check(!C.depositsOn(8453) && C.depositsOn(1), "only Ethereum has the pool")
check(C.offer(chainId: 1, own: false, spent: false, registered: false, budget: "1") == .rows(privately: .setUp, publicly: true), "no private account: set it up")
check(C.offer(chainId: 1, own: false, spent: false, registered: nil, budget: "1") == .rows(privately: nil, publicly: true), "unread is not no")
check(C.offer(chainId: 1, own: false, spent: false, registered: true, budget: nil) == .rows(privately: .tooLittle, publicly: true), "under the pool's least: too little")
check(C.spent(nonce: "1", eth: "4200", usdc: nil), "a moved key's dust is not the gift")
check(C.spent(nonce: "0", eth: "0", usdc: "0"), "nothing there: spent")
check(!C.spent(nonce: "0", eth: "1", usdc: nil) && !C.spent(nonce: "1", eth: "0", usdc: "5"), "money there: not spent")
// 1 gwei: the deposit's 1.25M gas is 0.00125 ETH, left in the link.
check(C.depositBudget(balance: "10000000000000000", maxFee: "1000000000", minimum: "1000000000000000") == "8750000000000000",
      "the deposit carries the link less its gas")
check(C.depositBudget(balance: "2000000000000000", maxFee: "1000000000", minimum: "1000000000000000") == nil,
      "what the gas would mostly eat is not deposited")
check(C.depositBudget(balance: "10000000000000000", maxFee: "1000000000", minimum: "9000000000000000") == nil, "under the pool's least: nothing")
check(C.tokenDepositGas(eth: "180000000000000", maxFee: "1000000000").map { $0.need == "1330000000000000" && $0.short == "1150000000000000" } == true,
      "a USDC link's deposit gas, and what its own ETH lacks")
check(C.tokenDepositGas(eth: "2000000000000000", maxFee: "1000000000")?.short == "0", "enough ETH beside it: nothing short")

// What a claim may take from your private ETH is said first, and held to.
let pays = C.gasPays(short: "1000", quote: "400")
check(pays == C.GasPays(pay: "1500", quote: "400", most: "2300"), "half again for the link, and twice the relayer's quote at most")
check(C.gasPays(short: "3", quote: "1")?.pay == "5" && C.gasPays(short: "0", quote: "1") == nil && C.gasPays(short: "5", quote: "0") == nil, "rounded up in wei; nothing short or unpriced names nothing")
check(C.gasToSend(short: "800", shown: pays!) == "1200" && C.gasToSend(short: "1400", shown: pays!) == "1500", "never more than was shown")
check(C.gasToSend(short: "1500", shown: pays!) == "1500" && C.gasToSend(short: "1501", shown: pays!) == nil, "past what was shown, nothing is sent")

if failures > 0 { print("\(failures) assertion(s) failed"); exit(1) }
print("  ok   the link reads back, a claim is the key moving, the arithmetic leaves the gas, a USDC link carries its own")
print("  ok   a link someone gave you: yours never offers a claim, Base never deposits, the deposit leaves its gas")
SWIFT
xcrun swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone "$SRC" "$work/main.swift" -o "$work/t" 2>"$work/err" || { cat "$work/err"; fail "ClaimLink.swift did not compile alone"; }
"$work/t" || fail "assertions failed against the shipped source"

mutate() {
  local why="$1" expr="$2"
  cp "$SRC" "$work/m.swift"
  perl -0pi -e "$expr" "$work/m.swift"
  cmp -s "$SRC" "$work/m.swift" && fail "mutation matched nothing: $why"
  xcrun swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone "$work/m.swift" "$work/main.swift" -o "$work/m" >/dev/null 2>&1 || fail "mutation did not compile: $why"
  if "$work/m" >/dev/null 2>&1; then fail "mutation SURVIVED — $why"; fi
  print "  ok   catches  $why"
}
mutate "a zero balance reads as claimed"   's/if balance != "0" \{ return \.waiting \}\n        return link\.state/if balance != "0" { return .waiting }\n        return link.state == .waiting ? .claimed : link.state/'
mutate "a moved key reads as waiting"      's/if nonce != "0" \{ return link\.backTx == nil \? \.claimed : \.back \}/if nonce != "0", balance == "0" { return link.backTx == nil ? .claimed : .back }/'
mutate "the L1 fee is not left"            's/ - Decimal\(gas\) \* fee - l1/ - Decimal(gas) * fee/'
mutate "the gas cap is not held"           's/gas > 0, gas <= transferGasCap/gas > 0/'
mutate "the page moves"                    's|static let page = "https://casberi.app/claim"|static let page = "https://casberi.app/c"|'
mutate "a week becomes a month"            's/static let nudgeAfter: TimeInterval = 7 \*/static let nudgeAfter: TimeInterval = 30 */'
mutate "a USDC link's gas has no headroom" 's/Decimal\(claimGas\) \* fee \* 2/Decimal(claimGas) * fee/'
mutate "the USDC's gas is not paid"        's/let left = have - Decimal\(gas\) \* fee - l1\n        guard left >= 0/let left = have\n        guard left >= 0/'
mutate "your own link offers a claim"      's/if own \{ return \.own \}/if own, spent { return .own }/'
mutate "a Base link deposits"              's/static func depositsOn\(_ chainId: Int\) -> Bool \{ chainId == 1 \}/static func depositsOn(_ chainId: Int) -> Bool { chainId == 1 || chainId == 8453 }/'
mutate "the deposit keeps no gas back"     's/var left = have - reserve, whole/var left = have, whole/'
mutate "a moved key with dust reads unspent" 's/return nonce != "0" \|\| eth == "0"/return eth == "0"/'
mutate "unregistered offers the claim"     's/guard registered else \{ return \.rows\(privately: \.setUp, publicly: true\) \}/guard registered || true else { return .rows(privately: .setUp, publicly: true) }/'
mutate "a link forgets it holds USDC"      's/var decimals: Int \{ token == nil \? 18 : 6 \}/var decimals: Int { 18 }/'
mutate "a paid USDC link is paid again"    's/if usdc != "0" \{ return \.paid \}/if usdc == "x" { return .paid }/'
mutate "a paid ETH link is paid again"     's/return eth == "0" \? \.empty : \.paid \}/return .empty }/'
mutate "the gas is sent twice"             's/        return \.gasComing\n/        return .empty\n/'
mutate "the USDC goes before its gas"      's/        return \.gasComing\n/        return .gasOnly\n/'
mutate "gas that never came is waited for forever" 's/, now\.timeIntervalSince\(sent\) < gasLands else/, sent <= now else/'
mutate "a link's USDC is not told"         's/if usdc != "0" \{ return \("USDC", usdc\) \}/if usdc != "0", link.token != nil { return ("USDC", usdc) }/'
mutate "gas ahead of its USDC is the link" 's/static let gasAhead: TimeInterval = 60 \* 60/static let gasAhead: TimeInterval = 0/'

mutate "a claim's gas passes what was shown"  's/NSDecimalNumber\(decimal: min\(withRoom\(s\), cap\)\)/NSDecimalNumber(decimal: withRoom(s))/'
mutate "gas that rose is sent all the same"   's/let cap = Decimal\(string: shown\.pay\), s <= cap else/let cap = Decimal(string: shown.pay) else/'
mutate "the relayer's cut is left out"        's/pay \+ q \* 2/pay/'

# ── 2. The phone signs one thing with a link's key: the way home ───────
grep -v '^ *///' "$STORE" | grep -c 'FreshTx.Tx(' | grep -qx 1 || fail "ClaimLinks builds a transaction other than FreshTx.Tx(linkBack:)"
grep -q 'guard let tx = FreshTx.Tx(linkBack: account,' "$STORE" || fail "a link key's transaction is not FreshTx's way home"
grep -q '?.lowercased() == address.lowercased() else {' "$STORE" || fail "a link key signs without checking it is the link's"
grep -q 'return to.lowercased() == account.lowercased() && (data == "0x" || data.isEmpty) && !carried.isEmpty' "$FTX" \
  || fail "a link key's way home is not plain ETH to your own account"
! grep -q 'TestnetTx.Tx(' "$STORE" || fail "a link key signs through the testnet sender"
# The link is derived when shown, never kept: no store of it anywhere.
[[ $(grep -c 'ClaimLink.url(' "$STORE") == 1 ]] || fail "the link is built somewhere other than ClaimLinks.url"
! grep -q 'DefaultsWrite.set.*url\|Thing(.*url' "$STORE" || fail "a link is stored"
# A USDC link's way home: its USDC's transfer to your account, then its ETH.
grep -q 'wordAddress(String(d.dropFirst(10).prefix(64))) == account.lowercased(),' "$FTX" || fail "a link key's USDC may go somewhere other than your account"
grep -q 'chainId == homeChain ? homeUSDC : homeOrigins.first { $0.chainId == chainId && $0.dollarSymbol == "USDC" }?.dollar' "$FTX" \
  || fail "a link key may transfer a token other than its network's USDC"
grep -q 'moves.append((usdc, data, "0x0", gas))' "$STORE" && grep -q 'moves.append((nil, "0x", hexValue, gas))' "$STORE" \
  || fail "take-back does not return both the USDC and the ETH"
[[ $(grep -n 'moves.append((usdc' "$STORE" | cut -d: -f1) -lt $(grep -n 'moves.append((nil' "$STORE" | cut -d: -f1) ]] || fail "take-back sends the ETH before the USDC (the USDC would have no gas)"
grep -q 'nonce: "0x" + String(base + n, radix: 16),' "$STORE" || fail "take-back's moves do not take consecutive nonces"
grep -q 'account: account, nonce: 0) {' "$STORE" || fail "your own link's take-back does not start at nonce 0"
# The gas goes to the link before its USDC, or a failed USDC send strands nothing.
gasAt=$(grep -n '_ = try await PrivateOnEthereum.send(token: PrivateMove.eth, amount: gas, to: to, gasQuote: quote)' "$MOVE" | head -1 | cut -d: -f1)
usdcAt=$(grep -n 'let hash = try await PrivateOnEthereum.send(token: token, amount: value, to: to,' "$MOVE" | head -1 | cut -d: -f1)
[[ -n "$gasAt" && -n "$usdcAt" && "$gasAt" -lt "$usdcAt" ]] || fail "a USDC link's gas is not sent before its USDC"
grep -q '_ = try await PrivateSendAway.send(amount: gas, symbol: "ETH", to: destination, payee: to, gasQuote: quote)' "$MOVE" || fail "a Base USDC link gets no ETH for its gas"
# Gas is less than the fee to send it, so without its quote the relayer's fee is
# refused every time; an amount you typed carries none, or its fee is not held to half of it.
AWAY="Casberi/Casberi/Model/PrivateSendAway.swift"
grep -q 'withdraw(PrivateMove.eth, leaving, p, network: network, gasQuote: gasQuote, feeShown: feeShown) {' "$AWAY" && grep -q 'gasQuote: PrivateMoney.plain(fee)) { $0.gasHandedAt = at }' "$AWAY" \
  && grep -q 'reason: String(localized: "Claim into your private account"), gasQuote: ' "$RECV" || fail "a link's gas is sent without its quote"
grep -q 'withdraw(FreshTx.homeUSDC, leaving, p, network: network, feeShown: feeShown) {' "$AWAY" && [[ $(grep -c 'gasQuote: ' "$MOVE") == 2 ]] \
  && grep -q 'PrivateSendAway.send(amount: value, symbol: symbol, to: destination, payee: to, feeShown: feeShown) {' "$MOVE" || fail "an amount you typed is sent as if it were gas"
grep -q 'if let sent = linkGasSent { ClaimLinks.shared.gasOnly(sent) }' "$MOVE" || fail "a USDC link whose USDC failed is not kept as the ETH it holds"
# A link a send began to pay may hold money: only one never sent leaves the book.
grep -q 'if link.sent == nil { links.removeAll { $0.id == link.id } }' "$STORE" && [[ $(grep -c 'links.removeAll' "$STORE") == 1 ]] \
  || fail "a link that may hold money can leave the book"
grep -q 'if let owed = links.last(where: { ($0.state == .made || $0.state == .waiting) && Self.owed($0) != nil }) { return owed }' "$STORE" \
  || fail "a link still owed its USDC is never offered again, so the USDC waits at its one-time address"
grep -q 'if standing != .gasOnly {' "$MOVE" && grep -q 'if standing == .paid {' "$MOVE" || fail "a second try pays a link what it already holds"
# The way home reads the USDC itself: the ETH leaving alone would strand it.
[[ $(grep -c 'let held = try await tokenBalance(address, on: chainId)' "$STORE") == 1 ]] && ! grep -q 'token: symbol == "USDC"' "$RECV" \
  || fail "take-back or a claim trusts what the link was thought to hold"
! grep -q 'try? ClaimLinks.tokenBalance' "$RECV" || fail "an unread USDC balance reads as none on a received link"
# Only a refusal clears the take-back's hash; a lost answer keeps it.
grep -q 'if case FreshSigner.Failure.refused = error { update(link.id) { $0.backTx = before } }' "$STORE" && ! grep -q '\$0.backTx = nil' "$STORE" \
  || fail "a take-back whose answer was lost reads as someone's claim"
# A received link's key: into your private account only through linkClaim
# (Ethereum's ppETH/ppUSDC routers and USDC's approval of ppUSDC's), or home.
grep -v '^ *///' "$RECV" | grep -o 'FreshTx\.Tx([a-zA-Z]*:' | sort -u | grep -qx 'FreshTx.Tx(linkClaim:' || fail "a received link's key builds a transaction other than linkClaim"
grep -q 'guard chainId == network.chainId, !network.isTest, PrivateMoney.isAddress(to)' "$FTX" || fail "a received link's key may deposit off Ethereum"
grep -q 'let pools = network.yield.filter { $0.symbol == "ETH" || $0.symbol == "USDC" }' "$FTX" || fail "a received link's key may call another pool"
grep -q 'guard working == nil, let opened, opened.own == nil, ClaimLink.depositsOn(opened.chainId),' "$RECV" || fail "a claim deposits without checking Ethereum and that the link is not yours"
grep -q 'guard working == nil, let opened, opened.own == nil, let nonce else { return nil }' "$RECV" || fail "your own link may be claimed to your public account as someone's"
grep -q 'if own == nil { key = k }' "$RECV" || fail "your own link's key is held as a received one"
! grep -qE '(NSLog|privateLog)\([^)]*(link|url|absoluteString|key)\b[^)]*\)' "$RECV" || fail "a received link may be logged"
! grep -q 'DefaultsWrite\|UserDefaults\|kSecValueData' "$RECV" || fail "a received link's key is stored"
grep -q 'budget: budget, pool: pool) else {' "$RECV" || fail "the prepared deposit is not checked against the budget that leaves the gas"
# A refused deposit: the ragequit pays the note's owner (your account), from
# Needs you's Take it back, so the claim keeps the note under your root.
grep -q 'tx: hash, at: Date(), status: .waiting, root: account, share: pool.share))' "$RECV" || fail "a claim's note is not kept as yours (no Take it back if 0xBow refuses it)"
! grep -q 'prepareRagequit' "$RECV" || fail "a received link's key ragequits (the pool pays the owner, never the link)"
# A USDC claim: its gas, then the approval, then the deposit.
g=$(grep -n 'tx = try await PrivateOnEthereum.send(token: PrivateMove.eth, amount: pay, to: opened.address,' "$RECV" | cut -d: -f1)
a=$(grep -n 'let approval = try await send(to: approve.to' "$RECV" | cut -d: -f1)
d=$(grep -n 'let hash = try await send(to: d.tx.to' "$RECV" | cut -d: -f1)
[[ -n "$g" && -n "$a" && -n "$d" && "$g" -lt "$a" && "$a" -lt "$d" ]] || fail "a USDC claim's gas, approval and deposit are out of order"
# The universal link: claim links only.
AASA="website/.well-known/apple-app-site-association"
[[ -f "$AASA" ]] || fail "no apple-app-site-association"
python3 - "$AASA" <<'PY' || fail "the site association opens more than claim links"
import json, sys
d = json.load(open(sys.argv[1]))["applinks"]["details"]
assert [x["appIDs"] for x in d] == [["35428TQK3S.com.casberi.app"]], d
assert {c["/"] for c in d[0]["components"]} == {"/claim", "/claim.html"}, d
assert all(c.get("#") == "v1.*" for c in d[0]["components"]), d
PY
grep -q '<string>applinks:casberi.app</string>' Casberi/Casberi/Casberi.entitlements || fail "the app does not claim casberi.app's links"
print "  ok   a received link's key deposits only into Ethereum's pools, is never kept or logged; a refusal is your Take it back"
print "  ok   a link key signs only its way home, and the link is never kept"
print "  ok   a USDC link carries its gas first, and take-back returns the USDC then the ETH"
# Print (2026-12-18): a link's QR is drawn on paper only, never on a screen.
PRINT="Casberi/Casberi/Screens/ClaimLinkPrint.swift"
GIVE="Casberi/Casberi/Screens/ClaimLinkViews.swift"
grep -q 'DSDoorRow(icon: "printer", title: Text("Print")) { ClaimLinkPrint.print(url: url, figure: figure) }' "$GIVE" || fail "the link's share options have no Print"
grep -q 'UIGraphicsPDFRenderer(bounds: page).pdfData' "$PRINT" && grep -q 'controller.printingItem = pdf' "$PRINT" || fail "the card is not a page sent to the print sheet"
! grep -qE '(^|[^A-Za-z])Image\(|import SwiftUI' "$PRINT" || fail "the printed card's QR may be drawn on a screen"
print "  ok   a link prints as a card, its QR on paper only"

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
grep -q "usdc: '0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48'" "$PAGESRC" && grep -q "usdc: '0x833589fcd6edb6e08f4c7c32d4f71b54bda02913'" "$PAGESRC" \
  || fail "the page reads another USDC than the app's"
grep -q 'const TOKEN_GAS_CAP = 100000n' "$PAGESRC" && grep -q 'static let tokenGasCap = 100_000' "$SRC" || fail "the page's USDC gas cap drifted from the app's"
[[ $(grep -n 'if (plan.token) txs.push' "$PAGESRC" | cut -d: -f1) -lt $(grep -n 'if (plan.value > 0n) txs.push' "$PAGESRC" | cut -d: -f1) ]] \
  || fail "the page claims a USDC link's ETH before its USDC"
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
