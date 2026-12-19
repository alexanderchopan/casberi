import Foundation

/// **NOTES AND MARKETS ARE PLACES IN HOME (prd §1127, user: "markets like
/// notes would have no swipe. they both become like all the other apps are
/// in a room. accessed by the toggle").**
///
/// Home's title row carries a glass pill that lists the tray's six pink
/// doors. Notes and Markets are Home's two scopes, the way an app is a merged
/// room's: they leave the swipe and the pill names the pick. A swipe from
/// either walks as Home does.
///
/// **THE CATEGORY IS YOU, AND EVERY DOOR IN IT IS A PLACE (prd §1129, user:
/// "when i switch to settings or apps it swipes the screen and has a back
/// button … the screen changes, but it doesn't move"; "home should say You,
/// and 'home' is what is selected").** Apps, Addresses and Settings stand in
/// the category as Notes and Markets do: the title says You, the pill names
/// the place, a pick cuts to it with no push and no back door.
enum HomeScope {
    /// The three places that are screens rather than feeds. Each has a source
    /// label of its own, so the shell's one switch (`filter.source`) holds it
    /// and a swipe from it walks as Home does. The labels carry a `you:`
    /// prefix no seat or catalogue category can spell ("Notes" taught that,
    /// prd §975).
    enum Place: String, CaseIterable {
        /// `move`: your account's page, the Move tab (prd §1422).
        case apps, settings, move

        var source: String { "you:" + rawValue }

        init?(source: String) {
            guard source.hasPrefix("you:") else { return nil }
            self.init(rawValue: String(source.dropFirst(4)))
        }
    }

    /// The category's title: the name you gave the app, else You (prd §1129,
    /// user: "the user does set their name tho"; "it can be 'you' if they
    /// don't set a name"). Apple's own top-of-Settings card names you the
    /// same way. The name never leaves the device (`ProfileStore`).
    ///
    /// The demo is one person's life (prd §1026), and that person is Alex
    /// (user, 2026-10-06: "for the demo don't have my name … that's too long
    /// just have Alex"): the device's own name never titles somebody else's
    /// things, and a short one keeps "Alex · Sources" on one line.
    static var title: String {
        if DemoMode.isActive { return demoName }
        return ProfileStore.shared.name ?? String(localized: "You")
    }

    /// The demo person's name.
    static let demoName = "Alex"

    /// The Markets category, which is a You door and not a room in the walk.
    static let markets = "Markets"

    /// Whether `source` stands in You: the All feed (Home), Notes, a Markets
    /// room, or one of the three places.
    static func contains(_ source: String) -> Bool {
        source == "All" || source == Pinboard.room || isMarkets(source)
            || Place(source: source) != nil
    }

    /// Whether `source` is Markets' room.
    static func isMarkets(_ source: String) -> Bool {
        CategoryFold.isMember(source, of: markets)
    }

    /// Whether a strip label is one Home holds, so the walk leaves it out.
    static func leavesWalk(_ label: String) -> Bool {
        label == Pinboard.room || label == markets
    }

    /// **THE PHONE'S TWO PLACES (prd §1208 item 1, retires §1207's walk).**
    /// The Feed and the Wallet, one swipe apart; every category is a section
    /// of the Feed's scroll (`feedCategories`), never a page of the swipe.
    /// The Feed leads (prd §1208g, user: "lets put feed first since it's
    /// what user opens app to"), so its title reads "Feed  Wallet".
    ///
    /// **THE FIVE TABS SINCE prd §1327 item 6**: a swipe on a tab's own page
    /// walks the bar's order, Feed · Day · Wallet · Notes · Library.
    @MainActor static func phoneWalk(chips: [String]) -> [String] {
        // Home and Activity, one swipe apart (prd §1807): Apps is a card on
        // Home and no longer a page of the swipe; Move is no place.
        PlaceTabBar.walk.compactMap(\.source)
    }

    /// The categories the Feed stacks (prd §1208 item 2): every one with a
    /// room, in the dock's order, the Wallet (its own place) excepted.
    /// The Feed's Notes section (prd §1347): your notes and the apps you
    /// write in. Its rows are `Pinboard.inRoom`'s; the page behind it is
    /// `Pinboard.room`, reached from Library.
    static let notesSection = "Notes"

    @MainActor static func feedCategories(chips: [String]) -> [String] {
        #if DEBUG
        // `-homeFeedless YES`: Home as someone with only a wallet has it.
        if UserDefaults.standard.bool(forKey: "homeFeedless") { return [] }
        #endif
        let present = Set(chips)
        // **DAY IS A FEED SECTION (prd §1343, user: "we just make day a
        // section").** Day leads by default and moves like any category, and
        // stands whether or not a chip names it: it is gathered, never one
        // app's. **THE WALLET IS NOT (prd §1489, amending §1343 item 7, user:
        // "we have wallet in the feed and needs you … It kind of seems weird
        // there").** Its section repeated the top of its tab's Home; the tab
        // is one tap away and wears a dot while something waits on you.
        // **DAY AND NOTES STAND IN LIFE'S SLOT (the six categories,
        // 2026-12-05).** Neither is a category any more; both are built from
        // Life's apps, so they lead Life's place in the order, and Life's own
        // section (files) follows when something there has a chip.
        // **DAY LEFT WITH CALENDAR AND REMINDERS (money only, 2026-12-19).**
        // Notes stays: your own notes, which need no app.
        return CategoryOrder.current.flatMap { name in
            name == RoomAccounts.lifeRoom ? [Self.notesSection, name] : [name]
        }.filter {
            $0 != CategoryFold.walletRoom
                && ($0 == Self.notesSection || present.contains($0))
        }
    }

    /// Whether the phone shows `source` as a section of the Feed rather than
    /// a page: a category's combined room, the Wallet excepted.
    @MainActor static func isFeedSection(_ source: String) -> Bool {
        // Day is a section since prd §1343; the Wallet keeps its tab.
        source != CategoryFold.walletRoom && RoomAccounts.mergedRooms.contains(source)
    }

    /// Where `source` stands in the walk: You's places at the Feed's, an
    /// app at its category's.
    @MainActor static func walkStop(_ source: String) -> String {
        contains(source) ? "All" : (RoomAccounts.host(ofSource: source)?.room ?? source)
    }
}

