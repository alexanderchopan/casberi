import SwiftUI

/// **MAKE SOMETHING PRIVATE (spec `docs/specs/make-private-chat-spec.md`).**
/// Casberi asks what you want to make private; your tap on a public token is
/// your answer. Then the page is how much, the token, and the places it can
/// go as one small matrix, like offers: Hides, Ready, Cost, Earns. Nothing is
/// asked and nothing needs reading: five choices that changed a line on each
/// card made you ask five times to compare once. A tap on a place opens its
/// page with the move filled in.
///
/// **ONE THING AT A TIME, AND THE PICK IS CARRIED.** Your tokens leave before
/// the answer comes, so two pages are never read through each other. The
/// places are dealt one after another, top first, each laid over the last,
/// and the last is felt as it lands. A figure read late rolls in where its
/// dash stood. The card you tap goes up into the To of the page it opens: it
/// is the card that takes the money, holds its receipt and comes home.
///
/// **ONE TAP FROM BASE (2026-12-23).** A token that can cross and go in with
/// one signature (`Token.rides`) shows Privacy Pools at once; the other
/// places take it on Ethereum, a reply away.
///
/// **MAKE IT EARN IS THIS PAGE, ASKING THE OTHER QUESTION (`earns`).** Where
/// the token earns: the private places that pay on it and the public one
/// that lends it where it is, under the same four words with Earns first
/// (`EarnPlaces`). One template, so the two never drift apart.
///
/// **ROUTE IT IS THIS PAGE, ASKING HOW MUCH GOES WHERE (`routes`).** Money
/// that arrives in public waits for somewhere to go, and one place is seldom
/// the whole answer. Gets stands first: a tap on a place picks it, the
/// amount keys every page has give it its share from the foot, and the
/// question's bubble then says what stays in public. Each place's own page
/// sends its part (`RoutePlan`).
///
/// No model writes these figures: they are `PrivatePlaces`' facts and the
/// rates read live. Nothing is picked; places stand A–Z, and the figure
/// strictly ahead in its column is heavier (`PrivatePlaces.best`).
struct MakePrivateChat: View {
    /// The page's name, and every page's it opens.
    static var title: String { String(localized: "Make private") }

    /// One public token, as Move's From lists it.
    struct Token: Identifiable, Equatable {
        let id: String
        let symbol: String
        let network: String
        let onEthereum: Bool
        /// Off Ethereum, and Privacy Pools takes it from there in one go.
        var rides = false
        /// "$120", or the amount where there is no price.
        let figure: String
        /// Its dollars, which a place's fee is worked out on; nil with no
        /// price, or while balances are hidden.
        var usd: Double? = nil
        /// How much of it can be moved, in whole tokens; nil while balances
        /// are hidden, so nothing here can be worked back to a holding.
        var amount: Double? = nil
        var decimals = 6
    }

    let tokens: [Token]
    /// **THE ANSWERS ARE SEND'S OWN LIST:** the same tokens as `tokens`, on
    /// Safe's one green card by network (`MovePlaceCards`). They are all
    /// public money in one place, so they are one card, never a card each. A
    /// row's act answers the thread.
    let places: [MoveTokenPlace]
    /// What you hold in each private place, as Send's To prints it beside
    /// the same place; none where nothing is held or balances are hidden.
    var held: [PrivatePlaces.Place: String] = [:]
    /// Holdings are still being read: the question waits with a typing bubble.
    let reading: Bool
    /// The token answered, by id; nil asks.
    @Binding var chosen: String?
    let open: PrivatePlaces.Open
    let read: PrivatePlaces.Read
    /// Your answer: the token goes in hand (Send's `with`).
    let pick: (Token) -> Void
    let go: (PrivatePlaces.Place, Token) -> Void
    /// To Swap, the token in hand: off Ethereum, or a token no place takes.
    let swap: (Token) -> Void
    let leave: () -> Void
    /// To Swap for TAC, Tacit's token, from a token Tacit does not take.
    let swapForTAC: (Token) -> Void
    /// To Security, where a co-signer is added (Tacit opens with one).
    let addCoSigner: () -> Void
    /// The rates are still being asked for.
    var ratesReading = false
    /// **MAKE IT EARN.** The same page with the question turned round: where
    /// the token earns, Earns first, the public place that lends it beside
    /// the private ones that pay on it. Nil is Make private.
    var earns: Earns? = nil

