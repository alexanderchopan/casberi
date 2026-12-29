#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Move-failure self-test (2026-12-08) — a move that failed says whether
# money moved:
#
#   Casberi/Casberi/Model/MoveFailure.swift   compiled WHOLE and unmodified
#
# WHY A HARNESS. Every way this can be wrong reads fine on screen:
#
#   • "NOTHING WAS SENT" AFTER THE HAND-OFF. The one lie that costs money:
#     a send a network already has, retried.
#   • A SENTENCE THAT ALREADY SAYS IT, SAID TWICE.
#   • THE RULE WRITTEN AND NEVER REACHED: the steps' three ways to fail no
#     longer pass through it.
#   • ONE MOVE'S END WRITTEN ON ANOTHER: two can be out at once, and an ending
#     for a run already over fell to whatever ran in the sheet.
#
# Pure, local, deterministic — no network, no simulator, no key.
set -euo pipefail
cd "$(dirname "$0")/.."

RULE="Casberi/Casberi/Model/MoveFailure.swift"
STEPS="Casberi/Casberi/Model/PrivateSendSteps.swift"
for f in "$RULE" "$STEPS"; do [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }; done
use() { grep -qF -- "$2" "$1" || { echo "✗ $3"; exit 1; } }

TMP=$(mktemp -d /tmp/move-failure-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }

let before = MoveFailure.words("Tacit is busy", reachedNetwork: false, nothingMoved: false, swap: false)
check(before == "Tacit is busy. Nothing was sent.", "before the hand-off nothing was sent — got \(before)")
let after = MoveFailure.words("Couldn't finish", reachedNetwork: true, nothingMoved: false, swap: false)
check(after.contains("may have gone") && !after.lowercased().contains("nothing was sent") && !after.contains("Nothing sent"), "after the hand-off it cannot say nothing was sent — got \(after)")
let sure = MoveFailure.words("No bundler answered on Base", reachedNetwork: true, nothingMoved: true, swap: false)
check(sure == "No bundler answered on Base. Nothing was sent.", "a caller that knows says nothing was sent — got \(sure)")
let said = "Gas rose while it was paid. Nothing was sent. Try again."
check(MoveFailure.words(said, reachedNetwork: true, nothingMoved: false, swap: false) == said, "a sentence that says it is left alone")
let check2 = "The broadcaster did not confirm. Check Activity before sending again."
check(MoveFailure.words(check2, reachedNetwork: false, nothingMoved: false, swap: false) == check2, "a sentence that says to check is left alone")
let fee = "It reached Base and failed: nothing moved but the fee"
check(MoveFailure.words(fee, moved: .nothing) == fee, "nothing moved but the fee is left alone")
check(MoveFailure.words("Not sent", moved: .maybe) == "Not sent", "Face ID's Not sent is left alone")
check(MoveFailure.words("Done.", moved: .nothing) == "Done. Nothing was sent.", "no doubled stop")
check(MoveFailure.words("Quote ran out", moved: .nothing, swap: true) == "Quote ran out. Nothing was swapped.", "a swap says swapped")
let once = MoveFailure.words("Tacit is busy", moved: .maybe)
check(MoveFailure.words(once, moved: .nothing) == once, "said once, however many times it passes through")
check(MoveFailure.words("", moved: .nothing) == "", "no words, no sentence")
// The one next step (best-wallet spec 5): after "Nothing was sent", never after the hand-off.
let next = MoveFailure.words("Shield did not answer", reachedNetwork: false, nothingMoved: false, swap: false, next: "Try again in a minute")
check(next == "Shield did not answer. Nothing was sent. Try again in a minute.", "the next step follows nothing was sent — got \(next)")
let nextSwap = MoveFailure.words("Quote ran out", moved: .nothing, swap: true, next: "Try again.")
check(nextSwap == "Quote ran out. Nothing was swapped. Try again.", "a swap's next step, no doubled stop — got \(nextSwap)")
let nextAfter = MoveFailure.words("Couldn't finish", reachedNetwork: true, nothingMoved: false, swap: false, next: "Try again")
check(!nextAfter.contains("Try again"), "after the hand-off the step is to check, never to try again — got \(nextAfter)")
// A failure that may have gone is told apart from one that did not.
check(MoveFailure.mayHaveGone(after) && MoveFailure.mayHaveGone(once), "a send that may have gone reads as one that did not")
check(!MoveFailure.mayHaveGone(before) && !MoveFailure.mayHaveGone(next) && !MoveFailure.mayHaveGone("Not sent"), "a send that did not go reads as one that may have")
check(MoveFailure.mayHaveGone("Ethereum would refuse it (Expired). It may be on its way already: wait for your balance."), "a sentence with a name in it is not known")
let queued = "Not seen yet · on its way"
check(MoveFailure.words(queued, moved: .nothing) == queued, "a send on its way is never told nothing was sent")
let short = "0xBow's relayer is busy. Nothing sent. Retry in a minute."
check(MoveFailure.words(short, moved: .nothing) == short, "a reason that says Nothing sent is not told it again")
// A public send taken and not yet seen (improve spec 2026-12-10, items 1 and 3).
typealias R = PublicPendingRule
check(R.verdict(receipt: true, tx: "0x1", nonceMoved: true, age: 0) == .landed(tx: "0x1"), "a receipt is landed")
check(R.verdict(receipt: false, tx: nil, nonceMoved: true, age: 0) == .failed, "a failed receipt is failed")
check(R.verdict(receipt: nil, tx: nil, nonceMoved: true, age: 10) == .waiting, "the nonce alone, early, waits for a receipt")
check(R.verdict(receipt: nil, tx: nil, nonceMoved: true, age: R.receiptGrace) == .unknown, "the nonce alone is never landed")
check(R.verdict(receipt: nil, tx: nil, nonceMoved: false, age: R.givesUp - 1) == .waiting, "unseen waits")
check(R.verdict(receipt: nil, tx: nil, nonceMoved: false, age: R.givesUp) == .dropped, "unseen and the nonce still, past the window, moved nothing")
check(R.verdict(receipt: nil, tx: nil, nonceMoved: nil, age: R.givesUp * 4) == .waiting, "no answer is never a verdict")
check(R.mayBeQueued("already known") && R.mayBeQueued("replacement transaction underpriced") && R.mayBeQueued("AA25 invalid account nonce"),
      "a refusal that says it is queued is followed")
