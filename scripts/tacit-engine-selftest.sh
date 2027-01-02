#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Tacit, read only. Casberi opens a Tacit account a person ALREADY has, with
# the key their co-signer's wallet makes by signing Tacit's fixed message, and
# reads it through Tacit's own wallet in a hidden web view. This holds:
#   - the key is Tacit's, byte for byte: the pinned message, its EIP-191
#     digest, SHA-256 of the signature, and a high-s signature refused. The
#     vector is Tacit's own test wallet (`tests/identity-message.test.mjs`),
#     its signature computed with ethers 6 on 2026-11-24;
#   - the engine cannot send: its wallet is opened with no provider, it calls
#     none of the wallet's moving methods, its page can reach no host, and
#     every request passes the host check before it leaves;
#   - the wallet file is the pinned one.
set -euo pipefail
cd "$(dirname "$0")/.."
M="Casberi/Casberi/Model"
SRC="$M/TacitIdentity.swift"
ENGINE="$M/TacitEngine.swift"
JS="tools/tacit-engine/src/engine.js"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }

cat > "$work/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
func bytes(_ hex: String) -> [UInt8] {
    var out: [UInt8] = []; var i = hex.startIndex
    while i < hex.endIndex { let j = hex.index(i, offsetBy: 2); out.append(UInt8(hex[i..<j], radix: 16)!); i = j }
    return out
}
func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02x", $0) }.joined() }
typealias T = TacitIdentity

// The message, pinned: one character off opens a different, empty account.
check(T.message == "Tacit identity\n\nSigning this creates your Tacit private key. Anyone who has this signature controls all of your Tacit funds.\n\nSign it only in a Tacit app you trust. Every Tacit app asks for exactly this message.\n\nnetwork: mainnet\nversion: 1",
      "the identity message is not Tacit's")
check(T.message.utf8.count == 240, "the message's length moved")
check(T.messageHex.hasPrefix("0x5461636974206964656e74697479") && T.messageHex.count == 2 + 2 * 240, "personal_sign's parameter is not the message's bytes")
// What the wallet signs: ethers' hashMessage of the same words.
check(hex(T.digest) == "13cd0bd6ddabffa3fa8971170d9b55a934cf917eae507135bd62dc705b7e5944", "the EIP-191 digest is not the message's")

// Tacit's test wallet: its signature over the message, and the key that makes.
let signature = bytes("39be0db0be35278658a49b95b2291961de3c1ec8ada6ab675fd6af8377d4fd8a726dfaeb9b9cc7c878aa529c16242d84a19ad83d8069866a71a748bcdc8f53ba1c")
check((try? T.key(fromSignature: signature)).map(hex) == "f05bf1d9bb3fbe2766822069f56d6abeb47b00ea07c25e9357189dc8dc036f92",
      "the test wallet's signature does not make Tacit's key")

// The same signature in its high form (r, n - s, the other v) is refused,
// never normalised: hashing it would open another account.
let n = bytes("fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141")
var high = signature
var borrow = 0
for i in stride(from: 31, through: 0, by: -1) {
    let d = Int(n[i]) - Int(high[32 + i]) - borrow
    high[32 + i] = UInt8((d + 256) % 256); borrow = d < 0 ? 1 : 0
}
high[64] = 28
var refused = false
do { _ = try T.key(fromSignature: high) } catch T.Failure.notCanonical { refused = true } catch {}
check(refused, "a high-s signature is not refused")

// Malformed answers make nothing.
var badV = signature; badV[64] = 0
for bad in [Array(signature.dropLast()), signature + [0], badV, []] {
    var threw = false
    do { _ = try T.key(fromSignature: bad) } catch T.Failure.malformed { threw = true } catch {}
    check(threw, "a malformed signature (\(bad.count) bytes) is not refused")
}

// Tacit's prfBytesToScalar: a valid scalar stands; zero and the order do not.
let one = [UInt8](repeating: 0, count: 31) + [1]
check(T.scalar(one) == one, "a valid scalar is changed")
check(T.scalar([UInt8](repeating: 0, count: 32)) != [UInt8](repeating: 0, count: 32), "zero stands as a key")
check(T.scalar(n) != n && T.scalar([UInt8](repeating: 0xff, count: 32)) != [UInt8](repeating: 0xff, count: 32),
      "a value at or past the curve's order stands as a key")

// Starfish, Tacit's second chain: its own message, and the root Tacit's own
// code makes of the same test wallet's signature (2026-12-16).
check(T.starfishMessage.utf8.count == 414 && T.starfishMessage != T.message, "Starfish's message is not Tacit's")
check(hex(T.starfishDigest) == "99a8a360b1372c4565da27ca064f9002b4eee525539d1376a1578d46ea046475", "Starfish's digest is not its message's")
let starfish = bytes("15eb764878d12f3b7b91853defb70d863eb2572445e77974ac0d94e549fd0123006088edece30d6dbfbdd2fc07c7ff57a0ec58a73edf757815eadcee932ef88f1c")
check((try? T.starfishRoot(fromSignature: starfish)).map(hex) == "81980de7b361dfadeb61bc26ee69d233bde67902af5e56949cf2361479dccf5c", "the test wallet's signature does not make its Starfish root")
check((try? T.starfishRoot(fromSignature: high)) == nil && (try? T.starfishRoot(fromSignature: badV)) == nil, "a bad signature makes a Starfish root")

// Wei, 0x-hex, as ETH.
typealias W = TacitEngineWire
check(W.eth("0xde0b6b3a7640000") == 1 && W.eth("0x0") == 0 && W.eth("0x2386f26fc10000") == Decimal(string: "0.01"), "wei is misread")
// The Tacit chain counts TAC in 8 decimals.
check(W.tac("0x3b9aca00") == 10 && W.tac("0x1") == Decimal(string: "0.00000001") && W.tac("zz") == nil, "chain units are misread as TAC")
check(W.eth("12") == nil && W.eth("0x") == nil && W.eth("0xzz") == nil && W.eth("0x" + String(repeating: "f", count: 65)) == nil, "nonsense reads as an amount")

