import SwiftUI

/// **MOVE'S MENU RISES FROM ITS BUTTON (prd §1852, user: "it's a lot of
/// verbs"; "have them on the right and above the fab").** On the phone the
/// Move button no longer raises a sheet to ask what you want: Home dims and
/// five verbs stand in a stack over the button, at the thumb, the button
/// itself the way out. A verb picked raises Move's sheet on that verb; its
/// back returns here.
///
/// **FOUR VERBS, AND RECEIVE IS THE HOLD (2026-12-08, amending prd §1852's
/// five).** Buy holds gift cards (Spend was the same act, buying), Swap holds
/// Sweep, and Lend reads Earn; each of the two picks its kind on its own
/// page. Receive has nothing to fill in, so a hold on the button raises its
/// page and the menu is the four verbs that ask you something.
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

    /// **THE HOLD IS SAID ONCE (user, 2026-12-12: "a slip could come up and
    /// say that too").** A hold has no mark on the button, so the first time
    /// the menu rises a slip says it, unless Receive has already been held.
    private static let holdSaidKey = "move.holdHintSeen"

    @MainActor static func sayHold(_ chrome: ShellChrome) {
        guard !UserDefaults.standard.bool(forKey: holdSaidKey) else { return }
        learnedHold()
        chrome.flash(String(localized: "Hold Move to receive"), seconds: 4)
    }

    static func learnedHold() {
        UserDefaults.standard.set(true, forKey: holdSaidKey)
    }

    /// The verbs offered, A–Z in the reader's language (§1547's order).
    static var offered: [Verb] {
        // Receive is the button's hold (2026-12-08), never a row here.
        Verb.allCases.filter { $0 != .receive && ($0 != .earn || AaveLend.on) }
            .sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }

    /// The menu stands over the page only on the phone, and only once an
    /// account of yours exists: before that the button raises the walk that
    /// makes one, as it did.
    @MainActor static var rises: Bool { PhoneHome.isOn && YourAccountDemo.shownAddress != nil }

    @MainActor static func pick(_ verb: Verb, _ chrome: ShellChrome) {
        DSHaptic.selection()
        chrome.moveAsk = verb.rawValue
        // A verb's page is whole (prd §1869): the sheet rises to its full
        // height at once, never short and then tall once the page mounts.
        chrome.moveTall = true
        withAnimation(DS.Motion.standard) { chrome.moveMenu = false }
        chrome.moveTray = true
    }

    /// One target width for every verb: the widest word's, with air.
    static let rowWidth: CGFloat = 200
    /// One row's height, the verbs' and the ground's under them.
    static let rowHeight: CGFloat = 56
    @MainActor static func close(_ chrome: ShellChrome) {
        withAnimation(DS.Motion.standard) { chrome.moveMenu = false }
    }
}

/// **THE MENU'S OWN VIEWS READ ITS FLAG (prd §2007; user, 2026-11-27: "when
/// i press move sometimes there is a delay before the verbs show or a
/// jitter").** `RootShell` read `chrome.moveMenu` in its own body, so every
/// press of Move re-evaluated the root of the app, the feed under it
/// included, in the frame the verbs were meant to rise in. These two read
/// it instead: a press now invalidates the dim and the verbs, nothing else.
struct MoveMenuDimLayer: View {
    @Environment(ShellChrome.self) private var chrome
    var body: some View {
        if chrome.moveMenu {
            // The dim fills the screen; the thread's first message stands
            // top left inside the safe area, where the eye starts.
            ZStack(alignment: .topLeading) {
                MoveMenuDim()
                MoveMenuBalance()
                    .padding(.leading, DSRoomChassis.rowInset - DS.Space.s2)
                    .padding(.top, DS.Space.s6)
                    .allowsHitTesting(false)
            }
        }
    }
}

struct MoveMenuVerbsLayer: View {
    @Environment(ShellChrome.self) private var chrome
    var body: some View { if chrome.moveMenu { MoveMenuVerbs() } }
}

