#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Shield bridge self-test — the words Casberi
# writes to Shield's contracts and the guards around them:
#
#   Casberi/Casberi/Model/Aztec/ShieldWire.swift
#     — depositCalldata   (the portal's depositToAztecPrivate, cleanHands blank)
#     — withdrawCalldata  (the portal's withdraw, finishing an exit on Ethereum)
#     — leafID            (the outbox's key for "already withdrawn")
#     — message(in:)      (the deposit's event: what Aztec will carry)
#
# Expected bytes were encoded by viem (tools/aztec-account) on 2026-11-04;
# Shield's portal is unverified on Etherscan, so its ABI is Shield's own web
# app's. Every failure below moves real money wrong:
#
#   • the two signature tuples swapped — the deposit reverts, or worse, a
#     Clean Hands (government ID) slot filled by the Passport limit;
#   • a withdraw whose path offset is off — the portal reverts, and the money
#     waits on Ethereum while the app says it can be finished;
#   • a leaf id off by the tree's depth — a finished exit offered again forever;
#   • an exit that pays another address than its sentence names, one the
#     co-signer never approved, an authwit for the
#     bridge instead of its minter proxy (the burn reverts after proving), or a
#     content hash under another selector (the exit can never be finished);
#   • any request to Proof of Clean Hands (ID) — Passport only.
#
#   Casberi/Casberi/Model/Aztec/BrowserEthereum.swift — your account as an
#   Ethereum provider on Human Passport's page: a page that could send, sign
#   for another chain or account, read accounts before connecting, or get a
#   hash signed dressed as a message. In Apps on Aztec's browser it sends:
# only there, only connected, only from your account on
#   Ethereum to a named address, the value read exactly, an approval read
#   with its limit, and never a raw transaction or a batch. That browser says
#   it is a Mac, so RainbowKit's phone picker does not drop Casberi.
#   A sign-in (EIP-4361) is read into words only for the page's own site.
set -euo pipefail
cd "$(dirname "$0")/.."

WIRE="Casberi/Casberi/Model/Aztec/ShieldWire.swift"
PROVIDER="Casberi/Casberi/Model/Aztec/BrowserEthereum.swift"
APP="Casberi/Casberi/Model/Aztec/ShieldBridge.swift"
ENGINE="tools/aztec-engine/src/main.js"
for f in "$WIRE" "$PROVIDER" "$APP" "$ENGINE"; do [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }; done

# ── The app half, read ──────────────────────────────────────────────────
grep -q 'shield.human.tech' Casberi/Casberi/Model/NetworkReach.swift \
  || { echo "✗ Shield's host is not declared in NetworkReach"; exit 1; }
if grep -n 'attestation/poch\|cleanHands"\]\s*=' "$APP" "$WIRE" | grep -v '^\s*[0-9]*:\s*///' | grep -q .; then
  echo "✗ Shield's Proof of Clean Hands (government ID) is asked for: Passport only"; exit 1
fi
grep -q '"shieldExit", \[asset.symbol, units, recipient, text, AztecGas.unminted\]' "$APP" \
  && grep -q 'recipient: recipient, transaction: transaction' "$APP" \
  || { echo "✗ an exit no longer pays exactly the address in its sentence, or keeps another"; exit 1; }
grep -q 'try await AztecCoSign.approve(' "$APP" \
  || { echo "✗ an exit no longer asks the co-signer first"; exit 1; }
grep -q "caller: AztecAddress.fromStringUnsafe(asset.proxy), call: burn" "$ENGINE" \
  || { echo "✗ the exit's authwit no longer names the bridge's minter proxy: the burn reverts after proving"; exit 1; }
grep -q "Buffer.from('69328dec', 'hex')" "$ENGINE" \
  || { echo "✗ the exit's content is no longer withdraw(address,uint256,address)'s: it could never be finished"; exit 1; }
grep -q "proxyClass: '0x18fa95a66c31125278bf4d07166e30fff3ad7e12b232710bf7e376f36f2d4b8a'" "$ENGINE" \
  || { echo "✗ the minter proxy's class is no longer pinned"; exit 1; }

# ── Private gas, read ─────────────────────────────────────
# Gas goes to the shared private fee contract and the next send mints it.
# Each line below is a wiring a screen cannot show: a send that never offers
# its waiting deposit pays in public; one that never records what it minted
# offers a spent deposit for ever; a private deposit claimed on its own would
# name the account as that claim's payer.
GAS="Casberi/Casberi/Model/Aztec/AztecGas.swift"
# Carried private gas is not on its way: it waits in the fee
# contract for the next send, which may be days, and counts as gas.
grep -q 'return state(waiting: sentUnread || gas.contains { !$0.claimed && $0.ready != true },' "$GAS" \
  && grep -q 'inside: inside + carried(gas), own: own)' "$GAS" \
  && grep -q 'where !deposit.claimed && deposit.isPrivate && deposit.ready != true {' "$GAS" \
  && grep -q 'AztecAccountStore.shared.markGasReady(deposit.nonce)' "$GAS" \
  || { echo "✗ private gas Aztec has carried reads On its way again until the next send"; exit 1; }
grep -q 'let carried = AztecGas.carried(store.snapshot.gas ?? \[\])' Casberi/Casberi/Screens/FeedScreen+WalletAztec.swift \
  && grep -q 'holding.gasUnits + AztecGas.carried(store.snapshot.gas ?? \[\])' Casberi/Casberi/Screens/FeedScreen+WalletAztec.swift \
  || { echo "✗ the gas row says None, or leaves out gas Aztec has carried"; exit 1; }
MOVE="Casberi/Casberi/Screens/MoveAztecPrivate.swift"
(( $(cat "$APP" "$MOVE" | grep -c 'AztecGas.unminted\]) as? \[String: Any\]') == 4 )) \
  || { echo "✗ one of the four sends (a claim, a private send, pay many, an exit) no longer offers the waiting gas deposits"; exit 1; }
(( $(cat "$APP" "$MOVE" | grep -c 'AztecGas.spent(by: out)') == 3 )) \
  || { echo "✗ one of the three sends no longer records the gas deposit it minted"; exit 1; }
grep -q 'where !deposit.claimed && !deposit.isPrivate {' "$GAS" \
  || { echo "✗ a private gas deposit is claimed on its own: that claim names the account as its payer"; exit 1; }
grep -q 'plan\["kind"\] as? String ?? "own"' "$GAS" && grep -q 'kind: plan.kind)' "$GAS" \
  || { echo "✗ a gas deposit no longer keeps where the engine sent it"; exit 1; }
if grep -q 'needs 30 AZTEC' "$MOVE"; then
  echo "✗ a move-in is stopped again for want of AZTEC: gas is bought with what is moved"; exit 1
fi
grep -q 'YourAccountSwap.checked(quote, sell: sell, amount: units, chainId: net.chainId)' "$GAS" \
  || { echo "✗ gas is bought through calls Swap's own check has not read"; exit 1; }
grep -q 'bought >= leastBought' "$GAS" \
  || { echo "✗ a gas sale that buys almost nothing is sent anyway"; exit 1; }
# ETH and WETH are two choices (user: "we can't call weth eth"):
# only an ETH pick wraps, with WETH's own deposit(), before anything else.
(( $(grep -c '(wraps ? wrapCall(asset, needs: max(0, wanted - held) + (Decimal(string: sale ?? "0") ?? 0)) : nil).map { \[\$0\] } ?? \[\]' "$APP") == 2 )) \
  || { echo "✗ a move-in in ETH no longer wraps it first, in both ways in"; exit 1; }
grep -q '"amount": units, "tokenSymbol": asset.symbol, "tokenDecimals": asset.decimals\]' "$APP" \
  || { echo "✗ Shield's limit is asked without the amount: an exit is refused"; exit 1; }
# Out as in: the key signs in for a send out that fits its day
# out, the co-signer past it, and the day out is counted after it went.
grep -q 'if let key = await exitKey(usd: usd) {' "$APP" && grep -q 'if !byCoSigner, let usd { ShieldKey.noteMovedOut(usd) }' "$APP" \
  && grep -q 'usd <= max(0, mine.screeningUSD - ShieldKey.movedOutToday()) else { return nil }' "$APP" \
  || { echo "✗ a send out of Aztec under \$100 a day no longer goes through this iPhone's key"; exit 1; }
# Pay many on Aztec: five payments at most, all in one
# transaction, every one read by your co-signer, Aztec to Aztec only.
ENGJS="tools/aztec-engine/src/main.js"
grep -q 'const MAX_PAYS = 5;' "$ENGJS" && grep -q 'pays.length > MAX_PAYS) throw' "$ENGJS" \
  && grep -q 'new BatchCall(wallet, sends)' "$ENGJS" \
  || { echo "✗ the engine no longer sends every payment in one transaction of five at most"; exit 1; }
grep -q 'static let maxPays = 5' "$MOVE" && grep -q 'pays.count < Self.maxPays - 1' "$MOVE" \
  || { echo "✗ Add another no longer stops at five payments"; exit 1; }
grep -q 'let every = allPays ?? \[(recipient, units)\]' "$MOVE" && grep -q '}.joined(separator: "; "))' "$MOVE" \
  || { echo "✗ your co-signer no longer reads every payment"; exit 1; }
grep -q '&& (move.pays.isEmpty || move.toAztec) && !DemoMode.isActive' "$MOVE" \
  || { echo "✗ several payments can go to an Ethereum address"; exit 1; }
grep -q 'want += paysUnits' "$MOVE" \
  || { echo "✗ the kept payments are no longer counted against what you hold"; exit 1; }
