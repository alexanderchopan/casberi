import SwiftData
import SwiftUI

/// **SEND, PRIVATELY (user: "why is Private a verb? it should be a
/// switch on send").** Private is never a verb. Send carries it two ways:
///
/// - **Into your private balance**: "Your private balance" is a recipient,
///   the first in Send's list. The sentence reads
///
///       Send 0.001 ETH
///       to your private balance
///       on Sepolia.
///
///   and the act runs the deposit (Face ID, the keystore the first time, the
///   proof, the send), then waits for 0xBow's approval. No switch here:
///   private to private is not a move.
/// - **From your private balance**: the Private switch under any other
///   recipient's sentence (`MovePrivateSwitch`), off by default and never
///   remembered on. On, the sentence names the source,
///
///       Send 0.001 ETH
///       from your private balance
///       to ...a3f1 on Sepolia.
///
///   the amounts are what the APPROVED private balance holds, the foot says
///   the relayer's fee and about how long, and the act proves a withdrawal on
///   the phone and hands it to 0xBow's relayer, which posts it.
///
/// Both in Move's anatomy: the verbs on their own line (`head`, Move's own,
/// Send bright), the sentence at its one size (`MoveFlow`), a pink word's
/// choices in the glass box under it, one grey line, and the act at the
/// foot's trailing edge, saying each stage as Move's does. Sepolia only,
/// DEBUG builds only: the sender is the DEBUG testnet sender
/// (`PrivacyTestnetSender`) until your account sends. Addresses by their
/// tail (`YourAccount.short`).
struct MovePrivateSentence<Head: View>: View {
    /// Held by whoever draws the sentence, so Move's verbs can wait on it.
    let move: PrivateMove
    var inTray = false
    /// Leaves the private sentence: the switch turned off, or the recipient
    /// word tapped to pick someone else.
    var leave: (MovePrivateLeave) -> Void = { _ in }
    @ViewBuilder let head: () -> Head

    @State private var open: Blank?
    /// What this page has asked, for Back (`MoveStepTrail`).
    @State private var trail = MoveStepTrail<Blank>()
    @State private var copied = false
    @State private var typed = ""
    /// The amount typed in dollars: the figure on the keys, the
    /// token's amount worked out from today's price.
    @State private var inDollars = false
    @State private var dollars = ""
    /// How hidden a send from this money is; nil where nothing was read.
    @State private var hidden: HiddenWords?
    #if DEBUG
    @State private var hiddenPreview = false
    /// `-privateCoverSample`'s walk: 0 the review, 1 the proof, 2 proven.
    @State private var coverSample = 0
    #endif
    @Environment(\.openURL) private var openURL
    @Environment(\.modelContext) private var context
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Done folds the page into Activity (`MoveDone`).
    @State private var folding = false

    /// What stands against the address it pays.
    @State private var check = MoveSendCheck()

    enum Blank { case amount, recipient, network, token }

    /// The address this send pays, to look up: never yours, a claim link's
    /// (made here) or a tag's (new by design).
    private var payee: String? {
        guard move.mode == .send, move.tag == nil, move.link == nil, let to = move.recipient,
              PrivateMoney.isAddress(to), !PrivateMove.isYours(to) else { return nil }
        return to
    }

    private var store: PrivateMoneyStore { .shared }

    var body: some View {
        // **A RECEIPT, AS EVERY VERB'S.**
        deck
        .moveSendCheck(payee, into: $check)
        // The deck opens on what is missing once read (as Earn's).
        .onChange(of: move.stage == .ready, initial: true) { _, on in
            guard on, open == nil else { return }
            if move.mode == .send, move.recipient == nil, move.tag == nil {
                withAnimation(DS.Motion.standard) { open = .recipient }
            }
            // Moving in, the keys, with Max on them, as Aztec's and Railgun's.
            if move.mode == .deposit, move.amount.isEmpty {
                withAnimation(DS.Motion.standard) { open = .amount }
            }
        }
        // What Across keeps, once an amount stands.
        .task(id: open == nil && move.stage == .ready ? move.crossingKey : nil) {
            guard open == nil, move.crossingKey != nil else { return }
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await move.readCrossing()
        }
        // **THE ACCOUNT OPENS WHILE YOU TYPE (2026-11-27):** sending from
        // Privacy Pools on Ethereum, the engine opens and reads now, so Hold
        // to send asks Face ID and proves at once (`PrivateOnEthereum.prewarm`).
        .task(id: move.mode == .send && move.onEthereum && move.stage == .ready) {
            guard move.mode == .send, move.onEthereum, move.stage == .ready, !DemoMode.isActive else { return }
            await PrivateOnEthereum.prewarm()
        }
        // Send opens whole: its rows and sentence clip in the short sheet.
        .onAppear {
            chrome.moveTall = true
            move.watcher = nil
        }
        // **FACE ID GIVEN, THE SHEET STEPS ASIDE (2026-11-27, user:
        // "shouldn't it have turned into a banner?").** The send goes on
        // under the toast; nothing on the sheet waits on you.
        .onChange(of: move.stage) { was, now in
            // Making money private stays to its end, which is worth seeing;
            // put away by hand it goes on behind, as below.
            // A move in may be proving by the time this is drawn.
            let past: [PrivateMove.Stage] = move.mode == .send ? [.preparing] : [.preparing, .proving, .sending]
            if inTray, moment == nil, was == .opening, past.contains(now), stepAside() {
                chrome.moveTray = false
            }
        }
        // Closed on a send still going: the toast says each step and the
        // row lands without the sheet (2026-11-27).
        .onDisappear {
            guard move.acting else { return }
            // Closed by hand before Face ID was done: behind the sheet too.
            stepAside()
            let chrome = chrome, context = context
            move.watcher = { m in MovePrivateToast.say(m, chrome: chrome, context: context) }
            MovePrivateToast.say(move, chrome: chrome, context: context)
        }
        // A word's choices make the sheet whole, and it stays whole.
        .onChange(of: open) { _, now in if now != nil { chrome.moveTall = true } }
        .onChange(of: open, initial: true) { _, now in trail.opened(now) }
        .onChange(of: chrome.moveTall) { _, tall in
            if !tall, open != nil { withAnimation(DS.Motion.standard) { open = nil } }
        }
        // How hidden the money is, read off the main body.
        .task {
            await PoolHistory.refresh()
            hidden = hiddenWords()
        }
        .task(id: hiddenKey) { hidden = hiddenWords() }
        #if DEBUG
        .task {
            guard let raw = UserDefaults.standard.string(forKey: "privateCoverSample"), !raw.isEmpty else { return }
            while !Task.isCancelled {
                coverSample = 0
                try? await Task.sleep(for: .seconds(2))
                coverSample = 1
                NSLog("[Casberi] privateCover: %@ proving", raw)
                try? await Task.sleep(for: .seconds(5))
                coverSample = 2
                NSLog("[Casberi] privateCover: %@ proven", raw)
                try? await Task.sleep(for: .seconds(4))
            }
        }
        #endif
        .task(id: "\(move.mode)|\(move.sourceChain)") {
            move.context = context
            move.pickUpResume()
            await move.read()
            hidden = hiddenWords()
            #if DEBUG
            if let amount = UserDefaults.standard.string(forKey: "movePrivateAmount"), move.choices.contains(amount) {
                move.amount = amount
            }
            if move.mode == .send, move.recipient == nil,
               let to = UserDefaults.standard.string(forKey: "movePrivateTo"), PrivateMoney.isAddress(to) {
                move.recipient = to
                await move.checkRecipient()
            }
            // `-movePrivateTo link` pays a new claim link, `-movePrivateToken USDC` in USDC.
            if move.mode == .send, move.link == nil, UserDefaults.standard.string(forKey: "movePrivateTo") == "link" {
                try? move.payLink()
                if let token = UserDefaults.standard.string(forKey: "movePrivateToken") { move.pick(move.amount, of: token) }
                NSLog("[Casberi] movePrivate: link %@", move.symbol)
            }
            #endif
            // A route's part, in the token the page opened on.
            if move.mode == .deposit, let part = RouteDesk.shared.take(.pools, symbol: move.symbol) {
                move.pick(part, of: move.symbol)
                open = nil
            }
            #if DEBUG || TESTS
            if let f = PhoneTests.take(), let a = f.amount, let t = f.token {
                // The network first: picking one empties the amount.
                if move.mode == .deposit, f.chain == YourAccountOp.base.chainId { move.origin = YourAccountOp.base }
                if let tag = f.tag { move.pay(tag: tag) } else if f.link { try? move.payLink() } else if let to = f.to { move.recipient = to; await move.checkRecipient() }
                if move.mode == .send, let chain = f.chain { move.destination = chain }
                move.pick(a, of: t)
                open = nil
            }
            #endif
            #if DEBUG
            NSLog("[Casberi] movePrivate: %@ %@", move.mode == .send ? "send" : "deposit", String(describing: move.stage))
            if UserDefaults.standard.bool(forKey: "movePrivateGo"), move.crossingUnread { await move.readCrossing() }
            if UserDefaults.standard.bool(forKey: "movePrivateGo"), move.stage == .ready, ready {
                await move.run()
            }
            #endif
        }
        // Switch on, whether the recipient holds a private account of their
        // own: then it goes balance to balance.
        .task(id: move.recipient) {
            guard move.mode == .send else { return }
            await move.checkRecipient()
        }
        // An earlier send to the same place is finished, so its amount is
        // the sentence's.
        .onChange(of: move.stage == .ready ? move.finishing : nil, initial: true) { _, earlier in
            if earlier != nil { move.adoptFinishing() }
        }
        // A dollar send away: the private ETH its gas takes, once the
        // relayer's fee is read.
        .task(id: "\(move.away && move.symbol == "USDC") \(move.quotedFee ?? "")") { await move.readAwayGas() }
        // A USDC link: the ETH beside it for its claim's gas (2026-12-18).
        .task(id: "\(move.link != nil && move.symbol == "USDC") \(move.destination)") { await move.readLinkGas() }
        .task(id: "\(move.mode == .deposit) \(move.origin == nil) \(store.shownPrices["eth"] != nil)") { await readGas() }
        // Done, the move lands in Activity as its own row.
        .onChange(of: doneHash) { _, hash in
            guard let hash else { return }
            land(hash)
            // Money moved is felt, as Move's own sends are.
            DSHaptic.success()
        }
        // Approved is the moment it became private: felt once.
        .onChange(of: note?.status) { _, now in
            if now == .approved { DSHaptic.success() }
        }
        // Done, the ASP is asked again while a deposit's sentence stands, so
        // the approval lands here as well as in Holdings.
        .task(id: doneHash) {
            guard doneHash != nil, move.mode == .deposit else { return }
            for _ in 0..<30 where note?.status == .waiting {
                try? await Task.sleep(for: .seconds(20))
                await store.refresh(force: true)
            }
        }
    }

