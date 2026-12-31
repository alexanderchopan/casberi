#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# round-ups-pot-selftest.sh — Round-ups, set aside as you go: one
# send's step (change, carry with what was owed, a move decided by what is
# ALREADY set aside), Across's floor, the pot and owed after a send, the
# aUSDC split that keeps Round-ups out of Lend, the withdrawal that moves the
# interest only when nothing else is lent, the old counts becoming owed once,
# and the handler's message and calls that carry change to Aave on Base.
set -u
cd "$(dirname "$0")/.."
M="Casberi/Casberi/Model"
TMP=$(mktemp -d /tmp/round-ups-pot-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/stub.swift" <<'SWIFT'
enum YourAccountDemo {
    static var isOn: Bool { false }
    static var roundUps: RoundUps.Setting { RoundUps.Setting() }
}
enum PrivateMainnet { static let on = true }
enum YourAccountKey { static var address: String? { "0xd30c41652e0330df0c8c1334ffd70e948a50ca8d" } }
SWIFT
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
typealias P = RoundUpsPot
var bad = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ " + what); bad += 1 } }
func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02x", $0) }.joined() }
let account = "0xd30c41652e0330df0c8c1334ffd70e948a50ca8d"

// The threshold: $10, or 0xBow's minimum when more; nothing moves while it is unread.
check(P.moveAt(poolMinimum: "10050000") == "10050000", "the move ignores 0xBow's smallest deposit")
check(P.moveAt(poolMinimum: "2000000") == "10000000", "Round-ups moves under $10")
check(P.moveAt(poolMinimum: nil) == nil, "Round-ups moves on a guessed minimum")

// One send off Base: the move is decided by what is ALREADY in Round-ups.
let s1 = P.step(change: "400000", owed: "300000", pot: "9900000", moveAt: "10000000", joins: false)
check(s1.carry == "700000", "the change does not carry what was owed")
check(!s1.moves, "a move counts change not yet set aside (it is not in Aave to withdraw)")
check(P.step(change: "400000", owed: "0", pot: "10000000", moveAt: "10000000", joins: false).moves, "a full Round-ups does not move")
check(!P.step(change: "400000", owed: "0", pot: "10000000", moveAt: nil, joins: true).moves, "Round-ups moves with the minimum unread")

// On Base the send that reaches $10 moves it, its own change included, and the count starts again at 0.
let cross = P.step(change: "400000", owed: "300000", pot: "9900000", moveAt: "10000000", joins: true)
check(cross.moves && cross.moving("9900000") == "10600000", "the send that reaches $10 does not move it with its change")
check(P.after(cross, pot: "9900000", setAside: true, moved: cross.moving("9900000")) == (pot: "0", owed: "0"), "a joined move does not start again at 0")
check(P.after(cross, pot: "9900000", setAside: false, moved: nil) == (pot: "9900000", owed: "700000"), "a dropped move loses the change")
check(!P.step(change: "400000", owed: "0", pot: "9500000", moveAt: "10000000", joins: true).moves, "Round-ups moves under $10 with its change")
check(!P.step(change: "400000", owed: "10000000", pot: "0", moveAt: "10000000", joins: true).moves, "a move with nothing in Aave to withdraw")
check(s1.moving("10000000") == "10000000", "change still crossing is said to move")

// After a send on Base has landed, what is set aside decides the move that follows it.
check(P.due(pot: "10600000", moveAt: "10102228") && !P.due(pot: "10100000", moveAt: "10102228"), "the move after a send does not wait for the pool's minimum")
check(!P.due(pot: "10600000", moveAt: nil) && !P.due(pot: "0", moveAt: "0"), "a move follows a send on a guess, or with nothing set aside")
check(P.difference("10600000", "600000") == "10000000" && P.difference("1", "2") == "0", "change still crossing is counted as there")

// The step picked is the step rounded to.
check(RoundUps.change("3400000", step: 1) == "600000" && RoundUps.change("3400000", step: 5) == "1600000", "$1 and $5 round up the same")

// Across's floor: anything on Base, at least $0.51 from elsewhere.
check(P.carries("10000", from: 8453), "Base cannot set aside a cent")
check(!P.carries("400000", from: 1) && P.carries("510000", from: 4663), "the change under Across's minimum is carried")
check(!P.carries("0", from: 8453), "nothing is set aside as something")

// After a send.
let set = P.after(s1, pot: "5000000", setAside: true, moved: nil)
check(set == (pot: "5700000", owed: "0"), "a set-aside does not join Round-ups and clear what was owed")
let missed = P.after(s1, pot: "5000000", setAside: false, moved: nil)
check(missed == (pot: "5000000", owed: "700000"), "a carry that did not go is not owed to the next send")
// The fee out of what moves, never under 0xBow's smallest deposit.
check(P.feeInside(total: "12000000", spends: "12400000", least: "10050000") == "11560000", "the fee is not taken out of the move")
check(P.feeInside(total: "10060000", spends: "10460000", least: "10050000") == nil, "a move under the pool's minimum is written")
check(P.feeInside(total: "12000000", spends: "12400000", least: nil) == nil, "a fee is taken with the minimum unread")
let moved = P.after(P.step(change: "400000", owed: "0", pot: "10200000", moveAt: "10000000", joins: false), pot: "10200000", setAside: true, moved: "10200000")
check(moved.pot == "400000", "a move does not leave just this send's change")
check(P.after(s1, pot: "100", setAside: false, moved: "900").pot == "0", "Round-ups goes below zero")

// The list after a move: the newest sends whose change stayed, nothing once all of it went.
check(P.kept([0.4, 0.9, 0.6], leaving: 0.4) == 1, "a send still crossing is dropped from the list by the move after it")
check(P.kept([0.4, 0.9], leaving: 0) == 0, "a move leaves its own sends on the list")
// Off, nothing is Round-ups': all of it reads as lent, so Withdraw offers it.
check(P.split(aBalance: "156200000", pot: P.counted(pot: "6200000", on: false)) == (roundUps: "0", lent: "156200000"),
      "Round-ups turned off is stuck on Aave")
check(P.counted(pot: "6200000", on: true) == "6200000", "Round-ups turned on counts nothing")

// Held to the chain: Round-ups is never lent, never more than is there.
check(P.split(aBalance: "156200000", pot: "6200000") == (roundUps: "6200000", lent: "150000000"), "Round-ups is counted as lent")
check(P.split(aBalance: "3000000", pot: "6200000") == (roundUps: "3000000", lent: "0"), "Round-ups claims more than Aave holds")
check(P.healed(pot: "6200000", aBalance: "0") == "0", "a refunded set-aside stays in Round-ups")

// A carry still crossing is never healed away.
check(!P.mayHeal(carriedAt: Date(timeIntervalSinceNow: -600)), "a pot is cut while change from Ethereum is still crossing")
check(P.mayHeal(carriedAt: Date(timeIntervalSinceNow: -7 * 3600)) && P.mayHeal(carriedAt: nil), "a pot is never held to the chain")

// The withdrawal: everything when nothing else is lent (the interest moves too), else exactly the pot.
check(P.withdrawal(pot: "10000000", aBalance: "10030000").map { $0.amount == "10030000" && $0.all } == true,
      "Round-ups' interest is left behind as dust")
check(P.withdrawal(pot: "10000000", aBalance: "160000000").map { $0.amount == "10000000" && !$0.all } == true,
      "a move withdraws what you lent")
check(P.withdrawal(pot: "0", aBalance: "100") == nil, "an empty Round-ups moves")

// The old counts become owed, once; a test network's are dropped.
let d = UserDefaults(suiteName: "round-ups-pot-selftest")!
d.removePersistentDomain(forName: "round-ups-pot-selftest")
d.set("2600000", forKey: "yourAccount.roundUps.private.1")
d.set("400000", forKey: "yourAccount.roundUps.saved.8453")
d.set("9000000", forKey: "yourAccount.roundUps.private.11155111")
P.migrate(d)
check(d.string(forKey: "yourAccount.roundUps.owed") == "3000000", "the old counts are not owed (or a test network's are)")
check(d.string(forKey: "yourAccount.roundUps.private.1") == nil && d.string(forKey: "yourAccount.roundUps.private.11155111") == nil,
      "the old count keys are kept")
d.set("5", forKey: "yourAccount.roundUps.saved.1")
P.migrate(d)
check(d.string(forKey: "yourAccount.roundUps.owed") == "3000000", "the migration runs twice")
d.removePersistentDomain(forName: "round-ups-pot-selftest")

// The handler's message on Base: approve the Pool, supply on behalf of the account, drain, zero fallback.
let m = hex(P.message(budget: "700000", account: account)!)
let pool = "a238dd80c259a72e81d7e4664a9801593f98d1c5", usdc = "833589fcd6edb6e08f4c7c32d4f71b54bda02913"
check(m.contains(hex(YourAccount.sel("approve(address,uint256)")) + "000000000000000000000000" + pool), "the handler does not approve Aave's Pool")
check(m.contains(hex(YourAccount.sel("supply(address,uint256,address,uint16)")) + "000000000000000000000000" + usdc
                 + String(format: "%064x", 700_000) + "000000000000000000000000" + account.dropFirst(2)),
      "the handler does not supply exactly what arrives, on behalf of the account")
check(m.contains(hex(YourAccount.sel("drainLeftoverTokens(address,address)"))), "what is left stays in the shared handler")
check(m.dropFirst(128).prefix(64) == Substring(String(repeating: "0", count: 64)),
      "the fallback recipient is not zero: a failed supply would strand USDC in the handler instead of refunding")

// The two calls on Ethereum.
let fees = YourAccountAcross.Fees(outputAmount: "695000", quoteTimestamp: 1_800_000_000, fillDeadline: 1_800_003_600,
                                  exclusiveRelayer: "0x0000000000000000000000000000000000000000", exclusivity: 0, seconds: 2,
                                  spokePool: YourAccountAcross.spokes[1]!, tooLow: false, minDeposit: nil, maxDeposit: nil)
let input = PrivateBridge.input(budget: "700000", quotedOutput: fees.outputAmount)!
let calls = P.calls(from: 1, input: input, budget: "700000", fees: fees, message: P.message(budget: "700000", account: account)!, account: account)!
check(calls.count == 2 && calls[0].to == "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48", "Ethereum's USDC is not approved first")
let dep = hex(calls[1].data)
check(calls[1].to == YourAccountAcross.spokes[1]! && dep.contains(String(format: "%064x", 8453)), "the deposit does not go to Base")
check(dep.contains("000000000000000000000000" + YourAccountAcross.handler.dropFirst(2)), "the deposit's recipient is not the handler")
check(P.calls(from: 8453, input: input, budget: "700000", fees: fees, message: [1], account: account) == nil,
      "Base carries its own change through Across")
// The first move: enough for the pool after both fees, a whole dollar; not while Ethereum is dear.
typealias F = RoundUpsFirst
check(F.reserve(maxFeePerGas: 100_000_000, ethPrice: 2_000) == "880000", "Ethereum's fee is not priced in USDC with a tenth over")
check(F.reserve(maxFeePerGas: 0, ethPrice: 2_000) == nil && F.reserve(maxFeePerGas: 1, ethPrice: .nan) == nil, "a price that did not read is priced")
check(F.target(poolMinimum: "10060000", reserve: "880000") == "12000000" && F.target(poolMinimum: "10060000", reserve: "300000") == "11000000",
      "the first move does not leave the pool its minimum after both fees")
check(F.target(poolMinimum: "10060000", reserve: "3000000") == nil, "the first move goes while Ethereum's fee is dear")
check(F.target(poolMinimum: nil, reserve: "1") == nil && F.target(poolMinimum: "10060000", reserve: nil) == nil, "the first move goes on a guess")
let t0 = Date(timeIntervalSince1970: 1_800_000_000)
var c = F.Crossing(account: account, input: "11020000", output: "11000000", at: t0)
check(F.stand(c, held: "0", now: t0 + 60) == .coming && F.stand(c, held: "11000000", now: t0 + 60) == .ready, "an arrival is not seen, or is guessed")
check(F.stand(c, held: "10999999", now: t0 + 7 * 3600) == .gaveBack, "a refund is waited for forever")
c.arrived = true
check(F.stand(c, held: "0", now: t0 + 7 * 3600) == .gone, "USDC spent on Ethereum is counted again as a refund")
c.sent = t0
check(c.inFlight(t0 + 60) && !c.inFlight(t0 + 1_000), "a finish on its way is offered twice, or a failed one never again")
check(F.budget(c, held: "11000000", reserve: "300000", poolMinimum: "10060000") == "10700000", "the fee is not left beside the deposit")
check(F.budget(c, held: "50000000", reserve: "300000", poolMinimum: "10060000") == "11000000", "the deposit takes more than Round-ups")
check(F.budget(c, held: "11000000", reserve: "1000000", poolMinimum: "10060000") == nil, "a deposit under the pool's minimum is made")
// The page's one line: what you have, what is left, and what sends it.
func line(_ have: Double, stayed: String? = nil, masked: Bool = false) -> String {
    P.pageWords(have: have, target: 10.06, targetWords: "$10", stayed: stayed, masked: masked) { String(format: "$%.2f", $0) }
}
let goes = "Round-ups moves to your private balance at $10."
check(line(0) == goes, "an empty Round-ups does not say where it goes")
check(line(6.2) == goes + " You have $6.20, $3.80 to go.", "the line does not say what you have and what is left")
check(line(10.02) == goes + " You have $10.02, almost there.", "the pool's cents read as nothing or less to go")
let ready = "$14.17 can turn private with your next Base send."
check(line(14.17) == ready && line(14.17, stayed: P.waitsForBase) == ready, "a move that waits for Base is said twice")
check(line(14.17, stayed: "Ethereum did not answer") == ready + " Last try: Ethereum did not answer.", "a move that did not happen does not say why")
check(!line(6.2, masked: true).contains("6.20") && !line(14.17, masked: true).contains("14.17"), "hidden balances are said in the line")
exit(bad == 0 ? 0 : 1)
SWIFT
xcrun swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone -o "$TMP/run" "$M/RoundUpsPot.swift" "$M/RoundUpsFirst.swift" "$M/RoundUpsPot+Across.swift" "$M/AaveLend.swift" "$M/OllaStake.swift" "$M/PrivateBridge.swift" \
  "$M/YourAccountAcross.swift" "Casberi/Shared/AddressTail.swift" "$M/YourAccountSwap.swift" "$M/YourAccount.swift" "$M/YourAccountOp.swift" \
  "$M/YourAccount7579.swift" "$M/SafeTransaction.swift" "$M/Keccak256.swift" "$M/ClearSign.swift" "$M/SafeWebAuthnSignature.swift" \
  "$M/SafeTypedData.swift" "$M/RoundUps.swift" "$TMP/stub.swift" "$TMP/main.swift" 2>"$TMP/err" \
  || { head -20 "$TMP/err"; echo "✗ RoundUpsPot does not compile alone"; exit 1; }
"$TMP/run" || { echo "✗ Round-ups drifted — see above"; exit 1; }
# The send carries Round-ups, and a send elsewhere moves it under the same Face ID.
S="Casberi/Casberi/Screens/MoveSentence.swift"
RUN="Casberi/Casberi/Model/MoveRun.swift"
grep -qF 'RoundUpsPot.setAside(roundUp.carry, on: net, account: account)' "$RUN" \
  || { echo "✗ a send no longer sets its change aside"; exit 1; }
grep -qF 'RoundUps.change(sent, step: RoundUps.setting.step)' "$S" \
  || { echo "✗ the \$1 or \$5 picked is not the step a send rounds up to"; exit 1; }
grep -qF 'RoundUpsPot.moveInTime(account: account, adding: roundUp.joins ? roundUp.carry : "0",' "$RUN" \
  && grep -qF 'try await move(account: account, adding: adding, leaving: leaving)' Casberi/Casberi/Model/RoundUpsPot+Chain.swift \
  || { echo "✗ the send that reaches \$10 leaves its change out of the move, or waits on it without end"; exit 1; }
# The proof is never made inside a payment, except where the co-signer must sign both.
grep -qF 'if roundUp.moves, together, !RoundUpsPot.moving {' "$RUN" && grep -qF 'followWithRoundUps(unlock: unlock, crossing:' "$RUN" \
  && grep -qF 'await Chain.deadline(writes) {' Casberi/Casberi/Model/RoundUpsPot+Chain.swift \
  || { echo "✗ Round-ups' move is back inside the payment's ten seconds, where it never finished"; exit 1; }
grep -qF 'if !roundUpsFollow { unlock?.context.invalidate() }' "$S" \
  || { echo "✗ the page lets go of the Face ID the move after it signs with"; exit 1; }
grep -qF 'if onBase { RoundUpsPot.paying += 1 }' "$RUN" && grep -qF 'if paying == 0 { sending = true }' Casberi/Casberi/Model/RoundUpsPot+Chain.swift \
  || { echo "✗ a payment and a Round-ups move can go out together on Base"; exit 1; }
[ "$(grep -cF 'stayed = RoundUpsPot.why(error)' "$RUN")" = 2 ] && grep -qF 'moved: did.moved, crossed: did.crossed, stayed: did.stayed, moving: did.moving)' "$S" \
  || { echo "✗ a Round-ups move that did not happen says nothing"; exit 1; }
grep -qF 'try await RoundUpsPot.moveAlone(account: account,' "$RUN" \
  || { echo "✗ a send on Ethereum or Robinhood no longer moves Round-ups"; exit 1; }
grep -qF 'YourAccountKey.$ahead.withValue(unlock?.again())' "$RUN" \
  || { echo "✗ the move after a send asks for its own Face ID"; exit 1; }
grep -qF 'all: all && !(RoundUpsPot.market == m && roundUps != "0")' "Casberi/Casberi/Model/LendMove.swift" \
  || { echo "✗ Take back all can withdraw Round-ups"; exit 1; }
grep -qF 'crossing: rodeAside && !onBase ? roundUp.carry : "0", context: context)' "$RUN" \
  || { echo "✗ a move after a send takes the change still crossing out of what you lent"; exit 1; }
grep -qF 'RoundUpsPot.counted(pot: RoundUpsPot.pot, on: on)' "Casberi/Casberi/Model/LendMove.swift" \
  || { echo "✗ Round-ups turned off cannot be withdrawn"; exit 1; }
# Its row on Home takes it out: Withdraw is the pot's own, never what you lent beside it, and its count comes down.
L="Casberi/Casberi/Model/LendMove.swift"; H="Casberi/Casberi/Screens/FeedScreen+WalletLent.swift"; N="Casberi/Casberi/Screens/RoundUpsMoveNow.swift"
grep -qF 'return [.roundUpsWithdraw] + (RoundUpsMoveNow.offered ? [.roundUpsPrivate] : [])' "$H" \
  && grep -qF 'walletRoundUpsVerbs.map { verb in HomeReply(id: verb.word, name: verb.word) { walletDo(verb) } }' Casberi/Casberi/Screens/FeedScreen+HomeChat.swift \
  || { echo "✗ Round-ups on Home has no way out"; exit 1; }
# Its line in a card opens its row in Home's month, never a page of its own.
grep -qF 'return Button { walletOpenRoundUps() } label: {' "$H" && grep -qF 'opens: { walletOpenRoundUps() })' Casberi/Casberi/Screens/FeedScreen+WalletAssets.swift \
  && ! grep -qF 'walletOpenHolding(walletRoundUpsHolding' "$H" Casberi/Casberi/Screens/FeedScreen+WalletAssets.swift \
  && grep -qF 'HomeChat.shared.show(.roundUps)' "$H" && grep -qF 'if roundUps { MainActor.assumeIsolated { HomeChat.shared.show(.roundUps) } }' Casberi/Casberi/Shell/ShellChrome.swift \
  && ! grep -qF 'walletRoundUpsFrom' Casberi/Casberi/Screens/FeedScreen+WalletPages.swift Casberi/Casberi/Screens/FeedScreen+Statement.swift \
  || { echo "✗ Round-ups is drawn in two places again: its line in a card must open Home's row"; exit 1; }
grep -qF 'if pot { return roundUps }' "$L" && grep -qF 'case .takeBack where pot: AaveLend.takeBack(units, all: all && lent[Self.key(m)] == "0", in: m, account: account)' "$L" \
  || { echo "✗ withdrawing Round-ups can take what you lent"; exit 1; }
grep -qF 'RoundUpsPot.pot = RoundUpsPot.difference(RoundUpsPot.pot, units)' "$L" \
  || { echo "✗ Round-ups still counts what was withdrawn"; exit 1; }
grep -qF 'guard !RoundUpsPot.moving else {' "$L" && grep -qF '!RoundUpsPot.moving else { return false }' "$N" \
  || { echo "✗ Round-ups can be withdrawn and moved at once"; exit 1; }
grep -qF 'LendMove.openingPot = kept.pot' Casberi/Casberi/Screens/PrivateStepRows.swift \
  || { echo "✗ a Round-ups withdrawal tried again takes what you lent"; exit 1; }
# Make private asks Face ID first, and never moves on a guessed minimum.
grep -qF 'guard let at = RoundUpsPot.moveAt(poolMinimum: RoundUpsFirstMove.minimum) else {' "$N" && grep -qF 'await MoveRun.moveRoundUps(account: account, unlock: unlock,' "$N" \
  || { echo "✗ Make private is not the one simulated move"; exit 1; }
# Home says a move went private until the page is opened or the next change lands.
grep -qF 'savedOnHome = newValue' "Casberi/Casberi/Model/RoundUpsPot.swift" && grep -qF 'RoundUpsPot.savedOnHome = nil' "Casberi/Casberi/Model/RoundUpsLedger.swift" \
  && grep -qF 'RoundUpsPot.savedOnHome = nil' "Casberi/Casberi/Screens/FeedScreen+Statement.swift" \
  || { echo "✗ Home's \"now private\" never comes, or never leaves"; exit 1; }
# An account Privacy Pools does not know: crosses plain, then registered with its deposit.
C="Casberi/Casberi/Model/RoundUpsPot+Chain.swift"; O="Casberi/Casberi/Model/RoundUpsFirstMove.swift"
grep -qF 'if !known {' "$C" && grep -qF 'RoundUpsFirstMove.cross(total, account: account)' "$C" \
  || { echo "✗ a new account's Round-ups cannot move"; exit 1; }
grep -qF 'Across.checked(calls, leg: leg, account: account,' "$O" || { echo "✗ the first move's crossing is signed unchecked"; exit 1; }
[ "$(grep -cF 'RoundUpsFirstMove.shared.began(' "$RUN")" = 2 ] || { echo "✗ a first move that left is not followed"; exit 1; }
grep -qF 'spending: roundUps ? [' "Casberi/Casberi/Model/PrivateOnEthereum.swift" || { echo "✗ the first deposit spends the USDC its fee needs"; exit 1; }
# Round-ups stands on Home in a month with nothing spent: its row asks only that it is on.
grep -qF 'var out: [WalletSection] = RoundUps.setting.on ? [.roundUps] : []' "Casberi/Casberi/Screens/FeedScreen+HomeHead.swift" \
  || { echo "✗ a month with nothing spent hides Round-ups"; exit 1; }
echo "✓ Round-ups: set aside as you go, held to the chain, moved at \$10"
