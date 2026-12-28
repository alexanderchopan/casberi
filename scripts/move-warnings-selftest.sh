#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Move's warnings (Phase 2 of
# docs/specs/signing-safety-spec.md) — `MoveWarnings`: the lookalike of history,
# the known set's one-way rule (received-from never makes an address known),
# the guard on OFAC's downloaded list (empty, malformed, sharply smaller),
# the order (red over amber, one line), the words, and the readers of
# GoPlus's and Blockscout's answers pinned to bodies measured 2026-10-24, and a contract's
# age off a node, day by day at four block times (2026-12-22);
# then the wiring: a lookalike no longer blocks the line, a warning makes
# the verb a second tap, and a first send leaves it alone.
set -euo pipefail
cd "$(dirname "$0")/.."

WARN="Casberi/Casberi/Model/MoveWarnings.swift"
SENTENCE="Casberi/Casberi/Screens/MoveSentence.swift"
CHECKS="Casberi/Casberi/Model/MoveChecks.swift"
REACH="Casberi/Casberi/Model/NetworkReach.swift"
for f in "$WARN" "$SENTENCE" "$CHECKS" "$REACH"; do [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }; done

TMP=$(mktemp -d /tmp/move-warnings-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
typealias W = MoveWarnings
var bad = 0, ran = 0
func check(_ ok: Bool, _ what: String) { ran += 1; if !ok { print("✗ " + what); bad += 1 } }
// The app's display rule (`AddressSafety.isLookalike`): the same last four, a different address.
func looks(_ a: String, _ b: String) -> Bool { a.lowercased() != b.lowercased() && a.suffix(4).lowercased() == b.suffix(4).lowercased() }
let paid = "0x71c7656ec7ab88b098defb751b7401b5f6d849a2"
let older = "0x0000000000000000000000000000000000aa49a2"
let fake = "0x5e1f7a3b9c0d2e4f6a8b0c2d4e6f8a0b2c4d49a2"
let oct3 = Date(timeIntervalSince1970: 1_791_000_000), sep = Date(timeIntervalSince1970: 1_788_000_000)
let sent = [paid: oct3, older: sep]

// Known: sent to, named, your own. Received-from is not an input at all.
check(W.isKnown(paid.uppercased().replacingOccurrences(of: "0X", with: "0x"), sentTo: sent, named: [], own: []), "an address you paid, typed in caps, is not known")
check(!W.isKnown(fake, sentTo: sent, named: [], own: []), "a lookalike counts as known")
check(W.isKnown(fake, sentTo: [:], named: [fake], own: []) && W.isKnown(fake, sentTo: [:], named: [], own: [fake]), "a named or own address is not known")

// The lookalike of history: the NEWEST paid match, with its day.
check(W.imitated(fake, sentTo: sent, named: [:], own: [], looksLike: looks) == .lookalike(of: paid, name: nil, paid: oct3),
      "the lookalike did not name the newest address you paid")
check(W.imitated(fake, sentTo: [:], named: [paid: "Ana"], own: [], looksLike: looks) == .lookalike(of: paid, name: "Ana", paid: nil),
      "a lookalike of a named entry lost the name")
check(W.imitated(fake, sentTo: [:], named: [:], own: [], looksLike: looks) == nil, "nothing known matched a lookalike")
check(W.imitated(paid, sentTo: sent.filter { $0.key == paid }, named: [:], own: [], looksLike: looks) == nil, "an address looked like itself")

// The words.
let day: (Date) -> String = { _ in "Oct 3" }
let short: (String) -> String = { "..." + String($0.suffix(4)) }
check(W.line(.lookalike(of: paid, name: nil, paid: oct3), short: short, day: day)
      == "Looks like ...49a2, paid Oct 3. The middle differs. Check it.", "the lookalike line drifted from the canvas")
check(W.line(.scam(address: fake, sources: "x"), short: short, day: day) == "Reported as a scam address", "the scam line drifted")
check(W.line(.firstSend, short: short, day: day) == "First send to this address", "the first-send line drifted")
check(W.contractLine(token: true, unverified: true, ageDays: 2, neverUsed: true) == "Not on Uniswap's list. Its contract is 2 days old, and you've never used it.",
      "the new-contract line drifted from the canvas")
check(W.contractLine(token: true, unverified: false, ageDays: 400, neverUsed: true) == nil, "an old, listed token you never used warned")
check(W.contractLine(token: true, unverified: false, ageDays: 29, neverUsed: false) == "Its contract is 29 days old.", "29 days is not new")
check(W.contractLine(token: true, unverified: false, ageDays: 30, neverUsed: true) == nil, "30 days is still new")
check(W.contractLine(token: false, unverified: false, ageDays: 0, neverUsed: true) == "This address is a contract less than a day old, and you've never sent to it.",
      "a send to a fresh contract is not said")

// The order: red over amber, the refusal first, the note last; arming.
let order = W.ordered([.firstSend, .lookalike(of: paid, name: nil, paid: nil), .scam(address: fake, sources: ""), .fails("x"), .sanctioned(address: fake, listed: nil)])
check(order.map(\.red) == [true, true, true, false, false], "amber stood before red")
check(order.first == .fails("x") && order.last == .firstSend, "the refusal does not lead, or the note is not last")
check(!W.arms([.firstSend]), "a first send made the verb a second tap")
check(W.arms([.firstSend, .lookalike(of: paid, name: nil, paid: nil)]), "a lookalike did not arm the verb")
check(!W.arms([.fails("x"), .scam(address: fake, sources: "")]), "a refused send can be signed anyway")

// OFAC's list: parsed whole, and never replaced by an empty, malformed or shrunk copy.
check(W.ofacList(Data(#"["0x8589427373D6D84E98730D7795D8f6f8731FDA16"]"#.utf8)) == ["0x8589427373d6d84e98730d7795d8f6f8731fda16"], "a good list did not parse")
check(W.ofacList(Data("[]".utf8)) == nil, "an empty list parsed")
check(W.ofacList(Data(#"["0x12"]"#.utf8)) == nil && W.ofacList(Data("<html>".utf8)) == nil, "a malformed list parsed")
let full = (0..<120).map { String(format: "0x%040x", $0) }
check(W.accepts(full, over: 120) && W.accepts(Array(full.prefix(90)), over: 120), "a full or slightly smaller list was refused")
check(!W.accepts(Array(full.prefix(89)), over: 120), "a list that lost more than a quarter was kept")
check(!W.accepts(nil, over: 120) && !W.accepts([], over: 0), "nothing replaced the kept list")
check(W.accepts(full, over: 0), "the first copy was refused")

// GoPlus, as measured: a ScamSniffer drainer, and USDC.
let drainer = #"{"code":1,"message":"ok","result":{"phishing_activities":"1","blacklist_doubt":"1","data_source":"SlowMist,ScamSniffer","stealing_attack":"0","sanctioned":"0","number_of_malicious_contracts_created":"0"}}"#
let clean = #"{"code":1,"message":"ok","result":{"phishing_activities":"0","blacklist_doubt":"0","data_source":"","mixer":"0","number_of_malicious_contracts_created":"0"}}"#
check(W.report(Data(drainer.utf8)) == W.Report(reported: true, sources: "SlowMist, ScamSniffer"), "GoPlus's drainer report was not read")
check(W.report(Data(clean.utf8))?.reported == false, "a clean address read as reported")
check(W.report(Data(#"{"code":1,"result":{"blacklist_doubt":"1"}}"#.utf8))?.reported == false, "a suspicion alone read as a report")
check(W.report(Data(#"{"code":4029,"message":"limit"}"#.utf8)) == nil, "a refusal read as clean")

// Blockscout's getcontractcreation, as measured on Base for USDC, and for an EOA.
let made = #"{"message":"OK","result":[{"blockNumber":"2797221","timestamp":"1692383789","txHash":"0x8a"}],"status":"1"}"#
check(W.creation(Data(made.utf8)) == .at(Date(timeIntervalSince1970: 1_692_383_789)), "USDC's creation time was not read")
check(W.creation(Data(#"{"message":"OK","result":[],"status":"1"}"#.utf8)) == .notContract, "an EOA read as a contract")
check(W.creation(Data("<html>Just a moment</html>".utf8)) == nil, "Cloudflare's wall read as an answer")
// A contract's age off a node: a chain with a pace of its own, code from `born` days ago.
struct Chain {
    var born: Double?; var pace = 0.106; var code = "0x6080"; var refuses = false
    func answer(_ asks: [W.NodeAsk]) -> [Any]? {
        let head = 90_000_000, now = 1_797_969_665
        return asks.map { ask in
            switch ask {
            case .block(let n):
                let b = n ?? head
                return ["number": "0x" + String(b, radix: 16), "timestamp": "0x" + String(now - Int(Double(head - b) * pace), radix: 16)] as Any
            case .code(let n):
                if refuses, n != nil { return ["code": -32000] as Any }
                guard let born else { return "0x" as Any }
                return (Double(head - (n ?? head)) * pace / 86_400 <= born ? code : "0x") as Any
            }
        }
    }
}
let today = Date(timeIntervalSince1970: 1_797_969_665)
func age(_ c: Chain) async -> W.Creation? { await W.creation(now: today) { c.answer($0) } }
for pace in [0.106, 0.2, 2, 12.04] {
    for days in 0..<30 {
        let got = await age(Chain(born: Double(days) + 0.5, pace: pace))
        var read: Int?
        if case .at(let when)? = got { read = W.ageDays(when, now: today) }
        check(read == days, "a contract \(days) days old at \(pace)s a block read as \(read.map(String.init) ?? "nothing")")
    }
    let old = await age(Chain(born: 30.5, pace: pace)), ancient = await age(Chain(born: 400, pace: pace))
    check(old == .old && ancient == .old, "a contract past thirty days read as new")
}
let person = await age(Chain(born: nil)), lent = await age(Chain(born: 400, code: "0xef010063c0c19a282a1b52b07dd5a65b58948a07dae32b"))
check(person == .notContract, "an address with no code read as a contract")
check(lent == .notContract, "a person's address with a delegate read as a contract")
let pruned = await age(Chain(born: 2, refuses: true)), silent = await W.creation(now: today) { _ in nil }
check(pruned == nil && silent == nil, "a node that cannot say read as an answer")
check(W.ageDays(Date(timeIntervalSince1970: 0), now: Date(timeIntervalSince1970: 2 * 86_400 + 5)) == 2, "the age is not whole days")

print(bad == 0 ? "move-warnings self-test: \(ran) checks ok" : "move-warnings self-test: \(bad) of \(ran) failed")
exit(bad == 0 ? 0 : 1)
SWIFT
xcrun swiftc -O -o "$TMP/t" "$WARN" "$TMP/main.swift" 2>"$TMP/err" || { cat "$TMP/err"; echo "✗ MoveWarnings.swift does not compile with Foundation alone"; exit 1; }
"$TMP/t" || exit 1

# Base never reads its age off Blockscout, which misses its new tokens, nor
# off the shared Alchemy key, which is rate limited (2026-12-22).
! grep -qE 'base\.blockscout\.com|alchemyKey|alchemy\.com' "$CHECKS" \
  || { echo "✗ a contract's age is read from Base's Blockscout or the shared Alchemy key again"; exit 1; }

# The wiring.
# (A later rule adds the zk.money terms after `stands(r)`; still no lookalike term.)
grep -q 'guard let r = resolved, stands(r), !zkMoneyUsed.contains(r.address.lowercased()),' "$SENTENCE" \
  || { echo "✗ a lookalike blocks the line again — a second tap is the ruling now"; exit 1; }
grep -qF '.id(holdWords + (leadWarning.map(warningLine) ?? ""))' "$SENTENCE" \
  || { echo "✗ a warning that lands mid-hold is signed past unread"; exit 1; }
! grep -q 'armed != armKey' "$SENTENCE" \
  || { echo "✗ a full hold on 'Swap anyway' does nothing again"; exit 1; }
grep -q 'if failNote == nil, let note = lineNote {' "$SENTENCE" \
  || { echo "✗ a warning hides why the move cannot go"; exit 1; }
grep -q 'stage == nil && !all.isEmpty && failNote == nil' "$SENTENCE" \
  || { echo "✗ a send the simulation refuses no longer dims its verb"; exit 1; }
grep -q 'where sanctions.addresses.contains(a.lowercased())' "$SENTENCE" \
  || { echo "✗ OFAC's list is no longer matched on the phone"; exit 1; }
# A private send warns too, from this phone alone: its recipient is never
# named to a service moments before the money reaches it.
PCHECK="Casberi/Casberi/Screens/MoveSendCheck.swift"
awk '/static func onPhone/,/^    }$/' "$CHECKS" > "$TMP/onphone.txt"
grep -q 'sanctions()' "$TMP/onphone.txt" && grep -q 'MoveWarnings.imitated(' "$TMP/onphone.txt" && grep -q '?? .firstSend' "$TMP/onphone.txt" \
  || { echo "✗ a private send is not checked for the sanctions list, a lookalike and a first send"; exit 1; }
! grep -qE 'report\(|creation\(|await|URL' "$TMP/onphone.txt" "$PCHECK" \
  || { echo "✗ a private send's recipient is named to a service"; exit 1; }
for page in MovePrivate MoveAztecPrivate MoveRailgunPrivate TacitOutSheet; do
  f="Casberi/Casberi/Screens/$page.swift"
  grep -q '.moveSendCheck(payee, into: $check)' "$f" && grep -q 'MoveSendWarnings(check: check)' "$f" \
    && grep -q '.id(check.holdID)' "$f" && grep -q 'check.covers(payee)' "$f" && grep -q 'check.holdWord' "$f" \
    || { echo "✗ $page pays an address with no warning over its hold"; exit 1; }
done
# Who a private send paid is kept whole: its row holds a tail, which a lookalike shares.
PAID="Casberi/Casberi/Model/PrivatePaid.swift"
grep -q 'out.merging(PrivatePaid.all())' "$CHECKS" && ! grep -v '^///' "$PAID" | grep -qi 'cloud\|Ubiquitous\|Log(' \
  && grep -q 'PrivatePaid.forget()' Casberi/Casberi/Screens/AccountDetailSheet.swift \
  || { echo "✗ who a private send paid is not known to Send, leaves this phone, or outlives Delete things"; exit 1; }
[[ $(grep -l 'PrivatePaid.record(' Casberi/Casberi/Screens/MovePrivate.swift Casberi/Casberi/Screens/MoveAztecPrivate.swift \
     Casberi/Casberi/Screens/MoveRailgunPrivate.swift Casberi/Casberi/Model/TacitOut.swift | wc -l) -eq 4 ]] \
  || { echo "✗ a private place pays an address and does not remember it"; exit 1; }
grep -q '"api.gopluslabs.io", "eth.blockscout.com", "robinhoodchain.blockscout.com", "mainnet.base.org", "base-rpc.publicnode.com"' "$REACH" \
  && awk '/service: "Move.s checks"/,/throughTor: true/' "$REACH" | grep -q 'throughTor: true' \
  || { echo "✗ Move's checks no longer go through Tor — GoPlus is asked about the address you are paying"; exit 1; }
true
