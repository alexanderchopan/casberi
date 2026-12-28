#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Direct-swap self-test — Move's swaps go straight to the
# exchanges: the phone asks every pool, picks the best output and writes the
# swap's calls itself.
#
#   Casberi/Casberi/Model/YourAccountSwap.swift   compiled WHOLE and unmodified
#   Casberi/Casberi/Model/OpenTokenList.swift      compiled WHOLE and unmodified
#
# The failures that cost money, each one silent until it signs:
#
#   • A CALL TO A CONTRACT NOBODY PINNED. Every byte is the phone's now, so a
#     router address typo'd in the book, or a check that waves any address
#     through, sends the account's tokens to whoever is at that address.
#   • AN APPROVAL WIDER THAN THE SWAP, or to a router other than the one that
#     swaps: a standing allowance anyone holding that router can drain.
#   • A MINIMUM THAT IS NOT THE QUOTE LESS THE LIMIT: zero (a sandwich takes
#     everything) or the full quote (every swap fails).
#   • THE CALLDATA ITSELF. Every vector in `fixtures/direct-swap/vectors.json`
#     was written by an independent encoder and SIMULATED ON BASE in one
#     block, every call succeeding (the note in the file says when); the
#     builder here must write those exact bytes — ETH in and out through the
#     routers' own wrapping, one pool and two, Uniswap, Slipstream and v2.
#   • THE WRONG ROUTE. The best output wins; a tie goes to one pool over two,
#     then to the book's order — never to whichever answered last.
#   • A MULTICALL ANSWER MISREAD: a real `aggregate3` answer from Base, read
#     back to the amounts the independent decoder read.
#   • AN OPEN-LIST ROW TAKEN ON FAITH: a malformed address or decimals kept.
#   • UNISWAP V4 ON ETHEREUM: the quoter's and the Universal
#     Router's bytes against `fixtures/direct-swap/uniswap-v4-ethereum.json`,
#     written by an independent encoder and SIMULATED ON ETHEREUM in one
#     block (USDC to AZTEC through ETH, ETH in, ETH out); the sold token
#     HANDED to the router, exactly, just before the swap, never approved,
#     never to another router; TAKE paying the account by name; WETH itself
#     never written into a pool that holds ETH; an amount past uint128 never
#     asked.
#   • UNISWAP V4 ON BASE AND ROBINHOOD: their vectors simulated
#     there; Robinhood's router's newer encoding (a per-hop slippage list);
#     a measured key asked for its own pair only; a pool fee said only where
#     the pool charges it (no dynamic fee, no hook that takes a cut).
#   • A THIN POOL SAID: a swap's price impact read against a
#     sliver of it through the same route, the sliver far enough above the
#     answer's rounding, the warning from 1% and never under.
#   • A POOL FEE SAID TO FOUR PLACES: rounded to two, trailing
#     zeros trimmed, "under 0.01%" below that; the route keeps the exact fee.
#   • A ROUND-UP BOUGHT THE WRONG WAY: a buy on the send's own
#     network is the exchanges', never Relay's; an exchange buy is
#     known by its own transaction — this account's dollar leaving in exactly
#     the buy's amount, in its window — and nothing else.
#
# Pure, local, deterministic — no network, no simulator, no key. Then every
# guard is proven to catch something: each mutation below breaks the shipped
# source one way, and the harness must fail.
set -euo pipefail
cd "$(dirname "$0")/.."

SWAP="Casberi/Casberi/Model/YourAccountSwap.swift"
ACROSS="Casberi/Casberi/Model/YourAccountAcross.swift"
LIST="Casberi/Casberi/Model/OpenTokenList.swift"
ACCOUNT="Casberi/Casberi/Model/YourAccount.swift"
OP="Casberi/Casberi/Model/YourAccountOp.swift"
ADAPTER="Casberi/Casberi/Model/YourAccount7579.swift"
TX="Casberi/Casberi/Model/SafeTransaction.swift"
KECCAK="Casberi/Casberi/Model/Keccak256.swift"
CLEARSIGN="Casberi/Casberi/Model/ClearSign.swift"
WEBAUTHN="Casberi/Casberi/Model/SafeWebAuthnSignature.swift"
TYPED="Casberi/Casberi/Model/SafeTypedData.swift"
ROUNDUPS="Casberi/Casberi/Model/RoundUps.swift"
FIXTURES="$PWD/scripts/fixtures/direct-swap"
for f in "$SWAP" "$LIST" "$ACCOUNT" "$OP" "$ADAPTER" "$TX" "$KECCAK" "$CLEARSIGN" "$WEBAUTHN" "$TYPED" "$ROUNDUPS" "$FIXTURES/vectors.json" "$FIXTURES/sushi-robinhood.json" "$FIXTURES/uniswap-v4-ethereum.json" "$FIXTURES/uniswap-v4-base.json" "$FIXTURES/uniswap-v4-robinhood.json"; do
  [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done

TMP=$(mktemp -d /tmp/direct-swap-selftest.XXXXXX)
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
typealias S = YourAccountSwap
var bad = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ " + what); bad += 1 } }
let dir = ProcessInfo.processInfo.environment["FIXTURES"]!
let fixture = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: dir + "/vectors.json"))) as! [String: Any]
let account = fixture["account"] as! String
let deadline = fixture["deadline"] as! Int
let base = S.base

// ── The book: every router pinned, the quoters on their factories ─────────
check(base.venues.map(\.router) == ["0x2626664c2603336e57b271c5c0b26f421741e481", "0xbe6d8f0d05cc4be24d5167a3ef062215be6d18a5",
                                    "0xcbbb8035cac7d4b3ca7abb74cf7bdf900215ce0d", "0x698cb2b6dd822994581fea6ea4fc755d1363a92f",
                                    "0xcf77a3ba9a5ca399b7c97c74d54e5b1beb874e43", "0x6ff5693b99212da76ad316178a184ab56d299b43"],
      "Base's routers are not the six read on chain (Uniswap SwapRouter02, Slipstream ×3, Aerodrome v2, the Universal Router)")
// The book as Base's recorded answer saw it: every venue before v4.
let base5 = S.Book(chainId: 8453, weth: base.weth, hubs: base.hubs, venues: Array(base.venues.prefix(5)), slippageBps: base.slippageBps)
check(S.ethereum.venues.map(\.router) == ["0x68b3465833fb72a70ecdf485e0e4c7bd8665fc45", "0x66a9893cc07d91d95644aedd05d03f95e1dba8af"],
      "Ethereum's routers are not Uniswap's SwapRouter02 and its Universal Router (v4)")
check(S.robinhood.venues.map(\.router) == ["0xcaf681a66d020601342297493863e78c959e5cb2", "0x8e6fd69a77e88ee20ba4b4fbd59dfcda3ec0e98a",
                                            "0x8876789976decbfcbbbe364623c63652db8c0904"],
      "Robinhood Chain's routers are not Uniswap's SwapRouter02, Sushi's RedSnwapper and the Universal Router there")
check(S.robinhood.venues.map(\.kind) == [.uniswap, .sushi, .uniswapV4]
      && S.robinhood.venues[1].executor == "0x0e867974275cd31c25015c2753c9d75f9f355379"
      && S.robinhood.venues[1].quoter == "0x3e290e5e01818002a0b672148bdc7514d861c7b3"
      && S.robinhood.venues[1].factory == "0xe51960f1b45f1c9fb6d166e6a884f866fc70433b",
      "Sushi on Robinhood is not its QuoterV2, factory and RouteProcessor (MUSEGOD's only pool is Sushi's)")
check(S.exchange(ofRouter: "0x8e6fd69a77e88ee20ba4b4fbd59dfcda3ec0e98a") == "Sushi", "Sushi's RedSnwapper is not named Sushi")
check(S.robinhood.weth == "0x0bd7d308f8e1639fab988df18a8011f41eacad73", "Robinhood Chain's WETH is not its router's WETH9()")
check(S.books.allSatisfy { b in b.venues.allSatisfy { $0.router == $0.router.lowercased() && $0.quoter == $0.quoter.lowercased() } },
      "a pinned address is not lowercase, so a comparison against a lowercased call misses it")
check(S.base.slippageBps == 50 && S.robinhood.slippageBps == 50 && S.ethereum.slippageBps == 30,
      "the slippage limits are not 0.5% on Base and Robinhood Chain and 0.3% on Ethereum")
check(S.supported(YourAccountOp.base) && S.supported(YourAccountOp.ethereum) && S.supported(YourAccountOp.robinhood)
      && !S.supported(YourAccountOp.baseSepolia), "swaps are not on exactly the three live networks")
check(S.exchange(ofRouter: "0x2626664C2603336E57B271C5C0B26F421741E481") == "Uniswap"
      && S.exchange(ofRouter: "0x698cb2b6dd822994581fea6ea4fc755d1363a92f") == "Aerodrome"
      && S.exchange(ofRouter: "0x000000000000000000000000000000000000dead") == nil, "a router is not named by its exchange")

// ── The calls, byte for byte against simulated vectors ───────────────────
for v in fixture["vectors"] as! [[String: Any]] {
    let name = v["name"] as! String
    let venue = base.venues[v["venue"] as! Int]
    let hops = (v["hops"] as! [[Any]]).map { S.Hop(from: $0[0] as! String, to: $0[2] as! String, step: $0[1] as! Int) }
    let want = (v["calls"] as! [[String: String]]).map { S.Call(to: $0["to"]!, value: $0["value"]!, data: SafeABI.hexBytes($0["data"]!)!) }
    let got = S.calls(S.Route(venue: venue, hops: hops), in: base, sellsETH: v["sellsETH"] as! Bool, buysETH: v["buysETH"] as! Bool,
                      amount: v["amount"] as! String, minimum: v["minimum"] as! String, account: account, deadline: deadline)
    check(got == want, "\(name): the calls are not the simulated bytes")
    // And the check passes exactly these.
    let sold = (v["sellsETH"] as! Bool) ? YourAccountOp.eth : YourAccountOp.Token(symbol: "T", decimals: 18, contract: hops[0].from)
    let quote = S.Quote(sellAmount: v["amount"] as! String, buyAmount: "2", minimumBuy: "1", route: S.Route(venue: venue, hops: hops), calls: want)
    check(S.checked(quote, sell: sold, amount: v["amount"] as! String, chainId: 8453) != nil, "\(name): the check refuses a simulated swap")
    check(S.checked(quote, sell: sold, amount: v["amount"] as! String, chainId: 1) == nil, "\(name): Base's routers pass the check on Ethereum")
}

// ── The check refuses every way of tampering ─────────────────────────────
let usdc = YourAccountOp.Token(symbol: "USDC", decimals: 6, contract: "0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913")
let aero = "0x940181a94a35a4569e4529a3cdfb74e38fd98631"
let tokenRoute = S.Route(venue: base.venues[0], hops: [S.Hop(from: usdc.contract!.lowercased(), to: aero, step: 3000)])
let tokenCalls = S.calls(tokenRoute, in: base, sellsETH: false, buysETH: false, amount: "5000000", minimum: "100", account: account, deadline: deadline)!
func q(_ calls: [S.Call], amount: String = "5000000") -> S.Quote {
    S.Quote(sellAmount: amount, buyAmount: "200", minimumBuy: "100", route: tokenRoute, calls: calls)
}
let ok = S.checked(q(tokenCalls), sell: usdc, amount: "5000000", chainId: 8453)
check(ok?.approvals.count == 1 && ok?.approvals[0].spender == base.venues[0].router && ok?.approvals[0].amount == "5000000" && ok?.calls.count == 1,
      "selling a token is not one exact approval to the router that swaps it, then one call")
