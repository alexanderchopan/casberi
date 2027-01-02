#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Receive's two cards. A Token and a Network pick the address the Private card
# gives (Model/ReceiveAsk.swift), and its words say where to send, the least
# and what it must bring (Model/ReceiveWords.swift). An address given for a
# token it does not take, on a network it is not watched on, or with its least
# left out, sends money where it is lost, and no screen sweep reads which
# address was copied. It also asserts the USE: the cards, the lists and the
# keys all ask this model, Copy stands only where a tap copies, and the demo's
# addresses are never given out.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="Casberi/Casberi/Model/ReceiveAsk.swift"
WORDS="Casberi/Casberi/Model/ReceiveWords.swift"
NEWS="Casberi/Casberi/Model/ReceiveNews.swift"
ARRIVE="Casberi/Casberi/Model/ReceiveArrivals.swift"
PLACES="Casberi/Casberi/Screens/ReceivePlaces.swift"
CARDS="Casberi/Casberi/Screens/ReceiveCards.swift"
HOME="Casberi/Casberi/Screens/HomeReceive.swift"
PICK="Casberi/Casberi/Screens/ReceivePickers.swift"
HOLD="Casberi/Casberi/Screens/FeedScreen+HomeHoldings.swift"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }

# What the words read live figures from, which nothing here asks.
cat > "$work/stubs.swift" <<'SWIFT'
enum DemoMode { static let isActive = true }
@MainActor final class PrivateMoneyStore {
    static let shared = PrivateMoneyStore()
    func minimumUnits(symbol: String) -> String? { nil }
    func yieldRate(symbol: String) -> Double? { nil }
    func yieldFeePercent(symbol: String) -> String? { nil }
}
SWIFT

cat > "$work/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
func same<T: Equatable>(_ got: T, _ want: T, _ what: String) { if got != want { print("  ✗ \(what): got \(got)"); failures += 1 } }
typealias A = ReceiveAsk
typealias W = ReceiveWords
let pools: [A.Door] = [.open(["ETH", "USDC"], on: ["Ethereum", "Base"]), .open(["ETH", "USDG"], on: ["Robinhood"])]
let intoRailgun: [A.Door] = [.open(["DAI", "USDT", "WBTC", "WETH"], on: ["Ethereum"])]
let tacit: [A.Door] = [.tacitID, .starfish, .starfishOpen(["ETH"], made: true), .starfishOpen(["TAC", "DAI", "wstETH"])]
let railgun = [A.Door.railgun], aztec = [A.Door.aztec], open = [A.Door.public.on(["Base", "Ethereum", "Robinhood"])]
let places: [(id: String, doors: [A.Door])] = [("tacit", tacit), ("pools", pools), ("railgunOpen", intoRailgun), ("railgun", railgun), ("aztec", aztec)]
let all = places.map(\.doors)

// Nothing asked: every private place, each with its first words.
check(A().isEmpty && (all + [open]).allSatisfy(A().answers), "nothing asked, every place answers")
same(A().choices(places), ["tacit", "pools", "railgunOpen", "railgun", "aztec"], "nothing asked, the card chooses between every place")
same(A().door(tacit), .tacitID, "nothing asked, Tacit gives your ID, never an address for one token")
same(A().given(pools), .open(["ETH", "USDC"], on: ["Ethereum", "Base"]), "nothing asked, Privacy Pools says what is true on every network it names")

// In what.
check(A(token: "usdc").answers(pools) && A(token: "USDC").answers(aztec) && !A(token: "USDC").answers(tacit), "USDC, any case: Privacy Pools and Aztec, not Tacit")
check(A(token: "ETH").answers(aztec) && !A(token: "WETH").answers([.tacitETH]), "Aztec's WETH is ETH to whoever pays, and not the other way")
check(!A(token: "ETH").answers(intoRailgun) && A(token: "WETH").answers(intoRailgun), "ETH sent to a one-time address goes into Privacy Pools, never Railgun; WETH goes into Railgun")
same(A(token: "WBTC").choices(places), ["railgunOpen"], "WBTC from any wallet goes into Railgun, and is said of it")
same(A(token: "WBTC").listed(places), ["railgunOpen", "railgun"], "tapped, Railgun's two: any wallet's and its own")
check(A(token: "LINK").answers(railgun) && A(token: "LINK").answers(open) && !A(token: "LINK").answers(pools), "a token nobody names: Railgun and Public alone")

