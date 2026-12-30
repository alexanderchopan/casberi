import SwiftUI

/// **MOVE STANDS ON HOME.** A button that opened a menu of verbs cost a tap
/// before anything moved, so the verbs are keys under the cards. Receive is the
/// one that opens no page: held down, it turns the cards over in place, from
/// what you have to where you can be paid, each with its Copy. The balance, the
/// views and the keys hold still; what your money did steps aside.
@MainActor @Observable final class HomeReceive {
    static let shared = HomeReceive()

    /// The key is down.
    private(set) var on = false
    /// The cards you are paid at are the ones showing, from the middle of
    /// their turn: what comes with them (Make private) comes then.
    private(set) var drawn = false
    /// The cards you are paid at are in place, though they may still stand
    /// edge-on. Both sets stand through a turn, so a back is there before its
    /// front has gone and the stack is never empty.
    private(set) var backs = false
    /// The cards you hold are in place.
    private(set) var fronts = true
    /// Which faces are up: your money, or where you are paid (`HomeCardTurn`).
    private(set) var over = false
    /// The view each set keeps through a turn that changes the view under it
    /// (All's cards turning into Private's places). Nil is the view picked.
    private(set) var frontView: HoldingsLens?
    private(set) var backView: HoldingsLens?
    /// The open card, nil or "" for none.
    var front: String?
    /// What was asked of the cards (`HomeReceiveAsks`): the ones that answer
    /// stay lit. Nothing asked while the key is up.
    var ask = ReceiveAsk()
    /// What Make private can take (`HomeMakePrivate`).
    let envelope = PocketEnvelope()

    @ObservationIgnored private var run = 0
    /// The view to go back to: Receive pressed on All, which lists tokens and
    /// no place, shows the places it can be paid at.
    @ObservationIgnored private var from: HoldingsLens?
    @ObservationIgnored private var away: Date?

    /// Heard here, not on Home: you can leave the app from any page. Back in a
    /// minute from pasting an address, the cards are as you left them; later,
    /// Home is your money again.
    private init() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { HomeReceive.shared.away = .now }
        }
        center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                guard let away = HomeReceive.shared.away, Date.now.timeIntervalSince(away) > 120 else { return }
                HomeReceive.shared.rest()
            }
        }
    }

    func set(_ now: Bool, reduceMotion: Bool) {
        guard now != on else { return }
        run += 1
        if envelope.held != nil { envelope.drop() }
        let mine = run
        withAnimation(DS.Motion.standard) {
            on = now
            ask = ReceiveAsk()
        }
        guard !reduceMotion else {
            // No turn: one set of cards gives way to the other with a fade.
            withAnimation(DS.Motion.standard) {
                front = nil
                pickView(now)
                settle(now)
            }
            return
        }
        // The set coming is put in place edge-on, and each set keeps the view
        // it stands in: your money the one it was in, the cards you are paid
        // at the one the turn goes to. Pressed again mid-turn, both are there
        // already and turn back from where they are.
        let was = HoldingsFold.shared.lens
        let next = now ? (was == .all ? Self.paidView : was) : (from ?? was)
        withTransaction(Self.still) {
            frontView = now ? was : next
            backView = now ? next : was
            if now { backs = true } else { fronts = true }
        }
        // The view changes with the key, so the balance rolls its digits as
        // the cards turn. Changed at the cards' edge with nothing animating,
        // it cut from one figure to the other.
        withAnimation(DS.Motion.standard) {
            front = nil
            pickView(now)
        }
        Task { @MainActor in
            // A frame, so the cards coming are laid out before they turn.
            try? await Task.sleep(for: .milliseconds(20))
            guard run == mine else { return }
            over = now
            try? await Task.sleep(for: .seconds(DS.Motion.cardTurnDuration / 2))
            guard run == mine else { return }
            drawn = now
            // The last card has come round by now.
            try? await Task.sleep(for: .seconds(DS.Motion.cardTurnDuration / 2
                                                + DS.Motion.cardTurnStep * Double(HomeCardTurn.staggered)))
            guard run == mine else { return }
            withTransaction(Self.still) { settle(now) }
        }
    }

    /// Put in place or taken away with nothing seen to move: the cards it
    /// touches stand edge-on.
    private static var still: Transaction {
        var quiet = Transaction()
        quiet.disablesAnimations = true
        return quiet
    }

    /// The view the cards coming are in. Only the view: what stood open on
    /// the cards turning away stays open until they are gone (`settle`).
    private func pickView(_ now: Bool) {
        let fold = HoldingsFold.shared
        if now {
            guard fold.lens == .all else { return }
            from = .all
            fold.turn(to: Self.paidView)
        } else {
            back()
        }
    }

    /// Where All is paid: its private places, or Safe's card where there are none.
    private static var paidView: HoldingsLens { ReceivePlaces.hasPrivate ? .privately : .publicly }

    private func back() {
        if let from { HoldingsFold.shared.turn(to: from) }
        from = nil
    }

    /// The turn is over: the cards facing away leave, and the ones left draw
    /// the view picked.
    private func settle(_ now: Bool) {
        drawn = now
        over = now
        backs = now
        fronts = !now
        frontView = nil
        backView = nil
        // All's cards are left for another view's, as a pick leaves them:
        // what stood open on them is shut once nobody sees it.
        if now, from != nil { HoldingsFold.shared.shut() }
    }

    /// The way back stands: the cards say where you are paid, on Home with
    /// nothing over it.
    static func backStands(_ chrome: ShellChrome) -> Bool { shared.on && chrome.homeStanding }

    /// A token is in the hand. Only while the cards are turned: its row can
    /// leave under the finger, and nothing may say so to it.
    var carrying: Bool { on && envelope.held != nil }

    /// The back disc and the swipe right, as on every page off Home: the cards
    /// turn back, as the key coming up turns them.
    func goBack() { set(false, reduceMotion: UIAccessibility.isReduceMotionEnabled) }

    /// A view was picked by hand: nothing to go back to, and both sets of
    /// cards show the view picked, mid-turn too.
    func stays() {
        from = nil
        frontView = nil
        backView = nil
    }

    /// Your money again, with nothing seen to turn.
    func rest() {
        guard on || drawn || backs else { return }
        run += 1
        if envelope.held != nil { envelope.drop() }
        on = false
        ask = ReceiveAsk()
        front = nil
        back()
        settle(false)
    }
}

