#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Casberi clear-signing self-test — ERC-7730 descriptors read on the device:
#
#   Casberi/Casberi/Model/ClearSign.swift            compiled WHOLE
#   Casberi/Casberi/Model/SafeTransaction.swift      compiled WHOLE (the reader that asks it)
#   Casberi/Casberi/Model/Keccak256.swift            their one dependency
#   Casberi/Casberi/Resources/ClearSignRegistry.json the bundled snapshot
#   scripts/support/clearsign-vectors.json           the registry's OWN test vectors
#
# WHY. The Safe sign block is the one screen where a fluent wrong summary costs
# money, and a descriptor-driven summary is fluent by construction. So this
# holds the renderer to the registry's own answers — every test transaction the
# registry ships for a contract on the Safe room's six chains, with the display
# its maintainers expect — and to the refusals that make it safe to show:
#
#   1. hostile calldata (an offset or length built to overflow) is REFUSED,
#      never a crash and never a partial reading
#   2. a `mustMatch` rule that fails withdraws the whole reading
#   3. two formats sharing a selector describe nothing (the spec's rule)
#   4. an amount whose token is unknown never lands inside a sentence
#   5. the Safe reader's own cases keep priority — a USDT `transfer` stays a
#      transfer even though USDT has a descriptor — and with no chain it never
#      asks the registry at all
#   6. the snapshot and the vectors come from the SAME registry commit
#   7. a call inside a call is drawn as one line, so the reading counts as
#      whole only when that line says the recipient, the token and the amount
#
# Pure, local, deterministic — no network, no simulator. Exit non-zero on failure.
#   scripts/clearsign-selftest.sh [--self-test]
set -euo pipefail
cd "$(dirname "$0")/.."

CLEARSIGN="Casberi/Casberi/Model/ClearSign.swift"
TX="Casberi/Casberi/Model/SafeTransaction.swift"
KECCAK="Casberi/Casberi/Model/Keccak256.swift"
BUNDLE="Casberi/Casberi/Resources/ClearSignRegistry.json"
VECTORS="scripts/support/clearsign-vectors.json"
for f in "$CLEARSIGN" "$TX" "$KECCAK" "$BUNDLE" "$VECTORS"; do
  [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# --- 6. one registry commit --------------------------------------------------------
python3 - "$BUNDLE" "$VECTORS" <<'PY' || exit 1
import json, sys
b, v = (json.load(open(p)) for p in sys.argv[1:3])
if b["source"]["commit"] != v["source"]["commit"]:
    sys.exit(f"✗ the bundle ({b['source']['commit'][:10]}) and the vectors ({v['source']['commit'][:10]}) "
             "come from different registry commits — re-run scripts/clearsign-registry.py")
if len(b["descriptors"]) < 100 or len(v["vectors"]) < 300:
    sys.exit("✗ the snapshot shrank below 100 descriptors / 300 vectors — the generator lost most of the registry")
PY

# ClearSign.swift must stay compilable whole: it may reach nothing but Foundation.
CODE=$(grep -vE '^[[:space:]]*//' "$CLEARSIGN")
for reach in 'URLSession' 'import SwiftUI' 'import SwiftData' 'import UIKit' 'UserDefaults' 'WalletStore'; do
  printf '%s' "$CODE" | grep -q "$reach" \
    && { echo "✗ ClearSign.swift reached $reach — it must stay Foundation-only (and never read a descriptor off the network)"; exit 1; }
done

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation

var failed = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { print("  ✗ \(what)"); failed += 1 }
}
func bytes(_ h: String) -> [UInt8] {
    var s = h.hasPrefix("0x") ? String(h.dropFirst(2)) : h
    var out: [UInt8] = []
    while s.count >= 2 { out.append(UInt8(s.prefix(2), radix: 16)!); s.removeFirst(2) }
    return out
}
func hex(_ b: [UInt8]) -> String { "0x" + Keccak256.hexString(b) }
func word(_ n: UInt64) -> [UInt8] {
    Array(repeating: 0, count: 24) + (0..<8).map { UInt8((n >> (8 * (7 - $0))) & 0xff) }
}

