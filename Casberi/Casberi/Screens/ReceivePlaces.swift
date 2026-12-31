import SwiftData
import SwiftUI

/// **THE DECK, WHEREVER YOU CAN BE PAID (owner, 2026-12-15: "it should be all
/// those cards that are already there").** Every place you have, Private
/// first and then Public: on Home, in place of the cards you hold
/// (`HomeReceive`), and on Receive's page, which a few doors off Home still
/// open, as two groups.
///
/// **RECEIVE IS EVERY PLACE, IN ONE STACK (amending Move's Receive).** Each
/// is its name, what it takes or who can pay it, and Copy; a tap opens its
/// labelled lines (`ReceiveWords.facts`), and Privacy Pools carries its
/// Status lines there.
///
/// **ASKED, THE CARDS ANSWER (`ReceiveAsk`).** On Home, Token and Network
/// stand where the balance does (`HomeReceivePicks`): a card with an address
/// that fits the token and the network picked stays lit and says who can pay
/// it, and the rest go dark, where they stand. A dark card still opens, and
/// says what it would take.
struct ReceivePlaces: View {
    /// The air over Receive's own page, so its first card stands where Home's
    /// and Move's do (measured against Home).
    static let seat: CGFloat = 136

    let account: String
    /// The networks your one public address is good on from this device.
    let networks: [YourAccountOp.Network]
    /// The open card, nil or "" for none.
    @Binding var front: String?
    let payGas: (_ address: String, _ eth: String) -> Void
    /// On Home: one stack, Safe its last card. False on Receive's own page.
    var home = false
    /// The rows Home's cards are tall, which these share.
    var lines = 0
    /// Home's view: Private's places or Safe, each where its money stood. Nil
    /// draws both.
    var lens: HoldingsLens? = nil
    /// The rows Safe's card has on Home's Public.
    var safeRows = 1

    /// Whether this phone has a private place to be paid at.
    static var hasPrivate: Bool {
        PrivateMove.freshAvailable || DemoMode.isActive || RailgunPocket.available
            || (AztecProver.isAvailable && AztecAccountStore.shared.shown.address != nil) || TacitAccount.shared.reading != nil
    }

    /// The private places this phone can be paid at, A–Z.
    static var privateStack: [String] {
        let aztec = AztecProver.isAvailable ? AztecAccountStore.shared.shown.address : nil
        // The demo has no private balance on Ethereum, yet it shows the
        // place it would have (user, 2026-11-21); its copy says the demo
        // acts later.
        let poolsRow = PrivateMove.freshAvailable || DemoMode.isActive
        return [aztec != nil ? "aztec" : nil, poolsRow ? "pools" : nil,
                RailgunPocket.available ? "railgun" : nil, TacitAccount.shared.reading != nil ? "tacit" : nil].compactMap { $0 }
    }

    /// The cards a view of Home's shows, in their order: Private's places,
    /// then Safe where the view has it.
    static func shown(_ lens: HoldingsLens?) -> [String] {
        let order = lens == .publicly ? [] : homeOrder(privateStack)
        return order + (lens == .privately && !order.isEmpty ? [] : ["public"])
    }

    /// Every address a card gives out, as what it takes and who can pay it:
    /// what the questions are asked of. Only the addresses the card offers
    /// now, so it is never lit for one it would not give.
    static func doors(_ id: String, safeOn: [String] = YourAccountOp.networks.filter { !$0.isTest }.map(\.name)) -> [ReceiveAsk.Door] {
        switch id {
        case "aztec": return [.aztec]
        case "pools": return ReceivePools.doors
        case "railgun": return [.railgun]
        case "public": return [.public.on(safeOn)]
        case "tacit":
            guard let tacit = TacitAccount.shared.reading else { return [] }
            var doors: [ReceiveAsk.Door] = [.tacit, .tacitETH]
            if !tacit.receive.isEmpty, TacitFirstPool.takesDeposits {
                doors.append(.tacitDeposit.on([tacit.receiveNetwork].compactMap { $0 }.filter { !$0.isEmpty }))
            }
            if TacitStarfish.shared.reading != nil { doors.append(.starfish) }
            if starfishOffered { doors.append(.starfishOpen(TacitStarfish.order)) }
            return doors
        default: return []
        }
    }