    struct Earns {
        /// The public place that lends a token where it is, and its rate.
        let lends: (Token) -> EarnPlaces.Lends?
        /// A public place, tapped: its Deposit, the token in hand.
        let go: (EarnPlaces.Place, Token) -> Void
    }

    /// The page's name while it asks where a token earns.
    static var earnTitle: String { String(localized: "Make it earn") }

    /// **ROUTE IT.** The same page, asking how much each place gets. Nil is
    /// Make private.
    var routes: Routes? = nil

    struct Routes {
        /// A place's own page, its part filled in.
        let go: (PrivatePlaces.Place, Token, String) -> Void
    }

    /// The page's name while it routes.
    static var routeTitle: String { String(localized: "Route it") }

    /// The token being routed and how much of it there is: only with a
    /// figure to split and a place to take it.
    private var routed: (Routes, Token, Double)? {
        guard let routes, let token, let whole = token.amount, whole > 0, !routable.isEmpty else { return nil }
        return (routes, token, whole)
    }

    /// The places a part can be sent to from here. ETH into Tacit is a plain
    /// Send to its pool, which has no page of its own to take a part.
    private var routable: [PrivatePlaces.Place] {
        shown.filter { !($0 == .tacit && token?.symbol.uppercased() == "ETH") }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var token: Token? { chosen.flatMap { id in tokens.first { $0.id == id } } }

    /// The places a picked token can go to. None for a token off Ethereum or one no place takes: the thread says why.
    private var shown: [PrivatePlaces.Place] {
        guard let token else { return [] }
        if token.rides { return [.pools] }
        guard token.onEthereum else { return [] }
        return PrivatePlaces.takes(token.symbol, open: open)
    }

    var body: some View {
        MoveReceiptDeck(title: earns != nil ? Self.earnTitle : routed != nil ? Self.routeTitle : Self.title, inTray: true, back: leave, bleed: MovePlaceCards.out, lines: { EmptyView() }, content: {
            // Nothing here scrolls by itself: the card holds its place
            // through the answer, as it does from Home to Move.
            MoveDeckScroll { VStack(alignment: .leading, spacing: DSBubble.gap) {
                // Answered, how much takes the question's place, so the card
                // under it never moves.
                Group {
                    if let token {
                        Text(verbatim: token.figure)
                            .dsText(.price64).monospacedDigit()
                            .foregroundStyle(DS.balanceInk)
                            .lineLimit(1).minimumScaleFactor(0.5)
                            .padding(.leading, DS.Space.s4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .transition(arrives)
                    } else {
                        told(earns == nil ? String(localized: "What do you want to make private?")
                                          : String(localized: "What do you want to earn on?"))
                    }
                }
                .frame(minHeight: Self.questionHeight, alignment: .bottom)
                if let token {
                    // Your answer is the row you tapped, alone on its
                    // card, and a tap on it brings the list back.
                    if let mine = places.lazy.flatMap(\.choices).first(where: { $0.id == token.id }) {
                        MovePickedCard(choice: mine)
                            .padding(.top, DS.Space.s2)
                            .accessibilityHint(Text("Choose another token"))
                    }
                    if let earns {
                        earnAnswer(token, earns)
                    } else if let (_, _, whole) = routed {
                        after(token)
                        routeAnswer(token, whole: whole)
                    } else {
                    after(token)
                    if !shown.isEmpty {
                        told(shown.count == 1 ? String(localized: "It can go to one place.")
                                              : String(localized: "It can go to \(shown.count) places."))
                            .padding(.top, DS.Space.s1)
                        matrix(token).padding(.top, DS.Space.s2)
                        if token.rides {
                            told(String(localized: "The other places take it on Ethereum."))
                                .padding(.top, DS.Space.s3)
                            reply(String(localized: "Move it to Ethereum")) { swap(token) }
                        }
                    }
                    }
                } else if reading && tokens.isEmpty {
                    DSTypingBubble()
                } else if tokens.isEmpty {
                    told(earns == nil ? String(localized: "You don't have anything to make private yet.")
                                      : String(localized: "You don't have anything to earn on yet."))
                } else {
                    tokenReplies
                }
            }
            .padding(.horizontal, MovePlaceCards.out) }
        }, word: { routeWord })
        .animation(reduceMotion ? nil : ReceiveDeck.open, value: chosen)
    }

    /// The question's room over the card, so the card stands where Home's
    /// first one does, asked and answered (measured against Home). Larger
    /// type takes more and pushes it down.
    private static let questionHeight: CGFloat = 124

    // MARK: - The places

    /// The places that take the token, Home's cards one behind another under
    /// the four words they answer.
    private func matrix(_ token: Token) -> some View {
        let places = shown
        let lead = { (q: PrivatePlaces.Question?) in PrivatePlaces.best(q, among: places, symbol: token.symbol, read: read)?.place }
        let soonest = lead(.soon), cheapest = lead(.cost), most = lead(nil)
        return VStack(spacing: 0) {
            PrivateMatrixHead().padding(.bottom, DS.Space.s2)
            ForEach(Array(places.enumerated()), id: \.element) { i, place in
                PrivatePlaceCard(name: place.name, said: place == .tacit ? "Tacit V1" : place.name, mark: place.mark,
                                 band: Self.band(place, twin: places.contains(.tacit)), cells: [
                    .init(word: PrivateMatrix.hides, figure: PrivatePlaces.hides(place)),
                    .init(word: PrivateMatrix.ready, figure: PrivatePlaces.ready(place, symbol: token.symbol), leads: soonest == place,
                          said: PrivatePlaces.answer(.soon, place, symbol: token.symbol, read: read)),
                    .init(word: PrivateMatrix.cost, figure: PrivatePlaces.cost(place, symbol: token.symbol, read: read, usd: token.usd, crosses: token.rides),
                          leads: cheapest == place, said: token.rides ? String(localized: "Shown before you send") : later(.cost, place, token)),
                    .init(word: PrivateMatrix.earns, figure: PrivatePlaces.rate(place, symbol: token.symbol, read: read), leads: most == place,
                          said: PrivatePlaces.figure(nil, place, symbol: token.symbol, read: read) == nil ? PrivatePlaces.earns(place, symbol: token.symbol, read: read) : nil),
                ], unread: ratesReading ? String(localized: "Checking…") : String(localized: "Couldn't check"),
                                 held: held[place], first: i == 0, last: i == places.count - 1,
                                 air: places.count > 4 ? DS.Space.s1 : DS.Space.s3,
                                 tap: { go(place, token) })
                    .modifier(PrivateDealt(after: Self.leaves + Self.beat * Double(i)))
            }
        }
        .padding(.horizontal, -MovePlaceCards.out)
        // The last card laid down is the one felt.
        .task(id: token.id) { await landed(places.count) }
    }

    /// The last card laid down is the one felt.
    private func landed(_ count: Int) async {
        guard !reduceMotion, count > 0 else { return }
        try? await Task.sleep(for: .seconds(Self.leaves + Self.beat * Double(count - 1) + 0.22))
        if !Task.isCancelled { DSHaptic.card() }
    }

    /// A private place's card, as Home colours it. Starfish and Tacit wear
    /// one mark: Starfish's card is the dark one.
    private static func band(_ place: PrivatePlaces.Place, twin: Bool) -> HomePlaceBand.Tint {
        let own: HomePlaceBand.Tint? = switch place {
        case .aztec: HomePlaceBand.tint(FeedScreen.homeAztecPlace)
        case .pools: HomePlaceBand.tint(FeedScreen.homePoolsPlace)
        case .railgun: HomePlaceBand.tint(FeedScreen.homeRailgunPlace)
        case .tacit: HomePlaceBand.tint(FeedScreen.homeTacitPlace)
        case .starfish: twin ? HomePlaceBand.starfishBesideTacit : HomePlaceBand.starfish
        }
        return own ?? HomePlaceBand.group
    }

    // MARK: - Where it earns

    /// Where a picked token can earn: the private places that pay on it, and
    /// the public one that lends it where it is.
    private func earning(_ token: Token, _ earns: Earns) -> [EarnPlaces.Place] {
        let privately = token.rides ? [PrivatePlaces.Place.pools] : token.onEthereum ? PrivatePlaces.takes(token.symbol, open: open) : []
        return EarnPlaces.takes(token.symbol, privately: privately, read: read, lends: earns.lends(token))
    }

    @ViewBuilder private func earnAnswer(_ token: Token, _ earns: Earns) -> some View {
        let places = earning(token, earns)
        if places.isEmpty {
            told(String(localized: "\(token.symbol) can't earn here."))
        } else {
            told(places.count == 1 ? String(localized: "It can earn in one place.")
                                   : String(localized: "It can earn in \(places.count) places."))
                .padding(.top, DS.Space.s1)
            earnMatrix(token, places, earns).padding(.top, DS.Space.s2)
        }
    }

    /// Make private's matrix, Earns first: you came to compare rates, so the
    /// rate is the column the eye meets, and what each place hides is beside it.
    private func earnMatrix(_ token: Token, _ places: [EarnPlaces.Place], _ earns: Earns) -> some View {
        let lends = earns.lends(token)
        let lead = { (q: PrivatePlaces.Question?) in EarnPlaces.lead(q, among: places, symbol: token.symbol, read: read, lends: lends) }
        let most = lead(nil), soonest = lead(.soon), cheapest = lead(.cost)
        let twin = places.contains(.hidden(.tacit))
        return VStack(spacing: 0) {
            PrivateMatrixHead(words: PrivateMatrix.earnWords, widths: PrivateMatrix.earnWidths).padding(.bottom, DS.Space.s2)
            ForEach(Array(places.enumerated()), id: \.element) { i, place in
                // From another network only its page can quote the crossing.
                let crosses = token.rides && !place.isPublic
                PrivatePlaceCard(name: place.name, said: place == .hidden(.tacit) ? "Tacit V1" : place.name, mark: place.mark,
                                 band: Self.band(place, twin: twin), cells: [
                    .init(word: PrivateMatrix.earns, figure: EarnPlaces.rate(place, symbol: token.symbol, read: read, lends: lends), leads: most == place),
                    .init(word: PrivateMatrix.hides, figure: EarnPlaces.hides(place)),
                    .init(word: PrivateMatrix.ready, figure: EarnPlaces.ready(place, symbol: token.symbol), leads: soonest == place),
                    .init(word: PrivateMatrix.cost, figure: EarnPlaces.cost(place, symbol: token.symbol, read: read, usd: token.usd, crosses: crosses),
                          leads: cheapest == place, said: crosses ? String(localized: "Shown before you send") : nil),
                ], widths: PrivateMatrix.earnWidths,
                                 unread: ratesReading ? String(localized: "Checking…") : String(localized: "Couldn't check"),
                                 held: Self.hidden(place).flatMap { held[$0] }, first: i == 0, last: i == places.count - 1,
                                 air: places.count > 4 ? DS.Space.s1 : DS.Space.s3,
                                 tap: { if let p = Self.hidden(place) { go(p, token) } else { earns.go(place, token) } })
                    .modifier(PrivateDealt(after: Self.leaves + Self.beat * Double(i)))
            }
        }
        .padding(.horizontal, -MovePlaceCards.out)
        .task(id: token.id) { await landed(places.count) }
    }

    // MARK: - Where it goes

    @ViewBuilder private func routeAnswer(_ token: Token, whole: Double) -> some View {
        let desk = RouteDesk.shared
        let places = routable
        let plan = desk.current(token: token.id, whole: whole, decimals: token.decimals)
        // The question, and once a part is given, what the answer leaves: in
        // one bubble over the cards, so it is never under the foot and the
        // cards never move for it.
        told(plan.gets.isEmpty ? String(localized: "Where should it go?")
             : plan.stays > 0 ? String(localized: "\(routeFigure(plan.stays, token)) stays in public.")
             : String(localized: "Nothing stays in public."))
            .padding(.top, DS.Space.s1)
        routeMatrix(token, places, plan, whole: whole).padding(.top, DS.Space.s2)
    }

    /// What so much of the token is worth, at what the holding is worth
    /// now: a part keeps its dollars after another has gone.
    private func routeDollars(_ amount: Double, _ token: Token) -> Double? {
        guard let usd = token.usd, let have = token.amount, have > 0 else { return nil }
        return usd / have * amount
    }

    /// A part of the token as the page says it: its dollars, or its amount
    /// where there is no price.
    private func routeFigure(_ amount: Double, _ token: Token) -> String {
        routeDollars(amount, token).map { MoveSentence.money($0, whole: true) } ?? "\(RoutePlan.plain(amount, min(token.decimals, 4))) \(token.symbol)"
    }

    /// Make private's matrix, Gets first. Nothing leads a column here: you
    /// are dividing, not comparing, and the heavy line is the place in hand.
    private func routeMatrix(_ token: Token, _ places: [PrivatePlaces.Place], _ plan: RoutePlan, whole: Double) -> some View {
        let desk = RouteDesk.shared
        return VStack(spacing: 0) {
            PrivateMatrixHead(words: PrivateMatrix.routeWords, widths: PrivateMatrix.routeWidths).padding(.bottom, DS.Space.s2)
            ForEach(Array(places.enumerated()), id: \.element) { i, place in
                let own = plan.gets[place]
                let sent = plan.sent.contains(place)
                let inHand = desk.picked == place && !sent
                // A fee is a share of what the place gets; before it gets
                // anything, of the whole.
                let fee: Double? = own.flatMap { routeDollars($0, token) } ?? token.usd
                let gets: String = own.map { routeFigure($0, token) } ?? ""
                let getsSaid: String? = sent ? String(localized: "Sent") : own == nil ? String(localized: "Nothing yet") : nil
                PrivatePlaceCard(name: place.name, said: place == .tacit ? "Tacit V1" : place.name, mark: place.mark,
                                 band: Self.band(place, twin: places.contains(.tacit)), cells: [
                    .init(word: PrivateMatrix.gets, figure: gets, leads: inHand, said: getsSaid),
                    .init(word: PrivateMatrix.hides, figure: PrivatePlaces.hides(place), leads: inHand),
                    .init(word: PrivateMatrix.ready, figure: PrivatePlaces.ready(place, symbol: token.symbol), leads: inHand,
                          said: PrivatePlaces.answer(.soon, place, symbol: token.symbol, read: read)),
                    .init(word: PrivateMatrix.cost, figure: PrivatePlaces.cost(place, symbol: token.symbol, read: read, usd: fee, crosses: token.rides),
                          leads: inHand, said: token.rides ? String(localized: "Shown before you send") : later(.cost, place, token)),
                ], widths: PrivateMatrix.routeWidths,
                                 unread: ratesReading ? String(localized: "Checking…") : String(localized: "Couldn't check"),
                                 held: held[place], first: i == 0, last: i == places.count - 1,
                                 air: places.count > 4 ? DS.Space.s1 : DS.Space.s3,
                                 hint: sent ? nil : String(localized: "Chooses how much it gets"), travels: false,
                                 tap: {
                                     guard !sent else { return }
                                     DSHaptic.selection()
                                     withAnimation(DS.Motion.standard) {
                                         // The place in hand, tapped again, is let go.
                                         desk.picked = inHand ? nil : place
                                     }
                                 })
                    // A part that has gone steps back: its figure no longer changes.
                    .opacity(sent ? 0.45 : 1)
                    .modifier(PrivateDealt(after: Self.leaves + Self.beat * Double(i)))
            }
        }
        .padding(.horizontal, -MovePlaceCards.out)
        .task(id: token.id) { await landed(places.count) }
        .onAppear { desk.settle(held: whole, back: true) }
        .onChange(of: PrivateSendSteps.shared.run) { desk.settle(held: whole) }
        .onChange(of: whole) { desk.settle(held: whole) }
        .onDisappear { desk.leave() }
    }

    /// The foot while routing. A place in hand: the shares every amount page
    /// offers, where the thumb is and with nothing on the page moving for
    /// them; the lit one, tapped again, gives the part
    /// back. Otherwise its word: the step still to take, the next place's
    /// page with its part filled in, or Done.
    @ViewBuilder private var routeWord: some View {
        if let (routes, token, whole) = routed {
            let desk = RouteDesk.shared
            let plan = desk.current(token: token.id, whole: whole, decimals: token.decimals)
            if let picked = desk.picked, routable.contains(picked), !plan.sent.contains(picked) {
                MoveQuickKeys(keys: MoveQuickKeys.shares.map { percent in
                    let part = Double(percent) / 100
                    let lit = plan.holds(picked, part: part)
                    return .share(percent, on: lit) {
                        withAnimation(DS.Motion.standard) {
                            if lit { desk.clear(picked, in: plan) } else { desk.give(picked, part: part, in: plan) }
                            desk.picked = nil
                        }
                    }
                })
            } else if plan.done {
                MoveFootWord(word: String(localized: "Done"), action: leave)
            } else if let next = plan.next(in: routable), let amount = plan.fill(next, held: whole) {
                // One private send at a time: the next waits for the last to end.
                let busy = PrivateSendSteps.shared.run?.isRunning == true
                MoveFootWord(word: String(localized: "Next"), waits: busy, action: busy ? nil : {
                    desk.go(next, amount: amount, symbol: token.symbol, held: whole, in: plan)
                    routes.go(next, token, amount)
                })
            } else {
                MoveFootWord(word: String(localized: "Choose amounts"), asks: true) {
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) { desk.picked = routable.first { !plan.sent.contains($0) } }
                }
            }
        }
    }

    private static func hidden(_ place: EarnPlaces.Place) -> PrivatePlaces.Place? {
        if case .hidden(let p) = place { p } else { nil }
    }

    /// A public place wears the plain card; a private one its own.
    private static func band(_ place: EarnPlaces.Place, twin: Bool) -> HomePlaceBand.Tint {
        hidden(place).map { band($0, twin: twin) } ?? HomePlaceBand.group
    }

    /// How long your tokens take to leave before the answer comes.
    private static let leaves: Double = 0.12
    /// Between one place's card and the next.
    private static let beat: Double = 0.05

    /// What a dash is said as aloud, where the place quotes it on its page.
    private func later(_ q: PrivatePlaces.Question, _ place: PrivatePlaces.Place, _ token: Token) -> String? {
        PrivatePlaces.figure(q, place, symbol: token.symbol, read: read) == nil
            ? PrivatePlaces.answer(q, place, symbol: token.symbol, read: read) : nil
    }

    // MARK: - The thread

    /// Your public tokens as answers: Send's list, network first.
    private var tokenReplies: some View {
        MovePlaceCards(places: places, opensFirst: true)
            .padding(.top, DS.Space.s2)
            // Gone before the answer arrives.
            .transition(.asymmetric(insertion: arrives, removal: .opacity.animation(DS.Motion.handOver)))
    }

    @ViewBuilder private func after(_ token: Token) -> some View {
        if token.rides {
            EmptyView()
        } else if !token.onEthereum {
            told(String(localized: "Your \(token.symbol) is on \(token.network). To make it private, move it to Ethereum first."))
            reply(String(localized: "Move it to Ethereum")) { swap(token) }
        } else if PrivatePlaces.takes(token.symbol, open: open).isEmpty {
            told(String(localized: "\(token.symbol) can't be made private."))
            reply(String(localized: "Swap it for one that can")) { swap(token) }
        }
        // **TACIT, WHEN IT IS YOURS (owner, 2026-12-18).** A token neither
        // Tacit nor Starfish takes: Tacit is one swap away, said as what you
        // would hold. A Tacit account with no co-signer here: said, with the
        // way to add one, never left out unsaid.
        let sym = token.symbol.uppercased()
        if token.onEthereum, open.tacit, !PrivatePlaces.starfishTokens.contains(sym), sym != "ETH" {
            told(String(localized: "Tacit only holds TAC and ETH."))
            reply(String(localized: "Swap it for TAC")) { swapForTAC(token) }
        }
        if token.onEthereum, open.tacitNeedsCoSigner, PrivatePlaces.starfishTokens.contains(sym) || sym == "ETH" {
            told(String(localized: "To use Tacit, add a co-signer first."))
            reply(String(localized: "Add a co-signer")) { addCoSigner() }
        }
    }

    private func told(_ words: String) -> some View {
        HomeAddTold(words: Text(verbatim: words))
            .transition(arrives)
    }

    /// A verb you can answer with, in Move's pink.
    private func reply(_ word: String, act: @escaping () -> Void) -> some View {
        DSReplyBubble(word: word, action: act)
            // The bubble hides itself from VoiceOver; its words are said here.
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: word))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { act() }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .transition(arrives)
    }

    /// What answers comes once what was asked has left.
    private var arrives: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 8)).animation(ReceiveDeck.open.delay(Self.leaves)),
            removal: .opacity.animation(DS.Motion.handOver))
    }
}