var wide = tokenCalls; wide[0] = S.Call(to: wide[0].to, value: "0", data: S.approveSelector + YourAccount.w(base.venues[0].router) + SafeABI.word(uint256: "5000001")!)
check(S.checked(q(wide), sell: usdc, amount: "5000000", chainId: 8453) == nil, "an approval for more than is sold passes")
var elsewhere = tokenCalls; elsewhere[0] = S.Call(to: elsewhere[0].to, value: "0", data: S.approveSelector + YourAccount.w(base.venues[1].router) + SafeABI.word(uint256: "5000000")!)
check(S.checked(q(elsewhere), sell: usdc, amount: "5000000", chainId: 8453) == nil, "an approval to a router that does not swap it passes")
var stranger = tokenCalls; stranger[1] = S.Call(to: "0x000000000000000000000000000000000000dead", value: "0", data: stranger[1].data)
check(S.checked(q(stranger), sell: usdc, amount: "5000000", chainId: 8453) == nil, "a call to an unpinned contract passes")
var valued = tokenCalls; valued[1] = S.Call(to: valued[1].to, value: "1", data: valued[1].data)
check(S.checked(q(valued), sell: usdc, amount: "5000000", chainId: 8453) == nil, "ETH leaves with a token sale")
check(S.checked(q(tokenCalls + [tokenCalls[1]]), sell: usdc, amount: "5000000", chainId: 8453) == nil, "two swap calls pass")
check(S.checked(q(Array(tokenCalls.suffix(1))), sell: usdc, amount: "5000000", chainId: 8453) == nil, "a token sale with no approval passes")
check(S.checked(q(tokenCalls), sell: usdc, amount: "4999999", chainId: 8453) == nil, "a quote for another amount passes")
let ethRoute = S.Route(venue: base.venues[0], hops: [S.Hop(from: base.weth, to: usdc.contract!.lowercased(), step: 500)])
let ethCalls = S.calls(ethRoute, in: base, sellsETH: true, buysETH: false, amount: "1000", minimum: "1", account: account, deadline: deadline)!
check(ethCalls.count == 1 && ethCalls[0].value == "1000", "selling ETH is not one call carrying exactly the amount sold")
let ethQ = S.Quote(sellAmount: "1000", buyAmount: "2", minimumBuy: "1", route: ethRoute, calls: [S.Call(to: ethCalls[0].to, value: "1001", data: ethCalls[0].data)])
check(S.checked(ethQ, sell: YourAccountOp.eth, amount: "1000", chainId: 8453) == nil, "selling ETH sends more than is sold")
check(S.calls(S.Route(venue: base.venues[0], hops: [S.Hop(from: aero, to: usdc.contract!.lowercased(), step: 500)]), in: base,
              sellsETH: true, buysETH: false, amount: "1", minimum: "1", account: account, deadline: deadline) == nil,
      "ETH sold into a route that does not start at WETH was written")
check(S.calls(tokenRoute, in: base, sellsETH: false, buysETH: true, amount: "1", minimum: "1", account: account, deadline: deadline) == nil,
      "ETH bought from a route that does not end at WETH was written")
let summed = S.approvalCalls([(usdc.contract!.lowercased(), base.venues[0].router, "100000"), (usdc.contract!.lowercased(), base.venues[0].router, "250000")])!
check(summed.count == 1 && summed[0].data == S.approveSelector + YourAccount.w(base.venues[0].router) + SafeABI.word(uint256: "350000")!,
      "two swaps selling one token through one router approve their sum once (an approval replaces, never adds)")

// ── The minimum ──────────────────────────────────────────────────────────
check(S.minimum("1000000", bps: 50) == "995000", "0.5% under 1000000 is not 995000")
check(S.minimum("999", bps: 30) == "996", "0.3% under 999 is not 996, rounded down")
check(S.minimum("123456789012345678901234567890", bps: 50) == "122839505067283950506728395050", "a 30-digit quote loses digits")
check(S.minimum("0", bps: 50) == nil && S.minimum("5", bps: 10_000) == nil, "a zero quote or a 100% limit gives a minimum")
// What Face ID named, against the quote signing gets (0.5% under 1000000).
check(S.said("995000", minimum: "995000", quoted: "1000000") == .stands && S.said("990000", minimum: "995000", quoted: "1000000") == .stands,
      "a quote as good as the one named is not signed as it is")
check(S.said("998000", minimum: "995000", quoted: "1000000") == .holds && S.said("999000", minimum: "995000", quoted: "1000000") == .holds,
      "a figure the pools still pay is not held to")
check(S.said("999001", minimum: "995000", quoted: "1000000") == .moved && S.said("1200000", minimum: "995000", quoted: "1000000") == .moved,
      "a figure the pools no longer pay is signed")

// ── Asking: the rounds, a real answer, the best route ────────────────────
let agg = fixture["aggregate"] as! [String: Any]
let asks = S.firstRound(base5, sell: agg["sell"] as! String, buy: agg["buy"] as! String, amount: agg["amount"] as! String)
check(asks.count == 21, "WETH for USDC on Base does not ask the 21 pools (4 Uniswap, 3 × 5 Slipstream, 2 v2): \(asks.count)")
let request = S.aggregate3(asks.compactMap(\.call))
check(SafeABI.hex(request) == agg["request"] as! String, "the aggregate3 request is not the bytes Base answered")
let answers = S.aggregate3Results(SafeABI.hexBytes(agg["answer"] as! String)!)
check(answers?.count == asks.count, "the aggregate3 answer does not read as one answer per question")
let outs = zip(asks, answers ?? []).map { S.amountOut($0.venue.kind, ok: $1.ok, data: $1.data) }
let wantOuts = (agg["outs"] as! [Any]).map { $0 as? String }
check(outs == wantOuts, "the amounts read off Base's answer are not the independent decoder's: \(outs)")
check(S.aggregate3Results(Array(SafeABI.hexBytes(agg["answer"] as! String)!.dropLast(1))) == nil, "a cut answer reads as whole")
let priced = S.priced(asks, answers: outs, buy: agg["buy"] as! String)
let top = wantOuts.compactMap { $0 }.max { YourAccountOp.atMost($0, $1) && $0 != $1 }
check(S.best(priced, in: base)?.out == top, "the best route is not the most paid")
check(S.secondRound(asks, answers: outs, buy: agg["buy"] as! String).isEmpty, "a swap between the two hubs asked a second round")

// Hubs and two pools: USDC → AERO goes through WETH on every venue.
let first = S.firstRound(base5, sell: usdc.contract!, buy: aero, amount: "1000")
check(first.count == 42, "USDC for AERO does not ask every pool straight across and into WETH (21 × 2): \(first.count)")
check(first.allSatisfy { $0.hop.from == usdc.contract!.lowercased() }, "a token is not lowercased before it is compared")
var fake = first.map { _ -> String? in nil }
for (i, a) in first.enumerated() where a.hop.to == base.weth { fake[i] = a.venue.kind == .uniswap ? "70" : "60" }
for (i, a) in first.enumerated() where a.hop.to == aero && a.venue.kind == .aerodromeV2 { fake[i] = "150" }
fake[first.firstIndex { $0.venue.kind == .uniswap && $0.hop.to == base.weth && $0.hop.step == 500 }!] = "80"
let second = S.secondRound(first, answers: fake, buy: aero)
check(second.count == 21 && second.allSatisfy { $0.hops.count == 2 && $0.hop.from == base.weth && $0.hop.to == aero },
      "the second round is not every pool on from WETH, on every venue that reached it")
let uniLeg = second.first { $0.venue.kind == .uniswap }!
check(uniLeg.amount == "80" && uniLeg.hops[0].step == 500, "the second round does not go on from the best pool into the hub, for what it paid")
var secondOuts = second.map { _ -> String? in "100" }
secondOuts[second.firstIndex { $0.venue.kind == .slipstream }!] = "151"
let routes = S.priced(first, answers: fake, buy: aero) + S.priced(second, answers: secondOuts, buy: aero)
check(S.best(routes, in: base)?.route.hops.count == 2 && S.best(routes, in: base)?.out == "151", "two pools paying more did not win")
secondOuts = second.map { _ in "150" }
let tied = S.priced(first, answers: fake, buy: aero) + S.priced(second, answers: secondOuts, buy: aero)
check(S.best(tied, in: base)?.route.hops.count == 1, "a tie went to two pools over one")
let tieOne = [S.Priced(route: S.Route(venue: base.venues[4], hops: [S.Hop(from: "a", to: "b", step: 0)]), out: "9"),
              S.Priced(route: S.Route(venue: base.venues[0], hops: [S.Hop(from: "a", to: "b", step: 500)]), out: "9")]
check(S.best(tieOne, in: base)?.route.venue.kind == .uniswap, "a tie did not go to the book's order")
check(S.best([S.Priced(route: tieOne[0].route, out: "10"), S.Priced(route: tieOne[1].route, out: "9")], in: base)?.out == "10",
      "a longer number lost to a shorter one")

// ── Sushi on Robinhood, byte for byte against simulated vectors ──────────
let sushiFixture = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: dir + "/sushi-robinhood.json"))) as! [String: Any]
let sushi = S.robinhood.venues[1]
for v in sushiFixture["vectors"] as! [[String: Any]] {
    let name = v["name"] as! String
    let hops = (v["hops"] as! [[Any]]).map { S.Hop(from: $0[0] as! String, to: $0[2] as! String, step: $0[1] as! Int) }
    let want = (v["calls"] as! [[String: String]]).map { S.Call(to: $0["to"]!, value: $0["value"]!, data: SafeABI.hexBytes($0["data"]!)!) }
    var route = S.Route(venue: sushi, hops: hops)
    let sellsETH = v["sellsETH"] as! Bool, buysETH = v["buysETH"] as! Bool, amount = v["amount"] as! String
    let minimum = sushiFixture["minimum"] as! String, acct = sushiFixture["account"] as! String
    check(S.calls(route, in: S.robinhood, sellsETH: sellsETH, buysETH: buysETH, amount: amount, minimum: minimum,
                  account: acct, deadline: deadline) == nil, "\(name): a Sushi route without its pools was written")
    route.pools = v["pools"] as! [String]
    let got = S.calls(route, in: S.robinhood, sellsETH: sellsETH, buysETH: buysETH, amount: amount, minimum: minimum,
                      account: acct, deadline: deadline)
    check(got == want, "\(name): Sushi's calls are not the simulated bytes")
    if let got {
        let quote = S.Quote(sellAmount: amount, buyAmount: minimum, minimumBuy: minimum, route: route, calls: got)
        let sell = YourAccountOp.Token(symbol: "X", decimals: 18, contract: sellsETH ? nil : hops[0].from)
        check(S.checked(quote, sell: sell, amount: amount, chainId: 4663) != nil, "\(name): Sushi's calls do not pass the check")
    }
}
check(S.words(S.Route(venue: sushi, hops: [S.Hop(from: "a", to: "b", step: 10000)])) == "On Sushi · 1% pool fee",
      "a Sushi pool is not said with its tier")
