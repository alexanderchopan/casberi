import SwiftData
import SwiftUI

/// **ONE PLACE ON RECEIVE.** Its labelled lines
/// (`ReceiveWords.Fact`) at Home's place-row pitch, so every place on the
/// page reads the same way and none needs a page or an ⓘ of its own. Its
/// name, tail and Copy are the card's head (`ReceiveCard`), the same row
/// open or shut (owner, 2026-12-10, "A · Titles are cards").
struct ReceivePlace<Extra: View>: View {
    let facts: [ReceiveWords.Fact]
    var ink: Color = DS.textPrimary
    @ViewBuilder var extra: () -> Extra

    /// **HOME'S PITCH (user, 2026-12-05: "on receive, i think we can
    /// collapse the line height so they are like the balances are on the
    /// home screen"):** every line at Home's place row's 26pt, label15, the
    /// word grey at the leading edge and its value at the trailing.
    static var lineHeight: CGFloat { FeedScreen.homePlacePitch }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(facts, id: \.self) { fact in
                ReceiveFactLine(label: fact.label, value: fact.value,
                                ink: fact.quiet ? DS.textSecondary : ink == DS.textPrimary ? DS.textPrimary : ink)
            }
            extra()
        }
        .padding(.bottom, DS.Space.s4)
    }
}

extension ReceivePlace where Extra == EmptyView {
    init(facts: [ReceiveWords.Fact], ink: Color = DS.textPrimary) {
        self.init(facts: facts, ink: ink) { EmptyView() }
    }
}

/// A place's mark on Receive: a small disc before the name, inside the
/// head's own height, so the lines under it keep the page's left edge.
struct ReceiveMark: View {
    let image: String
    var side: CGFloat = Self.side
    static let side: CGFloat = 22

    var body: some View {
        Image(image)
            .resizable()
            .scaledToFill()
            .frame(width: side, height: side)
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}

/// A labelled line under a place, as Home's place rows: its word grey at
/// the leading edge, its value at the trailing, wrapping rather than
/// shrinking.
struct ReceiveFactLine<Trailing: View>: View {
    let label: String
    let value: String
    var ink: Color = DS.textPrimary
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
            Text(verbatim: label)
                .dsText(.label15)
                .foregroundStyle(DS.textSecondary)
                .lineLimit(1)
                .fixedSize()
            Text(verbatim: value)
                .dsText(.label15)
                .foregroundStyle(ink)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .trailing)
            trailing()
        }
        .frame(minHeight: ReceivePlace<EmptyView>.lineHeight)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

extension ReceiveFactLine where Trailing == EmptyView {
    init(label: String, value: String, ink: Color = DS.textPrimary) {
        self.init(label: label, value: value, ink: ink) { EmptyView() }
    }
}

/// The demo's private address: nothing is opened.
enum ReceiveDemo {
    static var privateAddress: String { "0zk1qyqrw8a5h9mc0tk3n6fz2l4s7vxj9uq8e5pd3rjkm6g2wa0tyz4h7cxs9ld3unv8kq2fe6mrx5pa4w0jg7t3yhs9cvz2lm8dq6rkue0xan5tw3pfy8hg4jv7f3a" }
}

/// **PRIVACY POOLS ON RECEIVE, WITH WHAT ARRIVED (retiring its
/// page, user: "if we already have the receive page, why do we need another
/// privacy pools page").** The place's lines, then one Status line for each
/// one-time address money has reached and not yet finished with: what
/// arrived and where it is, in its state's ink, with Try again where a move
/// failed and Pay the gas where it waits for ETH. The
/// card's Copy (`copyNew`) copies an address never used (`unusedCurrent`):
/// a new one once money has reached the last.
///
/// While Receive shows, its card open or shut, every one-time address is
/// looked at at once, then every 15 s, and the ASP is asked (`watch`, run
/// by the page since spec 2026-12-10 item 3: a shut card was never looked at).
struct ReceivePoolsPlace: View {
    let facts: [ReceiveWords.Fact]
    /// Pay the gas: Send, filled with the address and the ETH it is short
    /// of. Nil where no account of yours can pay: the verb is not drawn.
    var payGas: ((_ address: String, _ eth: String) -> Void)? = nil
    @State private var reading: String?
    /// Failed token moves whose address is short of gas, read
    /// after each look, never in a body.
    @State private var shortOfGas: Set<String> = []
    /// Try again pressed and not yet answered: its line says so at once
    /// (a retry read nothing on screen for ~15 s, 2026-11-23).
    @State private var retrying: Set<String> = []
    @Environment(\.receiveOnCard) private var onCard
    @Environment(\.modelContext) private var context
    private var book: FreshReceive { .shared }