let args = CommandLine.arguments
let registry = try! JSONDecoder().decode(ClearSign.Registry.self,
                                         from: Data(contentsOf: URL(fileURLWithPath: args[1])))
let root = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: args[2]))) as! [String: Any]

// --- the registry's own vectors ------------------------------------------------------
// Allowed to differ, each with its reason. A stale allowance fails too.
let allowed: [String: String] = [
    // The WCT descriptor names its own token (metadata.token: WCT, 18), which
    // the renderer uses; the registry's fixture gives its data provider no WCT,
    // so its expected output is the bare integer. Ours is the better reading.
    "walletconnect/testsv2/calldata-wct": "descriptor names its own token",
]
var passed = 0, allowedSeen = Set<String>()
let vectors = root["vectors"] as! [[String: Any]]
for v in vectors {
    let file = v["file"] as! String
    let tokens = (v["tokens"] as? [String: [String: Any]]) ?? [:]
    let names = (v["names"] as? [String: String]) ?? [:]
    let collections = (v["collections"] as? [String: String]) ?? [:]
    var style = ClearSign.Style.canonical
    style.token = { a in
        guard let t = tokens[a], let tk = t["ticker"] as? String, let d = t["decimals"] as? Int else { return nil }
        return ClearSign.Token(ticker: tk, decimals: d)
    }
    style.name = { names[$0] }
    style.collection = { collections[$0] }
    let expected = v["expected"] as! [String: Any]
    var diffs: [String] = []
    if let r = ClearSign.describe(chainId: v["chainId"] as! Int, to: v["to"] as! String,
                                  data: bytes(v["data"] as! String), value: v["value"] as! String,
                                  from: v["from"] as? String, style: style, registry: registry) {
        if let intent = expected["intent"] as? String, intent != r.intent {
            diffs.append("intent \(r.intent) ≠ \(intent)")
        }
        if let sentence = expected["interpolatedIntent"] as? String, sentence != r.sentence {
            diffs.append("sentence \(r.sentence ?? "nil") ≠ \(sentence)")
        }
        let got = r.lines.map { "\($0.label)=\($0.value)" }
        // An EMPTY expected value is the registry tool declining to render
        // embedded calldata; any value of ours stands there.
        let want = ((expected["fields"] as? [[String: Any]]) ?? []).enumerated().map { i, f -> String in
            let w = "\(f["label"] as? String ?? "")=\(f["value"] as? String ?? "")"
            return w.hasSuffix("=") && i < got.count && got[i].hasPrefix(w) ? got[i] : w
        }
        if got != want { diffs.append("fields \(got) ≠ \(want)") }
    } else {
        diffs.append("no reading")
    }
    if diffs.isEmpty {
        passed += 1
    } else if allowed[file] != nil {
        allowedSeen.insert(file)
    } else {
        check(false, "\(file) — \(v["description"] ?? ""): " + diffs.joined(separator: "; "))
    }
}
for file in allowed.keys where !allowedSeen.contains(file) {
    check(false, "allowance for \(file) is stale — it matches now; delete it")
}
check(passed >= 300, "only \(passed) registry vectors matched")

// --- 1. hostile calldata ---------------------------------------------------------------
// Uniswap's `exactInput((bytes path, …) params)` — a dynamic tuple, so every
// offset and length word is reachable from the outside.
let router = "0x68b3465833fb72a70ecdf485e0e4c7bd8665fc45"
let exactInput = registry.descriptors[registry.contracts["1:" + router]!].formats
    .first { $0.key.hasPrefix("exactInput(") }!