// On what. An address only a place's own accounts pay answers that place,
// never the network under it.
check(A(network: "Base").answers(pools) && !A(network: "Base").answers(railgun) && !A(network: "Base").answers(aztec) && !A(network: "Base").answers(tacit), "Base: Privacy Pools alone")
check(!A(network: "Ethereum").answers(railgun) && A(network: "Railgun").answers(railgun), "Ethereum is not Railgun: a wallet there cannot pay it")
check(!A(network: "Robinhood").answers([.tacitID]) && A(network: "Tacit").answers([.tacitID]), "your Tacit ID answers Tacit, not Ethereum or Robinhood")
check(!A(network: "Ethereum").answers([.starfish]), "an address that names no network answers none")
same(A(token: "DAI", network: "Tacit").door(tacit), .starfish, "DAI over Tacit is your Starfish address")
same(A(network: "Tacit").given([.tacit, .tacitETH])?.takes, .tokens(["TAC"]), "two addresses Tacit alone pays are never said as one")
check(!A(network: "Ethereum").answers(tacit) && A(token: "DAI", network: "Ethereum").answers(tacit), "an address for one token waits for that token")
check(!A(network: "Aztec").answers(open) && !A(network: "Railgun").answers(open) && !A(network: "Tacit").answers(open), "Public answers no place's own accounts")

// Together: one address must fit both.
check(A(token: "USDC", network: "Base").answers(pools) && !A(token: "USDC", network: "Robinhood").answers(pools), "USDC on Base, never on Robinhood: there it takes USDG")
check(!A(token: "DAI", network: "Base").answers(intoRailgun) && !A(token: "DAI").answers(pools) && !A(token: "USDC", network: "Base").answers(railgun), "DAI goes in on Ethereum, and Railgun is never on Base")

// What the key chooses between: the ones anyone can pay, else the places'
// own; and what a tap on the card lists: every one that takes it.
same(A(token: "USDC").choices(places), ["pools"], "USDC: one address anyone can pay")
same(A(token: "USDC").listed(places), ["pools", "railgun", "aztec"], "USDC, tapped: Railgun's and Aztec's own too")
same(A(token: "ETH").choices(places), ["tacit", "pools"], "ETH: two to choose between")
same(A(token: "LINK").choices(places), ["railgun"], "LINK: no address anyone can pay, so Railgun's own")
same(A(network: "Aztec").choices(places), ["aztec"], "Aztec asked, Aztec given")
same(A(token: "USDG", network: "Base").choices(places), [], "USDG on Base: nothing")

// Tacit's two stand apart, as the page lists them: the one any wallet pays,
// made a token at a time, and the ID.
let apart: [(id: String, doors: [A.Door])] = [("tacit", tacit.filter(\.anyWallet)), ("tacitID", tacit.filter { !$0.anyWallet }), ("pools", pools)]
same(A().listed(apart), ["tacit", "tacitID", "pools"], "nothing asked, both of Tacit's are listed")
same(A().given(apart[0].doors), nil, "the one made a token at a time is not given before one is asked")
same(A(network: "Ethereum").listed(apart), ["tacit", "pools"], "Ethereum, no token yet: Tacit makes one there")
same(A(network: "Ethereum").choices(apart), ["pools"], "and the key still gives the one that stands")
same(A(network: "Base").listed(apart), ["pools"], "never on a network it is not made on")
same(A(token: "TAC").listed(apart), ["tacit", "tacitID"], "TAC on Ethereum reaches Tacit, and so does TAC inside it")
same(A(token: "TAC").choices(apart), ["tacit"], "the key gives the one any wallet pays")
same(A(token: "ETH").listed(apart), ["tacit", "tacitID", "pools"], "ETH too")
same(A(token: "DAI").given(apart[1].doors), .starfish, "DAI inside Tacit goes to Starfish's own")
// The one address given.
same(A(token: "TAC").door(tacit)?.toMake, true, "TAC from any wallet has to be made first")
same(A(token: "ETH").door(tacit), .starfishOpen(["ETH"], made: true), "one that stands already is given before one is made")
same(A(token: "ETH").door([.starfishOpen(["ETH"]), .tacitDeposit.on(["Ethereum"])])?.toMake, false, "whichever is listed first")
same(A(token: "TAC", network: "Tacit").door(tacit), .tacitID, "TAC over Tacit is your ID")
same(A(token: "USDG").door(tacit), nil, "nothing fitting, no address")
same(A(token: "ETH").given(pools)?.on, ["Ethereum", "Base", "Robinhood"], "the same address takes ETH on all three, said at once")
same(A(token: "USDC").given(pools)?.on, ["Ethereum", "Base"], "USDC is never said of Robinhood")
same(A(network: "Ethereum").given(pools), .open(["ETH", "USDC"], on: ["Ethereum"]), "Ethereum asked, everything it takes there")
same(A(token: "ETH", network: "Base").given(pools)?.on, ["Base"], "Base asked, only Base is said")
check(A.Door.starfishOpen(["ETH"]).on(["Ethereum"]).toMake, "an address to be made stays one on a network")

// Nothing private fits: what would, and what a tap asks instead.
same(A(token: "DAI", network: "Base").lack(all), .on(["Ethereum"]), "DAI on Base: only on Ethereum")
same(A(token: "DAI", network: "Base").instead(all), A(token: "DAI", network: "Ethereum"), "a tap asks Ethereum")
same(A(token: "USDC", network: "Robinhood").instead(all), A(token: "USDC"), "two networks would do: the tap picks neither")
same(A(token: "LINK", network: "Base").lack(all), .from(["Railgun"]), "LINK on Base: only from Railgun, never a network a wallet could try")
same(A(token: "LINK").lack([pools]), .token, "nobody takes it")
same(A(token: "LINK").instead([pools]), nil, "no network would help")
check(A(token: "USDC").lack(all) == nil && A().lack(all) == nil, "something fits, nothing is lacking")

