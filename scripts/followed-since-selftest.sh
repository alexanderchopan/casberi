#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# What a wallet you follow did since you last looked, compiled AS
# SHIPPED: `Model/FollowedSince.swift` is Foundation-only, so this compiles it
# whole beside `WalletRowWords` and `TitleSeam`.
#
# Every failure reads as a calm, wrong line on Following:
#   • "Deposited 480,000 USDC into Morpho" — the amount the row already says
#   • "Settled of card spending" — a money figure dropped as if an amount
#   • one swap named three times, or the fourth move silently lost (no "N more")
#   • "Nothing new" over moves you have not seen, or news over ones you have
#   • a change since you looked read off the wrong sample
# and the drift no build sees: All counting a wallet you follow again, or the
# switch coming back.
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/FollowedSince.swift"
WORDS="Casberi/Casberi/Model/WalletRowWords.swift"
MARK="Casberi/Casberi/Model/WalletActionMark.swift"
SEAM="Casberi/Casberi/Model/TitleSeam.swift"
NEWS="Casberi/Casberi/Model/FollowedNews.swift"
LIVE="Casberi/Casberi/Model/WalletLiveScope.swift"
DERIV="Casberi/Casberi/Screens/FeedScreen+Derivations.swift"
TILES="Casberi/Casberi/Screens/FeedScreen+WalletTiles.swift"
SWITCH="Casberi/Casberi/Screens/WalletWhoseSwitch.swift"
INGEST="Casberi/Casberi/Model/WalletIngest.swift"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }

cat > "$work/main.swift" <<'SWIFT'
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { print("  ✗ \(what)"); failures += 1 }
}
let t0 = Date(timeIntervalSince1970: 1_800_000_000)
func m(_ title: String, _ minutes: Double) -> FollowedSince.Move {
    .init(title: title, at: t0.addingTimeInterval(minutes * 60))
}

// One move each, in a few words.
check(FollowedSince.phrase("Swapped 0.5 ETH → 1,240 USDC on Uniswap") == "Swapped ETH for USDC",
      "a swap is the pair, its amounts left to the row")
check(FollowedSince.phrase("Deposited 480,000 USDC into Morpho") == "Deposited USDC into Morpho",
      "a grouped amount goes")
check(FollowedSince.phrase("Received 0.5 ETH from Mom") == "Received ETH from Mom",
      "a receive keeps who it came from")
check(FollowedSince.phrase("Sent 12 USDC") == "Sent USDC", "a bare send keeps its token")
check(FollowedSince.phrase("Settled $246.31 of card spending") == "Settled $246.31 of card spending",
      "a money figure is the sentence's object and stays")
check(FollowedSince.phrase("Moved 2 ETH · Main → Cold") == "Moved ETH",
      "a move between their own accounts is one phrase")
check(FollowedSince.phrase("Minted CryptoPunks #402") == "Minted CryptoPunks #402",
      "a word after the verb that is not a number stays")
check(FollowedSince.phrase("") == nil, "an empty title says nothing")

// The line: the one thing said, else how many.
check(FollowedSince.line([]) == nil, "nothing since: no line")
check(FollowedSince.line([m("Sent 1 ETH", 1), m("Sent 2 ETH", 2), m("Sent 3 ETH", 3)]) == "Sent ETH",
      "one phrase said once")
check(FollowedSince.line([m("Sent 1 ETH", 1), m("Sent 2 ETH", 2), m("Swapped 1 ETH → 3,000 USDC", 3)]) == "3 moves",
      "different moves: how many, every one counted")

// Since when, in words.
var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "UTC")!
let now = t0
check(FollowedSince.since(now.addingTimeInterval(-3600), now: now, calendar: cal) == "earlier today", "an hour ago is today")
check(FollowedSince.since(now.addingTimeInterval(-86_400), now: now, calendar: cal) == "yesterday", "a day back")
check(FollowedSince.nothingNew(now.addingTimeInterval(-86_400), now: now, calendar: cal) == "Nothing new since yesterday",
      "the quiet line")

