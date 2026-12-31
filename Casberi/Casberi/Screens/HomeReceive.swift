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
    /// Receive is on with more than one card to tell apart: Token and Network
    /// stand over the cards, the cards stand under Private and Public, and
    /// Home's view keys step away.
    var asks: Bool { on && Self.places.count > 1 }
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
    /// The cards you are paid at give the stack its height, and yours lie over
    /// them taking none: the keys go to where they will stand while the cards
    /// turn, instead of cutting there once the turn is over.
    private(set) var seated = false
    /// The thread under the cards is taken off the page. It fades with the key
    /// (`HomeThreadSteps`) and leaves once the turn is over, and it comes back
    /// once the keys are in place: a `List` lays out no new height for a row
    /// while others come or go under it, so the page rose and dropped again.
    private(set) var alone = false
    /// The thread is not to be seen: from the key going down until the keys
    /// are back in place. Shown sooner, on a second press mid-turn, its
    /// bubbles rode up over the keys.
    private(set) var hushed = false
    /// The last card to start on the way in, which is the first on the way out.
    private(set) var lastPlace = 0
    /// The view each set keeps through a turn that changes the view under it
    /// (All's cards turning into Private's places). Nil is the view picked.
    private(set) var frontView: HoldingsLens?
    private(set) var backView: HoldingsLens?
    /// The open card, nil or "" for none.
    var front: String?
    /// What was asked of the cards (`HomeReceivePicks`): the ones that answer
    /// stay lit. Nothing asked while the key is up.
    var ask = ReceiveAsk()
    /// The picker whose list stands in the cards' place.
    enum Pick { case token, network }
    var picking: Pick?

    /// Every place you are paid at, with the addresses each gives. One
    /// Receive: no view narrows it.
    static var places: [(id: String, doors: [ReceiveAsk.Door])] {
        ReceivePlaces.shown(.all).map { (id: $0, doors: ReceivePlaces.doors($0)) }
    }

    /// A pick was made: the cards come back, and the one card left lit opens,
    /// since there is nothing left to choose between.
    func asked(_ next: ReceiveAsk, keeps: Bool = true) {
        ask = next
        picking = nil
        if keeps { Self.keep(next) }
        if let one = next.only(Self.places) { front = one }
    }

    /// **RECEIVE OPENS ON WHAT YOU WERE LAST PAID IN.** Most people are paid
    /// the same token over the same network again and again, so the pickers
    /// come back as they were left and the next payment is one tap on Copy.
    /// Only what was asked is kept: no card is opened and no place is picked,
    /// and the cross at each bubble takes it back.
    private static let lastKey = "receive.lastAsk.v1"

    static func keep(_ ask: ReceiveAsk) { UserDefaults.standard.set(ask.kept, forKey: lastKey) }

    /// The last pick, as far as the cards here still answer it. Nothing where
    /// there is one card, which has no pickers to take it back with.
    static func last(_ places: [[ReceiveAsk.Door]]) -> ReceiveAsk {
        guard places.count > 1 else { return ReceiveAsk() }
        #if DEBUG
        // A launch that presses Receive itself starts with nothing asked.
        if UserDefaults.standard.string(forKey: "homeReceive") != nil { return ReceiveAsk() }
        #endif
        return ReceiveAsk(kept: UserDefaults.standard.string(forKey: lastKey) ?? "").standing(places)
    }

    @ObservationIgnored private var run = 0
    /// The view to go back to: Receive shows every place you are paid at,
    /// Private and Public, whichever view it was pressed in.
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
        let mine = run
        withAnimation(DS.Motion.standard) {
            on = now
            ask = now ? Self.last(Self.places.map(\.doors)) : ReceiveAsk()
            picking = nil
        }
        guard !reduceMotion else {
            // No turn: one set of cards gives way to the other with a fade.
            withAnimation(DS.Motion.standard) {
                if now { hushed = true }
                front = nil
                pickView(now)
                settle(now)
            }
            // The thread's rows come and go once the keys are in place, as
            // they do with the turn: sooner, and the page rose and dropped.
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(DS.Motion.duration + 0.05))
                guard run == mine else { return }
                if now {
                    withTransaction(Self.still) { alone = true }
                } else {
                    withAnimation(DS.Motion.standard) { alone = false; hushed = false }
                }
            }
            return
        }
        // The set coming is put in place edge-on, and each set keeps the view
        // it stands in: your money the one it was in, the cards you are paid
        // at the one the turn goes to. Pressed again mid-turn, both are there
        // already and turn back from where they are.
        let was = HoldingsFold.shared.lens
        let next: HoldingsLens = now ? .all : (from ?? was)
        withTransaction(Self.still) {
            frontView = now ? was : next
            backView = now ? next : was
            lastPlace = min(HomeCardTurn.staggered, max(Self.places.count - 1, 0))
            if now { backs = true } else { fronts = true }
        }
        // The view changes with the key, so the balance rolls its digits as
        // the cards turn. Changed at the cards' edge with nothing animating,
        // it cut from one figure to the other.
        withAnimation(DS.Motion.standard) {
            front = nil
            pickView(now)
            if now { seated = true; hushed = true }
        }
        Task { @MainActor in
            // A frame, so the cards coming are laid out before they turn.
            try? await Task.sleep(for: .milliseconds(20))
            guard run == mine else { return }
            over = now
            // The keys rise into the room Safe's card leaves as it goes.
            let rise = now ? 0 : DS.Motion.cardTurnDuration / 3
            try? await Task.sleep(for: .seconds(rise))
            guard run == mine else { return }
            if !now { withAnimation(DS.Motion.standard) { seated = false } }
            try? await Task.sleep(for: .seconds(DS.Motion.cardTurnDuration / 2 - rise))
            guard run == mine else { return }
            drawn = now
            if !now {
                // The keys are in place: the thread lands under them.
                let landing = rise + DS.Motion.duration + 0.05 - DS.Motion.cardTurnDuration / 2
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(landing))
                    guard run == mine else { return }
                    withAnimation(DS.Motion.standard) { alone = false; hushed = false }
                }
            }
            // The last card has come round by now.
            try? await Task.sleep(for: .seconds(DS.Motion.cardTurnDuration / 2
                                                + DS.Motion.cardTurnStep * Double(HomeCardTurn.staggered)))
            guard run == mine else { return }
            withTransaction(Self.still) {
                settle(now)
                if now { alone = true }
            }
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
            // One Receive: every place, so nobody has to know which view
            // holds the card that takes what they are paid in.
            guard fold.lens != .all else { return }
            from = fold.lens
            fold.turn(to: .all)
        } else {
            back()
        }
    }

    private func back() {
        if let from { HoldingsFold.shared.turn(to: from) }
        from = nil
    }

    /// The turn is over: the cards facing away leave, and the ones left draw
    /// the view picked.
    private func settle(_ now: Bool) {
        drawn = now
        over = now
        seated = now
        backs = now
        fronts = !now
        frontView = nil
        backView = nil
        // Your money's cards are left for the places you are paid at, as a
        // pick leaves them: what stood open on them is shut once nobody sees it.
        if now { HoldingsFold.shared.shut() }
    }

    /// The way back stands: the cards say where you are paid, on Home with
    /// nothing over it.
    static func backStands(_ chrome: ShellChrome) -> Bool { shared.on && chrome.homeStanding }

    /// The back disc and the swipe right, as on every page off Home: the cards
    /// turn back, as the key coming up turns them.
    /// An open list shuts first.
    func goBack() {
        if picking != nil {
            withAnimation(DS.Motion.standard) { picking = nil }
        } else {
            set(false, reduceMotion: UIAccessibility.isReduceMotionEnabled)
        }
    }

    /// A view was picked by hand, which only happens once Receive is off,
    /// its keys being away while it is on: mid-turn back, nothing is left to
    /// go back to, and both sets of cards show the view picked.
    func stays() {
        from = nil
        frontView = nil
        backView = nil
        ask = ReceiveAsk()
        picking = nil
    }

    /// Your money again, with nothing seen to turn.
    func rest() {
        guard on || drawn || backs else { return }
        run += 1
        on = false
        alone = false
        hushed = false
        ask = ReceiveAsk()
        picking = nil
        front = nil
        back()
        settle(false)
    }
}

