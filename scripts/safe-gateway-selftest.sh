#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Casberi Safe Client Gateway self-test — the translation between Safe's two
# dialects:
#
#   Casberi/Casberi/Model/SafeGatewayShape.swift   (compiled whole; since a
#                                                  ruling also the executed
#                                                  history and the gateway
#                                                  confirmation body)
#   Casberi/Casberi/Model/SafeBridge.swift
#   Casberi/Casberi/Model/SafeSigner.swift
#   Casberi/Casberi/Model/NetworkReach.swift
#
# WHY. On 2026-09-17 every Safe READ left `api.safe.global` — whose keyless
# tier is one 5,000-a-month pool shared with every keyless caller on earth, and
# which was measured EMPTY — for `safe-client.safe.global`, which is what
# `app.safe.global` itself reads: no quota, no auth scheme in its own OpenAPI,
# a per-IP burst cap a sequential pass never reaches.
#
# The readers inland (SafeBridge.describe, SafeSigner.transaction(from:), the
# confirmation walk) were NOT rewritten — they still parse the transaction
# service's row shape, and `SafeGatewayShape` adapts at the edge. So this file
# is where the four silent failures live, and every fixture below is a verbatim
# excerpt of a real response measured against a real Safe with a real pending
# queue, not a shape read off the spec:
#
#   1. an address is {value,name,logoUri} — except `gasToken`, which is bare
#   2. an absent guard is `null`, not the zero address
#   3. a time is milliseconds, where ClaudeImport.parseDate wants ISO 8601
#   4. the queued LIST carries no dataDecoded, and its LABEL/CONFLICT_HEADER
#      rows are furniture that carry no transaction at all
#
# Each one fails SILENTLY if mishandled: an empty owner set, a phantom guard,
# a missing date, a queue row built from furniture. None of them errors.
#
# Pure, local, deterministic — no network, no simulator. Exit non-zero on failure.
#   scripts/safe-gateway-selftest.sh [--self-test]
set -euo pipefail
cd "$(dirname "$0")/.."