// What its money did since you looked.
let s: [(at: Date, usd: Double)] = [(t0, 100), (t0.addingTimeInterval(60), 120), (t0.addingTimeInterval(120), 90)]
check(FollowedSince.change(s, since: t0.addingTimeInterval(30)) == -10, "the newest less the last at or before the look")
check(FollowedSince.change(s, since: t0.addingTimeInterval(-30)) == nil, "no sample before the look: no change")
check(FollowedSince.change(s, since: t0.addingTimeInterval(200)) == nil, "nothing after the look: no change")

// A loan on a wallet you follow is not yours: with nothing picked, positions
// are read for your own account alone.
let spelled = ["0xaa": "me.eth", "0xbb": "0xBB"]
let read = ["0xAA", "0xBB"]
check(WalletLiveScope.own(read, own: nil) { spelled[$0.lowercased()] } == read, "nothing left out: every address is read")
check(WalletLiveScope.own(read, own: ["me.eth"]) { spelled[$0.lowercased()] } == ["0xAA"], "your own account, found by the name it was added under")
check(WalletLiveScope.own(read, own: ["0xbb"]) { _ in nil } == ["0xBB"], "your own account, found by its address")
check(WalletLiveScope.own(read, own: []) { spelled[$0.lowercased()] }.isEmpty, "no account of your own: nothing of a followed wallet is read as yours")
check(WalletLiveScope.acts(read, mine: ["0xAA"], signed: []) == ["0xAA"], "what can spend is listed for your own account, not a wallet you follow")
check(WalletLiveScope.acts(read, mine: ["0xAA"], signed: ["0xbb"]) == ["0xAA", "0xBB"], "and for a Safe you sign for")

if failures > 0 { print("\(failures) failed"); exit(1) }
SWIFT

swiftc -O -o "$work/t" "$SRC" "$WORDS" "$MARK" "$SEAM" "$LIVE" "$work/main.swift" 2>"$work/err" || { cat "$work/err"; fail "followed-since did not compile"; }
"$work/t" || fail "followed-since cases failed"

# A harness that cannot fail certifies nothing: each mutation breaks one rule
# in a copy and expects the cases to FAIL.
mutate() {
    local what="$1" from="$2" to="$3"
    python3 - "$SRC" "$work/mut.swift" "$from" "$to" <<'PY' || { echo STALE; return 1; }
import sys
src, out, a, b = sys.argv[1:]
s = open(src).read()
assert s.count(a) == 1, f"mutation anchor not found once: {a!r}"
open(out, "w").write(s.replace(a, b))
PY
    swiftc -O -o "$work/m" "$work/mut.swift" "$WORDS" "$MARK" "$SEAM" "$LIVE" "$work/main.swift" 2>"$work/merr" || { cat "$work/merr"; fail "mutation '$what' did not compile"; }
    if "$work/m" >/dev/null 2>&1; then fail "mutation '$what' passed — the harness catches nothing there"; fi
}
mutate "the amount stays in the phrase" 'words.remove(at: 1)' '_ = words'
mutate "a money figure dropped (\"Settled of card spending\")" 'CharacterSet(charactersIn: "~≈<>")' 'CharacterSet(charactersIn: "$~≈<>")'
mutate "one thing done three times said as a count" 'Set(said).count == 1' 'said.count == 1'
mutate "repeated moves left out of the count" '\(said.count) moves' '\(Set(said).count) moves'
mutate "the change read off the first sample" 'last(where: { $0.at <= date })' 'first(where: { $0.at <= date })'