/// The choice Send's Private rows answer, observed wherever it is read.
@MainActor @Observable final class PrivateCompare {
    static let shared = PrivateCompare()
    var send: PrivatePlaces.Question?
    /// Starfish's page was opened from the thread, so it keeps its name:
    /// it stands in the sheet's own place, outside Move's page.
    var starfish = false
}

/// Hides, Ready, Cost, Earns: the matrix's own words and order, as the choice
/// that changes each of Send's Private rows' line in place. Nil is Earns.
struct PrivatePlaceTopics: View {
    @Binding var topic: PrivatePlaces.Question?

    var body: some View {
        FlowLayout(spacing: DS.Space.s2) {
            ForEach(PrivatePlaces.Question.allCases) { q in chip(q, q.words) }
            chip(nil, PrivatePlaces.Question.earns)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chip(_ q: PrivatePlaces.Question?, _ words: String) -> some View {
        Button {
            DSHaptic.selection()
            withAnimation(DS.Motion.standard) { topic = q }
        } label: { Chip(text: words, selected: topic == q) }
        .buttonStyle(PressSpring())
        .accessibilityAddTraits(topic == q ? [.isSelected] : [])
    }
}

/// The matrix's columns: their words, and how wide each stands. A narrow
/// phone narrows them alike in every row, so the figures stay in line.
private enum PrivateMatrix {
    static var hides: String { PrivatePlaces.Question.hides.words }
    static var ready: String { PrivatePlaces.Question.soon.words }
    static var cost: String { PrivatePlaces.Question.cost.words }
    static var earns: String { PrivatePlaces.Question.earns }
    static let widths: [CGFloat] = [80, 86, 62, 52]
    /// Make it earn's order: Earns, Hides, Ready, Cost.
    static var earnWords: [String] { [earns, hides, ready, cost] }
    /// "Varies", "Nothing", "Minutes" and "$6.00" each in its column.
    static let earnWidths: [CGFloat] = [60, 86, 80, 60]
    /// Route it's order: Gets, Hides, Ready, Cost.
    static var gets: String { String(localized: "Gets") }
    static var routeWords: [String] { [gets, hides, ready, cost] }
    /// "$1,200" beside "Sender", "15 min" and "$6.00".
    static let routeWidths: [CGFloat] = [72, 80, 76, 58]

    struct Cell {
        let word: String
        /// Nil is not known: a dash.
        let figure: String?
        /// Strictly ahead in its column.
        var leads = false
        /// The same fact in full, for VoiceOver.
        var said: String? = nil
    }
}

/// One line of the matrix: the mark's column, then the four.
private struct PrivateMatrixLine<Lead: View, Item: View>: View {
    var widths: [CGFloat] = PrivateMatrix.widths
    @ViewBuilder let lead: () -> Lead
    @ViewBuilder let item: (Int) -> Item

    var body: some View {
        HStack(spacing: 0) {
            lead().frame(width: DS.Mark.row)
            Spacer(minLength: DS.Space.s2)
            ForEach(widths.indices, id: \.self) { i in
                item(i)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.trailing, DS.Space.s1)
                    .frame(minWidth: 0, maxWidth: widths[i], alignment: .leading)
            }
        }
    }
}

/// A place's card, dealt in its turn over the one before it. Its own state,
/// since a transition inside a group that arrives whole never runs.
private struct PrivateDealt: ViewModifier {
    /// How long after the answer its turn comes.
    let after: Double
    @State private var up = false
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        content
            .opacity(up || still ? 1 : 0)
            .offset(y: up || still ? 0 : 48)
            .onAppear {
                guard !still else { up = true; return }
                withAnimation(DS.Motion.slip.delay(after)) { up = true }
            }
    }
}

