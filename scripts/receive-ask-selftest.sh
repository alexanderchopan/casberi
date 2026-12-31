#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Receive's pickers (Model/ReceiveAsk.swift): a Token and a Network leave the
# cards that answer lit, each saying who can pay it. A card
# lit for an address it does not give, for a token only its other address
# takes, or for a network its lines never name sends money where it is lost,
# and no screen sweep reads which cards are lit. It also asserts the USE: the
# cards are lit by this model, Receive's Takes lines are written from the same
# facts, a card that does not answer gives up its Copy and says what it would
# take, and the pickers stand in Send's bubbles over cards that keep their Copy.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="Casberi/Casberi/Model/ReceiveAsk.swift"
WORDS="Casberi/Casberi/Model/ReceiveWords.swift"
PLACES="Casberi/Casberi/Screens/ReceivePlaces.swift"
PLACE="Casberi/Casberi/Screens/ReceivePlace.swift"
CARD="Casberi/Casberi/Design/ReceiveCard.swift"
HOME="Casberi/Casberi/Screens/HomeReceive.swift"
PICK="Casberi/Casberi/Screens/ReceivePickers.swift"
HOLD="Casberi/Casberi/Screens/FeedScreen+HomeHoldings.swift"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }

cat > "$work/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias A = ReceiveAsk
let pools: [A.Door] = [.open(["ETH", "USDC"], on: ["Ethereum", "Base"]), .open(["ETH", "USDG"], on: ["Robinhood"]),
                       .open(["DAI", "USDT", "WBTC", "WETH"], on: ["Ethereum"])]
let tacit: [A.Door] = [.tacit, .tacitETH, .tacitDeposit.on(["Ethereum"])]
let railgun = [A.Door.railgun], aztec = [A.Door.aztec], safe = [A.Door.public.on(["Base", "Ethereum", "Robinhood"])]
let all = [tacit, pools, railgun, aztec]

// Nothing asked, nothing is dark and no card speaks.
check(A().isEmpty && (all + [safe]).allSatisfy(A().answers), "nothing asked, every card is lit")
check(A().who(pools) == nil, "nothing asked, no card says who can pay it")

// In what.
check(A(token: "USDC").answers(aztec) && A(token: "usdc").answers(pools) && A(token: "USDC").answers(railgun) && A(token: "USDC").answers(safe), "USDC, any case: Aztec, Privacy Pools, Railgun, Safe")
check(!A(token: "USDC").answers(tacit), "Tacit takes no USDC")
check(A(token: "ETH").answers(aztec), "Aztec's WETH is ETH to whoever pays")
check(!A(token: "WETH").answers([.tacitETH]), "ETH is not WETH the other way")
check(A(token: "LINK").answers(railgun) && A(token: "LINK").answers(safe) && !A(token: "LINK").answers(pools), "a token nobody names: Railgun and Safe alone")

// On what.
check(A(network: "Base").answers(pools) && A(network: "Base").answers(safe), "Base: Privacy Pools and Safe")
check(!A(network: "Base").answers(railgun) && !A(network: "Base").answers(aztec) && !A(network: "Base").answers(tacit), "Base: not Railgun, Aztec or Tacit")
check(A(network: "Aztec").answers(aztec) && !A(network: "Aztec").answers(pools), "Aztec is Aztec's alone")
check(!A(network: "Ethereum").answers([.starfish, .tacitDeposit]), "an address that names no network answers none")
// An address only the place's own accounts pay answers that place, never the network under it.
check(!A(network: "Ethereum").answers(railgun) && A(network: "Railgun").answers(railgun), "Ethereum does not light Railgun: a wallet there cannot pay it")
check(!A(network: "Robinhood").answers([.tacitETH]) && A(network: "Tacit").answers([.tacitETH]) && A(network: "Tacit").answers([.tacit]), "Tacit's own addresses answer Tacit, not Ethereum or Robinhood")
check(A(network: "Ethereum").answers(tacit) && !A(network: "Tacit").answers([.tacitDeposit.on(["Ethereum"])]), "the address any wallet pays answers its network, and not Tacit")
check(!A(network: "Railgun").answers(safe) && !A(network: "Railgun").answers(pools) && !A(network: "Tacit").answers(aztec), "nobody else answers Railgun or Tacit")
check(A.Door.railgun.on == ["Ethereum"] && A.Door.tacitETH.on == ["Ethereum", "Robinhood"], "their lines still name the network they run on")

