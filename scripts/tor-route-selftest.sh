#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# tor-route-selftest.sh — which requests go through Tor (prd §1495).
#
# `TorRoute` and `NetworkReach` are Foundation-only, so this compiles the two
# real files against a stub `TorShim` module (so `canImport(TorShim)` holds, as
# on iOS) and drives the rule: a wallet host goes through Tor on a circuit
# keyed by the wallet it names; a host measured refusing Tor goes direct and is
# told apart; a Feed app's host never goes through Tor; and there is no way
# around Tor to read a wallet (user: "it shouldn't be optional it should be
# default"). It also asserts the USE — the funnel asks the rule before it sends, a Tor answer never falls back to a direct read, an exit's 403 is an
# outage and never the provider's refusal (§827b), no proxy may fail over, and
# the receipts count what went through Tor — or the rule is a type nothing
# calls. Five mutations prove the assertions bite, each checked to have
# CHANGED the source.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="Casberi/Casberi/Model/TorRoute.swift"
REACH="Casberi/Casberi/Model/NetworkReach.swift"
FUNNEL="Casberi/Casberi/Model/IngestSupport.swift"
CLIENT="Casberi/Casberi/Model/TorClient.swift"
LEDGER="Casberi/Casberi/Model/NetworkLedger.swift"
for f in "$SRC" "$REACH" "$FUNNEL" "$CLIENT" "$LEDGER"; do
    [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done
echo "tor-route self-test"

use() { grep -q -- "$2" "$1" || { echo "✗ $3"; exit 1; } }
use "$FUNNEL" 'let way = TorRoute.way(for: request, service: service)' "IngestSupport.send no longer asks TorRoute, with its caller's service, before sending"
use "Casberi/Casberi/Model/Watchlist.swift" 'return await IngestSupport.getText(url, service: service)' "the watchlist no longer names its service, so its prices wait on a wallet's Tor circuit"
use "$FUNNEL" 'answer = await torData(for: request, isolation: tor)' "a Tor request no longer goes through torData"
use "$FUNNEL" 'NetworkLedger.shared.record(request, as: service, throughTor: tor != nil)' "the receipts no longer count what went through Tor"
use "$FUNNEL" 'guard (again.1 as? HTTPURLResponse)?.statusCode != 403 else {' "an exit's second 403 no longer reads as an outage"
# A 403 is the provider's own answer only where the caller says so and it carries JSON (prd §2059).
use "$FUNNEL" 'refusalIsAnswer && (answer.1 as? HTTPURLResponse)?.statusCode == 403' "an exit's 403 reads as a provider's answer for every caller"
use "Casberi/Casberi/Model/Aztec/ShieldBridge.swift" 'IngestSupport.$refusalIsAnswer.withValue(true) {' "Shield's refusal reads as Tor's: its reason is thrown away"
# A circuit that gave no answer is retired, so the next ask builds another (prd §1597).
use "$FUNNEL" 'TorClient.shared.retire(first, isolation: key)' "a first circuit that failed is asked again by the next request"
use "$FUNNEL" 'if !Task.isCancelled { TorClient.shared.retire(second, isolation: retry) }' "a second circuit that failed is asked again by the next request"
use "$CLIENT" 'guard sessions\[current\] === failed else' "a late failure retires a circuit newer than the one it rode"
use "$CLIENT" 'proxy.allowFailover = false' "a Tor proxy may fail over to a direct read"
if grep -q 'allowFailover = true' "$FUNNEL" "$CLIENT"; then echo "✗ a proxy fails over to a direct read"; exit 1; fi
# torData must not reach the plain session: everything after its guard rides Tor.
if awk '/private static func torData/,/^    }$/' "$FUNNEL" | grep -q 'session\.data'; then
    echo "✗ torData falls back to the direct session"; exit 1
fi
# No way around Tor: the rule has no bypass flag and no screen offers one.
if grep -rn -E 'readDirectly|Read without Tor|setDirect' Casberi/Casberi --include='*.swift' >/dev/null; then
    echo "✗ a way around Tor came back — wallet reads are never optional"; exit 1
fi
# The fallback asks Tor first, only with Tor up, and counts the direct read.
use "$FUNNEL" 'if answer == nil, TorRoute.fallsBack(host: request.url?.host(), path: request.url?.path() ?? ""), TorClient.shared.isConnected {' "the relayer's fallback no longer waits for Tor's refusal with Tor up, or no longer hands the rule its path"
use "$FUNNEL" 'TorFallback.shared.relayRefused()' "a relay Tor refused is no longer noted, so the move cannot say so"
use "Casberi/Casberi/Model/PrivateMove.swift" 'Tor refused the relay: try again in a minute' "a relay Tor refused no longer fails in words that say so"
use "$FUNNEL" 'NetworkLedger.shared.record(request, as: service, throughTor: false)' "a direct read after Tor's refusal is not counted as one"
# Since §1896 the private send's line is facts: "Not through Tor" is one.
use "Casberi/Casberi/Screens/MovePrivate.swift" 'if move.relayerDirect { facts.append(.init(name: String(localized: "Not through Tor")' "a private send reached directly no longer says it is not through Tor"
echo "  ok   the funnel routes through the rule, never fails over, has no bypass, and counts what went through Tor"

# Relay is gone (2026-12-09): nothing in Move says it carries a move.
MOVE="Casberi/Casberi/Screens/MoveSentence.swift"
grep -q 'relayCarries\|"Relay, not through Tor"' "$MOVE" && { echo "✗ Move says Relay carries a move again"; exit 1; }
echo "  ok   no move says Relay carries it"

TMP=$(mktemp -d /tmp/tor-route-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/shim"
cat > "$TMP/shim/module.modulemap" <<'MAP'
module TorShim { header "TorShim.h" export * }
MAP
echo '/* stub: TorRoute only asks whether the module exists */' > "$TMP/shim/TorShim.h"

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
// `NetworkReach`'s purposes name the device through the design system.
enum DS { static let device = "Casberi" }
var failures = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { print("  ✗ \(what)"); failures += 1 }
}
func way(_ url: String, body: String? = nil) -> TorRoute.Way {
    TorRoute.way(host: URL(string: url)?.host(), url: url, body: body.map { Data($0.utf8) })
}
let a = "0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045"
let b = "0x3f5CE5FBFe3E9af3971dD833D26bA9b5C936f0bE"
let rpcBody = { (addr: String) in #"{"jsonrpc":"2.0","method":"eth_getBalance","params":["\#(addr)","latest"]}"# }

check(TorRoute.available, "the stub module makes Tor available, as on iOS")
check(way("https://rpc.mevblocker.io", body: rpcBody(a)) == .tor(isolation: a.lowercased()),
      "a public node's read naming a wallet goes through Tor on that wallet's circuit")
check(way("https://api.zerion.io/v1/wallets/\(a)/positions/") == .tor(isolation: a.lowercased()),
      "Zerion's read goes through Tor on the wallet's circuit")
check(way("https://rpc.mevblocker.io", body: rpcBody(a)) != way("https://rpc.mevblocker.io", body: rpcBody(b)),
      "two wallets never share a circuit")
check(way("https://public.pimlico.io/v2/8453/rpc", body: rpcBody(b)) == .tor(isolation: b.lowercased()),
      "the bundler goes through Tor")
check(way("https://mempool.space/api/address/bc1qar0srrr7xfkvy5l643lydnw9re59gtzzwf5mdq/txs")
      == .tor(isolation: "bc1qar0srrr7xfkvy5l643lydnw9re59gtzzwf5mdq"),
      "a Bitcoin address keys its own circuit")
// A token read keys on its OWNER, not the token (spec 2026-12-10 item 8):
// every wallet asking USDC its balance shared one exit.
let usdc = "0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48"
let balanceOf = { (owner: String) in
    #"{"jsonrpc":"2.0","method":"eth_call","params":[{"to":"\#(usdc)","data":"0x70a08231000000000000000000000000\#(owner.dropFirst(2))"},"latest"]}"# }
check(way("https://rpc.mevblocker.io", body: balanceOf(a)) == .tor(isolation: a.lowercased()),
      "a balanceOf read goes on its owner's circuit, not the token's")
check(way("https://rpc.mevblocker.io", body: balanceOf(a)) != way("https://rpc.mevblocker.io", body: balanceOf(b)),
      "two owners asking one token never share a circuit")
let allowance = #"{"method":"eth_call","params":[{"to":"\#(usdc)","data":"0xdd62ed3e000000000000000000000000\#(b.dropFirst(2))000000000000000000000000\#(a.dropFirst(2))"},"latest"]}"#
check(way("https://rpc.mevblocker.io", body: allowance) == .tor(isolation: b.lowercased()),
      "an allowance read goes on its owner's circuit (the first word), not the spender's")
let amountFirst = #"{"method":"eth_call","params":[{"to":"\#(usdc)","data":"0xa9059cbb0000000000000000000000000000000000000000000000000de0b6b3a7640000000000000000000000000000\#(a.dropFirst(2))"},"latest"]}"#
check(way("https://rpc.mevblocker.io", body: amountFirst) == .tor(isolation: a.lowercased()),
      "a number word is not an address")
let logs = #"{"method":"eth_getLogs","params":[{"address":"\#(usdc)","topics":["0x8c5be1e5ebec7d5bd14f71427d1e84f3dd0314c0f7b2291e5b200ac8c7c3b925","0x000000000000000000000000\#(a.dropFirst(2))"]}]}"#
check(way("https://rpc.mevblocker.io", body: logs) == .tor(isolation: a.lowercased()),
      "a log filter goes on its owner topic's circuit, not the token's")
check(way("https://base-rpc.publicnode.com") == .tor(isolation: "base-rpc.publicnode.com"),
      "a wallet host's read naming no wallet shares the host's circuit")
check(way("https://api.bitrefill.com/v2/products", body: rpcBody(a)) == .refusesTor, "Bitrefill refuses Tor and is told apart")
check(way("https://tokens.uniswap.org") == .tor(isolation: "tokens.uniswap.org"),
      "Uniswap's token list (prd §1542) does not go through Tor, though it answered through it 3 of 3")
check(way("https://tokens.coingecko.com/base/all.json") == .tor(isolation: "tokens.coingecko.com"),
      "CoinGecko's Base list (prd §1665) does not go through Tor, though it answered through it 3 of 3")
check(way("https://linea.gateway.tenderly.co/", body: rpcBody(a)) == .refusesTor, "a Tenderly gateway refuses Tor")
check(way("https://rpc.gnosischain.com", body: rpcBody(a)) == .refusesTor, "Gnosis's RPC refuses Tor")
check(way("https://rpc.plasma.to", body: rpcBody(a)) == .tor(isolation: a.lowercased()),
      "Plasma's own RPC answers over Tor while thirdweb's refuses")
for url in ["https://x.com/i/api/2/notifications/all.json", "https://www.instagram.com/api/v1/news/inbox/",
            "https://www.tiktok.com/api/notice/multi/", "https://api.github.com/notifications",
            "https://public.api.bsky.app/xrpc/app.bsky.feed.getAuthorFeed", "https://gmail.googleapis.com/gmail/v1/users/me"] {
    check(way(url, body: rpcBody(a)) == .direct, "a Feed app never goes through Tor: \(url)")
}
check(way("https://evil.example/\(a)") == .direct, "an undeclared host is not a wallet host")
// A host two services share goes its caller's way (2026-11-01): the
// watchlist's prices on the Wallet's backstop host.
func named(_ url: String, _ service: String, body: String? = nil) -> TorRoute.Way {
    TorRoute.way(host: URL(string: url)?.host(), url: url, body: body.map { Data($0.utf8) }, service: service)
}
let llama = "https://coins.llama.fi/prices/current/coingecko:ethereum,base:0x833589fcd6edb6e08f4c7c32d4f71b54bda02913"
check(way(llama) == .tor(isolation: "0x833589fcd6edb6e08f4c7c32d4f71b54bda02913"), "the Wallet's backstop read still goes through Tor")
check(named(llama, "Token prices") == .direct, "the watchlist's price read goes direct")
check(named("https://rpc.mevblocker.io", "Token prices", body: rpcBody(a)) == .tor(isolation: a.lowercased()),
      "a read whose body names a wallet stays on Tor, whatever service it names")
// On a host the named service DECLARES (gas left "Token prices" 2026-12-10,
// so the line above no longer stands on a shared host).
check(named("https://coins.llama.fi/batchHistorical", "Token prices", body: rpcBody(a)) == .tor(isolation: a.lowercased()),
      "a read on a shared host whose body names a wallet stays on Tor, whatever service it names")
check(named("https://api.zerion.io/v1/wallets/\(a)/positions/", "Token prices") == .tor(isolation: a.lowercased()),
      "a service that does not declare the host routes nothing")
check(named(llama, "Wallet") == way(llama), "naming a routed service changes nothing")

for e in NetworkReach.endpoints where !e.refusesTor.isEmpty {
    check(e.throughTor, "\(e.service) lists hosts refusing Tor but is not routed")
    for h in e.refusesTor {
        check(e.hosts.contains { NetworkReach.matches(host: h, declared: $0) || NetworkReach.matches(host: $0, declared: h) },
              "\(e.service)'s refusing host \(h) is one of its hosts")
    }
}
// The one fallback: 0xBow's relayer alone may be read directly once Tor
// refused it, and only a routed entry's own host may be listed so.
check(TorRoute.fallsBack(host: "relayer-v2-prod-149184580131.us-east1.run.app"), "0xBow's relayer no longer falls back when Tor refuses it")
check(!TorRoute.fallsBack(host: "api-v2.0xbow.io"), "0xBow's review service falls back around Tor")
// The relayer's details may go around Tor; a committed quote (it names the
// recipient) and the relay never (spec 2026-12-10 item 12, review 2026-12-18).
let relayer = "relayer-v2-prod-149184580131.us-east1.run.app"
check(!TorRoute.fallsBack(host: relayer, path: "/v1/quote/evm/1/receive"), "the relayer's committed quote goes around Tor")
// Its details too (privacy pass 2026-12-18): read direct just before a
// withdrawal, they tell 0xBow which IP is about to withdraw.
check(!TorRoute.fallsBack(host: relayer, path: "/v1/details"), "the relayer's details go around Tor")
check(!TorRoute.fallsBack(host: relayer, path: "/v1/details/evm/1"), "the relayer's details go around Tor")
// A receipt names only its hash: it takes the transaction's own circuit,
// never the host's, which every other receipt shared (privacy pass).
let receipt = Data(#"{"jsonrpc":"2.0","id":1,"method":"eth_getTransactionReceipt","params":["0x8f3c1e6a5b2d4c7e9f0a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60"]}"#.utf8)
check(TorRoute.isolationKey(url: "https://rpc.mevblocker.io", body: receipt, host: "rpc.mevblocker.io")
      == "tx:0x8f3c1e6a5b2d4c7e9f0a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60", "a receipt shares the host's circuit")
for p in ["/v1/relay/evm/1/relay", "/v1/relay/evm/1/withdrawal", "/v1/relay/evm/1/batch", "/V1/Relay/evm/1/register"] {
    check(!TorRoute.fallsBack(host: relayer, path: p), "a relay is posted around Tor: \(p)")
}
check(!TorRoute.fallsBack(host: "rpc.mevblocker.io"), "a node falls back around Tor")
check(!TorRoute.fallsBack(host: "api.zerion.io"), "Zerion falls back around Tor")
for e in NetworkReach.endpoints where !e.directWhenRefused.isEmpty {
    check(e.throughTor, "\(e.service) falls back but is not routed")
    for h in e.directWhenRefused {
        check(e.hosts.contains { NetworkReach.matches(host: h, declared: $0) }, "\(e.service)'s fallback host \(h) is one of its hosts")
    }
}
for name in ["X notifications", "Instagram live", "TikTok live", "Gmail", "iCloud Mail",
             "GitHub", "Bluesky", "Privy", "Connect a wallet", "Token prices"] {
    check(NetworkReach.endpoint(forService: name)?.throughTor == false, "\(name) is not routed through Tor")
}

if failures > 0 { print("✗ \(failures) failure(s)"); exit(1) }
print("ok")
SWIFT

compile_and_run() {
    swiftc -Onone -I "$TMP/shim" "$1" "$REACH" "$TMP/main.swift" -o "$TMP/run" 2>"$TMP/err" \
        || { head -20 "$TMP/err"; return 2; }
    "$TMP/run"
}
compile_and_run "$SRC" || { echo "✗ the rule fails its own self-test"; exit 1; }
echo "  ok   wallets through Tor on their own circuits, refusers and Feed apps direct"

mutate() {
    local name="$1" perl_expr="$2"
    cp "$SRC" "$TMP/mut.swift"
    perl -0pi -e "$perl_expr" "$TMP/mut.swift"
    if cmp -s "$SRC" "$TMP/mut.swift"; then echo "✗ mutation did not apply: $name"; exit 1; fi
    if compile_and_run "$TMP/mut.swift" >/dev/null 2>&1; then
        echo "✗ SURVIVED  $name"; exit 1
    fi
    echo "  ok   catches  $name"
}
mutate "a host refusing Tor is routed anyway" 's/return \.refusesTor\n/return .tor(isolation: host)\n/'
mutate "every wallet shares one circuit" 's/return \.tor\(isolation: isolationKey\(url: url, body: body, host: host\)\)/return .tor(isolation: host)/'
mutate "a refusing host's subdomain is routed" 's/endpoint\.refusesTor\.contains\(where: \{ NetworkReach\.matches\(host: host, declared: \$0\) \}\)/endpoint.refusesTor.contains(host)/'
mutate "every host goes through Tor" 's/guard let endpoint = endpoint\(forHost: host\), endpoint\.throughTor else \{ return \.direct \}/guard let endpoint = endpoint(forHost: host) else { return .tor(isolation: host) }/'
mutate "a named service carries a wallet's RPC around Tor" 's/\),\n\s+isolationKey\(url: "", body: body, host: host\) == host \{/) {/'
mutate "a relay falls back around Tor" 's/guard !neverDirect\.contains\(where: \{ path\.lowercased\(\)\.contains\(\$0\) \}\) else \{ return false \}/_ = path/'
mutate "a token read keys on the token, not its owner" 's/if let owner = abiAddress\(in: bodyText\) \{ return owner \}/_ = bodyText/'
mutate "a number word keys a circuit" 's/guard address\.prefix\(8\) != "00000000" else \{ return nil \}/_ = address/'
echo "  ok   8 mutations"
