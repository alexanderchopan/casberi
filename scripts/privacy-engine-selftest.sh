#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# privacy-engine-selftest.sh — the Privacy Pools engine's Swift side.
#
# The engine is 0xBow's SDK in a hidden web view (`PrivacyEngine`). What makes
# it safe to run is Swift's, and Foundation-only, so this compiles the real
# files and drives them:
#   - the wire: an envelope decodes to its value or throws the engine's
#     error, and nothing else ever reads as a value;
#   - the network door: only https, the default port, no credentials, and a
#     host the engine's NetworkReach entry declares, on the label boundary;
#   - two networks: `PrivacyNetwork.check` opens Sepolia and
#     Ethereum and refuses every other chain, and Ethereum too when the kill
#     switch (`PrivateMainnet.on`) is off — compiled both ways; Ethereum's
#     addresses, first block and yield pools are the ones read on chain;
#   - the circuits: 27 pinned per network (Sepolia's dev keys, Ethereum's
#     ceremony keys), a path names a pinned file or nothing, and a byte that
#     does not hash to its pin is refused;
#   - the registry: every host the network and the gateways use is declared,
#     and the engine's reads go through Tor.
# It also asserts the USE — the door is asked before the funnel sends, the
# pin is checked before a file is kept and again when it is read, the page
# can reach no host itself, `open` checks the network first — or the rules
# are types nothing calls. Six mutations prove the assertions bite, each
# checked to have CHANGED the source.
set -euo pipefail
cd "$(dirname "$0")/.."
WIRE="Casberi/Casberi/Model/PrivacyEngineWire.swift"
ART="Casberi/Casberi/Model/PrivacyArtifacts.swift"
PINS="Casberi/Casberi/Model/PrivacyArtifactPins.swift"
ENGINE="Casberi/Casberi/Model/PrivacyEngine.swift"
KEY="Casberi/Casberi/Model/PrivacyPoolsKey.swift"
REACH="Casberi/Casberi/Model/NetworkReach.swift"
NETJS="tools/privacy-pools-engine/src/net.js"
ENGJS="tools/privacy-pools-engine/src/engine.js"
BUNDLE="Casberi/Casberi/Resources/privacy-engine.js"
VERIFIED="tools/privacy-pools-engine/src/verified.js"
WATCH="Casberi/Casberi/Model/PrivateWatch.swift"
for f in "$WIRE" "$ART" "$PINS" "$ENGINE" "$KEY" "$REACH" "$NETJS" "$ENGJS" "$BUNDLE"; do
    [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done
echo "privacy-engine self-test"

use() { grep -qF -- "$2" "$1" || { echo "✗ $3"; exit 1; } }
# The door is asked BEFORE the funnel sends, and the funnel is the only send.
awk '/class PrivacyEngineNet/,/^}$/' "$ENGINE" > /tmp/pe-net.$$
# Since bb64f1b48 (2026-12-22) one address passes without it: this Mac's own
# copy of Ethereum under `-moneyForks YES`. That is honest only while
# `pretending` cannot be true in a build for a phone, so both halves are held.
use /tmp/pe-net.$$ 'guard copy || PrivacyEngineWire.allows(url, declared: declared) else {' "the network door no longer asks PrivacyEngineWire.allows"
use /tmp/pe-net.$$ 'let copy = YourAccountOp.pretending && raw.hasPrefix(PrivacyNetwork.ethereum.rpcUrl)' "the door's one exception is no longer the pretend copy of Ethereum alone"
awk '/static let pretending: Bool = \{/,/\}\(\)/' Casberi/Casberi/Model/YourAccountOp.swift | tr -d ' \n' \
    | grep -qF '#ifDEBUG&&targetEnvironment(simulator)UserDefaults.standard.bool(forKey:"moneyForks")#elsefalse#endif' \
    || { echo "✗ pretend money can be on outside a DEBUG simulator build, and it opens the network door"; exit 1; }
use /tmp/pe-net.$$ 'IngestSupport.sendRequest(request, service: service)' "the engine's requests no longer go through the funnel"
# The service a request is filed under comes from the app's own rule, and the
# door checks that service's hosts; a circuit the page names is
# only ever an address (`PrivacyEngineWire.isolation`).
use /tmp/pe-net.$$ 'let named = PrivacyEngine.service(for: purpose)' "the door no longer files a request under the service its purpose names"
use /tmp/pe-net.$$ 'NetworkReach.endpoint(forService: named)?.hosts' "the door no longer checks a request against its own service's hosts"
use /tmp/pe-net.$$ 'let isolation = PrivacyEngineWire.isolation(body["isolate"], naming:' "the door takes a circuit from the page without checking it is an address"
use /tmp/pe-net.$$ 'IngestSupport.$torIsolation.withValue(isolation)' "the door no longer sends a holdings read on its wallet's circuit"
use /tmp/pe-net.$$ 'IngestSupport.$torWait.withValue(wait)' "a small read holds a dead Tor circuit for a minute, and the proof with it"
# The first send (the standby's is a second one, 2026-12-02) comes after the door.
if [[ $(grep -n 'PrivacyEngineWire.allows' /tmp/pe-net.$$ | head -1 | cut -d: -f1) -gt $(grep -n 'IngestSupport.sendRequest' /tmp/pe-net.$$ | head -1 | cut -d: -f1) ]]; then
    echo "✗ the funnel sends before the door is asked"; rm -f /tmp/pe-net.$$; exit 1
fi
rm -f /tmp/pe-net.$$
if grep -nE 'URLSession|dataTask\(|[Ss]ession\.data\(' "$ENGINE" >/dev/null; then
    echo "✗ PrivacyEngine reaches the network around the funnel"; exit 1
fi
use "$ENGINE" 'NetworkReach.endpoint(forService: service)?.hosts' "the door no longer reads its hosts from NetworkReach"
# The pin is checked before a downloaded file is kept, and on a cached read
# (2026-12-10: once a launch, while the file's size and modification time are
# the ones that passed; any change hashes it again). Read and isCached share it.
awk '/actor PrivacyArtifactStore/,/^}$/' "$ENGINE" > /tmp/pe-store.$$
[[ $(grep -c 'PrivacyArtifacts.verify(' /tmp/pe-store.$$) -ge 2 ]] || { echo "✗ the store no longer checks the pin on download and on read"; rm -f /tmp/pe-store.$$; exit 1; }
[[ $(grep -c 'await kept(file, at: path)' /tmp/pe-store.$$) -ge 2 ]] || { echo "✗ a cached read or isCached skips the pin"; rm -f /tmp/pe-store.$$; exit 1; }
grep -q 'if let known, before == known { return (data, known) }' /tmp/pe-store.$$ || { echo "✗ a kept file is trusted without the stamp that passed its pin"; rm -f /tmp/pe-store.$$; exit 1; }
if awk '/guard PrivacyArtifacts.verify\(data, against: file\)/{v=1} /try data.write/{ if (!v) bad=1 } END{exit bad}' /tmp/pe-store.$$; then :; else
    echo "✗ a downloaded file is written before it is verified"; rm -f /tmp/pe-store.$$; exit 1
fi
rm -f /tmp/pe-store.$$
use "$ENGINE" 'guard let wanted = PrivacyArtifacts.request(path: path, pins: pins) else {' "the scheme serves circuit files without the pinned-path rule"
# The page can reach no host on its own.
use "$ENGINE" '"connect-src \(scheme):",' "the page's CSP no longer limits connect-src to the app's scheme"
if grep -E '"(connect|default)-src[^"]*https' "$ENGINE" >/dev/null; then echo "✗ the page's CSP lets it reach a host"; exit 1; fi
use "$ENGINE" 'config.websiteDataStore = .nonPersistent()' "the engine's page keeps data on disk"
use "$NETJS" 'globalThis.fetch = engineFetch;' "net.js no longer replaces fetch"
use "$NETJS" "globalThis.webkit.messageHandlers.engineNet.postMessage" "net.js no longer hands requests to the app"
use "$ENGJS" "import './net.js';" "engine.js no longer imports net.js first"
[[ $(grep -m1 -n "^import" "$ENGJS" | cut -d: -f2-) == "import './net.js';" ]] || { echo "✗ net.js is not engine.js's first import"; exit 1; }
# Two networks, on both sides; the kill switch is a constant in shipping code.
awk '/func open\(seed: Data/,/^    }$/' "$ENGINE" | grep -qF 'try network.check()' || { echo "✗ open no longer checks the network first"; exit 1; }
use "$ENGJS" "const NETWORKS = new Set([11155111, 1]);" "the page no longer refuses a chain it does not serve"
awk '/^enum PrivateMainnet \{/,/^\}/' "$WIRE" | grep -qF 'static let on = true' || { echo "✗ the kill switch is not ONE constant, on (on for the App Store and TestFlight)"; exit 1; }
awk '/^enum PrivateMainnet \{/,/^\}/' "$WIRE" | grep -q '#if' && { echo "✗ the kill switch hides behind a build flag"; exit 1; }
use "$WIRE" 'static var served: Set<Int> { PrivateMainnet.on ? testnets.union([1]) : testnets }' "Ethereum is served without the kill switch"
# The bundle is the build of these sources: its testnet guard and door are in it.
use "$BUNDLE" "engineNet" "the shipped bundle has no network door — rebuild with tools/privacy-pools-engine/build.mjs"
use "$BUNDLE" "11155111" "the shipped bundle has no network guard — rebuild"
use "$BUNDLE" "prepareYieldDeposit" "the shipped bundle cannot deposit into a yield pool — rebuild"
# No deposit under keys the keystore does not hold: it could be neither sent
# nor taken back. Every way in asks, after the account opens.
ONETH="Casberi/Casberi/Model/PrivateOnEthereum.swift"
[[ $(grep -c 'try await checkKeys(wanted)' "$ONETH") -eq 3 && $(grep -c 'try await PrivateOnEthereum.checkKeys(wanted)' Casberi/Casberi/Model/FreshReceive.swift) -eq 2 ]] \
    || { echo "✗ a deposit is made without asking whose keys are registered"; exit 1; }
use "$ONETH" 'let same = PrivacyEngineWire.registered(answer, is: key)' "the registered keys are not compared with the open account's"
# The pool's account is the root whose keys are registered, never an older one
# that iCloud Keychain brought later.
use "$ONETH" 'PrivacyEngineWire.account(roots:' "the pool's account is no longer the registered one"
[[ $(grep -c 'PrivateRootKey\.currentID\|PrivateRootKey\.ensure' "$ONETH") -eq 1 ]] || { echo "✗ Ethereum's pool reads the oldest root past the registered one"; exit 1; }
# Balance to balance on a yield pool: the transfer moves SHARES,
# sized from the token's amount at today's rate, to the recipient the
# keystore names — never secrets the app would have to deliver.
use "$ENGJS" "value = (await y.deposit.sharesForUnderlying(value)) + 1n;" "a transfer on a yield pool is not sized in shares"
use "$ENGJS" "const r = await s.prepareTransfer({ inputCommitments: inputsFor(token, value), amount: hex(value), tokenId: token," "a transfer spends notes of another token than it moves"
# Its fee is the one the relayer's note is paid, in the wire's hex: the relayer
# writes a decimal string, read as hex it was a fee no rule let through.
use "$ENGJS" "feeAmount: option.selectedQuote.quote.feeCommitment.feeAmount }, (k, v) => (typeof v === 'bigint' || k === 'feeAmount' ? hex(v) : v)" "a transfer's fee is not the one paid, or crosses as a decimal string"
use "$BUNDLE" '==="feeAmount"?' "the shipped bundle hands a transfer's fee over as a decimal string — rebuild"
! grep -q "allowOutOfBandFallback" "$ENGJS" || { echo "✗ the engine opts into out-of-band transfers"; exit 1; }
# The review of 2026-10-26, finding 8: a prepared handle belongs to its
# account (open wipes nothing; relay spends through the handle's own
# account), proven against mainnet's state by `mainnet-sim.mjs withdraw` —
# another account opened between the proof and its relay — and by its
# `openclears` mutation, which the record's run must have caught. Findings 1
# and the harness: the account is a real Safe proxy, WETH's own `withdraw`
# refused (`wethwithdraw`).
SIMDIR="tools/privacy-pools-engine"
awk '/async open\(\{ seed,/,/^  },$/' "$ENGJS" | grep -q 'prepared.clear()' && { echo "✗ opening an account wipes another flow's prepared handle"; exit 1; }
use "$ENGJS" "const s = await session(p.kind, p.acct);" "a relay goes through whichever account is open now"
use "$SIMDIR/mainnet-sim.mjs" "await engine('relay', { handle: w.handle });" "the simulation no longer relays a handle"
use "$SIMDIR/mainnet-sim.mjs" "const other = await makeAccount();" "the simulation no longer opens another account between a proof and its relay"
use "$SIMDIR/mainnet-sim.mjs" "await fork.commit('your account created (SafeL2 1.4.1 proxy, the app\\'s setup)', accounts.map((a) => a.create));" "the simulated account is not a Safe proxy made as the app makes it"
use "$SIMDIR/run-mainnet-sim.sh" "notowner wethwithdraw recipient openclears" "the simulation's mutations no longer include WETH's withdraw or a wiping open"
python3 -I -c 'import json,sys; r=json.load(open(sys.argv[1])); assert r["scenarios"]["withdraw"].get("relayedAfterAnotherOpen") is True and "proxy" in r["account"]["kind"]' \
    "$SIMDIR/mainnet-sim.json" || { echo "✗ the simulation record does not show a relay after another open, from a Safe proxy"; exit 1; }
# The seed is device-only behind Face ID outside DEBUG simulator builds.
use "$KEY" "kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, [.biometryCurrentSet]" "the seed is no longer device-only behind Face ID"
use "$KEY" "kSecAttrSynchronizable as String: false" "the seed may sync"
# Checked against Ethereum through Kohaku's provider: it fails
# closed, it asks only for the head and a tree's current root (never a note), its
# hosts are the engine's declared ones, binary proofs cross the door intact,
# and the watch checks what it has just discovered.
use "$VERIFIED" "proofStrategy: Strategy.VerifiedOnly" "the verified provider answers unverified when a proof fails"
# The private-money half only: the holdings check below asks for balances.
awk '/export async function verifyHoldings/{exit} {print}' "$VERIFIED" > /tmp/pe-trees.$$
# Two questions only, neither naming a note: the proven head, and a root at a block.
[[ $(grep -c "p.request(" /tmp/pe-trees.$$) -eq 2 ]] || { echo "✗ the check asks the chain something besides the head and a tree's root"; rm -f /tmp/pe-trees.$$; exit 1; }
# The CURRENT root at the block the logs were read to, never "a root the pool
# once had": a tree without its newest 4, 6 or 8 leaves passed isKnownRoot on
# Ethereum (measured 2026-12-11; Kohaku's audit V12 F-21).
grep -q "isKnownRoot'" /tmp/pe-trees.$$ && { echo "✗ the check accepts any root the pool once had (isKnownRoot)"; rm -f /tmp/pe-trees.$$; exit 1; }
grep -q "'latest'" /tmp/pe-trees.$$ && { echo "✗ the check reads a root at the latest block, not at the block its logs end"; rm -f /tmp/pe-trees.$$; exit 1; }
use /tmp/pe-trees.$$ "known = BigInt(await rootAt(p, name, contract, block)) === BigInt(root);" "the check no longer compares the rebuilt root with the contract's at the logs' block"
use /tmp/pe-trees.$$ "block = BigInt(tree[name].exportLeafCache()?.toBlock ?? -1);" "the check no longer takes its block from where the reader's logs end"
use /tmp/pe-trees.$$ "params: [{ to: contract, data: encodeFunctionData({ abi: ROOTS, functionName, args }) }, hex(block)] }), what);" "a root is no longer read at a given block"
use /tmp/pe-trees.$$ "return callAt(p, contract, 'roots', [index], block, 'roots');" "the pool's current root is no longer roots(currentRootIndex())"
use /tmp/pe-trees.$$ "return callAt(p, contract, 'currentRoot', [], block, 'currentRoot');" "the keystore's current root is no longer currentRoot()"
# A node whose logs end far behind the proven head is unknown (a throw), never a match.
use /tmp/pe-trees.$$ "if (block < 0n || head - block > MAX_LAG) {" "a node that stops its logs at an old block is believed"
use /tmp/pe-trees.$$ "{ name: 'NodeBehind' });" "a node behind the head is reported as a result, not as unknown"
# Colibri proves a block through the next one: the readers stop a block short.
use /tmp/pe-trees.$$ "tree.limit.to = head - 1n;" "the readers read to a block Colibri cannot prove yet"
# A tree that differs is read again from its first block before it is believed (a reorg, Kohaku V12 F-5).
use /tmp/pe-trees.$$ "tree[name] = makeReader(name, n, tree.limit);" "a differing tree is believed without a fresh read"
rm -f /tmp/pe-trees.$$
# The holdings check: hybrid mode, so the prover is never sent an
# address (remote mode sent it two of three times, measured); fail closed;
# only the node's requests carry the wallet's circuit; one wallet a call.
awk '/export async function verifyHoldings/,0' "$VERIFIED" > /tmp/pe-hold.$$
use /tmp/pe-hold.$$ "prover_mode: 'hybrid'" "the holdings check no longer runs Colibri in hybrid mode (the prover would see the address)"
use /tmp/pe-hold.$$ "proofStrategy: Strategy.VerifiedOnly" "the holdings check answers unverified when a proof fails"
use /tmp/pe-hold.$$ "new URL(url).host === node ? { isolate: owner } : {}" "a holdings request other than the node's carries the wallet's circuit"
use /tmp/pe-hold.$$ "purpose: 'holdings'" "the holdings check's requests are no longer filed under their own service"
if grep -q "prover_mode: 'remote'" /tmp/pe-hold.$$; then echo "✗ the holdings check runs in remote mode"; rm -f /tmp/pe-hold.$$; exit 1; fi
rm -f /tmp/pe-hold.$$
use "$ENGINE" "static let accountFree: Set<Wire.Method> = [.info, .close, .bench, .labelHash, .check, .verifyHoldings, .release]" "the holdings check waits on the engine's one-flow queue"
for host in $(grep -oE "https://[a-z0-9.-]+" "$VERIFIED" | sed 's#https://##' | sort -u); do
    awk '/service: "Privacy Pools engine"/,/directWhenRefused/' "$REACH" | grep -qF "\"$host\"" || { echo "✗ the verified provider reaches $host, which the engine does not declare"; exit 1; }
done
use "$ENGINE" '"body64": data.base64EncodedString()' "the door hands the page text, which mangles a binary proof"
use "$NETJS" "atob(reply.body64 ?? '')" "net.js no longer reads the door's base64 body"
use "$ENGINE" 'case "colibri.wasm":' "the scheme no longer serves the light client"
# The check never holds the engine's one-flow queue (a Move to private sat
# on "Preparing…" behind it, 2026-11-15): it is account-free, its watch call
# comes after `exclusive` has returned, and nothing calls it inside one.
awk '/static func findNotes\(of root/,/^    }$/' "$WATCH" > /tmp/pe-watch.$$
use /tmp/pe-watch.$$ "await check(found, root: root, on: network)" "the watch no longer checks what it discovered"
[[ $(grep -n 'PrivacyEngine.shared.discover()' /tmp/pe-watch.$$ | cut -d: -f1) -lt $(grep -n 'await check(found, root: root, on: network)' /tmp/pe-watch.$$ | cut -d: -f1) ]] || { echo "✗ the watch checks before it discovers"; rm -f /tmp/pe-watch.$$; exit 1; }
awk '/PrivacyEngine.exclusive \{/{d=1} d&&/^            \}$/{d=0} d' /tmp/pe-watch.$$ | grep -q 'check(' && { echo "✗ the check runs inside PrivacyEngine.exclusive, where a Move waits on it"; rm -f /tmp/pe-watch.$$; exit 1; }
rm -f /tmp/pe-watch.$$
grep -qF '.labelHash, .check, .verifyHoldings, .release]' "$ENGINE" || { echo "✗ check is not account-free, so it must run inside the queue"; exit 1; }
grep -q 'account\.' "$VERIFIED" && { echo "✗ verified.js reads the open account, so the check cannot leave the queue"; exit 1; }
use "$BUNDLE" "currentRootIndex" "the shipped bundle does not check the current root — rebuild"
use "$BUNDLE" "NodeBehind" "the shipped bundle believes a node behind the head — rebuild"
# A note's leaf is Poseidon(COMMITMENT_LEAF_TAG, commitment, its block's
# timestamp), never the bare commitment: comparing commitments called every
# real note "Doesn't match Ethereum" from 3.0.30 to 3.0.33.
use "$VERIFIED" "hash.hash([COMMITMENT_LEAF_TAG, hex(n.commitment), hex(n.createdAtBlock)])" "the check no longer compares a note's timestamped leaf"
grep -q "notes.filter((c) => !inTree.has(leafKey(c)))" "$VERIFIED" && { echo "✗ the check compares bare commitments to the tree's leaves"; exit 1; }
use "$ENGJS" "createdAtBlock: n.createdAtBlock == null ? null : hex(n.createdAtBlock)" "discover no longer hands back each note's leaf time"
use "$WATCH" 'found.notes.filter { $0.status.uppercased() == "ACTIVE" }' "the check counts notes the balance does not"
use "$BUNDLE" "notesUnplaced" "the shipped bundle still compares bare commitments — rebuild"
use "$BUNDLE" "body64" "the shipped bundle's door reads a text body the app no longer sends — rebuild"
# **THE KEYS NEVER MOVE WITH THE SDK (2026-12-14).** Its app identifier is a
# placeholder; another value opens another, empty account over your money.
KEYSJS="tools/privacy-pools-engine/src/keys.js"
use "$KEYSJS" "export const APP_ID = 'TODO-privacy-pools-v2';" "the account's keys are derived from another identifier: every account opens empty"
use "$KEYSJS" "encode(APP_ID)" "the keys no longer use the identifier written here"
use "$ENGJS" "return keysFromSeed(bytesFromHex(seedHex), revocableKeyIndex);" "the engine derives keys around keys.js"
! grep -rnE 'import[^;]*APP_IDENTIFIER' tools/privacy-pools-engine/src >/dev/null || { echo "✗ the engine reads the identifier from the SDK again"; exit 1; }
use "tools/privacy-pools-engine/build.mjs" "import './keys-check.mjs';" "a build no longer checks a known seed's keys"
use "$BUNDLE" "TODO-privacy-pools-v2" "the shipped bundle derives keys from another identifier"
if [[ -d tools/privacy-pools-engine/node_modules ]] && command -v node >/dev/null; then
    node tools/privacy-pools-engine/keys-check.mjs >/dev/null || { echo "✗ a known seed no longer gives its keys"; exit 1; }
fi
# A private send is made at the fee the relayer SIGNED. Its quote names the fee
# beside the signed terms too, and only that one was held: a relayer could name
# a small one and be paid a large one. `quote-check.mjs` asks the engine with
# made-up quotes, honest and not; each mutation must fail it.
use "$ENGJS" "const ask = async (s, c) => heldQuote(await account.relayer.getWithdrawalQuote(relayer, {" "a withdrawal's quote is no longer held to what it signed"
use "$ENGJS" "fee: { feeAmount: hex(BigInt(quote.feeCommitment.feeAmount)), amountSent" "the fee handed to the app is not the one paid"
use "$BUNDLE" "FeeNotAsQuoted" "the shipped bundle takes a quote whose signed fee is not the one it names — rebuild"
use "$ONETH" 'where f.name == "FeeNotAsQuoted" {' "a quote that signs another fee is said as an account that could not open"
if [[ -d tools/privacy-pools-engine/node_modules ]] && command -v node >/dev/null; then
    node tools/privacy-pools-engine/quote-check.mjs >/dev/null || { echo "✗ the relayer's quote is held wrong"; exit 1; }
    MUTJS="tools/privacy-pools-engine/src/.engine-mutated.js"
    mutate_quote() {
        python3 -I - "$ENGJS" "$MUTJS" "$2" "$3" <<'PY' || { echo "✗ mutation did not apply: $1"; exit 1; }
import sys
s = open(sys.argv[1]).read(); assert s.count(sys.argv[3]) == 1
open(sys.argv[2], 'w').write(s.replace(sys.argv[3], sys.argv[4]))
PY
        # Caught is a check that failed by name, never an engine that did not load.
        local said; said=$(node tools/privacy-pools-engine/quote-check.mjs "$MUTJS" 2>&1) || true
        rm -f "$MUTJS"
        grep -qE '^[0-9]+ wrong$' <<< "$said" || { echo "✗ SURVIVED  $1"; exit 1; }
        echo "  ok   catches  $1"
    }
    mutate_quote "a signed fee above the one named" 'if (fee !== BigInt(quote.feeAmount) || ' 'if ('
    mutate_quote "a release that is not the shares asked for and the fee" ' || release !== asked + fee) {' ') {'
    mutate_quote "an honest quote refused for a share" 'release !== asked + fee) {' 'release !== asked + fee + 1n) {'
    mutate_quote "a quote taken as it came" '  return quote;
}' '  return quote;
}
heldQuote = (quote) => quote;'
fi
echo "  ok   the door is asked before the funnel, pins are checked before a file is kept, the page reaches no host, two networks behind one switch"