    /// The move goes on behind its sheet, in or out.
    @discardableResult private func stepAside() -> Bool {
        let into = move.mode == .deposit
        return PrivateSendSteps.shared.sendAway(from: .privacyPools,
                                                landed: !into ? String(localized: "Sent from Privacy Pools")
                                                    : move.origin == nil ? String(localized: "Moved into Privacy Pools")
                                                    : String(localized: "On its way to Privacy Pools"),
                                                subject: into ? StepSubject(name: "Privacy Pools", amount: figure, brand: "Privacy Pools") : nil)
    }

    private var doneHash: String? {
        if case .done(let hash) = move.stage { return hash }
        return nil
    }

    private var isDone: Bool { doneHash != nil }

    /// The note a deposit made, once it has.
    /// A paste or a submit that was not an address.
    /// What a unit of Ethereum's gas costs, for a deposit's Cost.
    @State private var gasUSD: Double?
    /// To's address card is open, over its cards.
    @State private var listing = false
    @State private var notAnAddress = false

    private var note: PrivateMoney.Note? {
        guard let doneHash else { return nil }
        // By its commitment on Ethereum (kept even when no transaction was
        // named, finding 2); else by its transaction.
        if let kept = move.deposited { return store.notes.first { $0.commitment == kept } }
        return doneHash.isEmpty ? nil : store.notes.first { $0.tx == doneHash }
    }

    private var figure: String {
        PrivateMoney.figure(PrivateMoney.baseUnits(move.amount, decimals: move.decimals) ?? "0", decimals: move.decimals, symbol: move.word(move.symbol))
    }

    /// Ready to act: an amount, and switch on, an address.
    private var ready: Bool {
        move.stage == .ready && move.amountFits && !move.crossingUnread && (move.mode == .deposit || move.recipient.map(PrivateMoney.isAddress) == true || move.tag != nil)
    }

    // MARK: - The sentence

    /// Ready or working: the verb (Move's word, `head`) is the sentence's
    /// first word. Done says "Sent" in its place.
    private var leadsWithVerb: Bool {
        switch move.stage {
        case .reading, .needsFunds, .nothingPrivate: false
        default: !isDone
        }
    }

    @ViewBuilder private var sentence: some View {
        switch move.stage {
        case .reading:
            MovePhrase(move.onEthereum ? String(localized: "Reading Ethereum…") : String(localized: "Reading Sepolia…"), ink: DS.textSecondary)
        case .needsFunds(let address):
            MoveClause(glue: String(localized: "Fund")) {
                Button { copy(address) } label: { MoveWord(YourAccount.short(address), ink: DS.textPrimary) }
                    .buttonStyle(RowPress())
                    .accessibilityLabel(move.onEthereum ? Text("Your account, \(address)") : Text("This build's test account, \(address)"))
                    .accessibilityHint(Text("Copies the address"))
            }
            MovePhrase(move.sourceName, glue: String(localized: "on"))
            MovePhrase(String(localized: "first."))
        case .nothingPrivate:
            MovePhrase(move.onEthereum ? String(localized: "Nothing private to send on Ethereum yet.")
                       : String(localized: "Nothing private to send on Sepolia yet."), ink: DS.textSecondary)
        default:
            // Ready, working, done or refused: the sentence stands as written
            // (past tense once done), and the foot or the line says the rest.
            if !isDone { head() }
            MoveClause(glue: isDone ? String(localized: "Sent") : nil) {
                Button {
                    guard move.stage == .ready, move.finishing == nil else { return }
                    toggle(.amount)
                } label: {
                    MoveWord(figure, ink: MoveSentence.settledInk)
                }
                .buttonStyle(RowPress())
                .accessibilityLabel(Text("Amount, \(figure)"))
                .accessibilityHint(Text("Picks how much"))
            }
            if move.mode == .send {
                MoveWordsClause(glue: String(localized: "from"), words: "Privacy Pools",
                                ink: DS.textPrimary,
                                action: { if move.stage == .ready { leave(.switchOff) } },
                                hint: Text("Picks where it comes from"))
            }
            if move.mode == .deposit {
                MoveWordsClause(glue: String(localized: "to"), words: "Privacy Pools",
                                ink: DS.textPrimary,
                                action: { if move.stage == .ready { leave(.pickRecipient) } },
                                hint: Text("Picks the address"))
            } else if move.recipient != nil || move.tag != nil {
                // Nobody picked is not said: no "to address".
                MoveClause(glue: String(localized: "to")) { recipientWord }
            }
            // Where it arrives: Base or Robinhood once picked.
            // With no one picked yet it goes "to Base", never "your private
            // balance on Base" (the balance stays on Ethereum).
            MovePhrase(move.away ? Self.networkName(move.destination) + "."
                       : move.onEthereum ? String(localized: "Ethereum.") : String(localized: "Sepolia."),
                       glue: move.away && move.recipient == nil ? String(localized: "to") : String(localized: "on"))
        }
    }

    /// Who it goes to: your private balance (a tap picks someone else), or
    /// switch on, an address by its tail, or the blank "address".
    @ViewBuilder private var recipientWord: some View {
        let live = move.stage == .ready
        if move.mode == .deposit {
            Button {
                guard live else { return }
                leave(.pickRecipient)
            } label: {
                MoveWord("Privacy Pools", ink: MoveSentence.settledInk)
            }
            .buttonStyle(RowPress())
            .accessibilityHint(Text("Picks the address"))
        } else {
            // A failed read leaves the address open: the relayer's fee does
            // not wait on it, and taking one reads again (`take`).
            let pickable = live || failed
            Button {
                guard pickable else { return }
                toggle(.recipient)
            } label: {
                Group {
                    if let tag = move.tag {
                        MoveWord(ZkMoneyWire.display(tag), ink: MoveSentence.settledInk)
                    } else if move.link != nil {
                        MoveWord(String(localized: "a link"), ink: MoveSentence.settledInk)
                    } else if let to = move.recipient {
                        MoveWord(AddressBook.shared.name(for: to) ?? YourAccount.short(to), ink: MoveSentence.settledInk)
                    } else {
                        MoveWord(String(localized: "address"), ink: open == .recipient ? DS.moveInk : DS.textTertiary)
                    }
                }
            }
            .buttonStyle(RowPress())
            .accessibilityLabel(Text(move.recipient.map { "To \($0)" } ?? String(localized: "Pick an address")))
        }
    }