let selector = ClearSign.Function(key: exactInput.key)!.selector
func hostile(_ tail: [UInt8], _ what: String) {
    let r = ClearSign.describe(chainId: 1, to: router, data: selector + tail, registry: registry)
    check(r == nil, "hostile calldata was described: \(what)")
}
hostile(word(UInt64.max), "tuple offset near UInt64.max")
hostile(word(UInt64(Int32.max)), "tuple offset past the buffer")
hostile(word(0x20) + word(0x80) + word(0x20), "tuple head truncated")
// params at 0x20; inside it `path`'s offset 0x80 lands on the sixth word,
// which claims a length of 2^31 over a 192-byte buffer.
hostile(word(0x20) + word(0x80) + word(0) + word(1) + word(1) + word(UInt64(Int32.max)),
        "bytes length near Int32.max")
hostile(word(0x20) + word(0x80) + word(0) + word(1) + word(1) + word(UInt64.max),
        "bytes length near UInt64.max")
hostile([], "no arguments at all")
hostile([0x01, 0x02], "a stub under one word")

// --- 2, 3. a synthetic registry ---------------------------------------------------------
let synthetic = """
{"source":{"repo":"x","commit":"x","date":"x"},
 "contracts":{"1:0x00000000000000000000000000000000000000aa":0,"1:0x00000000000000000000000000000000000000bb":1},
 "tokens":{},
 "descriptors":[
  {"owner":"Test","name":"Guarded","formats":[
    {"key":"guarded(uint256 mode,uint256 amount)","intent":"Guarded","interpolatedIntent":"Move {amount}",
     "fields":[{"path":"mode","visible":{"mustMatch":["1"]}},
               {"path":"amount","label":"Amount","format":"tokenAmount","params":{"token":"0x00000000000000000000000000000000000000cc"}}]}]},
  {"owner":"Test","name":"Twins","formats":[
    {"key":"twin(uint256 a)","intent":"One","fields":[]},
    {"key":"twin(uint256 b)","intent":"Two","fields":[]},
    {"key":"same(uint256 a)","intent":"One","fields":[]},
    {"key":"same(uint256 a)","intent":"Two","fields":[]}]}
 ]}
"""
let fake = try! JSONDecoder().decode(ClearSign.Registry.self, from: Data(synthetic.utf8))
let guardedSel = ClearSign.Function(key: "guarded(uint256 mode,uint256 amount)")!.selector
let guardedTo = "0x00000000000000000000000000000000000000aa"
let ok = ClearSign.describe(chainId: 1, to: guardedTo, data: guardedSel + word(1) + word(5_000_000), registry: fake)
check(ok != nil, "a call that passes mustMatch was not described")
check(ClearSign.describe(chainId: 1, to: guardedTo, data: guardedSel + word(2) + word(5_000_000),
                         registry: fake) == nil,
      "a failed mustMatch still produced a reading")
let twinSel = ClearSign.Function(key: "twin(uint256 a)")!.selector
check(ClearSign.describe(chainId: 1, to: "0x00000000000000000000000000000000000000bb",
                         data: twinSel + word(1), registry: fake) == nil,
      "two formats sharing a selector still described a call")

check(ClearSign.describe(chainId: 1, to: "0x00000000000000000000000000000000000000bb",
                         data: ClearSign.Function(key: "same(uint256 a)")!.selector + word(1), registry: fake) == nil,
      "one function described twice still described a call")

// --- 4. an unknown token never lands inside a sentence ----------------------------------
var app = ClearSign.Style.canonical
app.rawFallbacks = false
let unknown = ClearSign.describe(chainId: 1, to: guardedTo, data: guardedSel + word(1) + word(5_000_000),
                                 style: app, registry: fake)
check(unknown?.sentence == nil, "an unknown token's amount landed in a sentence: \(unknown?.sentence ?? "")")
check(unknown?.lines.first?.value.hasPrefix("5000000 base units of") == true,
      "an unknown token's amount is not stated in base units: \(unknown?.lines.first?.value ?? "nil")")