/// One card's part in the turn. A card you hold goes over to its edge, and
/// the card you are paid at comes round from that edge in its place: one move
/// about the card's own middle, front to back, each card starting a moment
/// after the one over it. Back again they go in the other order, the last
/// card first, as the same move run backwards. The two halves meet at the edge at full speed, so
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
        let turn = over ? min(place, Self.staggered) : max(HomeReceive.shared.lastPlace - place, 0)
        let late = DS.Motion.cardTurnStep * Double(turn)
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

/// The thread steps aside where it stands while the cards say where you are
/// paid. It reads the key itself, so a press redraws none of its rows.
struct HomeThreadSteps: ViewModifier {
    func body(content: Content) -> some View {
        let hushed = HomeReceive.shared.hushed
        content
            .opacity(hushed ? 0 : 1)
            .animation(DS.Motion.swap, value: hushed)
            .allowsHitTesting(!hushed)
    }
}

/// A group's word comes with its cards, from the middle of their turn, and is
/// gone as they start back: it hung over your money until the turn was over.
struct HomeTurnWord: ViewModifier {
    func body(content: Content) -> some View {
        let stands = HomeReceive.shared.on && HomeReceive.shared.drawn
        content
            .opacity(stands ? 1 : 0)
            .animation(stands ? DS.Motion.swap : DS.Motion.swap.speed(2), value: stands)
            .transition(.opacity)
    }
}

/// Which side of the turn gives the stack its height. The other is whole over
/// it and takes no room, so the page has one height to go to, once.
struct HomeTurnSeat: ViewModifier {
    let seated: Bool

