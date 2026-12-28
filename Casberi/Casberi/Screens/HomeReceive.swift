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
    /// The cards drawn are the ones you are paid at: a moment after the key.
    private(set) var drawn = false
    /// Where the cards are in their turn.
    enum Turn { case flat, away, toward }
    private(set) var turn = Turn.flat
    /// The open card, nil or "" for none.
    var front: String?
    /// What Make private can take (`HomeMakePrivate`).
    let envelope = PocketEnvelope()

    @ObservationIgnored private var run = 0
    /// The view to go back to: Receive pressed on All, which lists tokens and
    /// no place, shows the places it can be paid at.
    @ObservationIgnored private var from: HoldingsLens?
    @ObservationIgnored private var away: Date?

    /// The last card is edge-on by now (`HomeCardTurn`).
    static let edgeOn = 0.24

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
        withAnimation(DS.Motion.standard) { on = now }
        guard !reduceMotion else {
            turn = .flat
            withAnimation(DS.Motion.standard) { change(now) }
            return
        }
        // Pressed again before the cards had changed: they turn back.
        guard drawn != now else { turn = .flat; return }
        turn = .away
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.edgeOn))
            guard run == mine else { return }
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { change(now); turn = .toward }
            // A frame, so the new cards are laid out edge-on before they turn.
            try? await Task.sleep(for: .milliseconds(20))
            guard run == mine else { return }
            turn = .flat
        }
    }

    /// The other cards, and the view they are in.
    private func change(_ now: Bool) {
        drawn = now
        front = nil
        let fold = HoldingsFold.shared
        if now {
            guard fold.lens == .all else { return }
            from = .all
            fold.pick(ReceivePlaces.hasPrivate ? .privately : .publicly)
        } else {
            back()
        }
    }

    private func back() {
        if let from { HoldingsFold.shared.pick(from) }
        from = nil
    }

    /// A view was picked by hand: nothing to go back to.
    func stays() { from = nil }

    /// Your money again, with nothing seen to turn.
    func rest() {
        guard on || drawn else { return }
        run += 1
        on = false
        drawn = false
        turn = .flat
        front = nil
        back()
    }
}

/// One card's part in the turn: it goes edge-on, and the card in its place
/// comes round from the other side, each a moment after the one over it.
struct HomeCardTurn: ViewModifier {
    let place: Int

    func body(content: Content) -> some View {
        let turn = HomeReceive.shared.turn
        let angle: Double = switch turn { case .flat: 0; case .away: 90; case .toward: -90 }
        let late = 0.02 * Double(min(place, 4))
        content.animation(turn == .flat ? DS.Motion.swap.delay(late)
                            : turn == .away ? DS.Motion.turnAway.delay(late) : nil) {
            $0.rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0), perspective: 0.4)
        }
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
        // An open card pushes the keys it has just coloured down to the +,
        // which stood on Swap: Home slides up as far as clears them.
        .onChange(of: HoldingsFold.shared.openToken ?? HoldingsFold.shared.openPlace) { _, open in
            Task { @MainActor in
                // Once the card has its height.
                try? await Task.sleep(for: .milliseconds(420))
                guard (HoldingsFold.shared.openToken ?? HoldingsFold.shared.openPlace) == open else { return }
                guard open != nil else { HomeTurnPlace.unslide(Self.place); return }
                let plus = chrome.homePlusFrame
                guard plus.height > 0 else { return }
                HomeTurnPlace.clear(Self.place, above: plus.minY - DS.Space.s3, most: HoldingsFold.shared.more ? Self.slideInList : Self.slide)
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
                        MoveGrow.shared.open(verb, chrome, start: start)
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
        // Clear of the + once Home has slid up to it.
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
    let act: () -> Void

    var body: some View {
        Button(action: act) {
            Text("Make private")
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

    func body(content: Content) -> some View {
        if on {
            content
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