/// One card's part in the turn. A card you hold goes over to its edge, and
/// the card you are paid at comes round from that edge in its place: one move
/// about the card's own middle, front to back, each card starting a moment
/// after the one over it. The two halves meet at the edge at full speed, so
/// the turn is slowest at its faces and never passes edge-on.
struct HomeCardTurn: ViewModifier {
    let place: Int
    /// A card you are paid at: the other side of the one you hold.
    var back = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The cards past this one start with it: a tall stack is not kept waiting.
    static let staggered = 4

    func body(content: Content) -> some View {
        let over = HomeReceive.shared.over
        // Under Reduce Motion nothing turns: the two sets change with a fade.
        let angle: Double = reduceMotion ? 0 : back ? (over ? 0 : -90) : (over ? 90 : 0)
        let late = DS.Motion.cardTurnStep * Double(min(place, Self.staggered))
        // The side leaving quickens to its edge; the side coming starts when
        // that one is there, and slows to its face.
        let leaving = back != over
        content
            .animation(leaving ? DS.Motion.cardTurnOut.delay(late)
                        : DS.Motion.cardTurnIn.delay(late + DS.Motion.cardTurnDuration / 2)) {
                $0.rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0), perspective: 0.4)
            }
            // Only the side facing you takes the hand.
            .allowsHitTesting(back == over)
    }
}

/// The cards you are paid at, where the ones you hold stood.
struct HomeReceiveCards: View {
    @Environment(ShellChrome.self) private var chrome
    let account: String
    /// The rows Home's cards are tall, which these share.
    let lines: Int
    /// The view over them, whose places these are; nil before there are views.
    let lens: HoldingsLens?
    /// The rows Safe's card has on Public.
    let safeRows: Int
    /// The open card, read by the page and handed down: read only in here, the
    /// list never learned that its row had grown, and the card opened over the
    /// keys and Make private until something else redrew the page.
    let front: String?
    @State private var reach: [YourAccountOp.Network]?

    private var networks: [YourAccountOp.Network] {
        if let reach, !YourAccountReach.isAll(reach) { return reach }
        return YourAccountOp.networks.filter { !$0.isTest }
    }

    var body: some View {
        ReceivePlaces(account: account, networks: networks,
                      front: Binding(get: { front }, set: { HomeReceive.shared.front = $0 }),
                      payGas: { address, eth in
                          // A little ETH from your account to the one-time
                          // address that is waiting, yours to confirm.
                          MoveGrow.shared.open(.send, chrome, draft: MoveSentence.gasDraft(to: address, eth: eth))
                      },
                      home: HomeReceive.shared.envelope, lines: lines, lens: lens, safeRows: safeRows)
            .task { reach = await YourAccountReach.usable(account) }
    }
}