    /// Which of Tacit's addresses a door is; nil for the one Starfish makes
    /// for a token, which there is none of until it is asked for.
    static func tacitPlace(_ door: ReceiveAsk.Door) -> ReceiveWords.Place? {
        switch door.from {
        case .anyWallet: return door.toMake ? nil : .tacitDeposit
        case .tacit: return door.takes == ReceiveAsk.Door.tacit.takes ? .tacit : .tacitETH
        case .starfish: return .starfish
        case .aztec, .railgun: return nil
        }
    }

    /// How soon a card's money is ready, once a token and a network are both
    /// asked: before that a card can stand for two addresses of two speeds.
    static func soon(_ id: String, _ ask: ReceiveAsk, _ doors: [ReceiveAsk.Door]) -> String? {
        guard let token = ask.token, ask.network != nil, let door = ask.door(doors) else { return nil }
        switch id {
        case "public": return ReceiveWords.soon(.public)
        case "aztec": return ReceiveWords.soon(.aztec)
        // Moved into Railgun it never waits on the pool.
        case "pools": return ReceivePools.intoRailgun(token) ? nil : ReceiveWords.soon(.pools)
        case "tacit": return tacitPlace(door).flatMap(ReceiveWords.soon)
        default: return nil
        }
    }

    /// The name a card wears, by its id.
    static func name(_ id: String) -> String {
        switch id {
        case "aztec": ReceiveWords.name(.aztec)
        case "pools": ReceiveWords.name(.pools)
        case "railgun": ReceiveWords.name(.railgun)
        case "tacit": "Tacit"
        default: "Safe"
        }
    }

    /// Starfish makes an address any wallet can pay: your co-signer's keys do.
    private static var starfishOffered: Bool { !YourAccountFacts.coSigners.isEmpty || TacitStarfish.shared.shows }

    @Environment(ShellChrome.self) private var chrome
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Which place's Copy reads "Copied" just now.
    @State private var copied: String?
    /// Money that reached a card while the deck showed (spec item 5).
    @State private var landed: ReceiveArrivals.Landed?
    /// Railgun's 0zk address once read (demo, a warm engine, or a copy).
    @State private var railgunAddress: String?
    /// The Privacy Pools address Copy last made here: the card shows its end
    /// to check by, and Share sends that one, never a new one.
    @State private var poolsAddress: String?

    var body: some View {
        // **PRIVATE FIRST, IN EVERY LIST (user, 2026-12-08).**
        let stack = Self.privateStack
        let privateShown = !stack.isEmpty
        // Home's order, so each card stands where its money stood.
        let order = lens == .publicly ? [] : Self.homeOrder(stack)
        let ids = order + (lens == .privately && !order.isEmpty ? [] : ["public"])
        let opens = home ? ids : stack
        let shared = Binding<String>(get: { front.flatMap { opens.contains($0) ? $0 : nil } ?? "" },
                                     set: { front = $0 })
        let at: (String) -> (index: Int, count: Int)? = { id in
            ids.firstIndex(of: id).map { (index: $0 + 1, count: ids.count) }
        }
        Group {
            if home {
                homeCards(order: order, ids: ids, shared: shared, at: at)
            } else {
                page(order: order, shared: shared, at: at, privateShown: privateShown)
            }
        }
        // Privacy Pools' minimums, rates and fee for its lines, read once a
        // minute at most (`PrivateMoneyStore.readYield`), and its one-time
        // addresses looked at while the deck shows (spec item 3).
        .task {
            if PrivateMove.available, !DemoMode.isActive {
                await PrivateMoneyStore.shared.readYield(including: .ethereum)
            }
        }
        .task {
            if PrivateMove.freshAvailable { await ReceivePoolsPlace.watch(context: context) }
        }
        // Money that lands while the deck shows brings its card up (spec item 5).
        .task { await watchArrivals() }
    }