# A send from Aztec writes its Activity row when it is sent.
(( $(grep -c 'PrivateActivity.landAztec(hash:' "$MOVE") == 2 )) \
  && grep -q '"https://aztecscan.xyz/tx-effects/' Casberi/Casberi/Model/FreshReceive.swift \
  || { echo "✗ a send from Aztec, or out of it, no longer lands an Activity row"; exit 1; }
# Its row names where it went, and one hold sends once (user, 2026-11-29).
grep -q 'activityTitle(figure: figure, to: who, on: "Aztec")' "$MOVE" && grep -q 'on: "Ethereum"),' "$MOVE" \
  || { echo "✗ a send from Aztec no longer names where it went in its Activity row"; exit 1; }
awk '/guard let recipient, toAztec \|\| toEthereum else/{s=1} s&&/stage = .working\(String\(localized: "Confirm with Face ID"\)\)/{ok=1} s&&/PrivateRootKey.unlock/{exit} END{exit !ok}' "$MOVE" \
  || { echo "✗ a send from Aztec leaves Hold to send live through Face ID: a second hold sends again"; exit 1; }
# A payment in on Aztec is told and landed; your own claim is not one.
STORE="Casberi/Casberi/Model/Aztec/AztecAccountStore.swift"
# What a claim brings is expected in the one place it is marked claimed, once,
# whoever finds it; a reading that sees a rise looks for such a claim first.
awk '/func markShieldClaimed\(/,/^    }/' "$STORE" | tr '\n' ' ' | grep -q '!d.claimed else { return }.*claimed = true.*expect(symbol: d.symbol, units: d.amountUnits)' \
  && awk '/func refresh\(\) async/,/^    }/' "$STORE" | awk '/await ShieldBridge.findClaimed\(\)/{a=NR} /noticeIncoming\(/{b=NR} END{exit !(a && b && a<b)}' \
  && grep -q 'let rise = now - was - (expected\[h.name\] ?? 0)' "$STORE" \
  && grep -q 'if let before { noticeIncoming(before: before, after: snapshot.holdings, whole: read.whole) }' "$STORE" \
  && grep -q '(expectedIn, missedIn) = Self.stillExpected(expectedIn, missed: missedIn, before: before, after: after, whole: whole, now: .now)' "$STORE" \
  && grep -q 'awayOnly: false' "$STORE" \
  || { echo "✗ a payment in on Aztec is no longer told, or your own claim is told as one"; exit 1; }
# A deposit already claimed on Aztec is arrived, asked before it is claimed again.
awk '/"shieldClaimed", \[d.symbol, String\(d.nonce\), d.messageHash\]/{a=NR} /"shieldClaim", \[d.symbol/{b=NR} END{exit !(a && b && a<b)}' "$APP" \
  && awk '/static func settle\(\) async/,/^    }/' "$APP" | awk '/if await foundClaimed\(d\) \{/{a=NR} /"shieldClaim", \[d.symbol/{b=NR} END{exit !(a && b && a<b)}' \
  && grep -q 'messageSpent(wallet, AztecAddress.fromStringUnsafe(asset.bridge), messageHash, secret)' "$ENGJS" \
  || { echo "✗ a deposit whose claim landed unseen says On its way forever"; exit 1; }
# Human Passport's door wherever its score is named.
grep -q 'if case .overDailyCap = problem { HumanPassportDoor { passport = true } }' "$MOVE" \
  && grep -q 'if move.failedForScore { HumanPassportDoor { passport = true } }' "$MOVE" \
  && grep -q 'forScore: reason == "needs_passport"' "$APP" \
  && ! grep -rq '"https://app.passport.xyz"' "$MOVE" \
  || { echo "✗ a place that names the Passport score lost its door, or spells the link itself"; exit 1; }
# Receive says Aztec's real wait; pay many declares gas for its
# payments; a send out ready to finish is said.
grep -q 'Fact(label: ready, value: String(localized: "In about 20 seconds"))' Casberi/Casberi/Model/ReceiveWords.swift \
  && grep -q 'sendOwn(wallet, interaction, gasJSON, holdsGas(wallet), pays.length, key, tellSent(symbol, pays))' "$ENGJS" \
  && grep -q 'const limits = Gas.from(limitsFor(payments));' "$ENGJS" \
  && grep -q 'await AztecArrivals.tellReadyExits()' "$STORE" \
  && grep -q 'guard case .ready = await ShieldBridge.state(of: exit) else { continue }' Casberi/Casberi/Model/Aztec/AztecArrivals.swift \
  || { echo "✗ Receive's Aztec wait, pay many's gas or the ready-to-finish notice is gone"; exit 1; }
# Aztec accounts by name: the book keys and takes them, Send
# lists them first, and a send offers to save who it paid.
grep -q 'AztecAddressText.isAztec(token) || RailgunSwap.isPrivateAddress(token)' Casberi/Casberi/Model/AddressBook.swift \
  && grep -q 'ENS.isHexAddress(canonical) || AztecAddressText.isAztec(canonical) ? canonical.lowercased()' Casberi/Casberi/Model/AddressBook.swift \
  && grep -q 'var out: \[Suggestion\] = AddressBook.shared.aztecAccounts' "$MOVE" \
  && grep -q 'AddressBook.shared.setName(savingName, for: address, networks: \["aztec"\])' "$MOVE" \
  && grep -q 'out.append(MoveDeckStep(id: "name", word: String(localized: "Name"), value: String(localized: "Save"), glyph: "person.crop.circle.badge.plus") {' "$MOVE" \
  && grep -q 'line: "Ethereum · " + AddressTail.short(e.address)' "$MOVE" \
  && grep -q 'AddressBook.shared.entry(for: to).map { "\\(\$0.name) · \\(AddressTail.short(to))" }' "$MOVE" \
  || { echo "✗ an Aztec account can no longer be saved, or Send no longer offers the saved ones"; exit 1; }
grep -q 'static let wrapSelector = "0xd0e30db0"' "$APP" \
  || { echo "✗ the wrap is not WETH's deposit()"; exit 1; }
grep -q '\["USDC", "ETH", "WETH"\].compactMap' "$MOVE" && grep -q 'var wraps: Bool { mode == .deposit && symbol == "ETH" }' "$MOVE" \
  || { echo "✗ ETH and WETH are no longer separate choices going into Aztec"; exit 1; }

# ── A deposit arrives on its own ──────────────────────────
# The claim ran only while Move's Aztec sentence stood. It is now asked from
# three places through one door, and what a screen cannot show is the door:
# a second caller of the two settles would prove one claim twice, a claim
# that lands no Activity row arrives unsaid, and a row drawn in the demo or
# a sample outside DEBUG shows money nobody sent.
ARRIVE="Casberi/Casberi/Model/Aztec/AztecArrivals.swift"
STORE="Casberi/Casberi/Model/Aztec/AztecAccountStore.swift"
HOLD="Casberi/Casberi/Screens/FeedScreen+WalletAztec.swift"
[[ -f "$ARRIVE" ]] || { echo "✗ $ARRIVE not found"; exit 1; }
CALLERS=$(grep -rlE 'await (ShieldBridge|AztecGas)\.settle\(\)' Casberi/Casberi --include='*.swift' | sort | tr '\n' ' ')
[[ "$CALLERS" == "$ARRIVE " ]] \
  || { echo "✗ a claim is asked outside AztecArrivals.settle(), where two askers prove it twice: $CALLERS"; exit 1; }
grep -q 'guard AztecProver.isAvailable, !DemoMode.isActive, waiting || hasUnderway, !settling else { return }' "$ARRIVE" \
  && awk '/static func settle\(\) async/{s=1} s&&/settling = true/{a=NR} s&&/defer \{ settling = false \}/{b=NR} s&&/await AztecGas.settle\(\)/{g=NR} s&&/await ShieldBridge.settle\(\)/{c=NR} END{exit !(a && b && g && c && a<b && b<g && g<c)}' "$ARRIVE" \
  || { echo "✗ a claim pass is no longer one at a time, gas first, or runs in the demo or with no prover"; exit 1; }
awk '/func warm\(\)/,/^    }/' "$STORE" | grep -q 'await AztecArrivals.settle()' \
  && awk '/private var aztecArriving/,/^    }/' "$HOLD" | grep -q 'await AztecArrivals.settle()' \
  && grep -q 'func settle() async { await AztecArrivals.settle() }' "$MOVE" \
  || { echo "✗ a deposit is claimed only while Move's sentence stands again: the Wallet's open, its Holdings row or Move no longer asks"; exit 1; }
awk '/static func settle\(\) async/{s=1} s&&/markShieldClaimed\(d.nonce\)/{m=NR} s&&/PrivateActivity.land\(hash: d.transaction,/{l=NR} s&&/await AztecAccountStore.shared.refresh\(\)/{r=NR} END{exit !(m && l && r && m<l && l<r)}' "$APP" \
  || { echo "✗ a claimed deposit no longer lands its Activity row, or lands it before the claim stood"; exit 1; }
# The empty place is its header at $0 (the row went).
grep -q 'ForEach(store.arriving) { deposit in' "$HOLD" \
  && grep -q 'out.append(HomePlace(id: Self.homeAztecPlace, name: "Aztec", usd: aztecUSD.usd,' "Casberi/Casberi/Screens/FeedScreen+HomeHead.swift" \
  || { echo "✗ Holdings no longer draws a deposit on its way into Aztec, or Aztec's place when it is empty"; exit 1; }
grep -q 'return DemoMode.isActive ? \[\] : (snapshot.shield ?? \[\]).filter { !$0.claimed }' "$STORE" \
  || { echo "✗ a deposit on its way is drawn in the demo, or after it was claimed"; exit 1; }