let sushiHop = S.Hop(from: S.robinhood.weth, to: "0x5fc5360d0400a0fd4f2af552add042d716f1d168", step: 500)
check(S.poolCall(sushi, sushiHop)?.to == sushi.factory && S.feeCall(sushi, sushiHop, pool: sushi.factory) == nil,
      "Sushi's pools are not found on its factory, or its fee is read off the pool rather than the tier")

// ── Uniswap v4 on Ethereum, byte for byte against simulated vectors ──
let v4Fixture = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: dir + "/uniswap-v4-ethereum.json"))) as! [String: Any]
let eth = S.ethereum
let v4 = eth.venues[1]
let v4Account = v4Fixture["account"] as! String, v4Deadline = v4Fixture["deadline"] as! Int
let aztec = "0xa27ec0006e59f245217ff08cd52a7e8b169e62d2"
check(v4.kind == .uniswapV4 && v4.quoter == "0x52f0e24d1c21c8a0cb1e5a5dd6198556bd9e1203"
      && v4.factory == "0x000000000004444c5dc75cb358380d2e3de08a90" && v4.wethIsETH == eth.weth && v4.steps == Array(v4.pools.indices),
      "Ethereum's v4 venue is not V4Quoter and the PoolManager, its steps its pinned keys, its WETH held as ETH")
check(Array(v4.pools.prefix(4)) == S.v4Standard && S.v4Standard.map(\.fee) == S.uniswapFees && S.v4Standard.map(\.tickSpacing) == [1, 10, 60, 200]
      && S.v4Standard.allSatisfy { $0.hooks == S.native }
      && v4.pools[4] == S.V4Pool(fee: 500, tickSpacing: 10, hooks: "0xd53006d1e3110fd319a79aeec4c527a0d265e080",
                                 pair: [S.native, "0xa27ec0006e59f245217ff08cd52a7e8b169e62d2"]),
      "Ethereum's v4 keys are not the four standard pools and AZTEC/ETH's hooked one read off the PoolManager")
check(S.exchange(ofRouter: v4.router) == "Uniswap" && eth.venues.first?.kind == .uniswap, "the Universal Router is not named Uniswap, or v4 leads v3 in the book's order")
let v4Ask = v4Fixture["ask"] as! [String: Any]
let askCall = S.Ask(venue: v4, hops: [S.Hop(from: v4Ask["sell"] as! String, to: v4Ask["buy"] as! String, step: v4Ask["step"] as! Int)],
                    amount: v4Ask["amount"] as! String).call
check(askCall?.to == v4.quoter && askCall.map { SafeABI.hex($0.data) } == v4Ask["request"] as! String,
      "v4's quote question is not the bytes Ethereum answered (its key sorted, ETH as the zero address)")
var v4Quotes: [S.Quote] = []
for v in v4Fixture["vectors"] as! [[String: Any]] {
    let name = v["name"] as! String
    let hops = (v["hops"] as! [[Any]]).map { S.Hop(from: $0[0] as! String, to: $0[2] as! String, step: $0[1] as! Int) }
    let want = (v["calls"] as! [[String: String]]).map { S.Call(to: $0["to"]!, value: $0["value"]!, data: SafeABI.hexBytes($0["data"]!)!) }
    let route = S.Route(venue: v4, hops: hops)
    let sellsETH = v["sellsETH"] as! Bool, buysETH = v["buysETH"] as! Bool, amount = v["amount"] as! String
    let got = S.calls(route, in: eth, sellsETH: sellsETH, buysETH: buysETH, amount: amount, minimum: v["minimum"] as! String,
                      account: v4Account, deadline: v4Deadline)
    check(got == want, "\(name): v4's calls are not the simulated bytes")
    let sold = sellsETH ? YourAccountOp.eth : YourAccountOp.Token(symbol: "X", decimals: 18, contract: hops[0].from)
    let quote = S.Quote(sellAmount: amount, buyAmount: v["quoted"] as! String, minimumBuy: v["minimum"] as! String, route: route, calls: want)
    let passed = S.checked(quote, sell: sold, amount: amount, chainId: 1)
    check(passed != nil && passed?.approvals.isEmpty == true && passed?.calls == want, "\(name): v4's calls do not pass the check whole, in order, with no approval")
    check(S.checked(quote, sell: sold, amount: amount, chainId: 8453) == nil, "\(name): Ethereum's Universal Router passes the check on Base")
    v4Quotes.append(quote)
}
// The hand-over: exactly what is sold, to the router that swaps it, before it.
let usdcEth = YourAccountOp.Token(symbol: "USDC", decimals: 6, contract: "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48")
let handQ = v4Quotes[0], hand = handQ.calls[0], v4Swap = handQ.calls[1]
func v4Refused(_ calls: [S.Call], _ why: String, sell: YourAccountOp.Token = usdcEth) {
    let q = S.Quote(sellAmount: handQ.sellAmount, buyAmount: handQ.buyAmount, minimumBuy: handQ.minimumBuy, route: handQ.route, calls: calls)
    check(S.checked(q, sell: sell, amount: handQ.sellAmount, chainId: 1) == nil, why)
}
let units = SafeABI.word(uint256: handQ.sellAmount)!
v4Refused([S.Call(to: hand.to, value: "0", data: S.transferSelector + YourAccount.w(v4.router) + SafeABI.word(uint256: "500000001")!), v4Swap],
          "a hand-over of more than is sold passes")
v4Refused([S.Call(to: hand.to, value: "0", data: S.transferSelector + YourAccount.w(eth.venues[0].router) + units), v4Swap],
          "a hand-over to a router that does not swap it passes")
v4Refused([S.Call(to: hand.to, value: "0", data: S.transferSelector + YourAccount.w("0x000000000000000000000000000000000000dead") + units), v4Swap],
          "a hand-over to anyone passes")
v4Refused([S.Call(to: aztec, value: "0", data: hand.data), v4Swap], "a hand-over of another token passes")
v4Refused([v4Swap, hand], "a hand-over after the swap passes")
v4Refused([v4Swap], "a v4 swap of a token with nothing handed over passes")
v4Refused([hand, hand, v4Swap], "two hand-overs pass")
v4Refused([S.Call(to: hand.to, value: "0", data: S.approveSelector + YourAccount.w(v4.router) + units), hand, v4Swap],
          "a hand-over and an approval both pass")
v4Refused([S.Call(to: hand.to, value: "1", data: hand.data), v4Swap], "a hand-over sending ETH passes")
let v3TokenRoute = S.Route(venue: eth.venues[0], hops: [S.Hop(from: usdcEth.contract!, to: aztec, step: 10000)])
let v3Calls = S.calls(v3TokenRoute, in: eth, sellsETH: false, buysETH: false, amount: "500000000", minimum: "1", account: v4Account, deadline: v4Deadline)!
check(v3Calls[0].data.starts(with: S.approveSelector)
      && S.checked(S.Quote(sellAmount: "500000000", buyAmount: "2", minimumBuy: "1", route: v3TokenRoute,
                           calls: [S.Call(to: hand.to, value: "0", data: S.transferSelector + YourAccount.w(eth.venues[0].router) + units), v3Calls[1]]),
                   sell: usdcEth, amount: "500000000", chainId: 1) == nil,
      "v3 is handed its token instead of approved, or a hand-over to v3's router passes")
// WETH itself never goes into, or comes out of, a pool that holds ETH.
let wethIn = S.Route(venue: v4, hops: [S.Hop(from: eth.weth, to: aztec, step: 4)])
let wethOut = S.Route(venue: v4, hops: [S.Hop(from: aztec, to: eth.weth, step: 4)])
check(!S.writable(wethIn, sellsETH: false, buysETH: false) && S.writable(wethIn, sellsETH: true, buysETH: false)
      && !S.writable(wethOut, sellsETH: false, buysETH: false) && S.writable(wethOut, sellsETH: false, buysETH: true)
      && S.writable(S.Route(venue: eth.venues[0], hops: wethIn.hops), sellsETH: false, buysETH: false),
      "WETH itself is written into a v4 pool that holds ETH, or a v3 WETH route is passed over")
check(S.calls(wethIn, in: eth, sellsETH: false, buysETH: false, amount: "1000", minimum: "1", account: v4Account, deadline: v4Deadline) == nil
      && S.calls(wethOut, in: eth, sellsETH: false, buysETH: false, amount: "1000", minimum: "1", account: v4Account, deadline: v4Deadline) == nil,
      "a v4 swap of WETH itself was written")
// v4's amounts are uint128.
let max128 = "340282366920938463463374607431768211455", over128 = "340282366920938463463374607431768211456"
check(S.fits128(max128) && S.fits128("0" + max128) && !S.fits128(over128) && !S.fits128("") && !S.fits128("1x") && S.fits128("0"),
      "a uint128 is not told from a wider number")
let ethFirst = S.firstRound(eth, sell: usdcEth.contract!, buy: aztec, amount: "500000000")
check(ethFirst.count == 17 && ethFirst.filter { $0.venue.kind == .uniswapV4 }.count == 9,
      "USDC for AZTEC on Ethereum does not ask v3's 4 pools both ways, v4's standard 4 both ways and ETH/USDC's hooked pool into ETH: \(ethFirst.count)")
check(S.firstRound(eth, sell: usdcEth.contract!, buy: aztec, amount: over128).allSatisfy { $0.venue.kind != .uniswapV4 },
      "v4 is asked about an amount past uint128")
check(S.calls(wethIn, in: eth, sellsETH: true, buysETH: false, amount: over128, minimum: "1", account: v4Account, deadline: v4Deadline) == nil,
      "a v4 swap past uint128 was written")
check(S.words(handQ.route!) == "On Uniswap · 0.05% and 0.05% pool fees" && S.brief(handQ.route!) == "Uniswap · 0.05% + 0.05%",
      "a v4 route's pools are not said with their keys' fees: \(S.words(handQ.route!))")