/// **BUY, EARN, RECEIVE, SEND, SWAP: ONE BAR.** Five keys cut from one piece
/// under the cards, on their edges, a glyph over each word. Loose and in the
/// bubbles' grey they read as things said. The glyph is white, since pink
/// over a word read as an error, and takes the colour of the card you have
/// open, where the key can start from it (`HomePick`).
struct HomeMoveKeys: View {
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let offered = MoveMenu.offered
        ViewThatFits(in: .horizontal) {
            row(offered)
            // The largest type: two rows.
            VStack(spacing: DS.Space.s2) {
                row(Array(offered.prefix(3)))
                row(Array(offered.dropFirst(3)))
            }
        }
        .background { HomeTurnPlace(id: Self.place) }
        // An open card pushes the keys it has just coloured down off the
        // screen: Home slides up as far as shows them and what stands under.
        .onChange(of: HoldingsFold.shared.openToken ?? HoldingsFold.shared.openPlace) { _, open in
            Task { @MainActor in
                // Once the card has its height.
                try? await Task.sleep(for: .milliseconds(420))
                guard (HoldingsFold.shared.openToken ?? HoldingsFold.shared.openPlace) == open else { return }
                guard open != nil else { HomeTurnPlace.unslide(Self.place); return }
                let seat = chrome.footSeat
                guard seat.height > 0 else { return }
                HomeTurnPlace.clear(Self.place, above: seat.minY - DS.Space.s3, most: HoldingsFold.shared.more ? Self.slideInList : Self.slide)
            }
        }
    }

    private static let place = "homeKeys"
    /// The views and the balance leave the top, never the card.
    private static let slide: CGFloat = 200
    /// A token in "8 more" stands lower, so it has further to go before it does.
    private static let slideInList: CGFloat = 340

    private func row(_ verbs: [MoveMenu.Verb]) -> some View {
        let pick = HomePick.shared
        return HStack(spacing: MoveBarKey.seam) {
            ForEach(verbs, id: \.self) { verb in
                let receives = verb == .receive
                let takes = pick.start(verb) != nil
                MoveBarKey(word: verb.label, glyph: verb.glyph, ink: takes ? pick.ink : nil,
                        on: receives && HomeReceive.shared.on,
                        first: verb == verbs.first, last: verb == verbs.last) {
                    // A fresh one: Move drops a draft five minutes old.
                    let start = pick.start(verb)
                    if receives {
                        MoveMenu.receive(chrome, reduceMotion: reduceMotion)
                    } else {
                        // Make it earn is Send's thread asking the other
                        // question, so it opens as Send does.
                        var opens = verb
                        if verb == .earn, case .sentence(let draft)? = start, draft.earns { opens = .send }
                        MoveGrow.shared.open(opens, chrome, start: start)
                    }
                }
                .accessibilityValue(takes ? Text(verbatim: pick.name) : Text(verbatim: ""))
                .accessibilityHint(receives ? Text("Shows your addresses") : Text(verbatim: ""))
            }
        }
    }
}

/// **MAKE SOMETHING PRIVATE,** under the keys while Receive is down: the verb,
/// which opens the comparison (`MakePrivateChat`), and the tokens it can take,
/// each to tap or to carry up onto a private card.
struct HomeMakePrivate: View {
    @Environment(ShellChrome.self) private var chrome

    var body: some View {
        let envelope = HomeReceive.shared.envelope
        HStack(spacing: DS.Space.s2) {
            HomePrivateVerb { MoveGrow.shared.open(.send, chrome, draft: MoveSentence.makePrivateDraft()) }
            Spacer(minLength: 0)
            // To carry onto a private card, so only where those stand.
            if !envelope.tokens.isEmpty, HoldingsFold.shared.lens != .publicly {
                PocketTokens(envelope: envelope) { token in
                    MoveGrow.shared.open(.send, chrome, draft: MoveSentence.pocketDraft(token))
                }
            }
        }
        // The verb stands under the cards' marks.
        .padding(.horizontal, HomeThread.lead)
        .padding(.bottom, DS.Space.s3)
        // It comes with the cards: at once, it was read through what was leaving.
        .opacity(HomeReceive.shared.drawn ? 1 : 0)
        .animation(DS.Motion.standard, value: HomeReceive.shared.drawn)
        // A row of its own, so the cards' row keeps its height and nothing over
        // it moves as they turn. A token carried up from here rides over them.
        .homeChatRow()
    }
}

