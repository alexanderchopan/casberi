#if DEBUG || TESTS
import SwiftUI
import UIKit

/// **THE PHONE TESTS (user, 2026-12-22: "a debug … build that is literally a
/// list of the checklist and the button to fire").** Every way Casberi moves
/// money that needs a person, one row each: a tap opens the real page with the
/// token, the amount and who it goes to filled in, and stops at the slip. What
/// pretend money can answer runs every night instead (`nightly`). Nothing here holds,
/// signs or sends: the hold and Face ID are the person's, as in the app.
///
/// Settings › Tests opens it, in DEBUG alone: neither TestFlight nor the App
/// Store has it (owner, 2026-12-27: "we don't need it in testflight").
/// `scripts/phone-tests.sh` puts a debug build on the phone, with
/// `PHONE_TESTS`: private money on Ethereum (a DEBUG build's is Sepolia),
/// iCloud sync off. `-phoneTests YES` opens the list at launch. The
/// checklist in words is `docs/specs/phone-test-checklist.md`.
@MainActor
@Observable
final class PhoneTests {
    static let shared = PhoneTests()
    private static let marksKey = "phoneTests.marks.v1"

    static var asked: Bool { UserDefaults.standard.bool(forKey: "phoneTests") }
    /// The list is up; put away, the Tests button stands until it is closed.
    var listed = true

    /// "3 of 30 passed", for the row in Settings: the ones to do.
    var fact: String { "\(Self.yours.filter { marks[$0.id]?.mark == .passed }.count) of \(Self.yours.count) passed" }

    // MARK: - What a page is filled with

    /// Read once by the page it was meant for, then gone, so Move opened by
    /// hand after a test is empty as ever.
    struct Fill: Equatable {
        var amount: String?
        /// Typed as this many dollars of whatever token the page picks.
        var dollars: Double?
        var token: String?
        var to: String?
        var link = false
        /// The network a private send arrives on, or a private deposit leaves.
        var chain: Int?
        /// A zk.money tag.
        var tag: String?
    }
    @ObservationIgnored private var fill: Fill?
    @ObservationIgnored private var asked: [String] = []

    /// The hold on screen now, as it reads and whether it can be held: what
    /// a walk writes down for each test. Its own hold takes it away again.
    @ObservationIgnored static var holdNow: (id: UUID, word: String, enabled: Bool)?
    /// The foot's word where there is no hold: the step the page still asks for.
    @ObservationIgnored static var footNow: (id: UUID, word: String)?

    static func take() -> Fill? {
        let f = shared.fill
        shared.fill = nil
        return f
    }

    static func plain(_ n: Double, places: Int = 6) -> String {
        var s = String(format: "%.\(places)f", locale: Locale(identifier: "en_US_POSIX"), n)
        while s.contains("."), s.hasSuffix("0") || s.hasSuffix(".") { s.removeLast() }
        return s
    }

    // MARK: - Marks

    enum Mark: String, Codable { case opened, passed, failed }
    struct Kept: Codable { var mark: Mark; var words: String?; var at: Date }
    private(set) var marks: [String: Kept] = {
        UserDefaults.standard.data(forKey: marksKey).flatMap { try? JSONDecoder().decode([String: Kept].self, from: $0) } ?? [:]
    }()

    func mark(_ id: String, _ mark: Mark?, _ words: String? = nil) {
        marks[id] = mark.map { Kept(mark: $0, words: words, at: .now) }
        guard let data = try? JSONEncoder().encode(marks) else { return }
        UserDefaults.standard.set(data, forKey: Self.marksKey)
        NSLog("phoneTests| %@ | %@ | %@", id, mark?.rawValue ?? "cleared", words ?? "-")
    }

    /// The test opened last, unless it has failed: a failure is told more than
    /// once, and the second telling is not the test before it.
    private static func latest(where fits: (Test) -> Bool) -> Test? {
        func kept(_ t: Test) -> Kept? { shared.marks[t.id] }
        let last = tests.filter { fits($0) && [.opened, .failed].contains(kept($0)?.mark) }
            .max { (kept($0)?.at ?? .distantPast) < (kept($1)?.at ?? .distantPast) }
        return last.flatMap { kept($0)?.mark == .opened ? $0 : nil }
    }

    /// What the app itself said about a move, set beside the test opened last
    /// on that place. A failure marks it; good news is only noted, because a
    /// test passes when the money is there, which the person looks at.
    static func heard(_ kind: NotifyKind, place: String, body: String) {
        let me = shared
        guard let test = latest(where: { $0.place == place }) else { return }
        let bad = kind == .moveFailed || kind == .moveReturned
        me.mark(test.id, bad ? .failed : .opened, body)
    }

    // MARK: - The address the tests send to

    private static let otherKey = "phoneTests.other"
    private(set) var pasted = UserDefaults.standard.string(forKey: otherKey)
    /// Your co-signer's address, or the one you pasted.
    var other: String? { pasted ?? YourAccountFacts.coSigners.first }

    func pasteOther() -> Bool {
        let text = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard PrivateMoney.isAddress(text) else { return false }
        pasted = text
        UserDefaults.standard.set(text, forKey: Self.otherKey)
        return true
    }

    // MARK: - The tests

    struct Test: Identifiable {
        let id: String
        let section: String
        var name: String
        /// What to do past the hold, or what it needs; nil when the hold is all.
        var note: String? = nil
        /// The place the app names when it says how a move went.
        var place = "Your account"
        /// Why it can't be opened now; nil when it can.
        var missing: @MainActor () -> String? = { nil }
        let open: @MainActor (ShellChrome) -> Void
    }

