import Foundation
import Testing
@testable import Casberi

/// **The account menu's apps** (prd §1048b): a pick is a scope id, a scope id
/// names one app, and the app's slice of the total holds only its own money.
/// The failure this guards was measured: the Wallet's whole total drawn under
/// an app's name.
struct RoomAccountsTests {

    private var metamaskCard: RoomAccounts.Seat? {
        RoomAccounts.seats(for: CategoryFold.walletRoom).first { $0.name == "MetaMask Card" }
    }
    private var appleWallet: RoomAccounts.Seat? {
        RoomAccounts.seats(for: CategoryFold.walletRoom).first { $0.name == "Apple Wallet" }
    }

    @Test func aSeatScopeRoundTrips() throws {
        let seat = try #require(metamaskCard)
        let scope = RoomAccounts.scopeID(seat)
        #expect(RoomAccounts.isSeat(scope))
        #expect(RoomAccounts.seat(scope, in: CategoryFold.walletRoom) == seat)
    }

    /// An address is never mistaken for an app, and All is neither.
    @Test func anAddressIsNotASeat() {
        #expect(!RoomAccounts.isSeat("0x3f2a9b7c1d4e5f60718293a4b5c6d7e8f90191c4"))
        #expect(!RoomAccounts.isSeat(nil))
        #expect(RoomAccounts.seat("", in: CategoryFold.walletRoom) == nil)
    }

    /// A room not merged yet lists nothing, so a stale pick reads as All.
    @Test func anUnmergedRoomListsNoApps() {
        #expect(RoomAccounts.seats(for: "Markets").isEmpty)
        #expect(RoomAccounts.seat("seat:MetaMask Card", in: "Markets") == nil)
    }

    /// Step 4's fold: a folded app's room name lands in the Wallet, scoped to
    /// it; the Wallet itself and the rooms that stay apart are their own.
    @Test func aFoldedAppHasTheWalletAsItsRoom() {
        let card = RoomAccounts.host(ofSource: MetaMaskCardBridge.source)
        #expect(card?.room == CategoryFold.walletRoom)
        #expect(card?.seat.name == "MetaMask Card")
        #expect(RoomAccounts.host(ofSource: SafeBridge.sourceName)?.room == CategoryFold.walletRoom)
        // The source and the catalogue name both resolve (Privacy Pools lands
        // rows as "Privacy Pools"; its seat is "Privacy Pools").
        #expect(RoomAccounts.host(ofSource: PrivacyPoolsBridge.sourceName)?.seat.name == "Privacy Pools")
        #expect(RoomAccounts.host(ofSource: "Privacy Pools") != nil)
        // Bitrefill folded in with §1051a; L2BEAT and Walletbeat went to
        // Reading, which folded into Media (§1204).
        #expect(RoomAccounts.host(ofSource: "Bitrefill")?.room == CategoryFold.walletRoom)
        #expect(RoomAccounts.host(ofSource: "ETHBEAT")?.room == RoomAccounts.mediaRoom)
        #expect(RoomAccounts.host(ofSource: "Walletbeat")?.room == RoomAccounts.mediaRoom)
        for room in [CategoryFold.walletRoom, "Markets"] {
            #expect(RoomAccounts.host(ofSource: room) == nil, "\(room) stays its own room")
        }
        // The networks folded into Social with §1068, so Bluesky has a host now.
        #expect(RoomAccounts.host(ofSource: "Bluesky")?.room == RoomAccounts.socialRoom)
    }

    // MARK: - Media's Read half (prd §1052, folded into Media by §1204)

    /// Reading's apps are Media's Read half: the catalogue's Reading and Saves
    /// members, A to Z, NerdWallet, L2BEAT and Walletbeat among them, filed
    /// under Media, and no Wallet or Play app among them.
    @Test func readHalfListsReadingsAppsAToZ() {
        let names = RoomAccounts.seats(for: RoomAccounts.readingRoom).map(\.name)
        for app in ["RSS", "Substack", "Bookmarks",
                    "NerdWallet", "ETHBEAT", "Walletbeat"] {
            #expect(names.contains(app), "\(app) is in Media's Read half")
        }
        #expect(!names.contains("Safe"))
        #expect(!names.contains("YouTube"), "a Play app is not Read")
        #expect(names == names.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
        #expect(BridgeCatalog.category(forSource: "NerdWallet") == "Media")
    }

