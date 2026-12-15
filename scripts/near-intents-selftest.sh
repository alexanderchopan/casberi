#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# NEAR Intents self-test (user, 2026-12-09: "NEAR Intents, no key") — a
# round-up's buy on another network sends money to an address 1Click gives:
#
#   Casberi/Casberi/Model/NearIntents.swift   compiled WHOLE against stubs
#
# The failures, each money sent somewhere it should not go:
#
#   • ANOTHER ROUTE. The answer echoes a different token, network or amount.
#   • ANOTHER RECIPIENT. It names someone else as the one who gets it.
#   • ANOTHER REFUND. A refund would go to someone else.
#   • A BAD ADDRESS. The deposit address is not an address.
#   • THE WRONG ASSET. A network's own coin read as a token, or a token on
#     another network matched by its contract alone.
set -euo pipefail
cd "$(dirname "$0")/.."

RULE="Casberi/Casberi/Model/NearIntents.swift"
[[ -f "$RULE" ]] || { echo "✗ $RULE not found"; exit 1; }
TMP=$(mktemp -d /tmp/near-intents-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/stub.swift" <<'SWIFT'
import Foundation
enum YourAccountSwap { static let native = "0x0000000000000000000000000000000000000000" }
enum SafeABI { static func word(address: String) -> [UInt8]? {
    let h = address.lowercased().hasPrefix("0x") ? String(address.dropFirst(2)) : ""
    return h.count == 40 && h.allSatisfy(\.isHexDigit) ? [UInt8](repeating: 0, count: 32) : nil } }
enum WalletWatch { static func sameAddress(_ a: String, _ b: String) -> Bool { !a.isEmpty && a.lowercased() == b.lowercased() } }
enum EIP55 { static func checksum(_ a: String) -> String { a } }
enum YourAccountChain {
    struct Failure: Error { let message: String; var from: String? = nil
        init(message: String, from: String? = nil) { self.message = message; self.from = from } }
    struct Deposit { let address: String; let outUSD: Double?; let feeUSD: Double?; let seconds: Int? }
}
enum RoundUps { struct Target { var chainId: Int; var address: String } }
enum IngestSupport { static func sendRequest(_ r: URLRequest, service: String) async -> (Data, HTTPURLResponse)? { nil } }
SWIFT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias N = NearIntents
let tokens = N.tokens([
    ["assetId": "nep141:base-0x833589fcd6edb6e08f4c7c32d4f71b54bda02913.omft.near", "blockchain": "base",
     "contractAddress": "0x833589fcd6edb6e08f4c7c32d4f71b54bda02913"],
    ["assetId": "nep141:base.omft.near", "blockchain": "base"],
    ["assetId": "nep141:eth-0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48.omft.near", "blockchain": "eth",
     "contractAddress": "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48"],
    ["assetId": "nep141:eth.omft.near", "blockchain": "eth"],
])
let usdcBase = "nep141:base-0x833589fcd6edb6e08f4c7c32d4f71b54bda02913.omft.near"
check(N.assetID(chainId: 8453, currency: "0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913", in: tokens) == usdcBase, "a token by its contract, any case")
check(N.assetID(chainId: 1, currency: YourAccountSwap.native, in: tokens) == "nep141:eth.omft.near", "a network's own coin")
check(N.assetID(chainId: 1, currency: "0x833589fcd6edb6e08f4c7c32d4f71b54bda02913", in: tokens) == nil, "Base's contract is not Ethereum's token")
check(N.assetID(chainId: 999_999, currency: YourAccountSwap.native, in: tokens) == nil, "a network 1Click does not name")
check(N.chainCode[4663] == "hood", "Robinhood Chain is hood")

let me = "0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045"
func answer(_ change: (inout [String: Any], inout [String: Any]) -> Void = { _, _ in }) -> Any {
    var asked: [String: Any] = ["originAsset": usdcBase, "destinationAsset": "nep141:eth.omft.near", "amount": "2000000",
                                "swapType": "EXACT_INPUT", "recipientType": "DESTINATION_CHAIN", "refundType": "ORIGIN_CHAIN",
                                "recipient": me, "refundTo": me]
    var quote: [String: Any] = ["depositAddress": "0x37623e0937B3F297055860f7df2fF49bEBe0186B", "amountIn": "2000000"]
    change(&asked, &quote)
    return ["quoteRequest": asked, "quote": quote]
}
func ok(_ a: Any) -> Bool { N.check(a, origin: usdcBase, destination: "nep141:eth.omft.near", amount: "2000000", account: me) != nil }
check(ok(answer()), "the route asked for is taken")
check(!ok(answer { a, _ in a["recipient"] = "0x0000000000000000000000000000000000000001" }), "another recipient is refused")
check(!ok(answer { a, _ in a["refundTo"] = "0x0000000000000000000000000000000000000001" }), "another refund is refused")
check(!ok(answer { a, _ in a["refundType"] = "INTENTS" }), "a refund kept inside NEAR is refused")
check(!ok(answer { a, _ in a["destinationAsset"] = usdcBase }), "another token out is refused")
check(!ok(answer { a, _ in a["originAsset"] = "nep141:eth.omft.near" }), "another token in is refused")
check(!ok(answer { a, _ in a["amount"] = "20000000" }), "another amount is refused")
check(!ok(answer { _, q in q["amountIn"] = "20000000" }), "a quote for another amount is refused")
check(!ok(answer { _, q in q["depositAddress"] = "near.account" }), "an address that is not one is refused")
check(!ok(answer { a, _ in a["recipientType"] = "INTENTS" }), "delivery inside NEAR is refused")
if failures > 0 { print("✗ near-intents-selftest: \(failures) failure(s)"); exit(1) }
print("ok")
SWIFT

build() { swiftc -O -o "$TMP/run" "$1" "$TMP/stub.swift" "$TMP/main.swift" 2>"$TMP/build.log"; }
build "$RULE" || { cat "$TMP/build.log"; echo "✗ near-intents-selftest did not compile"; exit 1; }
"$TMP/run" | grep -q '^ok$' || { "$TMP/run"; exit 1; }

# Each mutation must be caught.
mutate() {
  sed -E "$2" "$RULE" > "$TMP/NearIntents.swift"
  cmp -s "$RULE" "$TMP/NearIntents.swift" && { echo "✗ mutation '$1' changed nothing"; exit 1; }
  build "$TMP/NearIntents.swift" || { echo "✗ mutation '$1' did not compile"; exit 1; }
  if "$TMP/run" | grep -q '^ok$'; then echo "✗ mutation not caught: $1"; exit 1; fi
}
mutate "the recipient unchecked"  's/WalletWatch.sameAddress\(asked\["recipient"\] as\? String \?\? "", account\)/true/'
mutate "the refund unchecked"     's/WalletWatch.sameAddress\(asked\["refundTo"\] as\? String \?\? "", account\)/true/'
mutate "the amount unchecked"     's/asked\["amount"\] as\? String == amount,/true,/'
mutate "the coin read as a token" 's/native \? t.contract == nil : /native ? true : /'

grep -q 'try await NearIntents.depositAddress(' Casberi/Casberi/Model/YourAccountChain.swift \
  || { echo "✗ a round-up's deposit address no longer comes from NEAR Intents"; exit 1; }
grep -q '"1click.chaindefuser.com",' Casberi/Casberi/Model/NetworkReach.swift \
  || { echo "✗ NEAR Intents' host is not disclosed"; exit 1; }
print "✓ near-intents-selftest: the route, the recipient, the refund and the amount are the ones asked for (4 mutations)"