    /// How many addresses' Status lines Receive shows, newest first.
    static let statusMax = 3

    /// The addresses with something to say, newest first, three at most.
    private var live: [FreshAddress.Entry] { Self.live(book) }

    static func live(_ book: FreshReceive) -> [FreshAddress.Entry] {
        let chain = book.network?.chainId
        return book.entries
            .filter { chain == nil || $0.network == chain }
            .filter { entry in
                switch entry.state {
                case .waiting: return false
                // Dust is not an arrival: "0 USDC arrived, too little to
                // move" (owner, 2026-12-16). Holdings' own floor.
                case .tooLittle(let amount), .failed(let amount), .needsGas(let amount):
                    // Unless money paid there on Base or Robinhood has its own word.
                    return book.homeMoving[entry.id] != nil || book.homeNeedsGas[entry.id] != nil
                        || !FreshAddress.isDust(amount, symbol: entry.token)
                case .moved(_, let tx):
                    return PrivateMoneyStore.shared.notes.first(where: { $0.tx == tx })?.status != .approved
                default: return true
                }
            }
            .sorted { ($0.made, $0.index) > ($1.made, $1.index) }
            .prefix(Self.statusMax)
            .map { $0 }
    }

    /// What a shut card says in place of its rule (spec item 4): the look's
    /// failure, else the newest address's Status, in its ink. Nil: its rule.
    static func news(_ book: FreshReceive) -> ReceiveCardNews? {
        guard !DemoMode.isActive else { return nil }
        if let failure = book.failure { return ReceiveCardNews(words: failure, ink: DS.attentionInk) }
        guard let newest = live(book).first else { return nil }
        let said = status(newest, book: book)
        return said.words.isEmpty ? nil : ReceiveCardNews(words: said.words, ink: said.ink)
    }