// What is offered, and what steps back.
same(A.offered([aztec]), ["ETH", "USDC", "WETH"], "Aztec alone offers ETH, USDC and WETH")
same(A.offered(all, first: ["usdc", "LINK", "TAC", "USDC"]).prefix(3).map { $0 }, ["USDC", "TAC", "ETH"], "the tokens you hold lead, once each, and one the list does not name does not")
same(A.networks(all), ["Ethereum", "Base", "Robinhood", "Aztec", "Railgun", "Tacit"], "the networks, then the places only their own accounts pay")
check(A(token: "USDC").live(network: "Base", all) && !A(token: "USDC").live(network: "Robinhood", all), "with USDC asked, Robinhood steps back")
check(A(network: "Base").live(token: "USDC", all) && !A(network: "Base").live(token: "DAI", all), "with Base asked, DAI steps back")

// A tap: asked, taken back, and never left asking what no card answers.
check(A().picking(token: "USDC", all) == A(token: "USDC") && A(token: "USDC").picking(token: "USDC", all) == A(), "a tap asks, a second takes it back")
same(A(token: "USDC", network: "Base").picking(token: "DAI", all), A(token: "DAI"), "a token no card takes there lets the network go")
same(A(token: "DAI").picking(network: "Base", all), A(network: "Base"), "a network no card takes it on lets the token go")
same(A(token: "LINK").picking(network: "Base", all + [open]), A(token: "LINK", network: "Base"), "a pick only Public answers is kept")
check(A(token: "USDC", network: "Base").without(true) == A(network: "Base") && A(token: "USDC", network: "Base").without(false) == A(token: "USDC"), "a pick is taken back alone")

// What is kept between visits.
check(A(kept: A(token: "USDC", network: "Base").kept) == A(token: "USDC", network: "Base") && A(kept: A(network: "Base").kept) == A(network: "Base"), "a pick is kept whole")
check(A(kept: "") == A() && A(kept: "a|b|c") == A(), "nothing kept, or something else, asks nothing")
same(A(token: "USDC", network: "Base").standing([aztec, railgun]), A(token: "USDC"), "no card takes it there any more: the token stands alone")
same(A(token: "USDG", network: "Robinhood").standing([aztec]), A(), "no card takes it at all: nothing is asked")

// A token typed by hand.
check(A.symbol(typed: " usdc ") == "USDC" && A.symbol(typed: "wsteth") == "wstETH" && A.symbol(typed: "link") == "LINK", "a typed token is asked as the list writes it")
check(A.symbol(typed: "") == nil && A.symbol(typed: "a b") == nil && A.symbol(typed: "ABCDEFGHIJKLM") == nil, "nothing, two words or a paragraph asks nothing")

// MARK: the words
let terms = W.Terms(pools: .demo, railgunLeast: 10, gasCovered: true, tacitLeast: ["TAC": 2.2, "ETH": 0.0022])
var bare = terms; bare.gasCovered = false
func lines(_ ask: A, _ id: String, _ terms: W.Terms = terms) -> [String] {
    ask.given(id == "public" ? open : places.first { $0.id == id }!.doors).map { W.lines(id, $0, token: ask.token, terms) } ?? []
}
same(lines(A(token: "USDC"), "pools"), ["On Ethereum or Base, at least $11", "On Base, add a little ETH"], "USDC: where, the least, and the one network that needs ETH sent")
same(lines(A(token: "USDC"), "pools", bare), ["On Ethereum or Base, at least $11", "Add a little ETH"], "no private ETH of yours: it needs ETH on both")
same(lines(A(token: "USDC", network: "Ethereum"), "pools"), ["On Ethereum, at least $11"], "USDC on Ethereum, its gas covered: one line")
same(lines(A(token: "USDG"), "pools"), ["On Robinhood, at least $11", "Add a little ETH"], "USDG always needs ETH sent")
same(lines(A(token: "ETH"), "pools"), ["On Ethereum, Base or Robinhood", "At least 0.005 ETH"], "ETH pays its own way")
same(lines(A(token: "DAI"), "railgunOpen"), ["On Ethereum, at least $11"], "a token moved into Railgun has Railgun's least")
same(lines(A(token: "DAI"), "railgunOpen", bare), ["On Ethereum, at least $11", "Add a little ETH"], "and needs ETH where none of yours pays it")
same(lines(A(), "railgunOpen"), ["DAI, USDT, WBTC, WETH", "On Ethereum, at least $11"], "nothing asked, what any wallet can send into Railgun")
same(lines(A(), "railgunOpen", bare), ["DAI, USDT, WBTC, WETH on Ethereum", "At least $11, add a little ETH"], "with none of yours to pay it, every one of them needs ETH")
same(lines(A(), "pools"), ["ETH or USDC on Ethereum or Base", "At least $11 or 0.005 ETH"], "nothing asked, both leasts")
same(lines(A(token: "USDC"), "aztec"), ["Only from Aztec wallets"], "Aztec's own accounts alone")
same(lines(A(), "railgun"), ["Only from Railgun wallets", "Any token on Ethereum"], "nothing asked, who pays, then what they can send")
same(lines(A(token: "TAC"), "tacit"), ["On Ethereum, at least 2.2 TAC"], "the address Tacit makes has its own least")
same(lines(A(), "public"), ["Any token", "On Base, Ethereum or Robinhood"], "Public, nothing asked")
same(lines(A(token: "LINK", network: "Base"), "public"), ["On Base"], "Public has no least")
same(lines(A(token: "TAC"), "public"), ["On Ethereum"], "TAC is on Ethereum alone, so Public never says Base")
check(!A(token: "TAC", network: "Base").answers(open) && A(token: "TAC", network: "Ethereum").answers(open), "and steps back where TAC is not")
var unread = terms; unread.pools = W.Pools()
same(lines(A(token: "USDC", network: "Ethereum"), "pools", unread), ["On Ethereum"], "an unread least is not guessed")
same(W.soon("pools"), "Hours", "Privacy Pools takes hours")
same(W.soon("railgunOpen"), "An hour", "into Railgun, an hour")
same(W.soon("aztec"), nil, "a wait nobody timed is not said")

