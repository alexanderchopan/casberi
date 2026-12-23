#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Casberi Safe-vectors self-test — the Safe sign block's reader, held to
# somebody else's transactions:
#
#   Casberi/Casberi/Model/SafeTransaction.swift          `SafeCalldata.read`
#   Casberi/Casberi/Model/ClearSign.swift                the registry's words
#   Casberi/Casberi/Resources/ClearSignRegistry.json     the bundled snapshot
#   scripts/support/sentinel-vectors/specs/              Safe Research's vectors
#   scripts/support/sentinel-vectors/expected.tsv        Casberi's reading, pinned
#
# WHY A HARNESS. `safetx-selftest.sh` feeds the reader calldata this repo wrote
# for it. These 29 are Safe Research's own (safe-research/sentinel-test-vectors,
# Apache 2.0, pinned in SOURCE.md): the Bybit and WazirX signatures, a dozen
# address-poisoning payments, CoW orders and Safenet's own calls, each with the
# verdict a Safenet sentinel must give. A reader can only be wrong here in ways
# that render as a calm, fluent sign block:
#
#   · THE BYBIT SHAPE READ AS ITS CALLDATA. A DELEGATECALL into a stranger whose
#     bytes spell `transfer(...)` drawn as a transfer. Every R-4.2 vector must
#     read `.delegateCall`, change control, and never be "fully readable".
#   · A FALSE ALARM ON AN ORDINARY BATCH. A CoW order or a stake through Safe's
#     own MultiSend drawn in the destructive ink. No `secure` vector may change
#     control or run foreign code, and every MultiSend batch must walk.
#   · A LOOKALIKE THE EYE CANNOT COMPARE. Poisoning is decided by history the
#     reader does not have; what it owes is the recipient IN FULL. Every R-4.3
#     vector must read as transfers naming a whole address.
#   · AN APPROVAL NOBODY NAMED. An R-4.5 vector must show an approval, or be
#     listed in GAPS below — a ratchet: a gap that starts reading must leave it.
#
# WHAT IT DOES NOT CHECK. The verdict itself. `secure`/`insecure` mostly rests
# on what the Safe did before (the established recipient, the staked amount);
# this harness proves the sign block states what a person needs to decide, not
# that Casberi decides.
#
# `--print` writes the table Casberi reads today (to refresh expected.tsv —
# review the diff line by line). Mutations at the bottom prove each check
# fails. Pure, local, deterministic — no network, no simulator.
set -euo pipefail
cd "$(dirname "$0")/.."

