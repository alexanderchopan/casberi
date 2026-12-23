#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Chain verification (Walletbeat Stage 2) — `ChainVerify`: which reads Helios
# proves (Ethereum's state reads, nothing else, no other network), the
# checkpoint rule (a root, 13 days at most, never one from the future), the
# cool-off, a beacon node's check (mainnet's genesis or nothing), the words,
# and a revert told apart from a failure; then the wiring: Your account's
# reads ask Helios BEFORE your node or the list, the public hosts go through
# Tor, and the beacon host is declared. Each mutation breaks the shipped
# source one way, and the harness must fail.
set -euo pipefail
cd "$(dirname "$0")/.."

CV="Casberi/Casberi/Model/ChainVerify.swift"
NODE="Casberi/Casberi/Model/OwnNode.swift"
STORE="Casberi/Casberi/Model/ChainVerifyStore.swift"
CHAIN="Casberi/Casberi/Model/YourAccountChain.swift"
TOR="Casberi/Casberi/Model/TorClient.swift"
REACH="Casberi/Casberi/Model/NetworkReach.swift"
for f in "$CV" "$NODE" "$STORE" "$CHAIN" "$TOR" "$REACH"; do [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }; done

TMP=$(mktemp -d /tmp/chain-verify-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
typealias C = ChainVerify
var bad = 0, ran = 0
func check(_ ok: Bool, _ what: String) { ran += 1; if !ok { print("✗ " + what); bad += 1 } }

// What is proven: Ethereum's state reads, and only Ethereum's.
for m in ["eth_getBalance", "eth_getTransactionCount", "eth_getCode", "eth_getStorageAt", "eth_call"] {
    check(C.verifies(chainId: 1, method: m), "\(m) on Ethereum is not proven")
}
check(!C.verifies(chainId: 8453, method: "eth_getBalance"), "Base's reads went to Ethereum's light client")
check(!C.verifies(chainId: 4217, method: "eth_call"), "another network's call went to Ethereum's light client")
check(!C.verifies(chainId: 1, method: "eth_simulateV1") && !C.verifies(chainId: 1, method: "eth_sendRawTransaction")
      && !C.verifies(chainId: 1, method: "eth_getTransactionReceipt"), "a read Helios cannot prove was sent to it")
check(C.execution(own: nil) == "https://ethereum-rpc.publicnode.com" && C.execution(own: "http://n:8545") == "http://n:8545",
      "the proof node is not yours, or is the one that stalls")
check(C.executionSecond(own: nil) == "https://rpc.mevblocker.io", "a slow proof has no second node")
check(C.executionSecond(own: "http://n:8545") == nil, "your own node's reads are also asked of a public one")
check(C.beacon(own: nil) == "https://ethereum-beacon-api.publicnode.com", "the public beacon host moved")
check(C.beaconKey < 0, "the beacon node is kept under a chain id")

// The checkpoint.
let root = "0x" + String(repeating: "ab", count: 32)
let now = Date(timeIntervalSince1970: 2_000_000_000)
check(C.isRoot(root) && C.isRoot(root.uppercased().replacingOccurrences(of: "0X", with: "0x")), "a root was refused")
check(!C.isRoot("0x" + String(repeating: "0", count: 64)), "the zero root was taken")
check(!C.isRoot("0x" + String(repeating: "a", count: 63)) && !C.isRoot(String(repeating: "a", count: 66))
      && !C.isRoot("0x" + String(repeating: "g", count: 64)), "a malformed root was taken")
check(C.usable(.init(root: root, at: now.addingTimeInterval(-12 * 86_400)), now: now) != nil, "a 12-day checkpoint was dropped")
check(C.usable(.init(root: root, at: now.addingTimeInterval(-13 * 86_400)), now: now) == nil,
      "a 13-day checkpoint was kept — Helios refuses it at 14")
check(C.usable(.init(root: root, at: now.addingTimeInterval(3600)), now: now) == nil, "a checkpoint from the future was used")
check(C.usable(.init(root: "0x1", at: now), now: now) == nil, "a kept non-root was used")
check(C.usable(nil, now: now) == nil, "nothing kept read as a checkpoint")
let finalized: [String: Any] = ["data": ["root": root.uppercased().replacingOccurrences(of: "0X", with: "0x"), "canonical": true]]
check(C.finalizedRoot(finalized) == root, "the finalized root was not read, or not lowercased")
check(C.finalizedRoot(["data": ["root": "0x00"]]) == nil && C.finalizedRoot(nil) == nil, "a bad finalized answer gave a root")

// Where to start is agreed by someone other than the host that proves.
let other = "0x" + String(repeating: "cd", count: 32)
check(C.agreed(root, witnesses: [root, nil]) && C.agreed(root, witnesses: [root, root]), "an agreed checkpoint was refused")
check(!C.agreed(root, witnesses: [nil, nil]) && !C.agreed(root, witnesses: []), "a checkpoint nobody else gave was used")
check(!C.agreed(root, witnesses: [root, other]) && !C.agreed(root, witnesses: [other, nil]), "a disputed checkpoint was used")
check(C.witnessRoot(["data": ["root": String(repeating: "AB", count: 32)]]) == root, "a witness's root with no 0x was lost")
check(C.witnessRoot(["code": 500, "message": "block not found"]) == nil && C.witnessRoot(nil) == nil, "a witness with no answer gave one")
check(C.finalizedSlot(["data": ["root": root, "header": ["message": ["slot": "15877888"]]]]) == 15_877_888
      && C.finalizedSlot(finalized) == nil, "the checkpoint's slot was not read")
check(C.checkpointWitnesses.count == 2 && C.checkpointWitnesses.allSatisfy { !$0.contains("publicnode") }, "publicnode vouches for itself")
check(C.keepWarmEvery < C.idleStop, "the session stops under an open Move")

// The cool-off.
check(C.shouldTry(lastFailure: nil, now: now), "a first read did not try")
check(!C.shouldTry(lastFailure: now.addingTimeInterval(-60), now: now), "a read a minute after a failure waited out another sync")
check(C.shouldTry(lastFailure: now.addingTimeInterval(-121), now: now), "the cool-off never ends")
check(C.shouldTry(lastFailure: now.addingTimeInterval(60), now: now), "a clock set back stopped verifying for good")

// A proof that takes too long.
check(!C.isSlow(since: nil, now: now), "a first read skipped the proof")
check(C.isSlow(since: now.addingTimeInterval(-30), now: now), "each read in a row waits out a slow proof")
check(!C.isSlow(since: now.addingTimeInterval(-61), now: now), "one slow proof stopped verifying for good")
check(!C.isSlow(since: now.addingTimeInterval(60), now: now), "a clock set back skipped the proof")
check(C.readWait >= 5 && C.readWait <= 10, "a read waits too long for its proof, or not long enough to get one")
check(C.reason(C.tookTooLong) == "The beacon chain did not answer in time", "a slow proof is not said")

// Helios's answers.
check((C.value("\"0x10\"") as? String) == "0x10", "a quantity answer was lost")
check(C.value("null") == nil && C.value("") == nil, "a null answer read as a value")

// A beacon node.
let genesis: [String: Any] = ["data": ["genesis_validators_root": C.mainnetGenesisRoot.uppercased().replacingOccurrences(of: "0X", with: "0x")]]
let update: [String: Any] = ["data": ["attested_header": ["beacon": ["slot": "13201664"]]]]
check(C.beaconVerdict(genesis: genesis, update: update) == .answers(chainId: 1, block: 13_201_664), "mainnet's beacon node was refused")
let holesky: [String: Any] = ["data": ["genesis_validators_root": "0x9143aa7c615a7f7115e2b6aac319c03529df8242ae705fba9df39b79c59fa8b1"]]
check(C.beaconVerdict(genesis: holesky, update: update) == .wrongChain(0), "another chain's beacon node was taken")
check(C.beaconVerdict(genesis: genesis, update: nil) == .noAnswer, "a beacon node with no light-client routes was taken")
check(C.beaconVerdict(genesis: nil, update: update) == .noAnswer, "a node with no genesis was taken")
let w = C.beaconWords(.answers(chainId: 1, block: 13_201_664))
check(w.ok && w.text == "Connected", "the beacon line drifted")
check(!C.beaconWords(.wrongChain(0)).ok && !C.beaconWords(.noAnswer).ok, "a refused beacon node reads green")

// The words, and a revert apart from a failure.
check(C.words(.idle) == nil, "an unasked state drew a line")
let v = C.words(.verified(block: 23_000_001))
check(v?.ok == true && v?.label == "Checked against Ethereum" && v?.text.hasPrefix("Block 23") == true, "the verified line drifted")
let n = C.words(.notVerified("why"))
check(n?.ok == false && n?.label == "Not verified" && n?.text == "why", "an unchecked read is not said")
check(C.isRefusal("execution reverted: GS013") && !C.isRefusal("error sending request"), "a revert was taken for a failure")
check(C.reason("did not sync within 20s") == "The beacon chain did not answer in time", "a sync timeout is not said")
check(C.reason("invalid account proof") == "The node's answer did not prove", "a lie is not said")
check(C.reason("tor did not connect") == "Tor did not connect", "Tor's failure is not said")
// A disproof apart from an outage: only the first is refused.
check(C.isDisproof("invalid account proof for address: 0x1") && C.isDisproof("code hash mismatch for address")
      && C.isDisproof("execution rpc is for the incorrect network"), "a lie is read from the node unproven")
check(!C.isDisproof("error sending request") && !C.isDisproof("did not sync within 20s") && !C.isDisproof("tor did not connect")
      && !C.isDisproof("could not fetch proof") && !C.isDisproof("execution reverted: GS013"), "an outage takes Ethereum away")
let lied = Date(timeIntervalSince1970: 1_000)
check(C.disproved(at: lied, now: lied.addingTimeInterval(C.coolOff - 1)) && !C.disproved(at: lied, now: lied.addingTimeInterval(C.coolOff))
      && !C.disproved(at: nil, now: lied), "a disproof does not stand for the cool-off")
check(!C.reason("x").isEmpty, "an unknown failure has no words")

// Your nodes: the beacon node is not a network.
let s = OwnNode.Settings(nodes: ["1": "http://n:8545", "\(C.beaconKey)": "http://b:5052"])
check(s.networks == 1, "the beacon node is counted as a network")

print(bad == 0 ? "chain-verify self-test: \(ran) checks ok" : "chain-verify self-test: \(bad) of \(ran) failed")
exit(bad == 0 ? 0 : 1)
SWIFT
xcrun swiftc -Onone -o "$TMP/t" "$CV" "$NODE" "$TMP/main.swift" 2>"$TMP/err" \
  || { cat "$TMP/err"; echo "✗ ChainVerify.swift does not compile with Foundation and OwnNode alone"; exit 1; }
"$TMP/t" || exit 1

# The wiring.
awk '/static func rpc\(_ net: Network/,/^    }$/' "$CHAIN" > "$TMP/rpc.swift"
first=$(grep -n 'ChainVerifyStore.read(method, params)' "$TMP/rpc.swift" | head -1 | cut -d: -f1)
own=$(grep -n 'if let own = OwnNodeStore.settings.address(for: net.chainId) {' "$TMP/rpc.swift" | head -1 | cut -d: -f1)
[[ -n "$first" && -n "$own" && "$first" -lt "$own" ]] \
  || { echo "✗ Your account's Ethereum reads no longer ask the light client first"; exit 1; }
grep -q 'if verify, !Self.quickRead, !YourAccountOp.pretending, ChainVerify.verifies(chainId: net.chainId, method: method),' "$TMP/rpc.swift" \
  || { echo "✗ every read goes to the light client, not only the ones it proves"; exit 1; }
# Pretend money skips the light client, so it must be off outside a DEBUG simulator.
awk '/static let pretending: Bool = \{/{t=1} t{print} t && /\}\(\)/{exit}' Casberi/Casberi/Model/YourAccountOp.swift | tr -s ' \n' ' ' \
  | grep -qF '#if DEBUG && targetEnvironment(simulator) UserDefaults.standard.bool(forKey: "moneyForks") #else false #endif' \
  || { echo "✗ pretend money can be on outside a DEBUG simulator, where reads would go unproven"; exit 1; }
grep -q 'let word = try await ethCall(net, to: YourAccount.entryPoint, data: data, verify: false)' "$CHAIN" \
  || { echo "✗ an operation's nonce is read at the light client's head, a block behind: the next send reuses the last nonce"; exit 1; }
grep -q 'rpc(net, "eth_getCode", \[account, "latest"\], verify: false)' "$CHAIN" \
  || { echo "✗ whether the account exists is read a block behind: a send right after the first deploys it again"; exit 1; }
grep -q 'if inFlight\[UInt(bitPattern: s)\] != nil { retired.insert(UInt(bitPattern: s)) }' "$STORE" \
  || { echo "✗ a session is freed while another read still holds it"; exit 1; }
grep -q 'guard startingFor == key, session == nil else {' "$STORE" \
  || { echo "✗ a start your nodes replaced keeps running, unreachable"; exit 1; }
grep -q 'startedProxy = execProxy ?? beaconProxy' "$STORE" \
  || { echo "✗ a session outlives its Tor run's port"; exit 1; }
grep -q 'guard available, !YourAccountDemo.isOn,' "$STORE" || { echo "✗ the demo asks Ethereum's beacon chain"; exit 1; }
grep -q 'TorClient.shared.proxyURL(isolation: "chain-verification")' "$STORE" \
  || { echo "✗ the public proof and beacon hosts are no longer reached through Tor"; exit 1; }
grep -q 'throw Failure(text: "tor did not connect")' "$STORE" \
  || { echo "✗ with Tor down the public hosts are asked directly"; exit 1; }
grep -q 'if ChainVerify.isRefusal(raw) || raw == "stopped" || raw == Self.superseded { return nil }' "$STORE" || { echo "✗ a reverted call stops verification"; exit 1; }
grep -q 'if verified is ChainVerifyStore.Disproved {' "$TMP/rpc.swift" || { echo "✗ a disproved answer is read from the node unproven"; exit 1; }
grep -q 'if ChainVerify.isDisproof(raw) {' "$STORE" || { echo "✗ a failed proof is taken for an outage"; exit 1; }
grep -q 'if ChainVerify.disproved(at: disprovedAt, now: Date()) { return ChainVerifyStore.Disproved() }' "$STORE" \
  || { echo "✗ the read after a disproof goes to the node that lied"; exit 1; }
grep -q 'return "socks5h://' "$TOR" || { echo "✗ the proxy resolves names outside Tor (socks5, not socks5h)"; exit 1; }
grep -q '"ethereum-beacon-api.publicnode.com"' "$REACH" || { echo "✗ the beacon host is not declared in NetworkReach"; exit 1; }
for h in mainnet.checkpoint.sigp.io mainnet-checkpoint-sync.attestant.io; do
  grep -q "\"$h\"" "$REACH" || { echo "✗ the checkpoint witness $h is not declared in NetworkReach"; exit 1; }
done
grep -q 'return ok ? root : nil' "$STORE" || { echo "✗ a checkpoint no witness agreed to starts a session"; exit 1; }
grep -q 'config\["executionSecond"\] = ChainVerify.executionSecond(own: ownExec)' "$STORE" \
  || { echo "✗ a stalled proof is never asked of the second node"; exit 1; }
grep -q 'await ChainVerifyStore.warm()' Casberi/Casberi/Screens/MoveSentence.swift \
  || { echo "✗ Move no longer keeps the light client synced"; exit 1; }

grep -q 'return await withinWait { await ChainVerifySession.shared.read(method, text) }' "$STORE" \
  || { echo "✗ a read waits on its proof with no time limit: a swap sits on Checking"; exit 1; }

# --- the mutation pass ------------------------------------------------------
mutate() {
  local name="$1" from="$2" to="$3"
  cp "$CV" "$TMP/mut.swift"
  MUT_FROM="$from" MUT_TO="$to" python3 - "$TMP/mut.swift" <<'PY' || { echo "  ✗ $name — the mutation did not apply (the shipped source moved)"; exit 1; }
import os, sys
p = sys.argv[1]; s = open(p).read(); f, t = os.environ["MUT_FROM"], os.environ["MUT_TO"]
if s.count(f) != 1: sys.exit(2)
open(p, "w").write(s.replace(f, t, 1))
PY
  if ! xcrun swiftc -Onone -o "$TMP/mut" "$TMP/mut.swift" "$NODE" "$TMP/main.swift" 2>/dev/null; then
    echo "  ✓ $name (rejected at compile)"; return
  fi
  if "$TMP/mut" > /dev/null 2>&1; then
    echo "  ✗ $name — the harness still passed, so nothing was testing this"; exit 1
  fi
  echo "  ✓ $name"
}

echo "Mutations — each is a light client that looks right:"
mutate "every network goes to Ethereum's light client" 'chainId == Self.chainId && methods.contains(method)' 'methods.contains(method)'
mutate "a receipt goes to the light client" '"eth_getStorageAt", "eth_call",' '"eth_getStorageAt", "eth_call", "eth_getTransactionReceipt",'
mutate "the checkpoint lives 14 days" 'checkpointLife: TimeInterval = 13 * 86_400' 'checkpointLife: TimeInterval = 14 * 86_400'
mutate "a checkpoint from the future is used" 'age >= 0 && age < checkpointLife' 'age < checkpointLife'
mutate "the zero root is a root" '&& digits.contains { $0 != "0" }' ''
mutate "the cool-off never ends" '>= coolOff || now < lastFailure' '>= .infinity || now < lastFailure'
mutate "one slow proof ends verification" 'return age >= 0 && age < slowFor' 'return age >= 0'
mutate "a read waits a minute for its proof" 'readWait: TimeInterval = 8' 'readWait: TimeInterval = 60'
mutate "a checkpoint nobody confirmed is used" '!said.isEmpty && said' 'said'
mutate "one dissenting witness is ignored" 'said.allSatisfy { $0 == root }' 'said.contains(root)'
mutate "your own node's reads go to a second" 'own == nil ? publicExecutionSecond : nil' 'publicExecutionSecond'
mutate "any beacon chain is mainnet's" 'guard root == mainnetGenesisRoot else { return .wrongChain(0) }' ''
mutate "a revert is not told apart" 'raw.lowercased().contains("revert")' 'raw.isEmpty'
mutate "an unchecked read is green" 'return (String(localized: "Not verified"), why, false)' 'return (String(localized: "Not verified"), why, true)'
true

# --- the total's quick read stays the total's (2026-12-10) --------------------
# `YourAccountChain.quickRead` skips Helios for Earn's lent figure in the total
# only. Set anywhere else, a move could be built on an unproven read.
quick=$(grep -rln '\$quickRead.withValue(true)' "$(dirname "$0")/../Casberi/Casberi" | sed 's#.*/##' | sort -u | tr '\n' ' ')
[[ "$quick" == "LendMove.swift " ]] \
  || { echo "✗ quickRead is set outside LendMove's total read: $quick"; exit 1; }
echo "  ✓ only the total's lent read skips the light client"