    /// Every one-time address looked at at once (a failed move is tried
    /// again), then every 15 s, and the ASP asked, until the task ends.
    static func watch(context: ModelContext) async {
        guard !DemoMode.isActive else { return }
        let book = FreshReceive.shared
        await book.check(context: context, force: true)
        await PrivateMoneyStore.shared.refresh(force: true)
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled else { return }
            await book.check(context: context)
            await PrivateMoneyStore.shared.refresh()
        }
    }

    var body: some View {
        ReceivePlace(facts: facts) {
            if let failure = book.failure {
                ReceiveFactLine(label: String(localized: "Status"), value: failure, ink: DS.attentionInk)
            }
            ForEach(live) { entry in
                statusLine(entry)
                if payGas != nil, waitsForGas(entry), !DemoMode.isActive {
                    // What paying costs in privacy, said where it is offered.
                    DSFootnote("From your public account. It links this address to you.")
                        .padding(.leading, MoveReceipt.wordsColumn)
                }
            }
        }
        // The page looks at the addresses (`watch`); the open card reads
        // which are short of gas each time what they hold changes.
        .task(id: live) {
            guard !DemoMode.isActive else { return }
            await readShortOfGas()
        }
    }

    @ViewBuilder private func statusLine(_ entry: FreshAddress.Entry) -> some View {
        let said = retrying.contains(entry.id) ? (words: String(localized: "Trying again…"), ink: DS.textSecondary)
            : Self.status(entry, book: book)
        ReceiveFactLine(label: String(localized: "Status"), value: said.words, ink: said.ink) {
            if case .failed = entry.state, !shortOfGas.contains(entry.id), !retrying.contains(entry.id) {
                verb(String(localized: "Try again")) {
                    withAnimation(DS.Motion.standard) { _ = retrying.insert(entry.id) }
                    Task {
                        await book.check(context: context, force: true)
                        await readShortOfGas()
                        withAnimation(DS.Motion.standard) { _ = retrying.remove(entry.id) }
                    }
                }
            } else if let payGas, waitsForGas(entry), !DemoMode.isActive {
                verb(reading == entry.id ? String(localized: "Reading the fee…") : String(localized: "Pay the gas")) {
                    guard reading == nil else { return }
                    reading = entry.id
                    Task {
                        let eth = await book.gasToPay(entry)
                        reading = nil
                        if let eth { payGas(entry.address, eth) } else { shortOfGas.remove(entry.id) }
                    }
                }
            }
        }
    }

    private func verb(_ word: String, _ act: @escaping () -> Void) -> some View {
        Button {
            DSHaptic.selection()
            act()
        } label: {
            Text(verbatim: word)
                .dsText(.label15)
                .fontWeight(onCard ? .semibold : nil)
                .foregroundStyle(onCard ? DS.textPrimary : DS.moveInk)
                .fixedSize()
                .padding(.leading, DS.Space.s2)
                .frame(minHeight: DS.Hit.min)
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .padding(.vertical, -(DS.Hit.min - ReceivePlace<EmptyView>.lineHeight) / 2)
    }

    /// The card's Copy: an address never used, a new one once money has
    /// reached the last. The address copied (the card marks Copied, with its
    /// end to check by), or nil where none was.
    @MainActor static func copyNew(_ chrome: ShellChrome) -> String? {
        guard !DemoMode.isActive else { chrome.flash(YourAccountDemo.actsLater); return nil }
        let book = FreshReceive.shared
        guard let entry = book.unusedCurrent() else {
            chrome.flash(book.failure ?? String(localized: "No new address could be made"), tone: .failure)
            return nil
        }
        DSPasteboard.copy(entry.address)
        // One buzz: the flash's success (spec 2026-12-10 item 41).
        chrome.flash(String(localized: "Copied"), detail: String(localized: "New address each time"), tone: .success)
        return entry.address
    }

    /// A token waiting for gas, or a failed token move whose address is
    /// short of it.
    private func waitsForGas(_ entry: FreshAddress.Entry) -> Bool {
        switch entry.state {
        case .needsGas: true
        case .failed: entry.symbol != nil && shortOfGas.contains(entry.id)
        default: false
        }
    }

    private func readShortOfGas() async {
        guard payGas != nil else { shortOfGas = []; return }
        var short: Set<String> = []
        for entry in live {
            guard case .failed = entry.state, entry.symbol != nil else { continue }
            if await book.gasToPay(entry) != nil { short.insert(entry.id) }
        }
        shortOfGas = short
    }

    /// What arrived at one address and where it is, as the Status line says it.
    static func status(_ entry: FreshAddress.Entry, book: FreshReceive) -> (words: String, ink: Color) {
        if let waiting = book.homeNeedsGas[entry.id] {
            // A dollar paid on Base or Robinhood with no ETH there for its move.
            let parts = waiting.split(separator: "|").map(String.init)
            let (symbol, place) = (parts.first ?? "USDC", parts.count > 1 ? parts[1] : "Base")
            return parts.count > 2
                // Across gave it back twice.
                ? (String(localized: "\(symbol) on \(place) couldn't move to Ethereum. It stays at this address."), DS.attentionInk)
                : (String(localized: "\(symbol) on \(place) needs a little ETH sent there to move."), DS.attentionInk)
        }
        if let from = book.homeMoving[entry.id] {
            // Paid on Base or Robinhood, on its way to Ethereum.
            return (String(localized: "On its way from \(from) to Ethereum."), DS.textSecondary)
        }
        let symbol = entry.token
        let railgun = FreshTx.railgunToken(symbol: symbol)
        // A dollar at cents, a coin at four places.
        func figure(_ amount: String) -> String {
            let dollar = symbol == "USDC" || symbol == "USDG"
            let decimals = railgun?.decimals ?? (symbol == "USDC" ? 6 : 18)
            guard let n = PrivateMoney.number(amount, decimals: decimals, places: dollar ? 2 : 4) else { return symbol }
            return "\(n) \(symbol)"
        }
        switch entry.state {
        case .waiting:
            return ("", DS.textSecondary)
        // A transaction out and not yet seen reads as the move under way it is.
        case .moving(let amount), .sent(let amount, _, _, _, _):
            return (String(localized: "\(figure(amount)) arrived, moving in…"), DS.textSecondary)
        // Railgun's screening lists a shield in about an hour.
        case .moved(let amount, _) where railgun != nil:
            return (String(localized: "\(figure(amount)) moving in · private in about an hour"), DS.textSecondary)
        // What went in once 0xBow's fee and the gas were paid, and who it
        // waits on, in grey: nobody waits on you.
        case .moved(let amount, let tx):
            let note = PrivateMoneyStore.shared.notes.first(where: { $0.tx == tx })
            let held = note.map { PrivateMoney.Ask(note: $0).figure }
            switch note?.status {
            case .approved: return (String(localized: "\(held ?? figure(amount)) private now"), DS.confirmInk)
            case .rejected: return (String(localized: "\(held ?? figure(amount)) not approved"), DS.destructiveInk)
            default: return (String(localized: "\(held ?? figure(amount)) being checked by Privacy Pools"), DS.textSecondary)
            }
        case .tooLittle(let amount):
            return (String(localized: "\(figure(amount)) arrived, too little to move"), DS.textSecondary)
        case .failed(let amount):
            return (String(localized: "\(figure(amount)) not moved"), DS.attentionInk)
        // USDC with no ETH for its gas, and too little private ETH to pay it.
        case .needsGas(let amount):
            return (String(localized: "\(figure(amount)) needs a little private ETH to move"), DS.attentionInk)
        }
    }
}