    /// The one grey line under the sentence: what can move, what went wrong,
    /// or where the move stands.
    @ViewBuilder private var line: some View {
        switch move.stage {
        case .ready, .opening, .preparing, .registering, .proving, .sending:
            if move.mode == .send {
                // **FACTS, IN THE ANSWERS' COLUMN:** one line of
                // " · " parts at the page's edge was the one block on Move
                // that read as a sentence of small print.
                VStack(alignment: .leading, spacing: 0) {
                    MoveDeckFacts(facts: sendFacts)
                }
            } else if move.isDollar, let short = move.dollarShort(move.symbol) {
                // What there is and earns is the Amount line's note;
                // the minimum it misses stays the page's alert, for the
                // dollar being moved: over an ETH move it read as ETH's.
                usdcShortLine(short)
            }
        case .needsFunds:
            // Why it asks for funds, in the figures the check uses: the
            // pool's smallest step, and the ETH kept for the network fee.
            if let words = fundsLine {
                Text(verbatim: words)
                    .dsText(.body20).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button {
                Task { await move.read() }
                DSHaptic.selection()
            } label: {
                Text("Check again").dsText(.body20).foregroundStyle(DS.moveInk).frame(minHeight: 44)
            }
            .buttonStyle(RowPress())
        case .nothingPrivate:
            Button {
                DSHaptic.selection()
                move.mode = .deposit
            } label: {
                Text("Send to Privacy Pools first").dsText(.body20).foregroundStyle(DS.moveInk).frame(minHeight: 44)
            }
            .buttonStyle(RowPress())
        case .failed(let words):
            Text(verbatim: words).dsText(.body20).foregroundStyle(DS.attentionInk)
                .fixedSize(horizontal: false, vertical: true)
        case .done(let hash):
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                // What went and where it is.
                PrivateFinishLines(headline: finishHeadline)
                    .onAppear { chrome.rain(sources: ["Wallet"]) }
                // **THE LINK, TO GIVE (docs/specs/claim-links-spec.md):**
                // copied or shared, never printed on the screen.
                if let link = move.link, let url = ClaimLinks.shared.url(link) {
                    ClaimLinkGive(url: url, figure: figure)
                }
                if move.mode == .deposit {
                    Text(verbatim: approval)
                        .dsText(.body20)
                        .foregroundStyle(note?.status == .approved ? DS.confirmInk
                                         : note?.status == .rejected ? DS.destructiveInk : DS.attentionInk)
                }
                if !hash.isEmpty, let link = URL(string: PrivateMoney.explorerTx(hash, chainId: move.sourceChain)) {
                    let explorer = PrivateMoney.explorerName(chainId: move.sourceChain)
                    Button { openURL(link) } label: {
                        Text("View on \(explorer)").dsText(.body20).foregroundStyle(DS.moveInk).frame(minHeight: 44)
                    }
                    .buttonStyle(RowPress())
                }
            }
        default:
            EmptyView()
        }
    }

    /// The finish's first line: into Privacy Pools, to someone's
    /// private balance, back to your public account, or to their address.
    private var finishHeadline: String {
        if move.mode == .deposit {
            return PrivateFinish.headline(figure, to: .yours("Privacy Pools"), onItsWay: true)
        }
        if let tag = move.tag {
            return PrivateFinish.headline(figure, to: .theirPrivate(ZkMoneyWire.display(tag)))
        }
        guard let to = move.recipient else { return String(localized: "Sent privately") }
        if move.link != nil {
            return move.away ? String(localized: "\(figure) is on its way to your link")
                : String(localized: "\(figure) is waiting in your link")
        }
        if move.balanceToBalance == true, !move.away {
            return PrivateFinish.headline(figure, to: .theirPrivate(PrivateFinish.who(to)))
        }
        if PrivateMove.isYours(to) { return PrivateFinish.headline(figure, to: .yourPublic, onItsWay: move.away) }
        return PrivateFinish.headline(figure, to: .theirPublic(PrivateFinish.who(to)), onItsWay: move.away)
    }

