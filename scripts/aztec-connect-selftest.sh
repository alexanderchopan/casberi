#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Aztec engine self-test (the name is the old one: it began as the connect
# self-test). Casberi stopped connecting to Aztec apps on
# 2026-12-06, so the connect gate (`tools/aztec-engine/src/connect-gate.js`),
# an app's authorization (`app-grant.js`) and its call words
# (`call-words.js`) are no longer reached and no longer checked here; they
# stay in the pinned bundle. What is checked still runs:
#
#   • an Aztec account keeps its address whatever packages are installed;
#   • the steps a send shows, and a send behind its sheet;
#   • private gas, and how a transaction pays;
#   • what the app's relay sends on to Aztec's node.
set -euo pipefail
cd "$(dirname "$0")/.."

ENGINE=tools/aztec-engine
MAIN=$ENGINE/src/main.js
for f in $MAIN; do [[ -f $f ]] || { echo "✗ $f not found"; exit 1; }; done
[[ -d $ENGINE/node_modules/@aztec-labs/wallet-sdk && -d $ENGINE/node_modules/@alejoamiras/private-fee-juice ]] \
  || (cd $ENGINE && npm ci --no-audit --no-fund >/dev/null \
        && shasum -a 256 package-lock.json | cut -c1-16 > node_modules/.lock-stamp) # aztec-engine.sh's stamp: no second install

# ── Run ────────────────────────────────────────────────────────────────
# One key, one address, whatever Aztec packages are installed: 6.1.0
# moved every account. The installed package's own contract must fail.
(cd $ENGINE && node test/account-contract.test.mjs >/dev/null) || { echo "✗ an Aztec account's address moved"; exit 1; }
(cd $ENGINE && MUTATION=installed node test/account-contract.test.mjs >/dev/null 2>&1) \
  && { echo "✗ mutation 'the installed account contract' passed"; exit 1; }
echo "✓ an Aztec account keeps its address"
grep -q "pinAccounts(wallet, accountJSON)" $MAIN || { echo "✗ main.js no longer pins the account contract"; exit 1; }

# Mutants are made in a scratch folder: a tracked file is never edited.
TMP=$(mktemp -d "$PWD/$ENGINE/.selftest.XXXXXX"); trap 'rm -rf "$TMP"' EXIT

# ── The steps a send shows ─────────────────────────────────
STEPS_SRC=$ENGINE/src/steps.js
grep -q "if (isSendTx(body)) sawSendTx();" $ENGINE/src/net-shim.js \
  && grep -q "    sawProof();" $ENGINE/src/native-backend.js \
  && grep -q "WATCHED_OWN.has(method) ? watched('move', go) : go()" $MAIN \
  && grep -q "READS.has(method) ? run() : watched('app', run)" $MAIN \
  || { echo "✗ a send's steps are not read where they happen (the prover, the node's sendTx, Move's sends, an app's transaction)"; exit 1; }
(cd $ENGINE && node test/steps.test.mjs) || { echo "✗ the step checks failed"; exit 1; }
steps_mutant() { # name, sed expression
  sed "$2" $STEPS_SRC > $TMP/steps.js
  cmp -s $STEPS_SRC $TMP/steps.js && { echo "✗ mutation '$1' changed nothing"; exit 1; }
  if (cd $ENGINE && STEPS=$TMP/steps.js node test/steps.test.mjs >/dev/null 2>&1); then
    echo "✗ mutation '$1' passed: the step checks cannot see it"; exit 1
  fi
  echo "✓ mutation '$1' fails the step checks"
}
steps_mutant "proving posted on every proof" 's/  if (!watching || watching.proving) return;/  if (!watching) return;/'
steps_mutant "a claim's proof posts with nothing watched" 's/  if (!watching || watching.sent) return;/  if (watching?.sent) return;/'
steps_mutant "a failure reads as done" "s/ok ? 'done' : 'failed'/'done'/"
steps_mutant "only a string body is a send" 's/  else if (ArrayBuffer.isView(body))/  else if (false)/'
steps_mutant "an unwatched send is not counted" 's/^  reached++;$/  if (watching) reached++;/'

