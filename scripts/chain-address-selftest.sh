#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Chain-specific addresses in Send's To (2026-12-06, `ChainAddress`), compiled
# AS SHIPPED with the Keccak it hashes with. ERC-7828's own example checksum
# (`0xFe89…44b7@eip155:1#80B12379`) must verify, a wrong one must not, labels
# and CAIP-2 chains must name their ids, ERC-7831's colon form must parse, and
# a zk.money `@tag`, a mail address or a bare name must NOT read as one. Then
# each rule is broken on a copy and the run must fail.

set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/ChainAddress.swift"
KEC="Casberi/Casberi/Model/Keccak256.swift"
for f in "$SRC" "$KEC"; do [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }; done

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { failures += 1; print("  ✗ \(what)") } }

let spec = ChainAddress.parse("0xFe89cc7aBB2C4183683ab71653C4cdc9B02D44b7@eip155:1#80B12379")
check(spec?.chainId == 1 && spec?.checksumOK == true, "ERC-7828's own example verifies (got \(String(describing: spec)))")
check(spec?.recipient == "0xFe89cc7aBB2C4183683ab71653C4cdc9B02D44b7", "the address is what To keeps")
check(ChainAddress.parse("0xFe89cc7aBB2C4183683ab71653C4cdc9B02D44b7@eip155:8453#80B12379")?.checksumOK == false,
      "the same checksum on another chain is a mismatch")
check(ChainAddress.parse("0xFe89cc7aBB2C4183683ab71653C4cdc9B02D44b7@base")?.chainId == 8453, "a label names its chain")
check(ChainAddress.parse("alice.eth@base")?.recipient == "alice.eth", "a name keeps its name")
check(ChainAddress.parse("alice.eth@Robinhood")?.chainId == 4663, "labels are read in any case")
check(ChainAddress.parse("alice.eth@solana") == nil, "an unknown label is not a chain address")
check(ChainAddress.parse("alice.eth@eip155:42161")?.chainId == 42161, "a CAIP-2 chain any id")
check(ChainAddress.parse("(example.eth:optimism)")?.chainId == 10, "ERC-7831 in parentheses")
check(ChainAddress.parse("6A10161835a36302BfD39bDA9B44f5734442234e:ethereum:1")?.recipient
      == "0x6A10161835a36302BfD39bDA9B44f5734442234e", "ERC-7831's bare hex takes its 0x")
check(ChainAddress.parse("example.eth:base:11155111") == nil, "a root other than Ethereum is refused")
check(ChainAddress.parse("@bob") == nil, "a zk.money @tag is not a chain address")
check(ChainAddress.parse("@bob.zk.money") == nil, "an @tag with its suffix is not one either")
check(ChainAddress.parse("@bob.zk.money@base") == nil, "an @tag is never the recipient part")
check(ChainAddress.parse("ana@gmail.com") == nil, "a mail address is not one")
check(ChainAddress.parse("alice.eth") == nil, "a bare name is not one")
check(ChainAddress.parse("0x1234@base") == nil, "a short hex is not an address")

if failures > 0 { print("chain-address-selftest: ✗ \(failures) failed"); exit(1) }
print("chain-address-selftest: OK")
SWIFT

run() {
  swiftc -O -module-name ChainAddressTest -o "$TMP/bin" "$1" "$KEC" "$TMP/main.swift" 2>"$TMP/build.log" || {
    echo "✗ compile failed"; cat "$TMP/build.log"; return 2; }
  "$TMP/bin"
}

run "$SRC"

mutate() {  # $1 description, $2 old, $3 new
  python3 -I - "$SRC" "$TMP/mut.swift" "$2" "$3" <<'PY'
import sys
src, dst, old, new = sys.argv[1:5]
s = open(src).read()
assert old in s, f"mutation anchor missing: {old}"
open(dst, "w").write(s.replace(old, new, 1))
PY
  if run "$TMP/mut.swift" >/dev/null 2>&1; then echo "✗ mutation survived: $1"; exit 1; fi
}
mutate "checksum drops the chain reference" '[0x00, 0x00, UInt8(ref.count)] + ref +' '[0x00, 0x00, UInt8(ref.count)] +'
mutate "checksum never compared" 'written.uppercased() == checksum(address: recipient, chainId: id)' 'true'
mutate "an @ allowed in the recipient" '!s.contains(":") && !s.contains("@")' '!s.contains(":")'
mutate "any label accepted" 'return labels[c]' 'return labels[c] ?? 1'
mutate "7831 hex keeps no 0x" 'local = "0x" + local' 'local = local'

echo "chain-address-selftest: OK — assertions pass and every mutation is caught."
