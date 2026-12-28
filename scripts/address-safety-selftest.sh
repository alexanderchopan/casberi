#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Casberi address-safety self-test — verifies the SHIPPED
# Casberi/Casberi/Model/AddressSafety.swift by compiling the ACTUAL source
# file with a test driver appended, never a duplicated copy.
#
# Why this exists rather than a sim check: both functions here are pure, and
# both fail SILENTLY and WRONGLY when they drift. A checksum check that
# answers `unavailable` for everything simply never warns; a lookalike test
# with a mis-shaped display key finds nothing. Neither shows up on screen,
# because "no warning" is the normal, correct, overwhelmingly common result.
# The only way to know they work is to feed them a case that MUST warn.
#
# Pure, local, deterministic — no network. Exit non-zero on failure.
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/AddressSafety.swift"
KECCAK="Casberi/Casberi/Model/Keccak256.swift"
for f in "$SRC" "$KECCAK"; do
  [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done

# --- drift guards -----------------------------------------------------------
# AddressSafety leans on three one-line helpers that live in files too big to
# compile standalone here (ENS/SNS both carry resolvers; WalletStore is an
# @Observable store). They're shimmed below — so these guards fail the run if
# the shipped originals ever stop matching what the shim mirrors. A shim that
# silently disagrees with production would make this whole harness a liar.
grep -q '        AddressTail.short(address)$' \
  Casberi/Casberi/Model/WalletStore.swift \
  || { echo "✗ WalletStore.shortAddress no longer delegates to AddressTail — update the shim in $0"; exit 1; }
grep -q 'if name == "…\\(address.suffix(4))" { return true }' \
  Casberi/Casberi/Model/WalletStore.swift \
  || { echo "✗ WalletStore.isAutoName lost the …-four form — books on disk hold it; update the shim in $0"; exit 1; }
grep -q 'return name == "\\(address.prefix(6))…\\(address.suffix(4))"' \
  Casberi/Casberi/Model/WalletStore.swift \
  || { echo "✗ WalletStore.isAutoName lost the legacy form — books on disk hold it; update the shim in $0"; exit 1; }
grep -q 'guard t.hasPrefix("0x"), t.count == 42 else { return false }' \
  Casberi/Casberi/Model/ENS.swift \
  || { echo "✗ ENS.isHexAddress changed shape — update the shim in $0"; exit 1; }
grep -q 'guard (32...44).contains(t.count) else { return false }' \
  Casberi/Casberi/Model/SNS.swift \
  || { echo "✗ SNS.isAddress changed shape — update the shim in $0"; exit 1; }

TMP=$(mktemp /tmp/address-safety-selftest.XXXXXX).swift
trap 'rm -f "$TMP"' EXIT

# The shipped shortener itself, then the shims mirroring the
# one-liners the guards above pin.
cat Casberi/Shared/AddressTail.swift > "$TMP"
cat >> "$TMP" <<'SWIFT'

enum WalletStore {
    static func shortAddress(_ address: String) -> String {
        AddressTail.short(address)
    }
    static func isAutoName(_ name: String, for address: String) -> Bool {
        guard !name.isEmpty else { return false }
        if name == shortAddress(address) { return true }
        guard address.count > 12 else { return false }
        if name == "…\(address.suffix(4))" { return true }
        return name == "\(address.prefix(6))…\(address.suffix(4))"
    }
}
enum ENS {
    static func isHexAddress(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard t.hasPrefix("0x"), t.count == 42 else { return false }
        return t.dropFirst(2).allSatisfy { $0.isHexDigit }
    }
}
enum SNS {
    private static let base58 = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
    static func isAddress(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (32...44).contains(t.count) else { return false }
        return t.allSatisfy { base58.contains($0) }
    }
}
/// Only `isAddress` is reached from AddressSafety; a Bitcoin address is
/// base58/bech32 shaped and the real validator is exercised in the app.
enum BitcoinAddress {
    static func isAddress(_ address: String) -> Bool {
        let t = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return t.hasPrefix("bc1") || t.hasPrefix("1") || t.hasPrefix("3")
    }
}
SWIFT

# Two shipped rules, taken from their files as they are: a name made to read as
# another, and a "sent" row to a look-alike.
python3 - >> "$TMP" <<'PY' || { echo "✗ a rule this harness takes from its file changed shape"; exit 1; }
import re
ens=open("Casberi/Casberi/Model/ENS.swift").read()
a=ens.index("    static func isDisguised(_ name"); b=ens.index("    /// Resolves an ENS name to its")
print("extension ENS {\n"+ens[a:b]+"}")
s=open("Casberi/Casberi/Model/WalletSafety.swift").read()
def fn(head):
    i=s.index(head); return s[i:s.index("\n    }\n",i)+7]
print("enum WalletSafety {\n"+fn("    private static func isFuzzyMatch(")+fn("    static func isSentToLookalike(")+"}")
PY

cat "$KECCAK" >> "$TMP"
cat "$SRC" >> "$TMP"

cat >> "$TMP" <<'SWIFT'

// --- self-test driver (appended by scripts/address-safety-selftest.sh) ---
var failures = 0
func expect(_ label: String, _ got: String, _ want: String) {
    if got == want { print("  \u{2713} \(label)") }
    else { print("  \u{2717} \(label): got \(got) want \(want)"); failures += 1 }
}
func verdict(_ a: String) -> String {
    switch AddressSafety.checksum(a) {
    case .verified: return "verified"
    case .failed: return "failed"
    case .unavailable: return "unavailable"
    }
}
func look(_ a: String, _ b: String) -> String { AddressSafety.isLookalike(a, b) ? "yes" : "no" }

print("Checksum:")
// The EIP-55 spec's own vector, correctly cased.
expect("correctly checksummed address verifies",
       verdict("0x5aAeb6053F3E94C9b9A09f33669435E7Ef1BeAed"), "verified")
// The SAME address with ONE letter's case flipped — a transcription error,
// and the entire reason this check exists.
expect("one flipped character fails",
       verdict("0x5aAeb6053F3E94C9b9A09f33669435E7Ef1BeAeD"), "failed")
// The common case: no case variation carries no checksum. Must be silent,
// NOT a warning — most pasted addresses look like this.
expect("all-lowercase is unavailable, never failed",
       verdict("0x5aaeb6053f3e94c9b9a09f33669435e7ef1beaed"), "unavailable")
expect("all-uppercase is unavailable (indistinguishable from shouting)",
       verdict("0x5AAEB6053F3E94C9B9A09F33669435E7EF1BEAED"), "unavailable")
expect("a Solana address has no EIP-55 to check",
       verdict("9WzDXwBbmkg8ZTbNMqUxvQRAyrZzDsGYdLVL9zYtAWWM"), "unavailable")
expect("a name has no EIP-55 to check", verdict("vitalik.eth"), "unavailable")
expect("empty input is unavailable", verdict(""), "unavailable")

// AN ADDRESS COPIED OFF A PICTURE: a tester copied Receive's
// one-time address out of a screenshot, gaps and all, maybe a zero read as O.
print("Read off a picture:")
let shot = "0xDa9188D16C757b91A6896545e948Bb7fDF770D58"
func mend(_ s: String) -> String { AddressSafety.pasted(s) ?? "nil" }
expect("the gaps come out", mend("0x Da918 8D16C 757b9 1A689 6545e 948Bb 7fDF7 70D58"), shot)
expect("a line break between the two rows comes out", mend("0x Da918 8D16C 757b9 1A689\n6545e 948Bb 7fDF7 70D58"), shot)
expect("an O read for a zero is a zero", mend("Ox Da918 8D16C 757b9 1A689 6545e 948Bb 7fDF7 7OD58"), shot)
expect("a clean address needs no mending", mend(shot), "nil")
expect("a misread the checksum catches is refused",
       mend("0x da918 8D16C 757b9 1A689 6545e 948Bb 7fDF7 70D58"), "nil")
expect("a lowercase address with gaps carries no checksum and is mended",
       mend("0x da918 8d16c 757b9 1a689 6545e 948bb 7fdf7 70d58"), shot.lowercased())
expect("a name with a space is not an address", mend("Alex Palmer"), "nil")
expect("one character short is not an address", mend("0x Da918 8D16C 757b9 1A689 6545e 948Bb 7fDF7 70D5"), "nil")

print("Lookalikes:")
// THE ATTACK: the last four hex digits match, everything before differs.
// Both shorten to ...eAed, which is all any screen in the app shows. (These
// vectors also share their first four, which the pre-2026-08-12 head-and-tail
// form needed; tail-only makes the head irrelevant, so the collision below is
// now decided by the four characters the person can actually see.)
let real  = "0x5aaeb6053f3e94c9b9a09f33669435e7ef1beaed"
let fake  = "0x5aaeb0000000000000000000000000000f1beaed"
expect("a poisoned twin is caught", look(real, fake), "yes")
expect("…and the check is symmetric", look(fake, real), "yes")
expect("display forms really do collide",
       (AddressSafety.displayForm(real) ?? "?") + "==" + (AddressSafety.displayForm(fake) ?? "?"),
       "...eaed==...eaed")
// The false positive that would matter most: an address against ITSELF in
// checksummed form. EIP-55 case is a checksum, not identity — warning here
// would fire on every wallet in the book.
expect("an address is not its own lookalike (checksummed form)",
       look(real, "0x5aAeb6053F3E94C9b9A09f33669435E7Ef1BeAed"), "no")
expect("an address is not its own lookalike (identical)", look(real, real), "no")
expect("unrelated addresses don't collide",
       look(real, "0xd1220a0cf47c7b9be7a2e6ba89f429762e7b9adb"), "no")
// Base58 case IS identity — two Solana addresses differing only by case in
// the MIDDLE are DIFFERENT wallets that print the same, so this is a real
// collision, not a folding artifact. (The difference has to sit in the
// hidden middle: a first draft of this vector varied the last character,
// which every screen shows, and the harness correctly said "no".)
let sol     = "9WzDXwBbmkg8ZTbNMqUxvQRAyrZzDsGYdLVL9zYtAWWM"
let solTwin = "9WzDXwBbmkg8ZTbNMqUxvqRAyrZzDsGYdLVL9zYtAWWM"
expect("Solana twins collide too", look(sol, solTwin), "yes")
// The per-family asymmetry stated directly: hex folds case (EIP-55 case is
// a checksum), base58 does not (its case IS identity, and folding it would
// merge two different wallets). That `solTwin` above collides at all is the
// proof base58 isn't folded — folded, it would be the same address and the
// answer would be "no".
expect("hex display folds case",
       AddressSafety.displayForm("0x5aAeb6053F3E94C9b9A09f33669435E7Ef1BeAed") ?? "nil",
       "...eaed")
expect("base58 display keeps case", AddressSafety.displayForm(sol) ?? "nil", "...AWWM")
// Names are excluded: two long names sharing a truncation aren't an attack.
expect("names are never lookalikes",
       look("supercalifragilistic1.eth", "supercalifragilistic2.eth"), "no")
expect("a name has no display form",
       AddressSafety.displayForm("vitalik.eth") ?? "nil", "nil")
// Short strings can't hide anything — shortAddress passes them through.
expect("short strings don't collide", look("0xabc", "0xdef"), "no")

// THE ONE TRUNCATION RULE, AND ITS AMENDMENT REVERSED (2026-08-12 "…XXXX
// only, i don't want double truncation" → 2026-08-26 "only last four digits no
// ellipsis" → 2026-08-27, back to the ellipsis).
//
// The original ruling was about the CASCADE — `0xd889…de…`, an ellipsis
// arriving twice because two layers each truncated — and that half is
// untouched and is what the count assertion below still proves. What changed
// is the leading mark: under a face in a rail there is no sentence for the
// four characters to be a fragment OF, so the ellipsis says "something was
// cut" where nothing was cut from, and costs a sixth of a 66pt slot to do it.
//
// 2026-10-26: the mark is THREE ASCII DOTS, `...eaed`, and the
// `…` character is gone from every short form.
//
// Asserted on the SHAPE rather than on a fixture string, so it cannot be
// satisfied by a lucky vector: the dots once, four characters, no `…`
// anywhere — which still catches the cascade the first ruling was written
// against.
print("Truncation shape:")
for a in [real, sol, "0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045"] {
    let short = WalletStore.shortAddress(a)
    expect("no head on \(a.prefix(6))", short.hasPrefix("...") ? "yes" : "no", "yes")
    expect("the dots ONCE on \(a.prefix(6))",
           String(short.components(separatedBy: "...").count - 1), "1")
    expect("no … character on \(a.prefix(6))", short.contains("…") ? "yes" : "no", "no")
    expect("four characters after them on \(a.prefix(6))", String(short.dropFirst(3).count), "4")
    expect("it is the TAIL on \(a.prefix(6))", String(short.dropFirst(3)), String(a.suffix(4)))
}

// THE MIGRATION. The short form is persisted as a placeholder name by
// `WalletStore.add`, so every book written before the ruling above holds the
// head-and-tail spelling. Three callers ask "did the person choose this name,
// or did we generate it?" — and if the legacy form stops answering yes, a
// placeholder starts reading as a chosen name: the book's merge keeps it over
// a real ENS name, and `CounterpartyRetitle` pushes a hash into a title.
print("Auto-name recognition:")
expect("the current form is an auto-name",
       WalletStore.isAutoName("...eaed", for: real) ? "yes" : "no", "yes")
expect("the …-four form (to 2026-10-26) is still an auto-name",
       WalletStore.isAutoName("…eaed", for: real) ? "yes" : "no", "yes")
expect("the LEGACY form is still an auto-name",
       WalletStore.isAutoName("0x5aae…eaed", for: real) ? "yes" : "no", "yes")
expect("a name the person typed is not",
       WalletStore.isAutoName("Main", for: real) ? "yes" : "no", "no")
expect("another address's short form is not",
       WalletStore.isAutoName("...AWWM", for: real) ? "yes" : "no", "no")
expect("empty is not an auto-name",
       WalletStore.isAutoName("", for: real) ? "yes" : "no", "no")

print("Names made to read as another:")
for n in ["vitalik.eth", "Vitalik.eth", "münchen.eth", "❤️.eth", "👨\u{200D}👩\u{200D}👧.eth", "1\u{FE0F}\u{20E3}.eth", "🏴\u{E0067}\u{E0062}\u{E007F}.eth",
          "россия.eth", "κόσμος.eth", "日本.eth", "ㅋㅋㅋ.eth", "สวัสดีคำ.eth", "नमस्ते.eth", "app.casberi.gwei"] {
    expect("\(n) is a name", ENS.isDisguised(n) ? "disguised" : "a name", "a name")
}
for (n, why) in [("v\u{456}talik.eth", "a Cyrillic letter among Latin"), ("\u{440}\u{430}\u{443}.eth", "wholly Cyrillic, drawn as Latin"),
                 ("\u{3BF}\u{3BD}\u{3BF}.eth", "wholly Greek, drawn as Latin"), ("vit\u{AD}alik.eth", "a soft hyphen"),
                 ("vitalik\u{2064}.gwei", "an invisible plus"), ("vit\u{200D}alik.eth", "a joiner outside an emoji"),
                 ("vit\u{3164}.eth", "a blank Hangul filler"), ("vitalik\u{E0067}.eth", "a tag outside a flag"),
                 ("v\u{131}talik.eth", "a dotless i"), ("\u{261}as.eth", "a phonetic g"), ("\u{FF56}italik.eth", "a full-width v"),
                 ("1\u{FE0F}2.eth", "an emoji style on a figure"), ("x\u{202E}y.eth", "a direction change")] {
    expect("refused: \(why)", ENS.isDisguised(n) ? "disguised" : "a name", "disguised")
}

print("Sent rows to a look-alike:")
let paid = "0xd8da6bf26964af9d7eed9e03e53415d37aa96045", twin = "0xd8da000000000000000000000000000000006045"
func sentTo(_ to: String, _ known: Set<String>, _ yours: Bool?) -> String {
    WalletSafety.isSentToLookalike(to, knownGood: known, sentByWallet: yours) ? "flagged" : "kept"
}
expect("a claimed send to one is flagged", sentTo(twin, [paid], false), "flagged")
expect("one nobody could read is flagged", sentTo(twin, [paid], nil), "flagged")
expect("one that was yours is kept", sentTo(twin, [paid], true), "kept")
expect("a fake row does not vouch for itself", sentTo(twin, [paid, twin], false), "flagged")
expect("the real address is kept while unread", sentTo(paid, [paid, twin], nil), "kept")
expect("an address like no other is kept", sentTo(paid, [paid], false), "kept")

if failures == 0 { print("\n✓ address safety: all checks passed") }
else { print("\n✗ address safety: \(failures) failed"); exit(1) }
SWIFT

swift "$TMP"