// The proven spend a stuck Starfish move needs (2026-12-21): kept whole or not
// at all, by its move, and gone with it.
typealias S = StarfishSpends
S.folder = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("spends-\(UUID().uuidString)")
let whole = "0x" + String(repeating: "ab", count: 124_794)
check(!S.has("ff01") && S.keep(whole, id: "ff01") && S.has("ff01") && S.read("ff01") == whole, "a proven spend is not kept as it was")
check(S.keep(whole, id: "local:9A-1") && S.has("local:9A-1"), "a spend its leader never took is not kept")
check(!S.keep(String(whole.dropLast()), id: "ff02") && !S.keep("0xzz", id: "ff02") && !S.keep("0x" + String(repeating: "ab", count: 126_977), id: "ff02") && !S.has("ff02"), "a spend Ethereum would refuse is kept")
check(S.name("../../x") == "x" && S.name("/") == nil, "an id reaches out of its folder")
S.keepOnly([], now: .now)
check(S.has("ff01"), "a spend goes before its move is written")
S.keepOnly(["ff01"], now: .now.addingTimeInterval(120))
check(S.has("ff01") && !S.has("local:9A-1"), "a waiting move's spend goes, or a landed one's stays")
try? FileManager.default.removeItem(at: S.folder!)

// Which requests to Tacit's servers keep a Tor route of their own: an ask that
// names your key, and each send with its receipts, never side by side.
let chain = "https://tacit-chain-leader.onrender.com", star = "https://api.tacit.finance/v2-beta"
func route(_ url: String, _ method: String = "GET") -> TacitRoute? { TacitRoute.of(URL(string: url)!, method: method) }
let mine = route(chain + "/address/key/02ab"), theirs = route(chain + "/address/key/03cd")
if case .address? = mine, case .address? = theirs { check(mine != theirs, "two keys are asked for on one route") } else { check(false, "the ask that names your key rides the host's own route") }
check(route(chain + "/spend", "POST") == .spend && route(star + "/spend", "POST") == .spend && route(chain + "/forced", "POST") == .spend, "a private send rides the host's own route")
check(route(chain + "/receipt/0xABcd") == .receipt("abcd") && TacitRoute.id("ABCD") == "abcd", "a receipt is not asked on its send's route")
check(route(chain + "/fee") == nil && route(star + "/blocks") == nil && route(chain + "/spend") == nil, "a read that names nobody takes a route of its own")
check(route("https://mempool.space/api/address/bc1q/utxo") == nil, "another host's route is changed")

// Let go for one that paid more is not refused for good.
func said(_ status: String, _ error: String?) -> Bool { W.ShieldStatus(ok: true, http: 200, status: status, error: error, height: nil).evicted }
check(said("refused", "Another spend took its place") && said("refused", "mempool is full"), "a spend let go of for now reads as refused for good")
check(!said("refused", "nullifier already spent") && !said("refused", nil) && !said("landed", "took its place"), "a refused spend reads as let go for now")

if failures > 0 { print("\(failures) assertion(s) failed"); exit(1) }
print("  ok   Tacit's message, its test wallet's key, a high-s and a malformed signature, wei and chain units")
SWIFT

# The wire is pure but leans on the Privacy Pools wire's envelope types.
cat > "$work/stub.swift" <<'SWIFT'
import Foundation
enum PrivacyEngineWire { struct Failure: Error, Equatable, Decodable { let name: String; let message: String } }
SWIFT
OTHERS=("$M/Keccak256.swift" "$M/TacitEngineWire.swift" "$M/StarfishSpends.swift" "$work/stub.swift")

xcrun swiftc -O "$SRC" "${OTHERS[@]}" "$work/main.swift" -o "$work/t" 2>&1 | grep -v "^$" || true
[[ -x "$work/t" ]] || fail "the shipped source did not compile"
"$work/t" || fail "assertions failed against the shipped source"

mutate() {
  local why="$1" expr="$2"
  cp "$SRC" "$work/m.swift"
  perl -0pi -e "$expr" "$work/m.swift"
  cmp -s "$SRC" "$work/m.swift" && fail "mutation matched nothing: $why"
  xcrun swiftc -O "$work/m.swift" "${OTHERS[@]}" "$work/main.swift" -o "$work/m" >/dev/null 2>&1 || fail "mutation did not compile: $why"
  if "$work/m" >/dev/null 2>&1; then fail "mutation SURVIVED — $why"; fi
  print "  ok   catches  $why"
}
mutate "a high-s signature is hashed"      's/guard !greater\(Array\(signature\[32\.\.<64\]\), halfOrder\) else \{ throw Failure\.notCanonical \}//'
mutate "the message loses a word"          's/Every Tacit app asks for exactly this message\./Every Tacit app asks for this message./'
mutate "the network line moves"            's/"network: mainnet"/"network: signet"/'
mutate "a bare v is taken"                 's/signature\[64\] == 27 \|\| signature\[64\] == 28 else/signature[64] <= 28 else/'
mutate "the signature is hashed in part"   's/SHA256\.hash\(data: signature\)/SHA256.hash(data: signature.dropLast())/'
mutate "the order stands as a key"         's/\|\| !greater\(order, bytes\)//'
mutate "Starfish's message loses a word"   's/a page that asks for that one has no use/a page asking for that one has no use/'
mutate "Starfish's root is under another label" 's/"tacit-v2-identity-root"/"tacit-v2-seed"/'
mutate "the digest drops the length"       's/Signed Message:\\n\\\(body\.count\)/Signed Message:\\n/'
mutate_wire() {
  local why="$1" expr="$2"
  cp "$M/TacitEngineWire.swift" "$work/wire.swift"
  perl -0pi -e "$expr" "$work/wire.swift"
  cmp -s "$M/TacitEngineWire.swift" "$work/wire.swift" && fail "mutation matched nothing: $why"
  xcrun swiftc -O "$SRC" "${OTHERS[@]/$M\/TacitEngineWire.swift/$work/wire.swift}" "$work/main.swift" -o "$work/m" >/dev/null 2>&1 || fail "mutation did not compile: $why"
  if "$work/m" >/dev/null 2>&1; then fail "mutation SURVIVED — $why"; fi
  print "  ok   catches  $why"
}
mutate_wire "your key is asked for beside your sends" 's/if parts\.contains\("address"\) \{ return \.address\(host \+ url\.path\) \}//'
mutate_wire "a receipt's route is not its send's"     's/return s\.hasPrefix\("0x"\) \? String\(s\.dropFirst\(2\)\) : s/return raw/'
mutate_wire "every host's reads are moved"            's/, hosts\.contains\(host\), let last/, let last/'
mutate_wire "a spend let go of is refused for good"   's/took its place\|mempool is full/nothing at all/'