// Together: one address must fit both.
check(A(token: "USDC", network: "Base").answers(pools), "USDC on Base is Privacy Pools")
check(!A(token: "USDC", network: "Robinhood").answers(pools), "USDC on Robinhood is not: there it takes USDG, and USDC elsewhere")
check(!A(token: "DAI", network: "Base").answers(pools), "DAI on Base is not: DAI goes in on Ethereum")
check(!A(token: "USDC", network: "Base").answers(railgun), "Railgun takes USDC, never on Base")
check(!A(token: "TAC", network: "Ethereum").answers(tacit) && A(token: "TAC", network: "Tacit").answers(tacit) && !A(token: "TAC", network: A.Door.tacitChain).answers(tacit), "TAC comes from Tacit, not over Ethereum")
check(A(token: "LINK", network: "Base").answers(safe) && !A(token: "LINK", network: "Aztec").answers(safe), "Safe takes anything, on its own networks")

// Who can pay the card for what was asked.
check(A(token: "USDC").who(pools) == .anyWallet && A(token: "USDC").who(railgun) == .railgun && A(token: "USDC").who(aztec) == .aztec, "USDC: any wallet, Railgun only, Aztec only")
check(A(token: "ETH", network: "Ethereum").who(tacit) == .anyWallet, "ETH on Ethereum reaches Tacit from any wallet, by its pool address")
check(A(token: "ETH", network: "Robinhood").who(tacit) == nil && A(token: "ETH", network: "Tacit").who(tacit) == .tacit, "ETH on Robinhood does not reach Tacit from a wallet; from Tacit it does")
// The one address a card gives for what was asked.
check(A(token: "TAC").door(tacit) == .tacit && A(token: "ETH", network: "Ethereum").door(tacit) == A.Door.tacitDeposit.on(["Ethereum"]), "asked TAC, Tacit gives the address that takes TAC, not the one any wallet pays ETH to")
check(A(token: "ETH").door(tacit)?.anyWallet == true && A(token: "ETH", network: "Tacit").door(tacit) == .tacitETH, "asked ETH, the one any wallet can pay; from Tacit, Tacit's own")
check(A().door(tacit) == nil && A(token: "USDC").door(tacit) == nil, "nothing asked or nothing fitting, no address is picked")
check(A(token: "DAI").door([.tacit, .starfish, .starfishOpen(["ETH", "DAI"])]) == .starfish, "an address still to be made is given only where there is no other")
check(A(token: "DAI").door([.tacit, .starfishOpen(["ETH", "DAI"])])?.toMake == true, "with no other, the card says one can be made")
check(A.Door.starfishOpen(["ETH"]).on(["Ethereum"]).toMake, "an address to be made stays one on a network")
check(A(token: "TAC").who(tacit) == .tacit && A(token: "TAC").who([.tacit, .starfish, .open(["TAC"])]) == .anyWallet, "TAC: Tacit only, until Starfish makes an address")
check(A(token: "USDC").who(tacit) == nil, "a dark card says nothing")

// What is offered, and what steps back.
check(A.offered([aztec]) == ["ETH", "USDC", "WETH"], "Aztec alone offers ETH, USDC and WETH")
check(A.offered(all).contains("USDG") && A.offered(all).contains("WBTC") && A.offered([safe]) == A.tokens && A.offered([]) == [], "every token a card names is offered; no card, no marks")
check(A.networks(all) == ["Ethereum", "Base", "Robinhood", "Aztec", "Railgun", "Tacit"], "the networks the cards answer, then the two places only their own accounts pay")
check(A.networks([[.open(["ETH"], on: ["Sepolia"])], aztec]) == ["Aztec", "Sepolia"], "a network not in the list follows it")
check(A(token: "USDC").live(network: "Base", all) && !A(token: "USDC").live(network: "Robinhood", all), "with USDC asked, Robinhood steps back")
check(A(network: "Base").live(token: "USDC", all) && !A(network: "Base").live(token: "DAI", all), "with Base asked, DAI steps back")

