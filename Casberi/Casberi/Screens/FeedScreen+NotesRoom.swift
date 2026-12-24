import SwiftUI
import SwiftData

// The Notes room (prd §969, §980, §985): its order, scope, tiles, sections,
// folders and deletes, split out of
// FeedScreen.swift (prd §718). Nothing here changed but the file it lives
// in and, where another file reads a member, its access level.
extension FeedScreen {
    /// The Notes room's rows in the Notes room's order (prd §969): the
    /// query's `source == "You"` half narrowed to the note kind, then newest
    /// first by `Pinboard.stamp` — the pin's time for a pin, the capture for
    /// a note. One plain list, no day dividers: the feed's dividers say when
    /// something ARRIVED, and a note you wrote is not news (user: "apple notes
    /// also doesn't separate by days").
    func notesOrder(_ rows: [Thing]) -> [Thing] {
        rows.filter { $0.isLive && Pinboard.inRoom($0) }
            .sorted { $0.capturedAt > $1.capturedAt }
    }

    /// The Notes room's tile (prd §969), gated on the room like the two
    /// above. Pinned narrows to what you pinned — a pinned note included,
    /// which is what "this one on top" means here. Folders (prd §980) narrows
    /// to what you filed: the open folder's rows, or every filed row under
    /// the folder list, so the lead covers the newest thing you filed. New is
    /// a verb and never stands.
    func notesScopeAllows(_ thing: Thing) -> Bool {
        guard Pinboard.isPinnedRoom(source) else { return true }
        switch chrome.notesScope {
        case .voice:
            // A voice note of yours; a pinned row from a seat is not one.
            return thing.source == "You" && thing.kind.rawValue == "voice"
        case .folders:
            // Your folders, and Obsidian's vault folders (prd §1248).
            let vault = Pinboard.vaultFolder(thing)
            guard thing.folder != nil || vault != nil else { return false }
            guard let open = chrome.notesFolder else { return true }
            if open.hasPrefix(Pinboard.vaultPrefix) {
                return vault.map { Pinboard.vaultPrefix + $0 } == open
            }
            guard let filed = thing.folder else { return false }
            return NoteFolderName.key(filed) == NoteFolderName.key(open)
        case .things:
            // A note on a thing is that thing's field, never a row here.
            return false
        case .text, .new: return thing.kind != .voice
        }
    }

    /// The Notes room's tiles (prd §969, §1099, §1127, §1171): Text · Folders ·
    /// Voice · New, on the same template as every room's. New is a VERB in
    /// the row — it never lights. New raises the note
    /// page; held, it raises the page with the mic live (prd §970), and
    /// under Voice a plain tap records too, because that is the only note
    /// that tile lists. Its plus arms into the voice kind's waveform as
    /// the hold builds (prd §973). Search is the tray's (prd §1171).
    /// Notes' held New: raises the page with the mic live (prd §970).
    var notesHold: DSScopeTiles<NotesScope>.Hold {
        DSScopeTiles<NotesScope>.Hold(
            glyph: "waveform",
            label: String(localized: "Record a note"),
            act: { _ in chrome.newNoteByVoice() })
    }

    /// A Notes tile's act, wherever the tile stands: the bottom bar on the
    /// phone (prd §1136 item 2), the strip under You's tiles beside the rail.
    /// The phone's Notes page is a thread of your own bubbles.
    var notesAsThread: Bool { DSScopeDock<NotesScope>.atBottom(roomSizeClass) }

    func pickNotesScope(_ picked: NotesScope) {
        if picked == .new {
            if chrome.notesScope == .voice { chrome.newNoteByVoice() } else { chrome.newNote += 1 }
        } else {
            // Any pick closes an open folder — Folders tapped again is
            // the way back to the folder list (prd §980).
            withAnimation(DS.Motion.standard) {
                chrome.notesScope = picked
                chrome.notesFolder = nil
            }
        }
    }