// Read from the bundler's own text: the words a person sees carry no code, and
// asking them made every refusal look like neither.
for raw in ["AA25 invalid account nonce", "already known", "replacement transaction underpriced"] {
    check(!R.isFinal(raw) && R.mayBeQueued(raw), "\(raw) is followed")
}
check(R.isFinal("AA21 didn't pay prefund") && R.isFinal("AA33 reverted"), "a refusal of the operation is final")
check(!R.isFinal(R.worded("AA21 didn't pay prefund", network: "Base")) && R.worded("AA21", network: "Base").contains("Base"),
      "the words said to a person carry the code after all: ask them, or the raw text")
check(!R.mayBeQueued("AA21 didn't pay prefund"), "a refusal of the operation itself is final")
// A node's load, in the app's words and never the host's own.
let limited = "Rate limit exceeded. To obtain higher limits, please request a personal token or a dedicated node: https://www.allnodes.com/publicnode"
for raw in [limited, "HTTP 429", "HTTP 429: slow down", "Too Many Requests"] {
    check(R.isBusy(raw), "\(raw) is a node's load")
    check(R.worded(raw, network: "Ethereum") == "Ethereum's public nodes are busy", "a node's load is said in its host's words")
}
for raw in ["execution reverted: rate limit", "execution reverted", "HTTP 503", "AA21 didn't pay prefund"] {
    check(!R.isBusy(raw), "\(raw) is not a node's load")
}
check(R.worded("HTTP 503", network: "Base") == "No bundler answered on Base", "a bundler's HTTP code is shown")
exit(failures == 0 ? 0 : 1)
SWIFT

