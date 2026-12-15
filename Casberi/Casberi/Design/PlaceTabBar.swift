import SwiftUI

/// **THE PLACES ARE TABS (prd §1327, user: "i feel like the solution is in
/// the tab bar that we have been avoiding … we need those 'places'
/// accessible and to make sense, so they need to be on the tab bar").**
/// Feed · Wallet · Library, in that order: the places you manage (prd §1343,
/// §1347, user: "tabs should be places you actually manage things"); Day and
/// Notes are Feed sections, and Notes' folders live in Library. Library
/// wears your face, the octopus until you choose one, and carries the face's
/// broken-app ring.
///
/// Each tab is the place's own `filter.source`, so the tab you are on is
/// derived from the one switch the shell already has, and the swipe walks the
/// same places in the same order (`HomeScope.phoneWalk`).
///
/// **THREE PLACES AND THE ACT (prd §1715, amends §1422's five and §1640's
/// Search circle; user, 2026-11-07: "feed wallet and library are all
/// places. and 'move' the the fab"; "i do think we can get rid of the
/// search").** Feed · Wallet · Library stand in the capsule and are the swipe;
/// Move, an act and a tray (§1442), is the circle at the trailing edge where
/// Search stood. Search is deleted from the bar: it is Library's field
/// (`LibrarySearch`), and ⌘F focuses that field on the Mac. The order holds
/// §1640's reading — the Feed first as the place you land, Library last as
/// the App Library is — and Move beside the Wallet buys nothing, because a
/// tray raised over wherever you are is not a place anyone walks to.
///
/// **Move is in every build** (prd §1435): no feature is hidden or dormant
/// in a release (App Review 2.3.1).
enum PlaceTab: String, Identifiable, CaseIterable {
    // Home leads (prd §1807): the app is one wallet, and what you have is
    // the place you land. `feed` and `wallet` keep their names in code; the
    // words drawn are Activity and Home.
    case wallet, feed, library, move

    var id: String { rawValue }

    var label: String {
        switch self {
        case .feed:    String(localized: "Activity")
        case .wallet:  String(localized: "Home")
        case .library: String(localized: "Apps")
        case .move:    String(localized: "Move")
        }
    }

    /// The place's `filter.source`; nil for Move, which is no place (prd
    /// §1442: a tray over wherever you are), so the swipe never lands on it.
    @MainActor var source: String? {
        switch self {
        case .feed:    "All"
        case .wallet:  CategoryFold.walletRoom
        case .library: HomeScope.Place.settings.source
        case .move:    nil
        }
    }

    /// The glyph the place has always worn on its tile; Apps wears the grid
    /// (prd §1741, retiring your face on this tab).
    @MainActor var glyph: String {
        switch self {
        case .feed:    ScopeTileGlyph.activity
        case .wallet:  ScopeTileGlyph.wallets
        case .library: ScopeTileGlyph.apps
        case .move:    ScopeTileGlyph.move
        }
    }

    /// The tab a source stands in: Markets is a Wallet tile (prd §1232), and
    /// a room off the five is nobody's tab.
    /// A tab pressed (prd §1327): the place's own door, the one its tile and
    /// the face took before. The Feed's, pressed on the Feed, returns to the
    /// top (§1280's face); Library is Sources' place (§1321). ONE door for
    /// the phone's bar, the rail (prd §1402) and the ⌘-digits.
    @MainActor static func open(_ tab: PlaceTab, chrome: ShellChrome, route: HomeRoute) {
        // The Mac has no Home and no Move (`WalletHere`, prd §1893): a key
        // or link that still names one lands on Activity.
        let tab = WalletHere.isOn || shown.contains(tab) ? tab : .feed
        withAnimation(DS.Motion.standard) {
            switch tab {
            case .feed:
                chrome.goToFeed()
            case .wallet:
                // Home, not the category you left Activity from (§1812).
                chrome.activityReturn = nil
                chrome.openWallet()
            case .move:
                // Move is an act, not a place (prd §1442): its tab raises
                // the tray over wherever you are.
                chrome.moveTray = true
            case .library:
                chrome.settingsPick = .sources
                route.present(.casberi)
                // Library's tap is a pull (user, 2026-10-19): your apps are
                // asked, the tiles rain and your face turns. The shell runs
                // it, where the store and the context are.
                chrome.libraryPull &+= 1
            }
        }
    }

    /// The places this device draws, in the rail's order: every one, or on
    /// the Mac, which carries no wallet (prd §1893), Activity and Apps.
    static var shown: [PlaceTab] { WalletHere.isOn ? allCases : [.feed, .library] }