/// Where Privacy Pools' one-time address is watched: Base, Ethereum and
/// Robinhood on Ethereum's home chain, else its one network.
enum ReceivePools {
    /// Whether the pools stand on Ethereum's home chain as a release build
    /// serves them. The demo is a real account's picture, so a DEBUG build's
    /// Sepolia never names itself there (2026-12-05 walk: "On Sepolia").
    private static var onHome: Bool {
        let net = PrivacyNetwork.current(debugAsks: PrivateMove.debugNetwork)
        return net?.chainId == FreshTx.homeChain || net == nil || DemoMode.isActive
    }

    /// The same, one name each, for a sentence ("On Base, Ethereum and Robinhood").
    static var names: [String] {
        onHome ? ["Base", "Ethereum", "Robinhood"]
            : [PrivacyNetwork.current(debugAsks: PrivateMove.debugNetwork)?.name ?? ""]
    }

    /// A line a network: the tokens a one-time address moves in, and where
    /// (`FreshTx.homeOrigins`). USDC on Base and Ethereum, USDG on Robinhood.
    private static var table: [(on: String, tokens: String)] {
        onHome ? [(on: "Ethereum, Base", tokens: "ETH, USDC"), (on: "Robinhood", tokens: "ETH, USDG")]
            : [(on: PrivacyNetwork.current(debugAsks: PrivateMove.debugNetwork)?.name ?? "", tokens: "ETH")]
    }

    /// What a one-time address moves in, a door a line of `takes`: the tokens
    /// and the networks that line names, which is what Receive's questions
    /// ask of this place (`ReceiveAsk.Door`).
    static var doors: [ReceiveAsk.Door] {
        guard onHome else { return [.open(["ETH"], on: table.map(\.on))] }
        return [.open(["ETH", "USDC"], on: ["Ethereum", "Base"]), .open(["ETH", "USDG"], on: ["Robinhood"]),
                .open(FreshTx.railgunTokens.map(\.symbol), on: ["Ethereum"])]
    }