awk '/var arriving: \[ShieldDeposit\]/,/^    }/' "$STORE" | awk '/#if DEBUG/{d=1} /#endif/{d=0} /aztecArrivingSample"\)/{if(!d) bad=1; seen=1} END{exit !(seen && !bad)}' \
  || { echo "✗ the sample deposit (-aztecArrivingSample) can draw in a shipped build"; exit 1; }

# ── Nothing is lost when Casberi closes mid-move (2026-12-15) ────────────
# A deposit's claim number is drawn at random and an exit can only be claimed
# with its transaction: each is kept BEFORE the wait that may never answer.
UNDER="Casberi/Casberi/Model/Aztec/AztecUnderway.swift"
awk '/static func depositFromCoSigner/{s=1} /static func depositFromKey/{s=0} s&&/addUnderway\(/{a=NR} s&&/"to": asset.portal, "data": deposit/{b=NR} END{exit !(a && b && a<b)}' "$APP" \
  && awk '/static func depositFromKey/{s=1} s&&/addUnderway\(/{a=NR} s&&/ShieldKey.send\(to: asset.portal, data: deposit/{b=NR} END{exit !(a && b && a<b)}' "$APP" \
  && (( $(grep -A1 'gas?.writeDown()' "$APP" | grep -c 'YourAccountChain.appCalls(calls') == 2 )) \
  && awk '/static func send\(_ planned: Plan/{s=1} s&&/planned.writeDown\(\)/{a=NR} s&&/privateCalls\(/{if(!b)b=NR} END{exit !(a && b && a<b)}' "$GAS" \
  || { echo "✗ a move into Aztec is sent before its claim number is kept: closed at the wrong moment, the money can never be claimed"; exit 1; }
grep -q 'await AztecUnderway.find()' "$ARRIVE" && grep -q 'ShieldBridge.exitSent(body)' Casberi/Casberi/Model/Aztec/AztecEngine.swift \
  && grep -q "tx => native('engineExitSent'" "$ENGJS" \
  && awk '/wait: NO_WAIT/{a=NR} /onSent\(txHash.toString\(\)\)/{b=NR} /return waitForTx\(/{c=NR} END{exit !(a && b && c && a<b && b<c)}' "$ENGJS" \
  || { echo "✗ a payment out of Aztec is kept only once its block is seen, or a lost move in is never looked for"; exit 1; }

# A private send is read back from nowhere: both kinds say so when Aztec's node
# takes them, and the row is landed then, before the block is awaited.
grep -q "const tellSent = (symbol, pays) => tx => native('engineSent', { tx, symbol, pays });" "$ENGJS" \
  && grep -q 'tellSent(symbol, \[{ to, units }\]))' "$ENGJS" \
  && grep 'static let messages' Casberi/Casberi/Model/Aztec/AztecEngine.swift | grep -q '"engineSent"' \
  && grep -q 'AztecMove.sent(body)' Casberi/Casberi/Model/Aztec/AztecEngine.swift \
  && awk '/static func sent\(_ body/,/^    }/' "$MOVE" | grep -q 'land(tx, symbol: symbol, pays:' \
  || { echo "✗ a private send within Aztec is written down only once its block is seen: Casberi closed meanwhile, it left no record"; exit 1; }
# One Casberi closed on is asked about later, and its row goes only on Aztec's
# own word that it is gone, half an hour on: sooner, a node that has not heard
# of it yet says the same, and a send that lands late would lose its row.
asked_later() { # MoveAztecPrivate, AztecAccountStore
  grep -q 'didSet { if let data = try? JSONEncoder().encode(unseen) { DefaultsWrite.set(data, forKey: unseenKey) } }' "$1" \
    && grep -q 'private static let goneAfter: TimeInterval = 1800' "$1" \
    && awk '/static func askUnseen\(\)/,/^    }/' "$1" | tr '\n' ' ' | grep -q 'timeIntervalSince(at) > goneAfter {.*let gone = answer\["gone"\] as? Bool else { continue }.*if gone {.*PrivateActivity.drop(.*}.*unseen\[tx\] = nil' \
    && [[ "$(grep -c 'PrivateActivity.drop(' "$1")" == 1 ]] \
    && awk '/func warm\(\)/,/^    }/' "$2" | grep -q 'await AztecMove.askUnseen()' \
    && awk '/func onRollup\(/,/^    }/' "$2" | grep -q 'AztecMove.forgetUnseen()'
}
asked_later "$MOVE" "$STORE" || { echo "✗ a private send Aztec dropped reads as sent for good, or one that lands late loses its row"; exit 1; }
# A claim is claimed once Ethereum has it, never when it is sent.
awk '/static func finishUnlinked/,/^    }/' "$APP" | grep -q 'markExitWithdrawn' \
  && { echo "✗ an unlinked claim is marked claimed when it is sent: held or dropped, nothing offers it again"; exit 1; }
awk '/static func claimLanded/,/^    }/' "$APP" | awk '/guard try await FreshSigner.landed\(hash/{a=NR} /markExitWithdrawn\(/{b=NR} END{exit !(a && b && a<b)}' \
  && awk '/static func finishUnlinked/,/^    }/' "$APP" | awk '/if let last = claimSent\[/{a=NR} /RailgunPocket.senderAddress\(\)/{b=NR} /FreshSigner.send\(/{c=NR} /try await claimLanded\(exit, hash: hash/{d=NR} END{exit !(a && b && c && d && a<b && b<c && c<d)}' \
  || { echo "✗ an unlinked claim is no longer followed until it lands, or one already sent is paid for again"; exit 1; }
# A claim is kept as sent before the node answers, and let go only when the
# node itself would not take it: no answer at all may still mean it is out.
claim_kept() {
  awk '/static func finishUnlinked/,/^    }/' "$1" | tr '\n' ' ' | grep -q 'maxFee: fees.maxFee) { sent, _ in.*claimSent\[exit.transaction\] = (hash: sent, at: .now).*} catch FreshSigner.Failure.refused(let why) {.*claimSent\[exit.transaction\] = nil.*throw FreshSigner.Failure.refused(why)'
}
claim_kept "$APP" || { echo "✗ a claim whose broadcast was not answered is forgotten, and its gas is paid a second time"; exit 1; }
# A balance Ethereum would not give is not zero: the whole amount would be
# handed over a second time.
(( $(grep -c 'async let heldRead = AztecMove.balanceRead(' "$APP") == 2 )) \
  && (( $(grep -c 'guard let heldUnits = await heldRead, let held = Decimal(string: heldUnits) else {' "$APP") == 2 )) \
  || { echo "✗ a move into Aztec takes an unread balance for an empty one, and funds its signer twice"; exit 1; }

# Gas added from Send is not the send, and gas on its way pays nothing yet.
! grep -q 'topUp { _ in }; move.stage = .done' "$MOVE" && grep -q 'if AztecGas.coming { stage = .gasComing; return }' "$MOVE" \
  && grep -q '!AztecGas.needed, !AztecGas.coming { keepPick(); stage = .ready }' "$MOVE" \
  && (( $(grep -c 'gasJSON, holdsGas(wallet)' "$ENGJS") == 3 )) \
  || { echo "✗ adding gas reads as a sent payment, or Send offers its hold before the gas has arrived"; exit 1; }

# ── The wire, run ──────────────────────────────────────────────────────
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/main.swift" <<'EOF'
import Foundation
var failed = 0
func check(_ ok: Bool, _ what: String) { if !ok { failed += 1; print("✗ \(what)") } }

let sig = "0x" + String(repeating: "11", count: 32) + String(repeating: "22", count: 32) + "1b"
let limit = ShieldBridge.Limit(maxAmount: "1000000000", nonce: "7", deadline: "1767225600", signature: sig)
let deposit = ShieldBridge.depositCalldata(units: "25000000",
    secretHash: "0x0abc000000000000000000000000000000000000000000000000000000000def", limit: limit)
check(deposit == "0x62470a1000000000000000000000000000000000000000000000000000000000017d78400abc000000000000000000000000000000000000000000000000000000000def0000000000000000000000000000000000000000000000000000000000000080000000000000000000000000000000000000000000000000000000000000012000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000800000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000003b9aca000000000000000000000000000000000000000000000000000000000000000007000000000000000000000000000000000000000000000000000000006955b90000000000000000000000000000000000000000000000000000000000000000800000000000000000000000000000000000000000000000000000000000000041111111111111111111111111111111111111111111111111111111111111111122222222222222222222222222222222222222222222222222222222222222221b00000000000000000000000000000000000000000000000000000000000000",
      "depositToAztecPrivate is not viem's bytes")

let withdraw = ShieldBridge.withdrawCalldata(recipient: "0xef4d9e1f4e9e2dd9e747b53f4be3d04bfa935f2d", units: "5000000",
    epoch: "812", checkpoints: "3", leaf: "5",
    path: ["0x" + String(repeating: "aa", count: 32), "0x" + String(repeating: "bb", count: 32), "0x00" + String(repeating: "cc", count: 31)])
check(withdraw == "0xaab5a3f1000000000000000000000000ef4d9e1f4e9e2dd9e747b53f4be3d04bfa935f2d00000000000000000000000000000000000000000000000000000000004c4b400000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000032c0000000000000000000000000000000000000000000000000000000000000003000000000000000000000000000000000000000000000000000000000000000500000000000000000000000000000000000000000000000000000000000000e00000000000000000000000000000000000000000000000000000000000000003aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaabbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb00cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc",
      "the portal's withdraw is not viem's bytes")
check(ShieldBridge.withdrawCalldata(recipient: "0xef4d", units: "1", epoch: "1", checkpoints: "1", leaf: "0", path: ["0xzz"]) == nil,
      "a sibling that is not hex was written anyway")