    /// **NOTES OPENS AS THE OTHER PAGES DO (2026-12-15).** Your newest note,
    /// then what you can do as replies on the right, then the chips that
    /// narrow the list, as Home's do. Record was the New tile's hold, which
    /// nobody could see; now it says so.
    @ViewBuilder
    private func notesOpening(cover: Thing?) -> some View {
        if let cover {
            Section { ledeListRow(cover, bottom: DS.Space.s1, hugs: true) }
        }
        Section {
            // The picks are the cards behind one another, as Home's views
            // are (`NotePocket`, 2026-12-23; it was the bar, then Record and
            // New note as replies). On things stands only while something
            // has a note, so nothing lights onto an empty list (§83).
            NotePocketHead(scopes: NotesScope.allCases.filter { !$0.isVerb && (!$0.isAbout || !attached.notes.isEmpty) },
                           active: chrome.notesScope) { pickNotesScope($0) }
            .onAppear {
                attached.refresh(in: modelContext, seats: bridges.bridges.map { ($0.id, $0.name) })
                openOnWhatYouHave()
            }
            // The last note on a thing cleared on its sheet: its pick goes.
            .onChange(of: attached.notes.isEmpty) { _, none in
                if none, chrome.notesScope.isAbout { chrome.notesScope = .text }
            }
            .feedRowBackground()
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: DS.Space.s2, leading: HomeSlipPaper.margin,
                                      bottom: 0, trailing: HomeSlipPaper.margin))
        }
    }

    /// The pocket's foot: each pick offers what it lists; a folder takes
    /// either. A note on a thing is written on the thing.
    private func notesFoot(slips: Int) -> some View {
        Section {
            NotePocketFoot(slips: slips) {
                ForEach(notesActs) { act in NotePocketAct(word: act.word, act: act.act) }
            }
            .feedRowBackground()
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 0, leading: HomeSlipPaper.margin,
                                      bottom: DS.Space.s4, trailing: HomeSlipPaper.margin))
        }
    }

    private var notesActs: [DSReplyActs.Act] {
        let record = DSReplyActs.Act(String(localized: "Record"), id: "record") { chrome.newNoteByVoice() }
        let write = DSReplyActs.Act(String(localized: "New note"), id: "new") { chrome.newNote += 1 }
        switch chrome.notesScope {
        case .text, .new: return [write]
        case .voice:      return [record]
        case .folders:    return [record, write]
        case .things:     return []
        }
    }

    /// Notes opens on Text, unless recordings are all you have.
    private func openOnWhatYouHave() {
        guard chrome.notesScope == .text, attached.notes.isEmpty else { return }
        let mine = notesOrder(things)
        if !mine.isEmpty, mine.allSatisfy({ $0.kind == .voice }) { chrome.notesScope = .voice }
    }

    /// What an empty pick says, under the bar and never over it: the line
    /// stood on top until 2026-12-23, so each pick held the
    /// bar at a different height and it jumped under the finger.
    private var notesEmptyRow: some View {
        Section {
            Text(emptyLine)
                .dsText(.body20)
                .foregroundStyle(DS.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .notePocketRow()
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: DS.Space.s4, leading: DSRoomChassis.leadInset,
                                          bottom: DS.Space.s4, trailing: DSRoomChassis.leadInset))
        }
    }

    /// Notes' tiles beside the rail (iPad, Mac): one strip under You's tiles.
    /// On the phone they ride the floating bar (`dsScopeDock` on the list)
    /// and nothing stands here, so You's tiles are the only tiles under the
    /// box (prd §1136 item 2: a place's own filters never sit under You's).
    @ViewBuilder
    var notesInlineTiles: some View {
        if !DSScopeDock<NotesScope>.atBottom(roomSizeClass) {
            Section {
                DSScopeTiles(sections: NotesScope.allCases.filter { !$0.isAbout || !attached.notes.isEmpty },
                             active: chrome.notesScope,
                             strip: true, verbs: [.new], hold: notesHold) { pickNotesScope($0) }
                    .feedRowBackground()
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: DSRoomChassis.inset,
                                              bottom: DSRoomChassis.leadGap,
                                              trailing: DSRoomChassis.inset))
            }
        }
    }

    /// THE NOTES ROOM (prd §969): the newest thing as the cover in the lead
    /// box, the tiles under it, then ONE plain list in `Pinboard.stamp`'s
    /// order — no day dividers (user: "apple notes also doesn't separate by
    /// days"). The room never has a head, so the tiles always stand here.
    ///
    /// Under the Folders tile (prd §980) the list is the FOLDERS — New folder
    /// first, then each folder with its count — and the cover is the newest
    /// thing filed anywhere. A folder opens in place: its name as a row that
    /// leads back, then its rows, and New files what it makes there.
    @ViewBuilder
    func notesSections(_ visible: [Thing], nextEventID: UUID?) -> some View {
        // On the phone the newest note is the first bubble, never a lead
        // box over the rest (`NoteBubbleRow`, 2026-12-22).
        let coverID = notesAsThread ? nil : ledeThingID(in: [(Pinboard.room, visible)])
        let cover = coverThing(coverID, in: visible)
        let folderList = chrome.notesScope == .folders && chrome.notesFolder == nil
        // Nothing filed holds the lead's box empty over the folder list, as
        // an empty room does (§979: the tiles never rise).
        // Notes is off You's tiles (prd §1207 item 9) and its own tiles left
        // the bar (prd §1209a): on the phone they stand under the box, as
        // every page's do; beside the rail, the strip below.
        let about = chrome.notesScope.isAbout
        // Notes on things are listed under Text alone, so only Text counts them.
        let saysEmpty = notesAsThread && visible.isEmpty && !about
            && (chrome.notesScope != .text || attached.notes.isEmpty)
        if notesAsThread {
            notesOpening(cover: cover)
            if saysEmpty, !folderList { notesEmptyRow }
        } else {
            standaloneLead(cover: cover, tiles: DSScopeTiles<NotesScope>?.none,
                           listEmpty: visible.isEmpty, emptyWords: Text(emptyLine))
        }
        notesInlineTiles
        if folderList {
            noteFolderRows(visible)
            // How to fill a folder follows the folders, once there is one.
            if saysEmpty, !NoteFolderStore.shared.list(with: visible).isEmpty { notesEmptyRow }
        } else if about {
            AttachedNoteRows(notes: attached.notes, slips: notesAsThread, open: openAttached)
        } else {
            if chrome.notesScope == .text {
                // One plain list, no day dividers (§969); the Pinned group
                // that led it (§983, §985) went with Pin (§1175).
                daySection(Pinboard.room, visible, nextEventID: nextEventID, dated: false,
                           cover: coverID, headed: false)
                // What you wrote on things follows what you wrote here.
                AttachedNoteRows(notes: attached.notes, slips: notesAsThread, from: visible.count, open: openAttached)
            } else {
                daySection(Pinboard.room, visible, nextEventID: nextEventID, dated: false,
                           cover: coverID, headed: false)
            }
        }
        if notesAsThread {
            notesFoot(slips: folderList ? 0
                      : about ? attached.notes.count
                      : visible.count + (chrome.notesScope == .text ? attached.notes.count : 0))
        }
    }

    /// The index of notes written on things; a memory read, refreshed as the
    /// page appears.
    var attached: AttachedNotes { AttachedNotes.shared }

    /// A note on a thing opens the thing it is on.
    func openAttached(_ note: AttachedNote) {
        DSHaptic.selection()
        switch note.door {
        case .thing(let id):
            var fetch = FetchDescriptor<Thing>(predicate: #Predicate { $0.id == id })
            fetch.fetchLimit = 1
            if let thing = try? modelContext.fetch(fetch).first, thing.isLive { openThing(thing) }
        case .person(let name):
            route.push(.contacts(name))
        case .app(let seat):
            route.openAccount(BridgeRouter.destination(forID: seat))
        }
    }

    #if DEBUG
    /// `-notesScope folders|voice|things` lands on that scope at mount (prd
    /// §1099, §1127; NSLogs `notesProbe:`).
    /// Once per launch.
    func notesProbe() {
        guard !Self.notesProbed else { return }
        Self.notesProbed = true
        let defaults = UserDefaults.standard
        if let raw = defaults.string(forKey: "notesScope"), let scope = NotesScope(rawValue: raw) {
            NSLog("[Casberi] notesProbe: scope %@", raw)
            if !scope.isVerb { chrome.notesScope = scope }
        }
    }
    #endif

    /// The folder list (prd §980): New folder, then every folder — the
    /// stored ones and any a row carries — with how many rows it holds. A
    /// folder's long press renames or deletes it; deleting unfiles its rows.
    /// `filed` is this render's `visible`, which under the list is every
    /// filed row, so the counts cost one pass and no fetch.
    @ViewBuilder
    private func noteFolderRows(_ filed: [Thing]) -> some View {
        // On the phone the folders stand in the pocket (`NotePocket`), so
        // no panel and no chapter air comes between its head and its foot.
        if notesAsThread {
            Section { noteFolderList(filed) }
        } else {
            SectionPanelGroup {
                EmptyView()
            } rows: {
                noteFolderList(filed)
            }
        }
    }

    @ViewBuilder
    private func noteFolderList(_ filed: [Thing]) -> some View {
        let names = NoteFolderStore.shared.list(with: filed)
        let counts = NoteFolderName.counts(filed: filed.map { $0.isLive ? $0.folder : nil })
        // THE FOLDERS ARE THE FEED'S CARD (prd §1267): each folder a Feed
        // row — the mark bare in the 46pt column, its count trailing, no
        // chevron. No name over them: the bar's lit pick says Folders.
            ForEach(names, id: \.self) { name in
                DSPushRow(title: Text(verbatim: name),
                          fact: Text(verbatim: "\(counts[NoteFolderName.key(name)] ?? 0)"),
                          opens: false,
                          action: { openFolder(name) }) {
                    Image(systemName: ScopeTileGlyph.folders)
                        .dsGlyph(.body, weight: .medium)
                        .foregroundStyle(DS.brandInk)
                        .frame(width: DS.Face.seat, height: DS.Face.seat)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: DSFeed.headHeight)
                .contextMenu {
                    // Share leads (prd §1021): the folder as one card.
                    Button {
                        folderShare = FolderShareCard.Input(name: name, things: filed.filter {
                            $0.folder.map(NoteFolderName.key) == NoteFolderName.key(name)
                        })
                    } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        folderPrompt = .rename(name)
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        deletingFolder = name
                    } label: {
                        Label("Delete folder", systemImage: "trash")
                    }
                }
                .noteFolderRowChrome(pocket: notesAsThread)
            }
            // OBSIDIAN'S VAULT FOLDERS (prd §1248), after yours: the vault's
            // own, so they open and never rename or delete here.
            let vaults = Dictionary(grouping: filed.compactMap { $0.isLive ? Pinboard.vaultFolder($0) : nil },
                                    by: { $0 }).mapValues(\.count)
            ForEach(vaults.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending },
                    id: \.self) { name in
                DSPushRow(title: Text(verbatim: name),
                          fact: Text(verbatim: "\(vaults[name] ?? 0)"),
                          opens: false,
                          action: { openFolder(Pinboard.vaultPrefix + name) }) {
                    // A row's lead is 30pt (prd §744), centred in the folders'
                    // 46pt column: at the column's size the vault's tiles
                    // filled their rows and touched.
                    BridgeIcon(name: "Obsidian", size: DS.Mark.row)
                        .frame(width: DS.Face.seat, height: DS.Face.seat)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: DSFeed.headHeight)
                .noteFolderRowChrome(pocket: notesAsThread)
            }
            // New folder after the folders (prd §983): the list is what you
            // have, and the verb that adds one follows it.
            // The folders' own anatomy (prd §986): the same 26pt mark column
            // and gap, so its word starts where every folder's does — the
            // sheet door's 18pt column put it 16pt left of them. A verb, so
            // no chevron and no circle.
            DSPushRow(title: Text("New folder"), opens: false,
                      action: { folderPrompt = .make(filing: nil) }) {
                Image(systemName: "folder.badge.plus")
                    .dsGlyph(.body, weight: .medium)
                    .foregroundStyle(DS.brandInk)
                    .frame(width: DS.Face.seat, height: DS.Face.seat)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: DSFeed.headHeight)
            .noteFolderRowChrome(pocket: notesAsThread)
            // RECENTLY DELETED (prd §985), last (owner, 2026-12-23): what you
            // threw away never leads what you can make. Only while it holds
            // something: an empty one is a door onto nothing.
            let trashed = NoteTrash.shared.entries.count
            if trashed > 0 {
                DSPushRow(title: Text("Recently deleted"),
                          fact: Text(verbatim: "\(trashed)"),
                          opens: false,
                          action: { trashOpen = true }) {
                    Image(systemName: "trash")
                        .dsGlyph(.body, weight: .medium)
                        .foregroundStyle(DS.brandInk)
                        .frame(width: DS.Face.seat, height: DS.Face.seat)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: DSFeed.headHeight)
                .noteFolderRowChrome(pocket: notesAsThread)
            }
    }

    private func openFolder(_ name: String) {
        withAnimation(DS.Motion.standard) { chrome.notesFolder = name }
    }

    /// Make a folder from the name prompt, and file the row that asked, if
    /// one did (the row menu's New folder…).
    func commitFolderPrompt(_ prompt: FolderPrompt, _ typed: String) {
        let store = NoteFolderStore.shared
        switch prompt {
        case .make(let filing):
            guard let name = store.add(typed) else { return }
            if let filing, filing.isLive {
                Pinboard.file(filing, in: name)
                modelContext.saveHonestly()
                chrome.flash(String(localized: "Moved to \(name)"))
            } else {
                openFolder(name)
            }
        case .rename(let old):
            guard let name = store.rename(old, to: typed, in: modelContext) else { return }
            modelContext.saveHonestly()
            if let open = chrome.notesFolder,
               NoteFolderName.key(open) == NoteFolderName.key(old) {
                chrome.notesFolder = name
            }
        }
        DSHaptic.tap()
    }

    /// Delete a folder, confirmed: its rows are unfiled and stay in Text or Voice.
    func deleteFolder(_ name: String) {
        NoteFolderStore.shared.remove(name, in: modelContext)
        modelContext.saveHonestly()
        DSHaptic.tap()
        chrome.flash(String(localized: "Folder deleted"))
    }

    /// The row menu's Move to folder (prd §980): file, move, or unfile.
    func fileThing(_ thing: Thing, in folder: String?) {
        guard thing.isLive else { return }
        Pinboard.file(thing, in: folder)
        modelContext.saveHonestly()
        DSHaptic.tap()
        chrome.flash(folder.map { String(localized: "Moved to \($0)") }
                     ?? String(localized: "Removed from folder"))
    }

    /// The row menu's Delete (a note of yours only): raise the confirmation.
    func askDeleteNote(_ thing: Thing) {
        guard thing.isLive, Pinboard.isNote(thing) else { return }
        deletingNote = thing
    }

    /// Delete a note of yours, confirmed. The store mirrors to iCloud, so the
    /// note leaves every device; Spotlight forgets it, as the drop toast's
    /// Undo does (`RootShell.undoCapture`). It is archived FIRST, in Recently
    /// Deleted on this device (prd §985), and a note the archive could not
    /// write is not deleted: the dialog promised it could come back.
    func deleteNote(_ thing: Thing) {
        guard thing.isLive, Pinboard.isNote(thing) else { return }
        guard NoteTrash.shared.keep(thing) else {
            DSHaptic.failure()
            chrome.flash(String(localized: "Couldn't delete the note"), tone: .failure)
            return
        }
        let id = thing.id
        withAnimation(DS.Motion.standard) {
            modelContext.delete(thing)
        }
        modelContext.saveHonestly()
        SpotlightIndex.remove(ids: [id])
        DSHaptic.tap()
        chrome.flash(String(localized: "Note deleted"), detail: String(localized: "Recoverable for \(NoteTrashRules.keepDays) days"))
    }

    /// Recently Deleted's Recover (prd §985): the note back in the room,
    /// in its folder and pin, on its own day.
    func recoverNote(_ entry: NoteTrashEntry) {
        guard NoteTrash.shared.recover(entry, into: modelContext) != nil else {
            DSHaptic.failure()
            chrome.flash(String(localized: "Couldn't recover the note"), tone: .failure)
            return
        }
        DSHaptic.success()
        chrome.flash(String(localized: "Recovered"), tone: .success)
    }
}

extension View {
    /// A folder row in the Notes room's list: in the rows' column, on
    /// nothing, like every row (prd §749).
    /// In the Folders card (prd §1267) a row stands on the card's middle,
    /// in the Feed's row column.
    func noteFolderRowChrome(pocket: Bool = false) -> some View {
        modifier(NoteFolderRowChrome(pocket: pocket))
    }
}

private struct NoteFolderRowChrome: ViewModifier {
    @Environment(\.feedSectionPanel) private var panel
    @Environment(\.feedSectionPanelFilled) private var panelFilled

    /// On the phone a folder stands in the pocket (`NotePocket`).
    var pocket = false

    func body(content: Content) -> some View {
        let inset = panel ? DSRoomChassis.rowInset : pocket ? DSRoomChassis.rowInset : DSRoomChassis.inset
        return content
            .listRowBackground(panel ? AnyView(SectionPanel(part: .middle, filled: panelFilled))
                               : pocket ? AnyView(NotePocket.card.padding(.horizontal, HomeSlipPaper.margin))
                               : AnyView(Color.clear))
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 0, leading: inset, bottom: 0, trailing: inset))
    }
}

extension NotesScope: DSSectionScope {}