    /// Whether the address moves this token into Railgun, not the pool.
    static func intoRailgun(_ symbol: String) -> Bool {
        onHome && FreshTx.railgunTokens.contains { $0.symbol.uppercased() == symbol.uppercased() }
    }

    /// Where one token is taken, as the card's one line once that token is
    /// asked: "On · Ethereum, Base" for a dollar, and for a token the address
    /// moves into Railgun, that it goes there. Nil for a token the address
    /// does not move.
    static func takes(asked symbol: String) -> [ReceiveWords.Fact]? {
        let asked = symbol.uppercased()
        let on = String(localized: "On (network)", defaultValue: "On")
        guard onHome else { return asked == "ETH" ? takes : nil }
        if intoRailgun(asked) {
            return [.init(label: on, value: String(localized: "\("Ethereum"), into Railgun"))]
        }
        // The table, read for the token: each network that names it.
        let names = table.filter { $0.tokens.components(separatedBy: ", ").contains(asked) }.map(\.on)
        return names.isEmpty ? nil : [.init(label: on, value: names.joined(separator: ", "))]
    }

    /// **TAKES, EVERY TOKEN NAMED WITH ITS NETWORK.** "Takes" once, then a
    /// line a network: "ETH, USDC on Ethereum, Base". Never "and 4 more": a
    /// count names nothing, and the four are tokens someone may be about to
    /// send. Never the tokens on one line and the networks on another: that
    /// read as any token on any network, and USDG sent on Base is never
    /// moved in. The last line is what the same address moves into Railgun,
    /// read off the list itself so the card never names one that is not moved.
    static var takes: [ReceiveWords.Fact] {
        var lines = table.map { String(localized: "\($0.tokens) on \($0.on)") }
        if onHome {
            let tokens = FreshTx.railgunTokens.map(\.symbol).joined(separator: ", ")
            lines.append(String(localized: "\(String(localized: "\(tokens) on \("Ethereum")")), into Railgun"))
        }
        let takes = String(localized: "Takes (accepts)", defaultValue: "Takes")
        return lines.enumerated().map { n, words in .init(label: n == 0 ? takes : "", value: words) }
    }
}

/// **RECEIVE WITH NO ACCOUNT YET:** Privacy Pools alone, which
/// never needs your account: the page's name, then the place
/// as Receive draws it. No Pay the gas: no account of yours can pay.
struct ReceiveWithoutAccount: View {
    var inTray = false
    @Environment(\.modelContext) private var context
    @Environment(ShellChrome.self) private var chrome
    @State private var copied = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Receive")
                    .dsText(.heading34)
                    .foregroundStyle(DS.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, DS.Space.s2)
                let facts = ReceiveWords.facts(.pools, networks: ReceivePools.names.joined(separator: ", "),
                                               poolsTakes: ReceivePools.takes, pools: .current)
                // One card, as Receive's own page draws it.
                VStack(alignment: .leading, spacing: 0) {
                    MoveGroupWord(String(localized: "Private"))
                    ReceiveCard(id: "pools", name: ReceiveWords.name(.pools), mark: "brand-privacy-pools",
                                line: ReceiveWords.line(.pools), first: true, covered: false,
                                copy: copy, copied: copied) {
                        ReceivePoolsPlace(facts: facts)
                    }
                }
                .padding(.horizontal, -MovePlaceCards.out)
                .padding(.top, DS.Space.s2)
            }
            .padding(.horizontal, MoveSentence.sideInset(inTray))
            .padding(.top, inTray ? MoveDeck.slipAir : DS.Space.s6)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .scrollContentBackground(.hidden)
        .task {
            if PrivateMove.available, !DemoMode.isActive {
                await PrivateMoneyStore.shared.readYield(including: .ethereum)
            }
        }
        .task { await ReceivePoolsPlace.watch(context: context) }
    }

    private func copy() {
        guard ReceivePoolsPlace.copyNew(chrome) != nil else { return }
        withAnimation(DS.Motion.standard) { copied = true }
        Task {
            try? await Task.sleep(for: .milliseconds(1200))
            withAnimation(DS.Motion.standard) { copied = false }
        }
    }
}