TMP=$(mktemp -d /tmp/privacy-engine-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
enum DS { static let device = "Casberi" }
// Your own node, as `OwnNodeStore` keeps it: none until a check sets one.
struct OwnNodeSettings { var nodes: [String: String] = [:]; func address(for c: Int) -> String? { nodes[String(c)] } }
enum OwnNodeStore {
    nonisolated(unsafe) static var settings = OwnNodeSettings()
    static func nodes(for c: Int, else others: [String]) -> [String] { settings.address(for: c).map { [$0] } ?? others }
}
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias W = PrivacyEngineWire

// The wire.
let good = #"{"ok":true,"value":{"registered":true,"ms":12}}"#
check(W.account(roots: ["old", "new"], registered: "new") == "new", "an older root that arrived later took the registered one's place")
check(W.account(roots: ["old", "new"], registered: nil) == "old" && W.account(roots: ["old"], registered: "gone") == "old", "with none seen registered, the account is not the oldest here")
check(W.account(roots: [], registered: "new") == nil, "a root that is not on this phone holds the account")
check((try? W.decode(W.Registered.self, from: good)) == W.Registered(registered: true, ms: 12), "an ok envelope decodes to its value")
do { _ = try W.decode(W.Registered.self, from: #"{"ok":false,"error":{"name":"NotTestnet","message":"chain 1"}}"#); check(false, "an error envelope threw") }
catch let f as W.Failure { check(f == W.Failure(name: "NotTestnet", message: "chain 1"), "an error envelope throws the engine's error") }
catch { check(false, "an error envelope throws a Failure") }
check((try? W.decode(W.Registered.self, from: #"{"ok":false,"value":{"registered":true,"ms":1},"error":{"name":"E","message":"m"}}"#)) == nil,
      "a failed envelope never reads as a value, even carrying one")
check((try? W.decode(W.Registered.self, from: #"{"ok":true}"#)) == nil, "ok without a value is a failure")
check((try? W.decode(W.Registered.self, from: "not json")) == nil, "a reply that is not an envelope is a failure")
let openJSON = (try? W.encode(W.Open(seed: "0x" + String(repeating: "ab", count: 32), revocableKeyIndex: "0x0", owner: "0x01", network: .sepolia))) ?? ""
check(openJSON.contains(#""chainId":11155111"#) && openJSON.contains(#""withdrawProcessor":"0x7430cc030d7eb8C83E76cD983996982C8C054204""#),
      "open carries the network the page checks")
check(Set(W.Method.allCases.map(\.rawValue)) == ["info", "open", "close", "isRegistered", "prepareRegister", "prepareDeposit", "discover", "check", "prepareTransfer", "prepareWithdraw", "bench", "labelHash", "relay", "prepareRagequit", "prepareYieldDeposit", "prepareBridgedYieldDeposit", "verifyHoldings", "release", "quoteSwap", "prepareSwap", "yieldEarned", "points"],
      "the methods are the page's")
// A relayed send's receipt (0xBow website-v2 #125): reverted is false, never nil.
// A deposit's keys against the ones the keystore holds for its owner.
let vk = "0x593263983a4426a9f98ab5cb1012c17ef2224e29148b524876de8be25eb8b677"
check(W.registered(vk.uppercased().replacingOccurrences(of: "0X", with: "0x"), is: vk) == true, "an account's own keys read as another's")
check(W.registered("0xa2d9f771e4da23e76ed7a475f9556f53b74a624cdb8e98b5c6187d08d9a89222", is: vk) == false, "another root's keys read as this one's")
check(W.registered(nil, is: vk) == nil && W.registered("0x", is: vk) == nil && W.registered("0x" + String(repeating: "0", count: 64), is: vk) == nil, "no answer, or no key, reads as another's")
check(W.relayOutcome(receipt: ["status": "0x1"]) == true, "a mined send went")
check(W.relayOutcome(receipt: ["status": "0x0"]) == false, "a mined revert is a revert")
check(W.relayOutcome(receipt: NSNull()) == nil && W.relayOutcome(receipt: nil) == nil, "not mined yet is unknown, never a revert")
check(W.relayOutcome(receipt: ["blockNumber": "0x1"]) == nil, "a receipt without a status is unknown")
// The holdings check's door: a circuit is an address or nothing,
// and only `holdings` is a purpose.
let named = #"{"params":[{"to":"0x1","data":"0x70a08231000000000000000000000000d8da6bf26964af9d7eed9e03e53415d37aa96045"}]}"#
check(W.isolation("0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045", naming: named) == "0xd8da6bf26964af9d7eed9e03e53415d37aa96045", "a wallet's address its request names is its circuit, lowercased")
check(W.isolation("0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045", naming: #"{"params":[]}"#) == nil, "an address the request does not name is no circuit (privacy pass 2026-12-18)")
check(W.isolation("rpc.mevblocker.io", naming: named) == nil, "a host is never a circuit the page may name")
check(W.isolation("0xd8dA6BF26964aF9D7eEd9e03E53415D37aA9604", naming: named) == nil, "a short address is no circuit")
check(W.isolation("0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045 ", naming: named) == nil, "an address with anything after it is no circuit")
check(W.isolation(42, naming: named) == nil, "a number is no circuit")
check(W.Purpose(rawValue: "holdings") == .holdings && W.Purpose(rawValue: "anything") == nil, "holdings is the one purpose")

// The network door.
let declared = ["api-dev.0xbow.io", "ethereum-sepolia-rpc.publicnode.com"]
func allows(_ s: String) -> Bool { W.allows(URL(string: s)!, declared: declared) }
check(allows("https://api-dev.0xbow.io/global/public/entrypoints"), "a declared host is allowed")
check(allows("https://eu.api-dev.0xbow.io/x"), "a declared host's subdomain is allowed")
check(!allows("http://api-dev.0xbow.io/x"), "plain http is refused")
check(!allows("https://user:pw@api-dev.0xbow.io/x"), "credentials in the URL are refused")
check(!allows("https://api-dev.0xbow.io:8443/x"), "another port is refused")
check(allows("https://api-dev.0xbow.io:443/x"), "the default port is allowed")
check(!allows("https://evilapi-dev.0xbow.io/x"), "a host that only ends with a declared one's text is refused")
check(!allows("https://api-dev.0xbow.io.evil.com/x"), "a declared host as a prefix is refused")
check(!allows("https://li.quest/v1/quote"), "an undeclared host is refused")
check(!allows("casberi-engine://engine/x"), "the app's own scheme never reaches the network door")

// Two networks behind one switch.
check((try? PrivacyNetwork.sepolia.check()) != nil, "Sepolia opens")
let eth = PrivacyNetwork.ethereum
if PrivateMainnet.on {
    check((try? eth.check()) != nil, "Ethereum opens with the switch on")
} else {
    do { try eth.check(); check(false, "Ethereum is refused with the switch off") }
    catch { check((error as? PrivacyNetwork.Refusal) == .notServed(1), "Ethereum is refused with the switch off") }
    check(PrivacyNetwork.forChain(1) == nil, "with the switch off no note names Ethereum's network")
}
for other in [8453, 10, 42161, 56, 137] {
    let n = PrivacyNetwork(chainId: other, rpcUrl: eth.rpcUrl, aspUrl: eth.aspUrl, relayerUrl: eth.relayerUrl, relayerAddress: eth.relayerAddress,
                           transferProcessor: eth.transferProcessor, withdrawProcessor: eth.withdrawProcessor, entrypoint: eth.entrypoint,
                           pool: eth.pool, keystore: eth.keystore, aspRegistry: eth.aspRegistry, fromBlock: eth.fromBlock)
    do { try n.check(); check(false, "chain \(other) is refused") } catch { check((error as? PrivacyNetwork.Refusal) == .notServed(other), "chain \(other) is refused") }
}
// Ethereum is the deployment read on chain 2026-10-26 (and run in
// simulation by tools/privacy-pools-engine/mainnet-sim.mjs).
check(eth.entrypoint == "0xca1e072236D231130059eeA6Bfceb7F4e9a1F0C3" && eth.pool == "0x0Eb42804BF897662aF851370eaeAdcDBEC1b97ed"
      && eth.keystore == "0x6E463391c79b7e1A88eF26E0B023f9A6C9938a71" && eth.aspRegistry == "0x259C0BEa1d783c202509BD3b2688d23b8AEf58B0",
      "Ethereum's Entrypoint, PoolVault, Keystore and ASP registry are the ones on chain")
check(eth.withdrawProcessor == "0x01a8Fa4dbb60187aD8d3c3d08E7Fb8C14198A461" && eth.relayerAddress == "0x9e2f1B234953F46c6091636290E9035618EA3C07",
      "Ethereum's relay and the relayer's signer are the production relayer's")
check(eth.fromBlock == 25_884_231, "Ethereum's first block is the keystore's (older than the pool and the ASP's fromBlock)")
check(eth.aspUrl == "https://api-v2.0xbow.io" && eth.relayerUrl == "https://relayer-v2-prod-149184580131.us-east1.run.app", "production ASP and relayer")
check(eth.yield.map(\.symbol) == ["ETH", "USDC", "USDT"] && eth.yield[0].native && !eth.yield[1].native && !eth.yield[2].native,
      "ppETH (native), ppUSDC and ppUSDT earn, USDC the first dollar (every `first { !$0.native }` means USDC)")
check(eth.yieldPool(for: "0xEeeeeEeeeEeEeeEeEeEeeEEEeeeeEeeeeeeeEEeE")?.share == "0x66051920D25af4E3596A8a46309F4D045F9D83B7", "ETH deposits into ppETH")
check(eth.yieldPool(for: "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48")?.router == "0xe76E793d776c1e207aD7a7fa7C57d27420d85110", "USDC deposits through ppUSDC's router")
check(eth.yieldPool(for: "0xdAC17F958D2ee523a2206206994597C13D831ec7")?.router == "0x13a0b86bac3e0C29bd64fED7BCD2EE84f371f41C"
      && eth.dollar("USDT")?.underlyingDecimals == 6, "USDT deposits through ppUSDT's router, six places")
check(eth.dollars.map(\.symbol) == ["USDC", "USDT"] && eth.dollar("ETH") == nil, "the dollars are USDC then USDT, never ETH")
check(PrivacyNetwork.sepolia.yield.isEmpty && PrivacyNetwork.sepolia.yieldPool(for: "0xEeeeeEeeeEeEeeEeEeEeeEEEeeeeEeeeeeeeEEeE") == nil, "Sepolia earns nothing")
check(eth.logsUrl == nil && PrivacyNetwork.sepolia.logsUrl == PrivacyNetwork.sepoliaLogsUrl, "Ethereum reads its logs from its own node")
let ethJSON = (try? W.encode(W.Open(seed: "0x" + String(repeating: "ab", count: 32), revocableKeyIndex: "0x0", owner: "0x01", network: eth))) ?? ""
check(ethJSON.contains(#""chainId":1,"#) && ethJSON.contains(#""router":"0x77613D670BB9fD48A9898D0eac8ebf21B566F960""#) && ethJSON.contains(#""native":true"#),
      "open carries Ethereum's yield pools to the page")
check(W.throttled(status: 200, body: #"{"error":{"code":-32603,"message":"service temporarily unavailable"}}"#), "MEV Blocker's busy answer is waited out")

// The circuits.
let pins = PrivacyArtifacts.sepoliaPins
check(pins.count == 27, "27 circuits are pinned (deposit, ragequit, transact 1x1…5x5)")
for (name, c) in pins { for kind in PrivacyArtifacts.Kind.allCases {
    let f = c.file(kind)
    check(f.sha256.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil, "\(name).\(kind) has a SHA-256 pin")
    check(f.cid.hasPrefix("Qm") && f.cid.count == 46, "\(name).\(kind) has a CID")
} }
check(pins["deposit"]?.zkey.sha256 == "0e64b6d15ea540b3ab04d5596ab45d1ed6df0872e0261a850039372104837b30",
      "Sepolia's deposit key is 1.0.0's dev key, the one its verifier holds")
let ceremony = PrivacyArtifacts.ceremonyPins
check(ceremony.count == 27 && Set(ceremony.keys) == Set(pins.keys), "27 ceremony circuits, the same names")
check(PrivacyArtifacts.pins(chainId: 1) == ceremony && PrivacyArtifacts.pins(chainId: 11155111) == pins && PrivacyArtifacts.pins(chainId: 8453) == nil,
      "Ethereum proves with the ceremony keys, Sepolia with the dev keys, nothing else with any")
for name in pins.keys { check(ceremony[name]?.zkey != pins[name]?.zkey, "\(name)'s ceremony key is not the dev key") }
// The three keys whose proofs mainnet's verifiers accepted in simulation
// (mainnet-sim.mjs, 2026-10-26: a deposit, a ragequit, a relayed withdrawal).
check(ceremony["deposit"]?.zkey.sha256 == "e6fb5283c7b7511b0422a773d9f054925969e47e8ddf55a6b38b590c951a73a4"
      && ceremony["ragequit"]?.zkey.sha256 == "044abe871b1b79fecb6b4ca6128d08a142d7ce8665f439032953bae92f6ab076"
      && ceremony["transact_1x1"]?.zkey.sha256 == "e92ad88f417c034f073580658839b64fdd1ad3c89a86a9faa926728f80351121",
      "the deposit, ragequit and withdrawal keys are the ones mainnet verified in simulation")
check(PrivacyArtifacts.request(path: "artifact/deposit/zkey", pins: pins)?.file == pins["deposit"]?.zkey, "a pinned path names its file")
for bad in ["artifact/../zkey", "artifact/deposit/pkey", "artifact/deposit", "artifact/deposit/zkey/x", "artifact/transact_6x6/zkey",
            "artifact/Deposit/zkey", "files/deposit/zkey", "artifact/deposit%2F../zkey"] {
    check(PrivacyArtifacts.request(path: bad, pins: pins) == nil, "\(bad) names nothing")
}
let bytes = Data("a circuit file".utf8)
let pin = PrivacyArtifacts.File(cid: "Qm" + String(repeating: "x", count: 44), sha256: PrivacyArtifacts.sha256Hex(bytes))
check(PrivacyArtifacts.verify(bytes, against: pin), "bytes that hash to the pin pass")
check(PrivacyArtifacts.verify(bytes, against: .init(cid: pin.cid, sha256: pin.sha256.uppercased())), "the pin's case does not matter")
var flipped = bytes; flipped[0] ^= 1
check(!PrivacyArtifacts.verify(flipped, against: pin), "one flipped bit is refused")
check(!PrivacyArtifacts.verify(Data(), against: .init(cid: pin.cid, sha256: PrivacyArtifacts.sha256Hex(Data()))), "an empty file is refused")
check(!PrivacyArtifacts.verify(bytes, against: .init(cid: pin.cid, sha256: "")), "a missing pin passes nothing")
check(PrivacyArtifacts.cacheURL(for: pin, in: URL(fileURLWithPath: "/c")).lastPathComponent == pin.sha256, "a file is kept under its hash")
check(PrivacyArtifacts.urls(for: pin).allSatisfy { $0.absoluteString.hasSuffix("/ipfs/" + pin.cid) }, "a file is fetched by its CID")

// The registry.
let engine = NetworkReach.endpoint(forService: "Privacy Pools engine")
let circuits = NetworkReach.endpoint(forService: "Privacy Pools circuits")
check(engine?.throughTor == true, "the engine's reads go through Tor")
// A swap inside the pool (2026-12-14): Ethereum only, the engine told where,
// LI.FI's host named only there, the least it may return always sent.
check(PrivacyNetwork.ethereum.relaySwaps == "0xd0395c08DD8eA7671a7A65bDca8E473e8E8260a8" && PrivacyNetwork.sepolia.relaySwaps == nil, "0xBow's swap contract, Ethereum's alone")
check(PrivacyNetwork.ethereum.hosts.contains("li.quest") && !PrivacyNetwork.sepolia.hosts.contains("li.quest"), "LI.FI is asked only where a swap is")
check((try? W.encode(PrivacyNetwork.ethereum))?.contains("relaySwaps") == true, "open tells the page the swap contract")
check((try? W.encode(W.Swap(from: "0xa", to: "0xb", amount: "0x1", atLeast: "0x2"))) == #"{"amount":"0x1","atLeast":"0x2","from":"0xa","to":"0xb"}"#, "a swap carries its floor")
for host in PrivacyNetwork.sepolia.hosts + PrivacyNetwork.ethereum.hosts {
    check(engine.map { W.allows(URL(string: "https://\(host)/")!, declared: $0.hosts) } == true, "\(host) is declared for the engine")
}
for gateway in PrivacyArtifacts.gateways {
    let host = URL(string: gateway)!.host!
    check(circuits?.hosts.contains(host) == true, "\(host) is declared for the circuits")
}

// Your own node for Ethereum: the engine reads it alone, with no standby.
OwnNodeStore.settings.nodes["1"] = "https://own.node.example"
check(PrivacyNetwork.ethereum.rpcUrl == "https://own.node.example", "Privacy Pools does not read your own node")
check(PrivacyNetwork.ethereum.standbyRpcUrl == nil, "a standby stands beside your own node")
check(!PrivacyNetwork.ethereum.hosts.contains("rpc.mevblocker.io"), "MEV Blocker is still asked beside your own node")
OwnNodeStore.settings.nodes = [:]
check(PrivacyNetwork.ethereum.rpcUrl == "https://rpc.mevblocker.io", "without your node, MEV Blocker is not the node")
if failures > 0 { print("✗ \(failures) failure(s)"); exit(1) }
print("ok")
SWIFT

compile_and_run() {
    swiftc -Onone "$1" "$2" "$PINS" "$REACH" "$TMP/main.swift" -o "$TMP/run" 2>"$TMP/err" \
        || { head -20 "$TMP/err"; return 2; }
    "$TMP/run"
}
compile_and_run "$WIRE" "$ART" || { echo "✗ the engine's rules fail their own self-test"; exit 1; }
# The kill switch off: Ethereum is refused, and the rest still holds.
sed 's/    static let on = true/    static let on = false/' "$WIRE" > "$TMP/off.swift"
cmp -s "$WIRE" "$TMP/off.swift" && { echo "✗ the kill switch could not be turned off for its test"; exit 1; }
compile_and_run "$TMP/off.swift" "$ART" || { echo "✗ with the kill switch off, Ethereum is not refused"; exit 1; }
echo "  ok   the wire, the door, two networks behind one switch (both ways), 27 pinned circuits a network and the registry"

mutate() {
    local name="$1" file="$2" perl_expr="$3"
    cp "$file" "$TMP/mut.swift"
    perl -0pi -e "$perl_expr" "$TMP/mut.swift"
    if cmp -s "$file" "$TMP/mut.swift"; then echo "✗ mutation did not apply: $name"; exit 1; fi
    local ok
    if [[ "$file" == "$WIRE" ]]; then ok=$(compile_and_run "$TMP/mut.swift" "$ART" >/dev/null 2>&1 && echo y || echo n)
    else ok=$(compile_and_run "$WIRE" "$TMP/mut.swift" >/dev/null 2>&1 && echo y || echo n); fi
    [[ "$ok" == n ]] || { echo "✗ SURVIVED  $name"; exit 1; }
    echo "  ok   catches  $name"
}
mutate "the door drops the label boundary" "$WIRE" 's/host\.hasSuffix\("\." \+ d\)/host.hasSuffix(d)/'
mutate "the door takes plain http" "$WIRE" 's/guard url\.scheme == "https", /guard url.scheme == "https" || url.scheme == "http", /'
mutate "a failed envelope with a value reads as one" "$WIRE" 's/if envelope\.ok, let value = envelope\.value/if let value = envelope.value/'
mutate "any chain opens" "$WIRE" 's/guard Self\.served\.contains\(chainId\) else/guard chainId > 0 else/'
mutate "Ethereum proves with the dev keys" "$ART" 's/case PrivacyNetwork\.ethereum\.chainId: ceremonyPins/case PrivacyNetwork.ethereum.chainId: sepoliaPins/'
mutate "Ethereum's first block is the pool's" "$WIRE" 's/fromBlock: 25_884_231,/fromBlock: 25_884_277,/'
mutate "a USDC deposit goes to ppETH's router" "$WIRE" 's/router: "0xe76E793d776c1e207aD7a7fa7C57d27420d85110"/router: "0x77613D670BB9fD48A9898D0eac8ebf21B566F960"/'
mutate "an older root takes the account" "$WIRE" 's/registered\.flatMap \{ roots\.contains\(\$0\) \? \$0 : nil \} \?\? roots\.first/roots.first/'
mutate "a root not here holds the account" "$WIRE" 's/registered\.flatMap \{ roots\.contains\(\$0\) \? \$0 : nil \} \?\? roots\.first/registered ?? roots.first/'
mutate "MEV Blocker's busy answer is an answer" "$WIRE" 's/\|temporarily unavailable"#/"#/'
mutate "a file is kept without its hash" "$ART" 's/return sha256Hex\(data\) == file\.sha256\.lowercased\(\)/return true/'
mutate "a longer path names a file" "$ART" 's/guard parts\.count == 3, /guard parts.count >= 3, /'
# The switch, off, must refuse Ethereum: a `served` that ignores it is caught.
cp "$TMP/off.swift" "$TMP/offmut.swift"
perl -0pi -e 's/static var served: Set<Int> \{ PrivateMainnet\.on \? testnets\.union\(\[1\]\) : testnets \}/static var served: Set<Int> { testnets.union([1]) }/' "$TMP/offmut.swift"
cmp -s "$TMP/off.swift" "$TMP/offmut.swift" && { echo "✗ mutation did not apply: the kill switch is ignored"; exit 1; }
if compile_and_run "$TMP/offmut.swift" "$ART" >/dev/null 2>&1; then echo "✗ SURVIVED  the kill switch is ignored"; exit 1; fi
echo "  ok   catches  the kill switch is ignored"
echo "  ok   13 mutations"