PENDING="Casberi/Casberi/Model/PublicPendingRule.swift"
build() { swiftc -O -o "$TMP/run" "$1" "$PENDING" "$TMP/main.swift" 2>"$TMP/build.log" || { cat "$TMP/build.log"; echo "✗ did not compile"; exit 1; }; }
build "$RULE"
"$TMP/run" || { echo "✗ move failure: the rule is wrong"; exit 1; }

# The steps themselves, whole but for UIKit: whose run an ending is written on.
cat > "$TMP/steps.swift" <<'SWIFT'
import Foundation
struct UIDevice { enum Idiom { case phone, pad }; static let current = UIDevice(); let userInterfaceIdiom = Idiom.phone }
enum NotifyKind { case moveFailed, moveSwapped, moveSent }
enum Notifications {
    @MainActor static var told: [String] = []
    @MainActor static func outcome(_ kind: NotifyKind, id: String, place: String, body: String, mark: String) async { told.append(body) }
}
@main struct Steps {
    @MainActor static func main() async {
        var failures = 0
        func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
        let s = PrivateSendSteps.shared
        typealias Plan = PrivateSendSteps.Plan
        func fresh() { s.clear(); s.clearAway() }
        /// Aztec's send goes behind its sheet and its engine says how it ended.
        func aztecOver(_ step: String = "done") {
            s.begin(.move, plan: .send(.aztec))
            check(s.sendAway(from: .aztec, landed: "Sent"), "a send goes behind its sheet")
            s.received(["step": step, "kind": "move", "sent": true, "reason": "The node stopped"], plan: .send(.aztec))
            check(s.away?.isRunning == false, "the engine's own end ends the send behind the sheet")
        }

        // The engine said done first: its caller's ending must not end another's move.
        for cleared in [false, true] {
            for from in [nil, PrivateSendSteps.Source.tacitIn] {
                fresh(); aztecOver()
                if cleared { s.clearAway() }
                let other = s.begin(.move, plan: .signed(.ethereum), from: from)
                s.finish(from: .aztec)
                s.finish(from: .aztec)
                s.fail("Couldn't finish", from: .aztec)
                s.unseen("Not seen yet", from: .aztec)
                check(s.run?.started == other && s.run?.isRunning == true,
                      "an ending for a run already over\(cleared ? " and put away" : "") ended another move")
                check(cleared ? s.away == nil : s.away?.ok == true, "a second ending changed the first")
            }
        }
        // The same send failing last.
        fresh(); aztecOver()
        let other = s.begin(.move, plan: .signed(.ethereum))
        s.fail("Couldn't finish", from: .aztec)
        check(s.run?.started == other && s.run?.isRunning == true && s.away?.ok == true, "a late failure failed another move")

        // Two of one source, told apart by their start.
        fresh()
        let first = s.begin(.move, plan: .signed(.base), from: .move)
        s.sendAway(from: .move, landed: "Sent")
        let second = s.begin(.move, plan: .signed(.base), from: .move)
        check(!s.sendAway(from: .move, landed: "Sent"), "two sends behind their sheets")
        s.fail("Quote ran out", from: .move, started: second)
        check(s.run?.ok == false && s.away?.isRunning == true, "the second send's failure was written on the first")
        s.finish(from: .move, started: first)
        check(s.away?.ok == true && s.run?.ok == false, "the first send's end was written on the second")

        // A source's own next send, in its sheet, still ends.
        fresh(); aztecOver(); s.finish(from: .aztec); s.clearAway()
        s.begin(.move, plan: .send(.aztec)); s.finish(from: .aztec)
        check(s.run?.ok == true, "a source's next send in its sheet never ends")
        fresh(); aztecOver(); s.clearAway(); s.finish(from: .aztec)
        s.begin(.move, plan: .send(.aztec)); s.finish(from: .aztec)
        check(s.run?.ok == true, "a source's next send never ends once the one before was put away")
        // Also when its last ending was never said: at once where it is refused the way behind, else in a while.
        fresh(); aztecOver(); s.clearAway()
        s.begin(.move, plan: .signed(.base), from: .move); s.sendAway(from: .move, landed: "Sent")
        s.begin(.move, plan: .send(.aztec)); s.sendAway(from: .aztec, landed: "Sent"); s.finish(from: .aztec)
        check(s.run?.ok == true && s.away?.isRunning == true, "a send kept in its sheet by another never ends")
        fresh(); aztecOver(); s.clearAway()
        try? await Task.sleep(for: .milliseconds(400))
        s.begin(.move, plan: .send(.aztec)); s.finish(from: .aztec)
        check(s.run?.ok == true, "an ending never said holds the source's next send for ever")

        // One source's words reach only its own run.
        fresh()
        s.begin(.move, plan: .signed(.base), from: .move)
        s.mark(.sent, from: .railgun)
        check(s.run?.reachedNetwork == false, "another engine's step marked this move sent")
        s.mark(.sent, from: .move)
        check(s.run?.reachedNetwork == true, "a move's own step is not marked")

        // Behind its sheet, a failure that may have gone is never "Not sent · Try again".
        fresh(); aztecOver("failed")
        check(s.away?.ok == nil && s.away?.unseen?.contains("may have gone") == true, "the engine's failure after sending is headed Not sent")
        fresh()
        let gone = s.begin(.move, plan: .signed(.ethereum), from: .earn)
        s.sendAway(from: .earn, landed: "Deposited"); s.mark(.sent, from: .earn)
        s.fail("Couldn't finish", from: .earn, started: gone, next: "Try again")
        check(s.away?.ok == nil && s.away?.unseen != nil && s.shown("") == s.away?.reason, "a failure after sending is headed Not sent")
        s.settleUnseen(started: gone, ok: true)
        check(s.away?.ok == true && s.away?.unseen == nil, "one that may have gone is not told when it lands")
        fresh()
        let kept = s.begin(.move, plan: .signed(.ethereum), from: .earn)
        s.sendAway(from: .earn, landed: "Deposited")
        s.fail("Quote ran out", from: .earn, started: kept, next: "Try again")
        check(s.away?.ok == false && s.away?.reason == "Quote ran out. Nothing was sent. Try again.", "a failure before sending is not a failure")

        // Away from Casberi, one that may have gone is told once, and one only waiting for its block is not.
        fresh(); try? await Task.sleep(for: .milliseconds(50)); Notifications.told = []
        s.begin(.move, plan: .send(.aztec)); s.sendAway(from: .aztec, landed: "Sent"); s.mark(.sent, from: .aztec)
        s.fail("Couldn't finish", from: .aztec)
        try? await Task.sleep(for: .milliseconds(50))
        check(Notifications.told == ["Open Casberi to see where it is"], "a private send that may have gone is not told while you are away")
        fresh(); Notifications.told = []
        let waits = s.begin(.move, plan: .send(.aztec)); s.sendAway(from: .aztec, landed: "Sent"); s.mark(.sent, from: .aztec)
        s.unseen("Not seen yet", from: .aztec, started: waits)
        try? await Task.sleep(for: .milliseconds(50))
        check(Notifications.told.isEmpty, "a send waiting for its block is told as over")
        exit(failures == 0 ? 0 : 1)
    }
}
SWIFT
steps() {
  # A while, shortened: the copy waits a third of a second where the app waits two minutes.
  python3 - "$1" "$TMP/stepsrc.swift" <<'PY' || { echo "✗ the steps' file changed shape"; exit 1; }
import sys
src=open(sys.argv[1]).read()
for a,b in (("import UIKit\n",""),("lateBy: TimeInterval = 120","lateBy: TimeInterval = 0.3")):
    assert a in src, a
    src=src.replace(a,b,1)
open(sys.argv[2],'w').write(src)
PY
  swiftc -parse-as-library -o "$TMP/steps" "$RULE" "$TMP/stepsrc.swift" "$TMP/steps.swift" 2>"$TMP/steps.log" || { cat "$TMP/steps.log"; echo "✗ the steps did not compile"; exit 1; }
}
steps "$STEPS"
"$TMP/steps" || { echo "✗ move failure: an ending is written on the wrong move"; exit 1; }