/// The menu's ground: a tap on it puts the menu away, and so does a pull
/// down, as it would a sheet (the nightly's sheet sweep pulled and the menu
/// stood; nothing scrolls under it, so the drag is free).
///
/// **THE GROUND IS WHOLE (user, 2026-12-08: "why not make this all black
/// since you said it competes w/ the eye"; retiring prd §2071's fade and the
/// 0.78 trace of the page).** A ghost of Home's figures stood over the verbs
/// and was the one thing on screen competing with them. The page's own
/// colour now covers everything: the verbs are all there is to read, and
/// the button under them is the way back.
///
/// **HOME STAYS BEHIND, OUT OF FOCUS (user, 2026-12-09, over four drawings:
/// "do A"; amending the whole ground above).** On solid black four words
/// floated low on an empty screen and nothing said where you were. The page
/// is back under them, blurred until no figure reads and darkened most of
/// the way: a place behind the menu, never a second thing to read, which is
/// what the unblurred trace was.
struct MoveMenuDim: View {
    @Environment(ShellChrome.self) private var chrome

    /// How much of the page's own colour covers the blurred Home.
    static let cover = 0.4

    var body: some View {
        DSBlurScrim()
            // **NO COLOUR THROUGH THE BLUR (design pass D14, owner,
            // 2026-12-10):** Home's green balance and the Life tile's red
            // carried through as soft blobs, close to the no-auras rule. A
            // grey in `.saturation` keeps the blurred page's light and
            // takes its hue, so the place behind reads, its colours not.
            .overlay(Rectangle().fill(Color.gray).blendMode(.saturation))
            .overlay(DS.page.opacity(Self.cover))
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { MoveMenu.close(chrome) }
            .gesture(DragGesture(minimumDistance: 24).onEnded { drag in
                if drag.translation.height > 60 { MoveMenu.close(chrome) }
            })
            .accessibilityLabel(Text("Close"))
            .accessibilityAddTraits(.isButton)
            .transition(.opacity)
    }
}

/// Home's figures as Home last drew them, for the menu's first bubble. Home
/// hands them over where it hands them to the Wallet tile, so the menu and
/// Home never state two balances. It starts on what Home last published for
/// the Wallet tile, so a Move pressed before Home has read still opens on the
/// balance; it is never cleared by a Home with no figure (reading, or on one
/// account), only replaced. Hidden balances carry no total: the menu then
/// opens on the replies alone.
@MainActor @Observable final class MoveMenuFigures {
    static let shared = MoveMenuFigures()
    var home: WidgetWalletHome? = WidgetWallet.published()
}

/// **THE MENU IS A THREAD (owner, 2026-12-10, over nine drawings: "E8A is
/// good", "buy and earn need to be slightly askew", "ship it. i love it").**
/// Four same-size words stood in a corner of a blurred screen and the eye
/// read the empty screen, not the verbs. A thread has the grammar the screen
/// needed: what you are told stands top left, where the eye starts, and what
/// you can say stands bottom right, at the thumb. So your balance is the
/// message, and the verbs are your replies: Buy and Earn small and askew,
/// offhand, then a breath, then Send and Swap square in your colour (gray
/// by default, so size alone marks them), the two you use most, nearest the
/// button.
///
/// **A WRITTEN EXCEPTION to "two pills, no more" and "no plates" (prd §746,
/// §782; owner: "i think we can make an exception … look what we did with
/// the receive cards").** A reply is a bubble, on the floating layer only,
/// and only here.
struct MoveMenuVerbs: View {
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false

    var body: some View {
        let verbs = MoveMenu.offered
        VStack(alignment: .trailing, spacing: 0) {
            ForEach(Array(verbs.enumerated()), id: \.element) { i, verb in
                let tier = MoveMenuTier(verb)
                Button { MoveMenu.pick(verb, chrome) } label: {
                    Text(verbatim: verb.label)
                        .dsText(tier.rung)
                        .foregroundStyle(tier.ink)
                        .lineLimit(1)
                        .padding(.horizontal, tier.pad)
                        .frame(minHeight: tier.height)
                        .background(tier.fill, in: DSBubble.reply(tier.radius))
                        .contentShape(DSBubble.reply(tier.radius))
                }
                .buttonStyle(PressSpring())
                // A reply lands leaning further than it rests, and settles.
                .rotationEffect(.degrees(landed || reduceMotion ? tier.tilt : tier.tilt * 3), anchor: .bottomTrailing)
                .offset(y: landed || reduceMotion ? 0 : 22)
                .opacity(landed ? 1 : 0)
                .animation(reduceMotion ? DS.Motion.standard : DS.Motion.folder.delay(0.08 + Double(i) * 0.06), value: landed)
                .padding(.trailing, tier.inset)
                .padding(.bottom, i + 1 < verbs.count ? tier.gap(to: MoveMenuTier(verbs[i + 1])) : 0)
            }
        }
        // The replies end on the Move button's trailing edge (design pass
        // D15): the band's stack aligns both to one trailing line.
        .padding(.bottom, DS.Space.s2)
        .onAppear { landed = true }
        .transition(.opacity)
    }
}

