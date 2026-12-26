import SwiftUI

/// **MOVE OPENS AS HOME (owner, 2026-12-23, `design/home-wallet-brief/
/// move-literal.png`; it was a stack of cards behind a black "Move" card
/// since 2026-12-15).** Home and Move drew the same four places two ways and
/// "made the app feel like two apps". Move is Home's Private card where it
/// stood, each amount now Copy, and under it Public's sum, Safe, "Make
/// private" and Buy, Earn, Send and Swap, in Home's thread. The button is
/// the way out. A verb picked raises Move's sheet on that verb; its back
/// returns here.
enum MoveMenu {
    enum Verb: String, CaseIterable {
        case buy, earn, receive, send, swap

        var label: String {
            switch self {
            case .buy: String(localized: "Buy")
            case .earn: String(localized: "Earn")
            case .receive: String(localized: "Receive")
            case .send: String(localized: "Send")
            case .swap: String(localized: "Swap")
            }
        }
    }

    /// The verbs offered, A–Z in the reader's language.
    static var offered: [Verb] {
        // Receive is the cards behind this one, never a verb here.
        Verb.allCases.filter { $0 != .receive && ($0 != .earn || AaveLend.on) }
            .sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }

    /// The menu stands over the page only on the phone, and only once an
    /// account of yours exists: before that the button raises the walk that
    /// makes one, as it did.
    @MainActor static var rises: Bool { PhoneHome.isOn && YourAccountDemo.shownAddress != nil }

    @MainActor static func pick(_ verb: Verb, _ chrome: ShellChrome) {
        // The cards stand until the page covers them: a second verb waits.
        guard !chrome.moveTray else { return }
        DSHaptic.key()
        chrome.moveAsk = verb.rawValue
        // A verb's page is whole: the sheet rises to its full
        // height at once, never short and then tall once the page mounts.
        chrome.moveTall = true
        chrome.moveTray = true
        // **THE PAGE RISES OVER THE CARDS (2026-12-15).** Put away first, they
        // cut to Home for half a second and the page rose over that.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(650))
            chrome.moveMenu = false
        }
    }

    @MainActor static func close(_ chrome: ShellChrome) {
        withAnimation(DS.Motion.standard) { chrome.moveMenu = false }
    }
}

/// **THE SCREEN READS ITS OWN FLAG (user, 2026-11-27: "when i
/// press move sometimes there is a delay before the verbs show or a
/// jitter").** Read in `RootShell`'s body, every press of Move re-evaluated
/// the root of the app, the feed under it included. A press invalidates this
/// layer and the button, nothing else.
struct MoveMenuLayer: View {
    @Environment(ShellChrome.self) private var chrome
    @State private var mounted = false
    var body: some View {
        ZStack {
            if mounted { MoveMenuScreen(gone: { mounted = false }) }
        }
        .onChange(of: chrome.moveMenu, initial: true) { _, now in if now { mounted = true } }
    }
}

/// **THE CARDS COME UP AND GO DOWN (2026-12-15).** Left to a transition the
/// screen cut to Home in one frame on ✕, and on a second open its cards
/// faded through Home's figures, both legible. The page's colour goes first,
/// then the stack rises the last of the way; leaving, it sinks and Home
/// comes back. It unmounts itself once down. Under Reduce Motion it fades.
private struct MoveMenuScreen: View {
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let gone: () -> Void
    @State private var ground = false
    @State private var up = false

    var body: some View {
        ZStack {
            MoveMenuDim().opacity(ground ? 1 : 0)
                // **IN ONE FRAME (owner, 2026-12-23: the card "is already
                // there").** A fade drew Home's card dimmed under Move's
                // half-drawn one; swapped at once, the card never changes
                // and the thread under it is what arrives.
                .transaction(value: ground) { $0.animation = nil }
            MoveMenuDeck()
                // **THE LOWER HALF ARRIVES AS HOME'S THREAD DOES (owner,
                // 2026-12-23: "popping in").** One clock, Home's pace,
                // started as the screen comes up.
                .modifier(DSBubbleClock(shown: up, step: DSBubble.homeStep))
                // Faded as one picture, or each card shows through the next.
                .compositingGroup()
                // **NOTHING TRAVELS (owner, 2026-12-23).** Move's card stands
                // where Home's does, so the screen comes in place; a rise
                // from the $ moved the one thing meant to hold still.
                .opacity(up ? 1 : 0)
                .transaction(value: up) { $0.animation = nil }
            // A verb's bubble growing into its page, or its page shrinking back.
            MoveGrowLayer()
            MoveStageHeld().ignoresSafeArea()
        }
        .allowsHitTesting(chrome.moveMenu)
        .accessibilityHidden(!chrome.moveMenu)
        .onAppear { rise() }
        .onChange(of: chrome.moveMenu) { _, now in
            if now { rise(); return }
            withAnimation(DS.Motion.glide.speed(1.6)) { up = false }
            withAnimation(DS.Motion.glide.delay(0.12)) { ground = false } completion: {
                if !chrome.moveMenu { MoveGrow.shared.end(); gone() }
            }
        }
    }