// A tap: asked, taken back, and never left asking what no card answers.
check(A().picking(token: "USDC", all) == A(token: "USDC") && A(token: "USDC").picking(token: "USDC", all) == A(), "a tap asks, a second takes it back")
check(A(token: "USDC").picking(network: "Base", all) == A(token: "USDC", network: "Base"), "a network joins the token")
check(A(token: "USDC", network: "Base").picking(token: "DAI", all) == A(token: "DAI"), "a token no card takes there lets the network go")
check(A(token: "DAI").picking(network: "Base", all) == A(network: "Base"), "a network no card takes it on lets the token go")
check(A(token: "USDC", network: "Base").picking(network: "Base", all) == A(token: "USDC"), "the network is taken back alone")

// The lines Receive writes from the same facts.
check(A.Door.aztec.takes.words == "USDC, WETH" && A.Door.starfish.takes.words == "ETH, TAC, DAI, wstETH", "a list is said as it stands")
check(A.Door.public.takes.words == "Any token" && A.Door.railgun.takes.words == "Ethereum tokens", "Safe and Railgun say what they take")

// What a dark card would take.
check(A(token: "USDC").lacks(tacit) == .token(takes: ["TAC", "ETH"]), "Tacit, asked USDC, says the tokens it takes")
check(A(token: "USDC", network: "Base").lacks(aztec) == .network(token: "USDC", on: ["Aztec"]), "Aztec, asked USDC on Base, says USDC is on Aztec")
check(A(token: "DAI", network: "Base").lacks(pools) == .network(token: "DAI", on: ["Ethereum"]), "Privacy Pools says where it takes DAI, not every network it is on")
check(A(network: "Base").lacks(railgun) == .payer(.railgun) && A(network: "Ethereum").lacks(railgun) == .payer(.railgun), "Railgun, asked a network, says only Railgun pays it, never a network a wallet could try")
check(A(token: "ETH", network: "Base").lacks(tacit) == .network(token: "ETH", on: ["Ethereum"]), "Tacit, asked ETH on Base, names the one network a wallet can pay it on")
check(A(token: "TAC", network: "Base").lacks(tacit) == .payer(.tacit), "Tacit, asked TAC on Base, says only Tacit pays it")
check(A(token: "USDC").lacks(pools) == nil && A().lacks(tacit) == nil, "a lit card lacks nothing, and nothing asked lacks nothing")
check(A(network: "Base").lacks([.starfish]) == nil, "an address that names no network has none to say")

// One card left.
let named: [(id: String, doors: [A.Door])] = [("tacit", tacit), ("pools", pools), ("railgun", railgun), ("aztec", aztec)]
check(A(token: "USDC", network: "Base").only(named) == "pools", "USDC on Base leaves Privacy Pools alone")
check(A(token: "USDC").only(named) == nil, "three cards lit, none opens by itself")
check(A().only([("aztec", aztec)]) == nil, "nothing asked opens nothing")
check(A(token: "LINK", network: "Aztec").only(named) == nil, "no card lit, none opens")

// Your tokens lead the list.
check(A.offered(all, first: ["usdc", "LINK", "TAC", "USDC"]) == ["USDC", "TAC", "ETH", "USDT", "DAI", "USDG", "WETH", "WBTC", "wstETH"], "the tokens you hold lead, once each, and one no card names is not offered")
check(A.offered([aztec], first: ["DAI", "WETH"]) == ["WETH", "ETH", "USDC"], "a held token no card here takes does not lead")

// Every place is on the one page.
check(A(token: "LINK").picking(network: "Base", all + [safe]) == A(token: "LINK", network: "Base"), "a pick only Safe answers is kept")
check(A(token: "USDC", network: "Base").without(true) == A(network: "Base") && A(token: "USDC", network: "Base").without(false) == A(token: "USDC"), "a pick is taken back alone")

// What is kept between visits.
check(A(kept: A(token: "USDC", network: "Base").kept) == A(token: "USDC", network: "Base") && A(kept: A(token: "USDC").kept) == A(token: "USDC") && A(kept: A(network: "Base").kept) == A(network: "Base"), "a pick is kept whole, the token alone or the network alone")
check(A(kept: "") == A() && A(kept: "|") == A() && A(kept: "a|b|c") == A(), "nothing kept, or something else, asks nothing")
check(A(token: "USDC", network: "Base").standing(all) == A(token: "USDC", network: "Base"), "a pick a card still answers stands")
check(A(token: "USDC", network: "Base").standing([aztec, railgun]) == A(token: "USDC"), "no card takes it there any more: the token stands alone")
check(A(token: "USDG", network: "Robinhood").standing([aztec]) == A() && A(network: "Sepolia").standing(all) == A(), "no card takes it at all: nothing is asked, never every card dark")
check(A().standing([]) == A(), "nothing kept stands as nothing")