// ── Uniswap v4 on Base and Robinhood, byte for byte ──────────
for (file, book, other) in [("uniswap-v4-base.json", S.base, 4663), ("uniswap-v4-robinhood.json", S.robinhood, 8453)] {
    let fx = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: dir + "/" + file))) as! [String: Any]
    let venue = book.venues.last!, acct = fx["account"] as! String, dl = fx["deadline"] as! Int
    check(venue.kind == .uniswapV4 && venue.wethIsETH == book.weth && venue.steps == Array(venue.pools.indices)
          && Array(venue.pools.prefix(4)) == S.v4Standard && venue.pools.dropFirst(4).allSatisfy { $0.pair?.count == 2 },
          "\(file): the venue is not v4 last, its WETH held as ETH, the standard keys then measured keys with their pairs")
    let fa = fx["ask"] as! [String: Any]
    let call = S.Ask(venue: venue, hops: [S.Hop(from: fa["sell"] as! String, to: fa["buy"] as! String, step: fa["step"] as! Int)],
                     amount: fa["amount"] as! String).call
    check(call?.to == venue.quoter && call.map { SafeABI.hex($0.data) } == fa["request"] as! String, "\(file): the quote question is not the bytes the network answered")
    for v in fx["vectors"] as! [[String: Any]] {
        let name = v["name"] as! String
        let hops = (v["hops"] as! [[Any]]).map { S.Hop(from: $0[0] as! String, to: $0[2] as! String, step: $0[1] as! Int) }
        let want = (v["calls"] as! [[String: String]]).map { S.Call(to: $0["to"]!, value: $0["value"]!, data: SafeABI.hexBytes($0["data"]!)!) }
        let sellsETH = v["sellsETH"] as! Bool, buysETH = v["buysETH"] as! Bool, amount = v["amount"] as! String
        let route = S.Route(venue: venue, hops: hops)
        check(S.calls(route, in: book, sellsETH: sellsETH, buysETH: buysETH, amount: amount, minimum: v["minimum"] as! String,
                      account: acct, deadline: dl) == want, "\(file) · \(name): the calls are not the simulated bytes")
        check(hops.allSatisfy { venue.asks($0.step, $0.from, $0.to) }, "\(file) · \(name): a pool the vector swaps through is never asked for its pair")
        let sold = sellsETH ? YourAccountOp.eth : YourAccountOp.Token(symbol: "X", decimals: 18, contract: hops[0].from)
        let q = S.Quote(sellAmount: amount, buyAmount: v["quoted"] as! String, minimumBuy: v["minimum"] as! String, route: route, calls: want)
        check(S.checked(q, sell: sold, amount: amount, chainId: book.chainId)?.calls == want, "\(file) · \(name): the calls do not pass the check whole")
        check(S.checked(q, sell: sold, amount: amount, chainId: other) == nil, "\(file) · \(name): another network's check passes them")
    }
}
check(S.robinhood.venues[2].hopSlippage && !S.base.venues[5].hopSlippage && !S.ethereum.venues[1].hopSlippage,
      "the newer encoding is not Robinhood's router's alone")
// A measured key is asked for its own pair, never another's.
let rh4 = S.robinhood.venues[2], usdg = "0x5fc5360d0400a0fd4f2af552add042d716f1d168", pons = "0x39dbed3a2bd333467115de45665cc57f813c4571"
check(rh4.asks(4, usdg, pons) && rh4.asks(4, pons, usdg) && !rh4.asks(4, usdg, S.robinhood.weth) && !rh4.asks(7, usdg, pons)
      && rh4.asks(6, S.robinhood.weth, usdg) && rh4.asks(1, usdg, pons) && !rh4.asks(99, usdg, pons),
      "a measured key is asked for another pair, a standard key not for every pair, or a step past the list")
let rhFirst = S.firstRound(S.robinhood, sell: usdg, buy: pons, amount: "1000000").filter { $0.venue.kind == .uniswapV4 }
// Step 8 is ETH/USDG's third hooked key, pinned 2026-12-01 in SKHY's place.
check(rhFirst.count == 5 + 8 && rhFirst.contains { $0.hop.step == 4 && $0.hop.to == pons } && !rhFirst.contains { $0.hop.step == 7 }
      && rhFirst.filter { $0.hop.to == S.robinhood.weth }.map(\.hop.step) == [0, 1, 2, 3, 5, 6, 8, 16],
      "USDG for PONS on Robinhood does not ask v4's standard keys and PONS's own, and ETH/USDG's hooked keys into ETH: \(rhFirst.map(\.hop.step))")
// And on from the hub: only the keys of the hub's pair with what is bought.
let mow = "0x0b7c6c138dc75622f4200d157b13fb93e6bd94fa"
let rhAsked = S.firstRound(S.robinhood, sell: usdg, buy: mow, amount: "1000000")
let rhAnswers = rhAsked.map { a -> String? in a.venue.kind == .uniswapV4 && a.hop.to == S.robinhood.weth && a.hop.step == 6 ? "500" : nil }
let rhSecond = S.secondRound(rhAsked, answers: rhAnswers, buy: mow)
check(rhSecond.map(\.hop.step) == [0, 1, 2, 3, 7] && rhSecond.allSatisfy { $0.hops.count == 2 && $0.hops[0].step == 6 && $0.amount == "500" },
      "USDG for MOW on Robinhood does not go on from ETH through the standard keys and MOW/ETH's alone: \(rhSecond.map(\.hop.step))")
// A pool fee is said only where the pool charges it.
check(S.V4Pool(fee: 500, tickSpacing: 10).saysFee && S.V4Pool(fee: 500, tickSpacing: 10, hooks: "0xd53006d1e3110fd319a79aeec4c527a0d265e080").saysFee
      && !S.V4Pool(fee: 8388608, tickSpacing: 10).saysFee
      && !S.V4Pool(fee: 500, tickSpacing: 10, hooks: "0x0000000000000000000000000000000000000008").saysFee
      && !S.V4Pool(fee: 500, tickSpacing: 10, hooks: "0x0000000000000000000000000000000000000004").saysFee
      && S.V4Pool(fee: 500, tickSpacing: 10, hooks: "0x0000000000000000000000000000000000000080").saysFee,
      "a dynamic fee, or a hook that may take its own cut, is said as the pool's fee; or a beforeSwap-only hook is not")
check(S.words(S.Route(venue: rh4, hops: [S.Hop(from: S.robinhood.weth, to: usdg, step: 6)])) == "On Uniswap"
      && S.words(S.Route(venue: rh4, hops: [S.Hop(from: usdg, to: pons, step: 4), S.Hop(from: pons, to: usdg, step: 6)])) == "On Uniswap"
      && S.words(S.Route(venue: rh4, hops: [S.Hop(from: usdg, to: "0xce24439f2d9c6a2289f741120fe202248b666666", step: 15)])) == "On Uniswap · under 0.01% pool fee",
      "a dynamic-fee pool's words name a fee, or a measured static fee is not said")

// ── How far a swap moves the price ───────────────────────────
check(S.probe("500000000") == "500000" && S.probe("0500000000") == "500000" && S.probe("123456") == "1234"
      && S.probe("12345") == "1234" && S.probe("1234") == nil && S.probe("0") == nil && S.probe("") == nil,
      "the sliver is not a thousandth, else a hundredth or a tenth, with four digits left: \(S.probe("123456") ?? "nil")")
// The AZTEC swap: $500 of USDC got 32,701 where a sliver's rate gave 34,857 a $500: 6.2%.
let aztecImpact = S.impact(amount: "500000000", out: "32701000000000000000000", probe: "500000", probeOut: "34857000000000000000")
check(aztecImpact.map { abs($0 - 0.06185) < 0.0001 } == true, "the price moved is not one less the rate over the sliver's: \(aztecImpact ?? -1)")
check(S.impact(amount: "100", out: "101", probe: "1", probeOut: "1") == 0 && S.impact(amount: "100", out: "0", probe: "1", probeOut: "1") == nil
      && S.impact(amount: "100", out: "90", probe: "1", probeOut: "0") == nil, "a better rate than the sliver's reads below zero, or a missing answer reads as a figure")
check(S.impactWords(0.064) == "Moves the price 6.4%" && S.impactWords(0.01) == "Moves the price 1.0%" && S.impactWords(0.123) == "Moves the price 12%"
      && S.impactWords(0.0099) == nil && S.impactWords(nil) == nil && S.impactWords(.nan) == nil,
      "the warning is not said from 1%, one place under 10% and whole above: \(S.impactWords(0.064) ?? "nil")")

// ── Each pool's fee, in words ────────────────────────────────────────────
check(S.percent(pips: 100) == "0.01%" && S.percent(pips: 500) == "0.05%" && S.percent(pips: 3000) == "0.3%"
      && S.percent(pips: 10000) == "1%", "a pool fee is not said as its percentage")
// Rounded for reading: two places at most, trailing zeros
// trimmed, under a hundredth of a percent said so; the route keeps the exact fee.
check(S.percent(pips: 773) == "0.08%" && S.percent(pips: 675) == "0.07%" && S.percent(pips: 3050) == "0.31%"
      && S.percent(pips: 2999) == "0.3%" && S.percent(pips: 10049) == "1%",
      "a pool fee is not rounded to two places, zeros trimmed: \(S.percent(pips: 773)), \(S.percent(pips: 675)), \(S.percent(pips: 2999))")
check(S.percent(pips: 80) == "under 0.01%" && S.percent(pips: 99) == "under 0.01%" && S.percent(pips: 0) == "under 0.01%",
      "a fee under 0.01% is not said as under it: \(S.percent(pips: 80)), \(S.percent(pips: 99))")
check(S.words(tokenRoute) == "On Uniswap · 0.3% pool fee", "one Uniswap pool is not said with its tier: \(S.words(tokenRoute))")
var aeroRoute = S.Route(venue: base.venues[1], hops: [S.Hop(from: "a", to: "b", step: 100)])
check(S.words(aeroRoute) == "On Aerodrome", "a Slipstream pool whose fee was not read is not the exchange alone")
aeroRoute.fees = [150]
check(S.words(aeroRoute) == "On Aerodrome · 0.02% pool fee", "a Slipstream pool's own fee is not said, rather than its spacing: \(S.words(aeroRoute))")
aeroRoute.fees = [80]
check(S.words(aeroRoute) == "On Aerodrome · under 0.01% pool fee", "a pool under 0.01% is not said so on the foot: \(S.words(aeroRoute))")
check(aeroRoute.fees == [80], "rounding the words changed the route's fee")
aeroRoute.fees = [150]
let two = S.Route(venue: base.venues[0], hops: [S.Hop(from: "a", to: "b", step: 100), S.Hop(from: "b", to: "c", step: 3000)])
check(S.words(two) == "On Uniswap · 0.01% and 0.3% pool fees", "two pools are not both named: \(S.words(two))")
// Details' row: the exchange and the fees, one line.
check(S.brief(tokenRoute) == "Uniswap · 0.3%" && S.brief(two) == "Uniswap · 0.01% + 0.3%"
      && S.brief(aeroRoute) == "Aerodrome · 0.02%" && S.brief(S.Route(venue: base.venues[1], hops: [S.Hop(from: "a", to: "b", step: 100)])) == "Aerodrome",
      "Details' swap row is not the exchange and its fees alone: \(S.brief(two))")
check(S.credit([tokenRoute, tokenRoute]) == "On Uniswap · 0.3% pool fee" && S.credit([tokenRoute, aeroRoute]) == "On Uniswap and Aerodrome"
      && S.credit([]) == nil, "the foot's credit does not name the exchanges")
check(S.fee(base.venues[4], answer: YourAccount.w(30)) == 3000 && S.fee(base.venues[1], answer: YourAccount.w(80)) == 80,
      "v2's basis points or Slipstream's millionths are misread")
check(S.pool(fromAnswer: YourAccount.w(0)) == nil, "the zero address reads as a pool")