check(ShieldBridge.leafID(leaf: "5", depth: 3) == "13", "leaf id is not 2^depth + leaf")
check(ShieldBridge.leafID(leaf: "0", depth: 0) == "1", "leaf id of a one-message epoch")
check(ShieldBridge.word(decimal: "115792089237316195423570985008687907853269984665640564039457584007913129639935") == String(repeating: "f", count: 64),
      "2^256 - 1 is not one full word")
check(ShieldBridge.word(decimal: "115792089237316195423570985008687907853269984665640564039457584007913129639936") == nil,
      "2^256 overflowed into a word")

// The deposit's event, as a receipt carries it (amount after fee 24,875,000; leaf 702).
let words = ["00000000000000000000000000000000000000000000000000000000017b8ff8",
             "000000000000000000000000000000000000000000000000000000000001e848",
             "0abc000000000000000000000000000000000000000000000000000000000def",
             "00967aa4307fc16f08f3dc9a0b2974ebe4ce4905d7b4dc7fff3a97283e89719a",
             "00000000000000000000000000000000000000000000000000000000000002be"]
let portal = ShieldBridge.assets[0].portal
let receipt: [String: Any] = ["logs": [
    ["address": "0x0000000000000000000000000000000000000001", "topics": [ShieldBridge.depositTopic], "data": "0x" + words.joined()],
    ["address": portal.uppercased().replacingOccurrences(of: "0X", with: "0x"), "topics": [ShieldBridge.depositTopic], "data": "0x" + words.joined()],
]]
let m = ShieldBridge.message(in: receipt, portal: portal)
check(m?.amount == "24875000", "the deposit's amount after fee")
check(m?.key == "0x00967aa4307fc16f08f3dc9a0b2974ebe4ce4905d7b4dc7fff3a97283e89719a", "the deposit's message key")
check(m?.index == "702", "the deposit's leaf index")
check(ShieldBridge.message(in: ["logs": [receipt["logs"].map { ($0 as! [[String: Any]])[0] }!]], portal: portal) == nil,
      "another contract's event was read as Shield's portal")

exit(failed == 0 ? 0 : 1)
EOF
xcrun swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone -o "$TMP/run" "$WIRE" "$TMP/main.swift" 2>"$TMP/err" || { cat "$TMP/err"; echo "✗ the wire did not compile"; exit 1; }
"$TMP/run" || exit 1

# ── A reading, run ─────────────────────────────────────────────────────
# The store's own two answers, lifted from its file: what a reading keeps of
# the last one, and what counts as a payment in. An unread side taken for zero
# empties the balance, then calls all of it a payment.
mkdir -p "$TMP/read.d" "$TMP/read.m"
{ echo 'import Foundation'; echo 'enum Store {'
  awk '/^    struct Holding: Codable/,/^    }/' "$STORE"
  awk '/^    static let priced:/,/^    \]/' "$STORE"
  awk '/^    static func risen\(/,/^    }/' "$STORE"
  awk '/^    static func kept\(/,/^    }/' "$STORE"
  awk '/^    static func stillExpected\(/,/^    }/' "$STORE"
  echo '}'; } > "$TMP/read.d/store.swift"
cat > "$TMP/read.d/main.swift" <<'EOF'
import Foundation
typealias Row = Store.Holding
var failed = 0
func check(_ ok: Bool, _ what: String) { if !ok { failed += 1; print("✗ reading: \(what)") } }
let usdc = Store.priced.first { $0.value == "usdc" }!.key, weth = Store.priced.first { $0.value == "weth" }!.key
func row(_ a: String, _ name: String, _ p: String?, _ o: String? = "0", decimals: Int? = 6, kind: Row.Kind = .token) -> Row {
    Row(kind: kind, address: a, name: name, decimals: decimals, privateUnits: p, publicUnits: o)
}
func paid(_ before: [Row], _ after: [Row], _ expected: [String: Decimal] = [:]) -> [Decimal] {
    Store.risen(before: before, after: after, expected: expected).map(\.units)
}
let held = [row(usdc, "USDC", "120000000"), row(weth, "WETH", "0", decimals: 18)]

// What was not read keeps its last reading, and the reading its time.
let side = Store.kept(held, under: [row(usdc, "USDC", nil), held[1]])
check(side.rows == held && !side.whole, "a private side the node refused emptied the balance")
check(paid(side.rows, held).isEmpty, "a balance read again after a refusal was called a payment")
let missing = Store.kept(held, under: [held[1]])
check(Set(missing.rows.map(\.id)) == Set(held.map(\.id)) && !missing.whole, "a token left out of the answer left the balance")
let good = Store.kept(held, under: [row(usdc, "USDC", "0"), held[1]])
check(good.rows[0].privateUnits == "0" && good.whole, "a balance spent to zero kept its old figure")
let gas = [row("0x03", "Fee Juice", "5", kind: .feeJuice)]
let gasUnread = Store.kept(gas, under: [row("0x03", "Fee Juice", nil, "7", kind: .feeJuice)])
check(gasUnread.rows == [row("0x03", "Fee Juice", "5", "7", kind: .feeJuice)] && gasUnread.whole, "unread private gas read as none, or dated the money")
let other = row("0x99", "Token", "4")
check(Store.kept(held + [other], under: held).rows == held, "a token with no price was kept after the account let it go")

// Not read is not zero.
check(paid([row(usdc, "USDC", nil), held[1]], held).isEmpty, "a balance never read was called a payment")
check(paid([held[1]], held).isEmpty, "a Shield token missing last time was called a payment")
// A payment in still is one, and your own claim is not.
let risen = [row(usdc, "USDC", "128000000"), held[1]]
check(paid(held, risen) == [8_000_000], "a payment in was not told")
check(paid(held, risen, ["USDC": 8_000_000]).isEmpty, "your own claim was called a payment")
check(paid(held, risen, ["USDC": 3_000_000]) == [5_000_000], "a payment beside your own claim was not told")
check(paid(held, held + [other]) == [4], "a new token paid in was not told")

// A claim not shown yet is waited for, and not for good.
let t0 = Date(timeIntervalSince1970: 1_800_000_000), want: [String: Decimal] = ["USDC": 8_000_000]
func still(_ left: [String: Decimal], _ missed: [String: Date], _ after: [Row], whole: Bool = true, at s: TimeInterval) -> (left: [String: Decimal], missed: [String: Date]) {
    Store.stillExpected(left, missed: missed, before: held, after: after, whole: whole, now: t0.addingTimeInterval(s))
}
let first = still(want, [:], held, at: 0)
check(first.left == want && first.missed == ["USDC": t0], "a claim read before its notes synced is called a payment next")
check(still(first.left, first.missed, risen, at: 9_000).left.isEmpty, "a claim that showed is still expected")
check(still(first.left, first.missed, held, at: 60).left == want, "a claim is given up on within a minute")
check(still(first.left, first.missed, held, whole: false, at: 9_000).left == want, "a claim is given up on by a reading that was not whole")
check(still(want, [:], held, whole: false, at: 0).missed.isEmpty, "a reading that was not whole counts as one gone by")
check(still(first.left, first.missed, held, at: 301).left.isEmpty, "a claim that never shows hides the next payment for good")
let part = still(want, [:], [row(usdc, "USDC", "123000000"), held[1]], at: 0)
check(part.left == ["USDC": 5_000_000], "what is left of a claim shown in part is wrong")
exit(failed == 0 ? 0 : 1)
EOF
xcrun swiftc -Onone -o "$TMP/read" "$TMP/read.d/store.swift" "$TMP/read.d/main.swift" 2>"$TMP/rerr" || { cat "$TMP/rerr"; echo "✗ the reading did not compile"; exit 1; }
"$TMP/read" || exit 1
read_mutant() { # name, perl expression
  perl -0pe "$2" "$TMP/read.d/store.swift" > "$TMP/read.m/store.swift"
  cmp -s "$TMP/read.d/store.swift" "$TMP/read.m/store.swift" && { echo "✗ mutation '$1' changed nothing"; exit 1; }
  xcrun swiftc -Onone -o "$TMP/readm" "$TMP/read.m/store.swift" "$TMP/read.d/main.swift" 2>/dev/null || { echo "✗ mutation '$1' did not compile"; exit 1; }
  if "$TMP/readm" >/dev/null 2>&1; then echo "✗ mutation '$1' passed: the checks cannot see it"; exit 1; fi
}
read_mutant "an unread side is zero" 's/h\.privateUnits \?\? was\.privateUnits/h.privateUnits/'
read_mutant "a balance never read is a payment" 's/guard !unread else \{ continue \}//'
read_mutant "your own claim is a payment" 's/ - \(expected\[h\.name\] \?\? 0\)//'
read_mutant "a claim is expected for good" 's/if whole, let since = missed\[name\], now\.timeIntervalSince\(since\) > 300 \{ continue \}//'
read_mutant "a claim is given up on at once" 's/timeIntervalSince\(since\) > 300/timeIntervalSince(since) >= 0/'
file_mutant() { # name, check, file, perl expression, further arguments
  local name="$1" check="$2" src="$3" expr="$4"; shift 4
  perl -0pe "$expr" "$src" > "$TMP/drift.swift"
  cmp -s "$src" "$TMP/drift.swift" && { echo "✗ mutation '$name' changed nothing"; exit 1; }
  if "$check" "$TMP/drift.swift" "$@"; then echo "✗ mutation '$name' passed: the checks cannot see it"; exit 1; fi
}
file_mutant "a claim is kept only once answered" claim_kept "$APP" 's/claimSent\[exit\.transaction\] = \(hash: sent, at: \.now\)//'
file_mutant "a send is believed gone in two minutes" asked_later "$MOVE" 's/goneAfter: TimeInterval = 1800/goneAfter: TimeInterval = 120/' "$STORE"
file_mutant "a send with no answer loses its row" asked_later "$MOVE" 's/if gone \{/if true {/' "$STORE"
echo "✓ a reading: an unread side keeps its last figure, and only a payment is called one"