    private static func draft(_ keys: [String: String], _ ask: String) -> @MainActor (ShellChrome) -> Void {
        { chrome in shared.ask(keys); chrome.moveAsk = ask }
    }
    private static func filled(_ fill: Fill, _ raise: @escaping @MainActor (ShellChrome) -> Void) -> @MainActor (ShellChrome) -> Void {
        { chrome in shared.fill = fill; raise(chrome) }
    }
    /// Railgun's first hour, while it runs and nothing there can be spent: said
    /// before the page opens, so nobody waits on it. Not on pretend money.
    private static func railgunHour() -> (words: String, by: Date)? {
        guard !YourAccountOp.pretending, RailgunHoldings.shared.spendableShown.isEmpty,
              let w = RailgunHoldings.shared.waiting, let by = w.by, by > .now else { return nil }
        return (w.words, by)
    }

    private static let needsOther: @MainActor () -> String? = { shared.other == nil ? "Copy an address of yours, then tap Send to above" : nil }
    private static func toOther(_ draft: String, _ rest: String) -> @MainActor (ShellChrome) -> Void {
        { chrome in shared.ask(["moveSendDraft": "\(draft)|\(shared.other ?? "none")|\(rest)"]); chrome.moveAsk = "send" }
    }

    private static var least: PhoneTestLeast { .shared }
    /// An amount as it is typed and as the row says it: one figure, never two.
    private static func said(_ n: Double) -> String { plain(n, places: 6) }
    private static func dai(_ n: Double) -> String { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), n) }
    /// What Starfish takes right now, in front of what the row needs.
    private static func starfishFee(_ rest: String = "") -> String {
        guard let f = least.starfishFees else { return rest.isEmpty ? "Starfish's fee was not read" : rest }
        return "Starfish takes \(dai(f.out)) DAI now, on top" + (rest.isEmpty ? "" : ". " + rest)
    }
    private static var poolsFee: String {
        least.poolsFee.map { "The relayer takes about \(said(PhoneTestLeast.up($0, 5))) ETH of it now" } ?? "The relayer's fee comes out of it"
    }
    private static var savedTag: String? {
        ZkMoneyWire.savedTags(ContactBook.shared.all.map { ($0.id, $0.name) }, query: "").first.flatMap { ZkMoneyWire.tag($0.tag) }
    }

    /// A Starfish row closes while one of its fees is over $1, since a link must
    /// hold three of them; taking your own money back stays open.
    static var tests: [Test] {
        every.map { test in
            guard test.section == "Starfish", !["sf-back", "sf-force"].contains(test.id) else { return test }
            var held = test
            held.missing = { starfishDear ?? test.missing() }
            return held
        }
    }
    private static var starfishDear: String? {
        guard let f = least.starfishFees, max(f.in, f.out) > 1 else { return nil }
        return "Skip today: Starfish takes $\(dai(max(f.in, f.out))) a move. Opens when that is under $1"
    }

    /// Made on each reading, so the amounts follow `PhoneTestLeast`.
    private static var every: [Test] { [
        Test(id: "send-base", section: "Your account", name: "Send 0.10 USDC on Base", missing: needsOther, open: toOther("0.1", "USDC@Base")),
        Test(id: "send-eth", section: "Your account", name: "Send 0.00007 ETH on Ethereum", missing: needsOther, open: toOther("0.00007", "ETH@Ethereum")),
        Test(id: "swap", section: "Your account", name: "Swap 0.00007 ETH to USDC", open: draft(["moveSwapDraft": "0.00007|ETH|USDC"], "swap")),
        Test(id: "top-up", section: "Your account", name: "Swap 2 USDC to ETH on Base", note: "Base ETH for the rows below. It stays yours", open: draft(["moveSwapDraft": "2|USDC|ETH"], "swap")),
        Test(id: "swap-across", section: "Your account", name: "Swap \(said(least.across)) ETH to USDC on Ethereum", note: "All but the fee comes back as USDC. On less, Across's fee is over the 5% Casberi allows", open: draft(["moveSwapDraft": "\(said(least.across))|ETH|USDC@Ethereum"], "swap")),
        Test(id: "limit", section: "Your account", name: "Limit order, 0.10 USDC to ETH", note: "Cancel it afterwards from the order's row", place: "CoW Swap",
             open: draft(["moveSwapDraft": "0.1|USDC|ETH", "moveWhenDraft": "10%"], "swap")),
        Test(id: "sweep", section: "Your account", name: "Sweep tokens under $1", open: draft(["moveSweepDraft": "1@Base"], "swap")),

        Test(id: "send-robinhood", section: "Your account", name: "Send 0.00007 ETH on Robinhood", missing: needsOther, open: toOther("0.00007", "ETH@Robinhood")),

        Test(id: "sf-usdc", section: "Starfish", name: "Add \(dai(least.starfishIn)) USDC, held as DAI",
             note: least.starfishFees.map { "Pays \(dai($0.in)) DAI in, and one \(dai($0.out)) out. Every row below pays that again: add more here once, since each deposit pays too" } ?? "Every row below pays Starfish's fee", place: "Starfish",
             open: filled(Fill(amount: said(least.starfishIn))) { $0.moveStarfish = "USDC" }),
        Test(id: "sf-tac", section: "Starfish", name: "Add \(said(least.starfishTAC)) TAC of yours", note: "Enough for the fee each way. Then take it all back out from Starfish", place: "Starfish",
             open: filled(Fill(amount: said(least.starfishTAC))) { PrivateCompare.shared.starfish = true; $0.moveStarfish = "TAC" }),
        Test(id: "sf-eth", section: "Starfish", name: "Add 0.0005 ETH", note: "Its fee is about $0.25, so a dime would not cover it", place: "Starfish",
             open: filled(Fill(amount: "0.0005")) { $0.moveStarfish = "ETH" }),
        Test(id: "sf-buy", section: "Starfish", name: "Add 0.00007 wstETH, bought with ETH", place: "Starfish",
             open: filled(Fill(amount: "0.00007")) { $0.moveStarfish = "wstETH" }),
        Test(id: "sf-link", section: "Starfish", name: "Send \(dai(least.starfishLink)) DAI with a link", note: starfishFee("A link holds three fees at least. Take it back with the row below"), place: "Starfish",
             open: filled(Fill(amount: said(least.starfishLink), link: true)) { $0.moveStarfishOut = "DAI" }),
        Test(id: "sf-back", section: "Starfish", name: "Take back the newest link", note: "Make another link first if the last was claimed", place: "Starfish",
             missing: { TacitStarfish.shared.gifts.isEmpty ? "Send with a link first" : nil },
             open: { $0.moveStarfishLink = TacitStarfish.shared.gifts.map(\.n).max() }),
        Test(id: "sf-pay", section: "Starfish", name: "Send 0.10 DAI to a Starfish address", note: starfishFee(), place: "Starfish",
             missing: { AddressBook.shared.starfishAccounts.isEmpty ? "Save a Starfish address first" : nil },
             open: filled(Fill(amount: "0.1", to: "saved")) { $0.moveStarfishOut = "DAI" }),
        Test(id: "sf-name", section: "Starfish", name: "Send 0.10 DAI to a .wei name", note: starfishFee(), place: "Starfish",
             missing: { AddressBook.shared.starfishAccounts.contains { !$0.address.lowercased().hasPrefix("tacit2:") } ? nil : "Save a .wei, .gwei or .eth name first" },
             open: filled(Fill(amount: "0.1", to: "name")) { $0.moveStarfishOut = "DAI" }),
        Test(id: "sf-out", section: "Starfish", name: "Withdraw 0.10 DAI", note: starfishFee(), place: "Starfish",
             open: filled(Fill(amount: "0.1")) { $0.moveStarfishOut = "DAI" }),
        Test(id: "sf-out-as", section: "Starfish", name: "Withdraw \(said(least.starfishAs)) DAI as USDC", note: starfishFee("One hold; Tacit's relay swaps it on the way out"), place: "Starfish",
             open: filled(Fill(amount: said(least.starfishAs), token: "USDC")) { $0.moveStarfishOut = "DAI" }),
        Test(id: "sf-out-to", section: "Starfish", name: "Send 0.10 DAI to an Ethereum address", note: starfishFee("It leaves Starfish for the address"), place: "Starfish", missing: needsOther,
             open: filled(Fill(amount: "0.1", to: "other")) { $0.moveStarfishOut = "DAI" }),
        Test(id: "sf-in", section: "Starfish", name: "Get a DAI address, then pay it 4 DAI", note: "Its two fees are about $2, so a dime would not cover them", place: "Starfish",
             open: { $0.moveStarfishReceive = "DAI" }),
        Test(id: "sf-swap", section: "Starfish", name: "Swap \(said(least.starfishSwap)) DAI to ETH inside", note: starfishFee("On less, its relay refuses. One hold; close Casberi and it still lands. Finish shows only if Tacit's relay doesn't bring it in"), place: "Starfish",
             open: { shared.ask(["starfishSwapDraft": "ETH:\(said(least.starfishSwap))"]); $0.moveStarfishSwap = "DAI" }),
        Test(id: "sf-move", section: "Starfish", name: "Move TAC from Tacit to Starfish", note: "Two holds: send it, then Finish", place: "Starfish",
             open: { $0.moveStarfishMove = true }),
        Test(id: "sf-force", section: "Starfish", name: "Send a stuck one through Ethereum", place: "Starfish",
             missing: { stuck == nil ? "Only when a take-out has been stuck for hours" : nil },
             open: { $0.moveStarfishForce = stuck }),

        Test(id: "tide-in", section: "Tide Pool", name: "Put in \(said(least.tide)) ETH", note: "On less, its relay won't bring it back out: the tip may be a tenth of it at most. About a third goes in fees, the rest stays yours", place: "Tide Pool",
             open: filled(Fill(amount: said(least.tide))) { $0.moveTideIn = tidePool }),
        Test(id: "tide-out", section: "Tide Pool", name: "Take all of it back", place: "Tide Pool",
             missing: { TacitTide.shared.held.isEmpty ? "Put some in first" : nil },
             open: { $0.moveTideOut = TacitTide.shared.held.first?.slot }),

        Test(id: "tacit-in", section: "Tacit", name: "Make 1 TAC private", note: "Your co-signer signs", place: TacitAccount.name,
             open: filled(Fill(amount: "1")) { $0.moveTacitIn = true }),
        Test(id: "tacit-out", section: "Tacit", name: "Send 1 TAC back to public", place: TacitAccount.name,
             open: filled(Fill(amount: "1")) { $0.moveTacitOut = true }),
        Test(id: "tacit-pay", section: "Tacit", name: "Send 1 TAC to a Tacit address", place: TacitAccount.name,
             missing: { AddressBook.shared.tacitAccounts.isEmpty ? "Save a Tacit address first" : nil },
             open: { shared.fill = Fill(amount: "1"); shared.ask(["phoneTestTacit": "pay"]); $0.moveAsk = "send" }),
        Test(id: "tacit-swap", section: "Tacit", name: "Swap 0.00007 ETH to private TAC", place: TacitAccount.name,
             open: { shared.fill = Fill(amount: "0.00007"); shared.ask(["phoneTestTacit": "swap"]); $0.moveAsk = "swap" }),
        Test(id: "tacit-join", section: "Tacit", name: "Join a farm with 0.00007 ETH", note: "If Earn opens, pick a farm under Tacit", place: TacitAccount.name,
             // Filled where you already farm; else Earn opens and the farm is picked there.
             open: { chrome in
                 if TacitAccount.shared.reading?.farmed?.first != nil || farm != nil { shared.ask(["phoneTestTacit": "join"]) }
                 shared.fill = Fill(amount: "0.00007")
                 chrome.moveAsk = "earn"
             }),
        Test(id: "tacit-claim", section: "Tacit", name: "Claim what the farm earned", note: "Amount says What it earned. You stay in the farm", place: TacitAccount.name,
             missing: { (TacitAccount.shared.reading?.farmed?.first?.pendingTAC ?? 0) > 0 ? nil : "Join a farm first, and give it a day" },
             open: { farm($0, earned: true) }),
        Test(id: "tacit-leave", section: "Tacit", name: "Leave the farm", place: TacitAccount.name,
             missing: { TacitAccount.shared.reading?.farmed?.first == nil ? "Join a farm first" : nil },
             open: { farm($0, earned: false) }),

        // The pool's own least, read 2026-12-22: 0.004 ppETH and 10 ppUSDC
        // (`FreshAddress.assetConfig`). Past it, any amount moves.
        Test(id: "pools-eth", section: "Privacy Pools", name: "Move \(said(least.pools)) ETH in", note: "The pool takes no less. It stays yours, and pays for the rows below", place: "Privacy Pools",
             open: filled(Fill(amount: said(least.pools), token: "ETH")) { $0.movePrivately = .deposit }),
        Test(id: "pools-usdc", section: "Privacy Pools", name: "Move 10.20 USDC in", note: "The pool takes no less. Skip it if ETH went in", place: "Privacy Pools",
             open: filled(Fill(amount: "10.2", token: "USDC")) { $0.movePrivately = .deposit }),
        Test(id: "pools-base", section: "Privacy Pools", name: "Move \(said(least.poolsFromBase)) ETH in from Base", note: "The pool's least, and what Across keeps to carry it. One hold, on Base. Your first deposit has to come from Ethereum", place: "Privacy Pools",
             missing: { least.poolsFromBase > 0.007 ? "Skip today: with the bridge's fee this high it takes \(said(least.poolsFromBase)) ETH" : nil },
             open: filled(Fill(amount: said(least.poolsFromBase), token: "ETH", chain: YourAccountOp.base.chainId)) { $0.movePrivately = .deposit }),
        Test(id: "pools-link", section: "Privacy Pools", name: "Send \(said(least.poolsLink)) ETH with a claim link", note: "$5: a link holds no less. Take it back from Home and it is yours again", place: "Privacy Pools",
             open: filled(Fill(amount: said(least.poolsLink), token: "ETH", link: true)) { $0.movePrivately = .send }),
        Test(id: "pools-send", section: "Privacy Pools", name: "Send \(said(least.poolsOut)) ETH out", note: poolsFee, place: "Privacy Pools", missing: needsOther,
             open: { shared.fill = Fill(amount: said(least.poolsOut), token: "ETH", to: shared.other); $0.movePrivately = .send }),
        Test(id: "pools-swap", section: "Privacy Pools", name: "Swap \(said(least.poolsSwap)) ETH to USDC inside", note: poolsFee, place: "Privacy Pools",
             open: { shared.ask(["poolsSwapDraft": "USDC:\(said(least.poolsSwap))"]); $0.movePoolsSwap = "ETH" }),

        Test(id: "pools-away", section: "Privacy Pools", name: "Send \(said(least.poolsAway)) ETH to Base", note: "Two steps on Ethereum, then Across brings it. Its fees come out of it", place: "Privacy Pools", missing: needsOther,
             open: { shared.fill = Fill(amount: said(least.poolsAway), token: "ETH", to: shared.other, chain: YourAccountOp.base.chainId); $0.movePrivately = .send }),
        Test(id: "pools-tag", section: "Privacy Pools", name: "Pay a zk.money tag 0.10 USDC", note: "Needs USDC in Privacy Pools. Not undone: it goes to the first tag in Contacts", place: "Privacy Pools",
             missing: { savedTag == nil ? "Save a zk.money tag first" : nil },
             open: { shared.fill = Fill(amount: "0.1", token: "USDC", tag: savedTag); $0.movePrivately = .send }),

        // In ETH: any token a broadcaster doesn't take brings $10 of ETH along.
        Test(id: "rail-in", section: "Railgun", name: "Move about $\(said(least.railgun)) of ETH in", note: "Pays for the rows below: each pays a broadcaster's fee, which follows Ethereum's gas", place: "Railgun",
             open: filled(Fill(dollars: least.railgun)) { $0.moveRailgun = .init(contract: RailgunRouting.eth, takeBack: false) }),
        Test(id: "rail-send", section: "Railgun", name: "Send about $0.10 out", place: "Railgun", missing: { railgunHour()?.words ?? needsOther() },
             open: { shared.fill = Fill(dollars: 0.1); $0.moveRailgun = .init(contract: nil, takeBack: true, recipient: shared.other) }),
        Test(id: "rail-pay", section: "Railgun", name: "Send about $0.10 to a Railgun address", place: "Railgun",
             missing: { AddressBook.shared.railgunAccounts.isEmpty ? "Save a Railgun address first" : nil },
             open: { shared.fill = Fill(dollars: 0.1); $0.moveRailgun = .init(contract: nil, takeBack: true, recipient: AddressBook.shared.railgunAccounts.first?.address) }),
        Test(id: "rail-swap", section: "Railgun", name: "Swap about $0.10 inside", note: "Pick what to buy", place: "Railgun", missing: { railgunHour()?.words },
             open: filled(Fill(dollars: 0.1)) { $0.moveRailgun = .init(contract: nil, takeBack: true, swap: true) }),
        Test(id: "rail-back", section: "Railgun", name: "Take about $0.10 back", place: "Railgun", missing: { railgunHour()?.words },
             open: filled(Fill(dollars: 0.1)) { $0.moveRailgun = .init(contract: nil, takeBack: true) }),

        Test(id: "aztec-in", section: "Aztec", name: "Move 0.16 USDC in", note: "Pays for the two rows below", place: "Aztec",
             open: filled(Fill(amount: "0.16", token: "USDC")) { $0.moveAztec = .deposit }),
        Test(id: "aztec-out", section: "Aztec", name: "Send 0.10 USDC out to Ethereum", note: "Then claim it when it says it's ready", place: "Aztec", missing: needsOther,
             open: { shared.fill = Fill(amount: "0.1", token: "USDC", to: shared.other); $0.moveAztec = .send }),

        Test(id: "aztec-pay", section: "Aztec", name: "Send 0.05 USDC to an Aztec address", place: "Aztec",
             missing: { AddressBook.shared.aztecAccounts.isEmpty ? "Save an Aztec address first" : nil },
             open: { shared.fill = Fill(amount: "0.05", token: "USDC", to: AddressBook.shared.aztecAccounts.first?.address); $0.moveAztec = .send }),

        Test(id: "lend", section: "Earn", name: "Deposit 0.10 USDC on Base", place: "Aave",
             open: { shared.ask(["moveLendAmount": "0.1"]); LendMove.opening = (YourAccountOp.base.chainId, "USDC"); $0.moveLend = .lend }),
        Test(id: "lend-back", section: "Earn", name: "Withdraw 0.05 USDC", place: "Aave",
             open: { shared.ask(["moveLendAmount": "0.05"]); LendMove.opening = (YourAccountOp.base.chainId, "USDC"); $0.moveLend = .takeBack }),

        Test(id: "olla", section: "Earn", name: "Stake 200 AZTEC", place: "Olla",
             open: { shared.ask(["moveLendAmount": "200"]); LendMove.opening = (YourAccountOp.ethereum.chainId, "AZTEC"); $0.moveLend = .lend }),
        Test(id: "olla-back", section: "Earn", name: "Ask 150 AZTEC back", place: "Olla",
             open: { shared.ask(["moveLendAmount": "150"]); LendMove.opening = (YourAccountOp.ethereum.chainId, "AZTEC"); $0.moveLend = .takeBack }),

        Test(id: "olla-claim", section: "Earn", name: "Claim the AZTEC Olla released", note: "No amount: it pays out all that is ready", place: "Olla",
             missing: { LendMove.holdings.ollaReady.isEmpty ? "Ask some back from Olla first, then wait about a day" : nil },
             open: { LendMove.opening = (YourAccountOp.ethereum.chainId, "AZTEC"); $0.moveLend = .takeBack }),

        Test(id: "handle", section: "Other people, can't be undone", name: "Send to a payment app", note: "You choose who and how much. Cancel it from its row to test that too", place: "Peer",
             open: draft(["peerSendTo": "open"], "send")),
        Test(id: "gift-card", section: "Other people, can't be undone", name: "Buy a gift card", note: "You choose which", place: "Bitrefill",
             open: { $0.moveAsk = "buy" }),
    ] }

    /// The farm a run joins where none is held: a person picks their own in Earn.
    static var farm: String? {
        #if DEBUG && targetEnvironment(simulator)
        guard runs else { return nil }
        return TacitAccount.shared.reading?.farmed?.first?.lpAsset ?? TacitAccount.shared.farms?.pools.first { $0.pair.contains("ETH") }?.lpAsset
        #else
        return nil
        #endif
    }
    /// TAC/ETH, the Tide Pool's first pair.
    private static var tidePool: Int? { TacitTide.pools.first?.slot }
    private static var stuck: String? { TacitStarfish.shared.moves.first { TacitStarfish.shared.canForce($0) }?.id }

    /// **WHAT THE NIGHTLY ANSWERS IS NOT ASKED OF A PERSON (owner,
    /// 2026-12-27: "all the ones you can already do yourself should be in the
    /// nightly not the debug").** `scripts/money-forks-check.sh` moves pretend
    /// money through each of these; its self-test holds the two lists together.
    /// They stay tests, because that run opens them by id. A way in the nightly
    /// also covers is still listed where the row under it spends what it put in.
    static let nightly: Set<String> = ["send-base", "send-eth", "swap", "sweep", "lend", "lend-back", "olla", "olla-back", "pools-usdc",
                                       "sf-eth", "sf-buy", "sf-in"]

    /// The ways into Tacit's first pool are only rehearsed while Casberi
    /// doesn't offer them: nobody puts real money where Tacit takes no more.
    static var yours: [Test] { tests.filter {
        !nightly.contains($0.id) && (TacitFirstPool.takesDeposits || !["tacit-swap", "tacit-in"].contains($0.id))
    } }

    /// The order that needs the least money at once: a place is filled before
    /// the rows that spend from it, and Tide Pool gives its ETH back before
    /// Railgun asks for some. Privacy Pools is filled early, because what goes
    /// in takes a while to be ready.
    static let order = ["top-up", "swap-across", "limit", "pools-eth", "aztec-in", "aztec-out", "aztec-pay", "tide-in", "tide-out",
                        "pools-link", "pools-send", "pools-swap", "pools-away", "rail-in", "rail-send", "rail-pay", "rail-swap", "rail-back"]

    static var sections: [(String, [Test])] {
        let all = yours
        let steps = order.compactMap { id in all.first { $0.id == id } }.enumerated().map { i, test in
            var step = test
            // Its section's heading is gone, so the row says the place.
            step.name = "\(i + 1). " + (test.section == "Your account" ? "" : "\(test.section): ") + test.name
            return step
        }
        return all.filter { !order.contains($0.id) }.reduce(into: [("In this order", steps)]) { out, t in
            let title = "Not today: \(t.section)"
            if out.last?.0 == title { out[out.count - 1].1.append(t) } else { out.append((title, [t])) }
        }
    }

    // MARK: - Opening one

    /// The draft hooks' own keys, set as if given at launch: this launch
    /// only, never written down.
    /// The farm's page, on all of it or on what it earned, with the receipt of
    /// the test before put away.
    private static func farm(_ chrome: ShellChrome, earned: Bool) {
        if TacitFarmOut.shared.step == .done { TacitFarmOut.shared.finish() }
        if earned { shared.ask(["phoneTestFarm": "earned"]) }
        chrome.moveTacitFarm = TacitAccount.shared.reading?.farmed?.first?.lpAsset
    }

    private func ask(_ keys: [String: String]) {
        let d = UserDefaults.standard
        var args = d.volatileDomain(forName: UserDefaults.argumentDomain)
        for (k, v) in keys { args[k] = v }
        asked = Array(keys.keys)
        d.setVolatileDomain(args, forName: UserDefaults.argumentDomain)
    }

    private func forget() {
        fill = nil
        guard !asked.isEmpty else { return }
        let d = UserDefaults.standard
        var args = d.volatileDomain(forName: UserDefaults.argumentDomain)
        for k in asked { args[k] = nil }
        asked = []
        d.setVolatileDomain(args, forName: UserDefaults.argumentDomain)
    }

    func open(_ test: Test, in chrome: ShellChrome) {
        guard test.missing() == nil else { return }
        Task { @MainActor in
            if chrome.moveTray {
                chrome.moveTray = false
                try? await Task.sleep(for: .milliseconds(900))
            }
            forget()
            chrome.moveDraft = nil
            test.open(chrome)
            chrome.moveTall = true
            chrome.moveTray = true
            mark(test.id, .opened)
            // Put away with its page, so the next Move opens empty.
            while chrome.moveTray { try? await Task.sleep(for: .milliseconds(300)) }
            forget()
        }
    }
}