    /// Why USDC is not offered, in amber: under the list's
    /// amounts and in the receipt.
    private func usdcShortLine(_ words: String) -> some View {
        Text(verbatim: words)
            .dsText(.body20).foregroundStyle(DS.attentionInk)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// "At least 0.005 ETH or 10.05 USDC moves in, plus 0.0044 ETH kept for
    /// the network fee." Nil until the read has the figures.
    private var fundsLine: String? {
        guard let eth = move.leastETH, let fee = move.feeKept else { return nil }
        let coin = move.onEthereum ? "ETH" : String(localized: "test ETH")
        let least = move.leastDollar("USDC").map { String(localized: "\(eth) \(coin) or \($0) USDC") } ?? "\(eth) \(coin)"
        return String(localized: "At least \(least) moves in, plus \(fee) \(coin) kept for the network fee.")
    }

    /// A fee in dollars, as every slip says its costs; nil with no price.
    private func feeDollars(_ units: String, decimals: Int, price: Double?) -> String? {
        guard let price, price > 0, let whole = Decimal(string: units) else { return nil }
        return PrivateCost(usd: NSDecimalNumber(decimal: whole / pow(10, decimals)).doubleValue * price, parts: []).amount
    }

    /// Switch on: the network where it cannot change, the relayer's fee, what
    /// a crossing keeps and about how long (the relayed withdrawal measured
    /// 27 s on Sepolia, the proof a few more), as facts.
    private var sendFacts: [MoveDeckFacts.Fact] {
        var facts: [MoveDeckFacts.Fact] = []
        let coin: MoveFactLead = .token(move.symbol)
        // A Sepolia fee is a few hundred-millionths: it keeps its digits.
        let fee: String? = move.fee.flatMap { feeDollars($0, decimals: move.isDollar ? 6 : 18, price: price) } ?? (move.isDollar
            ? move.fee.map { PrivateMoney.figure($0, decimals: 6, symbol: move.symbol) }
            : move.fee.flatMap { PrivateMoney.number($0, decimals: 18, places: move.onEthereum ? 6 : 12) }.map { "\($0) ETH" })
        // A fee paid from your private ETH, whatever is being sent.
        func ethFee(_ wei: String?) -> String? {
            guard let wei else { return nil }
            return feeDollars(wei, decimals: 18, price: store.shownPrices["eth"])
                ?? PrivateMoney.numberUp(wei, decimals: 18, places: 6).map { String(localized: "about \($0) ETH") }
        }
        // The network is the sentence's last word.
        // To someone with a private account of their own, it stays private:
        // balance to balance, nothing paid out.
        if move.balanceToBalance == true, !move.away {
            facts.append(.init(name: String(localized: "Reaches"), value: String(localized: "Their private balance"), lead: .none))
            // **THE RELAYER IS PAID HERE TOO:** a transfer is
            // relayed as a withdrawal is, and the line said nothing of it.
            if let fee { facts.append(.init(name: String(localized: "Sending fee"), value: fee, lead: coin)) }
            facts.append(.init(name: String(localized: "Takes"), value: String(localized: "about a minute"), lead: .symbol("clock.fill")))
            return facts
        }
        // **FINISHING AN EARLIER SEND:** what goes is what
        // already left, said once, above the rest.
        if let earlier = move.finishing {
            let left = earlier.amount.map { PrivateMoney.figure($0, decimals: PrivateMove.isDollar(earlier.symbol ?? "ETH") ? 6 : 18, symbol: earlier.symbol ?? "ETH") }
            facts.append(.init(name: left.map { String(localized: "Finishing your earlier send of \($0)") }
                               ?? String(localized: "Finishing your earlier send"), lead: .none))
        }
        if let fee, move.finishing == nil { facts.append(.init(name: String(localized: "Sending fee"), value: fee, lead: coin)) }
        // Paid out: say where, as balance to balance does.
        // Only once the check has answered: "their public account" must not
        // flip to "private balance" a moment later.
        if move.link != nil {
            facts.insert(.init(name: String(localized: "Anyone with the link can claim it"), lead: .symbol("link")), at: 0)
            // **A USDC LINK CARRIES ITS CLAIM'S GAS (2026-12-18):** the ETH
            // beside it and that withdrawal's relayer fee, as one figure.
            if move.symbol == "USDC" {
                if let gas = ethFee(move.linkGasWithFee) {
                    facts.append(.init(name: String(localized: "Gas for the claim"),
                                       value: gas, lead: .token("ETH")))
                } else {
                    facts.append(.init(name: String(localized: "Gas for the claim"), value: String(localized: "in ETH"), lead: .token("ETH")))
                }
            }
        } else if let to = move.recipient, move.tag == nil, !move.away, move.balanceToBalance == false {
            facts.insert(.init(name: String(localized: "Reaches"), value: PrivateMove.isYours(to)
                ? String(localized: "Your public account") : String(localized: "Their public account"), lead: .none), at: 0)
        }
        if move.away {
            // To Base or Robinhood, Across and a one-time sender's gas.
            if move.symbol == "USDC", move.finishing == nil {
                // **ITS GAS IS A SECOND WITHDRAWAL:** your private
                // ETH, the gas half again and its own relayer fee, as a figure.
                if let gas = ethFee(move.awayGas) {
                    facts.append(.init(name: String(localized: "Gas from private ETH"),
                                       value: gas, lead: .token("ETH")))
                } else {
                    facts.append(.init(name: String(localized: "Gas"), value: String(localized: "from your private ETH"), lead: .token("ETH")))
                }
                facts.append(.init(name: String(localized: "Across"), value: String(localized: "about 0.1%"), lead: .brand("Across")))
            } else if move.symbol == "USDC" {
                facts.append(.init(name: String(localized: "Across"), value: String(localized: "about 0.1%"), lead: .brand("Across")))
            } else {
                facts.append(.init(name: String(localized: "Across and gas"), value: String(localized: "about 1–2%"), lead: .brand("Across")))
            }
        } else if move.tag != nil {
            // To a tag, zk.money's own fee follows the relayer's.
            facts.append(.init(name: String(localized: "zk.money"),
                               value: String(localized: "about $\(ZkMoneyWire.payFeeUSD.formatted(.number.precision(.fractionLength(2))))"), lead: .token("USDC")))
        } else {
            facts.append(.init(name: String(localized: "Takes"), value: String(localized: "about a minute"), lead: .symbol("clock.fill")))
        }
        // The relayer refused Tor and was asked directly (`TorFallback`).
        if move.relayerDirect { facts.append(.init(name: String(localized: "Not through Tor"), ink: DS.attentionInk, lead: .status("exclamationmark.circle.fill", DS.attention))) }
        facts.insert(contentsOf: exitMatchFacts, at: 0)
        return facts
    }

    /// **AN EXIT THAT MATCHES A DEPOSIT (improve spec 2026-12-10 item 13,
    /// `ExitMatch`).** Paid out in the amount a deposit of yours came in;
    /// "Wait a day" already says soon, so soon is not said here.
    private var exitMatchFacts: [MoveDeckFacts.Fact] {
        guard move.mode == .send, move.finishing == nil,
              let exit = Decimal(string: move.amount.replacingOccurrences(of: ",", with: ".")), exit > 0 else { return [] }
        let chain = move.network.chainId
        let deposits = store.shownNotes.filter {
            $0.symbol == move.symbol && $0.chainId == chain && PrivateMoney.kind($0.status) != .refused
        }.compactMap { note -> ExitMatch.Deposit? in
            let worth = PrivateMoney.worth(note, rates: store.rates)
            guard let units = Decimal(string: worth.amount) else { return nil }
            return ExitMatch.Deposit(amount: units / pow(10, worth.decimals), at: note.at)
        }
        guard let found = ExitMatch.finding(exit: exit, deposits: deposits, now: .now, saysSoon: false) else { return [] }
        return ExitMatch.facts(found, symbol: move.symbol)
    }

    private var approval: String {
        switch note?.status {
        case .approved: String(localized: "Approved, private now")
        case .rejected: String(localized: "Not approved")
        default: PrivateMoney.beingChecked(since: note?.at, usually: PrivateMoneyStore.shared.typicalWait)
        }
    }

    // MARK: - The blanks' choices

    private func toggle(_ blank: Blank) {
        withAnimation(DS.Motion.standard) { open = open == blank ? nil : blank }
        DSHaptic.selection()
    }

    /// **THE DECK'S STEPS:** To, the network where ETH may
    /// arrive away, and the amount; a move-in's To goes back to
    /// Send's recipients.
    private var steps: [MoveDeckStep] {
        var out: [MoveDeckStep] = []
        let sym = move.word(move.symbol)
        let token = MoveRowMark(token: sym, network: MoveSentence.networkMark(chainId: move.sourceChain))
        if move.mode == .send {
            // **THE SENTENCE'S WORDS ARE THE LINES:** from, to,
            // the network it arrives on, the token, how much.
            out.append(MoveDeckStep(id: "from", word: String(localized: "From"), answered: true,
                                    value: "Privacy Pools", glyph: "lock.fill") { leave(.switchOff) })
            let to: String? = move.tag.map(ZkMoneyWire.display)
                ?? (move.link != nil ? String(localized: "A link") : move.recipient.map { to in
                    // A saved name, with the tail to check by (as Railgun's, 2026-12-15).
                    AddressBook.shared.name(for: to).map { "\($0) · \(AddressTail.short(to))" } ?? YourAccount.short(to)
                })
            out.append(MoveDeckStep(id: "to", word: String(localized: "To"), on: open == .recipient,
                                    answered: to != nil, value: to,
                                    face: move.tag == nil && move.link == nil ? move.recipient : nil) { toggle(.recipient) })
            if move.canGoAway {
                out.append(MoveDeckStep(id: "network", word: String(localized: "Network"), on: open == .network,
                                        answered: true, value: Self.networkName(move.destination),
                                        // Its mark, never the "+" of one still to choose (walked 2026-12-15).
                                        mark: MoveSentence.networkMark(chainId: move.destination).map { MoveRowMark(network: $0) }) { toggle(.network) })
            }
        } else {
            out.append(MoveDeckStep(id: "to", word: String(localized: "To"), answered: true,
                                    value: "Privacy Pools", glyph: "lock.fill") { leave(.pickRecipient) })
        }
        // Finishing an earlier send, its token and amount are fixed.
        let fixed = move.finishing != nil
        out.append(MoveDeckStep(id: "token", word: String(localized: "Token"), on: open == .token, answered: true,
                                value: "\(sym) · \(move.sourceName)", mark: token) { if !fixed { toggle(.token) } })
        // **THE OPEN CHIP IS THE FIELD:** the figure in the unit
        // it is typed in, $ | token at its end, what it means under it.
        let typing = open == .amount
        let typingDollars = typing && inDollars
        let flips = price != nil && !move.isDollar
        out.append(MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: typing,
                                answered: typingDollars ? !dollars.isEmpty : !move.amount.isEmpty,
                                value: typingDollars ? "$" + (dollars.isEmpty ? "0" : MoveSentence.grouped(dollars))
                                    // **THE FIELD SHOWS WHAT WAS TYPED (2026-11-27, user: "i am
                                    // unable to enter a decimal point"):** `figure` rounds, so
                                    // "0." and "0.000" drew "0" and the keys looked dead.
                                    : (move.amount.isEmpty ? (typing ? "0 \(sym)" : nil)
                                        : typing ? "\(MoveSentence.grouped(move.amount)) \(sym)" : figure),
                                note: typing ? nil : ((move.isDollar ? move.dollarShort(move.symbol) : nil) ?? depositNote),
                                accessory: flips ? AnyView(MoveUnitFlip(symbol: move.symbol, dollars: inDollars, tokens: move.amount, price: price) { setDollars($0) }) : nil,
                                fieldNote: typing ? (text: amountLine.words, ink: amountLine.ink) : nil, warn: blocked != nil,
                                cover: cover, slip: .tokens(move.amount, sym, price: price)) { if !fixed { toggle(.amount) } })
        return out
    }

    /// **THE AMOUNT GOES UNDER BARS WHILE THE PROOF IS MADE (2026-12-06).**
    /// Into Privacy Pools, or to someone's private balance, it ends under
    /// them; to a public address, it comes out from under them.
    private var cover: MovePrivateCover {
        let to = move.mode == .deposit || move.tag != nil || (move.balanceToBalance == true && !move.away)
        var working = false, proven = false
        switch move.stage {
        case .preparing, .registering, .proving: working = true
        case .sending, .done: proven = true
        default: break
        }
        #if DEBUG
        // `-privateCoverSample go|back|stay`: the bars on the review, walked
        // through the proof with nothing sent (NSLogs `privateCover:`).
        if let raw = UserDefaults.standard.string(forKey: "privateCoverSample"), !raw.isEmpty {
            return MovePrivateCover(from: raw != "go", to: raw != "back", working: coverSample == 1, proven: coverSample == 2)
        }
        #endif
        return MovePrivateCover(from: move.mode == .send, to: to, working: working, proven: proven)
    }

