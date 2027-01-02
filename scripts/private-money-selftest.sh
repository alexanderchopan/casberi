#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# private-money-selftest.sh — Move to private and the private rows.
#
# Compiles the pure halves WHOLE and drives them:
#   - the ASP's answer: pending and unknown are waiting, approved, rejected,
#     poi_required; anything else changes nothing; asked by the label's HASH;
#   - Holdings' rows: one per token and state, summed, private first, a
#     waiting row dated by its oldest note;
#   - amounts: "0.001" ⇄ base units ⇄ 0x-hex, the ladder the balance allows
#     after the gas a first move keeps back;
#   - the testnet transaction's bytes, against viem 2.45.3's own
#     serialisation (unsigned, signed with each parity, a 70-byte payload so
#     the long-length head is used), and no transaction for a non-testnet;
#   - where the engine's node requests go: logs to the node that keeps them,
#     back to the network's own node past its head, a 429 waited out;
#   - a fresh address: its keys against Node's HMAC, the next
#     index never reused, which are watched, the deposit planned out of what
#     arrived (its gas and 0xBow's vetting fee), too little to move, the
#     prepared deposit checked against the plan, the Entrypoint's terms.
# It also asserts the USE: the act is Move's sentence and Holdings' rows its
# door (no sheet of Holdings' own), the address drawn by its tail; the store asks by `labelHash`, the engine's door
# routes before it sends, the deposit is kept with the engine's label hash,
# Sepolia's first block is the keystore's, the sender is DEBUG-only and its
# key device-only, and the bundle carries the label hash. Mutations prove the
# assertions bite, each checked to have CHANGED the source.
set -euo pipefail
cd "$(dirname "$0")/.."
PM="Casberi/Casberi/Model/PrivateMoney.swift"
TX="Casberi/Casberi/Model/TestnetTx.swift"
KECCAK="Casberi/Casberi/Model/Keccak256.swift"
WIRE="Casberi/Casberi/Model/PrivacyEngineWire.swift"
ART="Casberi/Casberi/Model/PrivacyArtifacts.swift"
PINS="Casberi/Casberi/Model/PrivacyArtifactPins.swift"
REACH="Casberi/Casberi/Model/NetworkReach.swift"
STORE="Casberi/Casberi/Model/PrivateMoneyStore.swift"
MOVE="Casberi/Casberi/Model/PrivateMove.swift"
SENDER="Casberi/Casberi/Model/PrivacyTestnetSender.swift"
ENGINE="Casberi/Casberi/Model/PrivacyEngine.swift"
FRESH="Casberi/Casberi/Model/FreshAddress.swift"
ROOT="Casberi/Casberi/Model/PrivateRoot.swift"
ENGJS="tools/privacy-pools-engine/src/engine.js"
BUNDLE="Casberi/Casberi/Resources/privacy-engine.js"
for f in "$PM" "$TX" "$FRESH" "$ROOT" "$KECCAK" "$WIRE" "$ART" "$PINS" "$REACH" "$STORE" "$MOVE" "$SENDER" "$ENGINE" "$ENGJS" "$BUNDLE"; do
    [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done
echo "private-money self-test"

use() { grep -qF -- "$2" "$1" || { echo "✗ $3"; exit 1; } }
use "$STORE" 'let url = PrivateMoney.statusURL(aspUrl: network.aspUrl, labelHash: note.labelHash),' "the store no longer asks the note's own network's ASP by the label's hash"
use "$MOVE" 'labelHash: deposit.labelHash' "a deposit is no longer kept with the engine's label hash"
# Each waiting deposit is asked about on its own circuit, one label a request:
# together, they tell 0xBow the deposits are one person's.
awk '/    func refresh\(force: Bool = false\) async \{/,/^    }$/' "$STORE" | tr -d '\n' | tr -s ' ' | grep -qF 'await IngestSupport.$torIsolation.withValue("label:" + note.labelHash, operation: { await IngestSupport.sendRequest(' \
    || { echo "✗ your waiting deposits are asked about on one circuit"; exit 1; }
awk '/private static func pollStatuses\(/,/^    }$/' "Casberi/Casberi/Model/PrivacyPoolsBridge.swift" | tr -d '\n' | tr -s ' ' > /tmp/private-money-poll.$$
grep -qF 'await IngestSupport.$torIsolation.withValue("label:" + label, operation: { await IngestSupport.getJSON(' /tmp/private-money-poll.$$ \
    && grep -qF '"X-Labels": label]' /tmp/private-money-poll.$$ && [[ $(grep -o 'IngestSupport.getJSON(' /tmp/private-money-poll.$$ | wc -l) -eq 1 ]] \
    || { rm -f /tmp/private-money-poll.$$; echo "✗ v1 deposits are asked about in one list, or on one circuit"; exit 1; }
rm -f /tmp/private-money-poll.$$
# A fee quote names no address, yours or the payee's (2026-12-08): the body is
# PrivateMoney's, and no caller can hand the quote an address.
use "$MOVE" 'let body = PrivateMoney.feeQuoteBody(asset: pool.share, inputs: inputs, outputs: outputs)' "the relayer's fee quote no longer takes its body from feeQuoteBody"
if grep -rnE 'relayer(Fee|Quote)\([^)]*\bto:' Casberi/Casberi --include='*.swift' | grep -q .; then echo "✗ a fee quote is handed an address again"; exit 1; fi
if grep -nE 'static func (relayerFee|relayerQuote|dollarFees)\(' "$MOVE" | grep -qE 'recipient|to '; then echo "✗ a fee quote's signature takes an address again"; exit 1; fi
# A holdings check keeps its own node; every other read is routed.
use "$ENGINE" '? network.logsUrl.map { PrivacyEngineWire.routed(url, body: text, rpcUrl: network.rpcUrl, logsUrl: $0) } ?? url' "the engine's door no longer routes log reads"
use "$ENGINE" 'await Self.send(request, to: routed, fallback: url, relayerUrl: network.relayerUrl,' "the engine's door no longer sends the routed request"
use "$ENGINE" 'let wait = logs ? PrivacyEngineWire.logWait(unanswered: unanswered) : IngestSupport.torWait' "a log window holds a dead circuit for a minute again"
# A send behind a background read uses it: made again, it stood on "Preparing…" for minutes.
use "Casberi/Casberi/Model/PrivateWatch.swift" 'if !network.isTest { PrivateOnEthereum.readNow(root) }' "a send waiting behind a background read makes the read again"
use "Casberi/Casberi/Model/PrivateWatch.swift" 'guard PrivacyEngine.queue.waiting == 0 else { return (found, nil, nil) }' "a waiting send waits on points and earnings too"
# The standby (2026-12-02): never a log read, never a sent transaction.
use "$ENGINE" 'standby: Self.standby(for: url, body: text, network: network), service: service)' "the engine's door no longer offers the standby node"
use "Casberi/Casberi/Model/PrivacyEngineWire.swift" 'return !methods.isEmpty && !methods.contains("eth_getLogs") && !methods.contains("eth_sendRawTransaction")' "the standby could answer a log read or send a transaction"
use "$WIRE" 'fromBlock: 10_932_354)' "Sepolia's first block is no longer the keystore's (10,932,354)"
use "$ENGJS" 'labelHash: await labelHashOf(r.pendingNote.label),' "the engine no longer returns a deposit's label hash"
use "$BUNDLE" 'labelHash' "the shipped bundle has no label hash — rebuild with tools/privacy-pools-engine/build.mjs"
[[ $(head -1 "$SENDER") == "#if DEBUG" && $(tail -1 "$SENDER") == "#endif" ]] || { echo "✗ the testnet sender is not DEBUG-only"; exit 1; }
! grep -q "SecItemAdd" "$SENDER" || { echo "✗ the testnet sender makes a device-only key again (it is the root's owner)"; exit 1; }
use "$SENDER" "return try PrivateAccount.ownerAddress(try PrivateRootKey.ensure())" "the testnet sender is no longer the private root's owner"
use "$SENDER" 'guard let tx = TestnetTx.Tx(chainId: network.chainId,' "the sender no longer builds through TestnetTx's testnet guard"
use "$MOVE" 'static var available: Bool { PrivacyNetwork.current(debugAsks: debugNetwork) != nil }' "Move to private no longer follows the network this build serves"
# Receive to a fresh address on Ethereum: wherever private money
# is, with your account on the phone as the note's owner.
awk '/static var freshAvailable: Bool/,/^    }$/' "$MOVE" | grep -q 'return network.isTest || PrivateOnEthereum.owner != nil' \
    || { echo "✗ Receive to a fresh address is offered on Ethereum with no account to own the note"; exit 1; }
echo "  ok   asked by hash, routed before sent, the keystore's first block, a DEBUG-only sender owned by the root"

# One root for private money: in iCloud Keychain, synchronizable,
# AfterFirstUnlock, in the app id's shared group, each root its own item (a
# new phone's root never overwrites the old one); the seed, the owner and the
# fresh addresses derived from it; spending asks for the device owner, money
# moving IN does not; a new phone finds the notes and walks the addresses
# back; the device-only account's money is withdrawn to a fresh address of
# the root; the background watch goes through Tor or asks nothing.
RKEY="Casberi/Casberi/Model/PrivateRootKey.swift"
RACC="Casberi/Casberi/Model/PrivateAccount.swift"
WATCH="Casberi/Casberi/Model/PrivateWatch.swift"
SEC="Casberi/Casberi/Screens/MoveSecurity.swift"
FRESHM="Casberi/Casberi/Model/FreshReceive.swift"
for f in "$RKEY" "$RACC" "$WATCH" "$SEC"; do [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }; done
use "$RKEY" 'kSecAttrSynchronizable as String: true,' "the private root no longer syncs through iCloud Keychain"
use "$RKEY" 'add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock' "the private root is not readable after first unlock (a synced item cannot be device-only)"
use "$RKEY" 'add[kSecAttrAccessGroup as String] = TokenVault.sharedAccessGroup' "the private root is not in the app id's shared group"
use "$RKEY" 'var add = query("root-" + id)' "a root is no longer its own item, named by its id"
! grep -qE 'SecItemUpdate|SecItemDelete' "$RKEY" || { echo "✗ the private root can be overwritten or deleted"; exit 1; }
use "$RKEY" '.sorted { $0.made < $1.made }' "new money no longer goes to the oldest root"
use "$RACC" 'guard let derived = PrivateRoot.derive(root, .poolSeed) else' "the private account's seed no longer comes from the root"
use "$RACC" 'if let reason { try await PrivateRootKey.unlock(reason: reason) }' "opening to spend no longer asks for the device owner"
use "$MOVE" 'try await PrivateAccount.open(account, reason: String(localized: "Send from Privacy Pools"))' "a private send no longer asks for the device owner"
use "$MOVE" 'let account = try PrivateRootKey.ensure()' "a deposit no longer goes to the root's account"
use "$FRESHM" 'try await PrivateAccount.open(account, reason: nil)' "a fresh move asks for you (it cannot run in the background)"
use "$FRESHM" 'while let batch = PrivateRoot.nextBatch(seen) {' "a new phone no longer walks the fresh addresses back"
# Under v1 a root was marked walked when the book held one of its addresses.
use "$FRESHM" 'private static let walkedKey = "freshAddresses.walked.v2"' "a root marked walked and never asked about is not walked again"
use "$FRESHM" 'entries = FreshAddress.joined(entries, walk: book, root: root,' "a walk's addresses are not joined to the book by the model's rule"
use "$FRESHM" 'async let nonce = PrivateRPC.decimal(network, "eth_getTransactionCount", [address, "latest"])' "the walk no longer asks whether an address moved"
use "$WATCH" 'store.reconcile(found, root: root, network: network)' "a new phone no longer keeps the notes it found"
use "$WATCH" 'await store.fillLabelHashes()' "a note found again is never asked about its approval"
use "$WATCH" 'let spend = try await engine.prepareWithdraw(tokenId: PrivateMove.eth, amount: hex, to: to.address)' "the device-only account's money is no longer withdrawn"
use "$WATCH" 'guard let to = FreshReceive.shared.unusedCurrent() else' "the device-only account's money no longer goes to an unused fresh address of the root"
use "$WATCH" 'guard isReady(TorStatus.shared.state) else {' "the background watch no longer waits for Tor"
awk '/guard isReady\(TorStatus.shared.state\) else \{/,/^            \}$/' "$WATCH" | grep -q 'return false' || { echo "✗ the background watch asks something without Tor"; exit 1; }
use "$WATCH" 'await WalletBackgroundRefresh.runNotifySweep()' "the background watch tells through something other than the Wallet's one pass"
! grep -q 'UNUserNotificationCenter\|Notifications.submit' "$WATCH" || { echo "✗ the private watch notifies on its own"; exit 1; }
use "Casberi/Casberi/Info.plist" '<string>com.casberi.app.privatewatch</string>' "the watch's identifier is not permitted in Info.plist"
use "Casberi/Casberi/Info.plist" '<string>com.casberi.app.privatewatchlong</string>' "the long watch's identifier is not permitted, so registering it is a crash at launch"
use "$WATCH" 'if PrivateMoney.anyWaiting(PrivateMoneyStore.shared.notes) {' "the long watch is asked for with nothing waiting"
awk '/static let longBudget: TimeInterval = /{b=$6} /static let torShare = /{t=$5} END{exit (b*t>97)?0:1}' "$WATCH" || { echo "✗ the long watch gives Tor less than its slowest measured start"; exit 1; }
# How hidden a move is, counted on the phone from the pool's public deposits
# (PoolCover, 2026-12-17): never 0xBow's count, your own deposits never cover
# you, and each leak fires on its case alone.
COVER="Casberi/Casberi/Model/PoolCover.swift"
! grep -rq '"[^"]*assets-stats' Casberi/Casberi/Model Casberi/Casberi/Screens || { echo "✗ the app asks 0xBow how many deposits there are again"; exit 1; }
cover_run() {
  local d=$(mktemp -d /tmp/pp-cover.XXXXXX)
  cp "$1" "$d/PoolCover.swift"
  cat > "$d/main.swift" <<'SWIFT'
import Foundation
let now = Date(timeIntervalSince1970: 1_800_000_000)
func dep(_ a: Double, _ who: String, days: Double = 10, sym: String = "ETH", tx: String? = nil) -> PoolCover.Deposit {
    let t = tx ?? "\(who):\(a):\(days)"
    return .init(symbol: sym, amount: a, time: now.addingTimeInterval(-days * 86400), depositor: who, tx: t, id: t)
}
var others: [PoolCover.Deposit] = []
for i in 0..<6 { others.append(dep(0.1, "0xo\(i)")); others.append(dep(0.01, "0xp\(i)")) }
others += [dep(0.5, "0xq1"), dep(0.5, "0xq2"), dep(3, "0xold", days: 200)]
let mine = [dep(0.0234, "0xme")]
var ok = true
func check(_ c: Bool, _ what: String) { if !c { print("fail:", what); ok = false } }
check(PoolCover.hexDecimal("ff") == "255" && PoolCover.hexDecimal("00") == "0", "hex")
let body = #"{"result":[{"topics":["0x8b","0x00000000000000000000000098addcc75931795eb66c52ca954541c18535e3c0","0x000000000000000000000000c246afb23482ff9596e9cee5f1f678efe0eb1ad6",null],"data":"0x000000000000000000000000000000000000000000000002b264151a188416000000000000000000000000000000000000000000000000000000000005f5e108000000000000000000000000000000000000000000000002b264151a18841600","transactionHash":"0xAB","timeStamp":"0x6a3c6d40","logIndex":"0x1f","blockNumber":"0x18b"}]}"#
let p = PoolCover.parse(try? JSONSerialization.jsonObject(with: Data(body.utf8)), symbol: "USDC", decimals: 6)
check(p.count == 1 && abs(p[0].amount - 100.000008) < 1e-9 && p[0].depositor == "0x98addcc75931795eb66c52ca954541c18535e3c0" && p[0].id == "0xab:31", "parse")
check(PoolCover.common(symbol: "ETH", others: others, now: now) == [0.01, 0.1], "common")
check(PoolCover.cover(amount: 0.05, symbol: "ETH", others: others, now: now) == 8, "cover")
let u = PoolCover.send(amount: 0.0234, symbol: "ETH", all: true, recipient: "0xfriend", own: mine, others: others, newest: now.addingTimeInterval(-5 * 86400), now: now)
check(u.leaks.first == .uniqueAmount(fix: 0.01), "unique amount and its fix")
let fine = PoolCover.send(amount: 0.1, symbol: "ETH", all: false, recipient: "0xfriend", own: mine, others: others, newest: now.addingTimeInterval(-5 * 86400), now: now)
check(fine.leaks.isEmpty && fine.cover == 8, "a common send leaks nothing")
let back = PoolCover.send(amount: 0.01, symbol: "ETH", all: false, recipient: "0xME", own: mine, others: others, newest: nil, now: now)
check(back.leaks == [.toDepositor(fix: true)], "part back to the depositor")
check(PoolCover.send(amount: 0.01, symbol: "ETH", all: true, recipient: "0xme", own: mine, others: others, newest: nil, now: now).leaks.isEmpty, "all of it back")
// A deposit already sent from: its rest back to the depositor, or its last to anyone, and no fix for either.
func rest(_ notes: [(Double, Bool)], _ spent: Double, all: Bool = false) -> PoolCover.Rest {
    PoolCover.rest(notes: notes.map { (worth: $0.0, partSent: $0.1) }, spent: spent, all: all)
}
check(rest([(0.05, true)], 0.02) == .init(touched: true, emptied: false, held: true), "part of a rest")
check(rest([(0.05, true)], 0.05) == .init(touched: true, emptied: true, held: true), "the last of a rest")
check(rest([(0.05, true)], 0.0499, all: true).emptied, "Max takes the last of it")
check(rest([(0.05, false), (0.02, true)], 0.04) == .init(touched: false, emptied: false, held: true), "a rest the send does not reach")
check(rest([(0.05, true), (0.02, false)], 0.06) == .init(touched: true, emptied: true, held: true), "a rest emptied on the way")
check(rest([(0.05, false)], 0.05, all: true) == .init(), "a deposit never sent from")
func sent(_ to: String, all: Bool, _ r: PoolCover.Rest) -> [PoolCover.Leak] {
    PoolCover.send(amount: 0.01, symbol: "ETH", all: all, recipient: to, own: mine, others: others, rest: r, newest: nil, now: now).leaks
}
check(sent("0xme", all: true, .init(touched: true, emptied: true, held: true)) == [.restToDepositor, .addsUp], "the whole rest back to the depositor")
check(sent("0xme", all: false, .init(touched: true, emptied: false, held: true)) == [.restToDepositor], "part of the rest back to the depositor")
check(sent("0xme", all: false, .init(touched: false, emptied: false, held: true)) == [.toDepositor(fix: false)], "all of it is no fix while a rest is held")
check(sent("0xfriend", all: true, .init(touched: true, emptied: true, held: true)) == [.addsUp], "sends that add up")
check(sent("0xfriend", all: false, .init(touched: true, emptied: false, held: true)).isEmpty, "part of a rest to a friend")
check(PoolCover.send(amount: 0.1, symbol: "ETH", all: false, recipient: nil, own: [], others: others, newest: now.addingTimeInterval(-3600), now: now).leaks == [.fresh], "fresh")
check(PoolCover.send(amount: 0.4, symbol: "ETH", all: false, recipient: nil, own: [], others: others, newest: nil, now: now).leaks == [.thin(2)], "thin, the old deposit out of the window")
check(PoolCover.send(amount: 0.4, symbol: "ETH", all: false, recipient: nil, own: [], others: [], newest: nil, now: now).cover == nil, "nothing read, nothing said")
check(PoolCover.deposit(amount: 0.0234, symbol: "ETH", others: others, fits: [0.01, 0.1], now: now) == [.unusualDeposit(fix: 0.01)], "unusual deposit")
check(PoolCover.deposit(amount: 0.1, symbol: "ETH", others: others, fits: [0.01, 0.1], now: now).isEmpty, "a common deposit")
exit(ok ? 0 : 1)
SWIFT
  swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone "$d/PoolCover.swift" "$d/main.swift" -o "$d/run" 2>"$d/err" || { cat "$d/err"; rm -rf "$d"; return 2; }
  "$d/run"; local r=$?
  rm -rf "$d"; return $r
}
cover_run "$COVER" || { echo "✗ the cover counts or the leaks are wrong"; exit 1; }
for m in 's/\$0\.amount >= amount && now/\$0.amount <= amount \&\& now/' 's/if n >= reassuring \{/if n >= 1 {/' 's/else if !all \{/else if true {/' 's/fix: !rest\.held/fix: true/' 's/if rest\.touched \{/if false {/' 's/if rest\.emptied \{/if false {/' 's/all \|\| before <= spent/before <= spent/' 's/topics\[1\] as\? String/topics[2] as? String/' 's/filter \{ \$0 < amount \* \(1 - matchBand\) \}/filter { \$0 > amount }/' 's/now\.timeIntervalSince\(newest\) < settleTime/now.timeIntervalSince(newest) > settleTime/'; do
  perl -0pe "$m" "$COVER" > /tmp/pp-cover-mut.$$.swift; cmp -s "$COVER" /tmp/pp-cover-mut.$$.swift && { echo "✗ mutation did not apply: $m"; exit 1; }
  cover_run /tmp/pp-cover-mut.$$.swift >/dev/null && { echo "✗ SURVIVED  $m"; exit 1; }
done
rm -f /tmp/pp-cover-mut.$$.swift
use "Casberi/Casberi/Screens/MovePrivate.swift" 'let others = all.filter { !PrivateMove.isYours($0.depositor) }' "your own deposits count as cover"
use "Casberi/Casberi/Screens/MovePrivate.swift" 'newest: notes.filter { $0.partSent != true }' "what a send left reads as a new deposit"
use "Casberi/Casberi/Model/PrivateMoneyStore.swift" 'partSent: sentFrom.contains(n.label.lowercased())' "a note no longer says its deposit was sent from"
use "Casberi/Casberi/Model/PoolHistory.swift" 'service: "Privacy Pools")' "the pool's deposits are read outside Privacy Pools' declared, Tor-routed hosts"
echo "  ok   how hidden: counted on the phone, your own deposits excluded, seven leaks, 10 mutations; a longer watch while a deposit waits"
use "Casberi/Casberi/CasberiApp.swift" 'PrivateWatchTask.register()' "the watch is not registered at launch"
use "Casberi/Casberi/Shell/RootShell.swift" 'PrivateWatchTask.schedule()' "the watch is never scheduled"
use "Casberi/Casberi/Shell/ProbeHooks.swift" 'Hook(key: "backgroundRefreshProbe")' "the watch has no probe"
use "$SEC" 'if backupOff || privateBackup == .deviceOnly { return (String(localized: "Not backed up"), DS.attentionInk) }' "Backup no longer says Not backed up, in amber, when private money sits on this phone alone"
use "$SEC" 'if privateBackup == .deviceOnly { return (String(localized: "Back up"), backUpPrivate) }' "Backup has no fix beside Not backed up"
use "$SEC" 'HomeAddTold(words: backupWords)' "Security no longer says whether you are backed up"
use "$SEC" 'DSAskButton(word: backupVerb.0 ==' "Security says what is missing with no fix beside it"
echo "  ok   one root in iCloud Keychain: the seed, the owner and the fresh addresses from it, found again, the watch through Tor"

# Private is Send's, never a verb: "Your private balance" leads
# Send's recipients, the Private switch stands under Send's sentence (off, and
# never remembered on: its binding reads false), the verbs are Move's five,
# Holdings' header and rows open Send, and Holdings raises no sheet of its own.
SENT="Casberi/Casberi/Screens/MoveSentence.swift"
MSCREEN="Casberi/Casberi/Screens/MoveScreen.swift"
MPRIV="Casberi/Casberi/Screens/MovePrivate.swift"
HOLD="Casberi/Casberi/Screens/FeedScreen+WalletPrivate.swift"
use "$SENT" '}) { verbWord(title(.send)) }' "the private sentence no longer leads with Move's verb word"
# Privacy Pools (or Railgun, for a token that goes there) is a recipient at
# the top of To, named as Home names it.
# Its own mark now, and under Private.
# A card in To, as in From: its network only where it is not Ethereum, then what it earns.
use "$SENT" 'line: privateLine(.pools, base: privateNet == "Ethereum" ? nil : privateNet, picked: picked)) {' "Privacy Pools is no longer a recipient at the top of To"
use "$SENT" 'line: privateLine(.railgun, base: nil, picked: picked)) {' "Railgun is no longer a recipient for the tokens that go there"
# Named by its chain alone, as every place, now; no subtitle
# repeating the name (2026-12-05 walk: "Aztec / Aztec").
# Make private is a thread of its own (2026-12-17): the row names Ethereum alone.
use "$SENT" 'line: privateLine(.aztec, base: nil, picked: picked)) {' "your private account on Aztec is no longer a recipient in To"
use "$SENT" 'MoveTokenPlace(id: "aztec", title: "Aztec", group: String(localized: "Private"),' "your private account on Aztec is no longer a From in Send's token list, or lost its own noun"
# No Private switch in Send, and no private "network"
# either: private money is rows in Send's token list.
use "$SENT" 'MoveTokenPlace(id: "pools", title: "Privacy Pools", group: String(localized: "Private"), choices: privateChoices(pools, badge: badge),' "private money is no longer tiles in Send's token list, under its network"
! grep -q 'localized: "Ethereum · Private"' "$SENT" || { echo "✗ a private place is a network in Send's list again"; exit 1; }
! grep -q 'goPrivate(.send) } }))' "$SENT" \
    || { echo "✗ a Private switch came back to Send"; exit 1; }
! grep -qE 'case (swap|send|receive|buy|sweep), private|case private' "$SENT" || { echo "✗ Private became a verb"; exit 1; }
! grep -q 'PrivateMove.available ? \[nil\]' "$SENT" || { echo "✗ Private is in the verbs row"; exit 1; }
# No switch in the private sentence either: "from your
# private balance" opens Send's networks.
use "$MPRIV" 'action: { if move.stage == .ready { leave(.switchOff) } },' "the private send's \"from\" no longer opens Send's networks"
use "$MSCREEN" 'privately: chrome.movePrivately,' "Move no longer opens Send privately when asked"
use "$MSCREEN" 'chrome.movePrivately = nil; chrome.moveAztec = nil; chrome.moveRailgun = nil;' "a closed Move keeps opening privately"
# A private row opens its holding's page, and Send is on the page.
# Move is the way in since Add money went: no place's name is a
# door to a send.
! grep -q 'chrome.movePrivately = .deposit' "$HOLD" \
  && ! grep -q 'Text("Add money")' "$HOLD" && grep -q '                walletOpenHolding(holding)' "$HOLD" \
  && grep -q '            chrome.movePrivately = .send' "Casberi/Casberi/Screens/WalletHoldingSheet.swift" \
    || { echo "✗ A place's name opens a send, Add money is back, or a private row's page no longer sends from it"; exit 1; }
# Any sheet of Holdings' own would be a private flow outside Move.
# On its way's steps are a read: the sheet moves nothing, and its
# one door opens Move. A claim link's sheet is the link's own
# (docs/specs/claim-links-spec.md): Copy, Share and Take it back, which can
# pay only your own account (`FreshTx.Tx(linkBack:)`, claim-links-selftest).
[[ -z "$(grep 'feedSheet' "$HOLD" | grep -v 'feedSheet = \.onItsWay(item)' | grep -v 'feedSheet = \.claimLink(link.id)')" ]] || { echo "✗ Holdings raises a private flow of its own"; exit 1; }
! grep -q 'PrivateMove\|PrivateSender\|sendPrivately\|FreshReceive.shared.move' Casberi/Casberi/Screens/OnItsWaySheet.swift \
    || { echo "✗ On its way's steps sheet moves money: that is Move's alone"; exit 1; }
[[ ! -e Casberi/Casberi/Screens/MovePrivateSheet.swift ]] || { echo "✗ the standalone Move to private sheet is back"; exit 1; }
use "$MPRIV" 'MoveWord(YourAccount.short(address), ink: DS.textPrimary)' "the address to fund is no longer drawn by its tail"
use "$MPRIV" 'MoveWord(AddressBook.shared.name(for: to) ?? YourAccount.short(to), ink: MoveSentence.settledInk)' "the recipient is no longer drawn by its name, else its tail"
! grep -qE 'prefix\([0-9]+\)' "$MPRIV" || { echo "✗ the sentence draws an address's head"; exit 1; }
use "Casberi/Casberi/Model/PrivateMove.swift" 'let relayed = try await engine.relay(handle: spend.handle)' "a private send no longer goes through the relayer"
use "Casberi/Casberi/Model/PrivateMove.swift" 'PrivateMoneyStore.shared.maxSpend(chainId: network.chainId, symbol: "ETH", limit: Self.maxInputs)' "a private send's amounts are not what one send may spend (MAX_INPUTS notes, 2026-11-28)"
use "$PM" '"amount": "0x2386f26fc10000", "inputs": inputs, "outputs": outputs]' "the relayer's quote no longer carries the notes it spends (0xBow prices by count since 2026-11-20)"
use "Casberi/Casberi/Model/PrivateOnEthereum.swift" 'where upTo && !oneNote && relayed == nil && PrivateMove.multiNoteRefused(f)' "Max no longer falls back to a note per send when a multi-note send is refused"
use "tools/privacy-pools-engine/src/engine.js" 'inputs: c.inputs, outputs: c.outputs,' "the engine's yield-withdrawal quote no longer carries the note counts"
use "tools/privacy-pools-engine/src/engine.js" 'const r = await s.relayWithdraw(option);' "the engine no longer relays a withdrawal"
use "Casberi/Casberi/Resources/privacy-engine.js" 'relayWithdraw' "the shipped bundle cannot relay — rebuild with tools/privacy-pools-engine/build.mjs"
use "Casberi/Casberi/Design/BridgeIcon.swift" 'if PrivateMoney.isActivity(thing.sourceRef) { return "eye.slash" }' "a private move's Activity row lost its eye"
use "Casberi/Casberi/Model/WalletIngest.swift" 'venues: cash + privy + privately + lent,' "private money no longer counts in the Wallet's total"
# The three reads run beside the holdings now, so each is its own
# `async let` behind the one switch, and the sum is what the total takes.
use "Casberi/Casberi/Model/WalletIngest.swift" 'let privatelyOn = combined || yours' "Yours no longer counts your private balance; only All does"
# Each capped like Lent since 2026-12-10 (`privateWithin`): past five seconds
# the total stands on the place's last reading, dated.
use "Casberi/Casberi/Model/WalletIngest.swift" '{ await PrivateMoneyStore.shared.walletHolding() },' "the 0xBow private balance no longer reaches Yours and All"
use "Casberi/Casberi/Model/WalletIngest.swift" '{ await RailgunHoldings.shared.walletHolding() },' "the Railgun private balance no longer reaches Yours and All"
use "Casberi/Casberi/Model/WalletIngest.swift" '{ await AztecAccountStore.shared.walletHolding() },' "your Aztec account no longer reaches Yours and All"
use "Casberi/Casberi/Model/WalletIngest.swift" 'let privateParts = privatelyOn ? [await pooledRead, await railgunRead, await aztecRead] : []' "the private reads are made and not all summed into the total"
use "Casberi/Casberi/Model/WalletIngest.swift" 'if let privateAsOf { portfolio.asOf = min(portfolio.asOf ?? privateAsOf, privateAsOf) }' "a private place standing on its last reading is not dated"
use "Casberi/Casberi/Model/WalletIngest.swift" 'if await LendMove.within(seconds: LendMove.totalWait, Task { _ = await reading.value }) {' "the private places hold the total past its five seconds again"
use "Casberi/Casberi/Screens/FeedScreen+HomeHoldings.swift" 'let privately = lensOn ? homePrivatePlaces : []' "the Private section shows under Following or an app's pick (Privacy Pools has no pick)"
use "Casberi/Casberi/Shell/ShellChrome.swift" 'MainActor.assumeIsolated { HoldingsFold.shared.show(.privately) }' "Privacy Pools' and Railgun's tiles do not land on Home's Private"
use "Casberi/Casberi/Screens/FeedScreen+HomeHoldings.swift" 'walletPrivateGroupRows(place, rows: PrivateMoneyStore.shared.rows, mask: mask)' "a private place on Home opens on nothing"
use "Casberi/Casberi/Model/RoomAccounts.swift" 'holder: nil, group: trades, mark: "Privacy Pools", landing: .privateHoldings),' "Privacy Pools is a Wallet pick again"
use "Casberi/Casberi/Model/RoomAccounts.swift" 'holder: nil, group: trades, mark: "Railgun", landing: .privateHoldings),' "Railgun is a Wallet pick again"
use "Casberi/Casberi/Screens/FeedScreen+WalletTiles.swift" 'guard let seat = RoomAccounts.seat(chrome.roomScope(source), in: source), seat.picks,' "a stored scope or a hook picks an app that has no pick"
# On the deck it stands in the receipt, ready.
use "Casberi/Casberi/Screens/MovePrivate.swift" 'if let hidden { hiddenLine(hidden) }' "a private send no longer says how hidden it is"
use "Casberi/Casberi/Screens/FeedScreen+HomeHoldings.swift" 'let tokens = portfolioShown?.tokensOnly(appsApart: walletOnAll).positions ?? []' "the Tokens rows count private, lent or an app's money twice"
# Aztec's private block too (it stood in Public as well).
use "Casberi/Casberi/Model/WalletPortfolio.swift" 'holder != Self.privateHolderID && holder != Self.aztecHolderID && holder != Self.lentHolderID' "Tokens keeps a holder another section counts"
use "Casberi/Casberi/Screens/FeedScreen+Sheets.swift" 'let portfolio = whole.hiding(walletHidden).tokensOnly(appsApart: walletOnAll)' "the Tokens sheet counts private, lent or an app's money twice"
use "Casberi/Casberi/Model/WalletIngest.swift" 'venues: cash + privy + privately + lent,' "Lent is not in the Wallet's number"
use "Casberi/Casberi/Model/WalletIngest.swift" 'let (candidates, reached) = await heldCandidates(addresses: addresses)' "the holdings read skips the aToken filter"
use "Casberi/Casberi/Model/WalletIngest.swift" 'return (read.candidates.filter { !AaveLend.isReceipt($0.contract) }, read.reached)' "an aToken counts in Tokens beside Lent"
use "Casberi/Casberi/Screens/FeedScreen+WalletPages.swift" 'let lentUSD = lent.flatMap { $0.lend.standing(account: $0.account)?.usd } ?? 0' "Public's head does not count the lent standing the total counts"
! grep -q 'walletLentHead' Casberi/Casberi/Screens/FeedScreen+WalletLent.swift || { echo "✗ Lent is a section again (Public · Private, lent is a fact on the row)"; exit 1; }
use "Casberi/Casberi/Model/LendMove.swift" 'lentAnswered = found.count == AaveLend.markets.filter({ $0.place == .aave }).count && found.allSatisfy { $0.lent != nil }' "a partial Aave read is taken for nothing lent"
use "Casberi/Casberi/Model/LendMove.swift" '            && ollaAnswered' "a partial Olla read is taken for nothing staked"
use "Casberi/Casberi/Model/LendMove.swift" 'guard let last = Self.lastReading(for: account) else { return nil }' "Lent does not stand on its last reading when Aave is not reached"
use "Casberi/Casberi/Model/WalletIngest.swift" 'if let lentAsOf { portfolio.asOf = min(portfolio.asOf ?? lentAsOf, lentAsOf) }' "a last Lent reading is presented as current"
use "Casberi/Casberi/Model/WalletPortfolio.swift" '|| holderID == privateHolderID || holderID == lentHolderID' "Lent is drawn as a wallet or an app"
# Needs you and Take it back: the rows stand on Needs you's page
# and in its count, the act is a word in a push row behind a dialog, the
# ragequit is proved, checked against the chain BEFORE it is signed, and pays
# the owner; discovery keeps a deposit waiting or refused.
TAKE="Casberi/Casberi/Model/PrivateTakeBack.swift"
PAGES="Casberi/Casberi/Screens/FeedScreen+WalletPages.swift"
use "$PAGES" 'if walletShowsPrivate { WalletPrivateAsks() }' "Needs you's page no longer draws the private deposits"
use "$PAGES" 'let deposits = walletShowsPrivate ? PrivateMoneyStore.shared.asks().count : 0' "Needs you's count leaves out the private deposits"
use "$HOLD" 'return DSPushRow(title: Text(verbatim: ask.title), subtitle: line(ask, stage: stage),' "a deposit's ask is no longer the push row"
use "$HOLD" 'return Text("Take it back").foregroundStyle(DS.destructiveInk)' "Take it back is no longer a word in the row's line"
awk '/guard !working else \{ return \}/{getline; print}' "$HOLD" | grep -q 'confirming = ask' || { echo "✗ Take it back opens without the dialog"; exit 1; }
# A deposit still being checked: Take it back on its steps sheet, behind the dialog.
use "Casberi/Casberi/Screens/OnItsWaySheet.swift" 'out.append(.init(String(localized: "Take it back"), id: "takeBack", quiet: true) { confirming = true })' "a deposit being checked can no longer be taken back"
use "Casberi/Casberi/Screens/OnItsWaySheet.swift" 'if shields.isEmpty { takeBack(notes.map(\.commitment)) } else { takeBackRailgun(shields) }' "Take it back on the steps sheet takes nothing back"
use "$HOLD" 'commitments: notes.map(\.commitment))' "a waiting row's steps sheet is not handed its notes"
use "$ENGJS" 'const r = await s.prepareRageQuit({ commitment: note.commitment });' "the engine no longer proves a ragequit"
use "$BUNDLE" 'prepareRagequit' "the shipped bundle cannot take back — rebuild with tools/privacy-pools-engine/build.mjs"
use "$TAKE" 'guard quit.recipient.lowercased() == owner.lowercased() else {' "a ragequit paying someone else is signed"
sim=$(grep -n 'try await PrivacyTestnetSender.simulate(quit.tx)' "$TAKE" | cut -d: -f1)
snd=$(grep -n 'let hash = try await (note.root == nil' "$TAKE" | cut -d: -f1)
[[ -n "$sim" && -n "$snd" && "$sim" -lt "$snd" ]] || { echo "✗ Take it back is signed before it is simulated"; exit 1; }
use "$TAKE" 'PrivateMoneyStore.shared.remove(commitment: note.commitment)' "a taken-back note stays in Needs you"
use "$STORE" 'let unspent = found.notes.filter { ["ACTIVE", "PENDING", "REJECTED"].contains($0.status.uppercased())' "discovery drops a deposit waiting or refused"
echo "  ok   Needs you: the deposits counted and drawn, Take it back a word behind a dialog, simulated before it is signed"

# Round-ups into your private balance: offered only where a
# pool is, a send elsewhere sets nothing aside, the batch rides a deposit you
# confirmed, and its Activity row has no verb.
SEC="Casberi/Casberi/Screens/MoveSecurity.swift"
# One switch: nothing to pick. Saved with your sends only, in
# USDC: no Save now, no ppETH, ETH swapped for a dollar that is short.
# Asked in the + thread since 2026-12-23: the tray is gone.
RUPS="Casberi/Casberi/Screens/HomeAddChat.swift"
grep -qF 'saveRoundUpsNow' "$SEC" "$RUPS" && { echo "✗ Save now is back"; exit 1; }
grep -qF 'roundUpsRideInETH' Casberi/Casberi/Model/PrivateOnEthereum.swift && { echo "✗ round-ups deposit into ppETH again"; exit 1; }
grep -qF 'fundedByETH' "$SENT" && { echo "✗ round-ups swap ETH ahead of the ride again: the change is set aside in USDC as you go"; exit 1; }
use Casberi/Casberi/Model/PrivateOnEthereum.swift 'checked.approvals.isEmpty else {' "the ETH swap before a round-up is not Swap's checked call"
use "$RUPS" 'told(MoneyPlate.roundUps(' "the round-ups question no longer says where the change goes and when it turns private"
use "Casberi/Casberi/Model/MoneyPlate.swift" 'At \(target) it moves to your private balance, where it' "the Round-ups words no longer say when the change turns private"
use "$SENT" 'guard RoundUps.setting.on, !network.isTest else { return nil }' "a send on a test network rounds up into Round-ups"
mv=$(grep -n 'await Self.moveRoundUps(engine: engine, context: context)' "$MOVE" | cut -d: -f1)
dn=$(grep -n '            stage = .done(hash)$' "$MOVE" | tail -1 | cut -d: -f1)
[[ -n "$mv" && -n "$dn" && "$mv" -lt "$dn" ]] || { echo "✗ due round-ups no longer ride the deposit you confirmed"; exit 1; }
use "$MOVE" 'PrivateActivity.land(hash: hash, title: PrivateMoney.roundUpsTitle(figure: figure), context: context)' "moved round-ups land no Activity row"
use "$MOVE" 'let batch = RoundUps.privateMove(saved: RoundUps.privateSaved(on: chain), at: RoundUps.privateMoveAt),' "round-ups move per send, not together"
# Swaps and Buy round up: the swap's plan reads what it sells,
# a wrap and an unpriced token never; the buy rides only what can carry it;
# a Buy counts its change once paid.
use "$SENT" 'return s.quote.wrap == nil ? soldDollars(s) : nil' "a swap's round-up no longer reads what it sells, or rounds up a wrap"
use "$SENT" 'return RoundUps.carriesBuy(roundUpAct) && RoundUpsPot.carries(step.carry, from: network.chainId)' "a swap of ETH or a Buy carries change it cannot pay, or change under Across's minimum is carried"
use "Casberi/Casberi/Model/MoveRun.swift" 'let after = RoundUpsPot.after(roundUp, pot: RoundUpsPot.pot, setAside: rodeAside, moved: made?.moved)' "a send whose set-aside did not ride empties what was owed"
use "Casberi/Casberi/Model/MoveRun.swift" 'RoundUpsPot.owed = after.owed' "a send whose set-aside did not ride forgets the change"
use "$SENT" 'RoundUpsPot.owed = roundUp.carry' "a paid Buy's change is not owed to the next send"
use "$SENT" 'if rounds, roundUpStep?.moves == true, let words = roundUpPrint.first {' "the ledger says nothing when a move carries Round-ups to your private balance"
use "$SENT" 'if let change { rows.append(LedgerRow(id: "rounds", name: String(localized: "Round-ups"), value: Self.money(change))) }' "the ledger dropped this move's change to Round-ups"
echo "  ok   round-ups to private: offered where a pool is (Ethereum; Sepolia in DEBUG), moved together on a deposit you confirmed"
echo "  ok   swaps and Buy round up: what is sold, carried only where the dollar pays, a Buy counted"
echo "  ok   private is Send's: a recipient and a switch, opened from Holdings, relayed, the address by its tail"

# Receive to a fresh address: Receive's Private switch, off on
# arrival and only on your own account's Receive; the fresh sentence draws
# the address by its tail with the code carrying it whole on Sepolia, New
# address grey and Share pink; the move is an ordinary deposit for your own
# account (never depositFor), checked against the plan and the gas budget,
# signed by the fresh address's own key and sent from it; its root is
# DEBUG-only and device-only; Holdings looks too.
FRESHM="Casberi/Casberi/Model/FreshReceive.swift"
FRESHK="Casberi/Casberi/Model/FreshAddressKey.swift"
FRESHV="Casberi/Casberi/Screens/ReceivePlace.swift"
# No Private switch in Receive: your private balance is a place
# in Receive's "on" list, and picking it opens the fresh address.
! grep -q 'MovePrivateSwitch' "$SENT" || { echo "✗ a Private switch came back to Move"; exit 1; }
use "Casberi/Casberi/Screens/ReceivePlaces.swift" 'let poolsRow = PrivateMove.freshAvailable || DemoMode.isActive' "your private balance is no longer offered where Receive lands"
# The sentence names the place; the plate holds the whole address.
# no Privacy Pools page and no Aztec receive page; Receive is every place.
for gone in MoveFreshReceive MoveAztecReceive; do
    [[ ! -f "Casberi/Casberi/Screens/$gone.swift" ]] || { echo "✗ $gone.swift is back: Receive is the one page"; exit 1; }
done
! grep -q 'receiveInfo' "$SENT" || { echo "✗ Receive's ⓘ is back"; exit 1; }
use "$FRESHV" 'guard let entry = book.unusedCurrent() else {' "Privacy Pools' Copy no longer copies an address never used"
use "Casberi/Casberi/Screens/ReceivePlaces.swift" ': try? await RailgunPocket.privateAddress()' "To Railgun no longer copies your 0zk address"
! grep -qE 'prefix\([0-9]+\)' "$FRESHV" || { echo "✗ the fresh sentence draws an address's head"; exit 1; }
use "$FRESHM" 'return try await PrivacyEngine.shared.prepareDeposit(tokenId: PrivateMove.eth, value: value)' "a fresh move is no longer an ordinary deposit for your own account"
! grep -qi 'depositFor' "$FRESHM" || { echo "✗ a fresh move deposits for someone (depositFor)"; exit 1; }
use "$FRESHM" 'FreshAddress.matches(to: deposit.tx.to, value: deposit.tx.value, plan: plan, entrypoint: network.entrypoint)' "a fresh move is no longer checked against its plan"
use "$FRESHM" 'guard estimate > 0, estimate <= FreshAddress.gasBudget else' "a fresh move is no longer held to its gas budget"
use "$FRESHM" 'key: try FreshAddressKey.key(entry.index, root: entry.root), from: entry.address,' "a fresh move is no longer signed by the fresh address itself"
use "$FRESHM" 'gas: FreshAddress.gasBudget, tip: fees.tip, maxFee: fees.maxFee)' "a fresh move no longer sends at the fees it was planned with"
use "$FRESHM" 'if case .failed = entry.state, !force { continue }' "a failed fresh move asks Face ID every 15 s"
use "$SENDER" 'guard let tx = TestnetTx.Tx(chainId: network.chainId, nonce: nonce,' "a fresh key no longer signs through TestnetTx's testnet guard"
[[ $(head -1 "$FRESHK") == "#if DEBUG" && $(tail -1 "$FRESHK") == "#endif" ]] || { echo "✗ the fresh addresses' root is not DEBUG-only"; exit 1; }
! grep -q "SecItemAdd" "$FRESHK" || { echo "✗ the fresh addresses make a device-only root again"; exit 1; }
use "Casberi/Casberi/Model/FreshSigner.swift" "guard var fresh = PrivateRoot.derive(privateRoot, .freshAddresses) else" "the fresh addresses no longer come from the private root"
use "$FRESHK" "if let root { return try FreshSigner.key(index, root: root) }" "a root's fresh key is made somewhere other than FreshSigner"
use "$HOLD" 'await FreshReceive.shared.check(context: modelContext)' "Holdings no longer looks at the fresh addresses"
echo "  ok   a fresh address: Receive's switch, its tail and code, your own deposit sent from it, its root the private root"

# ── every gap closed on Ethereum ────────────────────────────────
# Receive privately on Ethereum: the fresh key, from the root, signs only what
# FreshTx can make (a router's deposit, a token's approval of its router);
# the deposit is checked against the plan and its gas budget before it signs;
# "too little" is computed from the pool and today's fees; a USDC payment's gas
# comes from your private ETH only while you look, and only when it covers it.
FSIGN="Casberi/Casberi/Model/FreshSigner.swift"
FTX="Casberi/Casberi/Model/FreshTx.swift"
ETH="Casberi/Casberi/Model/PrivateOnEthereum.swift"
CHAIN="Casberi/Casberi/Model/YourAccountChain.swift"
TMPF=$(mktemp /tmp/private-money-fresh.XXXXXX)
for f in "$FSIGN" "$FTX"; do [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }; done
! grep -q '#if DEBUG' "$FSIGN" "$FTX" || { echo "✗ the fresh addresses' mainnet signer is DEBUG-only (it must ship)"; exit 1; }
use "$FSIGN" 'guard let tx = FreshTx.Tx(network: network, nonce: nonce,' "a fresh key signs something FreshTx did not make"
# The portals a one-time address may claim from are Shield's own (item 51).
for portal in $(grep -o 'portal: "0x[0-9a-f]*"' Casberi/Casberi/Model/Aztec/ShieldWire.swift | grep -o '0x[0-9a-f]*'); do
  use "$FTX" "\"$portal\"" "Shield's portal $portal is not one a one-time address may claim from"
done
use "Casberi/Casberi/Model/Aztec/ShieldBridge.swift" 'case .ready(let calldata) where exit.unlinked == true:' "a claim Send said is unlinked falls back to your account"
use "Casberi/Casberi/Model/Aztec/ShieldBridge.swift" 'if !unlinked, !saidLinked, recipient.lowercased() != YourAccountKey.address?.lowercased() {' "a payment out of Aztec is claimed from your account where Send did not say so"
use "Casberi/Casberi/Screens/MoveAztecPrivate.swift" 'saidLinked: finishLinksYou' "Send's own warning is not what the exit is held to"
use "$FSIGN" 'guard let tx = FreshTx.Tx(home: chainId, from: from, nonce: nonce,' "a fresh key sends home something FreshTx did not make"
for pair in "8453 0x09aea4b2242abc8bb4bb78d537a67a245a7bec64" "4663 0xd29c85f15df544ba632c9e25829fd29d767d7978"; do
    set -- ${=pair}
    grep -q "$1: \"$2\"" Casberi/Casberi/Model/YourAccountAcross.swift && grep -q "chainId: $1, weth: .*spoke: \"$2\"\|spoke: \"$2\"" "$FTX" \
        || { echo "✗ a home origin's SpokePool is not Across's own on $1"; exit 1; }
done
use "Casberi/Casberi/Model/FreshReceive.swift" 'await lookHome(entry, network: network)' "money paid to a receive address on Base or Robinhood is never looked at"
use "Casberi/Casberi/Model/FreshReceive.swift" 'guard !watched.isEmpty || refunds else { return }' "a refund waits unseen until Receive is opened"
use "Casberi/Casberi/Model/FreshReceive.swift" 'await PrivateSendAway.lookRefunds(root: current?.root ?? PrivateRootKey.currentID, receive: makeForRefund)' "what Across gives back to a private send's sender is never looked at, or goes to the address Receive copies"
# A refund's address is its own: a payer may hold the one Receive copies, and
# would learn of the private send. Another is made after it, so it is never the
# newest; it is kept with the sender before anything is sent there, so a retry
# makes no second one (a run of twenty unused ends a new phone's walk).
use "Casberi/Casberi/Model/FreshReceive.swift" 'guard let refund = make(), refund.root == root, make() != nil else { return nil }' "the address a refund goes to can be the one Receive copies next, or another root's"
awk '/private static func refundIndex\(/,/^    }$/' "Casberi/Casberi/Model/PrivateSendAway.swift" > "$TMPF"
kp=$(grep -n 'if let kept = watched.first(where: { $0.address == s.address })?.to { return kept }' "$TMPF" | cut -d: -f1)
mk=$(grep -n 'guard let made = receive(s.root) else { return nil }' "$TMPF" | cut -d: -f1)
sv=$(grep -n 'if w.address == s.address { w.to = made }' "$TMPF" | cut -d: -f1)
[[ -n "$kp" && -n "$mk" && -n "$sv" && "$kp" -lt "$mk" && "$mk" -lt "$sv" ]] || { echo "✗ every look makes another address for the same refund"; exit 1; }
awk '/static func lookRefunds\(/,/^    }$/' "Casberi/Casberi/Model/PrivateSendAway.swift" > "$TMPF"
af=$(grep -n 'guard affordable >= floorFee else {' "$TMPF" | cut -d: -f1)
ix=$(grep -n 'guard let receiveIndex = refundIndex(s, receive: receive) else { continue }' "$TMPF" | cut -d: -f1)
sr=$(grep -n 'FreshSigner.sendRefund(' "$TMPF" | cut -d: -f1)
[[ -n "$af" && -n "$ix" && -n "$sr" && "$af" -lt "$ix" && "$ix" -lt "$sr" ]] || { echo "✗ an address is made for a refund that cannot go yet, or none for one that does"; exit 1; }
use "$FSIGN" 'guard network.chainId == FreshTx.homeChain, receiveIndex < FreshAddress.senderBase else' "a refund is sent on to a sender's index, not a receive address"
use "$FSIGN" 'let recipient = try address(receiveIndex, root: root)' "a refund's recipient is not derived from your own root"
use "Casberi/Casberi/Model/FreshReceive+Home.swift" 'guard (Self.homeTries[key] ?? 0) < 2 else {' "a dollar Across keeps giving back is sent home a third time"
! grep -q 'TestnetTx.Tx(\|PrivacyTestnetSender' "$FSIGN" || { echo "✗ the mainnet fresh signer goes through the testnet sender"; exit 1; }
use "$FSIGN" 'guard SignerKey.ethereumAddress(uncompressedPublicKey: [UInt8](k.publicKey.dataRepresentation))?.lowercased() == from.lowercased() else {' "a fresh key signs as another address"
use "$FRESHM" 'guard FreshAddress.matchesYield(to: d.tx.to, value: d.tx.value, approvals: d.approvals.count, budget: plan.budget, pool: pool) else {' "a fresh deposit on Ethereum is not checked against its plan"
use "$FRESHM" 'let plan = FreshAddress.yieldPlan(balance: balance, maxFee: String(fees.maxFee), minimumBudget: floor)' "too little to move on Ethereum is not the pool's minimum plus today's gas"
awk '/private func moveEthereum\(/,/^    }$/' "$FRESHM" > "$TMPF"
est=$(grep -n 'guard estimate > 0, estimate <= FreshAddress.gasBudget else' "$TMPF" | cut -d: -f1)
snd=$(grep -n 'let hash = try await FreshSigner.send(' "$TMPF" | cut -d: -f1)
[[ -n "$est" && -n "$snd" && "$est" -lt "$snd" ]] || { echo "✗ a fresh deposit on Ethereum is signed before its gas is estimated within the budget"; exit 1; }
grep -q 'from: entry.address, network: network, gas: FreshAddress.gasBudget,' "$TMPF" || { echo "✗ a fresh deposit on Ethereum is not sent from the fresh address at its planned gas"; exit 1; }
grep -q 'try await PrivateOnEthereum.open(wanted, reason: nil)' "$TMPF" || { echo "✗ a fresh move on Ethereum asks for you (it runs in the background)"; exit 1; }
use "$FRESHM" 'guard interactive, spendable >= cost else {' "a USDC payment's gas is paid from private ETH in the background, or beyond what it holds"
use "$FRESHM" 'reason: String(localized: "Move \(symbol) to private"), gasQuote: quote,' "paying a USDC payment's gas from private money does not ask for you"
use "$FRESHM" 'set(entry.id, .needsGas(amount: held), symbol: symbol)' "USDC with no gas and too little private ETH says nothing"
use "$FRESHV" 'needs a little private ETH to move' "the line no longer says a USDC payment needs private ETH"
! grep -qi 'depositFor' "$FRESHM" || { echo "✗ a fresh move deposits for someone (depositFor)"; exit 1; }
# USDC in Move's sentence; balance to balance; round-ups riding a Face ID
# operation, simulated whole before signing; the watch in every build; the
# restoring line.
use "$MOVE" 'return suggested(symbol: dollar, ladder: dollarLadder(dollar)) {' "a dollar's amounts no longer offer what others deposit, or lost the ladder"
use "$MOVE" 'PrivateMoney.choices(balance: held, reserve: "0", decimals: 6, ladder: $0, minimum: floor)' "a dollar's amounts do not start at its pool's minimum"
use "$MOVE" 'PrivateMoney.ladder(PrivateMoney.usdcLadder, from: leastIn(dollar) ?? "0", decimals: 6, places: 2)' "a dollar's first step is a round number over the pool's minimum, not the minimum"
use "$MOVE" 'let hash = try await PrivateOnEthereum.send(token: token, amount: value, to: to,' "a private send on Ethereum ignores the token or the recipient"
use "$MOVE" 'balanceToBalance: tag == nil && balanceToBalance == true' "a private send on Ethereum ignores the recipient's private account (a zk.money tag is paid as an address)"
use "$ETH" 'spend = balanceToBalance ? try await engine.prepareTransfer(tokenId: token, amount: hex, to: to)' "balance to balance is not a transfer inside the pool"
use "$ETH" 'return PrivateMoney.hasViewingKey(answer)' "a recipient's private account is not read off the keystore"
awk '/static func hasPrivateAccount\(/,/^    }$/' "$ETH" | grep -q 'return nil' || { echo "✗ an unanswered keystore read is taken for no private account (it would pay out publicly)"; exit 1; }
awk '/    func run\(\) async \{/,/^    }$/' "$MOVE" | grep -q 'guard balanceToBalance != nil else {' || { echo "✗ a private send runs without knowing where it goes"; exit 1; }
use "$MPRIV" 'if move.balanceToBalance == true, !move.away {' "the line does not say a send goes balance to balance (to Base or Robinhood it is paid out)"
use "$ENGJS" "recipientDiscoveryData: { evmAddress: getAddress(recipient.toLowerCase()) } });" "the engine's transfer finds the recipient some other way than the keystore"
! grep -q 'allowOutOfBandFallback' "$ENGJS" || { echo "✗ the engine falls back to secrets the app would have to deliver"; exit 1; }
use "$BUNDLE" 'sharesForUnderlying' "the shipped bundle cannot transfer on a yield pool — rebuild with tools/privacy-pools-engine/build.mjs"
awk '/static func transact\(_ items:/,/^    }$/' "$CHAIN" > "$TMPF"
ride=$(grep -n 'switch await Self.rideVerdict(ride, check: { extra in' "$TMPF" | cut -d: -f1)
rreq=$(grep -n 'a.calls += extra' "$TMPF" | cut -d: -f1)
rop=$(grep -n 'let outcome = try await operate(' "$TMPF" | cut -d: -f1)
[[ -n "$ride" && -n "$rreq" && -n "$rop" && "$ride" -lt "$rreq" && "$rreq" -lt "$rop" ]] || { echo "✗ round-ups riding an operation are signed before the whole is simulated"; exit 1; }
# The review of 2026-10-26, finding 5: a ride that does not check out is
# DROPPED and the send goes alone (never `throw`, never `require` on the ride).
awk '/switch await Self.rideVerdict\(ride, check:/,/^        }$/' "$TMPF" | grep -qE 'throw|try require' && { echo "✗ a failing round-up ride refuses the whole send"; exit 1; }
grep -q 'rode: rode)' "$TMPF" || { echo "✗ a dropped ride still reads as ridden"; exit 1; }
awk '/static func rideVerdict\(_ ride:/,/^    }$/' "$CHAIN" | grep -q 'let verdict = RoundUps.rideVerdict(written: true, checked: checked)' || { echo "✗ the ride's verdict is not RoundUps.rideVerdict's"; exit 1; }
grep -q 'let kept = ride.isEmpty ? await Prepared.take(' "$TMPF" || { echo "✗ a riding deposit signs the preview's operation without it"; exit 1; }
use "Casberi/Casberi/Model/MoveRun.swift" 'try await Self.spend(batch, on: net, account: account, roundUp: nil, ride: ride, reason: reason,' "Round-ups no longer ride the Face ID operation"
use "Casberi/Casberi/Model/MoveRun.swift" 'let rode = done.rode && !ride.isEmpty' "Round-ups that did not ride are counted as set aside"
grep -qF 'roundUpCarried' "$SENT" && { echo "✗ round-ups buy a token again"; exit 1; }
use "$ETH" 'guard d.tx.to.lowercased() == pool.router.lowercased(), d.share.lowercased() == pool.share.lowercased(),' "round-ups ride a deposit to something other than ppUSDC's router"
awk '/static func schedule\(\)/,/^    }$/' "$WATCH" | grep -q '#if DEBUG' && { echo "✗ the background watch is scheduled in DEBUG builds only"; exit 1; }
awk '/private static func handle\(/,/^    }$/' "$WATCH" | grep -q '#if DEBUG' && { echo "✗ the background watch's pass runs in DEBUG builds only"; exit 1; }
awk '/static func restoreNotes\(\)/,/^    }$/' "$WATCH" | grep -q 'if await findNotes(of: root, on: network) { PrivateRootKey.markFound(root) }' || { echo "✗ a new phone does not find its notes"; exit 1; }
awk '/static func findNotes\(of root: String/,/^    }$/' "$WATCH" | grep -q 'try await PrivateOnEthereum.open(root, reason: nil)' || { echo "✗ a new phone does not find its notes on Ethereum"; exit 1; }
use "$HOLD" 'Text("Restoring Privacy Pools")' "a new phone's restore says nothing in Holdings"
use "$HOLD" 'if PrivateMoneyStore.shared.restoring {' "the restoring line is not tied to the restore"
grep -q 'store.beginRestore()' "$WATCH" && grep -q 'store.beginRestore()' "$FRESHM" || { echo "✗ a restore does not mark itself"; exit 1; }
! grep -q 'ProgressView' "$HOLD" || { echo "✗ Holdings draws a spinner for private money"; exit 1; }
rm -f "$TMPF"
echo "  ok   Ethereum, every gap: fresh addresses sign their own deposit, USDC, balance to balance, round-ups ride, the watch, restoring"
# No lime (user: "why not the one we already use our pink"):
# private money is marked in the app's pink, and the token is gone.
! grep -rq 'privateMark' Casberi/Casberi || { echo "✗ private money has a colour of its own again"; exit 1; }
use "$MPRIV" 'DSToggleRow(title: Text("Private"), isOn: $isOn)' "the Private switch is tinted apart from every other switch"
echo "  ok   private money counts once: in the total and the box, never in Tokens; marked in the app's pink"

# ETHEREUM: your account sends, Face ID signs, and nothing is
# signed before it is simulated; the owner is your account; every deposit
# earns (the token's own yield pool and router, at most the budget); Take it
# back is the ragequit FROM your account (the pool lets only the owner) with
# the zap after it; a relayed send asks for the device owner; the row's
# rate is read live; the DEBUG test sender is never used; no step hides
# behind DEBUG (the kill switch is the one way off); every mainnet move was
# run against mainnet in simulation, with five mutations caught.
TMP0=$(mktemp /tmp/private-money-chain.XXXXXX)
ETH="Casberi/Casberi/Model/PrivateOnEthereum.swift"
YIELD="Casberi/Casberi/Model/PrivateYield.swift"
CHAIN="Casberi/Casberi/Model/YourAccountChain.swift"
SIMREC="tools/privacy-pools-engine/mainnet-sim.json"
for f in "$ETH" "$YIELD" "$CHAIN" "$SIMREC"; do [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }; done
! grep -q '#if DEBUG' "$ETH" "$YIELD" || { echo "✗ a mainnet step is DEBUG-only (it must ship; the kill switch is the way off)"; exit 1; }
! grep -q 'PrivacyTestnetSender\|TestnetTx' "$ETH" || { echo "✗ the DEBUG test sender reaches mainnet"; exit 1; }
use "$ETH" 'static var owner: String? { YourAccountKey.address }' "the owner on Ethereum is no longer your account"
use "$ETH" 'openedKey = try await PrivacyEngine.shared.open(seed: seed, owner: owner, network: network).viewingPublicKey' "the private account no longer opens with your account as its owner"
use "$ETH" 'guard PrivateMainnet.on else { throw PrivacyNetwork.Refusal.notServed(network.chainId) }' "Ethereum opens with the kill switch off"
use "$ETH" 'guard tx.to.lowercased() == network.keystore.lowercased() else { throw Failure.notOwner }' "the registration may call something other than the keystore"
use "$ETH" 'guard d.tx.to.lowercased() == pool.router.lowercased(), d.share.lowercased() == pool.share.lowercased(),' "a deposit may go somewhere other than its token's yield router"
use "$ETH" 'carried <= most else { throw Failure.noPool }' "a deposit may carry more than its budget"
use "$ETH" 'guard quit.recipient.lowercased() == owner.lowercased() else { throw Failure.notOwner }' "a ragequit paying someone other than your account is signed"
use "$ETH" 'reason: String = String(localized: "Send from Privacy Pools"),' "a relayed send no longer asks for the device owner"
use "$ETH" 'try await open(account, reason: reason)' "a relayed send no longer asks for the device owner"
# Now `send` hands every relayed send to `relayedSend`, which opens.
awk '/static func send\(token: String/,/^    }$/' "$ETH" | grep -q 'relayedSend(account: account' || { echo "✗ a relayed send skips the one door that asks for the device owner"; exit 1; }
awk '/private static func relayedSend\(/,/^    }$/' "$ETH" | grep -q 'try await open(account, reason: reason)' || { echo "✗ a relayed send opens without asking for the device owner"; exit 1; }
[[ $(grep -c 'try await YourAccountChain.privateCalls(' "$ETH") -ge 2 ]] || { echo "✗ a deposit or Take it back no longer goes through your account"; exit 1; }
awk '/static func privateCalls\(/,/^    }$/' "$CHAIN" > "$TMP0"
grep -q 'throw Failure(message: String(localized: "\\(net.name) could not check this, so nothing was signed"))' "$TMP0" || { echo "✗ a private call no node would simulate is signed"; exit 1; }
# The simulation runs beside the deployed check and the signer; its answer
# is awaited, then required, before anything is signed.
grep -q 'async let simulating = check(net, account: account' "$TMP0" || { echo "✗ a private call is not simulated"; exit 1; }
sim=$(grep -n 'let simulated = await simulating' "$TMP0" | cut -d: -f1)
req=$(grep -n 'try require(simulated, on: net, swaps: false)' "$TMP0" | cut -d: -f1)
op=$(grep -n 'let outcome = try await operate(' "$TMP0" | cut -d: -f1)
[[ -n "$sim" && -n "$req" && -n "$op" && "$sim" -lt "$req" && "$req" -lt "$op" ]] || { echo "✗ a private call is signed before its simulation is required to land"; exit 1; }
# Under Privacy Pools a row says its rate alone.
use "$HOLD" 'case .held: (nil, DS.textSecondary, PrivateMoneyStore.shared.heldRate(row), DS.textSecondary)' "a private row no longer says its rate"
use Casberi/Casberi/Model/PrivateMoneyStore.swift 'let rate = PrivateYield.line(apy: heldAPY(row.symbol, pool: pool)) ?? String(localized: "On Aave")' "a private row is not worded as a lent row: \"3.8% on Aave · Ethereum\""
use "$HOLD" 'await store.readYield()' "Holdings no longer reads the rate live"
! grep -q 'apys\[.*\] = [0-9]' "$STORE" || { echo "✗ a rate is written in, not read"; exit 1; }
use "$TAKE" 'let (hash, figure, pending) = try await PrivateOnEthereum.takeBack(note)' "Take it back on Ethereum is not your account's"
grep -qF 'router: "0x68b3465833fb72a70ecdf485e0e4c7bd8665fc45",' Casberi/Casberi/Model/YourAccountSwap.swift \
    || { echo "✗ Swap's Ethereum SwapRouter02 is no longer the one Take it back unwraps through"; exit 1; }
python3 -I - "$SIMREC" <<'PY' || { echo "✗ the mainnet simulation record is not nine landed moves from a real Safe proxy"; exit 1; }
import json, sys
r = json.load(open(sys.argv[1]))
s = r["scenarios"]
assert r.get("mutation") is None
assert all(s[k]["ok"] for k in ("eth", "usdc", "usdt", "ragequit", "withdraw", "fresh", "transfer", "usdcsend", "usdtsend", "freshusdc", "roundups")), s
f = s["fresh"]
assert int(f["paid"]) > int(f["threshold"]) == int(f["minUnderlying"]) + int(f["reserve"]), "the fresh deposit was not planned from the minimum and the gas"
assert int(f["dust"]) >= 0 and f["validatedGas"] <= 1250000, "the fresh address could not pay its gas"
assert s["transfer"]["refusedUnregistered"] == "RecipientViewingKeyUnregistered" and int(s["transfer"]["sharesToB"]) > 0, "balance to balance"
assert int(s["usdcsend"]["received"]) >= int(s["usdcsend"]["amount"]), "private USDC paid out"
assert s["usdt"]["approvals"] >= 2, "USDT over a standing allowance is approved to zero first"
assert int(s["usdtsend"]["received"]) >= int(s["usdtsend"]["amount"]), "private USDT paid out"
assert int(s["freshusdc"]["gasPaidWei"]) >= int(s["freshusdc"]["needWei"]), "private ETH paid the fresh address's gas"
assert all(g <= 1250000 for g in s["freshusdc"]["gas"]), "the fresh address's USDC moves fit their gas"
assert int(s["roundups"]["batch"]) >= int(s["roundups"]["minUnderlying"]), "round-ups moved under the pool's minimum"
assert int(s["ragequit"]["ethBack"]) >= int(s["eth"]["spentWei"]) * 999 // 1000, "Take it back returns the deposit"
w = s["withdraw"]
# The yield router turns shares back to ETH rounding up, by a wei (SDK 1.1.0).
assert int(w["amount"]) <= int(w["received"]) <= int(w["amount"]) + int(w["amount"]) // 10000, "the recipient gets the amount"
assert s["withdraw"]["processor"].lower() == "0x77613d670bb9fd48a9898d0eac8ebf21b566f960", "the router is the withdrawal's processor"
# The review of 2026-10-26: the account is a real SafeL2 1.4.1 proxy, each move
# checked as the app checks it and run as the operation; Take it back unwraps
# through SwapRouter02; ppETH's router refunded into the cold proxy.
a = r["account"]
assert "proxy" in a["kind"] and a["singleton"].lower() == "0x29fcb43b46531bca003ddc8fcb67ffe91900c762" and a["threshold"] == 1, "the account is not the app's Safe proxy"
calls = s["ragequit"]["calls"]
assert any(c.endswith("0xa9059cbb") and c.startswith("0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2") for c in calls), "Take it back's WETH does not go to the router"
assert any(c == "0x68b3465833fb72a70ecdf485e0e4c7bd8665fc45 0x49404b7c" for c in calls), "Take it back is not unwrapped by the router"
assert not any(c.endswith("0x2e1a7d4d") for c in calls), "Take it back calls WETH's own withdraw"
assert int(s["eth"]["refundWei"]) > 0, "ppETH's refund into the proxy is unproven"
assert s["roundups"].get("refusedRideDroppedSendLands") is True, "a refused ride is not shown dropped with the send landing alone"
assert s["withdraw"].get("relayedAfterAnotherOpen") is True, "a relay after another account opened is unproven"
PY
rm -f "$TMP0"
echo "  ok   Ethereum: your account sends what was simulated, owns and takes back; every deposit earns; the rate read live"

TMP=$(mktemp -d /tmp/private-money-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
enum DS { static let device = "Casberi" }
// Your own node, as `OwnNodeStore` keeps it: none here, so the wire reads its
// public nodes. The wire names it since reads go to a node you set.
struct OwnNodeSettings { var nodes: [String: String] = [:]; func address(for c: Int) -> String? { nodes[String(c)] } }
enum OwnNodeStore {
    nonisolated(unsafe) static var settings = OwnNodeSettings()
    static func nodes(for c: Int, else others: [String]) -> [String] { settings.address(for: c).map { [$0] } ?? others }
}
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
typealias P = PrivateMoney

// The ASP's answer.
func asp(_ s: String) -> P.Status? { P.status(asp: Data(s.utf8)) }
check(asp(#"{"status":"pending"}"#) == .waiting, "pending is waiting")
check(asp(#"{"status":"unknown"}"#) == .waiting, "unknown is waiting (not indexed yet)")
check(asp(#"{"status":"approved","timestamp":1}"#) == .approved, "approved")
check(asp(#"{"status":"rejected"}"#) == .rejected, "rejected")
check(asp(#"{"status":"poi_required"}"#) == .needsProof, "poi_required needs proof")
check(asp(#"{"status":"teapot"}"#) == nil && asp("<html>") == nil && asp("{}") == nil, "anything else changes nothing")
check(P.statusURL(aspUrl: "https://api-dev.0xbow.io", labelHash: "1926704")?.absoluteString == "https://api-dev.0xbow.io/labels/1926704/status",
      "the status URL carries the hash")
check(P.statusURL(aspUrl: "https://api-dev.0xbow.io", labelHash: "0x1a2b") == nil, "a hex label is never asked")
check(P.statusURL(aspUrl: "https://api-dev.0xbow.io", labelHash: "12/../x") == nil, "a path is never asked")

// Rows.
let t0 = Date(timeIntervalSince1970: 1_000_000), t1 = t0.addingTimeInterval(60)
func note(_ c: String, _ amount: String, _ s: P.Status, _ at: Date = t0, _ sym: String = "ETH") -> P.Note {
    .init(commitment: c, label: "0x1", labelHash: "1", symbol: sym, amount: amount, decimals: 18, chainId: 11155111, tx: "0x", at: at, status: s)
}
let notes = [note("a", "1000000000000000", .approved), note("b", "3000000000000000", .approved),
             note("c", "1000000000000000", .waiting, t1), note("d", "500000000000000", .needsProof, t0),
             note("e", "2000000000000000", .rejected, t0.addingTimeInterval(-10)), note("f", "7", .approved, t0, "USDC"),
             note("g", "500000000000000", .waiting, t0)]
let rows = P.rows(notes)
check(rows.map(\.id) == ["0:ETH:11155111", "0:USDC:11155111", "1:ETH:11155111", "2:ETH:11155111"], "private first, then waiting, then refused, A–Z within (\(rows.map(\.id)))")
check(rows.first?.amount == "4000000000000000", "a token's private notes are summed")
check(rows[2].amount == "1500000000000000" && rows[2].since == t0, "a waiting row sums its notes and dates from the oldest")
check(rows[3].amount == "2500000000000000", "poi_required is not approved either: drawn with the refused")
check(rows[0].since == nil, "a private row has no since")
check(rows[0].title == "ETH" && rows[2].title == "ETH" && rows[3].title == "ETH", "the rows' names: the token alone, the section says private")
check(P.rows([note("z", "0", .approved), note("y", "x", .approved)]).isEmpty, "a zero or unreadable amount draws nothing")
check(P.anyWaiting(notes) && !P.anyWaiting([note("a", "1", .approved)]), "waiting is asked again, approved is not")
check(P.anyWaiting([note("p", "1", .needsProof)]) && !P.anyWaiting([note("r", "1", .rejected)]), "poi_required is asked again, rejected is not")

// Needs you (narrowed): only a deposit refused or
// wanting a proof, oldest first; one still being checked asks nothing.
let now0 = t1.addingTimeInterval(3600)
let asks = P.asks(notes, now: now0)
check(asks.map(\.id) == ["e", "d"], "refused only, oldest first (\(asks.map(\.id)))")
check(asks.map(\.title) == ["0.002 ETH not approved", "0.0005 ETH not approved"],
      "the rows' words (\(asks.map(\.title)))")
check(P.asks([note("w", "1", .waiting)], now: now0).isEmpty, "a deposit being checked needs you")
check(P.asks([note("a", "1", .approved)], now: now0).isEmpty, "an approved deposit still needs you")
check(P.asks([note("z", "0", .rejected)], now: now0).isEmpty, "an empty note needs you")
var utc = Calendar(identifier: .gregorian)
utc.timeZone = TimeZone(identifier: "UTC")!
let at = Date(timeIntervalSince1970: 1_793_024_040)  // 2026-10-26 14:14 UTC
func since(_ now: Date) -> String {
    P.since(at, now: now, calendar: utc, locale: Locale(identifier: "en_US")).replacingOccurrences(of: "\u{202F}", with: " ")
}
check(since(at.addingTimeInterval(3 * 3600)) == "Since 2:14 PM", "today's wait says its time (\(since(at.addingTimeInterval(3 * 3600))))")
check(since(at.addingTimeInterval(86_400)) == "Since Oct 26", "an older wait says its day (\(since(at.addingTimeInterval(86_400))))")
check(P.takenBackTitle(figure: "0.0001 ETH", to: "...DeBb") == "0.0001 ETH back to ...DeBb", "a taken-back deposit's Activity row, with no verb")
check(P.roundUpsTitle(figure: "0.00012 ETH") == "0.00012 ETH round-ups to private", "round-ups moved in, with no verb")
check(P.held(notes, symbol: "ETH") == Decimal(string: "4000000000000000"), "held counts approved notes only")

// In the Wallet's number: approved notes on a network with value, once.
func onChain(_ n: P.Note, _ chain: Int) -> P.Note {
    .init(commitment: n.commitment, label: n.label, labelHash: n.labelHash, symbol: n.symbol, amount: n.amount, decimals: n.decimals,
          chainId: chain, tx: n.tx, at: n.at, status: n.status)
}
let mainnet = notes.map { onChain($0, 1) }
let prices = ["eth": 2000.0, "usdc": 1.0]
check(abs(P.worthUSD(mainnet, prices: prices) - 8) < 1e-9, "approved mainnet notes are worth their price (\(P.worthUSD(mainnet, prices: prices)))")
check(P.worthUSD(notes, prices: prices) == 0, "Sepolia's notes count nothing")
check(P.worthUSD([onChain(note("w", "1000000000000000", .waiting), 1)], prices: prices) == 0, "a deposit waiting for approval counts nothing yet")
check(P.worthUSD(mainnet, prices: ["usdc": 1]) < 1e-9, "a token with no price counts nothing")
check(P.rows(mainnet).first.map { P.rowUSD($0, prices: prices) } == 8, "a mainnet row's dollars")
check(rows.first.map { P.rowUSD($0, prices: prices) } == .some(nil), "a Sepolia row states its quantity")
check(P.rows([note("a", "1", .approved), onChain(note("b", "1", .approved), 1)]).count == 2, "one row per network")
check(P.network(11155111) == "Sepolia" && P.network(1) == "Ethereum", "the row's network")

// Sending from it.
let details = #"{"assets":[{"address":"0xEeee","ticker":"ETH","fixedFeeAmount":"21000","feeBPS":"10"},{"ticker":"USDC","fixedFeeAmount":"21000"}]}"#
let terms = P.relayerTerms(Data(details.utf8))
check(terms == P.RelayerTerms(feeBPS: 10, fixed: "21000"), "the relayer's ETH terms (\(String(describing: terms)))")
check(P.relayerTerms(Data("{}".utf8)) == nil && P.relayerTerms(Data("<html>".utf8)) == nil, "no terms, no fee")
check(terms.map { P.relayFee("50000000000000", terms: $0) } == "50000021000", "10 bps of 0.00005 ETH plus the fixed part (the trial's 0.00000005)")
check(terms.map { P.relayFee("1", terms: $0) } == "21001", "a share is rounded up, never to nothing")
// A fee quote names no one (2026-12-08; ETHBEAT's Privacy Pools v2 finding).
let quoteBody = P.feeQuoteBody(asset: "0xShare", inputs: 3, outputs: 2)
check(Set(quoteBody.keys) == ["asset", "commit", "extraGas", "amount", "inputs", "outputs"], "a fee quote's body is the pool and its notes, nothing else (\(quoteBody.keys.sorted()))")
check(quoteBody["commit"] as? Bool == false && quoteBody["asset"] as? String == "0xShare" && quoteBody["inputs"] as? Int == 3 && quoteBody["outputs"] as? Int == 2, "a fee quote is uncommitted and priced on its notes")
check(P.spendable(notes, chainId: 11155111) == "4000000000000000", "only approved notes are spendable")
check(P.spendable(notes, chainId: 1) == "0", "another network's notes are not")
check(P.isAddress("0xEB3e3961008952348445513e418ad6F43C23ca9a") && !P.isAddress("0xEB3e") && !P.isAddress("vitalik.eth"), "an address is 0x and forty hex digits")
check(P.decimal(hex: "0x38d7ea4c68000") == "1000000000000000" && P.decimal(hex: "0x0") == "0" && P.decimal(hex: "12") == "0", "hex to decimal")
check(P.activityTitle(figure: "0.001 ETH", to: nil) == "0.001 ETH to Privacy Pools", "moving in, with no verb, names the place")
check(P.activityTitle(figure: "0.001 ETH", to: "...ca9a") == "0.001 ETH to ...ca9a", "a private send, with no verb")
check(P.activityTitle(figure: "1 USDC", to: "...ebf6", on: "Aztec") == "1 USDC to ...ebf6 on Aztec", "a send from Aztec names where it went")
// A private row's parts, read back by its writer.
check(P.activityParts("1 USDC to ...ebf6 on Aztec") == P.ActivityParts(kind: .sent, figure: "1 USDC", party: "...ebf6", network: "Aztec"), "a send on Aztec: who, what and where")
check(P.activityParts("1 USDC to ...ebf6") == P.ActivityParts(kind: .sent, figure: "1 USDC", party: "...ebf6"), "a send from before sends named where they went names no network")
check(P.activityParts("2 USDC to Bob on Mars") == P.ActivityParts(kind: .sent, figure: "2 USDC", party: "Bob on Mars"), "an unknown network is part of the name")
check(P.activityParts("0.001 ETH to Privacy Pools") == P.ActivityParts(kind: .movedIn, figure: "0.001 ETH", party: "Privacy Pools"), "moving in to Privacy Pools")
check(P.activityParts("5 USDC to Aztec") == P.ActivityParts(kind: .movedIn, figure: "5 USDC", party: "Aztec"), "a place is moving in, never a person")
check(P.activityParts("Received 5.21 USDC privately on Aztec") == P.ActivityParts(kind: .received, figure: "5.21 USDC", network: "Aztec"), "paid on Aztec")
check(P.activityParts("0.002 ETH round-ups to private") == P.ActivityParts(kind: .roundUps, figure: "0.002 ETH"), "round-ups")
check(P.activityParts("0.01 ETH back to ...a3f1") == P.ActivityParts(kind: .back, figure: "0.01 ETH", party: "...a3f1"), "taken back")
check(P.swapTitle(paid: "200 USDC", got: "0.0519 ETH") == "200 USDC for 0.0519 ETH in Privacy Pools", "a swap's Activity row, with no verb")
check(P.activityParts("200 USDC for 0.0519 ETH in Privacy Pools") == P.ActivityParts(kind: .swapped, figure: "200 USDC", party: "0.0519 ETH"), "a swap inside the pool: what was paid and what came back")
check(P.activityParts("Swapped 1 ETH → 3,000 USDC") == nil && P.activityParts("") == nil, "a shape this file never writes is not read")
check(P.activityNetwork(content: "https://aztecscan.xyz/tx-effects/0xab") == "Aztec"
      && P.activityNetwork(content: "https://sepolia.etherscan.io/tx/0x1") == "Sepolia"
      && P.activityNetwork(content: "https://etherscan.io/tx/0x1") == "Ethereum"
      && P.activityNetwork(content: "") == nil, "a row's network is its door's")
check(P.activityPlace(content: "https://aztecscan.xyz/tx-effects/0xab") == "Aztec"
      && P.activityPlace(content: "https://etherscan.io/tx/0x1") == "Privacy Pools"
      && P.activityPlace(content: "https://basescan.org/tx/0x1") == "Privacy Pools", "a receipt's place is its door's: Aztec, or Privacy Pools")
check(P.isActivity("private:0xab") && !P.isActivity("privacypools:dep:1") && !P.isActivity(nil), "an Activity row is its own ref")

// Amounts.
check(P.figure("1000000000000000", decimals: 18, symbol: "ETH") == "0.001 ETH", "0.001 ETH (\(P.figure("1000000000000000", decimals: 18, symbol: "ETH")))")
check(P.baseUnits("0.001", decimals: 18) == "1000000000000000", "0.001 ETH in wei")
check(P.baseUnits("1", decimals: 18) == "1000000000000000000", "1 ETH in wei")
check(P.baseUnits("0.0000000000000000001", decimals: 18) == nil, "more places than the token has is refused")
check(P.baseUnits("0", decimals: 18) == nil && P.baseUnits("abc", decimals: 18) == nil && P.baseUnits("-1", decimals: 18) == nil, "nothing that is not a positive amount")
check(P.hex("1000000000000000") == "0x38d7ea4c68000", "wei to 0x-hex")
check(P.hex("0") == "0x0" && P.hex("255") == "0xff" && P.hex("0x1") == nil, "0, 255 and a non-decimal")
check(P.reserve(gasPrice: "1000") == "4400000000", "the reserve is the budget at twice the price")
check(P.choices(balance: "6000000000000000", reserve: "1000000000000000") == ["0.00001", "0.00005", "0.0001", "0.0005", "0.001", "0.005"], "the ladder the balance allows after the reserve")
check(P.choices(balance: "1000000000000000", reserve: "1000000000000000").isEmpty, "nothing when the reserve takes it all")

// The testnet transaction, against viem.
let data70 = "0x" + String(repeating: "ab", count: 70)
let tx = TestnetTx.Tx(chainId: 11155111, nonce: "0x7", maxPriorityFeePerGas: "0xf4240", maxFeePerGas: "0x9502f900", gas: "0x10c8e0",
                      to: "0xEB3e3961008952348445513e418ad6F43C23ca9a", value: "0x38d7ea4c68000", data: data70)!
check(TestnetTx.hex(tx.unsigned) == "0x02f87883aa36a707830f4240849502f9008310c8e094eb3e3961008952348445513e418ad6f43c23ca9a87038d7ea4c68000b846" + String(repeating: "ab", count: 70) + "c0",
      "the unsigned payload is viem's")
check(TestnetTx.hex(tx.signingHash) == "0xdd20d0f8081f4084fbd091675298005740de494d2802dbc7224054e2407b54cf", "the signing hash is viem's")
let r1 = [UInt8(0)] + [UInt8](repeating: 0x11, count: 31), s1 = [UInt8](repeating: 0x22, count: 32)
check(tx.signed(yParity: 1, r: r1, s: s1).map(TestnetTx.hex) == "0x02f8ba83aa36a707830f4240849502f9008310c8e094eb3e3961008952348445513e418ad6f43c23ca9a87038d7ea4c68000b846" + String(repeating: "ab", count: 70) + "c0019f" + String(repeating: "11", count: 31) + "a0" + String(repeating: "22", count: 32),
      "signed, parity 1, a leading zero byte dropped from r")
let tx0 = TestnetTx.Tx(chainId: 11155111, nonce: "0x0", maxPriorityFeePerGas: "0xf4240", maxFeePerGas: "0x9502f900", gas: "0x10c8e0",
                       to: "0xEB3e3961008952348445513e418ad6F43C23ca9a", value: "0x0", data: "0x")!
check(TestnetTx.hex(tx0.unsigned) == "0x02ea83aa36a780830f4240849502f9008310c8e094eb3e3961008952348445513e418ad6f43c23ca9a8080c0", "zero nonce, value and data")
check(tx0.signed(yParity: 0, r: [UInt8](repeating: 0x33, count: 32), s: [0, 0] + [UInt8](repeating: 0x44, count: 30)).map(TestnetTx.hex)
      == "0x02f86b83aa36a780830f4240849502f9008310c8e094eb3e3961008952348445513e418ad6f43c23ca9a8080c080a0" + String(repeating: "33", count: 32) + "9e" + String(repeating: "44", count: 30),
      "signed, parity 0")
check(tx.signed(yParity: 2, r: r1, s: s1) == nil && tx.signed(yParity: 0, r: [1], s: s1) == nil, "a bad signature is refused")
for chain in [1, 8453, 4663, 84532] {
    check(TestnetTx.Tx(chainId: chain, nonce: "0x0", maxPriorityFeePerGas: "0x1", maxFeePerGas: "0x1", gas: "0x1",
                       to: "0xEB3e3961008952348445513e418ad6F43C23ca9a", value: "0x0", data: "0x") == nil, "no transaction on chain \(chain)")
}
check(TestnetTx.Tx(chainId: 11155111, nonce: "0x0", maxPriorityFeePerGas: "0x1", maxFeePerGas: "0x1", gas: "0x1",
                   to: "0xEB3e", value: "0x0", data: "0x") == nil, "a short address is refused")

// Where the engine's node requests go.
typealias W = PrivacyEngineWire
let node = "https://ethereum-sepolia-rpc.publicnode.com", logs = PrivacyNetwork.sepoliaLogsUrl
func route(_ url: String, _ body: String?) -> String { W.routed(URL(string: url)!, body: body, rpcUrl: node, logsUrl: logs).absoluteString }
check(route(node, #"{"jsonrpc":"2.0","id":1,"method":"eth_getLogs","params":[]}"#) == logs, "a log read goes to the node that keeps them")
check(route(node, #"[{"method":"eth_blockNumber"},{"method":"eth_getLogs"}]"#) == logs, "a batch with a log read goes there too")
check(route(node, #"{"method":"eth_call"}"#) == node, "anything else stays on the network's node")
check(route("https://api-dev.0xbow.io/x", #"{"method":"eth_getLogs"}"#) == "https://api-dev.0xbow.io/x", "another host is never routed")
check(route(node, nil) == node && route(node, "not json") == node, "no body stays")
// A node that takes a log window and never answers is left, and asked again.
let window = #"{"method":"eth_getLogs","params":[]}"#
check(W.logWait(unanswered: 0) * 2 < 20 && W.logWait(unanswered: 2) * 2 > 60 && W.readsLogs(window) && !W.readsLogs(#"{"method":"eth_call"}"#), "a log window is left soon the first time, and given longer after")
check(W.asksAgain(unanswered: 2, relayer: false, body: window) && !W.asksAgain(unanswered: 3, relayer: false, body: window), "a log window is asked three times, then it is an outage")
check(W.asksAgain(unanswered: 1, relayer: true, body: nil) && !W.asksAgain(unanswered: 1, relayer: false, body: #"{"method":"eth_call"}"#), "the relayer is asked again, and a small read goes to the standby")
check(W.missesHead(#"{"error":{"message":"block range extends beyond current head block"}}"#), "past the head goes back")
check(!W.missesHead(#"{"result":[]}"#), "an answer stays")
check(W.throttled(status: 429, body: "") && W.throttled(status: 200, body: #"{"error":{"message":"Too Many Requests"}}"#), "a 429 is waited out")
check(!W.throttled(status: 200, body: #"{"result":"0x1"}"#), "an answer is not throttled")
check(PrivacyNetwork.sepolia.fromBlock == 10_932_354, "Sepolia scans from the keystore's first block")
check(PrivacyNetwork.sepolia.hosts.contains("sepolia.gateway.tenderly.co"), "the logs node is the network's host")
let engine = NetworkReach.endpoint(forService: "Privacy Pools engine")
check(engine.map { W.allows(URL(string: logs + "/")!, declared: $0.hosts) } == true, "the logs node is declared for the engine")
check(engine?.refusesTor.contains("sepolia.gateway.tenderly.co") == true, "the logs node is listed as refusing Tor")

// Receive to a fresh address.
typealias F = FreshAddress
let root = (0..<32).map { UInt8($0) }
func hexs(_ b: [UInt8]?) -> String { b.map { $0.map { String(format: "%02x", $0) }.joined() } ?? "nil" }
// Node's HMAC-SHA256 over the same message; viem names the addresses
// 0xA9DF8B0f78AfBE9bddfC89984C49EBC6b7ce3073, 0xA95f85e7…5077, 0xF25a6861…84FC.
check(hexs(F.key(root: root, index: 0)) == "509aaeef20ef6d071e0970e8bc2e4a3f11292a99d990439c44958ceaff1f26c5", "address 0's key is Node's")
check(hexs(F.key(root: root, index: 1)) == "7c947401fc56e518b433bdf6f07dff2cee21e0e132f89706d31b1b3c1ab71971", "address 1's key is Node's")
check(hexs(F.key(root: root, index: 7)) == "d23263a05a3d4b6a6ff04393f339c335ce30bd47cfab6cd39dcaab040ecbfd57", "address 7's key is Node's")
check(F.key(root: Array(root.prefix(31)), index: 0) == nil, "a root that is not 32 bytes makes nothing")
check(!F.isScalar(F.curveOrder) && !F.isScalar([UInt8](repeating: 0, count: 32)) && !F.isScalar([1]), "n, zero and a short key are not keys")
check(F.isScalar(Array(F.curveOrder.dropLast()) + [0x40]) && F.isScalar([UInt8](repeating: 0, count: 31) + [1]), "n − 1 and 1 are keys")
func entry(_ i: UInt32, _ s: F.State = .waiting) -> F.Entry { .init(index: i, address: "0x\(i)", made: t0, state: s) }
check(F.nextIndex([]) == 0 && F.nextIndex([entry(0), entry(7), entry(1)]) == 8, "the next address is one past the highest, never reused")
let book = (0..<12).map { entry(UInt32($0)) } + [entry(12, .moving(amount: "5"))]
check(F.watched(book).map(\.index) == [11, 10, 9, 8, 7, 6, 5, 4], "the newest eight are watched, a move under way is not (\(F.watched(book).map(\.index)))")
let turns = (0..<3).map { F.watched(book, turn: $0) }
check(turns.allSatisfy { $0.count == F.watchCap } && Set(turns.flatMap { $0 }.map(\.index)) == Set(0..<12),
      "eight are asked each pass, and every older address in its turn (\(turns.map { $0.map(\.index) }))")
// The gas ceiling an address can pay, past what a UInt64 of wei holds (18.4 ETH).
check(F.feeThatFits(held: "20000000000000000000", carried: "19998000000000000000", gas: 1_250_000) == 1_600_000_000, "an address holding 20 ETH cannot pay its gas")
check(F.feeThatFits(held: "5", carried: "6", gas: 1) == nil && F.feeThatFits(held: "1000001", carried: "0", gas: 3) == 333_333, "the gas that fits is miscounted")
check(F.feeThatFits(held: "0", carried: "0", gas: 5) == 0 && F.feeThatFits(held: "100000000000000000000000", carried: "0", gas: 1) == .max, "nothing held pays nothing, and plenty pays anything")
// The plan: what arrived, less the most its gas can cost, less the vetting fee.
let p0 = F.plan(balance: "100000000000000", maxFee: "42", vettingBPS: 0, minimum: "1")
check(p0 == F.Plan(value: "99999947500000", msgValue: "99999947500000", reserve: "52500000"), "0.0001 ETH at 42 wei a gas (\(String(describing: p0)))")
let p1 = F.plan(balance: "100000000000000", maxFee: "42", vettingBPS: 100, minimum: "1")
check(p1 == F.Plan(value: "99009849009900", msgValue: "99999947499999", reserve: "52500000"), "a 1% vetting fee fits under what arrived (\(String(describing: p1)))")
check(F.plan(balance: "104999999", maxFee: "42", vettingBPS: 0, minimum: "1") == nil, "gas costing more than what moves moves nothing")
check(F.plan(balance: "105000000", maxFee: "42", vettingBPS: 0, minimum: "1")?.value == "52500000", "gas costing what moves moves it")
check(F.plan(balance: "100000000000000", maxFee: "42", vettingBPS: 0, minimum: "100000000000000") == nil, "below the pool's minimum moves nothing")
check(F.plan(balance: "100", maxFee: "42", vettingBPS: 0, minimum: "1") == nil, "less than the gas moves nothing")
check(F.plan(balance: "100000000000000", maxFee: "42", vettingBPS: 10_001, minimum: "1") == nil, "a fee past 100% is refused")
if let p0 {
    check(F.matches(to: "0xEB3e3961008952348445513e418ad6F43C23ca9a", value: "0x5af30d5929e0", plan: p0,
                    entrypoint: "0xeb3e3961008952348445513e418ad6f43c23ca9a"), "the prepared deposit is the planned one")
    check(!F.matches(to: "0xEB3e3961008952348445513e418ad6F43C23ca9a", value: "0x5af3107a4000", plan: p0,
                     entrypoint: "0xEB3e3961008952348445513e418ad6F43C23ca9a"), "a deposit carrying another value is refused")
    check(!F.matches(to: "0x09b94d3127019298757A6ceeB7911922085f7C01", value: "0x5af30d5929e0", plan: p0,
                     entrypoint: "0xEB3e3961008952348445513e418ad6F43C23ca9a"), "a deposit to anything but the Entrypoint is refused")
    check(F.decide(entry(0), balance: "100000000000000", plan: p0) == .move(p0), "paid enough, it moves")
}
check(F.decide(entry(0), balance: "104999999", plan: nil) == .tooLittle, "paid too little, it says so")
check(F.decide(entry(0, .moved(amount: "1", tx: "0x")), balance: "12000000", plan: nil) == .nothing, "a move's dust never says too little")
check(F.decide(entry(0), balance: "0", plan: nil) == .nothing, "nothing arrived")
// The pool's terms, read off the Entrypoint (Sepolia's answers, 2026-10-26).
check(F.assetsCall(token: "0xEeeeeEeeeEeEeeEeEeEeeEEEeeeeEeeeeeeeEEeE") == "0xf11b8188000000000000000000000000eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee", "assets(ETH)'s call")
check(F.assetsCall(token: "0xEeee") == nil, "no call for a short address")
let w = { (n: String) in String(repeating: "0", count: 64 - n.count) + n }
check(F.assetConfig("0x" + w("1") + w("1") + w("0") + String(repeating: "f", count: 64)) == F.AssetConfig(enabled: true, minimum: "1", vettingBPS: 0), "ETH on Sepolia: on, 1 wei, no fee")
check(F.assetConfig("0x" + w("1") + w("1") + w("64") + String(repeating: "f", count: 64))?.vettingBPS == 100, "USDC on Sepolia: 1%")
check(F.assetConfig("0x" + w("0") + w("1") + w("0") + w("0"))?.enabled == false, "an asset switched off")
check(F.assetConfig("0x" + w("1") + w("1")) == nil && F.assetConfig("nope") == nil, "a short answer is no terms")
check(TestnetTx.fees(gasPrice: 21, tip: 0) == (1, 43) && TestnetTx.fees(gasPrice: 21, tip: 5) == (5, 47), "the fee cap leaves the price room to double")

// One root, every derivation against Node's crypto.hkdfSync
// (salt "casberi private money root v1"; scratch vec.mjs in the PRD entry).
typealias R = PrivateRoot
check(hexs(R.derive(root, .poolSeed)) == "87ded0d942e85e131c31c1f6c7c5d4940c55f1c421194b782e0ae77a2a33cc0c", "the pool seed is Node's HKDF")
check(hexs(R.derive(root, .freshAddresses)) == "ebfe5265a0746feed62a0421eeaf78063178350a8505bc35c12fda60f8961a41", "the fresh root is Node's HKDF")
check(hexs(R.derive(root, .railgunWallet)) == "8621c9203bece32e40d4969aa84deb96b02c13551a881bf28f4c8ec935d7d995", "Railgun's wallet entropy is Node's HKDF")
check(hexs(R.derive(root, .railgunDatabase)) == "fd34f97e813d0ffcfedd34a724295eb0def4eb1ee4e636a116f4f34994d6022f", "Railgun's database key is Node's HKDF")
check(hexs(R.ownerKey(root)) == "b7bcb8cdd801a5cf9a96288b02f1a97e23092fe06a0a1de4db0d513d4a41c437", "the owner's key is Node's HKDF, counter 0")
check(R.id(root) == "1690d3193e46c034", "the root's public id is Node's SHA-256")
let freshRoot = R.derive(root, .freshAddresses) ?? []
check(hexs(F.key(root: freshRoot, index: 0)) == "366ef074fb49a96e1924bf68ff0d069cf717d8317a84c7c2ca5480f3398ca327", "fresh address 0 under the root is Node's")
check(hexs(F.key(root: freshRoot, index: 1)) == "5801f562b6383af432e1b3ffef89f239f4bfe7411b9eeb1a1a479810684209d2", "fresh address 1 under the root is Node's")
check(Set(R.Purpose.allCases.compactMap { R.derive(root, $0).map(hexs) }).count == R.Purpose.allCases.count, "each use takes its own bytes")
check(R.derive(Array(root.prefix(31)), .poolSeed) == nil && R.id([1, 2]) == nil && R.ownerKey([]) == nil, "a root that is not 32 bytes derives nothing")
check(R.derive(root, .poolSeed) != root && R.id(root) != hexs(Array(root.prefix(8))), "nothing derived is the root")
// Each root counts its own addresses; an entry's id names its root.
let mixed = [entry(0), entry(1), F.Entry(index: 0, address: "0xa", made: t0, state: .waiting, root: "r1"),
             F.Entry(index: 4, address: "0xb", made: t0, state: .waiting, root: "r1")]
check(F.nextIndex(mixed) == 2 && F.nextIndex(mixed, root: "r1") == 5 && F.nextIndex(mixed, root: "r2") == 0, "each root counts its own addresses")
check(Set(mixed.map(\.id)).count == 4 && mixed[2].id == "r1:0" && mixed[0].id == "legacy:0", "an entry's id names its root")
// The walk back: twenty unused past the last used, then done.
func seen(_ i: UInt32, _ b: String = "0", _ n: Int = 0) -> R.Seen { .init(index: i, balance: b, nonce: n) }
check(R.nextBatch([]) == 0...19, "a new phone asks 0 to 19 first")
check(R.nextBatch((0...19).map { seen($0) }) == nil, "twenty unused: done")
let walk1 = (0...19).map { $0 == 3 ? seen(3, "0", 1) : seen($0) }
check(R.nextBatch(walk1) == 20...23, "a used address at 3 asks to 23 (\(String(describing: R.nextBatch(walk1))))")
check(R.nextBatch(walk1 + (20...23).map { seen($0) }) == nil, "and then is done")
check(R.nextBatch((0...19).map { $0 == 19 ? seen(19, "5") : seen($0) }) == 20...39, "a payment at 19 asks twenty more")
let book1 = R.restored((0...23).map { $0 == 3 ? seen(3, "37260729", 1) : $0 == 1 ? seen(1, "40000000000000") : seen($0) })
check(book1.map(\.index) == [0, 1, 2, 3, 4], "the book: every address to the last used, and one more (\(book1.map(\.index)))")
check(book1[1].state == .waiting, "paid and never moved: waiting, so the watch moves it")
check(book1[3].state == .moved(amount: "0", tx: ""), "moved before: its dust never says too little")
check(book1[4].state == .waiting && book1[0].state == .waiting, "the next never used is the one Receive shows")
check(R.restored((0...19).map { seen($0) }).map(\.index) == [0], "nothing used: address 0 alone")
// A refund's address (5), the one made after it for Receive (6): a new phone
// finds the refund wherever it had got to, and shows 6.
for (paid, state) in [(seen(5, "0", 2), F.State.moved(amount: "0", tx: "")), (seen(5, "9"), .waiting)] {
    let back = R.restored((0...25).map { $0 == 5 ? paid : seen($0) })
    check(back.map(\.index) == Array(0...6) && back[5].state == state && back[6].state == .waiting, "a refund's address is lost on a new phone, or is the one shown")
}
// A walk beside a book that already has addresses: every one stays, in its own
// state, and only the ones the book had not are added, before the newest.
let everyState: [F.State] = [.waiting, .moving(amount: "1"), .moved(amount: "2", tx: "0x2"), .tooLittle(amount: "3"), .failed(amount: "4"),
                             .needsGas(amount: "5"), .sent(amount: "6", tx: "0x6", step: .deposit, nonce: "1", at: t0)]
let kept = everyState.enumerated().map { i, s in
    F.Entry(index: UInt32(i), address: "0xkept\(i)", made: t0.addingTimeInterval(Double(i)), state: s, root: "r1", chainId: 1, symbol: i == 5 ? "USDC" : nil)
} + [F.Entry(index: 40, address: "0xunpaid", made: t0, state: .waiting, root: "r1", chainId: 1), F.Entry(index: 0, address: "0xother", made: t0, state: .failed(amount: "7"), root: "r2", chainId: 1)]
let found = R.restored((0...29).map { $0 <= 9 ? seen($0, "8", 1) : seen($0) })
let after = F.joined(kept, walk: found, root: "r1", chainId: 1, at: t0.addingTimeInterval(100)) { "0xwalk\($0)" }
check(Array(after.prefix(kept.count)) == kept, "a walk loses an address the book had, or changes its state")
check(after.dropFirst(kept.count).map(\.address) == ["0xwalk7", "0xwalk8", "0xwalk9", "0xwalk10"] && Set(after.map(\.id)).count == after.count, "a walk adds an address twice, or misses one (\(after.map(\.address)))")
check(after.max { ($0.made, $0.index) < ($1.made, $1.index) }?.index == 10 && after.last?.state == .waiting, "after a walk the newest address is not the unused one")
check(F.joined(after, walk: found, root: "r1", chainId: 1, at: t0.addingTimeInterval(200)) { "0xagain\($0)" } == after, "walking a book that is whole changes it")
check(seen(0, "1").used && seen(0, "0", 1).used && !seen(0).used, "used is paid or moved")
// The device-only account's money, moved in.
check(R.migrationAmount(spendable: "89999937500000", terms: P.measuredTerms) == "89909937541500", "the balance less the relayer's fee on all of it (\(String(describing: R.migrationAmount(spendable: "89999937500000", terms: P.measuredTerms))))")
check(R.migrationAmount(spendable: "42000", terms: P.measuredTerms) == nil, "a balance the fee would mostly eat stays")
check(R.migrationAmount(spendable: "0", terms: P.measuredTerms) == nil, "nothing, nothing")
// What needs you on Security.
check(R.backup(holdsPrivate: false, deviceOnlyHolds: true, iCloud: false) == .fine, "nothing private: no row")
check(R.backup(holdsPrivate: true, deviceOnlyHolds: true, iCloud: true) == .deviceOnly, "money on the device-only account: Back up")
check(R.backup(holdsPrivate: true, deviceOnlyHolds: false, iCloud: false) == .noICloud, "no iCloud account: on this phone only")
check(R.backup(holdsPrivate: true, deviceOnlyHolds: false, iCloud: true) == .fine, "under the root, on iCloud: no row")
// One send spends from one account.
var r1n = note("r", "5000000000000000", .approved); r1n.root = "r1"
let byAccount = P.spendableByAccount(notes + [r1n], chainId: 11155111)
check(byAccount.count == 2 && byAccount.first { $0.root == nil }?.amount == "4000000000000000"
      && byAccount.first { $0.root == "r1" }?.amount == "5000000000000000", "approved money by account (\(byAccount))")

// Ethereum earns: the rate, the worth, the line, Take it back's calls.
typealias Y = PrivateYield
let measured = Y.apy(liquidityRateRay: "12967460578352220962271503", feeBps: 2000)   // ppETH, read 2026-10-26
check(measured.map { abs($0 - 0.010442) < 0.00001 } == true, "Aave's 1.3052% less the share's 20% is 1.0442% (\(String(describing: measured)))")
check(Y.apy(liquidityRateRay: "36825976994563936832332265", feeBps: 2000).map { abs($0 - 0.030010) < 0.00001 } == true, "ppUSDC: 3.0010%")
check(Y.apy(liquidityRateRay: "12967460578352220962271503", feeBps: 0).map { abs($0 - 0.013052) < 0.00001 } == true, "no fee: Aave's own")
check(Y.apy(liquidityRateRay: "x", feeBps: 2000) == nil && Y.apy(liquidityRateRay: "1", feeBps: 10_001) == nil
      && Y.apy(liquidityRateRay: "2000000000000000000000000000", feeBps: 0) == nil, "an unreadable rate, a fee past 100% or a rate past 100% is no rate")
check(Y.line(apy: measured) == "1.0% on Aave", "the line: \(String(describing: Y.line(apy: measured)))")
check(Y.line(apy: nil) == nil && Y.line(apy: 0) == nil, "no rate, no line")
check(Y.liquidityRate(reserveData: "0x" + String(repeating: "0", count: 64) + String(repeating: "0", count: 63) + "1"
      + String(repeating: "0", count: 63) + "7") == "7", "the reserve's third word is the supply rate")
check(Y.reserveDataCall(underlying: "0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2") == "0x35ea6a75000000000000000000000000c02aaa39b223fe8d0a0e5c4f27ead9083c756cc2", "getReserveData(WETH)")
// Worth: mainnet-sim's own deposit, at the rate read that day.
check(Y.underlying(shares: "9987480271160279", exchangeRate: "1001252552889022892", shareDecimals: 18) == "9999990118427979",
      "0.009987 ppETH is 0.00999999 ETH (\(String(describing: Y.underlying(shares: "9987480271160279", exchangeRate: "1001252552889022892", shareDecimals: 18))))")
check(Y.underlying(shares: "19907525330476718936", exchangeRate: "1004644", shareDecimals: 18) == "19999975", "19.9 ppUSDC is 19.999975 USDC")
let ppETH = PrivacyNetwork.ethereum.yield[0], ppUSDC = PrivacyNetwork.ethereum.yield[1]
var yn = note("y", "9987480271160279", .approved); yn = P.Note(commitment: "y", label: "0x1", labelHash: "1", symbol: "ETH", amount: "9987480271160279",
    decimals: 18, chainId: 1, tx: "0x", at: t0, status: .approved, share: ppETH.share)
let un = P.Note(commitment: "u", label: "0x2", labelHash: "2", symbol: "USDC", amount: "19907525330476718936", decimals: 18, chainId: 1,
    tx: "0x", at: t0, status: .approved, share: ppUSDC.share)
let rates = [ppETH.share.lowercased(): "1001252552889022892", ppUSDC.share.lowercased(): "1004644"]
check(P.worth(yn, rates: rates) == ("9999990118427979", 18), "a ppETH note is worth its ETH at the rate")
check(P.worth(un, rates: rates) == ("19999975", 6), "a ppUSDC note is worth its USDC, at USDC's decimals")
check(P.worth(un, rates: [:]) == ("19907525", 6), "before the rate: the shares as USDC, never more than it is worth")
check(P.worth(yn, rates: [:]) == ("9987480271160279", 18), "before the rate: the ETH shares themselves")
let yrows = P.rows([yn, un], rates: rates)
check(yrows.map(\.symbol) == ["ETH", "USDC"] && yrows[1].amount == "19999975" && yrows[1].decimals == 6, "rows draw what the shares are worth")
check(P.spendable([yn], chainId: 1, rates: rates) == "9999990118427979", "spendable is the token, yield included")
check(abs(P.worthUSD([un], prices: ["usdc": 1], rates: rates) - 19.999975) < 0.000001, "the total counts the worth")
// Take it back on a yield pool: approve the zap, redeem to the token, unwrap ETH.
let tb = Y.takeBackCalls(pool: ppETH, shares: "9987480271160279", owner: "0x746dA2D4849B90571be2974454b3b712a5eb9d3F", worth: "9999990118427979")
check(tb?.count == 4 && tb?[0].to == ppETH.share && tb?[0].data.hasPrefix("0x095ea7b3") == true && tb?[0].data.contains(ppETH.zap.dropFirst(2).lowercased()) == true,
      "first the share approves the zap")
check(tb?[1].to == ppETH.zap && tb?[1].data.hasPrefix("0x7aa6a9fd") == true && tb?[1].data.hasSuffix("746da2d4849b90571be2974454b3b712a5eb9d3f") == true,
      "then the zap redeems to the account")
// The review of 2026-10-26, finding 1: WETH's own `withdraw` pays a cold Safe
// proxy 2,300 gas and the check refuses it, so the WETH goes through the
// pinned SwapRouter02: `transfer(router, worth)`, `unwrapWETH9(worth, owner)`.
check(Y.unwrapRouter.lowercased() == "0x68b3465833fb72a70ecdf485e0e4c7bd8665fc45", "the unwrap router is not Ethereum's SwapRouter02")
check(tb?[2].to == ppETH.underlying && tb?[2].data == "0xa9059cbb" + String(repeating: "0", count: 24) + "68b3465833fb72a70ecdf485e0e4c7bd8665fc45" + Y.uint("9999990118427979")!,
      "then the WETH goes to the router, exactly what the shares were worth")
check(tb?[3].to == Y.unwrapRouter && tb?[3].data == "0x49404b7c" + Y.uint("9999990118427979")! + String(repeating: "0", count: 24) + "746da2d4849b90571be2974454b3b712a5eb9d3f",
      "then the router unwraps it to the account with a full-gas call")
check(tb?.contains { $0.data.hasPrefix("0x2e1a7d4d") } == false, "Take it back calls WETH's own withdraw, which a cold Safe proxy cannot take")
check(Y.takeBackCalls(pool: ppETH, shares: "1", owner: "0x746dA2D4849B90571be2974454b3b712a5eb9d3F", worth: "0") == nil, "a worthless unwrap is written")
check(Y.takeBackCalls(pool: ppUSDC, shares: "1", owner: "0x746dA2D4849B90571be2974454b3b712a5eb9d3F", worth: "1")?.count == 2, "USDC needs no unwrap")
check(Y.uint("255") == String(repeating: "0", count: 62) + "ff" && Y.uint("-1") == nil && Y.uint("") == nil, "one word")
// What Move offers on Ethereum: from the pool's smallest deposit up.
check(P.choices(balance: "100000000000000000", reserve: "1000000000000000", ladder: P.mainnetLadder, minimum: "4000000000000000")
      == ["0.005", "0.01", "0.025", "0.05"], "Ethereum's amounts start at the pool's smallest deposit")

// ── fresh addresses ──────────────────────────────────────────────────────────────
// A fresh address's own transaction on Ethereum, against viem 2.45.3: the
// ppETH router's deposit (unsigned, its hash, signed with parity 1) and a
// USDC approval of ppUSDC's router.
let eth = PrivacyNetwork.ethereum, ppRouter = ppETH.router
let depData = "0x31c09bb4" + String(repeating: "ab", count: 66)
let ftx = FreshTx.Tx(network: eth, nonce: "0x3", maxPriorityFeePerGas: "0x143", maxFeePerGas: "0x4983e9a", gas: "0x1312d0",
                     to: ppRouter, value: "0xef8f7d83b18d4", data: depData)
check(ftx.map { TestnetTx.hex($0.unsigned) } == "0x02f87401038201438404983e9a831312d09477613d670bb9fd48a9898d0eac8ebf21b566f960870ef8f7d83b18d4b846" + String(depData.dropFirst(2)) + "c0",
      "a fresh deposit's payload on Ethereum is viem's")
check(ftx.map { TestnetTx.hex($0.signingHash) } == "0x4e32c41c3db6491bee9ada43eee180cb6b0d7e2d2915f10db685a7ad51f65c83", "its signing hash is viem's")
check(ftx?.signed(yParity: 1, r: r1, s: s1).map(TestnetTx.hex) == "0x02f8b601038201438404983e9a831312d09477613d670bb9fd48a9898d0eac8ebf21b566f960870ef8f7d83b18d4b846" + String(depData.dropFirst(2)) + "c0019f" + String(repeating: "11", count: 31) + "a0" + String(repeating: "22", count: 32),
      "signed, it is viem's")
let usdcApprove = FreshTx.approval(pool: ppUSDC, amount: "25000000")
check(usdcApprove?.to == ppUSDC.underlying && usdcApprove.flatMap { FreshTx.Tx(network: eth, nonce: "0x0", maxPriorityFeePerGas: "0x1", maxFeePerGas: "0x4983e9a", gas: "0x13880", to: $0.to, value: "0x0", data: $0.data) }.map { TestnetTx.hex($0.unsigned) }
      == "0x02f8690180018404983e9a8301388094a0b86991c6218b36c1d19d4a2e9eb0ce3606eb4880b844095ea7b3000000000000000000000000e76e793d776c1e207ad7a7fa7c57d27420d8511000000000000000000000000000000000000000000000000000000000017d7840c0",
      "a fresh address's USDC approval of ppUSDC's router is viem's")
// Nothing else can be made: no payment, no other call, no other chain.
func made(_ to: String, _ data: String, _ value: String, _ net: PrivacyNetwork = eth) -> Bool {
    FreshTx.Tx(network: net, nonce: "0x0", maxPriorityFeePerGas: "0x1", maxFeePerGas: "0x2", gas: "0x5208", to: to, value: value, data: data) != nil
}
check(!made("0x4a1a2b3c4d5e6f708192a3b4c5d6e7f809102030", "0x", "0x1"), "a fresh key pays someone")
check(!made(ppRouter, depData, "0x1", PrivacyNetwork.sepolia), "a fresh key signs on a test network through FreshTx")
var testnetWithPools = PrivacyNetwork.sepolia
testnetWithPools.yield = eth.yield
check(!made(ppRouter, depData, "0x1", testnetWithPools), "a test network's chain id is signed for by FreshTx")
check(!made(ppRouter, "0x12345678" + String(repeating: "ab", count: 66), "0x1"), "a fresh key calls the router's other functions")
check(!made(ppRouter, depData, "0x0"), "a native deposit carries no ETH")
// An unlinked claim out of Aztec (item 51): a Shield portal's withdraw,
// carrying no ETH, and nothing else on the portal.
let portalUSDC = FreshTx.shieldPortals[0], claimData = "0xaab5a3f1" + String(repeating: "ab", count: 224)
check(made(portalUSDC, claimData, "0x0"), "a one-time address cannot claim a payment out of Aztec")
check(!made(portalUSDC, claimData, "0x1"), "a claim out of Aztec carries ETH")
check(!made(portalUSDC, "0x12345678" + String(repeating: "ab", count: 66), "0x0"), "a fresh key calls a Shield portal's other functions")
check(!made(portalUSDC, claimData, "0x0", PrivacyNetwork.sepolia), "a claim out of Aztec is signed off Ethereum")
check(!made(ppUSDC.router, "0xc63148e8" + String(repeating: "ab", count: 66), "0x1") && made(ppUSDC.router, "0xc63148e8" + String(repeating: "ab", count: 66), "0x0"),
      "a token deposit carries ETH, or the token router's deposit is refused")
let otherSpender = "0x095ea7b3" + String(repeating: "0", count: 24) + "4a1a2b3c4d5e6f708192a3b4c5d6e7f809102030" + String(repeating: "0", count: 63) + "1"
check(!made(ppUSDC.underlying, otherSpender, "0x0"), "a fresh key approves anyone but its token's router")
// home to Ethereum — on Base or Robinhood, only Across's deposit of the address's ETH to itself.
let homeMe = "0x1111111111111111111111111111111111111111"
let homeBase = FreshTx.homeOrigins.first { $0.chainId == 8453 }!
let zeroRelayer = "0x" + String(repeating: "0", count: 40)
let homeData = FreshTx.homeDeposit(homeBase, address: homeMe, input: "5000000000000000", output: "4968484188956779",
                                   relayer: zeroRelayer, quoteTimestamp: 1_763_400_000, fillDeadline: 1_763_407_200, exclusivity: 0)!
func home(_ to: String, _ data: String, _ value: String, chain: Int = 8453, from: String = homeMe) -> Bool {
    FreshTx.Tx(home: chain, from: from, nonce: "0x0", maxPriorityFeePerGas: "0x1", maxFeePerGas: "0x2", gas: "0x30d40",
               to: to, value: value, data: data) != nil
}
check(FreshTx.homeSelector == "0xad5425c6", "the home deposit's selector is not Across's deposit(bytes32,…)")
// The Shield key: approve a Shield token to its own portal,
// deposit into a portal, or send home to your account; nothing else.
let shieldYou = "0x00000000000000000000000000000000000000aa"
func shieldTx(_ to: String, _ data: String, _ value: String = "0x0") -> Bool {
    FreshTx.Tx(shield: shieldYou, nonce: "0x0", maxPriorityFeePerGas: "0x1", maxFeePerGas: "0x2", gas: "0x30d40",
               to: to, value: value, data: data) != nil
}
let sUSDC = "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48", sPortal = "0x6c34d66633ffc36be2dfddc7b0c652fbb305e74c"
let sWETHPortal = "0x477a911f76c44a5d3e5e692c59945263f61426c4"
func shieldWord(_ a: String) -> String { String(repeating: "0", count: 24) + a.dropFirst(2) }
let tenUSDC = String(repeating: "0", count: 58) + "989680"
check(shieldTx(sUSDC, "0x095ea7b3" + shieldWord(sPortal) + tenUSDC), "the Shield key cannot approve USDC to its portal")
check(!shieldTx(sUSDC, "0x095ea7b3" + shieldWord(sWETHPortal) + tenUSDC), "the Shield key approves USDC to another token's portal")
check(!shieldTx(sUSDC, "0x095ea7b3" + shieldWord("0x00000000000000000000000000000000000000bb") + tenUSDC), "the Shield key approves a stranger")
check(shieldTx(sPortal, "0x62470a10" + String(repeating: "0", count: 64)), "the Shield key cannot deposit into Shield's portal")
check(!shieldTx(sPortal, "0x6641be24" + String(repeating: "0", count: 64)), "the Shield key calls a portal for something but a deposit")
check(shieldTx(sUSDC, "0xa9059cbb" + shieldWord(shieldYou) + tenUSDC), "the Shield key cannot send USDC home to your account")
check(!shieldTx(sUSDC, "0xa9059cbb" + shieldWord("0x00000000000000000000000000000000000000bb") + tenUSDC), "the Shield key pays someone else")
check(shieldTx(shieldYou, "0x", "0x2386f26fc10000"), "the Shield key cannot send ETH home")
check(!shieldTx("0x00000000000000000000000000000000000000bb", "0x", "0x2386f26fc10000"), "the Shield key sends ETH to someone else")
check(!shieldTx(sPortal, "0x62470a10" + String(repeating: "0", count: 64), "0x1"), "the Shield key carries ETH into a token's portal")
check(home(homeBase.spoke, homeData, "0x11c37937e08000"), "a fresh address cannot send its Base ETH home")
check(!home(homeBase.spoke, homeData, "0x11c37937e08001"), "a home deposit carries more ETH than it deposits")
check(!home(homeBase.spoke, homeData, "0x11c37937e08000", chain: 1), "a home deposit is signed on Ethereum")
check(!home(homeBase.spoke, homeData, "0x11c37937e08000", chain: 4663), "Base's SpokePool is called on Robinhood")
check(!home(homeBase.spoke, homeData, "0x11c37937e08000", from: "0x2222222222222222222222222222222222222222"),
      "a fresh address deposits for another address")
let otherRecipient = String(homeData.prefix(10 + 64)) + String(repeating: "0", count: 24) + "4a1a2b3c4d5e6f708192a3b4c5d6e7f809102030" + String(homeData.dropFirst(10 + 128))
check(!home(homeBase.spoke, otherRecipient, "0x11c37937e08000"), "a home deposit pays someone else on Ethereum")
let withMessage = String(homeData.dropLast(64)) + String(repeating: "0", count: 63) + "4" + "deadbeef" + String(repeating: "0", count: 56)
check(!home(homeBase.spoke, withMessage, "0x11c37937e08000"), "a home deposit carries a message")
check(!home("0x4a1a2b3c4d5e6f708192a3b4c5d6e7f809102030", homeData, "0x11c37937e08000"), "a home deposit goes to a contract other than the SpokePool")
check(FreshTx.homeDeposit(homeBase, address: homeMe, input: "5000000000000000", output: "4968484188956779",
                          relayer: "0x4a1a2b3c4d5e6f708192a3b4c5d6e7f809102030", quoteTimestamp: 1, fillDeadline: 2, exclusivity: 0) == nil,
      "an exclusive relayer is named with no exclusivity")
check(FreshTx.homeInput(balance: "5000000000000000", maxFee: "10000000") == "4998000000000000", "a home deposit keeps another amount for its gas")
check(FreshTx.homeInput(balance: "1000", maxFee: "10000000") == nil, "a home deposit leaves with nothing")
check(FreshTx.homeWorthIt(input: "5000000000000000", output: "4968484188956779", floor: "3000000000000000"), "a home deposit worth sending is not sent")
check(!FreshTx.homeWorthIt(input: "5000000000000000", output: "4968484188956779", floor: "4970000000000000"), "a home deposit leaves that Ethereum would not move")
check(!FreshTx.homeWorthIt(input: "5000000000000000", output: "4700000000000000", floor: "1"), "Across keeps more than 5% of a home deposit")
// away from Ethereum — a fresh sender's Across deposit to the handler, Swap's own unwrap message, any recipient.
let awayPayee = "0x2222222222222222222222222222222222222222"
let awayData = FreshTx.awayDeposit(to: 8453, sender: homeMe, payee: awayPayee, input: "5000000000000000", output: "4968484188956779",
                                   relayer: zeroRelayer, quoteTimestamp: 1_763_400_000, fillDeadline: 1_763_407_200, exclusivity: 0)!
func away(_ to: String, _ data: String, _ value: String, from: String = homeMe) -> Bool {
    FreshTx.Tx(away: from, nonce: "0x0", maxPriorityFeePerGas: "0x1", maxFeePerGas: "0x2", gas: "0x30d40",
               to: to, value: value, data: data) != nil
}
check(away(FreshTx.awaySpoke, awayData, "0x11c37937e08000"), "a fresh sender cannot send ETH to Base")
check(!away(FreshTx.awaySpoke, awayData, "0x11c37937e08001"), "an away deposit carries more ETH than it deposits")
check(!away(FreshTx.awaySpoke, awayData, "0x11c37937e08000", from: awayPayee), "an away deposit is signed by an address it does not name")
check(!away(homeBase.spoke, awayData, "0x11c37937e08000"), "an away deposit is sent to Base's SpokePool on Ethereum")
let awayTampered = String(awayData.dropLast(64)) + String(repeating: "0", count: 24) + "4a1a2b3c4d5e6f708192a3b4c5d6e7f809102030"
check(!away(FreshTx.awaySpoke, awayTampered, "0x11c37937e08000"), "an away deposit's message pays someone other than its fallback")
check(!home(homeBase.spoke, awayData, "0x11c37937e08000"), "an away deposit passes as a home deposit")
check(!made(FreshTx.awaySpoke, awayData, "0x11c37937e08000"), "an away deposit passes as a router's deposit")
// dollars — the SpokePool's approval, a home deposit into the pool, a fresh sender's dollar to Base or Robinhood.
func dollar(_ chain: Int, _ to: String, _ data: String, _ value: String = "0x0", from: String = homeMe) -> Bool {
    FreshTx.Tx(dollar: chain, from: from, nonce: "0x0", maxPriorityFeePerGas: "0x1", maxFeePerGas: "0x2", gas: "0x30d40",
               to: to, value: value, data: data) != nil
}
let baseApprove = "0x" + FreshTx.approveData(spender: homeBase.spoke, amount: "20000000")!
check(dollar(8453, homeBase.dollar, baseApprove), "a fresh address cannot approve Base's SpokePool for its USDC")
check(!dollar(8453, homeBase.dollar, "0x" + FreshTx.approveData(spender: "0x4a1a2b3c4d5e6f708192a3b4c5d6e7f809102030", amount: "20000000")!),
      "a fresh address approves anyone but the SpokePool for its dollar")
check(!dollar(4663, homeBase.dollar, baseApprove), "Base's USDC is approved on Robinhood")
check(!dollar(8453, homeBase.dollar, baseApprove, "0x1"), "a dollar's approval carries ETH")
let routerCall = "0xc63148e8" + String(repeating: "ab", count: 300)
let dollarHome = FreshTx.homeDollarDeposit(homeBase, address: homeMe, input: "20000000", output: "19900000", routerDeposit: routerCall,
                                           relayer: zeroRelayer, quoteTimestamp: 1_763_400_000, fillDeadline: 1_763_407_200, exclusivity: 0)!
check(dollar(8453, homeBase.spoke, dollarHome), "a fresh address cannot send its Base USDC home into the pool")
check(!dollar(8453, homeBase.spoke, dollarHome, "0x1"), "a dollar's home deposit carries ETH")
check(!dollar(8453, homeBase.spoke, dollarHome, from: "0x2222222222222222222222222222222222222222"), "a dollar goes home for another address")
check(!dollar(1, homeBase.spoke, dollarHome), "a dollar's home deposit is signed on Ethereum")
let otherRouter = FreshTx.instructions([(FreshTx.homeUSDC, FreshTx.approveData(spender: "0x4a1a2b3c4d5e6f708192a3b4c5d6e7f809102030", amount: "19900000")!),
                                        ("0x4a1a2b3c4d5e6f708192a3b4c5d6e7f809102030", routerCall),
                                        (FreshTx.awayHandler, "")], fallback: zeroRelayer)!
let swappedMessage = String(dollarHome.prefix(10 + 12 * 64)) + PrivateYield.uint(String(otherRouter.count / 2))! + otherRouter
check(!dollar(8453, homeBase.spoke, swappedMessage), "a dollar's message runs a router other than ppUSDC's")
let notDeposit = FreshTx.homeDollarDeposit(homeBase, address: homeMe, input: "20000000", output: "19900000",
                                           routerDeposit: "0x12345678" + String(repeating: "ab", count: 300), relayer: zeroRelayer,
                                           quoteTimestamp: 1, fillDeadline: 2, exclusivity: 0)
check(notDeposit == nil, "a dollar's message calls the router's other functions")
let usdcAway = FreshTx.awayDollarDeposit(to: 4663, sender: homeMe, payee: awayPayee, input: "20000000", output: "19979136",
                                         relayer: zeroRelayer, quoteTimestamp: 1_763_400_000, fillDeadline: 1_763_407_200, exclusivity: 0)!
check(dollar(1, FreshTx.awaySpoke, usdcAway), "a fresh sender cannot send USDC to Robinhood")
check(dollar(1, FreshTx.homeUSDC, "0x" + FreshTx.approveData(spender: FreshTx.awaySpoke, amount: "20000000")!),
      "a fresh sender cannot approve Ethereum's SpokePool for its USDC")
check(!dollar(1, FreshTx.awaySpoke, usdcAway, from: awayPayee), "a dollar send is signed by an address it does not name")
check(!dollar(8453, FreshTx.awaySpoke, usdcAway), "a dollar send leaves from Base")
let usdcAwayMessage = String(usdcAway.dropLast(64)) + PrivateYield.uint("32")! + String(repeating: "ab", count: 32)
check(!dollar(1, FreshTx.awaySpoke, usdcAwayMessage), "a dollar send carries a message")
check(!home(homeBase.spoke, dollarHome, "0x0") && !away(FreshTx.awaySpoke, usdcAway, "0x0"), "a dollar's deposit passes as ETH's")
// refunds — WETH home with no value once approved; a sender pays only your own receive address, only WETH or USDC.
check(home(homeBase.spoke, homeData, "0x0"), "WETH a refund left on Base cannot go home")
check(dollar(8453, homeBase.weth, "0x" + FreshTx.approveData(spender: homeBase.spoke, amount: "5000000000000000")!),
      "WETH a refund left on Base cannot be approved to the SpokePool")
check(!dollar(8453, homeBase.weth, "0x" + FreshTx.approveData(spender: "0x4a1a2b3c4d5e6f708192a3b4c5d6e7f809102030", amount: "1")!),
      "a refund's WETH is approved to anyone but the SpokePool")
let mine = "0x3333333333333333333333333333333333333333"
func refund(_ token: String, _ data: String, to recipient: String = mine) -> Bool {
    FreshTx.Tx(refund: recipient, nonce: "0x0", maxPriorityFeePerGas: "0x1", maxFeePerGas: "0x2", gas: "0x13880", to: token, data: data) != nil
}
check(refund(FreshTx.homeUSDC, FreshTx.transferData(to: mine, amount: "20000000")!), "a sender cannot send a refunded USDC on to your receive address")
check(refund(FreshTx.homeWETH, FreshTx.transferData(to: mine, amount: "5000000000000000")!), "a sender cannot send a refunded WETH on")
check(!refund(FreshTx.homeUSDC, FreshTx.transferData(to: awayPayee, amount: "20000000")!), "a sender pays a refund to someone other than your receive address")
check(!refund("0x6b175474e89094c44da98b954eedeac495271d0f", FreshTx.transferData(to: mine, amount: "1")!), "a sender sends on a token other than WETH or USDC")
check(!refund(FreshTx.homeUSDC, "0x" + FreshTx.approveData(spender: mine, amount: "1")!), "a sender approves where it should transfer")
// Railgun, Ethereum only — a listed token's approval of the proxy, the proxy's shield, no ETH.
let dai = FreshTx.railgunToken(symbol: "DAI")!
let railApprove = FreshTx.railgunApproval(dai, amount: "400000000000000000000")!
check(made(railApprove.to, railApprove.data, "0x0"), "a fresh address approves Railgun's proxy for a listed token")
check(!made(railApprove.to, railApprove.data, "0x1"), "a Railgun approval carries ETH")
check(!made(dai.contract, otherSpender, "0x0"), "a fresh key approves anyone but Railgun's proxy for a Railgun token")
check(!made("0x4a1a2b3c4d5e6f708192a3b4c5d6e7f809102030", railApprove.data, "0x0"), "a fresh key approves Railgun's proxy for an unlisted token")
let shieldData = FreshTx.railgunShield + String(repeating: "ab", count: 96)
check(made(FreshTx.railgunProxy, shieldData, "0x0"), "a fresh address shields into Railgun")
check(!made(FreshTx.railgunProxy, shieldData, "0x1"), "a shield carries ETH")
check(made(FreshTx.railgunProxy, FreshTx.railgunTransact + String(repeating: "ab", count: 96), "0x0"), "a fresh sender submits Railgun's proved send")
check(!made(FreshTx.railgunProxy, FreshTx.railgunTransact + String(repeating: "ab", count: 96), "0x1"), "a fresh sender's send carries ETH")
check(!made(FreshTx.railgunProxy, "0x12345678" + String(repeating: "ab", count: 96), "0x0"), "a fresh key calls Railgun's other functions")
check(FreshAddress.senderBase > 1_000_000, "a fresh sender's index is far from every receive address")
check(!made(FreshTx.railgunProxy, shieldData, "0x0", testnetWithPools), "a fresh key shields into Railgun off Ethereum")
check(!FreshTx.railgunTokens.contains { $0.symbol == "USDC" || $0.symbol == "ETH" }, "ETH or USDC is watched for Railgun, not Privacy Pools")
check(FreshTx.railgunTokens.map(\.symbol) == ["DAI", "USDT", "WBTC", "WETH"], "a fresh address is watched for other tokens than the dollars and wrapped coins people are paid in")
check(FreshTx.railgunRetired.map(\.symbol) == ["LINK", "UNI", "AAVE"] && FreshTx.railgunToken(symbol: "LINK")?.decimals == 18, "a token once watched no longer reads as Railgun's at an address that holds it")
let linkApprove = FreshTx.railgunApproval(FreshTx.railgunToken(symbol: "LINK")!, amount: "1000000000000000000")!
check(made(linkApprove.to, linkApprove.data, "0x0"), "an address already seen holding LINK can no longer move it into Railgun")
check(FreshTx.railgunSwapBuys.map(\.symbol) == ["DAI", "USDT", "WBTC", "WETH", "LINK", "UNI", "AAVE"], "what a private swap buys changed with what a fresh address is watched for")
check(usdcApprove.map { !made($0.to, $0.data, "0x1") } == true, "an approval carries ETH")
check(!made(ppUSDC.underlying, "0xa9059cbb" + String(repeating: "0", count: 128), "0x0"), "a fresh key transfers USDC away")
check(!made(ppETH.share, depData, "0x1"), "a fresh key calls the share")
// "Too little to move", computed from the pool and today's fees (the mainnet
// simulation's numbers: 0.004 ppETH at 1.001254 and 0.048 gwei, cap 0.096).
let floorETH = F.minimumBudget(minimumShares: "4000000000000000", exchangeRate: "1001254019271464000", shareDecimals: 18)
check(floorETH == "4005020082101944", "ppETH's smallest budget: the minimum at the rate, the router's headroom (\(String(describing: floorETH)))")
check(F.minimumBudget(minimumShares: "10000000000000000000", exchangeRate: "1004644", shareDecimals: 18) == "10046461", "ppUSDC's: about $10.05")
check(F.tooLittleBelow(minimumBudget: "4005020082101944", maxFee: "95972657") == "4124985903351944", "too little below 0.004125 ETH that day")
check(F.yieldPlan(balance: "4124985903351943", maxFee: "95972657", minimumBudget: "4005020082101944") == nil, "a wei under the threshold moves")
check(F.yieldPlan(balance: "4331231026453544", maxFee: "95972657", minimumBudget: "4005020082101944")
      == F.YieldPlan(budget: "4211265205203544", reserve: "119965821250000"), "the budget is what arrived less the gas at the cap (the simulation's)")
check(F.yieldPlan(balance: "200000000000000", maxFee: "95972657", minimumBudget: "1") == nil, "gas costing more than what moves moves it")
check(F.matchesYield(to: ppRouter, value: "0xef61f969c7258", approvals: 0, budget: "4211265205203544", pool: ppETH), "the planned deposit matches")
check(!F.matchesYield(to: ppRouter, value: "0xef61f969c7258", approvals: 0, budget: "4211265205203543", pool: ppETH), "a deposit carrying more than the budget matches")
check(!F.matchesYield(to: ppUSDC.router, value: "0x1", approvals: 0, budget: "10", pool: ppETH), "a deposit to another router matches")
check(!F.matchesYield(to: ppRouter, value: "0x1", approvals: 1, budget: "10", pool: ppETH), "an ETH deposit with an approval matches")
check(!F.matchesYield(to: ppUSDC.router, value: "0x1", approvals: 1, budget: "10", pool: ppUSDC), "a USDC deposit carrying ETH matches")
let gasNeed = F.tokenGas(ethHeld: "0", maxFee: "95972657")
check(gasNeed?.need == "127643633810000" && gasNeed?.shortfall == "127643633810000", "a USDC move's gas: the approval and the deposit at the cap")
check(F.tokenGas(ethHeld: "200000000000000", maxFee: "95972657")?.shortfall == "0", "ETH already there pays it")
check(F.tokenGas(ethHeld: "27643633810000", maxFee: "95972657")?.shortfall == "100000000000000", "private ETH pays only the shortfall")
// USDC's amounts start at the pool's minimum.
// What moving in takes (the "Fund" sentence's line): the step choices() first offers, plus the reserve.
check(P.leastMoveIn(ladder: P.mainnetLadder, decimals: 18, minimum: "4000000000000000", reserve: "4400000000000000")! == (step: "0.005", total: "9400000000000000"),
      "the least ETH move in is the first step over the pool's minimum, plus the gas kept")
check(P.leastMoveIn(ladder: P.usdcLadder, decimals: 6, minimum: "10046461")?.step == "20", "the round ladder alone skips $10 under a $10.05 minimum")
// The ladder starts at the pool's minimum, to the cent.
let fromMin = P.ladder(P.usdcLadder, from: "10046461", decimals: 6, places: 2)
check(fromMin.first == "10.05" && fromMin.dropFirst().first == "20", "USDC starts at the minimum rounded up to the cent, then the round steps")
check(P.choices(balance: "10050000", reserve: "0", decimals: 6, ladder: fromMin, minimum: "10046461") == ["10.05"], "$10.05 held moves $10.05")
check(P.choices(balance: "10049999", reserve: "0", decimals: 6, ladder: fromMin, minimum: "10046461").isEmpty, "a unit under the rounded minimum offers nothing")
check(P.leastMoveIn(ladder: fromMin, decimals: 6, minimum: "10046461")?.step == "10.05", "the Fund line names $10.05")
check(P.ladder(P.usdcLadder, from: "10000000", decimals: 6, places: 2) == ["10"] + P.usdcLadder.dropFirst(), "a minimum that is a step is not repeated")
check(P.ladder(P.usdcLadder, from: "0", decimals: 6, places: 2) == P.usdcLadder, "no minimum read: the ladder as it is")
check(P.ladder(P.usdcLadder, from: "10000001", decimals: 6, places: 2).first == "10.01", "a minimum a unit over a cent rounds up, never down")
check(P.leastMoveIn(ladder: P.usdcLadder, decimals: 6, minimum: "9000000000") == nil, "no step covers the minimum: nothing claimed")
check(P.choices(balance: "9400000000000000", reserve: "4400000000000000", ladder: P.mainnetLadder, minimum: "4000000000000000") == ["0.005"],
      "holding exactly the least offers its step")
check(P.choices(balance: "9399999999999999", reserve: "4400000000000000", ladder: P.mainnetLadder, minimum: "4000000000000000").isEmpty,
      "a wei under the least offers nothing")
check(P.numberUp("4400000000000001", decimals: 18) == "0.0045", "a fee is rounded up, never under")
check(P.numberUp("4400000000000000", decimals: 18) == "0.0044", "an exact figure stays")
check(P.choices(balance: "25000000", reserve: "0", decimals: 6, ladder: P.usdcLadder, minimum: "10046461") == ["20"],
      "10 USDC is under ppUSDC's minimum; 20 of 25 is offered")
// Balance to balance: the keystore's viewing key.
check(P.viewingKeyCall(owner: "0x38db9f602274AFB7c9c87E2942C43c0781A3BC82") == "0x03bb850a00000000000000000000000038db9f602274afb7c9c87e2942c43c0781a3bc82",
      "viewingKeys(owner)'s call")
check(P.hasViewingKey("0xe53c39d8d674804fdef03da07227977ef56bccba73635f619e0be3f553a76f5c"), "B's registered key on Sepolia is a private account")
check(!P.hasViewingKey("0x" + String(repeating: "0", count: 64)) && !P.hasViewingKey("0x") && !P.hasViewingKey(nil) && !P.hasViewingKey("0x12"),
      "a zero, empty or unreadable key is a private account")


// ── The review of 2026-10-26 ───────────────────────────────────────────────
// Findings 2 and 3: an operation of your account sent and not seen. Landed by
// its receipt or its note in the pool; failed by a failed receipt, or — for a
// note — the nonce taken and the pool silent past the grace; a buy whose nonce
// was taken counts as landed (never bought twice); a nonce still free waits,
// however long, and an unanswered read is never a verdict.
let grace = P.pendingGrace
check(P.pendingVerdict(receipt: true, nonceMoved: true, inPool: false, carriesNote: true, age: 0) == .landed, "a successful receipt is not landed")
check(P.pendingVerdict(receipt: false, nonceMoved: true, inPool: false, carriesNote: true, age: 0) == .failed, "a failed receipt is not failed")
check(P.pendingVerdict(receipt: nil, nonceMoved: nil, inPool: true, carriesNote: true, age: 0) == .landed, "a note found in the pool is not landed")
check(P.pendingVerdict(receipt: nil, nonceMoved: false, inPool: false, carriesNote: true, age: 30 * 86_400) == .waiting,
      "an operation whose nonce is still free is called failed by its age (it may still land)")
check(P.pendingVerdict(receipt: nil, nonceMoved: nil, inPool: false, carriesNote: false, age: 30 * 86_400) == .waiting, "an unanswered read is a verdict")
check(P.pendingVerdict(receipt: nil, nonceMoved: true, inPool: false, carriesNote: true, age: grace - 1) == .waiting,
      "a note is called failed before the pool had its time to show it")
check(P.pendingVerdict(receipt: nil, nonceMoved: true, inPool: false, carriesNote: true, age: grace + 1) == .failed,
      "a note never in the pool long after its nonce was taken still waits (its round-ups never come back)")
check(P.pendingVerdict(receipt: nil, nonceMoved: true, inPool: false, carriesNote: false, age: grace + 1) == .landed,
      "a buy that may have landed is put back on the count (bought twice)")
check(grace >= 10 * 60, "the pool gets under ten minutes to show a note")
// Findings 2 and 6: a fresh address's transaction out. Landed or reverted by
// its receipt; waiting while the node knows it or its nonce is taken; dropped
// only when unknown past its time with the nonce free; unknown is no verdict.
let da = F.droppedAfter
check(F.sentVerdict(receipt: "0x1", known: nil, nonceTaken: nil, age: 0, after: da) == .landed
      && F.sentVerdict(receipt: "0x0", known: nil, nonceTaken: nil, age: 0, after: da) == .reverted, "a receipt is read wrong")
check(F.sentVerdict(receipt: nil, known: nil, nonceTaken: nil, age: 1e9, after: da) == .waiting, "an unanswered read drops a transaction (sent twice)")
check(F.sentVerdict(receipt: nil, known: true, nonceTaken: false, age: 1e9, after: da) == .waiting, "a transaction the node holds is dropped (sent twice)")
check(F.sentVerdict(receipt: nil, known: false, nonceTaken: true, age: 1e9, after: da) == .waiting, "a mined transaction whose receipt is late is dropped")
check(F.sentVerdict(receipt: nil, known: false, nonceTaken: false, age: da - 1, after: da) == .waiting
      && F.sentVerdict(receipt: nil, known: false, nonceTaken: false, age: da + 1, after: da) == .dropped, "a lost transaction is dropped too soon, or never")
check(F.relayDroppedAfter >= 86_400 && da >= 3600, "a relayed gas payment is asked for again within a day, or a lost one within the hour")
// A transaction out is looked at however many newer addresses there are.
let made0 = Date(timeIntervalSince1970: 1_800_000_000)
var outBook: [F.Entry] = (0..<10).map { F.Entry(index: UInt32($0 + 1), address: "0x\($0)", made: made0.addingTimeInterval(Double($0 + 1)), state: .waiting) }
outBook.append(F.Entry(index: 0, address: "0xsent", made: made0, state: .sent(amount: "1", tx: "0xab", step: .deposit, nonce: "0", at: made0)))
check(F.watched(outBook).contains { $0.address == "0xsent" }, "a transaction out on an older address is never asked about again")
check(F.watched(outBook).count == F.watchCap + 1, "the look asks about more than the newest few and those out")
// So is one whose move failed, or whose token waits for gas: Try again on it
// is a look, whoever's turn it is.
for state in [F.State.failed(amount: "1"), .needsGas(amount: "1")] {
    outBook[10].state = state
    check((0..<5).allSatisfy { F.watched(outBook, turn: $0).filter { $0.index == 0 }.count == 1 }, "Try again on an older address does nothing (\(state))")
}
// Finding 4: ETH and USDC apart, ETH first; USDC dust never hides ETH.
check(F.lookOrder(eth: "4300000000000000", usdc: "1", usdcPool: true) == .both, "USDC dust hides the ETH beside it")
check(F.lookOrder(eth: "0", usdc: "25000000", usdcPool: true) == .usdc && F.lookOrder(eth: "1", usdc: "0", usdcPool: true) == .eth
      && F.lookOrder(eth: "0", usdc: "0", usdcPool: true) == .nothing && F.lookOrder(eth: "1", usdc: "5", usdcPool: false) == .eth,
      "a look asks about a token the address does not hold, or one with no pool")
// with both at one address the token goes first while the
// address's own ETH pays its gas (a tester's 1,000 USDC beside 0.01 ETH).
check(F.tokenGoesFirst(eth: "10000000000000000", token: "1000000000", tokenMinimum: "10000000", maxFee: "118486350"),
      "USDC beside ETH that pays its gas still waits for the ETH to move first")
check(!F.tokenGoesFirst(eth: "27643633810000", token: "1000000000", tokenMinimum: "10000000", maxFee: "95972657"),
      "the token goes first with too little ETH beside it for its gas")
check(!F.tokenGoesFirst(eth: "10000000000000000", token: "1", tokenMinimum: "10000000", maxFee: "118486350"),
      "USDC dust holds the ETH beside it back (finding 4)")
check(!F.tokenGoesFirst(eth: "10000000000000000", token: "1000000000", tokenMinimum: nil, maxFee: "118486350"),
      "the token goes first with the pool's terms unread")
// What waits and will not move by itself is listed for Holdings; nothing else is.
let waitBook: [F.Entry] = [
    F.Entry(index: 1, address: "0xa", made: made0, state: .needsGas(amount: "1000000000"), chainId: 1, symbol: "USDC"),
    F.Entry(index: 2, address: "0xb", made: made0.addingTimeInterval(5), state: .failed(amount: "10000000000000000"), chainId: 1),
    F.Entry(index: 3, address: "0xc", made: made0, state: .moved(amount: "1", tx: "0x1"), chainId: 1),
    F.Entry(index: 4, address: "0xd", made: made0, state: .tooLittle(amount: "1"), chainId: 1),
    F.Entry(index: 5, address: "0xe", made: made0, state: .waiting, chainId: 1),
    // 5 USDC, never base-unit dust, which the dust rule leaves off whatever network.
    F.Entry(index: 6, address: "0xf", made: made0, state: .needsGas(amount: "5000000"), symbol: "USDC"),
]
check(F.waiting(waitBook, on: 1).map(\.address) == ["0xb", "0xa"], "Holdings misses money waiting at a one-time address, or lists money that is not waiting")
check(F.waiting(waitBook, on: 11_155_111).map(\.address) == ["0xf"], "money waiting on one network is listed on another")
// Pay the gas sends the shortfall and half again, in ETH, rounded up; nothing when the address holds enough.
check(F.gasToPay(ethHeld: "27643633810000", maxFee: "95972657") == "0.00015", "Pay the gas sends another amount than the shortfall and half again")
check(F.gasToPay(ethHeld: "200000000000000", maxFee: "95972657") == nil, "Pay the gas offers ETH to an address that holds enough")
check(F.gasToPay(ethHeld: "0", maxFee: "95972657").flatMap { Decimal(string: $0) }.map { $0 > Decimal(string: "0.000127")! && $0 < Decimal(string: "0.0003")! } == true,
      "Pay the gas for an empty address is not its whole gas and half again")

if failures > 0 { print("✗ \(failures) failure(s)"); exit(1) }
print("ok")
SWIFT

compile_and_run() {
    swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone "$1" "$2" "$3" "$4" "$5" "${6:-$YIELD}" "${7:-$FTX}" "$KECCAK" "$ART" "$PINS" "$REACH" "$TMP/main.swift" -o "$TMP/run" 2>"$TMP/err" \
        || { head -20 "$TMP/err"; return 2; }
    "$TMP/run"
}
compile_and_run "$PM" "$TX" "$WIRE" "$FRESH" "$ROOT" || { echo "✗ Move to private's rules fail their own self-test"; exit 1; }
echo "  ok   the ASP's answer, the rows, amounts, viem's bytes and the node routes"
# The sheet reads a private row as Move's receipt.
SHEET="Casberi/Casberi/Screens/ThingSheetView.swift"
grep -q 'guard let p = PrivateMoney.activityParts(thing.title) else {' "$SHEET" \
  && grep -q '} else if let move = moneyMoveReceipt(moneyReceipt) {' "$SHEET" \
  && grep -q '?? (PrivateMoney.isActivity(thing.sourceRef)' "$SHEET" \
  || { echo "✗ a private move's sheet is no longer Move's receipt"; exit 1; }
grep -q 'lines.append(MoneyMoveReceipt.placeLine(String(localized: "From"), mine))' "$SHEET" \
  && grep -q 'let mine = PrivateMoney.activityPlace(content: thing.content)' "$SHEET" \
  || { echo "✗ a private send's receipt no longer names the place it left (2026-12-08)"; exit 1; }
grep -q 'title: PrivateMoney.activityTitle(figure: AztecAccountStore.figure(d), to: "Aztec"),' Casberi/Casberi/Model/Aztec/ShieldBridge.swift \
  || { echo "✗ money arriving in Aztec is titled as Privacy Pools again"; exit 1; }
echo "  ok   a private row's sheet is Move's receipt, its parts read by their writer"

mutate() {
    local name="$1" file="$2" perl_expr="$3"
    cp "$file" "$TMP/mut.swift"
    perl -0pi -e "$perl_expr" "$TMP/mut.swift"
    if cmp -s "$file" "$TMP/mut.swift"; then echo "✗ mutation did not apply: $name"; exit 1; fi
    local pm="$PM" tx="$TX" wire="$WIRE" fresh="$FRESH" root="$ROOT" yld="$YIELD" ftx="$FTX"
    case "$file" in
        "$FTX") ftx="$TMP/mut.swift" ;;
        "$PM") pm="$TMP/mut.swift" ;;
        "$TX") tx="$TMP/mut.swift" ;;
        "$WIRE") wire="$TMP/mut.swift" ;;
        "$FRESH") fresh="$TMP/mut.swift" ;;
        "$ROOT") root="$TMP/mut.swift" ;;
        "$YIELD") yld="$TMP/mut.swift" ;;
    esac
    local ok
    ok=$(compile_and_run "$pm" "$tx" "$wire" "$fresh" "$root" "$yld" "$ftx" >/dev/null 2>&1 && echo y || echo n)
    [[ "$ok" == n ]] || { echo "✗ SURVIVED  $name"; exit 1; }
    echo "  ok   catches  $name"
}
mutate "unknown no longer waits" "$PM" 's/case "pending", "unknown": return \.waiting/case "pending": return .waiting/'
mutate "the ASP is asked by any label" "$PM" 's/guard labelHash\.range\(of: #"\^\[0-9\]\{1,80\}\$"#/guard labelHash.range(of: #".+"#/'
mutate "a waiting row dates from its newest note" "$PM" 's/min\(had\.since, note\.at\)/max(had.since, note.at)/'
mutate "a deposit being checked needs you" "$PM" 's/case \.approved, \.waiting: return nil/case .approved: return nil\n            case .waiting: return Ask(note: note)/'
mutate "poi_required leaves Needs you" "$PM" 's/case \.rejected, \.needsProof: return Ask\(note: note\)/case .rejected: return Ask(note: note)\n            case .needsProof: return nil/'
mutate "an older wait says only its time" "$PM" 's/let shown = calendar\.isDate\(at, inSameDayAs: now\)/let shown = true/'
mutate "poi_required is never asked again" "$PM" 's/status == \.waiting \|\| status == \.needsProof/status == .waiting/'
mutate "a waiting note is spendable" "$PM" 's/notes\.filter \{ \$0\.status == \.approved && \$0\.chainId == chainId/notes.filter { $0.chainId == chainId/'
mutate "the relayer's share rounds down" "$PM" 's/NSDecimalRound\(&up, &share, 0, \.up\)/NSDecimalRound(\&up, \&share, 0, .down)/'
mutate "a fee quote names a recipient" "$PM" 's/\["asset": asset, "commit": false, "extraGas": false,/["asset": asset, "commit": false, "recipient": asset, "extraGas": false,/'
mutate "a send reads any network" "$PM" 's/net = m\[n\], rowNetworks\.contains\(net\)/net = m[n]/'
mutate "a waiting deposit counts in the total" "$PM" 's/guard note\.status == \.approved, !testnets/guard !testnets/'
mutate "test money counts in the total" "$PM" 's/guard note\.status == \.approved, !testnets\.contains\(note\.chainId\),/guard note.status == .approved,/'
mutate "two networks share a row" "$PM" 's/let key = "\\\(k\.rawValue\):\\\(note\.symbol\):\\\(note\.chainId\)"/let key = "\\(k.rawValue):\\(note.symbol)"/'
mutate "more places than the token has" "$PM" 's/guard fraction\.count <= decimals else \{ return nil \}\n//'
mutate "the reserve forgets the price can double" "$PM" 's/plain\(gasBudget \* price \* 2\)/plain(gasBudget * price)/'
mutate "any chain gets a transaction" "$TX" 's/guard TestnetTx\.testnets\.contains\(chainId\) else \{ return nil \}\n//'
mutate "the long-length head" "$TX" 's/if length < 56 \{/if length < 256 {/'
mutate "parity 0 is a zero byte" "$TX" 's/\.bytes\(yParity == 0 \? \[\] : \[1\]\)/.bytes([UInt8(yParity)])/'
mutate "r keeps its leading zero" "$TX" 's/\.bytes\(TestnetTx\.stripped\(r\)\)/.bytes(r)/'
mutate "every request goes to the logs node" "$WIRE" 's/rpcMethods\(body\)\.contains\("eth_getLogs"\)/!rpcMethods(body).isEmpty/'
mutate "a log window nobody answered fails the read" "$WIRE" 's/\(relayer \|\| readsLogs\(body\)\)/relayer/'
mutate "past the head is an answer" "$WIRE" 's/body\.range\(of: "beyond current head", options: \.caseInsensitive\) != nil/body.isEmpty/'
mutate "the fee cap forgets the price can double" "$TX" 's/max\(gasPrice \* 2, t\) \+ t/max(gasPrice, t) + t/'
mutate "the fresh key ignores its index" "$FRESH" 's/let message = domain \+ bigEndian\(index\) \+ bigEndian\(counter\)/let message = domain + bigEndian(counter)/'
mutate "a fresh key may be n or more" "$FRESH" 's/ && k\.lexicographicallyPrecedes\(curveOrder\)//'
mutate "the token goes first whatever ETH is beside it" "$FRESH" 's/return \(Decimal\(string: gas\.shortfall\) \?\? 1\) == 0/return true/'
mutate "token dust goes first" "$FRESH" 's/have >= least,\n              let gas = tokenGas/have >= 0,\n              let gas = tokenGas/'
mutate "a move that failed is not listed as waiting" "$FRESH" 's/case \.needsGas\(let amount\), \.failed\(let amount\): return/case .needsGas(let amount): return/'
mutate "money waiting on another network is listed" "$FRESH" 's/guard entry\.network == chainId else \{ return false \}/guard entry.network >= 0 else { return false }/'
mutate "Pay the gas sends the bare shortfall" "$FRESH" 's/var eth = short \* Decimal\(string: "1\.5"\)! \/ pow\(10, 18\)/var eth = short \/ pow(10, 18)/'
mutate "a fresh address is reused" "$FRESH" 's/\}\.map\(\\\.index\)\.max\(\)\.map \{ \$0 \+ 1 \}/}.map(\\.index).max()/'
mutate "a move under way is asked again" "$FRESH" 's/entries\.filter \{ if case \.moving = \$0\.state \{ false \} else \{ true \} \}/entries/'
mutate "the gas is not taken out of what arrived" "$FRESH" 's/let spare = have - reserve/let spare = have/'
mutate "the vetting fee is not left room for" "$FRESH" 's/Decimal\(10_000 \+ vettingBPS\)/Decimal(10_000)/'
mutate "gas may cost more than what moves" "$FRESH" 's/value >= max\(floor, reserve, 1\)/value >= max(floor, 1)/'
mutate "a move's dust says too little" "$FRESH" 's/        default: return \.nothing\n        \}\n    \}/        default: return .tooLittle\n        }\n    }/'
mutate "the prepared deposit is not checked against the plan" "$FRESH" 's/ && PrivateMoney\.decimal\(hex: value\) == plan\.msgValue//'
mutate "the vetting fee is read from the wrong word" "$FRESH" 's/guard let bps = Int\(word\(2\)\)/guard let bps = Int(word(1))/'
mutate "the root's salt changes" "$ROOT" 's/static let salt = Array\("casberi private money root v1"/static let salt = Array("casberi private money root v2"/'
mutate "the pool seed and the fresh root share their bytes" "$ROOT" 's/case freshAddresses = "fresh addresses"/case freshAddresses = "privacy pools seed "/'
mutate "the owner's counter is not in its info" "$ROOT" 's/if let counter \{ info \+=/if let counter, counter > 99 { info +=/'
mutate "the owner takes the fresh root's bytes" "$ROOT" 's/derive\(root, \.testnetOwner, counter: counter\)/derive(root, .freshAddresses)/'
mutate "the id is the root's own bytes" "$ROOT" 's/let digest = SHA256\.hash\(data: Array\("casberi private root id v1"\.utf8\) \+ root\)/let digest = root/'
mutate "the walk stops one short of the gap" "$ROOT" 's/let end = lastUsed\.map \{ \$0 \+ gap \} \?\? \(gap - 1\)/let end = lastUsed.map { $0 + gap - 1 } ?? (gap - 1)/'
mutate "a moved address is waiting again" "$ROOT" 's/guard let s = byIndex\[i\], s\.nonce > 0 else/guard let s = byIndex[i], s.nonce > 99 else/'
mutate "Receive shows a used address" "$ROOT" 's/        out\.append\(\(last \+ 1, \.waiting\)\)\n//'
mutate "the migration forgets the relayer's fee" "$ROOT" 's/let amount = held - fee\n/let amount = held\n/'
mutate "money on the device-only account needs nothing" "$ROOT" 's/if deviceOnlyHolds \{ return \.deviceOnly \}/if deviceOnlyHolds, !iCloud { return .deviceOnly }/'
mutate "one send spends two accounts" "$PM" 's/spendable\(notes\.filter \{ \$0\.root == r \}, chainId: chainId, symbol: symbol, rates: rates\)/spendable(notes, chainId: chainId, symbol: symbol, rates: rates)/'
mutate "each root shares one count" "$FRESH" 's/entries\.filter \{ \$0\.root == root \}\.map/entries.map/'
mutate "the rate forgets the share's fee" "$YIELD" 's/return gross \* \(1 - Double\(feeBps\) \/ 10_000\)/return gross/'
mutate "the worth forgets the share's decimals" "$YIELD" 's/for _ in 0\.\.<shareDecimals \{ scale \*= 10 \}/for _ in 0..<(shareDecimals - 1) { scale *= 10 }/'
mutate "Take it back leaves WETH" "$YIELD" 's/            calls\.append\(\(unwrapRouter, "0x49404b7c" \+ worthWord \+ ownerWord\)\)\n//'
mutate "Take it back unwraps by WETH's own withdraw (finding 1)" "$YIELD" 's/calls\.append\(\(pool\.underlying, "0xa9059cbb" \+ routerWord \+ worthWord\)\)\n            calls\.append\(\(unwrapRouter, "0x49404b7c" \+ worthWord \+ ownerWord\)\)/calls.append((pool.underlying, "0x2e1a7d4d" + worthWord))/'
mutate "the unwrap goes to the zap, not the router" "$YIELD" 's/let routerWord = String\(repeating: "0", count: 24\) \+ unwrapRouter/let routerWord = String(repeating: "0", count: 24) + pool.zap/'
mutate "USDC's shares count as 18-place USDC" "$PM" 's/pool\.underlyingDecimals < pool\.shareDecimals,/pool.underlyingDecimals > 99,/'
mutate "Ethereum offers less than the pool takes" "$PM" 's/return units \+ keep <= have && units >= floor/return units + keep <= have/'
mutate "a rate past 100% is a rate" "$YIELD" 's/guard apr < 1 else \{ return nil \}//'
# fresh addresses
mutate "a fresh key may make any transaction" "$FTX" 's/guard FreshTx\.allowed\(to: to, data: data, value: value, network: network\) else \{ return nil \}//'
mutate "a fresh key approves any spender" "$FTX" 's/return spender == String\(repeating: "0", count: 24\) \+ pool\.router\.dropFirst\(2\)\.lowercased\(\)/return true/'
mutate "a fresh key signs on a test network" "$FTX" 's/guard !network\.isTest, PrivateMoney/guard PrivateMoney/'
mutate "the Shield key pays anyone" "$FTX" 's/if d\.hasPrefix\("0xa9059cbb"\) \{ return who == you \}/if d.hasPrefix("0xa9059cbb") { return true }/'
mutate "the Shield key approves any spender" "$FTX" 's/if d\.hasPrefix\("0x095ea7b3"\) \{ return who == pair\.portal \}/if d.hasPrefix("0x095ea7b3") { return true }/'
mutate "a native deposit may carry nothing" "$FTX" 's/d\.hasPrefix\(nativeDeposit\) && !carried\.isEmpty/d.hasPrefix(nativeDeposit)/'
mutate "a token no longer watched is stranded where it already arrived" "$FTX" 's/if \(railgunTokens \+ railgunRetired\)\.contains\(where: \{ \$0\.contract\.lowercased\(\) == t \}\)/if railgunTokens.contains(where: { \$0.contract.lowercased() == t })/'
mutate "LINK is asked after at every fresh address again" "$FTX" 's/(\.init\(symbol: "WETH", contract: "0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2", decimals: 18\),\n)/$1        .init(symbol: "LINK", contract: "0x514910771af9ca656af840dff83e8264ecf986ca", decimals: 18),\n/'
mutate "the fresh gas is not kept back on Ethereum" "$FRESH" 's/let budget = have - reserve\n/let budget = have\n/'
mutate "too little forgets the pool's minimum" "$FRESH" 's/guard budget >= max\(floor, reserve, 1\) else/guard budget >= max(reserve, 1) else/'
mutate "the minimum forgets the rate" "$FRESH" 's/var worth = shares \* rate \/ scale, up = Decimal\(\)/var worth = shares, up = Decimal()/'
mutate "a USDC move's gas forgets the approval" "$FRESH" 's/Decimal\(FreshTx\.approveGas \+ gasBudget\) \* fee/Decimal(gasBudget) * fee/'
mutate "a zero viewing key is a private account" "$PM" 's/ && body\.contains \{ \$0 != "0" \}//'
mutate "a deposit carrying more than its budget matches" "$FRESH" 's/approvals == 0 && carried <= most && carried > 0/approvals == 0 \&\& carried > 0/'
# The review of 2026-10-26, findings 2, 4 and 6: mutations of the pure rules.
mutate "a nonce still free fails an operation by its age (finding 2)" "$PM" 's/guard nonceMoved == true else \{ return \.waiting \}/guard nonceMoved == true || age > pendingGrace else { return .waiting }/'
mutate "a note is failed the moment its nonce is taken (finding 2)" "$PM" 's/return age > pendingGrace \? \.failed : \.waiting/return .failed/'
mutate "a buy that may have landed is put back (finding 3)" "$PM" 's/guard carriesNote else \{ return \.landed \}/guard carriesNote else { return .failed }/'
mutate "the pool's note is not proof of landing (finding 2)" "$PM" 's/if inPool \|\| receipt == true \{ return \.landed \}/if receipt == true { return .landed }/'
mutate "an unknown transaction is dropped at once (finding 2)" "$FRESH" 's/return age > after \? \.dropped : \.waiting/return .dropped/'
mutate "a transaction the node holds is dropped (finding 6)" "$FRESH" 's/if nonceTaken == true \|\| known != false \{ return \.waiting \}/if nonceTaken == true { return .waiting }/'
mutate "a transaction out on an older address is never asked about (finding 2)" "$FRESH" 's/return newest \+ taken \+ rest\.filter\(\\\.isUnfinished\)/return newest + taken/'
mutate "Try again on an older failed address does nothing" "$FRESH" 's/case \.sent, \.failed, \.needsGas: true/case .sent, .needsGas: true/'
mutate "Try again on an older address short of gas does nothing" "$FRESH" 's/case \.sent, \.failed, \.needsGas: true/case .sent, .failed: true/'
mutate "a walk writes over what the book had" "$FRESH" 's/return entries \+ walk\.compactMap/return entries.filter { \$0.root != root } + walk.compactMap/'
mutate "a walk adds an address the book has" "$FRESH" 's/guard !had\.contains\(index\), let found/guard let found/'
mutate "an older address is never asked about again" "$FRESH" 's/return newest \+ taken \+ rest/return newest + rest/'
mutate "an address holding more than 18.4 ETH reads as empty" "$FRESH" 's/let have = Decimal\(string: held\) \?\? 0/let have = Decimal(UInt64(held) ?? 0)/'
mutate "USDC dust hides the ETH beside it (finding 4)" "$FRESH" 's/case \(true, true\): return \.both/case (true, true): return .usdc/'

# Finding 8: one flow at a time through the engine. `PrivacyEngineQueue`
# compiled whole and driven by three flows whose awaits interleave: each
# must see only its own open from its proof to its relay, a nested flow runs
# in place (no deadlock), and a flow that throws hands the engine on.
QUEUE="Casberi/Casberi/Model/PrivacyEngineQueue.swift"
[[ -f "$QUEUE" ]] || { echo "✗ $QUEUE not found"; exit 1; }
use "$ENGINE" 'guard Self.accountFree.contains(method) || PrivacyEngineQueue.holding else {' "the engine serves an account-bound call outside PrivacyEngine.exclusive"
# `.check` and `.verifyHoldings` read no open account.
use "$ENGINE" 'static let accountFree: Set<Wire.Method> = [.info, .close, .bench, .labelHash, .check, .verifyHoldings, .release]' "the engine lets an account-bound method run outside the queue"
use "$ENGJS" 'prepared.set(h, { ...value, acct: account });' "a prepared handle no longer remembers the account it was made under"
use "$ENGJS" 'const s = await session(p.kind, p.acct);' "a relay goes through whichever account is open, not its own"
use "$ENGJS" 'const tx = await p.acct.relayer.relayWithdrawal(p.relayer, p.result.relayParams);' "a yield withdrawal is relayed through whichever account is open"
[[ $(grep -c 'prepared.clear();' "$ENGJS") -eq 1 ]] || { echo "✗ opening an account wipes another account's prepared handles (only close may)"; exit 1; }
use "$BUNDLE" '.acct.relayer.relayWithdrawal(' "the shipped bundle's handles are not keyed to their account — rebuild with tools/privacy-pools-engine/build.mjs"
for f in "$ETH" "Casberi/Casberi/Model/FreshReceive.swift" "$WATCH"; do
    grep -q 'PrivacyEngine.exclusive {' "$f" || { echo "✗ $f opens the engine outside the queue"; exit 1; }
done
mkdir -p "$TMP/q"; cat > "$TMP/q/main.swift" <<'SWIFT'
import Foundation
DispatchQueue.global().asyncAfter(deadline: .now() + 15) { print("  ✗ the engine queue deadlocked (a nested flow waits on itself)"); exit(1) }
@MainActor final class Page { var open: String?; var log: [String] = [] }
struct Boom: Error {}
@MainActor func test() async -> Int {
    var failures = 0
    func check(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); failures += 1 } }
    let q = PrivacyEngineQueue(), page = Page()
    func flow(_ name: String) async {
        await q.run {
            page.open = name; page.log.append("\(name) open")
            for _ in 0..<3 { await Task.yield(); try? await Task.sleep(nanoseconds: 1_000_000) }
            page.log.append("\(name) prove under \(page.open ?? "-")")
            await q.run { page.log.append("\(name) nested under \(page.open ?? "-")") }
            await Task.yield()
            page.log.append("\(name) relay under \(page.open ?? "-")")
        }
    }
    await withTaskGroup(of: Void.self) { group in
        for name in ["A", "B", "C"] { group.addTask { @MainActor in await flow(name) } }
    }
    for n in ["A", "B", "C"] {
        check(page.log.contains("\(n) prove under \(n)") && page.log.contains("\(n) relay under \(n)"),
              "flow \(n) proved or relayed under another flow's open account: \(page.log)")
        check(page.log.contains("\(n) nested under \(n)"), "a nested flow did not run in place")
        let mine = page.log.enumerated().filter { $0.element.hasPrefix("\(n) ") }.map(\.offset)
        check(mine.count == 4 && mine.last! - mine.first! == 3, "flow \(n)'s steps interleave with another's: \(page.log)")
    }
    check(!PrivacyEngineQueue.holding, "the queue's hold leaks out of run")
    do { try await q.run { throw Boom() } } catch {}
    var after = false
    await q.run { after = true }
    check(after, "a flow that threw kept the engine")
    return failures
}
let failures = await test()
if failures > 0 { exit(1) }
print("queue ok")
SWIFT
run_queue() { swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone "$1" "$TMP/q/main.swift" -o "$TMP/queue" 2>"$TMP/queue-err" || { head -20 "$TMP/queue-err"; return 2; }; "$TMP/queue" >/dev/null 2>&1; }
swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone "$QUEUE" "$TMP/q/main.swift" -o "$TMP/queue" 2>"$TMP/queue-err" || { head -20 "$TMP/queue-err"; echo "✗ PrivacyEngineQueue does not compile alone"; exit 1; }
"$TMP/queue" || { echo "✗ the engine queue lets flows swap the open account"; exit 1; }
echo "  ok   one flow at a time through the engine: three interleaved flows each keep their own account, a nested one runs in place"
qmutate() {
    local name="$1" perl_expr="$2"
    cp "$QUEUE" "$TMP/queue-mut.swift"
    perl -0pi -e "$perl_expr" "$TMP/queue-mut.swift"
    if cmp -s "$QUEUE" "$TMP/queue-mut.swift"; then echo "✗ mutation did not apply: $name"; exit 1; fi
    if run_queue "$TMP/queue-mut.swift"; then echo "✗ SURVIVED  $name"; exit 1; fi
    echo "  ok   catches  $name"
}
qmutate "a flow runs while another holds the engine (finding 8)" 's/        if busy \{\n            await withCheckedContinuation \{ waiters\.append\(\$0\) \}\n        \} else \{\n            busy = true\n        \}/        busy = true/'
qmutate "a nested flow waits on itself (finding 8)" 's/        if Self\.holding \{ return try await body\(\) \}\n//'
qmutate "a release forgets the next flow (finding 8)" 's/            waiters\.removeFirst\(\)\.resume\(\)/            busy = false; waiters.removeAll()/'
# The review's fixes in USE, not only in the rules (2026-10-26):
PEND="Casberi/Casberi/Model/PrivatePending.swift"
[[ -f "$PEND" ]] || { echo "✗ $PEND not found"; exit 1; }
# 2: a fresh transaction is kept before it goes and never failed by a wait;
# a `.sent` address is asked about before anything new is sent for it.
awk '/static func send\(to: String, data: String, value: String, index: UInt32/,/^    }$/' "$FSIGN" > "$TMP/fsend"
k=$(grep -n 'kept(hash, PrivateMoney.decimal(hex: nonce))' "$TMP/fsend" | cut -d: -f1)
b=$(grep -n '"eth_sendRawTransaction"' "$TMP/fsend" | cut -d: -f1)
[[ -n "$k" && -n "$b" && "$k" -lt "$b" ]] || { echo "✗ a fresh transaction is broadcast before it is kept (finding 2)"; exit 1; }
! grep -q 'waitFor' "$TMP/fsend" || { echo "✗ a fresh send waits, and its wait's end is a failure (finding 2)"; exit 1; }
awk '/    func check\(context: ModelContext, force: Bool = false\) async \{/,/^    }$/' "$FRESHM" > "$TMP/fcheck"
grep -qF 'FreshAddress.watched(entries, turn: turn)' "$TMP/fcheck" && grep -qF 'turn += 1' "$TMP/fcheck" || { echo "✗ an address older than the newest eight is never asked about again"; exit 1; }
r=$(grep -n 'await resolveSent(entry,' "$TMP/fcheck" | cut -d: -f1)
g=$(grep -n '"eth_getBalance"' "$TMP/fcheck" | cut -d: -f1)
[[ -n "$r" && -n "$g" && "$r" -lt "$g" ]] || { echo "✗ an address with a transaction out is moved again before it is asked about (findings 2, 6)"; exit 1; }
use "$FRESHM" 'if try await FreshSigner.landed(hash, on: network) {' "a fresh deposit's wait decides its fate (finding 2)"
# 2: a deposit, a round-up ride and Take it back not seen in two minutes are kept and followed.
use "$ETH" 'if case .pending = sent.outcome, let id = followed.id {' "a deposit not seen in two minutes is not followed (finding 2)"
use "$ETH" 'tx: hash ?? "", at: Date(),' "a deposit that landed with no transaction named is not kept (finding 2)"
use "Casberi/Casberi/Model/MoveRun.swift" 'PrivatePending.shared.add(.init(id: id, chainId: chainId, account: account, nonceKey: SafeABI.hex(followed.nonceKey),' "a Round-ups move not seen in two minutes is not followed (findings 2, 3)"
use "Casberi/Casberi/Model/MoveRun.swift" 'landPrivateRoundUps(ride, tx: tx, context: context)' "a Round-ups move that landed with no transaction named drops its note (finding 2)"
use "$CHAIN" 'if let followed = following {' "submit no longer names the operation it sent (findings 2, 3)"
# 2: every root's notes on a cadence: Holdings, Needs you, the background pass.
use "$HOLD" 'await PrivateWatch.findNotes(context: modelContext)' "Holdings no longer finds every root's notes on a cadence (finding 2)"
use "$HOLD" 'await PrivateWatch.findNotes(context: context)' "Needs you no longer finds every root's notes on a cadence (finding 2)"
use "$WATCH" 'if left() > 15 { await findNotes(context: context) }' "the background pass no longer finds every root's notes (finding 2)"
awk '/static func findNotes\(context: ModelContext\?, force: Bool = false\) async \{/,/^    }$/' "$WATCH" | grep -q 'await PrivatePending.shared.resolve(context: context)' \
    || { echo "✗ what was sent and not seen is never asked about (finding 2)"; exit 1; }
# 3: a ride on its way empties the count and reserves it; failed, the reserve comes back.
awk '/case \.landed, \.pending:/,/case \.dryRun:/' "Casberi/Casberi/Model/MoveRun.swift" | grep -q 'RoundUpsPot.pot = after.pot' \
    || { echo "✗ a ride still on its way leaves Round-ups whole: the next send moves it again (finding 3)"; exit 1; }
use "Casberi/Casberi/Model/MoveRun.swift" 'reserved: nil, toPrivate: true))' "a Round-ups move on its way is not followed (finding 2)"
use "$PEND" 'RoundUpsPot.owed = RoundUpsPot.sum(RoundUpsPot.owed, reserved)' "a failed ride's round-ups never come back (finding 3)"
# 6: the gas payment is kept before the relayer is asked, and only then: kept
# sooner, one refused on the phone read as on its way for an hour.
awk '/private func lookToken\(/,/^    }$/' "$FRESHM" > "$TMP/ftoken"
awk '/private func payGas\(/,/^    }$/' "$FRESHM" > "$TMP/fgas"
sg=$(grep -n 'guard case .sending = s else { return }' "$TMP/fgas" | cut -d: -f1)
rl=$(grep -n 'await self.set(id, .sent(amount: held, tx: "", step: .gas, nonce: nil, at: Date()), symbol: symbol)' "$TMP/fgas" | cut -d: -f1)
[[ -n "$sg" && -n "$rl" && "$sg" -lt "$rl" ]] || { echo "✗ a fresh address's gas is not kept as the relayer is asked: it can be paid twice (finding 6)"; exit 1; }
awk '/private static func relayedSend\(/,/^    }$/' "$ETH" > "$TMP/erelay"
sg=$(grep -n 'await step?(.sending)' "$TMP/erelay" | cut -d: -f1)
rl=$(grep -n 'relayed = try await engine.relay(handle: spend.handle)' "$TMP/erelay" | cut -d: -f1)
[[ -n "$sg" && -n "$rl" && "$sg" -lt "$rl" ]] || { echo "✗ the relayer is asked before a send says so: its gas can be paid twice (finding 6)"; exit 1; }
[[ $(grep -c 'try await payGas(entry, held: held' "$FRESHM") -eq 2 && $(grep -c 'PrivateOnEthereum.send(' "$FRESHM") -eq 1 ]] || { echo "✗ a fresh address's gas is relayed without being kept (finding 6)"; exit 1; }
[[ $(grep -c 'if step == .gas, await handed.value, out != nil || !PrivateOnEthereum.nothingWent(error, handed: true) {' "$FRESHM") -eq 2 ]] || { echo "✗ gas whose answer was lost is paid again (finding 6)"; exit 1; }
! grep -q 'PrivateRPC.waitFor' "$TMP/ftoken" || { echo "✗ a gas payment's wait decides its fate (finding 6)"; exit 1; }
use "$FRESHM" 'if !(await allowanceCovers(pool, owner: entry.address, amount: most, network: network)) {' "an approval that landed is sent again (finding 2)"
use "Casberi/Casberi/Model/FreshSigner.swift" 'if let fits = FreshAddress.feeThatFits(held: held, carried: PrivateMoney.decimal(hex: value), gas: gas), fits < maxFee {' "an address holding more than 18.4 ETH cannot send"
# A root from another phone gives out no address until its own are walked back,
# and an address already given out never stands in for that walk.
awk '/    func make\(\) -> FreshAddress.Entry\? \{/,/^    }$/' "$FRESHM" > "$TMP/fmake"
w=$(grep -n 'guard PrivateRootKey.madeHere(root) || walked.contains(walkKey(root, network)) else {' "$TMP/fmake" | cut -d: -f1)
i=$(grep -n 'FreshAddress.nextIndex(entries, root: root)' "$TMP/fmake" | cut -d: -f1)
[[ -n "$w" && -n "$i" && "$w" -lt "$i" ]] || { echo "✗ a new phone gives out an address already paid, before its walk"; exit 1; }
[[ $(awk '/    func restore\(\) async \{/,/^    }$/' "$FRESHM" | grep -c 'markWalked(') -eq 1 ]] || { echo "✗ an address in the book cancels the walk that finds the others"; exit 1; }
# 4: ETH and USDC apart.
use "$FRESHM" 'switch FreshAddress.lookOrder(eth: balance, usdc: usdc, usdcPool: usdcPool != nil) {' "a fresh address's USDC still decides for its ETH (finding 4)"
# 7: a private target counts on Ethereum whatever is available, and rides only where it can move.
awk '/static func move\(account: String, adding: String = "0", leaving: String = "0", crossing: String = "0"\) async throws -> Move \{/,/^    }$/' "Casberi/Casberi/Model/RoundUpsPot+Chain.swift" | grep -q 'PrivateMove.available && PrivateOnEthereum.owner != nil' \
    || { echo "✗ Round-ups moves where private money is not available (finding 7)"; exit 1; }
echo "  ok   the review's fixes in use: kept before sent, followed past two minutes, reserved, the gas paid once, ETH apart from USDC, never public"
# Add money is deleted: Move is the way in. The draft that
# opened its blank stays for the doors that still write one.
use "$SENT" 'if let which = d.opens { open = which }' "a draft no longer opens its blank"
# No slider anywhere in Move (finishing the Move tightening).
[[ ! -e Casberi/Casberi/Design/DSShareSlider.swift ]] || { echo "✗ Move's slider is back"; exit 1; }
! grep -rqE 'DSShareSlider|[^A-Za-z]Slider\(' Casberi/Casberi/Screens Casberi/Casberi/Design Casberi/Casberi/Shell \
    || { echo "✗ a slider is drawn again (no sliders)"; exit 1; }
# the amount's row raises the keys, and its sums stand under the figure.
use "$SENT" 'if typing { amountChips.padding(.top, DS.Space.s2).transition(.opacity) }' "a verb's amount no longer offers its sums under the typed figure"
! grep -q 'Another amount' "$SENT" || { echo "✗ Send's amount is a list with Another amount again"; exit 1; }
echo "  ok   no Add money (Move is the way in); no slider anywhere"
# the wiring. The token's turn is decided before the ETH's, the
# rows are drawn in Holdings, and the empty place yields to them.
awk '/FreshAddress.tokenGoesFirst\(eth: balance, token: usdc, tokenMinimum: least, maxFee: String\(cap\)\)/{t=NR} /let moved = await lookEthereum\(entry, balance: balance, network: network, context: context\)/{e=NR} END{exit !(t && e && t<e)}' "$FRESHM" \
    || { echo "✗ with ETH and a token at one address the ETH still moves first"; exit 1; }
use "$HOLD" 'walletFreshWaitingRows(mask: mask, prices: store.shownPrices)' "Holdings no longer shows money waiting at a one-time address"
use "$HOLD" 'return FreshAddress.waiting(FreshReceive.shared.entries, on: network.chainId)' "Holdings lists waiting money by another rule than the model's"
use "$HOLD" 'MoveMenu.pick(.receive, chrome)' "a waiting row no longer opens Receive, where the move is made"
echo "  ok   a one-time address: the token first while its own ETH pays, what waits shown in Holdings"
# the redesign's wiring, by reading.
# the menu whole and A–Z, no Make private; the sentence no control.
! grep -qE 'verbList|open = \.verb' "$SENT" || { echo "✗ the old word list of verbs is back: Home's keys are Move's only menu"; exit 1; }
use "$SENT" 'MoveMenu.home(chrome)' "a door with no verb no longer lands on Home's keys"
# Make private is Send with its To open, never a verb.
! grep -qE 'case makePrivate|static let leadVerbs|func makePrivate\(' "$SENT" || { echo "✗ Make private or the ranked menu is back in Move"; exit 1; }
awk '/    private func blank\(_ text: String, ink: Color/,/^    }$/' "$SENT" > "$TMP/blank"
! grep -q 'Button' "$TMP/blank" || { echo "✗ a word of Move's sentence is a button again"; exit 1; }
use "$TMP/blank" 'MoveSentenceBlanksKey.self' "a word of the sentence no longer reports its row"
use "$SENT" '.onPreferenceChange(MoveSentenceBlanksKey.self) { sentenceBlanks = $0 }' "the rows no longer read the sentence on screen"
use "$SENT" 'for b in sentenceBlanks {' "the rows are listed by hand again: a sentence can hold a choice with no row"
# Earn draws no sentence now: its receipt lines are the page.
# The private decks draw their sentence through `MoveDeckStatus`,
# which holds the rule once.
use "Casberi/Casberi/Screens/MoveSentence.swift" '.allowsHitTesting(false)' "MoveSentence's sentence takes a touch again"
awk '/^struct MoveDeckStatus/,/^}$/' Casberi/Casberi/Screens/MoveDeck.swift > "$TMP/deckstatus"
use "$TMP/deckstatus" '.allowsHitTesting(false)' "the decks' sentence takes a touch again (MoveDeckStatus)"
for f in MovePrivate MoveAztecPrivate MoveRailgunPrivate; do
    use "Casberi/Casberi/Screens/$f.swift" 'MoveDeckStatus(' "$f draws its sentence by hand again"
done
# Earn and the three private sentences stand on the Deck:
# the foot's chevron is the way back, closing an open step first, then the
# environment's back to the menu.
# the private pages' foot comes with the receipt deck.
use "Casberi/Casberi/Screens/MoveLend.swift" 'MoveReceiptDeck(' "MoveLend has no way back to Move's menu: the deck's foot is it"
use "Casberi/Casberi/Screens/MoveDeck.swift" 'MoveDeckFoot(' "the receipt deck has no foot"
for f in MoveLend MovePrivate MoveAztecPrivate MoveRailgunPrivate; do
    [[ $f == MoveLend ]] || use "Casberi/Casberi/Screens/$f.swift" 'MoveReceiptDeck(' "$f has no way back to Move's menu"
    use "Casberi/Casberi/Screens/$f.swift" 'back?()' "$f's chevron no longer goes back to Move's menu"
done
# Their choices are the receipt's lines.
for f in MovePrivate MoveAztecPrivate MoveRailgunPrivate; do
    use "Casberi/Casberi/Screens/$f.swift" 'MoveReceiptSteps(steps: steps' "$f's choices are not the receipt's lines"
done
# Earn's choices are the receipt's lines.
use "Casberi/Casberi/Screens/MoveLend.swift" 'private var receiptLines: some View {' "MoveLend's choices are not the receipt's lines"
use "$SENT" 'MoveDeckFoot(backDisabled: stage != nil, back: { withAnimation(DS.Motion.standard) { deckBack() } },' "Move's own sentence has no way back to the menu"
# bigger rows, the next list by itself; no pay again, no token chosen.
use "$SENT" 'MoveChoiceRowLabel(name: r.name, value: r.value, ink: r.valueInk ?? DS.textPrimary, mark: r.mark, note: r.note,' "Move's rows no longer draw their answer and its mark"
# an unanswered row is named by what it asks, and its chevron points where its list opens.
use "$SENT" 'asks: r.value == Self.unpicked, isOpen: menuOpen != nil && menuOpen == r.opens)' "an unanswered Move row says Choose again, or its chevron no longer turns"
use "Casberi/Casberi/Screens/MoveBack.swift" 'Image(systemName: "chevron.down").dsGlyph(.caption, weight: .semibold)' "a choice row's chevron points to a page again"
# Retiring the pinned title: the sentence stands on top and
# the deck is the page's foot, on Home's panel.
# the deck is the whole page, on no panel.
use "$SENT" '.overlay { if !rawOpen { deck.typeSeam().transition(.opacity) } }' "Move's receipt is no longer the page"
! grep -q 'HomePanelSurface()' "$SENT" || { echo "✗ Move stands on Home's panel again"; exit 1; }
use "$SENT" 'if !saidInItsRow(warning), !readyListed {' "a first send is said twice again, in its row and under the rows"
use "$SENT" 'guard now == nil, advances else { return }' "a list opens by itself after one closed by hand, or never"
# a row's list is a menu on the row, in every sentence; the next
# one waits for the last to be gone. Now it opens in place under its row.
use "$SENT" 'if menuShown(r.opens).wrappedValue, let which = r.opens {' "Move's rows no longer open their lists in place under them"
use "$SENT" 'guard let open, choiceRowList.contains(where: { $0.opens == open }) else { return nil }' "a list with no row has nowhere to open"
use "$SENT" 'try? await Task.sleep(for: Self.nextStepAfter)' "the next list no longer waits for the pick to be drawn"
use "$SENT" 'searches: Self.searches(o) && !Self.searchesInChip(o), which: o, named: false) { list(for: o) }' "a step's list no longer stands in the deck, or its chip is not its search"
for f in MovePrivate MoveAztecPrivate MoveRailgunPrivate MoveLend; do
    ! grep -q 'MoveListBack' "Casberi/Casberi/Screens/$f.swift" || { echo "✗ $f opens a list in the page again"; exit 1; }
done
use "$SENT" 'guard let next = choiceRowList.first(where: { $0.value == pick })?.opens else { return }' "the list that opens by itself is not the first still to be filled"
use "$SENT" 'tapBlank(next == .amount && with == nil && verb != .deposit ? .with : next)' "Amount is asked before its token (Buy's tokens pick their coin apart)"
! grep -q 'recentAmounts\|rememberAmounts' "$SENT" || { echo "✗ Pay again is back in To (declined)"; exit 1; }
use "$SENT" 'tapBlank(which == .destination && !networkPicked ? .network : which)' "a choice row no longer opens the list its word opens"
use "$SENT" 'guard filled else { return nil }' "an untouched sentence is kept again: Move reopens inside a verb"
use "$SENT" 'if let d = chrome.moveDraft, Date().timeIntervalSince(d.at) < 5 * 60, !d.kept { return }' "a sentence Move kept hides the menu again"
# Receive asks where: each private place a row that copies.
# Receive draws every place through ReceivePlace, in its order.
use "Casberi/Casberi/Screens/ReceivePlaces.swift" 'ReceivePoolsPlace(facts: facts(.pools), payGas:' "Receive lost Privacy Pools"
use "Casberi/Casberi/Screens/ReceivePlaces.swift" 'ReceiveCard(id: "railgun", name: ReceiveWords.name(.railgun), mark: "brand-railgun",' "Receive lost Railgun"
# Grey like every place since 2026-12-05 (colour is a move or a warning,
# never a place): no ink of its own.
use "Casberi/Casberi/Screens/ReceivePlaces.swift" 'ReceiveCard(id: "aztec", name: ReceiveWords.name(.aztec), mark: "brand-aztec",' "Receive's Aztec place is hidden again"
use "Casberi/Casberi/Screens/ReceivePlace.swift" '|| !FreshAddress.isDust(amount, symbol: entry.token)' "Receive says dust arrived again (0 USDC arrived, too little to move)"
use "Casberi/Casberi/Screens/ReceivePlace.swift" 'chrome.flash(String(localized: "Copied"), detail: String(localized: "New address each time"), tone: .success)' "copying Privacy Pools' address no longer says it is new each time"
use "$FRESHV" '} else if let payGas, waitsForGas(entry), !DemoMode.isActive {' "a token waiting for gas is a dead end again, or Pay the gas stands where no account can pay"
use "$FRESHV" 'case .failed: entry.symbol != nil && shortOfGas.contains(entry.id)' "a failed token move short of gas has no way on"
use "$FRESHV" 'ForEach(live) { entry in' "Receive no longer shows the addresses the money is at"
use "Casberi/Casberi/Model/FreshReceive.swift" '?? Self.words(error, step: step, network: network)' "a token's gas failure no longer names its step"
[[ $(grep -c '_ = failed(entry, amount: held, symbol: symbol, out: out, error: error, network: network, step: step)' "Casberi/Casberi/Model/FreshReceive.swift") -eq 2 ]] || { echo "✗ a token's gas failure no longer reaches the words that name its step"; exit 1; }
use "Casberi/Casberi/Screens/MoveSentence.swift" 'if let mended = AddressSafety.pasted(text) {' "Send's To no longer mends an address read off a picture"
use "$FRESHV" 'DSFootnote("From your public account. It links this address to you.")' "Pay the gas no longer says what it costs in privacy"
use "Casberi/Casberi/Model/ReceiveWords.swift" ': String(localized: "USDC and USDG need ETH sent too")))' "Privacy Pools no longer says a token needs ETH sent with it"
use "$FRESHV" 'if case .failed = entry.state, !shortOfGas.contains(entry.id), !retrying.contains(entry.id) {' "a failed move on Receive has no Try again (hidden only while it is trying)"
# A line a network (2026-12-24): USDG moves in from Robinhood alone, USDC never from it.
use "Casberi/Casberi/Screens/ReceivePlace.swift" 'onHome ? [(on: "Ethereum, Base", tokens: "ETH, USDC"), (on: "Robinhood", tokens: "ETH, USDG")]' "Receive no longer says which token Privacy Pools takes on which network"
use "Casberi/Casberi/Screens/ReceivePlace.swift" 'let tokens = FreshTx.railgunTokens.map(\.symbol).joined(separator: ", ")' "Receive names the tokens moved into Railgun by hand, so the card can name one the address is not watched for"
use "Casberi/Casberi/Screens/ReceivePlace.swift" 'lines.append(String(localized: "\(String(localized: "\(tokens) on \("Ethereum")")), into Railgun"))' "Receive no longer says which tokens the address moves into Railgun"
# The gas line is said to whoever is sending a dollar, not on every card.
use "Casberi/Casberi/Model/ReceiveWords.swift" 'if let asked, ["USDC", "USDG"].contains(asked.uppercased()) {' "Privacy Pools' gas line stands on a card nobody asked a dollar of"
use "Casberi/Casberi/Model/ReceiveWords.swift" '? String(localized: "USDC on Base and USDG need ETH sent too")' "Privacy Pools' gas line is hidden again by private ETH, which pays it on Ethereum alone"
! grep -q 'value: String(localized: "In about an hour")' Casberi/Casberi/Model/ReceiveWords.swift || { echo "✗ Receive gives Railgun's address the hour of a move in from a public account"; exit 1; }
use "Casberi/Casberi/Model/ReceiveWords.swift" 'case .aztec: String(localized: "From Aztec only")' "the Aztec address lost its rule on Receive"
use "Casberi/Casberi/Model/ReceiveWords.swift" 'case .starfish: from(.starfish)' "Starfish's line in Tacit's card no longer says who can pay it, and says what it takes twice"
# Every card says who can pay it under its name (owner, 2026-12-24).
use "Casberi/Casberi/Model/ReceiveWords.swift" 'case .pools: String(localized: "From any wallet or exchange")' "Privacy Pools' card no longer says who can pay it under its name"
# the Aztec account's own page is deleted; Receive holds its address and rule.
! grep -rq 'yourAccountShowsAztec' Casberi/Casberi || { echo "✗ the Aztec account's own page is back"; exit 1; }
# A card on Receive is about being paid: what paying out shows and what a
# place earns are Make private's and Send's to say, and under an address they
# were the lines that took an expert to read.
! grep -q 'Paying out shows' Casberi/Casberi/Model/ReceiveWords.swift Casberi/Casberi/Screens/ReceivePlace.swift \
    || { echo "✗ a card on Receive says what paying out shows again"; exit 1; }
! grep -q 'label: earns\|String(localized: "Earns")' Casberi/Casberi/Model/ReceiveWords.swift Casberi/Casberi/Screens/ReceivePlace.swift \
    || { echo "✗ a card on Receive says what it earns again"; exit 1; }
use "Casberi/Casberi/Screens/ReceivePlaces.swift" 'ReceivePlace(facts: facts(.aztec))' "Aztec's card lost its lines"
use "Casberi/Casberi/Screens/ReceivePlaces.swift" 'ReceivePlace(facts: facts(.railgun))' "Railgun's card lost its lines"
use "$FRESHV" 'ReceivePlace(facts: facts) {' "Privacy Pools' card lost its lines"
! grep -q 'DS.pickInk' Casberi/Casberi/Screens/MoveAztecPrivate.swift \
    || { echo "✗ an Aztec screen wears the pick's pink: Aztec is its own colour"; exit 1; }
# the three money rows left Home; Account opens on the Safe.
! grep -rq 'walletPlaceRows' Casberi/Casberi/Screens || { echo "✗ Home's three money rows are back"; exit 1; }
# 2026-12-23: the private places are Move's cards alone.
AZT="Casberi/Casberi/Screens/FeedScreen+WalletAztec.swift"
! grep -q 'mark: "safe", title: String(localized: "Safe")' "$AZT" || { echo "✗ the Safe is a row under its own box again"; exit 1; }
use "$PAGES" 'WalletUnsignedSection(part: .unsigned,' "Without a signature left Permissions"
# On its way left Home; Holdings' waiting rows open its steps.
! grep -rq 'walletOnItsWaySection' Casberi/Casberi/Screens || { echo "✗ On its way is on Home again"; exit 1; }
use "$HOLD" 'feedSheet = .onItsWay(item)' "a waiting row in Holdings no longer opens its steps"
for kind in 'OnItsWay.waitingApproval(' 'OnItsWay.railgun('; do
    use "$HOLD" "$kind" "a kind of waiting lost its steps in Holdings: $kind"
done
# Your accounts' page left with Settings (2026-12-23): Move's public card says it.
use "Casberi/Casberi/Screens/MoveScreen.swift" 'YourAccountReach.words(YourAccountOp.networks.filter { !$0.isTest })' "the public address no longer says which networks it is good on (on Move's public card since 2026-12-23)"

# On its way's steps, run: which step each trip is on, and the row's count.
WAY="Casberi/Casberi/Model/OnItsWay.swift"
[[ -f "$WAY" ]] || { echo "✗ $WAY not found"; exit 1; }
mkdir -p "$TMP/way"
cat > "$TMP/way/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("✗ " + what); failures += 1 } }
let gas = OnItsWay.atAddress(id: "a", title: "1,000 USDC", usd: 1000, needsGas: true)
check(gas.steps.count == 4 && gas.current == 1, "money short of gas is not on step 2 of 4")
check(gas.needs != nil, "money short of gas does not say it waits on you")
check(gas.line.hasSuffix("step 2 of 4"), "its row does not count: \(gas.line)")
check(gas.line.hasPrefix(gas.needs ?? "?"), "its row leads with the step's name, not what it needs")
let failed = OnItsWay.atAddress(id: "a", title: "1 ETH", usd: nil, needsGas: false)
check(failed.current == 2 && failed.needs != nil, "a move that failed is not waiting on step 3")
let approval = OnItsWay.waitingApproval(id: "w", title: "1 ETH", usd: nil)
check(approval.current == 3 && approval.needs == nil && approval.steps == gas.steps, "approval is not the last step of the same trip, or it waits on you")
check(approval.line.hasPrefix(approval.steps[3]) && approval.line.hasSuffix("step 4 of 4"), "approval's row: \(approval.line)")
let railgun = OnItsWay.railgun(id: "r", title: "5 USDC", usd: 5)
check(railgun.steps.count == 2 && railgun.current == 1 && railgun.needs == nil, "Railgun's hour is not step 2 of 2")
let aztec = OnItsWay.aztec(id: "z", title: "5 USDC", usd: 5)
check(aztec.steps.count == 3 && aztec.current == 1 && aztec.needs == nil, "Aztec's carry is not step 2 of 3")
check(Set([gas.id, approval.id, railgun.id, aztec.id]).count == 4 && gas.id != "a", "two trips can share an id")
if failures > 0 { exit(1) }
SWIFT
run_way() { swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone "$1" "$TMP/way/main.swift" -o "$TMP/way/run" 2>"$TMP/way/err" || { head -20 "$TMP/way/err"; return 2; }; "$TMP/way/run" >/dev/null 2>&1; }
swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone "$WAY" "$TMP/way/main.swift" -o "$TMP/way/run" 2>"$TMP/way/err" || { head -20 "$TMP/way/err"; echo "✗ OnItsWay does not compile alone"; exit 1; }
"$TMP/way/run" || { echo "✗ On its way names the wrong step"; exit 1; }
wmutate() {
    local name="$1" perl_expr="$2"
    cp "$WAY" "$TMP/way-mut.swift"
    perl -0pi -e "$perl_expr" "$TMP/way-mut.swift"
    if cmp -s "$WAY" "$TMP/way-mut.swift"; then echo "✗ mutation did not apply: $name"; exit 1; fi
    if run_way "$TMP/way-mut.swift"; then echo "✗ SURVIVED  $name"; exit 1; fi
    echo "  ok   catches  $name"
}
wmutate "money short of gas reads as moving in" 's/current: needsGas \? 1 : 2/current: 2/'
wmutate "a row counts from zero" 's/step \\\(current \+ 1\) of/step \\(current) of/'
wmutate "a waiting step hides what it needs" 's/let step = needs \?\? steps\[current\]/let step = steps[current]/'
wmutate "approval waits on you" 's/steps: addressSteps, current: 3, needs: nil/steps: addressSteps, current: 3, needs: "Waiting"/'
# Send's From is the token now: the pad's sides are the
# token list and To, and the token list's Aztec pick carries the address.
use "$SENT" 'case .send: [.with, .to]' "Send's From is no longer the token list"
use "$SENT" 'goAztec(.send, recipient: AztecAddressText.isAztec(typed) ? typed.lowercased() : resolved?.address)' "From's private account drops the address already typed"
# ── 0xBow's relayer, in words (2026-11-28) ─────────────────────────────────
# Every refusal 0xBow's own site sorts (services/transfer-outcome.ts) is sorted
# here too, each said in plain words; the budget case never reads as a stale
# fee, which would re-prove three times for a quote that cannot cover it.
PMOVE=Casberi/Casberi/Model/PrivateMove.swift
mkdir -p "$TMP/refusal"
awk '/BEGIN RelayerRefusal/{f=1;next} /END RelayerRefusal/{f=0} f' "$PMOVE" > "$TMP/refusal/RelayerRefusal.swift"
cat > "$TMP/refusal/main.swift" <<'SWIFT'
import Foundation
var bad = 0
func is_(_ m: String, _ k: RelayerRefusal?, _ what: String) { if RelayerRefusal.kind(m) != k { print("✗ \(what): \(String(describing: RelayerRefusal.kind(m)))"); bad += 1 } }
is_(#"HTTP 400: : {"message":"PPRouter withdrawToUnderlying rejected: the quoted relay fee no longer covers the transaction cost (fee worth 375932092332894 wei; cost "#, .staleFee, "a fee the gas rose past is stale (the phone, 2026-11-27)")
is_(#"{"message":"RelaySwaps executeUnwrapped rejected: the quoted relay fee no longer covers the transaction cost (fee worth 1 wei; cost 2 wei = 3011116 gas × 1 wei/gas). This transaction needs 3011116 gas but the relayer prices it at 2300000 gas on this chain, so a new quote will not cover it until the relayer's gas budget is raised."}"#, .budgetShort, "a budget short of the gas is not a stale fee")
is_(#"HTTP 429: : {"statusCode":429,"message":"ThrottlerException: Too Many Requests"}"#, .busy, "a 429 is busy (the phone, 2026-11-27)")
is_("Nullifier 0xabc is already in-flight", .inFlight, "a nullifier in flight")
is_("Relayer temporarily unavailable on chain 1: the relayer's wallet cannot cover gas for RelaySwaps.", .outOfGas, "the relayer's own wallet out of gas")
is_("Relay failed: insufficient funds for gas * price + value", .outOfGas, "the relayer's node out of gas")
is_("insufficient funds for gas * price + value", nil, "your own wallet's gas is not the relayer's")
is_(#"PoolVault transact failed: The contract function "transact" reverted. (PoolVault_ProofContextMismatch)"#, .wouldRevert("ProofContextMismatch"), "a simulated revert names its reason")
is_(#"PoolVault transact failed: The contract function "transact" reverted. (PoolVault_InvalidASPRoot)"#, .staleRoot, "a moved approved set is its own case (0xBow #125)")
is_("execution reverted: 0xbc158616", .staleRoot, "a moved approved set by its selector")
is_("All configured relayers failed to quote: Fast Relay: timeout", .unreachable, "no relayer answered")
is_(#"HTTP 400: : {"message":"Relay fee (1539626277195903) exceeds withdrawal amount (797265942385579). Increase the withdrawal amount.","error":"Bad Request","statusCode":400}"#, .underFee, "an amount under its own fee is not silence")
is_(#"All configured relayers failed to quote: Fast Relay: Relay fee (2) exceeds withdrawal amount (1)."#, .underFee, "the same, behind the SDK's own words")
is_("something else entirely", nil, "an unknown answer keeps its own words")
let all: [RelayerRefusal] = [.busy, .budgetShort, .staleFee, .inFlight, .outOfGas, .staleRoot, .wouldRevert("X"), .wouldRevert(nil), .underFee, .unreachable]
// A refusal before anything went says so. An answer a second copy draws never
// does: the first copy may have gone, and its words say to wait.
for k in all {
    let w = RelayerRefusal.words(k), low = w.lowercased()
    let nothing = low.contains("nothing sent") || low.contains("nothing was sent")
    if nothing == k.answersACopy || w.contains("{") || w.hasSuffix("…") { print("✗ \(k) says: \(w)"); bad += 1 }
    if k.answersACopy, !(low.contains("on its way") && low.contains("wait for your balance")) || low.contains("retry") || low.contains("try again") { print("✗ \(k) may have gone, and says: \(w)"); bad += 1 }
}
if all.filter(\.answersACopy) != [.inFlight, .wouldRevert("X"), .wouldRevert(nil)] { print("✗ which answers a second copy draws: \(all.filter(\.answersACopy))"); bad += 1 }
exit(bad == 0 ? 0 : 1)
SWIFT
swiftc "$PWD/Casberi/Casberi/Model/Wide.swift" -Onone "$TMP/refusal/RelayerRefusal.swift" "$TMP/refusal/main.swift" -o "$TMP/refusal/run" 2>"$TMP/refusal/err" \
  || { head -20 "$TMP/refusal/err"; echo "✗ RelayerRefusal does not compile alone"; exit 1; }
"$TMP/refusal/run" || { echo "✗ a relayer refusal is sorted wrong or said unplainly"; exit 1; }
use "$PMOVE" 'RelayerRefusal.kind(f.message) == .budgetShort ? false' "a budget short of the gas re-proves as if the fee were stale"
use "Casberi/Casberi/Model/PrivateOnEthereum.swift" 'PrivateMove.staleRoot(f) && tries < 2' "a moved approved set is no longer proved again"
use "$PMOVE" 'let said = RelayerRefusal.kind(failure.message).map(RelayerRefusal.words)' "a relayer refusal is no longer said in words"
use "$ETH" 'return !kind.answersACopy' "a send whose second copy was refused counts as one that did not go"
use "Casberi/Casberi/Screens/MovePrivate.swift" 'ForEach([1, 8453, 4663].filter { move.link == nil || ClaimLink.name($0) != nil }, id: \.self) { chain in' "a claim link is offered a network it can't be claimed on"
# the fee fits what is held (the bundler's slow price when its fast one
# is short), in the preview before the hash and at the send; Max on ETH keeps the fee.
use "Casberi/Casberi/Model/YourAccountChain.swift" 'let fit = await fitted(op, on: net, ethOut: ethOut, held: held)' "the send no longer fits its fee to the ETH held"
use "Casberi/Casberi/Model/YourAccountChain.swift" 'let slow = price["slow"] as? [String: Any],' "the fee's floor is no longer the bundler's own slow quote"
use "Casberi/Casberi/Model/YourAccountChain+Preview.swift" 'let op = await fitted(built, on: net, ethOut: sentETH, held: paying)' "the preview no longer fits its fee before the hash is asked"
use "$SENT" 'if let p, maxLeavesFee(p) { return }' "Max on ETH no longer keeps the fee back"
echo "  ok   0xBow's relayer: every refusal sorted and said (busy, budget, stale fee, in flight, out of gas, would revert, under its fee, unreachable)"
echo "  ok   simplified: the whole menu A–Z, a sentence that takes no touch, a row for every choice, private doors in view, Aztec in its own ink, Pay the gas, Home's places, On its way step by step, the public address's networks"
echo "  ok   84 mutations"