// A token typed by hand.
check(A.symbol(typed: " usdc ") == "USDC" && A.symbol(typed: "wsteth") == "wstETH" && A.symbol(typed: "link") == "LINK", "a typed token is asked as the list writes it")
check(A.symbol(typed: "") == nil && A.symbol(typed: "a b") == nil && A.symbol(typed: "ABCDEFGHIJKLM") == nil, "nothing, two words or a paragraph asks nothing")

if failures > 0 { print("\(failures) assertion(s) failed"); exit(1) }
print("  ok   who is lit for a token, for a network and for both, and who can pay it")
SWIFT

xcrun swiftc -O "$SRC" "$work/main.swift" -o "$work/t" 2>&1 | grep -v "^$" || true
[[ -x "$work/t" ]] || fail "the shipped source did not compile"
"$work/t" || fail "assertions failed against the shipped source"

mutate() {
  local why="$1" expr="$2"
  cp "$SRC" "$work/m.swift"
  perl -0pi -e "$expr" "$work/m.swift"
  cmp -s "$SRC" "$work/m.swift" && fail "mutation matched nothing: $why"
  xcrun swiftc -O "$work/m.swift" "$work/main.swift" -o "$work/m" >/dev/null 2>&1 || fail "mutation did not compile: $why"
  if "$work/m" >/dev/null 2>&1; then fail "mutation SURVIVED — $why"; fi
  print "  ok   catches  $why"
}
mutate "one address for the token, another for the network" 's/\(token\.map\(door\.takes\.has\) \?\? true\) &&/(token.map(door.takes.has) ?? true) ||/'
mutate "the network is not asked of the address" 's/ && \(network\.map\(door\.answersTo\.contains\) \?\? true\)//'
mutate "Ethereum lights an address only Railgun pays" 's/case \.railgun: \[Self\.railgunAccount\]/case .railgun: on/'
mutate "Ethereum lights an address only Tacit pays" 's/case \.tacit: \[Self\.tacitAccount\]/case .tacit: on/'
mutate "an address any wallet pays answers Tacit" 's/case \.anyWallet, \.aztec, \.starfish: on/case .anyWallet, .aztec, .starfish: on + [Self.tacitAccount]/'
mutate "the address given is the first, whoever pays it" 's/return made\.first\(where: \\\.anyWallet\) \?\? made\.first \?\? fitting\.first/return fitting.first/'
mutate "an address still to be made is given over one that stands" 's/made = fitting\.filter \{ !\$0\.toMake \}/made = fitting/'
mutate "a dark card names a network no wallet can pay it on" 's/taking\.filter \{ !\$0\.accountOnly \}\.flatMap/taking.flatMap/'
mutate "Aztec is paid from any wallet"        's/static let aztec = Door\(from: \.aztec/static let aztec = Door(from: .anyWallet/'
mutate "Railgun is paid from any wallet"      's/static let railgun = Door\(from: \.railgun/static let railgun = Door(from: .anyWallet/'
mutate "Tacit's pool address takes TAC"       's/static let tacitDeposit = Door\(from: \.anyWallet, takes: \.tokens\(\["ETH"\]\)\)/static let tacitDeposit = Door(from: .anyWallet, takes: .tokens(["ETH", "TAC"]))/'
mutate "Tacit's TAC is paid from any wallet"  's/static var tacit: Door \{ Door\(from: \.tacit,/static var tacit: Door { Door(from: .anyWallet,/'
mutate "any wallet is said of a card that only takes its own" 's/func who\(_ doors: \[Door\]\) -> From\? \{ door\(doors\)\?\.from \}/func who(_ doors: [Door]) -> From? { door(doors) == nil ? nil : .anyWallet }/'
mutate "who can pay is read off an address that does not fit" 's/let fitting = doors\.filter\(fits\), made/let fitting = doors, made/'
mutate "a card speaks with nothing asked"     's/guard !isEmpty else \{ return nil \}\n        let fitting/let fitting/'
mutate "Aztec's WETH is not ETH"              's/ \|\| \(asked == "ETH" && held\.contains\("WETH"\)\)//'
mutate "ETH is taken for WETH"                's/\(asked == "ETH" && held\.contains\("WETH"\)\)/(asked == "ETH" \&\& held.contains("WETH")) || (asked == "WETH" \&\& held.contains("ETH"))/'
mutate "a symbol's case decides"              's/let asked = symbol\.uppercased\(\)/let asked = symbol/'
mutate "a named list takes anything"          's/return held\.contains\(asked\) \|\|/return true ||/'
mutate "a mark no card answers is offered"    's/tokens\.filter \{ symbol in places\.contains \{ ReceiveAsk\(token: symbol\)\.answers\(\$0\) \} \}/tokens/'
mutate "a token keeps a network no card takes it on" 's/network: live\(token: symbol, places\) \? network : nil/network: network/'
mutate "a network keeps a token no card takes there" 's/token: live\(network: name, places\) \? token : nil/token: token/'

