import Foundation
import Observation
import SwiftData

/// **THE READING HALF OF `Following` (prd §1118).** Reads each room's
/// stores and the rows they landed, and hands both to `Following.compose`.
/// From a `.task`, never a body (prd §628); a sheet and a row read
/// `items(for:)`, which is plain memory.
///
/// The stores stay the truth: following and stopping write the store first
/// and re-read here second.
@Observable
@MainActor
final class FollowingReading {
    static let shared = FollowingReading()

    private(set) var items: [Following.Room: [Following.Item]] = [:]

    /// The paid plan a followed thing is in the Wallet, by its id (§1113).
    private(set) var planIDs: [String: String] = [:]
    /// The rooms read at least once, so a box can tell "none" from "not yet".
    private(set) var read: Set<Following.Room> = []
    /// What each room follows, as last read: the rule `owner(of:)` reads.
    private var followedLists: [Following.Room: [Following.Followed]] = [:]

    private init() {}

    func items(for room: Following.Room) -> [Following.Item] { items[room] ?? [] }

    /// What you follow that is this plan, and the room it is listed in: the
    /// door back from the Wallet's sheet.
    func followed(planID: String) -> (Following.Item, Following.Room)? {
        for room in Following.Room.allCases {
            for item in items(for: room) where planIDs[item.id] == planID { return (item, room) }
        }
        return nil
    }

    /// **WHAT BROUGHT THIS ROW IN (prd §1325).** The thing you follow that a
    /// landed row is, by the rule the list counts with (`Following.owner`),
    /// and the room that lists it. Nil
    /// for a room not read yet: the caller reads it first, from a task.
    func owner(source: String, handle: String?, ref: String?, link: String?) -> (Following.Item, Following.Room)? {
        for room in Following.Room.allCases where Self.seats(room).contains(source) {
            guard let list = followedLists[room] else { continue }
            let post = Following.Post(source: source, handle: handle, ref: ref, link: link, at: .now)
            if let index = Following.owner(of: post, in: list),
               let item = items(for: room).first(where: { $0.id == list[index].id }) {
                return (item, room)
            }
        }
        return nil
    }

    /// The rooms that could hold what brought a row from this app in.
    nonisolated static func rooms(forSource source: String) -> [Following.Room] {
        Following.Room.allCases.filter { seats($0).contains(source) }
    }

    func item(_ id: String) -> Following.Item? {
        for list in items.values { if let item = list.first(where: { $0.id == id }) { return item } }
        return nil
    }

    /// The apps each room reads what you follow from. Media's and Work's
    /// apps left the catalogue (money only, 2026-12-19), so they read none.
    nonisolated static func seats(_ room: Following.Room) -> [String] {
        switch room {
        case .reading, .media, .work: []
        }
    }

    /// Re-read one room.
    func refresh(_ room: Following.Room, context: ModelContext) {
        let seats = Self.seats(room)
        let posts = Self.posts(seats: seats, context: context)
        // The demo pours rows, never follow lists (`DemoSeedAll`): what it
        // follows is what landed, each feed by the name its rows carry, and
        // nothing in it can be stopped.
        let followed = DemoMode.isActive ? Self.landed(posts, room: room, context: context)
            : Self.followed(room, context: context)
        let next = Following.compose(followed, posts: posts)
        if items[room] != next { items[room] = next }
        followedLists[room] = followed
        // Joined over the Wallet's subscriptions as last read
        // (`ServiceLinks.refresh` reads them first, from the box's task).
        let plans = SubscriptionsReading.shared.items
            .map { ServiceIdentity.Plan(id: $0.id, name: $0.name, site: $0.site) }
        var nextPlans = planIDs
        for item in next { nextPlans[item.id] = Following.plan(site: item.site, plans: plans) }
        if nextPlans != planIDs { planIDs = nextPlans }
        read.insert(room)
        #if DEBUG
        for item in next {
            NSLog("[Casberi] following| %@ | %@ | %@ | %d this month | %d seen", room.rawValue,
                  item.seat, item.name, item.lastMonth, item.count)
        }
        #endif
    }

    /// Stop following, the way each app's own page does it: the store
    /// first, its rows with it where that page prunes them (prd §286), then
    /// every room that reads the app re-read.
    func stop(_ item: Following.Item, context: ModelContext) {
        guard let key = item.removeKey else { return }
        switch item.seat {
        case "RSS":
            let rss = RSSStore.shared
            if let index = rss.feeds.firstIndex(where: { $0.url.caseInsensitiveCompare(key) == .orderedSame }) {
                rss.remove(at: IndexSet(integer: index))
            }
        default:
            break
        }
        for room in Following.Room.allCases where Self.seats(room).contains(item.seat) {
            refresh(room, context: context)
        }
    }

    /// Whether stopping takes what already arrived with it (prd §286): every
    /// app's own page prunes but RSS's.
    nonisolated static func prunes(_ seat: String) -> Bool { seat != "RSS" }

    // MARK: - The stores

    private static func followed(_ room: Following.Room, context: ModelContext) -> [Following.Followed] {
        switch room {
        case .reading:
            let feeds = RSSStore.shared.feeds.map { feed in
                Following.Followed(id: "rss:\(feed.url.lowercased())", name: feed.displayName, seat: "RSS",
                                   site: Following.site(ofFeed: feed.url),
                                   handles: Self.names(feed.title, feed.displayName), removeKey: feed.url)
            }
            return feeds
        case .media, .work:
            return []
        }
    }

    /// One follow per app and name the rows carry, read-only. Only where a
    /// row names what was followed: a feed's name (`authorHandle`).
    private static func landed(_ posts: [Following.Post], room: Following.Room,
                               context: ModelContext) -> [Following.Followed] {
        var seen = Set<String>()
        var out: [Following.Followed] = []
        for post in posts {
            guard let name = post.handle?.trimmingCharacters(in: .whitespaces),
                  !name.isEmpty else { continue }
            let id = "\(post.source.lowercased()):\(name.lowercased())"
            guard seen.insert(id).inserted else { continue }
            out.append(Following.Followed(id: id, name: name, seat: post.source, handles: [name]))
        }
        return out
    }

    private static func names(_ raw: String...) -> [String] {
        Array(Set(raw.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }))
    }

    /// The rows the room's seats landed, newest first, five columns only.
    private static func posts(seats: [String], context: ModelContext) -> [Following.Post] {
        var d = FetchDescriptor<Thing>(predicate: #Predicate<Thing> { seats.contains($0.source) },
                                       sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        d.fetchLimit = 4_000
        d.propertiesToFetch = [\.source, \.authorHandle, \.sourceRef, \.capturedAt, \.content,
                               \.authorAvatarURL]
        return ((try? context.fetch(d)) ?? []).compactMap { thing in
            guard thing.isLive else { return nil }
            return Following.Post(source: thing.source, handle: thing.authorHandle, ref: thing.sourceRef,
                                  link: thing.content, avatar: thing.authorAvatarURL, at: thing.capturedAt)
        }
    }
}