# Every sentence the rule knows as "may have gone" is one the app still says.
for said in "It may have gone: check Transactions first." "Can't tell if it landed · check Transactions first" \
  "Broadcaster didn't confirm. Check your Railgun balance before resending." "Not in a block after 4 minutes. Check your Railgun balance first." \
  "Not landed after 30 minutes. Check Transactions first" "An earlier send is still on its way. Wait for your balance." \
  "It may be on its way already: wait for your balance."; do
  [[ $(grep -rlF --include="*.swift" -- "$said" Casberi/Casberi | wc -l) -ge 2 || "$said" == "It may have gone: check"* ]] \
    || { echo "✗ nothing says \"$said\" any more: MoveFailure.unsure is out of step"; exit 1; }
  grep -qF -- "$said" "$RULE" || { echo "✗ MoveFailure.unsure no longer knows \"$said\""; exit 1; }
done

# The rule is reached: all three ways a run fails pass through it.
[[ $(grep -c 'MoveFailure.words(' "$STEPS") -ge 3 ]] || { echo "✗ a run's failure no longer says whether money moved"; exit 1; }
use "$STEPS" 'if key == .sent { current.reachedNetwork = true }' "a step marked sent no longer counts as handed off"
use "Casberi/Casberi/Model/LendMove.swift" 'MoveFailure.words(failure.message, moved: failure.afterSending ? .maybe : .nothing, next: failure.next)' "Earn's refusal after sending says nothing was sent"
use "Casberi/Casberi/Screens/MoveAztecPrivate.swift" 'steps.fail(raw, nothingMoved: sure, next: next)' "Aztec's failure no longer goes through the rule with its next step"
use "Casberi/Casberi/Screens/MoveAztecPrivate.swift" 'let next = AztecEngine.next(error)' "Aztec's failure no longer names its next step"
use "Casberi/Casberi/Model/LendMove.swift" 'steps.fail(raw, from: .earn, started: started, next: next)' "Earn's failure no longer names its next step, or its run"
# Taken and not seen: followed, never stamped, and not counted as earnings.
LEND="Casberi/Casberi/Model/LendMove.swift"
use "$LEND" 'steps.unseen(String(localized: "Not seen yet · checking"), from: .earn, started: started)' "a deposit nobody has seen on chain is stamped again"
use "$LEND" 'if failure.afterSending { follow() }' "a deposit that may have gone is no longer followed"
use "$LEND" 'where heard.contains(Self.key(m)) && !out.contains(m.chainId)' "a deposit still on its way is taken off its basis, and lands as money earned"
use "Casberi/Casberi/Screens/MoveLend.swift" 'stamp: (doneHash ?? "").isEmpty ? nil' "Earn stamps a move with no transaction"
[[ $(grep -c 'next: next)' "$STEPS") -ge 3 ]] || { echo "✗ a run's failure drops its next step"; exit 1; }