func message(_ ask: A, _ id: String, _ typed: String = "", named: String? = nil) -> String {
    W.message(id, ask.given(id == "public" ? open : places.first { $0.id == id }!.doors)!, token: ask.token, typed: typed, to: "0xA", named: named, terms)
}
same(message(A(token: "USDC"), "pools"), "Send USDC on Ethereum or Base, at least $11. On Base, add a little ETH too.\n0xA", "the message says all of it, the address last on a line of its own")
same(message(A(token: "USDC"), "pools", "50"), "Send 50 USDC on Ethereum or Base. On Base, add a little ETH too.\n0xA", "with an amount, the least goes")
same(message(A(), "public", "20"), "Send $20 in any token on Base, Ethereum or Robinhood.\n0xA", "no token: the amount is dollars")
same(message(A(token: "WBTC"), "railgunOpen", "0.001"), "Send 0.001 WBTC on Ethereum, at least $11.\n0xA", "an amount the least cannot be held against keeps the least")
same(message(A(token: "USDC"), "aztec"), "Send USDC from your Aztec wallet.\n0xA", "from a place's own accounts")
same(message(A(token: "TAC", network: "Tacit"), "tacit", named: "ana.wei"), "Send TAC from your Tacit wallet to ana.wei.\n0xA", "a name says who")

func under(_ ask: A, _ typed: String, _ id: String = "pools") -> String? { W.under(typed, id, ask.given(id == "pools" ? pools : intoRailgun)!, token: ask.token, terms) }
check(under(A(token: "USDC"), "5") == "$11" && under(A(token: "USDC"), "11") == nil && under(A(token: "USDC"), "") == nil, "5 USDC is under it, 11 is not, nothing typed is nothing said")
check(under(A(token: "ETH"), "0,004") == "0.005 ETH" && under(A(token: "ETH"), "0.005") == nil, "ETH, in either decimal mark")
check(under(A(token: "WBTC"), "0.001", "railgunOpen") == nil && under(A(), "5") == "$11" && under(A(), "5", "railgunOpen") == "$11", "WBTC is never held against dollars; with no token the amount is")
check(W.amount("1.") == "1" && W.amount(".5") == "0.5" && W.amount("0") == nil && W.amount("1e9") == nil && W.amount("-4") == nil, "an amount, or nothing")

// Money that came in.
func news(_ stage: W.News.Stage) -> W.News { W.News(id: "a", place: "pools", token: "USDC", figure: "50 USDC", stage: stage) }
same(news(.tooLittle(least: "$11")).lines, ["50 USDC arrived, it needs $11", "Send the rest to the same address"], "too little says what it needs")
check(news(.tooLittle(least: nil)).sameAddress && news(.needsETH(pays: false)).sameAddress && news(.needsETHOn("Base")).sameAddress, "what needs more is given the same address again")
check(!news(.needsETH(pays: true)).sameAddress && !news(.goingIn(hour: false)).sameAddress && !news(.isPrivate).sameAddress, "and nothing else is")
check(news(.needsETH(pays: true)).act == .pay && news(.toFinish).act == .finish && news(.notMoved).act == .again && news(.goingIn(hour: false)).act == nil, "each has the one act it needs")
check(news(.isPrivate).tone == .good && news(.goingIn(hour: false)).tone == .plain, "only what is private says so in green")
check(news(.here).speaks(to: "usdc") && news(.here).speaks(to: nil) && !news(.here).speaks(to: "ETH"), "news is about its own token")
check(news(.here).speaks(to: "USDG"), "USDG crosses to Ethereum as USDC")
check(W.News(id: "a", place: "pools", token: "", figure: "", stage: .crossing(from: "Base")).speaks(to: "USDC"), "what names no token is said whatever was picked")
check(W.amount("1,000", mark: ".") == nil && W.amount("1.000", mark: ",") == nil, "a mark that parts thousands is no amount")
check(W.amount("0,004", mark: ".") == "0.004" && W.amount("0.125", mark: ",") == "0.125" && W.amount("1.250", mark: ".") == "1.250", "either decimal mark is read")

