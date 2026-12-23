import SwiftData
import SwiftUI

/// **THE DECK, WHEREVER YOU CAN BE PAID (owner, 2026-12-15: "it should be all
/// those cards that are already there").** Every place you have, Private
/// first and then Public, as one stack of cards. It stands behind your
/// balance on Move's screen (`MoveMenu`), and alone on Receive's page, which
/// iPad, the Mac and a few doors still open.
///
/// **RECEIVE IS EVERY PLACE, IN ONE STACK (prd §1946, amending §1929).** Each
/// is its name, what it takes or who can pay it, and Copy; a tap opens its
/// labelled lines (`ReceiveWords.facts`), and Privacy Pools carries its
/// Status lines there.
struct ReceivePlaces: View {
    let account: String
    /// The networks your one public address is good on from this device (§1442k).
    let networks: [YourAccountOp.Network]
    /// The open card, nil or "" for none.
    @Binding var front: String?
    /// Your balance lies over the last card, as a card in front of the
    /// stack: Public then opens and shuts like the rest. Alone, it is the
    /// last card, and stands open (owner, 2026-12-10: "this public card for
    /// safe can't be some little sliver").
    var behindMove = false
    let payGas: (_ address: String, _ eth: String) -> Void
    /// Make private, on Public's pocket: the money it acts on (Move's
    /// screen, owner 2026-12-17). Nil draws none.
    var makePrivate: (() -> Void)? = nil
    /// One of Public's tokens, put in Private (`PocketEnvelope`).
    var putPrivate: ((PocketEnvelope.Token) -> Void)? = nil
    @State private var envelope = PocketEnvelope()

    /// The pockets' totals as last shown, while a move between them rolls
    /// to the new ones, and what Private says came in (`PocketMove`).
    @State private var pocketFrom: PocketMove.Figures?
    @State private var pocketIn: Double?
    @State private var pocketSettled = false