extension PhoneTests {
    /// `-phoneTestsWalk <seconds>`: every test opened in turn for that long,
    /// its id written to `tmp/phone-test.txt`, to photograph each filled page.
    func walk(in chrome: ShellChrome) async {
        let wait = UserDefaults.standard.double(forKey: "phoneTestsWalk")
        guard wait > 0 else { return }
        listed = false
        // `-phoneTestsWalkAfter <s>`: what the account holds is read first,
        // and a page fills only once it is in (79 s on a first open).
        let after = UserDefaults.standard.double(forKey: "phoneTestsWalkAfter")
        try? await Task.sleep(for: .seconds(after > 0 ? after : 4))
        // `-phoneTestsWalkReady YES`: a page that reaches a slip it could
        // hold is left then, the rest get the whole wait.
        let leaveReady = UserDefaults.standard.bool(forKey: "phoneTestsWalkReady")
        let file = URL.temporaryDirectory.appending(path: "phone-test.txt")
        let slips = URL.temporaryDirectory.appending(path: "phone-test-slips.txt")
        var said: [String] = []
        for _ in 0..<6 where PhoneTestLeast.shared.unread?.isEmpty != true {
            await PhoneTestLeast.shared.read()
            if PhoneTestLeast.shared.unread?.isEmpty == false { try? await Task.sleep(for: .seconds(8)) }
        }
        // `-phoneTestsWalkOnly pools-base,pools-away`: these alone.
        let only = UserDefaults.standard.string(forKey: "phoneTestsWalkOnly")?.split(separator: ",").map(String.init)
        for test in Self.tests where only?.contains(test.id) != false {
            // The page before takes its words with it; none is read twice.
            Self.holdNow = nil
            Self.footNow = nil
            open(test, in: chrome)
            if leaveReady, test.missing() == nil {
                let until = Date.now.addingTimeInterval(wait)
                try? await Task.sleep(for: .seconds(3))
                while Date.now < until, Self.holdNow?.enabled != true { try? await Task.sleep(for: .milliseconds(500)) }
                try? await Task.sleep(for: .seconds(1))
            } else {
                try? await Task.sleep(for: .seconds(test.missing() == nil ? wait : 1))
            }
            try? (test.id + (test.missing().map { "|" + $0 } ?? "")).write(to: file, atomically: true, encoding: .utf8)
            // How far the page got with nobody holding: `ready` is a slip
            // that could be held, `waiting` one that could not, `asks` a
            // page still asking for a step, `none` a page with no foot word
            // at all (`scripts/money-dry-run.sh`).
            let slip = Self.holdNow
            let state = test.missing().map { _ in "missing" } ?? slip.map { $0.enabled ? "ready" : "waiting" }
                ?? Self.footNow.map { _ in "asks" } ?? "none"
            said.append([test.id, state, test.missing() ?? slip?.word ?? Self.footNow?.word ?? "-"].joined(separator: "\t"))
            try? said.joined(separator: "\n").write(to: slips, atomically: true, encoding: .utf8)
            try? await Task.sleep(for: .seconds(1.5))
        }
        try? "done".write(to: file, atomically: true, encoding: .utf8)
    }
}

