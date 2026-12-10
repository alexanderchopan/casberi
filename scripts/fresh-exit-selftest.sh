#!/bin/zsh
# Fresh-exit self-test: a private exit (Railgun's take-back, Tacit's back to
# public) may pay a new address of yours instead of the account that shielded.
#
#   Casberi/Casberi/Model/FreshExitPick.swift   compiled WHOLE and unmodified
#
# What would lose money or link the exit, each silent on screen:
#
#   • AN ADDRESS USED BEFORE picked again: booked here, named in the book,
#     a nonce, ETH or the token at it.
#   • AN ADDRESS NO KEY SIGNS FOR, or one whose key was not made.
#   • A NODE THAT DID NOT ANSWER read as "unused".
#   • THE ACCOUNT IN THE NEW ADDRESS'S PLACE when one was asked for, or a
#     new address when the switch is off.
#   • THE EXIT RANGE overlapping the receive addresses (swept back in) or
#     the Railgun senders.
#
# And the wiring: both exits ask the destination and commit before sending;
# the switch is on in Release since 2026-12-10.
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/FreshExitPick.swift"
[[ -f "$SRC" ]] || { echo "✗ $SRC not found"; exit 1; }
TMP=$(mktemp -d /tmp/fresh-exit-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias P = FreshExitPick
let a = "0x" + String(repeating: "a", count: 40)
let b = "0x" + String(repeating: "b", count: 40)
let base = P.base
func facts(_ i: UInt32, _ addr: String?, signs: Bool = true, nonce: Int? = 0, held: [Decimal]? = [0, 0], named: Bool = false) -> P.Facts {
    P.Facts(index: i, address: addr, signs: signs, nonce: nonce, held: held, named: named)
}
let booked = P.Booked(index: base, address: a, root: "r", place: "Railgun", at: .now)

// The range.
check(base > 1_000_000, "exit indexes sit far above any receive address")
check(base < FreshAddressRange.senderBase, "and below the Railgun senders")
check(P.nextIndex([], root: "r") == base, "the first exit index is the base")
check(P.nextIndex([booked], root: "r") == base + 1, "one past the highest booked")
check(P.nextIndex([booked], root: "other") == base, "each root counts its own")

// The verdict.
check(P.verdict(facts(base, a), book: []) == .use(index: base, address: a), "a clean address is used")
check(P.verdict(facts(base, a), book: [booked]) == .skip, "booked here: passed over")
check(P.verdict(facts(base, a.uppercased().replacingOccurrences(of: "0X", with: "0x")), book: [booked]) == .skip, "booked, cased differently: passed over")
check(P.verdict(facts(base + 1, b, named: true), book: []) == .skip, "named in the book: passed over")
check(P.verdict(facts(base + 1, b, nonce: 1), book: []) == .skip, "it sent before: passed over")
check(P.verdict(facts(base + 1, b, held: [0, 5]), book: []) == .skip, "it holds the token: passed over")
check(P.verdict(facts(base + 1, b, held: [1, 0]), book: []) == .skip, "it holds ETH: passed over")
check(P.verdict(facts(base + 1, b, signs: false), book: []) == .unknown, "its key does not sign: no pick")
check(P.verdict(facts(base + 1, nil), book: []) == .unknown, "no key made: no pick")
check(P.verdict(facts(base + 1, b, nonce: nil), book: []) == .unknown, "nonce not answered: no pick, never 'unused'")
check(P.verdict(facts(base + 1, b, held: nil), book: []) == .unknown, "balance not answered: no pick")
check(P.verdict(facts(5, b), book: []) == .unknown, "a receive index is never an exit")
check(P.verdict(facts(FreshAddressRange.senderBase, b), book: []) == .unknown, "a sender index is never an exit")
check(P.verdict(facts(base + 1, "0x1234"), book: []) == .unknown, "not an address: no pick")

// The walk.
check(P.first([facts(base + 1, b), facts(base, a, nonce: 3)], book: []) == .use(index: base + 1, address: b),
      "a used one is walked past, in index order")
check(P.first([facts(base, a, nonce: nil), facts(base + 1, b)], book: []) == .unknown, "an unknown stops the walk")
check(P.first([facts(base, a, nonce: 1)], book: []) == .unknown, "all used: no pick")
check(P.first([], book: []) == .unknown, "nothing walked: no pick")

// The destination.
let use = P.Verdict.use(index: base, address: a)
check(P.destination(enabled: false, wantsFresh: false, account: b, fresh: nil) == .account(b), "off and not asked: the account, as before")
check(P.destination(enabled: true, wantsFresh: false, account: b, fresh: use) == .account(b), "on, not asked: the account")
check(P.destination(enabled: false, wantsFresh: true, account: b, fresh: use) == .refuse(.notSwitchedOn), "asked with the switch off: refused")
check(P.destination(enabled: true, wantsFresh: true, account: b, fresh: use) == .fresh(index: base, address: a), "asked and usable: the new address")
check(P.destination(enabled: true, wantsFresh: true, account: b, fresh: .skip) == .refuse(.noFresh), "asked, none usable: refused, never the account")
check(P.destination(enabled: true, wantsFresh: true, account: b, fresh: nil) == .refuse(.noFresh), "asked, not picked: refused")
check(P.destination(enabled: true, wantsFresh: false, account: nil, fresh: nil) == .refuse(.noAccount), "no account: refused")

// The exit pays the pick.
check(P.paysPicked(to: a, picked: a.uppercased().replacingOccurrences(of: "0X", with: "0x")), "the picked address, any case")
check(!P.paysPicked(to: b, picked: a), "another address: no")
check(!P.paysPicked(to: "", picked: a), "nothing: no")

if failures > 0 { print("✗ fresh-exit-selftest: \(failures) failure(s)"); exit(1) }
print("✓ fresh-exit-selftest: an exit goes to a new address never used and signable, or is refused")
SWIFT

swiftc -O -o "$TMP/run" "$SRC" "$TMP/main.swift" 2>"$TMP/build.log" \
  || { cat "$TMP/build.log"; echo "✗ fresh-exit-selftest did not compile"; exit 1; }
"$TMP/run"

M=Casberi/Casberi/Model
S=Casberi/Casberi/Screens
# The restated sender base is the real one.
grep -q 'senderBase: UInt32 = 0x4000_0000' "$M/FreshAddress.swift" || { echo "✗ FreshAddress.senderBase moved: restate it in FreshExitPick.swift"; exit 1; }
# The switch is on in Release (the owner, 2026-12-10).
awk '/static var enabled: Bool/{f=1} f&&/#else/{e=1} f&&e&&/true/{ok=1} f&&/#endif/{exit} END{exit ok?0:1}' "$M/FreshExit.swift" \
  || { echo "✗ FreshExit.enabled is not on in Release"; exit 1; }
# Both exits ask the destination and commit before anything goes.
for f in "$S/MoveRailgunPrivate.swift" "$M/TacitOut.swift"; do
  grep -q 'FreshExitPick.destination' "$f" || { echo "✗ $f no longer asks FreshExitPick.destination"; exit 1; }
  grep -q 'FreshExit.commit' "$f" || { echo "✗ $f no longer commits the new address before sending"; exit 1; }
done
# Tacit never claims for a new address from your account.
grep -q 'guard !FreshExit.isExit(to) else' "$M/TacitOut.swift" || { echo "✗ Tacit's claim no longer refuses a new address"; exit 1; }
# Its key is yours to take.
grep -q 'FreshExit.exportable' "$S/MoveSecurity.swift" || { echo "✗ Export keys no longer lists the exit addresses"; exit 1; }
echo "✓ fresh-exit wiring: both exits ask, commit first, the switch is on in Release, the keys export"
