#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# A money row's name fits its one line, compiled AS SHIPPED:
# `Model/WalletRowWords.swift` is Foundation-only, so this compiles it whole
# beside `TitleSeam`.
#
# Every failure reads as a cut row or a wrong word:
#   • "Swapped 0.0136 ETH → 32.55 USDC on…" — the sentence drawn as the name;
#     the row reads "ETH → USDC", the verb left to the lead's glyph (
#     amending the verb-first rule), amounts and venue on the line
#   • "Received 5.214713 USDC privately on Aztec" — an own act's sentence as
#     the name; the place is the name, the signed amount on the right, the
#     glyph the verb; an approval names who holds the key
#   • a swap's venue lost, or its verb gone from VoiceOver
#   • "1 of 2 signatures collected on deposit e t h" — the count as the name,
#     the act split on every capital
#   • "Fully signed" as a name, with the act cut on the line
#   • a title in another shape rewritten (a transfer, a deposit, a closing row)
# and the drift that no build sees: the bridges rewording the sentences this
# reads, or the row no longer reading the rule.
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/WalletRowWords.swift"
MARK="Casberi/Casberi/Model/WalletActionMark.swift"
SEAM="Casberi/Casberi/Model/TitleSeam.swift"
SAFE="Casberi/Casberi/Model/SafeBridge.swift"
INGEST="Casberi/Casberi/Model/WalletIngest.swift"
SOL="Casberi/Casberi/Model/SolanaActivity.swift"
ROWS="Casberi/Casberi/Screens/ShapedRows.swift"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }

cat > "$work/main.swift" <<'SWIFT'
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { print("  ✗ \(what)"); failures += 1 }
}
typealias W = WalletRowWords.Words

// A swap: the pair is the name, its verb left to the lead's two-way arrow
// and kept for VoiceOver, the amounts and venue on the line.
check(WalletRowWords.read("Swapped 0.0136 ETH → 32.55 USDC on Uniswap")
      == W(name: "ETH → USDC", figure: "32.55 USDC", clause: "Swapped on Uniswap · 0.0136 ETH",
           spoken: "Swapped 0.0136 ETH for 32.55 USDC on Uniswap", stayed: true, act: .exchanged),
      "an EVM swap names the pair, the verb, venue and what went on the line, what came in on the right, grey")
check(WalletRowWords.read("Swapped 1,240 USDC → 0.4962 ETH on Uniswap")?.clause == "Swapped on Uniswap · 1,240 USDC",
      "a grouped amount stays whole")
check(WalletRowWords.read("Swapped 0.5 ETH → 1,240 USDC")
      == W(name: "ETH → USDC", figure: "1,240 USDC", clause: "Swapped · 0.5 ETH", spoken: "Swapped 0.5 ETH for 1,240 USDC",
           stayed: true, act: .exchanged),
      "no venue: the verb and what went on the line")
check(WalletRowWords.read("Swapped ETH → USDC")
      == W(name: "ETH → USDC", clause: "Swapped", spoken: "Swapped ETH for USDC", stayed: true, act: .exchanged),
      "bare symbols: the verb alone on the line")
check(WalletRowWords.read("Swapped 2 SOL → 310 USDC on Jupiter")
      == W(name: "SOL → USDC", figure: "310 USDC", clause: "Swapped on Jupiter · 2 SOL", spoken: "Swapped 2 SOL for 310 USDC on Jupiter",
           stayed: true, act: .exchanged),
      "a Solana swap reads the same")
check(WalletRowWords.read("Swapped 0.05 ETH → 160 ÚЅDС")?.name == "ETH → ÚЅDС",
      "a look-alike symbol is drawn as it is; the row's flag picks the ink")
check(WalletRowWords.read("Swapped 0.5 ETH → 1,240 USDC — on Base")
      == W(name: "ETH → USDC", figure: "1,240 USDC", clause: "Swapped · 0.5 ETH", qualifier: "on Base",
           spoken: "Swapped 0.5 ETH for 1,240 USDC", stayed: true, act: .exchanged),
      "a seam after a swap rides as the qualifier")
check(WalletRowWords.read("Swapped 0.5 ETH → 1,240 USDC")?.name.hasPrefix("Swapped ") == false,
      "the drawn name leaves its verb to the glyph")