app.token = { _ in ClearSign.Token(ticker: "USDC", decimals: 6) }
let known = ClearSign.describe(chainId: 1, to: guardedTo, data: guardedSel + word(1) + word(5_000_000),
                               style: app, registry: fake)
check(known?.sentence == "Move 5 USDC", "a known token's sentence reads \(known?.sentence ?? "nil")")

// --- 5. the Safe reader keeps priority ---------------------------------------------------
// `SafeCalldata.read` opens the BUNDLED snapshot (ClearSign.shared), which the
// harness places beside this binary.
check(ClearSign.shared != nil, "the bundled snapshot did not load from beside the binary")
let usdt = "0xdac17f958d2ee523a2206206994597c13d831ec7"
let safe = "0x00000000000000000000000000000000000000ee"
let transfer = hex(Array(bytes(SafeCalldata.selector("transfer(address,uint256)"))) + word(0xabc) + word(7))
if case .erc20Transfer = SafeCalldata.read(data: transfer, to: usdt, value: "0", safe: safe, chainId: 1) {} else {
    check(false, "a USDT transfer was not read as a transfer once the registry was open")
}
// A Morpho call the reader has no case for (not a transfer/approve/transferFrom).
let named: Set<String> = ["0xa9059cbb", "0x095ea7b3", "0x23b872dd"]
let morpho = vectors.first {
    ($0["file"] as! String).hasPrefix("morpho/") && ($0["chainId"] as! Int) == 1
        && !named.contains(String(($0["data"] as! String).prefix(10)))
}!
let described = SafeCalldata.read(data: morpho["data"] as! String, to: morpho["to"] as! String,
                                  value: "0", safe: safe, chainId: 1)
if case .described(let r) = described {
    check(r.owner != nil && !r.lines.isEmpty, "a described Morpho call carries no owner or lines")
} else {
    check(false, "a Morpho call the registry describes read as \(described)")
}
if case .undecoded = SafeCalldata.read(data: morpho["data"] as! String, to: morpho["to"] as! String,
                                       value: "0", safe: safe) {} else {
    check(false, "with no chain the reader still asked the registry")
}