mutate "a dark card names tokens while it takes the one asked" 's/if taking\.isEmpty \{/if !taking.isEmpty {/'
mutate "a dark card names every network, whatever token was asked" 's/let on = unique\(taking\.filter/let on = unique(doors.filter/'
mutate "a lit card says what it lacks"        's/guard !isEmpty, !answers\(doors\) else \{ return nil \}/guard !isEmpty else { return nil }/'
mutate "a card opens while others are lit"    's/return lit\.count == 1 \? lit\[0\]\.id : nil/return lit.first?.id/'
mutate "a card opens with nothing asked"      's/guard !isEmpty else \{ return nil \}\n        let lit/let lit/'
mutate "your tokens do not lead the list"     's/return yours \+ offered\.filter \{ !yours\.contains\(\$0\) \}/return offered/'
mutate "a held token no card takes is offered" 's/if let known = offered\.first\(where: \{ \$0\.uppercased\(\) == symbol\.uppercased\(\) \}\), !out\.contains\(known\) \{ out\.append\(known\) \}/if !out.contains(symbol) { out.append(symbol) }/'
mutate "taking a token back takes the network" 's/token \? ReceiveAsk\(token: nil, network: network\)/token ? ReceiveAsk()/'
mutate "a kept pick loses its network"         's/network: parts\[1\]\.isEmpty \? nil : parts\[1\]\)/network: nil)/'
mutate "a kept pick no card answers still stands" 's/if isEmpty \|\| places\.contains\(where: answers\) \{ return self \}/return self/'
mutate "a kept token no card takes still stands" 's/!token\.isEmpty && places\.contains\(where: token\.answers\) \? token : ReceiveAsk\(\)/token/'
mutate "a typed token keeps the case typed"   's/tokens\.first \{ \$0\.uppercased\(\) == word\.uppercased\(\) \} \?\? word\.uppercased\(\)/word/'
mutate "a typed sentence is asked as a token" 's/, word\.count <= 12, word\.allSatisfy\(\{ \$0\.isLetter \|\| \$0\.isNumber \|\| \$0 == "\."\ \}\)//'

# The use.
use() { grep -qF -- "$2" "$1" || fail "$3"; }
use "$PLACES" '.receiveAnswers(HomeReceive.shared.ask, Self.doors(id), of: id, turn: n)
                        .modifier(HomeCardTurn(place: n, back: true))' "Home's private cards are not lit by what was asked"
use "$PLACES" 'card(id, ids: order, shared: shared, position: at(id))
                            .receiveAnswers(HomeReceive.shared.ask, Self.doors(id), of: id, turn: n)' "the page's private cards are not lit by what was asked"