    /// A reading app lands in Media, scoped to it; a share stamped "Reading"
    /// rides Media and is Read; no room is named Reading any more.
    @Test func aReadingAppFoldsIntoMedia() throws {
        let host = try #require(RoomAccounts.host(ofSource: "ETHBEAT"))
        #expect(host.room == RoomAccounts.mediaRoom)
        #expect(host.seat.owns("ETHBEAT"))
        #expect(!host.seat.owns("Walletbeat"))
        #expect(RoomAccounts.rides(room: RoomAccounts.mediaRoom, source: "RSS"))
        #expect(RoomAccounts.rides(room: RoomAccounts.mediaRoom, source: RoomAccounts.readingRoom))
        #expect(!RoomAccounts.rides(room: RoomAccounts.mediaRoom, source: "GitHub"))
        #expect(RoomAccounts.readSources.contains(RoomAccounts.readingRoom))
        #expect(RoomAccounts.readSources.contains("RSS"))
        #expect(!RoomAccounts.readSources.contains("YouTube"))
        #expect(!RoomAccounts.mergedRooms.contains(RoomAccounts.readingRoom))
        #expect(BridgeCatalog.category(forSource: RoomAccounts.readingRoom) == "Media")
    }

    // MARK: - Agents (prd §1054)

    /// Every agent is a seat of Agents, keyed or imported, and each agent
    /// provider's name is one of them — so New's pick always has a seat.
    @Test func agentsHoldsEveryAgent() {
        let names = Set(RoomAccounts.seats(for: RoomAccounts.agentsRoom).map(\.name))
        for provider in AgentProvider.allCases {
            #expect(names.contains(provider.agent), "\(provider.agent) is in Agents")
        }
        #expect(names.contains("Claude Code"))
        #expect(RoomAccounts.host(ofSource: "Claude")?.room == RoomAccounts.agentsRoom)
        #expect(AgentRoomScope.new.label == "New")
    }

    // MARK: - Media (prd §1055)

    /// Media holds the watching, listening, games and pictures apps, Photos
    /// included (§1050b), and Photos is no longer Life's.
    @Test func mediaHoldsPhotosAndTheMediaApps() {
        let names = Set(RoomAccounts.seats(for: RoomAccounts.mediaRoom).map(\.name))
        for app in ["YouTube", "Twitch", "Podcasts", "Steam", "Pinterest", "Photos"] {
            #expect(names.contains(app), "\(app) is in Media")
        }
        #expect(BridgeCatalog.category(forSource: "Photos") == "Media")
        #expect(RoomAccounts.host(ofSource: "YouTube")?.room == RoomAccounts.mediaRoom)
    }

    // MARK: - The six categories (2026-12-05)

    /// Six categories: Wallet, Build, Agents, Social, Media, Life. Day and
    /// Notes are no categories; their apps file under Life and still stand
    /// in the Feed's Day and Notes sections (an icon of Day's opens Day, one
    /// you write in opens Notes, `Pinboard.room`, §975). Life's room holds
    /// what neither takes. Mail is Social's; Photos is Media's.
    @Test @MainActor func sixCategories() {
        #expect(BridgeCatalog.categories.map(\.name) == ["Wallet", "Build", "Agents", "Social", "Media", "Life"])
        #expect(CategoryOrder.defaultOrder == ["Wallet", "Build", "Agents", "Social", "Media", "Life"])
        let life = Set(RoomAccounts.seats(for: RoomAccounts.lifeRoom).map(\.name))
        let day = Set(RoomAccounts.seats(for: RoomAccounts.dayRoom).map(\.name))
        for app in ["Files", "Dropbox"] {
            #expect(life.contains(app), "\(app) is in Life")
        }
        #expect(day == ["Calendar", "Reminders", "Todoist", "Cal.com", "Calendly"])
        #expect(day.isDisjoint(with: life), "Day's apps stand in Day, not Life's room")
        for app in day {
            #expect(BridgeCatalog.category(forSource: app) == "Life", "\(app) files under Life")
            #expect(RoomAccounts.host(ofSource: app)?.room == RoomAccounts.dayRoom, "\(app) opens Day")
            #expect(RoomAccounts.isDaySource(app))
        }
        for app in ["Obsidian", "Apple Journal", "Day One", "Notion"] {
            #expect(!life.contains(app), "\(app) stands in Notes")
            #expect(BridgeCatalog.category(forSource: app) == "Life", "\(app) files under Life")
            #expect(RoomAccounts.host(ofSource: app)?.room == Pinboard.room, "\(app) opens Notes")
        }
        for app in ["Gmail", "iCloud Mail"] {
            #expect(BridgeCatalog.category(forSource: app) == "Social", "\(app) files under Social")
            #expect(RoomAccounts.host(ofSource: app)?.room == RoomAccounts.socialRoom)
        }
        #expect(!RoomAccounts.isDaySource("Gmail"))
        #expect(!life.contains("Photos"))
        #expect(BridgeCatalog.category(forSource: "Photos") == RoomAccounts.mediaRoom)
        #expect(BridgeCatalog.notesCategory == "Life")
        #expect(BridgeCatalog.notesCategory != Pinboard.room, "the room's id is not the category (§975)")
        #expect(RoomAccounts.workRoom == "Build")
    }