// An own act: the verb is the lead's glyph, where or who the
// name, the amount on the right, signed only when it left you or came in.
check(WalletRowWords.read("Received 5.214713 USDC privately on Aztec")
      == W(name: "Aztec", figure: "+5.214713 USDC", clause: "Received privately",
           spoken: "Received 5.214713 USDC privately on Aztec", act: .received, received: true),
      "a private receive names where it landed, privately on the line, the amount in")
// Railgun's and Privacy Pools' own rows (2026-11-27): the place is the name.
check(WalletRowWords.read("Received 8 USDC from Railgun")?.name == "Railgun"
      && WalletRowWords.read("Received 8 USDC from Railgun")?.act == .received,
      "Railgun's unshield row: the received glyph, Railgun, the amount")
check(WalletRowWords.read("Shielded 10 USDC into Railgun")?.act == .deposited
      && WalletRowWords.read("Shielded 10 USDC into Railgun")?.name == "Public → Railgun"
      && WalletRowWords.read("Shielded 10 USDC into Railgun")?.clause == "Made private",
      "Railgun's shield row: the deposit glyph, Public → Railgun, made private")
check(WalletRowWords.read("Put 0.01 ETH into Privacy Pools")?.name == "Public → Privacy Pools"
      && WalletRowWords.read("Put 0.01 ETH into Privacy Pools")?.figure == "0.01 ETH",
      "Privacy Pools' deposit row is the pair, the amount unsigned: still yours")
check(WalletRowWords.read("Reclaimed 0.01 ETH from Privacy Pools")?.name == "Privacy Pools → Public",
      "a reclaim is the pair the other way")
check(WalletRowWords.read("Reclaimed 0.01 ETH from Privacy Pools")?.act == .withdrew,
      "Privacy Pools' reclaim row: the withdraw glyph")
check(WalletRowWords.read("Received 0.4 ETH from vitalik.eth")
      == W(name: "vitalik.eth", figure: "+0.4 ETH", clause: "Received", spoken: "Received 0.4 ETH from vitalik.eth",
           act: .received, received: true),
      "a receive names who it came from")
check(WalletRowWords.read("Sent 1,200 USDC to payroll.eth")
      == W(name: "payroll.eth", figure: "−1,200 USDC", clause: "Sent", spoken: "Sent 1,200 USDC to payroll.eth", act: .sent),
      "a send names who it went to, the amount out in the primary ink")
check(WalletRowWords.read("Sent 1.1 DAI privately on Starfish")
      == W(name: "DAI", figure: "−1.1 DAI", clause: "Sent privately",
           spoken: "Sent 1.1 DAI privately on Starfish", act: .sent, nameIsAsset: true),
      "a private send out of Starfish keeps the place out of the figure")
check(WalletRowWords.read("Sent 0.1 DAI from Starfish to ...6a66")
      == W(name: "...6a66", figure: "−0.1 DAI", clause: "Sent",
           spoken: "Sent 0.1 DAI from Starfish to ...6a66", act: .sent),
      "a send from a place to an address keeps the place out of the figure")
// A private move's sentence, read into the same three slots.
check(WalletRowWords.hidden("0.05 USDC to Rehearsal Aztec on Aztec")
      == W(name: "Rehearsal Aztec", figure: "−0.05 USDC", clause: "Sent privately · Aztec",
           spoken: "0.05 USDC to Rehearsal Aztec on Aztec"),
      "a private send names who, says the network on the line, the amount out")
check(WalletRowWords.hidden("1 USDC to Privacy Pools")
      == W(name: "Public → Privacy Pools", figure: "1 USDC", clause: "Made private",
           spoken: "1 USDC to Privacy Pools", stayed: true),
      "money made private is a move between your own places")
check(WalletRowWords.hidden("0.0004 ETH for 0.612156 USDC in Privacy Pools")
      == W(name: "ETH → USDC", figure: "0.612156 USDC", clause: "Swapped on Privacy Pools · 0.0004 ETH",
           spoken: "0.0004 ETH for 0.612156 USDC in Privacy Pools", stayed: true),
      "a swap inside a private place reads as any swap, under the private eye")
check(WalletRowWords.hidden("Swapped 5 DAI for 0.0022 ETH in Starfish")?.name == "DAI → ETH"
      && WalletRowWords.hidden("Swapped 5 DAI for 0.0022 ETH in Starfish")?.act == nil,
      "Starfish's swap is the pair, and keeps the private eye for its lead")
