import SwiftUI

// THE ACCOUNT MENU OF A MERGED ROOM THAT DRAWS NO SCREEN OF ITS OWN
// (built). Reading first; Agents, Media, Life, Day
// and Work follow. The Wallet keeps its own menu (addresses and apps). A
// pick narrows the list to that app (`selectedSeat`, through `walletScopeTest`)
// and the box to that app's own head, or to its newest row.
extension FeedScreen {
    /// The apps the menu lists: the room's connected ones, and only once
    /// there are two to choose between.
    var mergedMenuSeats: [RoomAccounts.Seat] {
        guard source != CategoryFold.walletRoom, RoomAccounts.mergedRooms.contains(source)
        else { return [] }
        let seats = RoomAccounts.connected(in: source, names: connectedSeatNames)
            .filter(chrome.seatShows)
        return seats.count > 1 ? seats : []
    }

    var mergedMenuDraws: Bool { !mergedMenuSeats.isEmpty }

}

// MARK: - Life

extension FeedScreen {
    /// The Life room: what you made, kept or did.
    @ViewBuilder
    func lifeRoomSections(_ visible: [Thing], nextEventID: UUID?) -> some View {
        groupedSections(chronoDays(visible), nextEventID: nextEventID)
    }
}

// MARK: - Work (built)

extension FeedScreen {
    /// The deadlines ahead, soonest first: a dispute's reply-by, a cert or
    /// token that expires, a ticket due, a build that lapses.
    private func workDeadlines(_ visible: [Thing]) -> [Thing] {
        let now = Date.now
        return visible.filter { thing in
            guard thing.isLive, let due = thing.dueAt else { return false }
            return due >= now
        }
        .sorted { ($0.dueAt ?? .distantFuture) < ($1.dueAt ?? .distantFuture) }
    }

    /// What is waiting on the person now, newest first (`WorkAsk`).
    private func workAsks(_ visible: [Thing]) -> [Thing] {
        let now = Date.now
        return visible.filter { $0.isLive && WorkAsk.needsYou(WorkStage.Row($0), at: $0.capturedAt, now: now) }
            .sorted { $0.capturedAt > $1.capturedAt }
    }

    /// The Work room: the newest thing, All · Coming up, the menu,
    /// then the list — one row per PR, issue, ticket, incident, deployment or
    /// build, standing at its newest event.
    ///
    /// **The box is the newest event, not the nearest deadline** (as ruled,
    /// user: "people like to see their PRs and that header card update to
    /// newest thing", amending the Work build). Deadlines keep their own tile.
    @ViewBuilder
    func workRoomSections(_ allVisible: [Thing], nextEventID: UUID?, heroShown: Bool) -> some View {
        let visible = objectFolded(allVisible)
        // In the Feed the header names no Coming up: the card is Work's rows.
        let comingUp = chrome.workScope == .comingUp && Self.sectionCapNow == nil
        // What needs you now leads Coming up, then what is due;
        // a row that is both stands once, under the asks.
        let asks = comingUp ? workAsks(visible) : []
        let askIDs = Set(asks.map(\.id))
        let deadlines = workDeadlines(visible).filter { !askIDs.contains($0.id) }
        // Coming up leads with what needs you, else the soonest deadline.
        let cover = heroShown ? nil
            : (comingUp ? (asks.first ?? deadlines.first) : visible.first { $0.isLive })
        if let cover {
            Section { ledeListRow(cover) }
        } else if !heroShown {
            // A head already holds the box (a picked app's own):
            // a second, empty box under it pushed the tiles off the screen.
            Section {
                emptyLeadRow(headline: DSProse.text("Nothing yet"),
                             words: Text("What you build lands here"))
            }
        }
        // In the Feed's scroll the header names these choices;
        // the tiles stand on the category's own screen.
        if Self.sectionCapNow == nil, pageUnderActivity {
            // Rows, not tiles; the whole page alone draws them.
            // Coming up stands where something waits or is due. No door
            // onto an empty list.
            let waiting = workAsks(visible).count + workDeadlines(visible).count
            if chrome.workScope == .all, selectedSeat == nil || waiting > 0 {
                pageDoors([.init(name: WorkScope.comingUp.label, figure: waiting > 0 ? "\(waiting)" : nil) {
                    withAnimation(DS.Motion.standard) { chrome.workScope = .comingUp }
                }])
            }
        } else if Self.sectionCapNow == nil {
        Section {
            DSScopeTiles(sections: WorkScope.allCases, active: chrome.workScope, attention: [], verbs: []) { picked in
                withAnimation(DS.Motion.standard) { chrome.workScope = picked }
            }
            .feedRowBackground()
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 0, leading: DSRoomChassis.inset,
                                      bottom: DSRoomChassis.leadGap,
                                      trailing: DSRoomChassis.inset))
        }
        }
        if comingUp {
            let waiting = asks.filter { $0.id != cover?.id }
            let rest = deadlines.filter { $0.id != cover?.id }
            if waiting.isEmpty && rest.isEmpty && cover == nil {
                Section {
                    DSSkeletonRows(label: Text("Nothing needs you, and nothing is due."))
                        .feedRowBackground()
                        .listRowSeparator(.hidden)
                }
            } else {
                // Named by what it is, not by a time.
                if !waiting.isEmpty {
                    groupedSections([(String(localized: "Needs you"), waiting)],
                                    nextEventID: nextEventID, dated: false)
                }
                // Soonest first: the days in order, each due-ordered.
                let cal = Self.groupingCalendar
                let days = Dictionary(grouping: rest) { cal.startOfDay(for: $0.dueAt ?? .now) }
                groupedSections(days.keys.sorted().map { (dayLabel($0), days[$0] ?? []) },
                                nextEventID: nextEventID)
            }
        } else {
            let days = chronoDays(visible)
            groupedSections(liftingCover(days, id: cover?.id), nextEventID: nextEventID,
                            boundary: boundaryThingID(in: days))
        }
    }
}