# ── The engine cannot send, and its page reaches no host itself ──────────────
has() { grep -qF -- "$2" "$1" || fail "$3"; }
hasnt() { grep -qF -- "$2" "$1" && fail "$3"; true; }
has "$JS" "import './net.js';" "the engine no longer imports its network door first"
[[ "$(grep -n "^import" "$JS" | head -1)" == *"./net.js"* ]] || fail "net.js is not the engine's FIRST import"
has "$JS" "makeEvmPoolWallet({ chainId, identityKey: key, rpc: n.rpcUrl, relay: n.relayUrl ?? null })" \
    "the wallet is no longer opened view-only (rpc and relay, no provider)"
hasnt "$JS" "provider:" "the engine hands the wallet a provider: a wallet with one can send"
# Making TAC private is the engine's ONE way money moves,
# and it moves only by a permit the app checks and the co-signer signs: the
# engine proves (`.shield(`), hands it to the leader (`.offer(`, once, in
# `shieldHand`) and never sends a transaction or calls another moving verb.
[[ "$(grep -c "\.offer(" "$JS")" == "2" ]] || fail "the engine hands a deposit to the leader from somewhere new"
grep -A12 "async shieldHand" "$JS" | grep -qF ".offer(" || fail "the permit hand-off is not in shieldHand"
grep -A8 "async shieldOffer" "$JS" | grep -qF ".offer({ back: p.back, meta:" || fail "the account's hand-off carries something besides the return path"
# A lost deposit is handed again exactly as first handed (2026-12-15): asked
# first whether it landed, its submission and its return path and no more.
[[ "$(grep -c "'/spend'" "$JS")" == "1" ]] || fail "the engine posts a spend from somewhere new"
grep -A16 "async shieldAgain" "$JS" | grep -qF "if (at.includes(true)) return { landed: true };" || fail "a landed deposit would be handed again"
grep -A16 "async shieldAgain" "$JS" | grep -qF "JSON.stringify({ ...e.submission, ...e.extra })" || fail "a lost deposit is not handed again word for word"
# Back to public is the second: a withdrawal the app names the
# address of, proved with the Tacit key (`prepareWithdraw`, in `outProve`
# only) and handed to the leader once (`client.send(`, in `outHand` only).
# It pays out only to an Ethereum address; a pay to someone's Tacit address
# is not here.
[[ "$(grep -c "\.send(" "$JS")" == "1" ]] || fail "the engine hands a spend to the leader from somewhere new"
grep -A10 "async outHand" "$JS" | grep -qF "client.send(p," || fail "the withdrawal hand-off is not in outHand"
[[ "$(grep -c "prepareWithdraw(" "$JS")" == "1" ]] || fail "a withdrawal is proved from somewhere new"
body() { awk "/^  async $1\(/,/^  \},/" "$JS"; }
body outProve | grep -qF "c.prepareWithdraw(String(to), BigInt(units), {" || fail "the withdrawal is not proved in outProve to the address asked"
# Sending privately is the third: a pay to another Tacit account,
# proved only in `payProve` to the address asked, and handed through the same
# one `client.send(` in `outHand`.
[[ "$(grep -c "preparePay(" "$JS")" == "1" ]] || fail "a private pay is proved from somewhere new"
body payProve | grep -qF "c.preparePay(recipient, BigInt(units), {" || fail "the pay is not proved in payProve to the address asked"
# All three pay the chain's leader what the page showed (src/fee-held.js): its
# fee is asked again for each merge and proof, and every answer is held.
for made in shieldProve outProve payProve; do
  body "$made" | grep -qF "feeHeld(c, fee, " || fail "$made pays the leader whatever it asks"
done
has "$JS" "storage, fetchImpl: leaderFetch });" "the leader's fee is not read as it answers"
for ask in "shieldProve(units: units, fee: shown)" "payProve(to: payTo, units: units, fee: shown.fee)" "outProve(to: to, units: units, fee: shown.fee)"; do
  grep -qF -- "$ask" "$M/TacitShield.swift" "$M/TacitOut.swift" || fail "a proof is not held to the fee you were shown: $ask"
done
has "$M/TacitOut.swift" "guard TacitPermit.holds(q, to: shown) else { throw Stop.feeRose }" "a higher quote takes the place of the one you held on"
# Leaving a farm is the fourth: Tacit's own three steps
# (vendor/dapp/farm-ops.js), each once, each in its own method, proved and
# sent by Tacit's relay. Nothing joins a farm, splits a note, or unwraps one
# to a public address: those stay on Tacit's page.
for step in "harvest:farmClaim" "unbond:farmRelease" "takeOut:farmTakeOut"; do
  [[ "$(grep -c "farmOps\.${step%%:*}(" "$JS")" == "1" ]] || fail "a farm's ${step%%:*} is called from somewhere new"
  body "${step##*:}" | grep -qF "farmOps.${step%%:*}(" || fail "the farm's ${step%%:*} is not in ${step##*:}"
done
for verb in "farmOps.bond(" "lpBond(" "farmBond(" "farmOps.cut" "farmOps.redeem(" "farmRedeem(" "unwrap(" ".transfer(" "settleFromAccount" "selfSettle:" "walletSettle("; do
  hasnt "$JS" "$verb" "the engine calls $verb: a farm is only left here, through Tacit's relay"
done
has "Casberi/Casberi/Model/NetworkReach.swift" '"api.tacit.finance",' "Tacit's relay is not declared"
for verb in ".deposit(" ".withdraw(" ".sweep(" ".bridgeOut(" ".toV1(" "setArtifacts" ".spend(" ".publish(" ".makeNote(" ".submit(" "sendTransaction" "eth_sendRawTransaction"; do
  hasnt "$JS" "$verb" "the engine calls $verb: it reads only"
done
has "$ENGINE" '"connect-src \(scheme):",' "the page's Content-Security-Policy lets it reach a host"
has "$ENGINE" '"default-src '"'"'none'"'"'",' "the page's Content-Security-Policy no longer starts from nothing"
has "$ENGINE" "config.websiteDataStore = .nonPersistent()" "the page keeps data on disk"
allows=$(grep -n "PrivacyEngineWire.allows(url, declared: declared)" "$ENGINE" | head -1 | cut -d: -f1)
sends=$(grep -n "await IngestSupport.sendRequest(request, service: service)" "$ENGINE" | head -1 | cut -d: -f1)
[[ -n "$allows" && -n "$sends" && "$allows" -lt "$sends" ]] || fail "a request is sent before its host is checked"
has "$ENGINE" 'IngestSupport.$torIsolation.withValue(route ?? IngestSupport.torIsolation, operation: { await Self.send(request) })' "a request to Tacit does not take the Tor route it is given"
has "$ENGINE" 'case .receipt(let id): return sendRoutes[id] ?? "tacit-receipt:" + id' "a receipt is asked on another route than its send"
has "Casberi/Casberi/Model/NetworkReach.swift" 'Endpoint(service: "Tacit engine",' "the engine's hosts are not declared"
# The Tacit chain: read with Tacit's own wallet, given no prover, at the
# contract and server Tacit's own config names.
has "$JS" "makeChainWallet({ poseidon, prover: null," "the chain wallet is handed a prover: with one it could spend"
has "$JS" "keep: false, known:" "the chain scan keeps a tree it has no use for"
# The DeFi pool: Tacit's pool library, its balance read and the outside
# tokens it names first (USDC, wstETH; reads only), nothing else.
has "$JS" "pool.balance(key, { spent: true, positions: false" "the DeFi pool is no longer read by its balance"
has "$JS" "'0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48': 'USDC'" "USDC in the DeFi pool is read and dropped"
[[ "$(grep -o "pool\.[a-zA-Z]*(" "$JS" | sort -u | tr -d '\n')" == "pool.balance(pool.externalAssets(" ]] || fail "the engine calls the DeFi pool library for something other than its balance"
grep -A4 'Endpoint(service: "Tacit engine",' Casberi/Casberi/Model/NetworkReach.swift | grep -qE '"(mempool\.space|blockstream\.info|mempool\.emzy\.de)"' \
  && fail "a Bitcoin explorer is declared for the engine: the DeFi read waited minutes on it through Tor"
has "$M/TacitEngineWire.swift" 'static let blocks = "0x00000000000a9147ffd8d41d152d730ca5f84e6c"' "the Tacit chain's contract moved"
has "$M/TacitEngineWire.swift" 'static let leader = "https://tacit-chain-leader.onrender.com"' "the Tacit chain's server moved"
has "Casberi/Casberi/Model/NetworkReach.swift" '"tacit-chain-leader.onrender.com",' "the Tacit chain's server is not declared"
has "$M/TacitPocket.swift" "digest: TacitIdentity.digest, signer: coSigner)" "the co-signer's answer is no longer checked against Tacit's message"
has "Casberi/Casberi/Screens/SignerRequestSheet.swift" "signForApp(method: method, params: params, digest: digest, signer: signer," "the co-signer's page drops the message or the signer its answer is checked against"
has "$M/TacitPocket.swift" 'static let tacToken = "0xA1313eb9f3A445606D9583bcAc3ebeB56a858279"' "TAC's token address moved: Public would read another token"
has "$M/TacitPocket.swift" "IngestSupport.sendRequest(request, service: TacitEngine.service(for: url))" "the public TAC read leaves the engine's funnel"
has "$M/TacitEngine.swift" "guard let own = OwnNodeStore.settings.address(for: chainId) else { return self }" "Tacit no longer reads your own node"
hasnt "$M/TacitAccount.swift" "kSecClass" "the account keeps something in the Keychain: the key is never stored"

# Starfish (2026-12-16): read, and one move, ETH from your account. Tacit's
# wallet for it is handed no signer: its one transaction is handed back to
# Casberi (`sendTx` resolves only with the hash Casberi sends it), and it is
# asked for nothing but balances (and `view`, balances with what each earned, 12-17), one thrown-away proof, its address, an
# ETH deposit, an exit to a 0x address (Take out, a `send` to 0x only), and
# that exit traded on its way for another token (`exitToAny`, held below to
# the address and token asked).
SF="tools/tacit-engine/src/starfish.js"
has "$SF" ".balances()" "Starfish is no longer read by its balances"
for verb in "signTypedData" "signDigest" "registerAtStart" ".force(" ".register(" ".exodus(" ".newBox(" ".reclaim(" ".exitAndCall(" ".freeze(" "'/spend'" "sendChainTx"; do
  hasnt "$SF" "$verb" "Starfish is handed $verb"
done
[[ "$(grep -oE "(\bwallet|forRoot\(rootOf\(root\)\))\.[a-zA-Z]+\(" "$SF" | sed 's/.*\.//' | sort -u | tr -d '\n')" == "address(balances(benchmark(combine(deposit(exitToAny(notes(send(shortAddress(view(" ]] || fail "Starfish's wallet is asked for something new"
# TAC of your own: the wallet is handed a blank where it asks a signature, one
# that signs nothing, and nowhere else is it handed any.
[[ "$(grep -c "signErc2612" "$SF")" == 1 ]] || fail "Starfish is handed signErc2612"
has "$SF" "...(own && Number(asset) === 2 ? { signErc2612: async () => BLANK } : {})," "Starfish is handed a signature that is not the blank"
has "$SF" "const BLANK = '0x' + '00'.repeat(64) + '1b';" "the blank handed to Starfish's wallet signs something"
has "$SF" "if (!DEPOSIT_ASSETS.has(Number(asset))) throw" "a Starfish deposit is not held to its tokens"
# The move from Tacit's first chain, walked for the probe (2026-12-18): the one
# `.completeBox(` here, stopped at its proof, and its door refuses any send.
# The other is an address any wallet can pay, finished (2026-12-23).
[[ "$(grep -c '\.completeBox(' "$SF")" == 2 ]] || fail "Starfish's wallet completes a box from somewhere new"
grep -A45 "^export async function starfishReceiveFinish" "$SF" | grep -qF "w.completeBox(n, id, units, {" || fail "a paid address is not finished in starfishReceiveFinish"
has "$SF" "if (quote.tip > BigInt(maxTip)) throw" "the relay may take more than the page showed"
has "$SF" "String(info.refund).toLowerCase() === address && BigInt(info.fee) <= BigInt(maxFee)," "a finished address may pay back elsewhere, or a fee over the page's"
has "$SF" "const RECEIVE_BASE = 0x43420000, REWARDS_BASE = 0x43520000;" "the addresses already given out would not be found again"
RCV="$M/StarfishReceive.swift"
has "$RCV" '"Tacit Starfish points\nDeposits from box \(box.lowercased()) count for \(address.lowercased())"' "Tacit's rewards message changed: the service would refuse the signature"
has "$RCV" "if rewards { try await link(state.next.address, coSigner: coSigner) }" "an address is tied to your co-signer without the choice, or after it is shown"
[[ "$(grep -c "bindURL" "$RCV")" == 2 ]] || fail "Tacit's rewards service is asked from somewhere new"
has "$RCV" 'IngestSupport.sendRequest(request, service: Self.service)' "the rewards request leaves the declared door"
has "Casberi/Casberi/Screens/StarfishReceiveSheet.swift" "@State private var rewards = false" "Tacit's rewards are on before you choose them"
has "$M/TacitPocket.swift" "digest: TacitIdentity.digest(of: message), signer: coSigner)" "the rewards signature is not checked against your co-signer"
grep -B6 "starfishReceiveSend()) == false" "$RCV" | grep -qF "reclaim: made.reclaim, from: id" || fail "a finish leaves before its record is kept"
grep -A3 "starfishReceiveSend()) == false" "$RCV" | grep -qF "finishedAt = nil" || fail "a refused finish leaves the money marked as on its way"
grep -A6 "^export async function starfishReceiveBox" "$SF" | grep -qF "receiveBox(reader(nodes)" || fail "a look in the background resets a deposit under way"
has "Casberi/Casberi/Screens/StarfishReceiveSheet.swift" "receive.symbol == symbol ? receive.phase" "one token's address is shown as another's"
# A lost deposit (2026-12-26): found with no node asked about your account, no
# signer, and never through \`configure\`, which would reset one under way.
HELD="$(sed -n '/^export async function starfishHeldDeposits/,/^}/p' "$SF")"
[[ -n "$HELD" ]] || fail "a deposit is lost with the phone that made it"
grep -qE '[^\`]configure\(' <<<"$HELD" && fail "looking for a lost deposit resets a deposit under way"
grep -qF "getLogs({ address: V2_CONTRACTS.chain, topics: [DEPOSITED] })" <<<"$HELD" || fail "a node is told whose lost deposit is looked for"
grep -qF "!mine.has('0x' + d.slice(216, 256))" <<<"$HELD" || fail "someone else's deposit is offered as yours"
has "$M/TacitStarfish.swift" "if m.id.hasPrefix(Self.foundPrefix) { continue }" "a found deposit is asked of a leader that has no name for it"
has "$SF" "if (stage === 'proof') { proof = info; if (info?.fits !== false) throw stop; }" "the move's dry run does not stop at its proof"
has "$SF" "submit: async () => { throw stop; }," "the move's dry run hands its completion on"
has "$SF" "const SENDS = /\/spend\b|\/forced\b|\/starfish-move\/complete|eth_sendRawTransaction|eth_sendTransaction/;" "the move's dry run lets a send through its door"
has "$SF" "if (SENDS.test(url) || SENDS.test(body)) { refused++; throw new Error('the probe sends nothing'); }" "the move's dry run lets a send through its door"
has "$SF" "if (!priv && !/^0x[0-9a-f]{40}$/i.test(String(to || ''))) throw" "a Starfish take-out is not held to a 0x address"
has "$SF" ": (!info.exit || String(info.recipient).toLowerCase() !== String(to).toLowerCase())) {" "a Starfish take-out is not checked as an exit to your account"
has "$SF" ": priv ? (info.exit || String(info.recipient).toLowerCase() !== String(to).toLowerCase())" "a Starfish private send is not checked as staying inside, to the address asked"
has "$SF" "sendTx: async (tx) => { hand(tx); return hash; }" "Starfish's wallet sends its own transaction"
has "$M/TacitPocket.swift" "digest: TacitIdentity.starfishDigest, signer: coSigner)" "the co-signer's Starfish answer is not checked against its message"
has "$M/TacitStarfish.swift" "guard to == Self.landing, value == Decimal(units) * pow(Decimal(10), 10) else {" "a Starfish deposit is sent without its place and amount checked"
has "$M/TacitStarfish.swift" "static let landing = \"0x000000000000001a8f86d612db457d7c0252a282\"" "Starfish's landing contract moved"
hasnt "$M/TacitStarfish.swift" "TokenVault" "Starfish keeps its root"
has "tools/tacit-engine/vendor/dapp/starfish/wallet/starfish-v2-wallet.js" "more than 5% of this amount, so it was not paid. Use at least" "Tacit reworded its fee refusal, which Casberi says in its own words"
has "tools/tacit-engine/vendor/dapp/starfish/wallet/starfish-v2-wallet.js" "this allows. Try again. Nothing was sent." "Tacit reworded its second fee refusal, which Casberi says in its own words"
has "$M/TacitStarfish.swift" 'message.contains("more than 5% of this amount") || message.contains("this allows. Try again")' "Casberi no longer knows Tacit's fee refusal"
has "$M/TacitStarfish.swift" "if feeRefused(f.message) { return String(localized: \"The fee is too big for that amount. Try a larger one\") }" "a fee over Tacit's limit is shown in Tacit's units"
# A claim link (2026-12-21): Tacit's own gift, paid to the link's address and
# nowhere else, given without a PIN's claim it has one, taken back only to
# these keys. The link is never kept, and claimed is said only of a link that
# was read holding its money.
has "$SF" "if (given ? (info.exit || String(info.recipient) !== longName(to))" "a claim link's send is not checked as going to the link"
has "$SF" "asset: Number(asset), to: mine, feeUnits:" "a link taken back goes somewhere other than your Starfish balance"
has "$SF" "confirm: async (info) => !info.exit && String(info.recipient) === longName(mine)" "a link taken back is not checked as coming to you"
has "$SF" "const GIFT_SITE = 'https://tacit.finance';" "a claim link opens somewhere other than Tacit's site"
has "$M/TacitStarfish.swift" "} else if coming == 0, g.seen == true {" "a link that never landed is said to be claimed"
has "$M/TacitStarfish.swift" "if gift, let n = q.gift, gifts.contains(where: { \$0.n == n && \$0.coSigner == coSigner.lowercased() })," "two links share one key"
has "$M/TacitStarfish.swift" "for g in gifts where g.coSigner == coSigner {" "a link under another co-signer's keys is read as claimed"
[[ "$(sed -n '/struct Gift: Codable/,/^    }/p' "$M/TacitStarfish.swift" | grep -ciE 'url|link:|secret')" == 0 ]] || fail "a claim link is kept with its record"
# A swap inside Starfish: its terms are kept before anyone hears of it, it
# stops at a price or a relay past what the page showed, a look in the
# background never resets a proof under way, no other page can stop one being
# proved, and it is sent back only through Tacit's router.
SW="$M/StarfishSwap.swift"
has "$SF" "confirm: async (info) => { moved = !(BigInt(info.swap?.quoted ?? 0) >= BigInt(least)); return !moved; }," "a swap goes on at a price under the page's"
has "$SF" "if (keeper.bounty > BigInt(maxBounty)) throw" "the relay may take more to swap than the page showed"
has "$SF" "if (!await decided) throw new Error('not sent');" "a swap reaches the relay before its terms are kept"
kept=$(grep -n "starfish.add(move)" "$SW" | head -1 | cut -d: -f1); goes=$(grep -n "starfishSwapGo()" "$SW" | head -1 | cut -d: -f1)
[[ -n "$kept" && -n "$goes" && "$kept" -lt "$goes" ]] || fail "a swap leaves before its record is kept"
STATE="$(sed -n '/^export async function starfishSwapState/,/^}/p' "$SF")"
grep -qF "reader(nodes)" <<<"$STATE" || fail "a swap is not followed by a plain read"
grep -qE '(^|[^`])(configure|moveEnv)\(' <<<"$STATE" && fail "following a swap resets a proof under way"
has "$ENGINE" "guard await swap || !StarfishSwap.shared.busy else { return }" "another page stops a swap being proved"
has "$M/TacitStarfish.swift" "guard call.to.lowercased() == StarfishSwap.router else { throw" "a swap is sent back through a contract nobody checked"
grep -qF "calls: '0x000000000001d6c63b3b5a3013ab50215c407afb'" tools/tacit-engine/vendor/dapp/starfish/wallet/starfish-v2.js && has "$SW" 'router = "0x000000000001d6c63b3b5a3013ab50215c407afb"' "Tacit's router moved"
# A take-out as another token: held to the address and the token asked at a
# least above zero, through the contract Tacit's wallet names, at a relay cut
# no bigger than the page showed; its terms are kept before anyone hears of
# it, and it is sent on only through Tacit's router.
has "$SF" "if (info.kind !== 'exit-and-call' || !same(info.to, to) || !same(info.refund, to) || !o || !same(o.token, out.token)" "a take-out as another token may pay another address or token"
has "$SF" "|| BigInt(o.min) <= 0n || BigInt(o.min) !== BigInt(info.swap?.floor ?? 0) || BigInt(info.bounty) !== keeper.bounty) {" "a take-out as another token has no least"
has "$SF" "if (!same(keeper.helper, V2_CONTRACTS.liveRoute)) throw named('NoRelay', 'the relay names another contract');" "a take-out trades through a contract nobody checked"
has "$SF" "if (!await kept) throw new Error('not sent');" "a take-out as another token reaches the relay before its terms are kept"
TS="$M/TacitStarfish.swift"
kept=$(grep -n "add(Move(id: row, kind: .takeOut" "$TS" | head -1 | cut -d: -f1); goes=$(grep -n "starfishExitPost()" "$TS" | head -1 | cut -d: -f1)
[[ -n "$kept" && -n "$goes" && "$kept" -lt "$goes" ]] || fail "a take-out as another token leaves before its record is kept"
[[ "$(grep -cF "guard call.to.lowercased() == StarfishSwap.router else { throw" "$TS")" -ge 2 ]] || fail "a take-out is sent on through a contract nobody checked"
OUTSTATE="$(sed -n '/^export async function starfishOutState/,/^}/p' "$SF")"
grep -qE '(^|[^`])(configure|moveEnv)\(' <<<"$OUTSTATE" && fail "following a take-out resets a proof under way"
# A deposit Starfish refused is said to be sent back only when Ethereum was
# read and no longer holds it: one that could not be read waits to be got back.
has "$TS" "} else if m.kind == .add, let r = m.reclaim, await depositHeld(r) == false {" "a refused deposit that could not be read is said to be sent back"
has "$TS" "It was sent back to your account" "nobody is told Starfish sent a deposit back"
# What the relay brings in is proved for the swap's own address and no other.
AHEAD="$(sed -n '/^export async function starfishSwapAhead/,/^}/p' "$SF")"
grep -qF "w.swapBase + " <<<"$AHEAD" || fail "a deposit proved ahead is not for the swap's own address"
# A stuck spend through Ethereum (2026-12-21): Starfish's contract, its queue,
# this very spend, an escrow under the contract's cap, and only a spend the
# leader did not refuse. A move outlives two days while its way out is here.
has "$SF" "if (!proven || (status >= 400 && status < 500)) throw e;" "a refused Starfish spend is offered through Ethereum"
has "$SF" "if (value > FORCE_CAP) value = FORCE_CAP;" "a forced spend's escrow has no ceiling"
has "$M/TacitStarfish.swift" 'guard tx.to.lowercased() == Self.landing, tx.data.hasPrefix("0x4965c9d5"),' "a forced spend is not held to Starfish's queue"
has "$M/TacitStarfish.swift" 'escrow > 0, escrow <= Decimal(string: "0.01")!,' "a forced spend's escrow is not checked"
has "$M/TacitStarfish.swift" "(m.reclaim != nil || StarfishSpends.has(m.id)) ? 60 : 2" "a stuck Starfish move is forgotten with the only way to its money"

# The Tide Pool (2026-12-26): Tacit's contracts and relay, a withdrawal to your
# account alone, its terms kept before the share is spent, and a look in the
# background that never resets a deposit under way.
TIDE="tools/tacit-engine/src/tide.js"; TM="$M/TacitTide.swift"
has "$TIDE" "import { configureV2Wallet, v2WalletFactory } from 'tide:starfish-v2-wallet.js';" "the Tide Pool shares Starfish's wallet, and each overwrites the other's settings"
has "$TIDE" "|| !EXIT_RELAYS.includes(lc(j.relay))" "a relay Tacit does not name could take a withdrawal"
has "$TIDE" "if (t.kind !== KIND.eth || t.recipient !== lc(owner)) throw" "a withdrawal's box may pay someone else"
has "$TIDE" "if (!info.exit || lc(info.recipient) !== plan.box)" "a withdrawal is not checked as going to its box"
has "$TIDE" "if (lc(tx.to) !== f.zap || BigInt(tx.value) !== f.wei)" "a Tide Pool deposit is not the one quoted"
for f in tideExitState tideReclaimCall tideExitHand tideInboxBox; do
  sed -n "/^export async function $f/,/^}/p" "$TIDE" | grep -q "configure(" && fail "$f resets a Tide Pool deposit under way"
done
has "$TM" "guard !DemoMode.isActive, !needsEngine, !StarfishReceive.shared.isBusy, !StarfishSwap.shared.busy else { return }" "a read drops the Tide Pool deposit on show"
has "$TM" "guard tx.to.lowercased() == pool.zap, let value = Self.wei(tx.value), value == joining.wei," "a Tide Pool deposit is sent without its place and amount checked"
has "$TM" "reclaim.refund.lowercased().suffix(40) == owner.lowercased().suffix(40)" "a refused Tide Pool deposit may come back to someone else"
has "$TM" "q.terms.recipient.lowercased() == owner.lowercased(), q.terms.kind == 1," "a withdrawal is not held to your account and ETH"
[[ "$(grep -n "moves.append(m)" "$TM" | head -1 | cut -d: -f1)" -lt "$(grep -n "tideLeaveGo()" "$TM" | head -1 | cut -d: -f1)" ]] || fail "a withdrawal leaves before its terms are kept, so its box is lost with the app"
for z in $(sed -n '/static let pools = \[/,/^    \]/p' "$TM" | grep -oE '0x[0-9a-f]{40}'); do grep -q "$z" "$TIDE" || fail "the app and the engine name different Tide Pool contracts ($z)"; done
hasnt "$TM" "TokenVault" "the Tide Pool keeps its key"
# Stuck money says what happened, and is on Home.
hasnt "$TM" ".moveSent" "a Tide Pool alert is titled Sent privately again"
has "$TM" 'await tell(.needsYou, "late:" + m.id' "a withdrawal nobody delivered no longer says it needs you"
has "$M/../Screens/FeedScreen+HomeNeeds.swift" "out += homeTacitAsks()" "stuck Tacit money is off Home, where its alert opens"
# Its addresses any wallet can pay: numbered as Tacit's page does, finished only
# back to themselves, at most what the page showed, the record kept first.
has "$TIDE" "const MOVE_BASE = 0x54500000, INBOX = 0x10000," "the Tide Pool addresses already given out would not be found again"
has "$TIDE" "if (quote.tip > BigInt(maxTip)) throw fail('RelayMore'" "the relay may take more of a Tide Pool payment than the page showed"
has "$TIDE" "if (info.kind !== 'complete-box' || lc(info.refund) !== address)" "a refused Tide Pool payment may come back elsewhere"
has "$RCV" "worth >= shown.arrives, fee <= shown.fee else" "a Tide Pool payment finishes for less than the page showed"
[[ "$(grep -n "tide.keepPaid(id: made.id" "$RCV" | cut -d: -f1)" -lt "$(grep -n "tideInboxSend()" "$RCV" | cut -d: -f1)" ]] || fail "a Tide Pool payment leaves before its record is kept"

# A Starfish send Tacit has is written down before the wait for its block, and
# one that may have gone is never said not to have: the app said "Nothing was
# sent" over money that had left, and gave its claim link's number away.
row_first() { awk '/func sendTakeOut\(/||/func sendCombine\(/{a=0} /add\(Move\(id: id/{a=1} /await followTaken\(id/{n++; if(!a) bad=1} END{exit (n==2&&!bad)?0:1}' "$1"; }
may_have_gone() { grep -qF 'let unheard = left != nil || !cancelled && ((error as? TacitEngineWire.Failure)?.name == "Silent" || !StarfishSwap.refused(error))' "$1" \
  && grep -qF 'if gift != nil, !unheard { gifts = giftsBefore }' "$1" && grep -qF 'from: .starfishOut, nothingMoved: !unheard)' "$1" \
  && grep -qF '.failed(unheard ? MoveFailure.words(words, moved: .maybe) : words)' "$1"; }
link_asked() { grep -qF 'await !linkIsFree(n, asset: asset, root: root) {' "$1" && grep -qF 'return moves.contains { $0.gift == n } ? holds != true : holds == false' "$1" \
  && grep -qF 'await linkHolds(n, asset: asset, root: root) == false {' "$1"; }
# While the engine hands a spend Starfish let go of over again, nothing else
# reads that as refused: the row, its proof and its link were let go under it.
not_refused() { (( $(grep -cF 'if !silent { following.insert(id) }' "$1") == 2 )) && grep -qF 'guard !following.contains(m.id), watching.insert(m.id).inserted else { return }' "$1" \
  && awk '/private func followTaken/{s=1} s&&/following.remove\(id\)/{a=NR} s&&/else \{ watch\(m\); return \}/{b=NR} s&&/^    }/{s=0} END{exit (a&&b&&a<b)?0:1}' "$1" \
  && grep -qF 'if s.status == "refused", !mayReturn { await refused(now); return }' "$1" && grep -qF 'let mayReturn = s.evicted && ' "$1"; }
# A link nobody paid is let go after a day, never one with a send in flight.
unpaid_link() { grep -qF 'coming == 0, g.seen != true, Date.now.timeIntervalSince(g.at) > 86_400, !moves.contains(where: { $0.gift == g.n }) {' "$1"; }
SFS="$M/TacitStarfish.swift"
not_refused "$SFS" || fail "a Starfish send let go of for now is said to be refused, and its proof thrown away"
unpaid_link "$SFS" || fail "a claim link that was never paid stands for good, or one whose send is out is let go"
row_first "$SFS" || fail "a Starfish send is written down only after the wait for its block"
may_have_gone "$SFS" || fail "a Starfish send that may have gone is said not to have"
link_asked "$SFS" || fail "a claim link's number is given again, or let go, without asking whether it holds money"
drift() {
  local why="$1" check="$2" expr="$3"
  cp "$SFS" "$work/d.swift"; perl -0pi -e "$expr" "$work/d.swift"
  cmp -s "$SFS" "$work/d.swift" && fail "mutation matched nothing: $why"
  "$check" "$work/d.swift" && fail "mutation SURVIVED — $why"
  print "  ok   catches  $why"
}
drift "the row waits for the block"              row_first     's/add\(Move\(id: id, kind: \.combine/later(Move(id: id, kind: .combine/'
drift "no answer is said as nothing sent"        may_have_gone 's/nothingMoved: !unheard/nothingMoved: true/'
drift "one that left unanswered is said not to have" may_have_gone 's/let unheard = left != nil \|\| /let unheard = /'
drift "a link that may be paid loses its number" may_have_gone 's/if gift != nil, !unheard \{/if gift != nil {/'
drift "a link is paid twice"                     link_asked    's/holds != true : holds == false/true : true/'
drift "a link is let go unread"                  link_asked    's/, await linkHolds\(n, asset: asset, root: root\) == false \{/ {/'
drift "a send is watched while it is handed again" not_refused 's/guard !following\.contains\(m\.id\), /guard /'
drift "a send let go of for now is refused"      not_refused   's/"refused", !mayReturn/"refused"/'
drift "a send is never watched again"            not_refused   's/following\.remove\(id\)//'
drift "a link whose send is out is let go"       unpaid_link   's/, !moves\.contains\(where: \{ \$0\.gift == g\.n \}\) \{/ {/'

# ── The wallet file is the pinned one, and the bundle is built from it ───────
python3 - <<'PY' || fail "a vendored file is not the pinned file"
import hashlib, json, sys
files = json.load(open('tools/tacit-engine/upstream.json'))['files']
bad = [p for p, f in files.items() if hashlib.sha256(open('tools/tacit-engine/' + p, 'rb').read()).hexdigest() != f['sha256']]
if len(files) < 14 or bad: print(bad or 'files are missing from upstream.json'); sys.exit(1)
PY
[[ -s Casberi/Casberi/Resources/tacit-engine.js ]] || fail "the engine's bundle is missing"
if command -v node >/dev/null; then
  (cd tools/tacit-engine && node test/two-notes.mjs) || fail "what two notes can send at once is wrong, so a take-out fails after the hold"
  (cd tools/tacit-engine && node test/gift-link.mjs) || fail "a claim link is not made again as it was given, so its money is lost"
  (cd tools/tacit-engine && node test/chain-scan.mjs) || fail "the chain scan does not find an account's own notes"
  (cd tools/tacit-engine && node test/btc-tac.mjs >/dev/null) || fail "TAC on Bitcoin is read wrong: a note Tacit's own code made does not open, or one Ethereum does not attest is counted"
  (cd tools/tacit-engine && node test/fingerprint.mjs --check >/dev/null) || fail "the pinned Tacit code derives different addresses from the same keys"
fi
if [[ -d tools/tacit-engine/node_modules/esbuild ]]; then
  (cd tools/tacit-engine && node test/scan-store.mjs) || fail "the Starfish blocks already read are not kept, or not sealed, so every fee waits on the whole chain again"
  grep -qF 'let wait = logs ? PrivacyEngineWire.logWait(unanswered: unanswered) : small ?? IngestSupport.torWait' Casberi/Casberi/Model/TacitEngine.swift || fail "a log window its node dropped is waited on for a minute"
  (cd tools/tacit-engine && node test/log-limit.mjs) || fail "a node's log limit is not read, so an account's read is refused three times for every answer"
  (cd tools/tacit-engine && node test/receive.mjs) || fail "an address given out is not found again, or a paid one is given twice"
  (cd tools/tacit-engine && node test/not-lost.mjs) || fail "a send Tacit has, or a farm share in no farm, is lost sight of"
  (cd tools/tacit-engine && node test/fee-held.mjs) || fail "the Tacit chain's leader takes more than the fee you were shown"
  (cd tools/tacit-engine && node build.mjs --check >/dev/null) || fail "tacit-engine.js is not what tools/tacit-engine builds"
  print "  ok   the bundle reproduces from the pinned wallet"
fi
print "✓ tacit engine: Tacit's own key rule, a view-only wallet, a farm left only through Tacit's relay, no host but the declared ones, no send or share lost sight of, no fee past the one shown (22 mutations)"