check(WalletRowWords.hidden("Added 3.538 DAI to Starfish")
      == W(name: "Public → Starfish", figure: "3.538 DAI", clause: "Made private",
           spoken: "Added 3.538 DAI to Starfish", stayed: true),
      "money added to Starfish was made private")
check(WalletRowWords.hidden("Added 0.00288 ETH to TAC/ETH")
      == W(name: "TAC/ETH", figure: "0.00288 ETH", clause: "Added",
           spoken: "Added 0.00288 ETH to TAC/ETH", stayed: true),
      "money added to a pool names the pool")
check(WalletRowWords.hidden("Moved 3.427 TAC into Starfish")
      == W(name: "Starfish", figure: "3.427 TAC", clause: "Moved",
           spoken: "Moved 3.427 TAC into Starfish", stayed: true),
      "a move between two private places names where it went")
check(WalletRowWords.hidden("Took 5 DAI out of Starfish as USDC")
      == W(name: "Starfish → Public", figure: "5 DAI", clause: "Made public",
           spoken: "Took 5 DAI out of Starfish as USDC", stayed: true),
      "money taken out of Starfish was made public")
check(WalletRowWords.hidden("Took about 0.0036 ETH out of the Tide Pool") == nil,
      "an estimate keeps its sentence: the right never states one as a figure")
check(WalletRowWords.hidden("Combined your DAI in Starfish") == nil
      && WalletRowWords.hidden("Your DAI link can be claimed") == nil,
      "a title with no amount to name keeps its sentence")
check(WalletRowWords.read("Added 3.538 DAI to Starfish") == nil,
      "only a row the private places wrote is asked: the general read leaves these words alone")
check(WalletRowWords.read("Deposited 0.5 ETH into Aave")
      == W(name: "Aave", figure: "0.5 ETH", clause: "Deposited", spoken: "Deposited 0.5 ETH into Aave", stayed: true, act: .deposited),
      "a deposit names where it went, the amount unsigned: still yours")
check(WalletRowWords.read("Deposited 132.23 AZTEC")
      == W(name: "AZTEC", figure: "132.23 AZTEC", clause: "Deposited", spoken: "Deposited 132.23 AZTEC", stayed: true, act: .deposited,
           nameIsAsset: true),
      "no venue: the asset is the name")
check(WalletRowWords.read("Withdrew 2 ETH from Morpho")
      == W(name: "Morpho", figure: "2 ETH", clause: "Withdrew", spoken: "Withdrew 2 ETH from Morpho", stayed: true, act: .withdrew),
      "a withdrawal names where it came back from")
check(WalletRowWords.read("Burned 121.18 stAZTEC")
      == W(name: "stAZTEC", figure: "−121.18 stAZTEC", clause: "Burned", spoken: "Burned 121.18 stAZTEC", act: .burned,
           nameIsAsset: true),
      "a burn names the asset, the amount gone")
check(WalletRowWords.read("Burned an NFT")
      == W(name: "NFT", clause: "Burned", spoken: "Burned an NFT", act: .burned),
      "a burn with no amount names the thing")
check(WalletRowWords.read("Minted 40 OP on Optimism")?.figure == "+40 OP",
      "a mint is money in")
check(WalletRowWords.acted("Sent · £820.00 → €961.00 · Rent") == nil
      && WalletRowWords.acted("Received · €50.00") == nil,
      "a Wise stage is not an act: the move row keeps its words")
check(WalletRowWords.acted("Received $12,000 (12,000 USDC) from Acme Labs")?.name == "Acme Labs",
      "a dollar amount with no token amount still names who it came from")
check(WalletRowWords.acted("Sent ETH") == nil, "nothing to name: the sentence stays")
check(WalletRowWords.read("Approved …187a to spend 132.23 AZTEC")
      == W(name: "…187a", figure: "132.23 AZTEC", spoken: "Approved …187a to spend 132.23 AZTEC",
           stayed: true, act: .granted),
      "an approval names who holds the key, what it opens on the right, unsigned")
check(WalletRowWords.read("Approved Uniswap to spend unlimited USDC through Permit2")
      == W(name: "Uniswap", figure: "Unlimited USDC", clause: "Through Permit2",
           spoken: "Approved Uniswap to spend unlimited USDC through Permit2", stayed: true, act: .granted),
      "an unlimited grant says so on the right, Permit2 on the line")