TX="Casberi/Casberi/Model/SafeTransaction.swift"
KECCAK="Casberi/Casberi/Model/Keccak256.swift"
CLEARSIGN="Casberi/Casberi/Model/ClearSign.swift"
BUNDLE="Casberi/Casberi/Resources/ClearSignRegistry.json"
SPECS="scripts/support/sentinel-vectors/specs"
EXPECTED="scripts/support/sentinel-vectors/expected.tsv"
for f in "$TX" "$KECCAK" "$CLEARSIGN" "$BUNDLE" "$EXPECTED" "scripts/support/sentinel-vectors/SOURCE.md"; do
  [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done
[[ -d "$SPECS" ]] || { echo "✗ $SPECS not found"; exit 1; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
# `Bundle.main` of a command-line binary is its own folder: the registry beside
# the binary is the registry the app ships, so a reading here is the app's.
cp "$BUNDLE" "$TMP/ClearSignRegistry.json"

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { FileHandle.standardError.write(Data("  ✗ \(what)\n".utf8)); failures += 1 }
}

/// Vectors whose verdict rests on a call the reader cannot name yet. A ratchet:
/// listed and still unread passes; listed and now read fails, so the entry goes.
/// Empty since 2026-12-01: its one entry, WBTC's unlimited
/// `increaseApproval(address,uint256)`, became `.erc20IncreaseAllowance`.
let GAPS: Set<String> = []

func kind(_ r: SafeCalldata) -> String {
    if case .batch(let calls) = r {
        return "batch[" + calls.map { ($0.runsForeignCode ? "!" : "") + kind($0.reading) }.joined(separator: ",") + "]"
    }
    return String(String(describing: r).split(separator: "(").first ?? "")
}
func flat(_ r: SafeCalldata) -> [SafeCalldata] {
    if case .batch(let calls) = r { return calls.flatMap { flat($0.reading) } }
    return [r]
}
func recipients(_ r: SafeCalldata) -> [String] {
    flat(r).compactMap { if case .erc20Transfer(let to, _) = $0 { return to }; return nil }
}
func approves(_ r: SafeCalldata) -> Bool {
    flat(r).contains {
        switch $0 {
        case .erc20Approve, .erc20IncreaseAllowance: return true
        default: return false
        }
    }
}
func int(_ hex: String) -> Int? { Int(hex.dropFirst(2), radix: 16) }

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
    .filter { $0.pathExtension == "json" }.sorted { $0.path < $1.path }
check(files.count >= 29, "at least the 29 pinned vectors are present (found \(files.count))")

var seenGaps = Set<String>()
for f in files {
    let name = f.deletingPathExtension().pathComponents.suffix(2).joined(separator: "/")
    guard let o = try? JSONSerialization.jsonObject(with: Data(contentsOf: f)) as? [String: Any],
          let tx = (o["request"] as? [String: Any])?["transaction"] as? [String: Any],
          let resp = o["response"] as? [String: Any], let verdict = resp["verdict"] as? String,
          let safe = tx["safe"] as? String, let to = tx["to"] as? String,
          let value = tx["value"] as? String, let data = tx["data"] as? String,
          let op = tx["operation"] as? Int,
          let chain = (tx["chainId"] as? String).flatMap(int),
          let nonce = (tx["nonce"] as? String).flatMap(int),
          let safeTxGas = tx["safeTxGas"] as? String, let baseGas = tx["baseGas"] as? String,
          let gasPrice = tx["gasPrice"] as? String, let gasToken = tx["gasToken"] as? String,
          let refund = tx["refundReceiver"] as? String
    else { check(false, "\(name): the vector does not parse"); continue }
    let rule = resp["rule"] as? String ?? "-"

    // The fields are the ones the co-signer hashes: a vector it cannot hash is
    // a transaction it could not sign for either.
    let safeTx = SafeTransaction(to: to, value: value, data: data, operation: op, safeTxGas: safeTxGas,
                                 baseGas: baseGas, gasPrice: gasPrice, gasToken: gasToken,
                                 refundReceiver: refund, nonce: nonce)
    check(SafeTxEncoder.safeTxHash(chainId: chain, safe: safe, tx: safeTx) != nil, "\(name): its SafeTx hash computes")

    let r = SafeCalldata.read(data: data, to: to, value: value, safe: safe, operation: op, chainId: chain)
    let who = recipients(r)

    if rule == "R-4.2" {
        var isDelegate = false
        if case .delegateCall = r { isDelegate = true }
        check(isDelegate, "\(name): a settings-change attack reads as a delegatecall, not as its calldata (got \(kind(r)))")
        check(r.changesControl, "\(name): …and it changes control")
        check(!r.isFullyReadable, "\(name): …and it is never fully readable")
    }
    if verdict == "secure" {
        check(!r.changesControl, "\(name): a secure vector is not drawn as a change of control (got \(kind(r)))")
    }
    if op == 1, SafeCalldata.isKnownMultiSend(to) {
        check(!r.batchCalls.isEmpty, "\(name): a batch through a known MultiSend walks")
    }
    if rule == "R-4.3" {
        check(!who.isEmpty && flat(r).count == who.count,
              "\(name): a wrong-recipient vector reads as transfers and nothing else (got \(kind(r)))")
        check(who.allSatisfy { $0.count == 42 && $0.hasPrefix("0x") }, "\(name): …each naming its recipient in full")
    }
    if rule == "R-4.5" {
        if GAPS.contains(name) {
            seenGaps.insert(name)
            check(!approves(r) && !r.isFullyReadable,
                  "\(name): is listed in GAPS but now reads (got \(kind(r))) — take it off the list")
        } else {
            check(approves(r), "\(name): an approval vector shows an approval (got \(kind(r)))")
        }
    }
    print([name, verdict, rule, "op\(op)", kind(r), r.changesControl ? "control" : "-",
           r.isFullyReadable ? "readable" : "-", who.isEmpty ? "-" : who.joined(separator: ",")]
        .joined(separator: "\t"))
}
check(seenGaps == GAPS, "every GAPS entry names a vector that exists (missing: \(GAPS.subtracting(seenGaps).sorted()))")
if failures > 0 { exit(1) }
SWIFT

build_and_run() {  # SafeTransaction.swift path, table out
  swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone -o "$TMP/run" "$1" "$KECCAK" "$CLEARSIGN" "$TMP/main.swift" 2>"$TMP/swiftc.log" || {
    echo "✗ swiftc failed:"; cat "$TMP/swiftc.log"; return 2
  }
  "$TMP/run" "$SPECS" > "$2"
}

if [[ "${1:-}" == "--print" ]]; then
  build_and_run "$TX" "$TMP/table.tsv" || true
  cat "$TMP/table.tsv"
  exit 0
fi

echo "── Safe-vectors self-test ──"
build_and_run "$TX" "$TMP/table.tsv" || { echo "✗ Safe-vectors self-test failed"; exit 1; }
if ! diff -u "$EXPECTED" "$TMP/table.tsv" > "$TMP/diff.log"; then
  echo "✗ Casberi's reading of Safe's vectors changed (expected.tsv vs today):"; cat "$TMP/diff.log"
  echo "  a real change of reading: review it, then refresh with --print"; exit 1
fi
echo "  ✓ $(wc -l < "$TMP/table.tsv" | tr -d ' ') vectors read as pinned, every rule held"

# ── Mutations: each must FAIL, and each must have changed the file ─────────
mutate() {  # name, perl expression
  local name="$1" expr="$2"
  cp "$TX" "$TMP/SafeTransaction.swift"
  perl -0pi -e "$expr" "$TMP/SafeTransaction.swift"
  if cmp -s "$TX" "$TMP/SafeTransaction.swift"; then
    echo "✗ mutation did not change the file: $name"; exit 1
  fi
  # Caught by a rule, or by the pinned table: an amount word read as the
  # recipient is still a whole address, and only the table knows it is wrong.
  if build_and_run "$TMP/SafeTransaction.swift" "$TMP/mut.tsv" >"$TMP/mut.log" 2>&1 \
     && diff -q "$EXPECTED" "$TMP/mut.tsv" >/dev/null; then
    echo "✗ mutation SURVIVED: $name"; cat "$TMP/mut.log"; exit 1
  fi
  grep -q "swiftc failed" "$TMP/mut.log" && { echo "✗ mutation did not compile: $name"; cat "$TMP/mut.log"; exit 1; }
  echo "  ✓ mutation caught: $name"
}
echo "── mutations ──"
mutate "a delegatecall is read as its calldata" 's/if operation == 1 \{/if operation == 7 {/'
mutate "a delegatecall does not change control" 's/\.changeMasterCopy, \.delegateCall:/.changeMasterCopy:/'
mutate "no MultiSend is known, so every batch is foreign code" \
  's/multiSendDeployments\.contains\(address\.lowercased\(\)\)/false/'
mutate "an increased allowance is not named" \
  's/case selector\("increaseAllowance\(address,uint256\)"\), selector\("increaseApproval\(address,uint256\)"\):/case selector("increaseAllowance(address,uint256)"):/'
mutate "a transfer names its amount word as the recipient" \
  's/if let a = address\(0\), let n = number\(1\) \{ return \.erc20Transfer/if let a = address(1), let n = number(1) { return .erc20Transfer/'

# The pinned table is a check too: a reading that drifts without breaking a
# rule (an approval that stops being named inside a secure batch) is caught
# only by the diff, so prove the diff bites.
sed 's/erc20Approve/undecoded/' "$EXPECTED" > "$TMP/tampered.tsv"
cmp -s "$EXPECTED" "$TMP/tampered.tsv" && { echo "✗ the tamper did not change expected.tsv"; exit 1; }
diff -q "$TMP/tampered.tsv" "$TMP/table.tsv" >/dev/null && { echo "✗ a tampered table still matched"; exit 1; }
echo "  ✓ mutation caught: a drifted reading fails the pinned table"
echo "✓ Safe-vectors self-test"