#if DEBUG && targetEnvironment(simulator)
/// **THE PRETEND-MONEY RUN (user, 2026-12-22: "can they be part of the
/// nightly?").** `-moneyForksRun YES` beside `-moneyForks YES`: the app opens
/// the test named in `tmp/fork-next.txt` and holds it once by itself. Only on
/// a simulator, and only while Base and Ethereum are this Mac's own copies.
/// `scripts/money-forks-check.sh` names the tests and reads the copies to see
/// that the money moved.
extension PhoneTests {
    static var runs: Bool {
        if YourAccountOp.pretending { return UserDefaults.standard.bool(forKey: "moneyForksRun") }
        return realRun
    }

    /// **THE REAL-MONEY RUN (user, 2026-12-23: "figure out a way to do
    /// testing that doesn't require me to manually do all those").**
    /// `-moneyRealRun YES` holds on the real networks, for one account only:
    /// the throwaway test account, whose keys live in the simulator "Casberi
    /// Test Money" and nowhere else. Any other account, and any phone, is
    /// refused, whatever it is launched with (`scripts/money-real-run.sh`).
    static let testAccount = "0x23cd62DA9098cA5C53f28Fe5168d42f9eA5E529a"
    static var realRun: Bool {
        UserDefaults.standard.bool(forKey: "moneyRealRun")
            && YourAccountKey.address?.caseInsensitiveCompare(testAccount) == .orderedSame
    }
    private static var mayHold = false