// ── The open token list ──────────────────────────────────────────────────
let list = #"{"tokens":[{"chainId":8453,"address":"0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913","symbol":"USDC","name":"USD Coin","decimals":6,"logoURI":"https://assets.coingecko.com/x.png"},{"chainId":8453,"address":"0x833589fcd6edb6e08f4c7c32d4f71b54bda02913","symbol":"USDC","name":"dup","decimals":6},{"chainId":8453,"address":"0x1234","symbol":"BAD","name":"short","decimals":18},{"chainId":8453,"address":"0x940181a94A35A4569E4529A3CDfB74e38FD98631","symbol":"AERO","name":"Aerodrome","decimals":99},{"chainId":10,"address":"0x940181a94A35A4569E4529A3CDfB74e38FD98631","symbol":"OP","name":"other chain","decimals":18},{"chainId":4663,"address":"0x5fc5360D0400a0Fd4f2af552ADD042D716F1d168","symbol":"USDG","name":"Global Dollar","decimals":6,"logoURI":"ipfs://x"}]}"#
let parsed = OpenTokenList.parse(Data(list.utf8), chains: [8453, 1, 4663])
check(parsed[8453]?.map(\.symbol) == ["USDC"], "the list kept a duplicate, a malformed address or wild decimals: \(parsed[8453]?.map(\.symbol) ?? [])")
check(parsed[8453]?.first?.address == "0x833589fcd6edb6e08f4c7c32d4f71b54bda02913" && parsed[8453]?.first?.logo == "https://assets.coingecko.com/x.png",
      "a listed token's address is not lowercased, or its logo dropped")
check(parsed[10] == nil && parsed[4663]?.first?.logo == nil, "another network's token, or a non-https logo, was kept")
check(OpenTokenList.search(parsed[8453]!, "usd").count == 1 && OpenTokenList.search(parsed[8453]!, "0x833589FCD6EDB6E08F4C7C32D4F71B54BDA02913").count == 1
      && OpenTokenList.search(parsed[8453]!, "aero").isEmpty, "the list's search does not find by symbol, name or address")
// A typed word looks further on Base only.
check(OpenTokenList.wideURL(8453) == "https://tokens.coingecko.com/base/all.json" && OpenTokenList.wideURL(1) == nil
      && OpenTokenList.wideURL(4663) == nil, "the wider list is asked somewhere other than Base, or not on Base")

// ── Round-ups on the exchanges ───────────────────────────────
let ruETH = RoundUps.Target.ethOnBase
let ruBTC = RoundUps.Target(chainId: 8453, address: "0xcbB7C0000aB88B473b1f5aFd9ef808440eed33Bf", symbol: "cbBTC", decimals: 8, network: "Base")
let ruMAG7 = RoundUps.Target(chainId: 4663, address: "0x152f7613f362Abf1C05DB2EF2D6ef220302bf840", symbol: "MAG7", decimals: 18, network: "Robinhood Chain")
check(ruETH.onExchanges(from: 8453) && ruBTC.onExchanges(from: 8453) && !ruMAG7.onExchanges(from: 8453) && !ruETH.onExchanges(from: 1),
      "a round-up on the send's own network is not the exchanges', or one elsewhere is")
check(ruETH.contract == nil && ruBTC.contract == "0xcbb7c0000ab88b473b1f5afd9ef808440eed33bf",
      "a round-up's token is not the account's own spelling (nil for ETH, the contract lowercased)")
let ruBuys = RoundUps.plan(dollarSent: "4300000", saved: "4500000", step: 1)
let ruUnder = RoundUps.plan(dollarSent: "4300000", saved: "3400000", step: 1)
check(RoundUps.savedAfter(ruBuys, bought: true) == "0" && RoundUps.savedAfter(ruBuys, bought: false) == "5200000",
      "a send that did not buy emptied the count, or one that did kept it")
check(RoundUps.savedAfter(ruUnder, bought: true) == "4100000" && RoundUps.savedAfter(ruUnder, bought: false) == "4100000",
      "a send under $5 does not count its change either way")
let ruAt = Date(timeIntervalSince1970: 1_800_000_000)
let ruMe = "0xaaaa000000000000000000000000000000000001"
let ruUSDC = "0x833589fcd6edb6e08f4c7c32d4f71b54bda02913"
let ruNote = RoundUps.SwapBuy(account: ruMe, network: "base-mainnet", dollar: ruUSDC, units: "5200000", target: ruETH, at: ruAt)
typealias RL = RoundUps.Leg
func ruLegs(_ late: TimeInterval = 90) -> [RL] {
    [RL(id: "friend", received: false, contract: ruUSDC, value: 4.3, at: ruAt.addingTimeInterval(late)),
     RL(id: "pool", received: false, contract: ruUSDC, value: 5.2, at: ruAt.addingTimeInterval(late)),
     RL(id: "dust", received: true, contract: nil, value: 0.00001, at: ruAt.addingTimeInterval(late)),
     RL(id: "eth", received: true, contract: nil, value: 0.0022, at: ruAt.addingTimeInterval(late)),
     RL(id: "usdc-in", received: true, contract: ruUSDC, value: 9, at: ruAt.addingTimeInterval(late))]
}
let ruHit = RoundUps.swapBuy(ruLegs(), wallet: ruMe.uppercased().replacingOccurrences(of: "0X", with: "0x"), network: "base-mainnet", buys: [ruNote])
check(ruHit?.sent == "pool" && ruHit?.filled == "eth" && ruHit?.buy == ruNote,
      "the buy's dollar leg and the token it bought are not found in its transaction: \(String(describing: ruHit))")
check(RoundUps.swapBuy(ruLegs().filter { $0.id != "eth" && $0.id != "dust" }, wallet: ruMe, network: "base-mainnet", buys: [ruNote])?.filled == nil
      && RoundUps.swapBuy(ruLegs().filter { $0.id != "eth" && $0.id != "dust" }, wallet: ruMe, network: "base-mainnet", buys: [ruNote])?.sent == "pool",
      "a buy whose fill has not landed yet is not still known by its dollar leg")
check(RoundUps.swapBuy(ruLegs(), wallet: "0xbbbb000000000000000000000000000000000002", network: "base-mainnet", buys: [ruNote]) == nil,
      "another wallet's send reads as this account's buy")
check(RoundUps.swapBuy(ruLegs(), wallet: ruMe, network: "eth-mainnet", buys: [ruNote]) == nil, "a send on another network reads as the buy")
check(RoundUps.swapBuy(ruLegs().filter { $0.id != "pool" }, wallet: ruMe, network: "base-mainnet", buys: [ruNote]) == nil,
      "a send of another amount reads as the buy")
check(RoundUps.swapBuy(ruLegs(25 * 3600), wallet: ruMe, network: "base-mainnet", buys: [ruNote]) == nil
      && RoundUps.swapBuy(ruLegs(-11 * 60), wallet: ruMe, network: "base-mainnet", buys: [ruNote]) == nil,
      "a send long after the note, or well before it, reads as the buy")
check(RoundUps.swapBuy(ruLegs(23 * 3600), wallet: ruMe, network: "base-mainnet", buys: [ruNote])?.sent == "pool"
      && RoundUps.swapBuy(ruLegs(-5 * 60), wallet: ruMe, network: "base-mainnet", buys: [ruNote])?.sent == "pool",
      "a buy landing inside its window is not known")
check(RoundUps.swapBuy(ruLegs(), wallet: ruMe, network: "base-mainnet", buys: []) == nil, "with nothing noted, a send reads as a buy")
let ruBTCNote = RoundUps.SwapBuy(account: ruMe, network: "base-mainnet", dollar: ruUSDC, units: "5200000", target: ruBTC, at: ruAt)
check(RoundUps.swapBuy(ruLegs(), wallet: ruMe, network: "base-mainnet", buys: [ruBTCNote])?.filled == nil,
      "ETH that arrived is taken as the cbBTC the buy was for")

// ── Round-ups into your private balance ───────────────────────
// Only where a pool is: a send elsewhere sets nothing aside for it; the
// change moves together at the threshold, never per send.
var ruPriv = RoundUps.Setting(on: true)
ruPriv.toPrivate = true
let ruPools: Set<Int> = [11155111]
check(RoundUps.privateChains == [1], "a shipped build counts private round-ups somewhere other than Ethereum")
check(RoundUps.privatePools == [1], "with the kill switch on and an account, private money is not available on Ethereum")
// The review of 2026-10-26, finding 7: private money is available on Ethereum
// only with the kill switch on AND an account to own the note; Sepolia's test
// money is not gated on either.
check(RoundUps.pools([1], mainnetOn: false, owner: true).isEmpty && RoundUps.pools([1], mainnetOn: true, owner: false).isEmpty
      && RoundUps.pools([1], mainnetOn: true, owner: true) == [1] && RoundUps.pools([11155111], mainnetOn: false, owner: false) == [11155111],
      "private money's availability ignores the kill switch or the owner")
// On Ethereum the change is dollars, moved as USDC into ppUSDC once it reaches
// $5 and the pool's smallest deposit, read live; unread, it keeps counting.
check(RoundUps.privateMoveAt(on: 1, poolMinimum: "10046461") == "10046461", "Ethereum's round-ups move under ppUSDC's minimum")
check(RoundUps.privateMoveAt(on: 1, poolMinimum: "1000000") == "5000000", "Ethereum's round-ups move under $5")
check(RoundUps.privateMoveAt(on: 1, poolMinimum: nil) == nil, "round-ups move before the pool's minimum is read")
check(RoundUps.privateMoveAt(on: 11155111, poolMinimum: nil) == RoundUps.privateMoveAt, "a test network's threshold is not its coin's")
let ruEth = RoundUps.privatePlan(dollarSent: "4300000", saved: "9900000", step: 1, threshold: "10046461")
check(ruEth.change == "700000" && ruEth.buy == "10600000" && ruEth.savedAfter == "0", "a $4.30 send that reaches the minimum does not move the whole count")
let ruEthWait = RoundUps.privatePlan(dollarSent: "4300000", saved: "2000000", step: 1, threshold: "10046461")
check(ruEthWait.buy == nil && ruEthWait.savedAfter == "2700000", "the change moves before the minimum (one deposit a send)")
check(RoundUps.privatePlan(dollarSent: "4300000", saved: "99000000", step: 1, threshold: nil).buy == nil, "it moves with no minimum read")
check(RoundUps.movesPrivately(ruPriv, chains: ruPools) && !RoundUps.movesPrivately(ruPriv, chains: [])
      && !RoundUps.movesPrivately(RoundUps.Setting(on: true), chains: ruPools), "moving privately is the pick, where a pool is")
// Counted on every network: a Base send counts on Ethereum's count.
check(RoundUps.applies(ruPriv, on: 11155111, chains: ruPools) && RoundUps.applies(ruPriv, on: 8453, chains: ruPools),
      "moving privately, a send on a network with no pool no longer counts")
check(RoundUps.privateCount(for: 8453, chains: [1]) == 1 && RoundUps.privateCount(for: 4663, chains: [1]) == 1
      && RoundUps.privateCount(for: 11155111, chains: [11155111]) == 11155111,
      "a send off Ethereum counts somewhere other than Ethereum's count")
check(RoundUps.applies(RoundUps.Setting(on: true), on: 8453, chains: ruPools) && !RoundUps.applies(RoundUps.Setting(), on: 8453, chains: ruPools),
      "buying a token, round-ups run as they did")
check(RoundUps.privateRoute(on: 11155111, pools: ruPools, chains: ruPools) == .deposit, "a Face ID send does not carry the deposit")
check(RoundUps.privateRoute(on: 8453, pools: ruPools, chains: ruPools) == .notHere, "a deposit is routed to a network with no pool")
// Finding 7: a private target kept while private money is not available (the
// kill switch off, no account) counts on Ethereum and WAITS — never a public
// buy — and off Ethereum sets nothing aside.
check(RoundUps.applies(ruPriv, on: 1, chains: [1]) && RoundUps.privateRoute(on: 1, pools: [], chains: [1]) == .waits,
      "a private target with private money unavailable stops counting, or moves")