SHAPE="Casberi/Casberi/Model/SafeGatewayShape.swift"
BRIDGE="Casberi/Casberi/Model/SafeBridge.swift"
SIGNER="Casberi/Casberi/Model/SafeSigner.swift"
REACH="Casberi/Casberi/Model/NetworkReach.swift"
for f in "$SHAPE" "$BRIDGE" "$SIGNER" "$REACH"; do
  [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

GATEWAY_HOST="safe-client.safe.global"
TXSERVICE_HOST="api.safe.global"

# --- wiring -------------------------------------------------------------------
# WHOLE-LINE comments only. The obvious `s://.*$::` also eats the `//` inside
# every `https://` string literal, which turns "the bridge names this host"
# into "the bridge names no host at all" and fails the code for the
# stripper's bug — paid for once here already.
strip() { local out="$TMP/${1:t}"; [[ -f "$out" ]] || grep -vE '^[[:space:]]*//' "$1" > "$out"; print -r -- "$out"; }
B=$(strip "$BRIDGE"); S=$(strip "$SIGNER")

wiring() {
  # Every read is on the gateway; the bridge names the old host nowhere.
  grep -qF "$GATEWAY_HOST" "$1" \
    || { echo "✗ SafeBridge no longer reads $GATEWAY_HOST — the reads went back to the exhausted pool"; return 1; }
  ! grep -qF "$TXSERVICE_HOST" "$1" \
    || { echo "✗ SafeBridge names $TXSERVICE_HOST — every READ moved to the gateway; only SafeSigner's one POST may stay"; return 1; }
  # The old tx-service paths do not survive against the new host: the gateway
  # has no /multisig-transactions/ read and its safe path takes no trailing /.
  # Its own list, `safes/{addr}/multisig-transactions?nonce=`, is measured.
  ! grep -qF 'multisig-transactions/' "$1" \
    || { echo "✗ SafeBridge still builds a /multisig-transactions/ path — the gateway does not serve one"; return 1; }
  return 0
}
wiring "$B" || exit 1

# How a tracked transaction closes. One that ran and failed is never said to
# have gone through, and one is called replaced only once the rival is seen.
closing() {
  { grep -qF 'let failed = executed && (tx["isSuccessful"] as? Bool) == false' "$1" \
      && grep -qF 'thing.tags.append(failed ? "Failed" : executed ? "Executed" : "Replaced")' "$1"; } \
    || { echo "✗ a Safe transaction that failed on-chain is closed as one that went through"; return 1; }
  grep -qF 'guard root["isSuccessful"] is Bool else { continue }' "$1" \
    || { echo "✗ an executed transaction is closed before the gateway says whether it failed"; return 1; }
  grep -qF 'SafeGatewayShape.rivalExecuted(' "$1" \
    || { echo "✗ a replaced transaction is not closed, or is closed without its rival being seen"; return 1; }
  return 0
}
closing "$B" || exit 1

# The signer keeps its one POST on the transaction service and reads on the
# gateway. Both are Safe's; neither is optional.
grep -qF "$GATEWAY_HOST" "$S" \
  || { echo "✗ SafeSigner no longer reads the proposal from $GATEWAY_HOST — signing would still be gated on the empty pool"; exit 1; }
grep -qF "$TXSERVICE_HOST" "$S" \
  || { echo "✗ SafeSigner no longer names $TXSERVICE_HOST — the one confirmation POST has to land on the transaction service"; exit 1; }

# …and now the confirmation is offered to the gateway FIRST, in the
# body this harness pins below; the transaction service is the second door.
grep -qF 'SafeGatewayShape.confirmationBody(signature: signature)' "$S" \
  || { echo "✗ SafeSigner no longer sends the gateway confirmation body this harness pins"; exit 1; }
grep -qF '/transactions/\(ready.safeTxHash)/confirmations"' "$S" \
  || { echo "✗ SafeSigner no longer offers the confirmation to the gateway's addConfirmation"; exit 1; }
# The history read is the bridge's, on the gateway, first page only.
grep -qF '/transactions/history")' "$B" \
  || { echo "✗ SafeBridge no longer reads the gateway's executed history"; exit 1; }

# The gateway is a host this app reaches, so the privacy screen has to say so.
grep -qF "$GATEWAY_HOST" "$REACH" \
  || { echo "✗ NetworkReach does not disclose $GATEWAY_HOST — the privacy screen understates what this app reads"; exit 1; }

# --- the translation ----------------------------------------------------------
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation

var failed = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok   \(what)" : "  FAIL \(what)")
    if !ok { failed += 1 }
}
func json(_ s: String) -> Any? {
    try? JSONSerialization.jsonObject(with: Data(s.utf8))
}

// ─── measured: GET /v1/chains/1/safes/0x8CF60B28…  (SafeDAO treasury) ───
let safeState = json("""
{"address":{"value":"0x8CF60B289f8d31F737049B590b5E4285Ff0Bd1D1","name":null,"logoUri":null},
 "nonce":74,"threshold":3,
 "owners":[{"value":"0xee375Eb11b4Ca34407a49eD9E9D9bD246f9bf9d5","name":null,"logoUri":null},
           {"value":"0x6b28FdCF3059dd13847648213175dCa8853557B5","name":null,"logoUri":null}],
 "modules":[{"value":"0x4ECeFC422c98a096eD8b56EaD67477c4B6e8702b","name":null,"logoUri":null}],
 "guard":null,"version":"1.3.0"}
""")
let d = SafeGatewayShape.detail(safeState)
check(d?.nonce == 74, "the nonce is an Int here, where the service sent a string")
check(d?.threshold == 3, "the threshold survives")
check(d?.owners.count == 2, "an owner wrapped in {value,name,logoUri} is still an owner")
check(d?.owners.first == "0x6b28fdcf3059dd13847648213175dca8853557b5",
      "owners come back lowercased and sorted, as SafeConfig compares them")
check(d?.modules == ["0x4ecefc422c98a096ed8b56ead67477c4b6e8702b"], "a module is unwrapped too")
check(d?.guardAddr == nil, "TRAP 2: a null guard is no guard")

// The same read in the service's own dialect must still work — the app is not
// re-pointed by a flag, but a bare-string body is what every fixture and every
// cached shape elsewhere looks like, and silently dropping it would empty an
// owner set rather than fail.
check(SafeGatewayShape.detail(json("""
{"nonce":"5","threshold":2,"owners":["0xAA","0xBB"],"modules":[],
 "guard":"0x0000000000000000000000000000000000000000"}
""")).map { $0.owners == ["0xaa","0xbb"] && $0.guardAddr == nil && $0.nonce == 5 } == true,
      "a bare-string body reads identically, and the ZERO guard is also no guard")