# ── A send behind its sheet ─────────────────────────────────
# Move's send within Aztec goes on after its sheet closes, in its own slot:
# a second move started meanwhile must not overwrite it, the engine's words
# must still reach it, and it comes back only to a sheet with nothing running.
# `PrivateSendSteps.swift` is compiled whole but for UIKit's device word.
STEPS_SWIFT=Casberi/Casberi/Model/PrivateSendSteps.swift
ROWS_SWIFT=Casberi/Casberi/Screens/PrivateStepRows.swift
AZTEC_MOVE=Casberi/Casberi/Screens/MoveAztecPrivate.swift
sed -e '/^import UIKit$/d' -e '/^\/\/\/ \*\*THIS DEVICE, BY NAME/,$d' $STEPS_SWIFT > $TMP/Steps.swift
grep -q "enum DeviceWord" $TMP/Steps.swift && { echo "✗ the harness could not cut the device word out of $STEPS_SWIFT"; exit 1; }
cat > $TMP/main.swift <<'SWIFT'
import Foundation
enum DeviceWord {
    @MainActor static var proving: String { "Proving" }
    @MainActor static var proved: String { "Proved" }
}
// What a send ending tells you while you are away: heard, never sent.
enum NotifyKind { case moveFailed, moveSwapped, moveSent }
enum Notifications { static func outcome(_ kind: NotifyKind, id: String, place: String, body: String, mark: String) async {} }
@MainActor func runChecks() -> Int {
    var fails = 0
    func check(_ name: String, _ ok: Bool) { if !ok { print("  ✗ \(name)"); fails += 1 } }
    let s = PrivateSendSteps.shared
    check("nothing running, nothing goes away", !s.sendAway(from: .aztec, landed: "Sent to Aztec") && s.away == nil)
    s.begin(.move, plan: .send(.aztec))
    check("Move's send leaves the sheet's slot", s.sendAway(from: .aztec, landed: "Sent to Aztec") && s.run == nil && s.away?.isRunning == true)
    check("it keeps what its toast will say", s.awayLanded == "Sent to Aztec" && s.awayFrom == .aztec)
    s.begin(.move, plan: .signed(.ethereum))
    s.received(["step": "proving", "kind": "move"], plan: .send(.aztec))
    check("the engine's words reach the send behind the sheet", s.away?.currentIndex == 1)
    check("a second move in the sheet is not moved by them", s.run?.currentIndex == 0 && s.run?.plan == .signed(.ethereum))
    s.received(["step": "checking", "kind": "move"], plan: .send(.aztec))
    check("a checking for it starts no new run", s.run?.plan == .signed(.ethereum) && s.away?.currentIndex == 1)
    // one behind the sheet at a time, and each engine's words
    // reach only its own send; a caller's words are the sheet's own.
    check("a second send does not take the slot of one still going", !s.sendAway(from: .railgun, landed: "Sent privately") && s.awayFrom == .aztec && s.run?.isRunning == true)
    s.mark(.sent, from: .railgun)
    check("Railgun's engine does not move Aztec's send behind the sheet", s.away?.currentIndex == 1 && s.away?.reachedNetwork == false)
    check("its word goes to the sheet's own run", s.run?.reachedNetwork == true)
    s.finish()
    check("the sheet's own success does not end the send behind it", s.away?.isRunning == true && s.run?.ok == true)
    s.forget(.move)
    s.begin(.move, plan: .signed(.ethereum))
    s.bringBack()
    check("never brought back over a move still running", s.away != nil && s.run?.plan == .signed(.ethereum))
    s.received(["step": "done", "kind": "move", "sent": true], plan: .send(.aztec))
    check("done ends the send behind the sheet, not the one in it", s.away?.ok == true && s.run?.isRunning == true)
    s.finish()
    s.clearAway()
    s.forget(.move)
    check("both put away", s.run == nil && s.away == nil)
    s.begin(.move, plan: .send(.aztec))
    s.sendAway(from: .aztec, landed: "Sent to Aztec")
    s.failAway("Aztec's node did not answer")
    // Not yet handed to a network, so it says nothing was sent (`MoveFailure`).
    check("its failure keeps its reason", s.away?.ok == false && s.away?.reason == "Aztec's node did not answer. Nothing was sent.")
    s.bringBack()
    check("a failed send comes back to its sheet", s.run?.ok == false && s.run?.reason != nil && s.away == nil)
    s.clear()
    s.begin(.move, plan: .send(.aztec))
    s.sendAway(from: .aztec, landed: "Sent to Aztec")
    s.finishAway()
    check("a send handed back without the engine's word is done", s.away?.ok == true && s.away?.reachedNetwork == true)
    s.failAway("late")
    check("a finished send is not failed afterwards", s.away?.ok == true)
    s.clearAway()
    check("put away, its toast's words go with it", s.awayLanded == nil && s.awayFrom == nil)
    // A Railgun send to someone, behind its sheet.
    s.begin(.move, plan: .send(.ethereum))
    s.sendAway(from: .railgun, landed: "Sent privately")
    s.mark(.proving, from: .railgun)
    check("Railgun's engine moves its own send behind the sheet", s.away?.currentIndex == 1)
    s.received(["step": "sent", "kind": "move"], plan: .send(.aztec))
    check("Aztec's engine does not", s.away?.currentIndex == 1)
    s.mark(.sent)
    check("nor does a caller with no send in the sheet", s.away?.currentIndex == 1 && s.run == nil)
    s.mark(.sent, from: .railgun)
    s.finishAway()
    check("it lands with Railgun's words for the toast", s.away?.ok == true && s.awayLanded == "Sent privately" && !(s.away?.plan.isAztec ?? true))
    s.clearAway()
    return fails
}
let fails = MainActor.assumeIsolated { runChecks() }
exit(fails == 0 ? 0 : 1)
SWIFT
swiftc -Onone -o $TMP/steps-run $TMP/Steps.swift Casberi/Casberi/Model/MoveFailure.swift $TMP/main.swift 2>&1 | grep -E 'error:' || true
[[ -x $TMP/steps-run ]] || { echo "✗ the send-behind-its-sheet harness did not compile"; exit 1; }
$TMP/steps-run || { echo "✗ a send behind its sheet is not kept apart"; exit 1; }
away_mutant() { # name, sed expression
  sed "$2" $TMP/Steps.swift > $TMP/StepsMutant.swift
  cmp -s $TMP/Steps.swift $TMP/StepsMutant.swift && { echo "✗ mutation '$1' changed nothing"; exit 1; }
  rm -f $TMP/steps-mrun
  swiftc -Onone -o $TMP/steps-mrun $TMP/StepsMutant.swift Casberi/Casberi/Model/MoveFailure.swift $TMP/main.swift 2>/dev/null || { echo "✗ mutation '$1' did not compile"; exit 1; }
  if $TMP/steps-mrun >/dev/null 2>&1; then echo "✗ mutation '$1' passed: the checks cannot see it"; exit 1; fi
  echo "✓ mutation '$1' fails the checks"
}
away_mutant "the engine's words go to the sheet's run" 's/if let behind = away, awayFrom == .aztec, behind.kind == kind, behind.isRunning {/if let behind = away, awayFrom == .aztec, behind.kind == kind, false {/'
away_mutant "any engine's words reach the send behind the sheet" 's/if let behind = away, awayFrom == .aztec, behind.kind == kind, behind.isRunning {/if let behind = away, behind.kind == kind, behind.isRunning {/'
away_mutant "Railgun's engine moves any send behind the sheet" 's/if let source, source == awayFrom, let behind = away, behind.isRunning {/if source != nil, let behind = away, behind.isRunning {/'
away_mutant "a second send takes the slot" 's/guard away?.isRunning != true else {$/guard away?.isRunning != true || true else {/'
away_mutant "brought back over a running move" 's/guard let current = away, run?.isRunning != true else { return }/guard let current = away else { return }/'
away_mutant "a send that went away stays in the sheet too" 's/^        run = nil$/        _ = run/'
# The wiring no compiled function can prove: the sheet closes only after
# every ask, one send at a time, and the shell draws it. (A move-in through
# your Shield key goes away after its own Face ID, earlier in the file,
# 2026-11-27: the send's is the one after the co-signer's approval.)
awk '/try await AztecCoSign.approve\(/{a=NR} /steps.sendAway\(from: .aztec/{if(a && !s)s=NR} /AztecEngine.shared.call\("sendPrivately"/{c=NR} END{exit !(a && s && c && a<s && s<c)}' $AZTEC_MOVE \
  || { echo "✗ the sheet closes before Face ID and the co-signer answered, or after the send began"; exit 1; }