/// The four words over the cards. Each card says them aloud itself.
private struct PrivateMatrixHead: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var words = [PrivateMatrix.hides, PrivateMatrix.ready, PrivateMatrix.cost, PrivateMatrix.earns]
    var widths = PrivateMatrix.widths

    var body: some View {
        // At the largest type each card carries its own words.
        if !typeSize.isAccessibilitySize {
            PrivateMatrixLine(widths: widths) { Color.clear.frame(height: 0) } item: { i in
                Text(verbatim: words[i]).dsText(.label15).foregroundStyle(DS.textSecondary)
            }
            .padding(.horizontal, DS.Space.s4)
            .accessibilityHidden(true)
        }
    }
}

/// A place you can move into: Home's card for it, its mark and its four
/// figures. **NO NAME ON IT:** you choose by the figures, the page it
/// opens says the name before anything is held, and VoiceOver says it here.
/// Starfish and Tacit wear one mark: Starfish's card is the dark one.
private struct PrivatePlaceCard: View {
    let name: String
    /// Its name aloud.
    let said: String
    let mark: String
    let band: HomePlaceBand.Tint
    let cells: [PrivateMatrix.Cell]
    var widths: [CGFloat] = PrivateMatrix.widths
    /// How a figure not known is said aloud.
    let unread: String
    /// What you hold there already, said aloud only.
    let held: String?
    let first: Bool
    let last: Bool
    /// Over and under its figures: less where five places stand, so the last
    /// card shows whole over the foot.
    let air: CGFloat
    /// What a tap does, said aloud; nil says it opens the place.
    var hint: String? = nil
    /// The card goes up into the To of the page it opens. Not where a tap
    /// only picks it.
    var travels = true
    let tap: () -> Void
    @ScaledMetric(relativeTo: .title3) private var pitch: CGFloat = HomeHoldingPitch.line
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Where the card stands, for its way up into the page it opens.
    @State private var spot = TravelSpot.Spot()

