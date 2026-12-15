#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# recovery-phrase-selftest.sh — Export keys' recovery phrase (2026-12-08).
#
# Export keys shows Railgun's wallet as 24 words. A wrong word is a phrase
# that opens an empty wallet somewhere else while the money stays where it
# was, and nobody finds out until they need it. So:
#   - `RecoveryPhrase.words` is held to BIP-39's own test vectors (trezor's
#     vectors.json: 128 and 256 bits, zeros, 0x7f, 0x80, 0xff, a random one),
#     and refuses a length BIP-39 does not name;
#   - the word list still carries its 2,048 in the list's order;
# and it asserts the USE: the phrase shown is made from the same 32 bytes the
# engine opens the wallet with, the engine makes its phrase from that entropy
# the standard way, the device owner is asked before the root is read, and
# no root is made just to export. Mutations prove the vectors bite, each
# checked to have CHANGED the source.
set -euo pipefail
cd "$(dirname "$0")/.."
PHRASE="Casberi/Casberi/Model/RecoveryPhrase.swift"
LIST="Casberi/Casberi/Model/SecretScanWordlist.swift"
POCKET="Casberi/Casberi/Model/RailgunPocket.swift"
PAGE="Casberi/Casberi/Screens/MoveExportKey.swift"
ENGJS="tools/railgun-engine/src/engine.js"
for f in "$PHRASE" "$LIST" "$POCKET" "$PAGE" "$ENGJS"; do
    [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done
echo "recovery-phrase self-test"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation

func bytes(_ hex: String) -> [UInt8] {
    var out: [UInt8] = []; var i = hex.startIndex
    while i < hex.endIndex { let j = hex.index(i, offsetBy: 2); out.append(UInt8(hex[i..<j], radix: 16)!); i = j }
    return out
}
var failed = false
func expect(_ hex: String, _ phrase: String) {
    let got = RecoveryPhrase.words(entropy: bytes(hex))?.joined(separator: " ")
    if got != phrase { print("✗ \(hex.prefix(16))…: \(got ?? "nil")"); failed = true }
}
func rep(_ byte: String, _ n: Int) -> String { String(repeating: byte, count: n) }
func words(_ w: String, _ n: Int, _ last: String) -> String { (Array(repeating: w, count: n) + [last]).joined(separator: " ") }

expect(rep("00", 16), words("abandon", 11, "about"))
expect(rep("00", 32), words("abandon", 23, "art"))
expect(rep("ff", 16), words("zoo", 11, "wrong"))
expect(rep("ff", 32), words("zoo", 23, "vote"))
expect(rep("7f", 32), "legal winner thank year wave sausage worth useful legal winner thank year wave sausage worth useful legal winner thank year wave sausage worth title")
expect(rep("80", 32), "letter advice cage absurd amount doctor acoustic avoid letter advice cage absurd amount doctor acoustic avoid letter advice cage absurd amount doctor acoustic bless")
expect("68a79eaca2324873eacc50cb9c6eca8cc68ea5d936f98787c60c7ebc74e6ce7c",
       "hamster diagram private dutch cause delay private meat slide toddler razor book happy fancy gospel tennis maple dilemma loan word shrug inflict delay length")
expect("9e885d952ad362caeb4efe34a8e91bd2", "ozone drill grab fiber curtain grace pudding thank cruise elder eight picnic")
for n in [0, 15, 17, 31, 33, 64] where RecoveryPhrase.words(entropy: [UInt8](repeating: 1, count: n)) != nil {
    print("✗ \(n) bytes made a phrase"); failed = true
}
if RecoveryPhrase.words(entropy: bytes(rep("00", 32)), list: ["one"]) != nil { print("✗ a short list made a phrase"); failed = true }
let list = SecretScanWordlist.ordered
if list.count != 2048 || list.first != "abandon" || list.last != "zoo" || list[1024] != "length" || Set(list).count != 2048 {
    print("✗ the word list is not BIP-39's 2,048 in order"); failed = true
}
exit(failed ? 1 : 0)
SWIFT

compile_and_run() {
    swiftc -O "$1" "$2" "$TMP/main.swift" -o "$TMP/run" 2> "$TMP/err" || { head -20 "$TMP/err"; return 2; }
    "$TMP/run"
}
compile_and_run "$PHRASE" "$LIST" || { echo "✗ the recovery phrase fails BIP-39's vectors"; exit 1; }
echo "  ok   BIP-39's vectors at 128 and 256 bits, other lengths refused, 2,048 words in order"

use() { grep -qF -- "$2" "$1" || { echo "✗ $3"; exit 1; } }
body() { awk '/static func exportPhrases\(reason: String\)/,/^    }$/' "$POCKET"; }
body | grep -qF 'PrivateRoot.derive(root, .railgunWallet)' || { echo "✗ the phrase shown is not made from the wallet's own entropy"; exit 1; }
use "$POCKET" 'guard var entropy = PrivateRoot.derive(root, .railgunWallet),' "the wallet is no longer opened from the entropy the phrase is made of"
use "$ENGJS" 'p.entropy ? Mnemonic.fromEntropy(p.entropy).phrase' "the engine no longer makes its phrase from the entropy the standard way"
body | grep -qF 'guard let id = PrivateRootKey.currentID else { throw Failure.noRoot }' || { echo "✗ exporting can make a root"; exit 1; }
! body | grep -qF 'ensure()' || { echo "✗ exporting can make a root"; exit 1; }
[[ $(body | grep -n 'PrivateRootKey.unlock(reason: reason)' | cut -d: -f1) -lt $(body | grep -n 'PrivateRootKey.root(id)' | cut -d: -f1) ]] \
    || { echo "✗ the root is read before the device owner is asked"; exit 1; }
use "$PAGE" 'let all = try await RailgunPocket.exportPhrases(reason:' "the page no longer takes its words from the pocket"
body | grep -qF '.filter { $0 != id && UserDefaults.standard.string(forKey: walletKey($0)) != nil }' \
    || { echo "✗ a wallet opened under a second root is no longer exported"; exit 1; }
use "$PAGE" 'DSPasteboard.copySensitive(words.joined(separator: " "))' "the phrase is no longer copied as a sensitive item"
echo "  ok   the wallet's own entropy, the engine's phrase, the owner asked first, no root made"

mutate() {
    local name="$1" perl_expr="$2"
    cp "$PHRASE" "$TMP/mut.swift"
    perl -0pi -e "$perl_expr" "$TMP/mut.swift"
    if cmp -s "$PHRASE" "$TMP/mut.swift"; then echo "✗ mutation did not apply: $name"; exit 1; fi
    local ok
    ok=$(compile_and_run "$TMP/mut.swift" "$LIST" >/dev/null 2>&1 && echo y || echo n)
    [[ "$ok" == n ]] || { echo "✗ SURVIVED  $name"; exit 1; }
    echo "  ok   catches  $name"
}
mutate "no checksum" 's/entropy \+ Array\(SHA256\.hash\(data: Data\(entropy\)\)\)/entropy + [UInt8](repeating: 0, count: 32)/'
mutate "bits read low to high" 's/7 - UInt8\(bit % 8\)/UInt8(bit % 8)/'
mutate "ten-bit words" 's/\(word \* 11\)\.\.<\(word \* 11 \+ 11\)/(word * 11)..<(word * 11 + 10)/'
mutate "a word short" 's/\(entropy\.count \* 8 \+ checksumBits\) \/ 11/(entropy.count * 8) \/ 11/'
mutate "any length" 's/\[16, 20, 24, 28, 32\]\.contains\(entropy\.count\)/entropy.count > 0/'
echo "recovery-phrase self-test passed"