    /// A stored order from before the six: Work becomes Build, Day and Notes
    /// become Life at the earliest slot either held, the rest stands.
    @MainActor @Test func aStoredOrderBecomesTheSix() {
        #expect(CategoryOrder.reconcile(["Media", "Day", "Work", "Notes", "Wallet", "Life", "Agents", "Social"])
                == ["Media", "Life", "Build", "Wallet", "Agents", "Social"])
    }

    // MARK: - Work (prd §1057)

    /// Every builder seat stays, Dodo Payments moved in from the Wallet
    /// shelf, and Watching follows only through seats Build holds (prd §1118).
    @Test func workHoldsEveryBuilderSeat() {
        let work = Set(RoomAccounts.seats(for: RoomAccounts.workRoom).map(\.name))
        for app in ["GitHub", "GitLab", "Hugging Face", "Linear", "Jira", "Trello",
                    "Slack", "Sentry", "Vercel", "PagerDuty", "Cloudflare", "AWS",
                    "npm", "PyPI", "App Store Connect", "PostHog", "Stripe", "Polar",
                    "Dodo Payments"] {
            #expect(work.contains(app), "\(app) is in Build")
        }
        #expect(Set(FollowingReading.seats(.work)).isSubset(of: work))
        #expect(RoomAccounts.host(ofSource: "Dodo Payments")?.room == RoomAccounts.workRoom)
    }

    // MARK: - Deleted networks (prd §1206, §1688; Logos and Testnets 2026-11-25)

    /// A deleted network is no seat in any room (§723), and Testnets is no
    /// category or room any more.
    @MainActor @Test func deletedNetworksAreNoSeat() {
        #expect(RoomAccounts.host(ofSource: "Logos") == nil)
        #expect(RoomAccounts.host(ofSource: "Hegot\u{00e1} Frames") == nil)
        #expect(RoomAccounts.host(ofSource: "Aztec") == nil)
        #expect(!RoomAccounts.mergedRooms.contains("Testnets"))
        #expect(RoomAccounts.room(ofCategory: "Testnets") == nil)
        #expect(!CategoryOrder.defaultOrder.contains("Testnets"))
        #expect(BridgeCatalog.offer(forSource: "Logos") == nil)
    }

    /// A stored order naming Testnets loses it.
    @MainActor @Test func aStoredOrderDropsTestnets() {
        #expect(!CategoryOrder.reconcile(["Testnets", "Build"]).contains("Testnets"))
    }

    /// Social became one room too (prd §1068).
    @Test func socialIsItsCategory() {
        #expect(RoomAccounts.room(ofCategory: "Social") == RoomAccounts.socialRoom)
        #expect(SocialRoom.mergedRoom == RoomAccounts.socialRoom)
    }

    /// The query, the history screen and the row filter read one list.
    @Test func theWalletReadsEveryFoldedSourceAndItsOwn() {
        let sources = RoomAccounts.roomSources(CategoryFold.walletRoom)
        #expect(sources.first == CategoryFold.walletRoom)
        #expect(sources.contains(SafeBridge.sourceName))
        #expect(sources.contains(MetaMaskCardBridge.source))
        #expect(!RoomAccounts.rides(room: CategoryFold.walletRoom, source: CategoryFold.walletRoom))
        #expect(RoomAccounts.rides(room: CategoryFold.walletRoom, source: PeerBridge.sourceName))
    }

    @Test func onlyConnectedAppsAreListed() {
        let listed = RoomAccounts.connected(in: CategoryFold.walletRoom, names: ["Wise", "MetaMask Card"])
        #expect(Set(listed.map(\.name)) == ["Wise", "MetaMask Card"])
    }

    @Test func aPrefixHolderMatchesItsAccountsAndNothingElse() throws {
        let seat = try #require(appleWallet)
        #expect(seat.holds("cash:applewallet:Savings"))
        #expect(!seat.holds("cash:wise"))
        #expect(!seat.holds("coinbase"))
    }

    /// The measured failure: a card that holds nothing in the total must
    /// slice to nothing, never to the whole portfolio.
    @Test func aSliceHoldsOnlyItsOwnMoney() throws {
        let whole = WalletPortfolio.from(
            groups: [],
            venues: [(symbol: "USD", usd: 9_400, holderID: "cash:applewallet:Savings", label: "Savings"),
                     (symbol: "USD", usd: 3_000, holderID: "cash:wise", label: "Wise"),
                     (symbol: "ETH", usd: 500, holderID: "privy:zora", label: "Zora")])
        let apple = whole.scoped(to: try #require(appleWallet))
        #expect(apple.totalUSD == 9_400)
        #expect(apple.positions.map(\.symbol) == ["USD"])
        #expect(whole.scoped(to: try #require(metamaskCard)).isEmpty)
        // Idempotent: the box slices again at render.
        #expect(apple.scoped(to: try #require(appleWallet)) == apple)
    }
}