check(WalletRowWords.read("Approved OpenSea to manage all Doodles")?.figure == "All Doodles",
      "a collection grant opens all of it")
check(WalletRowWords.read("Revoked 1inch's USDC approval")
      == W(name: "1inch", clause: "USDC", spoken: "Revoked 1inch's USDC approval", act: .revoked),
      "a revoke names who lost the key")
check(WalletRowWords.read("Revoked OpenSea's access to all Doodles")?.clause == "All Doodles",
      "a collection revoke")

// A Wise row: the reference is the name, the stage and amounts
// the line, the pounds out on the right; "Needs attention · " stays for the
// Needs-you trim.
check(WalletRowWords.read("Sending · £120.00 → €141.00 · Invoice 204")
      == W(name: "Invoice 204", figure: "−£120.00", clause: "Sending · €141.00 arrives",
           spoken: "Sending · £120.00 → €141.00 · Invoice 204", waits: true),
      "a Wise send is named by its reference, the line what arrives, the pounds said once")
check(WalletRowWords.read("Sent · £820 → €961 · Rent")?.clause == "Sent · €961 arrived",
      "a sent conversion says what arrived")
check(WalletRowWords.read("Sent · £50.00")
      == W(name: "Wise", figure: "−£50.00", clause: "Sent", spoken: "Sent · £50.00"),
      "no reference: Wise names it; one currency, the figure says it")
check(WalletRowWords.read("Returned · £300 → €351")
      == W(name: "Wise", figure: "+£300", clause: "Came back · €351", spoken: "Returned · £300 → €351", received: true),
      "a return came back in")

// A buy is a swap from money; a refill is Bitrefill's; a name is the name.
check(WalletRowWords.read("Bought 25 USDC with Venmo on Peer")
      == W(name: "Venmo → USDC", figure: "25 USDC", clause: "Bought on Peer",
           spoken: "Bought 25 USDC with Venmo on Peer", stayed: true, act: .exchanged),
      "a Peer buy is the pair, the venue on the line")
check(WalletRowWords.read("Bought SOL")?.name == "Cash → SOL", "a bare buy is from cash")
check(WalletRowWords.read("Bought crypto on Peer") == nil, "nothing named: the sentence stays")
check(WalletRowWords.read("Balance refill · €100 in bitcoin")
      == W(name: "Bitrefill", figure: "−€100", clause: "Balance refill · in bitcoin",
           spoken: "Balance refill · €100 in bitcoin", spent: true),
      "a refill is Bitrefill's, the money out")
check(WalletRowWords.read("uma.eth was registered — it expires Nov 2027")
      == W(name: "uma.eth", clause: "Registered · until Nov 2027", spoken: "uma.eth was registered — it expires Nov 2027"),
      "a registration names the name")
check(WalletRowWords.read("Needs attention · £200.00 → €235.00 · Deposit")?.name == "Needs attention · £200.00 → €235.00",
      "a stuck transfer keeps the seam the Needs-you trim reads")
check(WalletRowWords.read("Sending · love") == nil, "a word is not an amount")

// A Safe row: the act is the name, the count the line.
check(WalletRowWords.read("1 of 2 signatures collected on deposit ETH — your signature is needed")
      == W(name: "Deposit ETH", clause: "1 of 2 signed", qualifier: "your signature is needed"),
      "a Safe row names the act, counts on the line, keeps the clause for the Needs-you trim")
check(WalletRowWords.read("2 of 3 signatures collected on a transfer of 1,500 USDC to payroll.eth — waiting on others")
      == W(name: "Transfer of 1,500 USDC to payroll.eth", clause: "2 of 3 signed", qualifier: "waiting on others"),
      "the article goes, the first letter stands up")
check(WalletRowWords.read("1 of 3 signatures collected on an approval for Uniswap to spend 2,000 USDC")
      == W(name: "Approval for Uniswap to spend 2,000 USDC", clause: "1 of 3 signed"),
      "'an' goes too; no seam, no qualifier")
check(WalletRowWords.read("2 of 3 signatures collected on “Supply 2 WETH as collateral”")
      == W(name: "“Supply 2 WETH as collateral”", clause: "2 of 3 signed"),
      "a quoted act is left as written")
check(WalletRowWords.read("Fully signed — a batch of 3 transfers is ready to execute")
      == W(name: "Batch of 3 transfers", clause: "Fully signed · ready to execute"),
      "a fully signed row names the act")
