#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# The EIP-191 (`personal_sign`) digest a sign-in message is signed and checked
# under (Shield's sign-in, prd §1720):
#
#   Casberi/Casberi/Model/PersonalSign.swift   compiled WHOLE and unmodified
#   Casberi/Casberi/Model/Keccak256.swift      compiled WHOLE and unmodified
#
# The preamble takes the BYTE count, not the character count: ASCII hides the
# difference until the first non-ASCII message. Checked against an independent
# keccak (`scripts/support/keccak.py`), never against our own.
set -euo pipefail
cd "$(dirname "$0")/.."

SIGN="Casberi/Casberi/Model/PersonalSign.swift"
KECCAK="Casberi/Casberi/Model/Keccak256.swift"
for f in "$SIGN" "$KECCAK"; do
  [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done

TMP=$(mktemp -d /tmp/personal-sign-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

python3 - "$TMP" <<'PY'
import sys, os
sys.path.insert(0, os.path.join(os.getcwd(), "scripts", "support"))
from keccak import keccak256  # vendored, self-proving

def eip191(message: str) -> str:
    body = message.encode("utf-8")
    prefix = b"\x19Ethereum Signed Message:\n" + str(len(body)).encode()
    return keccak256(prefix + body).hex()

cases = [
    "Qwen/Qwen3.8-27B:aa:bb",
    "aa:bb",
    # Non-ASCII on purpose: the byte count and the character count differ here
    # (the em dash is 3 bytes), which is the one input that tells a correct
    # preamble from a plausible one.
    "modèle—x:aa:bb",
]
with open(os.path.join(sys.argv[1], "digests.txt"), "w") as out:
    for c in cases:
        out.write(f"{c}\t{eip191(c)}\n")
print("  · independent digests computed for", len(cases), "lines")
PY

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation

var failures = 0
var checked = 0
let digestFile = CommandLine.arguments[1]
let lines = (try? String(contentsOfFile: digestFile, encoding: .utf8)) ?? ""
for line in lines.split(separator: "\n") {
    let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)
    guard parts.count == 2 else { continue }
    let ours = Keccak256.hexString(PersonalSign.digest(parts[0]))
    if ours != parts[1] {
        failures += 1
        print("✗ EIP-191 digest of \"\(parts[0])\": ours \(ours), theirs \(parts[1])")
    }
    checked += 1
}
if checked != 3 { failures += 1; print("✗ all three independent digests were compared — got \(checked)") }
if failures > 0 { exit(1) }
print("✓ personal-sign-selftest: all checks passed")
SWIFT

swiftc -O -o "$TMP/run" "$SIGN" "$KECCAK" "$TMP/main.swift" 2>&1 | grep -v "^$" || true
[[ -x "$TMP/run" ]] || { echo "✗ harness did not compile"; exit 1; }
"$TMP/run" "$TMP/digests.txt"