// A body we did not understand is not an empty Safe.
check(SafeGatewayShape.detail(json(#"{"threshold":2,"owners":[]}"#)) == nil,
      "a body with no owners is unreadable, NOT a Safe with nobody on it")
check(SafeGatewayShape.detail(json(#"{"error":"nope"}"#)) == nil, "an error body is not a config")
check(SafeGatewayShape.detail(nil) == nil, "a refused read is not a config")

// ─── measured: GET /v1/chains/1/owners/0xee375Eb1…/safes ───
check(SafeGatewayShape.ownerSafes(json("""
{"safes":["0x0B00b3227A5F3df3484f03990A87e02EbaD2F888","0x8CF60B289f8d31F737049B590b5E4285Ff0Bd1D1"]}
""")) == ["0x0B00b3227A5F3df3484f03990A87e02EbaD2F888","0x8CF60B289f8d31F737049B590b5E4285Ff0Bd1D1"],
      "the owner lookup needed no translation at all — same envelope as the service")
check(SafeGatewayShape.ownerSafes(json(#"{"results":[]}"#)) == nil,
      "a body with no `safes` key is unreadable, not an address that signs for nothing")
check(SafeGatewayShape.ownerSafes(nil) == nil, "a refused owner lookup is not an empty list")

// ─── measured: GET …/transactions/queued on a Safe with two pending ───
let queued = json("""
{"count":2,"next":null,"previous":null,"results":[
 {"type":"LABEL","label":"Next"},
 {"type":"TRANSACTION","transaction":{"id":"multisig_0x0391_0xeb6e","txStatus":"AWAITING_CONFIRMATIONS",
   "txInfo":{"type":"Custom","methodName":"multiSend","actionCount":2},
   "executionInfo":{"type":"MULTISIG","nonce":2,"confirmationsRequired":2,
     "confirmationsSubmitted":1,"missingSigners":[{"value":"0xb1Df"}]}},"conflictType":"None"},
 {"type":"CONFLICT_HEADER","nonce":3},
 {"type":"TRANSACTION","transaction":{"id":"multisig_0x0391_0xaaaa","txStatus":"AWAITING_CONFIRMATIONS",
   "txInfo":{"type":"Custom"},"executionInfo":{"type":"MULTISIG","nonce":3}},"conflictType":"HasNext"}]}
""")
check(SafeGatewayShape.queuedIDs(queued) == ["multisig_0x0391_0xeb6e","multisig_0x0391_0xaaaa"],
      "TRAP 4: LABEL and CONFLICT_HEADER are furniture — only transactions carry ids")
check(SafeGatewayShape.queuedIDs(json(#"{"count":0,"results":[]}"#)) == [],
      "an EMPTY queue is an empty list, and must not be nil — nil means unreachable")
check(SafeGatewayShape.queuedIDs(nil) == nil, "a refused queue read is nil, never an empty queue")
check(SafeGatewayShape.queuedIDs(json(#"{"count":1}"#)) == nil, "a body with no results is unreadable")

// ─── measured: GET /v1/chains/1/transactions/0xeb6ead7a…  (a real multiSend) ───
let details = json("""
{"safeAddress":"0x03916D54Cd6287325B6cF6A9A02a12F79676266C","txStatus":"AWAITING_CONFIRMATIONS",
 "executedAt":null,
 "txData":{"hexData":"0xdeadbeef","value":"0","operation":1,
   "to":{"value":"0x9641d764fc13c8B624c04430C7356C1C7C8102e2","name":null,"logoUri":null},
   "dataDecoded":{"method":"multiSend","parameters":[{"name":"transactions","type":"bytes","value":"0x00"}]}},
 "detailedExecutionInfo":{"type":"MULTISIG","nonce":2,"safeTxGas":"0","baseGas":"0","gasPrice":"0",
   "gasToken":"0x0000000000000000000000000000000000000000",
   "refundReceiver":{"value":"0x0000000000000000000000000000000000000000","name":null,"logoUri":null},
   "safeTxHash":"0xeb6ead7a1283a706a527abd3f0366c65135bf3829065de81eb4c214007ad9770",
   "submittedAt":1778185203879,"confirmationsRequired":2,
   "confirmations":[{"signer":{"value":"0x3242071b0b406B6661AF2dE1115CD46567Ab0917"},
     "signature":"0x5b49","submittedAt":1778185203879}]}}
""")
let row = SafeGatewayShape.txRow(details)
check(row?["safe"] as? String == "0x03916D54Cd6287325B6cF6A9A02a12F79676266C", "the Safe comes back")
check(row?["to"] as? String == "0x9641d764fc13c8B624c04430C7356C1C7C8102e2",
      "TRAP 1: the destination is nested under {value}, where the service sent it bare")
check(row?["data"] as? String == "0xdeadbeef", "`hexData` becomes the `data` the encoder signs")
check(row?["operation"] as? Int == 1, "operation 1 (DELEGATECALL) survives — a multiSend is not a call")
check(row?["value"] as? String == "0", "value stays a string, which is what amountField expects")
check(row?["nonce"] as? Int == 2, "the nonce is on the row, not nested, where transaction(from:) reads it")
check((row?["dataDecoded"] as? [String: Any])?["method"] as? String == "multiSend",
      "the decoded call rides along — this is what the list could NOT give us")
check(row?["safeTxHash"] as? String == "0xeb6ead7a1283a706a527abd3f0366c65135bf3829065de81eb4c214007ad9770",
      "the service's own hash claim, which SafeSigner re-encodes and refuses on mismatch")
check(row?["gasToken"] as? String == "0x0000000000000000000000000000000000000000",
      "TRAP 1 again: gasToken arrives BARE while refundReceiver beside it is wrapped")
check(row?["refundReceiver"] as? String == "0x0000000000000000000000000000000000000000",
      "…and the wrapped one unwraps to the same spelling")
check(row?["isExecuted"] as? Bool == false, "a null executedAt is not executed")
check(row?["confirmationsRequired"] as? Int == 2, "the threshold for THIS transaction")

// TRAP 3 — the dates. An Int handed to ClaudeImport.parseDate is nil, and nil
// is "no date", which is not an error anywhere downstream.
check(row?["submissionDate"] as? String == "2026-05-07T20:20:03Z",
      "TRAP 3: milliseconds become the ISO 8601 spelling ClaudeImport.parseDate reads")
let confs = row?["confirmations"] as? [[String: Any]]
check(confs?.count == 1, "one confirmation")
check(confs?.first?["owner"] as? String == "0x3242071b0b406B6661AF2dE1115CD46567Ab0917",
      "a confirmation's `signer` becomes the `owner` the walk reads")
check(confs?.first?["submissionDate"] as? String == "2026-05-07T20:20:03Z",
      "a confirmation's own time is converted too — signedAt reads it per owner")
check(SafeGatewayShape.iso8601(millis: nil) == nil, "no time is no date, not the epoch")

// An executed transaction, so the pending-duration line has both ends.
let done = SafeGatewayShape.txRow(json("""
{"safeAddress":"0xAA","executedAt":1778199999000,
 "txData":{"hexData":"0x","value":"0","operation":0,"to":{"value":"0xBB"}},
 "detailedExecutionInfo":{"nonce":1,"safeTxGas":"0","baseGas":"0","gasPrice":"0",
   "submittedAt":1778185203879,"confirmations":[]}}
"""))
check(done?["isExecuted"] as? Bool == true, "a real executedAt IS executed")
check(done?["isSuccessful"] == nil, "a body that doesn't say how it went is neither a success nor a failure")
func ended(_ status: String) -> [String: Any]? {
    SafeGatewayShape.txRow(json("""
    {"safeAddress":"0xAA","executedAt":1683716399000,"txStatus":"\(status)",
     "txData":{"hexData":"0x","value":"0","operation":0,"to":{"value":"0xBB"}},
     "detailedExecutionInfo":{"nonce":188,"confirmations":[]}}
    """))
}
check(ended("SUCCESS")?["isSuccessful"] as? Bool == true, "SUCCESS went through")
check(ended("FAILED")?["isSuccessful"] as? Bool == false && ended("FAILED")?["isExecuted"] as? Bool == true,
      "FAILED ran and did not go through: its nonce is spent all the same")

// ─── measured: GET …/safes/0x10A19e7e…/multisig-transactions?nonce=188 ───
let ranHash = "0x5cd853508e7442cd73cc260a7331bb82070eb047270965964bc3ff4a753c26d7"
let otherHash = "0x" + String(repeating: "a", count: 64)
func atNonce(_ status: String) -> Any? {
    json("""
    {"next":null,"previous":null,"results":[{"type":"TRANSACTION","transaction":{
      "id":"multisig_0x10A19e7eE7d7F8a52822f6817de8ea18204F2e4f_\(ranHash)",
      "timestamp":1683716399000,"txStatus":"\(status)",
      "executionInfo":{"type":"MULTISIG","nonce":188,"confirmationsRequired":6}},"conflictType":"None"}]}
    """)
}
check(SafeGatewayShape.rivalExecuted(atNonce("FAILED"), nonce: 188, hash: otherHash)
        && SafeGatewayShape.rivalExecuted(atNonce("SUCCESS"), nonce: 188, hash: otherHash),
      "another transaction ran at this nonce, and a failed one spends it too")
check(!SafeGatewayShape.rivalExecuted(atNonce("SUCCESS"), nonce: 188, hash: ranHash.uppercased().replacingOccurrences(of: "0X", with: "0x")),
      "a transaction is never its own rival")
check(!SafeGatewayShape.rivalExecuted(atNonce("AWAITING_EXECUTION"), nonce: 188, hash: otherHash)
        && !SafeGatewayShape.rivalExecuted(atNonce("SUCCESS"), nonce: 189, hash: otherHash),
      "one that has not run, or ran at another nonce, replaces nothing")
check(!SafeGatewayShape.rivalExecuted(json(#"{"results":[]}"#), nonce: 188, hash: otherHash)
        && !SafeGatewayShape.rivalExecuted(nil, nonce: 188, hash: otherHash),
      "an empty or refused read proves no rival")
check(done?["executionDate"] as? String == "2026-05-08T00:26:39Z", "and it dates the outcome")

// A body that is not a multisig transaction at all.
check(SafeGatewayShape.txRow(json(#"{"safeAddress":"0xAA","txData":{}}"#)) == nil,
      "no detailedExecutionInfo is not a queued Safe transaction — nil, not a half-built row")
check(SafeGatewayShape.txRow(nil) == nil, "a refused detail read is not a row")

// The scalars, because everything above rests on them.
check(SafeGatewayShape.address("0xAA") == "0xAA", "a bare address")
check(SafeGatewayShape.address(["value": "0xBB"]) == "0xBB", "a wrapped address")
check(SafeGatewayShape.address(["name": "Safe"]) == nil, "an object with no value is no address")
check(SafeGatewayShape.address("") == nil, "an empty string is no address")
check(SafeGatewayShape.address(NSNull()) == nil, "a null is no address")
check(SafeGatewayShape.int("7") == 7 && SafeGatewayShape.int(7) == 7, "an Int from either dialect")

// ─── the fallback handler and the Safe's own code ───
// AUTHORED from the gateway's `SafeState` (`fallbackHandler`, `implementation`,
// both {value,…}), not captured — the measured body above predates the read.
let extras = SafeGatewayShape.detail(json("""
{"nonce":3,"threshold":2,
 "owners":[{"value":"0xAA"},{"value":"0xBB"}],"modules":[],"guard":null,
 "fallbackHandler":{"value":"0xfd0732Dc9E303f09fCEf3a7388Ad10A83459Ec99","name":"CompatibilityFallbackHandler"},
 "implementation":{"value":"0x41675C099F32341bf84BFc5382aF534df5C7461a","name":"Safe 1.4.1"}}
"""))
check(extras?.fallbackHandler == "0xfd0732dc9e303f09fcef3a7388ad10a83459ec99",
      "the fallback handler is unwrapped and lowercased, as every config address is")
check(extras?.implementation == "0x41675c099f32341bf84bfc5382af534df5c7461a",
      "the Safe's own code (its singleton) is read too")
check(SafeGatewayShape.detail(json("""
{"owners":["0xAA"],"fallbackHandler":{"value":"0x0000000000000000000000000000000000000000"}}
"""))?.fallbackHandler == nil, "TRAP 2 again: a zero fallback handler is no handler")
check(d?.fallbackHandler == nil && d?.implementation == nil,
      "a body without the fields reads them as absent, never as something")

// ─── GET …/safes/{addr}/transactions/history ───
// AUTHORED from safe-client-gateway's list shapes (TransactionItem, DateLabel,
// MultisigExecutionInfo, Transfer/Custom/SettingsChange infos) — UNMEASURED.
let H = "0x1111111111111111111111111111111111111111111111111111111111111111"
let H2 = "0x2222222222222222222222222222222222222222222222222222222222222222"
let H3 = "0x3333333333333333333333333333333333333333333333333333333333333333"
let H4 = "0x4444444444444444444444444444444444444444444444444444444444444444"
let H5 = "0x5555555555555555555555555555555555555555555555555555555555555555"
let H6 = "0x6666666666666666666666666666666666666666666666666666666666666666"
let SAFE = "0x03916D54Cd6287325B6cF6A9A02a12F79676266C"
let historyBody = json("""
{"count":7,"next":"https://safe-client.safe.global/v1/chains/1/safes/x/transactions/history?cursor=limit%3D20","previous":null,
 "results":[
  {"type":"DATE_LABEL","timestamp":1778185200000},
  {"type":"TRANSACTION","conflictType":"None","transaction":{"id":"multisig_\(SAFE)_\(H)","timestamp":1778199999000,
    "txStatus":"SUCCESS","executionInfo":{"type":"MULTISIG","nonce":7,"confirmationsRequired":2,"confirmationsSubmitted":2},
    "txInfo":{"type":"Transfer","direction":"OUTGOING","sender":{"value":"\(SAFE)"},
      "recipient":{"value":"0xabcdefabcdefabcdefabcdefabcdefabcdefabcd"},
      "transferInfo":{"type":"ERC20","tokenAddress":"0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48",
        "tokenSymbol":"USDC","decimals":6,"value":"1500000000"}}}},
  {"type":"TRANSACTION","transaction":{"id":"multisig_\(SAFE)_\(H2)","timestamp":1778199000000,
    "txStatus":"SUCCESS","executionInfo":{"type":"MULTISIG","nonce":6},
    "txInfo":{"type":"Transfer","direction":"OUTGOING","recipient":{"value":"0xabcdefabcdefabcdefabcdefabcdefabcdefabcd"},
      "transferInfo":{"type":"NATIVE_COIN","value":"1000000000000000000"}}}},
  {"type":"TRANSACTION","transaction":{"id":"multisig_\(SAFE)_\(H3)",
    "txStatus":"SUCCESS","executionInfo":{"type":"MULTISIG","nonce":5},"txInfo":{"type":"Custom"}}},
  {"type":"TRANSACTION","transaction":{"id":"multisig_\(SAFE)_\(H4)","timestamp":1778190000000,
    "txStatus":"FAILED","executionInfo":{"type":"MULTISIG","nonce":4},"txInfo":{"type":"Custom"}}},
  {"type":"TRANSACTION","transaction":{"id":"transfer_\(SAFE)_e1015fc6905859c69","timestamp":1778180000000,
    "txStatus":"SUCCESS","txInfo":{"type":"Transfer","direction":"INCOMING"}}},
  {"type":"TRANSACTION","transaction":{"id":"multisig_\(SAFE)_\(H5)","timestamp":1778170000000,
    "txStatus":"SUCCESS","executionInfo":{"type":"MULTISIG","nonce":3},
    "txInfo":{"type":"Custom","to":{"value":"0x40A2aCCbd92BCA938b02010E17A5b8929b49130D"},"value":"0",
      "methodName":"multiSend","actionCount":3,"isCancellation":false}}},
  {"type":"TRANSACTION","transaction":{"id":"multisig_\(SAFE)_\(H6)","timestamp":1778160000000,
    "txStatus":"SUCCESS","executionInfo":{"type":"MULTISIG","nonce":2},
    "txInfo":{"type":"SettingsChange","dataDecoded":{"method":"setFallbackHandler",
      "parameters":[{"name":"handler","type":"address","value":"0xfd0732Dc9E303f09fCEf3a7388Ad10A83459Ec99"}]}}}}
 ]}
""")
let history = SafeGatewayShape.history(historyBody) ?? []
check(history.map { $0["safeTxHash"] as? String ?? "" } == [H, H2, H5, H6],
      "only EXECUTED MULTISIG rows land: the date label, the undated row, the failed one and the incoming transfer do not")
check(!history.contains { ($0["safeTxHash"] as? String) == H3 },
      "a row the parse cannot date is DROPPED, never dated now")
check(history.first?["executionDate"] as? String == "2026-05-08T00:26:39Z",
      "the execution time becomes the ISO 8601 date the closing row is filed under")
check(history.first?["isExecuted"] as? Bool == true && history.first?["nonce"] as? Int == 7,
      "an executed row says so, with its nonce")
check(history.first?["safe"] as? String == SAFE, "the Safe comes off the id")
check(history.first?["to"] as? String == "0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48",
      "an ERC-20 transfer is addressed to its TOKEN, as the service's row is")
let decodedTransfer = history.first?["dataDecoded"] as? [String: Any]
let transferParams = decodedTransfer?["parameters"] as? [[String: Any]]
check(decodedTransfer?["method"] as? String == "transfer"
        && transferParams?.first?["value"] as? String == "0xabcdefabcdefabcdefabcdefabcdefabcdefabcd"
        && transferParams?.last?["value"] as? String == "1500000000",
      "…with the recipient and the raw amount where describe() reads a transfer")
check(history[1]["to"] as? String == "0xabcdefabcdefabcdefabcdefabcdefabcdefabcd"
        && history[1]["value"] as? String == "1000000000000000000",
      "a native send carries its recipient and its wei")
check(history[2]["actionCount"] as? Int == 3 && history[2]["dataDecoded"] == nil,
      "a batch carries the gateway's count, and no invented decoded calls")
check((history[3]["dataDecoded"] as? [String: Any])?["method"] as? String == "setFallbackHandler"
        && history[3]["to"] as? String == SAFE,
      "a settings change carries its decoded call, addressed to the Safe")
check(SafeGatewayShape.history(historyBody, cap: 2)?.count == 2, "the cap holds")
check(SafeGatewayShape.history(json(#"{"results":[]}"#))?.isEmpty == true,
      "an empty history is an empty list, not nil")
check(SafeGatewayShape.history(nil) == nil, "a refused history read is nil, never an empty history")
check(SafeGatewayShape.history(json(#"{"count":0}"#)) == nil, "a body with no results is unreadable")
check(SafeGatewayShape.isHash(H) && !SafeGatewayShape.isHash("0x1234") && !SafeGatewayShape.isHash("multisig"),
      "a safeTxHash is 0x and 64 hex digits, nothing shorter")

// ─── POST …/transactions/{safeTxHash}/confirmations ───
// The gateway's `addConfirmation` body, which `SafeSigner.post` sends first.
let body = SafeGatewayShape.confirmationBody(signature: "0xabcd")
check(body.count == 1 && body["signedSafeTxHash"] as? String == "0xabcd",
      "the gateway confirmation is ONE field, signedSafeTxHash — not the service's `signature`")

if failed > 0 { print("\n✗ \(failed) gateway-shape check(s) failed"); exit(1) }
SWIFT

xcrun swiftc -O -o "$TMP/safegw" "$SHAPE" "$TMP/main.swift" 2>&1 | grep -v '^ *$' || true
[[ -x "$TMP/safegw" ]] || { echo "✗ the harness did not compile — SafeGatewayShape.swift is no longer Foundation-only"; exit 1; }
"$TMP/safegw"

# --- does this check catch anything? (--self-test) -----------------------------
if [[ "${1:-}" == "--self-test" ]]; then
  echo
  echo "self-test: each mutation below MUST be caught"
  st_fail=0
  expect_caught() {
    local what="$1"; shift
    if "$@" >/dev/null 2>&1; then echo "  FAIL not caught: $what"; st_fail=1
    else echo "  ok   caught: $what"; fi
  }

  # A bridge that went back to the exhausted pool.
  M="$TMP/mut-bridge.swift"
  sed "s|$GATEWAY_HOST|$TXSERVICE_HOST/tx-service|" "$B" > "$M"
  expect_caught "SafeBridge reading api.safe.global again" wiring "$M"

  # A bridge that kept a path the gateway does not serve.
  M2="$TMP/mut-path.swift"
  { cat "$B"; echo 'let dead = "\(baseURL(chain))/multisig-transactions/x/"' } > "$M2"
  expect_caught "a /multisig-transactions/ read the gateway has no route for" wiring "$M2"

  # The two closings, each undone.
  M3="$TMP/mut-failed.swift"
  sed 's/let failed = executed \&\& (tx\["isSuccessful"\] as? Bool) == false/let failed = false/' "$B" > "$M3"
  cmp -s "$B" "$M3" && { echo "✗ the break for a failed Safe transaction changed nothing"; exit 1; }
  expect_caught "a failed Safe transaction closed as one that went through" closing "$M3"
  M4="$TMP/mut-rival.swift"
  sed 's/SafeGatewayShape.rivalExecuted(/Optional.some(/' "$B" > "$M4"
  expect_caught "a transaction called replaced with no rival seen" closing "$M4"

  # The four traps, each mutated in the shape file itself — a check that cannot
  # fail when the code is wrong is a check that certifies nothing.
  mutate_shape() {   # <perl-expr> <name>
    local out="$TMP/mut-shape.swift"
    perl -0pe "$1" "$SHAPE" > "$out"
    if ! cmp -s "$out" "$SHAPE"; then
      if xcrun swiftc -O -o "$TMP/mutbin" "$out" "$TMP/main.swift" 2>/dev/null && "$TMP/mutbin" >/dev/null 2>&1; then
        echo "  FAIL not caught: $2"; st_fail=1
      else
        echo "  ok   caught: $2"
      fi
    else
      echo "  FAIL mutation never applied (anchor drifted): $2"; st_fail=1
    fi
  }
  # TRAP 1 — stop unwrapping {value}.
  mutate_shape 's/if let o = any as\? \[String: Any\], let v = o\["value"\] as\? String \{/if false, let o = any as? [String: Any], let v = o["value"] as? String {/' \
               "an address left wrapped in {value} (an empty owner set)"
  # TRAP 2 — treat the zero address as a real guard.
  mutate_shape 's/\(raw == nil \|\| raw == zeroAddress\)/(raw == nil)/' \
               "the zero address read as a real guard"
  # TRAP 3 — hand milliseconds straight through.
  mutate_shape 's/f\.dateFormat = "yyyy-MM-dd.T.HH:mm:ss.Z."/f.dateFormat = "yyyy-MM-dd"/' \
               "a date that loses its time"
  # TRAP 4 — let the list's furniture through as queue entries. Mutating the
  # `type` check alone does NOTHING (furniture carries no `transaction` key at
  # all, so the next guard still drops it) and would print a passing line for a
  # mutation that never ran. The load-bearing part is that a row which yields
  # no id yields no ENTRY, so that is what is broken here.
  mutate_shape 's/!id\.isEmpty\s*\n(\s*)else \{ return nil \}/!id.isEmpty\n$1else { return "" }/' \
               "LABEL and CONFLICT_HEADER rows counted as queued transactions"
  # An unreadable body folded into an empty answer.
  mutate_shape 's/guard !owners\.isEmpty else \{ return nil \}//' \
               "a body with no owners returned as a Safe with nobody on it"

  # An undated history row dated by this pass instead of dropped.
  mutate_shape 's/let executed = iso8601\(millis: tx\["timestamp"\]\)/let executed = iso8601(millis: tx["timestamp"]) ?? Optional("2026-01-01T00:00:00Z")/' \
               "an undated history row dated now instead of dropped"
  # …a failed execution landed as if it went through.
  mutate_shape 's/\(tx\["txStatus"\] as\? String\) == "SUCCESS",/(tx["txStatus"] as? String) != nil,/' \
               "a FAILED execution counted as one that went through"
  mutate_shape 's/case "FAILED": row\["isSuccessful"\] = false/case "FAILED": row["isSuccessful"] = true/' \
               "a FAILED transaction read as one that went through"
  mutate_shape 's/!executed\.isEmpty && !executed\.contains\(hash\.lowercased\(\)\)/!executed.isEmpty/' \
               "a transaction read as its own rival"
  # …and the gateway confirmation body spelled the service's way.
  mutate_shape 's/\["signedSafeTxHash": signature\]/["signature": signature]/' \
               "the gateway confirmation sent under the service's field name"

  [[ $st_fail -eq 0 ]] || { echo "✗ a mutation went uncaught — this check certifies nothing"; exit 1; }
  echo "  ✓ every mutation caught"
fi

echo
echo "✓ safe gateway: Safe's two dialects translate, and the reads are off the exhausted pool"