// --- 7. a call inside a call -------------------------------------------------------------
// The inner call is drawn as its headline alone. Whatever that leaves out is
// left out of the screen, so the reading must not count as whole.
func dynamic(_ b: [UInt8]) -> [UInt8] {
    word(UInt64(b.count)) + b + [UInt8](repeating: 0, count: (32 - b.count % 32) % 32)
}
func offsets(_ tails: [[UInt8]]) -> [UInt8] {
    var at = tails.count * 32, out: [UInt8] = []
    for t in tails { out += word(UInt64(at)); at += t.count }
    return out + tails.reduce([], +)
}
func sel(_ s: String) -> [UInt8] { bytes(SafeCalldata.selector(s)) }
func addr(_ a: String) -> [UInt8] { [UInt8](repeating: 0, count: 12) + bytes(a) }
let payee = "0x1111111111111111111111111111111111111111"
let usdcToken = "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48"
let aave = "0x87870bca3f3fd6335c3f4ce8392d69350b4fa4e2", wsteth = "0x7f39c581f595b53c5cb19bd0b3f8da6c935e2ca0"
let batcher = "0x2cc8475177918e8c4d840150b68815a4b6f0f5f3"
var named6 = ClearSign.Style.canonical
named6.rawFallbacks = false
named6.token = { $0 == usdcToken ? .init(ticker: "USDC", decimals: 6) : $0 == wsteth ? .init(ticker: "wstETH", decimals: 18) : nil }
func readCall(_ to: String, _ data: [UInt8]) -> SafeCalldata {
    SafeCalldata.read(data: hex(data), to: to, value: "0", safe: safe, chainId: 1, style: named6)
}
func multicall(_ calls: [[UInt8]]) -> [UInt8] {
    sel("multicall(bytes[])") + word(32) + word(UInt64(calls.count)) + offsets(calls.map(dynamic))
}
func batchExecute(_ calls: [(to: String, value: UInt64, data: [UInt8])]) -> [UInt8] {
    sel("batchExecute((address,uint256,bytes)[])") + word(32) + word(UInt64(calls.count))
        + offsets(calls.map { addr($0.to) + word($0.value) + word(96) + dynamic($0.data) })
}
let withdraw = sel("withdraw(address,uint256,address)") + addr(usdcToken) + word(5_000_000) + addr(payee)
let send = sel("transfer(address,uint256)") + addr(payee) + word(1_000_000_000_000_000_000)
let unknownCall = [UInt8](arrayLiteral: 0xde, 0xad, 0xbe, 0xef) + word(1)
let alone = readCall(aave, withdraw)
check(alone.isFullyReadable, "Aave's own withdraw, its amount and recipient on its lines, reads as not whole")
let wrapped = readCall(aave, multicall([withdraw]))
if case .described(let r) = wrapped {
    check(r.lines == [.init(label: "Call", value: "Withdraw")], "Aave's multicall is drawn as \(r.lines)")
} else { check(false, "Aave's multicall is no longer described") }
check(!wrapped.isFullyReadable, "a withdraw inside Aave's multicall, its amount and recipient left out, counts as read")
let whole = readCall(batcher, batchExecute([(wsteth, 0, send)]))
if case .described(let r) = whole {
    check(r.lines.first?.value == "Send 1 wstETH to \(payee)", "the batched transfer is drawn as \(r.lines)")
} else { check(false, "Ledger's batch is no longer described") }
check(whole.isFullyReadable, "a transfer inside a batch, its recipient, token and amount all drawn, counts as unread")
check(!readCall(batcher, batchExecute([(wsteth, 7, send)])).isFullyReadable, "an inner call that sends ETH nobody says counts as read")
check(!readCall(batcher, batchExecute([(wsteth, 0, send), (payee, 0, unknownCall)])).isFullyReadable,
      "a batch with one undescribed call in it counts as read")
check(!readCall(batcher, batchExecute([(payee, 7, [])])).isFullyReadable, "a bare payment inside a batch, its amount left out, counts as read")
check(!readCall(batcher, batchExecute([(aave, 0, multicall([withdraw]))])).isFullyReadable, "a call two levels down is cut and counts as read")
named6.token = { _ in nil }
check(!readCall(batcher, batchExecute([(wsteth, 0, send)])).isFullyReadable,
      "an inner transfer whose amount could not be stated counts as read")
// A deadline left off the line is when, not what: it alone never counts.
let nested = """
{"source":{"repo":"x","commit":"x","date":"x"},
 "contracts":{"1:0x00000000000000000000000000000000000000aa":0},
 "tokens":{},
 "descriptors":[{"owner":"Test","name":"Wrap","formats":[
    {"key":"wrap(bytes inner)","intent":"Wrap","fields":[
       {"path":"inner","label":"Call","format":"calldata","params":{"calleePath":"@.to"}}]},
    {"key":"pay(address to,uint256 until)","intent":"Pay","interpolatedIntent":"Pay {to}","fields":[
       {"path":"to","label":"To","format":"addressName"},{"path":"until","label":"Until","format":"date"}]},
    {"key":"tip(address to,address tipped)","intent":"Pay","interpolatedIntent":"Pay {to}","fields":[
       {"path":"to","label":"To","format":"addressName"},{"path":"tipped","label":"Tip to","format":"addressName"}]}]}]}
"""
let wraps = try! JSONDecoder().decode(ClearSign.Registry.self, from: Data(nested.utf8))
func leaves(_ inner: [UInt8]) -> Bool? {
    ClearSign.describe(chainId: 1, to: guardedTo, data: sel("wrap(bytes)") + word(32) + dynamic(inner), registry: wraps)?.leavesOut
}
check(leaves(sel("pay(address,uint256)") + addr(payee) + word(1_800_000_000)) == false, "a deadline left off the line makes a call unread")
check(leaves(sel("tip(address,address)") + addr(payee) + addr(usdt)) == true, "a second address left off the line counts as read")

