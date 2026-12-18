#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Bundler-tally self-test (2026-12-08) — how often a public bundler turns a
# send away, counted on the phone:
#
#   Casberi/Casberi/Model/BundlerTally.swift   compiled WHOLE and unmodified
#   Casberi/Casberi/Model/DefaultsWrite.swift  its one way to the disk
#
# WHY A HARNESS. The count decides whether the account stays on a keyless
# bundler, and every way it can be wrong is silent:
#
#   • AN OPERATION'S OWN REFUSAL COUNTED. An AA code or a bad signature is
#     the bundler working; counted, every mistyped send reads as an outage.
#   • A PRICING CALL OR A RECEIPT COUNTED. A send polls its receipt dozens of
#     times; counted, the share is diluted to nothing.
#   • AN ANSWER COUNTED AS A REFUSAL, or a silence as an answer.
#   • THE THRESHOLD TRIPPED ON THREE SENDS, one of them refused.
#   • THE CALL SITE GONE. `YourAccountChain.bundler` no longer records.
#
# Pure, local, deterministic — no network, no simulator, no key.
set -euo pipefail
cd "$(dirname "$0")/.."

TALLY="Casberi/Casberi/Model/BundlerTally.swift"
WRITE="Casberi/Casberi/Model/DefaultsWrite.swift"
CHAIN="Casberi/Casberi/Model/YourAccountChain.swift"
for f in "$TALLY" "$WRITE" "$CHAIN"; do
  [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done

TMP=$(mktemp -d /tmp/bundler-tally-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { print("  ✗ \(what)"); failures += 1 }
}

// --- what is a refusal ---------------------------------------------------------
check(!BundlerTally.isRefusal(answered: true, error: nil), "an answer is not a refusal")
check(BundlerTally.isRefusal(answered: false, error: nil), "silence is a refusal")
check(BundlerTally.isRefusal(answered: false, error: "HTTP 429"), "a rate limit is a refusal")
check(BundlerTally.isRefusal(answered: false, error: "HTTP 503"), "a 5xx is a refusal")
check(!BundlerTally.isRefusal(answered: false, error: "AA21 didn't pay prefund"), "an AA code is the operation's, not the bundler's")
check(!BundlerTally.isRefusal(answered: false, error: "Invalid Signature"), "a bad signature is the operation's")

// --- the count -----------------------------------------------------------------
var t: [String: BundlerTally.Count] = [:]
t = BundlerTally.adding(t, host: "a", refused: false)
t = BundlerTally.adding(t, host: "a", refused: true)
t = BundlerTally.adding(t, host: "b", refused: false)
check(t["a"] == .init(asked: 2, refused: 1), "asked and refused both count — got \(String(describing: t["a"]))")
check(t["b"] == .init(asked: 1, refused: 0), "a second bundler has its own count")

// --- the threshold -------------------------------------------------------------
check(!BundlerTally.pastOneInHundred(.init(asked: 3, refused: 1)), "three sends say nothing")
check(!BundlerTally.pastOneInHundred(.init(asked: 200, refused: 1)), "1 in 200 is under")
check(BundlerTally.pastOneInHundred(.init(asked: 100, refused: 1)), "1 in 100 is the line")
check(BundlerTally.pastOneInHundred(.init(asked: 250, refused: 9)), "over the line")

// --- lines ---------------------------------------------------------------------
let lines = BundlerTally.lines(["small": .init(asked: 2, refused: 0), "big": .init(asked: 100, refused: 2)])
check(lines == ["big · 100 sends · 2 refused · past 1 in 100", "small · 2 sends · 0 refused"], "busiest first — got \(lines)")

// --- only a send is recorded ---------------------------------------------------
let suite = "bundler-tally-selftest.\(UUID().uuidString)"
let d = UserDefaults(suiteName: suite)!
BundlerTally.record(url: "https://public.pimlico.io/v2/1/rpc", method: "eth_estimateUserOperationGas", answered: false, error: nil, in: d)
BundlerTally.record(url: "https://public.pimlico.io/v2/1/rpc", method: "eth_getUserOperationReceipt", answered: true, error: nil, in: d)
check(BundlerTally.snapshot(in: d).isEmpty, "pricing and receipts are not sends")
BundlerTally.record(url: "https://public.pimlico.io/v2/1/rpc", method: BundlerTally.sendMethod, answered: false, error: "HTTP 429", in: d)
BundlerTally.record(url: "https://public.pimlico.io/v2/1/rpc", method: BundlerTally.sendMethod, answered: true, error: nil, in: d)
BundlerTally.record(url: "not a url", method: BundlerTally.sendMethod, answered: true, error: nil, in: d)
check(BundlerTally.snapshot(in: d) == ["public.pimlico.io": .init(asked: 2, refused: 1)],
      "a send is counted by host — got \(BundlerTally.snapshot(in: d))")
d.removePersistentDomain(forName: suite)

if failures > 0 { print("✗ bundler-tally-selftest: \(failures) failure(s)"); exit(1) }
SWIFT

swiftc -O -o "$TMP/run" "$TALLY" "$WRITE" "$TMP/main.swift" 2>"$TMP/build.log" \
  || { cat "$TMP/build.log"; echo "✗ bundler-tally-selftest did not compile"; exit 1; }
"$TMP/run"

# --- drift guard: the bundler call records, and stops on the same rule ---------
body=$(awk '/static func bundler\(_ net: Network/,/^    }$/' "$CHAIN")
[[ -n "$body" ]] || { echo "✗ could not find bundler(_:_:_:) in $CHAIN"; exit 1; }
echo "$body" | grep -q 'BundlerTally.record(url: url, method: method' \
  || { echo "✗ a send no longer records its bundler's answer — the refusal count stands still"; exit 1; }
echo "$body" | grep -q 'BundlerTally.isOperations(error)' \
  || { echo "✗ the bundler loop and the tally disagree on what an operation's own refusal is"; exit 1; }

# --- the estimate is raced and bounded, and the preview has one deadline -----
# (2026-12-18: a swap sat on "Checking" for minutes while the estimate waited
# a minute a circuit at each bundler in turn.)
est=$(awk '/static func estimate\(_ net: Network/,/^    }$/' "$CHAIN")
[[ -n "$est" ]] || { echo "✗ could not find estimate(_:_:_:) in $CHAIN"; exit 1; }
echo "$est" | grep -q 'BundlerTally.record(url: url, method: method' \
  || { echo "✗ the raced estimate no longer records each bundler's answer"; exit 1; }
echo "$est" | grep -q 'BundlerTally.isOperations(error)' \
  || { echo "✗ the raced estimate no longer takes an operation's own refusal as the answer"; exit 1; }
echo "$est" | grep -q 'wait: 25' \
  || { echo "✗ the estimate lost its bound: each circuit would wait the minute again"; exit 1; }
PREVIEW="Casberi/Casberi/Model/YourAccountChain+Preview.swift"
grep -q 'await deadline(previewDeadline)' "$PREVIEW" \
  || { echo "✗ the preview lost its deadline: a slow read leaves Move on Checking with nothing said"; exit 1; }

echo "✓ bundler-tally-selftest passed"