    /// Home's Private lists its places by what they hold; a place Home does
    /// not list keeps its A–Z place after them.
    private static func homeOrder(_ stack: [String]) -> [String] {
        let listed = FeedScreen.privatePlaces.map(\.id).filter(stack.contains)
        return listed + stack.filter { !listed.contains($0) }
    }

    private func arrived(_ id: String) -> ReceiveCardNews? { landed?.place == id ? landed?.news : nil }

    /// Receive's own page: Home's cards under the word Private, and Safe's
    /// under Public, as Send lists them. On the page itself, no box round
    /// them: the app has none anywhere else.
    @ViewBuilder
    private func groups(order: [String], shared: Binding<String>, at: @escaping (String) -> (index: Int, count: Int)?,
                        privateShown: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if privateShown {
                MoveGroupWord(String(localized: "Private"))
                VStack(spacing: 0) {
                    ForEach(Array(order.enumerated()), id: \.element) { n, id in
                        card(id, ids: order, shared: shared, position: at(id))
                            .receiveAnswers(HomeReceive.shared.ask, Self.doors(id), of: id, turn: n)
                    }
                }
                .environment(\.homeStack, HomeStack(cards: order.count, lines: HomeHeadShape.lines))
            }
            MoveGroupWord(String(localized: "Public"))
                .padding(.top, privateShown ? DS.Space.s4 : 0)
            let nowhere = networks.isEmpty
            ReceiveCard(id: "public", name: "Safe", mark: "brand-safe",
                        // Never an address the account cannot follow,
                        // and never one without its networks.
                        line: nowhere ? String(localized: "Not on any network from this \(ThisDevice.name) yet")
                            : ReceiveWords.line(.public),
                        tail: nowhere ? nil : AddressTail.short(account),
                        first: true, covered: false, position: at("public"), arrival: arrived("public"),
                        address: nowhere || YourAccountDemo.isDemo(account) ? nil : account,
                        copy: nowhere ? nil : copyPublic, copied: copied == "public", later: later) {
                if !nowhere { ReceivePlace(facts: facts(.public)) }
            }
            .receiveAnswers(HomeReceive.shared.ask, Self.doors("public", safeOn: networks.map(\.name)), of: "public", turn: order.count)
        }
        .padding(.horizontal, -MovePlaceCards.out)
    }

    /// **RECEIVE'S OWN PAGE ASKS AS HOME DOES.** Token and Network stand in
    /// the air over the first card, where Home's stand over its cards, and a
    /// picker's list takes the groups' place. Private and Public are both on
    /// this page, so every place that answers is in the one list.
    @ViewBuilder
    private func page(order: [String], shared: Binding<String>, at: @escaping (String) -> (index: Int, count: Int)?,
                      privateShown: Bool) -> some View {
        let receive = HomeReceive.shared
        let places: [(id: String, doors: [ReceiveAsk.Door])] = order.map { (id: $0, doors: Self.doors($0)) }
            + [(id: "public", doors: Self.doors("public", safeOn: networks.map(\.name)))]
        let asks = places.count > 1
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if asks {
                    ReceivePickers(ask: receive.ask, picking: receive.picking) { side in
                        withAnimation(DS.Motion.standard) { receive.picking = receive.picking == side ? nil : side }
                    } clear: { side in
                        withAnimation(DS.Motion.standard) { receive.ask = receive.ask.without(side == .token) }
                        HomeReceive.keep(receive.ask)
                    }
                }
            }
            // The first card stands where Home's does.
            .frame(height: Self.seat, alignment: .leading)
            if asks, let pick = receive.picking {
                ReceivePickList(pick: pick, places: places, held: Self.heldPrivately, ask: receive.ask) { next in
                    withAnimation(reduceMotion ? nil : DS.Motion.standard) {
                        receive.ask = next
                        receive.picking = nil
                        HomeReceive.keep(next)
                        if let one = next.only(places) { front = one }
                    }
                }
                .padding(.horizontal, -MovePlaceCards.out)
                .transition(.opacity)
            } else {
                groups(order: order, shared: shared, at: at, privateShown: privateShown)
            }
        }
        .modifier(ReceiveTravelSpace())
        // It opens on what was last asked, as Home's does.
        .onAppear { receive.ask = HomeReceive.last(places.map(\.doors)); receive.picking = nil }
        .onDisappear { receive.ask = ReceiveAsk(); receive.picking = nil }
    }

    /// The tokens held in the private places, for the token list's lead.
    @MainActor static var heldPrivately: [String] {
        PrivateMoneyStore.shared.rows.filter { $0.kind == .held }.map(\.symbol)
            + RailgunHoldings.shared.shown.map(\.symbol)
            + AztecAccountStore.shared.privateHeld.map(\.name)
    }

    // MARK: - Home

    /// The stack where the cards you hold stood, at their height. **ONE
    /// RECEIVE: EVERY PLACE YOU ARE PAID AT IS HERE,** the private cards as
    /// they stand in Private, and Safe under them as a card of its own, since
    /// Private and Public are always apart. Nobody has to know which view
    /// holds the card that takes what they are paid in.
    private func homeCards(order: [String], ids: [String], shared: Binding<String>,
                           at: @escaping (String) -> (index: Int, count: Int)?) -> some View {
        // Both groups on the page: Safe stands apart, under the private stack.
        let apart = !order.isEmpty && ids.contains("public")
        return VStack(spacing: 0) {
            // Each group under its word, as Send's are.
            if apart { MoveGroupWord(String(localized: "Private")).modifier(HomeTurnWord()) }
            VStack(spacing: 0) {
                ForEach(Array(order.enumerated()), id: \.element) { n, id in
                    card(id, ids: order, shared: shared, position: at(id))
                        .receiveAnswers(HomeReceive.shared.ask, Self.doors(id), of: id, turn: n)
                        .modifier(HomeCardTurn(place: n, back: true))
                        .modifier(CardDepth(ahead: order.count - 1 - n))
                }
            }
            .environment(\.homeStack, HomeStack(cards: order.count, lines: lines))
            if ids.contains("public") {
                // The space between the groups says its reason, as Send's
                // does: a bare gap read as a mistake.
                if apart {
                    MoveGroupWord(String(localized: "Public"))
                        .padding(.top, DS.Space.s4)
                        .modifier(HomeTurnWord())
                }
                card("public", ids: ["public"], shared: shared, position: at("public"), shuts: apart)
                    .receiveAnswers(HomeReceive.shared.ask, Self.doors("public", safeOn: networks.map(\.name)), of: "public", turn: order.count)
                    .modifier(HomeCardTurn(place: order.count, back: true))
                    .environment(\.homeStack, apart ? HomeStack() : HomeStack(aloneIn: lines, rows: safeRows))
            }
        }
        .homePlaceCards()
        // The word stands in the air the pickers left over the cards, so the
        // first card is where it stood before Receive turned it. Larger
        // text has no such air: there the cards step down for the word.
        .padding(.top, apart && typeSize <= .large ? -MoveGroupWord.height : 0)
    }

    // MARK: - The places

    /// One place's card, in the deck's order.
    @ViewBuilder
    private func card(_ id: String, ids: [String], shared: Binding<String>,
                      position: (index: Int, count: Int)?, shuts: Bool = false) -> some View {
        let first = ids.first == id
        // The last card runs on to its own foot.
        let covered = ids.last != id
        switch id {
        case "aztec":
            if let aztec = AztecProver.isAvailable ? AztecAccountStore.shared.shown.address : nil {
                ReceiveCard(id: "aztec", name: ReceiveWords.name(.aztec), mark: "brand-aztec",
                            line: ReceiveWords.line(.aztec), tail: AddressTail.short(aztec),
                            front: shared, first: first, covered: covered,
                            position: position, arrival: arrived("aztec"),
                            address: DemoMode.isActive ? nil : aztec, copy: { copyAztec(aztec) },
                            copied: copied == "aztec", later: later) {
                    ReceivePlace(facts: facts(.aztec))
                }
                // Left open, it is being waited on: Aztec is read every half
                // minute, which is how a payment in is noticed. Not at once,
                // so a look at its lines starts no engine.
                .task(id: shared.wrappedValue == "aztec") {
                    guard shared.wrappedValue == "aztec", !DemoMode.isActive, AztecProver.isAvailable else { return }
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(30))
                        guard !Task.isCancelled else { return }
                        await AztecAccountStore.shared.refresh()
                    }
                }
            }
        case "pools":
            // A one-time address; what arrives moves in by itself.
            // A shut card says its newest Status (spec item 4). Its Copy
            // makes or finds an address never used, open or shut.
            ReceiveCard(id: "pools", name: ReceiveWords.name(.pools), mark: "brand-privacy-pools",
                        line: ReceiveWords.line(.pools), tail: poolsAddress.map { AddressTail.short($0) },
                        front: shared, first: first, covered: covered, position: position,
                        news: ReceivePoolsPlace.news(FreshReceive.shared), arrival: arrived("pools"),
                        address: poolsAddress,
                        copy: {
                            guard let made = ReceivePoolsPlace.copyNew(chrome) else { return }
                            poolsAddress = made
                            markCopied("pools")
                        },
                        copied: copied == "pools", least: poolsLeast, later: later) {
                ReceivePoolsPlace(facts: facts(.pools), payGas: { address, eth in payGas(address, eth) })
            }
            // Opened, it has an address to share: the one its Copy gives, and
            // the next once money has reached that one.
            .task(id: shared.wrappedValue == "pools" ? FreshReceive.shared.entries.filter { $0.state == .waiting }.count : -1) {
                guard shared.wrappedValue == "pools", !DemoMode.isActive,
                      let made = FreshReceive.shared.unusedCurrent()?.address else { return }
                withAnimation(DS.Motion.standard) { poolsAddress = made }
            }
        case "railgun":
            // Your 0zk address, the same every time; only a Railgun
            // balance pays it. Its tail, and its Share, once the address has
            // been read: Copy reads it, and no engine is opened for a look.
            ReceiveCard(id: "railgun", name: ReceiveWords.name(.railgun), mark: "brand-railgun",
                        line: ReceiveWords.line(.railgun), tail: railgunAddress.map { AddressTail.short($0) },
                        front: shared, first: first, covered: covered, position: position,
                        arrival: arrived("railgun"), address: DemoMode.isActive ? nil : railgunAddress,
                        copy: copyRailgun, copied: copied == "railgun", later: later) {
                ReceivePlace(facts: facts(.railgun))
            }
            .task {
                guard railgunAddress == nil else { return }
                if DemoMode.isActive { railgunAddress = ReceiveDemo.privateAddress }
                else if RailgunEngine.shared.isOpen { railgunAddress = try? await RailgunPocket.privateAddress() }
            }
        case "tacit":
            if let tacit = TacitAccount.shared.reading {
                // One place, a line an address (2026-12-07).
                let lines: [ReceiveTacitPlace.Address] = [
                    .init(place: .tacit, address: tacit.chainAddress ?? "", line: String(localized: "Tacit chain")),
                    .init(place: .tacitETH, address: tacit.address, line: "Ethereum, Robinhood"),
                    .init(place: .tacitDeposit, address: tacit.receive,
                          line: tacit.receiveNetwork.flatMap { $0.isEmpty ? nil : String(localized: "\($0), in minutes") }
                              ?? String(localized: "In minutes")),
                    // Starfish, Tacit's second chain, once it has been read.
                    .init(place: .starfish, address: TacitStarfish.shared.reading?.address ?? "", line: "Starfish"),
                ].filter { !$0.address.isEmpty }
                // Your Tacit ID stands for the two only Tacit pays, once read.
                .filter { tacit.tacitAddress == nil || ($0.place != .tacit && $0.place != .tacitETH) }
                // ETH sent to the pool's address is new money in Tacit's first
                // pool, so the address is given to no one while it takes none.
                .filter { $0.place != .tacitDeposit || TacitFirstPool.takesDeposits }
                // **ITS COPY IS THE ONE ANYONE CAN PAY (owner, 2026-12-15:
                // "we should pick one of its addresses to show"; retiring the
                // 14th's bare head).** ETH from any wallet. The two only
                // Tacit can pay are lines in the open card. With no such
                // address it is your Tacit ID, as Aztec's and Railgun's Copy
                // is an address only they can pay; any wallet's is Starfish's
                // Get, in the open card.
                let paid = lines.first { $0.place == .tacitDeposit }
                let id = tacit.tacitAddress
                let copyID: (String) -> Void = { id in
                    // The demo's ID is no one's (as its addresses).
                    if DemoMode.isActive { actsLater(); return }
                    DSPasteboard.copy(id)
                    DSHaptic.tap()
                    markCopied(ReceiveTacitPlace.identityPlace)
                }
                // **ASKED, IT IS THE ADDRESS THAT ANSWERS.** Asked TAC, the card
                // stood lit and its Copy still gave the address that takes
                // ETH alone. Nil is Starfish's, which its page makes first.
                let door = HomeReceive.shared.ask.door(Self.doors("tacit"))
                let head: ReceiveWords.Place? = door == nil ? (paid != nil ? .tacitDeposit : id != nil ? .tacit : nil)
                    : door.flatMap(Self.tacitPlace)
                let byID = id != nil && (head == .tacit || head == .tacitETH)
                let given = byID ? nil : lines.first { $0.place == head }
                let address = byID ? id : given?.address
                ReceiveCard(id: "tacit", name: "Tacit", mark: "brand-tacit",
                            line: head.map { $0 == .starfish ? ReceiveWords.from(.starfish) : ReceiveWords.line($0) }
                                ?? ReceiveWords.line(door == nil ? .tacit : .tacitDeposit),
                            tail: address.map { AddressTail.short($0) },
                            front: shared, first: first, covered: covered, position: position,
                            arrival: arrived("tacit"), address: DemoMode.isActive ? nil : address,
                            copy: byID ? id.map { id in { copyID(id) } } : given.map { item in { copyTacit(item) } },
                            copied: copied == (byID ? ReceiveTacitPlace.identityPlace : head?.rawValue ?? "none"), later: address == nil ? nil : later) {
                    ReceiveTacitPlace(addresses: lines, head: head, copiedPlace: copied, copy: copyTacit,
                                      // Your co-signer's Starfish keys make it.
                                      starfish: !Self.starfishOffered ? nil : {
                                          chrome.moveStarfishReceive = "ETH"
                                          chrome.moveTray = true
                                      },
                                      identity: tacit.tacitAddress.map { ($0, tacit.coSigner) },
                                      copyID: copyID)
                }
            }
        case "public":
            // Never an address the account cannot follow, and never one
            // without its networks.
            let nowhere = networks.isEmpty
            ReceiveCard(id: "public", name: "Safe", mark: "brand-safe",
                        line: nowhere ? String(localized: "Not on any network from this \(ThisDevice.name) yet")
                            : ReceiveWords.line(.public),
                        tail: nowhere ? nil : AddressTail.short(account),
                        // Alone, it stands open: there is nothing else to see.
                        // Under the private cards it opens and shuts as they do.
                        front: ids.count == 1 && !shuts ? nil : shared, first: first, covered: covered, position: position, arrival: arrived("public"),
                        address: nowhere || YourAccountDemo.isDemo(account) ? nil : account,
                        copy: nowhere ? nil : copyPublic, copied: copied == "public", later: later) {
                if !nowhere { ReceivePlace(facts: facts(.public)) }
            }
        default:
            EmptyView()
        }
    }

    // MARK: - Copy

    /// The demo's addresses are no one's: its Share says so, as its Copy does.
    private var later: (() -> Void)? { DemoMode.isActive || YourAccountDemo.isDemo(account) ? { actsLater() } : nil }

    private func actsLater() { chrome.flash(YourAccountDemo.actsLater) }

    private func copyAztec(_ aztec: String) {
        if DemoMode.isActive { actsLater(); return }
        DSPasteboard.copy(aztec)
        DSHaptic.tap()
        markCopied("aztec")
    }

    private func copyTacit(_ item: ReceiveTacitPlace.Address) {
        if DemoMode.isActive { actsLater(); return }
        DSPasteboard.copy(item.address)
        DSHaptic.tap()
        markCopied(item.place.rawValue)
    }

    private func copyRailgun() {
        Task { @MainActor in
            let address = DemoMode.isActive ? ReceiveDemo.privateAddress
                : try? await RailgunPocket.privateAddress()
            guard let address else { chrome.flash(String(localized: "Railgun did not answer"), tone: .failure); return }
            railgunAddress = address
            DSPasteboard.copy(address)
            DSHaptic.tap()
            markCopied("railgun")
        }
    }

    private func copyPublic() {
        // The demo's address holds no key: money sent there is lost, so it
        // is never copied.
        if YourAccountDemo.isDemo(account) { actsLater(); return }
        DSPasteboard.copy(account)
        DSHaptic.tap()
        markCopied("public")
    }

    /// Long enough to read the rule and the address's end on the card.
    private func markCopied(_ place: String) {
        withAnimation(DS.Motion.standard) { copied = place }
        Task {
            try? await Task.sleep(for: .seconds(4))
            if copied == place { withAnimation(DS.Motion.standard) { copied = nil } }
        }
    }

    // MARK: - Money arriving

    /// Every 10 s while the deck shows: money that landed brings its card to
    /// the front, says "Received $120 · just now" with one success, and
    /// settles to grey 8 s later (spec item 5).
    private func watchArrivals() async {
        guard !DemoMode.isActive else { return }
        var mark = ReceiveArrivals.mark(context, account: account)
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            guard let now = ReceiveArrivals.take(context, account: account, since: &mark) else { continue }
            withAnimation(DS.Motion.glide) {
                // Alone, Public stands open already: its money shuts no private card.
                if home || now.place != "public" { front = now.place }
                landed = now
            }
            DSHaptic.success()
            AccessibilityNotification.Announcement(String(localized: "Received \(now.news.words)")).post()
            Task {
                try? await Task.sleep(for: .seconds(8))
                if landed == now {
                    withAnimation(DS.Motion.standard) { landed?.settled = true }
                }
            }
        }
    }

    // MARK: - Words

    private func facts(_ place: ReceiveWords.Place) -> [ReceiveWords.Fact] {
        // Asked a token it takes, Privacy Pools says that token's lines alone.
        // Receive's own page asks too, so it answers the same way.
        let asked = place == .pools ? HomeReceive.shared.ask.token : nil
        let one = asked.flatMap { ReceivePools.takes(asked: $0) }
        // A token the address moves into Railgun never enters the pool: its
        // one line, and none of the pool's minimum, time, yield or gas.
        if let one, let asked, ReceivePools.intoRailgun(asked) { return [ReceiveWords.paidBy(.anyWallet, on: ReceiveAsk.Door.ethereum)] + one }
        return ReceiveWords.facts(place, networks: place == .pools ? ReceivePools.names.joined(separator: ", ") : networkNames,
                           poolsTakes: one ?? ReceivePools.takes, pools: .current,
                           tacitNetwork: TacitAccount.shared.reading?.receiveNetwork,
                           poolsGasCovered: poolsGasCovered, asked: one == nil ? nil : asked)
    }

    /// Privacy Pools' minimum for the token asked, which Share says too: less
    /// is never moved in, and whoever pays is the one who has to know.
    private var poolsLeast: String? {
        guard let asked = HomeReceive.shared.ask.token, ReceivePools.takes(asked: asked) != nil,
              !ReceivePools.intoRailgun(asked) else { return nil }
        return ReceiveWords.Pools.current.leastWords(for: asked)
    }

    /// Private ETH that can top a one-time address up for its gas on
    /// Ethereum (`FreshReceive`), where alone the app pays it.
    private var poolsGasCovered: Bool {
        guard !DemoMode.isActive else { return false }
        let store = PrivateMoneyStore.shared
        return (Decimal(string: store.spendable(chainId: FreshTx.homeChain)) ?? 0) >= Decimal(string: "0.001")!
    }

    /// "Base, Ethereum, Robinhood": where the public address is good.
    private var networkNames: String { networks.map(\.name).joined(separator: ", ") }
}

