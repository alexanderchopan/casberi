import SwiftUI

// MARK: - Media (tiles; Reading folded in)

extension FeedScreen {
    /// The Media room: the newest thing in the box, All · Play · Read
    /// under it, the menu, then the days (user:
    /// "another alternative is we get rid of 'highlights' and the then
    /// buttons are all, reading, media, subscriptions", then "i like 'play'").
    ///
    /// Play is what was the Media room: what you watch, play and listen to,
    /// one square grid. Read is what was the Reading room: what you
    /// read and save, as rows, one article saved in several apps standing once.
    /// All is both, each day its rows and then its grid, and only
    /// Play's apps ever tile, so an article with a picture stays a row.
    /// Highlights is deleted with its tile: a passage you keep is a
    /// note of yours, so Notes holds it.
    @ViewBuilder
    func mediaRoomSections(_ visible: [Thing], nextEventID: UUID?, heroShown: Bool) -> some View {
        let scope = chrome.mediaScope
        let read = RoomAccounts.readSources
        let rows: [Thing] = switch scope {
        case .play: visible.filter { !read.contains($0.source) }
        case .read: objectFolded(visible.filter { read.contains($0.source) })
        case .all: objectFolded(visible)
        }
        let days = chronoDays(rows)
        let cover: Thing? = {
            guard !heroShown, let id = ledeThingID(in: days) else { return nil }
            return rows.first { $0.isLive && $0.id == id }
        }()
        if let cover {
            Section { ledeListRow(cover) }
        } else if !heroShown {
            Section {
                emptyLeadRow(headline: DSProse.text("Nothing yet"), words: {
                    switch scope {
                    case .play: Text("What you watch, play and listen to lands here")
                    case .read: Text("What you read and save lands here")
                    case .all: Text("What you read, watch and listen to lands here")
                    }
                }())
            }
        }
        // In the Feed's scroll the header names these choices;
        // the tiles stand on the category's own screen.
        if Self.sectionCapNow == nil, pageUnderActivity {
            // Rows, not tiles; the whole page alone draws them.
            // An app's page draws none: Play and Read tell one app from
            // another, and an app is one of them already.
            let doors = selectedSeat == nil ? MediaScope.allCases.filter { $0 != .all } : []
            if chrome.mediaScope == .all, !doors.isEmpty {
                pageDoors(doors.map { scope in
                    .init(name: scope.label) {
                        withAnimation(DS.Motion.standard) { chrome.mediaScope = scope }
                    }
                })
            }
        } else if Self.sectionCapNow == nil {
        Section {
            DSScopeTiles(sections: MediaScope.allCases, active: chrome.mediaScope,
                         attention: [], verbs: []) { picked in
                withAnimation(DS.Motion.standard) { chrome.mediaScope = picked }
            }
            .feedRowBackground()
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 0, leading: DSRoomChassis.inset,
                                      bottom: DSRoomChassis.leadGap,
                                      trailing: DSRoomChassis.inset))
        }
        }
        groupedSections(liftingCover(days, id: cover?.id), nextEventID: nextEventID,
                        boundary: boundaryThingID(in: days),
                        isTile: scope == .read ? nil : { !read.contains($0.source) && Self.isMediaTile($0) },
                        tileShape: .square)
    }
}
