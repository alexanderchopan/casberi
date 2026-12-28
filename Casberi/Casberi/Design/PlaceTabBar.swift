import SwiftUI

/// **THE PLACES ARE TABS (user: "i feel like the solution is in
/// the tab bar that we have been avoiding … we need those 'places'
/// accessible and to make sense, so they need to be on the tab bar").**
/// Feed · Wallet · Library, in that order: the places you manage (user: "tabs should be places you actually manage things"); Day and
/// Notes are Feed sections, and Notes' folders live in Library. Library
/// wears your face, the octopus until you choose one, and carries the face's
/// broken-app ring.
///
/// Each tab is the place's own `filter.source`, so the tab you are on is
/// derived from the one switch the shell already has, and the swipe walks the
/// same places in the same order (`HomeScope.phoneWalk`).
///
/// **THREE PLACES AND THE ACT (amends the five tabs and the
/// Search circle; user, 2026-11-07: "feed wallet and library are all
/// places. and 'move' the the fab"; "i do think we can get rid of the
/// search").** Feed · Wallet · Library stand in the capsule and are the swipe;
/// Move, an act and a tray, is the circle at the trailing edge where
/// Search stood. Search is deleted from the bar: it is Library's field
/// (`LibrarySearch`), and ⌘F focuses that field on the Mac. The order holds
/// the old reading — the Feed first as the place you land, Library last as
/// the App Library is — and Move beside the Wallet buys nothing, because a
/// tray raised over wherever you are is not a place anyone walks to.
///
/// **Move is in every build**: no feature is hidden or dormant
/// in a release (App Review 2.3.1).
enum PlaceTab: String, Identifiable, CaseIterable {
    // Home leads: the app is one wallet, and what you have is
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

    /// The place's `filter.source`; nil for Move, which is no place
    /// (a tray over wherever you are), so the swipe never lands on it.
    @MainActor var source: String? {
        switch self {
        case .feed:    "All"
        case .wallet:  CategoryFold.walletRoom
        case .library: HomeScope.Place.settings.source
        case .move:    nil
        }
    }

    /// The glyph the place has always worn on its tile; Apps wears the grid
    /// (retiring your face on this tab).
    @MainActor var glyph: String {
        switch self {
        case .feed:    ScopeTileGlyph.activity
        case .wallet:  ScopeTileGlyph.wallets
        case .library: ScopeTileGlyph.apps
        case .move:    ScopeTileGlyph.move
        }
    }

    /// The tab a source stands in: Markets is a Wallet tile, and
    /// a room off the five is nobody's tab.
    /// A tab pressed: the place's own door, the one its tile and
    /// the face took before. The Feed's, pressed on the Feed, returns to the
    /// top (the face's job); Library is Sources' place. ONE door for
    /// the phone's bar, the rail and the ⌘-digits.
    @MainActor static func open(_ tab: PlaceTab, chrome: ShellChrome, route: HomeRoute) {
        // The Mac has no Home and no Move (`WalletHere`): a key
        // or link that still names one lands on Activity.
        let tab = WalletHere.isOn || shown.contains(tab) ? tab : .feed
        withAnimation(DS.Motion.standard) {
            switch tab {
            case .feed:
                chrome.goToFeed()
            case .wallet:
                // Home, not the category you left Activity from.
                chrome.activityReturn = nil
                chrome.openWallet()
            case .move:
                // Move is Home's keys.
                MoveMenu.home(chrome)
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
    /// the Mac, which carries no wallet, Activity and Apps.
    static var shown: [PlaceTab] { WalletHere.isOn ? allCases : [.feed, .library] }

    @MainActor static func current(_ source: String) -> PlaceTab? {
        if HomeScope.isMarkets(source) { return .wallet }
        // The Notes page is Library's.
        if Pinboard.isPinnedRoom(source) { return .library }
        return allCases.first { $0.source == source }
    }
}

/// The bar itself: three places in one glass capsule and Move a circle beside
/// it at the trailing edge (amending the old Search circle). Read
/// down, the places fold into Move's circle (`ShellChrome.minimized`, the
/// scroll fold the band already had); a scroll back up unfolds it.
struct PlaceTabBar: View {
    @Environment(ShellChrome.self) private var chrome

    /// **THE LABELS WIN OVER THE PAGE (user, 2026-10-15: "it is hard to see
    /// the icons and words especially when selected").** The glass takes the
    /// page's own ground as its tint, so a busy row under the bar sinks back
    /// instead of reading through the words; the pick stands on the strong
    /// fill, a lighter pill, as iOS 26's bar draws its selected tab.
    static var lens: Color { DS.page }
    private var size: CGFloat { DSDock.agentSize(fold: chrome.fold) }
    /// **THE PHONE'S BAR IS FEED · WALLET (amends the three-places bar; user:
    /// "move on right w/ feed and wallet in capsule on left").** Apps left
    /// the bar for the title row's trailing end (`FeedScreen.appsDoor`) and
    /// is still the page past the Wallet on the swipe, as the App Library
    /// is; with it gone nothing stands between the Wallet and Move. The rail
    /// keeps all three places.
    /// **HOME · ACTIVITY (amends the Feed · Wallet bar).** One wallet: what you
    /// have, then what happened. Apps left the swipe and the title row for a
    /// card on Home.
    static let places: [PlaceTab] = [.wallet, .feed]

    /// The places a swipe walks: none on the phone, whose Home is the one
    /// root.
    static var walk: [PlaceTab] { PhoneHome.isOn ? [.feed] : places }
    var body: some View {
        // Home is the one place and Activity is a card on it, so
        // the capsule that named two places is gone. Home and Activity
        // stand side by side (`places`) so Activity's swipe right lands on a
        // live Home; Home never swipes forward to it.
        HStack(spacing: DS.Space.s2) {
            // The page's title, once it has scrolled away.
            if let title = chrome.bandTitle {
                BandTitleView(title: title, height: size)
                    .transition(.opacity)
            }
            // **THE + ALONE.** Move's button stood at the trailing edge; its
            // verbs are keys on Home now (`HomeMoveKeys`), and every page
            // swipes right or steps back to them.
            HomePlusButton()
                // As far from its edge as the way back is from the other.
                .padding(.trailing, DSDock.clusterInset - DS.Space.s4)
            if chrome.bandTitle != nil { Spacer(minLength: 0) }
        }
        .frame(minHeight: size)
    }
}

/// A pushed page's foot: the way back, on the left.
struct PushedFoot<Back: View>: View {
    @ViewBuilder let back: Back

    var body: some View {
        HStack(spacing: 0) {
            back
            Spacer(minLength: 0)
        }
    }
}

/// Where the capture flight lands (the dock tray's seat, the Feed's door since):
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

/// **THE PHONE'S HOME IS THE FEED'S PAGE.** The Wallet stands at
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