/// **TACIT IS ONE PLACE, IN THE SHAPE OF EVERY OTHER.** The card's head and
/// its Copy are one address: the one any wallet can pay where Tacit takes
/// one, else your Tacit ID. Under it, that address's lines as every card says
/// them (Takes, On, Ready), then a line for each other way in: who pays it,
/// what it takes, and its own Copy or Get. Rows of two lines with a tail and
/// a Copy each read as a second card inside the card, and repeated the ID the
/// head already copies.
struct ReceiveTacitPlace: View {
    struct Address: Identifiable {
        let place: ReceiveWords.Place
        let address: String
        /// "Ethereum, Robinhood", "Ethereum, in minutes".
        let line: String
        var id: String { place.rawValue }
    }

    let addresses: [Address]
    /// The address the head copies: the one that answers what was asked.
    /// Nil where the card has none to give until its page makes it.
    let head: ReceiveWords.Place?
    let copiedPlace: String?
    let copy: (Address) -> Void
    /// Starfish's own address for any wallet, made on its page; nil for none.
    var starfish: (() -> Void)? = nil
    /// Your Tacit ID (`tacit1…`) and whose wallet made it; nil unread.
    var identity: (id: String, coSigner: String)? = nil
    var copyID: ((String) -> Void)? = nil
    /// The .wei name that points at this ID, once read.
    @State private var idName: String?
    /// The amount typed for a request, as Tacit writes TAC.
    @State private var requestTAC = ""
    @FocusState private var amountFocused: Bool
    @Environment(\.receiveOnCard) private var onCard

    /// The head copies your Tacit ID, which stands for the two addresses only
    /// Tacit pays.
    private var byID: Bool { identity != nil && (head == .tacit || head == .tacitETH) }

    /// The lines of the address the head copies.
    private var headFacts: [ReceiveWords.Fact] {
        guard let head else { return [] }
        if byID { return [ReceiveWords.paidBy(.tacit)] + ReceiveWords.tacitID }
        return ReceiveWords.facts(head, networks: "", poolsTakes: [], pools: .demo,
                                  tacitNetwork: TacitAccount.shared.reading?.receiveNetwork)
    }