check(RoundUps.privateRoute(on: 8453, pools: [], chains: [1]) == .notHere,
      "a Base send carries a private deposit, though only Ethereum has the pool")
// With no account on the phone (or the kill switch off) private money is not
// available: the kept target still reads as private, never as its token.
YourAccountKey.stubbed = nil
check(RoundUps.privatePools.isEmpty && ruPriv.movesPrivately && RoundUps.applies(ruPriv, on: 1)
      && RoundUps.privateRoute(on: 1) == .waits, "a kept private target reads as buying its token once private money is unavailable")
YourAccountKey.stubbed = "0x4a1a2b3c4d5e6f708192a3b4c5d6e7f809102030"
// Finding 5: a ride that does not check out is dropped, never the send.
check(RoundUps.rideVerdict(written: true, checked: .lands).rides, "a ride whose operation lands does not ride")
check(!RoundUps.rideVerdict(written: true, checked: .fails).rides && !RoundUps.rideVerdict(written: true, checked: .notChecked).rides
      && !RoundUps.rideVerdict(written: false, checked: .lands).rides, "a ride the node refuses, would not check, or could not be written rides")
// Finding 3: a batch on its way is reserved; failed, what was counted before
// it goes back on whatever was counted since (never overwriting it).
let ruDue = RoundUps.privatePlan(dollarSent: "4300000", saved: "9900000", step: 1, threshold: "10046461")
check(RoundUps.reserve(ruDue) == "9900000", "a batch on its way reserves something other than what was counted before it")
check(RoundUps.reserve(RoundUps.privatePlan(dollarSent: "4300000", saved: "2000000", step: 1, threshold: "10046461")) == nil,
      "a send that moves nothing reserves something")
check(RoundUps.released("9900000", onto: "1200000") == "11100000", "a released reserve overwrites what was counted since")
check(RoundUps.privateMove(saved: "120000000000000", at: "100000000000000") == "120000000000000", "the counted change does not move whole at the threshold")
check(RoundUps.privateMove(saved: "90000000000000", at: "100000000000000") == nil, "the change moves before the threshold (one deposit a send)")
check(RoundUps.privateMove(saved: "0", at: "0") == nil && RoundUps.privateMove(saved: "x", at: "1") == nil, "nothing moves nothing")
let ruKept = try! JSONDecoder().decode(RoundUps.Setting.self, from: JSONEncoder().encode(RoundUps.Setting(on: true, step: 5)))
check(ruKept.toPrivate == nil && !RoundUps.movesPrivately(ruKept, chains: ruPools), "a setting kept before moving privately decodes as private")

// ── Swaps and Buy round up too ────────────────────────────────
// A swap rounds up the dollar value of what it sells; it carries the buy only
// when it sells the dollar (the buy spends the dollar); a Buy only counts.
check(RoundUps.carriesBuy(.send) && RoundUps.carriesBuy(.swap(sellsDollar: true)), "a send or a dollar swap does not carry the buy")
check(!RoundUps.carriesBuy(.swap(sellsDollar: false)), "a swap of ETH carries a buy that spends a dollar it may not hold")
check(!RoundUps.carriesBuy(.buy), "a Bitrefill purchase carries a call of ours")
check(!RoundUps.carriesBuy(.otherSend), "a send of ETH carries a buy that spends a dollar it may not hold")
check(RoundUps.soldUnits(usd: 3.40, wrap: false) == "3400000" && RoundUps.soldUnits(usd: 12.3456789, wrap: false) == "12350000"
      && RoundUps.soldUnits(usd: 9.999999, wrap: false) == "10000000",
      "what a swap sells is not its dollars in the dollar's units")
check(RoundUps.soldUnits(usd: 3.40, wrap: true) == nil, "WETH to ETH rounds up")
check(RoundUps.soldUnits(usd: nil, wrap: false) == nil && RoundUps.soldUnits(usd: 0, wrap: false) == nil
      && RoundUps.soldUnits(usd: .nan, wrap: false) == nil, "a token with no price rounds up")
let ruSwap = RoundUps.plan(dollarSent: RoundUps.soldUnits(usd: 41.38, wrap: false)!, saved: "0", step: 1)
check(ruSwap.change == "620000" && ruSwap.buy == nil && ruSwap.savedAfter == "620000", "a $41.38 swap does not set aside $0.62")

// ── ETH pays when the dollar is short ─────────────────────────
// What a save lacks counts the send's own dollar; ETH is sold for it at a
// fiftieth more, rounded up to the wei.
check(RoundUps.dollarShort(spends: "10400000", leaving: "3400000", held: "20000000") == nil, "a save with the dollar there swaps ETH")
check(RoundUps.dollarShort(spends: "10400000", leaving: "3400000", held: "13800000") == nil, "a save with exactly enough swaps ETH")
check(RoundUps.dollarShort(spends: "10400000", leaving: "3400000", held: "5000000") == "8800000", "a save short of the dollar lacks the wrong amount")
check(RoundUps.dollarShort(spends: "10400000", leaving: "0", held: "0") == "10400000", "a save with no dollar lacks the wrong amount")
check(RoundUps.ethFor(short: "10000000", ethPrice: 4000) == "2550000000000000", "$10 at $4,000 does not sell 0.00255 ETH")
check(RoundUps.ethFor(short: "1", ethPrice: 3000) == "340000000", "a millionth of a dollar is not rounded up to the wei")
check(RoundUps.ethFor(short: "10000000", ethPrice: 0) == nil && RoundUps.ethFor(short: "10000000", ethPrice: .nan) == nil
      && RoundUps.ethFor(short: "0", ethPrice: 4000) == nil, "ETH is sold with no price, or for nothing")
// The swap takes at most half the ETH left after the operation's own: the
// fee check never counts the ride.
check(RoundUps.ethCovers(swap: "2550000000000000", leaving: "0", held: "5100000000000000"), "ETH twice the swap does not cover it")
check(!RoundUps.ethCovers(swap: "2550000000000000", leaving: "0", held: "5099999999999999"), "the swap takes more than half the ETH")
check(!RoundUps.ethCovers(swap: "2550000000000000", leaving: "1000000000000000", held: "5100000000000000"), "the ETH the send sends is not counted")

// ── WETH and ETH, one for one ─────────────────────────────────
// Every vector written by the independent encoder and simulated from the
// account made a real SafeL2 proxy: deposit() wraps; the WETH's transfer to
// SwapRouter02 and its unwrapWETH9 unwrap, paying exactly the amount — and
// a direct withdraw from the same cold Safe reverts, which is why.
let wrapFixture = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: dir + "/wrap.json"))) as! [String: Any]
let wrapAccount = wrapFixture["account"] as! String
func wcalls(_ list: Any?) -> [S.Call] {
    (list as! [[String: Any]]).map { S.Call(to: $0["to"] as! String, value: $0["value"] as! String, data: SafeABI.hexBytes($0["data"] as! String)!) }
}
for v in wrapFixture["vectors"] as! [[String: Any]] {
    let chain = v["chainId"] as! Int, amount = v["amount"] as! String
    let weth = YourAccountOp.Token(symbol: "WETH", decimals: 18, contract: S.book(chain)!.weth)
    check((v["statuses"] as! [String]).allSatisfy { $0 == "0x1" } && v["ethGained"] as? String == amount
          && v["wethGained"] as? String == amount && v["directWithdrawStatus"] as? String == "0x0",
          "the wrap vectors on \(chain) were not simulated as the fixture says")
    let unwrap = wcalls(v["unwrap"]), wrapped = wcalls(v["wrap"])
    check(S.wrap(sell: weth, buy: YourAccountOp.eth, chainId: chain) == .unwrap && S.wrap(sell: YourAccountOp.eth, buy: weth, chainId: chain) == .wrap,
          "WETH and ETH on \(chain) are not a wrap and an unwrap")
    check(S.wrapCalls(.unwrap, amount: amount, account: wrapAccount, chainId: chain) == unwrap,
          "the unwrap on \(chain) is not the independent encoder's bytes")
    check(S.wrapCalls(.wrap, amount: amount, account: wrapAccount, chainId: chain) == wrapped,
          "the wrap on \(chain) is not the independent encoder's bytes")
    let uq = S.wrapQuote(.unwrap, amount: amount, account: wrapAccount, chainId: chain)!
    check(uq.buyAmount == amount && uq.minimumBuy == amount && uq.route == nil && uq.wrap == .unwrap,
          "an unwrap is not exactly what is sold, one for one")
    check(S.checkedWrap(uq, sell: weth, buy: YourAccountOp.eth, amount: amount, account: wrapAccount, chainId: chain) == unwrap,
          "the check refuses the simulated unwrap on \(chain)")
    let wq = S.wrapQuote(.wrap, amount: amount, account: wrapAccount, chainId: chain)!
    check(S.checkedWrap(wq, sell: YourAccountOp.eth, buy: weth, amount: amount, account: wrapAccount, chainId: chain) == wrapped,
          "the check refuses the simulated wrap on \(chain)")
    // Tampered, each refused.
    func refused(_ q: S.Quote, _ sell: YourAccountOp.Token, _ buy: YourAccountOp.Token, _ what: String) {
        check(S.checkedWrap(q, sell: sell, buy: buy, amount: amount, account: wrapAccount, chainId: chain) == nil, "taken: \(what) on \(chain)")
    }
    var q = uq; q = S.Quote(sellAmount: amount, buyAmount: amount, minimumBuy: amount, route: nil,
                            calls: [unwrap[0], S.Call(to: unwrap[1].to, value: "0", data: Array(unwrap[1].data.prefix(36)) + YourAccount.w("0x1111111111111111111111111111111111111111"))], wrap: .unwrap)
    refused(q, weth, YourAccountOp.eth, "an unwrap paying someone else")
    q = S.Quote(sellAmount: amount, buyAmount: amount, minimumBuy: amount, route: nil,
                calls: [S.Call(to: unwrap[0].to, value: "0", data: Array(unwrap[0].data.prefix(16)) + Array(YourAccount.w("0x1111111111111111111111111111111111111111").suffix(20)) + Array(unwrap[0].data.suffix(32))), unwrap[1]], wrap: .unwrap)
    refused(q, weth, YourAccountOp.eth, "the WETH sent to an unpinned contract")
    q = S.Quote(sellAmount: amount, buyAmount: amount, minimumBuy: amount, route: nil, calls: [unwrap[1]], wrap: .unwrap)
    refused(q, weth, YourAccountOp.eth, "an unwrap of WETH never sent to the router")
    q = S.Quote(sellAmount: amount, buyAmount: amount, minimumBuy: amount, route: nil,
                calls: [unwrap[0], S.Call(to: unwrap[1].to, value: "1", data: unwrap[1].data)], wrap: .unwrap)
    refused(q, weth, YourAccountOp.eth, "ETH sent with an unwrap")
    q = S.Quote(sellAmount: amount, buyAmount: amount, minimumBuy: amount, route: nil,
                calls: [S.Call(to: wrapped[0].to, value: "1", data: wrapped[0].data)], wrap: .wrap)
    refused(q, YourAccountOp.eth, weth, "a wrap sending another amount")
    refused(wq, YourAccountOp.eth, YourAccountOp.dollar(on: S.book(chain)!.chainId == 1 ? YourAccountOp.ethereum : YourAccountOp.base), "a wrap for another token")
    refused(S.Quote(sellAmount: amount, buyAmount: "1", minimumBuy: "1", route: nil, calls: unwrap, wrap: .unwrap), weth, YourAccountOp.eth,
            "an unwrap promising less than is sold")
}
check(S.wrap(sell: YourAccountOp.dollar(on: YourAccountOp.base), buy: YourAccountOp.eth, chainId: 8453) == nil
      && S.wrap(sell: YourAccountOp.Token(symbol: "WETH", decimals: 18, contract: S.ethereum.weth), buy: YourAccountOp.eth, chainId: 8453) == nil,
      "a token other than this network's WETH is wrapped")