check(WalletRowWords.read("Fully signed — a rejection is behind 2 earlier transactions")
      == W(name: "Rejection", clause: "Fully signed · behind 2 earlier transactions"),
      "a blocked row says what it is behind")

// A move between your own accounts: the accounts as the name,
// the amount on the right, unsigned.
check(WalletRowWords.read("Moved 0.0002 ETH · accountless.eth → You")
      == W(name: "accountless.eth → You", figure: "0.0002 ETH", clause: "Moved", stayed: true),
      "a move names the two accounts, the amount on the right")
check(WalletRowWords.read("Moved 14.22 DAI · You → Cold")
      == W(name: "You → Cold", figure: "14.22 DAI", clause: "Moved", stayed: true),
      "either direction reads the same")
check(WalletRowWords.read("Moved ETH · Main → Cold")
      == W(name: "Main → Cold", clause: "Moved · ETH", stayed: true),
      "no amount: the symbol goes on the line")
check(WalletRowWords.read("Moved to Archive")  == nil, "a Moved with no accounts is left alone")

// A card's row says its amount once: the card is the name, the
// sentence's figure stands on the right in the primary ink.
check(WalletRowWords.read("Spent $12.40 with MetaMask Card")
      == W(name: "MetaMask Card", figure: "−$12.40", spoken: "Spent $12.40 with MetaMask Card", spent: true),
      "a card spend names the card, the figure on the right")
check(WalletRowWords.read("Spent $4.20 with ether.fi Cash — on credit")
      == W(name: "ether.fi Cash", figure: "−$4.20", qualifier: "on credit",
           spoken: "Spent $4.20 with ether.fi Cash", spent: true),
      "the seam rides as the qualifier")
check(WalletRowWords.read("Settled $246.31 of card spending")
      == W(name: "Card spending", figure: "−$246.31", spoken: "Settled $246.31 of card spending", spent: true),
      "a settlement names what it settled")
check(WalletRowWords.read("Spent with care") == nil, "no figure, no rewrite")
check(WalletRowWords.read("Spent a lot with Visa") == nil, "a word is not a figure")

// Anything else is nil: the row keeps its seam.
for other in ["Staked 1 ETH with Lido", "Claimed 12 OP from Optimism", "Wrapped 0.5 ETH",
              "Executed after 2h — a transfer went through",
              "Replaced — a transfer never executed; a rival transaction went through at the same nonce instead",
              "Fully signed", "x of y signatures collected on z", "Swapped nothing",
              "Approved Uniswap", "Revoked everything", "Rent — Needs attention · later"] {
    check(WalletRowWords.read(other) == nil, "left alone: \(other)")
}

// An ABI method as words, a run of capitals kept whole.
let methods = ["multiSend": "multi send", "changeThreshold": "change threshold",
               "depositETH": "deposit ETH", "swapExactETHForTokens": "swap exact ETH for tokens",
               "execTransaction": "exec transaction", "ETH": "ETH", "transfer": "transfer",
               "Deposit": "deposit", "": ""]
for (method, words) in methods {
    check(WalletRowWords.method(method) == words, "\(method) → \(words), not \(WalletRowWords.method(method))")
}

if failures > 0 { print("\(failures) failed"); exit(1) }
SWIFT

swiftc -O -o "$work/t" "$SRC" "$MARK" "$SEAM" "$work/main.swift" 2>"$work/err" || { cat "$work/err"; fail "wallet-row-words did not compile"; }
"$work/t" || fail "wallet-row-words cases failed"

# Mutations: the harness must catch the shipped defects. Each builds a
# mutated copy and expects the cases to FAIL.
mutate() {
    local what="$1" from="$2" to="$3"
    python3 - "$SRC" "$work/mut.swift" "$from" "$to" <<'PY' || { echo STALE; return 1; }
import sys
src, dst, a, b = sys.argv[1:]
s = open(src).read()
assert s.count(a) == 1, f"mutation anchor not found once: {a!r}"
open(dst, "w").write(s.replace(a, b))
PY
    swiftc -O -o "$work/m" "$work/mut.swift" "$MARK" "$SEAM" "$work/main.swift" 2>"$work/merr" || { cat "$work/merr"; fail "mutation '$what' did not compile"; }
    if "$work/m" >/dev/null 2>&1; then fail "mutation '$what' passed — the harness catches nothing there"; fi
}
mutate "split on every capital (the shipped 'deposit e t h')" \
    'let acronym = (prevUpper || nextUpper) && !nextLower' \
    'let acronym = false'
