import SwiftUI
import SwiftData

// **NOTES IS A FEED SECTION (user: "mock up what notes would look
// like in the feed", then "lets build it").** The reading half: your newest
// notes and the apps you write in, one plain list as the Notes page draws it
// (no day headers, the time at the row's edge), capped like every section,
// then More. The managing half — folders, voice, an old note — is the Notes
// page, reached from Library.
extension FeedScreen {
    @ViewBuilder
    func notesFeedSection(_ things: [Thing], nextEventID: UUID?) -> some View {
        let cap = sectionCaps[HomeScope.notesSection] ?? Self.sectionFirstRows
        let notes = things.filter(\.isLive).sorted { $0.capturedAt > $1.capturedAt }
        daySection("", Array(notes.prefix(cap)), nextEventID: nextEventID, dated: false, headed: false)
        if notes.count > cap { sectionMoreRow(HomeScope.notesSection) }
    }

    /// The section's rows: your notes and the apps you write in, newest
    /// first, one bounded fetch from the Feed's `.task`, never a body.
    /// The sources are spelled into the predicate because it cannot read
    /// `Pinboard.writtenSources`; `Pinboard.inRoom` narrows "You" to the
    /// note and voice kinds after the fetch.
    @MainActor
    func loadNotesFeedRows() {
        let sources = ["You"] + Pinboard.writtenSources
        var newest = FetchDescriptor<Thing>(
            predicate: #Predicate { sources.contains($0.source) },
            sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        newest.fetchLimit = Self.notesFeedFetchLimit
        let rows = ((try? modelContext.fetch(newest)) ?? []).filter { $0.isLive && Pinboard.inRoom($0) }
        guard rows.map(\.id) != notesFeedRows.map(\.id) else { return }
        notesFeedRows = rows
    }

    /// Past every cap More can reach in a sitting; the Notes page lists the rest.
    static let notesFeedFetchLimit = 200
}