use "$PLACES" 'groups(order: order, shared: shared, at: at, privateShown: privateShown)' "Receive's page lost its cards"
use "$PLACES" 'if asks, let pick = receive.picking {' "the page's pickers open no list"
use "$PLACES" '.onDisappear { receive.ask = ReceiveAsk(); receive.picking = nil }' "a pick on the page outlives it"
# It opens on what was last asked, and nothing more: no card opened, no place picked.
use "$HOME" 'ask = now ? Self.last(Self.places.map(\.doors)) : ReceiveAsk()' "Receive does not open on what was last asked, or keeps asking once the key is up"
use "$HOME" 'if keeps { Self.keep(next) }' "a pick is not kept for the next visit"
use "$HOME" 'guard places.count > 1 else { return ReceiveAsk() }' "a kept pick darkens a single card, which has no pickers to take it back"
use "$HOME" 'return ReceiveAsk(kept: UserDefaults.standard.string(forKey: lastKey) ?? "").standing(places)' "a kept pick no card answers any more is asked all the same"
use "$PLACES" '.onAppear { receive.ask = HomeReceive.last(places.map(\.doors)); receive.picking = nil }' "Receive's page does not open on what was last asked"
[[ $(grep -cF 'HomeReceive.keep(' "$PLACES") == 2 ]] || fail "a pick made or taken back on Receive's page is not kept"
awk '/static func last\(/,/^    }/' "$HOME" | grep -qE 'front|only\(' && fail "a kept pick opens a card or picks a place"
# Money that arrives says so on its card.
use "$CARD" 'if let paid = noticed.last(where: { $0.at > mark.privateSince }) {' "a payment Aztec or Tacit noticed is not said on its card"
grep -qF 'ReceiveArrivals.note(place: "aztec", figure: figure)' Casberi/Casberi/Model/Aztec/AztecAccountStore.swift || fail "Aztec does not tell Receive of a payment"
grep -qF 'ReceiveArrivals.note(place: "tacit"' Casberi/Casberi/Model/TacitAccount.swift || fail "Tacit does not tell Receive of a payment"
use "$PLACES" 'guard shared.wrappedValue == "aztec", !DemoMode.isActive, AztecProver.isAvailable else { return }' "Aztec is read while its card is shut, or in the demo"
[[ $(grep -cF '.receiveAnswers(HomeReceive.shared.ask, Self.doors("public", safeOn: networks.map(\.name)), of: "public", turn: order.count)' "$PLACES") == 2 ]] || fail "Safe's card is not lit by what was asked, on the networks it is good on, on Home and on the page"
use "$PLACES" 'let lit = ask.answers(doors)' "a card is lit by something other than the model"
use "$PLACES" '.environment(\.receiveSays, ask.who(doors).map(ReceiveWords.from))' "a lit card does not say who can pay it"
use "$PLACES" 'case "pools": return ReceivePools.doors' "Privacy Pools is asked about tokens its address does not move in"
use "$PLACES" 'if !tacit.receive.isEmpty, TacitFirstPool.takesDeposits {' "Tacit is lit for a pool address it gives to no one"
use "$PLACES" 'doors.append(.tacitDeposit.on([tacit.receiveNetwork].compactMap { $0 }.filter { !$0.isEmpty }))' "Tacit's pool address answers a network its reading does not name"
use "$PLACES" 'if starfishOffered { doors.append(.starfishOpen(TacitStarfish.order)) }' "Tacit is lit for a Starfish address this account cannot make"
use "$PLACE" 'return [.open(["ETH", "USDC"], on: ["Ethereum", "Base"]), .open(["ETH", "USDG"], on: ["Robinhood"]),' "Privacy Pools' tokens and networks, as asked, left the ones its lines name"
use "$PLACE" '.open(FreshTx.railgunTokens.map(\.symbol), on: ["Ethereum"])]' "the tokens moved into Railgun are asked on a network they are not taken on"
use "$PLACE" 'onHome ? [(on: "Ethereum, Base", tokens: "ETH, USDC"), (on: "Robinhood", tokens: "ETH, USDG")]' "Privacy Pools' lines left the tokens it is asked about"
for door in public railgun aztec tacit tacitETH tacitDeposit starfish; do
  use "$WORDS" "ReceiveAsk.Door.$door.takes.words" "Receive's Takes line for $door is written apart from what the questions ask"