# ── The provider, run ──────────────────────────────────────────────────
mkdir -p "$TMP/prov.d"; cat > "$TMP/prov.d/main.swift" <<'EOF'
import Foundation
var failed = 0
func check(_ ok: Bool, _ what: String) { if !ok { failed += 1; print("✗ provider: \(what)") } }
let me = "0x1111111111111111111111111111111111111111"
let other = "0x2222222222222222222222222222222222222222"
func need(_ m: String, _ p: [Any], _ c: Bool = true, sends: Bool = false) -> BrowserEthereum.Need {
    let json = String(data: try! JSONSerialization.data(withJSONObject: p), encoding: .utf8)!
    return BrowserEthereum.need(method: m, paramsJSON: json, account: me, connected: c, sends: sends)
}
func signs(_ n: BrowserEthereum.Need) -> Bool {
    switch n { case .signText, .signTyped: true; default: false }
}
check(need("eth_accounts", [], false) == .answer(.result("[]")), "accounts read before connecting")
check(need("eth_requestAccounts", [], false) == .connect, "a connect not asked")
check(need("eth_sendTransaction", [[:]]) == .answer(.unsupported), "a page can send")
check(need("eth_sign", [me, "0x" + String(repeating: "ab", count: 32)]) == .answer(.unsupported), "raw eth_sign answered")
check(need("wallet_switchEthereumChain", [["chainId": "0x2105"]]) != .answer(.result(nil)), "another chain accepted")
check(need("personal_sign", ["0x68656c6c6f", me]) == .signText("hello"), "a hex message not read as its text")
check(need("personal_sign", [me, "0x68656c6c6f"]) == .signText("hello"), "params the other way round")
check(need("personal_sign", ["0x68656c6c6f", other]) == .answer(.wrongAccount), "signed for another account")
check(!signs(need("personal_sign", ["0x00ff10aa", me])), "bytes that are not text signed")
check(!signs(need("personal_sign", ["0x68656c6c6f", me], false)), "signed before connecting")
check(!signs(need("eth_signTypedData_v4", [me, "{\"domain\":{\"chainId\":8453},\"primaryType\":\"X\"}"])), "typed data for Base signed")
check(signs(need("eth_signTypedData_v4", [me, "{\"domain\":{\"chainId\":1,\"name\":\"P\"},\"primaryType\":\"X\"}"])), "typed data for Ethereum refused")
check(!signs(need("eth_signTypedData_v4", [other, "{\"domain\":{\"chainId\":1},\"primaryType\":\"X\"}"])), "typed data for another account")
check(need("eth_call", [[:], "latest"]) == .read(method: "eth_call", params: []), "a read not passed through")
// Typed data a contract can spend is refused (security review 2026-12-18).
check(!signs(need("eth_signTypedData_v4", [me, "{\"domain\":{\"chainId\":1,\"name\":\"USD Coin\"},\"primaryType\":\"Permit\"}"])), "a Permit signed")
check(!signs(need("eth_signTypedData_v4", [me, "{\"domain\":{\"chainId\":1,\"name\":\"Permit2\"},\"primaryType\":\"PermitSingle\"}"])), "a Permit2 signed")
check(!signs(need("eth_signTypedData_v4", [me, "{\"domain\":{\"chainId\":1,\"verifyingContract\":\"0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48\"},\"primaryType\":\"X\"}"])), "typed data naming a contract signed")
check(!signs(need("eth_signTypedData_v4", [me, "{\"domain\":{\"chainId\":1},\"primaryType\":\"SafeTx\"}"])), "a SafeTx signed")
check(BrowserEthereum.sameSite("app.passport.xyz", "passport.xyz") && BrowserEthereum.sameSite("passport.xyz", "app.passport.xyz"), "a subdomain is not the same site")
check(!BrowserEthereum.sameSite("evil.xyz", "passport.xyz") && !BrowserEthereum.sameSite("passport.xyz.evil.com", "passport.xyz"), "another site is the same site")
check(!BrowserEthereum.sameSite("evil.github.io", "foo.github.io"), "two sites under one public suffix are the same site")
check(need("eth_chainId", []) == .answer(.result("\"0x1\"")), "chain is not Ethereum")

// Sending: Apps on Aztec's browser only.
let olla = "0x3333333333333333333333333333333333333333"
func sends(_ tx: [String: Any], _ c: Bool = true) -> BrowserEthereum.Need { need("eth_sendTransaction", [tx], c, sends: true) }
func isSend(_ n: BrowserEthereum.Need) -> Bool { if case .send = n { true } else { false } }
check(!isSend(need("eth_sendTransaction", [["to": olla, "data": "0x"]])), "a page that may not send sends")
check(!isSend(sends(["to": olla, "data": "0x"], false)), "a send before connecting")
check(!isSend(sends(["from": other, "to": olla, "data": "0x"])), "a send from another account")
check(!isSend(sends(["data": "0x6080"])), "a contract made from a page")
check(!isSend(sends(["to": me, "data": "0x0d582f13" + String(repeating: "0", count: 128)])), "a page made the account call itself")
check(!isSend(sends(["to": olla, "data": "0x610b5925" + String(repeating: "0", count: 64)])), "a page enabled a module")
check(!isSend(sends(["to": "0x75cf11467937ce3F2f357CE24ffc3DBF8fD5c226", "data": "0x"])), "a page reached the 4337 module")
check(!isSend(sends(["to": olla, "data": "0x", "chainId": "0x2105"])), "a send on Base")
check(!isSend(sends(["to": olla, "data": "0xzz"])), "data that is not hex sent")
check(!isSend(sends(["to": "0x12", "data": "0x"])), "a send to something that is not an address")
check(sends(["from": me.uppercased().replacingOccurrences(of: "0X", with: "0x"), "to": olla, "data": "0xABCD", "value": "0xde0b6b3a7640000"])
      == .send(to: olla, data: "0xabcd", value: "1000000000000000000"), "one ETH not read as 10^18 wei")
check(sends(["to": olla, "input": "0x01"]) == .send(to: olla, data: "0x01", value: "0"), "`input` not read as the data")
check(!isSend(need("eth_sendRawTransaction", ["0x02"], sends: true)), "a raw transaction sent")
check(!isSend(need("wallet_sendCalls", [[:]], sends: true)), "a batch sent")
check(BrowserEthereum.decimal(hexQuantity: "0x" + String(repeating: "f", count: 64))
      == "115792089237316195423570985008687907853269984665640564039457584007913129639935", "uint256 max not exact")
check(BrowserEthereum.decimal(hexQuantity: "0x0") == "0", "zero")
let spender = "4444444444444444444444444444444444444444"
let capped = BrowserEthereum.approval("0x095ea7b3" + String(repeating: "0", count: 24) + spender
                                      + String(repeating: "0", count: 56) + "05f5e100")
check(capped == BrowserEthereum.Approval(spender: "0x" + spender, amount: "100000000", unlimited: false), "a 100 USDC approval misread")
let noLimit = BrowserEthereum.approval("0x095ea7b3" + String(repeating: "0", count: 24) + spender + String(repeating: "f", count: 64))
check(noLimit?.unlimited == true, "an approval with no limit read as limited")
check(BrowserEthereum.approval("0xa9059cbb" + String(repeating: "0", count: 128)) == nil, "a transfer read as an approval")

