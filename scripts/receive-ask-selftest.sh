#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Receive's questions (Model/ReceiveAsk.swift): "From any wallet" and "Paid in"
# leave the cards that answer lit. A card lit for an address it does not give,
# or for a token only its other address takes, sends money where it is lost,
# and no screen sweep reads which cards are lit. It also asserts the USE: the
# cards are lit by this model, Receive's Takes lines are written from the same
# facts, and Copy stands on the open card alone.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="Casberi/Casberi/Model/ReceiveAsk.swift"
WORDS="Casberi/Casberi/Model/ReceiveWords.swift"
PLACES="Casberi/Casberi/Screens/ReceivePlaces.swift"
PLACE="Casberi/Casberi/Screens/ReceivePlace.swift"
CARD="Casberi/Casberi/Design/ReceiveCard.swift"
HOME="Casberi/Casberi/Screens/HomeReceive.swift"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }

cat > "$work/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias A = ReceiveAsk
let pools = [A.Door.open(["ETH", "USDC", "USDG", "DAI", "USDT", "WBTC", "WETH"])]
let tacit: [A.Door] = [.tacit, .tacitETH, .tacitDeposit]
let railgun = [A.Door.railgun], aztec = [A.Door.aztec], safe = [A.Door.public]
let wallet = A(anyWallet: true)

// Nothing asked, nothing is dark.
check(A().isEmpty && [pools, tacit, railgun, aztec, safe].allSatisfy(A().answers), "nothing asked, every card is lit")
check(!A().answers([]) == false, "a card with no address is not darkened by nothing")

// Who is paying.
check(wallet.answers(pools) && wallet.answers(safe) && wallet.answers(tacit), "any wallet pays Privacy Pools, Safe and Tacit's pool address")
check(!wallet.answers(aztec) && !wallet.answers(railgun), "Aztec and Railgun are paid only from inside")
check(!wallet.answers([.tacit, .tacitETH]), "Tacit without its pool address is paid only from Tacit")

// In what.
check(A(token: "USDC").answers(aztec) && A(token: "usdc").answers(pools) && A(token: "USDC").answers(railgun) && A(token: "USDC").answers(safe), "USDC, any case: Aztec, Privacy Pools, Railgun, Safe")
check(!A(token: "USDC").answers(tacit), "Tacit takes no USDC")
check(A(token: "ETH").answers(aztec), "Aztec's WETH is ETH to whoever pays")
check(!A(token: "WETH").answers([.tacitETH]), "ETH is not WETH the other way")
check(A(token: "LINK").answers(railgun) && A(token: "LINK").answers(safe) && !A(token: "LINK").answers(pools), "a token nobody names: Railgun and Safe alone")

// Together: one address must fit both.
check(!A(anyWallet: true, token: "TAC").answers(tacit), "TAC from any wallet is not Tacit: its TAC address is paid from Tacit, its any-wallet one takes ETH")
check(A(anyWallet: true, token: "ETH").answers(tacit), "ETH from any wallet is Tacit's pool address")
check(A(anyWallet: true, token: "TAC").answers(tacit + [.open(["ETH", "TAC", "DAI", "wstETH"])]), "Starfish's address for any wallet takes TAC")
check(A(anyWallet: true, token: "USDC").answers(pools) && !A(anyWallet: true, token: "USDC").answers(aztec), "USDC from any wallet: Privacy Pools, never Aztec")

// The marks offered.
check(A.offered([aztec]) == ["ETH", "USDC"], "Aztec alone offers ETH and USDC")
check(A.offered([[.tacit, .tacitETH]]) == ["ETH", "TAC"], "Tacit alone offers ETH and TAC")
check(A.offered([safe]) == A.tokens && A.offered([]) == [], "Safe takes them all; no card, no marks")

// The lines Receive writes from the same facts.
check(A.Door.aztec.takes.words == "USDC, WETH" && A.Door.starfish.takes.words == "ETH, TAC, DAI, wstETH", "a list is said as it stands")
check(A.Door.public.takes.words == "Any token" && A.Door.railgun.takes.words == "Ethereum tokens", "Safe and Railgun say what they take")

