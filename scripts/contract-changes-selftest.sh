#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Contract-changes self-test (owner, 2026-12-18) — Risks' rows for changes to
# the contracts holding your money:
#
#   Casberi/Casberi/Model/ContractChanges.swift   compiled WHOLE and unmodified
#   Casberi/Casberi/Model/Keccak256.swift         (its topics are keccak'd)
#   Casberi/Casberi/Model/KnownRisks.swift        (the rows it becomes)
#
# Sample logs: a pause, an instant upgrade, a timelock-scheduled upgrade and an
# admin change on watched contracts each make ONE risk; an unrelated contract's
# upgrade makes none. And what would make it lie or nag, each silent on screen:
#
#   • A TOPIC TYPO. Every topic is checked against the published hash.
#   • A SCHEDULED CALL THAT IS NOT AN UPGRADE of a watched contract counted.
#   • A PAUSE OF SOMEONE ELSE'S AAVE MARKET (an asset you do not lend), or an
#     unpause, counted.
#   • TWO ROWS FOR ONE CHANGE: one transaction's two pauses, or a scheduled
#     upgrade and its execution.
#   • A ROW SHOWN AFTER THE MONEY LEFT the contract.
#   • A SEEN-ID THAT MOVES between launches.
#
# And the wiring: Risks draws them and the wallet pass reads them.
set -euo pipefail
cd "$(dirname "$0")/.."