    private func rise() {
        // **THE CARD TURNS TO PRIVATE (owner, 2026-12-23: "Yes, turn to
        // Private").** Opened from Public or All, Home's card turns as a
        // tap on Private turns it, and Move comes in over that.
        let fold = HoldingsFold.shared
        if MoveGrow.shared.phase != .shrinking, fold.lens != .privately, !FeedScreen.privatePlaces.isEmpty {
            HomeLensRide.leave(from: fold.lens, to: .privately)
            withAnimation(reduceMotion ? nil : DS.Motion.slip) { fold.pick(.privately) }
            // After the turn, so the thread's arrival is seen from its start.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(300))
                guard chrome.moveMenu else { return }
                withAnimation(DS.Motion.glide.speed(1.8)) { ground = true }
                withAnimation(DS.Motion.glide) { up = true }
            }
            return
        }
        // Back from a page: the cards are already up under the shrinking black.
        if MoveGrow.shared.phase == .shrinking {
            ground = true
            up = true
            return
        }
        withAnimation(DS.Motion.glide.speed(1.8)) { ground = true }
        withAnimation(reduceMotion ? DS.Motion.glide : DS.Motion.standard.delay(0.07)) { up = true }
    }
}

/// The menu's ground: a tap on it puts the menu away, and so does a pull
/// down, as it would a sheet (the nightly's sheet sweep pulled and the menu
/// stood; nothing scrolls under it, so the drag is free).
///
/// **THE GROUND IS THE PAGE'S OWN COLOUR (owner, 2026-12-15, over the two
/// side by side: "ok re black move screen"; retiring the blurred Home of
/// 2026-12-09).** Home came through the blur as soft grey blobs, the one
/// uneven thing on a flat black app. The cards and the button under them say
/// where you are.
struct MoveMenuDim: View {
    @Environment(ShellChrome.self) private var chrome

    var body: some View {
        DS.page
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { MoveMenu.close(chrome) }
            .gesture(DragGesture(minimumDistance: 24).onEnded { drag in
                if drag.translation.height > 60 { MoveMenu.close(chrome) }
            })
            .accessibilityLabel(Text("Close"))
            .accessibilityAddTraits(.isButton)
    }
}

/// Home's figures as Home last drew them, for the cards' figures. Home
/// hands them over where it hands them to the Wallet tile, so the menu and
/// Home never state two balances. It starts on what Home last published for
/// the Wallet tile, so a Move pressed before Home has read still opens on the
/// balance; it is never cleared by a Home with no figure (reading, or on one
/// account), only replaced. Hidden balances carry no total: the menu then
/// opens on the verbs alone.
@MainActor @Observable final class MoveMenuFigures {
    static let shared = MoveMenuFigures()
    var home: WidgetWalletHome? = WidgetWallet.published()
}

/// Move's page: Home's card and thread with Move's content
/// (`ReceivePlaces.homeFace`). A card opened taller than the screen scrolls.
struct MoveMenuDeck: View {
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var front: String?
    @State private var reach: [YourAccountOp.Network]?
    /// The page at rest is taller than the screen (an iPhone SE), so the
    /// verbs lead the thread. Kept, so the next opening is right at once.
    @State private var short = Self.wasShort
    private static var wasShort = false

    private var networks: [YourAccountOp.Network] {
        if let reach, !YourAccountReach.isAll(reach) { return reach }
        return YourAccountOp.networks.filter { !$0.isTest }
    }

    /// Home's money card under the safe area, at rest: nothing stands over
    /// it but an old install's "Exit demo", so it is one number at every text
    /// size (measured on Home's list).
    private static let homeSeat: CGFloat = 11