    /// True once for each test opened by the run.
    static func takeHold() -> Bool {
        defer { mayHold = false }
        return runs && mayHold
    }

    /// A page's own steps ended: said for the moves no notice speaks of. Only
    /// once this test's own hold is made: the page before it may still say Done.
    static func rehearsed(_ failure: String?) {
        guard runs, !mayHold, let test = latest(where: { _ in true }) else { return }
        shared.mark(test.id, failure == nil ? .opened : .failed, failure ?? "page finished")
    }

    /// The words a run taps on its way to the hold.
    static func taps(_ word: String) -> Bool {
        ["Review", "Start", "Get the address"].contains(word) && mayHold
    }

    func forkRun(in chrome: ShellChrome) async {
        guard Self.runs else { return }
        listed = false
        if MoneyRehearsal.isOn { await MoneyRehearsal.shared.begin() }
        // A token the Wallet's reading can't know the copy holds, for Sweep.
        if YourAccountOp.pretending { YourAccountTokens.remember(.init(symbol: "DAI", decimals: 18, contract: "0x50c5725949A6F0c72E6C4a641F24049A917DB0Cb"),
                                   on: YourAccountOp.base) }
        let file = URL.temporaryDirectory.appending(path: "fork-next.txt")
        // What the page up now asks for, for a run that is waiting on it.
        let stands = URL.temporaryDirectory.appending(path: "fork-stands.txt")
        while !Task.isCancelled {
            let asked = (try? String(contentsOf: file, encoding: .utf8))?.split(whereSeparator: \.isWhitespace).map(String.init) ?? []
            if asked.first == "stop" {
                // Given up on: a page that is ready a moment later is not held.
                Self.mayHold = false
                chrome.moveTray = false
                try? FileManager.default.removeItem(at: file)
                NSLog("forkRun| stopped")
            } else if let id = asked.first, Self.tests.contains(where: { $0.id == id }) {
                try? FileManager.default.removeItem(at: file)
                // Tor can take a minute to find its way after a launch.
                for _ in 0..<12 where Self.realRun && PhoneTestLeast.shared.unread?.isEmpty != true {
                    await PhoneTestLeast.shared.read()
                    if PhoneTestLeast.shared.unread?.isEmpty != true { try? await Task.sleep(for: .seconds(8)) }
                }
                if Self.realRun { await PhoneTestLeast.shared.read() }
                // `<id> <address>`: where this one sends.
                if asked.count > 1, PrivateMoney.isAddress(asked[1]) { pasted = asked[1] }
                await TestCoSigner.ready(for: id)
                // Given up on while that was read: what was asked since comes first.
                if FileManager.default.fileExists(atPath: file.path) { continue }
                if ["rail-send", "rail-swap", "rail-back"].contains(id), Self.realRun {
                    if let hour = Self.railgunHour() {
                        NSLog("forkRun| %@ until: %d", id, Int(hour.by.timeIntervalSince1970))
                    } else if RailgunHoldings.shared.spendableShown.isEmpty {
                        // The page reads what is known as it opens, and the last
                        // reading was made inside the hour.
                        await RailgunHoldings.shared.refresh(force: true)
                    }
                }
                if let test = Self.tests.first(where: { $0.id == id }) {
                    let why = test.missing() ?? (Self.realRun ? PhoneTestLeast.shared.refusal(id) : nil)
                    NSLog("forkRun| %@ %@", id, why.map { "missing: " + $0 } ?? "opened")
                    if why == nil {
                        Self.holdNow = nil
                        Self.footNow = nil
                        Self.mayHold = true
                        open(test, in: chrome)
                    }
                }
            }
            try? (Self.holdNow?.word ?? Self.footNow?.word ?? "-").write(to: stands, atomically: true, encoding: .utf8)
            try? await Task.sleep(for: .milliseconds(500))
        }
    }
}
#endif