    @MainActor static func current(_ source: String) -> PlaceTab? {
        if HomeScope.isMarkets(source) { return .wallet }
        // Day is the Feed's section (prd §1343); the Notes page is Library's
        // (prd §1347).
        if source == RoomAccounts.dayRoom { return .feed }
        if Pinboard.isPinnedRoom(source) { return .library }
        return allCases.first { $0.source == source }
    }
}

/// The bar itself: three places in one glass capsule and Move a circle beside
/// it at the trailing edge (prd §1715, amending §1640's Search circle). Read
/// down, the places fold into Move's circle (`ShellChrome.minimized`, the
/// scroll fold the band already had; prd §1735); a scroll back up unfolds it.
struct PlaceTabBar: View {
    @Environment(ShellChrome.self) private var chrome
    let open: (PlaceTab) -> Void
    /// Each tab's presses, for the glyph's bounce (user, 2026-10-19: "they
    /// should" animate when touched). Library's face spins instead, on the
    /// shower its tap deals (`PlaceTab.open`).
    @State private var taps: [PlaceTab: Int] = [:]

    /// **THE LABELS WIN OVER THE PAGE (user, 2026-10-15: "it is hard to see
    /// the icons and words especially when selected").** The glass takes the
    /// page's own ground as its tint, so a busy row under the bar sinks back
    /// instead of reading through the words; the pick stands on the strong
    /// fill, a lighter pill, as iOS 26's bar draws its selected tab.
    static var lens: Color { DS.page }
    private var size: CGFloat { DSDock.agentSize(fold: chrome.fold) }
    /// **THE PHONE'S BAR IS FEED · WALLET (prd §1783, amends §1715; user:
    /// "move on right w/ feed and wallet in capsule on left").** Apps left
    /// the bar for the title row's trailing end (`FeedScreen.appsDoor`) and
    /// is still the page past the Wallet on the swipe, as the App Library
    /// is; with it gone nothing stands between the Wallet and Move. The rail
    /// keeps all three places (§1402).
    /// **HOME · ACTIVITY (prd §1807, amends §1783).** One wallet: what you
    /// have, then what happened. Apps left the swipe and the title row for a
    /// card on Home.
    static let places: [PlaceTab] = [.wallet, .feed]

    /// The places a swipe walks: none on the phone, whose Home is the one
    /// root (§1836, §1843).
    static var walk: [PlaceTab] { PhoneHome.isOn ? [.feed] : places }
    var body: some View {
        // Home is the one place and Activity is a card on it (prd §1809), so
        // the capsule that named two places is gone. Home and Activity
        // stand side by side (`places`) so Activity's swipe right lands on a
        // live Home; Home never swipes forward to it (prd §1836).
        HStack(spacing: DS.Space.s2) {
            // The page's title, once it has scrolled away (prd §2070).
            if let title = chrome.bandTitle, !chrome.moveMenu {
                BandTitleView(title: title, height: size)
                    .transition(.opacity)
            } else if let sections = chrome.homeSections, !chrome.moveMenu {
                HomeSectionPill(sections: sections, height: size) { chrome.feedJump = $0 }
                    .transition(.opacity)
            }
            Spacer(minLength: 0)
            // **MOVE ALONE (prd §1814, retiring §1812's Home seat; user: "now
            // that activity no longer has category pages, do we need to have
            // wallet be a button in the capsule at bottom?").** The seat was
            // one tap home from four levels down; the levels are Home,
            // Activity and an app now, every page swipes right to its parent
            // and every title leads back, so the act stands by itself on the
            // bar's glass, as §1809 first drew it.
            moveSeat
                .dsGlass(cornerRadius: size / 2, tint: Self.lens)
                // The capture flight lands on the one thing here.
                .background { FeedTabFrame() }
        }
    }

    /// Move's seat: it raises the Move tray over
    /// wherever you stand (prd §1442), through the one door every tab press
    /// takes.
    ///
    /// **A PINK GLYPH ON THE BAR'S GLASS (user, 2026-11-09, of the canvas
    /// "Move button: white or glass with pink": "lets make move glass w/
    /// pink"; amends prd §1735 item 2's solid ink disc).** Its glyph wears the
    /// verb's pink (`DS.moveInk`), always, with no word under it.
    /// A hold raised Receive, so the release that follows opens nothing.
    @State private var held = false