    /// Every other address, each a line: the ID first where the head is not it.
    private var others: [Address] { addresses.filter { $0.place != head } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(headFacts, id: \.self) { fact in
                ReceiveFactLine(label: fact.label, value: fact.value)
            }
            // A name that points at your ID is one more way to be paid.
            if let idName {
                ReceiveFactLine(label: String(localized: "Name"), value: idName)
            }
            if !byID, let identity, let copyID {
                way(from: ReceiveWords.line(.tacit), takes: "TAC, ETH", tail: identity.id,
                    copied: copiedPlace == Self.identityPlace, says: Text("Copy your Tacit ID")) { copyID(identity.id) }
            }
            ForEach(others) { item in
                way(from: ReceiveWords.line(item.place), takes: ReceiveWords.takes(item.place), tail: item.address,
                    copied: copiedPlace == item.id,
                    says: Text("Copy the Tacit address for \(ReceiveWords.name(item.place))")) { copy(item) }
            }
            if let starfish {
                Button {
                    DSHaptic.tap()
                    starfish()
                } label: {
                    // The head's address already is any wallet's: this one is
                    // for the tokens that address does not take.
                    ReceiveFactLine(label: head == .tacitDeposit ? String(localized: "Other tokens") : String(localized: "From any wallet"),
                                    value: String(localized: "Get an address")) {
                        // A line that goes somewhere says so, as every push row does.
                        Image(systemName: "chevron.right").dsGlyph(.tick, weight: .bold)
                            .foregroundStyle(DS.textSecondary)
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(RowPress())
                .accessibilityElement(children: .combine)
            }
            if let whole = TacitAccount.shared.reading?.tacitAddress, !DemoMode.isActive || TacitWalk.on {
                requestRow(whole)
            }
        }
        // The inline "Copied" is said, not only drawn (spec 2026-12-10 item 41).
        .onChange(of: copiedPlace) { _, now in
            if now != nil { AccessibilityNotification.Announcement(String(localized: "Copied")).post() }
        }
        .padding(.bottom, DS.Space.s4)
        .task(id: identity?.id) {
            guard let identity else { return }
            idName = await WeiNamesSource.tacitName(owner: identity.coSigner, pointingAt: identity.id)
        }
    }

    /// **ONE MORE WAY IN, ON ONE LINE.** Who pays it at the leading edge, in
    /// the label's grey; what it takes; its Copy. Copied, it shows the
    /// address's end to check by, as the head does. A name and an ID only: no
    /// bitcoin is held, shown or received here. A pay field on Tacit reads
    /// the ID's chain lane for TAC and its pool lane for ETH
    /// (`dapp/pool-recipient.js`, `payRecipient` here), so the ID's one line
    /// stands for both.
    private func way(from: String, takes: String, tail: String, copied: Bool, says: Text,
                     copy: @escaping () -> Void) -> some View {
        Button(action: copy) {
            ReceiveFactLine(label: from, value: copied ? AddressTail.short(tail) : takes) {
                (copied ? Text("Copied") : Text("Copy"))
                    .dsText(.label15)
                    .fontWeight(.semibold)
                    .foregroundStyle(copied && !onCard ? DS.confirmInk : onCard ? DS.textPrimary : DS.moveInk)
                    .contentTransition(.opacity).fixedSize()
            }
        }
        .buttonStyle(RowPress())
        .accessibilityLabel(says)
    }

    /// What `copiedPlace` reads while the ID's Copied stands.
    static let identityPlace = "tacitID"

    /// **REQUEST (2026-12-08).** An amount, and the link Tacit's own Request
    /// card makes (`TacitPayLink`): anyone opens it on Tacit's site, or pastes
    /// it into Send here, and pays you on the Tacit chain. Not in the demo:
    /// its sample address is no one's to be paid.
    private func requestRow(_ whole: String) -> some View {
        let amount = TacitPayLink.amountText(requestTAC)
        let link = TacitPayLink.link(to: whole, tac: amount)
        return HStack(spacing: DS.Space.s2) {
            // The label's grey, as every line of the card: the amount and
            // Share beside it say what it makes.
            Text("Request").dsText(.label15).foregroundStyle(DS.textSecondary).lineLimit(1).fixedSize()
            Spacer(minLength: DS.Space.s2)
            TextField(String(localized: "Amount"), text: $requestTAC)
                .keyboardType(.decimalPad)
                .dsText(.label15).monospacedDigit()
                .multilineTextAlignment(.trailing)
                .foregroundStyle(requestTAC.isEmpty || amount != nil ? DS.textPrimary : DS.attentionInk)
                .tint(DS.moveInk)
                .frame(maxWidth: 96)
                .focused($amountFocused)
                .accessibilityLabel(Text("TAC to request"))
            if !requestTAC.isEmpty {
                Text(verbatim: "TAC").dsText(.label15).foregroundStyle(DS.textSecondary)
            }
            if let link {
                ShareLink(item: link,
                          message: Text(amount.map { String(localized: "Pay \($0) TAC") } ?? String(localized: "Pay me in TAC"))) {
                    Text("Share").dsText(.label15).fontWeight(.semibold)
                        .foregroundStyle(onCard ? DS.textPrimary : DS.moveInk)
                }
                .buttonStyle(RowPress())
                .simultaneousGesture(TapGesture().onEnded { amountFocused = false; DSHaptic.tap() })
            }
        }
        .frame(minHeight: ReceivePlace<EmptyView>.lineHeight)
        .contentShape(Rectangle())
        .onTapGesture { amountFocused = true }
        // The row's tap only focuses the amount, which VoiceOver reaches as
        // its own field; this names that act for anyone who lands on the row.
        .accessibilityAction(named: Text("Type an amount")) { amountFocused = true }
    }
}
