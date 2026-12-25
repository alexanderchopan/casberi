import SwiftData
import SwiftUI

/// **THE DECK, WHEREVER YOU CAN BE PAID (owner, 2026-12-15: "it should be all
/// those cards that are already there").** Every place you have, Private
/// first and then Public. On Move's screen it is Home's own card and thread
/// (`homeFace`, 2026-12-23); on Receive's page, which a few doors still
/// open, two pockets of cards (`pockets`).
///
/// **RECEIVE IS EVERY PLACE, IN ONE STACK (amending Move's Receive).** Each
/// is its name, what it takes or who can pay it, and Copy; a tap opens its
/// labelled lines (`ReceiveWords.facts`), and Privacy Pools carries its
/// Status lines there.
struct ReceivePlaces: View {
    let account: String
    /// The networks your one public address is good on from this device.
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
    /// Move's screen: Home's card and thread, Move's content (`homeFace`).
    var home = false
    /// Buy, Earn, Send and Swap, the thread's last line there.
    var verbs: AnyView? = nil
    @State private var envelope = PocketEnvelope()

    /// The pockets' totals as last shown, while a move between them rolls
    /// to the new ones, and what Private says came in (`PocketMove`).
    @State private var pocketFrom: PocketMove.Figures?
    @State private var pocketIn: Double?
    @State private var pocketSettled = false

    @Environment(ShellChrome.self) private var chrome
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Which place's Copy reads "Copied" just now.
    @State private var copied: String?
    /// Money that reached a card while the deck showed (spec item 5).
    @State private var landed: ReceiveArrivals.Landed?
    /// The first deck of a launch deals its stack (spec item 11).
    @State private var dealing = !ReceiveFront.dealt
    /// Railgun's 0zk address once read (demo, a warm engine, or a copy).
    @State private var railgunAddress: String?