// Connected as your co-signer: it never sends, a page that
// connects again is asked again, and anything else keeps the connection.
check(BrowserEthereum.asCoSigner(method: "eth_sendTransaction", connected: true, sends: false).sends == false, "the co-signer sends where the page may not")
check(BrowserEthereum.asCoSigner(method: "eth_sendTransaction", connected: true, sends: true).sends == true, "the co-signer cannot pay where the page may send")
check(BrowserEthereum.hexQuantity(decimal: "1000000000000000000") == "0xde0b6b3a7640000", "one ETH not 0xde0b6b3a7640000")
check(BrowserEthereum.hexQuantity(decimal: "0") == "0x0", "zero not 0x0")
let maxWei = "115792089237316195423570985008687907853269984665640564039457584007913129639935"
check(BrowserEthereum.hexQuantity(decimal: maxWei).flatMap { BrowserEthereum.decimal(hexQuantity: $0) } == maxWei, "uint256 max does not survive decimal to hex and back")
check(BrowserEthereum.hexQuantity(decimal: "12a") == nil && BrowserEthereum.hexQuantity(decimal: "") == nil, "a value that is not digits sent")
// The co-signer's shortfall: 0.01 ETH at 1 gwei from
// nothing needs 0.01 + 0.0006 (300,000 gas, twice the price); enough needs none.
check(BrowserEthereum.topUp(balanceHex: "0x0", valueWei: "10000000000000000", gasPriceHex: "0x3b9aca00") == "10600000000000000", "an empty co-signer's top-up misread")
check(BrowserEthereum.topUp(balanceHex: "0x2386f26fc10000", valueWei: "10000000000000000", gasPriceHex: "0x3b9aca00") == "600000000000000", "a top-up not just the difference")
check(BrowserEthereum.topUp(balanceHex: "0xde0b6b3a7640000", valueWei: "10000000000000000", gasPriceHex: "0x3b9aca00") == nil, "a funded co-signer asked to be topped up")
check(BrowserEthereum.topUp(balanceHex: "0x0", valueWei: "1", gasPriceHex: "0x0") == "100000000000000", "a top-up not rounded up to 0.0001 ETH")
check(BrowserEthereum.isTransactionHash("0x" + String(repeating: "ab", count: 32)) && !BrowserEthereum.isTransactionHash("0x1234"), "a transaction hash misread")
check(BrowserEthereum.asCoSigner(method: "eth_requestAccounts", connected: true, sends: true).connected == false, "connecting again is not asked again")
check(BrowserEthereum.asCoSigner(method: "wallet_requestPermissions", connected: true, sends: true).connected == false, "permissions again are not asked again")
check(BrowserEthereum.asCoSigner(method: "personal_sign", connected: true, sends: true).connected == true, "the co-signer's sign-in loses its connection")
check(BrowserEthereum.asCoSigner(method: "eth_accounts", connected: false, sends: true).connected == false, "connected without connecting")
// A sign-in your account gave, then a connect within five minutes: the app
// turned it down, so Connect is asked again, co-signer first.
let signed = Date(timeIntervalSince1970: 1_000_000)
check(BrowserEthereum.asksAgainAfterSign(method: "eth_requestAccounts", signedAt: signed, now: signed.addingTimeInterval(20), hasCoSigner: true), "a retry after a sign-in not asked again")
check(!BrowserEthereum.asksAgainAfterSign(method: "eth_requestAccounts", signedAt: signed, now: signed.addingTimeInterval(20), hasCoSigner: false), "asked again with no co-signer to offer")
check(!BrowserEthereum.asksAgainAfterSign(method: "eth_requestAccounts", signedAt: signed, now: signed.addingTimeInterval(400), hasCoSigner: true), "asked again long after the sign-in")
check(!BrowserEthereum.asksAgainAfterSign(method: "eth_requestAccounts", signedAt: nil, now: signed, hasCoSigner: true), "asked again with no sign-in")
check(!BrowserEthereum.asksAgainAfterSign(method: "eth_accounts", signedAt: signed, now: signed.addingTimeInterval(20), hasCoSigner: true), "a read of accounts asked again")
// A sign-in, read: Private Inference's own message, 2026-11-07.
let siwe = """
privateinference.gg wants you to sign in with your Ethereum account:
0x1111111111111111111111111111111111111111

By signing, you are proving you own this wallet and logging in. This does not initiate a transaction or cost any fees.

URI: https://privateinference.gg
Version: 1
Chain ID: 1
Nonce: f81269978ee92638ef58cd06eb50a0662ab6d40c314b37a6e7dd8d78036ba01f
Issued At: 2026-11-07T19:04:37.804Z
Resources:
- https://privy.io
"""
let si = BrowserEthereum.signIn(siwe)
check(si?.site == "privateinference.gg" && si?.address == me, "a sign-in's site or account misread")
check(si?.statement == "By signing, you are proving you own this wallet and logging in. This does not initiate a transaction or cost any fees.", "a sign-in's sentence misread")
check(si?.chainId == "1" && si?.expires == nil && si?.resourceHosts == ["privy.io"], "a sign-in's chain, expiry or resources misread")
check(si?.isFor(host: "privateinference.gg") == true, "a sign-in for its own page read as another site's")
check(si?.isFor(host: "privateinference.gg.evil.xyz") == false, "a sign-in for another site read as this page's")
let otherURI = siwe.replacingOccurrences(of: "URI: https://privateinference.gg", with: "URI: https://evil.xyz/login")
check(BrowserEthereum.signIn(otherURI)?.isFor(host: "privateinference.gg") == false, "a sign-in whose URI is another site's read as this page's")
let otherDomain = siwe.replacingOccurrences(of: "privateinference.gg wants", with: "evil.xyz wants")
check(BrowserEthereum.signIn(otherDomain)?.isFor(host: "privateinference.gg") == false, "a sign-in naming another site read as this page's")
let schemed = siwe.replacingOccurrences(of: "privateinference.gg wants", with: "https://privateinference.gg:443 wants")
check(BrowserEthereum.signIn(schemed)?.isFor(host: "privateinference.gg") == true, "a sign-in naming its scheme and port misread")
let noStatement = siwe.replacingOccurrences(of: "By signing, you are proving you own this wallet and logging in. This does not initiate a transaction or cost any fees.\n\n", with: "")
check(BrowserEthereum.signIn(noStatement) != nil && BrowserEthereum.signIn(noStatement)?.statement == nil, "a sign-in with no sentence misread")
check(BrowserEthereum.signIn("Hello from privateinference.gg") == nil, "a plain message read as a sign-in")
check(BrowserEthereum.signIn(siwe.replacingOccurrences(of: "Nonce: ", with: "Nonc: ")) == nil, "a sign-in with no nonce read as one")
// Apps on Aztec's browser says it is a Mac: RainbowKit's
// isMobile() and its isSafari() read the agent alone.
let agent = BrowserEthereum.desktopAgent(majorVersion: 26)
check(agent.range(of: "iPhone|iPod|iPad|android", options: [.regularExpression, .caseInsensitive]) == nil, "the agent reads as a phone to RainbowKit")
check(agent.range(of: #"Version/([0-9._]+).*Safari"#, options: .regularExpression) != nil, "the agent is not Safari's")
check(agent.contains("Macintosh") && agent.contains("Version/26.0 "), "the agent is not this phone's Safari on a Mac")
exit(failed == 0 ? 0 : 1)
EOF
xcrun swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone -o "$TMP/prov" "$PROVIDER" "$TMP/prov.d/main.swift" 2>"$TMP/perr" || { cat "$TMP/perr"; echo "✗ the provider did not compile"; exit 1; }
"$TMP/prov" || exit 1
if grep -n "eth_sendRawTransaction\|wallet_sendCalls" "$PROVIDER" | grep -v '^\s*[0-9]*:\s*///' | grep -q .; then
  echo "✗ the provider names a raw or batch send: one call per eth_sendTransaction only"; exit 1
fi
# Sending is on nowhere a shipped build reaches: Casberi
# stopped connecting to Aztec apps (2026-12-06), whose links and tiles were
# its doors. ProbeHooks is DEBUG's (`-aztecAppEthereum`),
# compiled out of every shipped build.
DOORS=$(grep -rln "sends: true" Casberi/Casberi '--include=*.swift' | sort | tr '\n' ' ')
[[ "$DOORS" == "Casberi/Casberi/Shell/ProbeHooks.swift " ]] \
  || { echo "✗ sending is on beyond DEBUG's door: $DOORS"; exit 1; }
# Aztec apps are not connected any more (2026-12-06): no relay, no tiles.
! grep -rqE 'AztecAppsStore|AztecApps\.|casberiRelay' Casberi/Casberi '--include=*.swift' \
  || { echo "✗ Aztec apps are connected to your Aztec account again (removed 2026-12-06)"; exit 1; }
# Aztec's directory is deleted: of its thirteen apps, one worked on a phone.
! grep -rq 'aztec.network/apps' Casberi/Casberi \
  || { echo "✗ Aztec's directory is back"; exit 1; }
# The account shows once you have it, and a pull never starts the engine cold.
grep -q 'shown.used || (YourAccountKey.address != nil && AztecProver.isAvailable)' Casberi/Casberi/Model/Aztec/AztecAccountStore.swift \
  && grep -q 'guard isShown, shown.used || addressKnown else { return false }' Casberi/Casberi/Model/Aztec/AztecAccountStore.swift \
  || { echo "✗ the Aztec account waits for first use to show, or a pull starts the engine for someone who never opened Aztec"; exit 1; }
# The engine starts before it is asked, after the launch draws and with no finger down.
grep -q 'AztecAccountStore.shared.warm()' Casberi/Casberi/Model/MoveWarm.swift \
  && awk '/func warm\(\)/,/^    }/' Casberi/Casberi/Model/Aztec/AztecAccountStore.swift | grep -q 'await GestureGate.idle()' \
  && awk '/func warm\(\)/,/^    }/' Casberi/Casberi/Model/Aztec/AztecAccountStore.swift | grep -q 'AztecProver.isAvailable, !DemoMode.isActive' \
  || { echo "✗ Your Aztec account's engine starts only when asked (a 51 s cold start), or starts under a finger, in the demo or on the Mac"; exit 1; }
# An app that refused your account, and no co-signer: say so and offer to add one.
grep -q 'return reconnecting && coSigner == nil && addCoSigner != nil' Casberi/Casberi/Screens/AztecBrowser.swift \
  && grep -q 'chrome.openYourAccount(at: FeedScreen.SecurityAnchor.account.id)' Casberi/Casberi/Screens/AztecBrowser.swift \
  || { echo "✗ a person with no co-signer is asked the same Connect again after an app refused their account"; exit 1; }
grep -q 'if case .notChecked = simulated.checked' "Casberi/Casberi/Model/YourAccountChain.swift" \
  || { echo "✗ an app's call may be signed without being run on Ethereum first"; exit 1; }
# Only the browser that may send, and zk.money's claim page, say they are a Mac.
grep -q 'if ethereum && (sends || desktop) {' Casberi/Casberi/Screens/AztecBrowser.swift \
  && grep -q 'page.customUserAgent = BrowserEthereum.desktopAgent(' Casberi/Casberi/Screens/AztecBrowser.swift \
  || { echo "✗ Apps on Aztec's browser sends the phone's agent: RainbowKit's phone picker drops Casberi"; exit 1; }
# The Mac agent without sending is zk.money's claim page alone, which never sends.
[[ "$(grep -rl 'desktop: true' Casberi/Casberi --include='*.swift' | tr '\n' ' ')" == "Casberi/Casberi/Screens/ThingSheetView.swift " ]] \
  && grep -q 'AztecBrowserView(url: link.url, ethereum: true, desktop: true, throughTor: true)' Casberi/Casberi/Screens/ThingSheetView.swift \
  || { echo "✗ a page other than zk.money's claim says it is a Mac without sending, or the claim page may send"; exit 1; }
[[ $(grep -c 'customUserAgent' Casberi/Casberi/Screens/AztecBrowser.swift) -eq 1 ]] \
  || { echo "✗ the browser's agent is set more than once"; exit 1; }
# The co-signer's sign-in has its own one-method pairing, never the kept
# Signer session (Safe approvals only), and is checked against the key.
grep -q 'connect(signer: signer, chainIds: \[chainId\], method: appMethod' Casberi/Casberi/Model/YourAccountSignerLink.swift \
  || { echo "✗ an app's sign-in rides the Signer's kept session"; exit 1; }
grep -q 'EcRecover.address(digest: digest, signature: signature)?.caseInsensitiveCompare(signer)' Casberi/Casberi/Model/YourAccountSignerLink.swift \
  || { echo "✗ an app's sign-in is passed on without recovering to the co-signer"; exit 1; }
# An app's send by the co-signer runs on Ethereum from the co-signer first,
# goes to its wallet from its own address only.
grep -q '"eth_estimateGas", \[tx\]' Casberi/Casberi/Screens/AztecBrowser.swift \
  || { echo "✗ the co-signer's send asks its wallet without running first"; exit 1; }
grep -q 'guard tx\["from"\]?.caseInsensitiveCompare(signer) == .orderedSame' Casberi/Casberi/Model/YourAccountSignerLink.swift \
  || { echo "✗ the co-signer's wallet is asked to send from another address"; exit 1; }
# A co-signer that cannot pay is offered a top-up from your account, and the
# send runs again before its wallet is asked.
grep -q 'if let toppedUp = await topUp(signer: signer, value: value, host: host)' Casberi/Casberi/Screens/AztecBrowser.swift \
  && grep -q 'guard await runsFrom(tx) else' Casberi/Casberi/Screens/AztecBrowser.swift \
  || { echo "✗ the co-signer's top-up is skipped, or its send is not run again"; exit 1; }
# Connected, the request goes and the wallet is opened onto it, with Ask
# again: a wallet left in the background misses it.
grep -q 'await sent(door(of: pairing.topic))' Casberi/Casberi/Model/YourAccountSignerLink.swift \
  || { echo "✗ an app's sign-in never opens the wallet onto its request"; exit 1; }
# Every app's ask is the one sheet's own (`signs`, `sends`), so both are read
# there, and the browser must use them.
for ask in signs sends; do
  body=$(awk "/static func $ask\\(/,/^    }/" Casberi/Casberi/Screens/SignerRequestSheet.swift)
  [[ "$body" == *'resend: ask.resends,'* && "$body" == *'sent: { ask.ask(kept: $0) }'* ]] \
    && grep -q "SignerRequestSheet.$ask(" Casberi/Casberi/Screens/AztecBrowser.swift \
    || { echo "✗ the browser's co-signer $ask with no Ask again or wallet door"; exit 1; }
done
# The Signer sheet waits for the ask sheet to leave: raised while it slid
# away, it went with it and nothing showed (build 951).
[[ $(grep -c 'await untilAskSheetGone()' Casberi/Casberi/Screens/AztecBrowser.swift) -ge 2 ]] \
  || { echo "✗ the Signer sheet is raised over a leaving ask sheet"; exit 1; }
# The provider's own mutations: each must fail the run.
pmutate() { # label, perl expression
  sed -e '' "$PROVIDER" > "$TMP/prov.swift"
  perl -0pi -e "$2" "$TMP/prov.swift"
  cmp -s "$PROVIDER" "$TMP/prov.swift" && { echo "✗ mutation '$1' changed nothing (its anchor drifted)"; exit 1; }
  if xcrun swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone -o "$TMP/pmut" "$TMP/prov.swift" "$TMP/prov.d/main.swift" 2>/dev/null && "$TMP/pmut" >/dev/null; then
    echo "✗ mutation survived: $1"; exit 1
  fi
}
pmutate "any page sends" 's/guard sends else \{ return \.answer\(\.unsupported\) \}//'
pmutate "send from any account" 's/from\.lowercased\(\) != account\.lowercased\(\)/false/'
pmutate "value divided wrong" 's/Wide\.decimal\(hexDigits: lower\.dropFirst\(2\)\)/Wide.decimal(hexDigits: lower.dropFirst(3))/'
pmutate "every approval unlimited" 's/unlimited: amountWord\.prefix\(2\) == "ff"/unlimited: true/'
pmutate "the co-signer sends anywhere" 's/\["eth_requestAccounts", "wallet_requestPermissions"\]\.contains\(method\), sends\)/["eth_requestAccounts", "wallet_requestPermissions"].contains(method), true)/'
pmutate "a top-up without the fee" 's/let need = v \+ p \* topUpGas \* 2/let need = v/'
pmutate "a wei value read as hex wrong" 's/let q = cur \/ 16/let q = cur \/ 10/'
pmutate "a retry never asked again" 's/return since >= 0 && since < retryWindow/return false/'
pmutate "a sign-in for any site" 's/guard site == h else \{ return false \}//'
pmutate "the agent says iPhone" 's/Macintosh; Intel Mac OS X 10_15_7/iPhone; CPU iPhone OS 18_0 like Mac OS X/'
pmutate "the co-signer is not asked again" 's/\(connected && !\["eth_requestAccounts", "wallet_requestPermissions"\]\.contains\(method\),/(connected,/'

# ── Mutations: the checks above catch what they claim ───────────────────
# **Into Aztec from your co-signer.** Shield's portal takes a
# deposit only from the wallet whose score it signed (its "For" variant is
# Shield's router's alone), so a co-signer deposit is the co-signer's own
# send of the plain deposit, signed in by the co-signer, and Move reaches it
# only when your account is not eligible and your co-signer is.
grep -q 'let limit = try await limit(.intoAztec, asset: asset, units: units, account: coSigner, aztec: aztec, coSigner: true)' "$APP" \
  || { echo "✗ the co-signer's deposit is not signed in by the co-signer"; exit 1; }
grep -q 'try await coSend(\["from": coSigner, "to": asset.portal, "data": deposit, "value": "0x0"\]' "$APP" \
  || { echo "✗ the co-signer's deposit is not the co-signer's own send of the plain deposit"; exit 1; }
! grep -q '6641be24\|depositToAztecPrivateFor(' "$APP" "$WIRE" \
  || { echo "✗ a deposit-for call is written: only Shield's router may make one (NotTrustedForwarder)"; exit 1; }
grep -q 'PersonalSign.digest(message), signer: account' "$APP" \
  || { echo "✗ the co-signer's sign-in is not checked against the message Casberi wrote"; exit 1; }
MOVEAZ="Casberi/Casberi/Screens/MoveAztecPrivate.swift"
awk '/if !standing.sanctioned, let found = await signersRead\?\.first \{/{a=NR} /if theirs.eligible, !theirs.sanctioned \{/{b=NR} /viaCoSigner = found/{c=NR} END{exit !(a && b && c && a<b && b<c)}' "$MOVEAZ" \
  && grep -q 'if account.sanctioned || (viaCoSigner == nil && keyOption == nil) {' "$MOVEAZ" \
  || { echo "✗ Move deposits into Aztec other than from your co-signer or your Shield key: a Safe's sign-in is refused by Shield"; exit 1; }
# **THE SHIELD KEY FOR EVERYONE.** The key is the way in;
# the co-signer only past the key's day; it signs in on the phone; its sends
# pass FreshTx's allowlist, whose pinned pairs are ShieldWire's own.
grep -q 'guard viaCoSigner != nil else { return key }' "$MOVEAZ" \
  && grep -q 'return (amountUSD ?? 0) <= left ? key : nil' "$MOVEAZ" \
  && grep -q 'let left = max(0, mine.screeningUSD - ShieldKey.movedToday())' "$MOVEAZ" \
  && grep -q 'if let moved { ShieldKey.noteMoved(moved) }' "$MOVEAZ" \
  || { echo "✗ the Shield key is not the way in up to its day, or its day is not counted"; exit 1; }
grep -q 'if let key = ShieldKey.address, key.lowercased() == account.lowercased() {' "$APP" \
  && grep -q 'signature = try ShieldKey.signIn(message)' "$APP" \
  || { echo "✗ the Shield key does not sign in on this phone"; exit 1; }
grep -q 'guard let tx = FreshTx.Tx(shield: account,' Casberi/Casberi/Model/Aztec/ShieldKey.swift \
  || { echo "✗ the Shield key signs a transaction its allowlist did not build"; exit 1; }
for pair in "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48:0x6c34d66633ffc36be2dfddc7b0c652fbb305e74c" \
            "0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2:0x477a911f76c44a5d3e5e692c59945263f61426c4"; do
  tok="${pair%%:*}"; portal="${pair##*:}"
  grep -q "ethToken: \"$tok\"" "$WIRE" && grep -q "portal: \"$portal\"" "$WIRE" \
    && grep -q "(\"$tok\", \"$portal\")" Casberi/Casberi/Model/FreshTx.swift \
    || { echo "✗ FreshTx's Shield pairs drifted from ShieldWire's assets"; exit 1; }
done
! grep -q 'ShieldBridge.deposit(\|static func deposit(' "$MOVEAZ" "$APP" \
  && ! grep -q 'Sign in to Shield with your account' "$APP" \
  || { echo "✗ your account signs in to Shield again: its signature is refused, over 256 characters"; exit 1; }
# Any amount: typed, never a list; Send and run() both wait on a clear amount.
! grep -q 'usdcSteps\|wethSteps' "$MOVEAZ" \
  || { echo "✗ Move's Aztec amount is a fixed list again"; exit 1; }
grep -q 'guard stage == .ready, amountOK, let units' "$MOVEAZ" \
  || { echo "✗ an Aztec move runs without a clear amount"; exit 1; }
grep -q 'move.stage == .ready && move.amountOK &&' "$MOVEAZ" \
  || { echo "✗ Send stands lit over an unclear amount"; exit 1; }
grep -q 'guard let coSigner = found, let theirs, theirs.eligible, !theirs.sanctioned else {' "$APP" \
  && (( $(grep -c 'limit = try await Self.limit(.outOfAztec, asset: asset, units: units, account: coSigner, aztec: aztec, coSigner: true)' "$APP") == 2 )) \
  && grep -q 'where refused.overLimit {' "$APP" \
  || { echo "✗ an exit signs in to Shield other than by your co-signer"; exit 1; }
# In as out: a limit used up, or this iPhone's key tied to another Aztec
# account, passes to the co-signer, and with none the refusal is said.
passes_on() {
  awk '/ShieldBridge.depositFromKey\(/{k=NR} k&&/where refused.overLimit \{/{r=NR} r&&/guard viaCoSigner != nil else \{ throw refused \}/{g=NR} g&&/ShieldBridge.depositFromCoSigner\(/{c=NR} END{exit !(k && r && g && c)}' "$1" \
    && (( $(grep -c 'if linkedElsewhere(reason: reason, why: why) { throw linkedFailure(coSigner: coSigner) }' "$2") == 2 ))
}
passes_on "$MOVEAZ" "$APP" \
  || { echo "✗ a move into Aztec stops at this iPhone's Shield key with a co-signer that could make it"; exit 1; }
sed 's/where refused.overLimit {/where refused.forScore {/' "$MOVEAZ" > "$TMP/moveaz.swift"
passes_on "$TMP/moveaz.swift" "$APP" && { echo "✗ a move in that never passes to the co-signer goes unseen"; exit 1; }
sed 's/if linkedElsewhere(reason: reason, why: why) { throw/if false { throw/' "$APP" > "$TMP/shieldapp.swift"
passes_on "$MOVEAZ" "$TMP/shieldapp.swift" && { echo "✗ a tied key that is not passed over goes unseen"; exit 1; }
grep -q 'guard stage == .reading || stage == .ready else { return }' "$MOVEAZ" \
  || { echo "✗ a refresh behind the stored balance can undo a move under way"; exit 1; }
grep -q 'if typed.hasPrefix(".") { typed = "0" + typed }' "$MOVEAZ" \
  || { echo "✗ \".5\" no longer reads as half: Send stays off"; exit 1; }
grep -q 'case moreThanHeld' "$MOVEAZ" && grep -q 'want > have' "$MOVEAZ" \
  || { echo "✗ an amount over what you hold is not said"; exit 1; }

# **The way into Aztec, as steps.** Shield takes a deposit only
# from a wallet with a Human Passport score, and a Safe can hold none, so the
# score is the co-signer's. Before, Move said "Yours 0" and offered Human
# Passport to someone with no co-signer, where nothing could raise it. Now
# the steps are Add a co-signer, Reach the score, Send, and the act is the
# next one: a Safe never sent to Human Passport, "24", never "24 of 20".
WAYIN="Casberi/Casberi/Model/Aztec/AztecWayIn.swift"
mkdir -p "$TMP/wmain"
cat > "$TMP/wmain/main.swift" <<'SWIFT'
import Foundation
var bad = 0
func check(_ ok: Bool, _ why: String) { if !ok { print("✗ " + why); bad += 1 } }
let me = "0x0000000000000000000000000000000000002725"
check(AztecWayIn.next(coSigner: nil, score: nil, threshold: 20) == .coSigner, "no co-signer: the next step is not Add a co-signer")
check(AztecWayIn.next(coSigner: nil, score: 40, threshold: 20) == .coSigner, "a score with no co-signer skips Add a co-signer (a Safe holds no score)")
check(AztecWayIn.next(coSigner: me, score: nil, threshold: 20) == .score, "a co-signer Shield has not scored: not the score step")
check(AztecWayIn.next(coSigner: me, score: 19, threshold: 20) == .score, "19 of 20 is not enough")
check(AztecWayIn.next(coSigner: me, score: 20, threshold: 20) == .send, "20 of 20 is enough")
check(AztecWayIn.phase(.coSigner, coSigner: me, score: 12, threshold: 20) == .done, "a co-signer added is not done")
check(AztecWayIn.phase(.score, coSigner: me, score: 12, threshold: 20) == .next, "the score is not next at 12")
check(AztecWayIn.phase(.send, coSigner: me, score: 12, threshold: 20) == .later, "Send is not later at 12")
check(AztecWayIn.phase(.score, coSigner: nil, score: nil, threshold: 20) == .later, "the score is not later with no co-signer")
check(AztecWayIn.shownScore(coSignerScore: 12, accountScore: 0) == 12, "the step shows your account's score, not the co-signer's")
check(AztecWayIn.shownScore(coSignerScore: nil, accountScore: 0) == 0, "no co-signer: not your account's score")
check(AztecWayIn.progress(12, of: 20) == "12 of 20", "progress is not \"12 of 20\"")
check(AztecWayIn.progress(24, of: 20) == "24", "an enough score reads \"24 of 20\"")
if bad > 0 { exit(1) }
print("ok")
SWIFT
xcrun swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone -o "$TMP/wayin" "$WAYIN" "$TMP/wmain/main.swift" 2>"$TMP/err" || { cat "$TMP/err"; echo "✗ the way in did not compile"; exit 1; }
"$TMP/wayin" >/dev/null || { "$TMP/wayin"; echo "✗ the way into Aztec is wrong"; exit 1; }
waymutate() { # label, perl expression (the way in's own)
  sed -e '' "$WAYIN" > "$TMP/wayin.swift"
  perl -0pi -e "$2" "$TMP/wayin.swift"
  cmp -s "$WAYIN" "$TMP/wayin.swift" && { echo "✗ mutation '$1' changed nothing (its anchor drifted)"; exit 1; }
  if xcrun swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone -o "$TMP/wmut" "$TMP/wayin.swift" "$TMP/wmain/main.swift" 2>/dev/null && "$TMP/wmut" >/dev/null; then
    echo "✗ mutation survived: $1"; exit 1
  fi
}
waymutate "a score without a co-signer" 's/guard coSigner != nil else \{ return \.coSigner \}//'
waymutate "19 is enough" 's/score >= threshold else/score >= threshold - 1 else/'
waymutate "your account's score shown" 's/coSignerScore \?\? accountScore/accountScore/'
waymutate "24 of 20" 's/score >= threshold \? "\\\(score\)" : //'
grep -q 'switch AztecWayIn.next(coSigner: move.coSigner, score: score, threshold: threshold)' "$MOVEAZ" \
  || { echo "✗ Move's act is not the way in's next step"; exit 1; }
awk '/case \.coSigner:/{c=NR} c&&/chrome\.openYourAccount\(at: FeedScreen\.SecurityAnchor\.account\.id\)/{o=NR} END{exit !(c && o && o-c<8)}' "$MOVEAZ" \
  || { echo "✗ Add a co-signer does not open Your account's keys"; exit 1; }
! grep -q 'footButton(String(localized: "Human Passport")' "$MOVEAZ" \
  || { echo "✗ Human Passport is offered whoever asks, a Safe included"; exit 1; }
grep -q 'AztecWayInRows(coSigner: move.coSigner' "$MOVEAZ" \
  || { echo "✗ Shield's no is not said as the way in's steps"; exit 1; }
grep -q 'AnyView(PassportScoreBand(address: address' "$MOVEAZ" \
  || { echo "✗ Human Passport's page has no score under it"; exit 1; }
grep -q 'if let standing = await ShieldBridge.eligibility(address) { score = Int(standing.score) }' "Casberi/Casberi/Screens/AztecWayInRows.swift" \
  || { echo "✗ the score under Human Passport is not Shield's own read"; exit 1; }

mutate() { # label, perl expression
  sed -e '' "$WIRE" > "$TMP/wire.swift"
  perl -0pi -e "$2" "$TMP/wire.swift"
  cmp -s "$WIRE" "$TMP/wire.swift" && { echo "✗ mutation '$1' changed nothing (its anchor drifted)"; exit 1; }
  if xcrun swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone -o "$TMP/mut" "$TMP/wire.swift" "$TMP/main.swift" 2>/dev/null && "$TMP/mut" >/dev/null; then
    echo "✗ mutation survived: $1"; exit 1
  fi
}
mutate "tuples swapped" 's/cleanHands \+ passport/passport + cleanHands/'
mutate "path offset off" 's/word\(int: 7 \* 32\)/word(int: 6 * 32)/'
mutate "leaf id without depth" 's/pow\(Decimal\(2\), depth\) \+ l/l/'
mutate "decimal carry dropped" 's/Wide\.word\(decimal: decimal\.trimmingCharacters\(in: \.whitespaces\)\)\?/Wide.word(decimal: String(decimal.trimmingCharacters(in: .whitespaces).prefix(60)))?/'
mutate "any contract's event" 's/\(log\["address"\] as\? String\)\?\.lowercased\(\) == portal\.lowercased\(\),/true,/'

echo "✓ Shield bridge self-test (deposit + withdraw bytes match viem, leaf ids, the deposit event, Passport only, the provider's rules, the browser's Mac agent, a sign-in read, the co-signer's deposit, the way in as steps, any amount, 5 + 4 + 11 mutations caught)"
