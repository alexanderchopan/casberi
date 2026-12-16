import SwiftUI

// THE ACCOUNT MENU OF A MERGED ROOM THAT DRAWS NO SCREEN OF ITS OWN
// (prd §1049, §1050d, built §1052). Reading first; Agents, Media, Life, Day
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

// MARK: - Day (prd §1049, built §1056)

extension FeedScreen {
    /// When a Day row happens: a to-do's due date, else the thing's own time
    /// (an event's start, a mail's arrival).
    static func dayWhen(_ thing: Thing) -> Date { thing.dueAt ?? thing.capturedAt }

    /// THE DAY READS FORWARD (Calendar's agenda, §994): today and the days
    /// ahead, soonest first, then what already happened, newest day first.
    /// One list, so a mail that arrived this morning stands in today beside
    /// the meeting after lunch. A day only a renewal stands on (prd §1261)
    /// is a day too, with no things in it.
    func dayRoomGroups(_ visible: [Thing], renewals: [Subscriptions.Item]) -> [(String, [Thing])] {
        let cal = Self.groupingCalendar
        let today = cal.startOfDay(for: .now)
        var buckets: [Date: [Thing]] = [:]
        for thing in visible where thing.isLive {
            buckets[cal.startOfDay(for: Self.dayWhen(thing)), default: []].append(thing)
        }
        for day in renewals.compactMap(\.next).map(cal.startOfDay(for:)) where buckets[day] == nil {
            buckets[day] = []
        }
        let ahead = buckets.keys.filter { $0 >= today }.sorted()
        let past = buckets.keys.filter { $0 < today }.sorted(by: >)
        return (ahead + past).map { day in
            (dayLabel(day), (buckets[day] ?? []).sorted { Self.dayWhen($0) < Self.dayWhen($1) })
        }
    }

    /// What Day's + can make (prd §1343): only what a connected seat makes, and only where
    /// its app answers (§83).
    var dayMakes: [DayMake] {
        let seats = Set(RoomAccounts.connected(in: RoomAccounts.dayRoom, names: connectedSeatNames)
            .map(\.name))
        return DayMake.allCases.filter { make in
            switch make {
            // **NEW NEEDS NO CONNECT (prd §1233, user: "'day' probably needs
            // a 'new' right to do event or reminder?").** Both open Apple's own
            // app to write one, which works whether or not Day reads it yet.
            case .event:    return !DS.isMac
            case .reminder: return HandOffState.answers("x-apple-reminderkit")
            case .email:    return dayCompose != nil
            // Day says when a plan renews (prd §1327 item 3), so it tracks
            // one too: by hand, it needs nothing connected.
            case .subscription: return true
            }
        }
    }

    /// The connected mail seat's compose door, Gmail first.
    private var dayCompose: URL? {
        let seats = Set(RoomAccounts.connected(in: RoomAccounts.dayRoom, names: connectedSeatNames)
            .map(\.name))
        for mail in ["Gmail", "iCloud Mail"] where seats.contains(mail) {
            if let action = SourceActions.action(forSource: mail),
               case .openURL(let url) = action.run { return url }
        }
        return nil
    }

    func makeInDay(_ make: DayMake) {
        // Track a subscription is the Wallet's own tray, raised as its
        // Subscriptions tile raises it (prd §1105, §1117).
        if make == .subscription {
            feedSheet = .subscriptionAdd
            return
        }
        let url: URL? = {
            switch make {
            case .event:        return URL(string: "calshow://")
            case .reminder:     return URL(string: "x-apple-reminderkit://")
            case .email:        return dayCompose
            case .subscription: return nil
            }
        }()
        if let url { openExternal(url) }
    }

    /// **DAY HAS NO PAGE OF ITS OWN (prd §1344, after §1343).** On the
    /// phone every door to Day lands on the Feed's Day section
    /// (`HomeScope.isFeedSection`). iPad and the Mac keep rooms rather than
    /// the Feed's sections (§1208), so Day's room there draws that one
    /// section and nothing else: the same panel and +, the week and the next
    /// thing, Needs you, the days and More, over the room's own rows.
    @ViewBuilder
    func dayRoomSections(_ visible: [Thing], nextEventID: UUID?) -> some View {
        scrollSection(RoomAccounts.dayRoom, visible, nextEventID: nextEventID)
    }
}

// MARK: - Life (prd §1231)

extension FeedScreen {
    /// The Life room: what you made, kept or did.
    @ViewBuilder
    func lifeRoomSections(_ visible: [Thing], nextEventID: UUID?) -> some View {
        groupedSections(chronoDays(visible), nextEventID: nextEventID)
    }
}

extension FeedScreen {
    /// The renewals Day's list draws (prd §1261): from today to the end of
    /// the five weeks its rows are read for (the strip that drew them as
    /// marks is gone, prd §1413).
    func dayRenewals(now: Date = .now) -> [Subscriptions.Item] {
        let today = Self.groupingCalendar.startOfDay(for: now)
        let end = WalletCalendar.window(now: now, calendar: Self.groupingCalendar).end
        // One app's page lists that app's own plan only (2026-12-05: Todoist's
        // page drew the Gym's renewal): the renewals are the whole Wallet's.
        let app = selectedSeat.map { Subscriptions.key($0.name) }
        return SubscriptionsReading.shared.items
            .filter { $0.next.map { $0 >= today && $0 < end } ?? false }
            .filter { app == nil || Subscriptions.key($0.name) == app }
            .sorted { FeedScreen.shownName($0.name) < FeedScreen.shownName($1.name) }
    }