grep -q 'guard mode != .send || !anotherIsGoing else {' $AZTEC_MOVE \
  || { echo "✗ a second send can start while one is behind its sheet"; exit 1; }
grep -q 'move.onAway = inTray ? { chrome.moveTray = false } : nil' $AZTEC_MOVE \
  || { echo "✗ Send no longer closes its sheet, or closes a page that has no sheet"; exit 1; }
awk '/\.task\(id: move\.mode\) \{/{t=1} t && /await move\.read\(\)/{n++; if(/if AztecMove\.kept !== move \{ await move\.read\(\) \}/)k++} t && /^        }$/{t=0} END{exit !(n==1 && k==1)}' $AZTEC_MOVE \
  || { echo "✗ a send behind its sheet is read over when its sentence opens again"; exit 1; }
grep -q 'if Self.kept === self, steps.away != nil { steps.failAway(raw, nothingMoved: sure, next: next) }' $AZTEC_MOVE \
  || { echo "✗ a failure behind the sheet fails whatever is in the sheet"; exit 1; }
# A send that could not go behind its sheet ends its own run, never the other
# one there: that one would read as sent while it is still being proved.
! grep 'steps\.finishAway()' $AZTEC_MOVE | grep -qv 'if Self.kept === self, steps.away != nil { steps.finishAway()' \
  && awk '/AztecEngine.shared.call\("sendPrivately"/{a=NR} /steps.finish\(from: .aztec\)/{if(a && !b)b=NR} END{exit !(a && b)}' $AZTEC_MOVE \
  || { echo "✗ an Aztec send that ends marks whatever is behind the sheet as sent"; exit 1; }