    var body: some View {
        // **PRIVATE FIRST, IN EVERY LIST (user, 2026-12-08).**
        let aztec = AztecProver.isAvailable ? AztecAccountStore.shared.shown.address : nil
        // The demo has no private balance on Ethereum, yet it shows the
        // place it would have (user, 2026-11-21); its copy says the demo
        // acts later.
        let poolsRow = PrivateMove.freshAvailable || DemoMode.isActive
        // Tacit's addresses, from its last reading.
        let tacit = TacitAccount.shared.reading
        let privateShown = poolsRow || RailgunPocket.available || aztec != nil || tacit != nil
        let stack = [aztec != nil ? "aztec" : nil, poolsRow ? "pools" : nil,
                     RailgunPocket.available ? "railgun" : nil, tacit != nil ? "tacit" : nil].compactMap { $0 }
        // A–Z under Private, as every Move list; on Move's
        // screen, Home's order, so each card stands where Home's stood.
        let order = home ? Self.homeOrder(stack) : stack
        let ids = order + ["public"]
        let opens = behindMove ? ids : stack
        let shared = Binding<String>(get: { front.flatMap { opens.contains($0) ? $0 : nil } ?? "" },
                                     set: { front = $0 })
        let at: (String) -> (index: Int, count: Int)? = { id in
            ids.firstIndex(of: id).map { (index: $0 + 1, count: ids.count) }
        }
        // **ONE DECK (owner, 2026-12-10, "A · Titles are cards").** Dealt
        // once a launch, never under Reduce Motion (spec item 11).
        // Each group's name is the card in front of its places (2026-12-17).
        // Never on Move's screen: its card stands where Home's did.
        let deck = stack + (privateShown ? ["private"] : []) + ["public", "publicTitle"]
        let deals = dealing && !reduceMotion && !home
        let deal: (String) -> Int? = { id in deals ? deck.firstIndex(of: id) : nil }
        let figures = BalancePrivacy.shared.hidden ? nil : MoveMenuFigures.shared.home
        Group {
            if home {
                homeFace(order: order, shared: shared, at: at, figures: figures, privateShown: privateShown)
            } else {
                pockets(order: order, shared: shared, at: at, deal: deal, figures: figures, privateShown: privateShown)
            }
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

    /// Home's Private lists its places by what they hold; a place Home does
    /// not list keeps its A–Z place after them.
    private static func homeOrder(_ stack: [String]) -> [String] {
        let listed = FeedScreen.privatePlaces.map(\.id).filter(stack.contains)
        return listed + stack.filter { !listed.contains($0) }
    }

    private func arrived(_ id: String) -> ReceiveCardNews? { landed?.place == id ? landed?.news : nil }

    /// Two grey pockets, Private's and Public's, each group's name its front
    /// (owner, 2026-12-17): Receive's own page.
    @ViewBuilder
    private func pockets(order: [String], shared: Binding<String>, at: @escaping (String) -> (index: Int, count: Int)?,
                         deal: @escaping (String) -> Int?, figures: WidgetWalletHome?, privateShown: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if privateShown { ReceivePocket {
            ForEach(order, id: \.self) { id in
                card(id, order: order, shared: shared, position: at(id), deal: deal(id))
            }
            ReceiveTitleCard(String(localized: "Private"), figure: pocketFrom?.privateUSD ?? figures?.privateUSD, deal: deal("private"),
                             news: privateNews,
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
                        // Never an address the account cannot follow,
                        // and never one without its networks.
                        line: nowhere ? String(localized: "Not on any network from this \(ThisDevice.name) yet")
                            : ReceiveWords.line(.public),
                        tail: nowhere ? nil : AddressTail.short(account),
                        tint: ReceiveCardTint.account, light: true, front: behindMove ? shared : nil,
                        // A pocket of its own under Private's, Public's name in front of it.
                        first: true, position: at("public"), arrival: arrived("public"),
                        address: nowhere || YourAccountDemo.isDemo(account) ? nil : account,
                        copy: nowhere ? nil : copyPublic, copied: copied == "public", deal: deal("public"),
                        cardShaped: !behindMove) {
                if !nowhere { ReceivePlace(facts: facts(.public)) }
            }
            ReceiveTitleCard(String(localized: "Public"), figure: pocketFrom?.publicUSD ?? figures?.publicUSD, deal: deal("publicTitle"),
                             act: makePrivate.map { (String(localized: "Make private"), $0) },
                             beside: privateShown && !envelope.tokens.isEmpty ? putPrivate.map { put in
                                 AnyView(PocketTokens(envelope: envelope, put: put))
                             } : nil)
            }
            .padding(.top, privateShown ? DS.Space.s3 : 0)
        }
    }

    /// What just came in from Public (`PocketMove`).
    private var privateNews: ReceiveCardNews? {
        pocketIn.map { usd in
            let figure = String(MoneyArrival.plus(usd))
            return pocketSettled ? ReceiveCardNews(words: figure, ink: DS.textSecondary)
                : ReceiveCardNews(words: figure + " · " + String(localized: "just now"), ink: DS.confirmInk)
        }
    }

    // MARK: - Move's screen

    /// **MOVE OPENS AS HOME, ITS CONTENT SWAPPED IN PLACE (owner, 2026-12-23,
    /// `design/home-wallet-brief/move-literal.png`: "i think this is it").**
    /// Home's Private card where it stood, the amounts now Copy; the two
    /// cards behind it keep their shapes and lose their names. Under it,
    /// Home's thread with Move's content: Public's sum as the centred note,
    /// Safe as a bubble on your side with its Copy, "Make private" and the
    /// tokens it can take, then the verbs. No "Receive", no "Move".
    @ViewBuilder
    private func homeFace(order: [String], shared: Binding<String>, at: @escaping (String) -> (index: Int, count: Int)?,
                          figures: WidgetWalletHome?, privateShown: Bool) -> some View {
        let nowhere = networks.isEmpty
        let carried = envelope.held != nil
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HomeLensStack.name(.privately)
                    .accessibilityAddTraits(.isHeader)
                    // Measured against Home's card (2026-12-23): the figure
                    // and the first card stand where Home's do, to the point.
                    .padding(.bottom, DS.Space.s1 * 2)
                MoveHomeBalance(usd: pocketFrom?.privateUSD ?? figures?.privateUSD,
                                // Hidden or not, the whole balance sets the size, as on Home.
                                whole: MoveMenuFigures.shared.home?.total)
                    // Home's lines about the balance stand a gap under it.
                    .padding(.bottom, DS.Space.s1)
                if privateShown {
                    VStack(spacing: 0) {
                        ForEach(order, id: \.self) { id in
                            card(id, order: order, shared: shared, position: at(id), deal: nil)
                        }
                    }
                    .homePlaceCards()
                    .padding(.top, DS.Space.s1 + DS.Space.s4)
                }
            }
            .padding(.horizontal, DS.Space.s4)
            .padding(.top, HomeLensStack.headAir)
            .padding(.bottom, HomePlaceBand.foot)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Its own height, as Home's card takes (`homeMoneyWidget`).
            .fixedSize(horizontal: false, vertical: true)
            .cardPocketLip(on: privateShown)
            // The card's empty foot is where a carried token is dropped, and
            // where what just came in is said.
            .overlay(alignment: .bottom) {
                if let said = carried ? ReceiveCardNews(words: String(localized: "Drop it here"),
                                                        ink: envelope.over ? DS.moveInk : DS.textSecondary) : privateNews {
                    Text(verbatim: said.words)
                        .dsText(.label15).monospacedDigit()
                        .foregroundStyle(said.ink)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        // At the marks' edge, where a token brought to the
                        // foot's middle does not cover it.
                        .frame(maxWidth: .infinity, minHeight: HomePlaceBand.foot, alignment: .leading)
                        .padding(.horizontal, HomePlaceBand.inset + DS.Space.s4)
                        .transition(.opacity)
                }
            }
            .background { HomeLensStack.shape.fill(HomeLensStack.front).cardShade() }
            .cardEdge(HomeLensStack.shape)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { envelope.pocket = $0 }
            .animation(reduceMotion ? nil : DS.Motion.standard, value: envelope.over)
            .animation(reduceMotion ? nil : DS.Motion.standard, value: carried)
            // Public's and All's cards behind it: their shapes, not their names.
            .padding(.top, HomeLensStack.peek * 2)
            .background(alignment: .top) {
                ZStack(alignment: .top) {
                    HomeLensStack.shape.fill(HomeLensStack.behind[0]).cardEdge(HomeLensStack.shape)
                        .frame(height: HomeLensStack.peek * 3)
                    HomeLensStack.shape.fill(HomeLensStack.behind[1]).cardShade().cardEdge(HomeLensStack.shape)
                        .frame(height: HomeLensStack.peek * 3)
                        .offset(y: HomeLensStack.peek)
                }
                .accessibilityHidden(true)
            }

            publicNote(figures: figures, nowhere: nowhere)
                .padding(.top, HomeThread.gap)
                .bubbleArrives(1, from: DSBubble.dealt)
            if !nowhere {
                safeBubble
                    .environment(\.dsThreadTrailing, true)
                    .bubbleArrives(2, from: DSBubble.dealt)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, HomeThread.gap)
            }
            if let makePrivate {
                HStack(spacing: DS.Space.s2) {
                    Spacer(minLength: 0)
                    Button(action: makePrivate) {
                        Text("Make private")
                            .dsText(.label15).fontWeight(.semibold)
                            .foregroundStyle(DS.moveInk)
                            .frame(minHeight: DS.Hit.min)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                    if privateShown, !envelope.tokens.isEmpty, let putPrivate {
                        PocketTokens(envelope: envelope, put: putPrivate)
                    }
                }
                .padding(.trailing, DSThreadBubble.padH)
                .bubbleArrives(3, from: DSBubble.dealt)
                // A carried token rides over the card.
                .zIndex(1)
            }
            if let verbs {
                verbs.padding(.top, HomeThread.gap).bubbleArrives(4, from: DSBubble.dealt)
            }
        }
    }