    var body: some View {
        if let account = YourAccountDemo.shownAddress {
            // **WHERE HOME'S CARD STANDS (owner, 2026-12-23).** Move's
            // content takes Home's place and nothing travels. It is Home's
            // resting place, not where Home last drew its card: while Home
            // loads its list is still taking its height, and a Move opened
            // then stood up to 147 points too low and stayed there.
            GeometryReader { page in
                ReceiveDeckScroll(front: front, seat: page.size.height, ground: { MoveMenu.close(chrome) }, top: true) {
                    ReceivePlaces(account: account, networks: networks, front: $front, behindMove: true, payGas: payGas,
                                  makePrivate: makePrivate, putPrivate: putPrivate, home: true,
                                  verbs: AnyView(MoveMenuCard(verbHeight: typeSize >= .xLarge ? 56 : 82)), verbsFirst: short)
                        .padding(.horizontal, HomeSlipPaper.margin)
                        .padding(.top, Self.homeSeat + DSDemoMark.screenClearance)
                        // Clear of the button, whose size and seat are the dock's.
                        .padding(.bottom, DSDock.agentBottomInset(fold: chrome.fold) + DSDock.agentSize(fold: chrome.fold) + DS.Space.s3)
                        // Either order is the same height, so this settles;
                        // an open card's own height never turns it.
                        .onGeometryChange(for: Bool.self) { $0.size.height - DS.Space.s3 > page.size.height } action: { now in
                            guard (front ?? "").isEmpty, short != now else { return }
                            short = now
                            Self.wasShort = now
                        }
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
            .task { reach = await YourAccountReach.usable(account) }
        }
    }

    /// **MAKE SOMETHING PRIVATE (owner, 2026-12-17):** on Public's pocket,
    /// the money it acts on, never a fifth verb. It opens the comparison
    /// (`MakePrivateChat`).
    private func makePrivate() {
        chrome.moveDraft = MoveSentence.makePrivateDraft()
        MoveMenu.pick(.send, chrome)
    }

    /// One token, tapped on Public or carried to Private (2026-12-23).
    private func putPrivate(_ token: PocketEnvelope.Token) {
        chrome.moveDraft = MoveSentence.pocketDraft(token)
        MoveMenu.pick(.send, chrome)
    }

    /// **PAY THE GAS.** Send, filled: a little ETH from your
    /// account to the one-time address that is waiting, yours to confirm.
    private func payGas(_ address: String, _ eth: String) {
        chrome.moveDraft = MoveSentence.gasDraft(to: address, eth: eth)
        MoveMenu.pick(.send, chrome)
    }
}

/// **THE VERBS (owner, 2026-12-15; the thread's last line since
/// 2026-12-23).** One row of full-size tiles, no "Move" over them and no
/// total: the card above says what you have. Linked banks and exchanges are
/// left out: Casberi reads them and moves nothing there.
///
/// **A WRITTEN EXCEPTION to "two pills, no more" and "no plates" (owner: "i think we can make an exception … look what we did with
/// the receive cards").** The verbs and Copy are bubbles, here alone.
struct MoveMenuCard: View {
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Tall as a card in a hand, so the verbs lead the screen.
    var verbHeight: CGFloat = 82

    var body: some View {
        // The thread's last line (owner, 2026-12-23): one row of tiles, no
        // "Move" over them. The screen is Move.
        ViewThatFits(in: .horizontal) {
            verbs(Array(MoveMenu.offered.prefix(4)))
            // The largest type: two rows of two.
            VStack(spacing: DS.Space.s2) {
                verbs(Array(MoveMenu.offered.prefix(2)))
                verbs(Array(MoveMenu.offered.dropFirst(2)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        // A pull down on it puts the screen away, as it would a sheet.
        .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { drag in
            if drag.translation.height > 60 { MoveMenu.close(chrome) }
        })
    }

    private func verbs(_ row: [MoveMenu.Verb]) -> some View {
        HStack(spacing: DS.Space.s2) {
            ForEach(row, id: \.self) { verb in
                MoveKey(word: verb.label, height: verbHeight) { MoveGrow.shared.open(verb, chrome, reduceMotion: reduceMotion) }
                // Left standing under the growth: its own corner where it starts and ends.
                .moveGrowBubble(verb)
            }
        }
    }

}

/// One of Move's keys: its four verbs, and Earn's Deposit and Withdraw.
struct MoveKey: View {
    let word: String
    var height: CGFloat = 82
    let act: () -> Void

    var body: some View {
        Button(action: act) {
            Text(verbatim: word)
                .dsText(.heading24)
                .foregroundStyle(DS.textPrimary)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, DS.Space.s1)
                .frame(maxWidth: .infinity, minHeight: height)
                // Whole tiles: a reply's square corner read as a tile cut off.
                .background(DS.textPrimary.opacity(0.12), in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
        }
        .buttonStyle(PressKey())
    }
}