grep -q 'let aztecMove = (aztec == .send ? AztecMove.kept : nil) ?? AztecMove()' Casberi/Casberi/Screens/MoveSentence.swift \
  || { echo "✗ Move opened on Aztec no longer shows the send behind its sheet"; exit 1; }
grep -q 'MoveStepCapsule(' Casberi/Casberi/Shell/RootShell.swift \
  || { echo "✗ the shell no longer draws a send behind its sheet"; exit 1; }
grep -q 'if let run = steps.away, !rowSaysIt(run) {' $ROWS_SWIFT \
  || { echo "✗ the shell's card ticks with nothing to draw, or draws the sheet's own run"; exit 1; }
# Landed, the card says it in place, holds, then goes; under
# Move's sheet, where the card is covered, the toast still says it.
grep -q 'guard steps.away?.started == started, steps.away?.ok == true else { return }' $ROWS_SWIFT \
  || { echo "✗ a landed card never goes, or takes a newer send with it"; exit 1; }
# Since 2026-12-06 the card is a slip of paper (`MoveSlip`): its steps print
# one step at a time, the last one's own words saying where it landed, then a stamp.
grep -q 'MoveSlip(run: run, now: now, head: head, stamp: stamp, torn: isTorn)' $ROWS_SWIFT \
  && grep -q 'return \[Line(id: id + 1, words: step.done, tone: .done)\]' Casberi/Casberi/Screens/MoveSlip.swift \
  || { echo "✗ the slip no longer prints where a send landed"; exit 1; }
grep -q 'if chrome.moveTray {' $ROWS_SWIFT \
  || { echo "✗ a send that lands under Move's sheet says nothing"; exit 1; }
awk '/guard ok == true, let run = steps.away else/{g=NR} /steps.clearAway\(\)/{if(g && !c)c=NR} /chrome.flash\(words\)/{f=NR} END{exit !(g && c && f && g<c && c<f)}' $ROWS_SWIFT \
  || { echo "✗ a send behind its sheet lands with no toast, or its capsule stays"; exit 1; }
# Railgun's send to someone goes behind its sheet after Face ID, and only it.
RAILGUN_MOVE=Casberi/Casberi/Screens/MoveRailgunPrivate.swift
[[ $(grep -c 'started(.send(.ethereum), away: true)' $RAILGUN_MOVE) -ge 2 ]] \
  || { echo "✗ a Railgun send to someone stays in its sheet"; exit 1; }