if failures > 0 { print("\(failures) assertion(s) failed"); exit(1) }
print("  ok   who is lit for any wallet, for a token, and for both")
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
mutate "one address for the payer, another for the token" 's/\(!anyWallet \|\| door\.anyWallet\) &&/(!anyWallet || door.anyWallet) ||/'
mutate "Aztec is lit for any wallet"          's/static let aztec = Door\(anyWallet: false/static let aztec = Door(anyWallet: true/'
mutate "Railgun is lit for any wallet"        's/static let railgun = Door\(anyWallet: false/static let railgun = Door(anyWallet: true/'
mutate "Tacit's pool address takes TAC"       's/static let tacitDeposit = Door\(anyWallet: true, takes: \.tokens\(\["ETH"\]\)\)/static let tacitDeposit = Door(anyWallet: true, takes: .tokens(["ETH", "TAC"]))/'
mutate "Tacit's own address is any wallet's"  's/static let tacit = Door\(anyWallet: false/static let tacit = Door(anyWallet: true/'
mutate "Aztec's WETH is not ETH"              's/ \|\| \(asked == "ETH" && held\.contains\("WETH"\)\)//'
mutate "ETH is taken for WETH"                's/\(asked == "ETH" && held\.contains\("WETH"\)\)/(asked == "ETH" \&\& held.contains("WETH")) || (asked == "WETH" \&\& held.contains("ETH"))/'
mutate "a symbol's case decides"              's/let asked = symbol\.uppercased\(\)/let asked = symbol/'
mutate "a named list takes anything"          's/return held\.contains\(asked\) \|\|/return true ||/'
mutate "a mark no card answers is offered"    's/tokens\.filter \{ symbol in places\.contains \{ ReceiveAsk\(token: symbol\)\.answers\(\$0\) \} \}/tokens/'

# The use.
use() { grep -qF -- "$2" "$1" || fail "$3"; }
use "$PLACES" '.receiveAnswers(HomeReceive.shared.ask.answers(Self.doors(id)))' "Home's private cards are not lit by what was asked"
use "$PLACES" 'HomeReceive.shared.ask.answers(Self.doors("public"))' "Safe's card is not lit by what was asked"
use "$PLACES" 'case "pools": return [.open(ReceivePools.symbols)]' "Privacy Pools is asked about tokens its address does not move in"
use "$PLACES" 'if !tacit.receive.isEmpty, TacitFirstPool.takesDeposits { doors.append(.tacitDeposit) }' "Tacit is lit for a pool address it gives to no one"
use "$PLACES" 'if starfishOffered { doors.append(.open(TacitStarfish.order)) }' "Tacit is lit for a Starfish address this account cannot make"
use "$PLACE" 'onHome ? ["ETH", "USDC", "USDG"] + FreshTx.railgunTokens.map(\.symbol) : ["ETH"]' "Privacy Pools' tokens, as asked, left the ones its lines name"
use "$PLACE" 'onHome ? [.init(label: "Ethereum, Base", value: "ETH, USDC"), .init(label: "Robinhood", value: "ETH, USDG")]' "Privacy Pools' lines left the tokens it is asked about"
for door in public railgun aztec tacit tacitETH tacitDeposit starfish; do
  use "$WORDS" "ReceiveAsk.Door.$door.takes.words" "Receive's Takes line for $door is written apart from what the questions ask"
done
use "$WORDS" 'case .pools: String(localized: "From any wallet")' "Privacy Pools' card and its question disagree on who can pay it"
use "$WORDS" 'case .public: String(localized: "From any wallet")' "Safe's card and its question disagree on who can pay it"
use "$WORDS" 'case .aztec: String(localized: "From Aztec only")' "Aztec's card and its question disagree on who can pay it"
use "$WORDS" 'case .railgun: String(localized: "From Railgun only")' "Railgun's card and its question disagree on who can pay it"
use "$PLACES" 'if let one, let asked, ReceivePools.intoRailgun(asked) { return one }' "a token moved into Railgun is given Privacy Pools' minimum, time and yield"
use "$CARD" 'private var copies: Bool { copy != nil && open }' "Copy stands on a shut card again"
use "$HOME" 'ask = ReceiveAsk()' "what was asked outlives Receive"
grep -q 'if places.count > 1 {' "$HOME" || fail "the questions stand over a single card, which has nothing to tell apart"
grep -qiE '"[^"]*\b(best|recommend)' Casberi/Casberi/Screens/ReceiveAsks.swift && fail "Receive's questions rank a place"
print "  ok   the cards are lit by this model, and Copy is the open card's"
