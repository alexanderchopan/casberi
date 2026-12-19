import Foundation

/// `FeedRoomHealth`'s door to the app — which feeds a reading room follows,
/// and the live freshness record (2026-08-23, prd §455).
///
/// Split from the model for the reason every `…RoomSource` here is: the model
/// is Foundation-only so a harness can compile it whole, and this half reads
/// two `@Observable` stores and `FeedFreshness`, none of which a harness can
/// stand up.
enum FeedRoomHealthSource {

    /// The room whose rows arrive from a feed the person followed: RSS,
    /// from its own store of pasted addresses.
    static func feeds(for source: String) -> [FeedRoomHealth.Feed] {
        if source == "RSS" {
            return RSSStore.shared.feeds.map {
                FeedRoomHealth.Feed(name: $0.displayName, url: $0.url)
            }
        }
        return []
    }

    /// Whether this room is one that follows feeds at all. A room that isn't
    /// never draws the note and never pays for the read.
    static func isFeedRoom(_ source: String) -> Bool {
        source == "RSS"
    }

    /// The room's verdict, or nil for nothing to say.
    static func standing(for source: String) -> FeedRoomHealth.Standing? {
        guard isFeedRoom(source) else { return nil }
        return FeedRoomHealth.standing(feeds: feeds(for: source)) {
            FeedFreshness.trouble(for: $0)
        }
    }

    /// Where the note's tap lands — the screen that can actually fix it, which
    /// is the one holding the followed list. None since RSS's own page left
    /// with the reading seats (money only, 2026-12-19), so the room draws no
    /// note rather than a door that goes nowhere.
    static func destination(for source: String) -> BridgeRouter.Destination? {
        nil
    }
}