    @Environment(ShellChrome.self) private var chrome
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Which place's Copy reads "Copied" just now (prd §1929).
    @State private var copied: String?
    /// Money that reached a card while the deck showed (spec item 5).
    @State private var landed: ReceiveArrivals.Landed?
    /// The first deck of a launch deals its stack (spec item 11).
    @State private var dealing = !ReceiveFront.dealt
    /// Railgun's 0zk address once read (demo, a warm engine, or a copy).
    @State private var railgunAddress: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // **PRIVATE FIRST, IN EVERY LIST (user, 2026-12-08).**
            let aztec = AztecProver.isAvailable ? AztecAccountStore.shared.shown.address : nil
            // The demo has no private balance on Ethereum, yet it shows the
            // place it would have (user, 2026-11-21); its copy says the demo
            // acts later.
            let poolsRow = PrivateMove.freshAvailable || DemoMode.isActive
            // Tacit's addresses, from its last reading (prd §1981).
            let tacit = TacitAccount.shared.reading
            let privateShown = poolsRow || RailgunPocket.available || aztec != nil || tacit != nil
            let stack = [aztec != nil ? "aztec" : nil, poolsRow ? "pools" : nil,
                         RailgunPocket.available ? "railgun" : nil, tacit != nil ? "tacit" : nil].compactMap { $0 }
            let ids = stack + ["public"]
            let opens = behindMove ? ids : stack
            let shared = Binding<String>(get: { front.flatMap { opens.contains($0) ? $0 : nil } ?? "" },
                                         set: { front = $0 })
            let at: (String) -> (index: Int, count: Int)? = { id in
                ids.firstIndex(of: id).map { (index: $0 + 1, count: ids.count) }
            }
            let news: (String) -> ReceiveCardNews? = { id in landed?.place == id ? landed?.news : nil }
            // **ONE DECK (owner, 2026-12-10, "A · Titles are cards").** Dealt
            // once a launch, never under Reduce Motion (spec item 11).
            // Each group's name is the card in front of its places (2026-12-17).
            let deck = stack + (privateShown ? ["private"] : []) + ["public", "publicTitle"]
            let deals = dealing && !reduceMotion
            let deal: (String) -> Int? = { id in deals ? deck.firstIndex(of: id) : nil }
            let home = BalancePrivacy.shared.hidden ? nil : MoveMenuFigures.shared.home
            // A–Z under Private, as every Move list (prd §1985).
            if privateShown { ReceivePocket {
            if let aztec {
                ReceiveCard(id: "aztec", name: ReceiveWords.name(.aztec), mark: "brand-aztec",
                            line: ReceiveWords.line(.aztec), tail: AddressTail.short(aztec),
                            tint: ReceiveCardTint.aztec, light: true, front: shared, first: stack.first == "aztec",
                            position: at("aztec"), arrival: news("aztec"),
                            address: DemoMode.isActive ? nil : aztec, copy: { copyAztec(aztec) },
                            copied: copied == "aztec", deal: deal("aztec")) {
                    ReceivePlace(facts: facts(.aztec))
                }
            }
            if poolsRow {
                // A one-time address; what arrives moves in by itself (prd §1560).
                // A shut card says its newest Status (spec item 4). Its Copy
                // makes or finds an address never used, open or shut.
                ReceiveCard(id: "pools", name: ReceiveWords.name(.pools), mark: "brand-privacy-pools",
                            line: ReceiveWords.line(.pools), tint: ReceiveCardTint.pools,
                            lightPageTint: ReceiveCardTint.poolsOnLight, light: true,
                            front: shared, first: stack.first == "pools", position: at("pools"),
                            news: ReceivePoolsPlace.news(FreshReceive.shared), arrival: news("pools"),
                            copy: { if ReceivePoolsPlace.copyNew(chrome) { markCopied("pools") } },
                            copied: copied == "pools", deal: deal("pools")) {
                    ReceivePoolsPlace(facts: facts(.pools), payGas: { address, eth in payGas(address, eth) })
                }
            }
            if RailgunPocket.available {
                // Your 0zk address, the same every time; only a Railgun
                // balance pays it (prd §1877). Its tail once the address has
                // been read, never an engine opened for it.
                ReceiveCard(id: "railgun", name: ReceiveWords.name(.railgun), mark: "brand-railgun",
                            line: ReceiveWords.line(.railgun), tail: railgunAddress.map { AddressTail.short($0) },
                            tint: ReceiveCardTint.railgun,
                            front: shared, first: stack.first == "railgun", position: at("railgun"),
                            arrival: news("railgun"), copy: copyRailgun, copied: copied == "railgun",
                            deal: deal("railgun")) {
                    ReceivePlace(facts: facts(.railgun))
                }
                .task {
                    guard railgunAddress == nil else { return }
                    if DemoMode.isActive { railgunAddress = ReceiveDemo.privateAddress }
                    else if RailgunEngine.shared.isOpen { railgunAddress = try? await RailgunPocket.privateAddress() }
                }
            }
            if let tacit {
                // One place, a line an address (2026-12-07).
                let lines: [ReceiveTacitPlace.Address] = [
                    .init(place: .tacit, address: tacit.chainAddress ?? "", line: String(localized: "Tacit chain")),
                    .init(place: .tacitETH, address: tacit.address, line: "Ethereum, Robinhood"),
                    .init(place: .tacitDeposit, address: tacit.receive,
                          line: tacit.receiveNetwork.flatMap { $0.isEmpty ? nil : String(localized: "\($0), in a few minutes") }
                              ?? String(localized: "In a few minutes")),
                    // Starfish, Tacit's second chain, once it has been read.
                    .init(place: .starfish, address: TacitStarfish.shared.reading?.address ?? "", line: "Starfish"),
                ].filter { !$0.address.isEmpty }
                // **ITS COPY IS THE ONE ANYONE CAN PAY (owner, 2026-12-15:
                // "we should pick one of its addresses to show"; retiring the
                // 14th's bare head).** ETH from any wallet. The two only
                // Tacit can pay are lines in the open card.
                let paid = lines.first { $0.place == .tacitDeposit }
                ReceiveCard(id: "tacit", name: "Tacit", mark: "brand-tacit",
                            line: paid == nil ? "TAC, ETH" : ReceiveWords.line(.tacitDeposit, tacitNetwork: tacit.receiveNetwork),
                            tail: paid.map { AddressTail.short($0.address) },
                            tint: ReceiveCardTint.tacit, light: true,
                            front: shared, first: stack.first == "tacit", position: at("tacit"),
                            arrival: news("tacit"), copy: paid.map { item in { copyTacit(item) } },
                            copied: copied == ReceiveWords.Place.tacitDeposit.rawValue, deal: deal("tacit")) {
                    ReceiveTacitPlace(addresses: lines, copiedPlace: copied, copy: copyTacit,
                                      // Your co-signer's Starfish keys make it.
                                      starfish: YourAccountFacts.coSigners.isEmpty && !TacitStarfish.shared.shows ? nil : {
                                          chrome.moveStarfishReceive = "ETH"
                                          chrome.moveMenu = false
                                          chrome.moveTray = true
                                      })
                }
            }
            ReceiveTitleCard(String(localized: "Private"), figure: pocketFrom?.privateUSD ?? home?.privateUSD, deal: deal("private"),
                             news: pocketIn.map { usd in
                                 let figure = String(MoneyArrival.plus(usd))
                                 return pocketSettled ? ReceiveCardNews(words: figure, ink: DS.textSecondary)
                                     : ReceiveCardNews(words: figure + " · " + String(localized: "just now"), ink: DS.confirmInk)
                             },
                             cue: envelope.held == nil ? nil
                                 : ReceiveCardNews(words: String(localized: "Drop it here"), ink: envelope.over ? DS.moveInk : DS.textSecondary))
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { envelope.pocket = $0 }
            // The pocket answers the token over it.
            .scaleEffect(envelope.over && !reduceMotion ? 1.02 : 1, anchor: .bottom)
            .animation(reduceMotion ? nil : DS.Motion.standard, value: envelope.over)
            .animation(reduceMotion ? nil : DS.Motion.standard, value: envelope.held)
            }
            let nowhere = networks.isEmpty
            ReceivePocket {
            ReceiveCard(id: "public", name: "Safe", mark: "brand-safe",
                        // Never an address the account cannot follow (§1442k),
                        // and never one without its networks (§1486).
                        line: nowhere ? String(localized: "Not on any network from this \(ThisDevice.name) yet")
                            : networkNames,
                        tail: nowhere ? nil : AddressTail.short(account),
                        tint: ReceiveCardTint.account, light: true, front: behindMove ? shared : nil,
                        // A pocket of its own under Private's, Public's name in front of it.
                        first: true, position: at("public"), arrival: news("public"),
                        address: nowhere || YourAccountDemo.isDemo(account) ? nil : account,
                        copy: nowhere ? nil : copyPublic, copied: copied == "public", deal: deal("public"),
                        cardShaped: !behindMove) {
                if !nowhere { ReceivePlace(facts: facts(.public)) }
            }
            ReceiveTitleCard(String(localized: "Public"), figure: pocketFrom?.publicUSD ?? home?.publicUSD, deal: deal("publicTitle"),
                             act: makePrivate.map { (String(localized: "Make private"), $0) },
                             beside: privateShown && !envelope.tokens.isEmpty ? putPrivate.map { put in
                                 AnyView(PocketTokens(envelope: envelope, put: put))
                             } : nil)
            }
            .padding(.top, privateShown ? DS.Space.s3 : 0)
        }
        .onAppear {
            // Dealt once a launch: from here the stack never moves by itself.
            if dealing { ReceiveFront.dealt = true }
        }
        // Privacy Pools' minimums, rates and fee for its lines, read once a
        // minute at most (`PrivateMoneyStore.readYield`), and its one-time
        // addresses looked at while the deck shows (spec item 3).
        .task {
            guard await stays() else { return }
            if PrivateMove.available, !DemoMode.isActive {
                await PrivateMoneyStore.shared.readYield(including: .ethereum)
            }
        }
        .task {
            guard await stays() else { return }
            if PrivateMove.freshAvailable { await ReceivePoolsPlace.watch(context: context) }
        }
        // Money that lands while the deck shows brings its card up (spec item 5).
        .task { await watchArrivals() }
        .task { await readTokens() }
        .task(id: MoveMenuFigures.shared.home) { await playPocketMove(MoveMenuFigures.shared.home) }
    }

    /// On Move's screen most visits are a tap on a verb: nothing is asked of
    /// any network until you have stayed two seconds.
    private func stays() async -> Bool {
        if behindMove { try? await Task.sleep(for: .seconds(2)) }
        return !Task.isCancelled
    }

    /// Public's tokens: what Move last read, at once; else read now, once
    /// you have stayed.
    private func readTokens() async {
        guard putPrivate != nil else { return }
        if let warm = YourAccountTokens.warmReading(account, within: YourAccountTokens.shownLife) {
            envelope.load(account, held: warm.held)
            return
        }
        guard await stays() else { return }
        var found: [Int: [YourAccountTokens.Held]] = [:]
        await withTaskGroup(of: (Int, [YourAccountTokens.Held]?).self) { group in
            for net in networks { group.addTask { @MainActor in (net.chainId, await YourAccountTokens.readShared(account, on: net)) } }
            for await (id, held) in group { found[id] = held }
        }
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : DS.Motion.standard) { envelope.load(account, held: found) }
    }

    // MARK: - Copy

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
        // is never copied (§1475).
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

    /// **A MOVE LANDS IN THE POCKETS (owner, 2026-12-17).** Move's screen
    /// only: when Private grew and Public shrank by about the same since the
    /// pockets last showed, both totals stand where they were, then roll to
    /// the new ones as Private says "+$120 · just now", settling to grey 8 s
    /// later. Hidden balances play nothing.
    private func playPocketMove(_ home: WidgetWalletHome?) async {
        guard behindMove, let home, !home.hidden, !BalancePrivacy.shared.hidden,
              let pub = home.publicUSD, let priv = home.privateUSD,
              let move = PocketMoveSeen.take(.init(publicUSD: pub, privateUSD: priv)) else { return }
        pocketFrom = move.from
        pocketIn = nil
        pocketSettled = false
        // Once the deal has laid the pockets down, so the roll is seen.
        try? await Task.sleep(for: .seconds(2))
        guard !Task.isCancelled else { pocketFrom = nil; return }
        withAnimation(reduceMotion ? nil : DS.Motion.slip) {
            pocketFrom = nil
            pocketIn = move.usd
        }
        DSHaptic.success()
        AccessibilityNotification.Announcement(String(localized: "\(MoneyArrival.plus(move.usd)) now private")).post()
        try? await Task.sleep(for: .seconds(8))
        withAnimation(DS.Motion.standard) { pocketSettled = true }
    }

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
                if behindMove || now.place != "public" { front = now.place }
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
        ReceiveWords.facts(place, networks: networkNames,
                           poolsNetworks: ReceivePools.networks, pools: .current,
                           tacitNetwork: TacitAccount.shared.reading?.receiveNetwork,
                           poolsGasCovered: poolsGasCovered)
            // The head has just said it.
            .filter { $0.value != ReceiveWords.line(place) && !(place == .public && $0.value == networkNames) }
    }

    /// Private ETH that can top a one-time address up for its gas
    /// (`FreshReceive`): with some, the app pays it and the card says nothing.
    private var poolsGasCovered: Bool {
        guard !DemoMode.isActive else { return false }
        let store = PrivateMoneyStore.shared
        return [1, 8453, 4663].contains { (Decimal(string: store.spendable(chainId: $0)) ?? 0) >= Decimal(string: "0.001")! }
    }

    /// "Base, Ethereum, Robinhood": where the public address is good (prd §1824).
    private var networkNames: String { networks.map(\.name).joined(separator: ", ") }
}