# Public sends taken and not seen (improve spec 2026-12-10): wired, never stamped, told when away.
MOVE="Casberi/Casberi/Screens/MoveSentence.swift"
use "$MOVE" 'case .pending: steps.unseen(' "a public send not yet seen is stamped Sent again"
use "Casberi/Casberi/Model/MoveRun.swift" 'PublicPending.shared.add(' "a public send not yet seen is no longer kept"
# Written down as it is handed over, so an app closed while it is out still learns how it ended.
use "Casberi/Casberi/Model/MoveRun.swift" 'if s == .sending { await self.hold(followed, started: started) }' "a public send is written down only once it is over"
use "Casberi/Casberi/Model/MoveRun.swift" 'PublicPending.shared.letGo(' "a send that ended stays written down as out"
use "Casberi/Casberi/Model/PublicPending.swift" 'for op in ops where !inHand.contains(op.id)' "the wallet pass tells a send its own sheet still follows"
use "$MOVE" 'PublicPendingRule.receiptGrace' "a receipt nobody has seen is said to have gone through"
use "Casberi/Casberi/Model/TacitSwap.swift" 'catch let error where followed.id != nil && (error as? YourAccountChain.Failure)?.afterSending != false {' "a Tacit swap that may land frees its proof for a second one"
use "Casberi/Casberi/Model/TacitSwap.swift" 'case .away: steps.unseen(' "a Tacit swap nobody has seen is stamped"
use "Casberi/Casberi/Model/PoolsSwap.swift" 'PrivateMove.mayHaveGone(error, since: began)' "a relayer's lost answer is told as nothing swapped"
use "$MOVE" 'let moved: MoveFailure.Moved = failure.afterSending ? .maybe : .nothing' "a refusal after sending says nothing was sent again"
[[ $(grep -c 'Notifications.outcome(.moveFailed' "$MOVE") -ge 2 ]] || { echo "✗ a public move that fails while you are away is not told"; exit 1; }
use "Casberi/Casberi/Model/YourAccountChain.swift" 'if let r = failure.raw, PublicPendingRule.mayBeQueued(r) { refusal = nil }' "a queued refusal is thrown as final again"
use "Casberi/Casberi/Model/YourAccountChain.swift" 'throw Failure(message: refusal, afterSending: true)' "a refusal after sending is not marked as such"
use "Casberi/Casberi/Model/YourAccountChain.swift" 'if let raw = failure.raw, !failure.silent, PublicPendingRule.isFinal(raw)' "a final refusal is read from the reworded text again"
if awk '/private static func submit\(/,/^    }$/' Casberi/Casberi/Model/YourAccountChain.swift | grep -q 'landed(transaction: nil'; then echo "✗ a moved nonce is called landed"; exit 1; fi
if grep -q 'failure.message, moved: .nothing' "$MOVE" Casberi/Casberi/Model/LendMove.swift; then echo "✗ a refusal after sending says nothing was sent"; exit 1; fi
ORDER="Casberi/Casberi/Model/YourAccountChain+Order.swift"
use "$ORDER" 'if case .sending = s { YourAccountOrders.keep(placed) }' "an order CoW holds is written down only once its send is over"
use "$ORDER" 'catch let failure as Failure where !failure.afterSending {' "an order CoW holds is forgotten when its send is uncertain"
[[ $(grep -c 'YourAccountOrders.remove(' "$ORDER") -eq 1 ]] || { echo "✗ an order is forgotten outside a sure refusal"; exit 1; }
use "Casberi/Casberi/Model/YourAccountChain+Preview.swift" 's.payee?.lowercased() == t.payee?.lowercased()' "a kept preview can pay another recipient"
use "$MOVE" '|\(s.payee?.lowercased() ?? "")|' "a new recipient does not ask for a new preview"
use "Casberi/Casberi/Model/WalletIngest.swift" 'PublicPending.shared.settle()' "the wallet pass no longer settles public sends not yet seen"