    /// Where "December $1,374" stands on Home: Public's sum, and for as long
    /// as Copied holds, the address's end and where it is good.
    @ViewBuilder
    private func publicNote(figures: WidgetWalletHome?, nowhere: Bool) -> some View {
        let usd = pocketFrom?.publicUSD ?? figures?.publicUSD
        HStack(spacing: DS.Space.s2) {
            if nowhere {
                Text("Not on any network from this \(ThisDevice.name) yet").foregroundStyle(DS.textSecondary)
            } else if copied == "public" {
                Text(verbatim: AddressTail.short(account) + " · " + networkNames).foregroundStyle(DS.textSecondary)
            } else if let arrival = arrived("public") {
                Text("Received \(arrival.words)").foregroundStyle(DS.textPrimary)
            } else {
                Text("Public").foregroundStyle(DS.textSecondary)
                if let usd {
                    Text(verbatim: WalletValue.exactMoney(usd)).fontWeight(.medium).monospacedDigit()
                        .foregroundStyle(DS.textPrimary)
                        .contentTransition(.numericText(value: usd))
                }
            }
        }
        .dsText(.label15)
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// Safe, said on your side: its mark, its name and Copy. A bubble, never
    /// a card: a green card under Private's "takes away from what we are
    /// doing" (owner, 2026-12-23).
    private var safeBubble: some View {
        Button(action: copyPublic) {
            HStack(spacing: DS.Space.s3) {
                DSPlaceMark(mark: "brand-safe")
                Text(verbatim: "Safe").dsText(.heading20).fontWeight(.medium).foregroundStyle(DS.textPrimary)
                (copied == "public" ? Text("Copied") : Text("Copy"))
                    .dsText(.body20).fontWeight(.semibold)
                    .foregroundStyle(DS.textPrimary)
                    .contentTransition(.opacity)
                    .fixedSize()
                    .padding(.horizontal, DS.Space.s3)
                    .frame(minHeight: HomePlaceBand.chip)
                    .background(DS.textPrimary.opacity(0.12), in: DSBubble.reply(12))
                    .padding(.leading, DS.Space.s2)
            }
            .padding(.horizontal, DSThreadBubble.padH)
            .padding(.vertical, DSThreadBubble.padV)
            .background(DSBubble.lifted, in: DSBubble.says(yours: true))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressSpring())
        .accessibilityLabel(Text("Copy the \("Safe") address"))
        .accessibilityValue(Text(verbatim: networkNames))
        .contextMenu {
            Button(action: copyPublic) { Label("Copy", systemImage: "doc.on.doc") }
                .buttonStyle(RowPress())
            if !YourAccountDemo.isDemo(account) {
                ShareLink(item: account) { Label("Share", systemImage: "square.and.arrow.up") }
                    .buttonStyle(RowPress())
            }
        }
        .onChange(of: copied) { _, now in
            if now == "public" { AccessibilityNotification.Announcement(String(localized: "Copied")).post() }
        }
    }

    // MARK: - The places

    /// One private place's card, in the deck's order.
    @ViewBuilder
    private func card(_ id: String, order: [String], shared: Binding<String>,
                      position: (index: Int, count: Int)?, deal: Int?) -> some View {
        let first = order.first == id
        // Home's last card runs on to its own square foot.
        let covered = !home || order.last != id
        switch id {
        case "aztec":
            if let aztec = AztecProver.isAvailable ? AztecAccountStore.shared.shown.address : nil {
                ReceiveCard(id: "aztec", name: ReceiveWords.name(.aztec), mark: "brand-aztec",
                            line: ReceiveWords.line(.aztec), tail: AddressTail.short(aztec),
                            tint: ReceiveCardTint.aztec, light: true, front: shared, first: first, covered: covered,
                            position: position, arrival: arrived("aztec"),
                            address: DemoMode.isActive ? nil : aztec, copy: { copyAztec(aztec) },
                            copied: copied == "aztec", deal: deal, home: home) {
                    ReceivePlace(facts: facts(.aztec), about: .aztec)
                }
            }
        case "pools":
            // A one-time address; what arrives moves in by itself.
            // A shut card says its newest Status (spec item 4). Its Copy
            // makes or finds an address never used, open or shut.
            ReceiveCard(id: "pools", name: ReceiveWords.name(.pools), mark: "brand-privacy-pools",
                        line: ReceiveWords.line(.pools), tint: ReceiveCardTint.pools,
                        lightPageTint: ReceiveCardTint.poolsOnLight, light: true,
                        front: shared, first: first, covered: covered, position: position,
                        news: ReceivePoolsPlace.news(FreshReceive.shared), arrival: arrived("pools"),
                        copy: { if ReceivePoolsPlace.copyNew(chrome) { markCopied("pools") } },
                        copied: copied == "pools", deal: deal, home: home) {
                ReceivePoolsPlace(facts: facts(.pools), payGas: { address, eth in payGas(address, eth) })
            }
        case "railgun":
            // Your 0zk address, the same every time; only a Railgun
            // balance pays it. Its tail once the address has
            // been read, never an engine opened for it.
            ReceiveCard(id: "railgun", name: ReceiveWords.name(.railgun), mark: "brand-railgun",
                        line: ReceiveWords.line(.railgun), tail: railgunAddress.map { AddressTail.short($0) },
                        tint: ReceiveCardTint.railgun,
                        front: shared, first: first, covered: covered, position: position,
                        arrival: arrived("railgun"), copy: copyRailgun, copied: copied == "railgun",
                        deal: deal, home: home) {
                ReceivePlace(facts: facts(.railgun), about: .railgun)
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
                // **ITS COPY IS THE ONE ANYONE CAN PAY (owner, 2026-12-15:
                // "we should pick one of its addresses to show"; retiring the
                // 14th's bare head).** ETH from any wallet. The two only
                // Tacit can pay are lines in the open card.
                let paid = lines.first { $0.place == .tacitDeposit }
                ReceiveCard(id: "tacit", name: "Tacit", mark: "brand-tacit",
                            line: paid == nil ? "TAC, ETH" : ReceiveWords.line(.tacitDeposit, tacitNetwork: tacit.receiveNetwork),
                            tail: paid.map { AddressTail.short($0.address) },
                            tint: ReceiveCardTint.tacit, light: true,
                            front: shared, first: first, covered: covered, position: position,
                            arrival: arrived("tacit"), copy: paid.map { item in { copyTacit(item) } },
                            copied: copied == ReceiveWords.Place.tacitDeposit.rawValue, deal: deal, home: home) {
                    ReceiveTacitPlace(addresses: lines, copiedPlace: copied, copy: copyTacit,
                                      // Your co-signer's Starfish keys make it.
                                      starfish: YourAccountFacts.coSigners.isEmpty && !TacitStarfish.shared.shows ? nil : {
                                          chrome.moveStarfishReceive = "ETH"
                                          chrome.moveMenu = false
                                          chrome.moveTray = true
                                      },
                                      identity: tacit.tacitAddress.map { ($0, tacit.coSigner) },
                                      copyID: { id in
                                          // The demo's ID is no one's (as its addresses).
                                          if DemoMode.isActive { actsLater(); return }
                                          DSPasteboard.copy(id)
                                          DSHaptic.tap()
                                          markCopied(ReceiveTacitPlace.identityPlace)
                                      })
                }
            }
        default:
            EmptyView()
        }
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
                           poolsTakes: ReceivePools.takes, pools: .current,
                           tacitNetwork: TacitAccount.shared.reading?.receiveNetwork,
                           poolsGasCovered: poolsGasCovered)
            // The head has just said it.
            .filter { $0.value != ReceiveWords.line(place) }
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

/// The balance at the head of Move's card, drawn as Home draws its own
/// (`HomeArrivalBalance`), so nothing moves as Move opens. Not a button
/// here: Home's hides your balances, and its face opens Settings.
struct MoveHomeBalance: View {
    let usd: Double?
    /// Your whole balance: Home sizes every view's figure by it, so a side
    /// is drawn at the size the whole is.
    var whole: Double? = nil

    private func sized(_ words: String) -> some View {
        Text(verbatim: words).dsText(.price104).monospacedDigit().lineLimit(1).minimumScaleFactor(0.35)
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