# Taking back goes behind its sheet too (2026-11-27): its
# signing is your account's Face ID, which iOS draws over anything, and the
# capsule's marks follow it there.
grep -q 'started(Self.takeBackPlan, away: true)' $RAILGUN_MOVE \
  || { echo "✗ taking back from Railgun keeps its sheet open (2026-11-27)"; exit 1; }
grep -q 'steps.mark(.signing, from: away)' $RAILGUN_MOVE \
  || { echo "✗ a take-back behind its sheet: the capsule never hears it signing"; exit 1; }
grep -q 'if away, let onAway, PrivateSendSteps.shared.sendAway(from: .railgun, landed: landed) {' $RAILGUN_MOVE \
  || { echo "✗ Railgun's sheet closes before Face ID, or over another send"; exit 1; }
awk '/\.task\(id: move\.mode\) \{/{t=1} t && /await move\.read\(\)/{n++; if(/if RailgunMove\.kept !== move \{ await move\.read\(\) \}/)k++} t && /^        }$/{t=0} END{exit !(n==1 && k==1)}' $RAILGUN_MOVE \
  || { echo "✗ a Railgun send behind its sheet is read over when its sentence opens again"; exit 1; }
grep -q 'guard mode == .deposit || !anotherIsGoing else {' $RAILGUN_MOVE \
  || { echo "✗ a second Railgun proof can start while one is behind its sheet"; exit 1; }
grep -q 'PrivateSendSteps.shared.mark(key, from: .railgun)' Casberi/Casberi/Model/RailgunEngine.swift \
  || { echo "✗ Railgun's engine no longer names itself, so its send behind the sheet never moves"; exit 1; }
echo "✓ a send behind its sheet: its own slot, the engine's words, one at a time, the shell's capsule"

# ── Private gas ───────────────────────────────────────────
# The shared private fee contract: used only on its rollup and at the address
# its own bytecode derives, never asked for more than is there, and a send
# that reached Aztec never sent twice. Each a failure that loses gas or sends
# money twice, and none of them shows on a screen.
FEES_SRC=$ENGINE/src/private-fees.js
grep -q "if (version !== PRIVATE_FEES.rollupVersion) {" $MAIN \
  || { echo "✗ main.js uses the private fee contract on a rollup it is not pinned to"; exit 1; }
grep -q "if (!derived.equals(AztecAddress.fromStringUnsafe(PRIVATE_FEES.address))) {" $MAIN \
  || { echo "✗ main.js registers the private fee contract without checking the address its bytecode derives"; exit 1; }
grep -q "additionalScopes: \[fpc.address\], maxAcceptableGasCost: cap," $MAIN \
  || { echo "✗ a private payment is measured with no ceiling: the contract keeps the whole declared limit"; exit 1; }
grep -q "    reached: sendsReached," $MAIN \
  || { echo "✗ a failed private send no longer asks whether it reached Aztec before it is tried again"; exit 1; }
# Pay many is the fifth: one private transaction for up to five.
(( $(grep -c "await sendOwn(wallet, " $MAIN) == 5 )) \
  || { echo "✗ Casberi's five sends (a claim, a private send, pay many, an exit, an authorization's take-back) no longer all pay through sendOwn"; exit 1; }
(( $(grep -c "sendOwn(wallet, " $MAIN) == 7 )) \
  || { echo "✗ sendOwn has a caller the pass does not know (its own line, the five sends, an app's authorization)"; exit 1; }
(( $(grep -c "\.send({ from: me" $MAIN) == 3 )) \
  || { echo "✗ a send in main.js goes around sendOwn (three are allowed: sendOwn's own two, waited on at once or once told its transaction, and the legacy gas claim)"; exit 1; }