# The same for the positions read: broken in a copy, the cases must fail.
python3 - "$LIVE" "$work/live.swift" <<'PY'
import sys
s = open(sys.argv[1]).read()
a = "guard let own else { return resolved }"
assert s.count(a) == 1, "mutation anchor not found once"
open(sys.argv[2], "w").write(s.replace(a, "guard let own, own.isEmpty else { return resolved }"))
PY
swiftc -O -o "$work/l" "$SRC" "$WORDS" "$MARK" "$SEAM" "$work/live.swift" "$work/main.swift" 2>"$work/lerr" || { cat "$work/lerr"; fail "the positions scope mutation did not compile"; }
if "$work/l" >/dev/null 2>&1; then fail "a followed wallet's positions read as yours, and the harness did not see it"; fi

python3 - "$LIVE" "$work/live2.swift" <<'PY'
import sys
s = open(sys.argv[1]).read()
a = "return resolved.filter { keep.contains($0.lowercased()) }"
assert s.count(a) == 1, "mutation anchor not found once"
open(sys.argv[2], "w").write(s.replace(a, "return resolved"))
PY
swiftc -O -o "$work/l2" "$SRC" "$WORDS" "$MARK" "$SEAM" "$work/live2.swift" "$work/main.swift" 2>"$work/lerr" || { cat "$work/lerr"; fail "the permissions scope mutation did not compile"; }
if "$work/l2" >/dev/null 2>&1; then fail "a followed wallet's permissions listed as yours, and the harness did not see it"; fi
W=Casberi/Casberi/Model/WalletWarnings.swift
grep -q 'WalletSafety.currentDelegations(addresses: await actsRead.value)' "$W" && grep -q 'WalletActingParties.read(addresses: await actsRead.value)' "$W" \
    && grep -q 'activeApprovals(hexAddresses: await actsRead.value, context: context)' "$W" \
    && grep -q 'if others.isEmpty || mine.isEmpty { return resolved }' "$W" \
    && grep -q 'SafeBridge.pendingCounts(addresses: resolved)' "$W" \
    || fail "what can spend is read for every followed wallet again, or signatures waiting no longer are"

# The rule the screens keep: All is your money, no switch.
grep -q 'FollowedNews.isFollowedRow(thing, followed: leftOut)' "$DERIV" \
    || fail "the Feed and Activity count a wallet you follow again (FeedScreen+Derivations)"
grep -q 'var walletExcluded' "$TILES" || fail "All no longer leaves out the wallets you follow"
grep -q 'if let excluding { groups = groups.filter' "$INGEST" || fail "the holdings read counts a wallet you follow on All"
if grep -qE 'struct WalletWhoseSwitch: View|DSRangeChips|static var offered' "$SWITCH"; then fail "the Yours · Following · All switch is back"; fi
grep -q 'func markSeen' "$NEWS" || fail "nothing marks a followed wallet looked at"
# Home asks for your own account's positions, every book reads that list, and
# a followed wallet's page says its own.
grep -q 'liveState(scopeTo: scope, own: own, context: modelContext)' Casberi/Casberi/Screens/FeedScreen+Actions.swift \
    && grep -q 'let own = walletOwnOnly' Casberi/Casberi/Screens/FeedScreen+Actions.swift \
    || fail "Home reads positions for every address again, a followed wallet's included"
[[ "$(grep -c 'addresses: mine)' Casberi/Casberi/Model/WalletWarnings.swift)" == 8 ]] \
    || fail "a pools, perps, stakes or orders book reads every address again, not your own"
# Loans are read for every wallet, so one you follow still warns on Home, and
# the warning opens the wallet that holds the loan.
grep -q 'async let defi = WalletDeFi.positions(addresses: resolved)' Casberi/Casberi/Model/WalletWarnings.swift \
    && grep -q 'async let morphoBook = MorphoDeFi.book(addresses: resolved)' Casberi/Casberi/Model/WalletWarnings.swift \
    || fail "a followed wallet's loan is no longer read, so it no longer warns on Home"
grep -q 'if let owner = walletLive.followedLoanOwner { homeOpenFollowed(owner) } else { homeOpenPositions() }' Casberi/Casberi/Screens/FeedScreen+HomeNeeds.swift \
    || fail "a followed wallet's loan warning no longer opens that wallet"