    /// A renewal under its day (prd §1261): the plan's face and name, what
    /// pays it, no price (§1113). The tap opens it in the Wallet, where its
    /// price is.
    func dayRenewalRow(_ item: Subscriptions.Item) -> some View {
        let line = [item.cadenceDays == nil ? String(localized: "Next charge") : String(localized: "Renews"),
                    item.paysWith].compactMap(\.self).joined(separator: " · ")
        return Button {
            // From inside an app sheet, the door steps it down (prd §1372).
            chrome.open(.plan(item.id))
        } label: {
            SubscriptionRow(name: FeedScreen.shownName(item.name), line: Text(verbatim: line)) {
                EmptyView()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .listRowInsets(EdgeInsets(top: Self.rowAir, leading: DSRoomChassis.rowInset,
                                  bottom: Self.rowAir, trailing: DSRoomChassis.rowInset))
        .feedRowBackground()
        .listRowSeparator(.hidden)
    }
}

// MARK: - Work (prd §1049, built §1057)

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

    /// What is waiting on the person now, newest first (`WorkAsk`, prd §1080).
    private func workAsks(_ visible: [Thing]) -> [Thing] {
        let now = Date.now
        return visible.filter { $0.isLive && WorkAsk.needsYou(WorkStage.Row($0), at: $0.capturedAt, now: now,
                                                                    answered: GitHubUnread.answered) }
            .sorted { $0.capturedAt > $1.capturedAt }
    }

    /// GitHub's own tray (§1031) once GitHub is connected, which a repo's
    /// lookup needs; else its page, where it connects.
    func watchOnGitHub() {
        if connectedSeatNames.contains("GitHub") {
            feedSheet = .githubWatch
        } else if let destination = BridgeRouter.destination(forOffer: "GitHub") {
            route.openAccount(destination)
        }
    }

    /// The Work room: the newest thing, All · Coming up · Watching, the menu,
    /// then the list — one row per PR, issue, ticket, incident, deployment or
    /// build, standing at its newest event (prd §1079).
    ///
    /// **The box is the newest event, not the nearest deadline** (prd §1079,
    /// user: "people like to see their PRs and that header card update to
    /// newest thing", amending §1057). Deadlines keep their own tile.
    @ViewBuilder
    func workRoomSections(_ allVisible: [Thing], nextEventID: UUID?, heroShown: Bool) -> some View {
        let visible = objectFolded(allVisible)
        // In the Feed the header names no Coming up (prd §1296) and no
        // Following (prd §1293): the card is Work's rows.
        let comingUp = chrome.workScope == .comingUp && Self.sectionCapNow == nil
        let watching = chrome.workScope == .watch && Self.sectionCapNow == nil
        // What needs you now leads Coming up, then what is due (prd §1080);
        // a row that is both stands once, under the asks.
        let asks = comingUp ? workAsks(visible) : []
        let askIDs = Set(asks.map(\.id))
        let deadlines = workDeadlines(visible).filter { !askIDs.contains($0.id) }
        // Coming up leads with what needs you, else the soonest deadline.
        let cover = heroShown ? nil
            : (comingUp ? (asks.first ?? deadlines.first) : visible.first { $0.isLive })
        if watching {
            Section { followingBox(.work) }
        } else if let cover {
            Section { ledeListRow(cover) }
        } else if !heroShown {
            // A head already holds the box (a picked app's own, prd §1067):
            // a second, empty box under it pushed the tiles off the screen.
            Section {
                emptyLeadRow(headline: DSProse.text("Nothing yet"),
                             words: Text("What you build lands here"))
            }
        }
        // In the Feed's scroll the header names these choices (prd §1251);
        // the tiles stand on the category's own screen.
        if Self.sectionCapNow == nil, pageUnderActivity {
            // Rows, not tiles (prd §1812); the whole page alone draws them.
            // An app's page draws the doors it can fill (prd §1813): Coming
            // up where something of its waits or is due, the follow list
            // where it follows by name. No door onto an empty list (§83).
            let waiting = workAsks(visible).count + workDeadlines(visible).count
            let coming = selectedSeat == nil || waiting > 0
            let watched = pageAppFollows ? followingItems(.work).count : 0
            let doors = WorkScope.allCases.filter { scope in
                switch scope {
                case .all: false
                case .comingUp: coming
                case .watch: pageAppFollows
                }
            }
            if chrome.workScope == .all, !doors.isEmpty {
                pageDoors(doors.map { scope in
                    let count = scope == .comingUp ? waiting : watched
                    return .init(name: scope.label, figure: count > 0 ? "\(count)" : nil) {
                        withAnimation(DS.Motion.standard) { chrome.workScope = scope }
                    }
                })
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
        if !pageUnderActivity { roomScopeSection }
        // An app's own share card stands on its page, under its doors (the
        // week on GitHub, `RoomShareCard`): lost when GitHub's room folded
        // into Work (prd §1060), so the card had no door (#519, #524).
        if Self.sectionCapNow == nil, chrome.workScope == .all, let seat = selectedSeat {
            roomShareDoor(visible, card: seat.source ?? seat.name)
        }
        if watching {
            followingSections(.work)
        } else if comingUp {
            let waiting = asks.filter { $0.id != cover?.id }
            let rest = deadlines.filter { $0.id != cover?.id }
            if waiting.isEmpty && rest.isEmpty && cover == nil {
                Section {
                    DSSkeletonRows(label: Text("Nothing needs you, and nothing is due."))
                        .feedRowBackground()
                        .listRowSeparator(.hidden)
                }
            } else {
                // Named by what it is, not by a time (prd §740).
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