(cd $ENGINE && node test/private-fees.test.mjs) || { echo "✗ the private gas checks failed"; exit 1; }
fees_mutant() { # name, perl expression, [address: also derive the contract's address]
  # Only a mutant of the pinned address needs the address derived. That
  # derivation starts native `bb` helpers, which have hung idle under load
  # (52 min on 2026-11-28, on a mutant of the send logic), so the logic
  # mutants run the logic alone; the unmutated run above still derives it.
  local skip=1; [[ ${3:-} == address ]] && skip=
  perl -0pe "$2" $FEES_SRC > $TMP/private-fees.js
  cmp -s $FEES_SRC $TMP/private-fees.js && { echo "✗ mutation '$1' changed nothing"; exit 1; }
  if (cd $ENGINE && SKIP_ADDRESS=$skip FEES=$TMP/private-fees.js node test/private-fees.test.mjs >/dev/null 2>&1); then
    echo "✗ mutation '$1' passed: the private gas checks cannot see it"; exit 1
  fi
  echo "✓ mutation '$1' fails the private gas checks"
}
fees_mutant "a deposit Aztec has not carried is minted" 's/    if \(!item\.ready\) continue;\n//'
fees_mutant "a mint that failed its measure is sent at the fixed limits" 's/UNMEASURED\.test\(words\(e\)\) && item\.amount >= ceiling/item.amount >= ceiling/'
fees_mutant "a private payment is measured past the balance" "s/await estimate\('private', balance\)/await estimate('private', ceiling)/"
fees_mutant "a send that reached Aztec is sent again" 's/    if \(reached\(\) !== before\) throw first;[^\n]*\n//'
fees_mutant "the second failure hides the first" 's/    \} catch \{\n      throw first;/    } catch (second) {\n      throw second;/'
fees_mutant "the pinned address is not the one the bytecode derives" 's/0x0516ebb4/0x0516ebb5/' address
fees_mutant "two sends choose how to pay at once" 's/    const mine = last\.then\(run\);/    const mine = Promise.resolve().then(run);/'
(( $(grep -c "ownTurn(() => sendPaying({" $MAIN) == 2 )) \
  || { echo "✗ Casberi's sends, or an app's, no longer take turns: two can be offered the same gas deposit"; exit 1; }

# ── An app's transaction pays as Casberi's own do ────────────
# It named no payer, so the account's own Fee Juice paid: an account whose
# gas is in the private fee contract could not pay for anything an app asked.
fees_mutant "an app's transaction skips the private balance" "s/  if \(privateBalance > 0n\) return 'private';\n//"
fees_mutant "a transaction naming its own payer is paid by Casberi" "s/  if \(payer\) return [^\n]*\n//"
fees_mutant "the app's scopes are dropped for the contract's" 's/\[\.\.\.\(opts\?\.additionalScopes \?\? \[\]\), \.\.\.\(paid\.additionalScopes \?\? \[\]\)\]/[...(paid.additionalScopes ?? [])]/'
fees_mutant "the app's own gas settings are kept over the measured ones" 's/fee: \{ \.\.\.\(opts\?\.fee \?\? \{\}\), gasSettings: paid\.fee\.gasSettings \}/fee: { gasSettings: paid.fee.gasSettings, ...(opts?.fee ?? {}) }/'
fees_mutant "an account with no gas is sent anyway" "s/    if \(ownHolds && !\(await ownHolds\(\)\)\) throw new Error\(NO_GAS\);\n//"
grep -q "if (method === 'sendTx' && !parsed\[0\]?.feePayer) {" $MAIN \
  || { echo "✗ an app's transaction with no payer is no longer paid as Casberi's own, or one with its own payer is rewritten"; exit 1; }
grep -q "pay: () => feeFor(wallet, appInteraction(wallet, payload, opts), gasJSON)," $MAIN \
  || { echo "✗ an app's transaction is no longer measured and capped as Casberi's own sends are"; exit 1; }
grep -q "const fee = method === 'sendTx' ? await appFeeKind(wallet, args) : '';" $MAIN \
  || { echo "✗ the approval sheet is no longer told how an app's transaction is paid"; exit 1; }
! grep -q "Paid from your Fee Juice" $MAIN \
  || { echo "✗ the sheet's fixed fee line is back: it said Fee Juice whatever paid"; exit 1; }

