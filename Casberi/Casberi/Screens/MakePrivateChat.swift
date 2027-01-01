import SwiftUI

/// **HOW MUCH GOES WHERE (spec `docs/specs/make-private-chat-spec.md`).**
/// Money that arrives in public waits for somewhere to go, and one place is
/// seldom the whole answer. This is the one page Make private still has of
/// its own: the token, and the places that take it under Gets, Hides, Ready
/// and Cost. A tap on a place picks it, the amount keys every page has give
/// it its share from the foot, and the bubble then says what stays in
/// public. Each place's own page sends its part (`RoutePlan`).
///
/// Everything else Make private asked or said is Send: which token is
/// Send's From, the places side by side are Send's To (`PrivatePlaceTable`),
/// and what a token needs first is said there (`PrivateDoorNotes`). A page
/// of its own hid that making money private is a send.
///
/// No model writes these figures: they are `PrivatePlaces`' facts and the
/// rates read live. Nothing is picked; places stand A–Z.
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
    /// The token in Send's hand, by id.
    let chosen: String?
    let open: PrivatePlaces.Open
    let read: PrivatePlaces.Read
    /// To Swap, the token in hand: off Ethereum, or a token no place takes.
    let swap: (Token) -> Void
    let leave: () -> Void
    /// To Swap for TAC, Tacit's token, from a token Tacit does not take.
    let swapForTAC: (Token) -> Void
    /// To Security, where a co-signer is added (Tacit opens with one).
    let addCoSigner: () -> Void
    /// The rates are still being asked for.
    var ratesReading = false
    let routes: Routes

    struct Routes {
        /// A place's own page, its part filled in.
        let go: (PrivatePlaces.Place, Token, String) -> Void
    }

    /// The token being routed and how much of it there is: only with a
    /// figure to split and a place to take it.
    private var routed: (Routes, Token, Double)? {
        guard let token, let whole = token.amount, whole > 0, !routable.isEmpty else { return nil }
        return (routes, token, whole)
    }

    /// The places a part can be sent to from here: every place that takes
    /// the token. ETH into Tacit is a Send to its pool, and Send takes its
    /// part as a place's own page does.
    private var routable: [PrivatePlaces.Place] { shown }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var token: Token? { chosen.flatMap { id in tokens.first { $0.id == id } } }

    /// The places the token can go to.
    private var shown: [PrivatePlaces.Place] {
        guard let token else { return [] }
        if token.rides { return [.pools] }
        guard token.onEthereum else { return [] }
        return PrivatePlaces.takes(token.symbol, open: open)
    }

    var body: some View {
        MoveReceiptDeck(title: Self.title, inTray: true, back: leave, bleed: MovePlaceCards.out, lines: { EmptyView() }, content: {
            // Nothing here scrolls by itself: the card holds its place
            // through the answer, as it does from Home to Move.
            MoveDeckScroll { VStack(alignment: .leading, spacing: DSBubble.gap) {
                if let (_, token, whole) = routed {
                    // How much, where Home's balance stands, so the card
                    // under it never moves.
                    Text(verbatim: token.figure)
                        .dsText(.price64).monospacedDigit()
                        .foregroundStyle(DS.balanceInk)
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .padding(.leading, DS.Space.s4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(minHeight: Self.questionHeight, alignment: .bottom)
                    // The token, alone on its card; a tap on it is Send,
                    // where another can be picked.
                    if let mine = places.lazy.flatMap(\.choices).first(where: { $0.id == token.id }) {
                        MovePickedCard(choice: mine)
                            .padding(.top, DS.Space.s2)
                            .accessibilityHint(Text("Choose another token"))
                    }
                    if PrivateDoorNotes.says(token, open: open, places: routable, rides: false) {
                        PrivateDoorNotes(token: token, open: open, places: routable, rides: false,
                                         swap: { swap(token) }, swapForTAC: { swapForTAC(token) }, addCoSigner: addCoSigner)
                    }
                    routeAnswer(token, whole: whole)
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

    /// The last card laid down is the one felt.
    private func landed(_ count: Int) async {
        guard !reduceMotion, count > 0 else { return }
        try? await Task.sleep(for: .seconds(Self.leaves + Self.beat * Double(count - 1) + 0.22))
        if !Task.isCancelled { DSHaptic.card() }
    }

    /// A private place's card, as Home colours it. Starfish and Tacit wear
    /// one mark: Starfish's card is the dark one.
    fileprivate static func band(_ place: PrivatePlaces.Place, twin: Bool) -> HomePlaceBand.Tint {
        let own: HomePlaceBand.Tint? = switch place {
        case .aztec: HomePlaceBand.tint(FeedScreen.homeAztecPlace)
        case .pools: HomePlaceBand.tint(FeedScreen.homePoolsPlace)
        case .railgun: HomePlaceBand.tint(FeedScreen.homeRailgunPlace)
        case .tacit: HomePlaceBand.tint(FeedScreen.homeTacitPlace)
        case .starfish: twin ? HomePlaceBand.starfishBesideTacit : HomePlaceBand.starfish
        }
        return own ?? HomePlaceBand.group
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

    /// How long your tokens take to leave before the answer comes.
    fileprivate static let leaves: Double = 0.12
    /// Between one place's card and the next.
    fileprivate static let beat: Double = 0.05

    /// What a dash is said as aloud, where the place quotes it on its page.
    private func later(_ q: PrivatePlaces.Question, _ place: PrivatePlaces.Place, _ token: Token) -> String? {
        PrivatePlaces.figure(q, place, symbol: token.symbol, read: read) == nil
            ? PrivatePlaces.answer(q, place, symbol: token.symbol, read: read) : nil
    }

    // MARK: - The thread

    private func told(_ words: String) -> some View {
        HomeAddTold(words: Text(verbatim: words))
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

/// **WHERE A TOKEN CAN GO PRIVATELY, SIDE BY SIDE: ONE TABLE.** Home's cards
/// for the places that take it, one behind another under its name, Make
/// private, and the four words they answer: You have, Ready, Cost, Earns.
/// Send's To draws it: making money private is a send, and someone who taps
/// Send has to be able to tell the places apart without knowing to look for
/// another page. One line a place and a choice that changed it made you ask
/// four times to compare once.
///
/// **WHAT YOU HAVE THERE LEADS, AND THE TABLE HAS A NAME.** Logos under four
/// words did not say these are your own places, what is already in each, or
/// what tapping one does. The balance beside a mark says it is yours, and
/// "Make private" over the marks names the act. Who a payment from a place
/// hides was the first column: "Both" and "Sender" told nobody anything, so
/// it is said aloud here and told when you pay.
struct PrivatePlaceTable: View {
    let places: [PrivatePlaces.Place]
    let symbol: String
    /// Its dollars, which a place's fee is worked out on; nil with no price,
    /// or while balances are hidden.
    var usd: Double? = nil
    /// Off Ethereum, and Privacy Pools takes it from there in one go.
    var rides = false
    let read: PrivatePlaces.Read
    /// What you hold in each place already.
    var held: [PrivatePlaces.Place: String] = [:]
    /// The places read and found empty. One in neither is not known: a dash.
    var empty: Set<PrivatePlaces.Place> = []
    /// No token is in From yet, or none these places quote: what you have
    /// and how soon, and no more. Cost and Earns are a token's, so they
    /// come with one; the same cards stand either way.
    var brief = false
    /// The rates are still being asked for.
    var ratesReading = false
    /// Dealt one after another, the last one felt: the answer to a question
    /// you were asked. In a list you open on every send they stand at once.
    var deals = true
    let go: (PrivatePlaces.Place) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View { table }

    private var table: some View {
        let lead = { (q: PrivatePlaces.Question?) in PrivatePlaces.best(q, among: places, symbol: symbol, read: read)?.place }
        let soonest = lead(.soon), cheapest = lead(.cost), most = lead(nil)
        return VStack(spacing: 0) {
            PrivateMatrixHead(words: Array(PrivateMatrix.sendWords.prefix(brief ? 2 : 4)), title: String(localized: "Make private"))
                // As a group's word over From's cards, so both lists' cards
                // start in one place.
                .padding(.bottom, DS.Space.s1)
            ForEach(Array(places.enumerated()), id: \.element) { i, place in
                let all: [PrivateMatrix.Cell] = [
                    .init(word: PrivateMatrix.have, figure: have(place),
                          quiet: held[place] == nil,
                          said: BalancePrivacy.shared.hidden ? String(localized: "Hidden") : nil),
                    .init(word: PrivateMatrix.ready, figure: PrivatePlaces.ready(place, symbol: symbol), leads: soonest == place,
                          said: PrivatePlaces.answer(.soon, place, symbol: symbol, read: read)),
                    .init(word: PrivateMatrix.cost, figure: PrivatePlaces.cost(place, symbol: symbol, read: read, usd: usd, crosses: rides),
                          leads: cheapest == place, said: rides ? String(localized: "Shown before you send") : later(.cost, place)),
                    .init(word: PrivateMatrix.earns, figure: PrivatePlaces.rate(place, symbol: symbol, read: read), leads: most == place,
                          said: PrivatePlaces.figure(nil, place, symbol: symbol, read: read) == nil ? PrivatePlaces.earns(place, symbol: symbol, read: read) : nil),
                ]
                PrivatePlaceCard(name: place.name, said: place == .tacit ? "Tacit V1" : place.name, mark: place.mark,
                                 band: MakePrivateChat.band(place, twin: places.contains(.tacit)),
                                 cells: Array(all.prefix(brief ? 2 : 4)), leadWidth: PrivateMatrix.titleWidth,
                                 unread: ratesReading ? String(localized: "Checking…") : String(localized: "Couldn't check"),
                                 held: nil, also: PrivatePlaces.answer(.hides, place, symbol: symbol, read: read),
                                 first: i == 0, last: i == places.count - 1,
                                 air: places.count > 4 ? DS.Space.s1 : DS.Space.s3,
                                 tap: { go(place) })
                    .modifier(PrivateDealt(after: deals ? MakePrivateChat.leaves + MakePrivateChat.beat * Double(i) : nil))
            }
        }
        // The last card laid down is the one felt.
        .task(id: "\(symbol)|\(places.count)") {
            guard deals, !reduceMotion, !places.isEmpty else { return }
            try? await Task.sleep(for: .seconds(MakePrivateChat.leaves + MakePrivateChat.beat * Double(places.count - 1) + 0.22))
            if !Task.isCancelled { DSHaptic.card() }
        }
    }

    /// What you have in a place: its figure, nothing once read, or not known.
    private func have(_ place: PrivatePlaces.Place) -> String? {
        if BalancePrivacy.shared.hidden { return BalancePrivacy.mask }
        return held[place] ?? (empty.contains(place) ? WalletValue.exactMoney(0) : nil)
    }

    /// What a dash is said as aloud, where the place quotes it on its page.
    private func later(_ q: PrivatePlaces.Question, _ place: PrivatePlaces.Place) -> String? {
        PrivatePlaces.figure(q, place, symbol: symbol, read: read) == nil
            ? PrivatePlaces.answer(q, place, symbol: symbol, read: read) : nil
    }
}

/// **WHAT A TOKEN NEEDS BEFORE IT CAN BE MADE PRIVATE,** said where Make
/// private's door landed: under Send's To. One on another network moves to
/// Ethereum first, one no place takes is swapped for one that can, and
/// Tacit says what it holds or needs. Each line has its way on as a reply.
/// Only from Make private's door: someone paying a friend is not asking.
struct PrivateDoorNotes: View {
    let token: MakePrivateChat.Token
    let open: PrivatePlaces.Open
    /// The places that take it.
    let places: [PrivatePlaces.Place]
    /// Said where the one place that takes it from another network stands
    /// over this: the rest take it on Ethereum.
    var rides = true
    let swap: () -> Void
    let swapForTAC: () -> Void
    let addCoSigner: () -> Void

    private enum Line: Hashable { case rides, elsewhere, none, tacitHolds, coSigner }

    private static func lines(_ t: MakePrivateChat.Token, open: PrivatePlaces.Open, places: [PrivatePlaces.Place], rides: Bool) -> [Line] {
        var out: [Line] = []
        if t.rides {
            if rides { out.append(.rides) }
        } else if !t.onEthereum {
            out.append(.elsewhere)
        } else if places.isEmpty {
            out.append(.none)
        }
        // Tacit, when it is yours: one swap away for a token neither Tacit
        // nor Starfish takes, and never left out unsaid for want of a
        // co-signer.
        let sym = t.symbol.uppercased()
        if t.onEthereum, open.tacit, open.firstPool, !PrivatePlaces.starfishTokens.contains(sym), sym != "ETH" { out.append(.tacitHolds) }
        if t.onEthereum, open.tacitNeedsCoSigner, PrivatePlaces.starfishTokens.contains(sym) || sym == "ETH" { out.append(.coSigner) }
        return out
    }

    /// Whether there is anything to say.
    static func says(_ t: MakePrivateChat.Token, open: PrivatePlaces.Open, places: [PrivatePlaces.Place], rides: Bool = true) -> Bool {
        !lines(t, open: open, places: places, rides: rides).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSBubble.gap) {
            ForEach(Self.lines(token, open: open, places: places, rides: rides), id: \.self) { line in
                switch line {
                case .rides:
                    told(String(localized: "The other places take it on Ethereum."))
                    reply(String(localized: "Move it to Ethereum"), swap)
                case .elsewhere:
                    told(String(localized: "Your \(token.symbol) is on \(token.network). To make it private, move it to Ethereum first."))
                    reply(String(localized: "Move it to Ethereum"), swap)
                case .none:
                    told(String(localized: "\(token.symbol) can't be made private."))
                    reply(String(localized: "Swap it for one that can"), swap)
                case .tacitHolds:
                    told(String(localized: "Tacit only holds TAC and ETH."))
                    reply(String(localized: "Swap it for TAC"), swapForTAC)
                case .coSigner:
                    told(String(localized: "To use Tacit, add a co-signer first."))
                    reply(String(localized: "Add a co-signer"), addCoSigner)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func told(_ words: String) -> some View { HomeAddTold(words: Text(verbatim: words)) }

    /// A verb you can answer with, in Move's pink.
    private func reply(_ word: String, _ act: @escaping () -> Void) -> some View {
        DSReplyBubble(word: word, action: act)
            // The bubble hides itself from VoiceOver; its words are said here.
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: word))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { act() }
            .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// What is said of Starfish's page, observed wherever it is read.
@MainActor @Observable final class PrivateCompare {
    static let shared = PrivateCompare()
    /// Starfish's page was opened from the thread, so it keeps its name:
    /// it stands in the sheet's own place, outside Move's page.
    var starfish = false
}

/// The matrix's columns: their words, and how wide each stands. A narrow
/// phone narrows them alike in every row, so the figures stay in line.
enum PrivateMatrix {
    static var hides: String { PrivatePlaces.Question.hides.words }
    static var ready: String { PrivatePlaces.Question.soon.words }
    static var cost: String { PrivatePlaces.Question.cost.words }
    static var earns: String { PrivatePlaces.Question.earns }
    /// Send's first column: what is in the place already.
    static var have: String { String(localized: "You have") }
    static var sendWords: [String] { [have, ready, cost, earns] }
    static let widths: [CGFloat] = [74, 78, 62, 52]
    /// The marks' column under the table's name, kept at every phone's width:
    /// as wide as a mark alone, "private" ran into "You have".
    static let titleWidth: CGFloat = 50
    /// How far a head of two lines stands over its one-line place. The list
    /// it leads gives it this much above its own top.
    static let headRise: CGFloat = 20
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
        /// Nothing there: said in the grey.
        var quiet = false
        /// The same fact in full, for VoiceOver.
        var said: String? = nil
    }
}

/// One line of the matrix: the mark's column, then the four.
private struct PrivateMatrixLine<Lead: View, Item: View>: View {
    var widths: [CGFloat] = PrivateMatrix.widths
    /// The marks' column.
    var leadWidth: CGFloat = DS.Mark.row
    @ViewBuilder let lead: () -> Lead
    @ViewBuilder let item: (Int) -> Item

    var body: some View {
        HStack(spacing: 0) {
            lead().frame(width: leadWidth, alignment: .leading)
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
    /// How long after the answer its turn comes; nil stands at once.
    let after: Double?
    @State private var up = false
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        content
            .opacity(up || still || after == nil ? 1 : 0)
            .offset(y: up || still || after == nil ? 0 : 48)
            .onAppear {
                guard !still, let after else { up = true; return }
                withAnimation(DS.Motion.slip.delay(after)) { up = true }
            }
    }
}

/// The words over the cards. Each card says them aloud itself.
private struct PrivateMatrixHead: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let words: [String]
    var widths = PrivateMatrix.widths
    /// The table's name, over the marks. On two lines that rise out of the
    /// head, never adding to it: a taller head moved the cards off the place
    /// they hold on every other page.
    var title: String? = nil

    var body: some View {
        // At the largest type each card carries its own words.
        if !typeSize.isAccessibilitySize {
            PrivateMatrixLine(widths: widths, leadWidth: title == nil ? DS.Mark.row : PrivateMatrix.titleWidth) {
                if let title { rising(title, ink: DS.textPrimary).fontWeight(.semibold) } else { Color.clear.frame(height: 0) }
            } item: { i in
                if title != nil, i == 0, let word = words.first {
                    rising(word, ink: DS.textSecondary)
                } else if i < words.count {
                    Text(verbatim: words[i]).dsText(.label15).foregroundStyle(DS.textSecondary)
                } else {
                    Color.clear.frame(height: 0)
                }
            }
            .padding(.horizontal, DS.Space.s4)
            // Its own height wherever it stands: in a list that offers it
            // less, the words shrank to fit.
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityHidden(true)
        }
    }

    /// A head on two lines, a word to a line, whose last line stands with the
    /// one-line heads: it takes one line's height and rises out of it.
    private func rising(_ words: String, ink: Color) -> some View {
        Text(verbatim: " ").dsText(.label15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottomLeading) {
                Text(verbatim: words.replacingOccurrences(of: " ", with: "\n"))
                    .dsText(.label15).foregroundStyle(ink)
                    .lineLimit(2).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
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
    /// The marks' column, as wide as the head over it draws it.
    var leadWidth: CGFloat = DS.Mark.row
    /// How a figure not known is said aloud.
    let unread: String
    /// What you hold there already, said aloud only.
    let held: String?
    /// One more fact said aloud only: who a payment from there hides.
    var also: String? = nil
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
            + [held.map { String(localized: "You have \($0)") }, also].compactMap { $0 }).joined(separator: ", ")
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
            PrivateMatrixLine(widths: widths, leadWidth: leadWidth) { DSPlaceMark(mark: mark) } item: { i in
                // A column with nothing yet keeps its width.
                if i < cells.count { figure(cells[i]) } else { Color.clear.frame(height: 0) }
            }
                .frame(minHeight: pitch)
        }
    }

    private func figure(_ c: PrivateMatrix.Cell) -> some View {
        Text(verbatim: c.figure ?? "–")
            .dsText(.heading20).fontWeight(c.leads ? .heavy : .medium).monospacedDigit()
            .foregroundStyle(c.quiet ? DS.textSecondary : DS.textPrimary)
            // A figure read late rolls in where its dash stood.
            .contentTransition(.numericText())
            .animation(DS.Motion.swap, value: c.figure)
    }
}