# A node's load never ends a read while another node, or a second ask, is left.
CHAIN="Casberi/Casberi/Model/YourAccountChain.swift"
use "$CHAIN" 'if said.refused, !busy, method == "eth_call" { break }' "a busy node's refusal ends a read the next node was never asked for"
use "$CHAIN" 'if busy, !again, next >= net.rpcs.count {' "a busy last node ends the read without a second ask"
use "$CHAIN" 'throw nodeFailure(last, on: net)' "a read shows the node's own words about its load"

# Mutations: each must be caught by the checks above.
mutate() {
  local name="$1" from="$2" to="$3" file="${4:-$RULE}"
  local -a with=("$TMP/mut.swift" "$PENDING")
  [[ "$file" == "$PENDING" ]] && with=("$TMP/mut.swift" "$RULE")
  python3 - "$file" "$TMP/mut.swift" "$from" "$to" <<'PY' || { echo "✗ STALE mutation (anchor gone): $name"; exit 1; }
import sys
src=open(sys.argv[1]).read()
assert sys.argv[3] in src, "mutation target not found: "+sys.argv[3]
open(sys.argv[2],'w').write(src.replace(sys.argv[3],sys.argv[4],1))
PY
  swiftc -O -o "$TMP/mrun" "${with[@]}" "$TMP/main.swift" 2>/dev/null || { echo "✗ mutant did not compile, so it proved nothing: $name"; exit 1; }
  if "$TMP/mrun" >/dev/null 2>&1; then echo "✗ mutation survived: $name"; exit 1; else echo "  ok   catches  $name"; fi
}
mutate "nothing was sent after the hand-off" 'nothingMoved || !reachedNetwork ? .nothing : .maybe' 'nothingMoved || reachedNetwork ? .nothing : .maybe'
mutate "a caller's knowledge ignored" 'nothingMoved || !reachedNetwork' '!reachedNetwork'
mutate "said twice" 'guard !what.isEmpty, !says(what) else { return reason }' 'guard !what.isEmpty else { return reason }'
mutate "Nothing sent, then Nothing was sent" '"nothing sent", ' ''
mutate "the stop doubled" 'while let last = out.last, ".。".contains(last) { out.removeLast() }' ''
mutate "the next step dropped" 'if let next = next.map(trimmed), !next.isEmpty {' 'if let next = next.map(trimmed), next.isEmpty {'
mutate "a swap told as a send" 'return swap ? String(localized: "\(what). Nothing was swapped.")' 'return !swap ? String(localized: "\(what). Nothing was swapped.")'
mutate "a node's load in its host's words" 'if isBusy(error) { return busy(network: network) }' '' "$PENDING"
mutate "a revert taken for a node's load" 'guard !low.contains("revert") else { return false }' '' "$PENDING"
mutate "an HTTP code shown" 'if error.hasPrefix("HTTP ") {' 'if error.hasPrefix("HTTPS ") {' "$PENDING"
mutate "a send that may have gone not known" 'sentence.components(separatedBy: gap).allSatisfy' '!sentence.components(separatedBy: gap).allSatisfy'

