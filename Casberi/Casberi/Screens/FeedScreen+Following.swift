import SwiftUI
import SwiftData

// MARK: - What you follow (prd §1118)

extension FeedScreen {
    /// The box of a room's Subscriptions (or Work's Watching) tile: the
    /// figure once something is followed, the empty state once the reading
    /// says nothing is, and nothing before it lands. It starts the reading on
    /// every refresh, after the two Subscriptions readings the doors join.
    @ViewBuilder
    func followingBox(_ room: Following.Room) -> some View {
        let reading = FollowingReading.shared
        let items = followingItems(room)
        Group {
            if items.isEmpty {
                if reading.read.contains(room) {
                    DSEmptyState(headline: DSProse.text("Nothing followed yet"),
                                 words: Text(verbatim: room.emptyWords),
                                 scale: .list(rows: 3))
                } else {
                    Color.clear
                }
            } else {
                FollowingFigure(room: room, items: items)
            }
        }
        .frame(maxWidth: .infinity, minHeight: DSRoomChassis.leadBox, maxHeight: DSRoomChassis.leadBox)
        .dsRoomHeadBlock()
        .task(id: followingKey(room)) {
            await ServiceLinks.shared.refresh(modelContext, seats: bridges.bridges.map(\.name))
            FollowingReading.shared.refresh(room, context: modelContext)
        }
        .feedRowBackground(box: true)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: DS.Space.s2, leading: DSRoomChassis.inset,
                                  bottom: DSRoomChassis.leadGap, trailing: DSRoomChassis.inset))
    }

    /// What re-reads the tile: a refresh, or the follow lists changing.
    func followingKey(_ room: Following.Room) -> String {
        let lists: Int = switch room {
        case .reading: RSSStore.shared.feeds.count
        case .media, .work: 0
        }
        return "\(room.rawValue):\(chrome.refreshPulse):\(lists)"
    }

    /// The list: every thing followed, the busiest this month first. A row
    /// opens its sheet. No verb row since the cut apps left (money only,
    /// 2026-12-19): nothing can be followed, so nothing offers to.
    @ViewBuilder
    func followingSections(_ room: Following.Room) -> some View {
        let items = followingItems(room)
        Section {
            ForEach(items) { item in
                Button {
                    feedSheet = .following(item.id, room)
                } label: {
                    FollowingRow(room: room, item: item)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .contextMenu { stopFollowingMenu(item, room) }
                .dsHover()
                .listRowInsets(EdgeInsets(top: Self.rowAir, leading: DSRoomChassis.rowInset,
                                          bottom: Self.rowAir, trailing: DSRoomChassis.rowInset))
                .feedRowBackground()
                .listRowSeparator(.hidden)
            }
        }
        .task(id: "followingProbe:\(room.rawValue):\(items.count)") { followingProbe(room) }
    }

    /// `-followingSheet <name>` — with a room's tile open, raise one followed
    /// thing's sheet once the tile has read (DEBUG;
    /// NSLogs `followingSheet:`), because a `simctl` capture has no tap.
    func followingProbe(_ room: Following.Room) {
        #if DEBUG
        guard !Self.followingProbed, FollowingReading.shared.read.contains(room),
              let raw = UserDefaults.standard.string(forKey: "followingSheet"), !raw.isEmpty else { return }
        Self.followingProbed = true
        let items = FollowingReading.shared.items(for: room)
        NSLog("[Casberi] followingSheet: %@ (%@, %d: %@)", raw, room.rawValue, items.count,
              items.map(\.name).joined(separator: ", "))
        if let item = items.first(where: { $0.name.localizedCaseInsensitiveCompare(raw) == .orderedSame }) {
            feedSheet = .following(item.id, room)
        }
        #endif
    }
}

// MARK: - Stop following from the row (prd §1302)

extension FeedScreen {
    /// What you follow stops from its row's hold, as a plan you track does
    /// (§1301): one choice in the menu. Where stopping also takes what it
    /// brought in (`FollowingReading.prunes`), the menu asks once more inside
    /// itself, since that removal cannot be taken back.
    @ViewBuilder
    func stopFollowingMenu(_ item: Following.Item, _ room: Following.Room) -> some View {
        StopMenus.follow(item, room, context: modelContext, chrome: chrome)
    }
}