    /// The deck's receipt, nothing open: where it goes and from,
    /// the facts, how hidden.
    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            // The token leads the receipt, as Send's does.
            // The token and its amount are the receipt's lines.
            // **NOTHING THE SENTENCE SAYS:** from, to and the
            // network are its words; the receipt holds the rest.
            if move.mode == .send {
                MoveSendWarnings(check: check) { take($0) }
                MoveDeckFacts(facts: sendFacts)
                if let hidden { hiddenLine(hidden) }
            } else {
                line
                if move.origin != nil { crossingFacts }
                MoveCostRows(cost: depositCost) { EmptyView() }
                if let hidden { hiddenLine(hidden) }
            }
            // "Through Privacy Pools" is the sentence's own word now.
        }
    }

    /// What moving in costs, which is what the table said it would: Privacy
    /// Pools' own fee where it takes one, and the network's. Nil until both
    /// are read, and from another network, whose crossing is said instead.
    private var depositCost: PrivateCost? {
        guard move.mode == .deposit, move.origin == nil, move.onEthereum,
              let worth = Double(move.amount.replacingOccurrences(of: ",", with: ".")).flatMap({ n in price.map { n * $0 } }), worth > 0,
              let bps = DemoMode.isActive ? 0 : store.vettingBps(symbol: move.symbol), let gasUSD else { return nil }
        let fee = worth * Double(bps) / 10_000
        let gas = gasUSD * Double(PrivatePlaces.gas(.pools, symbol: move.symbol))
        let parts: [PrivateCost.Part] = [bps > 0 ? .init(words: "Privacy Pools", figure: PrivateCost.figure(fee), brand: "Privacy Pools") : nil,
                                         .init(words: String(localized: "Gas from your account"), figure: PrivateCost.figure(gas))].compactMap { $0 }
        return PrivateCost(usd: fee + gas, parts: parts)
    }

    /// A unit of Ethereum's gas, in dollars.
    private func readGas() async {
        guard move.mode == .deposit, move.origin == nil else { return }
        if DemoMode.isActive { gasUSD = PrivateCost.sampleGasUSD; return }
        guard let wei = await RailgunPocket.gasPriceWei(), let eth = store.shownPrices["eth"] else { return }
        gasUSD = NSDecimalNumber(decimal: wei).doubleValue / 1e18 * eth
    }

    /// From Base or Robinhood: what Across keeps of it, or why it won't go.
    @ViewBuilder private var crossingFacts: some View {
        if let why = move.crossingFailure {
            usdcShortLine(why)
        } else if move.crossingKey != nil {
            let fee = move.crossingUnread ? nil : move.crossingFee.flatMap { PrivateMoney.numberUp($0, decimals: move.decimals, places: move.isDollar ? 2 : 6) }
            MoveDeckFacts(facts: [
                .init(name: String(localized: "Across"),
                      value: fee.map { String(localized: "about \($0) \(move.word(move.symbol))") } ?? String(localized: "Checking…"),
                      lead: .brand("Across")),
            ])
        }
    }

    /// **MOVE'S LIST ROW:** the mark centred in the rows' mark
    /// column, the words where a row's answer starts, at Move's list rung,
    /// the pick checked; this page drew its own smaller rows.
    private func listRow<Mark: View>(_ title: String, picked: Bool, @ViewBuilder mark: () -> Mark) -> some View {
        // Under the pad's bubbles: the mark centred under theirs, the words
        // where theirs start (2026-12-22; it stood 12 points left of both).
        HStack(spacing: DS.Space.s3) {
            mark().frame(width: MovePad.leadColumn)
            Text(verbatim: title).dsText(MoveSentence.choiceRung).foregroundStyle(DS.textPrimary).monospacedDigit()
            Spacer(minLength: DS.Space.s2)
            if picked { MoveMenuCheck() }
        }
        .padding(.horizontal, MovePad.inset + MovePad.plateOutset)
        .frame(maxWidth: .infinity, minHeight: MoveSentence.listRowHeight, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityAddTraits(picked ? [.isSelected] : [])
    }

    /// Where the money arrives: a picked network away, else the balance's own.
    private var arrivesOn: Int { move.away ? move.destination : (move.onEthereum ? 1 : 0) }

    /// A blank's choices, on the tray in the sentence's column as Move
    /// opens them.
    @ViewBuilder private func choices(_ blank: Blank) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            switch blank {
            case .amount: amountKeys
            case .recipient: recipients
            case .network: networks
            case .token: tokenChoices
            }
        }
        .padding(.vertical, DS.Space.s2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func networkName(_ chainId: Int) -> String {
        switch chainId {
        case 0: String(localized: "Sepolia")
        case 8453: String(localized: "Base")
        case 4663: String(localized: "Robinhood")
        default: String(localized: "Ethereum")
        }
    }

    /// Where ETH sent to an address arrives: Ethereum, or Base
    /// or Robinhood through Across. A link goes only where it can be claimed.
    private var networks: some View {
        ForEach([1, 8453, 4663].filter { move.link == nil || ClaimLink.name($0) != nil }, id: \.self) { chain in
            Button {
                withAnimation(DS.Motion.standard) {
                    move.destination = chain
                    open = nil
                }
                DSHaptic.selection()
            } label: {
                listRow(Self.networkName(chain), picked: move.destination == chain) {
                    if let mark = MoveSentence.networkMark(chainId: chain) { MoveRowMark(network: mark, size: MoveSentence.listMark) }
                }
            }
            .buttonStyle(RowPress())
        }
    }

    /// The amounts the money can cover: the test account's after the gas a
    /// first deposit takes, or switch on, the approved private balance.
    /// ETH's amounts, then on Ethereum USDC's: picking one picks
    /// its token too, so the sentence names it.
    @ViewBuilder private var amounts: some View {
        ForEach(move.options.map { "\($0.symbol) \($0.amount)" }, id: \.self) { key in
            let parts = key.split(separator: " ").map(String.init)
            let (token, step) = (parts[0], parts[1])
            let places = PrivateMove.isDollar(token) ? 6 : 18
            let shown = PrivateMoney.figure(PrivateMoney.baseUnits(step, decimals: places) ?? "0", decimals: places, symbol: token)
            let picked = step == move.amount && token == move.symbol
            Button {
                withAnimation(DS.Motion.standard) {
                    move.pick(step, of: token)
                    open = nil
                }
                DSHaptic.selection()
            } label: {
                listRow(shown, picked: picked) { AssetMark(name: token, size: MoveSentence.listMark) }
            }
            .buttonStyle(RowPress())
            .accessibilityAddTraits(picked ? [.isSelected] : [])
        }
        if let short = move.shortDollar?.words {
            usdcShortLine(short).padding(.top, DS.Space.s2)
        }
    }

    /// The tokens the money holds, each once: another token
    /// empties the amount.
    @ViewBuilder private var tokenChoices: some View {
        // USDC under the pool's minimum is listed too, and picked says why
        // (2026-11-27, user: "they should be able to pick the token from the
        // list and then get an error").
        let symbols = (move.options.map(\.symbol) + move.dollarPools.map(\.symbol).filter { move.dollarShort($0) != nil })
            .reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        // Move's one token list (`move-token-grid-audit.py`), as
        // every other place's tokens are drawn.
        MoveTokenGrid(places: [MoveTokenPlace(id: "private", choices: symbols.map { token in
            MoveTokenChoice(id: token, symbol: move.word(token), network: move.sourceName, picked: token == move.symbol) {
                withAnimation(DS.Motion.standard) {
                    // Another token starts empty: a figure typed for one
                    // is not an amount of another.
                    if token != move.symbol { move.pick("", of: token) }
                    inDollars = false
                    open = nil
                }
                DSHaptic.selection()
            }
        })])
    }

    /// 25%, 50% and Max of what can move, as every amount's
    /// (`MoveQuickKeys.shares`). Three figures in the token stood here
    /// instead: long ones filled their keys to the edge, and no other page
    /// asked you to read an amount to pick one.
    private var quickKeys: [MoveQuickKeys.Key] {
        guard let top = move.most, let most = Decimal(string: top), most > 0 else { return [] }
        return MoveQuickKeys.shares.compactMap { p in
            guard let text = plainAmount("\(most * Decimal(p) / 100)"), text != "0" else { return nil }
            return .share(p, on: !inDollars && move.amount == text) {
                inDollars = false
                move.amount = text
                withAnimation(DS.Motion.standard) { open = nil }
            }
        }
    }

    /// Base units as a plain typed figure ("1234.56", never "1,234.56"),
    /// rounded down to the keys' places, so it is never more than there is.
    private func plainAmount(_ units: String) -> String? {
        guard var whole = Decimal(string: units) else { return nil }
        for _ in 0..<move.decimals { whole /= 10 }
        var r = Decimal()
        NSDecimalRound(&r, &whole, tokenPlaces, .down)
        return NSDecimalNumber(decimal: r).stringValue
    }

    /// Today's dollar price of the token, when read (USDC and USDT are dollars).
    private var price: Double? {
        move.isDollar ? 1 : store.shownPrices[move.symbol.lowercased()]
    }

    /// The token's places on the keys: six for ETH, two for a dollar.
    private var tokenPlaces: Int { move.isDollar ? 2 : 6 }

    /// **ANY AMOUNT, IN THE TOKEN OR IN DOLLARS.** The steps are
    /// the keys' top row with Max; the keys type the figure; the flip types
    /// dollars and works out the token. Under them, the most it can move.
    @ViewBuilder private var amountKeys: some View {
        VStack(spacing: MoveReceipt.gap) {
            let keys = quickKeys
            if !keys.isEmpty { MoveQuickKeys(keys: keys) }
            MoveKeypad(text: inDollars ? Binding(get: { dollars }, set: { new in
                dollars = new
                guard let price, price > 0, let usd = Decimal(string: new) else { move.amount = ""; return }
                var units = usd / Decimal(price), r = Decimal()
                NSDecimalRound(&r, &units, tokenPlaces, .down)
                move.amount = NSDecimalNumber(decimal: r).stringValue
            }) : Binding(get: { move.amount }, set: { move.amount = $0 }), places: inDollars ? 2 : tokenPlaces,
                       keyHeight: MoveSentence.bigKeyHeight, big: true)
        }
    }

    /// $ | token, in the field: the same money in the other unit.
    private func setDollars(_ on: Bool) {
        guard on != inDollars else { return }
        withAnimation(DS.Motion.standard) {
            inDollars = on
            if inDollars, let price, let units = Decimal(string: move.amount) {
                var d = units * Decimal(price), r = Decimal()
                NSDecimalRound(&r, &d, 2, .plain)
                dollars = NSDecimalNumber(decimal: r).stringValue
            }
        }
    }

    /// The line under the field (was over the keys): the other
    /// unit's figure and the most it can move, or what is wrong, in amber.
    /// **A NOTE ABOUT A LINE STANDS UNDER IT.** Moving in, what
    /// your account holds and what it earns, under Amount, never at the
    /// page's edge (the first sweep sheet drew it three ways).
    private var depositNote: String? {
        guard move.mode == .deposit, let held = move.held else { return nil }
        guard move.onEthereum else { return String(localized: "\(held) test ETH in this build's account") }
        // What moves in earns: the rate, read live, or nothing.
        let have = move.isDollar
            ? move.dollarBalance.map { PrivateMoney.figure($0, decimals: 6, symbol: move.word(move.symbol)) }.map { String(localized: "\($0) in your account") }
            : String(localized: "\(held) ETH in your account")
        let parts = [have, store.yieldLine(symbol: move.symbol)].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// **THE FOOT SAYS WHY IT CAN'T ACT:** said where the act
    /// would be, amber, while the keys are down; typing, the field says it.
    private var blocked: String? {
        // A link: ETH, and at least $5 in it (docs/specs/claim-links-spec.md).
        if move.link != nil, open != .amount {
            if !PrivateMove.linkHolds(move.symbol) { return String(localized: "A link holds ETH or USDC") }
            if move.linkGasShort, let need = move.linkGasTotal.flatMap({ PrivateMoney.numberUp($0, decimals: 18, places: 6) }) {
                return String(localized: "Needs \(need) private ETH for gas")
            }
            if let price, let units = Decimal(string: move.amount), units > 0,
               NSDecimalNumber(decimal: units * Decimal(price)).doubleValue < ClaimLink.leastUSD {
                return String(localized: "A link holds at least $5")
            }
        }
        guard open != .amount, !move.isDollar || move.dollarShort(move.symbol) == nil else { return nil }
        let line = amountLine
        guard line.ink == DS.attentionInk else { return nil }
        return line.words.components(separatedBy: " · ").first
    }

    private var amountLine: (words: String, ink: Color) {
        if move.isDollar, let short = move.dollarShort(move.symbol) { return (short, DS.attentionInk) }
        let sym = move.word(move.symbol)
        let typedFigure = inDollars ? "$\(dollars.isEmpty ? "0" : dollars)" : "\(move.amount.isEmpty ? "0" : move.amount) \(sym)"
        let other: String? = {
            guard let price, !move.isDollar, let units = Decimal(string: move.amount) else { return nil }
            if inDollars { return "\(move.amount) \(move.symbol)" }
            return "$" + (units * Decimal(price)).formatted(.number.precision(.fractionLength(2)))
        }()
        let top = move.most.flatMap { PrivateMoney.number($0, decimals: move.decimals, places: tokenPlaces) }
        if let units = PrivateMoney.baseUnits(move.amount, decimals: move.decimals).flatMap({ Decimal(string: $0) }), units > 0 {
            if let most = move.most.flatMap({ Decimal(string: $0) }), units > most {
                return (String(localized: "More than you can send · up to \(top ?? "0") \(sym)"), DS.attentionInk)
            }
            if units < (Decimal(string: move.least) ?? 1) {
                let least = PrivateMoney.number(move.least, decimals: move.decimals, places: tokenPlaces) ?? move.least
                return (String(localized: "At least \(least) \(sym)"), DS.attentionInk)
            }
            if let floor = move.feeLeast {
                let least = PrivateMoney.numberUp(floor, decimals: move.decimals, places: tokenPlaces) ?? floor
                return (String(localized: "Fee is over half of it · at least \(least) \(sym)"), DS.attentionInk)
            }
        }
        let parts = [inDollars ? other : (other.map { "≈ \($0)" }), top.map { String(localized: "up to \($0) \(sym)") }].compactMap { $0 }
        return (parts.isEmpty ? typedFigure : MoveSentence.lineCase(parts.joined(separator: " · ")), DS.textSecondary)
    }

    /// Switch on: an address, typed or pasted, and nothing else (a book
    /// entry is Send's list, before the switch).
    @ViewBuilder private var recipients: some View {
        PrivateSendTo(listing: $listing, publicly: PrivateOnEthereum.owner.map { mine in { take(mine) } }, rows: recipientRows,
                      link: PrivateMove.linkHolds(move.symbol) ? { toLink() } : nil) { recipientField }
    }

    /// Into a claim link, as Send's To makes one.
    private func toLink() {
        do {
            try move.payLink()
        } catch {
            chrome.flash(ClaimLinks.words(error), tone: .failure)
            return
        }
        withAnimation(DS.Motion.standard) { open = nil }
        DSHaptic.selection()
        if failed { Task { await move.read() } }
    }

    @ViewBuilder private var recipientField: some View {
        if notAnAddress {
            Text("That isn't an address or a name").dsText(.body20).foregroundStyle(DS.attentionInk)
                .padding(.top, DS.Space.s2)
        }
        TextField(text: $typed, prompt: Text("Name, ENS or address").foregroundStyle(DS.textTertiary)) { Text("Address") }
            .dsText(.body20)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .movePaste(typed.isEmpty, ink: DS.moveInk) { take(UIPasteboard.general.string ?? "") }
            .moveFieldBar()
            .padding(.vertical, DS.Space.s1)
            .onSubmit { take(typed) }
    }

    /// The book's Ethereum-style addresses, newest first. Your own is a card.
    private var recipientRows: [SendToList.Row] {
        let mine = PrivateOnEthereum.owner?.lowercased(), q = typed.trimmingCharacters(in: .whitespaces).lowercased()
        return AddressBook.shared.all.filter {
            PrivateMoney.isAddress($0.address) && $0.kind != .contract && $0.kind != .key && $0.address.lowercased() != mine
                && (q.isEmpty || $0.name.lowercased().contains(q) || $0.address.lowercased().hasPrefix(q))
        }.map { e in
            let tail = AddressTail.short(e.address)
            return SendToList.Row(id: e.address.lowercased(), title: e.name.isEmpty ? tail : e.name, trail: e.name.isEmpty ? nil : tail,
                                  face: AssetMark.hasAsset(e.name) ? .named(e.name) : .person(e.address)) { take(e.address) }
        }
    }

    private func take(_ raw: String) {
        let address = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // A zk.money tag typed here pays as Send's To does.
        if move.onEthereum, let tag = ZkMoneyWire.tag(address) {
            notAnAddress = false
            withAnimation(DS.Motion.standard) {
                move.pay(tag: tag)
                open = nil
            }
            DSHaptic.selection()
            if failed { Task { await move.read() } }
            return
        }
        // A name (vitalik.eth and the other families Send takes) is
        // resolved, then taken as the address it names (2026-11-25, user:
        // "it doesn't even take my ENS").
        if !PrivateMoney.isAddress(address), address.contains(".") {
            typed = address
            Task {
                if let resolved = await NameResolve.resolve(address), PrivateMoney.isAddress(resolved) {
                    take(resolved)
                } else {
                    DSHaptic.failure()
                    withAnimation(DS.Motion.standard) { notAnAddress = true }
                }
            }
            return
        }
        guard PrivateMoney.isAddress(address) else {
            typed = address
            DSHaptic.failure()
            // Said, not only felt.
            withAnimation(DS.Motion.standard) { notAnAddress = !address.isEmpty }
            return
        }
        notAnAddress = false
        withAnimation(DS.Motion.standard) {
            move.pay(tag: nil, address: address)
            open = nil
        }
        DSHaptic.selection()
        if failed { Task { await move.read() } }
    }

    /// The read or the act failed, and the foot offers Try again.
    private var failed: Bool {
        if case .failed = move.stage { true } else { false }
    }

    // MARK: - The foot

    @Environment(\.moveBack) private var back
    @Environment(\.makesPrivate) private var makesPrivate
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var live: Bool { move.stage == .ready || failed }

    /// Private once 0xBow has approved the deposit.
    private var moment: MakePrivateMoment? {
        guard makesPrivate, move.mode == .deposit else { return nil }
        return MakePrivateMoment(place: .pools, symbol: move.symbol, steps: steps,
                                 phase: isDone ? (note?.status == .approved ? .inside : .sent) : move.acting ? .working : .rest,
                                 sender: YourAccountKey.address,
                                 stopped: isDone && note?.status == .rejected ? approval : nil)
    }

    /// To stands open: its cards, where Send's and Home's are.
    private var toOpen: Bool { open == .recipient && live }

    /// **PRIVACY POOLS' DECK (as Earn's).**
    private var deck: some View {
        MoveReceiptDeck(title: makesPrivate ? MakePrivateChat.title : String(localized: "Send"), inTray: inTray, backDisabled: move.acting, paper: open == nil && (live || move.acting || isDone)
                            && !(move.mode == .send && move.recipient == nil && move.tag == nil)
                            && (!move.amount.isEmpty || move.finishing != nil),
                        stamp: isDone ? String(localized: "Sent") : nil, back: {
            withAnimation(DS.Motion.standard) {
                // Out of the addresses to To's cards, then out of To.
                if open == .recipient, listing, PrivateOnEthereum.owner != nil || PrivateMove.linkHolds(move.symbol) { withAnimation(reduceMotion ? DS.Motion.swap : DS.Motion.glide) { listing = false }; return }
                if live, let step = trail.before(open) { open = step } else { open = nil; back?() }
            }
        }, folding: folding, bleed: toOpen ? MovePlaceCards.out : 0, lift: toOpen ? MoveDeck.cardsLift : 0,
                        head: toOpen ? MoveDeck.cardsHead : nil, moment: moment, lines: {
            // **THE LINES STAND WHILE IT GOES, AS PUBLIC SEND'S (2026-11-25,
            // user: "is this the same design we have on public send? … we
            // need to be consistent").** Confirming and sending keep To ·
            // From · Token · Amount on screen, untouchable; no sentence.
            if live || move.acting || isDone { MoveReceiptSteps(steps: steps, disabled: !live) }
        }, content: {
                // The deck's bodies: keys, a list, the receipt or
                // where it stands, each the template's.
                Group {
                    if open == .amount, live {
                        MoveDeckKeys { amountKeys }
                    } else if let open, live {
                        MoveDeckScroll {
                            switch open {
                            case .amount: EmptyView()
                            case .recipient: recipients
                            case .network: networks
                            case .token: tokenChoices
                            }
                        }
                    } else if move.stage == .ready {
                        MoveDeckScroll { receipt }
                    } else {
                        // Reading, funding, working, done: with no lines over
                        // it, the sentence says where it stands.
                        MoveDeckStatus(linesStand: move.acting || failed || isDone, sentence: { sentence }) {
                            #if DEBUG
                            if hiddenPreview, let hidden { hiddenLine(hidden) }
                            #endif
                            line
                        }
                    }
                }
        }, word: { footWord })
        .animation(DS.Motion.standard, value: open)
        // Ready, working, done and failed cross over as public Send's do:
        // set bare in the model, they cut (2026-12-08).
        .animation(DS.Motion.standard, value: move.acting)
        .animation(DS.Motion.standard, value: isDone)
        .animation(DS.Motion.standard, value: failed)
        // A move that fails is felt, as Aztec's and Railgun's are.
        .onChange(of: failed) { _, now in if now { DSHaptic.failure() } }
    }

    /// **THE FOOT'S ONE WORD.**
    @ViewBuilder private var footWord: some View {
        switch move.stage {
        case .needsFunds(let address):
            MoveFootWord(word: copied ? String(localized: "Copied") : String(localized: "Copy address")) { copy(address) }
        case .done:
            // Done ends it, as every receipt does.
            MoveFootWord(word: String(localized: "Done")) {
                MoveDone.fold(inTray: inTray, reduceMotion: reduceMotion, folding: $folding, chrome: chrome) { leave(.switchOff) }
            }
        case .nothingPrivate:
            EmptyView()
        case .failed:
            MoveFootWord(word: String(localized: "Try again")) { Task { await move.read() } }
        case .ready where blocked != nil:
            MoveFootWord(word: blocked ?? "", ink: DS.attentionInk)
        case .ready:
            if toOpen {
                // To's cards are the ask, and say it.
                EmptyView()
            } else if move.mode == .send, move.recipient == nil, move.tag == nil {
                // The word names what is missing.
                // Grey, as public Send's ask is: pink is the act's.
                MoveFootWord(word: String(localized: "Choose an address"), asks: true) { toggle(.recipient) }
            } else if move.amount.isEmpty, move.finishing == nil {
                // As Aztec's, Railgun's and public Send's: never a grey Hold
                // to send that says nothing (2026-12-15).
                MoveFootWord(word: String(localized: "Choose an amount"), asks: true) { toggle(.amount) }
            } else if move.crossingUnread {
                // **NO HOLD BEFORE ACROSS'S FEE IS KNOWN.** Held while the
                // receipt said "Checking…", it sent at a cost not shown yet,
                // and then waited on the same check.
                if open != nil {
                    MoveFootWord(word: String(localized: "Next")) { withAnimation(DS.Motion.standard) { open = nil } }
                } else if move.crossingFailure != nil {
                    MoveFootWord(word: String(localized: "Try again")) { Task { await move.readCrossing() } }
                } else {
                    MoveFootWord(word: String(localized: "Checking…"), ink: DS.textSecondary)
                }
            } else {
                MoveHoldWord(word: moment == nil ? check.holdWord : MakePrivateMoment.holdWord, ink: check.holdInk(DS.moveInk),
                             enabled: ready && check.covers(payee), hides: moment != nil) {
                    open = nil
                    Task { await move.run() }
                }
                // A warning that lands mid-hold starts the hold again.
                .id(check.holdID)
            }
        default:
            MoveFootWord(word: footVerb, ink: DS.textSecondary, glyph: move.stage == .opening ? "faceid" : nil)
        }
    }

    /// **HOW HIDDEN, WHERE YOU SEND OR MOVE IN (counted on the
    /// phone since 2026-12-17, `PoolCover`).** One line: the worst thing the
    /// move gives away, in amber, with what to do when one amount mends it;
    /// else the deposits a send hides among. It advises and never blocks.
    /// Nothing before the pool's deposits are read, or off Ethereum.
    struct HiddenWords: Equatable {
        let text: String
        let soon: Bool
        var why: String? = nil
        /// The fix: its words, and the amount it sets (nil: send it all).
        var fix: String? = nil
        var sets: String? = nil
    }

    /// What `hiddenWords` reads changes with these.
    private var hiddenKey: String {
        "\(move.mode)|\(move.symbol)|\(move.amount)|\(move.recipient ?? "")|\(move.network.chainId)"
    }

    private func hiddenWords() -> HiddenWords? {
        #if DEBUG
        // `-moveHiddenPreview soon|<count>`: the line drawn with no private
        // money to read, which a simulator never has (NSLogs `moveHidden:`).
        if move.mode == .send, let raw = UserDefaults.standard.string(forKey: "moveHiddenPreview"), !raw.isEmpty {
            hiddenPreview = true
            NSLog("[Casberi] moveHidden: preview %@", raw)
            if let count = Int(raw) {
                return HiddenWords(text: String(localized: "Hidden among \(count.formatted()) deposits"), soon: false)
            }
            return HiddenWords(text: String(localized: "Wait a day"), soon: true,
                               why: String(localized: "Your newest deposit is under a day old: easy to link."))
        }
        #endif
        guard move.onEthereum, let amount = Double(move.amount), amount > 0 else { return nil }
        let now = Date.now
        let all = PoolHistory.deposits(now: now)
        let others = all.filter { !PrivateMove.isYours($0.depositor) }
        let figure = { (a: Double) in String(format: "%g", a) }
        switch move.mode {
        case .deposit:
            let fits = move.options.filter { $0.symbol == move.symbol }.compactMap { Double($0.amount) }
            guard case .unusualDeposit(let fix)? = PoolCover.deposit(amount: amount, symbol: move.symbol, others: others, fits: fits, now: now).first
            else { return nil }
            return HiddenWords(text: String(localized: "No one else deposited about this much"), soon: true,
                               why: String(localized: "Sending all of it later would be easy to tie back."),
                               fix: fix.map { String(localized: "Use \(figure($0)) \(move.symbol)") }, sets: fix.map(figure))
        case .send:
            let notes = store.shownNotes.filter {
                $0.symbol == move.symbol && $0.chainId == move.network.chainId && PrivateMoney.kind($0.status) != .refused
            }
            // Yours: deposited by your accounts, or the deposits your notes came from.
            let txs = Set(notes.map { $0.tx.lowercased() })
            var own = all.filter { PrivateMove.isYours($0.depositor) || txs.contains($0.tx) }
            #if DEBUG
            // `-poolCoverMine "USDC:16.5"`: a deposit of yours three days old,
            // so a leak shows on a simulator, which has none (2026-12-17).
            if let raw = UserDefaults.standard.string(forKey: "poolCoverMine"),
               let colon = raw.firstIndex(of: ":"), let mine = Double(raw[raw.index(after: colon)...]) {
                own.append(.init(symbol: String(raw[..<colon]), amount: mine, time: now.addingTimeInterval(-3 * 86_400),
                                 depositor: "0xsample", tx: "0xsample", id: "sample"))
            }
            #endif
            let most = move.most.flatMap(Double.init).map { $0 / pow(10, Double(move.decimals)) }
            let isAll = most.map { amount >= $0 * 0.999 } ?? false
            // The notes in the order the send spends them, and what it takes
            // of them: the amount and the relayer's fee, which is what Max
            // leaves of the whole.
            let order = store.spendOrder(chainId: move.network.chainId, symbol: move.symbol, limit: PrivateMove.maxInputs)
                .map { (worth: NSDecimalNumber(decimal: $0.worth).doubleValue / pow(10, Double(move.decimals)), partSent: $0.note.partSent == true) }
            let fee = most.map { max(order.map(\.worth).reduce(0, +) - $0, 0) } ?? 0
            let rest = PoolCover.rest(notes: order, spent: amount + fee, all: isAll)
            let read = PoolCover.send(amount: amount, symbol: move.symbol, all: isAll,
                                      recipient: move.tag == nil ? move.recipient : nil,
                                      own: own, others: others, rest: rest,
                                      // What a send left is not a new deposit.
                                      newest: notes.filter { $0.partSent != true }.map(\.at).max(), now: now)
            switch read.leaks.first {
            case .uniqueAmount(let fix)?:
                return HiddenWords(text: String(localized: "Easy to match to your deposit"), soon: true,
                                   why: String(localized: "No one else deposited about this much."),
                                   fix: fix.map { String(localized: "Send \(figure($0)) \(move.symbol) instead") }, sets: fix.map(figure))
            case .restToDepositor?:
                return HiddenWords(text: String(localized: "This address made the deposit"), soon: true,
                                   why: String(localized: "You already sent part of it. Sending here can link those sends to you."))
            case .addsUp?:
                return HiddenWords(text: String(localized: "Your sends add up to your deposit"), soon: true,
                                   why: String(localized: "Sending the rest later makes them harder to match."))
            case .toDepositor(let fix)?:
                return HiddenWords(text: String(localized: "This address made the deposit"), soon: true,
                                   why: String(localized: "Sending part back makes the rest easier to trace."),
                                   fix: fix ? String(localized: "Send all of it") : nil, sets: nil)
            case .fresh?:
                return HiddenWords(text: String(localized: "Wait a day"), soon: true,
                                   why: String(localized: "Your newest deposit is under a day old: easy to link."))
            case .thin(let n)?:
                return HiddenWords(text: String(localized: "Hidden among only \(n.formatted()) deposits"), soon: true)
            default:
                return read.cover.map { HiddenWords(text: String(localized: "Hidden among \($0.formatted()) deposits"), soon: false) }
            }
        }
    }

    private func hiddenLine(_ hidden: HiddenWords) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: hidden.text)
                .dsText(.body20)
                .foregroundStyle(hidden.soon ? DS.attentionInk : DS.textSecondary)
            if let why = hidden.why {
                Text(verbatim: why)
                    .dsText(.label15)
                    .foregroundStyle(DS.textSecondary)
            }
            if let fix = hidden.fix {
                Button {
                    inDollars = false
                    if let sets = hidden.sets {
                        move.amount = sets
                    } else if let top = move.most, let all = plainAmount(top) {
                        move.amount = all
                    }
                    DSHaptic.selection()
                } label: {
                    Text(verbatim: fix).dsText(.body20).foregroundStyle(DS.pickInk)
                }
                .buttonStyle(RowPress())
                .padding(.top, DS.Space.s1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, DS.Space.s2)
    }

    /// Each stage in the foot's own words, as Move's verb says its own.
    private var footVerb: String {
        switch move.stage {
        case .opening: String(localized: "Confirm with Face ID")
        case .preparing: String(localized: "Preparing…")
        case .registering(let n): String(localized: "Setting up, \(n) of 2…")
        case .proving:
            move.part.map { String(localized: "Preparing \($0.0) of \($0.1)…") } ?? String(localized: "Preparing…")
        case .sending:
            move.mode == .send ? (move.part.map { String(localized: "Sending \($0.0) of \($0.1)…") } ?? String(localized: "Sending…"))
                : move.onEthereum ? String(localized: "Waiting for \(move.sourceName)…") : String(localized: "Waiting for Sepolia…")
        default: String(localized: "Send")
        }
    }

    /// One Activity row for the move, by its transaction: the eye-slash
    /// lead, the words with no verb, Etherscan its door.
    private func land(_ hash: String) {
        MovePrivateToast.land(hash, move: move, chrome: chrome, context: context)
    }

    private func copy(_ address: String) {
        DSPasteboard.copy(address)
        DSHaptic.tap()
        withAnimation(DS.Motion.standard) { copied = true }
    }
}