    private var moveSeat: some View {
        Button {
            // The hold already raised Receive; its release is not a tap.
            // The sheet often takes that release, so the mark only counts
            // while Receive is still up.
            if held { held = false; if chrome.moveTray { return } }
            taps[.move, default: 0] &+= 1
            DSHaptic.tap()
            // The phone's menu rises over the page, and this button puts it
            // away again (prd §1852).
            if chrome.moveMenu {
                MoveMenu.close(chrome)
            } else if MoveMenu.rises {
                withAnimation(DS.Motion.standard) { chrome.moveMenu = true }
                MoveMenu.sayHold(chrome)
            } else {
                open(.move)
            }
        } label: {
            Group {
                if chrome.moveMenu {
                    Image(systemName: "xmark")
                        .dsGlyph(.body, weight: .bold)
                        .foregroundStyle(DS.moveInk)
                } else {
                    MoveMark(size: size, taps: taps[.move] ?? 0)
                }
            }
            .frame(width: size, height: size)
            .dsTapTarget(Circle())
        }
        .buttonStyle(PressSpring())
        // **HOLD MOVE FOR RECEIVE (user, 2026-12-08: "aren't we making
        // receive be the long press?").** Receive is the one verb with
        // nothing to fill in, so it left the menu: a hold raises its page,
        // a tap still raises the four verbs. VoiceOver takes it as a named
        // action on the button.
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.35).onEnded { _ in
            guard MoveMenu.rises, !chrome.moveMenu else { return }
            held = true
            MoveMenu.learnedHold()
            MoveMenu.pick(.receive, chrome)
        })
        .accessibilityLabel(chrome.moveMenu ? Text("Close") : Text(verbatim: PlaceTab.move.label))
        .accessibilityHint(Text("Buy, earn, send or swap. Hold to receive."))
        .accessibilityAction(named: Text("Receive")) {
            if MoveMenu.rises { MoveMenu.pick(.receive, chrome) } else { open(.move) }
        }
    }
}

/// **MOVE IS THE DOLLAR UNTIL YOU PICK AN AVATAR, THEN IT IS YOUR FACE (prd
/// §1741, user: "people like to see their avatar and it is their money"; "if
/// user selects avatar it turns the dollar sign into their face. not face w/
/// dollar sign").** The octopus never stands on the bar: unchosen, it read as
/// a stranger's mark on Library and would on the money button too. A chosen
/// face fills the circle and keeps the pull's spin the tab's face had
/// (`DoorSpin`). The phone's bar and the Mac's rail both draw this.
struct MoveMark: View {
    @Environment(ShellChrome.self) private var chrome
    /// The circle's side on the bar; the rail's mark is its glyph height.
    let size: CGFloat
    let taps: Int
    /// The face's inset from the circle's edge, so the glass still rims it.
    var inset: CGFloat = DS.Space.s1

    var body: some View {
        if ProfileStore.shared.avatar != nil {
            YouFace(size: size - 2 * inset)
                .modifier(DoorSpin(trigger: chrome.refreshPulse, tension: chrome.pullTension))
        } else {
            Image(systemName: PlaceTab.move.glyph)
                .dsGlyph(.body, weight: .semibold)
                .foregroundStyle(DS.moveInk)
                .symbolEffect(.bounce, value: taps)
        }
    }
}

/// Where the capture flight lands (prd §930's seat, the Feed's door since):
/// the Feed's tab, as the face published it before.
struct FeedTabFrame: View {
    @Environment(ShellChrome.self) private var chrome

    var body: some View {
        GeometryReader { g in
            Color.clear
                .onAppear { chrome.feedTabFrame = g.frame(in: .global) }
                .onChange(of: g.frame(in: .global)) { _, f in chrome.feedTabFrame = f }
        }
    }
}

/// **THE PHONE'S HOME IS THE FEED'S PAGE (prd §1843).** The Wallet stands at
/// its head and what is new under it, in one scroll; the Wallet's own Home
/// page and the separate Activity place are the rail's (iPad, Mac).
///
/// Read off the machine, not `UIDevice`, so the shell's model (not on the
/// main actor) and the views ask one fact; fixed for the launch.
enum PhoneHome {
    /// **THE iPAD IS THE PHONE, CENTRED (2026-12-05).** Every iOS device
    /// draws the phone's Home; the iPad draws it in one column
    /// (`PadLayout.phoneColumn`). Only the Mac keeps the rail.
    static let isOn: Bool = {
        #if targetEnvironment(macCatalyst)
        return false
        #else
        return true
        #endif
    }()
}