if failures > 0 { print("\(failures) assertion(s) failed"); exit(1) }
print("  ok   the address given, the words on it, the message and what came in")
SWIFT

# The mutants compile side by side, four at a time: each is its own two files.
build() { xcrun swiftc -Onone "$1" "$2" "$work/stubs.swift" "$work/main.swift" -o "$3" >"$3.log" 2>&1; }
build "$SRC" "$WORDS" "$work/t" || { grep error: "$work/t.log" | head -5; fail "the shipped source did not compile"; }
"$work/t" || fail "assertions failed against the shipped source"

typeset -i count=0
typeset -a whys
mutate() {
  local file="$1" why="$2" expr="$3" n=$((++count))
  local dir="$work/m$n"; mkdir -p "$dir"
  cp "$SRC" "$dir/ReceiveAsk.swift"; cp "$WORDS" "$dir/ReceiveWords.swift"
  perl -0pi -e "$expr" "$dir/${file:t}"
  cmp -s "$file" "$dir/${file:t}" && fail "mutation matched nothing: $why"
  whys[$n]="$why"
  while (( $(jobs -r | wc -l) >= 4 )); do sleep 0.1; done
  { build "$dir/ReceiveAsk.swift" "$dir/ReceiveWords.swift" "$dir/t" || { print broken > "$dir/verdict"; exit 0; }
    if "$dir/t" >/dev/null 2>&1; then print survived > "$dir/verdict"; else print caught > "$dir/verdict"; fi } &
}
mutate "$SRC" "one address for the token, another for the network" 's/\?\? !door\.single\) &&/?? !door.single) ||/'
mutate "$SRC" "an address for one token is given before the token is asked" 's/\?\? !door\.single\) &&/?? true) \&\&/'
mutate "$SRC" "Ethereum gives an address only Railgun pays" 's/case \.railgun: \[Self\.railgunAccount\]/case .railgun: on/'
mutate "$SRC" "Ethereum gives an address only Tacit pays" 's/case \.tacit, \.starfish: \[Self\.tacitAccount\]/case .tacit, .starfish: on/'
mutate "$SRC" "two of Tacit's addresses are said as one" 's/guard one\.anyWallet else \{ return one\.on/guard true else { return one.on/'
mutate "$WORDS" "a thousand is shared as one" 's/\.count == 3, /.count == 99, /'
mutate "$SRC" "an address is made while one stands" 's/anyone\.first \{ !\$0\.toMake \} \?\? anyone\.first/anyone.first/'
mutate "$SRC" "one only the place pays is given over one anyone can" 's/return anyone\.first \{ !\$0\.toMake \} \?\? anyone\.first \?\? doors/return doors/'
mutate "$SRC" "the key chooses among addresses a wallet cannot pay" 's/\(anyone\.isEmpty \? fitting : anyone\)/fitting/'
mutate "$SRC" "a place only its own accounts pay is never given" 's/\(anyone\.isEmpty \? fitting : anyone\)/anyone/'
mutate "$SRC" "one address is said of networks it does not take the token on" 's/let same = doors\.filter \{ fits\(\$0\) && /let same = doors.filter { /'
mutate "$SRC" "Tacit's own address is not listed before a token is asked" 's/ \|\| waits\(\$0\.doors\)//'
mutate "$SRC" "Public asks for TAC on a network it is not on" 's/door\.answersTo\.filter \{ \$0 == only \}/door.answersTo/'
mutate "$SRC" "Aztec is paid from any wallet" 's/static let aztec = Door\(from: \.aztec/static let aztec = Door(from: .anyWallet/'
mutate "$SRC" "Railgun is paid from any wallet" 's/static let railgun = Door\(from: \.railgun/static let railgun = Door(from: .anyWallet/'
mutate "$SRC" "Aztec's WETH is not ETH" 's/ \|\| from == \.aztec && symbol\.uppercased\(\) == "ETH" && takes\.has\("WETH"\)//'
mutate "$SRC" "ETH is said to go into Railgun" 's/from == \.aztec && symbol/symbol/'
mutate "$SRC" "a symbol's case decides" 's/let asked = symbol\.uppercased\(\)/let asked = symbol/'
mutate "$SRC" "a network no wallet can pay it on is named" 's/taking\.filter\(\\\.anyWallet\)\.flatMap/taking.flatMap/'
mutate "$SRC" "a tap picks one of several networks" 's/names\.count == 1 \? names\[0\] : nil/names.first/'
mutate "$SRC" "something fits and the card says nothing does" 's/guard !isEmpty, !places\.contains\(where: answers\) else/guard !isEmpty else/'
mutate "$SRC" "a token no card answers is offered" 's/tokens\.filter \{ symbol in places\.contains \{ ReceiveAsk\(token: symbol\)\.answers\(\$0\) \} \}/tokens/'
mutate "$SRC" "a token keeps a network no card takes it on" 's/network: live\(token: symbol, places\) \? network : nil/network: network/'
mutate "$SRC" "a network keeps a token no card takes there" 's/token: live\(network: name, places\) \? token : nil/token: token/'
mutate "$SRC" "your tokens do not lead the list" 's/return yours \+ offered\.filter \{ !yours\.contains\(\$0\) \}/return offered/'
mutate "$SRC" "taking a token back takes the network" 's/token \? ReceiveAsk\(token: nil, network: network\)/token ? ReceiveAsk()/'
mutate "$SRC" "a kept pick loses its network" 's/network: parts\[1\]\.isEmpty \? nil : parts\[1\]\)/network: nil)/'
mutate "$SRC" "a kept pick no card answers still stands" 's/if isEmpty \|\| places\.contains\(where: answers\) \{ return self \}/return self/'
mutate "$SRC" "a typed token keeps the case typed" 's/tokens\.first \{ \$0\.uppercased\(\) == word\.uppercased\(\) \} \?\? word\.uppercased\(\)/word/'
mutate "$WORDS" "a network's need for ETH is left out" 's/return door\.on\.filter \{ \$0 != ReceiveAsk\.Door\.ethereum \|\| !terms\.gasCovered \}/return []/'
mutate "$WORDS" "ETH is asked for where yours pays it" 's/\$0 != ReceiveAsk\.Door\.ethereum \|\| !terms\.gasCovered/!\$0.isEmpty/'
mutate "$WORDS" "a token for Railgun has no least" 's/case "railgunOpen":\n            guard let floor = terms\.railgunLeast/case "railgunOpen":\n            guard let floor = Double?.none/'
mutate "$WORDS" "a token for Railgun is not said to need ETH" 's/\["pools", "railgunOpen"\]\.contains/["pools"].contains/'
mutate "$WORDS" "WBTC is held against dollars" 's/\?\? true \? least : nil/?? true ? least : least/'
mutate "$WORDS" "the message leaves the least out" 's/let words = sum == nil \|\|/let words = false \&\& sum == nil ||/; s/sum == nil \|\| token != nil && least\?\.number == nil \? least/false ? least/'
mutate "$WORDS" "the address is lost in the sentence" 's/\+ "\\n" \+ address/+ " " + address/'
mutate "$WORDS" "under the least, nothing is said" 's/typed < number else/typed > number else/'
mutate "$WORDS" "money that needs more is given a new address" 's/case \.tooLittle, \.needsETHOn, \.needsETH\(pays: false\): true/case .isPrivate: true/'
mutate "$WORDS" "money on its way is said to be private" 's/case \.goingIn, \.crossing, \.toFinish: \.plain/case .goingIn, .crossing, .toFinish: .good/'
mutate "$WORDS" "news is said of another token" 's/return came == token \|\|/return true ||/'
wait
for n in {1..$count}; do
  case "$(cat "$work/m$n/verdict")" in
    caught) print "  ok   catches  ${whys[$n]}";;
    survived) fail "mutation SURVIVED — ${whys[$n]}";;
    *) grep error: "$work/m$n/t.log" | head -3; fail "mutation did not compile: ${whys[$n]}";;
  esac