/// How the private sentence is left: the switch turned off, or the
/// recipient word tapped to pick someone else.
/// Where a private sentence hands Move back: the switch off, the recipient
/// list, or (under Railgun's $10) Receive or Swap.
enum MovePrivateLeave { case switchOff, pickRecipient, receive, swap }

/// **THE PRIVATE SWITCH.** Under Send's sentence: the eye-slash,
/// "Private", an iOS switch. Off by default and never remembered on: each
/// Send starts public. The app's pink when on, as every switch.
struct MovePrivateSwitch: View {
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .center, spacing: DS.Space.s2) {
            // The door rows' column, so "Private" reads with "From another
            // wallet" and the lines under the address.
            Image(systemName: "eye.slash")
                .dsGlyph(.caption, weight: .semibold)
                .foregroundStyle(isOn ? DS.moveInk : DS.textTertiary)
                .frame(width: DSDoorRowLabel.glyphColumn, alignment: .center)
                .accessibilityHidden(true)
            DSToggleRow(title: Text("Private"), isOn: $isOn)
        }
        .frame(minHeight: DSFeed.headHeight)
        .animation(DS.Motion.standard, value: isOn)
    }
}

/// **A SEND THE SHEET LET GO OF (2026-11-27, user: "even if it was like a
/// toast that said each step").** The glass toast above the bar says where
/// it stands, step by step; done, the Activity row lands as the sheet's
/// would and the toast says it went; failed, its words, in amber.
@MainActor
enum MovePrivateToast {
    static func say(_ m: PrivateMove, chrome: ShellChrome, context: ModelContext) {
        // The steps are the shell's capsule's (`MoveStepCapsule`, merged
        // 2026-11-27); this lands the row, and says a failure's own words.
        switch m.stage {
        case .done(let hash):
            m.watcher = nil
            land(hash, move: m, chrome: chrome, context: context)
        case .failed(let words):
            m.watcher = nil
            // Where the capsule stands it says them itself, and the toast
            // landed on top of it with the same sentence.
            if !PrivateSendSteps.shared.saysFailure(of: .privacyPools) { chrome.flash(words, tone: .failure, mark: "Privacy Pools", seconds: 8) }
        default: break
        }
    }

