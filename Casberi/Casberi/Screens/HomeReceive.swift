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
            withAnimation(DS.Motion.standard) { drawn = now; front = nil }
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
            withTransaction(still) { drawn = now; front = nil; turn = .toward }
            // A frame, so the new cards are laid out edge-on before they turn.
            try? await Task.sleep(for: .milliseconds(20))
            guard run == mine else { return }
            turn = .flat
        }
    }

    /// Your money again, with nothing seen to turn.
    func rest() {
        guard on || drawn else { return }
        run += 1
        on = false
        drawn = false
        turn = .flat
        front = nil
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
                          chrome.moveDraft = MoveSentence.gasDraft(to: address, eth: eth)
                          MoveMenu.pick(.send, chrome)
                      },
                      home: HomeReceive.shared.envelope, lines: lines)
            .task { reach = await YourAccountReach.usable(account) }
    }
}

/// **BUY, EARN, RECEIVE, SEND, SWAP.** One row under the cards, on their own
/// edges, smaller than a page's keys so the thread under them clears the +.
struct HomeMoveKeys: View {
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let tall: CGFloat = 46
    private static let gap: CGFloat = 6

    var body: some View {
        let offered = MoveMenu.offered
        ViewThatFits(in: .horizontal) {
            row(offered)
            // The largest type: two rows.
            VStack(spacing: Self.gap) {
                row(Array(offered.prefix(3)))
                row(Array(offered.dropFirst(3)))
            }
        }
    }

    private func row(_ verbs: [MoveMenu.Verb]) -> some View {
        HStack(spacing: Self.gap) {
            ForEach(verbs, id: \.self) { verb in
                let receives = verb == .receive
                MoveKey(word: verb.label, height: Self.tall, size: .label15, weight: .semibold,
                        on: receives && HomeReceive.shared.on) {
                    guard receives else { MoveGrow.shared.open(verb, chrome, reduceMotion: reduceMotion); return }
                    MoveMenu.receive(chrome, reduceMotion: reduceMotion)
                }
                .accessibilityHint(receives ? Text("Shows your addresses") : Text(verbatim: ""))
                // Left standing under the growth: its own corner where it starts and ends.
                .moveGrowBubble(verb)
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
            Button {
                chrome.moveDraft = MoveSentence.makePrivateDraft()
                MoveMenu.pick(.send, chrome)
            } label: {
                Text("Make private")
                    .dsText(.body20).fontWeight(.semibold)
                    .foregroundStyle(DS.moveInk)
                    .frame(minHeight: DS.Hit.min)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
            Spacer(minLength: 0)
            if !envelope.tokens.isEmpty {
                PocketTokens(envelope: envelope) { token in
                    chrome.moveDraft = MoveSentence.pocketDraft(token)
                    MoveMenu.pick(.send, chrome)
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