mutate "a swap keeps its sentence" \
    'swap(title) ?? safe(title)' \
    'safe(title)'
mutate "the verb back in the drawn name" \
    'let name = "\(out.symbol) → \(inn.symbol)"' \
    'let name = "Swapped \(out.symbol) for \(inn.symbol)"'
mutate "the amounts back in the name, the row cut again" \
    'let name = "\(out.symbol) → \(inn.symbol)"' \
    'let name = "\(Self.amounted(out)) → \(Self.amounted(inn))"'
mutate "an own act keeps its sentence" \
    '?? registered(title) ?? acted(title)' \
    '?? registered(title)'
mutate "a deposit signed as though it left you" \
    '("Deposited ", " into ", .deposited, "",' \
    '("Deposited ", " into ", .deposited, "−",'
mutate "a private receive loses where it landed" \
    'v.act == .received ? " on " : nil' \
    'nil'
mutate "a send in the received green" \
    'received: v.sign == "+",' \
    'received: true,'
mutate "a Wise stage read as an act (\"· £820 → €961\")" \
    'what.amount != nil || place != nil || v.act == .minted || v.act == .burned' \
    'true'
mutate "an approval loses its key" \
    'spoken: seam.name, stayed: true, act: .granted)' \
    'spoken: seam.name, stayed: true, act: nil)'
mutate "VoiceOver loses the amounts" \
    'spoken: said + (on.map { " on \($0)" } ?? ""),' \
    'spoken: name,'
mutate "the amounts and venue leave the line" \
    '                     clause: clause,' \
    '                     clause: nil,'
mutate "a Wise row keeps its sentence" \
    '?? spent(title) ?? wise(title)' \
    '?? spent(title)'
mutate "a stuck Wise row loses the seam the Needs-you trim reads" \
    'if stage == "Needs attention" {' \
    'if false {'
mutate "a move keeps its sentence" \
    'swap(title) ?? safe(title) ?? moved(title)' \
    'swap(title) ?? safe(title)'
mutate "a move's amount signed and green" \
    '                     stayed: true)' \
    '                     stayed: false)'
mutate "a card spend keeps its sentence and says the amount twice" \
    'swap(title) ?? safe(title) ?? moved(title) ?? spent(title) ?? wise(title)' \
    'swap(title) ?? safe(title) ?? moved(title) ?? wise(title)'
mutate "a card's figure in the received green" \
    '                         spent: true)' \
    '                         spent: false)'
mutate "a spend unsigned again" \
    'figure: figure.hasPrefix("−") || figure.hasPrefix("-") ? figure : "−" + figure,' \
    'figure: figure,'
mutate "a private deposit named as the place alone" \
    'if hidden, v.act == .deposited, let place { name = "\(publicSide) → \(place)" }' \
    ''
mutate "a Wise row named by its stage again" \
    'return Words(name: reference.isEmpty ? "Wise" : reference,' \
    'return Words(name: stage,'
mutate "a buy keeps its sentence" \
    '?? bought(title) ?? refill(title)' \
    '?? refill(title)'
mutate "the article stays" \
    'act = String(act.dropFirst(article.count))' \
    'act = String(act)'

# The shapes this reads are the ones the bridges write.
grep -q 'let head = amount.isEmpty ? "Moved \\(asset)" : "Moved \\(amount) \\(asset)"' "$INGEST" && grep -q 'title = "\\(head) · \\(from) → \\(to)"' "$INGEST" \
    || fail "WalletIngest no longer titles an own move \"Moved <amount> <asset> · <from> → <to>\" — WalletRowWords.moved must follow it"
grep -q 'let head = "Swapped \\(out) → \\(inn)"' "$INGEST" \
    || fail "WalletIngest no longer titles a swap \"Swapped <out> → <in>\" — WalletRowWords.swap must follow it"
grep -q 'venue.map { "\\(head) on \\($0)" }' "$INGEST" \
    || fail "WalletIngest no longer appends the venue as \" on <venue>\""
grep -q 'Story(title: "Swapped \\(a) → \\(b)\\(tail)"' "$SOL" \
    || fail "SolanaActivity no longer titles a swap \"Swapped <out> → <in>\""
