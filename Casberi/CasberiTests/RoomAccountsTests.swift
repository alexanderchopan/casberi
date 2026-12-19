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
        // Contacts is Social's (§1068), the one app left there.
        #expect(RoomAccounts.host(ofSource: "Contacts")?.room == RoomAccounts.socialRoom)
    }

    // MARK: - Media's Read half (prd §1052, folded into Media by §1204)

    /// Media holds the two readers of money news (money only, 2026-12-19),
    /// both in its Read half, A to Z, and no Wallet app.
    @Test func readHalfListsReadingsAppsAToZ() {
        let names = RoomAccounts.seats(for: RoomAccounts.readingRoom).map(\.name)
        #expect(names == ["ETHBEAT", "Walletbeat"])
        #expect(RoomAccounts.seats(for: RoomAccounts.mediaRoom).map(\.name) == names)
        #expect(BridgeCatalog.category(forSource: "Walletbeat") == "Media")
    }

    /// A reading app lands in Media, scoped to it; a share stamped "Reading"
    /// rides Media and is Read; no room is named Reading any more.
    @Test func aReadingAppFoldsIntoMedia() throws {
        let host = try #require(RoomAccounts.host(ofSource: "ETHBEAT"))
        #expect(host.room == RoomAccounts.mediaRoom)
        #expect(host.seat.owns("ETHBEAT"))
        #expect(!host.seat.owns("Walletbeat"))
        #expect(RoomAccounts.rides(room: RoomAccounts.mediaRoom, source: "Walletbeat"))
        #expect(RoomAccounts.rides(room: RoomAccounts.mediaRoom, source: RoomAccounts.readingRoom))
        #expect(!RoomAccounts.rides(room: RoomAccounts.mediaRoom, source: "Stripe"))
        #expect(RoomAccounts.readSources.contains(RoomAccounts.readingRoom))
        #expect(RoomAccounts.readSources.contains("ETHBEAT"))
        #expect(!RoomAccounts.readSources.contains("Stripe"))
        #expect(!RoomAccounts.mergedRooms.contains(RoomAccounts.readingRoom))
        #expect(BridgeCatalog.category(forSource: RoomAccounts.readingRoom) == "Media")
    }

    // MARK: - The categories (2026-12-05; money only 2026-12-19)

    /// Five categories: Wallet, Build, Social, Media, Life. Agents went with
    /// its apps, and Life holds no app: your own notes file under it.
    @Test @MainActor func theCategories() {
        #expect(BridgeCatalog.categories.map(\.name) == ["Wallet", "Build", "Social", "Media", "Life"])
        #expect(CategoryOrder.defaultOrder == ["Wallet", "Build", "Social", "Media", "Life"])
        #expect(RoomAccounts.seats(for: RoomAccounts.lifeRoom).isEmpty)
        #expect(RoomAccounts.seats(for: RoomAccounts.dayRoom).isEmpty)
        #expect(BridgeCatalog.category(forSource: "Contacts") == "Social")
        #expect(RoomAccounts.seats(for: RoomAccounts.socialRoom).map(\.name) == ["Contacts"])
        #expect(BridgeCatalog.notesCategory == "Life")
        #expect(BridgeCatalog.notesCategory != Pinboard.room, "the room's id is not the category (§975)")
        #expect(RoomAccounts.workRoom == "Build")
    }

    /// A stored order from before: Work becomes Build, Day and Notes become
    /// Life at the earliest slot either held, a category that left (Agents)
    /// is dropped, the rest stands.
    @MainActor @Test func aStoredOrderBecomesTheCategories() {
        #expect(CategoryOrder.reconcile(["Media", "Day", "Work", "Notes", "Wallet", "Life", "Agents", "Social"])
                == ["Media", "Life", "Build", "Wallet", "Social"])
    }

    // MARK: - Work (prd §1057)

    /// Build holds the apps that show money you earn.
    @Test func workHoldsEveryBuilderSeat() {
        let work = RoomAccounts.seats(for: RoomAccounts.workRoom).map(\.name)
        #expect(work == ["App Store Connect", "Dodo Payments", "Polar", "Stripe"])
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