print("  \(passed)/\(vectors.count) registry vectors match (\(allowedSeen.count) allowed)")
if failed > 0 { print("\n✗ \(failed) clear-signing check(s) failed"); exit(1) }
SWIFT

build() {   # <clearsign.swift> <out>
  xcrun swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone -o "$2" "$1" "$TX" "$KECCAK" "$TMP/main.swift" 2>/dev/null
}
run() {     # <binary>
  cp "$BUNDLE" "$(dirname "$1")/ClearSignRegistry.json"
  "$1" "$BUNDLE" "$VECTORS"
}
echo "clearsign-selftest: compiling ClearSign + SafeTransaction + Keccak256 WHOLE…"
build "$CLEARSIGN" "$TMP/run" \
  || { echo "✗ the harness did not compile — ClearSign.swift is no longer Foundation-only"; exit 1; }
run "$TMP/run" || exit 1

# --- does this check catch anything? (--self-test) -------------------------------------
if [[ "${1:-}" == "--self-test" ]]; then
  echo
  echo "self-test: each mutation below MUST be caught"
  st_fail=0
  mkdir -p "$TMP/mut"
  mutate() {   # <perl-expr> <name>
    local out="$TMP/mut/ClearSign.swift"
    perl -0pe "$1" "$CLEARSIGN" > "$out"
    if cmp -s "$out" "$CLEARSIGN"; then
      echo "  FAIL mutation never applied (anchor drifted): $2"; st_fail=1; return
    fi
    if build "$out" "$TMP/mut/run" && run "$TMP/mut/run" >/dev/null 2>&1; then
      echo "  FAIL not caught: $2"; st_fail=1
    else
      echo "  ok   caught: $2"
    fi
  }
  mutate 's/parts\.allSatisfy\(\\\.clean\) else \{ return nil \}/true else { return nil }/' \
         "an unclean value allowed inside a sentence"
  mutate 's/return values\.allSatisfy\(\{ matches\(\$0, list\) \}\) \? \.hidden : \.refused/return .hidden/' \
         "a failed mustMatch hidden instead of refused"
  mutate 's/(candidates\.filter\(\{ \$0\.format\.when == nil \}\)\.count) <= 1/$1 <= 2/' \
         "a duplicate selector no longer refused"
  mutate 's/guard let length = int\(data, at\), length <= data\.count - at - 32 else \{ return nil \}/guard let length = int(data, at) else { return nil }/' \
         "a bytes length no longer bounded by the buffer"
  mutate 's/let cut = padded\.index\(padded\.endIndex, offsetBy: -decimals\)/let cut = padded.index(padded.endIndex, offsetBy: -decimals + 1)/' \
         "token decimals shifted by one"
  mutate 's/!less\(word, threshold\)/less(word, threshold)/' \
         "the unlimited threshold compared the wrong way"
  mutate 's/clean: true, leavesOut: reading\.headlineLeavesOut\)/clean: true)/' \
         "a call inside a call cut to its headline and counted as read"
  mutate 's/name\(callee\), clean: false, leavesOut: true\)/name(callee), clean: false)/' \
         "an undescribed inner call counted as read"
  mutate 's/var headlineLeavesOut = !ctx\.valueSaid && /var headlineLeavesOut = false \&\& /' \
         "ETH sent by an inner call left unsaid"
  mutate 's/, field\.format != "date", field\.format != "duration"//' \
         "a deadline counted as money left out"
  mutate 's/case \.address: return "address"/case .address: return "addr"/' \
         "a canonical type spelled wrong (every selector changes)"
  (( st_fail == 0 )) || { echo "✗ a mutation survived"; exit 1; }
  echo "  ✓ every mutation caught"
fi

echo
echo "✓ clear signing: the registry's own vectors read as its maintainers expect, and every refusal holds"
