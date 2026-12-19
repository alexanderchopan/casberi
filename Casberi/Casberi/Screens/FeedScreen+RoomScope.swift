import SwiftUI

// WHOSE FEED THIS IS, IN THE ROOM (prd §959). The social rooms' person pick
// left with their apps (money only, 2026-12-19); a merged room's app is
// picked in the rooms tray's folder since prd §1133.
extension FeedScreen {
    /// The phone. Everywhere the shell's rail stands, the band keeps the faces.
    var roomScopeInRoom: Bool { roomSizeClass != .regular }

    /// A scope is picked in a room whose control now lives in the room, so an
    /// empty result must keep the room (and the control) rather than hand it
    /// to the generic empty state — whose only door leaves the room (§538).
    var roomScopePicked: Bool { mergedMenuDraws && selectedSeat != nil }
}