mutate_steps() {
  local name="$1" from="$2" to="$3"
  python3 - "$STEPS" "$TMP/stepsmut.swift" "$from" "$to" <<'PY' || { echo "✗ STALE mutation (anchor gone): $name"; exit 1; }
import sys
src=open(sys.argv[1]).read()
assert sys.argv[3] in src, "mutation target not found: "+sys.argv[3]
open(sys.argv[2],'w').write(src.replace(sys.argv[3],sys.argv[4],1))
PY
  steps "$TMP/stepsmut.swift"
  if "$TMP/steps" >/dev/null 2>&1; then echo "✗ mutation survived: $name"; exit 1; else echo "  ok   catches  $name"; fi
}
mutate_steps "an ending written on whatever is in the sheet" 'return run?.started == named ? .sheet : .gone' 'return .sheet'
mutate_steps "an ending never counted as said" 'if let untold, named == untold { sentAway[source]?.told = .now }' ''
mutate_steps "an ending never said, held for ever" 'told == nil && !late' 'told == nil'
mutate_steps "a send that may have gone headed Not sent" 'away = Self.unsettled(current)' 'away = current'
mutate_steps "another engine's step on this move" 'if let source, !inSheet(source) { return }' ''

echo "✓ move failure: nothing sent before the hand-off, never claimed after it, said once, then its next step, a node's load in the app's words, and each ending on its own move; 15 mutations"