check(S.words(S.Wrap.unwrap) == "Unwraps WETH · no fee" && S.words(S.Wrap.wrap) == "Wraps ETH · no fee", "the wrap's words moved")
check(S.unwrapper(8453) == base.venues[0].router, "the unwrap does not go through Base's pinned SwapRouter02")
exit(bad == 0 ? 0 : 1)
SWIFT

SOURCES=("$ACROSS" "$ACCOUNT" "$OP" "$ADAPTER" "$TX" "$KECCAK" "$CLEARSIGN" "$WEBAUTHN" "$TYPED" "$ROUNDUPS" "$TMP/demo-stub.swift")
echo "direct-swap-selftest: compiling YourAccountSwap.swift and OpenTokenList.swift AS SHIPPED…"
xcrun swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone -o "$TMP/run" "Casberi/Shared/AddressTail.swift" "$SWAP" "$LIST" "${SOURCES[@]}" "$TMP/main.swift" 2>"$TMP/err" \
  || { cat "$TMP/err"; echo "✗ YourAccountSwap.swift does not compile alone (Foundation and the account's encoders only)"; exit 1; }
FIXTURES="$FIXTURES" "$TMP/run" || { echo "✗ the direct swap drifted — see above"; exit 1; }
echo "  ok   assertions pass"

# --- the mutation pass ------------------------------------------------------
# A check that cannot fail proves nothing. Each of these is a swap that looks
# normal and signs something it should not.
mutate() {
  local name="$1" file="$2" from="$3" to="$4"
  local target="$TMP/mut-$(basename "$file")"
  cp "$file" "$target"
  MUT_FROM="$from" MUT_TO="$to" python3 - "$target" <<'PY'
import os, sys
path = sys.argv[1]
src = open(path).read()
frm, to = os.environ["MUT_FROM"], os.environ["MUT_TO"]
if frm not in src:
    sys.stderr.write("ANCHOR-MISSING\n"); sys.exit(2)
open(path, "w").write(src.replace(frm, to, 1))
PY
  if [[ $? -ne 0 ]] || ! grep -qF -- "$to" "$target"; then
    echo "  ✗ $name — the mutation did not apply (the shipped source moved)"; exit 1
  fi
  local swap="$SWAP" list="$LIST"
  local -a sources=("${SOURCES[@]}")
  [[ "$file" == "$SWAP" ]] && swap="$target"
  [[ "$file" == "$LIST" ]] && list="$target"
  [[ "$file" == "$ROUNDUPS" ]] && sources=("${SOURCES[@]/$ROUNDUPS/$target}")
  if ! xcrun swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone -o "$TMP/mut" "Casberi/Shared/AddressTail.swift" "$swap" "$list" "${sources[@]}" "$TMP/main.swift" 2>/dev/null; then
    echo "  ✓ $name (rejected at compile)"; return
  fi
  if FIXTURES="$FIXTURES" "$TMP/mut" > /dev/null 2>&1; then
    echo "  ✗ $name — the harness still passed, so nothing was testing this"; exit 1
  fi
  echo "  ✓ $name"
}

# What Face ID names is what is signed: signing's quote is held to it, and a
# kept preview that pays less is made afresh.
CHAIN="Casberi/Casberi/Model/YourAccountChain.swift"
QUOTES="Casberi/Casberi/Model/YourAccountChain+Swap.swift"
SENTENCE="Casberi/Casberi/Screens/MoveSentence.swift"
wired() { grep -qF -- "$2" "$1" || { echo "  ✗ $3"; exit 1; }; }
wired "$CHAIN" 'let parts = try await assemble(items, account: account, roundUp: roundUp, holding: items.count == 1, report: report)' "signing quotes a swap with nothing holding it to what Face ID named"
wired "$CHAIN" 'if let kept, let held = kept.assembled, paysWhatWasSaid(held.assembled, items) {' "a kept preview is signed for less than Face ID named"
wired "$CHAIN" 'atLeast: holding ? s.quote.minimumBuy : nil)' "a swap is signed at whatever the pools say now"
wired "$CHAIN" 'payee: s.payee, holding: holding ? s.quote : nil)' "a crossing is signed at whatever Across says now"
wired "$QUOTES" 'case .moved: throw Failure(message: priceMoved)' "a price that moved is signed anyway"
wired "$SENTENCE" 'if failure.message == Chain.priceMoved {' "a price that moved is refused and never priced again"
wired "$SENTENCE" 'for at least \(Op.spoken(Chain.saidLeast(s), decimals: s.buy.decimals))' "a crossing's Face ID names a figure it does not hold to"

echo ""
echo "Mutations — each is a swap that looks normal:"
mutate "a router address typo'd in the book" "$SWAP" \
  'router: "0x2626664c2603336e57b271c5c0b26f421741e481"' 'router: "0x2626664c2603336e57b271c5c0b26f421741e482"'
mutate "the check stops asking whether a call's contract is pinned" "$SWAP" \
  'guard pinned.contains(call.to.lowercased()) else { return nil }' 'guard !call.to.isEmpty else { return nil }'
mutate "the check takes an approval to any pinned router" "$SWAP" \
  'guard approvals.count == 1, approvals[0].1 == swap else { return nil }' 'guard approvals.count == 1 else { return nil }'
mutate "the check stops reading the approved amount" "$SWAP" \
  'SafeCalldata.decimal(Array(call.data[36..<68])) == amount else { return nil }' 'call.data.count > 0 else { return nil }'
mutate "ETH may leave with any value" "$SWAP" \
  'guard call.value == (sell.contract == nil ? amount : "0") else { return nil }' 'guard !call.value.isEmpty else { return nil }'
mutate "Sushi keeps the surplus over the minimum" "$SWAP" \
  '                                .uint(0), .uint(0)])' '                                .uint(1), .uint(0)])'
mutate "a Sushi pool swaps the wrong way round" "$SWAP" \
  'let zeroForOne: UInt8 = hop.from.lowercased() < hop.to.lowercased() ? 1 : 0' 'let zeroForOne: UInt8 = hop.from.lowercased() < hop.to.lowercased() ? 0 : 1'
mutate "two swap calls pass as one" "$SWAP" \
  'guard swaps == 1, let swap = calls.last?.to.lowercased() else { return nil }' 'guard swaps >= 1, let swap = calls.last?.to.lowercased() else { return nil }'
mutate "the minimum keeps the whole quote" "$SWAP" \
  'return divided(times(quoted, 10_000 - bps), by: 10_000)' 'return divided(times(quoted, 10_000), by: 10_000)'
mutate "a swap is signed under what Face ID named" "$SWAP" \
  'guard let room = minimum(quoted, bps: heldRoomBps), Op.atMost(least, room) else { return .moved }' 'if quoted.isEmpty { return .moved }; return .stands; '
mutate "a price that moved refuses what the pools still pay" "$SWAP" \
  'if Op.atMost(least, new) { return .stands }' 'if Op.atMost(least, new) { return .stands }; if !quoted.isEmpty { return .moved }'
mutate "the minimum rounds up" "$SWAP" \
  'out.append(Character(String(cur / n)))' 'out.append(Character(String((cur + n - 1) / n)))'
mutate "ETH bought is paid to the account as WETH, never unwrapped" "$SWAP" \
  'let to = buysETH ? router02Itself : account' 'let to = account'
mutate "Slipstream's unwrap pays the router nothing" "$SWAP" \
  'let to = buysETH ? router : account' 'let to = account'
mutate "the deadline is dropped from Uniswap's call" "$SWAP" \
  'data = call("multicall(uint256,bytes[])", [.uint(deadline), .array(inner)])' 'data = call("multicall(uint256,bytes[])", [.uint(0), .array(inner)])'
mutate "the approval is written for the minimum, not the amount" "$SWAP" \
  '+ YourAccount.w(router) + SafeABI.word(uint256: amount)!))' '+ YourAccount.w(router) + SafeABI.word(uint256: minimum)!))'
mutate "a multi-pool path loses its fee bytes' order" "$SWAP" \
  'out += [UInt8(step >> 16 & 0xFF), UInt8(step >> 8 & 0xFF), UInt8(step & 0xFF)]' 'out += [UInt8(step & 0xFF), UInt8(step >> 8 & 0xFF), UInt8(step >> 16 & 0xFF)]'
mutate "a dynamic value's offset counts from the wrong place" "$SWAP" \
  'head += YourAccount.w(headSize + tail.count)' 'head += YourAccount.w(tail.count)'
mutate "v2's stable flag is inverted" "$SWAP" \
  '.tuple([.address(h.from), .address(h.to), .uint(h.step == 1 ? 1 : 0), .address(venue.factory)])' '.tuple([.address(h.from), .address(h.to), .uint(h.step == 1 ? 0 : 1), .address(venue.factory)])'
mutate "the best route is the least paid" "$SWAP" \
  'if a.out != b.out { return !Op.atMost(a.out, b.out) }' 'if a.out != b.out { return Op.atMost(a.out, b.out) }'
mutate "a tie goes to two pools" "$SWAP" \
  'return a.route.hops.count < b.route.hops.count }' 'return a.route.hops.count > b.route.hops.count }'
mutate "the second round goes on from the worst pool into the hub" "$SWAP" \
  'if !Op.atMost(out, best[i].out) { best[i] = (ask.venue, ask.hop.to, ask, out) }' 'if Op.atMost(out, best[i].out) { best[i] = (ask.venue, ask.hop.to, ask, out) }'
mutate "the first round forgets the hubs" "$SWAP" \
  'let hubs = book.hubs.filter { $0 != s && $0 != b }' 'let hubs: [String] = []'
mutate "v2's answer is read as its first entry (what is sold)" "$SWAP" \
  'let last = word(data, at: offset + 32 * count) else { return nil }' 'let last = word(data, at: offset + 32) else { return nil }'
mutate "a cut multicall answer reads as whole" "$SWAP" \
  'bytesAt + 32 + length <= data.count else { return nil }' 'length >= 0 else { return nil }'
mutate "v2's fee is read as millionths" "$SWAP" \
  'let pips = venue.kind == .aerodromeV2 ? n * 100 : n' 'let pips = n'
mutate "the unwrap pays the router, not the account" "$SWAP" \
  'Call(to: router, value: "0", data: unwrapSelector + units + YourAccount.w(account))]' 'Call(to: router, value: "0", data: unwrapSelector + units + YourAccount.w(router))]'