/// How a reply is drawn: the two you use most are large, in your colour, Earn is
/// between, Buy the smallest. The order stays A–Z (§1547); the size says
/// what matters.
struct MoveMenuTier {
    let rung: DSTextStyle
    let height: CGFloat
    let pad: CGFloat
    let radius: CGFloat
    let fill: Color
    let ink: Color
    /// Degrees a reply rests at: the offhand ones lean, the main ones stand.
    let tilt: Double
    /// How far in from the trailing edge it stands.
    let inset: CGFloat
    let main: Bool

    init(_ verb: MoveMenu.Verb) {
        switch verb {
        case .buy:
            (rung, height, pad, radius) = (.heading24, 54, 20, 24)
            (fill, ink, tilt, inset, main) = (DSBubble.lifted, DS.textSecondary, -5, 52, false)
        case .earn:
            (rung, height, pad, radius) = (.heading34, 72, 26, 30)
            (fill, ink, tilt, inset, main) = (DSBubble.lifted, DS.textPrimary, 2.5, 14, false)
        case .send, .swap, .receive:
            (rung, height, pad, radius) = (.price52, 104, 36, 36)
            (fill, ink, tilt, inset, main) = (DS.pickFill, DS.onPickFill, 0, 0, true)
        }
    }

    /// A thread's spacing: the main pair close, the offhand pair looser
    /// (their lean eats the gap), and a breath between the two pairs.
    func gap(to next: MoveMenuTier) -> CGFloat {
        if main && next.main { return 18 }
        return main == next.main ? 28 : 38
    }
}

/// The thread's first message: your balance as Home states it, top left,
/// where the eye starts. Home's own figure, rung-for-rung smaller, in the
/// balance's ink, so it reads as Home's and not a second total. Linked
/// banks and exchanges are left out: Casberi reads them and moves nothing
/// there, so the words over the figure would be false.
struct MoveMenuBalance: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false

    var body: some View {
        if !BalancePrivacy.shared.hidden, let home = MoveMenuFigures.shared.home, let total = Self.movable(home) {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text("Ready to move")
                    .dsText(.fact15).foregroundStyle(DS.textSecondary)
                Text(verbatim: WalletValue.exactMoney(total))
                    .dsText(.price40).monospacedDigit().foregroundStyle(DS.balanceInk)
                    .lineLimit(1).minimumScaleFactor(0.6)
                if let sides = Self.sides(home) {
                    Text(verbatim: sides)
                        .dsText(.fact15).foregroundStyle(DS.textSecondary).lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .padding(.horizontal, DS.Space.s4)
            .padding(.vertical, DS.Space.s3)
            .background(DSBubble.lifted, in: DSBubble.told(24))
            .accessibilityElement(children: .combine)
            .scaleEffect(landed || reduceMotion ? 1 : 0.7, anchor: .bottomLeading)
            .opacity(landed ? 1 : 0)
            .animation(reduceMotion ? DS.Motion.standard : DS.Motion.folder, value: landed)
            .onAppear { landed = true }
            .transition(.opacity)
        }
    }

    /// Public and private together; nothing said where neither is known.
    static func movable(_ home: WidgetWalletHome) -> Double? {
        let sides = [home.publicUSD, home.privateUSD].compactMap { $0 }
        return sides.isEmpty ? nil : sides.reduce(0, +)
    }

    /// "$1,256 public · $4,028 private", each side only as Home heads it.
    static func sides(_ home: WidgetWalletHome) -> String? {
        var parts: [String] = []
        if let pub = home.publicUSD { parts.append(String(localized: "\(WalletValue.exactMoney(pub)) public")) }
        if let priv = home.privateUSD { parts.append(String(localized: "\(WalletValue.exactMoney(priv)) private")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