done
use "$WORDS" 'case .pools: String(localized: "From any wallet or exchange")' "Privacy Pools' card and its question disagree on who can pay it"
use "$WORDS" 'case .public: String(localized: "From any wallet or exchange")' "Safe's card and its question disagree on who can pay it"
use "$WORDS" 'case .anyWallet: String(localized: "From any wallet or exchange")' "a lit card and a card at rest disagree on who can pay it"
use "$WORDS" 'case .aztec: String(localized: "From Aztec only")' "Aztec's card and its question disagree on who can pay it"
use "$WORDS" 'case .railgun: String(localized: "From Railgun only")' "Railgun's card and its question disagree on who can pay it"
use "$PLACES" 'if let one, let asked, ReceivePools.intoRailgun(asked) { return [ReceiveWords.paidBy(.anyWallet, on: ReceiveAsk.Door.ethereum)] + one }' "a token moved into Railgun is given Privacy Pools' minimum, time and yield"
use "$CARD" 'private var copies: Bool { copy != nil && (open || !dark) }' "a shut card that does not answer still offers its Copy"
use "$CARD" 'guard open else { return news?.words ?? (ready == nil ? nil : least.map { String(localized: "At least \($0)") }) ?? "" }' "a shut card says more than its name and the least it takes"
use "$CARD" 'return copied ? tail ?? "" : ""' "an open card's head says more than its name, under some names and beside others"
use "$CARD" 'if open, dark, let lacks {' "a dark card, open, does not say what it would take"
use "$WORDS" 'Fact(label: String(localized: "From"), value: from == .anyWallet && !networks.isEmpty' "an open card does not say who can pay it"
use "$PLACES" '.environment(\.receiveDark, !lit)' "a card is not told it went dark"
for who in anyWallet aztec railgun tacit starfish; do
  grep -qE "case \.$who: String\(localized: \"From " "$WORDS" || fail "who can pay ($who) has no words"