mutate "the check takes an unwrap to anyone" "$SWAP" \
  'calls[1].data == unwrapSelector + units + YourAccount.w(account) else { return nil }' 'calls[1].data.starts(with: unwrapSelector) else { return nil }'
mutate "the unwrap is WETH's own withdraw (a Safe refuses its 2,300-gas transfer)" "$SWAP" \
  'return [Call(to: weth, value: "0", data: transferSelector + YourAccount.w(router) + units),' 'return [Call(to: weth, value: "0", data: [0x2e, 0x1a, 0x7d, 0x4d] + units),'
mutate "the wrap sends no ETH" "$SWAP" \
  'return [Call(to: weth, value: amount, data: depositSelector)]' 'return [Call(to: weth, value: "0", data: depositSelector)]'
mutate "the check takes a wrap promising less than is sold" "$SWAP" \
  'quote.buyAmount == amount, quote.minimumBuy == amount,' 'quote.buyAmount.count > 0,'
mutate "any token reads as this network's WETH" "$SWAP" \
  'if s == weth, b == nil { return .unwrap }' 'if s != nil, b == nil { return .unwrap }'
mutate "Details' swap row says the whole sentence again" "$SWAP" \
  'return name + " · " + fees.map { percent(pips: $0) }.joined(separator: " + ")' 'return words(route)'
mutate "Ethereum swaps with Base's looser slippage" "$SWAP" \
  '        slippageBps: 30)' '        slippageBps: 50)'
mutate "v4's router is approved rather than handed what it sells" "$SWAP" \
  '(venue.kind == .uniswapV4 ? transferSelector : approveSelector)' '(approveSelector)'
mutate "v4's TAKE pays whoever called, not the account" "$SWAP" \
  'let take = encode([.address(venue.currency(last.to)), .address(account), .uint(0)])' 'let take = encode([.address(venue.currency(last.to)), .address("0x0000000000000000000000000000000000000001"), .uint(0)])'
mutate "v4's SETTLE pulls from the account (Permit2) instead of what was handed over" "$SWAP" \
  'let settle = encode([tokenIn, amountIn, .uint(0)])' 'let settle = encode([tokenIn, amountIn, .uint(1)])'
mutate "the deadline is dropped from v4's call" "$SWAP" \
  '.array([.bytes(input)]), .uint(deadline)])' '.array([.bytes(input)]), .uint(0)])'
mutate "the check takes a hand-over to any pinned router" "$SWAP" \
  'let to = address(fromWord: Array(call.data[4..<36])), handed.contains(to),' 'let to = address(fromWord: Array(call.data[4..<36])), pinned.contains(to),'
mutate "the check takes a hand-over of any amount" "$SWAP" \
  'case let units = SafeCalldata.decimal(Array(call.data[36..<68])), units == amount else { return nil }' 'case let units = SafeCalldata.decimal(Array(call.data[36..<68])), !units.isEmpty else { return nil }'
mutate "the check takes a hand-over after the swap" "$SWAP" \
  'guard swaps == 1, let swap = calls.last?.to.lowercased() else { return nil }' 'guard swaps == 1, let swap = calls.first(where: { !$0.data.starts(with: transferSelector) })?.to.lowercased() else { return nil }'
mutate "the check takes a hand-over to one router and a swap on another" "$SWAP" \
  'guard approvals.isEmpty, handOvers == [swap] else { return nil }' 'guard approvals.isEmpty else { return nil }'
mutate "v4's pools are asked about WETH, which they do not hold" "$SWAP" \
  'func currency(_ token: String) -> String { token == wethIsETH ? YourAccountSwap.native : token }' 'func currency(_ token: String) -> String { token }'
mutate "a v4 key's tokens are not sorted" "$SWAP" \
  'let (c0, c1) = a < b ? (a, b) : (b, a)' 'let (c0, c1) = (a, b)'
mutate "WETH itself is written into a pool that holds ETH" "$SWAP" \
  'return (route.hops.first?.from != weth || sellsETH) && (route.hops.last?.to != weth || buysETH)' 'return true'
mutate "AZTEC's hook is pinned wrong" "$SWAP" \
  'V4Pool(fee: 500, tickSpacing: 10, hooks: "0xd53006d1e3110fd319a79aeec4c527a0d265e080",' 'V4Pool(fee: 500, tickSpacing: 10, hooks: "0xd53006d1e3110fd319a79aeec4c527a0d265e081",'
mutate "Robinhood's router is written the older way" "$SWAP" \
  'encode([.tuple(venue.hopSlippage ? [tokenIn, path, .array([]), amountIn, least] : [tokenIn, path, amountIn, least])])' 'encode([.tuple([tokenIn, path, amountIn, least])])'
mutate "a measured key is asked for every pair" "$SWAP" \
  'return Set(pair) == Set([currency(a), currency(b)])' 'return true'
mutate "a hook that takes a cut is said as the pool's fee" "$SWAP" \
  'return flags & 0b1100 == 0' 'return true'
mutate "a dynamic fee is said as a fee" "$SWAP" \
  'guard fee & 0x80_0000 == 0, fee <= 1_000_000 else { return false }' 'guard fee <= 100_000_000 else { return false }'
mutate "the second round asks every key from the hub" "$SWAP" \
  'leg.venue.steps.filter { leg.venue.asks($0, leg.hub, b) }.map { step in' 'leg.venue.steps.map { step in'
mutate "v4 is asked about an amount past uint128" "$SWAP" \
  'func takes(_ amount: String) -> Bool { kind != .uniswapV4 || YourAccountSwap.fits128(amount) }' 'func takes(_ amount: String) -> Bool { true }'
mutate "the warning is said from 2%, not 1%" "$SWAP" \
  'static let impactWarnsAt = 0.01' 'static let impactWarnsAt = 0.02'
mutate "the sliver is the whole amount" "$SWAP" \
  'for digits in [3, 2, 1] where units.count - digits >= 4 { return String(units.dropLast(digits)) }' 'return units'
mutate "the price moved is read the wrong way round" "$SWAP" \
  'return max(0, 1 - (o / a) / (po / p))' 'return max(0, 1 - (po / p) / (o / a))'
mutate "a pool fee said to four places again" "$SWAP" \
  'NSDecimalRound(&r, &d, 2, .plain)' 'NSDecimalRound(&r, &d, 4, .plain)'
mutate "a fee under 0.01% said as a rounded number" "$SWAP" \
  'guard pips >= 100 else { return String(localized: "under 0.01%") }' 'guard pips >= 0 else { return String(localized: "under 0.01%") }'
mutate "a send that did not buy empties the count" "$ROUNDUPS" \
  'bought ? plan.savedAfter : (plan.buy ?? plan.savedAfter)' 'plan.savedAfter'
mutate "any send of the dollar reads as the buy" "$ROUNDUPS" \
  'abs(leg.value - want) < 0.000_000_5 else { return false }' 'leg.value > 0 else { return false }'
mutate "another wallet's send reads as the buy" "$ROUNDUPS" \
  'for buy in buys where buy.account == w && buy.network == network {' 'for buy in buys where buy.network == network {'
mutate "a buy's window never closes" "$ROUNDUPS" \
  'at <= buy.at.addingTimeInterval(swapBuyLate)' 'at <= .distantFuture'
mutate "any token that arrived is the buy's fill" "$ROUNDUPS" \
  'legs.filter { $0.received && $0.contract == buy.target.contract }' 'legs.filter { $0.received }'
mutate "the change moves into private per send" "$ROUNDUPS" \
  'have > 0, let need = Decimal(string: threshold), have >= need else' 'have > 0, let need = Decimal(string: threshold), need >= 0 else'
mutate "a Base send counts on its own count, never Ethereum's" "$ROUNDUPS" \
  'chains.contains(chainId) ? chainId : ethereumPool' 'chainId'
mutate "private money ignores the kill switch (finding 7)" "$ROUNDUPS" \
  'chains.filter { $0 != ethereumPool || (mainnetOn && owner) }' 'chains.filter { $0 != ethereumPool || owner }'
mutate "private money ignores the owner (finding 7)" "$ROUNDUPS" \
  'chains.filter { $0 != ethereumPool || (mainnetOn && owner) }' 'chains.filter { $0 != ethereumPool || mainnetOn }'
mutate "unavailable private money is no private network (finding 7)" "$ROUNDUPS" \
  'guard pools.contains(chainId) else { return .waits }' 'guard pools.contains(chainId) else { return .notHere }'
mutate "a kept private target needs a pool (finding 7)" "$ROUNDUPS" \
  'var movesPrivately: Bool { RoundUps.movesPrivately(self, chains: RoundUps.privateChains) }' 'var movesPrivately: Bool { RoundUps.movesPrivately(self, chains: RoundUps.privatePools) }'
mutate "an unchecked ride rides (finding 5)" "$ROUNDUPS" \
  'case .notChecked: return RideVerdict(why: "no node would check it")' 'case .notChecked: return RideVerdict(why: nil)'
mutate "a refused ride rides (finding 5)" "$ROUNDUPS" \
  'case .fails: return RideVerdict(why: "the node refuses it")' 'case .fails: return RideVerdict(why: nil)'
mutate "a reserve is the whole batch (finding 3)" "$ROUNDUPS" \
  'let before = YourAccountOp.difference(buy, plan.change)' 'let before = buy'
mutate "a released reserve overwrites the count (finding 3)" "$ROUNDUPS" \
  'YourAccountOp.sum(saved, reserved)' 'reserved'
mutate "a shipped build offers private round-ups off Ethereum" "$ROUNDUPS" \
  $'#else\n        [ethereumPool]' $'#else\n        [ethereumPool, 8453]'
mutate "Ethereum's round-ups move under the pool's minimum" "$ROUNDUPS" \
  'return NSDecimalNumber(decimal: max(floor, five)).stringValue' 'return NSDecimalNumber(decimal: five).stringValue'
mutate "Ethereum's round-ups move per send" "$ROUNDUPS" \
  'if let threshold, YourAccountOp.atMost(threshold, total) {' 'if threshold != nil {'
mutate "a swap of ETH carries the buy" "$ROUNDUPS" \
  'case .swap(let sellsDollar): sellsDollar' 'case .swap: true'
mutate "a Bitrefill purchase carries the buy" "$ROUNDUPS" \
  'case .buy, .otherSend: false' 'case .buy, .otherSend: true'
mutate "a wrap rounds up" "$ROUNDUPS" \
  'guard !wrap, let usd, usd.isFinite, usd > 0 else { return nil }' 'guard let usd, usd.isFinite, usd > 0 else { return nil }'
mutate "a swap's dollars are counted to the millionth" "$ROUNDUPS" \
  'let micro = (usd * 100).rounded() * 10_000' 'let micro = (usd * 1_000_000).rounded(.down)'
mutate "the list keeps a malformed address" "$LIST" \
  's.count == 42 && s.lowercased().hasPrefix("0x")' 's.lowercased().hasPrefix("0x")'
mutate "the list keeps any decimals" "$LIST" \
  '(0...36).contains(decimals) else { continue }' 'decimals >= 0 else { continue }'

echo ""
echo "direct-swap-selftest: OK — assertions pass and every mutation is caught."