/// The words, one drawing for both places that say them under the keys.
struct HomePrivateVerb: View {
    var word = MakePrivateChat.title
    let act: () -> Void

    var body: some View {
        Button(action: act) {
            Text(verbatim: word)
                .dsText(.body20).fontWeight(.semibold)
                .foregroundStyle(DS.moveInk)
                .frame(minHeight: DS.Hit.min)
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
    }
}

/// An opened card is seen whole: Home slides up as far as its foot, and back
/// when the card shuts.
struct HomeReceiveFollows: ViewModifier {
    let on: Bool
    let proxy: ScrollViewProxy
    /// How tall Home is, which a card changes as it opens.
    @State private var tall: CGFloat = 0

    func body(content: Content) -> some View {
        if on {
            content
                // Laid out later than both waits below, the card pushed Make
                // private under the back disc and nothing brought it up: so
                // Home follows its own height too, once that stands still.
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height } action: { _, now in tall = now }
                .task(id: tall) {
                    try? await Task.sleep(for: .milliseconds(120))
                    guard !Task.isCancelled, HomeReceive.shared.on,
                          !(HomeReceive.shared.front ?? "").isEmpty else { return }
                    withAnimation(DS.Motion.standard) { proxy.scrollTo(FeedScreen.homeFloorAnchor, anchor: .bottom) }
                }
                .onChange(of: HomeReceive.shared.front ?? "") { _, open in
                    Task { @MainActor in
                        // The card and the floor under it are laid out first, and
                        // a busy phone lays them out late: asked again once the
                        // card has settled, which moves nothing already there.
                        for wait in [90, 420] {
                            try? await Task.sleep(for: .milliseconds(wait))
                            guard HomeReceive.shared.front ?? "" == open else { return }
                            withAnimation(DS.Motion.standard) {
                                if open.isEmpty { proxy.scrollTo(FeedScreen.roomTitleAnchor, anchor: .top) }
                                else { proxy.scrollTo(FeedScreen.homeFloorAnchor, anchor: .bottom) }
                            }
                        }
                    }
                }
                #if DEBUG
                // `-homeReceive YES|<card id>`: Receive is pressed, and that card opened.
                .task {
                    guard let asked = UserDefaults.standard.string(forKey: "homeReceive"), asked != "NO" else { return }
                    if asked == "public" { HoldingsFold.shared.pick(.publicly) }
                    try? await Task.sleep(for: .seconds(6))
                    HomeReceive.shared.set(true, reduceMotion: false)
                    // `-receiveAsk wallet|<symbol>|wallet+<symbol>`: asked once the cards have turned.
                    if let words = UserDefaults.standard.string(forKey: "receiveAsk") {
                        try? await Task.sleep(for: .seconds(2))
                        let parts = words.split(separator: "+").map(String.init)
                        withAnimation(DS.Motion.standard) {
                            HomeReceive.shared.ask = ReceiveAsk(anyWallet: parts.contains("wallet"),
                                                                token: parts.first { $0 != "wallet" })
                        }
                    }
                    guard asked != "YES" else { return }
                    try? await Task.sleep(for: .seconds(2))
                    withAnimation(DS.Motion.standard) { HomeReceive.shared.front = asked }
                }
                #endif
        } else {
            content
        }
    }
}

/// **WHAT YOU CAN ASK THE CARDS,** under the keys while Receive is down: who is
/// paying, and in what. Two questions, because those are what someone being
/// paid has to settle before an address is any use; each is a yes or a no, so
/// the cards answer by staying lit and nothing has to be read off them. Asked
/// together, a card must fit both. Only where there is more than one card to
/// tell apart.
struct HomeReceiveAsks: View {
    var body: some View {
        let places = ReceivePlaces.shown(HoldingsFold.shared.lens).map(ReceivePlaces.doors)
        if places.count > 1 {
            ReceiveAsks(tokens: ReceiveAsk.offered(places), ask: Binding(get: { HomeReceive.shared.ask },
                                                                        set: { HomeReceive.shared.ask = $0 }))
                // Under the cards' names, as Make private stands under their marks.
                .padding(.horizontal, HomeThread.lead)
                .padding(.bottom, DS.Space.s2)
                // It comes with the cards it asks.
                .opacity(HomeReceive.shared.drawn ? 1 : 0)
                .animation(DS.Motion.standard, value: HomeReceive.shared.drawn)
                .homeChatRow()
        }
    }
}