/// The list, and the button back to it while you test, in a window of their
/// own above every sheet; touches elsewhere pass through. Close ends both.
@MainActor
enum PhoneTestsWindow {
    private static var window: Pass?

    static func show(in chrome: ShellChrome, on given: UIWindowScene? = nil) {
        PhoneTests.shared.listed = true
        guard window == nil else { return }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = given ?? scenes.first(where: { $0.activationState == .foregroundActive }) else { return }
        let w = Pass(windowScene: scene)
        let host = UIHostingController(rootView: PhoneTestsLayer(chrome: chrome) { [weak w] rect in w?.live = rect })
        host.view.backgroundColor = .clear
        w.backgroundColor = .clear
        w.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.alert.rawValue - 2)
        w.rootViewController = host
        w.isHidden = false
        window = w
    }

    static func close() {
        window?.isHidden = true
        window = nil
    }

    final class Pass: UIWindow {
        /// Where a touch is ours: the button, or everything while the list is up.
        var live: CGRect = .zero
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            live.contains(point) ? super.hitTest(point, with: event) : nil
        }
    }
}

private struct PhoneTestsLayer: View {
    let chrome: ShellChrome
    let live: (CGRect) -> Void
    @State private var note: String?
    private var tests: PhoneTests { .shared }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            if tests.listed { list } else { button }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .task { await tests.walk(in: chrome) }
        #if DEBUG && targetEnvironment(simulator)
        .task { await tests.forkRun(in: chrome) }
        #endif
    }

    private var button: some View {
        Button { tests.listed = true } label: {
            Chip(text: "Tests", selected: true)
        }
        .buttonStyle(PressSpring())
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { live($0) }
        .padding(.leading, DS.Space.s4)
    }

    private var list: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: DS.Space.s2) {
                HStack {
                    Text(verbatim: "Tests").dsText(.heading34).foregroundStyle(DS.textPrimary)
                    Spacer()
                    Button { PhoneTestsWindow.close() } label: {
                        Text(verbatim: "Close").dsText(.body20).foregroundStyle(DS.moveInk).padding(DS.Space.s2)
                    }
                    .buttonStyle(RowPress())
                }
                Button {
                    note = tests.pasteOther() ? "Tests now send there" : "Copy an address of yours first"
                } label: {
                    row("Send to", note ?? "Tap to use the address you copied", trailing: tests.other.map { AddressTail.short($0) } ?? "None")
                }
                .buttonStyle(RowPress())
                Text(verbatim: PhoneTestLeast.shared.words).dsText(.label15).foregroundStyle(DS.textSecondary)
                ForEach(PhoneTests.sections, id: \.0) { section, rows in
                    Text(verbatim: section).dsText(.label15).foregroundStyle(DS.textSecondary)
                        .padding(.top, DS.Space.s4)
                    ForEach(rows) { test in line(test) }
                }
            }
            .padding(.horizontal, DS.Space.s4)
            .padding(.bottom, DS.Space.s6)
        }
        .background(DSPageBackground().ignoresSafeArea())
        .onAppear { live(.infinite) }
        .task { await PhoneTestLeast.shared.keepReading() }
    }

    private func line(_ test: PhoneTests.Test) -> some View {
        let missing = test.missing()
        let kept = tests.marks[test.id]
        let state = switch kept?.mark {
            case .opened: "Opened"
            case .passed: "Passed"
            case .failed: "Failed"
            case nil: "Try"
        }
        let ink: Color = switch kept?.mark {
            case .passed: DS.confirmInk
            case .failed: DS.destructiveInk
            default: missing == nil ? DS.textPrimary : DS.textTertiary
        }
        return Button {
            guard missing == nil else { return }
            tests.listed = false
            tests.open(test, in: chrome)
        } label: {
            row(test.name, missing ?? kept?.words ?? test.note, trailing: state, ink: ink)
        }
        .buttonStyle(RowPress())
        .contextMenu {
            Button { tests.mark(test.id, .passed) } label: { Text(verbatim: "Passed") }
            Button { tests.mark(test.id, .failed) } label: { Text(verbatim: "Failed") }
            Button { tests.mark(test.id, nil) } label: { Text(verbatim: "Not tried") }
        }
    }

    private func row(_ name: String, _ sub: String?, trailing: String, ink: Color = DS.textPrimary) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name).dsText(.body20).foregroundStyle(DS.textPrimary)
                if let sub { Text(verbatim: sub).dsText(.label15).foregroundStyle(DS.textSecondary) }
            }
            Spacer(minLength: 0)
            Text(verbatim: trailing).dsText(.body20).foregroundStyle(ink)
        }
        .padding(.vertical, DS.Space.s2)
        .contentShape(Rectangle())
    }
}
#endif
