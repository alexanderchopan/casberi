import SwiftUI

/// **MOVE IS ONE STACK OF CARDS (owner, 2026-12-15: "its definitely the way
/// to go").** Every place you can be paid stands behind your balance, as the
/// cards in a wallet do, under "Receive"; the card in front is "Move": what
/// you can move, and Buy, Earn, Send and Swap. Receive was a hold on the
/// button nobody could see; now it is on the screen, a tap from Copy. The
/// button is the way out. A verb picked raises Move's sheet on that verb;
/// its back returns here.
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

    /// The verbs offered, A–Z in the reader's language (§1547's order).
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
        DSHaptic.selection()
        chrome.moveAsk = verb.rawValue
        // A verb's page is whole (prd §1869): the sheet rises to its full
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

/// **THE SCREEN READS ITS OWN FLAG (prd §2007; user, 2026-11-27: "when i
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
            MoveMenuDeck()
                // Faded as one picture, or each card shows through the next.
                .compositingGroup()
                .opacity(up ? 1 : 0)
                .offset(y: up || reduceMotion ? 0 : 56)
                // Out of the $ at the right foot, as the + menu's faces leave
                // the + (2026-12-22): it grows from that corner as it rises.
                .scaleEffect(up || reduceMotion ? 1 : 0.9, anchor: .bottomTrailing)
            // A verb's bubble growing into its page, or its page shrinking back.
            MoveGrowLayer()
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
        // Back from a page: the cards are already up under the shrinking black.
        if MoveGrow.shared.phase == .shrinking {
            ground = true
            up = true
            return
        }
        withAnimation(DS.Motion.glide.speed(1.8)) { ground = true }
        withAnimation(reduceMotion ? DS.Motion.glide : DS.Motion.bubble.delay(0.07)) { up = true }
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

/// The stack: Receive's cards (`ReceivePlaces`) scrolling behind the card in
/// front, which never moves. A stack shorter than the screen sits on it and
/// opens upward; a taller one scrolls behind it.
struct MoveMenuDeck: View {
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var front: String?
    @State private var reach: [YourAccountOp.Network]?

    private var networks: [YourAccountOp.Network] {
        if let reach, !YourAccountReach.isAll(reach) { return reach }
        return YourAccountOp.networks.filter { !$0.isTest }
    }

    var body: some View {
        if let account = YourAccountDemo.shownAddress {
            GeometryReader { screen in
            // **MOVE STANDS APART (owner, 2026-12-17, "Labels: Move apart"):**
            // tucked behind it, Safe read as Move's own; a gap says the
            // card in front is the verbs, not one more place.
            // A stack too tall for the page runs on behind Move as it scrolls,
            // never cut off at the gap.
                GeometryReader { page in
                    ReceiveDeckScroll(front: front, seat: page.size.height, ground: { MoveMenu.close(chrome) }) {
                        VStack(alignment: .leading, spacing: DS.Space.s2) {
                            // At the largest type its height is what "Make private"
                            // needs to stand whole, and every card says Copy.
                            if typeSize < .xxxLarge {
                                Text("Receive")
                                    .dsText(.heading24)
                                    .foregroundStyle(DS.textPrimary)
                                    .accessibilityAddTraits(.isHeader)
                                    // One edge with Private's, Public's and Move's words.
                                    .padding(.horizontal, DS.Space.s4 + ReceivePocketShape.lip)
                            }
                            ReceivePlaces(account: account, networks: networks, front: $front, behindMove: true, payGas: payGas,
                                          makePrivate: makePrivate, putPrivate: putPrivate)
                        }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.hidden)
                }
                .safeAreaInset(edge: .bottom, spacing: DS.Space.s3) {
                    // A short phone, or larger type, whose pockets stand taller:
                    // lower verbs, so Safe is not lost behind them, nor Public's
                    // "Make private" cut through its middle (#691, 2026-12-22).
                    MoveMenuCard(verbHeight: typeSize >= .xLarge ? 56 : screen.size.height < 640 ? 60 : 84)
                }
            }
            .padding(.horizontal, DS.Space.s4)
            // Clear of the button, whose size and seat are the dock's.
            .padding(.bottom, DSDock.agentBottomInset(fold: chrome.fold) + DSDock.agentSize(fold: chrome.fold) + DS.Space.s3)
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

    /// **PAY THE GAS (prd §1779).** Send, filled: a little ETH from your
    /// account to the one-time address that is waiting, yours to confirm.
    private func payGas(_ address: String, _ eth: String) {
        chrome.moveDraft = MoveSentence.gasDraft(to: address, eth: eth)
        MoveMenu.pick(.send, chrome)
    }
}

/// **THE VERBS IN FRONT (owner, 2026-12-15; on the page's black since
/// 2026-12-17: grey, it read as a third pocket).** The pockets hold your
/// money and the verbs act on it. No total: it added Private's and Public's
/// above it. Linked
/// banks and exchanges are left out: Casberi reads them and moves nothing
/// there.
///
/// **THE BALANCE IS A FACT, NEVER THE AMOUNT (owner, 2026-12-15: "it makes
/// it seem like you are going to do whatever verb for that amount … it's
/// almost like it's a keypad entry").** Large and white between "Move" and
/// the verbs it read as a sum already typed. It is small, grey and at the
/// end of the line, as Private's and Public's are, and the verbs are the
/// largest thing on the card.
///
/// **A WRITTEN EXCEPTION to "two pills, no more" and "no plates" (prd §746,
/// §782; owner: "i think we can make an exception … look what we did with
/// the receive cards").** The verbs and Copy are bubbles, here alone.
struct MoveMenuCard: View {
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Tall as a card in a hand, so the verbs lead the screen.
    var verbHeight: CGFloat = 84

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ReceiveTitleLine(title: String(localized: "Move"))
                // One edge with the pockets' words; the verbs span as their cards.
                .padding(.horizontal, DS.Space.s4)
            ViewThatFits(in: .horizontal) {
                verbs(Array(MoveMenu.offered.prefix(4)))
                // The largest type: two rows of two.
                VStack(spacing: DS.Space.s2) {
                    verbs(Array(MoveMenu.offered.prefix(2)))
                    verbs(Array(MoveMenu.offered.dropFirst(2)))
                }
            }
            .padding(.top, DS.Space.s3)
        }
        // The verbs span as the place cards do, inside the pockets' lip.
        .padding(.horizontal, ReceivePocketShape.lip)
        .padding(.top, DS.Space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        // The page's own ground: a card scrolled behind it is hidden, never
        // a slab against it. In the page's theme: held dark, its words and
        // bubbles were white on the light page (2026-12-17).
        .background(DS.page)
        .contentShape(Rectangle())
        // A pull down on it puts the screen away, as it would a sheet.
        .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { drag in
            if drag.translation.height > 60 { MoveMenu.close(chrome) }
        })
    }

    private func verbs(_ row: [MoveMenu.Verb]) -> some View {
        HStack(spacing: DS.Space.s2) {
            ForEach(row, id: \.self) { verb in
                Button { MoveGrow.shared.open(verb, chrome, reduceMotion: reduceMotion) } label: {
                    Text(verbatim: verb.label)
                        .dsText(.heading24)
                        .foregroundStyle(DS.textPrimary)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, DS.Space.s1)
                        .frame(maxWidth: .infinity, minHeight: verbHeight)
                        .background(DS.textPrimary.opacity(0.12), in: DSBubble.reply())
                        .contentShape(DSBubble.reply())
                }
                .buttonStyle(PressSpring())
                // Left standing under the growth: its own corner where it starts and ends.
                .moveGrowBubble(verb)
            }
        }
    }

}
