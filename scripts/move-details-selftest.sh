#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Move's Details (docs/specs/signing-safety-spec.md Phase 1) —
# the fee arithmetic, ERC-8213's digests, the revert words and the calls in
# words (`YourAccountPreview`), plus the wiring a compiler cannot see: sends
# are simulated before Face ID, a failing simulation dims the verb, "Not
# checked" is never drawn as "Lands as written", and signing takes the kept
# preview so the hash Raw transaction shows is the one Face ID signs.
#
# The Calldata Digest is pinned to ERC-8213's own test vector (the draft in
# ethereum/ERCs#1639, read 2026-10-24), and the revert words to the bytes
# Base's node returned for a USDC transfer from an empty address (measured
# the same day: `status 0x0`, `error.data` an `Error(string)`).
set -euo pipefail
cd "$(dirname "$0")/.."

PREVIEW="Casberi/Casberi/Model/YourAccountPreview.swift"
ACCOUNT="Casberi/Casberi/Model/YourAccount.swift"
OP="Casberi/Casberi/Model/YourAccountOp.swift"
SWAP="Casberi/Casberi/Model/YourAccountSwap.swift"
ACROSS="Casberi/Casberi/Model/YourAccountAcross.swift"
ADAPTER="Casberi/Casberi/Model/YourAccount7579.swift"
TX="Casberi/Casberi/Model/SafeTransaction.swift"
KECCAK="Casberi/Casberi/Model/Keccak256.swift"
CLEARSIGN="Casberi/Casberi/Model/ClearSign.swift"
WEBAUTHN="Casberi/Casberi/Model/SafeWebAuthnSignature.swift"
TYPED="Casberi/Casberi/Model/SafeTypedData.swift"
ROUNDUPS="Casberi/Casberi/Model/RoundUps.swift"
CHAIN="Casberi/Casberi/Model/YourAccountChain.swift"
CHAINPREVIEW="Casberi/Casberi/Model/YourAccountChain+Preview.swift"
SENTENCE="Casberi/Casberi/Screens/MoveSentence.swift"
DETAILS="Casberi/Casberi/Screens/MoveDetails.swift"
for f in "$PREVIEW" "$ACCOUNT" "$OP" "$SWAP" "$ACROSS" "$ADAPTER" "$TX" "$KECCAK" "$CLEARSIGN" "$WEBAUTHN" "$TYPED" "$ROUNDUPS" \
         "$CHAIN" "$CHAINPREVIEW" "$SENTENCE" "$DETAILS"; do
  [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done

TMP=$(mktemp -d /tmp/move-details-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/demo-stub.swift" <<'SWIFT'
enum YourAccountDemo {
    static var isOn: Bool { false }
    static var roundUps: RoundUps.Setting { RoundUps.Setting() }
}
// What `RoundUps.privatePools` reads (the review of 2026-10-26, finding 7):
// the kill switch on, an account on the phone.
enum PrivateMainnet { static let on = true }
enum YourAccountKey { static var stubbed: String? = "0x4a1a2b3c4d5e6f708192a3b4c5d6e7f809102030"; static var address: String? { stubbed } }
SWIFT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
typealias P = YourAccountPreview
var bad = 0, ran = 0
func check(_ ok: Bool, _ what: String) { ran += 1; if !ok { print("✗ " + what); bad += 1 } }
func money(_ usd: Double) -> String { String(format: "$%.2f", usd) }

// The fee: every gas limit times the most a unit costs, a ceiling.
check(P.networkFee(verification: 420_000, call: 140_000, preVerification: 60_000, maxFeePerGas: 5_000_000) == "3100000000000",
      "the fee is not (verification + call + preVerification) × maxFeePerGas")
check(P.networkFee(verification: .max, call: 1, preVerification: 0, maxFeePerGas: 1) == nil, "an overflowing fee was a number")
check(P.networkFee(verification: 1 << 40, call: 0, preVerification: 0, maxFeePerGas: 1 << 40) == nil, "an overflowing product was a number")
// …said as a ceiling, a cent the floor of "under a cent".
check(P.feePhrase(usd: 0.004, wei: "1", money: money) == "Fee under a cent", "a fee under a cent was not said so")
check(P.feePhrase(usd: 0.012, wei: "1", money: money) == "Fee up to $0.01", "a fee was not said as its ceiling")
check(P.feePhrase(usd: 0.01, wei: "1", money: money) == "Fee up to $0.01", "exactly a cent was said as under one")
check(P.feePhrase(usd: nil, wei: "3100000000000", money: money) == "Fee up to 0.0000031 ETH", "an unpriced fee did not fall back to the coin")

// The pool's fee, said as the pool charges it: a percentage of
// what passes through it, in the price, never added to the network's.
check(YourAccountSwap.percent(pips: 500) == "0.05%" && YourAccountSwap.percent(pips: 773) == "0.08%"
      && YourAccountSwap.percent(pips: 80) == "under 0.01%",
      "a pool fee is not said as its percentage, rounded")

// ERC-8213's Calldata Digest, its own test vector.
let transfer = SafeABI.hexBytes("a9059cbb0000000000000000000000004675c7e5baafbffbca748158becba61ef3b0a2630000000000000000000000000000000000000000000000000de0b6b3a7640000")!
check(transfer.count == 68, "the vector's calldata is not 68 bytes")
check(P.hex(P.calldataDigest(transfer)) == "0x812cee5d9cc7461c04bbcd7b70af9c28b243ac5d74d3453b008b93b7dac69985",
      "the Calldata Digest is not ERC-8213's test vector")
check(P.calldataDigest([]) != P.calldataDigest([0]), "the length prefix does not separate empty from one zero byte")
check(P.HashKind.eip712.label == "EIP-712 Digest", "a SafeOp's hash is not labelled exactly as ERC-8213 names it")
check(P.HashKind.userOp.label == "Operation hash", "the session key's hash claims an EIP-712 name it is not")

// The revert, in words where the bytes carry them.
let base = "0x08c379a00000000000000000000000000000000000000000000000000000000000000020000000000000000000000000000000000000000000000000000000000000002645524332303a207472616e7366657220616d6f756e7420657863656564732062616c616e63650000000000000000000000000000000000000000000000000000"
check(P.revertReason(base) == "ERC20: transfer amount exceeds balance", "Base's measured revert did not decode")
check(P.revertReason("0x356680b7") == "InsufficientFunds()", "Robinhood USDG's measured custom error did not decode")
check(P.revertReason("0x4e487b710000000000000000000000000000000000000000000000000000000000000011") == "Panic 0x11", "a Panic did not decode")
check(P.revertReason("0x12345678") == "0x12345678", "an unknown error did not name its selector")
check(P.revertReason("0x") == nil && P.revertReason(nil) == nil && P.revertReason("zz") == nil, "nothing decoded to a reason")
check(P.revertReason("0x08c379a0" + String(repeating: "f", count: 128)) == nil, "a lying Error(string) length decoded")

// The red line: only a refusal draws it, naming the token that refused.
check(P.failLine(.fails(call: 0, token: "USDC", reason: nil), swap: false, network: "Base") == "This send would fail: USDC refuses it.",
      "a refused send did not name its token")
check(P.failLine(.fails(call: nil, token: nil, reason: nil), swap: true, network: "Base") == "This swap would fail on Base.",
      "a refused swap did not name its network")
check(P.failLine(.notChecked, swap: false, network: "Base") == nil, "a send no node checked was drawn as failing")
check(P.failLine(.lands, swap: false, network: "Base") == nil, "a send that lands drew a red line")
check(!P.Checked.notChecked.fails && P.Checked.fails(call: nil, token: nil, reason: nil).fails, "fails is not what fails")

// The calls in words.
check(P.rotate(to: 5) == P.Step(words: "Moves your account to a new key", detail: "This iPhone's key 5. The old key stops working."),
      "the key change is not said as the canvas says it")
check(P.send("25", "USDC", to: P.short("0x1a2B8f0c4E7d9A61b3C5e2F04d8a7B93c6E19cD0")).words == "Sends 25 USDC to ...9cd0",
      "a send's words changed")
check(P.approve("100", "USDC", to: "Uniswap").words == "Lets Uniswap spend exactly 100 USDC", "an approval is not said as exact")
check(P.swap("100", "USDC", atLeast: "0.0101", "ETH", on: "Aerodrome").words == "Swaps 100 USDC for at least 0.0101 ETH on Aerodrome",
      "a swap's words do not name the exchange that does it")
check(P.short("0x12") == "0x12", "a short string was cut")
check(P.coin("4100000000000") == "0.0000041" && P.coin("1250000000000000000") == "1.25" && P.coin("0") == "0",
      "the fee in its coin is not two significant figures under one")

print(bad == 0 ? "move-details self-test: \(ran) checks ok" : "move-details self-test: \(bad) of \(ran) failed")
exit(bad == 0 ? 0 : 1)
SWIFT

xcrun swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -O -o "$TMP/t" "Casberi/Shared/AddressTail.swift" "$PREVIEW" "$ACCOUNT" "$OP" "$SWAP" "$ACROSS" "$ADAPTER" "$TX" "$KECCAK" "$CLEARSIGN" "$WEBAUTHN" "$TYPED" "$ROUNDUPS" \
  "$TMP/demo-stub.swift" "$TMP/main.swift" 2>"$TMP/err" \
  || { cat "$TMP/err"; echo "✗ YourAccountPreview.swift does not compile with Foundation and the Safe encoders alone"; exit 1; }
"$TMP/t" || exit 1

# The wiring. Every send is simulated before Face ID: the
# owner path through `assemble` and `require` (the session key's is deleted).
# Since 0b53ba3f5 the simulation starts beside the other reads and is
# awaited before the send is assembled: the same calls, still before Face ID.
grep -q 'async let simulating = check(net, account: account, approvals: approvalCalls, steps: simulatedSteps, symbols: simulatedSymbols)' "$CHAIN" \
  && grep -q 'let simulated = await simulating' "$CHAIN" \
  || { echo "✗ assemble no longer simulates every step — sends would go unchecked again"; exit 1; }
grep -q 'try require(a.simulated, on: net, swaps:' "$CHAIN" \
  || { echo "✗ transact signs without reading the simulation"; exit 1; }
# A node that will not simulate refuses a swap and lets a send go, never the reverse.
awk '/static func require\(/,/^    }$/' "$CHAIN" | grep -A1 'case .notChecked:' | grep -q 'if swaps { throw' \
  || { echo "✗ 'not checked' no longer refuses a swap only (the Relay swap ruling keeps the swap's proof)"; exit 1; }

# What Details showed is what is signed: the kept preview is taken by the
# signing path, and its gas pinned only when the bytes are the same.
grep -q 'await Prepared.take(items, roundUp: roundUp, route: route)' "$CHAIN" \
  || { echo "✗ transact no longer signs the kept preview — Raw transaction's hash would not be Face ID's"; exit 1; }
grep -q 'pinned.callData == op.callData' "$CHAIN" \
  || { echo "✗ a pinned preview is no longer checked byte for byte before its gas is reused"; exit 1; }
grep -q 'static let lifetime: TimeInterval = 60' "$CHAINPREVIEW" \
  || { echo "✗ a kept preview's lifetime moved — the page re-reads every 40s against 60"; exit 1; }
grep -q 'try? await Task.sleep(for: .seconds(40))' "$SENTENCE" \
  || { echo "✗ Move no longer re-reads its preview inside a kept preview's lifetime"; exit 1; }

# A refusal dims the verb; "Not checked" is never green.
grep -q 'stage == nil && !all.isEmpty && failNote == nil' "$SENTENCE" \
  || { echo "✗ a send the simulation refuses no longer dims its verb (canvas figure 9)"; exit 1; }
awk '/case .notChecked:/{getline; print}' "$DETAILS" | grep -q 'Succeeds\|confirmInk' \
  && { echo "✗ 'Not checked' is drawn as checked"; exit 1; }
grep -q 'case .lands:' "$DETAILS" && grep -q '"Succeeds"' "$DETAILS" \
  || { echo "✗ a simulated send no longer says its test run goes through"; exit 1; }

# The demo reaches nothing: its preview is its table's.
awk '/static func preview\(/,/^    }$/' "$CHAINPREVIEW" | grep -q 'if YourAccountDemo.isDemo(account) { return demoPreview' \
  || { echo "✗ the demo's preview is no longer read off its table — the demo would reach a node"; exit 1; }
# Every verb's page opens whole: in the short sheet Buy's
# Amount row stood under its sentence and Receive hid both private places.
MS="Casberi/Casberi/Screens/MoveSentence.swift"
grep -q '.onChange(of: verb, initial: true) { _, _ in if inTray { chrome.moveTall = true } }' "$MS" \
  || { echo "✗ a verb's page opens in the short sheet again, where its rows stand under the sentence"; exit 1; }
# Buy's network is read off the pick, never the sentence's late report:
# it said "Choose" under "on Ethereum". Now it rides the
# Token row, read off the seller the pick found.
grep -q 'if verb == .deposit, b.names == .depositNetwork { continue }' "$MS" \
  && grep -q 'row.value = depositSeller == nil ? pick : "\\(depositCoin.symbol) · \\(network.name)"' "$MS" \
  || { echo "✗ Buy's Network row reads the sentence's report again, which arrives before its one network is picked"; exit 1; }

# The Move walk's fixes (user, 2026-11-18).
# 1. No word alone on a clause's last line: the line-breaking rule, run.
TMPL=$(mktemp -d "${TMPDIR:-/tmp}/clause-lines.XXXXXX")
{ echo 'import Foundation'; echo 'enum L {'
  awk '/static func lines\(_ widths: \[CGFloat\], limit: CGFloat, spacing: CGFloat\) -> \[\[Int\]\] \{/,/^    }$/' "$MS"
  echo '}'
  cat <<'SWIFT'
var bad = 0
func expect(_ got: [[Int]], _ want: [[Int]], _ why: String) { if got != want { print("✗ \(why): \(got)"); bad += 1 } }
// "from your private balance" at 34pt in a 338pt line: 60, 75, 120, 130.
expect(L.lines([60, 75, 120, 130], limit: 338, spacing: 10), [[0, 1], [2, 3]], "balance stood alone under from your private")
expect(L.lines([60, 75, 120], limit: 338, spacing: 10), [[0, 1, 2]], "a clause that fits was broken")
expect(L.lines([300, 200], limit: 338, spacing: 10), [[0], [1]], "a line gave away its only piece")
expect(L.lines([100, 100, 100, 300], limit: 338, spacing: 10), [[0, 1, 2], [3]], "a piece too wide to join was pulled down")
exit(bad == 0 ? 0 : 1)
SWIFT
} > "$TMPL/main.swift"
xcrun swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -o "$TMPL/lines" "$TMPL/main.swift" 2>"$TMPL/err" && "$TMPL/lines" \
  || { cat "$TMPL/err"; echo "✗ a clause can leave one word alone on its last line again"; rm -rf "$TMPL"; exit 1; }
rm -rf "$TMPL"
grep -q 'let lines = Self.lines(pieces.map(\\.1.width), limit: limit + Self.slack, spacing: spacing)' "$MS" \
  || { echo "✗ the clause layout no longer breaks through its no-word-alone rule"; exit 1; }
# 2. Add another stands from the start; an early tap opens what is missing.
grep -q 'if verb == .send || verb == .swap, !nothingToMove,$' "$MS" \
  || { echo "✗ Add another waits for a whole line again, where nobody finds it"; exit 1; }
grep -q 'if let row = missingRow { tapBlank(row) }' "$MS" \
  || { echo "✗ an early Add no longer opens the row it needs"; exit 1; }
# 3. Into your private account: from where, and which tokens.
AZP="Casberi/Casberi/Screens/MoveAztecPrivate.swift"
# The sentence names the token, the account and Aztec; the receipt says
# where the money comes from, and never again what the sentence says.
grep -q 'out.append(.init(name: String(localized: "From"), value: String(localized: "Your public account"), lead: .network(Self.ethereumMark)))' "$AZP" \
  || { echo "✗ Send to your private account no longer says where from"; exit 1; }
! grep -q 'String(localized: "Ethereum to Aztec")' "$AZP" \
  || { echo "✗ Aztec's receipt repeats the sentence's network again"; exit 1; }
# Spacing: a line under the rows, and a head, at the rows' pitch; a place's
# line on Receive wraps, never shrinks.
# A later tightening amends the pitch: the facts are one block at `factHeight`, the
# Cost row among them, and a side's name ("From", "To", "Pay with") is one
# shape; a warning's line keeps the rows' pitch. The Cost row is a receipt row.
grep -q '        .frame(minHeight: Self.factHeight)$' "$MS" \
  && grep -q 'MoveReceiptRow(title: MoveDeckFacts.opening(value), sub: name, door: true)' Casberi/Casberi/Screens/PrivateCostLine.swift \
  && grep -q '.frame(minHeight: Self.sideHeadHeight, alignment: .bottomLeading)' "$MS" \
  && [ "$(grep -c '.frame(minHeight: MoveChoiceRowLabel.height, alignment: .leading)' "$MS")" -ge 1 ] \
  || { echo "✗ a fact, the Cost row or a side's name is off its pitch again"; exit 1; }
grep -q 'Text(verbatim: fact).dsText(.body20).foregroundStyle(factInk).lineLimit(1).minimumScaleFactor' "$MS" \
  && { echo "✗ a place's line on Receive shrinks again"; exit 1; }
# The relayer's quote is a 201 (measured 2026-11-18).
grep -q 'guard (200..<300).contains(http.statusCode),' Casberi/Casberi/Model/PrivateMove.swift \
  || { echo "✗ a private send's quote takes only a 200 again: every quote reads refused"; exit 1; }
# A typed figure in the region's own marks, both of them: where the thousands
# take a point, 1234 and 1.234 both read "1.234".
GROUPED=$(mktemp -d)
trap 'rm -rf "$GROUPED"' EXIT
{ echo 'import Foundation'; echo 'enum M {'
  awk '/static func grouped\(_ typed: String\)/,/^    }$/' "$MS"
  echo '}'; echo 'print(["1234", "1.234", "20999.5", ""].map(M.grouped).joined(separator: "|"))'; } > "$GROUPED/main.swift"
swiftc -o "$GROUPED/run" "$GROUPED/main.swift" 2>"$GROUPED/log" || { cat "$GROUPED/log"; echo "✗ the typed figure did not compile"; exit 1; }
[[ "$("$GROUPED/run" -AppleLocale en_US)" == "1,234|1.234|20,999.5|" && "$("$GROUPED/run" -AppleLocale de_DE)" == "1.234|1,234|20.999,5|" ]] \
  || { echo "✗ a typed figure mixes two regions' marks: $("$GROUPED/run" -AppleLocale de_DE)"; exit 1; }
true