done
use "$HOME" 'ask = ReceiveAsk()' "what was asked outlives Receive"
use "$HOME" 'var asks: Bool { on && Self.places.count > 1 }' "the pickers stand over a single card, which has nothing to tell apart"
use "$HOME" 'let stands = receive.asks' "the pickers stand whether or not there is a card to tell apart"
use "$HOME" 'if let one = next.only(Self.places) { front = one }' "the one card left lit does not open"
use "$HOME" 'if picking != nil {' "back leaves Receive while a list is open"
grep -qF 'if HomeReceive.shared.picking != nil, !HomeReceive.shared.on {' Casberi/Casberi/Screens/MoveDeck.swift || fail "back leaves Receive's page while a list is open"
grep -A8 'func stays() {' "$HOME" | grep -qF 'ask = ReceiveAsk()' || fail "a pick outlives the view it was made in, where no picker can take it back"
use "$HOLD" '.modifier(HomeReceivePicks())' "the pickers left the balance's place on Home"
use "$HOLD" 'if HomeReceive.shared.on, let pick = HomeReceive.shared.picking {' "a picker's list does not stand in the cards' place"
use "$PICK" 'MovePadSide(word: String(localized: "Token")' "Token is not asked in Send's bubble"
use "$PICK" 'MovePadSide(word: String(localized: "Network")' "Network is not asked in Send's bubble"
use "$PICK" 'choose(ask.picking(token: symbol, doors))' "a token row asks outside the model"
use "$PICK" 'choose(ask.picking(network: name, doors))' "a network row asks outside the model"
use "$PICK" 'places.filter { asked.answers($0.doors) }.map { ReceivePlaces.name($0.id) }' "a row's marks are not the places that answer it"
use "$PICK" '.opacity(takers.contains(name) ? 1 : 0)' "a place has no column of its own down the list"
use "$PICK" 'ReceiveAsk.offered(doors, first: held)' "your tokens do not lead the token list"
use "$PICK" 'ask.token ?? String(localized: "Any token")' "an unpicked Token reads as a field to fill"
use "$PICK" 'ask.network ?? String(localized: "Any network")' "an unpicked Network reads as a field to fill"
use "$PICK" 'clear(which)' "a pick cannot be taken back at its bubble"
use "$HOME" 'ReceivePlaces.shown(.all).map { (id: $0, doors: ReceivePlaces.doors($0)) }' "a view narrows Receive, and the card that takes it is a view away"
use "$HOLD" '.opacity(HomeReceive.shared.on ? 0 : 1)' "the view keys stand over Receive, where they can only hide a card"
use "$HOLD" '.allowsHitTesting(!HomeReceive.shared.on)' "the view keys can be pressed on Receive"
use "$PLACES" 'if apart { MoveGroupWord(String(localized: "Private")).modifier(HomeTurnWord()) }' "Receive on Home does not name its private group"
use "$PLACES" 'MoveGroupWord(String(localized: "Public"))' "the space over Safe says nothing"
# The turn is one move: the keys go once, and no row leaves while the cards grow.
use "$HOLD" '.modifier(HomeTurnSeat(seated: !seated))' "the cards turning away still hold the stack's height, so the keys cut at the end"
use "$HOME" 'if now { seated = true; hushed = true }' "the keys wait for the turn to end before they travel"
use "$HOME" 'withAnimation(DS.Motion.standard) { alone = false; hushed = false }' "the thread comes back before the keys are in place"
grep -qF 'if !homeBare, merged, !HomeReceive.shared.alone {' Casberi/Casberi/Screens/FeedScreen+HomeHead.swift || fail "the thread's rows leave as the cards turn, and the page rises and drops"
use "$PLACE" 'String(localized: "\(tokens) on \("Ethereum")")), into Railgun")' "Privacy Pools counts the tokens it moves into Railgun, not names them"
! grep -qF 'more")' "$WORDS" || fail "a card counts the tokens it takes (\"and 4 more\"), which names none of them"
use "$HOME" 'let next: HoldingsLens = now ? .all : (from ?? was)' "Receive opens on one view's cards, not every place"
use "$HOME" 'fold.turn(to: .all)' "Receive pressed in Private or Public stays in that view"
use "$HOLD" 'stamp: HomeReceive.shared.asks ? nil : homeLipStamp' "the balance's stamp shows behind Receive's pickers"
use "$PICK" 'ReceiveAsk.symbol(typed: typed)' "a typed token is asked as typed"
use "$PLACES" '.environment(\.receiveLacks, ask.lacks(doors).map { ReceiveWords.lacks($0, asked: ask.token) })' "a dark card does not say what it would take"
use "$PLACES" '.environment(\.receiveAsked, lit ? ReceiveWords.asked(ask) : nil)' "a card that does not answer is shared as if it did"
use "$CARD" 'return ReceiveWords.shared(address, asked: asked, least: least)' "Share sends the address without what was asked"
use "$CARD" 'ShareLink(item: ReceiveWords.shared(address, asked: asked, least: least))' "a long press shares the address without what was asked"
use "$WORDS" 'return (least.map { String(localized: "\(asked), at least \($0)") } ?? asked) + ": \(address)"' "what is shared drops the token, the network or the least it takes"
use "$PLACES" 'copied: copied == "pools", least: poolsLeast, later: later)' "Privacy Pools is shared without its minimum, and less is never moved in"
# Tacit gives the address that answers, in its Copy, its Share and its lines.
use "$PLACES" 'let door = HomeReceive.shared.ask.door(Self.doors("tacit"))' "Tacit's Copy is not the address that answers what was asked"
use "$PLACES" 'copy: byID ? id.map { id in { copyID(id) } } : given.map { item in { copyTacit(item) } },' "Tacit's Copy gives an address other than the one its card names"
use "$PLACES" 'case .anyWallet: return door.toMake ? nil : .tacitDeposit' "an address Starfish has not made is copied as the one that takes ETH alone"
use "$PLACE" 'return ReceiveWords.facts(head, networks: "", poolsTakes: [], pools: .demo,' "Tacit's lines are another address's than its Copy gives"
use "$PLACES" '.task(id: shared.wrappedValue == "pools" ? FreshReceive.shared.entries.filter { $0.state == .waiting }.count : -1) {' "Privacy Pools shares an address money has already reached"
# How soon, on a lit card, once both are asked.
use "$PLACES" 'guard let token = ask.token, ask.network != nil, let door = ask.door(doors) else { return nil }' "a card says how soon before it stands for one address"
use "$PLACES" '.environment(\.receiveSoon, ReceivePlaces.soon(id, ask, doors))' "a lit card does not say how soon"
use "$PLACES" 'case "pools": return ReceivePools.intoRailgun(token) ? nil : ReceiveWords.soon(.pools)' "a token moved into Railgun is given Privacy Pools' wait"
use "$WORDS" 'case .railgun, .tacit, .tacitETH, .starfish: return nil' "a wait nobody timed is said"
use "$CARD" 'private var ready: String? { open || dark || copied || news != nil ? nil : soon }' "how soon is said on a dark card, or over its news"
# Any wallet names its networks.
use "$WORDS" '? String(localized: "Any wallet or exchange on \(networks)") : who(from))' "any wallet is said without its networks, which read as any chain"
use "$PLACES" 'address: DemoMode.isActive ? nil : aztec' "a demo address can be shared"
use "$PLACES" 'address: DemoMode.isActive ? nil : railgunAddress' "a demo address can be shared"
grep -qiE '"[^"]*\b(best|recommend)' "$PICK" && fail "Receive's pickers rank a place"
print "  ok   the cards are lit by this model, and a dark card gives up its Copy"