/// The balance at the head of a page of Move's, drawn as Home draws its own
/// (`HomeArrivalBalance`), so nothing moves as a page opens. Not a button
/// here: Home's hides your balances.
struct MoveHomeBalance: View {
    let usd: Double?
    /// Your whole balance: Home sizes every view's figure by it, so a side
    /// is drawn at the size the whole is.
    var whole: Double? = nil

    private func sized(_ words: String) -> some View {
        DSMoneyText(words: words, style: .price104).lineLimit(1).minimumScaleFactor(0.35)
            .frame(maxHeight: HomeArrivalBalance.tallest)
    }

    var body: some View {
        let words = usd.map { WalletValue.exactMoney($0) } ?? BalancePrivacy.mask
        HStack(alignment: .top, spacing: DS.Space.s2) {
            sized(String(WalletValue.exactMoney(max(whole ?? 0, usd ?? 0)).map { $0.isNumber ? "0" : $0 }))
                .hidden()
                .overlay(alignment: .leading) {
                    sized(words)
                        .foregroundStyle(DS.balanceInk)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                .clipped()
                .padding(.vertical, -DS.Space.s3 - DS.Space.s1)
            // Nothing stands beside it, as on Home (owner, 2026-12-23).
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

extension EnvironmentValues {
    /// Who can pay this card for what Receive was asked; nil while nothing is.
    @Entry var receiveSays: String? = nil
    /// How soon a lit card's money is ready, once a token and a network are asked.
    @Entry var receiveSoon: String? = nil
    /// The card does not answer what was asked: it gives up its Copy.
    @Entry var receiveDark = false
    /// What a card that does not answer would take, for its open head.
    @Entry var receiveLacks: String? = nil
    /// What was asked, as the words to send with a lit card's address.
    @Entry var receiveAsked: String? = nil
}

extension View {
    /// A card that does not answer what Receive was asked goes dark where it
    /// stands. Darker, never see-through: the card over it showed in it. It
    /// keeps its face, a step off the page, so it is still a card to open. A
    /// lit one says who can pay it for what was asked (`ReceiveCard`).
    /// `turn` is the card's place in the stack: the cards answer one after
    /// another, top down, so the eye is led to the ones left lit.
    func receiveAnswers(_ ask: ReceiveAsk, _ doors: [ReceiveAsk.Door], of id: String, turn: Int = 0) -> some View {
        let lit = ask.answers(doors)
        return colorMultiply(lit ? .white : DSDim.stepsBack)
            .environment(\.receiveSays, ask.who(doors).map(ReceiveWords.from))
            .environment(\.receiveLacks, ask.lacks(doors).map { ReceiveWords.lacks($0, asked: ask.token) })
            .environment(\.receiveAsked, lit ? ReceiveWords.asked(ask) : nil)
            .environment(\.receiveSoon, ReceivePlaces.soon(id, ask, doors))
            .environment(\.receiveDark, !lit)
            .animation(DS.Motion.standard.delay(Double(turn) * 0.06), value: lit)
    }
}