grep -q 'if walletPositionCount > 0 { walletFollowedPositions }' Casberi/Casberi/Screens/FeedScreen+Followed.swift \
    || fail "a followed wallet's page no longer says what it lent or borrowed, which Home leaves out"

# Tacit on Bitcoin: read only, in no total, gone once unfollowed. Each rule is
# one line of code, and each is broken in a copy to show the check sees it.
APP="Casberi/Casberi"
rule() {
    local file="$APP/$1" line="$2" what="$3"
    grep -qF -- "$line" "$file" || fail "$what"
    python3 - "$file" "$work/rule" "$line" <<'PY'
import sys
s = open(sys.argv[1]).read()
open(sys.argv[2], "w").write(s.replace(sys.argv[3], ""))
PY
    ! grep -qF -- "$line" "$work/rule" || fail "the check for '$what' cannot fail"
}
rule Model/WalletStore.swift 'TacitBitcoin.setLeft(addresses[i].address, true)' "Tacit on Bitcoin comes back after you stop following it"
rule Model/TacitBitcoin.swift '!Self.wasLeft(address), !WalletStore.shared.wasUnfollowedElsewhere(address),' "an unfollowed Tacit address is asked about again"
rule Model/TacitBitcoin.swift 'guard found.isSomething || here else { return }' "an empty Tacit address stands in Following"
rule Model/WalletStore.swift '!isYourAccount($0.address) && $0.tacit != true' "Tacit on Bitcoin takes one of the five places"
rule Model/BitcoinBridge.swift 'guard !TacitBitcoin.isIt(unit.watched) else { return 0 }' "Tacit's address is told to combine its outputs, which destroys its tokens"
rule Model/BitcoinBridge.swift 'if received, net <= dustSats, TacitBitcoin.isIt(watched) { continue }' "a Tacit token's carrier reads as bitcoin received"
rule Screens/FeedScreen+Followed.swift 'if YourAccountDemo.shownAddress != nil, !BitcoinAddress.isWatchable(hex) {' "a Bitcoin address offers Send"
rule Screens/MoveSentence.swift '&& !BitcoinAddress.isWatchable(w.address)' "Send's To lists a Bitcoin address"
rule Model/TacitBitcoin.swift 'if !here { arrived = found.address }' "Tacit on Bitcoin appears in Following and nothing says so"
# Tacit's own card lists only what can move.
for f in Model/TacitAccount.swift Screens/FeedScreen+WalletPrivate.swift Screens/FeedScreen+WalletAssets.swift; do
    if grep -qE 'bitcoinTAC|TacitBitcoin\.shared\.(lines|usd)' "$APP/$f"; then fail "what Tacit holds on Bitcoin is counted in Tacit's own card ($f)"; fi
done

# Home's row counts a wallet's moves as its page does: the page's own rule
# for what is no move, and the Safe queue it reads.
grep -qF 'Self.isMove(thing, safePending: pending, now: now)' "$APP/Model/FollowedNews.swift" \
  && grep -qF 'SafeBridge.pendingSnapshot()' "$APP/Model/FollowedNews.swift" \
  && grep -qF 'MoneyReceipt.privateTwins(things.map' "$APP/Model/FollowedNews.swift" \
  || fail "Home's Following row counts moves by a rule of its own again: it said 29 over a page that said 26"
# The token sheet carries no Make private link: Send is a button on it.
if grep -qE 'asks:|HomePrivateVerb' "$APP/Screens/TokenPage.swift" "$APP/Screens/WalletTokenSheet.swift"; then fail "the token sheet offers Make private again, beside its Send button"; fi
# No standing door is called Make private: each opened Send under a second
# name. The one left is said when public money arrives.
if grep -rqE 'HomePickPrivate|HomePrivateVerb|anyPrivateDraft' "$APP/Screens"; then fail "a standing Make private door is back (Home's keys or a token's long press)"; fi

print "✓ followed-since self-test passed"