    var body: some View {
        HomePlaceCard(band: band, open: false, last: last, shades: !first) {
            Button {
                // It goes up into the To of the page it opens.
                if travels { CardTravel.shared.carry(spot.mark, to: String(localized: "To")) }
                tap()
            } label: {
                row
                    .padding(.top, air)
                    // The last card runs on past its row by itself.
                    .padding(.bottom, last ? 0 : air)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
            .cardScheme(band.scheme)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: spoken))
            .accessibilityHint(hint.map { Text(verbatim: $0) } ?? Text("Opens \(name)"))
            .accessibilityAddTraits(.isButton)
        } rows: { EmptyView() }
        .background { TravelSpot(spot: spot) }
    }

    private var spoken: String {
        ([said] + cells.map { "\($0.word): \($0.said ?? $0.figure ?? unread)" }
            + [held.map { String(localized: "You have \($0)") }].compactMap { $0 }).joined(separator: ", ")
    }

    @ViewBuilder private var row: some View {
        if typeSize.isAccessibilitySize {
            HStack(alignment: .top, spacing: DS.Space.s4) {
                DSPlaceMark(mark: mark)
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    ForEach(cells, id: \.word) { c in
                        HStack(spacing: DS.Space.s2) {
                            Text(verbatim: c.word).dsText(.label15).foregroundStyle(DS.textSecondary)
                            Spacer(minLength: 0)
                            figure(c)
                        }
                        .lineLimit(1).minimumScaleFactor(0.6)
                    }
                }
            }
        } else {
            PrivateMatrixLine(widths: widths) { DSPlaceMark(mark: mark) } item: { figure(cells[$0]) }
                .frame(minHeight: pitch)
        }
    }

    private func figure(_ c: PrivateMatrix.Cell) -> some View {
        Text(verbatim: c.figure ?? "–")
            .dsText(.heading20).fontWeight(c.leads ? .heavy : .medium).monospacedDigit()
            .foregroundStyle(DS.textPrimary)
            // A figure read late rolls in where its dash stood.
            .contentTransition(.numericText())
            .animation(DS.Motion.swap, value: c.figure)
    }
}