# ── What the relay sends on ─────────────────────────────────
# The page's nonce is one word on every request until the page loads again:
# sent on, it told Aztec's node which requests were one phone's. The server is
# compiled whole and handed the headers WebKit sends it.
SERVER=Casberi/Casberi/Model/Aztec/AztecEngineServer.swift
RELAY=$TMP/relay; mkdir $RELAY
cat > $RELAY/main.swift <<'SWIFT'
import Foundation
final class AztecProver: @unchecked Sendable {
    static let shared = AztecProver()
    func call(_ body: Data, _ reply: @escaping @Sendable (Data?) -> Void) {}
}
enum AztecEngine { static func service(for url: URL) -> String? { nil } }
enum IngestSupport { static func sendRequest(_ r: URLRequest, service: String?) async -> (Data, HTTPURLResponse)? { nil } }
let needed = ["content-type": "application/json", "accept": "*/*", "range": "bytes=0-33554431"]
let page = needed.merging(["host": "127.0.0.1:48713", "origin": "http://127.0.0.1:48713", "referer": "http://127.0.0.1:48713/",
                           "connection": "keep-alive", "content-length": "12", "accept-encoding": "gzip, deflate", "accept-language": "fr-CA,fr;q=0.9",
                           "user-agent": "Mozilla/5.0 (iPhone)", "sec-fetch-site": "same-origin", "cookie": "a=b", "priority": "u=3, i",
                           "x-casberi-engine": "5e1f", "x-casberi-target": "https://node", "x-casberi-method": "POST"]) { a, _ in a }
let sent = AztecEngineServer.forwarded(page)
guard sent == needed else { print("  ✗ sent on: \(sent)"); exit(1) }
SWIFT
swiftc -Onone -o $RELAY/run $SERVER $RELAY/main.swift 2>$RELAY/err || { grep 'error:' $RELAY/err; echo "✗ the relay harness did not compile"; exit 1; }
$RELAY/run || { echo "✗ Aztec's node is sent more than it needs, or less"; exit 1; }
relay_mutant() { # name, sed expression
  sed "$2" $SERVER > $RELAY/Mutant.swift
  cmp -s $SERVER $RELAY/Mutant.swift && { echo "✗ mutation '$1' changed nothing"; exit 1; }
  swiftc -Onone -o $RELAY/mrun $RELAY/Mutant.swift $RELAY/main.swift 2>/dev/null || { echo "✗ mutation '$1' did not compile"; exit 1; }
  if $RELAY/mrun >/dev/null 2>&1; then echo "✗ mutation '$1' passed: the relay check cannot see it"; exit 1; fi
  echo "✓ mutation '$1' fails the relay check"
}
relay_mutant "the page's nonce goes to Aztec's node" 's/\["content-type", "accept", "range"\]/["content-type", "accept", "range", "x-casberi-engine"]/'
relay_mutant "the phone's languages go to Aztec's node" 's/\["content-type", "accept", "range"\]/["content-type", "accept", "range", "accept-language"]/'
relay_mutant "a proving file is asked for whole" 's/\["content-type", "accept", "range"\]/["content-type", "accept"]/'
# The relay sets no header but those, and still answers only its own page.
[[ $(grep -c 'forHTTPHeaderField: field' $SERVER) -eq 1 ]] \
  && grep -qF 'for (field, value) in Self.forwarded(request.headers) { forward.setValue(value, forHTTPHeaderField: field) }' $SERVER \
  || { echo "✗ the relay sends on headers the check above does not see"; exit 1; }
awk '/private func handle\(/{h=NR} h && /guard let sent = request.headers\["x-casberi-engine"\], !sent.isEmpty, sent == servedNonce else \{/{g=NR} h && /relay\(request, reply: reply\)/{r=NR} END{exit !(g && r && g<r)}' $SERVER \
  || { echo "✗ the relay answers a request without the page's nonce: any app on the phone could use it"; exit 1; }
# What the installed packages ask with. A new header here is one to allow above.
CRS=$ENGINE/node_modules/@aztec-foundation/bb.js/dest/browser/crs/net_crs.js
RPC=$ENGINE/node_modules/@aztec-labs/foundation/dest/json-rpc/client/fetch.js
[[ -f $CRS && -f $RPC ]] || { echo "✗ Aztec's proving files or its node are asked for from somewhere new: read what they send"; exit 1; }
[[ $(tr -d '\n' < $CRS | grep -oE 'headers: *\{[^}]*\{' | tr -d ' ' | sort -u) == 'headers:{Range:`bytes=0-${' ]] \
  && [[ $(tr -d '\n ' < $RPC | grep -oE 'headers:\{[^}]*\}' | sort -u) == "headers:{'content-type':'application/json',...extraHeaders}" ]] \
  || { echo "✗ Aztec's packages send a header the relay does not know"; exit 1; }
echo "✓ the relay sends on what the body is, what is taken, and which part of a file; the page's nonce stays"

echo "aztec connect self-test: ok"