SRC=(Casberi/Casberi/Model/ContractChanges.swift Casberi/Casberi/Model/Keccak256.swift Casberi/Casberi/Model/KnownRisks.swift)
for f in $SRC; do [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }; done
TMP=$(mktemp -d "${TMPDIR:-/tmp}/contract-changes-selftest.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias C = ContractChanges

// The published topic hashes (EIP-1967, OpenZeppelin), not our own keccak alone.
check(C.upgraded == "0xbc7cd75a20ee27fd9adebab32041f755214dbc6bffa90cc0225b39da2e5c2d3b", "Upgraded topic")
check(C.adminChanged == "0x7e644d79422f17c01e4894b5f4f588d331ebfa28653d42ae832dc59e38c9798f", "AdminChanged topic")
check(C.paused == "0x62e78cea01bee320cd4e420270b5ea74000d11b0c9f74754ebdbfc544b05a258", "Paused topic")
check(C.ownershipTransferred == "0x8be0079c531659141344cd1fd0a4f28419497f9722a3daafe3b4186f6b6457e0", "OwnershipTransferred topic")
check(C.callScheduled == "0x4cf4410cc57040e44862ef0f45f3dd5a5e02db8eb8add648d4b0e236f1d07dca", "CallScheduled topic")
check(C.roleGranted == "0x2f8788117e7eff1d82e926ec794901d17c78024a50270940304540a733656f0d", "RoleGranted topic")
check(C.adminRoles.contains("0xb19546dff01e856fb3f010c267a7b1c60363cf8a4664e21cc89c26224620214e"), "OWNER_ROLE, as the Entrypoint's getRoleAdmin answers")

func word(_ hex: String) -> String { String(repeating: "0", count: 64 - hex.count) + hex }
func addr(_ a: String) -> String { word(String(a.dropFirst(2))) }
func n(_ i: Int) -> String { word(String(i, radix: 16)) }

let pool = "0x87870bca3f3fd6335c3f4ce8392d69350b4fa4e2"
let conf = "0x64b761d848206f447fe2dd461b0c635ec39ebb27"
let usdc = "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48"
let vault = "0x561c7cff430d2351dba8d75bfc48b7a6aae6187a"
let lock = "0x1bd1e21553f8897681550d7fab1c1e9e6b7ae602"
let rail = "0xfa7093cdd9ee6932b4eb2c9e1cde7ce00b1fa4b9"
let entry = "0x6818809eefce719e480a7526d76bd3e561526b46"
let stranger = "0x1111111111111111111111111111111111111111"
let impl = "0x2222222222222222222222222222222222222222"
let newOwner = "0x3333333333333333333333333333333333333333"
let watched = [
    C.Contract(chainId: 1, address: pool, name: "Aave", configurator: conf, pausedAssets: [usdc]),
    C.Contract(chainId: 1, address: vault, name: "Olla", timelock: lock),
    C.Contract(chainId: 1, address: rail, name: "Railgun"),
    C.Contract(chainId: 1, address: entry, name: "Privacy Pools"),
]
let t0 = 1_766_000_000
func log(_ address: String, _ topics: [String], _ data: [String] = [], tx: String, block: Int = 100) -> [String: Any] {
    ["address": address, "topics": topics, "data": "0x" + data.joined(), "transactionHash": tx,
     "blockNumber": "0x" + String(block, radix: 16), "blockTimestamp": "0x" + String(t0 + block, radix: 16)]
}
// upgradeToAndCall(impl, "") scheduled on Olla's timelock, three days.
let call = "4f1ef286" + addr(impl) + n(64) + n(0)
let callWords = stride(from: 0, to: call.count, by: 64).map { i -> String in
    let s = String(call.dropFirst(i).prefix(64)); return s + String(repeating: "0", count: 64 - s.count) }
let scheduledData = [addr(vault), n(0), n(7 * 32), n(0), n(259_200), n(0), n(0), n(call.count / 2)] + callWords
// A scheduled call on the same timelock that is NOT an upgrade: transfer(…) on the vault.
let other = "a9059cbb" + addr(stranger) + n(5)
let otherWords = stride(from: 0, to: other.count, by: 64).map { i -> String in
    let s = String(other.dropFirst(i).prefix(64)); return s + String(repeating: "0", count: 64 - s.count) }
let notUpgrade = [addr(vault), n(0), n(7 * 32), n(0), n(259_200), n(0), n(0), n(other.count / 2)] + otherWords

let logs: [[String: Any]] = [
    // 1. A pause: Aave pauses USDC on its configurator.
    log(conf, [C.reservePaused, addr(usdc)], [n(1)], tx: "0xa1"),
    // 2. An instant upgrade: Railgun's proxy.
    log(rail, [C.proxyUpgrade], [addr(stranger), addr(impl)], tx: "0xa2", block: 200),
    // 3. A scheduled timelock upgrade: Olla's vault.
    log(lock, [C.callScheduled, n(9), n(0)], scheduledData, tx: "0xa3", block: 300),
    // 4. An admin change: the Entrypoint's owner role granted.
    log(entry, [C.roleGranted, "0xb19546dff01e856fb3f010c267a7b1c60363cf8a4664e21cc89c26224620214e", addr(newOwner), addr(stranger)], tx: "0xa4", block: 400),
    // 5. An unrelated contract's upgrade.
    log(stranger, [C.upgraded, addr(impl)], tx: "0xa5", block: 500),
]
let found = C.changes(logs, contracts: watched, chainId: 1)
check(found.count == 4, "four of five make risks: \(found.map(\.key))")
check(found.map(\.what) == [.paused, .upgraded, .upgradeScheduled, .adminChanged], "each named for what it is: \(found.map(\.what))")
check(found.map(\.name) == ["Aave", "Railgun", "Olla", "Privacy Pools"], "each names its contract: \(found.map(\.name))")
check(!found.contains { $0.contract == stranger }, "an unrelated contract's upgrade is no risk")
let sched = found.first { $0.what == .upgradeScheduled }
check(sched?.from == Date(timeIntervalSince1970: TimeInterval(t0 + 300 + 259_200)), "the scheduled upgrade takes effect three days on: \(String(describing: sched?.from))")
check(sched?.key == "1:\(vault):upgrade:\(impl)", "a scheduled upgrade is keyed by its new code: \(sched?.key ?? "nil")")

// Each a risk on Risks, in words, no advice.
let risks = found.map { KnownRisks.Risk(change: $0.name, line: C.line($0), detail: C.detail($0), seenID: C.seenID($0.key), page: C.page($0)) }
check(risks.count == 4 && risks.allSatisfy { $0.kind == .contractChange }, "four rows in Risks")
check(Set(risks.map(\.seenID)).count == 4, "each row its own seen-id")
check(KnownRisks.unseen(risks) { _ in false } == 4, "all four counted until seen")
check(KnownRisks.unseen(risks) { $0 == risks[0].seenID } == 3, "a seen one leaves the count")
check(C.line(found[0]) == "Paused", "pause line: \(C.line(found[0]))")
check(C.line(found[2]).hasPrefix("Upgrade scheduled for "), "scheduled line: \(C.line(found[2]))")
check(C.line(found[1]).hasPrefix("Upgraded "), "upgrade line: \(C.line(found[1]))")
check(C.line(found[3]) == "Admin changed", "admin line: \(C.line(found[3]))")
let advice = ["should", "move your", "withdraw", "we ", " us "]
check(!found.map(C.detail).contains { d in advice.contains { d.lowercased().contains($0) } }, "no advice, no we: \(found.map(C.detail))")
check(C.page(found[0])?.absoluteString == "https://etherscan.io/tx/0xa1", "a row opens its transaction")

// What must not count.
check(C.changes([log(lock, [C.callScheduled, n(9), n(1)], notUpgrade, tx: "0xb1")], contracts: watched, chainId: 1).isEmpty,
      "a scheduled call that is not an upgrade is no risk")
check(C.changes([log(conf, [C.reservePaused, addr(stranger)], [n(1)], tx: "0xb2")], contracts: watched, chainId: 1).isEmpty,
      "a pause of a market you do not lend in is no risk")
check(C.changes([log(conf, [C.reservePaused, addr(usdc)], [n(0)], tx: "0xb3")], contracts: watched, chainId: 1).isEmpty,
      "an unpause is no risk")
check(C.changes([log(entry, [C.roleGranted, word("abcd"), addr(newOwner), addr(stranger)], tx: "0xb4")], contracts: watched, chainId: 1).isEmpty,
      "another role's grant is no admin change")
check(C.changes(logs, contracts: watched, chainId: 8453).isEmpty, "a watched address on another network is not this one")

// One row per change.
let twice = C.changes([log(conf, [C.reservePaused, addr(usdc)], [n(1)], tx: "0xc1"),
                       log(pool, [C.paused], [addr(stranger)], tx: "0xc1")], contracts: watched, chainId: 1)
check(twice.count == 1, "one transaction pausing twice is one row: \(twice.map(\.key))")
let executed = C.changes([log(vault, [C.upgraded, addr(impl)], tx: "0xc2", block: 900)], contracts: watched, chainId: 1)
let merged = C.merge(found, executed)
check(merged.count == 4, "a scheduled upgrade that goes through stays one row: \(merged.map(\.key))")
check(merged.first { $0.key == sched?.key }?.what == .upgraded, "…and says it upgraded")
check(C.merge(merged, found).count == 4, "a re-read lands nothing twice")
check(C.merge(found, []).first?.at ?? .distantPast >= C.merge(found, []).last?.at ?? .distantFuture, "newest first")

// Shown only while the contract holds your money.
check(C.shown(found, held: ["1:\(rail)"]).map(\.name) == ["Railgun"], "money gone from the others, their rows go")
check(C.seenID("1:\(rail):upgrade:\(impl)") == C.seenID("1:\(rail):upgrade:\(impl)") &&
      C.seenID("1:\(rail):upgrade:\(impl)").uuidString == C.seenID("1:" + rail + ":upgrade:" + impl).uuidString,
      "a seen-id is the same every launch")
check(KnownRisks.Kind.contractChange.id != KnownRisks.Kind.curve.id, "the kind's own id")

if failures > 0 { print("✗ contract-changes-selftest: \(failures) failure(s)"); exit(1) }
print("✓ contract-changes-selftest: a pause, an upgrade, a scheduled upgrade and an admin change land; a stranger's upgrade does not")
SWIFT

swiftc -O -o "$TMP/run" $SRC "$TMP/main.swift" 2>"$TMP/build.log" \
  || { cat "$TMP/build.log"; echo "✗ contract-changes-selftest did not compile"; exit 1; }
"$TMP/run"

grep -q 'ContractChangesWatch.shared.risks' Casberi/Casberi/Screens/FeedScreen+KnownRisks.swift || { echo "✗ Risks no longer draws contract changes"; exit 1; }
grep -q 'ContractChangesWatch.shared.sync' Casberi/Casberi/Model/WalletIngest.swift || { echo "✗ the wallet pass no longer reads contract changes"; exit 1; }
grep -q 'YourAccountChain.rpc' Casberi/Casberi/Model/ContractChangesWatch.swift || { echo "✗ contract changes left the account's nodes"; exit 1; }
! grep -q 'IngestSupport\.\(get\|post\)' Casberi/Casberi/Model/ContractChangesWatch.swift || { echo "✗ contract changes read a host of their own"; exit 1; }
# One log read must never be the list of where your money is: the fixed
# contracts are always all named, and a vault is asked about by itself.
WATCH=Casberi/Casberi/Model/ContractChangesWatch.swift
grep -qF 'let everyone = fixed(net.chainId), mine = Set(contracts.flatMap(\.reads))' "$WATCH" \
  && grep -qF 'for vault in mine.subtracting(everyone).sorted() { asks.append((addresses: [vault], circuit: holders[vault])) }' "$WATCH" \
  && grep -qF '"address": ask.addresses,' "$WATCH" \
  || { echo "✗ a log read names only the contracts holding your money"; exit 1; }
python3 - "$WATCH" <<'PY' || exit 1
import re, sys
src = open(sys.argv[1]).read()
def body(name):
    m = re.search(r'\n    static func %s\(.*?\n    \}\n' % name, src, re.S)
    if not m: print(f"✗ ContractChangesWatch.{name} is gone"); sys.exit(1)
    return m.group(0)
fixed, holding = body("fixed"), body("holding")
for name in re.findall(r'(?:PrivacyPoolsBridge|FreshTx)\.\w+', holding) + ["ollaTimelock", "aaveConfigurator", "YourAccountAcross.spoke", "AaveLend.markets"]:
    if name not in fixed:
        print(f"✗ {name} may hold your money and is not in the list every phone asks about"); sys.exit(1)
PY