done

# The use.
use() { grep -qF -- "$2" "$1" || fail "$3"; }
never() { ! grep -qE -- "$2" "$1" || fail "$3"; }
# One model behind the card, its key and its lists.
use "$CARDS" 'let choices = ask.choices(places)' "the Private card chooses outside the model"
use "$CARDS" 'let listed = receive.opened == .fitting ? choices : ask.listed(places)' "the open list is not the model's"
use "$CARDS" 'Text(verbatim: both ? ReceiveWords.payers(door)' "a place's two addresses do not say who can pay them"
use "$CARDS" 'ask.lack(places.map(\.doors)).map { Said(lines: [ReceiveWords.lacks($0, token: ask.token)]) }' "where nothing private fits, the card does not say what would"
use "$CARDS" 'if let next = ask.instead(places.map(\.doors)) {' "a tap on a card that fits nothing does nothing"
use "$CARDS" 'let door = ask.given([.public.on(networks)])' "Public answers networks it is not good on"
use "$CARDS" 'guard receive.ask == ask else { return }' "an address read for one token is copied after another was asked"
# Copy stands only where a tap copies.
use "$CARDS" '} else if choices.count > 1 {' "several addresses fit and the card gives one of them"
use "$CARDS" 'if let door = ask.given(place.doors), !door.toMake { copy(place.id, door) } else { get(ask) }' "an address that is not made yet is copied"
use "$CARDS" '} else if let news, news.sameAddress {' "money short of its least is given another address"
use "$CARDS" 'if Self.oneTime.contains(id), let waits = news(in: [id]), waits.sameAddress,' "money short of its least is given another address"
use "$CARDS" 'if !nowhere, door != nil {' "Public gives an address the account cannot follow"
never "$CARDS" 'Text\("Copy"\)|localized: "Copy"\)' "Copy is a word again"
# The demo's addresses are no one's.
use "$CARDS" 'guard !demo else { actsLater(); return }' "the demo copies an address that is no one's"
use "$CARDS" 'later: demo ? { actsLater() } : nil' "the demo shares an address that is no one's"
use "$CARDS" 'if let later {' "the demo shares an address that is no one's"
use "$CARDS" 'if PrivateMove.available, !DemoMode.isActive {' "the demo reads the live pool"
# The addresses, and what each takes.
use "$PLACES" 'case "tacit": return tacitDoors.filter(\.anyWallet)' "the Tacit address any wallet can pay is mixed with the ID"
use "$PLACES" 'case "tacitID": return tacitDoors.filter { !$0.anyWallet }' "the Tacit ID is given as one any wallet can pay"
use "$PLACES" 'case "tacit": ["tacit", "tacitID"]' "Tacit's two addresses are told as one"
use "$PLACES" 'case "railgun": ["railgunOpen", "railgun"]' "Railgun's address any wallet can pay is hidden"
use "$PLACES" 'case "railgunOpen": return await address("pools", door, token: token, account: account)' "Railgun's address any wallet can pay is another's"
use "$PLACES" 'case "railgun": return [.railgun]' "your Railgun address is given as one any wallet can pay"
use "$NEWS" 'FreshTx.railgunToken(symbol: entry.token) != nil else { return "pools" }' "money going into Railgun is said of Privacy Pools"
use "$CARDS" 'places.contains(ReceivePlaces.home($0.place))' "a place's card does not hear of money at its other address"
use "$HOME" 'if goes { opened = list ?? .every; makes = true }' "a token picked for Tacit's address makes none"
use "$PLACES" 'case "pools": return ReceivePools.doors' "Privacy Pools is asked about tokens its address does not move in"
use "$PLACES" 'return [.open(["ETH", "USDC"], on: ["Ethereum", "Base"]), .open(["ETH", "USDG"], on: ["Robinhood"])]' "Privacy Pools' tokens and networks left the ones its address is watched for"
use "$PLACES" 'onHome ? [.open(FreshTx.railgunTokens.map(\.symbol), on: ["Ethereum"])] : []' "the tokens moved into Railgun are asked on a network they are not taken on"
use "$PLACES" 'if !tacit.receive.isEmpty, TacitFirstPool.takesDeposits {' "a pool address is given while the pool takes none"
use "$PLACES" '$0.kind == .paidIn && $0.symbol == symbol && $0.coSigner == mine && $0.ready == nil && $0.finishedAt == nil' "an address already paid, or another co-signer's, is given again"
use "$PLACES" '&& $0.rewards != true && $0.box != nil && $0.n != nil && !StarfishSwap.isBox($0.n)' "an address tied to your co-signer is given as any other"
use "$PLACES" 'case "pools": return FreshReceive.shared.unusedCurrent()?.address' "an address money already reached is given again"
use "$PLACES" 'return try? await RailgunPocket.privateAddress()' "Railgun's address is not its engine's"
use "$PLACES" 'case .starfish: TacitStarfish.shared.reading?.address' "Starfish's address is another's"
# One Receive, and what it keeps.
use "$HOME" 'static var places: [ReceivePlaces.Place] { ReceivePlaces.all() }' "a view narrows Receive"
use "$HOME" 'ask = now ? Self.last(Self.places.map(\.doors)) : ReceiveAsk()' "Receive does not open on what was last asked, or keeps asking once the key is up"
use "$HOME" 'if keeps { Self.keep(next) }' "a pick is not kept for the next visit"
use "$HOME" 'guard places.count > 1 else { return ReceiveAsk() }' "a kept pick narrows a single card, which has no pickers to take it back"
use "$HOME" '.standing(places)' "a kept pick no card answers any more is asked all the same"
use "$CARDS" '.onAppear { receive.clear(); receive.ask = HomeReceive.last(places.map(\.doors)) }' "Receive's page does not open on what was last asked"
use "$CARDS" '.onDisappear { receive.ask = ReceiveAsk(); receive.clear() }' "a pick on the page outlives it"
use "$HOME" 'var asks: Bool { on && Self.places.count > 1 }' "the pickers stand over a single card"
grep -A8 'func stays() {' "$HOME" | grep -qF 'ask = ReceiveAsk()' || fail "a pick outlives the view it was made in"
# What is open shuts before Receive does.
use "$HOME" 'if !withAnimation(DS.Motion.glide, { shut() }) { set(false,' "back leaves Receive while something is open on it"
use Casberi/Casberi/Screens/MoveDeck.swift 'if HomeReceive.shared.on || !withAnimation(DS.Motion.glide, { HomeReceive.shared.shut() }) { back() }' "back leaves Receive's page while something is open on it"
# Money that arrives says so on its card.
use Casberi/Casberi/Model/Aztec/AztecAccountStore.swift 'ReceiveArrivals.note(place: "aztec", figure: figure)' "Aztec does not tell Receive of a payment"
use Casberi/Casberi/Model/TacitAccount.swift 'ReceiveArrivals.note(place: "tacit"' "Tacit does not tell Receive of a payment"
use "$ARRIVE" 'if let arrival = MoneyArrival.pick(all.map(\.leg), since: since, earlier: 1) {' "Receive says dust or a flagged token arrived"
use "$CARDS" 'guard waitsOn == "aztec", !DemoMode.isActive else { return }' "Aztec is read while nothing waits on it, or in the demo"
use "$NEWS" '!FreshAddress.isDust(amount, symbol: entry.token)' "Receive says dust arrived"
use "$NEWS" 'guard let waiting = railgun.waiting else { return true }' "a token moved into Railgun is never said to be private"
use "$NEWS" 'guard railgun.readAt != nil else { return nil }' "a token is said to be private before Railgun was read"
use "$NEWS" 'isPrivate(entry) == true else { return nil }' "what is not known is said to be private"
use Casberi/Casberi/Model/FreshReceive.swift 'RailgunHoldings.shared.movedIn(token: token.contract)' "a token moved into Railgun is said to be private until the next reading"
use "$NEWS" '.first { $0.tx == tx }.map { $0.status == .approved }' "money spent since still says it is on its way in"
use "$PLACES" 'StarfishReceive.shared.givenAgain(again)' "an address given again is not watched again"
use "$CARDS" 'guard !StarfishReceive.shared.isBusy else {' "Get says nothing while Tacit is busy"
grep -A1 'Shut while it was read: nothing failed' "$CARDS" | grep -qF 'guard !Task.isCancelled else { return }' || fail "shutting Share says an address could not be read"
use "$CARDS" 'guard drop?.falling == nil else { return }' "a payment is counted twice as it falls"
use "$CARDS" 'guard there, !reduceMotion else {' "the token falls under Reduce Motion"
# The lists.
use "$HOLD" '.modifier(HomeReceivePicks())' "the pickers left the balance's place on Home"
use "$HOLD" 'if HomeReceive.shared.on, let pick = HomeReceive.shared.picking {' "a picker's list does not stand in the cards' place"
use "$PICK" 'MovePadSide(word: String(localized: "Token")' "Token is not asked in Send's bubble"
use "$PICK" 'MovePadSide(word: String(localized: "Network")' "Network is not asked in Send's bubble"
use "$PICK" 'choose(ask.picking(token: symbol, doors))' "a token row asks outside the model"
use "$PICK" 'choose(ask.picking(network: name, doors))' "a network row asks outside the model"
never "$PICK" 'ReceiveMark' "the lists' rows end in logos again"
use "$PICK" 'ReceiveAsk.offered(doors, first: held)' "your tokens do not lead the token list"
use "$PICK" 'ask.token ?? String(localized: "Any token")' "an unpicked Token reads as a field to fill"
use "$PICK" 'ask.network ?? String(localized: "Any network")' "an unpicked Network reads as a field to fill"
use "$PICK" 'ReceiveAsk.symbol(typed: typed)' "a typed token is asked as typed"
never "$PICK" '"[^"]*\b(best|recommend)' "Receive's pickers rank a place"
# The turn is one move: the keys go once, and no row leaves while the cards grow.
use "$HOLD" '.modifier(HomeTurnSeat(seated: !seated))' "the cards turning away still hold the stack's height, so the keys cut at the end"
use "$HOME" 'if now { seated = true; hushed = true }' "the keys wait for the turn to end before they travel"
use "$HOME" 'withAnimation(DS.Motion.standard) { alone = false; hushed = false }' "the thread comes back before the keys are in place"
use Casberi/Casberi/Screens/FeedScreen+HomeHead.swift 'if !homeBare, merged, !HomeReceive.shared.alone {' "the thread's rows leave as the cards turn, and the page rises and drops"
use "$HOME" 'fold.turn(to: .all)' "Receive pressed in Private or Public stays in that view"
use "$HOLD" 'stamp: HomeReceive.shared.asks ? nil : homeLipStamp' "the balance's stamp shows behind Receive's pickers"
# All, Private and Public and the five keys are Home's alone: no Move page has them.
use "$HOLD" '.modifier(HomeReceiveHides())' "All, Private and Public stand on Receive"
grep -A4 'background { HomeTurnPlace(id: Self.place) }' "$HOME" | grep -qF '.modifier(HomeReceiveHides())' || fail "the five keys stand on Receive"
grep -A12 'struct HomeReceiveHides' "$HOME" | grep -qF '.opacity(on ? 0 : 1)' || fail "what is Home's alone shows on Receive"
grep -A12 'struct HomeReceiveHides' "$HOME" | grep -qF '.allowsHitTesting(!on)' || fail "what is Home's alone can be pressed on Receive"
print "  ok   the cards, the keys and the lists ask this model"