grep -q 'Needs attention · \\(amounts)\\(reference)' "Casberi/Casberi/Model/WiseBridge.swift" && grep -q 'Sending · \\(amounts)\\(reference)' "Casberi/Casberi/Model/WiseBridge.swift" \
    || fail "WiseBridge no longer titles a transfer \"<Stage> · <amounts> · <reference>\" — WalletRowWords.wise must follow it"
grep -q 'signatures collected on \\(description)")' "$SAFE" \
    || fail "SafeBridge no longer writes \"N of M signatures collected on <act>\" — WalletRowWords.safe must follow it"
grep -q 'String(localized: "Fully signed — \\(description) is ready to execute")' "$SAFE" \
    || fail "SafeBridge no longer writes \"Fully signed — <act> is ready to execute\""
grep -q 'is behind \\(blocked) earlier transactions")' "$SAFE" \
    || fail "SafeBridge no longer writes \"is behind N earlier transactions\""
grep -q 'WalletRowWords.method(method)' "$SAFE" \
    || fail "SafeBridge.humanize no longer reads WalletRowWords.method — 'deposit e t h' is back"

# The row reads the rule, in the money column only, and draws every slot.
grep -qF '? WalletRowWords.read(titleText) ?? (PrivateMoney.isActivity(thing.sourceRef) ? WalletRowWords.hidden(titleText) : nil)' "$ROWS" \
    || fail "BandRow no longer reads WalletRowWords in the money column"
grep -q 'words.map { (name: $0.name, line: $0.qualifier) } ?? TitleSeam.split(titleText)' "$ROWS" \
    || fail "BandRow no longer takes the words' name and qualifier over the seam"
grep -q 'let lead = \[arrived ?? words?.clause, said\].compactMap { $0 }' "$ROWS" \
    || fail "BandRow no longer leads the line with the words' clause"
grep -q 'if let figure = words?.figure {' "$ROWS" \
    || fail "BandRow no longer draws the words' figure on the right"
grep -q '?? words?.spoken' "$ROWS" \
    || fail "BandRow no longer speaks a swap's verb"
grep -qF 'foregroundStyle(words?.received == true && !thing.hasSecurityFlag("symbol") ? DS.confirmInk' "$ROWS" \
    || fail "BandRow draws money that did not come in in the received green"
grep -q 'moneyColumn ? WalletRowWords.read(titleText)?.act : nil' "$ROWS" && grep -q 'return .act(act)' "$ROWS" \
    || fail "BandRow no longer leads an own act with its glyph — the verb left the name and nothing says it"
grep -qF 'Received \(figure) privately on Aztec' "Casberi/Casberi/Model/PrivateMoney.swift" \
    || fail "PrivateMoney no longer titles a private receive \"Received <figure> privately on Aztec\" — WalletRowWords.acted must follow it"
grep -qF 'Sent \(amount) privately on Starfish' "Casberi/Casberi/Model/TacitStarfish.swift" \
    && grep -qF 'Sent \(amount) from Starfish to \($0)' "Casberi/Casberi/Model/TacitStarfish.swift" \
    || fail "TacitStarfish no longer titles a send \"Sent <amount> privately on Starfish\" or \"Sent <amount> from Starfish to <who>\" — WalletRowWords.acted must follow it"
grep -qF '"\(figure) to \(recipient) on \(network)"' "Casberi/Casberi/Model/PrivateMoney.swift" \
    && grep -qF '"\(paid) for \(got) in Privacy Pools"' "Casberi/Casberi/Model/PrivateMoney.swift" \
    && grep -qF 'static let rowNetworks: Set<String> = ["Aztec", "Ethereum", "Sepolia", "Base"]' "Casberi/Casberi/Model/PrivateMoney.swift" \
    || fail "PrivateMoney no longer titles a private send, a private swap or its networks as WalletRowWords.hidden reads them"
grep -qF '"Added \(amount) to Starfish"' "Casberi/Casberi/Model/TacitStarfish.swift" \
    || fail "TacitStarfish no longer titles money going in \"Added <amount> to Starfish\" — WalletRowWords.hidden must follow it"
grep -qF 'Approved \(spender) to spend \(amount) \(asset)\(via)' "Casberi/Casberi/Model/WalletApprovals.swift" \
    || fail "WalletApprovals no longer titles a grant \"Approved <spender> to spend <amount> <asset>\" — WalletRowWords.granted must follow it"

print "✓ wallet-row-words self-test passed"