    func body(content: Content) -> some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: seated ? nil : 0, alignment: .top)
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
                      home: true, lines: lines, lens: lens, safeRows: safeRows)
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
        .onChange(of: HomeReceive.shared.alone) { _, alone in
            guard alone else { HomeTurnPlace.unslide(Self.place); return }
            Task { @MainActor in
                // Once the floor has the disc's height.
                try? await Task.sleep(for: .milliseconds(60))
                Self.clearFoot(chrome)
            }
        }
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

    /// **THE BACK DISC NEVER STANDS ON A KEY.** At larger text Receive's
    /// cards push the keys down to the foot, where the disc lay over Buy.
    /// Home slides up until they are clear; where they already are, nothing
    /// moves.
    @MainActor static func clearFoot(_ chrome: ShellChrome) {
        let seat = chrome.footSeat
        guard HomeReceive.shared.on, seat.height > 0 else { return }
        HomeTurnPlace.clear(place, above: seat.minY - DS.Space.s3, most: slideInList, least: DS.Space.s3)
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
    @Environment(ShellChrome.self) private var chrome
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
                        guard open.isEmpty else { return }
                        try? await Task.sleep(for: .seconds(DS.Motion.duration + 0.05))
                        if (HomeReceive.shared.front ?? "").isEmpty { HomeMoveKeys.clearFoot(chrome) }
                    }
                }
                #if DEBUG
                // `-homeReceive YES|<card id>`: Receive is pressed, and that card opened.
                .task {
                    guard let asked = UserDefaults.standard.string(forKey: "homeReceive"), asked != "NO" else { return }
                    try? await Task.sleep(for: .seconds(6))
                    HomeReceive.shared.set(true, reduceMotion: false)
                    // `-receiveAsk <symbol>|<symbol>+<network>|+<network>`: asked once the cards have turned;
                    // `-receivePick token|network` leaves that picker's list open.
                    if let words = UserDefaults.standard.string(forKey: "receiveAsk") {
                        try? await Task.sleep(for: .seconds(2))
                        let parts = words.split(separator: "+", omittingEmptySubsequences: false).map(String.init)
                        withAnimation(DS.Motion.standard) {
                            HomeReceive.shared.asked(ReceiveAsk(token: parts.first.flatMap { $0.isEmpty ? nil : $0 },
                                                                network: parts.count > 1 ? parts[1] : nil), keeps: false)
                        }
                    }
                    if let side = UserDefaults.standard.string(forKey: "receivePick") {
                        try? await Task.sleep(for: .seconds(1))
                        withAnimation(DS.Motion.standard) { HomeReceive.shared.picking = side == "network" ? .network : .token }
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

/// **TOKEN AND NETWORK, WHERE THE BALANCE STANDS,** while Receive is down:
/// the question over the cards that answer it, in the place From and To hold
/// on Send, so the cards do not move. Your balance is not what you came for
/// while you are being paid; it is back as the key comes up. Only where there
/// is more than one card to tell apart.
struct HomeReceivePicks: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize

    /// How far the pickers stand above the balance's room, and the cards'
    /// word reaches up into it: the word's own height and its air.
    static let lift = MoveGroupWord.height + DS.Space.s1

    func body(content: Content) -> some View {
        let receive = HomeReceive.shared
        let stands = receive.asks
        let balance = content
            .opacity(stands ? 0 : 1)
            // One leaves before the other comes: the figure was read through
            // the bubbles for the length of the fade.
            .animation(stands ? DS.Motion.swap.speed(2) : DS.Motion.swap.delay(0.1), value: stands)
            .allowsHitTesting(!stands)
            .accessibilityHidden(stands)
        Group {
            if typeSize > .large {
                // Larger text: the bubbles take the room they need, and the
                // cards step down for them, never standing under them.
                ZStack(alignment: .leading) {
                    balance
                    if stands { pickers(receive) }
                }
            } else {
                // The bubbles stand over the balance's room and its air, so
                // the cards are where they are on Home at rest.
                // Up into the room the view keys left, by the height of the
                // word that stands over the first card, as on Send.
                balance.overlay(alignment: .leading) {
                    if stands { pickers(receive).offset(y: -Self.lift) }
                }
            }
        }
        .animation(DS.Motion.standard, value: stands)
    }

    private func pickers(_ receive: HomeReceive) -> some View {
        ReceivePickers(ask: receive.ask, picking: receive.picking) { side in
            withAnimation(DS.Motion.standard) { receive.picking = receive.picking == side ? nil : side }
        } clear: { side in
            withAnimation(DS.Motion.standard) { receive.asked(receive.ask.without(side == .token)) }
        }
        .transition(.asymmetric(insertion: .opacity.animation(DS.Motion.swap.delay(0.1)),
                                removal: .opacity.animation(DS.Motion.swap.speed(2))))
    }
}

/// The list the open picker asks from, in the cards' place.
struct HomeReceivePickList: View {
    let pick: HomeReceive.Pick
    /// The tokens in your public account, biggest first.
    var held: [String] = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ReceivePickList(pick: pick, places: HomeReceive.places,
                        held: held + ReceivePlaces.heldPrivately, ask: HomeReceive.shared.ask) { next in
            // The picked mark goes from its row to its bubble.
            withAnimation(reduceMotion ? nil : DS.Motion.standard) { HomeReceive.shared.asked(next) }
        }
        .homePlaceCards()
    }
}