    /// One Activity row for the move, by its transaction: the eye-slash
    /// lead, the words with no verb, Etherscan its door.
    static func land(_ hash: String, move: PrivateMove, chrome: ShellChrome, context: ModelContext) {
        if move.mode == .send, move.tag == nil, move.link == nil, let to = move.recipient { PrivatePaid.record(to) }
        // **NO TRANSACTION, NO ROW:** a deposit Ethereum named
        // no hash for wrote an empty row keyed on "", which every later one
        // was deduped against. Holdings shows its note by its commitment.
        guard !hash.isEmpty else { return }
        let figure = PrivateMoney.figure(PrivateMoney.baseUnits(move.amount, decimals: move.decimals) ?? "0",
                                         decimals: move.decimals, symbol: move.word(move.symbol))
        let title = PrivateMoney.activityTitle(figure: figure,
                                               to: move.mode == .send ? (move.tag.map(ZkMoneyWire.display)
                                                   ?? (move.link != nil ? String(localized: "a link") : move.recipient.map(YourAccount.short))) : nil)
        PrivateActivity.land(hash: hash, title: title, chainId: move.sourceChain, context: context)
        // So its row can say when it arrived.
        if let tag = move.tag, let at = move.paidAt {
            ZkMoneyArrivals.shared.noteSent(tx: hash, to: at)
            ZkMoney.notePaid([(at, ZkMoneyWire.display(tag))])
        }
        chrome.refreshRooms()
    }
}
